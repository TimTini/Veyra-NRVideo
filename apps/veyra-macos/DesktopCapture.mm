#include "DesktopCapture.h"

#import <AppKit/AppKit.h>
#import <CoreVideo/CoreVideo.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

#include <QImage>
#include <QMargins>
#include <QPointer>
#include <QTimer>
#include <QVideoFrame>
#include <QVideoSink>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <mutex>
#include <vector>

namespace {
QMargins cropMargins(const QVariantMap& options) {
    return {options.value(QStringLiteral("left")).toInt(), options.value(QStringLiteral("top")).toInt(),
            options.value(QStringLiteral("right")).toInt(), options.value(QStringLiteral("bottom")).toInt()};
}

QVideoFrame makeFrame(const QImage& image, const QMargins& margins, qint64 pts) {
    const auto limit = [](int value, int available) { return std::clamp(value, 0, std::max(available, 0)); };
    const int left = limit(margins.left(), image.width() - 16);
    const int top = limit(margins.top(), image.height() - 16);
    const int right = limit(margins.right(), image.width() - left - 16);
    const int bottom = limit(margins.bottom(), image.height() - top - 16);
    // Crop in pixels of the delivered frame, independent of display point scaling.
    QVideoFrame frame(left || top || right || bottom
        ? image.copy(image.rect().marginsRemoved({left, top, right, bottom})) : image);
    frame.setStartTime(pts);
    return frame;
}
}

class DesktopCaptureCallbacks {
public:
    QPointer<DesktopCapture> capture;
    quint64 request = 0;
    std::atomic_bool pending = false;
    std::mutex cropMutex;
    QMargins crop;
    quint64 cropRevision = 0;

    void deliver(quint64 revision, const QImage& image, const QVideoFrame& frame) const {
        if (capture) capture->receive(request, revision, image, frame);
    }
    void error(const QString& message) const {
        if (capture) capture->fail(request, message);
    }
};

@interface VeyraDesktopOutput : NSObject <SCStreamOutput, SCStreamDelegate> {
@public
    std::shared_ptr<DesktopCaptureCallbacks> callbacks;
}
@end

@implementation VeyraDesktopOutput
- (void)stream:(SCStream*)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    if (type != SCStreamOutputTypeScreen || !CMSampleBufferIsValid(sample)) return;
    auto attachments = CMSampleBufferGetSampleAttachmentsArray(sample, false);
    if (!attachments || CFArrayGetCount(attachments) == 0) return;
    auto info = (__bridge NSDictionary*)CFArrayGetValueAtIndex(attachments, 0);
    const auto status = [info[SCStreamFrameInfoStatus] integerValue];
    if (status != SCFrameStatusComplete && status != SCFrameStatusStarted) return;
    auto callback = callbacks;
    if (callback->pending.exchange(true)) return;

    auto pixel = CMSampleBufferGetImageBuffer(sample);
    if (!pixel || CVPixelBufferGetPixelFormatType(pixel) != kCVPixelFormatType_32BGRA ||
        CVPixelBufferLockBaseAddress(pixel, kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess) {
        callback->pending = false;
        return;
    }
    CVPixelBufferRetain(pixel);
    const auto cleanup = [](void* handle) {
        auto buffer = static_cast<CVPixelBufferRef>(handle);
        CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
        CVPixelBufferRelease(buffer);
    };
    const QImage image(static_cast<const uchar*>(CVPixelBufferGetBaseAddress(pixel)),
        int(CVPixelBufferGetWidth(pixel)), int(CVPixelBufferGetHeight(pixel)),
        qsizetype(CVPixelBufferGetBytesPerRow(pixel)), QImage::Format_ARGB32, cleanup, pixel);
    QMargins margins;
    quint64 revision;
    {
        const std::lock_guard lock(callback->cropMutex);
        margins = callback->crop;
        revision = callback->cropRevision;
    }
    const auto pts = CMSampleBufferGetPresentationTimeStamp(sample);
    const auto time = CMTIME_IS_NUMERIC(pts) ? CMTimeConvertScale(pts, 1000000, kCMTimeRoundingMethod_Default).value : -1;
    const QVideoFrame frame = makeFrame(image, margins, time);
    dispatch_async(dispatch_get_main_queue(), ^{
        callback->deliver(revision, image, frame);
        callback->pending = false;
    });
}
- (void)stream:(SCStream*)stream didStopWithError:(NSError*)error {
    auto callback = callbacks;
    const auto message = QString::fromNSString(error.localizedDescription);
    dispatch_async(dispatch_get_main_queue(), ^{ callback->error(message); });
}
@end

struct DesktopCapture::State {
    struct Source { QString id; QString label; bool display; SCContentFilter* filter; };
    std::vector<Source> sources;
    SCStream* stream = nil;
    VeyraDesktopOutput* output = nil;
    dispatch_queue_t queue = dispatch_queue_create("org.veyra.desktop.frames", DISPATCH_QUEUE_SERIAL);
    QPointer<QVideoSink> sink;
    QImage lastImage;
    bool active = false;
    bool refreshing = false;
    quint64 request = 0;
};

DesktopCapture::DesktopCapture(QObject* parent) : QObject(parent), d(std::make_unique<State>()) {}
DesktopCapture::~DesktopCapture() { stop(); }

QVariantList DesktopCapture::targets() const {
    QVariantList rows;
    for (const auto& source : d->sources)
        rows.append(QVariantMap{{"id", source.id}, {"label", source.label}, {"display", source.display}});
    return rows;
}

bool DesktopCapture::active() const { return d->active; }

void DesktopCapture::refresh() {
    if (d->refreshing || !CGPreflightScreenCaptureAccess()) return;
    d->refreshing = true;
    QPointer<DesktopCapture> owner(this);
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES
        completionHandler:^(SCShareableContent* content, NSError* error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!owner) return;
            owner->d->refreshing = false;
            if (error) { emit owner->failed(QString::fromNSString(error.localizedDescription)); return; }
            auto& sources = owner->d->sources;
            sources.clear();
            for (SCDisplay* display in content.displays) {
                const auto id = display.displayID;
                QString label = tr("Display %1").arg(id);
                for (NSScreen* screen in NSScreen.screens) {
                    if ([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue] == id) {
                        label = QString::fromNSString(screen.localizedName);
                        break;
                    }
                }
                sources.push_back({QStringLiteral("d%1").arg(id), label, true,
                    [[SCContentFilter alloc] initWithDisplay:display excludingWindows:@[]]});
            }
            for (SCWindow* window in content.windows) {
                if (window.windowLayer != 0 || CGRectIsEmpty(window.frame)) continue;
                auto label = QString::fromNSString(window.title ?: @"");
                if (label.isEmpty()) label = QString::fromNSString(window.owningApplication.applicationName ?: @"");
                if (label.isEmpty()) continue;
                sources.push_back({QStringLiteral("w%1").arg(window.windowID), label, false,
                    [[SCContentFilter alloc] initWithDesktopIndependentWindow:window]});
            }
            emit owner->targetsChanged();
        });
    }];
}

bool DesktopCapture::start(const QString& id, QVideoSink* sink, const QVariantMap& options) {
    const auto source = std::find_if(d->sources.begin(), d->sources.end(), [&](const auto& s) { return s.id == id; });
    if (source == d->sources.end() || !sink) return false;
    SCContentFilter* filter = source->filter;
    const auto scale = filter.pointPixelScale;
    const auto size = filter.contentRect.size;
    if (!std::isfinite(scale) || scale <= 0 || size.width <= 0 || size.height <= 0) return false;
    auto* config = [[SCStreamConfiguration alloc] init];
    config.width = std::max(1, qRound(size.width * scale));
    config.height = std::max(1, qRound(size.height * scale));
    config.pixelFormat = kCVPixelFormatType_32BGRA;
    config.colorSpaceName = kCGColorSpaceSRGB;
    config.showsCursor = options.value(QStringLiteral("cursor"), true).toBool();
    config.queueDepth = 4;
    config.ignoreShadowsSingleWindow = YES;
    const int fps = options.value(QStringLiteral("fps")).toInt();
    config.minimumFrameInterval = fps == 30 || fps == 60 ? CMTimeMake(1, fps) : kCMTimeZero;
    qInfo() << "ScreenCaptureKit options: fps cap" << fps << "cursor" << bool(config.showsCursor);

    stop();
    d->sink = sink;
    d->output = [[VeyraDesktopOutput alloc] init];
    auto callback = std::make_shared<DesktopCaptureCallbacks>();
    callback->capture = this;
    callback->request = d->request;
    callback->crop = cropMargins(options);
    d->output->callbacks = callback;
    d->stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:d->output];
    NSError* error = nil;
    if (![d->stream addStreamOutput:d->output type:SCStreamOutputTypeScreen sampleHandlerQueue:d->queue error:&error]) {
        fail(d->request, QString::fromNSString(error.localizedDescription));
        return false;
    }
    [d->stream startCaptureWithCompletionHandler:^(NSError* error) {
        if (!error) return;
        const auto message = QString::fromNSString(error.localizedDescription);
        dispatch_async(dispatch_get_main_queue(), ^{ callback->error(message); });
    }];
    QTimer::singleShot(7000, this, [this, request = d->request] {
        if (request == d->request && !d->active) fail(request, tr("Screen capture did not deliver a frame."));
    });
    return true;
}

bool DesktopCapture::applyCrop(const QVariantMap& options) {
    if (!d->active || !d->output || !d->sink || d->lastImage.isNull()) return false;
    const auto margins = cropMargins(options);
    auto callback = d->output->callbacks;
    {
        const std::lock_guard lock(callback->cropMutex);
        callback->crop = margins;
        ++callback->cropRevision;
    }
    // Reuse the current frame for a static screen and keep the stream running.
    d->sink->setVideoFrame(makeFrame(d->lastImage, margins, d->sink->videoFrame().startTime()));
    return true;
}

void DesktopCapture::receive(quint64 request, quint64 revision, const QImage& image, const QVideoFrame& frame) {
    if (request != d->request || !d->sink || !frame.isValid()) return;
    {
        auto callback = d->output->callbacks;
        const std::lock_guard lock(callback->cropMutex);
        if (revision != callback->cropRevision) return;
    }
    d->lastImage = image;
    d->sink->setVideoFrame(frame);
    if (!d->active) {
        d->active = true;
        emit activeChanged();
        emit started();
    }
}

void DesktopCapture::fail(quint64 request, const QString& message) {
    if (request != d->request) return;
    stop();
    emit failed(message);
}

void DesktopCapture::stop() {
    ++d->request;
    if (d->stream) {
        [d->stream stopCaptureWithCompletionHandler:nil];
        d->stream = nil;
        d->output = nil;
    }
    if (d->sink) d->sink->setVideoFrame({});
    d->sink = nullptr;
    d->lastImage = {};
    if (d->active) {
        d->active = false;
        emit activeChanged();
    }
}
