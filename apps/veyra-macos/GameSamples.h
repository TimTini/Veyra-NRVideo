#pragma once
#include "veyra/remoteplay/VideoIngress.h"
#include <CoreMedia/CoreMedia.h>
#include <memory>

class GameSamples {
public:
    GameSamples();
    ~GameSamples();
    // The caller owns the result. A config-only packet can succeed without an image.
    bool video(const veyra::remoteplay::QueuedVideo&, int64_t pts100ns, CMSampleBufferRef& result);
    bool audio(const veyra::remoteplay::PcmBlock&, int64_t pts100ns, CMSampleBufferRef& result);
private:
    struct Impl;
    std::unique_ptr<Impl> d;
};
