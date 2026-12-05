import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

VGroup {
    id: appearance
    property bool portable: false
    // 日落 (the default) or the original black-grey 经典 palette.
    VRow {
        label: qsTr("界面配色")
        hint: qsTr("日落：深靛紫底、日落渐变强调色；经典：原来的黑灰配色")
        VSeg {
            objectName: "set-palette"
            options: [{ id: "dusk", label: qsTr("日落") }, { id: "classic", label: qsTr("经典") }]
            current: veyra.preferences.palette === "classic" ? "classic" : "dusk"
            onPicked: id => veyra.setPreference("palette", id)
        }
    }
    // The dusk palette's intro (DuskIntro.qml); classic has none.
    VRow {
        visible: Theme.dusk
        label: qsTr("启动动画")
        hint: qsTr("日落配色下打开软件时播放，单击或按任意键可跳过")
        VSwitch {
            objectName: "set-intro"
            checked: veyra.preferences.introAnimation !== false
            onToggled: checked => veyra.setPreference("introAnimation", checked)
        }
    }
    // This saved switch controls future launches. The corner button
    // stops only the current launch and leaves this preference intact.
    VRow {
        visible: !appearance.portable
        label: qsTr("启动音乐")
        hint: typeof vyMusic !== "undefined" && vyMusic.available
              ? qsTr("每次启动播放一次，动画结束后继续；此开关会保存，角落按钮仅停止本次")
              : qsTr("未找到音乐文件：程序目录下的 media/startup-music.mp3")
        VSwitch {
            objectName: "set-intro-music"
            checked: veyra.preferences.introMusic !== false
            onToggled: checked => {
                veyra.setPreference("introMusic", checked)
                if (!checked && typeof vyMusic !== "undefined") vyMusic.pause()
            }
        }
    }
    VRow {
        label: qsTr("页面切换栏")
        hint: qsTr("平时隐藏；鼠标碰到窗口顶部时弹下来")
        VSeg {
            objectName: "set-dock"
            options: [{ id: "auto", label: qsTr("自动隐藏") }, { id: "always", label: qsTr("始终显示") }]
            current: veyra.preferences.dockPinned === true ? "always" : "auto"
            onPicked: id => veyra.setPreference("dockPinned", id === "always")
        }
    }
    VRow {
        label: qsTr("强调色")
        hint: qsTr("开关、进度、选中状态")
        // .swatch: two colour dots, the chosen one ringed and 1.12x.
        Row {
            objectName: "set-accent"
            spacing: 10
            Repeater {
                model: [{ id: "orange", c: "#FF8A3D", tip: qsTr("橙色"), duskTip: qsTr("日落渐变") },
                        { id: "white", c: "#F3F3F5", tip: qsTr("白色光晕"), duskTip: qsTr("白色光晕") }]
                delegate: Rectangle {
                    id: swatch
                    required property var modelData
                    readonly property bool on: (veyra.preferences.accent || "orange") === modelData.id
                    objectName: "set-accent-" + modelData.id
                    width: 24; height: 24; radius: 12
                    // The dusk palette shows what each choice paints: the sunset
                    // gradient, or the neon white (the ring stays on top).
                    color: Theme.dusk ? "#FFF6FB" : modelData.c
                    gradient: Theme.dusk && modelData.id === "orange" ? sunset : undefined
                    Gradient {
                        id: sunset
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.accentFrom }
                        GradientStop { position: 1.0; color: Theme.accentTo }
                    }
                    border.width: 2
                    border.color: on ? "#FFFFFF" : "transparent"
                    scale: on ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
                    HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: veyra.setPreference("accent", modelData.id) }
                    ToolTip.visible: swHover.hovered
                    ToolTip.text: Theme.dusk ? modelData.duskTip : modelData.tip
                }
            }
        }
    }
    VRow {
        label: qsTr("减少动画")
        hint: qsTr("关闭弹性与转场")
        VSwitch {
            checked: veyra.reducedMotion
            onToggled: checked => veyra.reducedMotion = checked
        }
    }
    VRow {
        visible: !appearance.portable
        label: qsTr("滑块键盘微调")
        hint: qsTr("点一下滑块后用 ← → 调整，每次的幅度；Esc 或单击画面交还方向键给快进快退")
        VSeg {
            objectName: "set-slider-step"
            options: [{ id: "1", label: "1" }, { id: "0.1", label: "0.1" }, { id: "0.01", label: "0.01" }]
            current: String(veyra.preferences.sliderKeyStep !== undefined ? veyra.preferences.sliderKeyStep : 0.1)
            onPicked: id => veyra.setPreference("sliderKeyStep", Number(id))
        }
    }
    VRow {
        label: qsTr("背景渐变强度")
        hint: Theme.dusk ? qsTr("日落天空的渐变强度，带抖动防色带") : qsTr("深黑底上的极轻渐变与抖动（防色带）")
        VSeg {
            objectName: "set-backdrop"
            options: [{ id: "0", label: qsTr("无") }, { id: "1", label: qsTr("轻") }, { id: "2", label: qsTr("中") }]
            current: String(veyra.preferences.backdrop !== undefined ? veyra.preferences.backdrop : 1)
            onPicked: id => veyra.setPreference("backdrop", Number(id))
        }
    }
    VRow {
        visible: !appearance.portable
        label: qsTr("界面缩放")
        hint: (veyra.preferences.uiScale || 0) !== veyra.uiScaleActive ? qsTr("重启后生效") : qsTr("自动 = 跟随 Windows 显示缩放")
        VSeg {
            objectName: "set-scale"
            options: [{ id: "0", label: qsTr("自动") }, { id: "100", label: "100%" }, { id: "125", label: "125%" }, { id: "150", label: "150%" }]
            current: String(veyra.preferences.uiScale || 0)
            onPicked: id => veyra.setPreference("uiScale", Number(id))
        }
    }
    VRow {
        label: qsTr("界面语言")
        hint: qsTr("立即生效；日志保持中文，方便反馈问题")
        VSelect {
            objectName: "set-language"
            implicitWidth: 170
            // Each language is named in itself, so it can be found from any of them.
            options: [
                { id: "auto", label: qsTr("跟随系统") },
                { id: "zh-CN", label: qsTr("简体中文") },
                { id: "zh-TW", label: qsTr("繁體中文") },
                { id: "en", label: "English" },
                { id: "ja", label: qsTr("日本語") },
                { id: "ko", label: "한국어" },
                { id: "es", label: "Español" },
                { id: "fr", label: "Français" },
                { id: "de", label: "Deutsch" },
                { id: "pt-BR", label: "Português (Brasil)" },
                { id: "ru", label: "Русский" },
                { id: "tr", label: "Türkçe" }
            ]
            value: (options.find(o => o.id === (veyra.preferences.language || "auto")) || options[0]).label
            onPicked: id => veyra.setPreference("language", id)
        }
    }
}
