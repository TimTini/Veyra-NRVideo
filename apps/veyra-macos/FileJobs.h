#pragma once
#include "veyra/ui/NetworkAddress.h"
#include "veyra/ui/ScreenshotPath.h"
#include "veyra/ui/ThumbnailProvider.h"
#include <QObject>
#include <QProcess>
#include <QElapsedTimer>
#include <QTemporaryDir>
#include <QUrl>
#include <QRect>
#include <QRectF>
#include <QVariantMap>
#include <QVideoSink>
#include <memory>

class FileJobs : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool paused READ paused NOTIFY changed)
    Q_PROPERTY(double fraction MEMBER fraction NOTIFY changed)
    Q_PROPERTY(int frames MEMBER frames NOTIFY changed)
    Q_PROPERTY(double etaSeconds MEMBER etaSeconds NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QString publishedPath READ publishedPath NOTIFY changed)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
public:
    FileJobs();
    bool busy() const { return running; }
    bool paused() const { return suspended; }
    Q_INVOKABLE bool pause(bool enabled);
    QString status() const { return message; }
    QString publishedPath() const { return publishedOutput; }
    QVariantList tracks() const { return exportTracks; }
    Q_INVOKABLE QString thumbnailId(const QString& path, int generation, double seconds) const { return veyra::ui::ThumbnailProvider::fileId(path, generation, seconds); }
    Q_INVOKABLE void copyText(const QString& text);
    Q_INVOKABLE void playCompletionSound();
    Q_INVOKABLE bool openSponsorLink(const QString& id);
    Q_INVOKABLE QString localPath(const QUrl& url) const { return url.toLocalFile(); }
    Q_INVOKABLE QUrl screenshotUrl(const QUrl& folder) const {
        return QUrl::fromLocalFile(veyra::ui::screenshotPath(folder.toLocalFile()));
    }
    Q_INVOKABLE void inspect(QUrl input, QString format, double from, double until);
    Q_INVOKABLE void inspectPlayback(QUrl input);
    Q_INVOKABLE void inspectDuration(int itemId, QUrl input);
    Q_INVOKABLE bool start(QList<QUrl> files, QUrl directory, QString format, int audio, double from, double until, bool hevc = false, int rateControl = 2, int bitrateMbps = 8, int resolution = 0, QString videoAudio = {}, QString subtitles = {});
    bool single(QString input, QString output, int audio, double from, double until);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE bool saveFrame(QVideoSink* sink, QUrl output, bool flipVertical);
    Q_INVOKABLE QString capturePoster(QVideoSink* sink, bool flipVertical) const;
    Q_INVOKABLE bool saveImage(const QImage& image, QUrl output);
    Q_INVOKABLE bool saveStill(QUrl source, QUrl output);
    Q_INVOKABLE static QVariantMap describe(QUrl url);
    Q_INVOKABLE static QUrl localUrl(const QString& path) { return QUrl::fromLocalFile(path); }
    Q_INVOKABLE static QString networkAddress(const QString& address) { return veyra::ui::normalizedNetworkAddress(address); }
    Q_INVOKABLE static QRect availableScreen(int x, int y);
    Q_INVOKABLE static void setWindowMask(QObject* window, QRectF rect);
    Q_INVOKABLE static void setWindowGeometry(QObject* window, QRect rect);
    Q_INVOKABLE static void restoreZoomAfterFullscreen(QObject* window, QRect rect);
signals:
    void thumbnailSourceChanged(const QString& path);
    void changed();
    void tracksChanged();
    void playbackTracksReady(QUrl input, QVariantMap info);
    void durationReady(int itemId, double seconds);
    void complete(bool success);
private:
    struct Job { QString input, output; int audio; double from,until; bool hevc = false; int rateControl = 2; int bitrateMbps = 8; int resolution = 0; QString videoAudio, subtitles; };
    void next();
    void finish(int exitCode, QProcess::ExitStatus state);
    QList<Job> pending;
    Job current;
    QString message, errors, lastFailure, skippedTracks, publishedOutput;
    QByteArray progress;
    QElapsedTimer clock;
    qint64 durationUs = 0, activeMs = 0;
    int frames = 0;
    double fraction = 0, etaSeconds = 0;
    QVariantList exportTracks;
    QProcess worker;
    QProcess* inspector = nullptr;
    QProcess* playbackInspector = nullptr;
    std::unique_ptr<QTemporaryDir> staging;
    int succeeded = 0, failed = 0;
    bool cancelled = false, running = false;
    bool suspended = false;
};
