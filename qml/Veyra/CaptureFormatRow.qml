import QtQuick

VRow {
    id: row
    required property string controlName
    required property var options
    required property string selection
    property string placeholder: "—"
    property int controlWidth: 220
    property bool selectable: true
    signal picked(string id)

    VSelect {
        objectName: row.controlName
        implicitWidth: row.controlWidth
        enabled: row.selectable
        opacity: enabled ? 1 : 0.5
        options: row.options
        value: (options.find(option => String(option.id) === row.selection) || {label: row.placeholder}).label
        onPicked: id => row.picked(String(id))
    }
}
