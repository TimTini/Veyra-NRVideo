import QtQuick
import QtTest
import Veyra

Item {
    width: 740; height: 560
    CaptureAutoAdaptPanel { id: panel; width: parent.width }
    TestCase {
        name: "CaptureAutoAdapt"
        when: windowShown
        function test_pick_device() {
            panel.open = true
            tryCompare(panel, "chooseDevice", true)
            const button = findChild(panel, "capture-auto-adapt-device")
            verify(button)
            const revision = panel.revision
            failOnWarning(/ReferenceError/)
            tryVerify(() => button.visible && button.width > 0 && button.height > 0)
            waitForRendering(panel)
            const picked = button.modelData.id
            mouseClick(button)
            compare(veyra.captureDeviceId, picked)
            compare(panel.deviceChosen, true)
            compare(panel.revision, revision + 1)
            compare(panel.chooseDevice, false)
        }
    }
}
