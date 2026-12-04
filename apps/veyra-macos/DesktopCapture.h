#pragma once

#include <QObject>
#include <QVariantList>
#include <memory>

class QVideoFrame;
class QVideoSink;
class QImage;

class DesktopCapture final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList targets READ targets NOTIFY targetsChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
public:
    explicit DesktopCapture(QObject* parent = nullptr);
    ~DesktopCapture() override;
    QVariantList targets() const;
    bool active() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE bool start(const QString& id, QVideoSink* sink, const QVariantMap& options);
    Q_INVOKABLE bool applyCrop(const QVariantMap& options);
    Q_INVOKABLE void stop();

signals:
    void targetsChanged();
    void activeChanged();
    void started();
    void failed(const QString& message);

private:
    friend class DesktopCaptureCallbacks;
    void receive(quint64 request, quint64 cropRevision, const QImage& image, const QVideoFrame& frame);
    void fail(quint64 request, const QString& message);
    struct State;
    std::unique_ptr<State> d;
};
