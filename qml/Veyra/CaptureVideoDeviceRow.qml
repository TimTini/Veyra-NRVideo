import QtQuick
import QtQuick.Layouts

VRow {
    label: qsTr("视频输入设备")
    hint: veyra.captureQueryBusy ? qsTr("正在查询…当前播放继续") : (veyra.captureDevices.length === 0 ? qsTr("未检测到采集设备") : "")
    RowLayout {
        spacing: 6
        VSelect {
            objectName: "capture-device"
            implicitWidth: 220
            value: veyra.captureDeviceLabel
            options: veyra.captureDevices
            onPicked: id => veyra.captureDeviceId = id
        }
        // M38: the refresh icon becomes a spinner while the query runs.
        Item {
            implicitWidth: Theme.ctlHeight; implicitHeight: Theme.ctlHeight
            VButton {
                objectName: "capture-refresh"
                anchors.fill: parent
                visible: !veyra.captureQueryBusy
                icon: true; ghost: true; iconName: "refresh"; tip: qsTr("刷新设备")
                onClicked: veyra.refreshCaptureDevices()
            }
            VSpinner { anchors.centerIn: parent; visible: veyra.captureQueryBusy }
        }
    }
}
