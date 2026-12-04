#include "CaptureAudioMonitor.h"
#include "AppleCaptureUpscale.h"
#include "CaptureRates.h"
#include "veyra/source/CaptureFrameRate.h"
#include "veyra/source/CaptureRateOptions.h"
#include "FileJobs.h"
#include "veyra/ui/PlaylistModel.h"
#include "veyra/ui/PlaybackPositions.h"
#include "veyra/ui/UiLanguage.h"
#ifdef VEYRA_MAC_REMOTEPLAY
#include "RemoteSession.h"
#endif
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include "veyra/ui/ThumbnailProvider.h"
#include <QQmlContext>
#include <QQmlComponent>
#include <QFileInfo>
#include <QFileOpenEvent>
#include <QStandardPaths>
#include <QDir>
#include <QSettings>
#include <QLockFile>
#include <QTimer>
#include <QPermissions>
#include <QAudioDevice>
#include <QVideoFrameFormat>
#include <QVideoSink>
#include <QMediaCaptureSession>
#include <QCamera>
#include <QPointer>
#include <QScopeGuard>
#include <QVideoFrame>
#include "DesktopCapture.h"
#include <CoreGraphics/CoreGraphics.h>
#include <QElapsedTimer>
#include <atomic>
#include <memory>
#include <cstdio>
#include <csignal>
#include <utility>

#ifdef VEYRA_UI_TEST
int runCaptureUiCheck(QQmlApplicationEngine&, const QString&, const QString&);
int runSharedUiCheck(QQmlApplicationEngine&,const QStringList&);
#ifdef VEYRA_MAC_REMOTEPLAY
int verifyPs5Pairings();
#endif
#endif

namespace {
volatile std::sig_atomic_t interrupted=0;
void markInterrupted(int){ interrupted=1; }
constexpr char usage[] =
    "Veyra [--capture | --screen]\n"
    "Veyra --convert INPUT OUTPUT.{png,jpg,mp4,mkv,wav,flac,m4a} [audio-index [start-seconds [end-seconds]]]\n"
    "Veyra --batch FORMAT OUTPUT_DIRECTORY INPUT...\n";
}

class CaptureAccess : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE void setCapturePreviewSink(QMediaCaptureSession* session, QVideoSink* sink, bool upscaleEligible, bool paused) {
        captureSession = session;
        session->setVideoSink(upscale.routeTo(sink, upscaleEligible, paused));
    }
    QPointer<QMediaCaptureSession> captureSession;
    AppleCaptureUpscale upscale;
    Q_INVOKABLE bool allowScreenCapture() const {
        return CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess();
    }
    Q_INVOKABLE void request(bool audio, int requestId) {
        if (audio) ask(QMicrophonePermission{}, requestId);
        else ask(QCameraPermission{}, requestId);
    }
    Q_INVOKABLE bool monitor(const QAudioDevice& device, float volume, const QString& outputId) {
        return audioMonitor.update(device.id(), volume, outputId.toUtf8());
    }
    Q_INVOKABLE QVariantList discreteRates(const QByteArray& uid, const QCameraFormat& format) const {
        return nativeCaptureRates(uid, format);
    }
    Q_INVOKABLE QVariantMap rateMenu(const QVariantList& rows, const QString& selected, bool showAll) const {
        using namespace veyra::source;
        std::vector<CaptureFormatOption> options;
        for (const auto& row : rows) {
            const auto fields = row.toMap();
            const auto id = fields.value("id").toString();
            const double fps = id.toDouble();
            options.push_back({id.toStdWString(), fields.value("label").toString().toStdWString(),
                               false, false, fps, false, captureCommonFrameRate(fps)});
        }
        size_t hidden = 0;
        QVariantList visible;
        for (const auto& option : captureVisibleFrameRates(options, selected.toStdWString(), showAll, &hidden))
            visible.append(QVariantMap{{"id",QString::fromStdWString(option.id)},{"label",QString::fromStdWString(option.label)}});
        return {{"options", visible}, {"hidden", int(hidden)}};
    }
    Q_INVOKABLE bool setCaptureRate(const QByteArray& uid, const QCameraFormat& format, double fps) {
        return applyCaptureRate(uid, format, fps);
    }
    Q_INVOKABLE bool acceptsRate(const QByteArray& uid, const QCameraFormat& format, double fps) const {
        return supportsCaptureRate(uid,format,fps);
    }
    Q_INVOKABLE bool validRequestedRate(double fps) const {
        return veyra::source::validCaptureFrameRate(fps);
    }
    Q_INVOKABLE QString pixelFormatName(int format) const {
        return QVideoFrameFormat::pixelFormatToString(static_cast<QVideoFrameFormat::PixelFormat>(format));
    }
    Q_INVOKABLE void confirmCaptureFormat(QVideoSink* sink, QSize expected) {
        disconnect(formatCheck);
        if (!sink) return;
        formatCheck = connect(sink, &QVideoSink::videoFrameChanged, this, [this,expected](const QVideoFrame& frame) {
            if (!frame.isValid() || frame.size() != expected) return;
            disconnect(formatCheck);
            emit captureFormatConfirmed();
        });
    }
    Q_INVOKABLE void stopMonitor() { audioMonitor.stop(); }
    Q_INVOKABLE void measurePreview(QVideoSink* sink) {
        disconnect(previewConnection);
        previewFrames.reset();
        if (!sink) return;
        previewFrames = std::make_shared<std::atomic<int>>(0);
        previewClock.start();
        previewConnection = connect(sink, &QVideoSink::videoFrameChanged, sink,
            [frames=previewFrames](const QVideoFrame& frame) {
                if (frame.isValid()) frames->fetch_add(1, std::memory_order_relaxed);
            }, Qt::DirectConnection);
    }
    Q_INVOKABLE double samplePreviewFps() {
        if (!previewFrames) return 0;
        const auto elapsed = previewClock.restart();
        const int count = previewFrames->exchange(0, std::memory_order_relaxed);
        return elapsed > 0 ? count * 1000.0 / elapsed : 0;
    }
signals:
    void result(bool audio, bool granted, int requestId);
    void captureFormatConfirmed();
private:
    CaptureAudioMonitor audioMonitor;
    QMetaObject::Connection formatCheck;
    QMetaObject::Connection previewConnection;
    QElapsedTimer previewClock;
    std::shared_ptr<std::atomic<int>> previewFrames;
    template<class T> void ask(T permission, int requestId) {
        const bool audio = std::is_same_v<T, QMicrophonePermission>;
        if (qApp->checkPermission(permission) == Qt::PermissionStatus::Undetermined)
            qApp->requestPermission(permission, this, [this,audio,requestId](const QPermission& p) {
                emit result(audio, p.status() == Qt::PermissionStatus::Granted, requestId);
            });
        else emit result(audio, qApp->checkPermission(permission) == Qt::PermissionStatus::Granted, requestId);
    }
};
class Preferences final : public QObject {
    Q_OBJECT
public:
    explicit Preferences(const QString& path) : settings(path, QSettings::IniFormat) {}
    Q_INVOKABLE QVariantMap values() const { return settings.value("appearance").toMap(); }
    Q_INVOKABLE double playbackPosition(const QString& path) const {
        return settings.value("positions").toMap().value(path).toMap().value("at").toDouble();
    }
    Q_INVOKABLE void rememberPosition(const QString& path, double at, double duration) {
        auto positions = settings.value("positions").toMap();
        veyra::ui::updatePlaybackPosition(positions, path, at, duration);
        settings.setValue("positions", positions);
    }
    Q_INVOKABLE void save(const QVariantMap& values) { settings.setValue("appearance", values); }
    Q_INVOKABLE QVariantMap capture() const { return settings.value("capture").toMap(); }
    Q_INVOKABLE void saveCapture(const QVariantMap& values) { settings.setValue("capture", values); }
    Q_INVOKABLE QString resolveLanguage(const QString& value) const { return veyra::ui::i18n::resolve(value); }
private:
    QSettings settings;
};
class MediaApplication final : public QGuiApplication {
public:
    using QGuiApplication::QGuiApplication;
    QList<QUrl> pending;
    QObject* mediaBackend = nullptr;
    void open(const QUrl& url) {
        if (!mediaBackend) pending.append(url);
        else QMetaObject::invokeMethod(mediaBackend, "openExternalMedia", Q_ARG(QVariant, QVariant(url)));
    }
protected:
    bool event(QEvent* e) override {
        if (e->type() != QEvent::FileOpen) return QGuiApplication::event(e);
        open(static_cast<QFileOpenEvent*>(e)->url());
        return true;
    }
};
int main(int argc, char** argv) {
    const QByteArray action=argc>1?QByteArray(argv[1]):QByteArray();
    if (action=="--help"){fputs(usage,stdout);return 0;}
#if defined(VEYRA_UI_TEST) && defined(VEYRA_MAC_REMOTEPLAY)
    if (action=="--check-ps5-keychain") {
        QGuiApplication app(argc, argv);
        return verifyPs5Pairings();
    }
#endif
    if (action=="--convert" || action=="--batch") {
        QCoreApplication app(argc, argv);
        auto args = app.arguments();
        if ((action=="--convert" && (args.size()<4||args.size()>7)) || (action=="--batch"&&args.size()<5)) {
            fputs(usage,stderr);
            return 2;
        }
        FileJobs jobs;
        QObject::connect(&jobs, &FileJobs::complete, &app, [&](bool ok) {
            fprintf(stderr,"%s\n",qPrintable(jobs.status())); app.exit(ok ? 0 : 1);
        });
        QTimer stop;
        std::signal(SIGINT,markInterrupted);std::signal(SIGTERM,markInterrupted);
        QObject::connect(&stop,&QTimer::timeout,&jobs,[&]{if(interrupted) jobs.cancel();});
        stop.start(25);
        if(action=="--batch"){
            QList<QUrl> files;
            for(const auto& file:args.mid(4))files.append(QUrl::fromLocalFile(QFileInfo(file).absoluteFilePath()));
            if(!jobs.start(files,QUrl::fromLocalFile(QFileInfo(args[3]).absoluteFilePath()),args[2],-1,0,0))return 2;
        }else{
            bool valid=true;
            int stream=args.size()>=5?args[4].toInt(&valid):-1;
            if(!valid||stream < -1)return 2;
            double from=args.size()>5?args[5].toDouble(&valid):0;
            if(!valid)return 2;
            double until=args.size()>6?args[6].toDouble(&valid):0;
            if(!valid)return 2;
            jobs.single(QFileInfo(args[2]).absoluteFilePath(), QFileInfo(args[3]).absoluteFilePath(), stream,from,until);
        }
        return app.exec();
    }
    // Default to native camera preview on macOS. The live audio monitor uses
    // AVFoundation separately from Qt Multimedia.
    if (qgetenv("QT_MEDIA_BACKEND").isEmpty())
        qputenv("QT_MEDIA_BACKEND", "darwin");
    MediaApplication app(argc, argv);
    app.setApplicationName("Veyra");
    app.setApplicationVersion(VEYRA_VERSION);
    FileJobs jobs;
    auto data = (action == "--ui-smoke" || action == "--check-capture") && argc == 5
        ? QFileInfo(app.arguments()[4]).absoluteFilePath()
        : QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
#ifdef VEYRA_UI_TEST
    if (const auto fixture = qEnvironmentVariable("VEYRA_TEST_PROFILE"); !fixture.isEmpty())
        data = QFileInfo(fixture).absoluteFilePath();
#endif
    if (!QDir().mkpath(data)) qWarning() << "Could not create playlist directory";
    veyra::ui::PlaylistModel playlist(QDir(data).filePath("playlist.json"));
    CaptureAccess access;
    DesktopCapture desktopCapture;
#ifdef VEYRA_MAC_REMOTEPLAY
    RemoteSession remote;
#endif
    std::unique_ptr<QObject> backend;
    Preferences prefs(QDir(data).filePath("preferences.ini"));
    QQmlApplicationEngine engine;
    auto* thumbnails = new veyra::ui::ThumbnailProvider;
    engine.addImageProvider("veyra-thumb", thumbnails);
    QObject::connect(&jobs, &FileJobs::thumbnailSourceChanged, thumbnails, &veyra::ui::ThumbnailProvider::setSource);
    const auto language=veyra::ui::i18n::resolve(prefs.values().value("language").toString());
    const QDir bundle(QCoreApplication::applicationDirPath());
    const QFileInfo licenses(bundle.filePath("../Resources/licenses"));
    engine.rootContext()->setContextProperty("macDataPath", data);
    engine.rootContext()->setContextProperty("macDataUrl", QUrl::fromLocalFile(data));
    engine.rootContext()->setContextProperty("macLicensesUrl", licenses.isDir() ? QUrl::fromLocalFile(licenses.canonicalFilePath()) : QUrl());
    engine.rootContext()->setContextProperty("macPicturesUrl", QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::PicturesLocation)));
    engine.rootContext()->setContextProperty("macRuntimeInfo", QSysInfo::prettyProductName() + " · " + QSysInfo::currentCpuArchitecture() + "\nQt " + qVersion());
    engine.rootContext()->setContextProperty("macPreferences", &prefs);
    QObject::connect(&engine, &QQmlEngine::uiLanguageChanged, &engine, [&] {
        veyra::ui::i18n::apply(engine.uiLanguage());
        engine.retranslate();
    });

    veyra::ui::i18n::apply(language);
    engine.setUiLanguage(language);
#ifdef VEYRA_MAC_REMOTEPLAY
    engine.rootContext()->setContextProperty("remotePlay",&remote);
#else
    engine.rootContext()->setContextProperty("remotePlay",QVariant::fromValue<QObject*>(nullptr));
#endif
    engine.rootContext()->setContextProperty("fileJobs", &jobs);
    engine.rootContext()->setContextProperty("playlistModel", &playlist);
    engine.rootContext()->setContextProperty("captureAccess", &access);
    engine.rootContext()->setContextProperty("appleCaptureUpscale", &access.upscale);
    engine.rootContext()->setContextProperty("macDesktopCapture", &desktopCapture);
    engine.rootContext()->setContextProperty("vyPortableVideo", true);
#ifdef VEYRA_UI_TEST
    if(action=="--ui-smoke") engine.rootContext()->setContextProperty("vySilentFixture", true);
    if ((action == "--ui-smoke" && !qEnvironmentVariableIsSet("VEYRA_TEST_GAME_FOCUS")) ||
        qEnvironmentVariableIsSet("VEYRA_TEST_EXPECT_SOURCE"))
        engine.rootContext()->setContextProperty("vyTestMediaPlayback", true);
#endif
    engine.rootContext()->setContextProperty("veyraVersion", QCoreApplication::applicationVersion());
    QQmlComponent component(&engine, QUrl("qrc:/mac/MacBackend.qml"));
    backend.reset(component.create());
    if (!backend) { qCritical().noquote() << component.errorString(); return 1; }
    engine.rootContext()->setContextProperty("veyra", backend.get());
    engine.load(QUrl("qrc:/ui/Veyra/Main.qml"));
    const auto stopCameraBeforeWindow = qScopeGuard([&access] {
        if (access.captureSession && access.captureSession->camera()) access.captureSession->camera()->stop();
    });
    QObject::connect(&app, &QCoreApplication::aboutToQuit, backend.get(), [&backend] {
        QMetaObject::invokeMethod(backend.get(), "savePosition");
    });
#ifdef VEYRA_UI_TEST
    app.mediaBackend = backend.get();
    if(action=="--check-capture" && (argc==3 || argc==5))
        return runCaptureUiCheck(engine, app.arguments()[2], argc==5 ? app.arguments()[3] : QString{});
    if(action=="--ui-smoke") return runSharedUiCheck(engine,app.arguments());
#endif
    app.mediaBackend = backend.get();
    const bool hasStartupFile = !app.pending.isEmpty();
    for (const auto& pending : std::exchange(app.pending, {})) app.open(pending);
    QLockFile primary(QDir(data).filePath("capture-startup.lock"));
    primary.setStaleLockTime(0);
    const bool allowCapture = primary.tryLock(0);
    if (argc == 1 && !hasStartupFile && prefs.values().value("autoResume").toBool()) {
        QTimer::singleShot(0, backend.get(), [&backend, allowCapture] {
            if (!backend->property("hasSource").toBool())
                QMetaObject::invokeMethod(backend.get(), "autoResumeLastSource", Q_ARG(QVariant, QVariant(allowCapture)));
        });
    }
    if (action == "--capture" && !engine.rootObjects().isEmpty())
        QMetaObject::invokeMethod(backend.get(), "openCaptureDialog");
    if (action == "--screen" && !engine.rootObjects().isEmpty())
        QMetaObject::invokeMethod(backend.get(), "openScreenCaptureDialog");
    if (!engine.rootObjects().isEmpty() && argc == 2 && !action.startsWith("-")) {
        const QUrl source=QUrl::fromLocalFile(QFileInfo(app.arguments()[1]).absoluteFilePath());
        app.open(source);
    }
#ifdef VEYRA_UI_TEST
    if (const auto expected = qEnvironmentVariable("VEYRA_TEST_EXPECT_SOURCE"); !expected.isEmpty()) {
        QTimer::singleShot(1200, backend.get(), [&, expected] {
            const auto media = backend->property("sourceUrl").toUrl();
            const double position = backend->property("position").toDouble();
            qInfo() << "Startup check" << media.fileName() << "position" << position;
            app.exit(media.toLocalFile() == QFileInfo(expected).absoluteFilePath() &&
                     position >= qEnvironmentVariableIntValue("VEYRA_TEST_MIN_POSITION") ? 0 : 1);
        });
    }
#endif
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}
#include "main.moc"
