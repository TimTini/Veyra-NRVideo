import QtQuick
import QtQuick.Layouts

Rectangle {
    id: preview
    required property bool live
    required property string imageUrl
    required property string signalLevel
    required property string signalText
    required property string details
    objectName: "capture-preview"
    Accessible.role: Accessible.StaticText
    Accessible.name: [signalText, details].filter(Boolean).join(" · ")
    Layout.fillWidth: true
    Layout.topMargin: 4
    implicitHeight: 180 + 34
    radius: 10
    color: Theme.videoBlack
    border.width: 1
    border.color: Theme.stroke
    clip: true
    Image {
        id: capturePoster
        objectName: "capture-preview-image"
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 1
        height: 180
        fillMode: Image.PreserveAspectCrop
        source: preview.live ? preview.imageUrl : ""
        visible: status === Image.Ready
    }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 90 - height / 2
        spacing: 8
        visible: !capturePoster.visible
        VIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "video"; size: 22; color: Theme.t3 }
        Text {
            text: preview.live ? qsTr("画面在主窗口播放") : qsTr("连接后在主窗口显示画面")
            color: Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: 12
        }
    }
    RowLayout {
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: 34
        anchors.leftMargin: 10; anchors.rightMargin: 10
        spacing: 8
        VTag {
            objectName: "capture-signal"
            text: preview.signalText
            kind: preview.signalLevel === "ok" ? "ok" : preview.signalLevel === "warn" ? "warn" : ""
        }
        Text {
            Layout.fillWidth: true
            text: preview.details
            color: Theme.t2
            font.family: Theme.fontMono
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }
}
