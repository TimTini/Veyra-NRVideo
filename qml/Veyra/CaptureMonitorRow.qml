import QtQuick

VRow {
    id: row
    label: qsTr("本机音频监听")
    required property bool monitoring
    signal changed(bool enabled)
    VSwitch {
        objectName: "capture-audio-monitor"
        checked: row.monitoring
        onToggled: enabled => row.changed(enabled)
    }
}
