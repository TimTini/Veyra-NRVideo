
    function captureCheckFind(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const child of (item.children || [])) {
            const hit = captureCheckFind(child, name)
            if (hit) return hit
        }
        return null
    }
    Timer {
        interval: 650
        running: true
        repeat: true
        property int step: 0
        function fail(reason) {
            veyra.logUi("capture-reopen-test", "UITEST_FAIL CAPTURE_REOPEN_FAIL step=" + step + " reason=" + reason)
            running = false
            root.close()
        }
        onTriggered: {
            ++step
            if (step === 1 || step === 4) {
                dialogs.open("capture")
            } else if (step === 2 || step === 5) {
                const dialog = dialogs.captureSettings
                if (!dialog || !dialog.visible) { fail("capture dialog failed to load"); return }
                const row = dialog.onboardingTarget("format").item
                const selector = captureCheckFind(row, "capture-format")
                if (!row || row.controlName !== "capture-format" || !row.options || typeof row.options.length !== "number"
                    || typeof row.selection !== "string" || !selector || !selector.visible
                    || !(String(selector.value).length > 0)) {
                    fail("pixel format selector state row=" + !!row + " name=" + (row && row.controlName) + " count=" + (row && row.options && row.options.length) + " selectionType=" + (row && typeof row.selection) + " selector=" + !!selector + " visible=" + (selector && selector.visible) + " value=" + (selector && selector.value)); return
                }
                veyra.logUi("capture-reopen-test", "UITEST_NOTE CAPTURE_REOPEN_OPEN pass=" + (step === 2 ? 1 : 2)
                    + " name=" + row.controlName + " options=" + row.options.length
                    + " selection=" + row.selection + " selectorEnabled=" + selector.enabled)
                dialogs.close()
            } else if (step === 3 || step === 6) {
                if (dialogs.dialog !== "" || dialogs.captureSettings !== null) {
                    fail("capture dialog did not unload"); return
                }
            } else if (step === 8) {
                veyra.logUi("capture-reopen-test", "UITEST_DONE CAPTURE_REOPEN_DONE")
                running = false
                root.close()
            }
        }
    }
