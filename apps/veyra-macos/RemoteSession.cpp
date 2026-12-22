#include "RemoteSession.h"
#include "GameDisplay.h"
#include "Ps5Pairings.h"
#include "veyra/remoteplay/ChiakiBackend.h"
#include "veyra/remoteplay/Discovery.h"
#ifdef VEYRA_MAC_SDL_GAMEPAD
#include "veyra/remoteplay/ControllerInput.h"
#endif
#include "veyra/remoteplay/StreamRecovery.h"
#include "GameAudioClock.h"
#include <QTimer>
#include <QGuiApplication>
#include <future>
#include <cmath>
#include <algorithm>
#include <utility>

using namespace veyra::remoteplay;
struct RemoteSession::Impl {
    QTimer timer;
    SessionInbox inbox;
    ChiakiBackend backend;
    NativeConnectRequest request;
    std::stop_source cancel;
    std::future<PairResult> pairing;
    QTimer discoveryTimer;
    std::stop_source discoveryCancel;
    std::future<DiscoveryReport> discovery;
    std::future<BackendResult> waking;
    QVariantList consoles;
    QString discoveryStatus;
    QVariantList savedConsoles;
    QStringList savedHosts;
    QString pairingStoreStatus;
    std::unique_ptr<GameDisplay> display;
    Sequence16Extender sequence;
    RemotePlayClock clock;
    StreamRecovery recovery;
    GameAudioClock audioClock;
    Generation generation=0;
    HostTime origin=0;
    bool viewOnly=false;
    float volume=1;
    QString audioOutputId;
    bool running=false,login=false,stopping=false,hasPair=false,resetAudio=false;
    bool handoffPending=false;
    bool controlOnly=false;
    uint64_t controlVideoCallbacks=0;
    QString controlState=QStringLiteral("off");
    ControllerState previousController;
#ifdef VEYRA_MAC_SDL_GAMEPAD
    ControllerInput controller;
    bool controllerStarted=false;
#endif
    QString message;
};
RemoteSession::RemoteSession():d(std::make_unique<Impl>()) {
    d->timer.setTimerType(Qt::PreciseTimer);
    connect(&d->timer,&QTimer::timeout,this,&RemoteSession::poll);
    connect(&d->discoveryTimer,&QTimer::timeout,this,[this] {
        if(d->waking.valid()) {
            if(d->waking.wait_for(std::chrono::milliseconds(0))!=std::future_status::ready)return;
            d->discoveryTimer.stop();
            const auto result=d->waking.get();
            d->discoveryStatus=result.ok ? tr("Wake request sent.") : tr("Could not send the wake request (%1).").arg(result.code);
            emit discoveryChanged();
            return;
        }
        if(d->discovery.wait_for(std::chrono::milliseconds(0))!=std::future_status::ready)return;
        d->discoveryTimer.stop();
        auto report=d->discovery.get();
        for(const auto& console:report.hosts) {
            const QString host=QString::fromStdString(console.host);
            d->consoles.append(QVariantMap{{"id",host},{"label",console.standby?tr("%1 (standby)").arg(host):host}});
        }
        d->discoveryStatus=d->consoles.isEmpty()
            ? (report.error ? tr("Could not find consoles on the local network (%1).").arg(report.error) : tr("No PS5 found on the local network."))
            : QString{};
        emit discoveryChanged();
    });
}
RemoteSession::~RemoteSession(){d->discoveryCancel.request_stop();stop(); if(d->pairing.valid()) d->pairing.wait();}
bool RemoteSession::active()const{return d->running||d->pairing.valid();}
bool RemoteSession::pairing()const{return d->pairing.valid();}
bool RemoteSession::needsPin()const{return d->login;}
bool RemoteSession::scanning()const{return d->discovery.valid()||d->waking.valid();}
QVariantList RemoteSession::consoles()const{return d->consoles;}
QString RemoteSession::discoveryStatus()const{return d->discoveryStatus;}
QVariantList RemoteSession::savedConsoles()const{return d->savedConsoles;}
QString RemoteSession::pairingStoreStatus()const{return d->pairingStoreStatus;}
void RemoteSession::refreshSavedConsoles(){
    int status=0;
    d->savedHosts=Ps5Pairings::hosts(status);
    d->savedConsoles.clear();
    for(const auto& host:d->savedHosts)d->savedConsoles.append(QVariantMap{{"id",host},{"label",host}});
    d->pairingStoreStatus=status ? tr("Could not list saved consoles in Keychain (%1).").arg(status) : QString{};
    emit savedConsolesChanged();
}
void RemoteSession::forgetConsole(QString host){
    host=host.trimmed().toLower();
    if(active()||!d->savedHosts.contains(host))return;
    if(const int status=Ps5Pairings::forget(host)) {
        d->pairingStoreStatus=tr("Could not remove the saved console from Keychain (%1).").arg(status);
        emit savedConsolesChanged();
        return;
    }
    if(d->request.host==host.toStdString()) {
        d->request.credentials={};
        d->hasPair=false;
    }
    refreshSavedConsoles();
}
void RemoteSession::wakeConsole(QString host){
    host=host.trimmed().toLower();
    if(active()||scanning()||!d->savedHosts.contains(host))return;
    int status=0;
    auto saved=Ps5Pairings::load(host,status);
    if(!saved) {
        d->discoveryStatus=tr("Could not read the saved console from Keychain (%1).").arg(status);
        emit discoveryChanged();
        return;
    }
    NativeConnectRequest request;
    request.host=host.toStdString();
    request.credentials=std::move(*saved);
    d->waking=std::async(std::launch::async,[request=std::move(request)]{return wakeLocalPs5(request);});
    d->discoveryStatus=tr("Sending wake request…");
    d->discoveryTimer.start(125);
    emit discoveryChanged();
}
bool RemoteSession::detailedControllerInput()const{
#ifdef VEYRA_MAC_SDL_GAMEPAD
    return true;
#else
    return false;
#endif
}
void RemoteSession::updateControllerStatus(){
#ifdef VEYRA_MAC_SDL_GAMEPAD
    const bool connected=d->controller.connected();
    const bool available=d->controller.canCalibrate();
    const bool calibrating=d->controller.calibrating();
    if(connected==controllerConnected_&&available==gyroAvailable_&&calibrating==calibrating_)return;
    controllerConnected_=connected;gyroAvailable_=available;calibrating_=calibrating;
    emit controllerChanged();
#endif
}
void RemoteSession::calibrateController(){
#ifdef VEYRA_MAC_SDL_GAMEPAD
    if(d->running&&!calibrating_&&d->controller.calibrate()) {
        if(d->display)d->display->focus();
        updateControllerStatus();
    }
#endif
}
bool RemoteSession::hdmiController()const{return d->controlOnly&&d->running;}
QString RemoteSession::hdmiControllerState()const{return d->controlState;}
void RemoteSession::startHdmiController(QString host){
    if(!detailedControllerInput()||pairing()||d->handoffPending||(d->running&&!d->controlOnly))return;
    host=host.trimmed().toLower();
    if(d->running&&d->request.host==host.toStdString())return;
    stopHdmiController();
    if(!d->savedHosts.contains(host)) {
        d->controlState=QStringLiteral("nopair");emit changed();return;
    }
    int status=0;
    auto saved=Ps5Pairings::load(host,status);
    if(!saved) {
        d->controlState=QStringLiteral("failed");
        d->message=tr("Could not read the saved console from Keychain (%1).").arg(status);
        emit changed();return;
    }
    d->request.host=host.toStdString();
    d->request.credentials=std::move(*saved);
    d->hasPair=true;
    d->request.video=controllerKeepaliveProfile();
    d->controlOnly=true;
    d->viewOnly=false;
    d->handoffPending=false;
    d->recovery=StreamRecovery{};
    startPaired();
}
void RemoteSession::stopHdmiController(){
    if(!d->controlOnly&&d->controlState==QLatin1String("off"))return;
    if(d->controlOnly)stopAttempt();
    d->controlOnly=false;
    d->controlState=QStringLiteral("off");
    emit changed();
}
void RemoteSession::scan(){
    if(scanning()||pairing())return;
    d->consoles.clear();
    d->discoveryStatus=tr("Searching for PS5 on the local network…");
    d->discovery=std::async(std::launch::async,[token=d->discoveryCancel.get_token()]{return discoverLocalPs5(token);});
    d->discoveryTimer.start(125);
    emit discoveryChanged();
}
QString RemoteSession::status()const{return d->message;}
float RemoteSession::volume() const { return d->display ? d->display->volume() : d->volume; }
void RemoteSession::setAspectMode(int mode) {
    if(mode!=2&&mode!=3)mode=0;
    if(aspectMode_==mode)return;
    aspectMode_=mode;
    if(d->display)d->display->setAspectMode(mode);
    emit aspectModeChanged();
}
void RemoteSession::setVolume(float value) {
    if (!std::isfinite(value)) return;
    value=std::clamp(value,0.f,1.f);
    if (value==d->volume) return;
    d->volume=value;
    if (d->display) d->display->setVolume(value);
    emit volumeChanged();
}
QString RemoteSession::audioOutputId() const { return d->audioOutputId; }
void RemoteSession::setAudioOutputId(const QString& deviceId) {
    if (d->audioOutputId==deviceId) return;
    d->audioOutputId=deviceId;
    if (d->display) {
        d->display->setAudioOutputId(deviceId);
        // The render synchronizer can move to another hardware clock.
        d->resetAudio=true;
    }
    emit audioOutputIdChanged();
}
bool RemoteSession::connectConsole(QString host,QString accountId,QString pin, int quality, int bitrateMbps, bool viewOnly, int codec) {
    if(pairing())return false;
    const auto accountText=accountId.trimmed().toStdString();
    auto account=accountIdFromBase64(accountText);
    if(!account)account=accountIdFromDecimal(accountText);
    host=host.trimmed().toLower();
    const auto address=host.toStdString();
    if(!validHost(address)||(!accountText.empty()&&!account)||(!pin.isEmpty()&&(!account||!parsePairingPin(pin.toStdString())))) {
        d->message=tr("Enter a console address, PSN account ID and eight-digit pairing PIN.");emit changed();return false;
    }
    VideoProfile video;
    video.width = quality >= 2 ? 1920 : 1280;
    video.height = quality >= 2 ? 1080 : 720;
    video.fps = quality % 2 ? 60 : 30;
    video.bitrateKbps = uint32_t(bitrateMbps) * 1000;
    video.codec = codec == 1 ? Codec::H265 : Codec::H264;
    if (quality < 0 || quality > 3 || bitrateMbps < 5 || bitrateMbps > 100 || codec < 0 || codec > 1 || video.validate()) {
        d->message = tr("Invalid streaming profile."); emit changed(); return false;
    }
    const bool reuse=pin.isEmpty()&&d->hasPair&&d->request.host==address&&(!account||*account==d->request.credentials.accountId);
    std::optional<PairingCredentials> saved;
    if(pin.isEmpty()&&!reuse) {
        if(d->savedHosts.contains(host)) {
            int status=0;
            saved=Ps5Pairings::load(host,status);
            if(status) {
                d->message=tr("Could not read the saved console from Keychain (%1).").arg(status);
                emit changed();return false;
            }
        }
        if(!saved||(account&&*account!=saved->accountId)) {
            d->message=tr("Enter a console address, PSN account ID and eight-digit pairing PIN.");emit changed();return false;
        }
    }
    if (d->running) stop();
    d->controlOnly=false;
    d->controlState=QStringLiteral("off");
    d->request.video = video;
    d->viewOnly = viewOnly;
    d->handoffPending = true;
    d->stopping=false;d->request.host=address;d->recovery=StreamRecovery{};
    if(saved) {
        d->request.credentials=std::move(*saved);
        d->hasPair=true;
    } else if(!reuse) {
        d->hasPair=false;d->cancel=std::stop_source{};
        d->pairing=std::async(std::launch::async,[address,account,code=pin.toStdString(),token=d->cancel.get_token()] {
            return pairLocalPs5(address,*account,code,token);
        });
        d->message=tr("Pairing…"); d->timer.start(20);emit changed();return true;
    }
    startPaired();
    return d->running;
}
void RemoteSession::startPaired() {
    d->stopping=false;
    if(!d->controlOnly) {
        d->display=std::make_unique<GameDisplay>();
        d->display->setAspectMode(aspectMode_);
        d->display->setAudioOutputId(d->audioOutputId);
        d->display->setVolume(d->volume);
    }
    d->origin=monotonic100ns();
    d->clock.reset(d->origin,d->request.video.fps);
    d->recovery.beginAttempt(d->origin/10000);
    d->sequence.reset();d->audioClock={};d->resetAudio=false;d->previousController={};
    auto token=d->inbox.begin(d->origin); d->generation=token.generation();
    d->controlVideoCallbacks=0;
    auto started=d->backend.start(d->request,token,d->controlOnly);
    if(!started.ok) {
        d->inbox.invalidate();d->backend.stop();d->inbox.finishStop();d->display.reset();
        d->handoffPending=false;
        if(d->controlOnly)d->controlState=QStringLiteral("failed");
        d->message=tr("Connection failed (%1)").arg(started.code);d->timer.stop();emit changed();return;
    }
#ifdef VEYRA_MAC_SDL_GAMEPAD
    if(!d->viewOnly) {
        d->controllerStarted=d->controller.start();
        if(d->controllerStarted&&d->controlOnly)d->controller.setFollowLastPressed(true);
    }
#endif
    if(d->controlOnly)d->controlState=QStringLiteral("starting");
    d->running=true; d->message=tr("Connecting…"); d->timer.start(4);emit changed();
}
void RemoteSession::loginPin(QString pin) {
    if(!d->login)return;
    auto result=d->backend.submitLoginPin(pin.toStdString());
    if(result.ok)d->login=false;
    else d->message=tr("Console login PIN rejected (%1)").arg(result.code);
    emit changed();
}
void RemoteSession::stopAttempt(){
    d->timer.stop();
#ifdef VEYRA_MAC_SDL_GAMEPAD
    if(std::exchange(d->controllerStarted,false))d->controller.stop();
    updateControllerStatus();
#endif
    if(d->running){d->inbox.invalidate();d->backend.stop();d->inbox.finishStop();}
    d->display.reset();d->running=false;d->login=false;
}
void RemoteSession::stop(){
    d->stopping=true;
    d->handoffPending=false;
    if(d->pairing.valid()) {d->cancel.request_stop();return;}
    stopAttempt();
    d->controlOnly=false;
    d->controlState=QStringLiteral("off");
    d->message=tr("Disconnected");emit changed();
}
void RemoteSession::poll(){
    if(d->pairing.valid()) {
        if(d->pairing.wait_for(std::chrono::milliseconds(0))!=std::future_status::ready)return;
        auto p=d->pairing.get();
        if(!p.result.ok||d->stopping) {
            d->handoffPending=false;
            d->timer.stop();d->message=d->stopping?tr("Pairing cancelled"):tr("Pairing failed (%1)").arg(p.result.code);
            emit changed();return;
        }
        d->request.credentials=std::move(p.credentials);d->hasPair=true;
        if(const int status=Ps5Pairings::save(QString::fromStdString(d->request.host),d->request.credentials)) {
            d->pairingStoreStatus=tr("Paired for this session. Keychain could not save the console (%1).").arg(status);
            emit savedConsolesChanged();
        } else {
            refreshSavedConsoles();
        }
        startPaired();
        return;
    }
    if(!d->running)return;
    const auto state=d->inbox.snapshot();
    if(d->display&&!d->display->visible()){stop();return;}
    if(state.state==SessionState::LoginPinRequired&&!d->login){d->login=true;emit changed();}
    if(state.state!=SessionState::LoginPinRequired&&d->login){d->login=false;emit changed();}
    const auto now=monotonic100ns();
    const auto native=d->backend.snapshot();
    if(d->controlOnly&&native.videoCallbacks>d->controlVideoCallbacks) {
        d->controlVideoCallbacks=native.videoCallbacks;
        d->recovery.frame(now/10000);
    }
    auto action=d->recovery.poll(now/10000,d->login,state.state==SessionState::Failed,
                                 native.automaticRetryAllowed,native.startupRetryAllowed);
    if(action==StreamRecovery::Action::Fail){
        const bool control=d->controlOnly;
        stopAttempt();
        d->handoffPending=false;
        if(control)d->controlState=QStringLiteral("failed");
        d->message=tr("Session ended (%1)").arg(state.errorCode);emit changed();return;
    }
    if(action==StreamRecovery::Action::Reconnect){stopAttempt();startPaired();return;}
    if(d->controlOnly) {
        const QString state=d->login?QStringLiteral("pin"):native.connected?QStringLiteral("connected"):QStringLiteral("starting");
        if(state!=d->controlState){d->controlState=state;emit changed();}
        pollController(hdmiControllerBackground_||(QGuiApplication::applicationState()==Qt::ApplicationActive&&QGuiApplication::focusWindow()));
        return;
    }
    if(action==StreamRecovery::Action::Keyframe||d->inbox.takeIdrRequest(now))d->backend.requestIdr();
    // Two source frame intervals of playout headroom for both renderers.
    const int64_t lead=20000000/d->request.video.fps;
    while(auto b=d->inbox.tryAudio()) {
        if(d->resetAudio)b->discontinuity=true;
        const auto pts=d->audioClock.observe(*b,d->origin);
        if(d->display->disciplineAudioClock(d->audioClock.fromHost(now-d->origin),b->discontinuity))
            d->inbox.decodeFailed(d->generation);
        d->resetAudio=!d->display->audio(*b,pts+lead);
        if(d->resetAudio && d->message!=tr("Audio renderer interrupted")) {
            d->message=tr("Audio renderer interrupted");emit changed();
        }
    }
    while(auto v=d->inbox.tryVideo(now)) {
        // Some callbacks have no wire index. Their local arrival is available
        // even then; only indexed frames participate in cadence estimation.
        auto elapsed=v->sample.arrival100ns-d->origin;
        if(v->resetDecoder)d->clock.reset(d->origin,d->request.video.fps);
        if(v->sample.wireFrameIndex){
            auto index=d->sequence.observe(*v->sample.wireFrameIndex);
            if(!index.accepted)continue;
            auto stamp=d->clock.video(index.value,v->sample.arrival100ns);
            if(stamp)elapsed=stamp->pts100ns;
        }
        if(!d->display->video(*v,d->audioClock.fromHost(elapsed)+lead)){d->inbox.decodeFailed(d->generation);continue;}
        if(d->display->rendering()) {
            d->recovery.frame(now/10000);
            if(d->inbox.decodedFrameReady(d->generation)) {
                if(std::exchange(d->handoffPending,false))emit firstFrameReady();
                if(d->message!=tr("Streaming")) {d->message=tr("Streaming");emit changed();}
            }
        }
    }
    pollController(d->display->focused());
}
void RemoteSession::pollController(bool focused){
    ControllerState pad;
    if(!d->viewOnly) {
#ifdef VEYRA_MAC_SDL_GAMEPAD
        if(d->controllerStarted) {
            pad=d->controller.poll(focused);
            d->controller.feedback(d->backend.takeFeedback(),focused);
            updateControllerStatus();
        }
        if(!d->controller.connected())
#endif
            if(d->display)pad=d->display->controller();
    }
    if(touchpadPressOnly_)pad=touchpadPressOnly(pad);
    if(pad!=d->previousController){d->backend.submitController(pad);d->previousController=pad;}
}
