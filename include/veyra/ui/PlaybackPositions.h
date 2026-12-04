#pragma once
#include <QDateTime>
#include <QVariantMap>

namespace veyra::ui {
inline void updatePlaybackPosition(QVariantMap& positions, const QString& file, double at, double duration) {
    if (at >= 0.5 && at < duration - 0.5)
        positions[file] = QVariantMap{{"at", at}, {"t", QDateTime::currentSecsSinceEpoch()}};
    else
        positions.remove(file);
    while (positions.size() > 40) {
        auto oldest = positions.begin();
        for (auto it = positions.begin(); it != positions.end(); ++it)
            if (it.value().toMap().value("t").toLongLong() < oldest.value().toMap().value("t").toLongLong())
                oldest = it;
        positions.erase(oldest);
    }
}
}
