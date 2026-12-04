#pragma once

#include "veyra/remoteplay/ChiakiBackend.h"
#include <QStringList>
#include <optional>

namespace Ps5Pairings {
QStringList hosts(int& status);
std::optional<veyra::remoteplay::PairingCredentials> load(const QString& host, int& status);
int save(const QString& host, const veyra::remoteplay::PairingCredentials& credentials);
int forget(const QString& host);
}
