#pragma once

#include <QQuickImageProvider>
#include <QString>

#include <cstdint>
#include <mutex>

namespace veyra::ui {

// Image.asynchronous keeps demux and software decode off the QML render thread.
// This decoder owns its own FFmpeg context and never reads the playback swapchain.
class ThumbnailProvider final : public QQuickImageProvider {
public:
    ThumbnailProvider();
    static QString fileId(const QString& path, int generation, double seconds) {
        if (path.isEmpty()) return {};
        return QStringLiteral("image://veyra-thumb/file/%1/%2/%3")
            .arg(generation)
            .arg(QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)))
            .arg(qint64(qMax(0., seconds) * 1000.));
    }
    void setSource(const QString& path);
    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    static QImage frameAt(const QString& path, int64_t milliseconds);
    static QImage coverArt(const QString& path);
    std::mutex mutex_;
    QString source_;
};

} // namespace veyra::ui
