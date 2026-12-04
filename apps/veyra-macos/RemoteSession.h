#pragma once
#include <QObject>
#include <QVariantList>
#include <memory>

class RemoteSession : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(bool pairing READ pairing NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool needsPin READ needsPin NOTIFY changed)
    Q_PROPERTY(bool scanning READ scanning NOTIFY discoveryChanged)
    Q_PROPERTY(QVariantList consoles READ consoles NOTIFY discoveryChanged)
    Q_PROPERTY(QString discoveryStatus READ discoveryStatus NOTIFY discoveryChanged)
    Q_PROPERTY(QVariantList savedConsoles READ savedConsoles NOTIFY savedConsolesChanged)
    Q_PROPERTY(QString pairingStoreStatus READ pairingStoreStatus NOTIFY savedConsolesChanged)
    Q_PROPERTY(bool detailedControllerInput READ detailedControllerInput CONSTANT)
    Q_PROPERTY(bool controllerConnected READ controllerConnected NOTIFY controllerChanged)
    Q_PROPERTY(bool gyroAvailable READ gyroAvailable NOTIFY controllerChanged)
    Q_PROPERTY(bool calibrating READ calibrating NOTIFY controllerChanged)
    Q_PROPERTY(bool touchpadPressOnly MEMBER touchpadPressOnly_)
    Q_PROPERTY(bool hdmiController READ hdmiController NOTIFY changed)
    Q_PROPERTY(QString hdmiControllerState READ hdmiControllerState NOTIFY changed)
    Q_PROPERTY(bool hdmiControllerBackground MEMBER hdmiControllerBackground_)
    Q_PROPERTY(int aspectMode READ aspectMode WRITE setAspectMode NOTIFY aspectModeChanged)
    Q_PROPERTY(float volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(QString audioOutputId READ audioOutputId WRITE setAudioOutputId NOTIFY audioOutputIdChanged)
public:
    RemoteSession();
    ~RemoteSession();
    bool active() const;
    bool pairing() const;
    bool needsPin() const;
    bool scanning() const;
    QVariantList consoles() const;
    QString discoveryStatus() const;
    QVariantList savedConsoles() const;
    QString pairingStoreStatus() const;
    bool detailedControllerInput() const;
    bool controllerConnected() const { return controllerConnected_; }
    bool gyroAvailable() const { return gyroAvailable_; }
    bool calibrating() const { return calibrating_; }
    bool hdmiController() const;
    QString hdmiControllerState() const;
    int aspectMode() const { return aspectMode_; }
    void setAspectMode(int mode);
    float volume() const;
    void setVolume(float value);
    QString audioOutputId() const;
    void setAudioOutputId(const QString& deviceId);
    QString status() const;
    Q_INVOKABLE bool connectConsole(QString host, QString accountId, QString registrationPin, int quality, int bitrateMbps, bool viewOnly, int codec);
    Q_INVOKABLE void loginPin(QString pin);
    Q_INVOKABLE void calibrateController();
    Q_INVOKABLE void scan();
    Q_INVOKABLE void refreshSavedConsoles();
    Q_INVOKABLE void forgetConsole(QString host);
    Q_INVOKABLE void wakeConsole(QString host);
    Q_INVOKABLE void startHdmiController(QString host);
    Q_INVOKABLE void stopHdmiController();
    Q_INVOKABLE void stop();
signals:
    void changed();
    void discoveryChanged();
    void savedConsolesChanged();
    void controllerChanged();
    void aspectModeChanged();
    void firstFrameReady();
    void volumeChanged();
    void audioOutputIdChanged();
private:
    struct Impl;
    std::unique_ptr<Impl> d;
    bool controllerConnected_=false,gyroAvailable_=false,calibrating_=false,touchpadPressOnly_=false;
    bool hdmiControllerBackground_=false;
    int aspectMode_=0;
    void updateControllerStatus();
    void startPaired();
    void stopAttempt();
    void poll();
    void pollController(bool focused);
};
