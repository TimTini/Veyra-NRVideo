import QtQuick
import QtTest
import Veyra

Item {
    width: 660; height: 500
    QtObject {
        id: backend
        property var ps5Control: ({available: true, enabled: false, state: "off", background: false})
        property var ps5Profiles: []
        property var ps5: ({profile: ""})
        function ps5ControlSet(key, value) { ps5Control = Object.assign({}, ps5Control, {[key]: value}) }
    }
    Item {
        id: host
        property string opened: "capture"
        function open(key) { opened = key }
    }
    CaptureSourceDialog.Ps5ControllerRows { id: rows; width: parent.width; controllerBackend: backend; controlDialogHost: host }
    TestCase {
        name: "CapturePs5Controls"
        when: windowShown
        function test_enable_and_open_pairing() {
            const toggle = findChild(rows, "capture-ps5-control")
            const pair = findChild(rows, "capture-ps5-pair")
            verify(toggle.visible)
            verify(!pair.visible)
            toggle.toggled(true)
            verify(backend.ps5Control.enabled)
            verify(pair.visible)
            pair.clicked()
            compare(host.opened, "ps5")
            backend.ps5ControlSet("available", false)
            verify(!toggle.visible)
        }
    }
}
