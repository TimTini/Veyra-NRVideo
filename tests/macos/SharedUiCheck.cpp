#include <QCoreApplication>
#include <cmath>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QImageReader>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>
#include <QTest>
#include <QSettings>
#include <QFileOpenEvent>
#include <QSignalSpy>
#include <QProcess>
#include <QPointer>
#include <QMediaPlayer>
#include <QCamera>
#include <QMediaCaptureSession>
#include <QQuickItemGrabResult>
#include <QVideoSink>
#include <QVideoFrame>
#ifdef VEYRA_MAC_REMOTEPLAY
#include "../../apps/veyra-macos/GameDisplay.h"
#endif

QVideoFrame appleUpscaleTestPattern(QVideoSink* input);

// Same bundle, context and QML entry as a normal launch. File pickers are
// bypassed with private fixture paths; the shared Export button starts jobs.
int runSharedUiCheck(QQmlApplicationEngine& engine,const QStringList& args) {
    if (args.size()!=5 || engine.rootObjects().isEmpty()) return 2;
    auto* window=qobject_cast<QQuickWindow*>(engine.rootObjects().front());
    if(!window)return 2;
    auto* context=engine.rootContext();
    const QUrl png=QUrl::fromLocalFile(QFileInfo(args[2]).absoluteFilePath());
    const QUrl media=QUrl::fromLocalFile(QFileInfo(args[3]).absoluteFilePath());
    const QDir output(QFileInfo(args[4]).absoluteFilePath());
    if(!QFileInfo::exists(png.toLocalFile())||!QFileInfo::exists(media.toLocalFile())||!output.exists())return 2;
    context->setContextProperty("smokePng",png);
    context->setContextProperty("smokeMedia",media);
    context->setContextProperty("smokeOutput",QUrl::fromLocalFile(output.absolutePath()));
    auto* page=window->findChild<QQuickItem*>("export-page");
    auto* host=window->findChild<QQuickItem*>("videoHost");
    auto* start=window->findChild<QQuickItem*>("export-start");
    if(!page||!host||!start||!window->findChild<QQuickItem*>("home-wordmark")||
       !window->property("proPage").value<QObject*>()||window->property("nodePage").value<QObject*>()||
       !window->property("settingsPage").value<QObject*>()) {
        qCritical()<<"Expected Home, Pro Mode, Export and Settings with Node Mode unloaded";
        return 1;
    }
    auto evaluate=[&](const QString& script) {
        QQmlExpression expression(context,window,script);
        auto value=expression.evaluate();
        if(expression.hasError()){qCritical()<<expression.error();QCoreApplication::exit(1);}
        return value;
    };
    const auto present=[&](const QString& name) { return QFileInfo(output.filePath(name)).size()>0; };
    const QString pngOut=QFileInfo(args[2]).completeBaseName()+"_veyra.png";
    const QString mediaOut=QFileInfo(args[3]).completeBaseName()+"_veyra";
    if(present(pngOut)||present(mediaOut+".mp4")||present(mediaOut+".wav"))return 2;
    auto click = [&](QQuickItem* item) {
        const auto point = item->mapToScene(item->boundingRect().center());
        QTest::mouseClick(window, Qt::LeftButton, {}, point.toPoint());
    };
    const auto findItem = [](auto&& self, QQuickItem* item, const QString& name) -> QQuickItem* {
        if (item->objectName() == name) return item;
        for (auto* child : item->childItems())
            if (auto* match = self(self, child, name)) return match;
        return nullptr;
    };
    const auto find = [&](const char* name) {
        return findItem(findItem, window->contentItem(), QString::fromLatin1(name));
    };
    int step=-8;
    std::unique_ptr<QQuickWindow> screenFixture;
    QSize uncroppedScreenSize;
    QSignalSpy sounds(context->contextProperty("veyra").value<QObject*>(), SIGNAL(completionSoundRequested()));
    QSignalSpy notices(context->contextProperty("veyra").value<QObject*>(), SIGNAL(notice(QString,bool)));
    int positionCheck=0;
    bool sawExportEstimate=false;
    QElapsedTimer deadline;deadline.start();
    QTimer timer;timer.start(90);
    QObject::connect(&timer,&QTimer::timeout,window,[&]{
        if(deadline.elapsed()>20000){qCritical()<<"UI check timeout at step"<<step;QCoreApplication::exit(1);return;}
        if (step == -8) {
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SUBTITLE_CONTROLS")) {
                timer.stop();
                evaluate("veyra.reducedMotion=true; endIntro(); goPage('pro'); proPage.openTestMenu('subtitle')");
                auto* menu=window->findChild<QObject*>("pro-subtitle-menu");
                if (!menu) { qCritical()<<"Subtitle menu unavailable"; QCoreApplication::exit(1); return; }
                QQmlExpression items(qmlContext(menu),menu,
                    "items.some(x => x.track === -1) && !items.some(x => ['gamesub','dlg','load','translation'].includes(x.act))");
                if (!items.evaluate().toBool() || items.hasError() || find("pro-meters-compact")) {
                    qCritical()<<"Windows-only controls present in macOS Pro view"; QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified native subtitle track menu and absence of Windows-only controls";
                QCoreApplication::quit(); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PRO_CONTROLS")) {
                timer.stop();
                window->resize(1280, 800);
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.setPreference('language','en');"
                         "goPage('pro'); veyra.openSource(smokeMedia)");
                auto* quality = find("pro-tab-quality");
                auto* display = find("pro-tab-display");
                if (!quality || !display || find("pro-tab-fg") || find("pro-tab-color")) {
                    qCritical()<<"Unexpected macOS Pro tabs"; QCoreApplication::exit(1); return;
                }
                click(quality);
                if (find("pro-capture-resolution") || !QTest::qWaitFor([&] { return evaluate("veyra.proPreviewFps>0").toBool(); },4500)) {
                    qCritical()<<"Unexpected Mac Quality controls or missing preview"; QCoreApplication::exit(1); return;
                }
                window->grabWindow().save(output.filePath("pro-quality.png"));
                click(display);
                QTest::qWait(120); // Allow the inspector layout to settle before pointer input.
                auto* rotate = find("pro-display-rotate");
                auto* flip = find("pro-display-flip-vertical");
                auto* crop = find("display-view-zoom");
                if (!rotate || !rotate->isVisible() || !flip || !flip->isVisible() || flip->isEnabled() || !crop || !crop->isVisible()) {
                    qCritical()<<"Unexpected Display controls for file preview"; QCoreApplication::exit(1); return;
                }
                if (rotate->mapToScene({0, 0}).y() - display->mapToScene({0, display->height()}).y() > 100) {
                    qCritical()<<"Hidden Quality controls displaced the Display panel"; QCoreApplication::exit(1); return;
                }
                click(rotate);
                if (!evaluate("veyra.previewRotation===90 && veyra.sideways").toBool()) {
                    qCritical()<<"Display rotation did not rotate the preview"<<evaluate("veyra.previewRotation")
                               <<rotate->mapToScene(rotate->boundingRect().center())<<rotate->isEnabled();
                    QCoreApplication::exit(1); return;
                }
                window->grabWindow().save(output.filePath("pro-display.png"));
                qInfo()<<"Mac Quality and Display controls verified";
                QCoreApplication::quit(); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PRO_METERS")) {
                timer.stop();
                window->resize(1280, 800);
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.setPreference('language','en');"
                         "goPage('pro'); veyra.openSource(smokeMedia)");
                auto* meters = find("mac-pro-meters");
                auto* video = find("videoArea");
                auto* signal = find("mac-pro-signal");
                auto* stages = find("mac-pro-gpu-stages");
                auto* pacing = find("mac-pro-frame-pacing");
                if (!meters || !video || !signal || !stages || !pacing ||
                    !QTest::qWaitFor([&] {
                        const auto fps = evaluate("veyra.proPreviewFps").toDouble();
                        return meters->isVisible() && fps >= 25 && fps <= 35;
                    }, 4500)) {
                    qCritical()<<"Mac Pro meters did not show measured FPS from the 30 FPS fixture";
                    QCoreApplication::exit(1); return;
                }
                const auto belowPreview = meters->mapToScene({0, 0}).y() >
                    video->mapToScene({0, video->height()}).y();
                auto* input = find("mac-pro-signal-input");
                auto* fps = find("mac-pro-preview-fps");
                auto* gpu = find("mac-pro-gpu-enhancement");
                if (!belowPreview || !signal->isVisible() || !stages->isVisible() || !pacing->isVisible() ||
                    !(signal->x() < stages->x() && stages->x() < pacing->x()) ||
                    !input || input->property("text").toString() != QStringLiteral("320×180") ||
                    !fps || !fps->property("text").toString().endsWith(QStringLiteral(" fps")) ||
                    !gpu || gpu->property("text").toString() != QStringLiteral("Not applicable")) {
                    qCritical()<<"Unexpected Mac Pro meters"<<belowPreview
                               <<signal->isVisible()<<stages->isVisible()<<pacing->isVisible()
                               <<signal->x()<<stages->x()<<pacing->x()
                               <<(input ? input->property("text") : QVariant{})
                               <<(fps ? fps->property("text") : QVariant{})
                               <<(gpu ? gpu->property("text") : QVariant{});
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Mac Pro meters below preview"<<input->property("text").toString()
                       <<fps->property("text").toString()<<gpu->property("text").toString();
                window->grabWindow().save(output.filePath("pro-meters.png"));
                evaluate("veyra.togglePlayPause()");
                if (!QTest::qWaitFor([&] { return fps->property("text").toString() == QStringLiteral("—"); }, 1000)) {
                    qCritical()<<"Mac Pro meters still show stale FPS after playback pauses";
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Mac Pro preview FPS clears on pause";
                QCoreApplication::quit(); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SCREENSHOT_ONLY")) {
                timer.stop();
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.openSource(smokePng);"
                         "veyra.setPreference('screenshotFolder',smokeOutput.toString() + '/shots')");
                const bool useShortcut = window->isActive();
                if (useShortcut) QTest::keyClick(window, Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
                else evaluate("veyra.takeScreenshot()");
                const QDir shots(output.filePath("shots"));
                const auto files = shots.entryList({"veyra-*.png"}, QDir::Files);
                if (files.size() != 1 || QImage(shots.filePath(files.front())) != QImage(png.toLocalFile())) {
                    qCritical()<<"Quick screenshot did not save the original image"<<notices;
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Quick screenshot saved an identical PNG to the configured folder, keyboard:"<<useShortcut;
                auto* player = context->contextProperty("veyra").value<QObject*>()->findChild<QMediaPlayer*>();
                evaluate("veyra.openSource(smokeMedia)");
                if (!QTest::qWaitFor([&] { return player && player->videoSink()
                        && player->videoSink()->videoFrame().isValid(); }, 5000)) {
                    qCritical()<<"Screenshot fixture did not decode a video frame";
                    QCoreApplication::exit(1); return;
                }
                const auto size = player->videoSink()->videoFrame().size();
                if (useShortcut) QTest::keyClick(window, Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
                else evaluate("veyra.takeScreenshot()");
                const auto captures = shots.entryList({"veyra-*.png"}, QDir::Files, QDir::Name);
                if (captures.size() != 2 || QImage(shots.filePath(captures.back())).size() != size) {
                    qCritical()<<"Quick screenshot did not save the decoded video frame"<<notices;
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Quick screenshot saved a decoded video frame at"<<size<<", keyboard:"<<useShortcut;
                QCoreApplication::quit(); return;
            }
            const bool gameFocus=qEnvironmentVariableIsSet("VEYRA_TEST_GAME_FOCUS");
            if (gameFocus || qEnvironmentVariableIsSet("VEYRA_TEST_EXPORT_VIDEO_ONLY")) {
                timer.stop();
                if (gameFocus) {
                    evaluate("veyra.reducedMotion=true; endIntro(); goPage('home')");
                    const auto find = [](auto&& self, QQuickItem* item, const QString& name, const QString& textPrefix) -> QQuickItem* {
                        if (item->objectName() == name && item->isVisible()
                            && item->property("text").toString().startsWith(textPrefix)) return item;
                        for (auto* child : item->childItems())
                            if (auto* match = self(self, child, name, textPrefix)) return match;
                        return nullptr;
                    };
                    const auto visible = [&](const char* name, const QString& textPrefix = {}) {
                        return find(find, window->contentItem(), name, textPrefix);
                    };
                    if (!QTest::qWaitFor([&] { return visible("home-source-capture") && visible("home-source-ps5"); }, 3500)
                        || visible("home-source-file") || visible("home-playlist") || visible("home-network")) {
                        qCritical()<<"Game home did not expose capture and PS5 alone among media and game sources";
                        QCoreApplication::exit(1); return;
                    }
                    for (const auto& [card, dialog] : {std::pair{"home-source-ps5", "ps5"},
                                                      std::pair{"home-source-capture", "capture"}}) {
                        click(visible(card));
                        if (!QTest::qWaitFor([&] { return evaluate("dialogs.dialog").toString() == dialog; }, 2500)) {
                            qCritical()<<"Could not open game source dialog"<<dialog;
                            QCoreApplication::exit(1); return;
                        }
                        if (QLatin1String(dialog) == "ps5" && evaluate("remotePlay.detailedControllerInput").toBool()) {
                            if (!QTest::qWaitFor([&] { return visible("ps5-touchpad-press-only") && visible("ps5-gyro-calibrate"); }, 2500)
                                || visible("ps5-gyro-calibrate")->isEnabled()
                                || !evaluate("veyra.setPreference('ps5TouchpadPressOnly', true); remotePlay.touchpadPressOnly").toBool()
                                || !evaluate("veyra.setPreference('ps5TouchpadPressOnly', false); !remotePlay.touchpadPressOnly").toBool()) {
                                qCritical()<<"Mac PS5 controller controls did not match the idle session or settings";
                                QCoreApplication::exit(1); return;
                            }
                            qInfo()<<"Verified Mac PS5 controller settings bind to the session and gate calibration";
                        }
                        if (QLatin1String(dialog) == "ps5") {
                            auto* aspect = visible("ps5-display-aspect");
                            if (!aspect || !evaluate("const hdmi = veyra.aspectMode; veyra.setPreference('ps5AspectMode', 3);"
                                                     "remotePlay.aspectMode === 3 && veyra.aspectMode === hdmi").toBool()) {
                                qCritical()<<"PS5 aspect setting did not reach the session independently of HDMI";
                                QCoreApplication::exit(1); return;
                            }
                            qInfo()<<"Verified PS5 aspect settings bind independently of HDMI";
                        }
                        if (QLatin1String(dialog) == "capture" && evaluate("remotePlay.detailedControllerInput").toBool()) {
                            if (!QTest::qWaitFor([&] { return visible("capture-ps5-control"); }, 2500)
                                || !evaluate("veyra.ps5ControlSet('enabled', true); veyra.ps5Control.enabled && !remotePlay.active").toBool()
                                || !evaluate("veyra.ps5ControlSet('enabled', false); !veyra.ps5Control.enabled && !remotePlay.active").toBool()) {
                                qCritical()<<"Mac HDMI controller controls must wait for a live capture source";
                                QCoreApplication::exit(1); return;
                            }
                            qInfo()<<"Verified shared HDMI controller controls wait for a live capture source";
                        }
                        const bool fixtureDiscovery = qEnvironmentVariableIsSet("VEYRA_TEST_PS5_DISCOVERY_FIXTURE");
                        const bool liveDiscovery = qEnvironmentVariableIsSet("VEYRA_TEST_PS5_DISCOVERY_LAN");
                        if (QLatin1String(dialog) == "ps5" && (fixtureDiscovery || liveDiscovery)) {
                            if (!QTest::qWaitFor([&] { return visible("ps5-scan"); }, 2500)) {
                                qCritical()<<"Missing PS5 scan button";
                                QCoreApplication::exit(1); return;
                            }
                            click(visible("ps5-scan"));
                            if (!evaluate("remotePlay.scanning").toBool() || visible("ps5-scan")->isEnabled()
                                || !QTest::qWaitFor([&] { return !evaluate("remotePlay.scanning").toBool(); }, 10000)) {
                                qCritical()<<"PS5 scan did not complete"; QCoreApplication::exit(1); return;
                            }
                            if (liveDiscovery) {
                                const int consoles = evaluate("remotePlay.consoles.length").toInt();
                                const bool paired = evaluate("remotePlay.consoles.some(c => remotePlay.savedConsoles.some(p => p.id === c.id))").toBool();
                                qInfo()<<"LAN PS5 results"<<consoles<<"saved match"<<paired;
                                QCoreApplication::exit(consoles > 0 && !evaluate("remotePlay.active").toBool() ? 0 : 1);
                                return;
                            }
                            if (!evaluate("remotePlay.consoles.some(c => c.id === '127.0.0.1' && c.label.includes('standby'))").toBool()
                                || !QTest::qWaitFor([&] { return visible("ps5-discovered"); }, 2500)) {
                                qCritical()<<"PS5 scan did not return the standby fixture"<<evaluate("remotePlay.discoveryStatus");
                                QCoreApplication::exit(1); return;
                            }
                            click(visible("ps5-discovered"));
                            const auto fixtureLabel = [&] { return visible("vmenu-option-label", "127.0.0.1"); };
                            if (!QTest::qWaitFor([&] { return fixtureLabel(); }, 2500)) {
                                qCritical()<<"PS5 results menu did not open";
                                QCoreApplication::exit(1); return;
                            }
                            click(fixtureLabel());
                            if (!QTest::qWaitFor([&] {
                                    return evaluate("veyra.psHostDraft === '127.0.0.1' && !remotePlay.active").toBool();
                                }, 2500)) {
                                qCritical()<<"Discovery must fill the address without opening a session";
                                QCoreApplication::exit(1); return;
                            }
                            qInfo()<<"Verified PS5 LAN discovery and selected the standby fixture without pairing";
                        }
                        evaluate("dialogs.close()");
                        QTest::qWait(350);
                    }
                    QFileOpenEvent open(media);
                    QCoreApplication::sendEvent(qApp, &open);
                    if (!evaluate("veyra.openFileDialog(); veyra.openNetworkDialog(); veyra.openDroppedUrls([smokeMedia]);"
                                  "!veyra.hasSource && !veyra.activeDialog && veyra.playlist.count===0").toBool()) {
                        qCritical()<<"A standalone media entry still opened a source";
                        QCoreApplication::exit(1); return;
                    }
                    qInfo()<<"Verified game home retains Capture and PS5, with standalone media disabled";
                    evaluate("goPage('set')");
                    if (!QTest::qWaitFor([&] { return visible("settings-tab-ps5"); }, 3500)) {
                        qCritical()<<"Settings did not expose PS5";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("settings-tab-ps5"));
                    const auto pick = [&](const char* control, const QString& value) {
                        auto* item = visible(control);
                        return item && QMetaObject::invokeMethod(item, "picked", Q_ARG(QString, value));
                    };
                    if (!pick("set-ps5-quality", "1") || !pick("set-ps5-bitrate", "4") ||
                        !pick("set-ps5-codec", "1") ||
                        !evaluate("const p = macPreferences.values(); p.psQuality === 1 && p.psBitrate === 4 && p.psCodec === 1").toBool()
                        || !visible("set-ps5-pairing")) {
                        qCritical()<<"PS5 Settings did not persist the chosen format";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("set-ps5-pairing"));
                    if (!QTest::qWaitFor([&] { return visible("ps5-dialog"); }, 2500)) {
                        qCritical()<<"PS5 Settings could not open the pairing dialog";
                        QCoreApplication::exit(1); return;
                    }
                    auto* psDialog = visible("ps5-dialog");
                    QQmlExpression format(qmlContext(psDialog), psDialog,
                        "quality.id + ',' + bitrate.mbps + ',' + codec.id + ',' + codecs.length");
                    if (format.evaluate().toString() != "1,30,1,2") {
                        qCritical()<<"The pairing dialog did not pick up the saved SDR format";
                        QCoreApplication::exit(1); return;
                    }
                    evaluate("dialogs.close()");
                    qInfo()<<"Verified shared PS5 format settings persist and load in the macOS pairing dialog";
                    evaluate("goPage('pro')");
                    if (!QTest::qWaitFor([&] { return visible("pro-tab-display"); }, 3500)) {
                        qCritical()<<"Mac Pro Mode did not expose the Display tab";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("pro-tab-display"));
                    if (!QTest::qWaitFor([&] { return visible("display-aspect"); }, 3500)
                        || visible("display-aspect")->isEnabled()
                        || visible("display-compare")) {
                        qCritical()<<"Mac Pro Display controls did not match the idle HDMI capability";
                        QCoreApplication::exit(1); return;
                    }
                    auto* aspect = visible("display-aspect");
                    if (QQmlExpression(qmlContext(aspect), aspect, "options.map(i => i.id).join(',')")
                            .evaluate().toString() != "0,2,3") {
                        qCritical()<<"Unexpected HDMI aspect options";
                        QCoreApplication::exit(1); return;
                    }
                    const int ps5Aspect = evaluate("remotePlay.aspectMode").toInt();
                    for (const auto mode : {2, 3, 0}) {
                        if (!QMetaObject::invokeMethod(aspect, "picked", Q_ARG(QString, QString::number(mode))) ||
                            evaluate("macPreferences.values().aspectMode").toInt() != mode ||
                            evaluate("remotePlay.aspectMode").toInt() != ps5Aspect) {
                            qCritical()<<"HDMI aspect choice did not persist independently of PS5"<<mode;
                            QCoreApplication::exit(1); return;
                        }
                    }
                    qInfo()<<"Verified HDMI Fit, Fill/Crop and Stretch settings and idle gating";
                    auto* sourceButton = visible("pro-source-button");
                    if (!sourceButton) { qCritical()<<"Missing Pro source button"; QCoreApplication::exit(1); return; }
                    auto* menu = window->findChild<QObject*>("pro-source-menu");
                    click(sourceButton);
                    if (!menu || !QTest::qWaitFor([&] { return menu->property("visible").toBool()
                                                        && menu->property("parent").value<QQuickItem*>(); }, 2500) ||
                        QQmlExpression(qmlContext(menu), menu, "items.filter(i => i.act).map(i => i.act).sort().join(',')")
                            .evaluate().toString() != "capture,ps5,screen") {
                        qCritical()<<"Pro source menu did not expose Capture and PS5";
                        QCoreApplication::exit(1); return;
                    }
                    const auto captureLabel = QQmlExpression(qmlContext(menu), menu, "items.find(i => i.act === 'capture').label")
                        .evaluate().toString();
                    if (captureLabel.isEmpty() || !QTest::qWaitFor([&] { return visible("vmenu-option-label", captureLabel); }, 2500)) {
                        qCritical()<<"Pro capture menu item did not appear";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("vmenu-option-label", captureLabel));
                    if (!QTest::qWaitFor([&] { return evaluate("dialogs.dialog === 'capture' && shownPage === 'pro'").toBool(); }, 2500)) {
                        qCritical()<<"Pro source menu could not open capture settings in place";
                        QCoreApplication::exit(1); return;
                    }
                    evaluate("dialogs.close()");
                    QTest::qWait(350);
                    evaluate("veyra.openSource(smokePng); veyra.setPreference('screenshotFolder', smokeOutput.toString() + '/shots')");
                    if (!QTest::qWaitFor([&] { return evaluate("veyra.previewAspect > 0").toBool() &&
                                                       visible("pro-rotate") && visible("pro-screenshot"); }, 2500)) {
                        qCritical()<<"Pro video controls were not ready";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("pro-rotate"));
                    click(visible("pro-screenshot"));
                    const QDir proShots(output.filePath("shots"));
                    const auto frames = proShots.entryList({"veyra-*.png"}, QDir::Files);
                    if (evaluate("veyra.previewRotation").toInt() != 90 || frames.size() != 1 ||
                        QImage(proShots.filePath(frames.front())) != QImage(png.toLocalFile())) {
                        qCritical()<<"Pro rotate or screenshot did not match the still fixture";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("pro-tab-audio"));
                    if (!QTest::qWaitFor([&] { return visible("pro-mute") && visible("audio-device"); }, 2500)) {
                        qCritical()<<"Pro audio controls were not ready";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("pro-mute"));
                    if (!evaluate("veyra.muted && remotePlay.volume === 0").toBool()) {
                        qCritical()<<"Pro mute did not reach the audio backend";
                        QCoreApplication::exit(1); return;
                    }
                    click(visible("pro-mute"));
                    auto* fullscreenButton = visible("pro-fullscreen");
                    if (!fullscreenButton) { qCritical()<<"Missing Pro fullscreen button"; QCoreApplication::exit(1); return; }
                    click(fullscreenButton);
                    if (!QTest::qWaitFor([&] { return window->visibility() == QWindow::FullScreen; }, 3500)) {
                        qCritical()<<"Pro fullscreen did not enter";
                        QCoreApplication::exit(1); return;
                    }
                    evaluate("toggleFullscreen()");
                    if (!QTest::qWaitFor([&] { return window->visibility() != QWindow::FullScreen; }, 3500)) {
                        qCritical()<<"Pro fullscreen did not restore";
                        QCoreApplication::exit(1); return;
                    }
                    evaluate("veyra.stopPlayback()");
                    qInfo()<<"Verified Pro source menu, rotate, screenshot, mute, audio output and native fullscreen";
                }
                evaluate("veyra.reducedMotion=true; endIntro(); goPage('exp'); veyra.outputFolder=smokeOutput");
                page->setProperty("exportKind", "video");
                evaluate("veyra.addExportFiles([smokeMedia])");
                if (!QTest::qWaitFor([&] {
                    return start->isVisible() && start->isEnabled()
                        && window->property("shownPage").toString() == "exp"
                        && window->property("leavingPage").toString().isEmpty()
                        && window->contentItem()->boundingRect().contains(
                            start->mapToScene(start->boundingRect().center()));
                }, 5000)) {
                    qCritical()<<"Video Export button did not become ready";
                    QCoreApplication::exit(1); return;
                }
                click(start);
                if (!QTest::qWaitFor([&] { return present(mediaOut+".mp4"); }, 8000)) {
                    qCritical()<<"Video Export button did not produce an MP4";
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Video Export button wrote"<<mediaOut+".mp4";
                QCoreApplication::quit(); return;
            }
            if (const auto marker=qEnvironmentVariable("VEYRA_TEST_NETWORK_DROP_MARKER"); !marker.isEmpty()) {
                timer.stop();
                context->setContextProperty("networkFixtureAddress",qEnvironmentVariable("VEYRA_TEST_NETWORK_URL"));
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.setPreference('networkAutoReconnect', true); veyra.openNetworkAddress(networkFixtureAddress)");
                if (!QTest::qWaitFor([&] { return evaluate("veyra.timelineSeekable && veyra.networkPosition >= 2").toBool(); },10000)) {
                    qCritical()<<"HTTP interruption fixture did not reach 2 seconds"<<evaluate("veyra.position");
                    QCoreApplication::exit(1); return;
                }
                QFile cut(marker);
                if (!cut.open(QIODevice::WriteOnly)) { QCoreApplication::exit(1); return; }
                cut.close();
                const bool exhaust=qEnvironmentVariableIsSet("VEYRA_TEST_NETWORK_EXHAUST");
                const bool interrupted=QTest::qWaitFor([&] {
                    if (exhaust)
                        return evaluate("veyra.networkRetryCount===3 && veyra.failed && !veyra.networkHolding && !veyra.running").toBool();
                    return evaluate("(veyra.failed && veyra.networkHolding) || veyra.networkRetryCount>0").toBool();
                },exhaust ? 32000 : 12000);
                if (!cut.remove() || !interrupted) {
                    qCritical()<<"HTTP transfer did not report an interruption"<<evaluate("veyra.position")
                               <<evaluate("veyra.duration")<<evaluate("veyra.failed")<<evaluate("veyra.running");
                    QCoreApplication::exit(1); return;
                }
                const double at=evaluate("veyra.networkPosition").toDouble();
                if (exhaust) {
                    qInfo()<<"HTTP stopped after three automatic attempts; trying Play at"<<at;
                    evaluate("veyra.togglePlayPause()");
                }
                if (!QTest::qWaitFor([&] {
                    return evaluate("veyra.running && !veyra.failed && veyra.pendingPosition===0 && veyra.position>0").toBool();
                },5000) || evaluate("veyra.position").toDouble()<at-.25) {
                    qCritical()<<"HTTP reconnect did not restore position"<<at<<evaluate("veyra.position");
                    QCoreApplication::exit(1); return;
                }
                const double resumed=evaluate("veyra.position").toDouble();
                if (!QTest::qWaitFor([&] { return evaluate("veyra.position").toDouble()>resumed+.3; },3000)) {
                    qCritical()<<"HTTP playback did not advance after restoring position"<<resumed;
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified interrupted HTTP response restored"<<at<<"to"<<resumed
                       <<"and played through"<<evaluate("veyra.position").toDouble()<<"seconds";
                QCoreApplication::quit(); return;
            }
            if (const auto address=qEnvironmentVariable("VEYRA_TEST_NETWORK_URL"); !address.isEmpty()) {
                timer.stop();
                context->setContextProperty("networkFixtureAddress",address);
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.playlist.addUrls([smokeMedia,smokePng])");
                if (!QTest::qWaitFor([&] { return evaluate("veyra.playlist.count === 2").toBool(); },3000)) {
                    QCoreApplication::exit(1); return;
                }
                evaluate("veyra.openSource(smokeMedia); veyra.openNetworkDialog()");
                QTest::qWait(500);
                auto* field=window->findChild<QQuickItem*>("network-address");
                auto* dialog=window->findChild<QQuickItem*>("network-dialog");
                auto* open=dialog ? dialog->property("primaryAction").value<QQuickItem*>() : nullptr;
                if (!field || !open) { QCoreApplication::exit(1); return; }
                field->setProperty("text",address);
                click(open);
                if (!QTest::qWaitFor([&] { return evaluate("veyra.sourceUrl.toString() === networkFixtureAddress && veyra.running && veyra.position > 0").toBool(); },6000)) {
                    qCritical()<<"HTTP playback did not start"; QCoreApplication::exit(1); return;
                }
                if (!QTest::qWaitFor([&] { return !evaluate("veyra.running").toBool(); },6000) ||
                    !evaluate("veyra.sourceUrl.toString() === networkFixtureAddress && !veyra.failed && veyra.position >= veyra.duration - 0.1 && veyra.playlist.currentIndex === -1").toBool()) {
                    qCritical()<<"HTTP completion changed the source or retained a playlist item"<<evaluate("veyra.sourceUrl")<<evaluate("veyra.playlist.currentIndex");
                    QCoreApplication::exit(1); return;
                }
                evaluate("veyra.openSource(smokeMedia)");
                if (!QTest::qWaitFor([&] { return evaluate("veyra.sourceUrl.toString() === smokePng.toString()").toBool(); },7000)) {
                    qCritical()<<"Local playlist did not advance"; QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified HTTP playback stays on its source at EOF and local playlist advances";
                if (const auto retryPath=qEnvironmentVariable("VEYRA_TEST_NETWORK_RETRY_PATH"); !retryPath.isEmpty()) {
                    const bool autoRetry=qEnvironmentVariableIsSet("VEYRA_TEST_NETWORK_AUTO_RETRY");
                    evaluate(autoRetry ? "veyra.setPreference('networkAutoReconnect', true)" : "veyra.setPreference('networkAutoReconnect', false)");
                    QUrl retryUrl(address);
                    retryUrl.setPath("/recover.mp4");
                    context->setContextProperty("networkRetryAddress",retryUrl.toString());
                    if (!evaluate("veyra.openNetworkAddress(networkRetryAddress)").toBool() ||
                        !QTest::qWaitFor([&] { return evaluate("veyra.failed").toBool(); },6000) ||
                        !QFile::copy(media.toLocalFile(),retryPath)) {
                        qCritical()<<"Could not simulate temporary HTTP source failure"; QCoreApplication::exit(1); return;
                    }
                    if (!autoRetry) {
                        QTest::qWait(1300);
                        if (!evaluate("veyra.failed && veyra.networkRetryCount===0").toBool()) {
                            qCritical()<<"Disabled auto reconnect retried the source"; QCoreApplication::exit(1); return;
                        }
                        if (window->isActive()) QTest::keyClick(window,Qt::Key_Space);
                        else evaluate("veyra.togglePlayPause()");
                    }
                    if (!QTest::qWaitFor([&] { return evaluate("!veyra.failed && veyra.running && veyra.position > 0 && veyra.sourceUrl.toString() === networkRetryAddress").toBool(); },6000)) {
                        auto* backend=context->contextProperty("veyra").value<QObject*>();
                        auto* mediaPlayer=backend ? backend->findChild<QMediaPlayer*>() : nullptr;
                        qCritical()<<"Play did not recover the HTTP source"
                            << (mediaPlayer ? mediaPlayer->error() : QMediaPlayer::NoError)
                            << (mediaPlayer ? mediaPlayer->errorString() : QString{})
                            << evaluate("veyra.networkRetryCount");
                        QCoreApplication::exit(1); return;
                    }
                    qInfo()<<(autoRetry ? "Verified automatic reconnect retries the same HTTP source after a 404"
                                        : "Verified Play retries the same HTTP source after a 404 with auto reconnect off");
                    if (autoRetry) {
                        evaluate("veyra.openNetworkAddress(networkRetryAddress.replace('recover.mp4','never.mp4'))");
                        if (!QTest::qWaitFor([&] { return evaluate("veyra.failed && veyra.networkHolding").toBool(); },3000)) {
                            QCoreApplication::exit(1); return;
                        }
                        evaluate("veyra.openSource(smokePng)");
                        QTest::qWait(1500);
                        if (!evaluate("veyra.sourceUrl.toString()===smokePng.toString() && !veyra.networkHolding && veyra.networkRetryCount===0").toBool()) {
                            QCoreApplication::exit(1); return;
                        }
                        qInfo()<<"Verified switching sources cancels the pending reconnect";
                    }
                    evaluate("for (let i=0; i<24; ++i) { fileJobs.inspectPlayback(smokeMedia); fileJobs.inspect(smokeMedia,'mp4',0,0) }");
                    qInfo()<<"Replaced playback and export probes repeatedly before closing";
                }
                QCoreApplication::quit(); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PLAYBACK_RATE")) {
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.openSource(smokeMedia); goPage('min')");
                timer.stop();
                if (!QTest::qWaitFor([&] { return evaluate("veyra.running && veyra.position > 0 && veyra.duration > 6").toBool(); },5000)) {
                    QCoreApplication::exit(1); return;
                }
                auto* popup=window->findChild<QObject*>("cine-playback-rate-custom");
                if (!popup || !QMetaObject::invokeMethod(popup,"open")) { QCoreApplication::exit(1); return; }
                auto* field=popup->findChild<QObject*>("cine-playback-rate-custom-input");
                if (!field || popup->property("rateRange").toString()!="0.25× – 3.00×" ||
                    popup->property("showPitchHint").toBool()) { QCoreApplication::exit(1); return; }
                field->setProperty("text","4.00");
                QMetaObject::invokeMethod(popup,"applyRate");
                if (popup->property("errorText").toString()!="0.25× – 3.00×" ||
                    evaluate("veyra.playbackRate").toDouble()!=1) { QCoreApplication::exit(1); return; }
                field->setProperty("text","2.50");
                QMetaObject::invokeMethod(popup,"applyRate");
                QTest::qWait(250);
                const double startPosition=evaluate("veyra.position").toDouble();
                QElapsedTimer clock;
                clock.start();
                QTest::qWait(1000);
                const double measured=(evaluate("veyra.position").toDouble()-startPosition)*1000/clock.elapsed();
                qInfo()<<"Playback rate from media clock"<<measured;
                if (evaluate("veyra.playbackRate").toDouble()!=2.5 || std::abs(measured-2.5)>.35) {
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified custom rate range, rejected 4x and played at 2.5x";
                QCoreApplication::quit(); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SCREEN_SOURCE")) {
                if (!evaluate("veyra.supportsSource('screen')").toBool()) { QCoreApplication::exit(1); return; }
                if (qEnvironmentVariableIsSet("VEYRA_TEST_SCREEN_RESTORE")) {
                    if (!evaluate("const o=veyra.screenOptions; o.kind===0 && o.fill && o.fps===1 && !o.cursor && "
                                  "o.left>0 && o.top===8 && o.right===16 && o.bottom===8 && veyra.lastSource.kind==='screen'").toBool()) {
                        QCoreApplication::exit(1); return;
                    }
                    evaluate("veyra.reducedMotion=true; endIntro(); veyra.resumeLastSource()");
                    if (!evaluate("veyra.activeDialog==='screen-viewing' && !veyra.screenTargetId && !veyra.desktopLive").toBool()) {
                        QCoreApplication::exit(1); return;
                    }
                    qInfo()<<"Restored window, Fill, FPS, cursor and all crop margins; missing target requires selection";
                    QCoreApplication::quit(); return;
                }
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.openScreenCaptureDialog()");
                if (qEnvironmentVariableIsSet("VEYRA_TEST_WINDOW_TARGET")) {
                    screenFixture=std::make_unique<QQuickWindow>();
                    screenFixture->setTitle("Veyra window capture fixture");
                    screenFixture->setColor(Qt::red);
                    screenFixture->resize(320,210);
                    QQmlComponent stripe(&engine);
                    stripe.setData(R"qml(import QtQuick
                        Item {
                            Rectangle { width: 112; height: 210; color: "blue" }
                            Rectangle {
                                width: 10; height: 10; y: 195; color: "green"
                                NumberAnimation on x { from: 120; to: 300; duration: 700; loops: Animation.Infinite }
                            }
                        })qml", {});
                    auto* mark = qobject_cast<QQuickItem*>(stripe.create());
                    if (!mark) { qCritical()<<stripe.errors(); QCoreApplication::exit(1); return; }
                    mark->setParent(screenFixture->contentItem());
                    mark->setParentItem(screenFixture->contentItem());
                    screenFixture->show();
                    window->raise();
                    window->requestActivate();
                }
                step=31; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_QUEUE_DURATION")) {
                evaluate("veyra.reducedMotion=true; endIntro(); goPage('exp'); veyra.addExportFiles([smokePng,smokeMedia,smokeMedia]); veyra.exportQueueModel.removeItem(2)");
                step=30; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PS5_INVALID")) {
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.openSource(smokeMedia); veyra.openPs5Dialog()");
                step=29; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_EXPORT_RETRY")) {
                evaluate("veyra.reducedMotion=true; endIntro(); goPage('exp'); veyra.outputFolder=smokeOutput; veyra.addExportFiles([smokeMedia,smokeMedia]); veyra.previewExportItem(2)");
                step=26; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_CINE_PREVIEWS")) {
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.openSource(smokeMedia); goPage('min')");
                step=23; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_FILMSTRIP")) {
                evaluate("veyra.reducedMotion=true; endIntro(); veyra.addExportFiles([smokeMedia]); veyra.previewExportItem(1); goPage('exp')");
                step=22; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PAUSE_EXPORT")) {
                evaluate("veyra.reducedMotion=true; endIntro(); goPage('exp'); veyra.outputFolder=smokeOutput; veyra.addExportFiles([smokeMedia]); veyra.exportSrTargetIndex=1");
                step=18; return;
            }
            evaluate("veyra.exportCompletionSound=true");
            if (qEnvironmentVariableIsSet("VEYRA_TEST_REOPEN_HISTORY")) {
                if (!evaluate("veyra.recentFiles.some(entry => fileJobs.localUrl(entry.path).toString() === smokePng.toString() && entry.exists)").toBool()) {
                    qCritical() << "Saved history missing after relaunch";
                    QCoreApplication::exit(1); return;
                }
                evaluate("veyra.clearRecentFiles()");
                if (!evaluate("veyra.recentFiles.length === 0 && macPreferences.values().recentPaths.length === 0").toBool()) {
                    QCoreApplication::exit(1); return;
                }
                qInfo() << "Verified history restoration and clearing";
                if (!evaluate("veyra.lastSource.kind === 'file'").toBool()) {
                    QCoreApplication::exit(1); return;
                }
                evaluate("veyra.resumeLastSource()");
                if (!evaluate("veyra.source.exists && veyra.source.path === veyra.lastSource.label && !veyra.isCapture").toBool()) {
                    QCoreApplication::exit(1); return;
                }
                evaluate("veyra.stopPlayback(); goPage('home')");
                qInfo() << "Verified reopening last local source";
            }
            evaluate("veyra.reducedMotion = true; endIntro(); veyra.openPs5Dialog()");
            ++step;
        } else if (step == -7) {
            if (evaluate("veyra.supportsSource('ps5')").toBool()) {
                auto* row = window->findChild<QQuickItem*>("ps5-quality");
                if (!row || !row->isVisible()) return;
                window->grabWindow().save(output.filePath("ps5-ui.png"));
            }
            evaluate("dialogs.close()");
            ++step;
        } else if (step == -6) {
            evaluate("veyra.reducedMotion = true; endIntro()");
            ++step;
        } else if (step == -5) {
            const auto findCard = [](auto&& self, QQuickItem* parent) -> QQuickItem* {
                if (parent->objectName() == "home-source-capture") return parent;
                for (auto* child : parent->childItems()) if (auto* found = self(self,child)) return found;
                return nullptr;
            };
            auto* card = findCard(findCard, window->contentItem());
            if (!card || !card->isVisible()) return;
            click(card);
            ++step;
        } else if (step == -4 && evaluate("dialogs.dialog === 'capture'").toBool()) {
            auto* device = window->findChild<QQuickItem*>("capture-device");
            if (!device || !device->isVisible()) return;
            window->grabWindow().save(output.filePath("capture-ui.png"));
            auto* guideButton=window->findChild<QQuickItem*>("capture-guide-open");
            if (!guideButton) { QCoreApplication::exit(1); return; }
            click(guideButton);
            step=26;
        } else if(step==26 && evaluate("dialogs.captureGuideOpen").toBool()) {
            auto* article=window->findChild<QQuickItem*>("capture-guide-article");
            auto* close=window->findChild<QQuickItem*>("capture-guide-close");
            const QString text=article ? article->property("text").toString() : QString{};
            if (!close || !text.contains("P010") || !text.contains("NV12") || text.contains("RTX")) {
                qCritical()<<"Incorrect portable capture guide"; QCoreApplication::exit(1); return;
            }
            click(close);
            qInfo()<<"Verified capture format guide";
            evaluate("dialogs.close()");
            step=-3;
        } else if (step == -3) {
            auto* network = window->findChild<QQuickItem*>("home-network");
            if (!network || !network->isVisible()) return;
            window->grabWindow().save(output.filePath("home-ui.png"));
            click(network);
            ++step;
        } else if (step == -2 && evaluate("dialogs.dialog === 'network'").toBool()) {
            if (!window->findChild<QQuickItem*>("network-address")) { QCoreApplication::exit(1); return; }
            evaluate("dialogs.close(); goPage('set')");
            ++step;
        } else if (step == -1 && window->property("shownPage").toString()=="set") {
            if (!window->findChild<QQuickItem*>("set-language")) { QCoreApplication::exit(1); return; }
            if (!window->findChild<QQuickItem*>("set-language")->isVisible()) return;
            const QStringList sections = evaluate("settingsPage.sections.map(s => s.id).join(',')").toString().split(',');
            QStringList expected{"look","window","play","audio","keys","about","sponsor"};
            if (evaluate("veyra.supportsSource('ps5')").toBool()) expected << "ps5";
            if (evaluate("veyra.licenseFolder.toString().length > 0").toBool()) expected << "comp";
            if (sections.size() != expected.size()) { QCoreApplication::exit(1); return; }
            auto* settings = window->property("settingsPage").value<QObject*>();
            auto findTab = [](auto&& self, QQuickItem* item, const QString& name) -> QQuickItem* {
                if (item->objectName() == name) return item;
                for (auto* child : item->childItems()) if (auto* hit = self(self,child,name)) return hit;
                return nullptr;
            };
            const QMap<QString, QString> sectionControl{
                {"look", "set-language"}, {"window", "set-default-page"}, {"play", "set-shotdir"},
                {"audio", "settings-volume"}, {"ps5", "set-ps5-quality"}, {"keys", "key-playPause"},
                {"comp", "set-license-folder"}, {"about", "about-sponsor"}, {"sponsor", "set-sponsor"}
            };
            for (const auto& section : expected) {
                auto* tab = findTab(findTab,window->contentItem(),"settings-tab-" + section);
                if (!tab || !tab->isVisible()) { qCritical() << "Missing settings tab" << section; QCoreApplication::exit(1); return; }
                click(tab);
                auto* control = findTab(findTab, window->contentItem(), sectionControl.value(section));
                if (!control || !control->isVisible()) {
                    qCritical()<<"Settings section control was not visible"<<section;
                    QCoreApplication::exit(1); return;
                }
                if (section == "window" &&
                    (!QMetaObject::invokeMethod(control, "picked", Q_ARG(QString, QStringLiteral("pro"))) ||
                     !evaluate("macPreferences.values().defaultPage === 'pro'").toBool())) {
                    qCritical()<<"Default Pro startup page was not saved";
                    QCoreApplication::exit(1); return;
                }
                if (section == "audio" && qEnvironmentVariableIsSet("VEYRA_TEST_AUDIO_OUTPUT")) {
                    auto* selector = findTab(findTab,window->contentItem(),"audio-device");
                    const auto outputId = evaluate("veyra.audioDevices[1].id").toString();
                    evaluate("veyra.setPreference('audioDevice', 'missing-test-output')");
                    if (!selector || !selector->isVisible() || outputId.isEmpty() ||
                        !evaluate("veyra.audioOutputFallback && veyra.monitorOutputId === '' && veyra.audioDevices.some(row => row.id === 'missing-test-output' && row.disabled) && macPreferences.values().audioDevice === 'missing-test-output'").toBool() ||
                        !selector->property("value").toString().contains("not connected",Qt::CaseInsensitive) ||
                        !QMetaObject::invokeMethod(selector,"picked",Q_ARG(QString,outputId)) ||
                        evaluate("veyra.monitorOutputId").toString() != outputId ||
                        !QMetaObject::invokeMethod(selector,"picked",Q_ARG(QString,QString())) ||
                        !evaluate("veyra.monitorOutputId === '' && macPreferences.values().audioDevice === ''").toBool()) {
                        qCritical() << "Audio output selection failed"; QCoreApplication::exit(1); return;
                    }
                    qInfo() << "Verified saved missing audio output, explicit device selection and system default";
                }
                if (settings->property("section").toString() != section) { qCritical() << "Settings navigation" << section; QCoreApplication::exit(1); return; }
            }
            if (!evaluate("veyra.setShortcut('playPause','F8') && veyra.shortcuts.playPause === 'F8' && !veyra.setShortcut('lock','F8')").toBool()) { QCoreApplication::exit(1); return; }
            evaluate("veyra.resetShortcuts(); settingsPage.section = 'look'");
            qInfo() << "Verified settings tabs" << sections;
            window->grabWindow().save(output.filePath("settings-ui.png"));
            evaluate("veyra.setPreference('language','en'); goPage('home')");
            ++step;
        } else if(step==0 && window->property("shownPage").toString()=="home"){
            QFileOpenEvent open(png);
            QCoreApplication::sendEvent(qApp, &open);
            ++step;
        }else if(step==1&&window->property("shownPage").toString()=="min"&&host->width()>100){
            auto* barWindow = window->findChild<QWindow*>("fullscreenBar");
            auto* pill = barWindow ? barWindow->findChild<QQuickItem*>("cinema-control-pill") : nullptr;
            if (!pill || !pill->isVisible() || pill->window() != window) return;
            const auto bounds = pill->mapRectToScene(pill->boundingRect());
            if (!window->contentItem()->boundingRect().contains(bounds) ||
                std::abs(bounds.center().x() - window->width()/2.0) > 1.0) return;
            window->grabWindow().save(output.filePath("cinema-bar.png"));
            auto* rotate = pill->findChild<QQuickItem*>("cine-rotate");
            if (!rotate || !rotate->isVisible()) { QCoreApplication::exit(1); return; }
            const double aspect = evaluate("veyra.previewAspect").toDouble();
            click(rotate);
            if (evaluate("veyra.previewRotation").toInt() != 90 || aspect <= 0 ||
                std::abs(evaluate("veyra.previewAspect").toDouble()*aspect - 1) > 0.001) {
                qCritical() << "Rotation did not swap preview aspect"; QCoreApplication::exit(1); return;
            }
            evaluate("veyra.saveCurrentFrame(smokeOutput + '/still-frame.png')");
            if (QImage(output.filePath("still-frame.png")) != QImage(png.toLocalFile())) { QCoreApplication::exit(1); return; }
            evaluate("veyra.setPreference('screenshotFolder',smokeOutput.toString() + '/shots')");
            QTest::keyClick(window, Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
            const QDir shots(output.filePath("shots"));
            const auto files = shots.entryList({"veyra-*.png"}, QDir::Files);
            if (files.size() != 1 || QImage(shots.filePath(files.front())) != QImage(png.toLocalFile())) {
                qCritical() << "Screenshot shortcut failed for image" << window->isActive()
                            << evaluate("veyra.screenshotDirectory") << notices;
                QCoreApplication::exit(1); return;
            }
            evaluate("goPage('exp'); veyra.outputFolder=smokeOutput; veyra.addExportFiles([smokePng])");
            page->setProperty("exportKind","image");
            ++step;
        }else if(step==2&&window->property("shownPage").toString()=="exp"&&start->isEnabled() && window->property("leavingPage").toString().isEmpty()){
            window->grabWindow().save(output.filePath("export-ui.png"));
            click(start);
            ++step;
        }else if(step==3&&present(pngOut)&&start->isVisible()){
            if (sounds.count()!=1) { qCritical()<<"Unexpected PNG completion sounds"<<sounds.count(); QCoreApplication::exit(1); return; }
            auto* soundSwitch=window->findChild<QQuickItem*>("export-sound");
            if (!soundSwitch || !QMetaObject::invokeMethod(soundSwitch,"toggled",Q_ARG(bool,false))) { QCoreApplication::exit(1); return; }
            if (evaluate("veyra.hasSource").toBool()) { qCritical() << "Export kept the previous source"; QCoreApplication::exit(1); return; }
            auto* stopSwitch = window->findChild<QQuickItem*>("export-stop-playback");
            if (!stopSwitch || !QMetaObject::invokeMethod(stopSwitch,"toggled",Q_ARG(bool,false))) { QCoreApplication::exit(1); return; }
            page->setProperty("exportKind","video");
            evaluate("veyra.addExportFiles([smokeMedia]); veyra.previewExportItem(2)");
            ++step;
        }else if(step==4&&evaluate("veyra.duration > 0 && veyra.previewAspect > 0").toBool()&&start->isEnabled()){
            if (evaluate("veyra.previewRotation").toInt() != 0) { QCoreApplication::exit(1); return; }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SUBTITLE_TRACKS")) {
                if (!evaluate("veyra.subtitleTracks.length >= 2").toBool()) return;
                if (!evaluate("/^(English|eng)$/i.test(veyra.subtitleTracks[0].label) && /^(French|fra)$/i.test(veyra.subtitleTracks[1].label)").toBool()) return;
                qInfo() << "Verified English and French track labels";
                evaluate("veyra.subtitlePrimary = 1");
                QTest::keyClick(window, Qt::Key_B);
                if (evaluate("veyra.subtitlePrimary").toInt() != -1) { QCoreApplication::exit(1); return; }
                QTest::keyClick(window, Qt::Key_B);
                if (evaluate("veyra.subtitlePrimary").toInt() != 1) { QCoreApplication::exit(1); return; }
                qInfo() << "Verified selected second subtitle track survives keyboard toggle";
                QTest::keyClick(window, Qt::Key_Y);
                if (evaluate("veyra.subtitlePrimary").toInt() != 1) { QCoreApplication::exit(1); return; }
                QTest::keyClick(window, Qt::Key_T);
                if (evaluate("veyra.subtitlePrimary").toInt() != -1) { QCoreApplication::exit(1); return; }
                QTest::keyClick(window, Qt::Key_T);
                if (evaluate("veyra.subtitlePrimary").toInt() != 0) { QCoreApplication::exit(1); return; }
                qInfo() << "Verified primary subtitle cycle and inactive secondary shortcut";
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_POSITION") && positionCheck < 6) {
                if (positionCheck == 0) evaluate("veyra.seekTo(3)");
                if (positionCheck == 1) {
                    if (!evaluate("veyra.position >= 2.9").toBool()) return;
                    evaluate("veyra.openSource(smokeMedia)");
                }
                if (positionCheck == 2) {
                    if (!evaluate("veyra.position >= 2.9 && veyra.position < 4.5").toBool()) return;
                    evaluate("veyra.setPreference('rememberPosition',false); veyra.openSource(smokeMedia)");
                }
                if (positionCheck == 3) {
                    if (!evaluate("veyra.position < 1 && veyra.running").toBool()) return;
                    qInfo() << "Verified resume position and disabled preference";
                    evaluate("veyra.setPreference('rememberPosition',true); veyra.seekTo(veyra.duration - 0.3)");
                }
                if (positionCheck == 4) {
                    if (!evaluate("veyra.position >= veyra.duration - 0.5").toBool()) return;
                    evaluate("veyra.openSource(smokeMedia)");
                }
                if (positionCheck == 5) {
                    if (!evaluate("veyra.position < 1 && veyra.running && macPreferences.playbackPosition(veyra.source.path) === 0").toBool()) return;
                    qInfo() << "Verified completed file starts from beginning";
                }
                ++positionCheck;
                return;
            }
            QTest::keyClick(window, Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
            const QDir shots(output.filePath("shots"));
            const auto files = shots.entryList({"veyra-*.png"}, QDir::Files, QDir::Name);
            if (files.size() != 2 || QImage(shots.filePath(files.back())).isNull()) {
                qCritical() << "Screenshot shortcut failed for video"; QCoreApplication::exit(1); return;
            }
            qInfo() << "Verified screenshot shortcut on image and video";
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SKIP_PGS") &&
                !evaluate("veyra.exportTracks.some(t=>t.label.includes('hdmv_pgs_subtitle') && !t.compatible && !t.selected && t.action.length>0)").toBool()) {
                qCritical()<<"Missing pre-export PGS warning"; QCoreApplication::exit(1); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_EXPORT_TRACK_POLICIES")) {
                auto* audio=page->findChild<QQuickItem*>("export-audio-policy");
                auto* subs=page->findChild<QQuickItem*>("export-subtitle-policy");
                if (!audio || !subs || !audio->isVisible() || !subs->isVisible()
                    || !QMetaObject::invokeMethod(audio,"picked",Q_ARG(QString,QString("3")))
                    || !QMetaObject::invokeMethod(subs,"picked",Q_ARG(QString,QString("2")))
                    || !evaluate("veyra.exportAudioPolicy===3 && veyra.exportSubtitlePolicy===2 && veyra.exportTracks.filter(t=>t.selected).length===1").toBool()) {
                    qCritical()<<"Export track policy controls did not select one subtitle and no audio";
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified export track controls selected one subtitle and no audio";
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_EXPORT_RESOLUTION")) {
                auto* size=page->findChild<QQuickItem*>("export-resolution");
                const auto id=qEnvironmentVariable("VEYRA_TEST_EXPORT_RESOLUTION");
                if (!size || !size->isVisible() || !QMetaObject::invokeMethod(size,"picked",Q_ARG(QString,id)) ||
                    evaluate("veyra.exportSrTargetIndex").toInt()!=id.toInt()) { QCoreApplication::exit(1); return; }
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_RATE_CONTROL")) {
                auto* mode=page->findChild<QQuickItem*>("export-rate-control");
                auto* field=page->findChild<QQuickItem*>("export-bitrate-field");
                if (!mode || !field || !QMetaObject::invokeMethod(mode,"picked",Q_ARG(QString,qEnvironmentVariable("VEYRA_TEST_RATE_CONTROL"))) ||
                    !field->isVisible()) { QCoreApplication::exit(1); return; }
                field->setProperty("text","2");
                if (!QMetaObject::invokeMethod(field,"textEdited") || evaluate("veyra.exportBitrateMbps").toInt()!=2) { QCoreApplication::exit(1); return; }
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_HEVC")) {
                bool selected = false;
                for (auto* codec : page->findChildren<QQuickItem*>("export-codec"))
                    if (codec->isVisible()) selected = QMetaObject::invokeMethod(codec,"picked",Q_ARG(QString,QString("1")));
                if (!selected || !evaluate("veyra.exportHevc").toBool()) { QCoreApplication::exit(1); return; }
            }
            click(start);
            ++step;
        }else if(step==5&&present(mediaOut+".mp4")&&start->isVisible()){
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SKIP_PGS")) {
                if (!evaluate("veyra.exportQueueModel.get(1).note.includes('hdmv_pgs_subtitle')").toBool()) {
                    qCritical()<<"Missing skipped PGS in exported item"; QCoreApplication::exit(1); return;
                }
                qInfo()<<"Verified PGS warning before export and on the completed MP4";
            }
            if (sounds.count()!=1 || !evaluate("macPreferences.values().exportCompletionSound === false").toBool()) { QCoreApplication::exit(1); return; }
            if (!evaluate("veyra.hasSource && veyra.sourceUrl.toString() === smokeMedia.toString()").toBool()) {
                qCritical() << "Export unexpectedly closed the selected source"; QCoreApplication::exit(1); return;
            }
            qInfo() << "Verified export closes or keeps the preview according to the switch";
            page->setProperty("exportKind","audio");
            evaluate("veyra.addExportFiles([smokeMedia])");
            ++step;
        }else if(step==6&&start->isEnabled()){
            click(start);
            ++step;
        }else if(step==7&&present(mediaOut+".wav")&&start->isVisible()){
            if (qEnvironmentVariableIsSet("VEYRA_TEST_IMAGE_BATCH")) {
                evaluate("veyra.exportCompletionSound=true");
                page->setProperty("exportKind","image");
                if (!output.mkdir("batch") || !evaluate("veyra.startImageBatch([smokePng,smokeOutput + '/still-frame.png'],smokeOutput + '/batch')").toBool()) {
                    QCoreApplication::exit(1); return;
                }
                step=10; return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_SEED_STARTUP")) {
                evaluate("veyra.setPreference('autoResume',true); veyra.openSource(smokeMedia)");
                ++step; return;
            }
            qInfo()<<"Shared Home, cinema, playback and Export button verified for PNG, MP4 and WAV.";
            QCoreApplication::exit(0);
        }else if(step==8 && evaluate("veyra.timelineSeekable && veyra.duration > 5").toBool()){
            evaluate("veyra.seekTo(3)");
            ++step;
        }else if(step==9 && evaluate("veyra.position >= 2.9").toBool()){
            QCoreApplication::quit();
        }else if(step==10 && !evaluate("veyra.imageBatchActive").toBool()){
            if (sounds.count()!=2) { QCoreApplication::exit(1); return; }
            const QImage expected(png.toLocalFile());
            if (QImage(output.filePath("batch/"+pngOut)) != expected ||
                QImage(output.filePath("batch/still-frame_veyra.png")) != expected) { QCoreApplication::exit(1); return; }
            evaluate("veyra.startImageBatch([smokePng,smokePng],smokeOutput + '/batch'); veyra.cancelImageBatch()");
            ++step;
        }else if(step==11 && !evaluate("veyra.imageBatchActive").toBool()){
            if (sounds.count()!=2) { QCoreApplication::exit(1); return; }
            if (QDir(output.filePath("batch")).entryList({"*.png"}, QDir::Files).size()!=2) { QCoreApplication::exit(1); return; }
            qInfo() << "Verified two batch images and cancellation";
            const auto existing = output.filePath("batch/"+QFileInfo(png.toLocalFile()).completeBaseName()+"_veyra.jpg");
            QFile sentinel(existing);
            if (!sentinel.open(QIODevice::WriteOnly | QIODevice::NewOnly) || sentinel.write("original") != 8) {
                QCoreApplication::exit(1); return;
            }
            sentinel.close();
            if (!evaluate("veyra.outputFormat='jpg'; veyra.startImageBatch([smokePng,smokePng],smokeOutput + '/batch')").toBool()) {
                QCoreApplication::exit(1); return;
            }
            ++step;
        }else if(step==12 && !evaluate("veyra.imageBatchActive").toBool()){
            const QDir batch(output.filePath("batch"));
            const auto base = QFileInfo(png.toLocalFile()).completeBaseName()+"_veyra";
            QFile sentinel(batch.filePath(base+".jpg"));
            if (!sentinel.open(QIODevice::ReadOnly) || sentinel.readAll()!="original") { QCoreApplication::exit(1); return; }
            for (int i=1; i<=2; ++i) {
                QImageReader result(batch.filePath(base+QString(" (%1).jpg").arg(i)));
                result.setDecideFormatFromContent(true);
                const auto format=result.format();
                const auto decoded=result.read();
                if (format!="jpeg" || decoded.isNull() || decoded.size()!=QImageReader(png.toLocalFile()).size()) {
                    qCritical()<<"Invalid JPEG output"<<format<<decoded.size(); QCoreApplication::exit(1); return;
                }
            }
            qInfo()<<"Verified JPEG encoding and original file preserved on two name collisions";
            QCoreApplication::quit();
        }else if(step==18 && qEnvironmentVariableIsSet("VEYRA_TEST_PAUSE_EXPORT") && start->isVisible() && start->isEnabled()){
            click(start);
            step=13;
        }else if(step==13 || step==15){
            click(start);
            if (!evaluate("veyra.exportPaused").toBool()) { qCritical()<<"Pause action failed"; QCoreApplication::exit(1); return; }
            ++step;
        }else if(step==14 || step==16){
            QProcess ps;
            ps.start("/bin/ps", {"-axo","pid=,ppid=,state="});
            if (!ps.waitForFinished(2000)) { QCoreApplication::exit(1); return; }
            QSet<qint64> children, stoppedParents;
            for (const auto& line : ps.readAllStandardOutput().split('\n')) {
                const auto fields=line.simplified().split(' ');
                if (fields.size()!=3) continue;
                if (fields[1].toLongLong()==QCoreApplication::applicationPid()) children.insert(fields[0].toLongLong());
                if (fields[2].contains('T')) stoppedParents.insert(fields[1].toLongLong());
            }
            if (!children.intersects(stoppedParents)) { qCritical()<<"No suspended encoder"; QCoreApplication::exit(1); return; }
            if (step==14) {
                click(start);
                if (evaluate("veyra.exportPaused").toBool()) { QCoreApplication::exit(1); return; }
            } else evaluate("veyra.cancelExport()");
            ++step;
        }else if(step==17 && !evaluate("veyra.exportRunning").toBool()){
            if (evaluate("veyra.exportPaused").toBool() || present(mediaOut+".mp4")) { QCoreApplication::exit(1); return; }
            click(start);
            step=19;
        }else if(step==19 || step==20){
            click(start);
            if (evaluate("veyra.exportPaused").toBool()!=(step==19)) { QCoreApplication::exit(1); return; }
            ++step;
        }else if(step==21 && evaluate("veyra.exportRunning").toBool()){
            const auto estimate=evaluate("veyra.exportEtaSeconds").toDouble();
            if (estimate>0 && evaluate("veyra.exportEncoded>0 && veyra.exportProgress>0 && veyra.exportProgress<1").toBool()) {
                if (!sawExportEstimate) qInfo()<<"Observed in-progress export ETA (seconds)"<<estimate;
                sawExportEstimate=true;
            }
        }else if(step==31){
            if (screenFixture && evaluate("veyra.screenOptions.kind").toInt()!=0)
                evaluate("veyra.setScreenOption('kind',0)");
            if (screenFixture && !evaluate("const t=veyra.screenTargets.find(x=>x.label.includes('Veyra window capture fixture')); if(t) veyra.screenTargetId=t.id; !!t").toBool()) {
                evaluate("veyra.refreshCaptureTargets()"); return;
            }
            if (screenFixture) {
                evaluate("veyra.refreshCaptureTargets(); veyra.setScreenOption('fill',true)");
                if (!evaluate("veyra.screenTargetLabel.includes('Veyra window capture fixture') && veyra.screenOptions.fill").toBool()) {
                    QCoreApplication::exit(1); return;
                }
            }
            auto* dialog=window->findChild<QQuickItem*>("screen-dialog");
            if (!dialog || !dialog->isVisible() || !evaluate("veyra.screenTargetLabel.length>0").toBool()) return;
            auto* crop=dialog->findChild<QQuickItem*>("screen-crop-preview");
            auto* fps=dialog->findChild<QQuickItem*>("screen-fps");
            auto* cursor=dialog->findChild<QQuickItem*>("screen-cursor");
            const QString fpsId = screenFixture ? QStringLiteral("1") : QStringLiteral("2");
            const bool showCursor = !screenFixture;
            if (!crop || !crop->isVisible() || !fps || !fps->isVisible() || !cursor || !cursor->isEnabled() ||
                !QMetaObject::invokeMethod(fps, "picked", Q_ARG(QString, fpsId)) ||
                !QMetaObject::invokeMethod(cursor, "toggled", Q_ARG(bool, showCursor)) ||
                evaluate("veyra.screenOptions.fps").toInt() != fpsId.toInt() ||
                evaluate("veyra.screenOptions.cursor").toBool() != showCursor) {
                qCritical()<<"Screen FPS, cursor and crop controls did not reach settings"; QCoreApplication::exit(1); return;
            }
            qInfo()<<"Screen source dialog enumerated targets and applied FPS and cursor options";
            if (!qEnvironmentVariableIsSet("VEYRA_TEST_START_SCREEN")) { QCoreApplication::quit(); return; }
            click(crop); ++step;
        }else if(step==32 || step==33){
            if (!notices.isEmpty() && notices.last().at(1).toBool()) {
                qCritical()<<"Screen capture unavailable:"<<notices.last().front().toString(); QCoreApplication::exit(1); return;
            }
            auto* backend=context->contextProperty("veyra").value<QObject*>();
            auto* view=backend->findChild<QQuickItem*>("screen-live-output");
            if (!view || !view->isVisible() || view->property("sourceRect").toRectF().isEmpty()) {
                if (++positionCheck==15) qInfo()<<"Waiting for screen preview"<<view<<backend->property("desktopLive")<<backend->property("activeDialog");
                return;
            }
            const auto size = view->property("sourceRect").toRectF().size().toSize();
            auto* sink = qobject_cast<QVideoSink*>(view->property("videoSink").value<QObject*>());
            const auto frame = sink ? sink->videoFrame() : QVideoFrame{};
            if (!frame.isValid()) return;
            QColor pixel;
            if (screenFixture) {
                const auto image = frame.toImage();
                if (image.isNull()) { QCoreApplication::exit(1); return; }
                pixel = image.pixelColor(image.width()/6, image.height()*2/3);
            }
            const auto left = screenFixture ? (step==32 ? size.width() : uncroppedScreenSize.width()) / 2 : 40;
            if (step==32) {
                auto* apply = window->findChild<QQuickItem*>("screen-crop-apply");
                if (!apply || !apply->isVisible() || !apply->isEnabled()) return;
                if (screenFixture && (pixel.blue() < 160 || pixel.red() > 80)) {
                    qCritical()<<"Uncropped fixture did not contain the blue stripe"<<pixel; QCoreApplication::exit(1); return;
                }
                uncroppedScreenSize=size;
                evaluate(QString("screenCrop.draft = {left:%1, top:8, right:16, bottom:8}").arg(left));
                click(apply);
                ++step;
                return;
            }
            const auto expected = uncroppedScreenSize - QSize(left+16, 16);
            if (size != expected || (screenFixture && (pixel.red() < 160 || pixel.blue() > 80)) ||
                !evaluate(QString("veyra.screenOptions.left === %1 && !screenCrop.editing").arg(left)).toBool()) {
                qCritical()<<"Crop did not trim the requested pixels or persist the margins"<<size<<expected<<pixel;
                QCoreApplication::exit(1); return;
            }
            qInfo()<<(screenFixture ? "Window crop trimmed the blue stripe" : "Display crop trimmed exact margins")
                   <<uncroppedScreenSize<<"to"<<size;
            if (screenFixture) timer.stop();
            if (screenFixture) {
                QVector<qint64> pts;
                auto connection = QObject::connect(sink, &QVideoSink::videoFrameChanged, window, [&](const QVideoFrame& f) {
                    if (f.isValid() && f.startTime() >= 0) pts.append(f.startTime());
                });
                QTest::qWait(1500);
                QObject::disconnect(connection);
                if (pts.size() < 10 || pts.size() > 49 || pts.back() <= pts.front()) {
                    qCritical()<<"Unexpected frame cadence with 30 FPS cap"<<pts.size();
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"30 FPS capped window stream, callbacks over 1.5 seconds:"<<pts.size();
            }
            evaluate("veyra.stopPlayback()");
            if (evaluate("veyra.desktopLive").toBool()) { QCoreApplication::exit(1); return; }
            QCoreApplication::quit();
        }else if(step==30){
            if (!evaluate("veyra.exportQueueModel.count===2 && !veyra.exportQueueModel.get(1).inspecting").toBool()) return;
            if (!evaluate("veyra.exportQueueModel.get(1).itemId===3 && veyra.exportQueueModel.get(1).duration>0 && veyra.exportQueueModel.selectedId===0 && !veyra.hasSource").toBool()) {
                QCoreApplication::exit(1); return;
            }
            qInfo()<<"Unopened queue item duration"<<evaluate("veyra.exportQueueModel.get(1).duration").toDouble(); QCoreApplication::quit();
        }else if(step==29){
            if (!evaluate("veyra.running && veyra.duration>0 && veyra.activeDialog==='ps5'").toBool()) return;
            auto* dialog=window->findChild<QQuickItem*>("ps5-dialog");
            auto* button=dialog ? dialog->property("primaryAction").value<QQuickItem*>() : nullptr;
            if (!button || !button->isVisible()) return;
            auto* quality=dialog->findChild<QQuickItem*>("ps5-quality");
            auto* bitrate=dialog->findChild<QQuickItem*>("ps5-bitrate");
            auto* codec=dialog->findChild<QQuickItem*>("ps5-codec");
            if (!quality || !bitrate || !codec) { QCoreApplication::exit(1); return; }
            evaluate("veyra.setPreference('psQuality', '0'); veyra.setPreference('psBitrate', 7); veyra.setPreference('psCodec', 1)");
            if (quality->property("value").toString()!="720p · 30 fps" ||
                bitrate->property("value").toString()!="100 Mbps" || codec->property("value").toString()!="H.265") {
                QCoreApplication::exit(1); return;
            }
            evaluate("veyra.setPreference('psCodec', 2)");
            if (codec->property("value").toString()!="H.264") { QCoreApplication::exit(1); return; }
            evaluate("veyra.setPreference('psCodec', 1)");
            evaluate("veyra.setPreference('psQuality', -1); veyra.setPreference('psBitrate', 99)");
            if (quality->property("value").toString()!="1080p · 60 fps" ||
                bitrate->property("value").toString()!="15 Mbps") { QCoreApplication::exit(1); return; }
            click(button);
            if (!evaluate("remotePlay.status.length>0 && !remotePlay.active && veyra.running && veyra.sourceUrl.toString()===smokeMedia.toString()").toBool()) {
                QCoreApplication::exit(1); return;
            }
            if (qEnvironmentVariableIsSet("VEYRA_TEST_PS5_PAIR_LIFECYCLE")) {
                timer.stop();
                auto* pin = dialog->findChild<QQuickItem*>("ps5-pair-pin");
                evaluate("veyra.psHostDraft='127.0.0.1'; veyra.psAccountDraft='12345'");
                const auto stillPlaying = [&] {
                    return evaluate("veyra.running && veyra.sourceUrl.toString()===smokeMedia.toString()").toBool();
                };
                for (const bool cancel : {true, false}) {
                    if (!pin || !QTest::qWaitFor([&] {
                        auto* connect = dialog->property("primaryAction").value<QQuickItem*>();
                        return connect && connect->isVisible();
                    }, 2000)) { QCoreApplication::exit(1); return; }
                    pin->setProperty("text", "12345678");
                    click(dialog->property("primaryAction").value<QQuickItem*>());
                    if (!evaluate("remotePlay.pairing").toBool() || !stillPlaying()) {
                        qCritical()<<"Starting PS5 pairing interrupted the current source";
                        QCoreApplication::exit(1); return;
                    }
                    if (cancel) QMetaObject::invokeMethod(dialog, "actionTriggered", Q_ARG(QString, QString("Cancel")));
                    if (!QTest::qWaitFor([&] { return !evaluate("remotePlay.active").toBool(); }, 32500)
                        || !stillPlaying()
                        || !evaluate(cancel ? "remotePlay.status.includes('cancelled')" : "remotePlay.status.includes('failed')").toBool()) {
                        qCritical()<<"PS5 pairing did not preserve playback at the expected outcome"<<evaluate("remotePlay.status");
                        QCoreApplication::exit(1); return;
                    }
                    qInfo()<<(cancel ? "Cancelled PS5 pairing preserved playback" : "Failed PS5 pairing preserved playback");
                }
                auto* remote = context->contextProperty("remotePlay").value<QObject*>();
                if (!remote || !QMetaObject::invokeMethod(remote,"firstFrameReady") ||
                    !evaluate("!veyra.hasSource && !veyra.running").toBool()) {
                    qCritical()<<"Simulated first-frame signal did not switch the source";
                    QCoreApplication::exit(1); return;
                }
                qInfo()<<"Simulated first-frame signal switched the source";
                QCoreApplication::quit(); return;
            }
            qInfo()<<"PS5 profile uses saved valid options and falls back from invalid options";
#ifdef VEYRA_MAC_REMOTEPLAY
            if (!evaluate("veyra.volume=0.25; remotePlay.volume===0.25 && macPreferences.values().volume===0.25").toBool() ||
                !evaluate("veyra.volume=0; remotePlay.volume===0").toBool()) {
                QCoreApplication::exit(1); return;
            }
            const QString pickOutput="veyra.audioDevices.find(row => row.id && row.id !== veyra.defaultAudioOutputId)?.id || veyra.defaultAudioOutputId";
            const auto outputId=evaluate(pickOutput).toString();
            const auto defaultOutput=evaluate("veyra.defaultAudioOutputId").toString();
            if (outputId.isEmpty() || defaultOutput.isEmpty()) { QCoreApplication::exit(1); return; }
            if (evaluate(QString("veyra.setPreference('audioDevice', %1); remotePlay.audioOutputId").arg(pickOutput)).toString()!=outputId ||
                !evaluate("veyra.setPreference('audioDevice', 'missing-test-output'); remotePlay.audioOutputId===veyra.defaultAudioOutputId && veyra.audioOutputFallback").toBool()) {
                qCritical()<<"Remote Play output binding failed";
                QCoreApplication::exit(1); return;
            }
            qInfo()<<"Verified Remote Play output selection binding";
            timer.stop();
            const bool rendererOk=[&] {
                GameDisplay audioFixture;
                audioFixture.setVolume(0.25f);
                if (audioFixture.volume()!=0.25f) return false;
                audioFixture.setVolume(0);
                if (audioFixture.volume()!=0) return false;
                veyra::remoteplay::PcmBlock block;
                block.generation=1; block.rate=48000; block.channels=2; block.samples.resize(960*2);
                audioFixture.setAudioOutputId(outputId);
                if (audioFixture.audioOutputId()!=outputId ||
                    !QTest::qWaitFor([&] { return audioFixture.audio(block,10000000); },1500)) {
                    qCritical()<<"Native Remote Play renderer rejected the explicit route or PCM"; return false;
                }
                audioFixture.setAudioOutputId(defaultOutput);
                audioFixture.disciplineAudioClock(0,true);
                if (audioFixture.audioOutputId()!=defaultOutput ||
                    !QTest::qWaitFor([&] { return audioFixture.audio(block,10200000); },1500)) {
                    qCritical()<<"Native Remote Play renderer rejected the default route or PCM"; return false;
                }
                return true;
            }();
            if (!rendererOk) {
                QCoreApplication::exit(1); return;
            }
            qInfo()<<"Verified QML volume propagation and native Remote Play renderer volume";
            qInfo()<<"Verified selected and fallback Remote Play routes and PCM enqueue; distinct devices:"<< (outputId!=defaultOutput);
#endif
            qInfo()<<"Invalid PS5 connection preserved current media playback"; QCoreApplication::quit();
        }else if(step==26){
            if (!evaluate("veyra.exportTracks.some(t=>!t.compatible)").toBool() || !start->isVisible()) return;
            evaluate("veyra.toggleExportTrack(false,veyra.exportTracks.find(t=>!t.compatible).index,true)");
            click(start); ++step;
        }else if(step==27){
            if (!evaluate("!veyra.exportRunning && veyra.exportQueueModel.get(1).state==='failed'").toBool()) return;
            if (!evaluate("veyra.exportQueueModel.get(0).state==='done' && veyra.exportQueueModel.get(0).output.length>0 && veyra.exportQueueModel.get(1).note.length>0 && !veyra.exportQueueModel.retryItem(1)").toBool()) {
                QCoreApplication::exit(1); return;
            }
            evaluate("veyra.setExportTrackPolicy(false,3)");
            auto* list=page->findChild<QQuickItem*>("export-queue-list");
            QQuickItem* row=nullptr;
            if (!list || !QMetaObject::invokeMethod(list,"itemAtIndex",Q_RETURN_ARG(QQuickItem*,row),Q_ARG(int,1)) || !row) {
                qCritical()<<"Missing failed queue row"; QCoreApplication::exit(1); return;
            }
            auto* retry=row->findChild<QQuickItem*>("export-retry-1");
            if (!retry || !retry->isVisible() || !retry->isEnabled()) {
                qCritical()<<"Missing retry button"; QCoreApplication::exit(1); return;
            }
            click(retry);
            if (!evaluate("veyra.exportQueueModel.get(1).note==='' && veyra.exportQueueModel.get(1).progress===0 && veyra.exportReadyCount===1").toBool()) {
                QCoreApplication::exit(1); return;
            }
            click(start); ++step;
        }else if(step==28){
            if (!evaluate("!veyra.exportRunning && veyra.exportQueueModel.get(1).state==='done'").toBool()) return;
            const auto first=evaluate("veyra.exportQueueModel.get(0).output").toString();
            const auto second=evaluate("veyra.exportQueueModel.get(1).output").toString();
            if (first==second || QFileInfo(first).size()<=0 || QFileInfo(second).size()<=0 || output.entryList({"*.mp4"},QDir::Files).size()!=2) {
                QCoreApplication::exit(1); return;
            }
            qInfo()<<"Retried failed export only, cleared stale error and verified two published paths"<<first<<second;
            QCoreApplication::quit();
        }else if(step==22){
            auto* strip=window->findChild<QQuickItem*>("export-filmstrip");
            if (positionCheck++==20) qInfo()<<"Filmstrip"<<strip<<(strip && strip->isVisible())<<window->property("shownPage")<<evaluate("veyra.duration")<<page->property("compactTab");
            if (!strip || !strip->isVisible()) return;
            QSet<QUrl> ready;
            for (auto* tile : strip->childItems()) {
                if (positionCheck==21) qInfo()<<"tile"<<tile->property("status")<<tile->property("sourceSize")<<tile->property("source");
                if (tile->property("status").toInt()==1 && tile->property("implicitWidth").toDouble()>1)
                    ready.insert(tile->property("source").toUrl());
            }
            if (ready.size()<2) return;
            qInfo()<<"Verified decoded filmstrip at"<<ready.size()<<"distinct timestamps";
            QCoreApplication::quit();
        }else if(step>=23 && step<=25){
            auto* bar=window->findChild<QQuickItem*>("cinema-control-pill");
            auto* seek=bar ? bar->findChild<QQuickItem*>("cine-seek") : nullptr;
            auto* cover=bar ? bar->findChild<QQuickItem*>("cine-cover") : nullptr;
            auto* preview=bar ? bar->findChild<QQuickItem*>("cine-preview-frame") : nullptr;
            if (!seek || !cover || !preview || !seek->isVisible() || !evaluate("veyra.timelineSeekable").toBool()) return;
            if (step==23 && (cover->property("status").toInt()!=1 || cover->implicitWidth()<=1)) return;
            if (step>23 && (preview->property("status").toInt()!=1 || preview->implicitWidth()<=1 ||
                !preview->property("source").toUrl().path().endsWith(step==24 ? "/0" : "/4000"))) return;
            if (step==25) {
                qInfo()<<"Verified embedded cover and hover previews at 0 and 4 seconds";
                QCoreApplication::quit(); return;
            }
            QTest::mouseMove(window, seek->mapToScene(QPointF(seek->width()*(step==23 ? 0.1 : 0.6),seek->height()/2)).toPoint());
            ++step;
        }else if(step==21){
            if (!sawExportEstimate || !present(mediaOut+".mp4")) { QCoreApplication::exit(1); return; }
            qInfo()<<"Verified encoder suspension, cancellation while suspended and resume to completion";
            QCoreApplication::quit();
        }
    });
    return QCoreApplication::exec();
}

#include <QPermissions>
#include <QCamera>
#include <QJSValue>

int runCaptureUiCheck(QQmlApplicationEngine& engine, const QString& device, const QString& resolution) {
    if (engine.rootObjects().isEmpty() || device.isEmpty()) return 2;
    if (qEnvironmentVariableIsSet("VEYRA_TEST_EXISTING_CAPTURE_GRANTS")) {
        if (qApp->checkPermission(QCameraPermission{}) != Qt::PermissionStatus::Granted ||
            qApp->checkPermission(QMicrophonePermission{}) != Qt::PermissionStatus::Granted) {
            qCritical()<<"Missing existing Camera or Microphone grant before opening capture";
            return 3;
        }
        qInfo()<<"Camera and Microphone already granted before opening capture";
    }
    auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().first());
    if (!window) return 2;
    auto find = [&](const QString& name, const QString& label = {}) {
        const auto visit = [&](auto&& self, QQuickItem* item) -> QQuickItem* {
            if (!item->isVisible() || !item->isEnabled()) return nullptr;
            if (item->objectName() == name && (label.isEmpty() || item->property("text").toString() == label)) return item;
            for (auto* child : item->childItems()) if (auto* hit = self(self, child)) return hit;
            return nullptr;
        };
        return visit(visit, window->contentItem());
    };
    auto click = [&](QQuickItem* item) {
        for (auto* parent=item->parentItem(); parent; parent=parent->parentItem()) {
            if (!parent->clip() || !parent->property("contentY").isValid()) continue;
            const double y=item->mapToItem(parent,item->boundingRect().center()).y();
            if (y<0 || y>parent->height()) {
                const double maxY=qMax(0.,parent->property("contentHeight").toDouble()-parent->height());
                parent->setProperty("contentY",qBound(0.,parent->property("contentY").toDouble()+y-parent->height()/2,maxY));
            }
        }
        QTest::mouseClick(window, Qt::LeftButton, {}, item->mapToScene(item->boundingRect().center()).toPoint());
        // The menu commits after 130 ms, then its exit animation takes 450 ms.
        QTest::qWait(750);
    };
    auto enterRate = [&](const QString& value) {
        auto* field=find("capture-fps");
        if (!field) return false;
        click(field);
        QTest::keyClick(window,Qt::Key_A,Qt::ControlModifier);
        for (QChar digit : value) QTest::keyClick(window,digit.toLatin1());
        QTest::keyClick(window,Qt::Key_Return);
        return true;
    };
    auto optionsFor = [](QQuickItem* field) {
        const auto options=field->property("options");
        return options.metaType()==QMetaType::fromType<QJSValue>()
            ? options.value<QJSValue>().toVariant().toList() : options.toList();
    };
    auto select = [&](const QString& control, const QString& wanted) {
        auto* field = find(control);
        if (!field) return false;
        auto options = optionsFor(field);
        QStringList matches;
        for (const auto& row : options) {
            const auto label = row.toMap().value("label").toString();
            if (label.contains(wanted, Qt::CaseInsensitive)) matches << label;
        }
        qInfo() << control << "options" << options.size() << "matching" << matches;
        if (matches.size()!=1) return false;
        if (field->property("value").toString() == matches.first()) return true;
        click(field);
        auto* option = find("vmenu-option-label", matches.first());
        if (!option) { qCritical() << "Missing selection" << device << control; return false; }
        click(option);
        return field->property("value").toString() == matches.first();
    };
    QTest::qWait(600);
    QMetaObject::invokeMethod(window, "endIntro");
    auto* card = find("home-source-capture");
    if (!card) return 2;
    click(card);
    auto* refresh = find("capture-refresh");
    if (!refresh) return 2;
    qInfo() << "Requesting camera permission through Capture card";
    click(refresh);
    if (!QTest::qWaitFor([] { return qApp->checkPermission(QCameraPermission{}) != Qt::PermissionStatus::Undetermined; }, 180000)
        || qApp->checkPermission(QCameraPermission{}) != Qt::PermissionStatus::Granted) {
        qCritical() << "Camera permission required for Veyra"; return 3;
    }
    if (!select("capture-device",device)) return 4;
    if (!resolution.isEmpty()) {
        auto* field = find("capture-resolution");
        if (!field || !find("capture-frame-rate") || !find("capture-format") ||
            !find("capture-audio-monitor") || find("capture-driver-settings-row")) return 4;
        qInfo() << "Restored resolution" << field->property("value").toString();
        auto* entry=find("capture-custom-resolution");
        auto* apply=find("capture-custom-resolution-apply");
        if (!entry || !apply) return 4;
        const auto original=field->property("value").toString();
        const auto unsupportedResolution=qEnvironmentVariable("VEYRA_TEST_UNSUPPORTED_RESOLUTION","123 x 456");
        entry->setProperty("text",unsupportedResolution);
        click(apply);
        if (field->property("value").toString()!=original) return 4;
        qInfo()<<"Unavailable manual resolution left the selected mode unchanged:"<<unsupportedResolution;
        entry->setProperty("text",resolution);
        click(apply);
        if (field->property("value").toString()!=resolution) return 4;
        qInfo()<<"Checked unsupported and supported manual capture resolution";
        if (!select("capture-resolution",resolution)) return 4;
        if (auto* toggle=find("capture-all-rates")) {
            auto* rateField=find("capture-frame-rate");
            auto size=[&] { return optionsFor(rateField).size(); };
            const auto originalRate=rateField->property("value").toString();
            const bool initial=toggle->property("checked").toBool();
            const auto before=size();
            click(toggle);
            qInfo()<<"Capture FPS menu changed from"<<before<<"to"<<size()<<"options";
            if (initial ? size()>=before : size()<=before) return 4;
            click(toggle);
            if (size()!=before || rateField->property("value").toString()!=originalRate) return 4;
        }
        const QString rate = qEnvironmentVariable("VEYRA_TEST_CAPTURE_RATE");
        const QString pixel = qEnvironmentVariable("VEYRA_TEST_CAPTURE_PIXEL");
        if (!pixel.isEmpty()) {
            if (auto* toggle=find("capture-all-rates"); toggle && !toggle->property("checked").toBool())
                click(toggle);
        }
        if (!rate.isEmpty() && !select("capture-frame-rate",rate + ".00 FPS")) return 4;
        if (!pixel.isEmpty() && !select("capture-format",pixel)) return 4;
        const QString manual=qEnvironmentVariable("VEYRA_TEST_MANUAL_FPS");
        if (!manual.isEmpty()) {
            if (!enterRate(manual)) return 4;
            auto* backend=engine.rootContext()->contextProperty("veyra").value<QObject*>();
            if (backend->property("captureRequestedFps").toDouble()!=manual.toDouble()) return 4;
        }
    }
    if (qApp->checkPermission(QMicrophonePermission{}) == Qt::PermissionStatus::Undetermined) {
        qInfo() << "Requesting microphone access to enumerate capture audio";
        qApp->requestPermission(QMicrophonePermission{}, window, [](const QPermission&){});
        if (!QTest::qWaitFor([] { return qApp->checkPermission(QMicrophonePermission{}) != Qt::PermissionStatus::Undetermined; }, 120000)) return 3;
    }
    QTest::qWait(500);
    if (!select("capture-audio",device)) return 4;
    if (qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_PERMISSION_ORDER")) {
        QQmlExpression check(engine.rootContext(),window,
            "veyra.capturePermissionSerial=17; veyra.pendingCapturePermission=17;"
            "veyra.activeDialog=''; captureAccess.result(false,true,17);"
            "const cancelled=!veyra.isCapture && veyra.pendingCapturePermission===0;"
            "veyra.openCaptureDialog(); veyra.capturePermissionSerial=18; veyra.pendingCapturePermission=18;"
            "captureAccess.result(true,false,17); captureAccess.result(false,true,0);"
            "const pending=veyra.pendingCapturePermission===18 && !veyra.isCapture;"
            "veyra.activeDialog=''; veyra.openCaptureDialog(); cancelled && pending && veyra.pendingCapturePermission===0");
        if (!check.evaluate().toBool() || check.hasError()) return 13;
        QTest::qWait(500);
        qInfo()<<"Ignored stale permission results and kept refresh separate from connect";
    }
    auto* dialog = find("capture-dialog");
    auto* connect = dialog ? dialog->property("primaryAction").value<QQuickItem*>() : nullptr;
    if (!connect) return 2;
    qInfo() << "Connecting selected video and audio" << device;
    click(connect);
    if (!QTest::qWaitFor([] { return qApp->checkPermission(QMicrophonePermission{}) != Qt::PermissionStatus::Undetermined; }, 180000)
        || qApp->checkPermission(QMicrophonePermission{}) != Qt::PermissionStatus::Granted) return 3;
    int frames = 0;
    QSize size;
    QElapsedTimer arrival;
    const int measureSeconds=qBound(0,qEnvironmentVariableIntValue("VEYRA_TEST_CAPTURE_SECONDS"),240);
    qint64 lastReport=0;
    qint64 firstPts=-1,lastPts=-1,lastArrivalNs=0;
    qint64 longestGapNs=0;
    int stallsOver50ms=0;
    auto* backend = engine.rootContext()->contextProperty("veyra").value<QObject*>();
    if (!backend || !backend->property("isCapture").toBool()) return 5;
    auto* output = find("capture-live-output");
    auto* sink = output ? output->property("videoSink").value<QVideoSink*>() : nullptr;
    if (!sink) return 5;
    if (!output->property("monitorRunning").toBool() || output->property("monitorVolume").toReal() <= 0) {
        qCritical() << "Native capture audio preview is not running";
        return 6;
    }
    const bool capturePro = qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_PRO");
    if (capturePro) {
        QTest::mouseMove(window, QPoint(window->width()/2, 5));
        if (!QTest::qWaitFor([&] { return find("dock-page-pro") != nullptr; }, 2000)) {
            qCritical()<<"Missing Pro Mode dock entry"; return 16;
        }
        QTest::qWait(600);
        auto* pro = find("dock-page-pro");
        if (!pro) return 16;
        click(pro);
        auto* monitor = find("pro-capture-audio-monitor");
        auto* mute = find("pro-mute");
        if (window->property("page").toString()!="pro" || !find("pro-inspector") ||
            !find("pro-screenshot") || !find("audio-device") || !monitor || !mute ||
            find("pro-mode-switch") || find("list-sr") || find("pro-record-control") ||
            find("pro-replay-control") || find("pro-virtual-camera-control")) {
            qCritical()<<"Unexpected Pro Mode controls"; return 16;
        }
        auto* source = find("pro-source-button");
        if (!source) return 16;
        click(source);
        auto* menu = window->findChild<QObject*>("pro-source-menu");
        const auto items = menu ? menu->property("items").value<QJSValue>().toVariant().toList() : QVariantList{};
        QString captureLabel;
        for (const auto& item : items) {
            const auto option = item.toMap();
            const auto action = option.value("act").toString();
            if (action == "capture") captureLabel = option.value("label").toString();
            if (!QStringList{"", "capture", "ps5", "screen"}.contains(action)) return 16;
        }
        auto* capture = captureLabel.isEmpty() ? nullptr : find("vmenu-option-label", captureLabel);
        if (!capture) return 16;
        click(capture);
        if (!find("capture-dialog")) return 16;
        backend->setProperty("activeDialog", QString{});
        QTest::qWait(350);
        click(mute);
        if (output->property("monitorVolume").toDouble()!=0 || !output->property("monitorRunning").toBool()) return 16;
        click(mute);
        if (output->property("monitorVolume").toDouble()<=0) return 16;
        click(monitor);
        if (output->property("monitorRunning").toBool()) return 16;
        click(monitor);
        int liveFrames = 0;
        QObject frameObserver;
        QObject::connect(sink, &QVideoSink::videoFrameChanged, &frameObserver,
                         [&](const QVideoFrame& frame) { if (frame.isValid()) ++liveFrames; });
        if (!QTest::qWaitFor([&] { return liveFrames>=5; }, 2000) ||
            find("capture-live-output")!=output || !output->property("monitorRunning").toBool()) return 16;
        qInfo()<<"Verified Pro Mode controls and the same capture session after audio changes";
        auto* displayTab = find("pro-tab-display");
        if (!displayTab) return 16;
        click(displayTab);
        auto* aspect = find("display-aspect");
        if (!aspect || optionsFor(aspect).size()!=7) return 16;
        const auto modes = optionsFor(aspect);
        const int expectedFillModes[] = {1, 2, 0}; // VideoOutput Fit, Crop and Stretch.
        for (const int index : {1, 2, 0}) {
            if (!select("display-aspect", modes[index == 0 ? 0 : index+1].toMap().value("label").toString()) ||
                output->property("fillMode").toInt()!=expectedFillModes[index] ||
                find("capture-live-output")!=output || !output->property("monitorRunning").toBool()) return 16;
        }
        auto* zoom = find("display-view-zoom");

        const auto initialWidth = output->width();
        if (!zoom || !QMetaObject::invokeMethod(zoom,"moved",Q_ARG(double,1.5)) ||
            !QTest::qWaitFor([&]{return output->width()>initialWidth*1.45;},1000)) { qCritical()<<"Zoom geometry"<<initialWidth<<output->width(); return 16; }
        auto* pan = find("display-view-panx");
        if (!pan ||
            !QMetaObject::invokeMethod(pan,"moved",Q_ARG(double,1.0)) ||
            output->parentItem()->x()>=0) return 16;
        auto* panY = find("display-view-pany");
        if (!panY || !QMetaObject::invokeMethod(panY,"moved",Q_ARG(double,1.0)) ||
            output->parentItem()->y()>=0) return 16;
        QMetaObject::invokeMethod(backend,"applyQuickCropPreset",Q_ARG(QVariant,QVariant("overscan5")));
        if (!QTest::qWaitFor([&]{return std::abs(output->width()/initialWidth-1.10)<0.01;},1000) ||
            find("capture-live-output")!=output) return 16;
        QMetaObject::invokeMethod(backend,"applyQuickCropPreset",Q_ARG(QVariant,QVariant("reset")));
        auto* qualityTab = find("pro-tab-quality");
        if (!qualityTab) return 16;
        click(qualityTab);
        QTest::qWait(200);
        if (qEnvironmentVariableIsSet("VEYRA_TEST_APPLE_UPSCALE")) {
            auto* upscale = find("mac-ai-upscale-enabled");
            if (!upscale || !upscale->isEnabled()) {
                qCritical()<<"Apple Super Resolution is unavailable for the selected capture mode";
                return 17;
            }
            const QDir evidence(backend->property("dataDirectory").toString());
            const int cycles = qBound(1, qEnvironmentVariableIntValue("VEYRA_TEST_SR_CYCLES"), 30);
            bool hasDuration = false;
            const int requestedMs = qEnvironmentVariableIntValue("VEYRA_TEST_SR_WINDOW_MS", &hasDuration);
            const int windowMs = hasDuration ? qBound(1000, requestedMs, 60000) : 2500;
            int cycle = 0;
            const auto failStage = [&](const char* stage) {
                qCritical()<<"Apple SR failed"<<stage<<"cycle"<<cycle<<"paused"<<backend->property("paused")
                           <<"enabled"<<backend->property("appleUpscaleEnabled")<<"active"<<backend->property("appleUpscaleActive")
                           <<"size"<<sink->videoSize()<<"monitor"<<output->property("monitorRunning");
                return 17;
            };
            const auto measure = [&](const char* label, QSize expected) {
                int frames = 0;
                int wrongSize = 0;
                qint64 lastPts = -1;
                QElapsedTimer elapsed;
                qint64 lastFrameMs = 0, longestGapMs = 0;
                const auto connection = QObject::connect(sink, &QVideoSink::videoFrameChanged, window,
                    [&](const QVideoFrame& frame) {
                        if (!frame.isValid()) return;
                        if (frame.size() != expected) { ++wrongSize; return; }
                        if (frame.startTime() < 0 || frame.startTime() != lastPts) {
                            ++frames;
                            const auto now = elapsed.elapsed();
                            longestGapMs = qMax(longestGapMs, now-lastFrameMs);
                            lastFrameMs = now;
                        }
                        lastPts = frame.startTime();
                    });
                elapsed.start();
                QTest::qWait(windowMs);
                QObject::disconnect(connection);
                const auto measuredMs = elapsed.elapsed();
                longestGapMs = qMax(longestGapMs, measuredMs-lastFrameMs);
                const auto image = sink->videoFrame().toImage();
                int minimum = 255, maximum = 0;
                if (!image.isNull())
                    for (int y = 1; y < 16; ++y)
                        for (int x = 1; x < 16; ++x) {
                            const int luma = qGray(image.pixel(x*image.width()/16, y*image.height()/16));
                            minimum = qMin(minimum, luma);
                            maximum = qMax(maximum, luma);
                        }
                qInfo()<<"Apple SR"<<label<<expected<<"unique frames"<<frames<<"preview fps"
                       <<frames*1000.0/measuredMs<<"other sizes"<<wrongSize<<"snapshot luma"<<minimum<<maximum<<"cycle"<<cycle<<"window ms"<<measuredMs<<"max gap ms"<<longestGapMs;
                return frames > 10 && longestGapMs < 1000 && !wrongSize && image.size() == expected &&
                    image.save(evidence.filePath(QString::fromLatin1(label)+".png")) &&
                    window->grabWindow().save(evidence.filePath(QString::fromLatin1(label)+"-ui.png")) &&
                    find("capture-live-output")==output && output->property("monitorRunning").toBool();
            };
            if (!measure("off-before",{1280,720})) return failStage("baseline");
            for (cycle = 1; cycle <= cycles; ++cycle) {
                click(upscale);
                if (!QTest::qWaitFor([&] { return sink->videoSize()==QSize(1920,1080) &&
                    backend->property("appleUpscaleActive").toBool(); },12000)) {
                    qCritical()<<"No 1080p frame from VideoToolbox"<<backend->property("statusText")<<sink->videoSize();
                    return failStage("enable");
                }
                if (!measure("on",{1920,1080})) return failStage("on frame, snapshot or monitor");
                QMetaObject::invokeMethod(backend,"togglePlayPause");
                const auto frozen = sink->videoFrame();
                const int pausedCount = liveFrames;
                QTest::qWait(350);
                if (!backend->property("paused").toBool() || !backend->property("appleUpscaleEnabled").toBool() ||
                    liveFrames != pausedCount || frozen != sink->videoFrame()) return failStage("pause did not hold");
                QMetaObject::invokeMethod(backend,"togglePlayPause");
                if (!QTest::qWaitFor([&] { return liveFrames > pausedCount + 5 &&
                    backend->property("appleUpscaleActive").toBool(); }, 5000) ||
                    !measure("on-resumed",{1920,1080})) return failStage("resume");
                click(upscale);
                if (!QTest::qWaitFor([&] { return sink->videoSize()==QSize(1280,720) &&
                    !backend->property("appleUpscaleActive").toBool(); },2000) || !measure("off-after",{1280,720})) return failStage("disable");
            }
            // Feed a known pattern through the same scaler input and visible VideoOutput.
            auto* camera = output->findChild<QCamera*>("capture-live-camera");
            auto* session = camera ? camera->captureSession() : nullptr;
            auto* input = session ? session->videoSink() : nullptr;
            if (!input || input == sink) return 17;
            camera->stop();
            QTest::qWait(100);
            auto pattern = appleUpscaleTestPattern(input);
            if (!pattern.isValid()) return 17;
            const auto checkPattern = [&](const QImage& image, QRectF area, const QString& name) {
                if (image.isNull() || area.isEmpty()) return false;
                for (int y = 2; y < 10; ++y)
                    for (int x = 3; x < 30; ++x) {
                        int px = int(area.x()+area.width()*(32*x+16)/1280.);
                        int py = int(area.y()+area.height()*(32*y+16)/720.);
                        if (!image.valid(px,py)) return false;
                        const int value = qGray(image.pixel(px,py));
                        if ((x+y)%2 ? value < 160 : value > 90) {
                            qCritical()<<"Unexpected checker cell"<<name<<x<<y<<value;
                            return false;
                        }
                    }
                return image.save(evidence.filePath(name+".png"));
            };
            input->setVideoFrame(pattern);
            if (!QTest::qWaitFor([&]{return sink->videoFrame()==pattern;},2000)) return 17;
            const auto before = sink->videoFrame().toImage();
            if (!checkPattern(before,before.rect(),"pattern-720p")) return 17;
            click(upscale);
            auto next = appleUpscaleTestPattern(input);
            next.setStartTime(16667);
            input->setVideoFrame(next);
            if (!QTest::qWaitFor([&]{return sink->videoSize()==QSize(1920,1080) &&
                sink->videoFrame().startTime()==16667;},5000)) return 17;
            const auto after = sink->videoFrame().toImage();
            if (after.size()!=QSize(1920,1080) || !checkPattern(after,after.rect(),"pattern-1080p")) return 17;
            const auto grab = output->grabToImage();
            if (!grab || !QTest::qWaitFor([&]{return !grab->image().isNull();},3000)) return 17;
            const auto rendered = grab->image();
            auto content = output->property("contentRect").toRectF();
            const double scale = rendered.width()/output->width();
            const QRectF area(content.topLeft()*scale, content.size()*scale);
            if (!checkPattern(rendered,area,"pattern-rendered")) return 17;
            click(upscale);
            const int beforeRestart = liveFrames;
            camera->start();
            if (!QTest::qWaitFor([&]{return liveFrames > beforeRestart + 5 &&
                sink->videoSize()==QSize(1280,720);},5000)) return 17;
            qInfo()<<"Apple SR verified pause/resume, UGREEN on/off and 216 checker cells in input, 1080p output and rendered preview";
            return 0;
        }
        auto* denoise = find("mac-video-denoise");
        if (!denoise || !QMetaObject::invokeMethod(denoise,"toggled",Q_ARG(bool,true)) ||
            !backend->property("videoDenoiseEnabled").toBool()) return 16;
        auto* aa = find("mac-fxaa");
        if (!aa || !QMetaObject::invokeMethod(aa,"toggled",Q_ARG(bool,true)) ||
            !backend->property("antiAliasEnabled").toBool()) return 16;
        auto* beauty = find("mac-beauty");
        if (!beauty || !QMetaObject::invokeMethod(beauty,"toggled",Q_ARG(bool,true)) ||
            !backend->property("beautyEnabled").toBool()) return 16;
        liveFrames = 0;
        if (!QTest::qWaitFor([&]{return liveFrames>8;},2000) ||
            find("capture-live-output")!=output || !output->property("monitorRunning").toBool()) return 16;
        const QDir evidence(backend->property("dataDirectory").toString());
        beauty->setProperty("open",true);
        QTest::qWait(400);
        window->grabWindow().save(evidence.filePath("quality-ugreen.png"));
        qInfo()<<"Verified active Beauty on a live HDMI stream with audio and continuing frames";
        QMetaObject::invokeMethod(denoise,"toggled",Q_ARG(bool,false));
        QMetaObject::invokeMethod(aa,"toggled",Q_ARG(bool,false));
        QMetaObject::invokeMethod(beauty,"toggled",Q_ARG(bool,false));

        // Use fixed input pixels for the shader assertion after checking the real capture stream.
        backend->setProperty("capturePaused",true);
        QImage fixture(QSize(320,180), QImage::Format_RGB32);
        fixture.fill(QColor(165,110,78));
        for (int y=0; y<fixture.height(); ++y) {
            auto* row = reinterpret_cast<QRgb*>(fixture.scanLine(y));
            std::fill(row+fixture.width()/2,row+fixture.width(),qRgb(20,50,160));
        }
        sink->setVideoFrame(QVideoFrame(fixture));
        const auto sample = [&](const QImage& shot, qreal fraction) {
            const auto rect = output->property("contentRect").toRectF();
            const auto point = output->mapToScene({rect.x()+rect.width()*fraction,rect.center().y()});
            return shot.pixelColor((point * (qreal(shot.width())/window->width())).toPoint());
        };
        QTest::qWait(200);
        const auto before = window->grabWindow();
        QMetaObject::invokeMethod(beauty,"toggled",Q_ARG(bool,true));
        QTest::qWait(200);
        auto* brightness = find("mac-beauty-brighten");
        if (!brightness || !QMetaObject::invokeMethod(brightness,"moved",Q_ARG(double,0.9))) return 16;
        QTest::qWait(250);
        const auto after = window->grabWindow();
        const auto originalSkin = sample(before,0.25);
        const auto brightenedSkin = sample(after,0.25);
        if (originalSkin.red()<100 || brightenedSkin.red()<originalSkin.red()+8 ||
            sample(before,0.75)!=sample(after,0.75)) {
            qCritical()<<"Beauty pixel check failed"<<originalSkin<<brightenedSkin<<sample(before,0.75)<<sample(after,0.75);
            return 16;
        }
        before.save(evidence.filePath("beauty-off.png"));
        after.save(evidence.filePath("beauty-on.png"));
        QMetaObject::invokeMethod(brightness,"moved",Q_ARG(double,0.0));
        QMetaObject::invokeMethod(beauty,"toggled",Q_ARG(bool,false));
        backend->setProperty("capturePaused",false);
        qInfo()<<"Beauty pixel check brightened the skin swatch and preserved the blue swatch";
        qInfo()<<"Verified live HDMI FXAA, denoise, zoom, pan, overscan and reset";
        qInfo()<<"Verified HDMI Fit, Fill/Crop and Stretch with the same live output and audio monitor";
    }
    const auto connection = QObject::connect(sink, &QVideoSink::videoFrameChanged, window, [&](const QVideoFrame& frame) {
        if (!frame.isValid()) return;
        ++frames;
        size = frame.size();
        if (frames==1) { firstPts=frame.startTime(); arrival.start(); }
        const auto now=arrival.nsecsElapsed();
        if (frames>1) {
            const auto gap=now-lastArrivalNs;
            longestGapNs=qMax(longestGapNs,gap);
            if (gap>50000000) {
                ++stallsOver50ms;
                if (measureSeconds)
                    qInfo("capture-gap elapsed_s=%.3f ms=%.2f fullscreen=%d pts_gap_ms=%.2f", now/1.e9, gap/1.e6,
                          window->visibility()==QWindow::FullScreen,
                          lastPts>=0 && frame.startTime()>=lastPts ? (frame.startTime()-lastPts)/1000. : -1.);
            }
        }
        lastArrivalNs=now;
        lastPts=frame.startTime();
        if (measureSeconds && lastArrivalNs-lastReport>=10000000000LL) {
            qInfo("capture-video-timing elapsed_s=%.3f pts_s=%.3f frames=%d",lastArrivalNs/1.e9,
                  firstPts>=0 && lastPts>=firstPts ? (lastPts-firstPts)/1.e6 : -1.,frames);
            lastReport=lastArrivalNs;
        }
    });
    const bool fullscreenTest=qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_FULLSCREEN");
    std::unique_ptr<QWindow> nativeControl;
    const auto fullscreenMode=qEnvironmentVariable("VEYRA_TEST_CAPTURE_FULLSCREEN");
    const bool maximizeVeyra=fullscreenMode=="maximize-veyra";
    const bool maximizeThenFullscreen=fullscreenMode=="maximize-fullscreen-veyra";
    const bool resizeVeyra=fullscreenMode=="resize-veyra";
    const bool resizeControl=fullscreenMode=="resize-control" || resizeVeyra;
    if (fullscreenMode=="native-control" || fullscreenMode=="resize-control") {
        nativeControl=std::make_unique<QWindow>(window->screen());
        nativeControl->setFlags(window->flags());
        nativeControl->setGeometry(window->geometry());
        nativeControl->setTitle("Veyra fullscreen timing control");
        nativeControl->show();
        qInfo()<<"Fullscreen control uses a Qt window with no scene";
    }
    auto* fullscreenWindow=nativeControl ? nativeControl.get() : window;
    const QRect originalGeometry=fullscreenWindow->geometry();
    const QRect expandedGeometry=fullscreenWindow->screen()->availableGeometry();
    const QPointer<QQuickItem> originalPreview=output;
    int requests=0, transitions=0;
    QTimer fullscreenTimer, guiTimer;
    qint64 previousGuiNs=0;
    const auto visibility=QObject::connect(fullscreenWindow,&QWindow::visibilityChanged,window,[&](QWindow::Visibility state) {
        if (!fullscreenTest || resizeControl || maximizeVeyra || maximizeThenFullscreen || !requests) return;
        ++transitions;
        qInfo("capture-fullscreen state elapsed_s=%.3f fullscreen=%d",arrival.nsecsElapsed()/1.e9,state==QWindow::FullScreen);
    });
    if (fullscreenTest || capturePro) {
        guiTimer.setTimerType(Qt::PreciseTimer);
        QObject::connect(&guiTimer,&QTimer::timeout,window,[&] {
            if (!arrival.isValid()) return;
            const auto now=arrival.nsecsElapsed();
            const auto interval=now-previousGuiNs;
            if (previousGuiNs && interval>30000000)
                qInfo("capture-gui-gap elapsed_s=%.3f ms=%.2f",now/1.e9,interval/1.e6);
            previousGuiNs=now;
        });
        guiTimer.start(10);
    }
    if (fullscreenTest) {
        QObject::connect(&fullscreenTimer,&QTimer::timeout,window,[&] {
            ++requests;
            const auto begin=arrival.nsecsElapsed();
            qInfo("capture-fullscreen request elapsed_s=%.3f",begin/1.e9);
            if (resizeControl) {
                const auto target=requests%2 ? fullscreenWindow->screen()->availableGeometry() : originalGeometry;
                if (resizeVeyra) window->setProperty("fullTarget",true);
                fullscreenWindow->setGeometry(target);
                if (resizeVeyra) {
                    if (requests%2==0) window->setProperty("fullTarget",false);
                    const auto* host=window->findChild<QQuickItem*>("videoHost");
                    qInfo()<<"capture-resize geometry"<<window->geometry()<<"video viewport"
                           <<(host ? host->size() : QSizeF{});
                }
                if (fullscreenWindow->geometry()==target && fullscreenWindow->visibility()!=QWindow::FullScreen)
                    ++transitions;
            } else if (nativeControl) fullscreenWindow->setVisibility(
                fullscreenWindow->visibility()==QWindow::FullScreen ? QWindow::Windowed : QWindow::FullScreen);
            else {
                const bool maximize=maximizeVeyra || (maximizeThenFullscreen && (requests==1 || requests==4));
                QMetaObject::invokeMethod(window,maximize ? "toggleMaximized" : "toggleFullscreen");
            }
            if (maximizeVeyra || maximizeThenFullscreen) {
                const bool expanded=maximizeThenFullscreen ? requests<4 : requests%2;
                const bool fullscreen=maximizeThenFullscreen && requests==2;
                const auto target=expanded ? expandedGeometry : originalGeometry;
                QTimer::singleShot(maximizeThenFullscreen ? 1200 : 250,&fullscreenTimer,[&,expanded,fullscreen,target] {
                    if (window->property("maximized").toBool()==expanded
                        && window->property("fullscreen").toBool()==fullscreen
                        && (fullscreen || window->geometry()==target))
                        ++transitions;
                    qInfo()<<"capture-resize maximize"<<window->property("maximized").toBool()
                           <<"fullscreen"<<window->property("fullscreen").toBool()<<window->geometry()<<target;
                });
            }
            qInfo("capture-fullscreen call elapsed_s=%.3f ms=%.2f",arrival.nsecsElapsed()/1.e9,
                  (arrival.nsecsElapsed()-begin)/1.e6);
            if (requests==4) fullscreenTimer.stop();
        });
        fullscreenTimer.start(4000);
    }
    const bool live = QTest::qWaitFor([&] { return frames >= 60 && lastArrivalNs>=measureSeconds*1000000000LL; },
                                     15000+measureSeconds*1000);
    fullscreenTimer.stop();
    guiTimer.stop();
    QObject::disconnect(visibility);
    QObject::disconnect(connection);
    qInfo() << "Live preview frames" << frames << size;
    if (measureSeconds)
        qInfo("capture-callback-gaps elapsed_s=%.3f max_ms=%.2f over_50ms=%d",
              lastArrivalNs/1.e9,longestGapNs/1.e6,stallsOver50ms);
    if (!live) return 5;
    if (fullscreenTest && (requests!=4 || transitions!=4 || fullscreenWindow->visibility()==QWindow::FullScreen)) {
        qCritical()<<"Fullscreen comparison did not complete its four transitions"<<requests<<transitions;
        return 5;
    }
    nativeControl.reset();
    if ((resizeVeyra || maximizeVeyra || maximizeThenFullscreen) && (!originalPreview || find("capture-live-output")!=originalPreview ||
                       fullscreenWindow->geometry()!=originalGeometry || !output->property("monitorRunning").toBool())) {
        qCritical()<<"Resizing did not preserve capture, audio monitor and original geometry";
        return 5;
    }
    if (resizeVeyra || maximizeVeyra || maximizeThenFullscreen)
        qInfo()<<"Verified original window geometry, live preview and audio monitor after resizing";
    if (!resolution.isEmpty()) {
        const QString actual = QString("%1 × %2").arg(size.width()).arg(size.height());
        const double fps = lastPts > firstPts ? (frames-1)*1e6/double(lastPts-firstPts)
            : lastArrivalNs > 0 ? (frames-1)*1e9/double(lastArrivalNs) : 0;
        qInfo() << "Actual mode" << actual << (lastPts > firstPts ? "timestamp FPS" : "callback FPS") << fps;
        const double requested=qEnvironmentVariable("VEYRA_TEST_MANUAL_FPS").toDouble();
        const double target = requested>0 ? requested : qEnvironmentVariableIntValue("VEYRA_TEST_CAPTURE_RATE");
        if (target > 0 && std::abs(fps-target) > target * 0.10) return 5;
        if (actual!=resolution || fps<=0 || !output->property("profileSaved").toBool()) return 5;
        if (qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_IMAGE_SIGNAL")) {
            const auto image = sink->videoFrame().toImage();
            if (image.isNull()) { qCritical()<<"Capture frame was not readable"; return 5; }
            int minimum = 255, maximum = 0;
            for (int row = 1; row < 16; ++row) {
                for (int col = 1; col < 16; ++col) {
                    const int luma = qGray(image.pixel(col*image.width()/16, row*image.height()/16));
                    minimum = qMin(minimum, luma);
                    maximum = qMax(maximum, luma);
                }
            }
            qInfo()<<"HDMI preview luma range (15×15 samples, frame not saved)"<<minimum<<maximum;
            if (maximum-minimum < 8) { qCritical()<<"Capture frame had no visible contrast"; return 5; }
        }
        if (qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_PAUSE")) {
            QTest::keyClick(window,Qt::Key_Space);
            if (!backend->property("paused").toBool() || !output->property("monitorRunning").toBool() ||
                output->property("monitorVolume").toDouble()!=0) return 11;
            const auto frozen=sink->videoFrame();
            QSignalSpy framesWhilePaused(sink,&QVideoSink::videoFrameChanged);
            QMetaObject::invokeMethod(backend,"openCaptureDialog");
            QTest::qWait(1000);
            auto* pausedPreview=find("capture-preview");
            if (!frozen.isValid() || sink->videoFrame()!=frozen || !framesWhilePaused.isEmpty() ||
                !pausedPreview || pausedPreview->property("signalLevel").toString()!="idle" ||
                backend->property("capturePreviewFps").toDouble()!=-1) {
                qCritical()<<"Capture preview did not retain the last frame while paused"; return 11;
            }
            backend->setProperty("activeDialog",QString{});
            QTest::qWait(300);
            QTest::keyClick(window,Qt::Key_Space);
            if (!QTest::qWaitFor([&] { return framesWhilePaused.size()>=5; },3000) ||
                backend->property("paused").toBool() || find("capture-live-output")!=output ||
                !output->property("monitorRunning").toBool() || output->property("monitorVolume").toDouble()<=0) return 11;
            qInfo()<<"Capture freeze retained one frame, muted monitoring and resumed on the same session";
        }
        if (qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_JPEG")) {
            const auto path=QDir(QCoreApplication::arguments()[4]).filePath("frame.JPEG");
            engine.rootContext()->setContextProperty("captureTestJpeg",QUrl::fromLocalFile(path));
            QSignalSpy notices(backend,SIGNAL(notice(QString,bool)));
            QQmlExpression save(engine.rootContext(),window,"veyra.saveCurrentFrame(captureTestJpeg)");
            save.evaluate();
            QImageReader reader(path);
            reader.setDecideFormatFromContent(true);
            if (save.hasError() || notices.size()!=1 || notices.last().at(1).toBool() ||
                reader.format()!="jpeg" || reader.read().size()!=size) return 10;
            QFile input(path);
            if (!input.open(QIODevice::ReadOnly)) return 10;
            const auto original=input.readAll();
            input.close();
            save.evaluate();
            if (notices.size()!=2 || !notices.last().at(1).toBool() ||
                !input.open(QIODevice::ReadOnly) || input.readAll()!=original) return 10;
            qInfo()<<"Verified capture JPEG and preserved existing file on retry";
        }
        QSettings store(QDir(QCoreApplication::arguments()[4]).filePath("preferences.ini"),QSettings::IniFormat);
        const auto saved=store.value("capture").toMap();
        const auto profiles=saved.value("profiles").toMap();
        const auto profile=profiles.value(saved.value("lastDevice").toString()).toMap();
        qInfo() << "Saved card profile" << profile.value("resolution") << "known cards" << profiles.size();
        if (qEnvironmentVariableIsSet("VEYRA_TEST_MANUAL_FPS") &&
            (profile.value("requestedFps").toDouble()!=requested ||
             std::abs(profile.value("rate").toDouble()-qEnvironmentVariableIntValue("VEYRA_TEST_CAPTURE_RATE"))>0.001)) return 7;
        if (profile.value("resolution").toString()!=QString("%1x%2").arg(size.width()).arg(size.height())
            || profile.value("audio").toString().isEmpty()) return 7;
        QMetaObject::invokeMethod(backend,"openCaptureDialog");
        if (!QTest::qWaitFor([&] {
            auto* image=find("capture-preview-image");
            return image && image->property("status").toInt()==1 && image->implicitWidth()>1;
        },3000)) return 8;
        qInfo()<<"Verified capture dialog poster from the live card";
        if (!QTest::qWaitFor([&] {
            auto* preview=find("capture-preview");
            const double measured=backend->property("capturePreviewFps").toDouble();
            return preview && measured>0 && std::abs(measured-fps)<fps*0.12
                && preview->property("signalLevel").toString()=="ok"
                && preview->property("details").toString().contains(QString::number(measured,'f',2)+" fps");
        },5000)) return 8;
        qInfo()<<"Verified capture dialog measured FPS"<<backend->property("capturePreviewFps").toDouble();
        if (qEnvironmentVariableIsSet("VEYRA_TEST_PS5_PAIR_LIFECYCLE")) {
            auto* remote = engine.rootContext()->contextProperty("remotePlay").value<QObject*>();
            backend->setProperty("psHostDraft", "127.0.0.1");
            backend->setProperty("psAccountDraft", "12345");
            QMetaObject::invokeMethod(backend,"openPs5Dialog");
            QTest::qWait(650);
            auto* dialog = window->findChild<QQuickItem*>("ps5-dialog");
            auto* button = dialog ? dialog->property("primaryAction").value<QQuickItem*>() : nullptr;
            auto* pin = dialog ? dialog->findChild<QQuickItem*>("ps5-pair-pin") : nullptr;
            if (!remote || !button || !pin) { qCritical()<<"Missing PS5 controls during capture"; return 12; }
            QPointer<QQuickItem> liveOutput = output;
            QSignalSpy framesAfterPairing(sink,&QVideoSink::videoFrameChanged);
            pin->setProperty("text", "12345678");
            QTest::mouseClick(window, Qt::LeftButton, {}, button->mapToScene(button->boundingRect().center()).toPoint());
            if (!remote->property("pairing").toBool() || !liveOutput || !backend->property("isCapture").toBool()) {
                qCritical()<<"Pairing did not start with HDMI active"<<remote->property("status");
                return 12;
            }
            QMetaObject::invokeMethod(dialog,"actionTriggered",Q_ARG(QString,QString("Cancel")));
            if (!QTest::qWaitFor([&] { return !remote->property("active").toBool() && framesAfterPairing.size()>=5; },3000)
                || !liveOutput || !liveOutput->property("monitorRunning").toBool()
                || !remote->property("status").toString().contains("cancelled")) {
                qCritical()<<"HDMI did not continue after cancelling PS5 pairing"<<remote->property("status");
                return 12;
            }
            qInfo()<<"Cancelling PS5 pairing kept the same live HDMI preview and audio monitor";
        }
        const auto reconnectRate=qEnvironmentVariableIntValue("VEYRA_TEST_RECONNECT_RATE");
        if (reconnectRate>0) {
            QQmlExpression missing(engine.rootContext(),window,
                "veyra.updateCaptureDraft({audio:'missing-test-audio'}); veyra.captureAudioChoice === -4 && veyra.captureAudioInputs.some(o=>o.id===-4 && o.disabled)");
            if (!missing.evaluate().toBool() || missing.hasError()) return 9;
            QSignalSpy warnings(backend,SIGNAL(notice(QString,bool)));
            auto* initialDialog=find("capture-dialog");
            auto* firstButton=initialDialog ? initialDialog->property("primaryAction").value<QQuickItem*>() : nullptr;
            if (!firstButton) return 9;
            click(firstButton);
            store.sync();
            if (warnings.isEmpty() || !warnings.last().at(1).toBool() || find("capture-live-output")!=output ||
                !output->property("monitorRunning").toBool() || store.value("capture").toMap()!=saved) return 9;
            qInfo()<<"Missing audio input reported; active capture and saved profile preserved";
            if (!select("capture-audio",device)) return 9;
            if (!select("capture-frame-rate",QString::number(reconnectRate)+".00 FPS")) return 9;
            auto* reopened=find("capture-dialog");
            auto* button=reopened ? reopened->property("primaryAction").value<QQuickItem*>() : nullptr;
            if (!button) return 9;
            click(button);
            QPointer<QQuickItem> resumed=find("capture-live-output");
            auto* newSink=resumed ? resumed->property("videoSink").value<QVideoSink*>() : nullptr;
            if (!newSink || !resumed->property("monitorRunning").toBool()) return 9;
            QElapsedTimer clock;
            clock.start();
            int count=0;
            const auto observer=QObject::connect(newSink,&QVideoSink::videoFrameChanged,window,[&](const QVideoFrame& f){
                if (f.isValid() && f.size()==size) ++count;
            });
            QTest::qWait(10000);
            QObject::disconnect(observer);
            const double measured=count*1000./clock.elapsed();
            store.sync();
            const auto restored=store.value("capture").toMap().value("profiles").toMap().value(saved.value("lastDevice").toString()).toMap();
            qInfo()<<"After reconnect: requested FPS"<<reconnectRate<<"callback FPS"<<measured<<"frames"<<count;
            if (std::abs(measured-reconnectRate)>reconnectRate*.08 ||
                std::abs(restored.value("rate").toDouble()-reconnectRate)>.001 ||
                restored.value("audio")!=profile.value("audio") || !resumed || !resumed->property("monitorRunning").toBool()) return 9;
            qInfo()<<"Verified reconnect video rate, audio monitor and persisted card profile";
        }
        if (qEnvironmentVariableIsSet("VEYRA_TEST_REJECT_FPS")) {
            if (!enterRate(qEnvironmentVariable("VEYRA_TEST_REJECT_FPS"))) return 9;
            QSignalSpy notices(backend,SIGNAL(notice(QString,bool)));
            QPointer<QQuickItem> previousOutput(output);
            auto* reopened=find("capture-dialog");
            auto* reconnect=reopened ? reopened->property("primaryAction").value<QQuickItem*>() : nullptr;
            if (!reconnect) return 9;
            click(reconnect);
            if (notices.isEmpty() || !notices.last().at(1).toBool()
                || backend->property("activeDialog").toString()!="capture"
                || !previousOutput || find("capture-live-output")!=previousOutput
                || !output->property("monitorRunning").toBool()) return 9;
            QSignalSpy received(sink,&QVideoSink::videoFrameChanged);
            if (!QTest::qWaitFor([&]{return received.size()>=5;},2000)) return 9;
            store.sync();
            if (store.value("capture").toMap()!=saved) return 9;
            qInfo()<<"Rejected unavailable FPS; same video sink still delivering frames, audio monitor running, saved card profile unchanged";
        }
        if (qEnvironmentVariableIsSet("VEYRA_TEST_CAPTURE_ERROR")) {
            auto* camera=output->findChild<QCamera*>("capture-live-camera");
            QPointer<QQuickItem> oldOutput(output);
            QSignalSpy errors(backend,SIGNAL(notice(QString,bool)));
            if (!camera) return 12;
            emit camera->errorOccurred(QCamera::CameraError,"Test capture device error");
            if (!QTest::qWaitFor([&] { return !oldOutput && backend->property("activeDialog").toString()=="capture"; },3000) ||
                backend->property("isCapture").toBool() || backend->property("openingSource").toBool() ||
                errors.isEmpty() || errors.last().at(0).toString()!="Test capture device error" ||
                !errors.last().at(1).toBool()) return 12;
            store.sync();
            if (store.value("capture").toMap()!=saved) return 12;
            auto* dialog=find("capture-dialog");
            auto* button=dialog ? dialog->property("primaryAction").value<QQuickItem*>() : nullptr;
            if (!button) return 12;
            click(button);
            auto* resumed=find("capture-live-output");
            auto* resumedSink=resumed ? resumed->property("videoSink").value<QVideoSink*>() : nullptr;
            if (!resumedSink || !resumed->property("monitorRunning").toBool()) return 12;
            QSignalSpy framesAfterError(resumedSink,&QVideoSink::videoFrameChanged);
            if (!QTest::qWaitFor([&] { return framesAfterError.size()>=5; },3000)) return 12;
            qInfo()<<"Camera error closed the failed session, preserved the profile and reconnected to the live card";
        }
        return 0;
    }
    return QCoreApplication::exec();
}
