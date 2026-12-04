import QtQuick
import QtQuick.Layouts

VRow {
    id: row
    required property bool selectable
    signal submitted(string resolution)
    label: qsTr("自定义分辨率")
    RowLayout {
        spacing: 6
        enabled: row.selectable
        DialogTextField { id: field; objectName: "capture-custom-resolution"; implicitWidth: 140; text: "1920x1080" }
        VButton {
            objectName: "capture-custom-resolution-apply"
            text: qsTr("检查并选择")
            onClicked: row.submitted(field.text.trim().toLowerCase().replace(/ /g, "").replace(/×/g, "x"))
        }
    }
}
