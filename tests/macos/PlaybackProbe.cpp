// Sample-only decoder/scheduler observation. No speaker, camera, or microphone.
#include <QAudioBufferOutput>
#include <QAudioBuffer>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QMediaPlayer>
#include <QVideoSink>
#include <QVideoFrame>
#include <QTimer>
#include <QFileInfo>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

int main(int argc, char** argv) {
    QGuiApplication app(argc, argv);
    if (argc != 2 || !QFileInfo::exists(app.arguments()[1])) return 2;
    QMediaPlayer player;
    QVideoSink video;
    QAudioBufferOutput audio;
    player.setVideoSink(&video);
    player.setAudioBufferOutput(&audio);
    QElapsedTimer clock;
    clock.start();
    qint64 audioTime = -1, audioHost = -1, videoHost = -1, videoPts = -1;
    quint64 frameCount = 0, audioCount = 0;
    std::vector<double> offsets, gaps;
    QObject::connect(&audio, &QAudioBufferOutput::audioBufferReceived, &app, [&](const QAudioBuffer& b) {
        if (!b.isValid() || b.startTime() < 0) return;
        audioTime = b.startTime(); audioHost = clock.nsecsElapsed(); ++audioCount;
    });
    QObject::connect(&video, &QVideoSink::videoFrameChanged, &app, [&](const QVideoFrame& f) {
        if (!f.isValid()) return;
        const auto now = clock.nsecsElapsed();
        if (videoHost >= 0) gaps.push_back((now-videoHost)/1e6);
        if (audioHost >= 0 && f.startTime() >= 0)
            offsets.push_back((audioTime-f.startTime())/1000.0 + (now-audioHost)/1e6);
        videoPts = f.startTime(); videoHost = now; ++frameCount;
    });
    auto quantile = [](auto& values, double p) {
        if (values.empty()) return std::numeric_limits<double>::quiet_NaN();
        std::sort(values.begin(),values.end()); return values[size_t((values.size()-1)*p)];
    };
    auto report = [&] {
        double median = quantile(offsets,0.5);
        for (auto& value : offsets) value = std::abs(value);
        printf("elapsed_ms=%lld frames=%llu audio_blocks=%llu video_pts_us=%lld av_median_ms=%.3f av_abs_p95_ms=%.3f frame_gap_p95_ms=%.3f\n",
            clock.elapsed(),frameCount,audioCount,videoPts,median,quantile(offsets,0.95),quantile(gaps,0.95));
        fflush(stdout); offsets.clear(); gaps.clear();
    };
    QTimer timer;
    QObject::connect(&timer,&QTimer::timeout,&app,report); timer.start(60000);
    QObject::connect(&player,&QMediaPlayer::errorOccurred,&app,[&]{qCritical()<<player.errorString(); app.exit(1);});
    QObject::connect(&player,&QMediaPlayer::mediaStatusChanged,&app,[&](auto state) {
        if (state == QMediaPlayer::EndOfMedia) {
            report();
            app.exit(frameCount > 0 && audioCount > 0 &&
                     std::abs(videoPts/1000-player.duration()) < 250 ? 0 : 1);
        }
    });
    player.setSource(QUrl::fromLocalFile(QFileInfo(app.arguments()[1]).absoluteFilePath()));
    player.play();
    return app.exec();
}
