#include "CaptureRates.h"
#import <AVFoundation/AVFoundation.h>
#include <cmath>

namespace {
CMTime durationForRate(AVFrameRateRange* range, double fps) {
    if (std::abs(range.maxFrameRate-fps)<=0.001) return range.minFrameDuration;
    if (std::abs(range.minFrameRate-fps)<=0.001) return range.maxFrameDuration;
    if (!(fps>range.minFrameRate && fps<range.maxFrameRate)) return kCMTimeInvalid;
    const auto duration=CMTimeMakeWithSeconds(1./fps,1000000000);
    if (CMTimeCompare(duration,range.minFrameDuration)<0) return range.minFrameDuration;
    if (CMTimeCompare(duration,range.maxFrameDuration)>0) return range.maxFrameDuration;
    return duration;
}
bool matches(AVCaptureDeviceFormat* native, const QCameraFormat& qt) {
    const auto desc = native.formatDescription;
    const auto size = CMVideoFormatDescriptionGetDimensions(desc);
    if (QSize(size.width, size.height) != qt.resolution()) return false;
    const auto pixel = CMFormatDescriptionGetMediaSubType(desc);
    switch (qt.pixelFormat()) {
    case QVideoFrameFormat::Format_NV12:
        return pixel == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
               pixel == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    case QVideoFrameFormat::Format_YUYV: return pixel == kCVPixelFormatType_422YpCbCr8_yuvs;
    case QVideoFrameFormat::Format_UYVY: return pixel == kCVPixelFormatType_422YpCbCr8;
    default: return false;
    }
}
}

QVariantList nativeCaptureRates(const QByteArray& uid, const QCameraFormat& format) {
    QVariantList rates{format.maxFrameRate()};
    auto* device = [AVCaptureDevice deviceWithUniqueID:[NSString stringWithUTF8String:uid.constData()]];
    for (AVCaptureDeviceFormat* native in device.formats) {
        if (!matches(native, format)) continue;
        for (AVFrameRateRange* range in native.videoSupportedFrameRateRanges) {
            const double fps = range.maxFrameRate;
            if (range.minFrameRate != fps || fps < format.minFrameRate() - 0.001 ||
                fps >= format.maxFrameRate() - 0.001 || rates.contains(fps)) continue;
            rates.append(fps);
        }
    }
    return rates;
}

bool supportsCaptureRate(const QByteArray& uid, const QCameraFormat& format, double fps) {
    if (fps==format.maxFrameRate()) return true;
    auto* device=[AVCaptureDevice deviceWithUniqueID:[NSString stringWithUTF8String:uid.constData()]];
    for (AVCaptureDeviceFormat* native in device.formats) {
        if (!matches(native,format)) continue;
        for (AVFrameRateRange* range in native.videoSupportedFrameRateRanges)
            if (CMTIME_IS_NUMERIC(durationForRate(range,fps))) return true;
    }
    return false;
}

bool applyCaptureRate(const QByteArray& uid, const QCameraFormat& format, double fps) {
    auto* device = [AVCaptureDevice deviceWithUniqueID:[NSString stringWithUTF8String:uid.constData()]];
    if (!device || ![device lockForConfiguration:nil]) return false;
    // Keep Qt's negotiated default if its pixel format has no native match.
    bool applied = fps == format.maxFrameRate();
    if (matches(device.activeFormat, format)) {
        applied = false;
        for (AVFrameRateRange* range in device.activeFormat.videoSupportedFrameRateRanges) {
            const auto duration = durationForRate(range,fps);
            if (!CMTIME_IS_NUMERIC(duration)) continue;
            device.activeVideoMinFrameDuration = duration;
            device.activeVideoMaxFrameDuration = duration;
            applied = CMTimeCompare(device.activeVideoMinFrameDuration, duration) == 0 &&
                      CMTimeCompare(device.activeVideoMaxFrameDuration, duration) == 0;
            break;
        }
    }
    [device unlockForConfiguration];
    return applied;
}
