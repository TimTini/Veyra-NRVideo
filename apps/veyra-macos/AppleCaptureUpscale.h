#pragma once

#include <QObject>
#include <memory>

class QVideoSink;
class QCameraFormat;
class QVideoFrame;

class AppleCaptureUpscale final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
public:
    AppleCaptureUpscale();
    ~AppleCaptureUpscale() override;

    Q_INVOKABLE bool supports(const QCameraFormat& format) const;
    bool enabled() const;
    bool active() const;
    void setEnabled(bool enabled);
    QVideoSink* routeTo(QVideoSink* output, bool eligible, bool paused);

signals:
    void enabledChanged();
    void activeChanged();
    void failed(const QString& reason);

private:
    struct Private;
    std::unique_ptr<Private> d;
    void receive(const QVideoFrame& frame);
    void setActive(bool active);
};
