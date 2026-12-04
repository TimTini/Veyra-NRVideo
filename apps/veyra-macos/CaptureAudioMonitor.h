#pragma once

#include <QByteArray>
#include <memory>

class CaptureAudioMonitor {
public:
    CaptureAudioMonitor();
    ~CaptureAudioMonitor();
    bool update(const QByteArray& deviceId, float volume, const QByteArray& outputId);
    void stop();

private:
    struct Session;
    std::unique_ptr<Session> session_;
};
