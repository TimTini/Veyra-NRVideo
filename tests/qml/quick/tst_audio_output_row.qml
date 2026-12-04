import QtQuick
import QtTest
import Veyra

Item {
    width: 480
    height: 80
    QtObject {
        id: veyra
        property var preferences: ({})
        readonly property var audioDevices: [{id: "", label: "System"}, {id: "out", label: "USB"}]
        readonly property string audioOutputStatus: "USB"
        function setPreference(key, value) { preferences = Object.assign({}, preferences, {[key]: value}) }
    }
    AudioOutputRow { id: row; width: parent.width }
    TestCase {
        name: "AudioOutputRow"
        when: windowShown
        function test_selectAndReturnToDefault() {
            const picker = findChild(row, "audio-device")
            compare(picker.value, "System")
            picker.picked("out")
            compare(veyra.preferences.audioDevice, "out")
            compare(picker.value, "USB")
            picker.picked("")
            compare(picker.value, "System")
        }
    }
}
