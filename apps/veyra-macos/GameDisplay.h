#pragma once
#include "veyra/remoteplay/VideoIngress.h"
#include <QString>
#include <memory>

// Annex-B video and signed interleaved PCM share one AVFoundation timebase.
class GameDisplay {
public:
    GameDisplay();
    ~GameDisplay();
    bool visible() const;
    bool focused() const;
    void focus();
    bool rendering() const;
    void setAspectMode(int mode);
    float volume() const;
    void setVolume(float volume);
    QString audioOutputId() const;
    void setAudioOutputId(const QString& deviceId);
    bool disciplineAudioClock(int64_t mediaNow100ns, bool discontinuity); // True when video references were flushed.
    bool video(const veyra::remoteplay::QueuedVideo&, int64_t pts100ns);
    bool audio(const veyra::remoteplay::PcmBlock&, int64_t pts100ns);
    veyra::remoteplay::ControllerState controller() const;
private:
    struct Impl;
    std::unique_ptr<Impl> d;
};
