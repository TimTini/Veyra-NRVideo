import QtQuick
import QtTest
import Veyra

Item {
    id: host
    width: 800
    height: 720
    property string dialog: "subtitle"
    property real motionScale: 1
    property var veyra: portable
    QtObject {
        id: portable
        property var preferences: ({})
        property var subtitleTracks: []
        property string subtitleText: ""
        property string subtitleStatus: ""
        property int subtitlePrimary: -1
        property int subtitleSecondary: -1
        property int subtitleOffsetMs: 0
        property bool hasSource: false
        property bool subtitleAligning: false
    }
    QtObject {
        id: gamesub
        property bool gameSubEnabled: false
        property string gameSubDatabaseName: ""
        property string gameSubStatus: ""
    }
    SubtitleSettingsDialog { id: settings; dialogHost: host }
    TestCase {
        name: "GameSubCapability"
        when: windowShown
        function test_supported_and_missing_backend() {
            const toggle = findChild(settings, "subtitle-gamesub-enabled")
            verify(toggle)
            verify(!toggle.visible)
            host.veyra = Object.assign({}, portable, gamesub)
            tryCompare(toggle, "visible", true)
            toggle.toggled(true)
            compare(host.veyra.gameSubEnabled, true)
            host.veyra = portable
            tryCompare(toggle, "visible", false)
        }
    }
}
