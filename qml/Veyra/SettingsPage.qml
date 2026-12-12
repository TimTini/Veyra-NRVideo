// 设置, rebuilt from the design (pages-b.js PAGES.set + pages.css .set).
//
// Design: a 220px nav column (外观 / 启动与窗口 / 播放 / 音频 / 性能 / 兼容 /
// PS5 串流 / 快捷键 / 组件与许可 / 关于 / 赞助作者; split 2026-10-05 because one page held
// almost every setting) and a large body. The design deliberately has NO
// capture-card section here: capture settings live in the capture dialog.
//
// Rows that would need engine support this build does not have say so, rather than
// being drawn as switches that would do nothing.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Ps5Formats.js" as Ps5Formats

VPage {
    id: root
    signal requestPage(string page)
    property bool portable: false
    property Item fullscreenBackground
    property real topChromeInset: 0
    dragStripHeight: 56 + root.topChromeInset

    property string section: "look"
    property bool hdrAdvancedExpanded: false
    // The shortcut row waiting for a new key ("" = none).
    property string capturingKey: ""
    onSectionChanged: {
        capturingKey = ""
        if (settingsBodyScroll) settingsBodyScroll.contentY = settingsBodyScroll.originY
        if (section === "ps5" && (!portable || veyra.supportsSource("ps5"))) veyra.ps5Load()
        // M32: the section's groups redraw one after another (pages-b.js
        // render(true): 480 ms, i*40 ms, y 12).
        Qt.callLater(() => stagger(sectionColumns[section] || null))
    }
    readonly property var sectionColumns: Object.assign({look: secLook, window: secWindow, keys: secKeys, about: secAbout, sponsor: secSponsor, ps5: ps5Settings.item}, platformSections.item ? platformSections.item.columns : {})
    component VolumeRow: VRow {
        label: qsTr("音量")
        value: Math.round(veyra.volume * 100) + "%"
        VSlider {
            objectName: "settings-volume"
            implicitWidth: 150
            from: 0; to: veyra.maximumVolume; value: veyra.volume; inputScale: 100
            valueFromModel: true; defaultValue: 1
            onMoved: veyra.volume = value
        }
    }
    component ScreenshotFolderRow: VRow {
        property bool pngOnly: false
        label: qsTr("截图保存位置")
        hint: veyra.screenshotDirectory + (pngOnly ? "" : veyra.hdrScreenshotMode === "both"
            ? qsTr("（HDR 同时存 PNG + JPEG XR）") : veyra.hdrScreenshotMode === "hdr"
                ? qsTr("（SDR 存 PNG，HDR 存 JPEG XR）") : qsTr("（默认存 PNG，HDR 自动转 SDR）"))
        RowLayout {
            spacing: 6
            VButton { text: qsTr("打开"); ghost: true; onClicked: veyra.openScreenshotDirectory() }
            VButton { objectName: "set-shotdir"; text: qsTr("更改…"); onClicked: veyra.chooseScreenshotDirectory() }
        }
    }
    component NetworkReconnectRow: VRow {
        label: qsTr("断线自动重连")
        hint: qsTr("网络中断后自动重连：点播从断点继续，直播重新连接；关闭后断线即停止。下次打开网络视频生效")
        VSwitch {
            objectName: "set-network-reconnect"
            checked: veyra.preferences.networkAutoReconnect !== false
            onToggled: checked => veyra.setPreference("networkAutoReconnect", checked)
        }
    }
    Component { id: staggerComp; VRise.Stagger {} }
    function stagger(col) {
        if (Theme.reduced || !col) return
        let i = 0
        for (let k = 0; k < col.children.length; ++k) {
            const c = col.children[k]
            if (!c.visible || c.motionDy === undefined) continue
            staggerComp.createObject(root, { target: c, delay: i * 40, span: 480, dy: 12 }).start()
            ++i
        }
    }

    readonly property var sections: [
        { id: "look",   label: qsTr("外观"), icon: "palette" },
        { id: "window", label: qsTr("启动与窗口"), icon: "appwin" },
        { id: "play",   label: qsTr("播放", "section"), icon: "play" },
        { id: "gamesub", label: qsTr("游戏字幕增强"), icon: "cc" },
        { id: "audio",  label: qsTr("音频"), icon: "vol" },
        { id: "perf",   label: qsTr("性能"), icon: "gauge" },
        { id: "compat", label: qsTr("兼容"), icon: "monitor" },
        { id: "ps5",   label: qsTr("PS5 串流"), icon: "gamepad" },
        { id: "keys",  label: qsTr("快捷键"), icon: "zap" },
        { id: "comp",  label: qsTr("组件与许可"), icon: "box" },
        { id: "about", label: qsTr("关于"), icon: "info" },
        // The one entry with a coloured icon, so it can be found.
        { id: "sponsor", label: qsTr("赞助作者"), icon: "heart", tint: "#FF6B81" }
    ].filter(item => !root.portable || (["look","window","play","audio","keys","about","sponsor"].includes(item.id)
            || (item.id === "ps5" && veyra.supportsSource("ps5"))
            || (item.id === "comp" && veyra.licenseFolder.toString().length > 0)))

    // --- nav ---------------------------------------------------------------
    Rectangle {
        id: navCard
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.top: parent.top
        anchors.topMargin: 14 + root.topChromeInset
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: 220
        radius: Theme.rCard
        color: Theme.card
        border.width: 1
        border.color: Theme.stroke

        Flickable {
            id: navScroll
            objectName: "settings-navigation"
            anchors.fill: parent
            anchors.margins: 10
            contentWidth: width
            contentHeight: navColumn.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: VScrollBar { }
        }
        ColumnLayout {
            id: navColumn
            parent: navScroll.contentItem
            width: navScroll.width - (navScroll.contentHeight > navScroll.height ? 8 : 0)
            spacing: 2
            VH2 { text: qsTr("设置"); Layout.margins: 8 }
            Item { implicitHeight: 6 }
            Repeater {
                model: root.sections
                delegate: Rectangle {
                    objectName: "settings-tab-" + modelData.id
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 9
                    color: root.section === modelData.id ? Theme.card3
                         : navHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                    // .setnav button: icon, 10px, label.
                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        VIcon {
                            name: modelData.icon
                            size: 15
                            color: modelData.tint !== undefined ? modelData.tint : navLabel.color
                        }
                        Text {
                            id: navLabel
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: modelData.label
                            color: root.section === modelData.id ? Theme.t1 : Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                    ToolTip.visible: navHover.hovered && navLabel.truncated
                    ToolTip.text: navLabel.text
                    ToolTip.delay: 500
                    HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.section = modelData.id }
                }
            }
        }
    }

    // --- body --------------------------------------------------------------
    Rectangle {
        id: bodyCard
        anchors.left: parent.left
        anchors.leftMargin: 14 + 220 + 10
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.top: parent.top
        anchors.topMargin: 14 + root.topChromeInset
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        radius: Theme.rCard
        color: Theme.card
        border.width: 1
        border.color: Theme.stroke
        clip: true

        Flickable {
            id: settingsBodyScroll
            anchors.fill: parent
            contentHeight: body.implicitHeight + 44
            clip: true
            ScrollBar.vertical: VScrollBar { }

            ColumnLayout {
                id: body
                x: 26
                y: 22
                // .setbody section { max-width: 720px }
                width: Math.min(parent.width - 52, 720)
                spacing: 12

                // --- 外观 ---
                ColumnLayout {
                    id: secLook
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "look"
                    VH1 { text: qsTr("外观") }
                    Text {
                        text: qsTr("界面随时可调，不影响播放和增强设置。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    Loader {
                        Layout.fillWidth: true
                        active: !!root.fullscreenBackground && root.section === "look"
                        sourceComponent: Component {
                            PortraitBackgroundSettings { controller: root.fullscreenBackground }
                        }
                    }
                    AppearanceSettings { portable: root.portable }
                }

                // --- 启动与窗口 ---
                ColumnLayout {
                    id: secWindow
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "window"
                    VH1 { text: qsTr("启动与窗口") }
                    Text {
                        text: qsTr("程序启动时的页面、窗口和恢复行为。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        VRow {
                            label: qsTr("打开时的默认页面")
                            hint: qsTr("首页 = 选择片源的页面（点顶部 Logo 也能回到这里）")
                            VSeg {
                                objectName: "set-default-page"
                                options: [
                                    { id: "home", label: qsTr("首页") },
                                    { id: "min", label: qsTr("极简模式") },
                                    { id: "pro", label: qsTr("专业模式") },
                                    { id: "last", label: qsTr("上次") }
                                ]
                                current: veyra.defaultPage
                                onPicked: id => veyra.defaultPage = id
                            }
                        }
                        VRow {
                            label: qsTr("启动窗口大小")
                            hint: qsTr("下次启动生效；超过屏幕时按屏幕缩小并居中")
                            VSelect {
                                objectName: "set-window-size"
                                readonly property var sizes: [
                                    { id: "1280x800", label: "1280 × 800" },
                                    { id: "1600x1000", label: "1600 × 1000" },
                                    { id: "1920x1200", label: "1920 × 1200" },
                                    { id: "last", label: qsTr("记住上次大小") }
                                ]
                                options: sizes
                                value: (sizes.find(o => o.id === (veyra.preferences.windowSize || "1600x1000")) || sizes[1]).label
                                onPicked: id => veyra.setPreference("windowSize", id)
                            }
                        }
                        VRow {
                            label: qsTr("启动后自动继续上次内容")
                            hint: qsTr("视频恢复上次进度；采集卡沿用上次设备与设置")
                            VSwitch {
                                objectName: "set-auto-resume"
                                checked: !!veyra.preferences.autoResume
                                onToggled: v => veyra.setPreference("autoResume", v)
                            }
                        }
                        VRow {
                            visible: !root.portable || veyra.supportsSource("file")
                            label: qsTr("记住播放位置")
                            hint: qsTr("重新打开同一个文件时从上次位置继续")
                            VSwitch {
                                objectName: "set-resume"
                                checked: veyra.preferences.rememberPosition !== false
                                onToggled: checked => veyra.setPreference("rememberPosition", checked)
                            }
                        }
                    }
                }

                ColumnLayout {
                    id: secKeys
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "keys"
                    VH1 { text: qsTr("快捷键") }
                    Text {
                        text: qsTr("点击右侧按键，再按下新的组合键即可重新绑定；Esc 取消。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                    }
                    VGroup {
                        Repeater {
                            model: [
                                { id: "playPause", a: qsTr("播放 / 暂停") },
                                { id: "seekBack", a: qsTr("后退 5 秒") },
                                { id: "seekForward", a: qsTr("前进 5 秒") },
                                { id: "prevTrack", a: qsTr("上一集 / 上一个文件") },
                                { id: "nextTrack", a: qsTr("下一集 / 下一个文件") },
                                { id: "volumeUp", a: qsTr("提高音量") },
                                { id: "volumeDown", a: qsTr("降低音量") },
                                { id: "mute", a: qsTr("静音 / 取消静音") },
                                { id: "rotateVideo", a: qsTr("画面顺时针旋转 90°") },
                                { id: "presetNext", a: qsTr("下一个预设") },
                                { id: "presetPrev", a: qsTr("上一个预设") },
                                { id: "fgMultiplierCycle", a: qsTr("切换补帧倍率") },
                                { id: "fgToggle", a: qsTr("补帧开关") },
                                { id: "srToggle", a: qsTr("超分开关") },
                                { id: "nrToggle", a: qsTr("NR 开关") },
                                { id: "compareToggle", a: qsTr("画面对比开关") },
                                { id: "toggleGameSub", a: qsTr("游戏字幕增强总开关") },
                                { id: "toggleNpcMode", a: qsTr("切换路人字幕匹配模式") },
                                { id: "playlist", a: qsTr("播放列表") },
                                { id: "openFile", a: qsTr("打开本地文件") },
                                { id: "openUrl", a: qsTr("打开网络地址") },
                                { id: "exportPage", a: qsTr("进入导出页") },
                                { id: "subtitleToggle", a: qsTr("字幕开关") },
                                { id: "subtitleCyclePrimary", a: qsTr("切换主字幕轨") },
                                { id: "subtitleCycleSecondary", a: qsTr("切换副字幕轨") },
                                { id: "subtitleDelayBack", a: qsTr("字幕提前 50 ms") },
                                { id: "subtitleDelayForward", a: qsTr("字幕延后 50 ms") },
                                { id: "fullscreen", a: qsTr("全屏"), note: qsTr("F11 / Alt+Enter 也可以") },
                                { id: "lock", a: qsTr("锁定全屏控制条") },
                                { id: "hold", a: qsTr("按住查看原画") },
                                { id: "screenshot", a: qsTr("截图") },
                                { id: "record", a: qsTr("开始 / 停止录制") },
                                { id: "replay", a: qsTr("保存即时回放"), note: qsTr("需先在「设置 → 播放」开启即时回放") },
                                { id: "fullscreenStats", a: qsTr("显示 / 隐藏全屏帧率") },
                                { id: "toggleMode", a: qsTr("切换极简 / 专业") }
                            ].filter(k => !root.portable || veyra.shortcuts[k.id] !== undefined)
                            delegate: VRow {
                                id: keyRow
                                required property var modelData
                                label: modelData.a
                                hint: modelData.note || ""
                                Rectangle {
                                    objectName: "key-" + keyRow.modelData.id
                                    readonly property bool capturing: root.capturingKey === keyRow.modelData.id
                                    implicitWidth: Math.max(64, keyText.implicitWidth + 20)
                                    implicitHeight: 26
                                    radius: 7
                                    color: capturing ? Theme.accentSoft : Qt.rgba(1, 1, 1, 0.06)
                                    border.width: 1
                                    border.color: capturing ? Theme.accent : Theme.stroke
                                    Text {
                                        id: keyText
                                        anchors.centerIn: parent
                                        text: parent.capturing ? qsTr("按下新按键…") : (veyra.shortcuts[keyRow.modelData.id] || qsTr("未设置"))
                                        color: Theme.t1
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fsSmall
                                    }
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: { root.capturingKey = keyRow.modelData.id; keyCatcher.forceActiveFocus() } }
                                }
                            }
                        }
                        VRow {
                            label: qsTr("恢复默认")
                            VButton { text: qsTr("全部还原"); ghost: true; onClicked: veyra.resetShortcuts() }
                        }
                    }
                    VGroup {
                        Repeater {
                            model: [
                                { a: qsTr("后退 / 前进 5 秒"), k: "← / →" },
                                { a: qsTr("播放 / 暂停（播放文件时）"), k: qsTr("单击画面") },
                                { a: qsTr("音量"), k: "↑ / ↓" },
                                { a: qsTr("打开文件 / 导出页"), k: "Ctrl+O / Ctrl+E" },
                                { a: root.portable ? qsTr("Toggle / cycle subtitles") : qsTr("字幕开关 / 主轨 / 副轨"), k: "B / T / Y" },
                                { a: qsTr("字幕延时 50 ms（Shift = 1 s）"), k: "Z / X" },
                            ].filter(k => !root.portable || (k.k !== "Z / X" && k.k !== qsTr("单击画面")))
                            delegate: VRow {
                                required property var modelData
                                label: modelData.a
                                hint: qsTr("固定")
                                VTag { text: modelData.k }
                            }
                        }
                    }
                    // Captures the next key combination for the row being rebound.
                    Item {
                        id: keyCatcher
                        focus: false
                        Keys.onShortcutOverride: event => event.accepted = root.capturingKey !== ""
                        Keys.onPressed: event => {
                            if (root.capturingKey === "") return
                            event.accepted = true
                            if (event.key === Qt.Key_Escape) { root.capturingKey = ""; return }
                            const modifierOnly = [Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta].indexOf(event.key) >= 0
                            if (modifierOnly) return
                            const parts = []
                            if (event.modifiers & Qt.MetaModifier) parts.push("Meta")
                            if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
                            if (event.modifiers & Qt.AltModifier) parts.push("Alt")
                            if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
                            const names = { [Qt.Key_Space]: "Space", [Qt.Key_Tab]: "Tab", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Enter",
                                            [Qt.Key_Backspace]: "Backspace", [Qt.Key_Delete]: "Del", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
                                            [Qt.Key_PageUp]: "PgUp", [Qt.Key_PageDown]: "PgDown", [Qt.Key_Insert]: "Ins" }
                            let name = names[event.key]
                            if (!name && event.key >= Qt.Key_F1 && event.key <= Qt.Key_F24) name = "F" + (event.key - Qt.Key_F1 + 1)
                            if (!name && event.text && event.text.trim().length === 1) name = event.text.toUpperCase()
                            if (!name && event.key >= 0x20 && event.key < 0x7F) name = String.fromCharCode(event.key)
                            if (!name) return
                            parts.push(name)
                            if (veyra.setShortcut(root.capturingKey, parts.join("+"))) root.capturingKey = ""
                        }
                    }
                }

                // --- 组件与许可 ------------------------------------------
                ColumnLayout {
                    id: secAbout
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "about"
                    RowLayout {
                        spacing: 18
                        Image {
                            source: Theme.logoImage
                            sourceSize.width: 88
                            fillMode: Image.PreserveAspectFit
                        }
                        ColumnLayout {
                            spacing: 4
                            VH1 { text: "Veyra" }
                            Text {
                                text: qsTr("版本 ") + veyra.version
                                color: Theme.t2
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsBody
                            }
                        }
                    }
                    VGroup {
                        VRow {
                            label: qsTr("反馈问题")
                            hint: qsTr("打开 GitHub Issues，诊断信息已自动复制")
                            VButton { text: qsTr("打开"); onClicked: veyra.openFeedbackPage() }
                        }
                        VRow {
                            label: qsTr("赞助作者")
                            hint: qsTr("Patreon、微信与支付宝")
                            VButton { objectName: "about-sponsor"; text: qsTr("前往"); onClicked: root.section = "sponsor" }
                        }
                        VRow {
                            label: qsTr("交流群")
                            hint: qsTr("群二维码在项目主页 README 里")
                            VButton { text: qsTr("查看"); onClicked: veyra.openProjectPage() }
                        }
                        VRow {
                            label: qsTr("诊断信息")
                            hint: qsTr("复制后附在反馈里")
                            VButton { text: qsTr("复制"); onClicked: veyra.copyDiagnostics() }
                        }
                        VRow {
                            visible: !root.portable
                            label: qsTr("日志")
                            hint: root.portable ? "" : veyra.logFile
                            VButton { text: qsTr("打开目录"); ghost: true; onClicked: veyra.openLogFolder() }
                        }
                        VRow {
                            label: qsTr("用户数据")
                            hint: veyra.dataDirectory
                            VButton { text: qsTr("打开目录"); ghost: true; onClicked: veyra.openDataFolder() }
                        }
                    }
                    // The diagnostics the engine actually reports, shown verbatim.
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 220
                        radius: 9
                        color: Theme.card2
                        clip: true
                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 10
                            contentHeight: diagText.implicitHeight
                            clip: true
                            ScrollBar.vertical: VScrollBar { }
                            Text {
                                id: diagText
                                width: parent.width
                                text: veyra.diagnosticsReport()
                                color: Theme.t2
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fsSmall
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                // --- 赞助作者 ------------------------------------------------
                SponsorPanel {
                    id: secSponsor
                    objectName: "set-sponsor"
                    Layout.fillWidth: true
                    visible: root.section === "sponsor"
                    onOpenLink: id => veyra.openSponsorLink(id)
                }

                Loader {
                    Layout.fillWidth: true
                    active: root.portable && ["play","audio","comp"].includes(root.section)
                    visible: active
                    sourceComponent: ColumnLayout {
                        spacing: 12
                        VH1 { text: (root.sections.find(s => s.id === root.section) || {}).label || "" }
                        VGroup {
                            VolumeRow { visible: root.section === "audio" }
                            AudioOutputRow { visible: root.section === "audio" }
                            ScreenshotFolderRow { pngOnly: true; visible: root.section === "play" }
                            NetworkReconnectRow { visible: root.section === "play" && veyra.supportsSource("network") }
                            VRow {
                                visible: root.section === "comp"
                                label: qsTr("组件与许可")
                                VButton { objectName: "set-license-folder"; text: qsTr("打开目录"); onClicked: Qt.openUrlExternally(veyra.licenseFolder) }
                            }
                        }
                    }
                }

                Loader {
                    id: ps5Settings
                    Layout.fillWidth: true
                    active: root.section === "ps5" && (!root.portable || veyra.supportsSource("ps5"))
                    visible: active
                    sourceComponent: ColumnLayout {
                        spacing: 12
                        VH1 { text: qsTr("PS5 串流") }
                        Text {
                            visible: !root.portable
                            text: qsTr("主机配对凭据加密保存在用户数据目录。")
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                        }
                        VGroup {
                            VRow {
                                visible: !root.portable
                                label: qsTr("已保存主机")
                                hint: !root.portable && (veyra.ps5.host || "").length > 0 ? veyra.ps5.host + (veyra.remotePlayState.length > 0 ? " · " + veyra.remotePlayState : "") : qsTr("还没有配对的主机")
                                VButton { text: qsTr("管理"); onClicked: veyra.openPs5Dialog() }
                            }
                            VRow {
                                label: qsTr("画质")
                                VSelect {
                                    objectName: "set-ps5-quality"
                                    implicitWidth: 170
                                    options: Ps5Formats.qualities
                                    value: Ps5Formats.selectedOption(options, root.portable ? veyra.preferences.psQuality : veyra.ps5.quality, root.portable ? 3 : 0).label
                                    onPicked: id => root.portable ? veyra.setPreference("psQuality", Number(id)) : veyra.ps5Set("quality", Number(id))
                                }
                            }
                            VRow {
                                label: qsTr("编码")
                                hint: root.portable ? "" : qsTr("HDR 需要 PS5 实际输出 HDR 且 Windows HDR 开启")
                                VSeg {
                                    objectName: "set-ps5-codec"
                                    options: root.portable ? Ps5Formats.codecs.slice(0, 2) : Ps5Formats.codecs
                                    current: Ps5Formats.selectedOption(options, root.portable ? veyra.preferences.psCodec : veyra.ps5.codec, 0).id
                                    onPicked: id => root.portable ? veyra.setPreference("psCodec", Number(id)) : veyra.ps5Set("codec", Number(id))
                                }
                            }
                            VRow {
                                label: qsTr("请求码率")
                                hint: qsTr("发给 PS5 的带宽请求，主机不保证达到")
                                VSelect {
                                    objectName: "set-ps5-bitrate"
                                    implicitWidth: 130
                                    options: Ps5Formats.bitrates
                                    value: Ps5Formats.selectedOption(options, root.portable ? veyra.preferences.psBitrate : veyra.ps5.bitrate, root.portable ? 2 : 0).label
                                    onPicked: id => root.portable ? veyra.setPreference("psBitrate", Number(id)) : veyra.ps5Set("bitrate", Number(id))
                                }
                            }
                            VRow {
                                label: qsTr("PSN 账号")
                                hint: root.portable ? "" : qsTr("按指南用索尼官方登录获取 Account ID，再到 PS5 串流窗口填写并配对。切勿向第三方网站提供 NPSSO。")
                                hintBelow: true
                                RowLayout {
                                    spacing: 6
                                    VButton { objectName: "set-ps5-account-lookup"; visible: !root.portable; text: qsTr("获取 Account ID"); ghost: true; onClicked: veyra.ps5OpenAccountChecker() }
                                    VButton { objectName: "set-ps5-pairing"; text: qsTr("配对设置"); ghost: true; onClicked: veyra.openPs5Dialog() }
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            visible: !root.portable
                            implicitHeight: psNote.implicitHeight + 20
                            radius: 9
                            color: Qt.rgba(0.961, 0.784, 0.294, 0.06)
                            Text {
                                id: psNote
                                anchors.fill: parent
                                anchors.margins: 10
                                text: qsTr("这里和 PS5 串流窗口是同一份设置，下次连接时一起保存到该主机的配对档案。")
                                color: Theme.t2
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsSmall
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                Loader {
                    id: platformSections
                    Layout.fillWidth: true
                    active: !root.portable
                    visible: root.section !== "look"
                    sourceComponent: ColumnLayout {
                        readonly property var columns: ({play: secPlay, gamesub: secGameSub, audio: secAudio, perf: secPerf, compat: secCompat, comp: secComp})

                // --- 播放 ---
                ColumnLayout {
                    id: secPlay
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "play"
                    VH1 { text: qsTr("播放", "section") }
                    Text {
                        text: qsTr("文件播放、字幕与截图的默认行为。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        VRow {
                            label: qsTr("解码")
                            hint: (veyra.preferences.decode || "auto") === "hardware"
                                  ? qsTr("强制硬解 = 只用硬件解码，打不开时报错不回退；下次打开文件生效")
                                  : qsTr("自动 = 优先硬解，失败回退软解；下次打开文件生效")
                            VSeg {
                                objectName: "set-decode"
                                options: [{ id: "auto", label: qsTr("自动") }, { id: "hardware", label: qsTr("强制硬解") }, { id: "software", label: qsTr("软解") }]
                                current: veyra.preferences.decode || "auto"
                                onPicked: id => veyra.setPreference("decode", id)
                            }
                        }
                        VRow {
                            label: qsTr("HDR 输出格式")
                            hint: qsTr("HDR10 默认；补帧固定 HDR10，需要 Windows HDR 开启")
                            VSeg { options: [{id:"0",label:"HDR10"},{id:"1",label:qsTr("scRGB 浮点")}]; current: String(veyra.hdrOutputMode); onPicked: id => veyra.hdrOutputMode = Number(id) }
                        }
                        VRow {
                            label: qsTr("全屏自动开启系统 HDR")
                            hint: qsTr("仅在全屏播放 HDR 片源（或开启 RTX Video HDR）且未强制 SDR 预览时自动开启 Windows HDR，退出全屏或关闭后恢复")
                            VSwitch {
                                objectName: "set-auto-windows-hdr"
                                checked: veyra.preferences.autoWindowsHdr === true
                                onToggled: checked => veyra.setPreference("autoWindowsHdr", checked)
                            }
                        }
                        VRow {
                            label: qsTr("自动去隔行")
                            hint: veyra.deinterlaceAvailable ? qsTr("只处理标记为隔行的视频，优先使用 GPU；软解使用兼容算法。下次打开视频生效。") : qsTr("当前软件包未包含去隔行组件")
                            VSwitch { enabled: veyra.deinterlaceAvailable; checked: veyra.preferences.deinterlace !== false; onToggled: checked => veyra.setPreference("deinterlace",checked) }
                        }
                        // Network / server playback (#48). Read when a source opens.
                        VRow {
                            label: qsTr("网络缓冲")
                            hint: qsTr("网络地址、直播与服务器视频先攒一段再播放；服务器速度低于视频码率时暂停缓冲并说明原因，不会报错黑屏。下次打开网络视频生效")
                            VSeg {
                                objectName: "set-network-buffer"
                                options: [{ id: "auto", label: qsTr("自动") }, { id: "off", label: qsTr("关闭", "off") },
                                          { id: "small", label: qsTr("小") }, { id: "medium", label: qsTr("中") }, { id: "large", label: qsTr("大") }]
                                current: veyra.preferences.networkBuffer || "auto"
                                onPicked: id => veyra.setPreference("networkBuffer", id)
                            }
                        }
                        VRow {
                            label: qsTr("起播预缓冲")
                            hint: qsTr("开始播放前先攒够的秒数；“跟随缓冲档”按上面的缓冲档位决定。下次打开网络视频生效")
                            VSelect {
                                objectName: "set-network-prebuffer"
                                implicitWidth: 170
                                options: [{ id: "-1", label: qsTr("跟随缓冲档") }, { id: "0", label: qsTr("不等待") },
                                          { id: "3", label: qsTr("%1 秒").arg(3) }, { id: "5", label: qsTr("%1 秒").arg(5) },
                                          { id: "10", label: qsTr("%1 秒").arg(10) }, { id: "20", label: qsTr("%1 秒").arg(20) },
                                          { id: "30", label: qsTr("%1 秒").arg(30) }]
                                value: (options.find(o => o.id === (veyra.preferences.networkPrebuffer === undefined ? "-1" : String(veyra.preferences.networkPrebuffer))) || options[0]).label
                                onPicked: id => veyra.setPreference("networkPrebuffer", Number(id))
                            }
                        }
                        NetworkReconnectRow {}
                        VRow {
                            label: qsTr("损坏画面处理")
                            hint: (veyra.preferences.networkCorrupt || "conceal") === "keyframe"
                                  ? qsTr("等待关键帧 = 丢弃损坏的画面，停在上一帧直到下一个完好的关键帧；只对网络视频与 MPEG-TS 生效")
                                  : qsTr("保持画面 = 显示解码器修补后的画面，动作不中断；只对网络视频与 MPEG-TS 生效")
                            VSeg {
                                objectName: "set-network-corrupt"
                                options: [{ id: "conceal", label: qsTr("保持画面") }, { id: "keyframe", label: qsTr("等待关键帧") }]
                                current: veyra.preferences.networkCorrupt || "conceal"
                                onPicked: id => veyra.setPreference("networkCorrupt", id)
                            }
                        }
                        VRow {
                            visible: !root.portable
                            label: qsTr("HDR 截图格式")
                            hint: veyra.hdrScreenshotMode === "both"
                                  ? qsTr("HDR 画面同时保存色调映射后的 PNG（便于分享）与无损 JPEG XR（保留 HDR 亮度）；SDR 画面仍存 PNG。")
                                  : veyra.hdrScreenshotMode === "hdr"
                                    ? qsTr("HDR 画面仅保存无损 JPEG XR（.jxr）；SDR 画面仍存 PNG。")
                                    : qsTr("HDR 画面自动经 BT.2390 色调映射保存为 PNG，方便直接分享与预览；SDR 画面仍存 PNG。")
                            VSeg {
                                objectName: "set-hdr-screenshot-mode"
                                options: [
                                    { id: "sdr", label: qsTr("自动转 SDR") },
                                    { id: "both", label: qsTr("同时保存 SDR + HDR") },
                                    { id: "hdr", label: qsTr("仅保存 HDR") }
                                ]
                                current: veyra.hdrScreenshotMode
                                onPicked: id => veyra.setPreference("hdrScreenshotMode", id)
                            }
                        }
                        VRow {
                            label: qsTr("HDR 亮度曲线") + " / " + qsTr("HDR 元数据")
                            VButton {
                                objectName: "set-hdr-advanced-toggle"
                                text: root.hdrAdvancedExpanded ? qsTr("收起") : qsTr("展开")
                                trailingIcon: root.hdrAdvancedExpanded ? "up" : "down"
                                onClicked: root.hdrAdvancedExpanded = !root.hdrAdvancedExpanded
                            }
                        }
                        ColumnLayout {
                            objectName: "set-hdr-advanced-body"
                            Layout.fillWidth: true
                            spacing: 0
                            visible: root.hdrAdvancedExpanded
                            // HDR 亮度曲线: static, so the highlights are protected.
                            // One-click presets (same ids as the list page).
                            Flow {
                                Layout.fillWidth: true
                                Layout.preferredHeight: implicitHeight
                                spacing: 6
                                Repeater {
                                    model: [{id:"standard",label:qsTr("标准")},
                                            {id:"darkLift",label:qsTr("暗场提亮")},
                                            {id:"highlightGuard",label:qsTr("高光保护")},
                                            {id:"darkAndBright",label:qsTr("暗亮双修")},
                                            {id:"brightRoom",label:qsTr("明亮环境")},
                                            {id:"darkRoom",label:qsTr("暗室观影")},
                                            {id:"punch",label:qsTr("强化冲击")}]
                                    delegate: VButton {
                                        required property var modelData
                                        text: modelData.label
                                        ghost: true
                                        primary: veyra.hdrTuningPreset === modelData.id
                                        onClicked: veyra.applyHdrTuningPreset(modelData.id)
                                    }
                                }
                            }
                            VRow {
                                label: qsTr("HDR 亮度曲线")
                                hint: qsTr("静态曲线：抬暗部、定中灰、压高光")
                                value: veyra.hdrCurve ? qsTr("已开启") : qsTr("已关闭")
                                VSwitch {
                                    objectName: "hdrcurve-enabled"
                                    checked: veyra.hdrCurve
                                    onToggled: checked => veyra.hdrCurve = checked
                                }
                            }
                            VRow {
                                label: qsTr("强度")
                                hint: qsTr("0% 关闭曲线；峰值保护与元数据独立")
                                value: veyra.hdrCurveStrength + "%"
                                VSlider {
                                    objectName: "hdrcurve-strength"
                                    implicitWidth: 120
                                    valueFromModel: true
                                    resettable: true; defaultValue: 100
                                    from: 0; to: 200
                                    value: veyra.hdrCurveStrength
                                    onMoved: value => veyra.hdrCurveStrength = Math.round(value)
                                }
                            }
                            VRow {
                                label: qsTr("显示设备峰值 (nit)")
                                hint: veyra.hdrDisplayInfo.valid
                                    ? qsTr("系统报告：峰值 %1、全屏 %2、黑位 %3 nit")
                                        .arg(veyra.hdrDisplayInfo.peakNits)
                                        .arg(veyra.hdrDisplayInfo.fullFrameNits)
                                        .arg(Number(veyra.hdrDisplayInfo.minNits).toFixed(3))
                                    : qsTr("0 = 自动使用系统报告值")
                                value: veyra.hdrDisplayPeakNits > 0
                                    ? (veyra.hdrDisplayPeakNits + " nit") : qsTr("自动")
                                VSlider {
                                    objectName: "hdrcurve-displaypeak"
                                    implicitWidth: 120
                                    valueFromModel: true
                                    resettable: true; defaultValue: 0
                                    from: 0; to: 4000
                                    value: veyra.hdrDisplayPeakNits
                                    onMoved: value => veyra.hdrDisplayPeakNits = Math.round(value)
                                }
                            }
                            Repeater {
                                model: [{key:"shadowLiftEv100",label:qsTr("暗部抬升 (0.01 EV)"),from:-200,to:200,def:0},
                                        {key:"shadowRangeNits",label:qsTr("抬升范围 (nit)"),from:1,to:100,def:10,hint:qsTr("只在这个亮度以下的暗部生效")},
                                        {key:"midGrayNits",label:qsTr("中灰 (nit)"),from:100,to:500,def:203,hint:qsTr("203 = 中性；调高整体变亮，峰值不变")},
                                        {key:"highlightStartNits",label:qsTr("高光起点 (nit)"),from:0,to:2000,def:0,hint:qsTr("0 = 不做高光滚降")},
                                        {key:"rollOffPercent",label:qsTr("滚降强度 (%)"),from:10,to:200,def:100},
                                        {key:"peakCapNits",label:qsTr("峰值上限 (nit)"),from:0,to:4000,def:0,hint:qsTr("0 = 不限制")}]
                                delegate: VRow {
                                    required property var modelData
                                    label: modelData.label
                                    hint: modelData.hint || ""
                                    value: String(veyra.hdrCurveParams[modelData.key] ?? "—")
                                    VSlider {
                                        objectName: "hdrcurve-" + modelData.key
                                        implicitWidth: 150
                                        valueFromModel: true
                                        resettable: true; defaultValue: modelData.def
                                        from: modelData.from; to: modelData.to
                                        value: veyra.hdrCurveParams[modelData.key] ?? modelData.def
                                        onMoved: value => veyra.setHdrCurveParameter(modelData.key, Math.round(value))
                                    }
                                }
                            }
                            // HDR 元数据: what the display's own tone mapping works from.
                            VRow {
                                label: qsTr("HDR 元数据")
                                hint: qsTr("HDR10 提示；系统或显示器可能忽略")
                                value: veyra.hdrMetadataEnabled ? qsTr("已启用（HDR10）") : qsTr("已关闭")
                                VSwitch {
                                    objectName: "hdrmeta-enabled"
                                    checked: veyra.hdrMetadataEnabled
                                    onToggled: checked => veyra.hdrMetadataEnabled = checked
                                }
                            }
                            Repeater {
                                model: [{key:"masteringPeakNits",label:qsTr("母版峰值 (nit)"),from:0,to:4000,def:0,hint:qsTr("0 = 跟随片源；实际效果取决于显示设备")},
                                        {key:"maxCllNits",label:qsTr("MaxCLL (nit)"),from:0,to:4000,def:0,hint:qsTr("0 = 跟随片源")},
                                        {key:"maxFallNits",label:qsTr("MaxFALL (nit)"),from:0,to:4000,def:0,hint:qsTr("0 = 跟随片源")}]
                                delegate: VRow {
                                    required property var modelData
                                    label: modelData.label
                                    hint: modelData.hint || ""
                                    value: String(veyra.hdrMetadataParams[modelData.key] ?? "—")
                                    VSlider {
                                        objectName: "hdrmeta-" + modelData.key
                                        implicitWidth: 150
                                        valueFromModel: true
                                        resettable: true; defaultValue: modelData.def
                                        from: modelData.from; to: modelData.to
                                        value: veyra.hdrMetadataParams[modelData.key] ?? modelData.def
                                        onMoved: value => veyra.setHdrMetadataParameter(modelData.key, Math.round(value))
                                    }
                                }
                            }

                        }
                        VRow {
                            label: qsTr("字幕默认字号")
                            hint: qsTr("双行不自动缩小；更多样式在字幕设置里")
                            VSeg {
                                objectName: "set-subsize"
                                readonly property int size: veyra.preferences.subtitleSize || 22
                                options: [{ id: "18", label: qsTr("小") }, { id: "22", label: qsTr("中") }, { id: "28", label: qsTr("大") }]
                                current: size <= 19 ? "18" : size >= 26 ? "28" : "22"
                                onPicked: id => veyra.setPreference("subtitleSize", Number(id))
                            }
                        }
                        VRow {
                            visible: (veyra.liveTranslation || null) !== null
                            label: qsTr("实时翻译")
                            VButton {
                                objectName: "set-live-translation"
                                text: qsTr("实时翻译设置…")
                                onClicked: root.requestPage("translation")
                            }
                        }
                        ScreenshotFolderRow {}
                    VGroup {
                        objectName: "set-recording"
                        VRow {
                            label: qsTr("录制保存位置")
                            hint: veyra.recordingDirectory + qsTr("（MP4，录下处理后的画面和正在播放的声音）")
                            RowLayout {
                                spacing: 6
                                VButton { text: qsTr("打开"); ghost: true; onClicked: veyra.openRecordingDirectory() }
                                VButton { objectName: "set-recdir"; text: qsTr("更改…"); onClicked: veyra.chooseRecordingDirectory() }
                            }
                        }
                        VRow {
                            label: qsTr("录制码率")
                            hint: qsTr("自动按画面尺寸和帧率选择；数字为 Mbps，越高越清晰、文件也越大")
                            VSeg {
                                objectName: "set-recbitrate"
                                options: [{ id: "0", label: qsTr("自动") }, { id: "8", label: "8" }, { id: "16", label: "16" }, { id: "20", label: "20" }, { id: "40", label: "40" }, { id: "80", label: "80" }]
                                current: String(veyra.recordingBitrateMbps)
                                onPicked: id => veyra.setPreference("recordBitrateMbps", Number(id))
                            }
                        }
                        VRow {
                            label: qsTr("录制帧率")
                            hint: qsTr("跟随显示可录到补帧后的画面；限速则按该帧率抽帧")
                            VSeg {
                                objectName: "set-recfps"
                                options: [{ id: "0", label: qsTr("跟随") }, { id: "30", label: "30" }, { id: "60", label: "60" }, { id: "120", label: "120" }]
                                current: String(veyra.recordingFpsLimit)
                                onPicked: id => veyra.setPreference("recordFps", Number(id))
                            }
                        }
                        VRow {
                            label: qsTr("录制分段")
                            hint: qsTr("达到任一限制后，在下一关键帧分段。0 表示关闭，设置在下次录制时生效。")
                            RowLayout {
                                DialogHost.VTextField {
                                    objectName: "record-split-seconds"
                                    implicitWidth: 74
                                    text: String(veyra.preferences.recordSplitSeconds || 0)
                                    validator: IntValidator { bottom: 0; top: 86400 }
                                    onEdited: veyra.setPreference("recordSplitSeconds", Number(text))
                                }
                                Text { text: qsTr("秒"); color: Theme.t3; font.pixelSize: Theme.fsSmall }
                                DialogHost.VTextField {
                                    objectName: "record-split-mib"
                                    implicitWidth: 88
                                    text: String(veyra.preferences.recordSplitMiB || 0)
                                    validator: IntValidator { bottom: 0; top: 1048576 }
                                    onEdited: veyra.setPreference("recordSplitMiB", Number(text))
                                }
                                Text { text: "MiB"; color: Theme.t3; font.pixelSize: Theme.fsSmall }
                            }
                        }
                        VRow {
                            label: qsTr("录制编码")
                            hint: qsTr("HDR 画面固定使用 HEVC 10bit；宽或高超过 4096 时自动使用 HEVC")
                            VSeg {
                                objectName: "set-rechevc"
                                options: [{ id: "0", label: "H.264" }, { id: "1", label: "HEVC" }]
                                current: veyra.recordingHevc ? "1" : "0"
                                onPicked: id => veyra.setPreference("recordHevc", id === "1")
                            }
                        }
                        VRow {
                            label: qsTr("二次编码")
                            hint: qsTr("编码器先快速分析一遍画面再分配码率，同样码率下快速运动和复杂画面更清晰；仅 NVIDIA（NVENC），四分之一分辨率首遍更轻，完整分辨率最好但更重 · 默认关闭")
                            VSeg {
                                objectName: "set-recmultipass"
                                options: [{ id: "0", label: qsTr("关闭") }, { id: "1", label: qsTr("四分之一") }, { id: "2", label: qsTr("完整") }]
                                current: String(veyra.preferences.recordMultipass !== undefined ? veyra.preferences.recordMultipass : 0)
                                onPicked: id => veyra.setPreference("recordMultipass", Number(id))
                            }
                        }
                        VRow {
                            label: qsTr("心理视觉调优")
                            hint: qsTr("自适应量化：把码率挪到眼睛更敏感的地方（平坦天空、暗部、静止细节），减少色块；仅 NVIDIA（NVENC），显卡支持时再加时间自适应量化 · 默认关闭")
                            VSwitch {
                                objectName: "set-recpsychoaq"
                                checked: veyra.preferences.recordPsychoAq === true
                                onToggled: v => veyra.setPreference("recordPsychoAq", v)
                            }
                        }
                        VRow {
                            label: qsTr("录制时包含 GameSub HUD")
                            hint: qsTr("将增强字幕、歌词和 HUD 写入手动录制的 MP4，下次录制时生效")
                            VSwitch {
                                objectName: "set-rec-gamesub-hud"
                                checked: veyra.preferences.recordGameSubHud !== false
                                onToggled: v => veyra.setPreference("recordGameSubHud", v)
                            }
                        }
                        VRow {
                            label: qsTr("录制声音")
                            hint: qsTr("录入所选音频输入，不受音量、静音和本机音频监听开关影响；采集卡需选择音频输入")
                            VSwitch {
                                objectName: "set-recaudio"
                                checked: veyra.recordingAudio
                                onToggled: v => veyra.setPreference("recordAudio", v)
                            }
                        }
                        // Microphone (#101): mixed into the sound, or a track of its own.
                        VRow {
                            label: qsTr("录制麦克风")
                            hint: qsTr("同时录入麦克风；默认混进录制声音，也可以放在单独的音轨")
                            VSwitch {
                                objectName: "set-recmic"
                                checked: veyra.recordingMicrophone
                                onToggled: v => { veyra.setPreference("recordMic", v); if (v) veyra.refreshMicrophones() }
                            }
                        }
                        VRow {
                            visible: veyra.recordingMicrophone
                            onVisibleChanged: if (visible) veyra.refreshMicrophones()
                            label: qsTr("麦克风设备")
                            hint: qsTr("需要在 Windows 设置 → 隐私和安全性 → 麦克风 中允许桌面应用访问")
                            VSelect {
                                objectName: "set-recmic-device"
                                implicitWidth: 230
                                options: [{ id: "", label: qsTr("系统默认麦克风") }].concat(veyra.microphoneDevices)
                                value: (options.find(o => o.id === veyra.recordingMicrophoneId)
                                        || { label: qsTr("已选设备（未连接）") }).label
                                onPicked: id => veyra.setPreference("recordMicDevice", id)
                            }
                        }
                        VRow {
                            visible: veyra.recordingMicrophone
                            label: qsTr("麦克风单独音轨")
                            hint: qsTr("开启后麦克风在第 2 条音轨，剪辑时可单独调整；普通播放器通常只播放第 1 条")
                            VSwitch {
                                objectName: "set-recmic-track"
                                checked: veyra.recordingMicrophoneTrack
                                onToggled: v => veyra.setPreference("recordMicTrack", v)
                            }
                        }
                    }
                    VGroup {
                        objectName: "set-virtual-camera-group"
                        VRow {
                            label: qsTr("直播软件兼容组件")
                            hint: {
                                const c = veyra.virtualCameraState || {}
                                if(c.installing) return qsTr("正在安装或卸载，请完成 Windows 管理员确认")
                                if(c.setupError) return c.setupError
                                if(c.systemOutdated) return qsTr("系统级组件是旧版本，管理员运行的 OBS 等直播软件会看不到画面；请点击“更新组件”")
                                return c.systemInstalled ? qsTr("已安装系统级组件，支持管理员运行的直播软件")
                                                         : qsTr("当前仅注册到本用户；管理员运行的 OBS 等直播软件需要安装系统级组件")
                            }
                            VButton {
                                objectName: "set-virtual-camera-install"
                                primary: !!(veyra.virtualCameraState || {}).systemOutdated
                                text: (veyra.virtualCameraState || {}).systemOutdated ? qsTr("更新组件")
                                    : (veyra.virtualCameraState || {}).systemInstalled ? qsTr("修复组件") : qsTr("安装组件")
                                enabled: !(veyra.virtualCameraState || {}).installing
                                onClicked: veyra.installVirtualCamera()
                            }
                        }
                        VRow {
                            label: qsTr("虚拟摄像机")
                            hint: qsTr("在直播软件的视频采集设备中选择 Veyra Virtual Camera；输出处理后的完整画面，不需要全屏")
                            VSwitch {
                                objectName: "set-virtual-camera-toggle"
                                checked: veyra.virtualCameraEnabled
                                onToggled: enabled => veyra.setVirtualCameraEnabled(enabled)
                            }
                        }
                        VRow {
                            label: qsTr("摄像机输出帧率")
                            hint: qsTr("自动：跟随直播软件为摄像机选的帧率（如 OBS 设 60 或 120），补帧 3X、4X 时按均匀时间挑帧；固定值为上限。SDR 视频输出，声音请单独采集；XeSS 显示端生成的帧不包含在内")
                            VSeg {
                                objectName: "set-virtual-camera-fps"
                                options: [{id: "0", label: qsTr("自动")}, {id: "30", label: "30"}, {id: "60", label: "60"}, {id: "120", label: "120"}]
                                current: String(veyra.virtualCameraFps)
                                onPicked: id => veyra.setPreference("virtualCameraFps", Number(id))
                            }
                        }
                        VRow {
                            objectName: "set-virtual-camera-subtitles"
                            label: qsTr("虚拟摄像头包含字幕与游戏 HUD")
                            hint: qsTr("开启后，将普通字幕、实时翻译与电台/警用游戏 HUD 直接合成进虚拟摄像头画面，便于推流或共享。")
                            VSwitch {
                                objectName: "set-virtual-camera-subtitles-switch"
                                checked: veyra.preferences.virtualCameraSubtitles !== false
                                onToggled: v => veyra.setPreference("virtualCameraSubtitles", v)
                            }
                        }
                        VRow {
                            label: qsTr("摄像机状态")
                            hint: {
                                const c = veyra.virtualCameraState || {}
                                if (c.error) return c.error
                                if (!c.active) return qsTr("已关闭；每次启动软件后需手动启用")
                                if (!(c.width > 0)) return qsTr("已启用，等待处理后的画面")
                                const size = qsTr("%1 × %2 · 已输出 %3 帧 · 跳过 %4 帧").arg(c.width).arg(c.height).arg(c.frames).arg(c.dropped)
                                           + (c.consumerFps > 0 ? qsTr(" · 直播软件请求 %1 帧/秒").arg(c.consumerFps) : "")
                                return c.processingWidth !== c.width || c.processingHeight !== c.height
                                     ? size + qsTr("（处理尺寸 %1 × %2）").arg(c.processingWidth).arg(c.processingHeight) : size
                            }
                            VButton { objectName: "set-virtual-camera-uninstall"; text: qsTr("卸载摄像机"); ghost: true; enabled: !(veyra.virtualCameraState || {}).installing; onClicked: veyra.uninstallVirtualCamera() }
                        }
                        // The consumer takes evenly spaced pictures: from a rate that is not a whole
                        // multiple of its own (90 against 60: 3X on a 30 fps game) they cannot be even.
                        VRow {
                            objectName: "set-virtual-camera-rhythm"
                            readonly property var cam: veyra.virtualCameraState || {}
                            readonly property real ratio: cam.presentedFps > 0 && cam.consumerFps > 0
                                ? Math.max(cam.presentedFps, cam.consumerFps) / Math.min(cam.presentedFps, cam.consumerFps) : 1
                            visible: !!cam.active && Math.abs(ratio - Math.round(ratio)) > 0.1
                            label: qsTr("直播画面节奏")
                            hintColor: Theme.warn
                            hint: qsTr("画面 %1 帧/秒不是直播软件 %2 帧/秒的整数倍，直播画面会一快一慢交替。请换成整数倍的补帧倍数，例如 30 帧游戏直播 60 帧时用 2X 或 4X")
                                  .arg(cam.presentedFps).arg(cam.consumerFps)
                        }
                    }
                    // Instant replay (#103): the last few seconds or minutes in memory.
                    VGroup {
                        objectName: "set-replay-group"
                        VRow {
                            label: qsTr("即时回放")
                            hint: qsTr("在内存中保留最近一段画面和声音，按 %1 保存到录制保存位置；会多占用一路硬件编码").arg(veyra.shortcuts.replay || qsTr("快捷键"))
                            VSwitch {
                                objectName: "set-replay"
                                checked: veyra.replayEnabled
                                onToggled: v => veyra.setPreference("replayEnabled", v)
                            }
                        }
                        VRow {
                            visible: veyra.replayEnabled
                            label: qsTr("回放长度")
                            hint: {
                                const s = veyra.replayState || {}
                                if (!s.active || !(s.seconds > 0)) return qsTr("播放时开始缓存；录制码率越高，占用内存越多")
                                if (s.memoryLimited) return qsTr("内存上限只够保留 %1 秒（约 %2 MB），可降低录制码率").arg(s.seconds).arg(s.megabytes)
                                return qsTr("已缓存 %1 秒，占用内存约 %2 MB").arg(s.seconds).arg(s.megabytes)
                            }
                            VSeg {
                                objectName: "set-replay-seconds"
                                options: [{ id: "15", label: qsTr("15 秒") }, { id: "30", label: qsTr("30 秒") }, { id: "60", label: qsTr("1 分钟") },
                                          { id: "120", label: qsTr("2 分钟") }, { id: "300", label: qsTr("5 分钟") }, { id: "600", label: qsTr("10 分钟") }]
                                current: String(veyra.replaySeconds)
                                onPicked: id => veyra.setPreference("replaySeconds", Number(id))
                            }
                        }
                    }
                    }
                    VGroup {
                        objectName: "set-smooth-motion"
                        VRow {
                            label: qsTr("Smooth Motion 开启方法")
                            hint: qsTr("NVIDIA 驱动级 AI 插帧，与软件内补帧二选一")
                            VButton {
                                text: smoothHelp.visible ? qsTr("收起") : qsTr("查看")
                                ghost: true
                                onClicked: smoothHelp.visible = !smoothHelp.visible
                            }
                        }
                        Text {
                            id: smoothHelp
                            visible: false
                            Layout.fillWidth: true
                            Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.bottomMargin: 10
                            text: qsTr("只用驱动补帧时：在专业模式的补帧页关闭补帧，再到 NVIDIA App 打开 Smooth Motion（AI 插帧）。") + "\n"
                                  + qsTr("只用 DLSS / XeSS 补帧时：到 NVIDIA App 关闭 Smooth Motion。") + "\n"
                                  + qsTr("软件不检测、不拦截两者叠加，也不修改驱动配置；AMD FSR 补帧暂不提供。")
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                            lineHeight: 1.3
                        }
                    }

                }

                // --- 游戏字幕增强 ---
                ColumnLayout {
                    id: secGameSub
                    objectName: "sec-gamesub"
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "gamesub"
                    readonly property bool radioEnabled: Number(veyra.preferences.gameSubRadioEnabled ?? 1) !== 0
                    readonly property bool npcEnabled: Number(veyra.preferences.gameSubNpcEnabled ?? 1) !== 0
                    readonly property bool lyricsEnabled: Number(veyra.preferences.gameSubLyricsEnabled ?? 1) !== 0
                    readonly property bool policeEnabled: Number(veyra.preferences.gameSubPoliceEnabled ?? 1) !== 0
                    VH1 { text: qsTr("游戏字幕增强") }
                    Text {
                        text: qsTr("实时监听游戏音频，为原本缺少字幕的电台播客、音乐歌词、街头路人对话和警用电台补充字幕与战术 HUD。4 类字幕可独立开关并分别调整样式。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VEyebrow { text: qsTr("总开关与通用") }
                    VGroup {
                        objectName: "gamesub-general-group"
                        visible: veyra.gameSubEnabled !== undefined
                        VRow {
                            objectName: "gamesub-status-row"
                            label: qsTr("启用游戏字幕增强")
                            hint: veyra.gameSubStatus || qsTr("总开关。开启后自动加载字幕库并监听游戏音频；关闭后完全停止后台识别，不占用性能。")
                            hintColor: veyra.gameSubStatus ? Theme.t2 : Theme.t3
                            hintBelow: hint.includes("\n")
                            VSwitch {
                                objectName: "set-gamesub-subtitles"
                                checked: veyra.gameSubEnabled === true
                                onToggled: checked => veyra.gameSubEnabled = checked
                            }
                        }
                        VRow {
                            objectName: "gamesub-display-mode-row"
                            label: qsTr("字幕语言")
                            hint: qsTr("统一设置所有游戏字幕的语言显示方式：中文优先（无译文时显示原文）、仅显示原文，或中英双语对照。")
                            VSelect {
                                objectName: "set-gamesub-display-mode"
                                options: [{ id: "0", label: qsTr("中文优先") },
                                          { id: "1", label: qsTr("仅原文") },
                                          { id: "2", label: qsTr("双语") }]
                                value: (options[veyra.gameSubDisplayMode] || options[0]).label
                                onPicked: id => veyra.gameSubDisplayMode = Number(id)
                            }
                        }
                        VRow {
                            objectName: "gamesub-offset-row"
                            label: qsTr("字幕时间微调")
                            hint: veyra.audioSyncMode === 0 && veyra.audioSyncLive
                                ? qsTr("已自动跟随音频延迟补偿（%1 ms）。如果字幕仍然偏快或偏慢，可拖动微调：正值让字幕提前，负值让字幕延后。").arg(veyra.audioCompensationMs.toFixed(0))
                                : qsTr("当字幕与声音不同步时可手动微调：向右拖（正值）让字幕提前出现，向左拖（负值）让字幕延后出现；双击右侧数值可直接输入。")
                            value: gamesubOffset.displayedValue + " ms"
                            VSlider {
                                id: gamesubOffset
                                objectName: "set-gamesub-offset"
                                from: -5000; to: 5000; stepSize: 1
                                value: veyra.gameSubOffsetMs || 0
                                valueFromModel: true; center: true
                                resettable: true; defaultValue: 0
                                live: false
                                onMoved: ms => veyra.gameSubOffsetMs = Math.round(ms)
                            }
                        }
                        VRow {
                            label: qsTr("电台/播客字幕库目录")
                            hint: veyra.gameSubDatabaseName
                                ? qsTr("当前字幕库：%1（替换或放入新版数据库可覆盖内置库）").arg(veyra.gameSubDatabaseName)
                                : qsTr("未找到字幕库文件；请检查 GameSub 目录")
                            VButton {
                                objectName: "set-gamesub-open-dir"
                                ghost: true
                                text: qsTr("打开目录")
                                onClicked: veyra.openGameSubDirectory()
                            }
                        }
                    }
                    VEyebrow { text: qsTr("独立更新"); Layout.topMargin: 4 }
                    VGroup {
                        objectName: "gamesub-radio-group"
                        VRow {
                            objectName: "gamesub-radio-enabled-row"
                            label: qsTr("电台与播客字幕")
                            hint: qsTr("开启后显示车内电台主持人发言、电台广告以及播客节目字幕；播放电台或音乐时会自动优先显示，不与路人对话混在一起。")
                            VSwitch {
                                objectName: "set-gamesub-radio"
                                checked: secGameSub.radioEnabled
                                onToggled: checked => veyra.setPreference("gameSubRadioEnabled", checked ? 1 : 0)
                            }
                        }
                        VRow {
                            objectName: "gamesub-size-row"
                            label: qsTr("对白字幕大小")
                            hint: qsTr("调整电台、播客和路人 NPC 对白字幕的字体大小，不影响音乐歌词与警用电台。")
                            enabled: secGameSub.radioEnabled || secGameSub.npcEnabled
                            opacity: enabled ? 1 : 0.5
                            VSeg {
                                objectName: "set-gamesub-size"
                                options: [{ id: "0", label: qsTr("小") }, { id: "1", label: qsTr("中") }, { id: "2", label: qsTr("大") }]
                                current: String(veyra.preferences.gameSubSize ?? 1)
                                onPicked: id => veyra.setPreference("gameSubSize", Number(id))
                            }
                        }
                        VRow {
                            objectName: "gamesub-position-row"
                            label: qsTr("对白字幕位置")
                            hint: qsTr("选择电台、播客与路人字幕的显示位置，自动避开游戏自带字幕；放在上部也会避让警情面板。")
                            enabled: secGameSub.radioEnabled || secGameSub.npcEnabled
                            opacity: enabled ? 1 : 0.5
                            VSeg {
                                objectName: "set-gamesub-position"
                                options: [{ id: "1", label: qsTr("上部") },
                                          { id: "2", label: qsTr("官方字幕上方") },
                                          { id: "0", label: qsTr("官方字幕下方") }]
                                current: String(veyra.preferences.gameSubPosition ?? 0)
                                onPicked: id => veyra.setPreference("gameSubPosition", Number(id))
                            }
                        }
                    }
                    VEyebrow { text: qsTr("路人 NPC"); Layout.topMargin: 4 }
                    VGroup {
                        objectName: "gamesub-npc-group"
                        VRow {
                            objectName: "gamesub-npc-enabled-row"
                            label: qsTr("路人 NPC 字幕")
                            hint: qsTr("开启后显示街头行人、商店等环境路人的闲聊字幕。字号与位置跟随上方“对白字幕”设置，播放电台或歌曲时会自动让位。")
                            VSwitch {
                                objectName: "set-gamesub-npc"
                                checked: secGameSub.npcEnabled
                                onToggled: checked => veyra.setPreference("gameSubNpcEnabled", checked ? 1 : 0)
                            }
                        }
                        NpcSubtitleModeRow {
                            bridge: veyra
                            enabled: secGameSub.npcEnabled
                            opacity: enabled ? 1 : 0.5
                        }
                    }
                    VEyebrow { text: qsTr("音乐歌词"); Layout.topMargin: 4 }
                    VGroup {
                        objectName: "gamesub-lyrics-group"
                        VRow {
                            objectName: "gamesub-lyrics-enabled-row"
                            label: qsTr("音乐歌词字幕")
                            hint: qsTr("开启后在识别到电台歌曲时显示逐句滚动歌词；关闭后不再显示任何音乐歌词、歌名或歌手信息。")
                            VSwitch {
                                objectName: "set-gamesub-lyrics"
                                checked: secGameSub.lyricsEnabled
                                onToggled: checked => veyra.setPreference("gameSubLyricsEnabled", checked ? 1 : 0)
                            }
                        }
                        VRow {
                            objectName: "gamesub-lyrics-size-row"
                            label: qsTr("歌词字号")
                            hint: qsTr("单独调整滚动歌词的文字大小，不影响电台播客、路人或警用电台字幕。")
                            enabled: secGameSub.lyricsEnabled
                            opacity: enabled ? 1 : 0.5
                            VSeg {
                                objectName: "set-gamesub-lyrics-size"
                                options: [{id:"0",label:qsTr("小")},{id:"1",label:qsTr("中")},{id:"2",label:qsTr("大")}]
                                current: String(veyra.preferences.gameSubLyricsSize ?? 1)
                                onPicked: id => veyra.setPreference("gameSubLyricsSize", Number(id))
                            }
                        }
                        VRow {
                            objectName: "gamesub-lyrics-position-row"
                            label: qsTr("歌词位置")
                            hint: qsTr("选择歌词停靠在画面哪一侧：“左/右”附带显示歌名与歌手，“上/下”仅显示精简歌词。")
                            enabled: secGameSub.lyricsEnabled
                            opacity: enabled ? 1 : 0.5
                            VSeg {
                                objectName: "set-gamesub-lyrics-position"
                                options: [{id:"2",label:qsTr("上")},{id:"3",label:qsTr("下")},
                                          {id:"1",label:qsTr("左")},{id:"0",label:qsTr("右")}]
                                current: String(veyra.preferences.gameSubLyricsPosition ?? 0)
                                onPicked: id => veyra.setPreference("gameSubLyricsPosition", Number(id))
                            }
                        }
                    }
                    VEyebrow { text: qsTr("警用电台"); Layout.topMargin: 4 }
                    VGroup {
                        objectName: "gamesub-police-group"
                        VRow {
                            objectName: "gamesub-police-enabled-row"
                            label: qsTr("警用电台字幕")
                            hint: qsTr("开启后在画面左上区域独立显示警方调度与警员无线电播报字幕，不遮挡底部对白；关闭后同时隐藏警方情报面板。")
                            VSwitch {
                                objectName: "set-gamesub-police"
                                checked: secGameSub.policeEnabled
                                onToggled: checked => veyra.setPreference("gameSubPoliceEnabled", checked ? 1 : 0)
                            }
                        }
                        VRow {
                            objectName: "gamesub-police-display-row"
                            label: qsTr("警用电台显示")
                            hint: qsTr("简洁播报：仅显示警用电台逐句字幕，画面更清爽；详细信息：额外在所选位置显示警方情报面板（目视状态、最后位置、载具与增援动态）。")
                            enabled: Number(veyra.preferences.gameSubPoliceEnabled ?? 1) !== 0
                            opacity: enabled ? 1 : 0.5
                            VSeg {
                                objectName: "set-gamesub-police-display-mode"
                                options: [{id:"0",label:qsTr("简洁播报")},
                                          {id:"1",label:qsTr("详细信息")}]
                                current: String(veyra.preferences.gameSubPoliceDisplayMode ?? 1)
                                onPicked: id => veyra.setPreference("gameSubPoliceDisplayMode", Number(id))
                            }
                        }
                        VRow {
                            objectName: "gamesub-police-position-row"
                            label: qsTr("警用电台位置")
                            hint: qsTr("右下角布局将无线电字幕放在情报面板上方。")
                            VSeg {
                                objectName: "set-gamesub-police-position"
                                options: [{id:"0",label:qsTr("左上角")},
                                          {id:"1",label:qsTr("右下角")}]
                                current: String(veyra.preferences.gameSubPolicePosition ?? 0)
                                onPicked: id => veyra.setPreference("gameSubPolicePosition", Number(id))
                            }
                        }
                    }
                }

                // --- 音频 ---
                ColumnLayout {
                    id: secAudio
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "audio"
                    VH1 { text: qsTr("音频") }
                    Text {
                        text: qsTr("声音同步、音量与输出设备。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        VRow {
                            label: qsTr("声音同步")
                            hint: veyra.audioSyncMode === 0 ? (veyra.audioSyncLive ? qsTr("软件估算补偿 ") + veyra.audioCompensationMs.toFixed(0) + " ms" : qsTr("自动估算 · 采集卡 / PS5 实时输入时生效"))
                                  : veyra.audioSyncMode === 1 ? qsTr("手动偏移 · 实时输入时生效") : qsTr("关闭补偿")
                            VSeg {
                                options: [{ id: "0", label: qsTr("自动估算") }, { id: "1", label: qsTr("手动") }, { id: "2", label: qsTr("关闭", "off") }]
                                current: String(veyra.audioSyncMode)
                                onPicked: id => veyra.audioSyncMode = Number(id)
                            }
                        }
                        VRow {
                            label: qsTr("音频偏移")
                            hint: qsTr("正值延后音频")
                            value: veyra.audioOffsetMs + " ms"
                            VSlider {
                                implicitWidth: 150
                                center: true
                                from: -250; to: 250; value: veyra.audioOffsetMs; enabledControl: veyra.audioSyncMode === 1
                                onMoved: veyra.audioOffsetMs = Math.round(value)
                            }
                        }
                        VolumeRow {}
                    }
                    VGroup {
                        VRow {
                            label: qsTr("输出设备与下混")
                            hint: veyra.audioOutputStatus
                            VButton { text: qsTr("音频设置…"); onClicked: veyra.openAudioDialog() }
                        }
                    }
                }

                // --- 性能 ---
                ColumnLayout {
                    id: secPerf
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "perf"
                    VH1 { text: qsTr("性能") }
                    Text {
                        text: qsTr("显卡调度、预热与资源监控。默认设置适合大多数机器。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        VRow {
                            label: qsTr("GPU 优先级")
                            hint: veyra.gpuPriorityStatus + qsTr("。默认使用「高」。自动模式在窗口使用「高」，全屏确认直出后可切到「实时」。")
                            VSeg {
                                objectName: "set-gpu-priority"
                                options: [{ id: "auto", label: qsTr("自动") }, { id: "normal", label: qsTr("普通") }, { id: "high", label: qsTr("高") }, { id: "realtime", label: qsTr("实时") }]
                                current: veyra.gpuPriorityMode
                                onPicked: id => veyra.setPreference("gpuPriority", id)
                            }
                        }
                        VRow {
                            label: qsTr("启动时预热增强组件")
                            hint: !veyra.enhancementPrewarmAvailable
                                  ? qsTr("当前显卡不支持预热")
                                  : qsTr("默认关闭。开启后首页空闲时预先准备已启用的单层 NR 或超分，首次打开约快 2 秒；准备好后会一直占用约 0.8–1.8 GB 显存，直到打开视频")
                            VSwitch {
                                objectName: "set-prewarm-enhancement"
                                enabled: veyra.enhancementPrewarmAvailable
                                checked: veyra.preferences.prewarmEnhancement === true
                                onToggled: v => veyra.setPreference("prewarmEnhancement", v)
                            }
                        }
                        VRow {
                            label: qsTr("GPU 占用监控")
                            hint: qsTr("专业页「GPU 占用」只统计这一块显卡") + (veyra.gpuMonitorName ? qsTr("；当前：") + veyra.gpuMonitorName : "")
                            VSelect {
                                objectName: "set-monitor-gpu"
                                implicitWidth: 230
                                options: veyra.gpuMonitorChoices
                                value: (options.find(o => o.id === (veyra.preferences.monitorGpu || "")) || options[0] || { label: "—" }).label
                                onPicked: id => veyra.setPreference("monitorGpu", id)
                            }
                        }
                        VRow {
                            label: qsTr("同时用这块显卡运算")
                            hint: veyra.computeGpuHint
                            VSwitch {
                                objectName: "set-compute-gpu"
                                checked: veyra.preferences.computeOnMonitorGpu === true
                                onToggled: v => veyra.setPreference("computeOnMonitorGpu", v)
                            }
                        }
                        VRow {
                            label: qsTr("全屏帧率")
                            hint: qsTr("在视频上显示提交 FPS、上屏 FPS 和真实上屏 1% Low（允许撕裂或 XeSS 模式下上屏与 1% Low 显示 --）。全屏时按 %1 切换。").arg(veyra.shortcuts.fullscreenStats || qsTr("快捷键"))
                            VSwitch {
                                objectName: "fullscreen-frame-stats"
                                checked: !!veyra.preferences.fullscreenFrameStats
                                onToggled: v => veyra.setPreference("fullscreenFrameStats", v)
                            }
                        }
                        VRow {
                            label: qsTr("帧率显示位置")
                            visible: !!veyra.preferences.fullscreenFrameStats
                            VSelect {
                                objectName: "fullscreen-frame-stats-corner"
                                options: [{id:"0",label:qsTr("左上")},{id:"1",label:qsTr("右上")},
                                          {id:"2",label:qsTr("左下")},{id:"3",label:qsTr("右下")}]
                                value: options[veyra.preferences.fullscreenFrameStatsCorner ?? 1].label
                                onPicked: id => veyra.setPreference("fullscreenFrameStatsCorner", Number(id))
                            }
                        }
                        VRow {
                            label: qsTr("全屏显存增长保护")
                            hint: qsTr("检测异常增长时自动退出全屏；默认关闭")
                            VSwitch {
                                objectName: "set-fullscreen-memory-protection"
                                checked: !!veyra.preferences.fullscreenMemoryProtection
                                onToggled: v => veyra.setPreference("fullscreenMemoryProtection", v)
                            }
                        }
                    }
                }

                // --- 兼容 ---
                ColumnLayout {
                    id: secCompat
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "compat"
                    VH1 { text: qsTr("兼容") }
                    Text {
                        text: qsTr("界面绘制、OBS、监控软件兼容需重启；HDR 补帧兼容可在播放中切换。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        VRow {
                            // 界面绘制 (veyra/ui/InterfaceRenderer.h, read by main.cpp at start).
                            // Software by default: no swapchain or D3D12 device of its own for
                            // overlays to hook, and no video memory. OBS 游戏采集兼容 and
                            // 监控软件兼容 still draw in software when GPU is chosen.
                            readonly property bool gpuChosen: veyra.preferences.uiRenderer === "gpu"
                            label: qsTr("界面绘制")
                            hint: gpuChosen
                                  ? (!veyra.softwareUiActive
                                     ? qsTr("显卡绘制：动画更顺，带阴影与模糊；占用显存和 GPU，可能与小飞机等监控软件冲突")
                                     : veyra.obsGameCaptureActive
                                       ? qsTr("OBS 游戏采集兼容开启时，界面始终软件绘制")
                                       : veyra.overlayCompatActive
                                         ? qsTr("本次检测到监控软件，仍用软件绘制（监控软件兼容：自动）")
                                         : qsTr("重启后生效"))
                                  : (veyra.softwareUiActive
                                     ? qsTr("软件绘制：兼容性最好，不占显存，不和视频抢 GPU；部分阴影与模糊简化")
                                     : qsTr("重启后生效"))
                            VSeg {
                                objectName: "set-ui-renderer"
                                options: [{ id: "software", label: qsTr("软件") }, { id: "gpu", label: "GPU" }]
                                current: veyra.preferences.uiRenderer === "gpu" ? "gpu" : "software"
                                onPicked: id => {
                                    // A restart changes the renderer unless a compatibility rule
                                    // keeps the interface in software anyway.
                                    const changes = id === "gpu"
                                        ? veyra.softwareUiActive && !veyra.obsGameCaptureActive
                                          && !((veyra.preferences.overlayCompat || "auto") === "auto" && veyra.presentationOverlayRunning())
                                        : !veyra.softwareUiActive
                                    if (veyra.setPreference("uiRenderer", id) && changes)
                                        obsRestart.open()
                                }
                            }
                        }
                        VRow {
                            label: qsTr("HDR 补帧闪黑兼容")
                            hint: qsTr("默认关闭。仅 NVIDIA HDR10 补帧时生效；4K 额外约 32 MiB 显存，可能增加 GPU 开销。切换时画面可能短暂停顿。")
                            VSwitch {
                                objectName: "set-hdr-fg-compatibility"
                                checked: !!veyra.preferences.hdrFgCompatibility
                                onToggled: v => veyra.setPreference("hdrFgCompatibility", v)
                            }
                        }
                        VRow {
                            label: qsTr("OBS 游戏采集兼容")
                            hint: (!!veyra.preferences.obsGameCapture !== veyra.obsGameCaptureActive)
                                  ? qsTr("重启后生效")
                                  : qsTr("仅采集视频；界面软件绘制，部分阴影与模糊简化")
                            VSwitch {
                                objectName: "set-obs-game-capture"
                                checked: !!veyra.preferences.obsGameCapture
                                onToggled: v => {
                                    if (veyra.setPreference("obsGameCapture", v)
                                            && v !== veyra.obsGameCaptureActive)
                                        obsRestart.open()
                                }
                            }
                        }
                        DialogNote {
                            text: qsTr("直播建议开启 Veyra 虚拟摄像机，在 OBS 中添加「视频采集设备」，选择 Veyra Virtual Camera。")
                        }
                        VRow {
                            // RivaTuner (MSI Afterburner's OSD), NVIDIA's in-game overlay and GamePP: see
                            // main.cpp. Auto draws the interface in software when one runs at start, so
                            // they only hook the video. With 界面绘制 = 软件 (the default) the interface
                            // is drawn in software anyway, and this choice changes nothing.
                            id: overlayCompatRow
                            readonly property bool automatic: (veyra.preferences.overlayCompat || "auto") === "auto"
                            readonly property bool gpuChosen: veyra.preferences.uiRenderer === "gpu"
                            label: qsTr("监控软件兼容")
                            hint: veyra.obsGameCaptureActive
                                  ? qsTr("OBS 游戏采集兼容已让界面软件绘制，小飞机 OSD 只显示在视频上")
                                  : !gpuChosen
                                  ? qsTr("只在“界面绘制”选 GPU 时起作用；软件绘制时小飞机 OSD 只显示在视频上")
                                  : (automatic !== veyra.overlayCompatActive && (veyra.overlayCompatActive || veyra.presentationOverlayRunning()))
                                    ? qsTr("重启后生效")
                                    : veyra.overlayCompatActive
                                      ? qsTr("监控兼容绘制已启用：OSD 只显示在视频上；部分阴影与模糊简化")
                                      : automatic
                                        ? qsTr("启动时检测到小飞机（RTSS）、NVIDIA 信息浮窗或游戏加加就改用软件绘制界面，它们只显示在视频上")
                                        : qsTr("界面始终用显卡绘制；小飞机 OSD 不在 Veyra 里显示；开着 NVIDIA 信息浮窗或游戏加加时可能卡死")
                            VSeg {
                                objectName: "set-overlay-compat"
                                options: [{ id: "auto", label: qsTr("自动") }, { id: "off", label: qsTr("关闭") }]
                                current: veyra.preferences.overlayCompat || "auto"
                                onPicked: id => {
                                    if (veyra.setPreference("overlayCompat", id) && !veyra.obsGameCaptureActive
                                            && overlayCompatRow.gpuChosen
                                            && (id === "auto") !== veyra.overlayCompatActive
                                            && (veyra.overlayCompatActive || veyra.presentationOverlayRunning()))
                                        obsRestart.open()
                                }
                            }
                        }
                        VRow {
                            objectName: "set-vfg-ada-lock"
                            visible: !!veyra.vfgAdaMediumLocked || !!veyra.isAdaGpu
                            label: qsTr("NVIDIA VFG 中档故障锁（RTX 40）")
                            hint: !!veyra.vfgAdaMediumLocked
                                  ? qsTr("已生效：此前检测到 VFG 中档触发 CUDA 显存故障，当前已自动避开中档（保留高档或改用低档）。更新驱动或重启显卡后可清除记录重试。")
                                  : qsTr("当前未锁定。RTX 40 建议优先使用 VFG 高档、高+低或低档，以避开 NVIDIA SDK 中档已知显存故障。")
                            VButton {
                                objectName: "set-vfg-ada-clear-lock"
                                text: qsTr("清除记录")
                                ghost: true
                                enabled: !!veyra.vfgAdaMediumLocked
                                onClicked: if (veyra.clearVfgAdaMediumLock) veyra.clearVfgAdaMediumLock()
                            }
                        }
                        VRow {
                            id: fsr4Win10Row
                            objectName: "set-fsr4-win10-unlock"
                            readonly property var fsr4Cap: (veyra.effectCapabilities || {}).fsr4 || ({})
                            readonly property bool agilityPresent: fsr4Cap.agilityPresent === true
                            visible: fsr4Cap.win10Eligible === true
                            label: qsTr("Windows 10 FSR 4 ML 补帧解锁（实验）")
                            hint: agilityPresent
                                  ? qsTr("已检测到 agility\\D3D12Core.dll（Shader Model 6.6）。开启并重启 Veyra 后，可在 Windows 10 + RX 9000 上尝试启用 FSR 4 ML 补帧；默认关闭。")
                                  : qsTr("未检测到 agility\\D3D12Core.dll（DirectX 12 Agility SDK）。请先将微软签名的 D3D12Core.dll 放入程序目录的 agility 文件夹，再开启并重启 Veyra。")
                            VSwitch {
                                objectName: "set-fsr4-win10-unlock-switch"
                                checked: veyra.preferences.fsr4Win10Unlock === true
                                onToggled: v => {
                                    if (veyra.setPreference("fsr4Win10Unlock", v))
                                        obsRestart.open()
                                }
                            }
                        }
                    }
                }

                // --- 组件与许可 ------------------------------------------
                ColumnLayout {
                    id: secComp
                    Layout.fillWidth: true
                    spacing: 12
                    visible: root.section === "comp"
                    onVisibleChanged: if (visible) veyra.refreshComponentList()
                    VH1 { text: qsTr("组件与许可") }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("运行组件均为实验运行时，非 NVIDIA 官方合作或认证。详细哈希见 release-runtime-manifest.json。")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        wrapMode: Text.WordWrap
                    }
                    VGroup {
                        // Reported by the engine's component state rather than a
                        // hand-written list that could drift from the package.
                        Repeater {
                            model: veyra.componentList
                            delegate: VRow {
                                id: componentRow
                                required property var modelData
                                readonly property bool anr: modelData.id === "anr"
                                readonly property var download: veyra.anrDownload || ({})
                                readonly property bool downloading: anr && !!download.active
                                readonly property bool downloadable: anr
                                    && !!((veyra.effectCapabilities || {}).anr || {}).downloadable
                                label: modelData.name
                                hint: downloading ? download.status : modelData.detail
                                value: downloading ? download.percent + "%" : ""
                                VButton {
                                    visible: componentRow.downloading || componentRow.downloadable
                                    text: componentRow.downloading ? qsTr("取消") : qsTr("下载并启用")
                                    onClicked: {
                                        if (componentRow.downloading) veyra.cancelAnrDownload()
                                        else veyra.downloadAnr()
                                    }
                                }
                                VTag {
                                    visible: !componentRow.downloading && !componentRow.downloadable
                                    text: modelData.experimental ? qsTr("实验") : (modelData.loaded ? qsTr("已加载") : qsTr("未加载"))
                                    kind: modelData.experimental ? "exp" : (modelData.loaded ? "ok" : "")
                                }
                            }
                        }
                    }
                }

                // --- 关于 ------------------------------------------------

                    }
                }
                Item { Layout.preferredHeight: 12 }
            }
        }
    }

    VConfirm {
        id: obsRestart
        objectName: "obs-restart-confirm"
        title: qsTr("需要重启软件")
        text: qsTr("设置已保存，重启后生效。现在重启吗？当前播放或串流将停止。")
        acceptText: qsTr("是")
        rejectText: qsTr("否")
        onAccepted: veyra.restartApplication()
    }

    // [data-in] entrance order from pages-b.js PAGES.set.
    VRise { target: navCard; d: 0 }
    VRise { target: bodyCard; d: 1 }
}
