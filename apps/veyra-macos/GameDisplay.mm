#include "GameDisplay.h"
#include "GameSamples.h"
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <GameController/GameController.h>
#include <algorithm>
#include <cmath>

using namespace veyra::remoteplay;
struct GameDisplay::Impl {
    NSWindow* window;
    AVSampleBufferDisplayLayer* layer = [AVSampleBufferDisplayLayer layer];
    AVSampleBufferAudioRenderer* audio = [AVSampleBufferAudioRenderer new];
    AVSampleBufferRenderSynchronizer* sync = [AVSampleBufferRenderSynchronizer new];
    GameSamples samples;
    Impl() {
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,960,540)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed=NO; window.title=@"Veyra · PS Remote Play";
        window.contentView.wantsLayer=YES;
        window.contentView.layer=layer;
        layer.videoGravity=AVLayerVideoGravityResizeAspect;
        [sync addRenderer:layer.sampleBufferRenderer];
        [sync addRenderer:audio];
        sync.delaysRateChangeUntilHasSufficientMediaData=NO;
        [sync setRate:1 time:kCMTimeZero];
        [window center]; [window makeKeyAndOrderFront:nil];
    }
    ~Impl() {
        [sync setRate:0 time:kCMTimeInvalid];
        [layer.sampleBufferRenderer flush]; [audio flush]; [window close];
    }
};
GameDisplay::GameDisplay():d(std::make_unique<Impl>()){}
GameDisplay::~GameDisplay()=default;
bool GameDisplay::visible() const {return d->window.visible;}
bool GameDisplay::focused() const {return d->window.keyWindow;}
void GameDisplay::focus() {[d->window makeKeyAndOrderFront:nil];}
bool GameDisplay::rendering() const {return d->layer.sampleBufferRenderer.status==AVQueuedSampleBufferRenderingStatusRendering;}
void GameDisplay::setAspectMode(int mode) {
    d->layer.videoGravity = mode == 2 ? AVLayerVideoGravityResizeAspectFill
                                    : mode == 3 ? AVLayerVideoGravityResize : AVLayerVideoGravityResizeAspect;
}
float GameDisplay::volume() const { return d->audio.volume; }
void GameDisplay::setVolume(float volume) { d->audio.volume = volume; }
QString GameDisplay::audioOutputId() const { return QString::fromNSString(d->audio.audioOutputDeviceUniqueID); }
void GameDisplay::setAudioOutputId(const QString& deviceId) {
    if (!deviceId.isEmpty()) d->audio.audioOutputDeviceUniqueID = deviceId.toNSString();
}
bool GameDisplay::disciplineAudioClock(int64_t mediaNow, bool discontinuity) {
    const double error=mediaNow/1e7-CMTimeGetSeconds(d->sync.currentTime);
    if (!std::isfinite(error)) return false;
    if (discontinuity && std::abs(error)>0.1) {
        [d->audio flush]; [d->layer.sampleBufferRenderer flush];
        [d->sync setRate:1 time:CMTimeMake(mediaNow,10000000)];
        return true;
    } else {
        // Follow persistent oscillator error gradually; tolerate packet jitter.
        const float rate=float(1+std::clamp(error/10.0,-0.001,0.001));
        if (std::abs(d->sync.rate-rate)>0.00005) d->sync.rate=rate;
    }
    return false;
}
bool GameDisplay::video(const QueuedVideo& frame, int64_t pts) {
    auto renderer=d->layer.sampleBufferRenderer;
    if (renderer.requiresFlushToResumeDecoding && !frame.resetDecoder) return false;
    if (frame.resetDecoder) [renderer flush];
    if (!renderer.readyForMoreMediaData) return false;
    CMSampleBufferRef sample=nullptr;
    if (!d->samples.video(frame,pts,sample)) return false;
    if (sample) { [renderer enqueueSampleBuffer:sample]; CFRelease(sample); }
    return renderer.status!=AVQueuedSampleBufferRenderingStatusFailed;
}
bool GameDisplay::audio(const PcmBlock& b, int64_t pts) {
    if (!b.valid()) return false;
    if (b.discontinuity) [d->audio flush];
    if (d->audio.status==AVQueuedSampleBufferRenderingStatusFailed) return false;
    if (!d->audio.readyForMoreMediaData) return false;
    CMSampleBufferRef sample=nullptr;
    if (!d->samples.audio(b,pts,sample)) return false;
    [d->audio enqueueSampleBuffer:sample]; CFRelease(sample);
    return true;
}
ControllerState GameDisplay::controller() const {
    ControllerState out;
    if (!focused()) return out;
    auto pad=(GCController.current ?: GCController.controllers.firstObject).extendedGamepad;
    if (!pad) return out;
    out.inputActive=true;
    using B=ControllerState;
    auto button=[&](GCControllerButtonInput* b,uint32_t bit){if(b.pressed)out.buttons|=bit;};
    button(pad.buttonA,B::Cross);button(pad.buttonB,B::Circle);button(pad.buttonX,B::Square);button(pad.buttonY,B::Triangle);
    button(pad.leftShoulder,B::L1);button(pad.rightShoulder,B::R1);
    button(pad.leftThumbstickButton,B::L3);button(pad.rightThumbstickButton,B::R3);
    button(pad.buttonOptions,B::Share);button(pad.buttonMenu,B::Options);button(pad.buttonHome,B::PS);
    if ([pad isKindOfClass:GCDualSenseGamepad.class])
        button(((GCDualSenseGamepad*)pad).touchpadButton,B::Touchpad);
    else if ([pad isKindOfClass:GCDualShockGamepad.class])
        button(((GCDualShockGamepad*)pad).touchpadButton,B::Touchpad);
    button(pad.dpad.left,B::Left);button(pad.dpad.right,B::Right);button(pad.dpad.up,B::Up);button(pad.dpad.down,B::Down);
    auto axis=[](float f){return int16_t(std::lround(std::clamp(f,-1.f,1.f)*32767));};
    out.leftX=axis(pad.leftThumbstick.xAxis.value);out.leftY=axis(-pad.leftThumbstick.yAxis.value);
    out.rightX=axis(pad.rightThumbstick.xAxis.value);out.rightY=axis(-pad.rightThumbstick.yAxis.value);
    out.l2=uint8_t(pad.leftTrigger.value*255);out.r2=uint8_t(pad.rightTrigger.value*255);
    return out;
}
