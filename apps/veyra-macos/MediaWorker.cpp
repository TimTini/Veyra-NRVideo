#include "veyra/engine/ExportStreams.h"
#include "veyra/pipeline/ResolutionPlan.h"
#include <QCoreApplication>
#include "ImageWriter.h"
#include <QScopeGuard>
#include <QJsonObject>
#include <QJsonDocument>
#include <QJsonArray>
#include <QFileInfo>
#include <QTemporaryFile>
#include <QImageReader>
#include <QImageWriter>
#include <QPainter>
#include <cstdio>
#include <cmath>
#include <unistd.h>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <sys/wait.h>
extern "C" {
#include <libavformat/avformat.h>
}

static int fail(const QString& message) {
    fprintf(stderr, "%s\n", qPrintable(message));
    return 1;
}

static QString writeTrimmedSubtitles(const QString& input, const QString& path,
                                    veyra::engine::ExportMediaOptions options,
                                    double start, double end) {
    AVFormatContext* mux = nullptr;
    const auto filename = QFile::encodeName(path);
    const auto container = options.container == veyra::engine::ExportContainer::Matroska ? "matroska" : "mp4";
    if (avformat_alloc_output_context2(&mux, nullptr, container, filename.constData()) < 0)
        return QStringLiteral("Unable to create the trimmed subtitle container.");
    const auto cleanup = qScopeGuard([&] { avio_closep(&mux->pb); avformat_free_context(mux); });
    options.audio.policy = veyra::engine::ExportTrackPolicy::None;
    std::atomic<bool> cancel{false};
    std::wstring error;
    veyra::engine::ExportStreams tracks;
    if (!tracks.prepare(input.toStdWString(), mux, options, -1, start, end, cancel, error))
        return QString::fromStdWString(error);
    if (avio_open(&mux->pb, filename.constData(), AVIO_FLAG_WRITE) < 0 ||
        avformat_write_header(mux, nullptr) < 0)
        return QStringLiteral("Unable to open the trimmed subtitle container.");
    const double duration = end - start;
    for (double through = 10; through < duration; through += 10) {
        if (!tracks.writeUntil(through, start, false, error)) return QString::fromStdWString(error);
    }
    if (!tracks.writeUntil(duration, start, true, error)) return QString::fromStdWString(error);
    if (av_write_trailer(mux) < 0 || avio_closep(&mux->pb) < 0)
        return QStringLiteral("Unable to finish the trimmed subtitle container.");
    return {};
}

// Qt monitors the controller's exit. Only the encoder receives stop/continue.
static int controlledExport(char** argv) {
    const pid_t encoder = fork();
    if (encoder < 0) { perror("fork"); return 1; }
    if (encoder == 0) {
        const int fd = open("/dev/null", O_RDONLY);
        if (fd < 0 || dup2(fd, STDIN_FILENO) < 0) _exit(126);
        if (fd != STDIN_FILENO) close(fd);
        execv(argv[0], argv);
        _exit(127);
    }
    int status;
    pollfd control{STDIN_FILENO, POLLIN, 0};
    for (;;) {
        const auto result = waitpid(encoder, &status, WNOHANG);
        if (result == encoder) return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
        if (result < 0 && errno != EINTR) return 1;
        const int ready = poll(&control, 1, 50);
        if (ready == 0 || (ready < 0 && errno == EINTR)) continue;
        char command;
        if (ready > 0 && read(STDIN_FILENO, &command, 1) == 1) {
            if (command == 'p' || command == 'r')
                kill(encoder, command == 'p' ? SIGSTOP : SIGCONT);
            continue;
        }
        kill(encoder, SIGKILL);
        while (waitpid(encoder, &status, 0) < 0 && errno == EINTR) {}
        return 1;
    }
}

int main(int argc, char** argv) {
    if (argc > 2 && std::strcmp(argv[1], "--controlled") == 0) {
        argv[1] = argv[0];
        return controlledExport(argv + 1);
    }
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() != 7 && args.size() != 8 && args.size() != 10 && args.size() != 11 && args.size() != 13) return fail("Invalid export arguments.");
    bool validResolution;
    const int resolution=args.value(10,"0").toInt(&validResolution);
    if (!validResolution || resolution<0 || resolution>6) return fail("Invalid export resolution.");
    bool validRate, validBitrate;
    const int rateControl=args.value(8,"2").toInt(&validRate);
    const int bitrateMbps=args.value(9,"8").toInt(&validBitrate);
    if (!validRate || rateControl<0 || rateControl>2 || !validBitrate || bitrateMbps<1 || bitrateMbps>300)
        return fail("Invalid rate control or video bitrate.");
    const auto codec = args.value(7, "default");
    if (codec != "default" && !(codec == "hevc" && args[1] == "mp4")) return fail("Unsupported codec for this output.");
    const bool inspectTracks=args[1]=="inspect-mkv" || args[1]=="inspect-mp4";
    const QString format = inspectTracks ? args[1].mid(8) : args[1], input = args[2], output = args[3];
    bool validIndex;
    const int audio = args[4].toInt(&validIndex);
    bool validFrom,validUntil;
    const auto from=args[5].toDouble(&validFrom),until=args[6].toDouble(&validUntil);
    if (!validFrom||!validUntil||!std::isfinite(from)||!std::isfinite(until)||from<0||until<0||(until>0&&until<=from))
        return fail("Invalid time range.");
    if (!validIndex || audio < -1 || !QFileInfo(input).isFile() || QFileInfo::exists(output))
        return fail("Invalid input, output or audio stream index.");

    if (format == "png" || format == "jpg") {
        if (from||until) return fail("A time range is only available for audio or video.");
        QImageReader reader(input);
        reader.setAutoTransform(true);
        auto image = reader.read();
        if (image.isNull()) return fail(reader.errorString());
        if (reader.supportsAnimation() && reader.imageCount() != 1)
            return fail("Animated image conversion requires a video output.");
        QImageWriter writer(output, format.toLatin1());
        return writeStillImage(writer,image) ? 0 : fail(writer.errorString());
    }

    QStringList ff = {"-nostdin", "-hide_banner", "-loglevel", "error", "-n",
                      "-progress", "pipe:1"};
    if (from>0) ff << "-ss" << args[5];
    ff << "-i" << input;
    QTemporaryFile subtitleFile;
    QString audioMap = audio < 0 ? "0:a:0" : QString("0:%1").arg(audio);
    AVFormatContext* source = nullptr;
    if (avformat_open_input(&source, QFile::encodeName(input).constData(), nullptr, nullptr) < 0)
        return fail("Unable to open input.");
    const auto close = qScopeGuard([&]{ avformat_close_input(&source); });
    if (avformat_find_stream_info(source, nullptr) < 0) return fail("Unreadable stream metadata.");
    if (format=="duration") {
        printf("%.6f\n",source->duration>0 ? double(source->duration)/AV_TIME_BASE : 0.);
        return 0;
    }
    if (source->duration>0 && from>=source->duration/double(AV_TIME_BASE)) return fail("Start is past end of media.");
    if (audio >= 0 && (unsigned(audio) >= source->nb_streams ||
            source->streams[audio]->codecpar->codec_type != AVMEDIA_TYPE_AUDIO))
        return fail("Selected audio stream does not exist.");
    if (format == "playback-tracks") {
        QJsonArray audioInfo, subtitles;
        for (unsigned i = 0; i < source->nb_streams; ++i) {
            const auto* st = source->streams[i];
            const auto type = st->codecpar->codec_type;
            if (type != AVMEDIA_TYPE_AUDIO && type != AVMEDIA_TYPE_SUBTITLE) continue;
            auto tag = [&](const char* name) {
                const auto* entry = av_dict_get(st->metadata, name, nullptr, 0);
                return entry ? QString::fromUtf8(entry->value) : QString{};
            };
            (type == AVMEDIA_TYPE_AUDIO ? audioInfo : subtitles).append(
                QJsonObject{{"language", tag("language")}, {"title", tag("title")}, {"channels", st->codecpar->ch_layout.nb_channels}});
        }
        const auto json = QJsonDocument(QJsonObject{{"audio",audioInfo},{"subtitle",subtitles}}).toJson(QJsonDocument::Compact);
        return fwrite(json.constData(),1,json.size(),stdout) == size_t(json.size()) ? 0 : 1;
    }
    if (format == "tracks") {
        QJsonArray rows;
        for (unsigned i = 0; i < source->nb_streams; ++i) {
            const auto* st = source->streams[i];
            const bool isAudio=st->codecpar->codec_type==AVMEDIA_TYPE_AUDIO;
            if (!isAudio && st->codecpar->codec_type!=AVMEDIA_TYPE_SUBTITLE) continue;
            const auto* lang = av_dict_get(st->metadata, "language", nullptr, 0);
            rows.append(QJsonObject{{"index",int(i)},{"audio",isAudio},{"codec",avcodec_get_name(st->codecpar->codec_id)},
                {"channels",st->codecpar->ch_layout.nb_channels},{"language",lang ? lang->value : ""},{"compatible",true}});
        }
        const auto json=QJsonDocument(rows).toJson(QJsonDocument::Compact);
        return fwrite(json.constData(),1,json.size(),stdout)==size_t(json.size()) ? 0 : 1;
    }
    if (format == "mkv" || format == "mp4") {
        using namespace veyra::engine;
        ExportMediaOptions options;
        options.container = format == "mkv" ? ExportContainer::Matroska : ExportContainer::Mp4;
        options.audio.policy = ExportTrackPolicy::All;
        if (audio >= 0) {
            options.audio.policy = ExportTrackPolicy::Selected;
            options.audio.count = 1;
            options.audio.indices[0] = audio;
        }
        options.subtitles.policy = ExportTrackPolicy::All;
        auto parseSelection = [&](const QString& spec, AVMediaType type, ExportTrackSelection& selection) {
            if (spec.isEmpty()) return true; // Older CLI callers supply the single audio index.
            selection = {};
            if (spec=="all") selection.policy=ExportTrackPolicy::All;
            else if (spec=="none") selection.policy=ExportTrackPolicy::None;
            else {
                selection.policy=ExportTrackPolicy::Selected;
                for (const auto& token : spec.split(',')) {
                    bool ok;
                    const int i=token.toInt(&ok);
                    if (!ok || i<0 || unsigned(i)>=source->nb_streams || source->streams[i]->codecpar->codec_type!=type
                        || selection.count>=selection.indices.size()) return false;
                    selection.indices[selection.count++]=i;
                }
            }
            return selection.valid();
        };
        if (!parseSelection(args.value(11),AVMEDIA_TYPE_AUDIO,options.audio) ||
            !parseSelection(args.value(12),AVMEDIA_TYPE_SUBTITLE,options.subtitles))
            return fail("Invalid audio or subtitle selection.");
        const auto selectedAudio=options.audio;
        // MP4 transcodes audio to AAC, so only validate subtitle compatibility.
        if (format == "mp4") options.audio.policy = ExportTrackPolicy::None;
        std::atomic<bool> cancel{false};
        const auto probe = ExportStreams::probe(input.toStdWString(), options, from, until, cancel);
        if (!probe.error.empty()) return fail(QString::fromStdWString(probe.error));
        if (inspectTracks) {
            QJsonArray rows;
            for (const auto& t : probe.tracks) {
                const QString action=t.audio && format=="mp4" ? QStringLiteral("AAC") : QString::fromStdWString(t.action);
                rows.append(QJsonObject{{"index",t.index},{"audio",t.audio},{"codec",QString::fromStdString(t.codec)},
                    {"channels",t.channels},{"language",QString::fromStdString(t.language)},{"compatible",t.compatible},{"action",action}});
            }
            const auto json=QJsonDocument(rows).toJson(QJsonDocument::Compact);
            return fwrite(json.constData(),1,json.size(),stdout)==size_t(json.size()) ? 0 : 1;
        }
        if (!probe.skipped.empty()) {
            const auto warning=QString::fromStdWString(probe.skipped).toUtf8();
            fprintf(stdout,"skipped_tracks=%s\n",warning.toBase64().constData());
            fprintf(stderr,"%s\n",warning.constData());
            fflush(stdout);
        }
        const bool trimSubtitles = (from > 0 || until > 0) &&
            std::any_of(probe.tracks.begin(), probe.tracks.end(), [](const auto& track) {
                return track.subtitle && track.selected && track.compatible;
            });
        if (trimSubtitles) {
            const double duration = source->duration > 0 ? double(source->duration) / AV_TIME_BASE : until;
            const double end = until > 0 ? std::min(until, duration) : duration;
            if (end <= from) return fail("The source has no usable duration for trimming subtitle tracks.");
            const double origin = source->start_time == AV_NOPTS_VALUE ? 0 : double(source->start_time) / AV_TIME_BASE;
            subtitleFile.setFileTemplate(QFileInfo(output).absolutePath() + "/subtitles-XXXXXX");
            if (!subtitleFile.open()) return fail(subtitleFile.errorString());
            subtitleFile.close();
            const auto error = writeTrimmedSubtitles(input, subtitleFile.fileName(), options, origin + from, origin + end);
            if (!error.isEmpty()) return fail(error);
            ff << "-i" << subtitleFile.fileName();
        }
        if (until > 0) ff << "-t" << QString::number(until-from,'g',15);
        ff << "-map" << (format == "mkv" ? "0:v" : "0:V:0");
        for (const auto& track : probe.tracks) {
            const bool keep=track.audio ? selectedAudio.policy==ExportTrackPolicy::All || selectedAudio.contains(track.index)
                                        : !trimSubtitles && track.subtitle && track.selected;
            if (keep && track.compatible) ff << "-map" << QString("0:%1").arg(track.index);
        }
        ff << "-map_metadata" << "0" << "-map_chapters" << "0" << "-c" << "copy";
        if (trimSubtitles) ff << "-map" << "1:s";
        if (format == "mkv") ff << "-map" << "0:t?";
        int subtitle = 0;
        for (const auto& t : probe.tracks) if (!trimSubtitles && t.subtitle && t.selected && t.compatible) {
            if (t.converted) ff << QString("-c:s:%1").arg(subtitle) << (format == "mp4" ? "mov_text" : "ass");
            ++subtitle;
        }
        const bool encodeVideo = format == "mp4" || (format == "mkv" && (from > 0 || until > 0));
        if (encodeVideo) {
            for (unsigned i = 0; i < source->nb_streams; ++i) {
                const auto* cp = source->streams[i]->codecpar;
                if (cp->codec_type == AVMEDIA_TYPE_VIDEO &&
                    (cp->color_trc == AVCOL_TRC_SMPTE2084 || cp->color_trc == AVCOL_TRC_ARIB_STD_B67))
                    return fail("Export the full source as MKV to retain HDR.");
            }
            if (codec == "hevc") ff << "-tag:v" << "hvc1";
            if (resolution) {
                const auto box=veyra::pipeline::srTargetExtent(static_cast<veyra::pipeline::SrTarget>(resolution-1));
                const QString factor=QString("max(1,min(%1/iw,%2/ih))").arg(box.width).arg(box.height);
                ff << "-vf" << QString("scale=w='max(2,2*trunc(iw*%1/2+0.000001))':h='max(2,2*trunc(ih*%1/2+0.000001))':flags=lanczos").arg(factor);
            } else {
                // VideoToolbox can round odd source dimensions down when encoding 4:2:0.
                ff << "-vf" << "pad=ceil(iw/2)*2:ceil(ih/2)*2:0:0";
            }
            ff << "-fps_mode:v" << "passthrough" << "-c:v" << (codec == "hevc" ? "hevc_videotoolbox" : "h264_videotoolbox") << "-allow_sw" << "1";
            if (rateControl == 2) ff << "-b:v" << "0" << "-q:v" << "65";
            else {
                ff << "-b:v" << QString::number(bitrateMbps) + "M";
                if (rateControl == 0) ff << "-constant_bit_rate" << "1";
            }
            if (format == "mp4") ff << "-c:a" << "aac" << "-movflags" << "+faststart";
            else ff << "-c:a" << "flac";
        }
    } else if (format == "wav" || format == "flac" || format == "m4a") {
        if (until > 0) ff << "-t" << QString::number(until-from,'g',15);
        if (audio < 0) {
            for (unsigned i = 0; i < source->nb_streams; ++i) {
                const auto* stream = source->streams[i];
                if (stream->codecpar->codec_type == AVMEDIA_TYPE_AUDIO && (stream->disposition & AV_DISPOSITION_DEFAULT)) {
                    audioMap = QString("0:%1").arg(i);
                    break;
                }
            }
        }
        ff << "-map" << audioMap << "-vn" << "-sn" << "-dn" << "-c:a"
           << (format == "wav" ? "pcm_s24le" : format == "flac" ? "flac" : "aac");
    } else return fail("Unknown export format.");
    ff << output;
    QList<QByteArray> bytes{QFile::encodeName(QCoreApplication::applicationDirPath() + "/ffmpeg")};
    for (const auto& arg : ff) bytes.append(arg.toUtf8());
    std::vector<char*> command;
    for (auto& part : bytes) command.push_back(part.data());
    command.push_back(nullptr);
    const double sourceEnd = source->duration > 0 ? source->duration / double(AV_TIME_BASE) : until;
    const double end = until > 0 ? std::min(until, sourceEnd) : sourceEnd;
    if (end > from) {
        printf("duration_us=%lld\n", static_cast<long long>((end - from) * AV_TIME_BASE));
        fflush(stdout);
    }
    execv(command[0], command.data());
    return fail("Could not start the bundled FFmpeg encoder.");
}
