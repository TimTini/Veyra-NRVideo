// capture dialog: source/settings logic is owned by this component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

DialogLayer {
    required property var legacyPicker
    signal guideRequested()
    id: captureDialog
    property bool onboardingActive: false
    instantTransition: onboardingActive
    objectName: "capture-dialog"
    key: "capture"
    glyph: "video"
    title: qsTr("采集卡")
    sub: qsTr("连接设备后，先关闭增强确认基础画面，再按需开启")
    dialogWidth: 660
    foot: qsTr("关闭其他占用同一采集卡的软件")
    actions: [
        { label: captureDialog.live ? qsTr("断开") : qsTr("取消") },
        { label: qsTr("连接并开始"), primary: true, icon: "play" }
    ]
    onActionTriggered: label => {
        if (onboardingActive) return
        if (label === qsTr("断开")) { veyra.stopPlayback(); return }
        if (label !== qsTr("连接并开始")) { dialogHost.close(); return }
        if (veyra.startCaptureSession()) dialogHost.close()
    }
    onOpened: {
        if (captureDialog.onboardingActive) return
        veyra.refreshCaptureDevices()
        // The PS5 手柄控制 host list is the PS5 dialog's saved pairings.
        if (veyra.ps5Control.available === true) veyra.ps5Load()
    }
    function onboardingTarget(key) {
        const rows = {
            "device": videoDeviceRow,
            "resolution": resolutionRow,
            "capture-rate": captureRateRow,
            "format": pixelFormatRow,
            "input-color": inputColorRow
        }
        return key === "connect" ? { item: primaryAction }
                                 : { item: rows[key], viewport: bodyViewport }
    }
    readonly property bool live: veyra.captureSignalLevel !== "idle"
    readonly property bool pcmOnlyInput: veyra.captureAudioInputs.some(input => String(input.id) === String(veyra.captureAudioChoice) && input.pcmOnly === true)
    component Ps5ControllerRows: ColumnLayout {
        id: controlRows
        required property Item controlDialogHost
        required property var controllerBackend
        Layout.fillWidth: true
        spacing: 0
        visible: pc.available === true
        readonly property var pc: controlRows.controllerBackend.ps5Control
        readonly property bool pcOn: pc.available === true && pc.enabled === true
        readonly property string pcTag: {
            switch (pc.state) {
            case "starting": return qsTr("连接中")
            case "connected": return qsTr("已连接")
            case "recovering": return qsTr("重连中")
            case "pin": return qsTr("需要 PIN")
            case "failed": return qsTr("已停止")
            case "nopair": return qsTr("未配对")
            default: return qsTr("未连接")
            }
        }
        readonly property string pcStatus: {
            switch (pc.state) {
            case "starting": return qsTr("正在连接 PS5…")
            case "connected": return pc.keepaliveFps >= 0 ? qsTr("PS5 手柄控制已连接 · 保活画面 %1 fps（收到即丢弃）").arg(pc.keepaliveFps) : qsTr("PS5 手柄控制已连接")
            case "pin": return qsTr("PS5 要求输入登录 PIN")
            case "recovering": case "failed": case "nopair": return pc.message || ""
            default: return qsTr("采集卡连上后自动连接 PS5")
            }
        }

        // PS5 手柄控制: the capture card stays the picture and the sound; PS5 Remote
        // Play only carries the pad (also from a handheld this picture is re-streamed to).
        DialogSection { visible: controlRows.pc.available === true; text: qsTr("PS5 手柄控制") }
        DialogGroup {
            visible: controlRows.pc.available === true
            VRow {
                label: qsTr("用远程游玩控制 PS5")
                hint: qsTr("画面和声音来自采集卡，手柄经 PS5 远程游玩发给主机。把处理后的画面再串流给掌机或别的电脑时，用那边的手柄玩 PS5")
                VSwitch {
                    objectName: "capture-ps5-control"
                    checked: controlRows.pcOn
                    onToggled: checked => controlRows.controllerBackend.ps5ControlSet("enabled", checked)
                }
            }
            VRow {
                visible: controlRows.pcOn
                label: qsTr("PS5 主机")
                hint: controlRows.controllerBackend.ps5Profiles.length === 0 ? qsTr("还没有配对的 PS5，先在「PS5 串流」里配对一次") : qsTr("和「PS5 串流」共用配对")
                RowLayout {
                    spacing: 6
                    VSelect {
                        objectName: "capture-ps5-host"
                        visible: controlRows.controllerBackend.ps5Profiles.length > 0
                        implicitWidth: 170
                        value: { const p = controlRows.controllerBackend.ps5Profiles.find(x => x.id === controlRows.controllerBackend.ps5.profile); return p ? p.label : qsTr("请选择") }
                        options: controlRows.controllerBackend.ps5Profiles
                        onPicked: id => controlRows.controllerBackend.ps5SelectProfile(id)
                    }
                    VTag {
                        objectName: "capture-ps5-state"
                        Layout.alignment: Qt.AlignVCenter
                        text: controlRows.pcTag
                        kind: controlRows.pc.state === "connected" ? "ok"
                            : controlRows.pc.state === "failed" || controlRows.pc.state === "nopair" || controlRows.pc.state === "pin" ? "warn" : ""
                    }
                    VButton {
                        objectName: "capture-ps5-restart"
                        visible: controlRows.pc.state === "failed"
                        text: qsTr("重连"); ghost: true
                        onClicked: controlRows.controllerBackend.ps5ControlRestart()
                    }
                    VButton {
                        objectName: "capture-ps5-pair"
                        text: controlRows.controllerBackend.ps5Profiles.length === 0 ? qsTr("去配对") : qsTr("配对…")
                        ghost: true
                        onClicked: controlRows.controlDialogHost.open("ps5")
                    }
                }
            }
            VRow {
                visible: controlRows.pcOn && controlRows.pc.state === "pin"
                label: qsTr("登录 PIN")
                hint: qsTr("PS5 提示时填写，不是 8 位配对码")
                RowLayout {
                    spacing: 6
                    DialogTextField { id: controlPin; objectName: "capture-ps5-pin"; implicitWidth: 120 }
                    VButton { text: qsTr("提交"); ghost: true; onClicked: { controlRows.controllerBackend.ps5SendLoginPin(controlPin.text); controlPin.text = "" } }
                }
            }
            VRow {
                visible: controlRows.pcOn
                label: qsTr("后台也转发手柄")
                hint: qsTr("再串流时建议打开：Veyra 不在前台也继续转发。打开后在这台电脑上用别的程序时，手柄也会操作 PS5")
                VSwitch {
                    objectName: "capture-ps5-background"
                    checked: controlRows.pc.background === true
                    onToggled: checked => controlRows.controllerBackend.ps5ControlSet("background", checked)
                }
            }
            VRow {
                visible: controlRows.pcOn
                label: qsTr("手柄")
                hint: qsTr("谁按键就用谁：本机手柄、串流软件建的虚拟手柄都可以")
                Text {
                    objectName: "capture-ps5-pad"
                    text: (controlRows.pc.pad || "").length > 0
                          ? controlRows.pc.pad + " · " + (controlRows.pc.gyro === true ? qsTr("有陀螺仪") : qsTr("无陀螺仪"))
                          : controlRows.pc.state === "off" || controlRows.pc.state === "nopair" ? "—" : qsTr("未检测到手柄")
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 260)
                }
            }
        }
        DialogNote {
            objectName: "capture-ps5-note"
            visible: controlRows.pcOn
            text: (controlRows.pcStatus.length > 0 ? controlRows.pcStatus + "\n" : "")
                  + qsTr("PS5 仍会发一路 720p 30fps、约 5 Mbps 的保活画面，本机收到即丢弃；PS5 同一时间只允许一个远程游玩连接。再串流时记得选择上面的「音频输入」。")
        }
    }
    readonly property var pc: veyra.ps5Control ?? ({})
    readonly property var xc: veyra.xboxControl ?? ({})
    readonly property bool xboxControllerSelected: xc.available === true && (
        xc.state === "connected" || pc.available !== true || (xc.enabled === true && pc.enabled !== true))
    readonly property var controller: xboxControllerSelected ? xc : pc
    readonly property string controllerStatus: {
        switch (controller.state) {
        case "connected": return qsTr("已连接")
        case "starting": return qsTr("连接中")
        case "recovering": case "retry": return qsTr("重连中")
        case "pin": return qsTr("需要 PIN")
        case "failed": return qsTr("连接失败")
        case "nopair": return qsTr("未配对")
        case "signin": return qsTr("请先登录 Xbox 账号。")
        case "host": return qsTr("请选择 Xbox 主机。")
        case "full": case "ps5": return qsTr("主机被占用")
        default: return controller.enabled ? qsTr("待连接") : qsTr("未开启")
        }
    }
    RowLayout {
        Layout.alignment: Qt.AlignLeft
        Layout.bottomMargin: 4
        spacing: 8
        VButton {
            objectName: "capture-auto-adapt-open"
            primary: !autoAdapt.open
            iconName: "sparkles"
            text: qsTr("一键适配")
            enabled: !captureDialog.onboardingActive
            onClicked: autoAdapt.open = !autoAdapt.open
        }
        VButton {
            objectName: "capture-guide-open"
            text: qsTr("如何选择采集格式？")
            onClicked: captureDialog.guideRequested()
        }
    }
    CaptureAutoAdaptPanel {
        id: autoAdapt
        Layout.bottomMargin: 4
    }
    Connections {
        target: dialogHost
        function onDialogChanged() { if (dialogHost.dialog !== "capture") autoAdapt.open = false }
    }

    CapturePreview {
        live: captureDialog.live
        imageUrl: live ? veyra.capturePreviewUrl : ""
        signalText: veyra.captureSignalText
        signalLevel: veyra.captureSignalLevel
        details: live
            ? veyra.sourceSummary.replace("x", "×") + " · " + veyra.captureFps.toFixed(2) + " fps"
                + (veyra.sourceFormatText.split(" · ").length > 2 ? " · " + veyra.sourceFormatText.split(" · ")[1] : "")
            : (veyra.captureFormatLabel.length ? veyra.captureFormatLabel : qsTr("选择设备和格式后连接"))
    }

    DialogGroup {
        objectName: "controller-panel-capture-summary"
        visible: !!veyra.ps5Input && (veyra.ps5Control?.available === true || veyra.xboxControl?.available === true)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            VIcon { name: "gamepad"; size: 18; color: Theme.accent }
            Text {
                text: qsTr("手柄控制")
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                font.weight: Font.DemiBold
                color: Theme.t1
            }
            VTag {
                objectName: "controller-panel-capture-status"
                Layout.fillWidth: true
                elideText: true
                text: qsTr("%1 · %2 · %3")
                    .arg(captureDialog.xboxControllerSelected ? "Xbox" : "PS5")
                    .arg((captureDialog.xboxControllerSelected ? veyra.ps5Input?.xboxKeyboardEnabled : veyra.ps5Input?.ps5KeyboardEnabled)
                        ? qsTr("键鼠映射") : qsTr("实体手柄"))
                    .arg(captureDialog.controllerStatus)
                kind: captureDialog.controller.state === "connected" ? "ok"
                    : ["pin", "failed", "nopair", "signin", "host", "full", "ps5"].indexOf(captureDialog.controller.state) >= 0 ? "warn" : ""
            }
            ControllerPanelButton {
                objectName: "controller-panel-capture-entry"
                text: qsTr("手柄映射")
                trailingIcon: "chevronRight"
                onClicked: dialogHost.openPs5Mapping(captureDialog.xboxControllerSelected)
            }
        }
        DialogNote { text: qsTr("用键盘鼠标或电脑手柄玩主机，画面仍来自采集卡。") }
    }

    DialogSection { text: qsTr("设备") }
    DialogGroup {
        CaptureVideoDeviceRow { id: videoDeviceRow }
        VRow {
            objectName: "capture-legacy-entry"
            label: qsTr("旧版格式选择")
            hint: qsTr("直接查看完整格式列表，包含被常用帧率筛选隐藏的模式")
            VButton {
                objectName: "capture-legacy-open"
                text: qsTr("打开旧版格式列表")
                enabled: !veyra.captureQueryBusy && veyra.captureDeviceId.length > 0
                onClicked: legacyPicker.open()
            }
        }
        CaptureFormatRow {
            id: resolutionRow
            label: qsTr("分辨率")
            hint: qsTr("先选择分辨率，再选择该分辨率支持的帧率和像素格式")
            controlName: "capture-resolution"
            controlWidth: 180
            selectable: !veyra.captureQueryBusy
            placeholder: options.length ? qsTr("请选择分辨率") : "—"
            options: veyra.captureResolutionOptions
            selection: veyra.captureResolutionId
            onPicked: id => veyra.captureResolutionId = id
        }
        CaptureResolutionEntry {
            hint: qsTr("仅接受驱动尺寸范围与步进支持的值；连接时核对实际格式")
            selectable: !veyra.captureQueryBusy && veyra.captureDeviceId.length > 0
            onSubmitted: resolution => veyra.captureResolutionId = resolution
        }
        CaptureFormatRow {
            id: captureRateRow
            label: qsTr("帧率")
            hint: qsTr("列出离散帧率及驱动范围内的候选；设备帧率填 0 时沿用此选择，连接时验证实际值")
            controlName: "capture-frame-rate"
            controlWidth: 280
            selectable: !veyra.captureQueryBusy && veyra.captureResolutionId.length > 0
            placeholder: options.length ? qsTr("请选择帧率") : "—"
            options: veyra.captureFrameRateOptions
            selection: veyra.captureFrameRateId
            onPicked: id => veyra.captureFrameRateId = id
        }
        CaptureAllRatesRow {}
        CaptureFormatRow {
            id: pixelFormatRow
            label: qsTr("像素格式")
            // Never search veyra.captureFormats here: a card can list 15000+ (logs(18)).
            hint: veyra.captureFormatCostHint
                ? qsTr("该格式需额外解码转换（延迟更高、更吃 CPU）；建议优先选 NV12（最省带宽）、YUY2（文字更锐利）或 P010（HDR 专用）")
                : qsTr("推荐 NV12（最省带宽 · 通用）或 YUY2（文字更锐利）；HDR 请选 P010")
            VSelect {
                objectName: "capture-format"
                enabled: !veyra.captureQueryBusy && veyra.captureResolutionId.length > 0 && veyra.captureFrameRateId.length > 0
                opacity: enabled ? 1 : 0.5
                implicitWidth: 220
                value: captureDialog.labelOf(veyra.capturePixelOptions, veyra.capturePixelId, veyra.captureResolutionId.length ? qsTr("请选择像素格式") : qsTr("请先选择分辨率"))
                options: veyra.capturePixelOptions
                onPicked: id => veyra.capturePixelId = id
            }
        }
        VRow {
            objectName: "capture-legacy-entry"
            label: qsTr("旧版格式选择")
            hint: qsTr("直接查看完整格式列表，包含被常用帧率筛选隐藏的模式")
            VButton {
                objectName: "capture-legacy-open"
                text: qsTr("打开旧版格式列表")
                enabled: !veyra.captureQueryBusy && veyra.captureDeviceId.length > 0
                onClicked: legacyPicker.open()
            }
        }
        VRow {
            objectName: "capture-driver-settings-row"
            visible: veyra.captureDeviceId.length > 0
            label: qsTr("驱动设置")
            hint: captureDialog.live ? qsTr("先断开采集，再配置驱动")
                  : veyra.captureBlackmagicDevice
                    ? (veyra.preferences.blackmagicNativeCapture === true
                       ? qsTr("请在设备列表选择对应的 HDMI/SDI 输入口；Driver 保留驱动当前输入。支持自动检测的卡建议选择自动，信号未锁定时会明确提示。")
                       : qsTr("Blackmagic 两个条目可能属于同一张卡。DirectShow 黑屏可尝试下方原生采集开关；手动格式须匹配实际信号。"))
                    : qsTr("配置驱动公开的输入与视频属性；其他采集应用占用设备时请先关闭")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-driver-properties"
                    text: qsTr("设备属性"); ghost: true
                    enabled: !veyra.captureQueryBusy && !captureDialog.live && !veyra.liveOpeningText.length
                    onClicked: veyra.openCaptureDriverSettings(false)
                }
                VButton {
                    objectName: "capture-driver-input"
                    visible: veyra.captureBlackmagicDevice
                    text: qsTr("输入选择"); ghost: true
                    enabled: !veyra.captureQueryBusy && !captureDialog.live && !veyra.liveOpeningText.length
                    onClicked: veyra.openCaptureDriverSettings(true)
                }
            }
        }
        VRow {
            objectName: "capture-blackmagic-native-row"
            label: qsTr("Blackmagic 原生采集")
            hint: qsTr("默认关闭。开启使用 DeckLink 原生接口，关闭使用 DirectShow。需安装 Desktop Video 驱动；切换后重新选择设备和格式并连接，不写入驱动永久配置。")
            VSwitch {
                objectName: "capture-blackmagic-native"
                enabled: !veyra.captureQueryBusy && (veyra.captureBlackmagicDevice || veyra.preferences.blackmagicNativeCapture === true)
                opacity: enabled ? 1 : 0.35
                checked: veyra.preferences.blackmagicNativeCapture === true
                onToggled: checked => veyra.setPreference("blackmagicNativeCapture", checked)
            }
        }
        VRow {
            objectName: "capture-magewell-row"
            label: qsTr("美乐威低延迟模式")
            hint: !veyra.captureMagewellDevice
                  ? qsTr("仅美乐威 Pro Capture（PCIe 内置卡）可用；USB Capture 系列不支持")
                  : (veyra.captureMagewellStatus.length > 0 ? veyra.captureMagewellStatus + " · " : "")
                    + qsTr("画面未收齐即可开始传输。持续丢帧时按原格式切回普通采集。重新连接后生效。")
            VSwitch {
                objectName: "capture-magewell"
                enabled: veyra.captureMagewellDevice
                opacity: enabled ? 1 : 0.35
                checked: veyra.captureMagewellDevice && veyra.preferences.magewellLowLatency === true
                onToggled: checked => veyra.setPreference("magewellLowLatency", checked)
            }
        }
        CaptureRequestedRateRow {
            requested: veyra.captureRequestedFps
            onSubmitted: fps => veyra.captureRequestedFps = fps
        }
    }
    DialogSection { text: qsTr("音频") }
    DialogGroup {
        CaptureAudioDeviceRow {
            hint: captureDialog.pcmOnlyInput ? qsTr("在主机上选择线性 PCM 7.1。重新连接采集后生效。")
                                            : qsTr("录制采集卡声音需选择输入；本机监听可独立关闭")
        }
        VRow {
            visible: (veyra.captureAudioLayouts?.length ?? 0) > 0
            label: qsTr("PCM 输入声道")
            hint: qsTr("选择与主机一致的声道布局。重新连接采集后生效。")
            VSeg {
                objectName: "capture-audio-pcm-layout"
                options: veyra.captureAudioLayouts || []
                current: String(veyra.captureAudioChannels ?? 0)
                onPicked: id => veyra.captureAudioChannels = Number(id)
            }
        }

        CaptureMonitorRow {
            hint: qsTr("关闭后仍可录制和保存回放；本机不播放采集声音")
            monitoring: veyra.preferences.captureAudioMonitor !== false
            onChanged: enabled => veyra.setPreference("captureAudioMonitor", enabled)
        }
        VRow {
            label: qsTr("Veyra 虚拟扬声器")
            hint: veyra.captureVirtualAudioBusy ? qsTr("正在处理 VB-CABLE 安装器…")
                : veyra.captureVirtualAudioInstalled ? qsTr("已检测到 VB-CABLE · 用于转接 Windows 侦听")
                : qsTr("可选 · 采集卡直采无声时使用")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-virtual-audio-setup"
                    text: veyra.captureVirtualAudioInstalled ? qsTr("已安装") : qsTr("安装…")
                    ghost: true
                    enabled: !veyra.captureVirtualAudioBusy && !veyra.captureVirtualAudioInstalled
                    onClicked: virtualAudioGuide.showFor(1)
                }
                VButton {
                    objectName: "capture-virtual-audio-instructions"
                    text: qsTr("使用说明")
                    ghost: true
                    enabled: !veyra.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(0)
                }
                VButton {
                    objectName: "capture-virtual-audio-remove"
                    visible: veyra.captureVirtualAudioInstalled
                    text: qsTr("卸载…")
                    ghost: true
                    enabled: !veyra.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(2)
                }
            }
        }
        VRow {
            visible: !captureDialog.pcmOnlyInput && (veyra.captureAudioChannels ?? 0) === 0
            label: qsTr("Dolby / DTS 位流")
            VSeg {
                objectName: "capture-audio-ingress"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("强制 PCM") }, { id: "2", label: qsTr("位流优先") }]
                current: String(veyra.captureAudioIngress)
                onPicked: id => veyra.captureAudioIngress = Number(id)
            }
        }
    }
    VConfirm {
        id: virtualAudioGuide
        parent: captureDialog.dialogHost
        objectName: "capture-virtual-audio-confirm"
        cardWidth: 510
        property int operation: 0
        property bool disconnectRequested: false
        readonly property bool removalBlocked: shown && operation === 2 && veyra.captureVirtualAudioRemovalBlocked
        function showFor(value) {
            operation = value
            disconnectRequested = false
            open()
        }
        title: operation === 2 ? qsTr("卸载 Veyra 虚拟扬声器")
            : operation === 1 ? qsTr("安装 Veyra 虚拟扬声器") : qsTr("Veyra 虚拟扬声器使用说明")
        text: operation === 2
            ? qsTr("先在 Windows 中关闭采集卡的“侦听此设备”，或把目标改回原设备。确认后打开 VB-Audio 安装器，选择 Remove Driver 并按提示重启。其他使用 VB-CABLE 的软件也会失去这条音频通路。")
            : qsTr("此功能使用 VB-Audio 的 VB-CABLE（捐赠软件），可从内置安装包离线安装。首次安装需管理员确认，完成后按提示重启。\n\n1. 在 Windows“录制”里打开采集卡音频的属性，勾选“侦听此设备”，播放目标选 CABLE Input。如果已改名，请选择改后的名称。")
        acceptText: operation === 2 ? qsTr("确认卸载") : operation === 1 ? qsTr("确认安装") : qsTr("完成")
        acceptEnabled: !veyra.captureVirtualAudioBusy && !removalBlocked
        onAccepted: { if (operation !== 0) veyra.setupCaptureVirtualAudio(operation === 2) }
        Connections {
            target: captureDialog.dialogHost
            function onDialogChanged() { if (!captureDialog.shown) virtualAudioGuide.close() }
        }
        RowLayout {
            Layout.fillWidth: true
            VButton {
                objectName: "capture-virtual-audio-windows-listen"
                text: qsTr("打开 Windows 录制设置")
                ghost: true
                onClicked: veyra.openCaptureWindowsListen()
            }
            VButton {
                text: qsTr("VB-Audio 官网")
                ghost: true
                onClicked: veyra.openCaptureVirtualAudioVendor()
            }
        }
        RowLayout {
            visible: virtualAudioGuide.removalBlocked
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: qsTr("请先断开采集并等待连接结束")
                color: Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                wrapMode: Text.WordWrap
            }
            VButton {
                objectName: "capture-virtual-audio-disconnect"
                visible: captureDialog.live
                text: qsTr("断开采集")
                ghost: true
                enabled: !virtualAudioGuide.disconnectRequested
                onClicked: {
                    virtualAudioGuide.disconnectRequested = true
                    veyra.stopPlayback()
                }
            }
        }
        Text {
            objectName: "capture-virtual-audio-follow-up"
            visible: virtualAudioGuide.operation !== 2
            Layout.fillWidth: true
            text: qsTr("2. 回到 Veyra，在“音频输入”选“Veyra 虚拟扬声器”，再连接采集。音频输出选真实耳机或音箱，即可使用音画同步。\n\n可选改名：在 Windows 声音的“播放”页打开 CABLE Input 的属性，在“常规”里改成“Veyra 采集音频”。")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.WordWrap
            lineHeight: 1.3
        }
    }
    Ps5ControllerRows { controlDialogHost: captureDialog.dialogHost; controllerBackend: veyra }
    DialogSection { text: qsTr("格式与画面") }
    DialogGroup {
        VRow {
            id: inputColorRow
            visible: veyra.captureMjpegSelected !== true
            label: qsTr("输入色彩（SDR / HDR）")
            hint: qsTr("不确定就选「自动」。HDR10 选「HDR · PQ」，可使用采集卡驱动提供的 P010、Y210 或 P210。「HDR · HLG」用于广播信号。「SDR · 709」用于普通画面。修改后需重新连接。")
            VSeg {
                objectName: "capture-color-space"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: "HDR · PQ" }, { id: "2", label: "HDR · HLG" }, { id: "3", label: "SDR · 709" }]
                current: String(veyra.captureColorSpace)
                onPicked: id => veyra.captureColorSpace = Number(id)
            }
        }
        DialogNote {
            visible: veyra.captureMjpegSelected === true
            text: qsTr("MJPEG 采集的输入色彩跟随码流，可在下方单独调整色彩范围。")
        }
        VRow {
            label: qsTr("输入范围")
            hint: qsTr("Limited = 16–235，Full = 0–255。画面发灰选「有限」，暗部全黑、亮部过曝选「完全」")
            VSeg {
                objectName: "capture-color-range"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("有限 · Limited") }, { id: "2", label: qsTr("完全 · Full") }]
                current: String(veyra.captureColorRange)
                onPicked: id => veyra.captureColorRange = Number(id)
            }
        }
        VRow {
            label: qsTr("设备缓冲")
            hint: qsTr("自动：1080p 及以下 2 帧，更高 3 帧；最小 1 帧延迟最低但可能丢帧")
            VSeg {
                objectName: "capture-buffer-mode"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("最小") }, { id: "2", label: qsTr("驱动默认") }]
                current: String(veyra.captureBufferMode)
                onPicked: id => veyra.captureBufferMode = Number(id)
            }
        }
        VRow {
            label: qsTr("转为 SDR 显示")
            hint: qsTr("收到 HDR 也按 SDR 预览，立即生效")
            VSwitch {
                objectName: "capture-force-sdr"
                checked: veyra.captureForceSdr
                onToggled: checked => veyra.captureForceSdr = checked
            }
        }
        VRow {
            label: qsTr("画面上下翻转")
            hint: qsTr("采集画面倒置时开启，立即生效")
            VSwitch {
                objectName: "capture-flip-vertical"
                checked: veyra.captureFlipVertical
                onToggled: checked => veyra.captureFlipVertical = checked
            }
        }
    }
    DialogNote { visible: veyra.captureStatus.length > 0 && !veyra.captureQueryTimedOut; text: veyra.captureStatus }
}
