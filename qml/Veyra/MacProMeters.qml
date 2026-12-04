import QtQuick
import QtQuick.Layouts

RowLayout {
    id: meters
    objectName: "mac-pro-meters"
    spacing: 10
    readonly property real preferredHeight: Math.max(172, signalCard.implicitHeight,
                                                      stagesCard.implicitHeight, pacingCard.implicitHeight)
    readonly property string notApplicable: qsTr("不适用")
    readonly property size signalSize: veyra.isCapture ? veyra.proCaptureInputSize
        : Qt.size(veyra.proPreviewRect.width, veyra.proPreviewRect.height)
    readonly property real fps: veyra.proPreviewFps

    component Card: Rectangle {
        id: card
        required property string heading
        required property var rows
        property string headline: ""
        property string headlineNote: ""
        property bool wide: width >= 225
        readonly property int inset: wide ? 14 : 8
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 210
        implicitHeight: body.implicitHeight + 2 * inset
        radius: Theme.rCard
        color: Theme.card
        border.width: 1
        border.color: Theme.stroke
        clip: true

        ColumnLayout {
            id: body
            x: card.inset
            y: card.inset
            width: Math.max(0, card.width - 2 * card.inset)
            spacing: 6
            VEyebrow {
                Layout.fillWidth: true
                text: card.heading
                wrapMode: Text.Wrap
            }
            Text {
                objectName: card.headline.length > 0 ? "mac-pro-preview-fps" : ""
                visible: card.headline.length > 0
                Layout.fillWidth: true
                text: card.headline
                color: meters.fps > 0 ? Theme.ok : Theme.t3
                font.family: Theme.fontMono
                font.pixelSize: card.wide ? 22 : 18
                elide: Text.ElideRight
            }
            Text {
                visible: card.headlineNote.length > 0
                Layout.fillWidth: true
                text: card.headlineNote
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }
            Repeater {
                model: card.rows
                GridLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    columns: card.wide ? 2 : 1
                    columnSpacing: 8
                    rowSpacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: modelData.label
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                    Text {
                        objectName: modelData.name ?? ""
                        Layout.fillWidth: true
                        text: modelData.value
                        color: Theme.t1
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        horizontalAlignment: card.wide ? Text.AlignRight : Text.AlignLeft
                        wrapMode: card.wide ? Text.NoWrap : Text.Wrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Card {
        id: signalCard
        objectName: "mac-pro-signal"
        heading: qsTr("信号")
        rows: [
            { label: qsTr("输入"), name: "mac-pro-signal-input",
              value: meters.signalSize.width > 0 && meters.signalSize.height > 0
                  ? meters.signalSize.width + "×" + meters.signalSize.height : "—" },
            { label: qsTr("采集设置"), value: veyra.isCapture ? veyra.sourceSummary : meters.notApplicable },
            { label: qsTr("输出"), value: veyra.appleUpscaleActive
                ? veyra.proPreviewRect.width + "×" + veyra.proPreviewRect.height : meters.notApplicable },
            { label: qsTr("色彩"), value: meters.notApplicable },
            { label: qsTr("光流"), value: meters.notApplicable },
            { label: "HDR", value: meters.notApplicable },
            { label: qsTr("可变刷新"), value: meters.notApplicable }
        ]
    }
    Card {
        id: stagesCard
        objectName: "mac-pro-gpu-stages"
        heading: qsTr("GPU 阶段")
        rows: [
            { label: qsTr("视频降噪") + " / " + qsTr("超分"), name: "mac-pro-gpu-enhancement", value: meters.notApplicable },
            { label: qsTr("光流") + " / " + qsTr("补帧"), value: meters.notApplicable },
            { label: "HDR / " + qsTr("呈现"), value: meters.notApplicable }
        ]
    }
    Card {
        id: pacingCard
        objectName: "mac-pro-frame-pacing"
        heading: qsTr("帧率与节奏")
        headline: meters.fps >= 0 ? meters.fps.toFixed(1) + " fps" : "—"
        headlineNote: qsTr("预览帧率")
        rows: [
            { label: qsTr("提交帧率") + " / " + qsTr("1% low"), value: meters.notApplicable },
            { label: qsTr("GPU 使用率"), value: meters.notApplicable }
        ]
    }
}
