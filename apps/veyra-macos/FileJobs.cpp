#include "FileJobs.h"
#include "ImageWriter.h"
#include "veyra/ui/UiLanguage.h"
#include <AudioToolbox/AudioServices.h>
#include "veyra/engine/ExportFilename.h"
#include <QCoreApplication>
#include <QGuiApplication>
#include <QScreen>
#include <QWindow>
#include <QRegion>
#include <QDir>
#include <QClipboard>
#include <QBuffer>
#include <QDesktopServices>
#include "veyra/ui/SponsorLinks.h"
#include <QFileInfo>
#include <QJsonDocument>
#include <QTimer>
#include <QImageReader>
#include <QImageWriter>
#include <QVideoFrame>
#include <cstdio>
#include <cerrno>
#include <cstring>
#include <utility>

static QString helper() {
    return QCoreApplication::applicationDirPath() + "/../Helpers/veyra-media";
}
static void cancelProbe(QProcess*& active, QObject* receiver) {
    auto* probe = std::exchange(active, nullptr);
    if (!probe) return;
    probe->disconnect(receiver);
    if (probe->state() == QProcess::NotRunning) {
        probe->deleteLater();
        return;
    }
    QObject::connect(probe, &QProcess::finished, probe, &QObject::deleteLater);
    QObject::connect(probe, &QProcess::started, probe, &QProcess::kill);
    QObject::connect(probe, &QProcess::errorOccurred, probe, [probe](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) probe->deleteLater();
    });
    probe->kill();
}
void FileJobs::copyText(const QString& text) {
    QGuiApplication::clipboard()->setText(text);
}
void FileJobs::playCompletionSound() {
    AudioServicesPlayAlertSound(kSystemSoundID_UserPreferredAlert);
}
bool FileJobs::openSponsorLink(const QString& id) {
    for (const auto& [key, link] : veyra::ui::sponsorLinks)
        if (id == QLatin1StringView(key)) return QDesktopServices::openUrl(QUrl(QString::fromLatin1(link)));
    return false;
}
QVariantMap FileJobs::describe(QUrl url) {
    QFileInfo info(url.toLocalFile());
    return {{"path",info.filePath()},{"label",url.isLocalFile()?info.fileName():url.host()},
            {"exists",url.isLocalFile()&&info.isFile()}};
}
QRect FileJobs::availableScreen(int x, int y) {
    auto* screen=QGuiApplication::screenAt(QPoint(x,y));
    if (!screen) screen=QGuiApplication::primaryScreen();
    return screen ? screen->availableGeometry() : QRect(0,0,1280,800);
}
void FileJobs::setWindowMask(QObject* window, QRectF rect) {
    if (auto* w=qobject_cast<QWindow*>(window)) w->setMask(QRegion(rect.toAlignedRect()));
}
QString FileJobs::capturePoster(QVideoSink* sink, bool flipVertical) const {
    if (!sink) return {};
    QImage poster = sink->videoFrame().toImage().scaled(320, 180, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    if (poster.isNull()) return {};
    if (flipVertical) poster = poster.mirrored(false, true);
    QBuffer png;
    if (!png.open(QIODevice::WriteOnly) || !poster.save(&png, "PNG")) return {};
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.data().toBase64());
}
bool FileJobs::saveFrame(QVideoSink* sink, QUrl output, bool flipVertical) {
    const auto frame=sink ? sink->videoFrame() : QVideoFrame{};
    const auto transfer=frame.surfaceFormat().colorTransfer();
    if (transfer==QVideoFrameFormat::ColorTransfer_ST2084||transfer==QVideoFrameFormat::ColorTransfer_STD_B67) {
        message=tr("HDR frame export needs a colour-managed image format");
        emit changed();
        return false;
    }
    const auto image = frame.toImage();
    return saveImage(flipVertical ? image.mirrored(false, true) : image, output);
}
bool FileJobs::saveStill(QUrl source,QUrl output) {
    QImageReader reader(source.toLocalFile());
    reader.setAutoTransform(true);
    return saveImage(reader.read(),output);
}
bool FileJobs::saveImage(const QImage& image,QUrl output) {
    const QFileInfo dest(output.toLocalFile());
    QTemporaryDir temp(dest.absolutePath()+"/.veyra-XXXXXX");
    auto format=dest.suffix().toLower().toLatin1();
    if (format=="jpeg") format="jpg";
    const auto path=temp.filePath("frame");
    bool saved=false;
    if (busy() || !output.isLocalFile()) message=tr("Cannot save to this destination now");
    else if (image.isNull()) message=tr("No decoded frame available");
    else if (format!="png" && format!="jpg") message=tr("Choose PNG or JPEG for frame export.");
    else if (!temp.isValid()) message=temp.errorString();
    else {
        QImageWriter writer(path,format);
        if(!writeStillImage(writer,image)) message=writer.errorString();
        else if(renamex_np(QFile::encodeName(path),QFile::encodeName(dest.absoluteFilePath()),RENAME_EXCL)!=0)
            message=errno==EEXIST ? tr("目标文件已存在，请换一个文件名") : QString::fromLocal8Bit(strerror(errno));
        else { message=tr("Saved %1").arg(dest.fileName()); saved=true; }
    }
    emit changed();
    return saved;
}
FileJobs::FileJobs() {
    connect(&worker, &QProcess::finished, this, &FileJobs::finish);
    connect(&worker, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) { errors = worker.errorString(); finish(-1, QProcess::CrashExit); }
    });
    connect(&worker, &QProcess::readyReadStandardError, this, [this] {
        errors = (errors + QString::fromUtf8(worker.readAllStandardError())).right(4096);
    });
    connect(&worker, &QProcess::readyReadStandardOutput, this, [this] {
        progress += worker.readAllStandardOutput();
        qsizetype newline;
        while ((newline = progress.indexOf('\n')) >= 0) {
            const auto line = progress.first(newline).trimmed();
            progress.remove(0, newline + 1);
            if (line.startsWith("duration_us=")) durationUs = line.mid(12).toLongLong();
            else if (line.startsWith("skipped_tracks="))
                skippedTracks=veyra::ui::i18n::text(QString::fromUtf8(QByteArray::fromBase64(line.mid(15))));
            else if (line.startsWith("frame=")) frames = line.mid(6).toInt();
            else if (line.startsWith("out_time_us=") && durationUs > 0 && !suspended) {
                bool valid;
                const auto position = line.mid(12).toLongLong(&valid);
                if (valid) {
                    fraction = qBound(fraction, double(position) / durationUs, 1.);
                    const double elapsed = (activeMs + clock.elapsed()) / 1000.;
                    etaSeconds = fraction > 0.001 ? elapsed * (1 - fraction) / fraction : 0;
                }
            } else if (line.startsWith("out_time=")) {
                message = QFileInfo(current.input).fileName() + "  " + QString::fromLatin1(line.mid(9));
                emit changed();
            }
        }
    });
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this] {
        pending.clear();
        const auto probes = findChildren<QProcess*>(QString{}, Qt::FindDirectChildrenOnly);
        for (auto* probe : probes) {
            probe->disconnect(this);
            probe->kill();
        }
        for (auto* probe : probes) {
            if (probe->state() == QProcess::Starting && probe->waitForStarted(500))
                probe->kill();
            if (probe->state() != QProcess::NotRunning)
                probe->waitForFinished(1000);
        }
        if (worker.state() != QProcess::NotRunning) {
            cancelled = true;
            worker.closeWriteChannel();
            worker.waitForFinished();
        }
    });
}
void FileJobs::inspectPlayback(QUrl input) {
    emit thumbnailSourceChanged(input.toLocalFile());
    cancelProbe(playbackInspector, this);
    if (!input.isLocalFile()) return;
    auto* probe = playbackInspector = new QProcess(this);
    connect(probe, &QProcess::finished, this, [this, probe, input](int code, QProcess::ExitStatus status) {
        playbackInspector = nullptr;
        if (status == QProcess::NormalExit && code == 0)
            emit playbackTracksReady(input, QJsonDocument::fromJson(probe->readAllStandardOutput()).toVariant().toMap());
        probe->deleteLater();
    });
    probe->start(helper(), {"playback-tracks", input.toLocalFile(), {}, "-1", "0", "0"});
}
void FileJobs::inspectDuration(int itemId, QUrl input) {
    auto* probe=new QProcess(this);
    auto finish=[this,probe,itemId](double seconds) {
        probe->deleteLater();
        emit durationReady(itemId,seconds);
    };
    connect(probe,&QProcess::finished,this,[probe,finish](int code,QProcess::ExitStatus status) {
        finish(code==0 && status==QProcess::NormalExit ? probe->readAllStandardOutput().trimmed().toDouble() : 0);
    });
    connect(probe,&QProcess::errorOccurred,this,[finish](QProcess::ProcessError error) {
        if (error==QProcess::FailedToStart) finish(0);
    });
    probe->start(helper(),{"duration",input.toLocalFile(),{}, "-1","0","0"});
}
void FileJobs::inspect(QUrl input, QString format, double from, double until) {
    cancelProbe(inspector, this);
    exportTracks.clear();
    emit tracksChanged();
    if (!input.isLocalFile()) return;
    inspector = new QProcess(this);
    auto* probe = inspector;
    connect(probe, &QProcess::finished, this, [this, probe] {
        exportTracks=QJsonDocument::fromJson(probe->readAllStandardOutput()).toVariant().toList();
        for (auto& row : exportTracks) {
            auto values=row.toMap();
            values["action"]=veyra::ui::i18n::text(values.value("action").toString());
            row=values;
        }
        inspector = nullptr;
        probe->deleteLater();
        emit tracksChanged();
    });
    const bool video=format=="mp4" || format=="mkv";
    probe->start(helper(), {video ? "inspect-"+format : "tracks", input.toLocalFile(), {}, "-1",
                            QString::number(from,'g',15),QString::number(until,'g',15)});
}
bool FileJobs::single(QString input, QString output, int audio, double from, double until) {
    if (busy()) return false;
    pending.append({input, output, audio, from, until});
    succeeded = failed = 0; cancelled = false; running = true; lastFailure.clear();
    next();
    return true;
}
bool FileJobs::start(QList<QUrl> files, QUrl directory, QString format, int audio, double from, double until, bool hevc, int rateControl, int bitrateMbps, int resolution, QString videoAudio, QString subtitles) {
    static const QSet<QString> formats={"png","jpg","mp4","mkv","flac","m4a","wav"};
    if (busy() || files.isEmpty() || !directory.isLocalFile() || !formats.contains(format)) return false;
    const QDir dir(directory.toLocalFile());
    QSet<QString> reserved;
    for (const auto& url : files) {
        const auto input = url.toLocalFile();
        const auto path=veyra::engine::nextExportPath(dir.filesystemPath(),QFileInfo(input).filesystemFilePath(),
            ("."+format).toStdString(),[&](const auto& candidate){
                const QFileInfo info(candidate);
                return reserved.contains(info.absoluteFilePath().toCaseFolded()) || info.exists() || info.isSymLink();
            });
        const auto output=QFileInfo(path).absoluteFilePath();
        reserved.insert(output.toCaseFolded());
        pending.append({input,output,audio,from,until,hevc && format == "mp4",rateControl,bitrateMbps,resolution,videoAudio,subtitles});
    }
    succeeded = failed = 0; cancelled = false; running = true; lastFailure.clear();
    next();
    return true;
}
void FileJobs::next() {
    if (pending.isEmpty()) {
        running = false;
        message = tr("%1 succeeded, %2 failed").arg(succeeded).arg(failed)
                  + (cancelled ? tr(" · Cancelled") : QString()) + (failed ? "\n" + lastFailure : QString())
                  + (skippedTracks.isEmpty() ? QString() : "\n"+skippedTracks);
        emit changed(); emit complete(!failed && !cancelled);
        return;
    }
    current = pending.takeFirst();
    const QFileInfo dest(current.output);
    staging = std::make_unique<QTemporaryDir>(dest.absolutePath() + "/.veyra-XXXXXX");
    errors.clear(); progress.clear(); skippedTracks.clear(); publishedOutput.clear();
    durationUs = activeMs = frames = 0;
    fraction = etaSeconds = 0;
    clock.start();
    if (dest.exists() || !staging->isValid()) {
        errors = dest.exists() ? tr("Destination already exists") : staging->errorString();
        finish(-1, QProcess::NormalExit);
        return;
    }
    message = QFileInfo(current.input).fileName();
    emit changed();
    worker.start(helper(), {"--controlled", dest.suffix().toLower(), current.input, staging->filePath(dest.fileName()),
                            QString::number(current.audio),QString::number(current.from,'g',15),
                            QString::number(current.until,'g',15), current.hevc ? "hevc" : "default",
                            QString::number(current.rateControl), QString::number(current.bitrateMbps), QString::number(current.resolution), current.videoAudio, current.subtitles});
}
void FileJobs::finish(int code, QProcess::ExitStatus state) {
    if (!staging) return;
    suspended = false;
    bool ok = !cancelled && code == 0 && state == QProcess::NormalExit;
    if (ok) {
        const auto tmp = staging->filePath(QFileInfo(current.output).fileName());
        ok = QFileInfo(tmp).size() > 0 &&
             renamex_np(QFile::encodeName(tmp), QFile::encodeName(current.output), RENAME_EXCL) == 0;
        if (!ok) errors = tr("Could not publish output: %1").arg(QString::fromLocal8Bit(strerror(errno)));
    }
    if (ok) { ++succeeded; publishedOutput=current.output; }
    else if (!cancelled) { ++failed; lastFailure = QFileInfo(current.input).fileName() + ": " + errors.trimmed(); }
    staging.reset();
    QTimer::singleShot(0, this, &FileJobs::next);
}
bool FileJobs::pause(bool enabled) {
    if (cancelled || worker.state() != QProcess::Running) return false;
    if (enabled == suspended) return true;
    if (worker.write(enabled ? "p" : "r", 1) != 1) return false;
    if (enabled) activeMs += clock.elapsed();
    else clock.restart();
    suspended = enabled;
    emit changed();
    return true;
}
void FileJobs::cancel() {
    if (!busy()) return;
    cancelled = true;
    pending.clear();
    worker.closeWriteChannel();
}
