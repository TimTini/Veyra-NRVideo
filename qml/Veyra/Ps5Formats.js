.pragma library
function sessionActions(active) {
    return [{label: active ? qsTr("断开") : qsTr("取消")},
            {label: active ? qsTr("应用设置并重连") : qsTr("连接"), primary:true}]
}
var qualities = [{ id: "0", label: "720p · 30 fps" }, { id: "1", label: "720p · 60 fps" }, { id: "2", label: "1080p · 30 fps" }, { id: "3", label: "1080p · 60 fps" }]
var bitrates = [5, 10, 15, 20, 30, 50, 80, 100].map((m, i) => ({ id: String(i), mbps: m, label: m + " Mbps" }))
var codecs = [{ id: "0", label: "H.264" }, { id: "1", label: "H.265" }, { id: "2", label: "H.265 HDR" }]

function selectedOption(options, id, defaultIndex) {
    return options.find(option => option.id === String(id)) || options[defaultIndex]
}
