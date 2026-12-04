// Keep consecutive groups distinct in the dialog's zero-spacing layout.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

VGroup {
    id: card
    Layout.fillWidth: true
    Layout.topMargin: {
        let previousVisible = null
        for (const sibling of (card.parent?.children ?? [])) {
            if (sibling === card) break
            if (sibling.visible) previousVisible = sibling
        }
        return previousVisible instanceof DialogGroup ? 6 : 0
    }
}
