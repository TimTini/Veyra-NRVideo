import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtMultimedia

// Adapts Qt Multimedia and FileJobs to the shared QML controls.
Item {
    id: backend
    objectName: "mac-media-backend"
    anchors.fill: parent
    readonly property string version: veyraVersion
    property string currentPage: "home"
    property string defaultPage: preferences.defaultPage || "home"
    onDefaultPageChanged: if (defaultPage !== (preferences.defaultPage || "home")) setPreference("defaultPage", defaultPage)
    readonly property string initialPage: defaultPage === "last" ? preferences.lastPage || "home" : defaultPage
    property bool initialized: false
    Component.onCompleted: initialized = true
    onCurrentPageChanged: if (initialized && ["home","min","pro","exp","set"].includes(currentPage)) setPreference("lastPage",currentPage)
    property var preferences: macPreferences.values()
    readonly property var shortcutDefaults: ({playPause: "Space", fullscreen: "F11",
        screenshot: "Ctrl+Shift+S", toggleMode: "Ctrl+M", lock: "Ctrl+L"})
    readonly property var shortcuts: Object.assign({}, shortcutDefaults, preferences.shortcuts || {})
    function resetShortcuts() { setPreference("shortcuts", {}) }
    function setShortcut(action, sequence) {
        if (shortcutDefaults[action] === undefined) return false
        if ((["Esc","Home","Left","Right","Up","Down","Ctrl+O","Ctrl+U","Ctrl+E","B","T","Y","Alt+Return","Alt+Enter","Ctrl+Alt+Shift+S"].includes(sequence))
            || (sequence === "F11" && action !== "fullscreen")
            || Object.keys(shortcuts).some(k => k !== action && shortcuts[k] === sequence)) {
            notice(qsTr("%1 已被固定功能占用").arg(sequence),true)
            return false
        }
        setPreference("shortcuts",Object.assign({},preferences.shortcuts,{[action]:sequence}))
        return true
    }
    property bool reducedMotion: preferences.reducedMotion === true
    onReducedMotionChanged: if (reducedMotion !== (preferences.reducedMotion === true)) setPreference("reducedMotion", reducedMotion)
    readonly property int nodeMode: 0
    property int aspectMode: [1, 2, 3, 4, 5, 6].includes(preferences.aspectMode) ? preferences.aspectMode : 0
    property bool antiAliasEnabled: preferences.antiAliasEnabled === true
    onAntiAliasEnabledChanged: if (initialized) setPreference("antiAliasEnabled", antiAliasEnabled)
    property int fxaaQuality: preferences.fxaaQuality ?? 1
    onFxaaQualityChanged: if (initialized) setPreference("fxaaQuality", fxaaQuality)
    property bool beautyEnabled: preferences.beautyEnabled === true
    onBeautyEnabledChanged: if (initialized) setPreference("beautyEnabled", beautyEnabled)
    readonly property var beautyParams: preferences.beautyParams || ({})
    function setBeautyParameter(key, value) {
        setPreference("beautyParams", Object.assign({}, beautyParams, {[key]: key === "showMask" ? value !== 0 : value}))
    }
    property bool videoDenoiseEnabled: preferences.videoDenoiseEnabled === true
    onVideoDenoiseEnabledChanged: if (initialized) setPreference("videoDenoiseEnabled", videoDenoiseEnabled)
    readonly property var videoDenoiseParams: preferences.videoDenoiseParams || ({})
    function setVideoDenoiseStrength(channel, value) {
        setPreference("videoDenoiseParams", Object.assign({}, videoDenoiseParams, {[channel]:value}))
    }
    property real viewZoom: 1
    property real viewPanX: 0.5
    property real viewPanY: 0.5
    function applyQuickCropPreset(id) {
        aspectMode = id === "fill21x9" ? 6 : id === "fill16x9" ? 2 : 0
        viewZoom = id === "overscan2" ? 1.04 : id === "overscan5" ? 1.10 : 1
        viewPanX = viewPanY = 0.5
    }
    onAspectModeChanged: if (aspectMode !== (preferences.aspectMode ?? 0)) setPreference("aspectMode", aspectMode)
    readonly property int ps5AspectMode: [2, 3].includes(preferences.ps5AspectMode) ? preferences.ps5AspectMode : 0
    readonly property int compareMode: 0
    readonly property bool fullscreenMemorySafe: true
    readonly property string protectionDrawShape: ""
    readonly property bool exclusionOverlayVisible: false
    readonly property string dataDirectory: macDataPath
    readonly property url licenseFolder: macLicensesUrl
    readonly property url shotFolder: preferences.screenshotFolder || macPicturesUrl
    readonly property string screenshotDirectory: fileJobs.localPath(shotFolder)
    function chooseScreenshotDirectory() { shotPicker.currentFolder = shotFolder; shotPicker.open() }
    function openScreenshotDirectory() { Qt.openUrlExternally(shotFolder) }
    function openDataFolder() { Qt.openUrlExternally(macDataUrl) }
    function diagnosticsReport() { return "Veyra " + version + "\n" + macRuntimeInfo }
    function copyDiagnostics() { fileJobs.copyText(diagnosticsReport()) }
    function openFeedbackPage() { copyDiagnostics(); Qt.openUrlExternally("https://github.com/Likely7/Veyra-NRVideo/issues") }
    function openProjectPage() { Qt.openUrlExternally("https://github.com/Likely7/Veyra-NRVideo") }
    function openSponsorLink(id) { fileJobs.openSponsorLink(id) }
    readonly property var moonlight: null
    readonly property bool moonlightCaptured: false
    readonly property var xbox: null
    readonly property QtObject ps5Input: null
    readonly property QtObject perfDiagnostics: null
    property int subtitleBottomInset: 0
    readonly property var playlist: playlistModel
    readonly property bool mediaPlaybackEnabled: typeof vyTestMediaPlayback !== "undefined" && vyTestMediaPlayback
    readonly property var recentFiles: mediaPlaybackEnabled ? (preferences.recentPaths || []).map(
        path => fileJobs.describe(fileJobs.localUrl(path))) : []
    readonly property var lastSource: (mediaPlaybackEnabled || preferences.lastSource?.kind !== "file"
        ? preferences.lastSource : null) || (savedCapture.profiles?.[savedCapture.lastDevice]
        ? { kind: "capture", summary: savedCapture.profiles[savedCapture.lastDevice].summary }
        : ({}))
    readonly property var ps5Profiles: remotePlay ? remotePlay.savedConsoles : []
    readonly property var ps5: ({profile: ps5ControlHost})
    readonly property string ps5ControlHost: preferences.ps5ControlProfile || (ps5Profiles.length === 1 ? ps5Profiles[0].id : "")
    readonly property bool ps5ControlEnabled: preferences.ps5CaptureControl === true
    readonly property bool ps5CaptureReady: isCapture && captureView.item?.profileSaved === true
    readonly property var ps5Control: ({
        available: remotePlay?.detailedControllerInput === true,
        enabled: ps5ControlEnabled, background: preferences.ps5ControlBackground === true,
        state: remotePlay?.hdmiControllerState || "off", message: remotePlay?.status || "",
        pad: remotePlay?.controllerConnected ? qsTr("已连接") : "", gyro: remotePlay?.gyroAvailable === true
    })
    onPs5ControlHostChanged: ps5ControlRestart()
    onPs5ControlEnabledChanged: ps5ControlRestart()
    onPs5CaptureReadyChanged: ps5ControlRestart()
    function ps5Load() { if (remotePlay) remotePlay.refreshSavedConsoles() }
    function ps5SelectProfile(id) { setPreference("ps5ControlProfile", id) }
    function ps5ControlSet(key, value) {
        if (key === "enabled") setPreference("ps5CaptureControl", value)
        else if (key === "background") setPreference("ps5ControlBackground", value)
    }
    function ps5SendLoginPin(pin) { if (remotePlay?.hdmiController) remotePlay.loginPin(pin) }
    function ps5ControlRestart() {
        if (!remotePlay) return
        if (ps5ControlEnabled && ps5CaptureReady) remotePlay.startHdmiController(ps5ControlHost)
        else remotePlay.stopHdmiController()
    }
    readonly property bool hasCaptureSession: isCapture
    readonly property string captureSessionSummary: isCapture ? qsTr("HDMI") : ""
    readonly property string remotePlayHost: ""
    property string activeDialog: ""
    onActiveDialogChanged: if (activeDialog !== "capture") pendingCapturePermission = 0
    readonly property string capturePreviewUrl: activeDialog === "capture" && isCapture && captureView.item?.profileSaved
        ? fileJobs.capturePoster(captureView.item.videoSink, activeCaptureProfile.flip === true) : ""
    property real proPreviewFps: -1
    readonly property real capturePreviewFps: activeDialog === "capture" && isCapture ? proPreviewFps : -1
    readonly property var previewOutput: !hasSource || still ? null
        : desktopLive ? desktopOutput : isCapture ? captureView.item : screen
    readonly property rect proPreviewRect: previewOutput?.sourceRect ?? Qt.rect(0, 0, 0, 0)
    readonly property size proCaptureInputSize: isCapture ? selectedCaptureMode.format.resolution : Qt.size(0, 0)
    readonly property bool appleUpscaleAvailable: isCapture && !capturePaused
        && captureView.item?.profileSaved === true && appleCaptureUpscale.supports(selectedCaptureMode.format)
    readonly property bool appleUpscaleEnabled: appleCaptureUpscale.enabled
    readonly property bool appleUpscaleActive: appleCaptureUpscale.active
    function setAppleUpscale(enabled) { appleCaptureUpscale.enabled = enabled && appleUpscaleAvailable }
    Connections {
        target: appleCaptureUpscale
        function onFailed(reason) { backend.notice(reason, true) }
    }
    readonly property var previewMeasurementSink: ((currentPage === "pro" && !activeDialog)
            || (activeDialog === "capture" && isCapture)) && !paused && !still
            && (!isCapture || captureView.item?.profileSaved === true)
        ? previewOutput?.videoSink ?? null : null
    onPreviewMeasurementSinkChanged: {
        proPreviewFps = -1
        captureAccess.measurePreview(previewMeasurementSink)
    }
    Timer {
        interval: 1000; repeat: true
        running: backend.previewMeasurementSink !== null
        onTriggered: backend.proPreviewFps = captureAccess.samplePreviewFps()
    }
    property int thumbnailGeneration: 0
    property url sourceUrl
    property bool isCapture: false
    readonly property bool still: /\.(png|jpe?g|bmp|gif|tiff?|webp|heic)$/i.test(sourceUrl.toString())
    readonly property var source: fileJobs.describe(sourceUrl)
    readonly property bool desktopLive: macDesktopCapture.active
    readonly property real sourceWidth: desktopLive ? desktopOutput.sourceRect.width : 0
    readonly property real sourceHeight: desktopLive ? desktopOutput.sourceRect.height : 0
    readonly property string sourceKind: desktopLive ? "screen" : isCapture ? "capture" : "file"
    property string desktopSourceLabel: ""
    readonly property string sourceName: desktopLive ? desktopSourceLabel : isCapture ? (selectedCamera?.description || captureSessionSummary) : source.label
    readonly property string sourceTitle: sourceName
    readonly property string sourceFormatText: isCapture ? sourceSummary : ""
    readonly property string sourceSummary: desktopLive ? desktopSourceLabel : isCapture && selectedCaptureMode ? selectedCaptureMode.resolution + " · " + qsTr("%1 FPS").arg(Number(selectedCaptureMode.rate).toFixed(2)) : durationText
    readonly property bool hasSource: desktopLive || isCapture || sourceUrl.toString().length > 0
    readonly property bool running: desktopLive || player.playing || isCapture
    property bool capturePaused: false
    readonly property bool paused: isCapture ? capturePaused : !running
    readonly property bool failed: networkFailed || player.error !== MediaPlayer.NoError
    readonly property bool openingSource: (isCapture && !captureView.item?.profileSaved)
        || player.mediaStatus === MediaPlayer.LoadingMedia
    readonly property bool networkHolding: !networkFailed && (networkRetry.running
        || (hasSource && player.mediaStatus === MediaPlayer.StalledMedia))
    readonly property string liveOpeningText: openingSource ? qsTr("Opening source…") : ""
    readonly property string statusText: liveOpeningText || networkNotice || (failed ? player.errorString : hasSource ? "" : qsTr("未打开"))
    readonly property string networkNotice: networkRetry.running ? qsTr("重连中") : networkHolding ? qsTr("Buffering…") : ""
    readonly property bool captureRecovering: false
    readonly property var liveTimeshift: ({available: false, enabled: false})
    readonly property real position: player.position / 1000
    readonly property real duration: player.duration / 1000
    readonly property real progress: duration ? position / duration : 0
    readonly property string durationText: formatTime(duration)
    readonly property string positionText: formatTime(position)
    readonly property bool timelineSeekable: player.seekable
    property int previewRotation: 0
    readonly property bool sideways: !desktopCropPreview && previewRotation % 180 !== 0
    readonly property real previewAspect: {
        const size = desktopLive ? desktopOutput.sourceRect : isCapture ? captureView.item?.sourceRect : still ? image.sourceSize : screen.sourceRect
        if (!size || !size.width || !size.height) return 0
        return sideways ? size.height / size.width : size.width / size.height
    }
    function rotatePictureClockwise() { if (hasSource) previewRotation = (previewRotation + 90) % 360 }
    property real volume: preferences.volume ?? 1
    property bool muted: false
    readonly property real effectiveVolume: muted ? 0 : volume
    onVolumeChanged: if (volume !== (preferences.volume ?? 1)) setPreference("volume",volume)
    Binding { target: remotePlay; property: "volume"; value: backend.effectiveVolume; when: !!remotePlay }
    Binding { target: remotePlay; property: "aspectMode"; value: backend.ps5AspectMode; when: !!remotePlay }
    Binding { target: remotePlay; property: "touchpadPressOnly"; value: backend.preferences.ps5TouchpadPressOnly === true; when: !!remotePlay }
    Binding { target: remotePlay; property: "hdmiControllerBackground"; value: backend.preferences.ps5ControlBackground === true; when: !!remotePlay }
    readonly property real maximumVolume: 1
    property alias playbackRate: player.playbackRate
    readonly property real minimumPlaybackRate: 0.25
    readonly property real maximumPlaybackRate: 3
    property alias selectedAudioTrack: player.activeAudioTrack
    property alias subtitlePrimary: player.activeSubtitleTrack
    property var playbackTrackInfo: ({})
    function trackInfo(track, index, fallback) {
        const title = track.stringValue(MediaMetaData.Title) || fallback?.title
        const language = track.stringValue(MediaMetaData.Language) || (fallback?.language === "und" ? "" : fallback?.language)
        return {index, label: title || language || qsTr("Track %1").arg(index + 1),
                note: title && title !== language ? language || "" : "", channels: fallback?.channels || 0, usable: true}
    }
    readonly property var audioTracks: player.audioTracks.map((t,i,a) => trackInfo(t,i,
        playbackTrackInfo.audio?.length === a.length ? playbackTrackInfo.audio[i] : null))
    readonly property var subtitleTracks: player.subtitleTracks.map((t,i,a) => trackInfo(t,i,
        playbackTrackInfo.subtitle?.length === a.length ? playbackTrackInfo.subtitle[i] : null))
    onSourceUrlChanged: {
        playbackTrackInfo = ({})
        fileJobs.inspectPlayback(still ? "" : sourceUrl)
        ++thumbnailGeneration
    }
    Connections {
        target: fileJobs
        function onPlaybackTracksReady(input, info) {
            if (input.toString() === backend.sourceUrl.toString()) backend.playbackTrackInfo = info
        }
    }
    readonly property string currentPresetName: ""
    readonly property var presets: []

    signal notice(string text, bool isError)
    signal navigate(string page)
    signal playlistRequested()
    signal snapshotChanged()
    onPreviewAspectChanged: snapshotChanged()

    function attachVideo(host, scene) {
        parent = scene
        picture.parent = host
    }
    function supportsSource(key) {
        return (mediaPlaybackEnabled && (key === "file" || key === "network")) || key === "capture"
            || (key === "ps5" && remotePlay !== null)
            || key==="screen"
    }
    function screenAvailableAt(x,y) { return fileJobs.availableScreen(x,y) }
    function launchScreenAvailable() { return fileJobs.availableScreen(-1,-1) }
    function setPreference(key, value) {
        preferences = Object.assign({}, preferences, {[key]: value})
        macPreferences.save(preferences)
        if (key === "language") Qt.uiLanguage = macPreferences.resolveLanguage(value)
    }
    function rememberWindowSize(w,h) { setPreference("lastWindow", w + "x" + h) }
    function logUi(tag,text) { console.info(tag, text) }
    function setWindowMask(window, rect) { fileJobs.setWindowMask(window,rect) }
    function formatTime(seconds) {
        const t = Math.max(0, Math.floor(seconds))
        return [Math.floor(t/3600), Math.floor(t/60)%60, t%60].map(n => String(n).padStart(2,"0")).join(":")
    }
    function timelineSeconds(fraction) { return fraction * duration }
    function seekTo(seconds) { if (timelineSeekable) player.position = Math.max(0, Math.min(duration, seconds)) * 1000 }
    function seekBy(seconds) { seekTo(position+seconds) }
    function togglePlayPause() {
        if (!hasSource || still || desktopLive) return
        if (isCapture) {
            if (captureView.item?.profileSaved) capturePaused = !capturePaused
            return
        }
        if ((failed || networkRetry.running) && networkSource) {
            networkRetryCount = 0
            networkPaused = false
            retryNetworkSource()
            return
        }
        if (networkSource) networkPaused = player.playing
        if (player.playing) player.pause()
        else player.play()
    }
    property real pendingPosition: 0
    readonly property bool networkSource: !!fileJobs.networkAddress(sourceUrl.toString())
    property bool networkAutoReconnect: true
    property bool networkPaused: false
    property bool networkFailed: false
    property real networkPosition: 0
    property int networkRetryCount: 0
    Timer {
        id: networkRetry
        interval: 1000 * Math.pow(2, backend.networkRetryCount)
        onTriggered: {
            ++backend.networkRetryCount
            backend.retryNetworkSource()
        }
    }
    Timer {
        id: networkStall
        interval: 5000
        running: backend.networkSource && backend.networkAutoReconnect && !backend.networkPaused
            && !backend.networkFailed && !networkRetry.running && player.playing
            && (player.position > 0 || backend.networkRetryCount > 0)
        onTriggered: {
            if (backend.networkRetryCount < 3) networkRetry.start()
            else backend.stopFailedNetworkSource(qsTr("The network source stopped responding."))
        }
    }
    function stopFailedNetworkSource(message) {
        networkFailed = true
        networkRetry.stop()
        player.stop()
        notice(message, true)
    }
    function retryNetworkSource() {
        networkRetry.stop()
        player.stop()
        player.source = ""
        networkFailed = false
        pendingPosition = networkPosition
        player.source = sourceUrl
        player.play()
    }
    function savePosition() {
        if (mediaPlaybackEnabled && !pendingPosition && source.exists && !still && !isCapture && duration > 0 && player.source.toString() === sourceUrl.toString())
            macPreferences.rememberPosition(source.path, position, duration)
    }
    function restorePosition() {
        if (pendingPosition > 0 && player.seekable && player.duration > 0 &&
            [MediaPlayer.LoadedMedia, MediaPlayer.BufferingMedia, MediaPlayer.BufferedMedia].includes(player.mediaStatus)) {
            const at = pendingPosition
            pendingPosition = 0
            if (at < duration - 0.5) seekTo(at)
        }
    }
    function stopMediaPlayback() {
        pendingCapturePermission = 0
        networkRetry.stop()
        networkRetryCount = 0
        networkPosition = 0
        networkPaused = false
        networkFailed = false
        savePosition()
        player.stop()
        player.source = ""
        pendingPosition = 0
        sourceUrl = ""
        playlist.setPlayback("", "")
        isCapture = false
        capturePaused = false
        previewRotation = 0
    }
    function stopPlayback() { macDesktopCapture.stop(); pendingScreen = null; desktopCropPreview = false; stopMediaPlayback() }
    readonly property var screenOptions: ({
        kind: preferences.screen?.kind === 0 ? 0 : 1,
        fill: preferences.screen?.fill === true,
        fps: [1, 2].includes(preferences.screen?.fps) ? preferences.screen.fps : 0,
        cursor: preferences.screen?.cursor !== false,
        left: preferences.screen?.left ?? 0, top: preferences.screen?.top ?? 0,
        right: preferences.screen?.right ?? 0, bottom: preferences.screen?.bottom ?? 0
    })
    property var screenTargets: []
    property string screenTargetId: ""
    readonly property var screenTarget: screenTargets.find(t=>t.id===screenTargetId)
    readonly property string screenTargetLabel: screenTarget?.label || ""
    property string screenRestoreLabel: ""
    property var pendingScreen: null
    property bool desktopCropPreview: false
    property bool editingLiveScreenCrop: false
    onDesktopCropPreviewChanged: if (!desktopCropPreview) editingLiveScreenCrop = false
    function openScreenCaptureDialog() {
        screenRestoreLabel = ""
        refreshCaptureTargets()
        activeDialog = "screen-viewing"
    }
    function refreshCaptureTargets() {
        updateScreenTargets()
        macDesktopCapture.refresh()
    }
    function updateScreenTargets() {
        const rows = macDesktopCapture.targets.filter(target => target.display === (screenOptions.kind === 1))
        if (!screenTargetId && screenRestoreLabel) {
            const matches = rows.filter(row => row.label === screenRestoreLabel)
            if (matches.length === 1) screenTargetId = matches[0].id
        } else if (!rows.some(row => row.id === screenTargetId)) {
            screenTargetId = screenTargetId ? "" : rows[0]?.id ?? ""
        }
        screenTargets = rows
    }
    function setScreenOption(key,value) {
        if (key === "kind") {
            if (value !== 0 && value !== 1) return false
        } else if (key === "fill" || key === "cursor") {
            if (typeof value !== "boolean") return false
        } else if (key === "fps") {
            if (![0, 1, 2].includes(value)) return false
        } else if (!["left", "top", "right", "bottom"].includes(key) || !Number.isInteger(value) || value < 0 || value > 16384) {
            return false
        }
        setPreference("screen", Object.assign({}, screenOptions, {[key]:value}))
        if (key === "kind") { screenRestoreLabel = ""; screenTargetId = ""; refreshCaptureTargets() }
        return true
    }
    function startScreenCapture(forCrop = false) {
        if (!captureAccess.allowScreenCapture()) {
            notice(qsTr("Allow Veyra in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen Veyra."),true)
            return false
        }
        if (!screenTarget) {
            refreshCaptureTargets()
            notice(qsTr("先选择一个捕获目标"),true)
            return false
        }
        return requestScreen(screenTarget, screenOptions, forCrop)
    }
    function requestScreen(target, options, forCrop) {
        const nativeOptions = Object.assign({}, options, {fps: [0, 30, 60][options.fps]})
        if (forCrop) Object.assign(nativeOptions, {left:0, top:0, right:0, bottom:0})
        if (!macDesktopCapture.start(target.id, desktopOutput.videoSink, nativeOptions)) return false
        editingLiveScreenCrop = false
        pendingScreen = {target, options, forCrop}
        desktopCropPreview = forCrop
        return true
    }
    property var activeScreenTarget: null
    property var activeScreenOptions: null
    function beginLiveScreenCrop() {
        if (!desktopLive || !activeScreenOptions || desktopCropPreview) return false
        if (!macDesktopCapture.applyCrop({left: 0, top: 0, right: 0, bottom: 0})) return false
        editingLiveScreenCrop = true
        desktopCropPreview = true
        return true
    }
    function cancelLiveScreenCrop() {
        if (!editingLiveScreenCrop) return false
        macDesktopCapture.applyCrop(activeScreenOptions)
        desktopCropPreview = false
        return true
    }
    function applyScreenCrop(left, top, right, bottom) {
        if (!desktopLive || !desktopCropPreview || !activeScreenTarget) return false
        const options = Object.assign({}, activeScreenOptions, {left, top, right, bottom})
        if (!macDesktopCapture.applyCrop(options)) return false
        activeScreenOptions = options
        desktopCropPreview = false
        saveScreenSource(activeScreenTarget, options)
        return true
    }
    function saveScreenSource(target, options) {
        setPreference("screen", options)
        setPreference("lastSource", {kind:"screen", screenKind:options.kind, label:target.label, summary:target.label})
    }
    Connections {
        target: macDesktopCapture
        function onTargetsChanged() { backend.updateScreenTargets() }
        function onStarted() {
            const pending = backend.pendingScreen
            if (!pending) return
            backend.pendingScreen = null
            backend.stopMediaPlayback()
            backend.activeScreenTarget = pending.target
            backend.activeScreenOptions = pending.options
            backend.desktopSourceLabel = pending.target.label
            if (pending.forCrop) return
            backend.saveScreenSource(pending.target, pending.options)
        }
        function onFailed(message) {
            backend.pendingScreen = null
            backend.desktopCropPreview = false
            backend.notice(message,true)
        }
    }
    property int previousSubtitleTrack: 0
    function toggleSubtitles() {
        if (!subtitleTracks.length) { notice(qsTr("当前片源没有字幕"), true); return }
        if (subtitlePrimary >= 0) {
            previousSubtitleTrack = subtitlePrimary
            subtitlePrimary = -1
        } else {
            subtitlePrimary = previousSubtitleTrack < subtitleTracks.length ? previousSubtitleTrack : 0
        }
    }
    function cycleSubtitle() {
        const count=subtitleTracks.length
        if (!count) { notice(qsTr("当前片源没有字幕"), true); return }
        subtitlePrimary=subtitlePrimary+1 >= count ? -1 : subtitlePrimary+1
    }
    function openSource(url) {
        stopPlayback()
        previousSubtitleTrack = 0
        sourceUrl = url
        networkAutoReconnect = preferences.networkAutoReconnect !== false
        if (source.exists && mediaPlaybackEnabled) {
            const paths = (preferences.recentPaths || []).filter(path => path !== source.path)
            setPreference("recentPaths", [source.path].concat(paths).slice(0, 8))
            setPreference("lastSource", {kind: "file", label: source.path, summary: source.label})
            playlist.setPlayback(source.path,"playing")
        }
        if (currentPage === "home") navigate("min")
        if (!still) {
            pendingPosition = mediaPlaybackEnabled && source.exists && (preferences.rememberPosition !== false || preferences.autoResume)
                ? macPreferences.playbackPosition(source.path) : 0
            player.source = url
            player.play()
        }
    }
    function openExternalMedia(url) { if (mediaPlaybackEnabled) openSource(url) }
    function openPath(path) { openExternalMedia(fileJobs.localUrl(path)) }
    function clearRecentFiles() { setPreference("recentPaths", []) }
    function openDroppedUrls(urls) {
        if (!urls.length) return
        if (currentPage === "exp") addExportFiles(urls)
        else if (mediaPlaybackEnabled) { playlist.addUrls(urls); openSource(urls[0]) }
    }
    function openFileDialog() { if (mediaPlaybackEnabled) { filesDialog.playFiles = true; filesDialog.open() } }
    function addPlaylistFilesDialog() { filesDialog.playFiles = false; filesDialog.open() }
    function addPlaylistFolderDialog() { playlistFolder.open() }
    function showPlaylist() { if (mediaPlaybackEnabled) playlistRequested() }
    function openNetworkAddress(address) {
        if (!mediaPlaybackEnabled) return false
        const url = fileJobs.networkAddress(address)
        if (!url) {
            notice(qsTr("Enter an HTTP, HTTPS, RTSP, RTP or UDP media address"), true)
            return false
        }
        openSource(url)
        return true
    }
    function openNetworkDialog() { if (mediaPlaybackEnabled) activeDialog = "network" }
    property string psHostDraft: ""
    property string psAccountDraft: ""
    function openPs5Dialog() { if (remotePlay) activeDialog = "ps5" }
    Connections {
        target: remotePlay
        function onFirstFrameReady() { backend.stopPlayback() }
    }
    MediaDevices { id: devices }
    readonly property var selectedOutput: devices.audioOutputs.find(d => String(d.id) === preferences.audioDevice)
    readonly property bool audioOutputFallback: !!preferences.audioDevice && !selectedOutput
    readonly property var audioDevices: [{id: "", label: qsTr("跟随系统默认")}].concat(
        devices.audioOutputs.map(d => ({id: String(d.id), label: d.description})),
        audioOutputFallback ? [{id: preferences.audioDevice, label: qsTr("已保存的设备（未连接）"), disabled: true}] : [])
    readonly property string monitorOutputId: selectedOutput ? String(selectedOutput.id) : ""
    readonly property string defaultAudioOutputId: String(devices.defaultAudioOutput.id)
    Binding {
        target: remotePlay
        property: "audioOutputId"
        value: backend.monitorOutputId || backend.defaultAudioOutputId
        when: !!remotePlay
    }
    readonly property string audioOutputStatus: (audioOutputFallback ? qsTr("所选设备不可用，已回落到系统默认：") : "")
        + (selectedOutput || devices.defaultAudioOutput).description
    readonly property var captureDevices: devices.videoInputs.map(d => ({id: String(d.id), label: d.description}))
    property var savedCapture: macPreferences.capture()
    property var captureDraft: ({})
    property string captureDeviceId: captureDevices.some(d => d.id === savedCapture.lastDevice)
        ? savedCapture.lastDevice : (captureDevices.length === 1 ? captureDevices[0].id : "")
    onCaptureDeviceIdChanged: captureDraft = ({})
    readonly property var captureDevice: devices.videoInputs.find(d => String(d.id) === captureDeviceId)
    readonly property string captureDeviceLabel: captureDevice ? captureDevice.description : qsTr("Select device")
    readonly property var captureProfile: savedCapture.profiles?.[captureDeviceId] || ({})
    readonly property var captureModes: {
        const modes = []
        if (captureDevice) {
            for (const format of captureDevice.videoFormats) {
                for (const rate of captureAccess.discreteRates(captureDevice.id, format)) {
                    modes.push({format, resolution: format.resolution.width + "x" + format.resolution.height,
                                rate: String(rate), pixel: String(format.pixelFormat)})
                }
            }
        }
        return modes
    }
    readonly property var defaultCaptureMode: {
        const preferred = captureModes.filter(m => Number(m.rate) >= 59.9 && m.format.resolution.width <= 1920)
        preferred.sort((a,b) => b.format.resolution.width - a.format.resolution.width
            || b.format.minFrameRate - a.format.minFrameRate)
        return preferred[0] || captureModes[0]
    }
    function captureOptions(modes, key, label) {
        const options = new Map()
        for (const mode of modes)
            if (!options.has(mode[key])) options.set(mode[key], {id: mode[key], label: label(mode)})
        return Array.from(options.values())
    }
    function availableCaptureChoice(options, preferred, fallback) {
        for (const candidate of [preferred, fallback])
            if (options.some(o => o.id === candidate)) return candidate
        return options.length ? options[0].id : ""
    }
    readonly property var captureResolutionOptions: captureOptions(captureModes, "resolution",
        m => m.format.resolution.width + " × " + m.format.resolution.height)
    readonly property string captureResolutionId: availableCaptureChoice(captureResolutionOptions,
        captureDraft.resolution ?? captureProfile.resolution, defaultCaptureMode?.resolution)
    readonly property var captureResolutionModes: captureModes.filter(m => m.resolution === captureResolutionId)
    readonly property var allCaptureRates: captureOptions(captureResolutionModes, "rate",
        m => qsTr("%1 FPS").arg(Number(m.rate).toFixed(2)))
    readonly property string captureFrameRateId: availableCaptureChoice(allCaptureRates,
        captureDraft.rate ?? captureProfile.rate, defaultCaptureMode?.rate)
    readonly property var captureRateMenu: captureAccess.rateMenu(allCaptureRates, captureFrameRateId, preferences.captureShowAllFrameRates === true)
    readonly property var captureFrameRateOptions: captureRateMenu.options
    readonly property int captureHiddenFrameRates: captureRateMenu.hidden
    readonly property var captureRateModes: captureResolutionModes.filter(m => m.rate === captureFrameRateId)
    readonly property var capturePixelOptions: captureOptions(captureRateModes, "pixel",
        m => captureAccess.pixelFormatName(Number(m.pixel)))
    readonly property string capturePixelId: availableCaptureChoice(capturePixelOptions,
        captureDraft.pixel ?? captureProfile.pixel, defaultCaptureMode?.pixel)
    readonly property var captureMode: captureRateModes.find(m => m.pixel === capturePixelId)
    readonly property real captureRequestedFps: captureDraft.requestedFps ?? captureProfile.requestedFps ?? 0
    function setRequestedFps(fps) {
        if (!captureAccess.validRequestedRate(fps)) {
            notice(qsTr("采集帧率请输入 1–1000 的数字（可带小数），或 0 沿用设备默认"),true)
            return
        }
        updateCaptureDraft({requestedFps: fps})
    }
    readonly property var requestedCaptureAudio: captureDraft.audio ?? captureProfile.audio
    readonly property bool captureAudioMissing: !!requestedCaptureAudio &&
        !devices.audioInputs.some(d => String(d.id) === requestedCaptureAudio)
    readonly property var captureAudioInputs: (captureAudioMissing ? [{id:-4,label:qsTr("上次的音频输入未连接"),disabled:true}] : [])
        .concat([{id:-1, label:qsTr("不采集音频")}], devices.audioInputs.map((d,i) => ({
        id:i, label:d.description, deviceId:String(d.id)
    })))
    readonly property int captureAudioChoice: {
        if (captureAudioMissing) return -4
        if (requestedCaptureAudio !== undefined)
            return captureAudioInputs.find(o => o.deviceId === requestedCaptureAudio)?.id ?? -1
        const matches = captureAudioInputs.filter(o => o.id >= 0 && o.label === captureDeviceLabel)
        return captureDevice && matches.length === 1 ? matches[0].id : -1
    }
    property bool captureQueryBusy: false
    property var selectedCamera
    property var selectedCaptureAudio
    property var selectedCaptureMode
    property var activeCaptureProfile: ({})
    property int capturePermissionSerial: 0
    property int pendingCapturePermission: 0
    readonly property bool captureMonitor: captureDraft.monitor ?? captureProfile.monitor ?? (preferences.captureAudioMonitor !== false)
    function updateCaptureDraft(values) { captureDraft = Object.assign({}, captureDraft, values) }
    function selectCaptureAudio(index) {
        updateCaptureDraft({audio: captureAudioInputs.find(o => o.id === index)?.deviceId || ""})
    }
    function saveCaptureProfile(id, profile) {
        savedCapture = {lastDevice: id, profiles: Object.assign({}, savedCapture.profiles, {[id]: profile})}
        macPreferences.saveCapture(savedCapture)
        setPreference("lastSource", {kind: "capture", summary: profile.summary})
    }
    readonly property bool captureFlipVertical: captureDraft.flip ?? captureProfile.flip ?? false
    function setCaptureMonitor(enabled) { updateLiveCapture({monitor: enabled}) }
    readonly property bool activeCaptureMonitor: activeCaptureProfile.monitor === true
    function setActiveCaptureMonitor(enabled) { updateActiveCapture({monitor: enabled}) }
    function updateActiveCapture(change) {
        if (!isCapture || !selectedCamera) return
        const activeId = String(selectedCamera.id)
        activeCaptureProfile = Object.assign({}, activeCaptureProfile, change)
        if (captureDeviceId === activeId) updateCaptureDraft(change)
        if (captureView.item?.profileSaved) saveCaptureProfile(activeId, activeCaptureProfile)
    }
    function setCaptureFlip(enabled) { updateLiveCapture({flip: enabled}) }
    function updateLiveCapture(change) {
        updateCaptureDraft(change)
        if (isCapture && selectedCamera && String(selectedCamera.id) === captureDeviceId) {
            activeCaptureProfile = Object.assign({}, activeCaptureProfile, change)
            if (captureView.item && captureView.item.profileSaved)
                saveCaptureProfile(captureDeviceId, activeCaptureProfile)
        }
    }
    function resumeLastSource() {
        if (lastSource.kind==="screen") {
            const last=lastSource
            setScreenOption("kind",last.screenKind)
            screenRestoreLabel = last.label
            screenTargetId = ""
            refreshCaptureTargets()
            activeDialog = "screen-viewing"
            return
        }
        if (lastSource.kind === "file") {
            const url = fileJobs.localUrl(lastSource.label)
            if (fileJobs.describe(url).exists) openSource(url)
            else notice(qsTr("上次的视频文件不存在：%1").arg(lastSource.label), true)
            return
        }
        if (lastSource.kind !== "capture") return
        if (!captureDevices.some(d => d.id === savedCapture.lastDevice)) {
            notice(qsTr("Select a video input"), true)
            openCaptureDialog()
            return
        }
        captureDeviceId = savedCapture.lastDevice
        captureDraft = ({})
        startCaptureSession()
    }
    function autoResumeLastSource(allowCapture) {
        if (lastSource.kind === "file" || (allowCapture && lastSource.kind === "capture"))
            resumeLastSource()
    }
    function openCaptureDialog() { activeDialog = "capture" }
    function refreshCaptureDevices() { captureAccess.request(false, 0) }
    function startCaptureSession() {
        if (!captureMode) { notice(qsTr("Select a video input"), true); return }
        pendingCapturePermission = ++capturePermissionSerial
        captureAccess.request(false, pendingCapturePermission)
    }
    Connections {
        target: captureAccess
        function onResult(isAudio, granted, requestId) {
            if (requestId !== 0 && requestId !== backend.pendingCapturePermission) return
            if (!granted) {
                if (requestId !== 0) backend.pendingCapturePermission = 0
                backend.notice(isAudio ? qsTr("Allow Veyra to use Microphone in macOS Privacy & Security.") :
                                         qsTr("Allow Veyra to use Camera in macOS Privacy & Security."), true)
                return
            }
            if (requestId === 0) return
            if (!isAudio && (backend.captureAudioChoice >= 0 || backend.captureAudioMissing)) {
                captureAccess.request(true, requestId)
                return
            }
            backend.pendingCapturePermission = 0
            if (backend.captureAudioMissing) {
                backend.notice(qsTr("上次的音频输入未连接，请插回设备或重新选择音频输入"),true)
                backend.openCaptureDialog()
                return
            }
            const device = backend.captureDevice
            const menuMode = backend.captureMode
            const requested = backend.captureRequestedFps
            const mode = requested ? (backend.captureResolutionModes.find(m => m.pixel === backend.capturePixelId && Math.abs(Number(m.rate)-requested)<0.001) || menuMode) : menuMode
            if (!device || !mode) { backend.notice(qsTr("Select a video input"), true); return }
            if (requested && !captureAccess.acceptsRate(device.id,mode.format,requested)) {
                backend.notice(qsTr("The capture device rejected the selected frame rate."), true)
                return
            }
            backend.stopPlayback()
            backend.selectedCamera = device
            backend.selectedCaptureAudio = devices.audioInputs[backend.captureAudioChoice] || null
            backend.selectedCaptureMode = Object.assign({},mode,{rate:requested || mode.rate})
            backend.activeCaptureProfile = {
                resolution: mode.resolution, rate: menuMode.rate, requestedFps: requested, pixel: mode.pixel,
                audio: backend.selectedCaptureAudio ? String(backend.selectedCaptureAudio.id) : "",
                monitor: backend.captureMonitor, flip: backend.captureFlipVertical,
                summary: device.description + " · " + mode.resolution + " · " + qsTr("%1 FPS").arg(Number(backend.selectedCaptureMode.rate).toFixed(2))
            }
            backend.isCapture = true
            backend.activeDialog = ""
            if (backend.currentPage !== "pro") backend.navigate("min")
        }
    }
    function openDialog(key) {
        if (key==="screen-viewing" || key==="screen") { openScreenCaptureDialog(); return }
        if (key === "network") openNetworkDialog()
        else if (key === "capture") openCaptureDialog()
        else if (key === "ps5") openPs5Dialog()
    }
    function takeScreenshot() {
        if (exportRunning) { notice(qsTr("请等待当前图片导出完成"), true); return }
        if (!(desktopLive || isCapture || still || player.hasVideo)) { notice(qsTr("No decoded frame available"), true); return }
        const target = fileJobs.screenshotUrl(shotFolder)
        if (!target.toString()) { notice(qsTr("截图目录不可用：%1").arg(screenshotDirectory), true); return }
        saveCurrentFrame(target)
    }
    function saveFrameDialog() {
        if (exportRunning) return
        if (desktopLive || isCapture || still || player.hasVideo) { frameDialog.currentFolder = shotFolder; frameDialog.open() }
        else notice(qsTr("No decoded frame available"), true)
    }
    function saveCurrentFrame(output, fromExportDialog = false) {
        function report(ok) {
            if (ok && fromExportDialog) notifyExportComplete()
            backend.notice(fileJobs.status, !ok)
        }
        if (!isCapture && still) {
            if (sourceUrl.toString().startsWith("file:")) report(fileJobs.saveStill(sourceUrl, output))
            else if (image.status !== Image.Ready || !image.grabToImage(
                    result => report(fileJobs.saveImage(result.image, output)), image.sourceSize))
                notice(qsTr("No decoded frame available"), true)
        } else {
            const view = desktopLive ? desktopOutput : isCapture ? captureView.item : screen
            report(fileJobs.saveFrame(view ? view.videoSink : null, output, isCapture && activeCaptureProfile.flip === true))
        }
    }

    property string exportKind: "video"
    readonly property var outputFormats: (exportKind === "video" ? ["mp4","mkv"]
        : exportKind === "image" ? ["png","jpg"] : ["wav","flac","m4a"]).map(id => ({id, label: id.toUpperCase()}))
    property string outputFormat: "mp4"
    onOutputFormatsChanged: outputFormat = outputFormats[0].id
    property url outputFolder
    readonly property string exportTarget: fileJobs.describe(outputFolder).path
    readonly property var exportQueueModel: queue
    readonly property bool exportRunning: batchSize > 0 || imageBatchActive
    readonly property bool exportPaused: fileJobs.paused
    function pauseExport(enabled) { return fileJobs.pause(enabled) }
    property int exportRateControl: preferences.exportRateControl ?? 2
    property int exportBitrateMbps: preferences.exportBitrateMbps ?? 8
    onExportRateControlChanged: if (exportRateControl !== (preferences.exportRateControl ?? 2)) setPreference("exportRateControl",exportRateControl)
    onExportBitrateMbpsChanged: if (exportBitrateMbps !== (preferences.exportBitrateMbps ?? 8)) setPreference("exportBitrateMbps",exportBitrateMbps)
    property int batchRateControl: 2
    property int batchBitrateMbps: 8
    property bool exportHevc: preferences.exportHevc === true
    onExportHevcChanged: if (exportHevc !== (preferences.exportHevc === true)) setPreference("exportHevc", exportHevc)
    property bool batchHevc: false
    property int exportSrTargetIndex: preferences.exportResolution ?? 0
    onExportSrTargetIndexChanged: if (exportSrTargetIndex !== (preferences.exportResolution ?? 0)) setPreference("exportResolution",exportSrTargetIndex)
    property int batchResolution: 0
    readonly property string exportPresetName: ""
    readonly property var presetChoices: []
    readonly property int exportContainer: outputFormat === "mkv" ? 1 : 0
    function trackSpec(audio) {
        queue.revision
        const i=queue.find(queue.selectedId)
        return i<0 ? "all" : queue.get(i)[audio ? "videoAudio" : "subtitles"]
    }
    function trackPolicy(spec) { return spec==="all" ? 1 : spec==="none" ? 3 : 2 }
    readonly property int exportAudioPolicy: trackPolicy(trackSpec(true))
    readonly property int exportSubtitlePolicy: trackPolicy(trackSpec(false))
    property bool exportCompletionSound: preferences.exportCompletionSound !== false
    onExportCompletionSoundChanged: if (exportCompletionSound !== (preferences.exportCompletionSound !== false))
        setPreference("exportCompletionSound", exportCompletionSound)
    signal completionSoundRequested()
    onCompletionSoundRequested: fileJobs.playCompletionSound()
    function notifyExportComplete() { if (exportCompletionSound) completionSoundRequested() }
    property bool imageBatchActive: false
    property string imageBatchStatus: ""
    function exportImagesDialog() { if (!exportRunning) batchImages.open() }
    function startImageBatch(files, folder) {
        if (exportRunning || !files.length) return false
        imageBatchActive = true
        if (fileJobs.start(files, folder, outputFormat === "jpg" ? "jpg" : "png", -1, 0, 0)) return true
        imageBatchActive = false
        notice(qsTr("请选择图片和已存在的输出目录"), true)
        return false
    }
    function cancelImageBatch() { if (imageBatchActive) fileJobs.cancel() }
    property string exportStatus: ""
    property real exportTrimStart: 0
    property real exportTrimEnd: 0
    onExportTrimStartChanged: { updateSelected("trimIn",exportTrimStart); Qt.callLater(inspectExportTracks) }
    onExportTrimEndChanged: { updateSelected("trimOut",exportTrimEnd); Qt.callLater(inspectExportTracks) }
    onOutputFormatChanged: Qt.callLater(inspectExportTracks)
    function inspectExportTracks() {
        const i=queue.find(queue.selectedId)
        fileJobs.inspect(i>=0 ? queue.get(i).urlString : "",outputFormat,exportTrimStart,exportTrimEnd)
    }
    readonly property int exportReadyCount: {
        queue.revision
        let total = 0
        for (let i=0; i<queue.count; ++i) if (queue.get(i).state === "ready" || queue.get(i).state === "cancelled") ++total
        return total
    }
    readonly property bool exportSelectionEditable: !exportRunning && queue.selectedId > 0
    readonly property var exportTracks: {
        queue.revision
        const index = queue.find(queue.selectedId)
        if (index < 0) return []
        const selected = queue.get(index).audioTrack
        return fileJobs.tracks.filter(row => exportKind==="video" || row.audio).map(row => {
            const spec=trackSpec(row.audio)
            const keep=spec==="all" ? row.compatible : spec.split(",").includes(String(row.index))
            const label=[String(row.index),row.codec,row.audio ? row.channels : "",row.language].filter(Boolean).join(" · ")
            return {index:row.index, audio:row.audio, label, compatible:row.compatible,
                    action:exportKind==="audio" ? "" : spec==="none" || (spec!=="all" && !keep) ? qsTr("不保留") : row.action,
                    selected:exportKind==="audio" ? row.index===selected : keep}
        })
    }
    readonly property real exportProgress: batchSize ? (completed + (activeId ? fileJobs.fraction : 0)) / batchSize : (completed ? 1 : 0)
    readonly property int exportEncoded: fileJobs.frames
    readonly property real exportEtaSeconds: fileJobs.etaSeconds
    readonly property int exportQueueCount: Math.max(0, batchSize - completed - (activeId ? 1 : 0))
    property int nextItemId: 1
    property var waiting: []
    property int activeId: 0
    property int batchSize: 0
    property int completed: 0
    property int batchFailed: 0
    property bool cancelled: false
    property string batchFormat: ""
    property url batchFolder
    ListModel {
        id: queue
        property int revision: 0
        property int selectedId: 0
        function find(id) {
            for (let i=0; i<count; ++i) if (get(i).itemId === id) return i
            return -1
        }
        function modify(i,key,value) { if (i>=0) { setProperty(i,key,value); ++revision } }
        function removeItem(id) {
            const i=find(id)
            if(i>=0 && !get(i).locked) {
                remove(i); ++revision
                if (selectedId===id) { selectedId=0; backend.inspectExportTracks() }
            }
        }
        function clearWaiting() {
            for(let i=count-1; i>=0; --i) removeItem(get(i).itemId)
        }
        function moveItem(id,target) {
            const i=find(id)
            if(i>=0 && target>=0 && target<count && i!==target && !get(i).locked && !get(target).locked) move(i,target,1)
        }
        function retryItem(id) {
            const i=find(id)
            if(i<0 || get(i).locked || get(i).state!=="failed") return false
            set(i,{state:"ready",note:"",progress:0})
            ++revision
            return true
        }
    }
    function updateSelected(key,value) { if (exportSelectionEditable) queue.modify(queue.find(queue.selectedId),key,value) }
    property bool inspectingDuration: false
    function inspectNextDuration() {
        if (inspectingDuration) return
        for (let i=0; i<queue.count; ++i) {
            const row=queue.get(i)
            if (!row.inspecting) continue
            inspectingDuration=true
            fileJobs.inspectDuration(row.itemId,row.urlString)
            return
        }
    }
    Connections {
        target: fileJobs
        function onDurationReady(itemId,seconds) {
            const i=queue.find(itemId)
            if (i>=0) {
                if (seconds>0) queue.modify(i,"duration",seconds)
                queue.modify(i,"inspecting",false)
            }
            backend.inspectingDuration=false
            Qt.callLater(backend.inspectNextDuration)
        }
    }
    function addExportFiles(urls) {
        for (const url of urls) {
            const entry=fileJobs.describe(url)
            if (!entry.exists) continue
            queue.append({itemId:nextItemId++, name:entry.label, input:entry.path, urlString:String(url), output:"",
                state:"ready", note:"", progress:0, duration:0, current:false, locked:false, inspecting:true,
                audioTrack:-1, videoAudio:"all", subtitles:"all", trimIn:0, trimOut:0})
            ++queue.revision
        }
        Qt.callLater(inspectNextDuration)
    }
    function addCurrentExportFile() { addExportFiles([sourceUrl]) }
    function addExportFilesDialog() { exportFiles.open() }
    function previewExportItem(id) {
        const index=queue.find(id)
        if (index<0) return
        const row=queue.get(index)
        queue.modify(queue.find(queue.selectedId),"current",false)
        queue.selectedId=id
        queue.modify(index,"current",true)
        // Read both values before their bindings write the selected row back.
        const start=row.trimIn, end=row.trimOut
        exportTrimStart=start; exportTrimEnd=end
        Qt.callLater(inspectExportTracks)
        openSource(row.urlString)
    }
    function fileThumbnailId(path,time) { return /\.(png|jpe?g|bmp|gif|tiff?|webp|heic)$/i.test(path) ? fileJobs.localUrl(path) : fileJobs.thumbnailId(path,thumbnailGeneration,time) }
    function setExportTrackPolicy(audio,policy) {
        const first=exportTracks.find(t=>t.audio===audio)
        if (policy===2 && !first) { notice(qsTr("该文件没有可选轨道"),true); return }
        updateSelected(audio ? "videoAudio" : "subtitles",policy===1 ? "all" : policy===3 ? "none" : String(first.index))
    }
    function toggleExportTrack(audio,index,checked) {
        if (exportKind==="audio") { updateSelected("audioTrack",checked ? index : -1); return }
        const kept=exportTracks.filter(t=>t.audio===audio && (t.index===index ? checked : t.selected)).map(t=>t.index)
        if (kept.length>64) { notice(qsTr("手动选择最多 64 条；保留全部不限制轨道数量"),true); return }
        updateSelected(audio ? "videoAudio" : "subtitles",kept.length ? kept.join(",") : "none")
    }
    function chooseExportPath() { exportFolder.startAfterPick=false; exportFolder.open() }
    function startExport() {
        if (exportRunning || !exportReadyCount) return
        if (!outputFolder.toString()) { exportFolder.startAfterPick=true; exportFolder.open(); return }
        const ids=[]
        for(let i=0; i<queue.count; ++i) {
            const row=queue.get(i)
            if(row.state!=="ready" && row.state!=="cancelled") continue
            ids.push(row.itemId)
            queue.modify(i,"state","queued"); queue.modify(i,"locked",true)
        }
        waiting=ids
        batchSize=ids.length; completed=0; batchFailed=0; cancelled=false
        batchFolder=outputFolder; batchFormat=outputFormat; batchHevc=exportHevc
        batchRateControl=exportRateControl; batchBitrateMbps=exportBitrateMbps
        batchResolution=exportSrTargetIndex
        runNextExport()
        if (fileJobs.busy && hasSource && preferences.exportStopsPlayback !== false) stopPlayback()
    }
    function runNextExport() {
        if (!waiting.length) {
            if (batchSize && completed && !cancelled && !batchFailed) notifyExportComplete()
            batchSize=0
            exportStatus=cancelled ? qsTr("Export cancelled") : qsTr("%1 exported, %2 failed").arg(completed-batchFailed).arg(batchFailed)
            return
        }
        activeId=waiting.shift()
        const index=queue.find(activeId), row=queue.get(index)
        queue.modify(index,"state","running")
        const imageFormat=batchFormat==="png" || batchFormat==="jpg"
        const video=batchFormat==="mp4" || batchFormat==="mkv"
        if(!fileJobs.start([row.urlString],batchFolder,batchFormat,imageFormat || video ? -1 : row.audioTrack,
                          imageFormat ? 0 : row.trimIn,imageFormat ? 0 : row.trimOut,batchHevc,batchRateControl,batchBitrateMbps,batchResolution,
                          video ? row.videoAudio : "",video ? row.subtitles : ""))
            finishExport(false)
    }
    function finishExport(success) {
        if (!activeId) return
        const index=queue.find(activeId)
        queue.modify(index,"state",cancelled ? "cancelled" : success ? "done" : "failed")
        queue.modify(index,"note",fileJobs.status)
        if (success) queue.modify(index,"output",fileJobs.publishedPath)
        queue.modify(index,"progress",success ? 1 : 0)
        queue.modify(index,"locked",false)
        if(!cancelled) { ++completed; if(!success) ++batchFailed }
        activeId=0
        Qt.callLater(runNextExport)
    }
    function cancelExport() {
        if (imageBatchActive) { cancelImageBatch(); return }
        cancelled=true
        for(const id of waiting) {
            const index=queue.find(id)
            queue.modify(index,"state","ready"); queue.modify(index,"locked",false)
        }
        waiting=[]
        fileJobs.cancel()
    }
    Connections {
        target: fileJobs
        function onChanged() {
            if (backend.imageBatchActive) backend.imageBatchStatus=fileJobs.status
            else if (backend.activeId) {
                backend.exportStatus=fileJobs.status
                queue.modify(queue.find(backend.activeId),"progress",fileJobs.fraction)
            }
        }
        function onComplete(success) {
            if (backend.imageBatchActive) {
                backend.imageBatchActive=false
                if (success) backend.notifyExportComplete()
            }
            else backend.finishExport(success)
        }
    }
    FileDialog { id: exportFiles; fileMode: FileDialog.OpenFiles; onAccepted: backend.addExportFiles(selectedFiles) }
    FileDialog {
        id: batchImages
        fileMode: FileDialog.OpenFiles
        nameFilters: [qsTr("图片 (*.png *.jpg *.jpeg)")]
        onAccepted: { batchDestination.currentFolder = currentFolder; batchDestination.open() }
    }
    FolderDialog {
        id: batchDestination
        onAccepted: backend.startImageBatch(batchImages.selectedFiles, selectedFolder)
    }
    FolderDialog {
        id: exportFolder
        property bool startAfterPick: false
        onAccepted: { backend.outputFolder=selectedFolder; if(startAfterPick) backend.startExport() }
    }

    Connections {
        target: playlistModel
        function onPlayRequested(path) { backend.openPath(path) }
        function onError(text) { backend.notice(text,true) }
    }
    Item {
        id: picture
        clip: backend.isCapture
        layer.enabled: backend.isCapture && backend.beautyEnabled
        layer.effect: ShaderEffect {
            readonly property var settings: backend.beautyParams
            property vector4d smoothing: Qt.vector4d(settings.strength ?? 1, settings.smoothAmount ?? 0.5,
                                                     settings.detail ?? 0.65, settings.texture ?? 0.30)
            property vector4d skinRange: Qt.vector4d(settings.satMin ?? 0.08, settings.satMax ?? 0.80,
                                                     settings.lumaMin ?? 0.04, settings.lumaMax ?? 0.95)
            property vector4d hueAndLight: Qt.vector4d(settings.hueCenter ?? 0.08, settings.hueRange ?? 0.10,
                                                       settings.softness ?? 0.35, settings.brighten ?? 0)
            property real radius: (settings.radius ?? 4) * captureView.height / Math.max(1, picture.height)
            property real showMask: settings.showMask ? 1 : 0
            fragmentShader: "qrc:/mac/hdmi_beauty.frag.qsb"
        }
        anchors.centerIn: parent
        width: parent ? (backend.sideways ? parent.height : parent.width) : 0
        height: parent ? (backend.sideways ? parent.width : parent.height) : 0
        rotation: backend.desktopCropPreview ? 0 : backend.previewRotation
        visible: backend.hasSource
        VideoOutput { id: screen; anchors.fill: parent; visible: !backend.isCapture && !backend.still }
        VideoOutput { id: desktopOutput; objectName: "screen-live-output"; anchors.fill: parent; visible: backend.desktopLive
            fillMode: backend.screenOptions.fill && !backend.desktopCropPreview ? VideoOutput.PreserveAspectCrop : VideoOutput.PreserveAspectFit }
        Image {
            id: image
            anchors.centerIn: parent; visible: !backend.isCapture && backend.still
            readonly property real scaleToFit: sourceSize.width > 0 && sourceSize.height > 0
                ? Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height) : 0
            width: sourceSize.width * scaleToFit; height: sourceSize.height * scaleToFit
            source: visible ? backend.sourceUrl : ""
            fillMode: Image.PreserveAspectFit; autoTransform: true; asynchronous: true
            onStatusChanged: if (status === Image.Error) backend.notice(qsTr("Could not read image"),true)
        }
        Loader {
            id: captureView
            layer.enabled: active && backend.antiAliasEnabled
            layer.textureSize: nativeSize
            layer.smooth: true
            layer.effect: ShaderEffect {
                property int quality: backend.fxaaQuality
                fragmentShader: "qrc:/mac/hdmi_fxaa.frag.qsb"
            }
            readonly property real ratio: backend.aspectMode === 4 ? 16/9 : backend.aspectMode === 5 ? 4/3 : backend.aspectMode === 6 ? 21/9 : 0
            readonly property size nativeSize: backend.selectedCaptureMode?.format.resolution ?? Qt.size(0, 0)
            width: backend.viewZoom * (backend.aspectMode === 1 ? nativeSize.width / Screen.devicePixelRatio : ratio ? Math.min(parent.width, parent.height * ratio) : parent.width)
            height: backend.viewZoom * (backend.aspectMode === 1 ? nativeSize.height / Screen.devicePixelRatio : ratio ? Math.min(parent.height, parent.width / ratio) : parent.height)
            x: (parent.width - width) * backend.viewPanX
            y: (parent.height - height) * backend.viewPanY
            active: backend.isCapture
            sourceComponent: VideoOutput {
                id: liveScreen
                layer.enabled: backend.videoDenoiseEnabled
                layer.textureSize: captureView.nativeSize
                layer.effect: ShaderEffect {
                    property real lumaStrength: backend.videoDenoiseParams.luma ?? 0.20
                    property real chromaStrength: backend.videoDenoiseParams.chroma ?? 0.60
                    fragmentShader: "qrc:/mac/hdmi_denoise.frag.qsb"
                }
                objectName: "capture-live-output"
                fillMode: (backend.aspectMode === 2 || captureView.ratio > 0) ? VideoOutput.PreserveAspectCrop
                    : backend.aspectMode === 3 ? VideoOutput.Stretch : VideoOutput.PreserveAspectFit
                transform: Scale { origin.y: liveScreen.height / 2; yScale: backend.activeCaptureProfile.flip ? -1 : 1 }
                Camera {
                    id: captureCamera
                    objectName: "capture-live-camera"
                    cameraDevice: backend.selectedCamera
                    onErrorOccurred: (error, message) => liveScreen.failCapture(message)
                }
                function failCapture(message) {
                    Qt.callLater(() => {
                        if (!backend.isCapture || captureView.item !== liveScreen) return
                        backend.stopPlayback()
                        backend.openCaptureDialog()
                        backend.notice(message, true)
                    })
                }
                CaptureSession { id: liveCameraSession; camera: captureCamera }
                readonly property bool monitorEnabled: captureCamera.active && !!backend.selectedCaptureAudio
                                                       && backend.activeCaptureProfile.monitor
                readonly property real monitorVolume: backend.capturePaused ? 0 : backend.effectiveVolume
                property bool monitorRunning: false
                function updateMonitor() {
                    if (!monitorEnabled) {
                        captureAccess.stopMonitor()
                        monitorRunning = false
                        return
                    }
                    monitorRunning = captureAccess.monitor(backend.selectedCaptureAudio, monitorVolume, backend.monitorOutputId)
                    if (!monitorRunning)
                        backend.notice(qsTr("Could not start capture audio monitoring."), true)
                }
                onMonitorEnabledChanged: updateMonitor()
                onMonitorVolumeChanged: if (monitorRunning) updateMonitor()
                Connections {
                    target: backend
                    function onMonitorOutputIdChanged() { if (liveScreen.monitorEnabled) liveScreen.updateMonitor() }
                    function onCapturePausedChanged() {
                        captureAccess.setCapturePreviewSink(liveCameraSession, liveScreen.videoSink,
                                                            appleCaptureUpscale.supports(backend.selectedCaptureMode.format), backend.capturePaused)
                    }
                }
                Component.onDestruction: {
                    backend.setAppleUpscale(false)
                    captureAccess.stopMonitor()
                }
                property bool profileSaved: false
                Connections {
                    target: captureAccess
                    function onCaptureFormatConfirmed() {
                        const mode = backend.selectedCaptureMode
                        if (!captureAccess.setCaptureRate(backend.selectedCamera.id, mode.format, Number(mode.rate))) {
                            liveScreen.failCapture(qsTr("The capture device rejected the selected frame rate."))
                            return
                        }
                        liveScreen.profileSaved = true
                        backend.saveCaptureProfile(String(backend.selectedCamera.id), backend.activeCaptureProfile)
                    }
                }
                Component.onCompleted: {
                    captureAccess.setCapturePreviewSink(liveCameraSession, liveScreen.videoSink,
                                                        appleCaptureUpscale.supports(backend.selectedCaptureMode.format), backend.capturePaused)
                    captureCamera.cameraFormat = backend.selectedCaptureMode.format
                    captureAccess.confirmCaptureFormat(liveScreen.videoSink, backend.selectedCaptureMode.format.resolution)
                    captureCamera.start()
                }
            }
        }
    }
    Loader {
        id: speaker
        active: player.source.toString().length > 0 && !(typeof vySilentFixture !== "undefined" && vySilentFixture)
        sourceComponent: Component { AudioOutput { volume: backend.effectiveVolume; device: backend.selectedOutput || devices.defaultAudioOutput } }
    }
    MediaPlayer {
        id: player
        audioOutput: speaker.item
        videoOutput: screen
        onErrorOccurred: (error, details) => {
            // The Darwin backend also reports HTTP 404 as a format error.
            if (backend.networkSource && backend.networkAutoReconnect && !backend.networkPaused
                && backend.networkRetryCount < 3 &&
                error !== MediaPlayer.AccessDeniedError) {
                networkRetry.start()
            } else if (backend.networkSource) backend.stopFailedNetworkSource(details)
            else backend.notice(details,true)
        }
        onPositionChanged: newPosition => {
            if (!backend.networkSource || !player.playing || backend.pendingPosition > 0 || newPosition <= 0) return
            // Restoring a seek point alone does not mean the stream is receiving data.
            if (!backend.timelineSeekable || backend.position > backend.networkPosition)
                backend.networkRetryCount = 0
            if (backend.timelineSeekable) backend.networkPosition = backend.position
            if (networkStall.running) networkStall.restart()
        }
        onSeekableChanged: backend.restorePosition()
        onMediaStatusChanged: {
            backend.restorePosition()
            if (mediaStatus === MediaPlayer.EndOfMedia && backend.source.exists) {
                backend.savePosition()
                backend.playlist.advanceAfterEnd()
            }
        }
        onPlayingChanged: if (backend.source.exists) backend.playlist.setPlayback(backend.source.path, player.playing ? "playing" : "paused")
        onDurationChanged: {
            backend.restorePosition()
            const index=queue.find(queue.selectedId)
            if (backend.duration>0 && index>=0 && queue.get(index).urlString===backend.sourceUrl.toString())
                queue.modify(index,"duration",backend.duration)
        }
    }
    FileDialog {
        id: filesDialog
        fileMode: FileDialog.OpenFiles
        nameFilters: [qsTr("Media files (*.mp4 *.mkv *.mov *.avi *.webm *.ts *.m2ts *.mts *.m4v *.wmv *.mpg *.mpeg *.vob *.flv *.ogv *.asf *.3gp *.jpg *.jpeg *.png *.bmp *.gif *.tif *.tiff *.webp *.heic *.wav *.flac *.m4a *.mp3 *.aac *.ogg)"), qsTr("All files (*)")]
        property bool playFiles: true
        onAccepted: {
            backend.playlist.addUrls(selectedFiles)
            if (playFiles && selectedFiles.length) backend.openSource(selectedFiles[0])
        }
    }
    FolderDialog { id: playlistFolder; onAccepted: backend.playlist.addUrls([selectedFolder]) }
    FolderDialog { id: shotPicker; onAccepted: backend.setPreference("screenshotFolder",selectedFolder.toString()) }
    FileDialog {
        id: frameDialog
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("PNG 图片 (*.png)"),qsTr("JPEG 图片 (*.jpg *.jpeg)")]
        defaultSuffix: selectedNameFilter.index===1 ? "jpg" : "png"
        onAccepted: backend.saveCurrentFrame(selectedFile, true)
    }
}
