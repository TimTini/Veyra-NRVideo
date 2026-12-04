import QtQuick

VRow {
    id: row
    required property real requested
    signal submitted(real fps)
    label: qsTr("设备帧率 FPS")
    hint: qsTr("0 = 沿用所选格式；设备返回其他帧率会报错，不在软件中偷偷丢帧")
    DialogTextField {
        objectName: "capture-fps"
        implicitWidth: 100
        text: String(row.requested)
        onEdited: text => row.submitted(Number(text))
        // Take a valid rate as it is typed. Only a canonical number ("59.94", not
        // "59.") so the field's binding never rewrites what is still being typed.
        onTyped: text => {
            const n = Number(text.trim())
            if (text.trim().length > 0 && String(n) === text.trim() && (n === 0 || (n >= 1 && n <= 1000)))
                row.submitted(n)
        }
    }
}
