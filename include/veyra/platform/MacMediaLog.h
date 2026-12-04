#pragma once
#include <QDebug>
#include <QString>
#include <string>

namespace veyra::log {
inline void info(const char* tag, const std::string& message) {
    qInfo().noquote() << tag << QString::fromStdString(message);
}
inline void warn(const char* tag, const std::string& message) {
    qWarning().noquote() << tag << QString::fromStdString(message);
}
inline void error(const char* tag, const std::string& message) {
    qCritical().noquote() << tag << QString::fromStdString(message);
}
}
