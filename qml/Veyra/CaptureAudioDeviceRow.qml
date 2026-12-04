import QtQuick

VRow {
    id: row
    property var applyChoice: choice => veyra.captureAudioChoice = choice
    label: qsTr("音频输入")
    hint: qsTr("录制采集卡声音需选择输入；本机监听可独立关闭")
    VSelect {
        objectName: "capture-audio"
        implicitWidth: 260
        value: (options.find(row => String(row.id) === String(veyra.captureAudioChoice)) || {label: qsTr("不采集音频")}).label
        options: veyra.captureAudioInputs
        onPicked: id => row.applyChoice(Number(id))
    }
}
