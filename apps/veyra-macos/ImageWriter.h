#pragma once
#include <QColorSpace>
#include <QImageWriter>
#include <QPainter>

inline bool writeStillImage(QImageWriter& writer, const QImage& image) {
    if (writer.format()!="jpg" || !image.hasAlphaChannel()) return writer.write(image);
    QImage opaque(image.size(),QImage::Format_RGB32);
    opaque.setColorSpace(image.colorSpace());
    opaque.fill(Qt::white);
    QPainter painter(&opaque);
    painter.drawImage(0,0,image);
    painter.end();
    return writer.write(opaque);
}
