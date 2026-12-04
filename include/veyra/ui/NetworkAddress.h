#pragma once
#include <QUrl>

namespace veyra::ui {
inline QString normalizedNetworkAddress(const QString& address) {
    const QUrl url(address.trimmed(), QUrl::StrictMode);
    const auto scheme = url.scheme();
    const bool datagram = scheme == "udp" || scheme == "rtp";
    if (!url.isValid() || url.host().isEmpty() || (datagram && url.port() <= 0) ||
        !(datagram || scheme == "http" || scheme == "https" || scheme == "rtsp")) return {};
    return url.adjusted(QUrl::RemoveFragment).toString(QUrl::FullyEncoded);
}
}
