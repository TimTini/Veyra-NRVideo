#pragma once
#include <QDateTime>
#include <QDir>

namespace veyra::ui {
inline QString screenshotPath(const QString& folder) {
    if (folder.isEmpty() || !QDir().mkpath(folder)) return {};
    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss-zzz"));
    return QDir(folder).filePath(QStringLiteral("veyra-%1.png").arg(stamp));
}
}
