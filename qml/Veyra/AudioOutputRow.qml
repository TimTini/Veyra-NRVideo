import QtQuick

VRow {
    label: qsTr("输出设备")
    hint: veyra.audioOutputStatus
    VSelect {
        objectName: "audio-device"
        implicitWidth: 240
        readonly property string chosen: veyra.preferences.audioDevice || ""
        value: { const d = veyra.audioDevices.find(x => x.id === chosen); return d ? d.label : qsTr("跟随系统默认") }
        options: veyra.audioDevices
        onPicked: id => veyra.setPreference("audioDevice", id)
    }
}
