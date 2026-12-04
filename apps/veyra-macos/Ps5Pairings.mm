#include "Ps5Pairings.h"
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <cstring>
#ifdef VEYRA_UI_TEST
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#include "GameDisplay.h"
#include "RemoteSession.h"
#include "veyra/remoteplay/Discovery.h"
#include <QDebug>
#include <QUuid>
#endif

namespace {
constexpr size_t recordSize = 1 + 8 + 16 + 16;
#ifdef VEYRA_UI_TEST
QString fixtureScope;
#endif

NSMutableDictionary* query(const QString& host) {
    NSString* bundle = NSBundle.mainBundle.bundleIdentifier ?: @"org.veyra.media";
    NSString* service = [bundle stringByAppendingString:@".ps5.pairings"];
#ifdef VEYRA_UI_TEST
    service = [service stringByAppendingString:fixtureScope.toNSString()];
#endif
    NSMutableDictionary* result = [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                      (__bridge id)kSecAttrService: service} mutableCopy];
    if (!host.isEmpty()) result[(__bridge id)kSecAttrAccount] = host.toNSString();
    return result;
}
}

#ifdef VEYRA_UI_TEST
int verifyPs5Pairings() {
    using namespace veyra::remoteplay;
    fixtureScope = QStringLiteral(".fixture-") + QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QString first = QStringLiteral("127.0.0.1");
    const QString second = QStringLiteral("192.0.2.12");
    struct Cleanup {
        const QString& first;
        const QString& second;
        ~Cleanup() { Ps5Pairings::forget(first); Ps5Pairings::forget(second); }
    } cleanup{first, second};
    PairingCredentials credentials;
    credentials.accountId[0] = 11;
    credentials.registrationKey[0] = '1';
    if (const auto status = Ps5Pairings::save(first, credentials)) {
        qCritical() << "Isolated fixture Keychain write failed" << status;
        return 1;
    }
    if (Ps5Pairings::save(second, credentials)) return 2;
    credentials.sessionKey[0] = 29;
    if (Ps5Pairings::save(first, credentials)) return 3;
    int status = 0;
    const auto list = Ps5Pairings::hosts(status);
    if (status || list != QStringList{first, second}) return 4;
    auto loaded = Ps5Pairings::load(first, status);
    if (status || !loaded || loaded->accountId != credentials.accountId ||
        loaded->registrationKey != credentials.registrationKey || loaded->sessionKey != credentials.sessionKey) return 5;
    NativeConnectRequest request;
    request.host = first.toStdString();
    request.credentials = std::move(*loaded);
    const auto wake = wakeLocalPs5(request);
    if (!wake.ok) { qCritical() << "Loopback wake request failed" << wake.code; return 6; }
#ifdef VEYRA_MAC_SDL_GAMEPAD
    RemoteSession remote;
    remote.refreshSavedConsoles();
    bool handedOff = false;
    QObject::connect(&remote, &RemoteSession::firstFrameReady, &remote, [&] { handedOff = true; });
    const auto windows = NSApp.windows.count;
    remote.startHdmiController(first);
    if (!remote.hdmiController() || NSApp.windows.count != windows || handedOff) {
        qCritical() << "HDMI controller mode did not start independently of video" << remote.status();
        return 9;
    }
    remote.stopHdmiController();
    if (remote.active() || remote.hdmiControllerState() != QLatin1String("off") || handedOff) return 10;
    qInfo() << "Verified controller-only session starts and stops without a new window or HDMI handoff";
#endif
    if (Ps5Pairings::forget(first) || Ps5Pairings::forget(second)) return 7;
    if (!Ps5Pairings::hosts(status).isEmpty() || status) return 8;
    qInfo() << "Verified isolated PS5 pairings create, update, list, read, wake and forget";
    GameDisplay display;
    AVSampleBufferDisplayLayer* layer = nil;
    for (NSWindow* window in NSApp.windows) {
        if ([window.contentView.layer isKindOfClass:AVSampleBufferDisplayLayer.class]) {
            layer = (AVSampleBufferDisplayLayer*)window.contentView.layer;
            break;
        }
    }
    const auto uses = [&](int mode, AVLayerVideoGravity gravity) {
        display.setAspectMode(mode);
        return [layer.videoGravity isEqualToString:gravity];
    };
    if (!uses(0, AVLayerVideoGravityResizeAspect) || !uses(2, AVLayerVideoGravityResizeAspectFill)
        || !uses(3, AVLayerVideoGravityResize) || !uses(99, AVLayerVideoGravityResizeAspect)) return 11;
    qInfo() << "Verified PS5 native video layer Fit, Fill/Crop and Stretch mappings";
    if (display.disciplineAudioClock(100000000, false) ||
        !display.disciplineAudioClock(100000000, true)) return 12;
    qInfo() << "Verified only the audio timebase reset invalidates video references";
    return 0;
}
#endif

namespace Ps5Pairings {
QStringList hosts(int& status) {
    auto* attributes = query({});
    attributes[(__bridge id)kSecReturnAttributes] = @YES;
    attributes[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitAll;
    CFTypeRef result = nullptr;
    status = SecItemCopyMatching((__bridge CFDictionaryRef)attributes, &result);
    if (status == errSecItemNotFound) status = errSecSuccess;
    NSArray* items = CFBridgingRelease(result);
    QStringList found;
    for (NSDictionary* item in items) {
        const auto host = QString::fromNSString(item[(__bridge id)kSecAttrAccount]);
        if (veyra::remoteplay::validHost(host.toStdString())) found.append(host);
    }
    found.sort(Qt::CaseInsensitive);
    return found;
}

std::optional<veyra::remoteplay::PairingCredentials> load(const QString& host, int& status) {
    status = errSecParam;
    if (!veyra::remoteplay::validHost(host.toStdString())) return {};
    auto* attributes = query(host);
    attributes[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef result = nullptr;
    status = SecItemCopyMatching((__bridge CFDictionaryRef)attributes, &result);
    NSData* data = CFBridgingRelease(result);
    if (status != errSecSuccess) return {};
    const auto* bytes = static_cast<const unsigned char*>(data.bytes);
    if (data.length != recordSize || bytes[0] != 1) { status = errSecDecode; return {}; }
    veyra::remoteplay::PairingCredentials credentials;
    std::memcpy(credentials.accountId.data(), bytes + 1, credentials.accountId.size());
    std::memcpy(credentials.registrationKey.data(), bytes + 9, credentials.registrationKey.size());
    std::memcpy(credentials.sessionKey.data(), bytes + 25, credentials.sessionKey.size());
    return credentials;
}

int save(const QString& host, const veyra::remoteplay::PairingCredentials& credentials) {
    if (!veyra::remoteplay::validHost(host.toStdString())) return errSecParam;
    unsigned char bytes[recordSize]{1};
    std::memcpy(bytes + 1, credentials.accountId.data(), credentials.accountId.size());
    std::memcpy(bytes + 9, credentials.registrationKey.data(), credentials.registrationKey.size());
    std::memcpy(bytes + 25, credentials.sessionKey.data(), credentials.sessionKey.size());
    NSData* data = [NSData dataWithBytesNoCopy:bytes length:recordSize freeWhenDone:NO];
    auto* attributes = query(host);
    attributes[(__bridge id)kSecValueData] = data;
    auto status = SecItemAdd((__bridge CFDictionaryRef)attributes, nullptr);
    if (status == errSecDuplicateItem) {
        [attributes removeObjectForKey:(__bridge id)kSecValueData];
        NSDictionary* update = @{(__bridge id)kSecValueData: data};
        status = SecItemUpdate((__bridge CFDictionaryRef)attributes, (__bridge CFDictionaryRef)update);
    }
    for (volatile auto& byte : bytes) byte = 0;
    return status;
}

int forget(const QString& host) {
    if (!veyra::remoteplay::validHost(host.toStdString())) return errSecParam;
    const auto status = SecItemDelete((__bridge CFDictionaryRef)query(host));
    return status == errSecItemNotFound ? errSecSuccess : status;
}
}
