import AppKit

// `watch [--auto-save]`: stays running. After the monitor set changes (cable in/out),
// waits for macOS to finish reshuffling Spaces, then restores the saved order for the new set.
// `--auto-save` also saves order changes by itself (docs/experiments.md P7), with guards so it
// never saves the mess macOS makes right after a monitor change or during our own restore.

/// Display sets where adding missing desktops failed this run (see `restoreNow`).
var desktopsAddFailed: Set<String> = []

func log(_ s: String) {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    print("[\(f.string(from: Date()))] \(s)")
    fflush(stdout)
}

/// Bar order per display (apps and desktops), straight from SkyLight (no AX; cheap enough to
/// poll every second). Same shape as a saved layout's `Entry.key`s.
func liveAppOrder() -> [String: [String]] {
    Dictionary(uniqueKeysWithValues: liveDisplays().map { d in
        (d.uuid, d.spaces.compactMap { s in
            s.isFullScreen ? bundleID(s.pid).map { b in s.windowID.map { "\(b)#\($0)" } ?? b } : s.isSplitView ? nil : desktopID
        })
    })
}

/// Auto-save guard: quiet for 10 s after a monitor change or a restore, order unchanged for
/// 5 s, and different from what is saved.
func autoSaveDue(now: Date, lastDisplayChange: Date, lastRestore: Date, stableSince: Date,
                 current: [String: [String]], saved: [String: [String]]) -> Bool {
    now.timeIntervalSince(lastDisplayChange) > 10
        && now.timeIntervalSince(lastRestore) > 10
        && now.timeIntervalSince(stableSince) >= 5
        && current != saved
}

/// Set by every restore (watcher or the app's button) so auto-save never saves its middle steps.
// ponytail: plain globals touched from the app's background restore; a lock if it ever misfires.
var restoring = false
var lastRestoreAt = Date.distantPast
/// Esc during a restore (`Hotkeys.escape`): the step under way ends, nothing after it starts, and
/// the screen and the frontmost app stay as they are. What is left waits for the next "Przywróć".
var stopRestore = false
/// Called (off the main thread) right before a method that moves the mouse or windows: the app
/// shows its "do not touch" overlay then. The direct method needs none (no mouse, ~0.3 s).
var slowRestoreStarts: () -> Void = {}

/// The drag method needs Karabiner's virtual HID driver and the root helper (docs/app.md).
var dragAvailable: Bool {
    FileManager.default.fileExists(atPath: "/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice")
        && FileManager.default.isExecutableFile(atPath: installedHelper)
}

/// restore-drag first (any number of monitors); the full-screen restore finishes the job when
/// the virtual mouse is unavailable or a drag did not take.
/// False: from macOS 27.3 the direct method (the one picked) could not move a Space. Then nothing
/// else is tried or touched: the mouse and the full-screen round trip only run when picked in
/// Settings (2026-12-29: every move was refused, and each restore ended in a wrong drag, a Split
/// View and windows shrinking while the user worked). Older macOS keeps falling back to them: on
/// macOS 15 the direct method does not exist at all.
@discardableResult
func runRestore(openApps: Bool = false, only: String? = nil) -> Bool {
    restoring = true
    var refused = false
    let key = profileKey()
    let shown = liveDisplays().map { d in (id: d.current, window: d.spaces.first { $0.id == d.current }?.windowID) }
    let front = NSWorkspace.shared.frontmostApplication
    var opened = false   // apps just opened: stay on them, the Space shown before was only the way in
    defer {
        if profileKey() == key, !refused, !stopRestore {
            // Ordinary windows on desktops (macOS 26+), once their Spaces stand in order.
            if UserDefaults.standard.object(forKey: "restoreWindows") as? Bool ?? true, let saved = loadAll()[key] { restoreDesktopWindows(saved, only: only) }
            if UserDefaults.standard.string(forKey: "outsideApps") == "hide", let saved = loadAll()[key] { hideOutside(saved) }
        }
        if profileKey() == key, !opened, !stopRestore { returnTo(shown, front) }
        restoring = false; lastRestoreAt = Date()
    }
    if openApps, let saved = loadAll()[key] { opened = launchMissingApps(saved, only: only) }
    if stopRestore { return true }
    // Desktops the save has and the bar lacks (macOS drops a display's first desktop when it
    // goes away): added first, so the Spaces and windows have their places (macOS 26+ setting).
    if desktopWindowsSupported, UserDefaults.standard.object(forKey: "restoreWindows") as? Bool ?? true,
       let saved = loadAll()[key], case let missing = missingDesktops(saved), !missing.isEmpty {
        // Once per set and run: a failed add is not tried at every restore (each try used to leave
        // a desktop on the wrong monitor, 2026-12-14).
        log("Brakuje biurek: \(missing.values.reduce(0, +))")
        let still = borrowDesktops(missing, saved: saved)
        if !still.isEmpty, desktopsAddFailed.contains(key) {
            log("Dodawanie biurek nie udało się wcześniej, pomijam (\(still.values.reduce(0, +)))")
        } else if !still.isEmpty {
            log("Dodaję biurka: \(still.values.reduce(0, +))")
            if !addDesktops(still) { desktopsAddFailed.insert(key) }
        }
    }
    if stopRestore { return true }
    // Method from the app's settings: "bridge" (default, P9: SkyLight WMBridge), "drag"
    // (Mission Control, Karabiner's virtual mouse) or "fullscreen" (P8, no Karabiner).
    switch UserDefaults.standard.string(forKey: "restoreMethod") ?? "bridge" {
    case "fullscreen": log("Metoda: pełny ekran"); slowRestoreStarts(); restore(fast: true); return true
    case "bridge":
        log("Metoda: bezpośrednio (SkyLight)")
        if restoreBridge(only: only) || stopRestore { return true }
        guard profileKey() == key else { log("Monitory zmieniły się w trakcie układania, przerywam; ułożę po tej zmianie"); return true }
        if #available(macOS 27.3, *) {
            log("Bezpośrednio nie dokończyło, zatrzymuję się")
            refused = true
            return false
        }
        log("Bezpośrednio nie dokończyło, próbuję przeciąganiem")
    default: break
    }
    slowRestoreStarts()
    switch restoreDrag() {
    case .done: return true
    case _ where stopRestore: return true
    // Monitors changed meanwhile (unplugged again, went to sleep): this layout no longer
    // applies, and the watcher sees the new set once `restoring` is off.
    case _ where profileKey() != key:
        log("Monitory zmieniły się w trakcie układania, przerywam; ułożę po tej zmianie"); return true
    case .noMouse: log("Wirtualna mysz niedostępna, używam restore (pełny ekran)")
    case .failed: log("Przeciąganie nie dokończyło, używam restore (pełny ekran)")
    }
    restore()
    return true
}

/// Setting "Apki spoza układu: Schowaj": every full-screen Space no place of the layout took
/// leaves full screen and its window is minimized, so the bar holds only the layout. Nothing is
/// closed (unsaved work stays), desktops stay; "restore with missing apps" brings such a window
/// back (`normalWindow` un-minimizes it).
func hideOutside(_ saved: Layout) {
    let titles = liveTitles()
    let live = Dictionary(uniqueKeysWithValues: liveDisplays().map { d in
        (d.uuid, d.spaces.compactMap { s in
            s.isFullScreen && !s.isSplitView ? bundleID(s.pid).map { LiveSpace(id: s.id, bundle: $0, window: s.windowID, title: s.windowID.flatMap { titles[$0] } ?? "") } : nil   // Split View: two windows, left alone
        })
    })
    let outside = matchSpaces(current: live, saved: saved).rest.map(\.space)
    guard !outside.isEmpty else { return }
    log("Apki spoza układu: chowam \(outside.count)")
    slowRestoreStarts()
    for s in outside {
        guard let id = s.window, let pid = liveDisplays().flatMap(\.spaces).first(where: { $0.id == s.id })?.pid,
              let w = axWindow(pid: pid, id: id), setFullScreen(w, false, timeout: 3) else {
            print("  ✗ \(s.bundle) \(windowLabel(s.window)): nie wyszło z pełnego ekranu"); continue
        }
        waitUntil(timeout: 2) { !liveDisplays().flatMap(\.spaces).contains { $0.id == s.id } }
        Thread.sleep(forTimeInterval: 0.3)   // the leave-full-screen animation ends after the Space is gone
        AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, true as CFBoolean)
        print("  ⤓ \(s.bundle) \(windowLabel(id))")
    }
}

/// Back to the Spaces that were shown before a restore (a re-entered full-screen window has a
/// new Space ID, so it is found by its window), the frontmost app's display last, then that app.
private func returnTo(_ shown: [(id: Int, window: CGWindowID?)], _ front: NSRunningApplication?) {
    let spaces = liveDisplays().flatMap(\.spaces)
    let back = shown.compactMap { s in spaces.first { $0.id == s.id } ?? spaces.first { s.window != nil && $0.windowID == s.window } }
    let frontPid = front?.processIdentifier
    for s in back.filter({ $0.pid != frontPid }) + back.filter({ $0.pid == frontPid }) { _ = goTo(s.id) }
    if let front, front.processIdentifier != getpid() { front.activate() }
}

/// Schedules the monitor watcher on the main run loop (CLI `watch` and the app). `autoSave` is
/// read on every tick, so the app's setting applies at once.
@discardableResult
func startWatch(autoSave: @escaping () -> Bool, autoRestore: @escaping () -> Bool = { true },
                restore: @escaping (_ switched: Bool) -> Void = { _ in runRestore() }) -> Timer {
    // Monitor changes are detected by polling the display set: CGDisplayRegisterReconfigurationCallback
    // never fired in this CLI (test 2026-11-16, docs/experiments.md T32), while the polled list updates.
    var key = profileKey(), lastChange = Date.distantPast, pending = false
    var spaceIDs = liveDisplays().map { $0.spaces.map(\.id) }, idsStableSince = Date()
    var seen = liveAppOrder(), seenSince = Date()
    log("Pilnuję zmian monitorów. Zestaw: \(key). Zapis: \(autoSave() ? "automatyczny" : "ręczny")")

    return Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
        guard !restoring else { return }
        let now = Date()
        let ids = liveDisplays().map { $0.spaces.map(\.id) }
        if ids != spaceIDs { spaceIDs = ids; idsStableSince = now }
        let k = profileKey()
        // No displays = asleep / screens off: not a monitor set, so nothing to restore; waking
        // up is then the change that counts.
        if k != key { key = k; lastChange = now; pending = !k.isEmpty }

        // Monitor change: wait 3 s after the last display change and 2 s of a still Spaces bar.
        if pending, now.timeIntervalSince(lastChange) > 3,
           now.timeIntervalSince(idsStableSince) > 2 {
            pending = false
            log("Zmiana monitorów → zestaw \(key), monitorów: \(activeMonitors().count)")
            if loadAll()[key] == nil { log("Brak zapisu dla tego zestawu, nic nie przestawiam") }
            else if autoRestore() { restore(selectDefault(key)) }   // always the set's default layout
            else { log("Przywracanie ręczne: kliknij Przywróć") }
            seen = liveAppOrder(); seenSince = Date()
        }

        guard autoSave(), !pending else { return }
        let current = liveAppOrder()
        if current != seen { seen = current; seenSince = now; return }
        // No selected layout: nothing to save into (a set's first layout gets its name by hand).
        guard let stored = loadAll()[key] else { return }
        let saved = stored.mapValues { $0.map(\.key) }
        if autoSaveDue(now: now, lastDisplayChange: lastChange, lastRestore: lastRestoreAt,
                       stableSince: seenSince, current: current, saved: saved) {
            do {
                try storeLayout(currentLayout())
                log("Zapisano automatycznie: " + current.values.map { $0.map { $0.split(separator: "#")[0].split(separator: ".").last.map(String.init) ?? $0 }.joined(separator: " → ") }.joined(separator: " | "))
            } catch { log("Zapis się nie udał: \(error)") }
        }
    }
}

func watch(autoSave: Bool) {
    guard AXIsProcessTrusted() else { print("Brak uprawnienia Dostępność."); exit(1) }
    startWatch { autoSave }
    RunLoop.main.run()
}
