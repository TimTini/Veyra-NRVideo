#include "AppleCaptureUpscale.h"

#include <QCameraFormat>
#include <QCoreApplication>
#include <QMutex>
#include <QPointer>
#include <QVideoSink>
#include <private/qvideoframe_p.h>
#include <rhi/qrhi.h>
#include <rhi/qrhi_platform.h>
#include <type_traits>
#include <utility>

#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#import <VideoToolbox/VideoToolbox.h>

namespace {
const QSize inputSize(1280, 720);
const QSize outputSize(1920, 1080);
constexpr OSType pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;

using PixelBuffer = std::shared_ptr<std::remove_pointer_t<CVPixelBufferRef>>;
PixelBuffer adoptBuffer(CVPixelBufferRef buffer) {
    return {buffer, [](CVPixelBufferRef value) { if (value) CVPixelBufferRelease(value); }};
}

// Qt imports the same IOSurface through Metal. Mapping is only for explicit
// snapshots, never for feeding the real-time scaler or preview.
class UpscaledBuffer final : public QHwVideoBuffer {
public:
    UpscaledBuffer(PixelBuffer buffer, QVideoFrameFormat format, QRhi* rhi = nullptr)
        : QHwVideoBuffer(QVideoFrame::RhiTextureHandle, rhi), buffer_(std::move(buffer)), format_(std::move(format)) {}

    QVideoFrameFormat format() const override { return format_; }

    quint64 textureHandle(QRhi& rhi, int plane) override {
        if (rhi.backend() != QRhi::Metal || plane < 0 || plane >= 2) return 0;
        const auto* handles = static_cast<const QRhiMetalNativeHandles*>(rhi.nativeHandles());
        id<MTLDevice> device = (id<MTLDevice>)handles->dev;
        if (textures_[plane].device != device) {
            auto* desc = [MTLTextureDescriptor
                texture2DDescriptorWithPixelFormat:(plane == 0 ? MTLPixelFormatR8Unorm : MTLPixelFormatRG8Unorm)
                width:CVPixelBufferGetWidthOfPlane(buffer_.get(), plane)
                height:CVPixelBufferGetHeightOfPlane(buffer_.get(), plane) mipmapped:NO];
            desc.usage = MTLTextureUsageShaderRead;
            desc.storageMode = MTLStorageModeShared;
            textures_[plane] = [device newTextureWithDescriptor:desc
                iosurface:CVPixelBufferGetIOSurface(buffer_.get()) plane:plane];
        }
        return quint64((__bridge void*)textures_[plane]);
    }

    MapData map(QVideoFrame::MapMode mode) override {
        MapData data{};
        if (mode != QVideoFrame::ReadOnly || CVPixelBufferLockBaseAddress(buffer_.get(), kCVPixelBufferLock_ReadOnly))
            return data;
        data.planeCount = 2;
        for (int plane = 0; plane < data.planeCount; ++plane) {
            data.bytesPerLine[plane] = int(CVPixelBufferGetBytesPerRowOfPlane(buffer_.get(), plane));
            data.dataSize[plane] = data.bytesPerLine[plane] * int(CVPixelBufferGetHeightOfPlane(buffer_.get(), plane));
            data.data[plane] = static_cast<uchar*>(CVPixelBufferGetBaseAddressOfPlane(buffer_.get(), plane));
        }
        return data;
    }

    void unmap() override { CVPixelBufferUnlockBaseAddress(buffer_.get(), kCVPixelBufferLock_ReadOnly); }

private:
    PixelBuffer buffer_;
    QVideoFrameFormat format_;
    id<MTLTexture> textures_[2]{};
};

struct Processor {
    VTFrameProcessor* processor = nil;
    CVPixelBufferPoolRef pool = nullptr;

    ~Processor() {
        [processor endSession];
        if (pool) CVPixelBufferPoolRelease(pool);
    }

    QString start() {
        if (@available(macOS 26.0, *)) {
            auto* config = [[VTLowLatencySuperResolutionScalerConfiguration alloc]
                initWithFrameWidth:inputSize.width() frameHeight:inputSize.height() scaleFactor:1.5f];
            processor = [[VTFrameProcessor alloc] init];
            NSError* error = nil;
            if (![processor startSessionWithConfiguration:config error:&error]) {
                processor = nil;
                return QString::fromNSString(error.localizedDescription ?: @"VideoToolbox refused the upscale session.");
            }
            if (CVPixelBufferPoolCreate(nullptr, nullptr,
                    (__bridge CFDictionaryRef)config.destinationPixelBufferAttributes, &pool) != kCVReturnSuccess)
                return QStringLiteral("Could not allocate the VideoToolbox output pool.");
            return {};
        }
        return QStringLiteral("VideoToolbox super resolution requires macOS 26 or later.");
    }

    struct Result {
        QVideoFrame frame;
        QString error;
    };

    Result process(const PixelBuffer& input, const QVideoFrame& original) {
        if (@available(macOS 26.0, *)) {
            CVPixelBufferRef rawOutput = nullptr;
            auto attributes = @{(__bridge NSString*)kCVPixelBufferPoolAllocationThresholdKey: @6};
            const auto status = CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nullptr, pool,
                (__bridge CFDictionaryRef)attributes, &rawOutput);
            if (status == kCVReturnWouldExceedAllocationThreshold) return {};
            if (status != kCVReturnSuccess) return {{}, QStringLiteral("Could not allocate an upscaled frame.")};
            auto output = adoptBuffer(rawOutput);
            const auto time = CMTimeMake(original.startTime(), 1000000);
            auto* sourceFrame = [[VTFrameProcessorFrame alloc] initWithBuffer:input.get() presentationTimeStamp:time];
            auto* destFrame = [[VTFrameProcessorFrame alloc] initWithBuffer:output.get() presentationTimeStamp:time];
            if (!sourceFrame || !destFrame) return {{}, QStringLiteral("VideoToolbox rejected the frame buffers.")};
            auto* params = [[VTLowLatencySuperResolutionScalerParameters alloc]
                initWithSourceFrame:sourceFrame destinationFrame:destFrame];
            NSError* error = nil;
            if (![processor processWithParameters:params error:&error])
                return {{}, QString::fromNSString(error.localizedDescription ?: @"VideoToolbox could not upscale the frame.")};

            auto format = original.surfaceFormat();
            format.setFrameSize(outputSize);
            format.setViewport(QRect(QPoint(), outputSize));
            QVideoFrame frame(std::make_unique<UpscaledBuffer>(std::move(output), format));
            frame.setStartTime(original.startTime());
            frame.setEndTime(original.endTime());
            frame.setRotation(original.rotation());
            frame.setMirrored(original.mirrored());
            return {std::move(frame), {}};
        }
        return {{}, QStringLiteral("VideoToolbox super resolution is unavailable.")};
    }
};
}

struct AppleCaptureUpscale::Private {
    QVideoSink input;
    QMutex incomingLock;
    QVideoFrame latest;
    bool wakePending = false;
    QPointer<QVideoSink> output;
    dispatch_queue_t queue = dispatch_queue_create("org.veyra.capture-upscale", DISPATCH_QUEUE_SERIAL);
    std::shared_ptr<Processor> processor;
    bool supported = false;
    bool enabled = false;
    bool active = false;
    bool paused = false;
    bool busy = false;
    quint64 generation = 0;
};

AppleCaptureUpscale::AppleCaptureUpscale() : d(std::make_unique<Private>()) {
    if (@available(macOS 26.0, *)) {
        d->supported = VTLowLatencySuperResolutionScalerConfiguration.isSupported &&
            [[VTLowLatencySuperResolutionScalerConfiguration supportedScaleFactorsForFrameWidth:inputSize.width()
                frameHeight:inputSize.height()] containsObject:@1.5];
    }
    connect(&d->input, &QVideoSink::videoFrameChanged, this, [this](const QVideoFrame& frame) {
        {
            const QMutexLocker lock(&d->incomingLock);
            d->latest = frame;
            if (d->wakePending) return;
            d->wakePending = true;
        }
        // Capture may enqueue faster than the GUI or the scaler can consume.
        // Keep one latest input and at most one queued wake-up.
        QMetaObject::invokeMethod(this, [this] {
            QVideoFrame frame;
            {
                const QMutexLocker lock(&d->incomingLock);
                frame = std::exchange(d->latest, {});
                d->wakePending = false;
            }
            receive(frame);
        }, Qt::QueuedConnection);
    }, Qt::DirectConnection);
}

AppleCaptureUpscale::~AppleCaptureUpscale() {
    disconnect(&d->input, nullptr, this, nullptr);
    setEnabled(false);
    dispatch_sync(d->queue, ^{});
}

bool AppleCaptureUpscale::supports(const QCameraFormat& format) const {
    return d->supported && format.resolution() == inputSize && format.pixelFormat() == QVideoFrameFormat::Format_NV12;
}

bool AppleCaptureUpscale::enabled() const { return d->enabled; }
bool AppleCaptureUpscale::active() const { return d->active; }

void AppleCaptureUpscale::setEnabled(bool enabled) {
    if (enabled == d->enabled || (enabled && !d->output)) return;
    d->enabled = enabled;
    ++d->generation;
    if (const auto processor = std::exchange(d->processor, {})) {
        // End the session on the same worker as inference, after any in-flight frame.
        dispatch_async(d->queue, ^{ (void)processor; });
    }
    setActive(false);
    emit enabledChanged();
}

void AppleCaptureUpscale::setActive(bool active) {
    if (d->active == active) return;
    d->active = active;
    emit activeChanged();
}

QVideoSink* AppleCaptureUpscale::routeTo(QVideoSink* output, bool eligible, bool paused) {
    {
        const QMutexLocker lock(&d->incomingLock);
        d->latest = {};
    }
    if (d->paused != paused) {
        d->paused = paused;
        ++d->generation;
        setActive(false);
    }
    if (!eligible || !output) {
        setEnabled(false);
        d->output.clear();
        d->input.setRhi(nullptr);
        return paused ? nullptr : output;
    }
    if (d->output != output) {
        setEnabled(false);
        d->output = output;
    }
    d->input.setRhi(output->rhi());
    return &d->input;
}

void AppleCaptureUpscale::receive(const QVideoFrame& frame) {
    if (d->paused || !d->output || !frame.isValid()) return;
    auto* rhi = d->output->rhi();
    const bool rhiChanged = d->input.rhi() != rhi;
    if (rhiChanged) d->input.setRhi(rhi);
    if (!d->enabled || !rhi || rhiChanged) {
        d->output->setVideoFrame(frame);
        return;
    }
    if (d->busy) return;

    auto* buffer = QVideoFramePrivate::hwBuffer(frame);
    const auto transfer = frame.surfaceFormat().colorTransfer();
    id<MTLTexture> texture = nil;
    if (rhi->backend() == QRhi::Metal && buffer && buffer->rhi() == rhi &&
        frame.size() == inputSize && frame.pixelFormat() == QVideoFrameFormat::Format_NV12 &&
        transfer != QVideoFrameFormat::ColorTransfer_ST2084 && transfer != QVideoFrameFormat::ColorTransfer_STD_B67)
        texture = (__bridge id<MTLTexture>)reinterpret_cast<void*>(buffer->textureHandle(*rhi, 0));
    IOSurfaceRef surface = texture.iosurface;
    CVPixelBufferRef rawInput = nullptr;
    if (!surface || IOSurfaceGetPixelFormat(surface) != pixelFormat ||
        CVPixelBufferCreateWithIOSurface(nullptr, surface, nullptr, &rawInput) != kCVReturnSuccess) {
        setEnabled(false);
        emit failed(tr("Apple AI Upscale needs a 720p SDR NV12 video-range Metal surface."));
        if (d->output) d->output->setVideoFrame(frame);
        return;
    }
    const auto input = adoptBuffer(rawInput);
    if (!d->processor) d->processor = std::make_shared<Processor>();
    const auto processor = d->processor;
    const auto generation = d->generation;
    const QVideoFrame original = frame;
    const QPointer<AppleCaptureUpscale> guard(this);
    d->busy = true;
    dispatch_async(d->queue, ^{
        @autoreleasepool {
            Processor::Result result;
            if (!processor->processor) result.error = processor->start();
            if (result.error.isEmpty()) result = processor->process(input, original);
            QMetaObject::invokeMethod(qApp, [guard, generation, result = std::move(result)] {
                if (!guard) return;
                guard->d->busy = false;
                if (guard->d->generation != generation || !guard->d->output) return;
                if (!result.error.isEmpty()) {
                    guard->setEnabled(false);
                    emit guard->failed(result.error);
                } else if (result.frame.isValid()) {
                    guard->setActive(true);
                    guard->d->output->setVideoFrame(result.frame);
                }
            }, Qt::QueuedConnection);
        }
    });
}

#ifdef VEYRA_UI_TEST
QVideoFrame appleUpscaleTestPattern(QVideoSink* input) {
    CVPixelBufferRef raw = nullptr;
    auto attrs = @{(__bridge NSString*)kCVPixelBufferIOSurfacePropertiesKey: @{},
                   (__bridge NSString*)kCVPixelBufferMetalCompatibilityKey: @YES};
    if (CVPixelBufferCreate(nullptr, inputSize.width(), inputSize.height(), pixelFormat,
                            (__bridge CFDictionaryRef)attrs, &raw) != kCVReturnSuccess) return {};
    auto buffer = adoptBuffer(raw);
    if (CVPixelBufferLockBaseAddress(raw, 0) != kCVReturnSuccess) return {};
    for (size_t plane = 0; plane < 2; ++plane) {
        auto* data = static_cast<uchar*>(CVPixelBufferGetBaseAddressOfPlane(raw, plane));
        const auto stride = CVPixelBufferGetBytesPerRowOfPlane(raw, plane);
        for (size_t y = 0; y < CVPixelBufferGetHeightOfPlane(raw, plane); ++y)
            for (int x = 0; x < inputSize.width(); ++x)
                data[y*stride+x] = plane ? 128 : ((x/32 + y/32)%2 ? 210 : 35);
    }
    CVPixelBufferUnlockBaseAddress(raw, 0);
    QVideoFrameFormat format(inputSize, QVideoFrameFormat::Format_NV12);
    format.setColorRange(QVideoFrameFormat::ColorRange_Video);
    QVideoFrame frame(std::make_unique<UpscaledBuffer>(std::move(buffer), format, input->rhi()));
    frame.setStartTime(0);
    return frame;
}
#endif
