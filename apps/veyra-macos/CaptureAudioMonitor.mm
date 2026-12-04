#include "CaptureAudioMonitor.h"

#import <AVFoundation/AVFoundation.h>
#include <QDebug>
#ifdef VEYRA_UI_TEST
#include <cmath>
// Observe input timestamps in the same session that drives the selected speaker.
@interface VeyraAudioTiming : NSObject <AVCaptureAudioDataOutputSampleBufferDelegate>
@end
@implementation VeyraAudioTiming {
    double _firstHost, _firstPTS, _lastReport;
    int _blocks;
}
- (void)captureOutput:(AVCaptureOutput*)output didOutputSampleBuffer:(CMSampleBufferRef)sample
       fromConnection:(AVCaptureConnection*)connection {
    const double host = CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock()));
    const double pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample));
    if (!std::isfinite(pts)) return;
    if (!_blocks++) { _firstHost = _lastReport = host; _firstPTS = pts; }
    if (host - _lastReport >= 10) {
        qInfo("capture-audio-timing host_s=%.3f elapsed_s=%.3f pts_s=%.3f blocks=%d", host, host-_firstHost, pts-_firstPTS, _blocks);
        _lastReport = host;
    }
}
@end
#endif

struct CaptureAudioMonitor::Session {
    QByteArray deviceId;
    AVCaptureSession* capture = nil;
    AVCaptureAudioPreviewOutput* output = nil;
#ifdef VEYRA_UI_TEST
    VeyraAudioTiming* timing = nil;
#endif

    ~Session() { [capture stopRunning]; }
};

CaptureAudioMonitor::CaptureAudioMonitor() = default;
CaptureAudioMonitor::~CaptureAudioMonitor() = default;

bool CaptureAudioMonitor::update(const QByteArray& deviceId, float volume, const QByteArray& outputId)
{
    NSString* destination = outputId.isEmpty() ? nil : [NSString stringWithUTF8String:outputId.constData()];
    if (session_ && session_->deviceId == deviceId && session_->capture.running) {
        if (session_->output.outputDeviceUniqueID != destination &&
            ![session_->output.outputDeviceUniqueID isEqualToString:destination])
            session_->output.outputDeviceUniqueID = destination;
        session_->output.volume = volume;
        return true;
    }
    stop();
    if (deviceId.isEmpty() || [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized)
        return false;

    NSString* uid = [NSString stringWithUTF8String:deviceId.constData()];
    AVCaptureDevice* device = [AVCaptureDevice deviceWithUniqueID:uid];
    if (!device || ![device hasMediaType:AVMediaTypeAudio])
        return false;

    NSError* error = nil;
    AVCaptureDeviceInput* input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (!input) {
        qWarning() << "Capture audio input failed:" << QString::fromNSString(error.localizedDescription);
        return false;
    }
    auto next = std::make_unique<Session>();
    next->deviceId = deviceId;
    next->capture = [AVCaptureSession new];
    next->output = [AVCaptureAudioPreviewOutput new];
    next->output.outputDeviceUniqueID = destination;
    if (![next->capture canAddInput:input])
        return false;
    [next->capture addInput:input];
    if (![next->capture canAddOutput:next->output])
        return false;
    [next->capture addOutput:next->output];
#ifdef VEYRA_UI_TEST
    if (qEnvironmentVariableIntValue("VEYRA_TEST_CAPTURE_SECONDS") > 0) {
        AVCaptureAudioDataOutput* samples = [AVCaptureAudioDataOutput new];
        if (![next->capture canAddOutput:samples]) return false;
        next->timing = [VeyraAudioTiming new];
        [samples setSampleBufferDelegate:next->timing queue:dispatch_queue_create("veyra.test.audio-timing", DISPATCH_QUEUE_SERIAL)];
        [next->capture addOutput:samples];
    }
#endif
    next->output.volume = volume;
    [next->capture startRunning];
    if (!next->capture.running)
        return false;

    qInfo() << "Native capture audio preview started:" << QString::fromNSString(device.localizedName);
    session_ = std::move(next);
    return true;
}

void CaptureAudioMonitor::stop()
{
    session_.reset();
}
