import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

// `spaces-layout app` (or the .app bundle): window with the saved Spaces per monitor set,
// plus a menu bar icon. Reading and saving need no Accessibility; restore and the watcher do.

let logFile = movedFromOldName("spaces-layout.log", "SpaceDock.log", in: "Library/Logs")
let supportURL = URL(string: "https://ko-fi.com/wiciow")!   // menu bar, Settings (both looks), support window, README
let repoURL = URL(string: "https://github.com/WicioW/SpaceDock")!   // support window

private let languages = ["pl", "en", "es", "zh-Hans"]

/// The app's own language, "" = the system's. Same per-app AppleLanguages override that macOS
/// writes from Language & Region → Applications, so both places stay in sync.
func appLanguage() -> String {
    guard let first = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first
    else { return "" }
    return languages.first { first.hasPrefix($0) } ?? ""
}

/// Language is read once at launch: the choice is stored, then the app asks to restart (a shell
/// waits for this process to exit, then opens the bundle again); "Later" keeps it for the next launch.
func setAppLanguage(_ lang: String) {
    guard lang != appLanguage() else { return }
    if lang.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") } else { UserDefaults.standard.set([lang], forKey: "AppleLanguages") }
    guard Bundle.main.bundlePath.hasSuffix(".app") else { return }
    let relaunch = {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 $1 2>/dev/null; do sleep 0.2; done; open \"$0\"", Bundle.main.bundlePath, "\(getpid())"]
        try? p.run()
        NSApp.terminate(nil)
    }
    DispatchQueue.main.async {   // not inside the picker's binding update
        let alert = NSAlert()
        alert.messageText = String(localized: "Uruchomić SpaceDock ponownie?")
        alert.informativeText = String(localized: "Nowy język działa po ponownym uruchomieniu SpaceDock.")
        alert.addButton(withTitle: String(localized: "Uruchom ponownie"))
        alert.addButton(withTitle: String(localized: "Później")).keyEquivalent = "\u{1b}"
        if let w = NSApp.keyWindow {
            alert.beginSheetModal(for: w) { if $0 == .alertFirstButtonReturn { relaunch() } }
        } else if alert.runModal() == .alertFirstButtonReturn { relaunch() }
    }
}

/// Bundle ID before the public release; its settings (method, modes, language) move over once.
private let oldBundleID = "local.spaces-layout"

func runApp() {
    if let id = Bundle.main.bundleIdentifier, id != oldBundleID,
       UserDefaults.standard.persistentDomain(forName: id)?.isEmpty ?? true,
       let old = UserDefaults.standard.persistentDomain(forName: oldBundleID), !old.isEmpty {
        UserDefaults.standard.setPersistentDomain(old, forName: id)
    }
    freopen(logFile.path, "a", stdout)   // every print (watcher, restore steps) goes to the log
    setvbuf(stdout, nil, _IOLBF, 0)      // line by line, not when the buffer fills
    SpacesApp.main()
}

struct ScreenInfo: Codable, Equatable {
    var name: String
    var x: Double
    var builtin: Bool
    var y: Double? = nil   // top edge, down from the main monitor's top (saved since 2026-12-17)
}

/// Names and positions of monitors seen so far, so a disconnected monitor still has a name.
private let screensFile = store.deletingLastPathComponent().appendingPathComponent("screens.json")

struct DeleteRequest: Identifiable {
    let id = UUID()
    let key: String
    let layout: String
}

struct Naming: Identifiable {
    let id = UUID()
    let first: Bool   // the set has no layout yet
}

/// The monitors changed from set `old`: a window that showed it goes to the new one (on the old
/// one, now only a preview, tiles can't be dragged). Another set picked by hand stays.
func follows(_ selection: String?, from old: String) -> Bool { selection == nil || selection == old }

final class Model: ObservableObject {
    @Published var saved: [String: Layout] = [:]   // selected layout of each set
    @Published var sets: [String: LayoutSet] = [:]
    @Published var viewedID: String? {   // layout clicked in the sidebar for `selection`; nil = its selected one
        didSet {
            if renaming != nil, renaming != viewedID { commitRenaming() }   // clicking elsewhere saves a rename
            if viewedID != oldValue { clearKeyboard() }   // another layout: the monitor frame belongs to the old one
        }
    }
    @Published var expanded: Set<String> = []   // sets opened in the sidebar tree
    @Published var naming: Naming?   // "save as new" / first save sheet
    @Published var newName = ""
    @Published var renaming: String?   // layout being renamed in its sidebar row
    @Published var rowMenu: String?    // layout whose ⋯ actions are open under its rail row (neon)
    @Published var openDesktops: Set<String> = []   // desktop tiles with their window list open ("display#tile")
    @Published var drafts: [String: String] = [:]   // text typed into a layout's name field
    @Published var deleting: DeleteRequest?   // the neon look's own "delete layout?" sheet
    @Published var panelSettingsOpen = UserDefaults.standard.bool(forKey: "shotSettings")   // the neon look's settings window (design RU); `-shotSettings YES` for panel-shot
    @Published var current = ""
    @Published var live: [String: [String]] = [:]
    @Published var liveSpaces: [String: [LiveSpace]] = [:]   // bars now, for the saved-vs-live tiles
    @Published var liveWindows: [LiveWindow] = []   // ordinary windows on desktops now (no titles: no AX in the 0.5 s poll)
    @Published var visible: [String: CGRect] = [:]  // each display's visible area, for window frames as shares
    private var pendingWindows: [LiveWindow] = []
    @Published var screens = (try? JSONDecoder().decode([String: ScreenInfo].self, from: Data(contentsOf: screensFile))) ?? [:]
    @Published var selection: String? { didSet { if selection != oldValue { clearKeyboard() } } }
    @Published var busy = false
    @Published var pickedSpace: Int?   // tile clicked once in the window (white ring); twice = go there
    @Published var columns = NavigationSplitViewVisibility.all   // sidebar shown or hidden (@State needs a macro plugin the CLI toolchain lacks)
    @Published var trusted = AXIsProcessTrusted()
    @Published var loginItem = SMAppService.mainApp.status == .enabled
    private var timer: Timer?
    private var windowTimer: Timer?
    private var watcher: Timer?
    private var arrows: Any?
    private var clicks: Any?

    init() {
        liveWindows = liveDesktopWindows(liveDisplays(), titles: false, minimized: .include)   // no "missing" flash at start
        pendingWindows = liveWindows
        refresh()
        selection = current
        expanded = [current]
        timer = .scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        // Windows alone, more often: a window moved, minimized or hidden shows in ~1 s, not 2–4 s.
        windowTimer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refreshWindows() }
        // Global shortcuts: save replaces the save as the button does (⌘Z in the window takes it
        // back); restore beeps when there is nothing to restore.
        let restore = { [weak self] (openApps: Bool) in
            guard let self, self.saved[self.current] != nil, self.trusted, !self.busy else { NSSound.beep(); return }
            self.restoreNow(openApps: openApps)
        }
        Hotkeys.shared.start([.save: { [weak self] in
                                  guard let self, self.saved[self.current] != nil else { NSSound.beep(); return }   // naming needs the window
                                  self.save() },
                              .restore: { restore(false) }, .restoreOpen: { restore(true) }],
                             layouts: { [weak self] in self?.restorePosition($0) })
        // Keys while the window is on top (both looks), two levels:
        // ↑ / ↓ the previous / next layout of any set (preview only), ← / → a monitor of it (framed);
        // Enter goes into the framed monitor's Spaces, ← / → walk them, Enter shows that Space
        // (layout on screen only), Esc goes back a level. Not while typing a name or with a sheet open.
        arrows = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.window?.identifier?.rawValue.contains("main") == true,
                  e.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
                  !(e.window?.firstResponder is NSText),
                  self.naming == nil, self.renaming == nil, self.deleting == nil, !self.panelSettingsOpen,
                  self.key(e.keyCode) else { return e }
            return nil   // handled: the sidebar list would otherwise also move its row or fold the set
        }
        clicks = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            self?.sidebarDoubleClick(e); return e
        }
    }

    /// Double click in the sidebar, once the list has handled the click: on a layout of the connected
    /// set it restores it. Only when the click selected the row it is on (not "Zapisz jako nowy…").
    /// A set's row folds or opens on one click (its button), so nothing here for it.
    private func sidebarDoubleClick(_ e: NSEvent) {
        guard e.clickCount == 2, let hit = e.window?.contentView?.hitTest(e.locationInWindow), !(hit is NSButton) else { return }
        var v: NSView? = hit
        while let x = v, !(x is NSTableView) { v = x.superview }
        guard let table = v as? NSTableView else { return }
        let row = table.row(at: table.convert(e.locationInWindow, from: nil))
        DispatchQueue.main.async { [self] in
            guard row >= 0, table.selectedRow == row, let key = selection else { return }
            if let id = viewedID, let l = layouts(key).first(where: { $0.id == id }),
               key == current, renaming != id, l.name != nil, trusted, !busy { restore(key, id) }
        }
    }

    // MARK: Keyboard in the window (docs/app.md, "Klawiatura w oknie")

    @Published var kbMonitor: String?   // monitor framed by ← / →
    @Published var kbTile: Int?         // its Space picked after Enter (index in the monitor's tiles)
    @Published var kbNote: String?      // why Enter did not go there: a red ring and this under the tile

    func clearKeyboard() { kbMonitor = nil; kbTile = nil; kbNote = nil }

    // MARK: Dragging tiles (docs/app.md, "Przeciąganie kafelków")

    /// A tile being dragged: its Space (nil: nothing on screen behind it, only in a preview) and
    /// where it came from. `DropTarget`: where it would land, its place among that display's tiles
    /// once it is there (the tiles make room for it, like in Mission Control).
    struct TileDrag: Equatable { let space: Int?; let display: String; let tile: Int }
    struct DropTarget: Equatable { let display: String; let place: Int }
    /// Apart from the model: the pointer moves it many times a second, and only the tiles need to
    /// redraw then, not the whole window (that made the drag stutter, 2026-12-14).
    let dragState = DragState()
    @Published var dropNote: String?   // why a drop moved nothing, a few seconds over the monitors
    private var dragWatch: Timer?
    private var noteGeneration = 0

    /// A drag ends without telling the tiles when it is dropped outside them: clear its marks
    /// once the mouse button is up.
    func startDrag(_ d: TileDrag) {
        dragState.drag = d
        dragWatch?.invalidate()
        dragWatch = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] t in
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
            t.invalidate(); self?.dragState.end()
        }
    }

    func flashDropNote(_ s: String.LocalizationValue) {
        dropNote = String(localized: s)
        speak(dropNote!)
        noteGeneration += 1
        let g = noteGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in if self?.noteGeneration == g { self?.dropNote = nil } }
    }

    /// The dragged tile let go between `left` and `right` on display `d`: its Space moves there at
    /// once, like in Mission Control; the save stays as it was (the tiles then show the difference,
    /// "Zapisz" keeps it). Only the layout on screen: in a preview nothing on screen is behind the tiles.
    func drop(on d: String, left: [Int?], right: [Int?]) {
        guard let drag = dragState.drag else { return }
        let back = { [dragState] in withAnimation(.easeOut(duration: 0.2)) { dragState.end() } }   // the tiles go back
        guard let id = drag.space, !isPreview(selection ?? current) else {
            back(); flashDropNote("Przesuwać można tylko układ, który jest na ekranie"); return
        }
        guard NSClassFromString("SLSBridgedMoveManagedSpaceToDisplayIndexOperation") != nil else {
            back(); flashDropNote("Przeciąganie przestrzeni wymaga macOS 26 lub nowszego"); return
        }
        guard trusted, !busy else { back(); NSSound.beep(); return }
        busy = true
        restoring = true   // the watcher sits it out
        // The tiles stay as dropped until the bar is read again: ending the drag now would put them
        // back for the ~0.1 s of the move and then jump them forward.
        dragWatch?.invalidate()
        DispatchQueue.global().async {
            let ok = dropSpace(id, on: d, left: left, right: right)
            DispatchQueue.main.async {
                restoring = false
                self.busy = false
                self.refresh()
                if ok { self.dragState.end() } else { back(); self.flashDropNote("Tej przestrzeni nie udało się tam przesunąć") }
            }
        }
    }

    /// The ✕ of an empty desktop's tile: closed in Mission Control (`removeDesktop`), which opens for a moment.
    /// The "+" after a monitor's tiles (as in Mission Control): a desktop at the end of its bar,
    /// straight through SkyLight (`addDesktops`, P14), Mission Control only as its fallback.
    func addDesktop(on display: String) {
        guard !busy else { NSSound.beep(); return }
        busy = true
        restoring = true   // the watcher sits it out
        DispatchQueue.global().async {
            log("Nowe biurko na monitorze \(display.prefix(4))")
            let ok = addDesktops([display: 1])
            DispatchQueue.main.async {
                restoring = false
                self.busy = false
                self.refresh()
                if !ok { self.flashDropNote("Biurka nie udało się dodać") }
            }
        }
    }

    /// The Space of an empty desktop tile that gets a ✕ (both looks): of the layout on screen, not
    /// its monitor's only desktop (macOS keeps one).
    func closable(_ tile: PanelTile, on display: String) -> Int? {
        guard tile.entry.isDesktop, let id = tile.space, !isPreview(selection ?? current),
              !liveWindows.contains(where: { $0.space == id }),
              (liveSpaces[display] ?? []).filter({ $0.bundle == desktopID }).count > 1 else { return nil }
        return id
    }

    func closeDesktop(_ id: Int) {
        guard trusted, !busy else { NSSound.beep(); return }
        busy = true
        restoring = true   // the watcher sits it out
        DispatchQueue.global().async {
            let why = desktopClosable(id)   // the ✕ can't see minimized windows (the 0.5 s poll skips them)
            let ok = why == nil && removeDesktop(id)
            DispatchQueue.main.async {
                restoring = false
                self.busy = false
                self.refresh()
                if why != nil { self.flashDropNote("Na tym biurku są okna, także zminimalizowane: nie zamykam go") }
                else if !ok { self.flashDropNote("Tego biurka nie udało się zamknąć") }
            }
        }
    }

    /// The minimize button of a full-screen app's tile: its window leaves full screen and is
    /// minimized (`minimizeWindow`); it then waits in the Dock, nothing is closed.
    func minimizeFullScreen(_ id: CGWindowID) {
        guard trusted else { NSSound.beep(); return }
        DispatchQueue.global().async {
            let pid = liveDisplays().flatMap(\.spaces).first { $0.windowID == id }?.pid
            let ok = pid.map { minimizeWindow(pid: $0, id: id) } ?? false
            log(ok ? "Minimalizuję okno \(id)" : "  ✗ okna \(id) nie udało się zminimalizować")
            DispatchQueue.main.async {
                self.refresh()
                if !ok { self.flashDropNote("Tego okna nie udało się zminimalizować") }
            }
        }
    }

    /// Where the window is, as numbers (1-based): set / layout / monitor from the left / Space on it.
    /// As deep as the selection goes: no monitor framed = set / layout.
    func pathNumbers() -> [Int] {
        let key = selection ?? current
        guard let s = profiles.firstIndex(of: key) else { return [] }
        var p = [s + 1]
        guard let id = viewed(key)?.id, let l = layouts(key).firstIndex(where: { $0.id == id }) else { return p }
        p.append(l + 1)
        guard let m = kbMonitor, let d = displays(key).firstIndex(of: m) else { return p }
        p.append(d + 1)
        if let t = kbTile { p.append(t + 1) }
        return p
    }

    /// The tiles of the framed monitor as the window shows them.
    private func kbTiles() -> [PanelTile] {
        let key = selection ?? current
        return PanelData(self, key: key, layout: viewed(key)?.layout).monitors.first { $0.uuid == kbMonitor }?.tiles ?? []
    }

    /// One key; false = not ours (the window gets it).
    private func key(_ code: UInt16) -> Bool {
        let key = selection ?? current
        switch code {
        case 126, 125:   // ↑ ↓
            if kbTile == nil { stepLayout(code == 125 ? 1 : -1) }
        case 123, 124:   // ← →
            let d = code == 124 ? 1 : -1
            if let t = kbTile {
                if kbTiles().indices.contains(t + d) { kbTile = t + d; kbNote = nil; sayTile() }
            } else {
                let ms = displays(key)
                guard !ms.isEmpty else { return true }
                if let m = kbMonitor, let i = ms.firstIndex(of: m) {
                    if ms.indices.contains(i + d) { kbMonitor = ms[i + d] }
                } else {
                    kbMonitor = d > 0 ? ms.first : ms.last
                }
                if let m = kbMonitor { speak(name(m)) }
            }
        case 36, 76:   // Return, Enter
            if let t = kbTile {
                let ts = kbTiles()
                guard ts.indices.contains(t) else { kbTile = nil; return true }
                if key != current { kbNote = "Ten zestaw monitorów nie jest podłączony" }
                else if isPreview(key) { kbNote = "Ten układ nie jest na ekranie" }
                else if let id = ts[t].space { kbNote = nil; pickedSpace = id; DispatchQueue.global().async { _ = goTo(id) } }
                else { kbNote = ts[t].entry.isDesktop ? "Brak biurka" : "Nie otwarte" }
                if let n = kbNote { speak(NSLocalizedString(n, comment: "")) }
            } else if kbMonitor != nil {
                if kbTiles().isEmpty { NSSound.beep() } else { kbTile = 0; sayTile() }
            } else { return false }
        case 53:   // Esc
            if kbTile != nil { kbTile = nil; kbNote = nil }
            else if kbMonitor != nil { kbMonitor = nil }
            else { return false }
        default: return false
        }
        return true
    }

    /// VoiceOver: the Space the keys picked, "3. Pages" (the tiles' own labels are not focused).
    private func sayTile() {
        guard let t = kbTile, case let ts = kbTiles(), ts.indices.contains(t) else { return }
        speak("\(t + 1). " + (ts[t].entry.isDesktop ? String(localized: "Biurko") : ts[t].entry.app))
    }

    /// ↑ / ↓: the previous / next layout in the sidebar, across sets (sets without one are skipped).
    /// Stops at the ends.
    func stepLayout(_ d: Int) {
        let ps = profiles
        let all = ps.flatMap { k in layouts(k).map { (k, $0.id) } }
        let key = selection ?? current, at = ps.firstIndex(of: key) ?? 0
        let next: (String, String)?
        if let id = viewed(key)?.id, let i = all.firstIndex(where: { $0 == (key, id) }) {
            next = all.indices.contains(i + d) ? all[i + d] : nil
        } else {   // a set with no layout: the nearest one after / before it
            next = d > 0 ? all.first { (ps.firstIndex(of: $0.0) ?? 0) > at } : all.last { (ps.firstIndex(of: $0.0) ?? 0) < at }
        }
        guard let (k, id) = next else { return }
        selection = k
        viewedID = id
        expanded.insert(k)
        clearKeyboard()
        if let l = layouts(k).first(where: { $0.id == id }) { speak(name(of: l)) }
    }

    /// The ordinary windows on desktops, every 0.5 s while a window of ours is shown (no AX:
    /// window list and SkyLight only; ~2% CPU), every 2 s otherwise (`refresh`).
    /// Taken only when two reads in a row agree: mid Space switch (or minimize) macOS reports
    /// windows slid aside, and those frames made tiles flash yellow (log 2026-11-30). After our
    /// window shows again the second read comes 0.15 s later, not with the 0.5 s poll.
    private var windowsShown = false
    func refreshWindows(always: Bool = false) {
        let shown = NSApp.windows.contains { $0.isVisible && $0.canBecomeMain && $0.occlusionState.contains(.visible) }
        defer { windowsShown = shown }
        guard shown || always else { return }
        // Minimized ones too, marked (`isOrderedIn` is read for every window anyway): a desktop with
        // only minimized windows is not empty (its tile showed none and offered ✕, 2026-12-14).
        // A swipe held halfway stands still, so two reads agree on windows slid aside
        // (SLSManagedDisplayIsAnimating stays false for a swipe, probe 2026-12-17).
        if DockSwipe.on {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.refreshWindows() }
            return
        }
        let windows = liveDesktopWindows(liveDisplays(), titles: false, minimized: .include)
        if windows == pendingWindows, windows != liveWindows { liveWindows = windows }
        pendingWindows = windows
        // Just shown: a three-finger swipe slides our window in mid-animation, other windows slid
        // aside too, and taking that read at once flashed "Okna nie na miejscu" (2026-12-17).
        // A second read soon instead: the last taken one may be minutes old.
        if shown && !windowsShown { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.refreshWindows() } }
    }

    func refresh() {
        let t = AXIsProcessTrusted()
        if t != trusted { trusted = t }
        if t { DockSwipe.listen() }
        if t, watcher == nil {
            watcher = startWatch(autoSave: { UserDefaults.standard.bool(forKey: "autoSave") },
                                 autoRestore: { UserDefaults.standard.object(forKey: "autoRestore") as? Bool ?? true },
                                 restore: { [weak self] switched in self?.refresh(); self?.restoreNow(openApps: false, switched: switched) })
        }
        let all = loadSets(), key = profileKey(), order = liveAppOrder()
        if all != sets { sets = all }
        let selected = all.compactMapValues { $0.current?.layout }
        if selected != saved { saved = selected }
        if key != current {
            if follows(selection, from: current), UserDefaults.standard.object(forKey: "followMonitors") as? Bool ?? true {
                selection = key; viewedID = nil
            }
            current = key; expanded.insert(key)
        }
        if order != live { live = order }
        // ponytail: no AX titles here (polled every 2 s), so the diff matches by window and app
        // only; a restore also uses titles, which matters only for two windows of one app after a restart.
        if !windowsShown { refreshWindows(always: true) }   // the 0.5 s poll rests while no window of ours is shown
        let displaysNow = liveDisplays(), windows = pendingWindows
        let byDesktop = windowsByDesktop(windows)
        let spaces = Dictionary(uniqueKeysWithValues: displaysNow.map { d in
            (d.uuid, d.spaces.compactMap { s -> LiveSpace? in
                s.isFullScreen ? bundleID(s.pid).map { LiveSpace(id: s.id, bundle: $0, window: s.windowID) }
                    : s.isSplitView ? nil : LiveSpace(id: s.id, bundle: desktopID, windows: byDesktop[s.id] ?? [:])
            })
        })
        if spaces != liveSpaces { liveSpaces = spaces }
        let areas = visibleFrames()
        if areas != visible { visible = areas }
        var s = screens
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { continue }
            s[CFUUIDCreateString(nil, u) as String] =
                ScreenInfo(name: screen.localizedName, x: screen.frame.minX, builtin: CGDisplayIsBuiltin(id) != 0,
                           y: (NSScreen.screens.first?.frame.maxY ?? 0) - screen.frame.maxY)
        }
        if s != screens { screens = s; try? JSONEncoder().encode(s).write(to: screensFile) }
    }

    /// panel-shot `-shotDemo <file>`: made-up monitors and the connected set instead of this Mac's
    /// (README pictures without real window titles). The bars are the set's selected layout, so
    /// the screen matches the save; saves come from `-setsFile`.
    func demo(_ file: String) {
        /// A window now unlike its save (design pictures of the window states): `gone` closed,
        /// `display` + `desk` (place on that display's bar) another desktop, `frame` another
        /// place, `minimized`; a window not in the save also needs `app` and `bundleID`.
        struct Change: Decodable {
            let window: CGWindowID
            var gone: Bool?, display: String?, desk: Int?, frame: CGRect?, app: String?, bundleID: String?, minimized: Bool?
        }
        /// `notFullScreen`: bundle IDs of saved full-screen apps out of full screen (minimized, red tiles).
        struct Demo: Decodable { let current: String; let screens: [String: ScreenInfo]; var windows: [Change]?; var notFullScreen: [String]? }
        guard let d = try? JSONDecoder().decode(Demo.self, from: Data(contentsOf: URL(fileURLWithPath: file))) else { return }
        timer?.invalidate(); windowTimer?.invalidate(); watcher?.invalidate()
        trusted = true; current = d.current; screens = d.screens; selection = d.current; expanded = [d.current]
        let layout = saved[d.current] ?? [:]
        live = layout.mapValues { $0.map(\.key) }
        // Space IDs are unique over all displays, as on a Mac: 101… on the first display, 201… on the next.
        let base = Dictionary(uniqueKeysWithValues: layout.keys.sorted().enumerated().map { ($0.element, ($0.offset + 1) * 100) })
        liveSpaces = Dictionary(uniqueKeysWithValues: layout.map { disp, es in
            (disp, es.enumerated().map { LiveSpace(id: base[disp]! + $0.offset + 1, bundle: $0.element.bundleID, window: $0.element.window) })
        })
        if let out = d.notFullScreen.map(Set.init) {
            liveSpaces = liveSpaces.mapValues { $0.filter { !out.contains($0.bundle) } }
            live = layout.mapValues { $0.filter { !out.contains($0.bundleID) }.map(\.key) }
        }
        // Windows as saved, on made-up 1000 × 625 screens: never the real ones read at launch.
        visible = Dictionary(uniqueKeysWithValues: d.screens.keys.map { ($0, CGRect(x: 0, y: 0, width: 1000, height: 625)) })
        let bounds = { (f: CGRect) in CGRect(x: f.minX * 1000, y: f.minY * 625, width: f.width * 1000, height: f.height * 625) }
        var windows: [LiveWindow] = []
        for (disp, entries) in layout {
            for (i, e) in entries.enumerated() {
                for w in e.windows ?? [] {
                    windows.append(LiveWindow(id: w.window ?? 0, pid: 0, bundleID: w.bundleID, app: w.app, title: w.title,
                                              space: base[disp]! + i + 1, display: disp, bounds: bounds(w.frame)))
                }
            }
        }
        for c in d.windows ?? [] {
            let old = windows.firstIndex { $0.id == c.window }
            let w = old.map { windows.remove(at: $0) }
            if c.gone == true { continue }
            guard let disp = c.display ?? w?.display, let b = base[disp] else { continue }
            windows.insert(LiveWindow(id: c.window, pid: 0, bundleID: c.bundleID ?? w?.bundleID ?? "", app: c.app ?? w?.app ?? "", title: w?.title ?? "",
                                      space: c.desk.map { b + $0 } ?? w?.space ?? b + 1, display: disp,
                                      bounds: c.frame.map(bounds) ?? w?.bounds ?? .zero, minimized: c.minimized ?? false), at: 0)
        }
        liveWindows = windows
    }

    var profiles: [String] {
        Set(sets.keys).union([current]).sorted { ($0.split(separator: "+").count, $0) < ($1.split(separator: "+").count, $1) }
    }

    /// Monitors left to right as in macOS; one above another (same x) top first.
    /// `stacked`: top to bottom, for "Monitory: jeden pod drugim".
    func displays(_ key: String, stacked: Bool = false) -> [String] {
        key.split(separator: "+").map(String.init).sorted { a, b in
            let p = { (u: String) in (x: self.screens[u]?.x ?? 0, y: self.screens[u]?.y ?? 0) }
            return stacked ? (p(a).y, p(a).x) < (p(b).y, p(b).x) : (p(a).x, p(a).y) < (p(b).x, p(b).y)
        }
    }

    func name(_ uuid: String) -> String {
        guard let s = screens[uuid] else { return String(localized: "Monitor \(String(uuid.prefix(4)))") }
        return s.builtin ? String(localized: "Laptop") : s.name
    }

    func title(_ key: String) -> String {
        let d = displays(key)
        return d.count == 1 && screens[d[0]]?.builtin == true ? String(localized: "Sam laptop") : d.map(name).joined(separator: " + ")
    }

    /// Names a Space on the bar now (one that is not in the save).
    func describe(_ s: LiveSpace) -> Entry {
        Entry(bundleID: s.bundle,
              app: s.bundle == desktopID ? "Biurko" : NSRunningApplication.runningApplications(withBundleIdentifier: s.bundle).first?.localizedName
                  ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: s.bundle)?.deletingPathExtension().lastPathComponent ?? s.bundle,
              title: "", window: s.window)
    }

    func spaceCount(_ key: String) -> Int { saved[key]?.values.map(\.count).reduce(0, +) ?? 0 }

    /// The connected set has a save and a tile differs from it (moved, missing, not saved): the
    /// same states the tiles show. A window that only got a new number (app reopened) is not a
    /// difference, its app still stands in its place.
    func differs(_ key: String) -> Bool {
        key == current && saved[key] != nil && PanelData(self, key: key).differs
    }

    func status(_ key: String) -> String {
        guard saved[key] != nil else { return key == current ? String(localized: "Podłączony, brak zapisu") : String(localized: "Brak zapisu") }
        guard key == current else { return String(localized: "Niepodłączony") }
        return differs(key) ? String(localized: "Podłączony, obecny układ jest inny niż zapis") : String(localized: "Podłączony, układ zgodny z zapisem")
    }

    /// Saves the current layout over the selected one, without asking: ⌘Z in the main window puts
    /// the previous save back. With the window not in front (shortcut, menu bar) a short note says
    /// it was saved. Auto-save does not come through here (it calls `storeLayout` itself).
    /// `ask` is left from the old overwrite question; the panel look still passes it.
    func save(ask: Bool = true) {
        guard let l = sets[current]?.current else { askNew(); return }   // no selected layout: it gets a name first
        let window = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true && $0.isVisible }
        let now = currentLayout()
        guard !now.isEmpty else { return }   // no bars read: never over a saved layout
        replaceLayout(current, l.id, with: now, undo: window?.undoManager)
        if window == nil || !NSApp.isActive { Overlay.note(String(localized: "Zapisano „\(name(of: l))”")) }
    }

    /// Layout `id` of set `key` gets `layout`; `undo` gets the way back (and that one the way forward).
    private func replaceLayout(_ key: String, _ id: String, with layout: Layout, undo: UndoManager?) {
        guard let old = loadSets()[key]?.layouts.first(where: { $0.id == id })?.layout else { return }
        edit(key) { s in if let i = s.layouts.firstIndex(where: { $0.id == id }) { s.layouts[i].layout = layout } }
        undo?.registerUndo(withTarget: self) { $0.replaceLayout(key, id, with: old, undo: undo) }
        undo?.setActionName(String(localized: "Zapis układu"))
    }

    // MARK: Layouts of a set (docs/design-handoff-layouts.md, "Zachowanie")

    func layouts(_ key: String) -> [NamedLayout] { sets[key]?.layouts ?? [] }

    func name(of l: NamedLayout) -> String { l.name ?? String(localized: "Bez nazwy") }

    /// The layout the window shows for `key`: the one clicked in the sidebar, else the selected one.
    func viewed(_ key: String) -> NamedLayout? {
        if key == selection, let id = viewedID, let l = layouts(key).first(where: { $0.id == id }) { return l }
        return sets[key]?.current
    }

    /// Looking at a layout that is not the one on screen (or at a set that is not connected).
    func isPreview(_ key: String) -> Bool { key != current || viewed(key)?.id != sets[key]?.selected }

    /// Another layout of `key` already has this name (case ignored).
    func nameTaken(_ name: String, in key: String, except id: String? = nil) -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces).lowercased()
        return layouts(key).contains { $0.id != id && $0.name?.lowercased() == n }
    }

    private func edit(_ key: String, _ change: (inout LayoutSet) -> Void) {
        var all = loadSets()
        guard var s = all[key] else { return }
        change(&s)
        all[key] = s.layouts.isEmpty ? nil : s
        try? writeSets(all)
        refresh()
    }

    func askNew() {
        newName = ""
        naming = Naming(first: layouts(current).isEmpty)
    }

    /// The screen now as a new layout of the connected set, selected from now on.
    func saveAsNew(_ name: String) {
        let n = NamedLayout(name: name.trimmingCharacters(in: .whitespaces), layout: currentLayout())
        var all = loadSets()
        all[current, default: LayoutSet(layouts: [], selected: n.id)].layouts.append(n)
        all[current]?.selected = n.id
        all[current]?.fixDefault()   // the set's first layout is its default
        try? writeSets(all)
        selection = current; viewedID = nil; expanded.insert(current)
        refresh()
    }

    func rename(_ key: String, _ id: String, to name: String) {
        edit(key) { s in if let i = s.layouts.firstIndex(where: { $0.id == id }) { s.layouts[i].name = name.trimmingCharacters(in: .whitespaces) } }
    }

    func move(_ key: String, _ from: IndexSet, _ to: Int) { edit(key) { $0.layouts.move(fromOffsets: from, toOffset: to) } }

    /// Asks first. Deleting the layout on screen leaves the set with none selected (not the next
    /// one): auto-save would otherwise write this screen into a layout that is not on it.
    func deleteLayout(_ key: String, _ id: String) {
        let ls = layouts(key)
        guard let i = ls.firstIndex(where: { $0.id == id }) else { return }
        if UserDefaults.standard.bool(forKey: PanelKey.on) { deleting = DeleteRequest(key: key, layout: id); return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Usunąć układ „\(name(of: ls[i]))”?")
        alert.informativeText = i + 1 < ls.count
            ? String(localized: "Tego nie da się cofnąć. „\(name(of: ls[i + 1]))” przejdzie z pozycji \(i + 2) na \(i + 1).")
            : String(localized: "Tego nie da się cofnąć.")
        // Anuluj is the default (Return); Usuń needs a click, as Apple asks for a destructive action.
        let cancel = alert.addButton(withTitle: String(localized: "Anuluj"))
        let delete = alert.addButton(withTitle: String(localized: "Usuń"))
        delete.hasDestructiveAction = true
        delete.keyEquivalent = ""
        // Esc too: a button has one key, and Return took Anuluj's.
        let esc = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard e.keyCode == 53 else { return e }
            cancel.performClick(nil)
            return nil
        }
        defer { esc.map(NSEvent.removeMonitor) }
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        performDelete(key, id)
    }

    func performDelete(_ key: String, _ id: String) {
        let ls = layouts(key)
        guard let i = ls.firstIndex(where: { $0.id == id }) else { return }
        // The layout taking its place on the list (or the one before) becomes viewed / selected.
        let neighbor = ls.indices.contains(i + 1) ? ls[i + 1].id : i > 0 ? ls[i - 1].id : nil
        if key == selection, viewedID == id { viewedID = neighbor }
        edit(key) { s in
            s.layouts.removeAll { $0.id == id }
            if s.selected == id { s.selected = neighbor ?? "" }
            s.fixDefault()   // a deleted default passes to the first layout
        }
    }

    /// The layout the watcher restores after set `key` is connected (DEFAULT).
    func setDefault(_ key: String, _ id: String) { edit(key) { $0.defaultID = id } }

    /// Layout shortcut (⌃⌥N) and a click on a layout in the menu bar: restores the layout at that
    /// position of the connected set, opening missing apps when the setting says so; a position
    /// with no layout beeps.
    func restorePosition(_ n: Int) {
        let ls = layouts(current)
        guard ls.indices.contains(n - 1) else { NSSound.beep(); return }
        restore(current, ls[n - 1].id, openApps: UserDefaults.standard.string(forKey: "layoutHotkeyMode") == "open")
    }

    // A layout's name field (sidebar row, rail row): the text typed so far, whether it may be
    // saved, and saving it.
    func draft(_ l: NamedLayout) -> String { drafts[l.id] ?? l.name ?? "" }

    /// Empty while renaming, or the name of another layout of the set.
    func draftInvalid(_ key: String, _ l: NamedLayout) -> Bool {
        let t = draft(l).trimmingCharacters(in: .whitespaces)
        return (renaming == l.id && t.isEmpty) || (!t.isEmpty && nameTaken(t, in: key, except: l.id))
    }

    /// Enter on a bad name keeps the field open (`keepIfBad`); leaving the field saves a good name
    /// and drops a bad one.
    /// The rename in progress, saved as if its field were left (a bad name drops it).
    func commitRenaming() {
        guard let id = renaming else { return }
        for (k, s) in sets { if let l = s.layouts.first(where: { $0.id == id }) { commitDraft(k, l, keepIfBad: false); return } }
        renaming = nil
    }

    func commitDraft(_ key: String, _ l: NamedLayout, keepIfBad: Bool) {
        let t = draft(l).trimmingCharacters(in: .whitespaces), bad = draftInvalid(key, l)
        if bad || t.isEmpty, keepIfBad { return }
        if !bad, !t.isEmpty, t != l.name { rename(key, l.id, to: t) }
        renaming = nil
        drafts[l.id] = nil
    }

    /// Restores layout `id` of the connected set; it is the selected one from now on.
    func restore(_ key: String, _ id: String, openApps: Bool = false) {
        guard key == current, !busy, trusted else { NSSound.beep(); return }
        let switched = sets[key]?.selected != id
        if switched { edit(key) { $0.selected = id } }
        if key == selection { viewedID = nil }
        restoreNow(openApps: openApps, switched: switched)
    }

    func delete(_ key: String) {
        var sets = loadSets()
        sets[key] = nil
        try? writeSets(sets)
        refresh()
    }

    func requestAccess() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func setLoginItem(_ on: Bool) {
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { log("Start przy logowaniu: \(error)") }
        loginItem = SMAppService.mainApp.status == .enabled
    }

    /// Restores off the main thread; the "please wait" overlay shows only once a slow method
    /// (drag, full screen) starts, so the direct method runs without a red flash. `openApps`:
    /// launch the saved apps that are closed first ("Przywróć z brakującymi": its own button and
    /// shortcut; never the watcher's restore). `only`: open just that app (Open on a red tile).
    /// `switched`: another layout than the one on screen (its banner says "changed to").
    func restoreNow(openApps: Bool = false, only: String? = nil, switched: Bool = false) {
        guard !busy else { return }
        busy = true
        restoring = true   // the watcher skips its ticks from now on, not only once runRestore starts
        stopRestore = false
        Hotkeys.shared.escape(true)
        // One banner at a time: the quiet one says which layout; a slow method swaps in the red one.
        let info = sets[current]?.current.map { BannerInfo(name: $0.name, switched: switched, opening: openApps) }
        if let info { Overlay.show(red: false, info: info) }
        RestoreProgress.shared.done = 0; RestoreProgress.shared.total = 0
        restoreStep = { d, t in DispatchQueue.main.async { RestoreProgress.shared.done = d; RestoreProgress.shared.total = t } }
        slowRestoreStarts = { DispatchQueue.main.async { if self.busy { Overlay.show(info: info) } } }
        DispatchQueue.global().async {
            let done = runRestore(openApps: openApps, only: only)
            DispatchQueue.main.async {
                Hotkeys.shared.escape(false)
                let stopped = stopRestore
                stopRestore = false   // `goTo` outside a restore reads it too
                Overlay.finish(); self.busy = false; self.refresh()
                if stopped {
                    Overlay.flash(BannerInfo(switched: false, opening: false, note: String(localized: "Układanie przerwane"),
                                             warning: String(localized: "Kliknij „Przywróć”, żeby dokończyć")), for: 4)
                    return
                }
                guard done else {
                    Overlay.flash(BannerInfo(switched: false, opening: false, note: String(localized: "Nie udało się przestawić przestrzeni"),
                                             warning: String(localized: "Wybierz inną metodę: Ustawienia › Przywracanie")), for: 6)
                    return
                }
                // A moment later (apps still opening, windows going full screen): did it all land?
                guard only == nil, let info else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + (openApps ? 3 : 1)) { self.checkResult(info) }
            }
        }
    }

    /// After a restore: Spaces of the layout still out of place, missing or not full screen
    /// (apps outside the layout do not count: "Leave" keeps them on purpose) show an orange banner.
    /// ponytail: a saved app that is closed warns after every plain restore; mute it if that nags.
    private func checkResult(_ info: BannerInfo) {
        guard !busy else { return }
        refresh()
        let data = PanelData(self, key: current)
        let n = data.tiles.filter { [.moved, .missing, .noFullScreen].contains($0.state) }.count + data.windowDiffs
        guard n > 0 else { return }
        let tiles = data.tiles.filter { $0.state != .ok && $0.state != .unsaved }.map { "\($0.entry.app) \($0.state)" }
        let windows = data.tiles.flatMap(\.windows).filter(\.differs).map { "\($0.window.app)#\($0.window.window ?? 0) \($0.state)" }
        log("Po przywróceniu różnice: \(n) (przestrzenie: \(tiles.joined(separator: ", ")); okna: \(windows.joined(separator: ", ")))")
        var i = info; i.problems = n
        Overlay.flash(i)
    }
}

/// Banner on every screen during a restore. Click-through, on every Space, above full-screen
/// apps. Red = Spaces are being moved, hands off (a slow method); quiet = which layout (the fast
/// one, too quick to notice otherwise). Stays at least `minimum`, then fades out.
enum Overlay {
    static let minimum: TimeInterval = 0.3   // ponytail: first guess, tune once used for a while
    private static var panels: [NSPanel] = []
    private static var shownAt = Date.distantPast
    private static var generation = 0   // which show() the panels are from

    /// `info`: the layout being restored, under the red banner's text or as the quiet one's title.
    /// With the panel look on, both are its banner (design RV-A).
    static func show(red: Bool = true, info: BannerInfo? = nil) {
        if panels.isEmpty { shownAt = Date() }   // red after the quiet one: the time counts from the first
        hide()
        generation += 1
        panels = NSScreen.screens.map { screen in
            let size = NSSize(width: 440, height: 96)   // the tallest banner; each sits at the bottom of it
            let panel = NSPanel(contentRect: NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.minY + 90,
                                                    width: size.width, height: size.height),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.ignoresMouseEvents = true
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.contentView = NSHostingView(rootView: RestoreBanner(red: red, info: info))
            panel.orderFrontRegardless()
            return panel
        }
        announce(red: red, info: info)
    }

    /// VoiceOver says what the banner says: it sits in a window that never takes focus, so it
    /// would otherwise go unnoticed. Once per text (red, then quiet with the same line: once).
    private static var announced: String?
    private static func announce(red: Bool, info: BannerInfo?) {
        let name = info.map { $0.name ?? String(localized: "Bez nazwy") }
        let text: String
        if let note = info?.note {
            text = [note, info?.warning].compactMap { $0 }.joined(separator: ". ")
        } else if let n = info?.problems {
            text = String(localized: "Nie wszystko się ułożyło. Różnice: \(n) · szczegóły w oknie SpaceDock")
        } else if let info, let name {
            text = info.switched ? String(localized: "Zmieniono układ na „\(name)”") : String(localized: "Przywrócono układ „\(name)”")
        } else if red {
            text = String(localized: "Układam przestrzenie…")
        } else { return }
        guard text != announced else { return }
        announced = text
        speak(text)
    }

    /// A banner on its own for 2.5 s (the result after a restore), unless another one replaces it.
    static func flash(_ info: BannerInfo, for seconds: TimeInterval = 2.5) {
        show(red: false, info: info)
        let shown = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if generation == shown { finish() } }
    }

    /// A short quiet line on its own, e.g. a save from a shortcut with the window not in front.
    static func note(_ text: String) { flash(BannerInfo(switched: false, opening: false, note: text), for: 1.5) }

    static func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }

    /// End of a restore: after `minimum` from the first banner, a 0.2 s fade (Reduce motion too:
    /// an opacity fade is not motion, and a banner vanishing at once is more jarring).
    static func finish() {
        announced = nil
        let fading = panels
        panels = []   // a banner shown meanwhile is not taken down with these
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, minimum - Date().timeIntervalSince(shownAt))) {
            NSAnimationContext.runAnimationGroup({ c in
                c.duration = 0.2
                c.timingFunction = CAMediaTimingFunction(name: .easeOut)
                fading.forEach { $0.animator().alphaValue = 0 }
            }, completionHandler: { fading.forEach { $0.orderOut(nil) } })
        }
    }
}

/// What the restore banner says: which layout, whether it replaces another one, apps opening.
struct BannerInfo {
    var name: String?   // nil = unnamed
    var switched: Bool
    var opening: Bool
    var problems: Int? = nil   // set: the result after a restore, this many Spaces not as saved
    var note: String? = nil    // set: not a restore, a short line of its own (`Overlay.note`)
    var warning: String? = nil // under the note, which is then orange: what to do about it
}

/// How far a slow restore has got, for the red banner: steps done, of `total` (0 = not known).
final class RestoreProgress: ObservableObject {
    static let shared = RestoreProgress()
    @Published var done = 0
    @Published var total = 0
}

/// The banner in the look that is on now (it follows a change of the look while shown).
struct RestoreBanner: View {
    let red: Bool
    let info: BannerInfo?
    @AppStorage(PanelKey.on) private var panelLook = false

    var body: some View {
        let line = info.map { i in
            let name = i.name ?? String(localized: "Bez nazwy")
            return i.switched ? String(localized: "Zmieniono układ na „\(name)”") : String(localized: "Przywrócono układ „\(name)”")
        }
        let detail = info?.opening == true ? String(localized: "otwieram brakujące apki") : nil
        Group {
            if let note = info?.note {
                if let warning = info?.warning {
                    LayoutBanner(title: note, detail: warning, symbol: "exclamationmark.triangle.fill", color: Color.orange.opacity(0.95)).frame(height: 72)
                } else {
                    LayoutBanner(title: note, detail: nil, symbol: "square.and.arrow.down").frame(height: 56)
                }
            }
            else if panelLook { PanelRestoreBanner(warning: red, info: info) }
            else if let n = info?.problems {
                LayoutBanner(title: String(localized: "Nie wszystko się ułożyło"),
                             detail: String(localized: "Różnice: \(n) · szczegóły w oknie SpaceDock"),
                             symbol: "exclamationmark.triangle.fill", color: Color.orange.opacity(0.95))
                    .frame(height: 72)
            }
            else if red { OverlayView(line: line).frame(height: line == nil ? 76 : 96) }
            else { LayoutBanner(title: line ?? "", detail: detail).frame(height: detail == nil ? 56 : 72) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// The quiet banner: which layout a restore puts on screen.
struct LayoutBanner: View {
    let title: String
    let detail: String?
    var symbol = "rectangle.split.3x1"
    var color = Color.black.opacity(0.72)

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 20))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.headline).lineLimit(1)
                if let detail { Text(verbatim: detail).font(.callout).opacity(0.8) }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(color))
    }
}

/// CLI (`restore`, `restore-drag`, tests through tools/run-in-app.sh): the same overlay as the
/// app while `work` runs off the main thread.
func withOverlay(_ work: @escaping () -> Void) {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
    Overlay.show()
    var done = false
    DispatchQueue.global().async { work(); DispatchQueue.main.async { done = true } }
    while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    Overlay.hide()
}

struct OverlayView: View {
    var line: String? = nil   // which layout
    @ObservedObject private var progress = RestoreProgress.shared

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "hand.raised.fill").font(.system(size: 26))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Układam przestrzenie…").font(.headline)
                    Spacer(minLength: 8)
                    if progress.total > 0 {
                        Text("\(min(progress.done, progress.total)) z \(progress.total)").font(.callout.monospacedDigit())
                    } else if progress.done > 0 {
                        Text("Krok \(progress.done)").font(.callout.monospacedDigit())
                    }
                }
                Text("Nie ruszaj myszy ani klawiatury. Esc przerywa układanie.").font(.callout)
                if let line { Text(verbatim: line).font(.callout.weight(.semibold)).opacity(0.9).lineLimit(1) }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if progress.total > 0 {
                ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                    .progressViewStyle(.linear).tint(.white).controlSize(.mini)
                    .padding(.horizontal, 20).padding(.bottom, 6)
                    .accessibilityHidden(true)   // the counter above says it
            }
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.red.opacity(0.92)))
    }
}

/// VoiceOver reads `text` out now, ahead of what it was saying.
func speak(_ text: String) {
    NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                         userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
}

private var iconCache: [String: NSImage] = [:]

func appIcon(_ bundleID: String) -> NSImage {
    if let i = iconCache[bundleID] { return i }
    if bundleID == desktopID { return NSImage(systemSymbolName: "menubar.dock.rectangle", accessibilityDescription: String(localized: "Biurko"))! }
    let i = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
        ?? NSImage(systemSymbolName: "questionmark.app", accessibilityDescription: nil)!
    iconCache[bundleID] = i
    return i
}

struct SpacesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = Model()

    var body: some Scene {
        Window("SpaceDock", id: "main") {
            RootView().environmentObject(model)
        }
        .windowStyle(.hiddenTitleBar)   // ContentView draws the title itself, next to the window buttons
        .commands {
            CommandGroup(after: .appInfo) { CheckForUpdatesButton() }
            CommandGroup(replacing: .appSettings) { SettingsCommand().environmentObject(model) }
            CommandGroup(replacing: .help) { GuideCommand().environmentObject(model); WhatsNewCommand().environmentObject(model) }
        }
        Settings {   // app menu → Settings… (⌘,), also from the menu bar icon
            SettingsPanel().environmentObject(model)
        }
        MenuBarExtra {
            MenuContent().environmentObject(model)
        } label: {
            MenuBarIcon(trusted: model.trusted)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)   // LSUIElement: starts with no Dock icon or app menu
        resetStaleAccessibility()
        UpdateBanner.watchMenus()
        _ = Updates.updater   // starts the daily update check (and one at launch, UpdateNotice)
        // `-bannerTest warn|info|open`: the restore banner at once and for good (until the app
        // quits), to look at it and its animation; the look follows the panel setting.
        if let test = UserDefaults.standard.string(forKey: "bannerTest") {
            Overlay.show(red: test == "warn", info: BannerInfo(name: "Praca", switched: test != "restore", opening: test == "open",
                                                               problems: test == "result" ? 2 : nil))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// After 0.4.3 → Developer ID the old Accessibility entry stays on in System Settings but no
    /// longer matches the app's signature, and macOS does not ask again while it is there. Once,
    /// only while the permission is missing: remove our entry, so Grant Permission… asks anew.
    /// shortcut: one flag for one certificate change; a later change needs a new key.
    private func resetStaleAccessibility() {
        let key = "staleAccessibilityReset"
        guard let id = Bundle.main.bundleIdentifier, !UserDefaults.standard.bool(forKey: key), !AXIsProcessTrusted() else { return }
        UserDefaults.standard.set(true, forKey: key)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        p.arguments = ["reset", "Accessibility", id]
        do { try p.run(); p.waitUntilExit(); log("Dostępność: stary wpis usunięty (tccutil, kod \(p.terminationStatus))") }
        catch { log("Dostępność: tccutil nie ruszył: \(error)") }
    }
}

/// "How to Use SpaceDock…" (menu bar menu, Help menu): the guide (Guide.swift), from the main window.
struct GuideCommand: View {
    @EnvironmentObject var model: Model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            Guide.shared.openMain = { openWindow(id: "main") }
            Guide.shared.openSettings = { openSettings() }
            Guide.shared.start(model)
        } label: { Label("Jak używać SpaceDock…", systemImage: "questionmark.circle") }
    }
}

/// App menu → Settings… (⌘,), in the look that is on.
struct SettingsCommand: View {
    @EnvironmentObject var model: Model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Ustawienia…") { showSettings(model, openWindow: openWindow, openSettings: openSettings) }
            .keyboardShortcut(",")
    }
}

struct MenuContent: View {
    @EnvironmentObject var model: Model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage("autoSave") private var autoSave = false
    @AppStorage("autoRestore") private var autoRestore = true
    @AppStorage(UpdateNotice.key) private var found = ""

    var body: some View {
        // A waiting update first (the blue icon's explanation), drawn as a blue banner by
        // UpdateBanner; the plain check sits at the bottom, by the version.
        if let v = Updates.newer(found) {
            Button(UpdateBanner.title(v)) { Updates.install() }
            Divider()
        }
        // Next, so the orange menu bar icon is explained where the menu opens: an orange triangle
        // with what is missing, then the item that asks for it, named like the System Settings pane.
        if !model.trusted {
            Button {} label: {
                Image(nsImage: Self.orangeTriangle)
                Text("SpaceDock potrzebuje uprawnienia do działania:")
            }
            .disabled(true)
            Button { model.requestAccess() } label: {
                Image(systemName: "lock.open")
                ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
                    ? Text("Włącz Sterowanie urządzeniami i dostęp do danych…") : Text("Włącz Dostępność…")
            }
            Divider()
        }
        // Every row has an icon, so all text starts in one column (a row without one starts further left).
        Label("Teraz: \(model.title(model.current))", systemImage: "display")
        Label(model.status(model.current), systemImage: model.differs(model.current) ? "exclamationmark.triangle"
              : model.saved[model.current] == nil ? "circle.dashed" : "checkmark.circle")
        Divider()
        let layouts = model.layouts(model.current)
        if !layouts.isEmpty {
            Section("Układy") {
                ForEach(Array(layouts.enumerated()), id: \.element.id) { i, l in
                    // A tick on the layout on screen; a click restores it (and selects it).
                    Toggle(isOn: Binding(get: { model.sets[model.current]?.selected == l.id },
                                         set: { _ in model.restorePosition(i + 1) })) {
                        // ✓ = CURRENT; the number as the icon, the default gets a note after its name,
                        // the shortcut goes to the menu's own column on the right.
                        Label {
                            Text(verbatim: model.name(of: l))
                                + (model.sets[model.current]?.defaultID == l.id ? Text(" · domyślny") : Text(verbatim: ""))
                        } icon: { Image(systemName: i < 50 ? "\(i + 1).circle" : "circle") }
                    }
                    .keyboardShortcut(Hotkeys.layoutShortcut(i + 1))
                    .disabled(model.busy || !model.trusted)
                }
            }
        }
        // Groups: restore, save, the automation, windows to open, rarely used, then Ko-fi and Quit.
        // A Section brings its own separators (the menu had one after "Układy" with no Divider).
        if layouts.isEmpty { Divider() }
        Button { model.restoreNow() } label: { Label("Przywróć", systemImage: "arrow.counterclockwise") }
            .keyboardShortcut(Hotkeys.shortcut(.restore))
            .disabled(model.saved[model.current] == nil || model.busy || !model.trusted)
        Button { model.restoreNow(openApps: true) } label: { Label("Przywróć z brakującymi", systemImage: "arrow.up.forward.app") }
            .keyboardShortcut(Hotkeys.shortcut(.restoreOpen))
            .disabled(model.saved[model.current] == nil || model.busy || !model.trusted)
            .help("Najpierw otwiera zamknięte apki z zapisu, potem ustawia przestrzenie. Apki startują jak zwykle: ich stanu sprzed zamknięcia (np. kart przeglądarki) SpaceDock nie przywraca")
        Divider()
        if let l = model.sets[model.current]?.current {
            Button { model.save() } label: { Label("Zapisz „\(model.name(of: l))”", systemImage: "square.and.arrow.down") }
                .keyboardShortcut(Hotkeys.shortcut(.save))
        }
        Button {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
            model.askNew()
        } label: { Label("Zapisz jako nowy…", systemImage: "plus.square.on.square") }
        Section("Automatycznie") {
            // A box in the icon column, empty or ticked: a menu's own tick shows only when on, so an
            // option that is off did not look like one.
            Button { autoRestore.toggle() } label: { Label("Przywracaj", systemImage: autoRestore ? "checkmark.square" : "square") }
                .accessibilityValue(autoRestore ? Text("włączone") : Text("wyłączone"))
            Button { autoSave.toggle() } label: { Label("Zapisuj", systemImage: autoSave ? "checkmark.square" : "square") }
                .accessibilityValue(autoSave ? Text("włączone") : Text("wyłączone"))
        }
        Button {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        } label: { Label("Pokaż okno", systemImage: "macwindow") }
        Button { showSettings(model, openWindow: openWindow, openSettings: openSettings) } label: { Label("Ustawienia…", systemImage: "gearshape") }
            .keyboardShortcut(",")
        GuideCommand()
        WhatsNewCommand()
        Divider()
        Button { NSWorkspace.shared.open(logFile) } label: { Label("Pokaż log", systemImage: "doc.text") }
        Divider()
        if Updates.newer(found) == nil { CheckForUpdatesButton() }
        Label("SpaceDock " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
              systemImage: "info.circle")   // greyed, like the status lines
        Divider()
        Button { NSWorkspace.shared.open(supportURL) } label: {
            Image(nsImage: Self.kofiCup)
            Text("Wesprzyj na Ko-fi…")
        }
        Button { NSApp.terminate(nil) } label: { Label("Zakończ", systemImage: "power") }
    }

    /// Ko-fi's coral cup. Not a template image, so the menu keeps its color instead of drawing it
    /// in the text color.
    static let kofiCup: NSImage = {
        let cup = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: "Ko-fi")?
            .withSymbolConfiguration(.init(paletteColors: [NSColor(red: 1, green: 0.37, blue: 0.36, alpha: 1)])) ?? NSImage()
        cup.isTemplate = false
        return cup
    }()

    /// The orange "permission missing" triangle, like the menu bar icon's color.
    static let orangeTriangle: NSImage = {
        let t = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [.systemOrange])) ?? NSImage()
        t.isTemplate = false
        return t
    }()
}

/// Settings in the look that is on: the settings window, or in the neon look its own window
/// inside the main one. Used by ⌘, and the menu bar's "Settings…".
@MainActor func showSettings(_ model: Model, openWindow: OpenWindowAction, openSettings: OpenSettingsAction) {
    NSApp.activate(ignoringOtherApps: true)
    if UserDefaults.standard.bool(forKey: PanelKey.on) {
        openWindow(id: "main")
        model.panelSettingsOpen = true
    } else {
        openSettings()
    }
}

/// The normal look, or the hidden panel look (Panel.swift) once the easter egg has unlocked it.
struct RootView: View {
    @EnvironmentObject var model: Model
    @AppStorage(PanelKey.on) private var panelOn = false
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if panelOn { PanelView() } else { ContentView() }
        }
        .preferredColorScheme(panelOn ? .dark : nil)
        .sheet(item: $model.naming) { n in
            Group { if panelOn { PanelNameSheet(first: n.first) } else { NameSheet(first: n.first) } }.environmentObject(model)
        }
        .sheet(item: $model.deleting) { d in PanelDeleteSheet(request: d).environmentObject(model) }
        // While the window is open the app is a regular one: Dock icon and its own menu bar
        // (SpaceDock → Settings…). Closed, it goes back to the menu bar icon only.
        .onAppear {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            Guide.shared.openMain = { openWindow(id: "main") }
            Guide.shared.openSettings = { openSettings() }
            WhatsNew.atLaunch(model)   // first: it reads the flag showOnce sets
            Guide.shared.showOnce(model)
        }
        .onDisappear { NSApp.setActivationPolicy(.accessory) }
        // Regular only on the desktop the window is on: a regular app's menu bar icon does not
        // open its menu over another app in full screen, so elsewhere it is the icon only again.
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)) { _ in
            DispatchQueue.main.async {   // after the window's Space flag has caught up
                // A jump to an empty desktop parks a helper window there (`jumpThroughHelperWindow`):
                // turning accessory then gave up the front, and the last app took the screen back
                // (two monitors, 2026-12-15).
                if NSApp.windows.contains(where: { $0 is HelperWindow && $0.isOnActiveSpace }) { return }
                let here = NSApp.windows.contains { $0.isVisible && $0.isOnActiveSpace && $0.canBecomeMain && !($0 is NSPanel) }
                NSApp.setActivationPolicy(here ? .regular : .accessory)
            }
        }
    }
}

/// Status text that keeps its contrast on the light background (darker there, ≥ 4.5:1); in dark
/// mode the system color.
extension Color {
    private static func status(_ light: UInt32, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark
                : NSColor(red: CGFloat(light >> 16 & 0xFF) / 255, green: CGFloat(light >> 8 & 0xFF) / 255, blue: CGFloat(light & 0xFF) / 255, alpha: 1)
        })
    }
    static let ok = status(0x1E7B34, .systemGreen)
    static let warn = status(0xC93400, .systemOrange)
    static let bad = status(0xD70015, .systemRed)
    static let new = status(0x0040DD, .systemBlue)
    static let moved = status(0x8A6600, .systemYellow)
    /// Behind white text (TERAZ, NA EKRANIE) in both modes: the system green is too light for it.
    static let okFill = Color(red: 0x1E / 255, green: 0x7B / 255, blue: 0x34 / 255)
}

/// BIEŻĄCY, DOMYŚLNY, NA EKRANIE, PODGLĄD: the small capsules' type and spacing, one for all.
extension Text {
    func pill() -> some View { font(.caption2.weight(.bold)).tracking(0.5).padding(.horizontal, 7).padding(.vertical, 3) }
    /// Smaller, for a layout row: two of them and the name must fit the sidebar.
    func rowPill() -> some View { font(.system(size: 9, weight: .bold)).padding(.horizontal, 4).padding(.vertical, 2).fixedSize() }
}

extension View {
    /// The green frame of what is connected now: a folded set's row, or an open set's CURRENT layout.
    /// Drawn with the row's own content, not as `listRowBackground`. Always there, only its color
    /// changes, so the row's view stays the same one.
    func currentFrame(_ on: Bool) -> some View {
        padding(.horizontal, 6).padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(on ? Color.ok : .clear, lineWidth: 1.5))
    }
}

/// The screen differs from the CURRENT layout: on that layout's row, or on its folded set.
struct WarnMark: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(Color.warn)
            .help("Obecny układ jest inny niż zapis")
            .accessibilityLabel("Obecny układ jest inny niż zapis")
    }
}

struct ContentView: View {
    @EnvironmentObject var model: Model

    private var sidebarToggle: some View {
        Button {
            withAnimation { model.columns = model.columns == .detailOnly ? .all : .detailOnly }
        } label: {
            Image(systemName: "sidebar.left").font(.system(size: 14, weight: .regular))   // same size as the gear
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .help(model.columns == .detailOnly ? "Pokaż listę zestawów" : "Schowaj listę zestawów")
        .accessibilityLabel(model.columns == .detailOnly ? "Pokaż listę zestawów" : "Schowaj listę zestawów")
    }

    /// One list selection for set rows (`key`) and layout rows (`key` + newline + layout id).
    private var listSelection: Binding<String?> {
        Binding(get: {
            guard let k = model.selection else { return nil }
            return model.viewed(k).map { k + "\n" + $0.id } ?? k
        }, set: { v in
            guard let v else { return }
            let parts = v.split(separator: "\n", maxSplits: 1).map(String.init)
            model.selection = parts[0]
            model.viewedID = parts.count > 1 ? parts[1] : nil
        })
    }

    var body: some View {
        // Title row of our own (the system title bar is hidden): "SpaceDock" right after the
        // window buttons, like foobar2000, then the sidebar toggle the hidden toolbar no longer has.
        VStack(spacing: 0) {
        ZStack {
            HStack {
                Text("SpaceDock").font(.headline).guideAnchor(.title)
                Spacer()
            }
            .padding(.leading, 82)
            ShuttleEgg()   // easter egg, in the middle of the title row
        }
        .frame(height: 30)
        Divider()
        NavigationSplitView(columnVisibility: $model.columns) {
            // A flat list with our own fold arrow, not DisclosureGroup: its outline view left the
            // selected row's old view behind, drawn over the rows, whenever a set opened above it
            // (macOS 27, seen on the real window, 2026-12-13; with or without animation).
            List(selection: listSelection) { ForEach(model.profiles, id: \.self) { key in
                // One click on the set's row picks it and folds or opens it (the arrow is only a sign).
                Button {
                    model.selection = key; model.viewedID = nil
                    if model.expanded.contains(key) { model.expanded.remove(key) } else { model.expanded.insert(key) }
                } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(model.expanded.contains(key) ? 90 : 0)).frame(width: 12)
                        .accessibilityHidden(true)
                    Image(systemName: key.contains("+") ? "display.2" : "laptopcomputer")
                        .frame(width: 22)
                        .accessibilityHidden(true)   // the set's name follows
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.title(key)).truncationMode(.middle).help(model.title(key))
                        (Text("Układy: \(model.layouts(key).count) · ") + Text("\(model.spaceCount(key)) przestrzeni"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    // Open, the warning sits on the CURRENT layout's row (LayoutRow); folded, here.
                    if model.differs(key), !model.expanded.contains(key) { WarnMark() }
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(model.expanded.contains(key) ? Text("Zwiń") : Text("Rozwiń"))
                // The connected set, folded: a green frame (open, the frame is on its CURRENT layout).
                .currentFrame(key == model.current && !model.expanded.contains(key))
                .accessibilityValue(key == model.current ? Text("Podłączony") : Text(verbatim: ""))
                .tag(key)
                if model.expanded.contains(key) {
                    ForEach(Array(model.layouts(key).enumerated()), id: \.element.id) { i, l in
                        LayoutRow(key: key, layout: l, position: i + 1).padding(.leading, 22).tag(key + "\n" + l.id)
                    }
                    .onMove { model.move(key, $0, $1) }
                    if key == model.current {
                        Button { model.askNew() } label: { Label("Zapisz jako nowy…", systemImage: "plus.square.on.square").lineLimit(1) }
                            .guideAnchor(.saveAsNew)
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .disabled(!model.trusted)
                            .padding(.leading, 22)
                    }
                }
            } }
            // Double click: `Model.sidebarDoubleClick`, not gestures on the rows (they swallow the
            // click that selects).
            .safeAreaInset(edge: .top) {
                // The toggle belongs to the sidebar: its own header row, at the column's right edge.
                HStack {
                    Text("Zestawy monitorów").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .guideAnchor(.sets)
                    Spacer()
                    sidebarToggle
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .safeAreaInset(edge: .bottom) { SidebarStatus().padding(12) }
            .navigationSplitViewColumnWidth(min: 280, ideal: 300, max: 360)   // 280: a layout row with ▲ and both pills still fits; 300: it keeps its name
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                if let key = model.selection {
                    ProfileView(key: key)
                } else {
                    Text("Wybierz zestaw monitorów").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .safeAreaInset(edge: .top) {
                if model.columns == .detailOnly {   // sidebar hidden: the way back in, top left
                    HStack { sidebarToggle; Spacer() }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                }
            }
        }
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 780, minHeight: 420)
    }
}

struct SettingsPanel: View {
    /// Sidebar sections; the id is kept in "settingsTab", so the guide and the neon look open one directly.
    private enum Section: String, CaseIterable, Identifiable {
        case general, restore, shortcuts, look, app
        var id: String { rawValue }
        var name: LocalizedStringKey {
            switch self {
            case .general: "Ogólne"
            case .restore: "Przywracanie"
            case .shortcuts: "Skróty"
            case .look: "Wygląd"
            case .app: "O aplikacji"
            }
        }
        var icon: String {
            switch self {
            case .general: "gearshape"
            case .restore: "arrow.counterclockwise"
            case .shortcuts: "keyboard"
            case .look: "paintpalette"
            case .app: "info.circle"
            }
        }
    }

    @EnvironmentObject var model: Model
    @AppStorage("autoSave") private var autoSave = false
    @AppStorage("autoRestore") private var autoRestore = true
    @AppStorage("restoreMethod") private var restoreMethod = "bridge"
    @AppStorage("outsideApps") private var outsideApps = "leave"
    @AppStorage("restoreWindows") private var restoreWindows = true
    @AppStorage("followMonitors") private var followMonitors = true
    @AppStorage("monitorsStacked") private var monitorsStacked = false
    @AppStorage("layoutHotkeyMode") private var layoutHotkeyMode = "move"
    @AppStorage(Hotkeys.layoutsKey) private var layoutKeys = ""
    @ObservedObject private var hotkeys = Hotkeys.shared
    @AppStorage(PanelKey.unlocked) private var panelUnlocked = false
    @AppStorage(PanelKey.on) private var panelOn = false
    @AppStorage(PanelKey.theme) private var panelTheme = 1
    @AppStorage("settingsTab") private var settingsTab = "general"   // the panel look opens "shortcuts" directly
    @Environment(\.openWindow) private var openWindow

    private var section: Section { Section(rawValue: settingsTab) ?? .general }   // "app" before 0.4.2 still lands

    /// Settings window (⌘, or the gear under the sets): sections in a sidebar, each a grouped form
    /// with the description under every row, like System Settings.
    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { section.rawValue }, set: { if let s = $0 { settingsTab = s } })) {
                ForEach(Section.allCases.filter { $0 != .app }) { sidebarRow($0) }
                SwiftUI.Section("Apka") { sidebarRow(.app) }
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form { content }
                .formStyle(.grouped)
                .navigationTitle(section.name)
                .navigationSubtitle(subtitle)
        }
        .frame(width: 720, height: 520)
    }

    private func sidebarRow(_ s: Section) -> some View {
        HStack {
            Label(s.name, systemImage: s.icon)
            if s == .general, !model.trusted {
                Spacer()
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .accessibilityLabel("Brak uprawnienia Dostępność")
            }
        }
        .tag(s.rawValue)
    }

    private var subtitle: Text {
        switch section {
        case .general: Text("Automat i zapis")
        case .restore: Text("Jak układam przestrzenie")
        case .shortcuts: Text("Działają z każdej apki")
        case .look: panelUnlocked ? Text("Język i motyw") : Text("Język")
        case .app: Text(verbatim: "SpaceDock " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""))
        }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .general: general
        case .restore: restore
        case .shortcuts: shortcuts
        case .look: look
        case .app: app
        }
    }

    @ViewBuilder private var general: some View {
        SwiftUI.Section("Automat") {
            if model.trusted {
                Label {
                    Text("Automat pilnuje monitorów")
                    Text("Uprawnienie Dostępność nadane.")
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            } else {
                LabeledContent {
                    Button("Nadaj uprawnienie…") { model.requestAccess() }
                } label: {
                    Label {
                        Text("Automat wyłączony")
                        Text("Bez uprawnienia Dostępność SpaceDock nie przestawia przestrzeni.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }
            modePicker($autoRestore) {
                Text("Przywracanie")
                Text("Automatycznie: po podłączeniu lub odłączeniu monitora. Ręcznie: przycisk Przywróć")
            }
            .guideAnchor(.autoMode)
            modePicker($autoSave) {
                Text("Zapis")
                Text("Automatycznie: zapisuje zmianę kolejności, gdy stoi 5 s, nigdy tuż po zmianie monitorów")
            }
            Toggle(isOn: $followMonitors) {
                Text("Przechodź na wykryte monitory")
                Text("Po podłączeniu lub odłączeniu monitora okno samo pokazuje bieżący zestaw. Zestaw wybrany ręcznie zostaje.")
            }
        }
    }

    @ViewBuilder private var restore: some View {
        SwiftUI.Section("Metoda") {
            Picker(selection: $restoreMethod) {
                Text("Przeciąganie").tag("drag").selectionDisabled(!dragAvailable)
                Text("Pełny ekran").tag("fullscreen")
                Text("Bezpośrednio").tag("bridge")
            } label: {
                Text("Metoda")
                Text("Przeciąganie: Mission Control i wirtualna mysz Karabinera. Pełny ekran: bez Karabinera, okna na chwilę wychodzą z pełnego ekranu, biurka zostają. Bezpośrednio: prywatna funkcja macOS 26+, bez myszy i Karabinera, ułamek sekundy")
                if !dragAvailable { Text("Przeciąganie wymaga Karabiner-Elements") }
            }
            .pickerStyle(.segmented)
        }
        SwiftUI.Section("Po przywróceniu") {
            Picker(selection: $outsideApps) {
                Text("Zostaw").tag("leave")
                Text("Schowaj").tag("hide")
            } label: {
                Text("Apki spoza układu")
                Text("Schowaj: przy każdym przywróceniu apki pełnoekranowe spoza układu wychodzą z pełnego ekranu i są minimalizowane. Automat schowa też świeżo otwartą, niezapisaną apkę. Apek nigdy nie zamykamy.")
            }
            .pickerStyle(.segmented)
            .fixedSize(horizontal: false, vertical: true)
            .guideAnchor(.otherApps)
            Toggle(isOn: $restoreWindows) {
                Text("Okna na biurkach")
                Text(desktopWindowsSupported
                     ? "Zwykłe okna wracają na swoje biurko, monitor i miejsce. Okien spoza zapisu nie ruszamy."
                     : "Wymaga macOS 26 lub nowszego.")
            }
            .disabled(!desktopWindowsSupported)
        }
    }

    @ViewBuilder private var shortcuts: some View {
        SwiftUI.Section {
            LabeledContent("Zapisz") { ShortcutField(.save) }
            LabeledContent("Przywróć") { ShortcutField(.restore) }
            LabeledContent("Przywróć z brakującymi") { ShortcutField(.restoreOpen) }
        } header: {
            Text("Akcje")
        } footer: {
            Text("Działają z każdej apki. Domyślnie bez skrótów.").font(.caption).foregroundStyle(.secondary)
        }
        SwiftUI.Section("Układy") {
            LabeledContent {
                LayoutModifierField().guideAnchor(.shortcuts)   // the bubble opens under it, the shortcuts above stay visible
            } label: {
                Text("Skróty układów")
                Text("Numer to pozycja układu na liście obecnego zestawu: ⌃⌥1 pierwszy, ⌃⌥2 drugi. Numer bez układu daje sygnał dźwiękowy.")
            }
            Picker("Skrót układu", selection: $layoutHotkeyMode) {
                Text("tylko przestawia przestrzenie").tag("move")
                Text("przywraca z brakującymi apkami").tag("open")
            }
            if !layoutKeys.isEmpty, Hotkeys.layoutsCommandOnly() {
                Label("⌘1–9 przełącza karty w przeglądarkach i okna w IntelliJ. SpaceDock przejmie te skróty we wszystkich apkach. Dodaj ⌃ albo ⌥.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.warn)
            }
            if hotkeys.layoutsTaken {
                Text("Część tych skrótów zajmuje inna apka, wybierz inne modyfikatory.").foregroundStyle(Color.warn)
            }
        }
    }

    @ViewBuilder private var look: some View {
        SwiftUI.Section("Wygląd") {
            Picker(selection: Binding(get: appLanguage, set: setAppLanguage)) {
                Text("Jak w systemie").tag("")
                Divider()
                Text(verbatim: "Polski").tag("pl")
                Text(verbatim: "English").tag("en")
                Text(verbatim: "Español").tag("es")
                Text(verbatim: "中文（简体）").tag("zh-Hans")
            } label: {
                Text("Język")
                Text("Nowy język działa po ponownym uruchomieniu SpaceDock.")
            }
            .disabled(model.busy)
            if panelUnlocked {   // the hidden look, once the shuttle has been clicked 10 times
                Picker("Wygląd", selection: Binding(get: { panelOn }, set: { on in
                    panelOn = on
                    guard on else { return }   // the settings follow the look: the neon window in the main one
                    NSApp.windows.first { $0.identifier?.rawValue.contains("Settings") == true }?.close()
                    openWindow(id: "main")
                    model.panelSettingsOpen = true
                })) {
                    Text("Zwykły").tag(false)
                    Text("Neon").tag(true)
                }
                .pickerStyle(.segmented)
                Picker("Motyw", selection: $panelTheme) {
                    ForEach(1...3, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(!panelOn)
            }
            Picker("Monitory", selection: $monitorsStacked) {
                Text("Obok siebie").tag(false)
                Text("Jeden pod drugim").tag(true)
            }
            .disabled(panelOn)   // the neon look has its own bars
        }
    }

    @ViewBuilder private var app: some View {
        SwiftUI.Section("Apka") {
            Toggle("Uruchamiaj przy logowaniu", isOn: Binding(get: { model.loginItem }, set: { model.setLoginItem($0) }))
            AutoUpdateToggle()
            LabeledContent("Aktualizacje") {
                Button("Sprawdź teraz") { Updates.check() }.disabled(Updates.updater == nil)
            }
            LabeledContent {
                Button("Pokaż przewodnik") {
                    NSApp.windows.first { $0.identifier?.rawValue.contains("Settings") == true }?.close()
                    Guide.shared.start(model)
                }
            } label: {
                Text("Przewodnik")
                Text("Okno, zestawy, zapis, przywracanie i ustawienia, krok po kroku.")
            }
            if WhatsNew.current != nil {
                LabeledContent {
                    Button("Pokaż nowości") { WhatsNew.show(model) }
                } label: {
                    Text("Nowości")
                    Text("Co się zmieniło w tej wersji.")
                }
            }
            LabeledContent {
                Button("Pokaż log") { NSWorkspace.shared.open(logFile) }
            } label: {
                Text("Log")
                Text("Bez tytułów okien, można go dołączyć do zgłoszenia.")
            }
        }
        SwiftUI.Section("Wsparcie") {
            LabeledContent {
                Button { NSWorkspace.shared.open(supportURL) } label: {
                    Label("Wesprzyj na Ko-fi", systemImage: "cup.and.saucer.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 1, green: 0.37, blue: 0.36))   // Ko-fi's coral
                .guideAnchor(.kofi)
            } label: {
                Text("Wesprzyj SpaceDock")
                Text("Apka jest darmowa. Wpłata nic nie odblokowuje.")
            }
        }
    }

    private func modePicker(_ value: Binding<Bool>, @ViewBuilder label: () -> some View) -> some View {
        Picker(selection: value) {
            Text("Ręcznie").tag(false)
            Text("Automatycznie").tag(true)
        } label: { label() }
        .pickerStyle(.segmented)
    }
}

/// Under the sets in the sidebar: the watcher's state and the way to the settings window.
struct SidebarStatus: View {
    @EnvironmentObject var model: Model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Long text wraps (Spanish), the gear stays on its first line.
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if model.trusted {
                Label("Automat pilnuje monitorów", systemImage: "checkmark.circle.fill").foregroundStyle(Color.ok)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button { model.requestAccess() } label: {
                    Label("Automat wyłączony: nadaj uprawnienie", systemImage: "exclamationmark.triangle.fill")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.warn)
            }
            Spacer(minLength: 4)
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: { Image(systemName: "gearshape").font(.system(size: 14)).frame(width: 24, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.borderless)
            .help("Ustawienia")
            .accessibilityLabel("Ustawienia")
        }
        .font(.callout)
        .guideAnchor(.permission)
    }
}

struct ProfileView: View {
    @EnvironmentObject var model: Model
    @AppStorage("monitorsStacked") private var stacked = false
    let key: String

    var body: some View {
        let viewed = model.viewed(key)
        let preview = viewed != nil && model.isPreview(key)
        // Scrolls in a short window instead of squeezing the monitors (tiles spilled out of them).
        ScrollView { VStack(alignment: .leading, spacing: 20) {
            // Title and buttons in one row; buttons under the title when the window is too narrow.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    header(viewed: viewed, preview: preview)
                    Spacer(minLength: 16)
                    if key == model.current { HStack(spacing: 8) { actions(viewed: viewed, preview: preview) }.fixedSize() }
                }
                VStack(alignment: .leading, spacing: 12) {
                    header(viewed: viewed, preview: preview)
                    if key == model.current { HStack(spacing: 8) { actions(viewed: viewed, preview: preview) } }
                }
            }
            if preview, key == model.current, let viewed { banner(viewed) }
            if let note = model.dropNote { DropNoteBar(text: note) }
            if let viewed {
                // The panel look's states (ok, moved, missing, …): one computation for both looks.
                let data = PanelData(model, key: key, layout: viewed.layout)
                let order = model.displays(key, stacked: stacked)
                let monitors = data.monitors.sorted { (order.firstIndex(of: $0.uuid) ?? 0) < (order.firstIndex(of: $1.uuid) ?? 0) }
                // Side by side as in macOS, or one under another with a row of apps each (Mission Control's bar).
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                layout {
                    ForEach(monitors, id: \.uuid) { m in
                        MonitorView(uuid: m.uuid, name: model.name(m.uuid), tiles: m.tiles, connected: key == model.current, row: stacked)
                    }
                }
                if !preview, key == model.current, data.redApps > 1 {
                    // Several red apps: one click for all, next to them (the header's "Przywróć z brakującymi").
                    HStack {
                        Spacer()
                        Button { model.restoreNow(openApps: true) } label: {
                            Label(String(localized: "Przywróć wszystkie (\(data.redApps))"), systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.bad)
                        .disabled(model.busy || !model.trusted)
                        .help("Otwiera zamknięte apki z zapisu i włącza im pełny ekran, potem ustawia przestrzenie (jak „Przywróć z brakującymi”)")
                    }
                    .padding(.top, -12)
                }
            } else if model.sets.isEmpty {
                FirstSteps()
            } else if model.sets[key] != nil {
                Text("Kliknij układ na liście, żeby zobaczyć go tutaj.").foregroundStyle(.secondary)
            } else {
                Text("Ten zestaw nie ma jeszcze żadnego układu. Ułóż przestrzenie i kliknij „Zapisz”.")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading) }
        .safeAreaInset(edge: .bottom) {   // where the window is, in numbers, like Finder's path bar
            VStack(spacing: 0) { Divider(); PathText().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 6) }
                .background(.bar)
        }
    }

    /// The layout's name with its capsule, and the status line under it.
    @ViewBuilder private func header(viewed: NamedLayout?, preview: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(viewed.map(model.name(of:)) ?? model.title(key)).font(.title2.bold())
                    .foregroundStyle(viewed != nil && viewed?.name == nil ? .secondary : .primary)
                if viewed != nil { preview ? AnyView(previewCapsule) : AnyView(onScreenCapsule) }
            }
            if preview || viewed == nil && model.sets[key] != nil {
                Text(model.title(key)).foregroundStyle(.secondary)
            } else if model.differs(key) {
                // Orange, not yellow: yellow text is unreadable on the light background.
                Label(model.status(key), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.warn)
            } else {
                Text(model.status(key)).foregroundStyle(.secondary)
            }
        }
    }

    /// Save and the two restores, for the connected set only.
    @ViewBuilder private func actions(viewed: NamedLayout?, preview: Bool) -> some View {
        Button("Zapisz") { model.save() }
            .guideAnchor(.save)
            .disabled(preview)
            .help(preview ? "Zapis działa tylko na układ na ekranie" : "Zapisuje obecne przestrzenie do tego układu")
        let restore = { (open: Bool) in
            if preview, let viewed { model.restore(key, viewed.id, openApps: open) } else { model.restoreNow(openApps: open) }
        }
        let restoreButton = Button(model.busy ? "Przywracam…" : "Przywróć") { restore(false) }
            .disabled(viewed == nil || model.busy || !model.trusted)
            .help(model.trusted ? "Ustaw przestrzenie jak w zapisie" : "Wymaga uprawnienia Dostępność dla tej apki")
        Group { if preview { restoreButton.buttonStyle(.borderedProminent) } else { restoreButton } }
            .guideAnchor(.restore)
        Button("Przywróć z brakującymi") { restore(true) }
            .disabled(viewed == nil || model.busy || !model.trusted)
            .help("Najpierw otwiera zamknięte apki z zapisu, potem ustawia przestrzenie. Apki startują jak zwykle: ich stanu sprzed zamknięcia (np. kart przeglądarki) SpaceDock nie przywraca")
    }

    private var onScreenCapsule: some View {
        Text("NA EKRANIE")
            .pill()
            .foregroundStyle(.white)
            .background(Capsule().fill(Color.okFill))
            .help("Ten układ jest teraz na ekranie")
    }

    private var previewCapsule: some View {
        Text("PODGLĄD")
            .pill()
            .foregroundStyle(Color.accentColor)
            .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 1))
            .help("Oglądasz zapisany układ, nie to, co jest na ekranie")
    }

    /// Preview of a layout that is not on screen: what you look at, what is on screen, the way back.
    private func banner(_ viewed: NamedLayout) -> some View {
        let onScreen = model.sets[key]?.current
        return HStack(spacing: 10) {
            Image(systemName: "eye").accessibilityHidden(true)
            if let onScreen {
                Text("Oglądasz zapisany układ **„\(model.name(of: viewed))”**. Na ekranie jest **„\(model.name(of: onScreen))”**. Kolory pokazują, czym różni się od ekranu.")
            } else {
                Text("Oglądasz zapisany układ **„\(model.name(of: viewed))”**. Kolory pokazują, czym różni się od ekranu.")
            }
            Spacer(minLength: 8)
            if let onScreen {
                Button("Wróć do „\(model.name(of: onScreen))”") { model.viewedID = nil }.buttonStyle(.link)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1))
    }
}

/// A layout in the sidebar tree: position, name (a field when unnamed or being renamed), a green
/// tick on the one on screen, ⋯ with rename and delete; drag to reorder.
/// A layout's actions: its ⋯ menu and, the same, its right-click menu in the sidebar.
struct LayoutActions: View {
    @EnvironmentObject var model: Model
    let key: String
    let layout: NamedLayout

    var body: some View {
        Button("Zmień nazwę…") { model.commitRenaming(); model.drafts[layout.id] = layout.name ?? ""; model.renaming = layout.id }
        Button("Ustaw jako domyślny") { model.setDefault(key, layout.id) }
            .disabled(model.sets[key]?.defaultID == layout.id)
        Divider()
        Button("Usuń układ…", role: .destructive) { model.deleteLayout(key, layout.id) }
    }
}

struct LayoutRow: View {
    @EnvironmentObject var model: Model
    @AppStorage(Hotkeys.layoutsKey) private var layoutKeys = ""   // redraws the shortcut label when it changes
    @FocusState private var focused: Bool
    let key: String
    let layout: NamedLayout
    let position: Int

    var body: some View {
        HStack(spacing: 6) {   // 6, not 8: room for ▲ and both pills
            Text(verbatim: "\(position)").monospacedDigit().foregroundStyle(.secondary).frame(width: 20, alignment: .trailing)
            if layout.name == nil || model.renaming == layout.id { field } else {
                Text(verbatim: layout.name ?? "").lineLimit(1).truncationMode(.tail).frame(minWidth: 20, alignment: .leading).layoutPriority(1)
            }
            Spacer(minLength: 4)
            if current, model.differs(key) { WarnMark().font(.system(size: 11)) }
            // Pills first; when the sidebar is too narrow the shortcut gives way, then DEFAULT and
            // then CURRENT shrink to their first letter (long words: Spanish "PREDETERMINADO").
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { pills(); shortcut }
                HStack(spacing: 4) { pills() }
                HStack(spacing: 4) { pills(short: 1) }
                HStack(spacing: 4) { pills(short: 2) }
            }
            Menu { LayoutActions(key: key, layout: layout) } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(.secondary)
            .help("Zmień nazwę, ustaw jako domyślny albo usuń")
            .accessibilityLabel("Zmień nazwę, ustaw jako domyślny albo usuń")
        }
        .frame(minHeight: 28)
        .currentFrame(current)
        .contextMenu { LayoutActions(key: key, layout: layout) }   // right click: the same as ⋯ (a left click still selects)
    }

    /// `short`: 0 both words, 1 DEFAULT as its first letter, 2 both as first letters (then the
    /// word and its meaning are in the tooltip and read by VoiceOver).
    @ViewBuilder private func pills(short: Int = 0) -> some View {
        if current {
            // Its own color, so it still stands out on the selected (accent) row.
            pill("BIEŻĄCY", letter: short >= 2, help: "Ostatnio przywrócony albo zapisany układ tego zestawu")
                .foregroundStyle(.white).background(Capsule().fill(Color.okFill))
        }
        if model.sets[key]?.defaultID == layout.id {
            pill("DOMYŚLNY", letter: short >= 1, help: "Ten układ wraca po podłączeniu tych monitorów")
                .foregroundStyle(.secondary)
                .overlay(Capsule().strokeBorder(.secondary.opacity(0.6), lineWidth: 1))
        }
    }

    private func pill(_ word: String.LocalizationValue, letter: Bool, help: String.LocalizationValue) -> some View {
        let w = String(localized: word), h = String(localized: help)
        return Text(verbatim: letter ? String(w.prefix(1)) : w).rowPill()
            .frame(minWidth: letter ? 17 : nil)   // a letter: a round badge, not a sliver
            .help(letter ? w.capitalized + ": " + h : h)
            .accessibilityLabel(Text(verbatim: w.capitalized))
    }

    @ViewBuilder private var shortcut: some View {
        if key == model.current, let s = Hotkeys.layoutLabel(position) {
            Text(verbatim: s).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize()
        }
    }

    /// The set's selected layout (last restored or saved), shown only on the connected set.
    private var current: Bool { key == model.current && model.sets[key]?.selected == layout.id }


    private var invalid: Bool { model.draftInvalid(key, layout) }

    /// Why the name can't be saved, in words (the red border alone says nothing to VoiceOver).
    private var error: String? {
        guard invalid else { return nil }
        let t = model.draft(layout).trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? String(localized: "Wpisz nazwę układu.") : String(localized: "Ten zestaw ma już układ „\(t)”. Wpisz inną nazwę.")
    }

    private var field: some View {
        // Leaving the field saves too (no Enter needed); leaving it with a bad name drops the edit.
        VStack(alignment: .leading, spacing: 2) {
            TextField("Nadaj nazwę", text: Binding(get: { model.draft(layout) }, set: { model.drafts[layout.id] = $0 }),
                      onEditingChanged: { editing in if !editing { model.commitDraft(key, layout, keepIfBad: false) } },
                      onCommit: { model.commitDraft(key, layout, keepIfBad: true) })
                .textFieldStyle(.roundedBorder)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.bad, lineWidth: invalid ? 1.5 : 0))
                .accessibilityValue(error.map { Text(verbatim: $0) } ?? Text(verbatim: model.draft(layout)))
                .help(error ?? "")
                .onExitCommand { model.renaming = nil; model.drafts[layout.id] = nil }
                .focused($focused)
                .onAppear { focusAtEnd($focused) }
            if let error {
                Text(verbatim: error).font(.caption2).foregroundStyle(Color.bad).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

}

/// Puts the caret in a name field that just appeared, at the end of the text (macOS selects it
/// all when a field gets focus).
@MainActor func focusAtEnd(_ focus: FocusState<Bool>.Binding) {
    DispatchQueue.main.async {
        focus.wrappedValue = true
        DispatchQueue.main.async { (NSApp.keyWindow?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil) }
    }
}

/// "Save as new" and the first save of a set: the name is required and unique in the set.
struct NameSheet: View {
    @EnvironmentObject var model: Model
    let first: Bool

    var body: some View {
        let t = model.newName.trimmingCharacters(in: .whitespaces)
        let taken = model.nameTaken(t, in: model.current)
        VStack(alignment: .leading, spacing: 12) {
            Text(first ? "Nazwij pierwszy układ tego zestawu" : "Zapisz obecny układ jako nowy").font(.headline)
            if first { Text("\(model.title(model.current)) nie ma jeszcze żadnego układu.").foregroundStyle(.secondary) }
            TextField("np. Praca", text: $model.newName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !t.isEmpty, !taken { model.saveAsNew(t); model.naming = nil } }
            if taken { Text("Ten zestaw ma już układ „\(t)”. Wpisz inną nazwę.").font(.caption).foregroundStyle(Color.bad) }
            HStack {
                Spacer()
                Button("Anuluj") { model.naming = nil }.keyboardShortcut(.cancelAction)
                Button("Zapisz") { model.saveAsNew(t); model.naming = nil }
                    .keyboardShortcut(.defaultAction)
                    .disabled(t.isEmpty || taken)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

/// First launch (nothing saved yet): the two steps, each ticked off once done.
struct FirstSteps: View {
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pierwsze kroki").font(.headline)
            step(1, done: model.trusted,
                 "Nadaj uprawnienie Dostępność. Bez niego SpaceDock nie przestawi przestrzeni ani nie przeczyta tytułów okien.") {
                Button("Nadaj uprawnienie…") { model.requestAccess() }
            }
            step(2, done: false,
                 "Ułóż przestrzenie tak, jak lubisz, i zapisz. Po podłączeniu lub odłączeniu monitora SpaceDock ułoży je tak samo.") {
                Button("Zapisz obecny układ") { model.save() }
            }
        }
        .frame(maxWidth: 520, alignment: .leading)
    }

    private func step(_ n: Int, done: Bool, _ text: LocalizedStringKey, @ViewBuilder action: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle")
                .foregroundStyle(done ? Color.green : Color.secondary)
                .accessibilityLabel(done ? Text("Zrobione") : Text("Krok \(n)"))
            VStack(alignment: .leading, spacing: 6) {
                // No fixedSize(vertical:) here: the split view's first layout proposes a very narrow width,
                // the text then wrapped into a column thousands of points tall, and AppKit saved
                // those column heights, so the window opened with its top part out of sight.
                Text(text).foregroundStyle(done ? .secondary : .primary)
                if !done { action() }
            }
        }
    }
}

/// The path in numbers, "2 › 1 › 2 › 3"; the last one red when Enter could not go there.
struct PathText: View {
    @EnvironmentObject var model: Model
    var body: some View {
        let p = model.pathNumbers().map(String.init)
        let head = p.dropLast().map { $0 + " › " }.joined()
        (Text(verbatim: head) + Text(verbatim: p.last ?? "").foregroundColor(model.kbNote != nil ? .bad : nil))
            .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            .help("Zestaw › układ › monitor od lewej › przestrzeń")
    }
}

/// Window states in the normal look (TODO.md, Q12): red not there, yellow elsewhere or moved,
/// blue not in the save.
extension SpaceTile {
    static func windowColor(_ s: WindowState) -> Color {
        switch s {
        case .ok: .secondary
        case .elsewhere, .moved, .guest: Color.moved
        case .missing: Color.bad
        case .unsaved: Color.new
        }
    }
}

/// A desktop's windows drawn where they stand on its screen, with small app icons (TODO.md,
/// Q8): the four front ones, back to front, outlined in their state's color, a window that is not
/// there dashed. Minimized (and hidden) windows have no place on screen: they sit in a Dock strip
/// along the bottom, after a separator, like on the right of the real Dock (design A, 2026-12-14;
/// drawn at their last place they covered the open windows). Both looks; colors and fill from the look.
struct WindowMap: View {
    let windows: [WindowTile]
    let color: (WindowState) -> Color
    let fill: Color

    var body: some View {
        GeometryReader { g in
            let shown = windows.filter { !$0.minimized }, docked = windows.filter(\.minimized)
            let dock: CGFloat = docked.isEmpty ? 0 : 9
            let h = g.size.height - dock
            ZStack(alignment: .topLeading) {
                let rect = { (f: CGRect) in CGRect(x: max(0, f.minX) * g.size.width, y: max(0, f.minY) * h,
                                                   width: max(6, min(1, f.width) * g.size.width), height: max(5, min(1, f.height) * h)) }
                ForEach(Array(shown.prefix(4).enumerated().reversed()), id: \.offset) { _, t in
                    let r = rect(t.now ?? t.window.frame)
                    ZStack {
                        RoundedRectangle(cornerRadius: 2).fill(fill)
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(color(t.state), style: StrokeStyle(lineWidth: 1.2, dash: t.state == .missing ? [3, 2] : []))
                        if r.width >= 16, r.height >= 14 {
                            Image(nsImage: appIcon(t.window.bundleID)).resizable().frame(width: 12, height: 12)
                                .opacity(t.state == .missing ? 0.5 : 1)
                        }
                    }
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
                }
                // A moved window's saved place: a dashed outline over the windows.
                ForEach(Array(shown.prefix(4).enumerated()), id: \.offset) { _, t in
                    if t.now != nil {
                        let r = rect(t.window.frame)
                        RoundedRectangle(cornerRadius: 2).strokeBorder(color(t.state).opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                    }
                }
                if !docked.isEmpty {
                    HStack(spacing: 2) {
                        Spacer(minLength: 0)
                        Rectangle().fill(.secondary).frame(width: 1, height: 5).padding(.trailing, 1)
                        ForEach(Array(docked.prefix(3).enumerated()), id: \.offset) { _, t in
                            RoundedRectangle(cornerRadius: 1).fill(fill)
                                .overlay(RoundedRectangle(cornerRadius: 1).strokeBorder(color(t.state), lineWidth: 1))
                                .frame(width: 9, height: 6)
                        }
                        if docked.count > 3 { Text(verbatim: "+\(docked.count - 3)").font(.system(size: 7, weight: .semibold)).foregroundStyle(.secondary) }
                    }
                    .padding(.horizontal, 3)
                    .frame(width: g.size.width, height: dock)
                    .background(Rectangle().fill(.secondary.opacity(0.15)))
                    .overlay(alignment: .top) { Rectangle().fill(.secondary.opacity(0.5)).frame(height: 1) }
                    .guideAnchor(.minimized)
                    .offset(y: h)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)   // the tile's label names the windows
    }
}

/// All windows of a desktop with more than four, under its tile: app, title, state.
struct WindowList: View {
    @EnvironmentObject var model: Model
    let windows: [WindowTile]

    /// What differs, in words: "Na biurku 1", "Z biurka 1", "Przesunięte" (the monitor: `screen`).
    private func word(_ t: WindowTile) -> String? {
        let desk = { (prefix: String) -> String in
            guard let o = t.other else { return prefix }
            return prefix + "\u{00A0}\(o.desk)"   // the number never alone on the next line
        }
        return switch t.state {
        case .ok: t.minimized ? String(localized: "Zminimalizowane") : nil
        case .elsewhere: desk(String(localized: "Na biurku"))
        case .guest: desk(String(localized: "Z biurka"))
        case .moved: String(localized: "Przesunięte")
        case .missing: String(localized: "Brak okna")
        case .unsaved: String(localized: "Nie zapisane")
        }
    }

    /// The other desktop's monitor when it is not this one, on a line of its own: a long name is
    /// cut in the middle, so the desktop number above stays whole in every language.
    private func screen(_ t: WindowTile) -> String? {
        guard let n = t.other?.monitor else { return nil }
        let ds = model.displays(model.current)
        return ds.indices.contains(n - 1) ? model.name(ds[n - 1]) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(windows.enumerated()), id: \.offset) { _, t in
                HStack(alignment: .top, spacing: 4) {
                    Image(nsImage: appIcon(t.window.bundleID)).resizable().frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: t.window.title.isEmpty ? t.window.app : t.window.title).font(.caption2).lineLimit(1).truncationMode(.tail)
                        if let w = word(t) {
                            Text(verbatim: w).font(.caption2.weight(.semibold)).foregroundStyle(SpaceTile.windowColor(t.state))
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                        if let m = screen(t) {
                            Text(verbatim: m).font(.caption2).foregroundStyle(SpaceTile.windowColor(t.state)).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(.background))
    }
}

struct MonitorView: View {
    @EnvironmentObject var model: Model
    let uuid: String
    let name: String
    let tiles: [PanelTile]
    @StateObject private var tallest = TileHeightBox()
    /// The layout on screen (not a preview), on macOS with desktops through SkyLight: a "+" tile.
    private var addable: Bool { connected && desktopWindowsSupported && !model.isPreview(model.selection ?? model.current) }
    var connected = false
    var row = false   // "jeden pod drugim": one row of tiles, scrolled sideways, as Mission Control's bar

    /// The tiles of the monitor; in a row (`row`) they scroll sideways.
    @ViewBuilder private var grid: some View {
        DragGrid(ds: model.dragState, display: uuid, tiles: tiles, minWidth: row ? 140 : 120, oneRow: row,
                 preview: model.isPreview(model.selection ?? model.current), pad: 10,
                 trailing: addable ? [AnyView(AddDesktopTile(display: uuid, minHeight: tallest.h))] : []) { i in
            let t = tiles[i]
            VStack(spacing: 4) {
                SpaceTile(index: i + 1, tile: t, keyed: model.kbMonitor == uuid && model.kbTile == i, display: uuid, minHeight: tallest.h)
                if t.hasWindowList, model.openDesktops.contains("\(uuid)#\(i)") { WindowList(windows: t.windows) }
            }
        }
        .onPreferenceChange(TileHeight.self) { h in tallest.h = max(96, h) }
    }

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if tiles.isEmpty {
                    Text("Tylko biurka").font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(10)
                } else {
                    // The padding is part of the drop target: the whole gray box takes the tile.
                    if row { ScrollView(.horizontal) { grid } } else { grid }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .guideAnchor(.monitors)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.3), lineWidth: 1))
            .overlay {   // framed by ← / →; 4 pt out, so its corner follows the frame's
                if model.kbMonitor == uuid { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3).padding(-4) }
            }
            Text(name).font(.headline)
        }
        // One tile wide at least (120 + padding): the grid wraps tiles into more rows instead, so
        // with 2–3 monitors the detail does not crowd out the sidebar.
        .frame(minWidth: 140)
    }
}

/// The pointer over a view (no @State: see Model.columns).
final class HoverFlag: ObservableObject { @Published var on = false }

/// A monitor's tiles all as tall as its tallest one (window lists under them not counted): a
/// desktop with its map and three lines stood taller than its neighbors (2026-12-16).
struct TileHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
final class TileHeightBox: ObservableObject { @Published var h: CGFloat = 96 }

/// After a monitor's tiles, as Mission Control's "+": a new desktop at the end of its bar.
struct AddDesktopTile: View {
    @EnvironmentObject var model: Model
    @StateObject private var hover = HoverFlag()
    let display: String
    let minHeight: CGFloat

    var body: some View {
        Button { model.addDesktop(on: display) } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 22, weight: .medium))
                Text("Nowe biurko").font(.callout)
            }
            .foregroundStyle(hover.on ? .primary : .secondary)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(RoundedRectangle(cornerRadius: 8).fill(hover.on ? AnyShapeStyle(.background) : AnyShapeStyle(.clear)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(hover.on ? 0.6 : 0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .disabled(model.busy)
        .help("Dodaje puste biurko na końcu tego monitora, jak „+” w Mission Control")
    }
}

// MARK: Dragging tiles (docs/app.md, "Przeciąganie kafelków"), both looks

/// The drag in progress and where it would land (see `Model.dragState`).
final class DragState: ObservableObject {
    @Published var drag: Model.TileDrag?
    @Published var target: Model.DropTarget?
    /// Each display's tile frames in its grid, by tile index, as laid out with nobody making room.
    /// Where a tile lands is measured against these, not against the tiles moving aside under the
    /// pointer: measured against those, the room moved the place, which moved the room (the first
    /// try flickered, 2026-12-14). Not drawn, so not published.
    var frames: [String: [Int: CGRect]] = [:]
    func end() { if drag != nil { drag = nil }; if target != nil { target = nil } }
}

/// Where a dragged tile lands on a display: the place of the tile frame nearest the pointer
/// (`frames`: the display's tiles as laid out before the drag). Its own display: that place, the
/// others make room. Another display: before or after that tile, by which half the pointer is on.
func dropPlace(_ p: CGPoint, frames: [CGRect], own: Bool) -> Int {
    func distance(_ r: CGRect) -> CGFloat { hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY)) }
    guard let k = frames.indices.min(by: { distance(frames[$0]) < distance(frames[$1]) }) else { return 0 }
    return own ? k : p.x < frames[k].midX ? k : k + 1
}

/// The order a display's tiles show in while one is dragged: tile `from` (dragged from here) moved
/// to place `to`, or a hole (-1) at `to` for a tile from another display.
func dragOrder(count: Int, from: Int?, to: Int?) -> [Int] {
    var order = Array(0..<count)
    guard let to else { return order }
    if let from, order.indices.contains(from) {
        order.remove(at: from)
        order.insert(from, at: min(max(to, 0), order.count))
    } else {
        order.insert(-1, at: min(max(to, 0), count))
    }
    return order
}

/// A monitor's tiles that make room for a dragged tile, Mission Control style, both looks. The
/// whole grid is one drop target (no dead strips between tiles). `cell` draws tile i.
struct DragGrid<Cell: View>: View {
    @EnvironmentObject var model: Model
    @ObservedObject var ds: DragState
    let display: String
    let tiles: [PanelTile]
    let minWidth: CGFloat
    var oneRow = false
    let preview: Bool
    var holeColor: Color = .accentColor
    var holeRadius: CGFloat = 8
    var pad: CGFloat = 0
    var trailing: [AnyView] = []   // after the last tile, not draggable ("Przywróć wszystkie", the "+")
    var ghost: ((Int) -> AnyView)? = nil   // what follows the pointer for tile i, nil: `TileDragPreview`
    @ViewBuilder let cell: (Int) -> Cell

    private var here: Bool { ds.target?.display == display }
    private var from: Int? { ds.drag?.display == display ? ds.drag?.tile : nil }
    private var order: [Int] { dragOrder(count: tiles.count, from: from, to: here ? ds.target?.place : nil) }

    var body: some View {
        AdaptiveGrid(minWidth: minWidth, oneRow: oneRow) {
            ForEach(order, id: \.self) { i in
                if i < 0 {   // a tile from another monitor lands here
                    let size = ds.drag.flatMap { ds.frames[$0.display]?[$0.tile]?.size } ?? CGSize(width: minWidth, height: 96)
                    DropHole(color: holeColor, radius: holeRadius).frame(height: size.height)
                } else {
                    cell(i).modifier(TileDragDrop(ds: ds, display: display, tiles: tiles, i: i, preview: preview,
                                                  holeColor: holeColor, holeRadius: holeRadius, ghost: ghost))
                }
            }
            ForEach(trailing.indices, id: \.self) { trailing[$0] }
        }
        .padding(pad)
        .contentShape(Rectangle())
        .coordinateSpace(name: "grid-\(display)")
        .onDrop(of: [.text], delegate: GridDropDelegate(model: model, display: display, tiles: tiles))
    }
}

/// `LazyVGrid`'s adaptive columns (as many `minWidth` columns as fit, rows as tall as their tallest
/// cell), not lazy: a lazy grid kept its old height for a moment when its tiles grew, and the last
/// row hung out of the monitor's box (2026-12-17).
struct AdaptiveGrid: SwiftUI.Layout {
    let minWidth: CGFloat
    var oneRow = false   // every cell in one row, `minWidth` each (the row scrolls sideways)
    var spacing: CGFloat = 8

    static func columns(_ width: CGFloat, minWidth: CGFloat, spacing: CGFloat) -> Int {
        width.isFinite ? max(1, Int((width + spacing) / (minWidth + spacing))) : 1   // SwiftUI may ask with an infinite width
    }
    /// Column width and each row's height.
    private func rows(_ width: CGFloat, _ subviews: LayoutSubviews) -> (n: Int, w: CGFloat, heights: [CGFloat]) {
        let n = oneRow ? max(1, subviews.count) : Self.columns(width, minWidth: minWidth, spacing: spacing)
        let w = oneRow ? minWidth : max(0, (width - spacing * CGFloat(n - 1)) / CGFloat(n))
        let h = subviews.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }
        return (n, w, stride(from: 0, to: h.count, by: n).map { h[$0..<min($0 + n, h.count)].max() ?? 0 })
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? minWidth
        let r = rows(width, subviews)
        return CGSize(width: oneRow ? CGFloat(r.n) * (r.w + spacing) - spacing : width, height: r.heights.reduce(0, +) + spacing * CGFloat(max(0, r.heights.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) {
        let r = rows(bounds.width, subviews)
        var y = bounds.minY
        for (row, h) in r.heights.enumerated() {
            for k in 0..<r.n where row * r.n + k < subviews.count {
                subviews[row * r.n + k].place(at: CGPoint(x: bounds.minX + CGFloat(k) * (r.w + spacing), y: y),
                                              anchor: .topLeading, proposal: ProposedViewSize(width: r.w, height: nil))
            }
            y += h + spacing
        }
    }
}

/// The place a dragged tile would take: a dashed outline.
struct DropHole: View {
    let color: Color
    let radius: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radius).strokeBorder(color, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .background(RoundedRectangle(cornerRadius: radius).fill(color.opacity(0.08)))
            .accessibilityHidden(true)
    }
}

/// A monitor's grid under a dragged tile: the tiles make room where it would land. Let go:
/// `Model.drop` moves the Space there (or says why not, and the tiles go back).
struct GridDropDelegate: DropDelegate {
    let model: Model
    let display: String
    let tiles: [PanelTile]

    private var ds: DragState { model.dragState }
    private var own: Bool { ds.drag?.display == display }
    private func place(_ p: CGPoint) -> Int {
        let f = ds.frames[display] ?? [:]
        return dropPlace(p, frames: tiles.indices.compactMap { f[$0] }, own: own)
    }

    func validateDrop(info: DropInfo) -> Bool { ds.drag != nil }
    func dropEntered(info: DropInfo) { aim(info.location) }
    func dropUpdated(info: DropInfo) -> DropProposal? { aim(info.location); return DropProposal(operation: .move) }
    func dropExited(info: DropInfo) {
        if ds.target?.display == display { withAnimation(.easeOut(duration: 0.2)) { ds.target = nil } }
    }
    func performDrop(info: DropInfo) -> Bool {
        guard let drag = ds.drag else { return false }
        let to = ds.target?.display == display ? ds.target!.place : place(info.location)
        let order = dragOrder(count: tiles.count, from: own ? drag.tile : nil, to: to)
        let k = order.firstIndex(of: own ? drag.tile : -1) ?? order.count
        let spaces = { (s: ArraySlice<Int>) in s.filter { $0 >= 0 }.map { tiles[$0].space } }
        model.drop(on: display, left: spaces(order[..<k]), right: spaces(order[(k + 1)...]))
        return true
    }
    private func aim(_ p: CGPoint) {
        let t = Model.DropTarget(display: display, place: place(p))
        if ds.target != t { withAnimation(.easeOut(duration: 0.2)) { ds.target = t } }
    }
}

/// A tile of a monitor that can be dragged (its Space on screen; any tile in a preview, which only
/// says why it can't move). While dragged it is the hole where it would land on its own monitor
/// (faded at its place while the pointer is elsewhere). Reports its frame for `dropPlace`, but not
/// while its grid makes room. VoiceOver: move left / right on the layout on screen.
struct TileDragDrop: ViewModifier {
    @EnvironmentObject var model: Model
    @ObservedObject var ds: DragState
    let display: String
    let tiles: [PanelTile]
    let i: Int
    let preview: Bool
    var holeColor: Color = .accentColor
    var holeRadius: CGFloat = 8
    var ghost: ((Int) -> AnyView)? = nil

    private var tile: PanelTile { tiles[i] }

    func body(content: Content) -> some View {
        let dragged = ds.drag?.display == display && ds.drag?.tile == i
        let hole = dragged && ds.target?.display == display
        let shown = content
            .opacity(hole ? 0 : dragged ? 0.35 : 1)
            .overlay { if hole { DropHole(color: holeColor, radius: holeRadius) } }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("grid-\(display)")) } action: { f in
                if ds.target?.display != display { ds.frames[display, default: [:]][i] = f }
            }
            .accessibilityActions {
                if !preview, tile.space != nil, !model.busy {
                    if i > 0 { Button("Przesuń w lewo") { move(to: i - 1) } }
                    if i < tiles.count - 1 { Button("Przesuń w prawo") { move(to: i + 2) } }
                }
            }
        return Group {
            if preview || tile.space != nil {
                shown.onDrag {
                    let d = Model.TileDrag(space: preview ? nil : tile.space, display: display, tile: i)
                    DispatchQueue.main.async { model.startDrag(d) }
                    return NSItemProvider(object: "spacedock-space:\(tile.space ?? 0)" as NSString)
                } preview: { if let ghost { ghost(i) } else { TileDragPreview(tile: tile) } }
            } else {
                shown
            }
        }
    }

    private func move(to gap: Int) {
        model.dragState.drag = Model.TileDrag(space: tile.space, display: display, tile: i)
        model.drop(on: display, left: tiles[..<gap].map(\.space), right: tiles[gap...].map(\.space))
    }
}

/// What follows the pointer while a tile is dragged (normal look): its icon and name. Neon: `PanelDragPreview`.
struct TileDragPreview: View {
    let tile: PanelTile
    var body: some View {
        VStack(spacing: 4) {
            if tile.entry.isDesktop {
                Image(systemName: "menubar.dock.rectangle").font(.system(size: 26))
            } else {
                Image(nsImage: appIcon(tile.entry.bundleID)).resizable().frame(width: 32, height: 32)
            }
            Text(verbatim: tile.entry.isDesktop ? String(localized: "Biurko") : tile.entry.app).font(.caption).lineLimit(1)
        }
        .padding(8)
        .frame(width: 120, height: 84)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.5), lineWidth: 1))
    }
}

/// Why a drop moved nothing (a preview, no macOS 26, the move failed), for a few seconds.
struct DropNoteBar: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "hand.raised")
            .font(.callout)
            .foregroundStyle(Color.bad)
            .padding(.vertical, 6).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.bad.opacity(0.12)))
    }
}

struct SpaceTile: View {
    @EnvironmentObject var model: Model
    @StateObject private var hover = HoverFlag()
    let index: Int
    let tile: PanelTile
    var keyed = false   // picked with the keyboard (the same ring as a click; red with a note when Enter can't go there)
    var display = ""    // for the desktop's window list toggle
    var minHeight: CGFloat = 96   // the monitor's tallest tile: all its tiles as tall (`TileHeight`)
    private var entry: Entry { tile.entry }
    private var windowDiffs: Int { tile.windows.filter(\.differs).count }
    private var guests: Int { tile.windows.filter { $0.state == .guest }.count }
    private var missingWindows: Int { tile.windows.filter { $0.state == .missing }.count }

    /// Caption and color for a tile that differs from the bar now: red = nothing behind it
    /// (app closed, no desktop, window not full screen), yellow = in the wrong place, blue = not
    /// in the save. Always with words, not color alone.
    private var mark: (text: String, color: Color)? {
        switch tile.state {
        case .ok:
            missingWindows > 0 ? (String(localized: "Brak okien: \(missingWindows)"), Color.bad)
                : windowDiffs > 0 ? (String(localized: "Okna nie na miejscu: \(windowDiffs)"), Color.moved)
                : guests > 0 ? (String(localized: "Okna z innych biurek: \(guests)"), Color.moved) : nil
        case .moved: (tile.other.map { String(localized: "Na monitorze \($0)") } ?? String(localized: "Przestawione z \(tile.from)"), Color.moved)
        case .unsaved: (tile.other.map { String(localized: "Z monitora \($0)") } ?? String(localized: "Nie zapisane"), Color.new)
        case .missing: (entry.isDesktop ? String(localized: "Brak biurka") : String(localized: "Nie otwarte"), Color.bad)
        case .noFullScreen: (String(localized: "Nie na pełnym ekranie"), Color.bad)
        }
    }
    private var name: String { entry.isDesktop ? String(localized: "Biurko") : entry.app }   // saves store the Polish word
    private var preview: Bool { model.isPreview(model.selection ?? model.current) }
    /// A full-screen app's window on screen now: its tile's ✕ closes it.
    private var fullScreenWindow: CGWindowID? {
        guard !entry.isDesktop, !preview, let id = tile.space else { return nil }
        return model.liveSpaces[display]?.first { $0.id == id }?.window
    }

    var body: some View {
        let listKey = "\(display)#\(index - 1)", open = model.openDesktops.contains(listKey)
        let toggleList = { if open { model.openDesktops.remove(listKey) } else { model.openDesktops.insert(listKey) } }
        // Window title and number as saved: what a restore matches the live windows by
        // (number first, then title), e.g. to tell two Brave windows apart.
        VStack(spacing: 3) {
            if entry.isDesktop, !tile.windows.isEmpty {
                // The desktop's windows as on its screen (TODO.md, Q8), the count and the list toggle.
                WindowMap(windows: tile.windows, color: { Self.windowColor($0) }, fill: Color(nsColor: .controlBackgroundColor))
                    .frame(width: 72, height: 45)   // a 16:10 screen
                    .padding(2)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.5), lineWidth: 1))
                HStack(spacing: 2) {
                    Text(verbatim: name + " · \(tile.windows.count)").font(.caption).lineLimit(1)
                    if tile.hasWindowList {
                        Button(action: toggleList) {
                            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold))
                                .frame(width: 20, height: 20).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .help(open ? "Zwiń listę okien" : "Pokaż wszystkie okna")
                        .accessibilityLabel(open ? "Zwiń listę okien" : "Pokaż wszystkie okna")
                    }
                }
            } else {
                Image(nsImage: appIcon(entry.bundleID)).resizable().frame(width: 32, height: 32)
                    .opacity(tile.state == .missing ? 0.5 : 1)   // a saved place with nothing behind it now; its words stay readable
                Text(name).font(.caption).lineLimit(1).truncationMode(.tail)
            }
            if !entry.title.isEmpty {
                Text(entry.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
            if case let m = tile.windows.filter(\.minimized).count, m > 0 {
                Text("zminimalizowane: \(m)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            if let mark {
                Text(verbatim: mark.text).font(.caption2.weight(.semibold)).foregroundStyle(mark.color)
                    .lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else if let w = entry.window {
                Text(verbatim: "#\(w)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        // VoiceOver: one element, "3. Pages, Quarterly report, Przestawione z 4"; Enter on it goes there.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(index). \(name)" + (entry.title.isEmpty ? "" : ", \(entry.title)")
                                 + (tile.windows.isEmpty ? "" : ", " + tile.windows.map(\.window.app).joined(separator: ", ")) + (mark.map { ", \($0.text)" } ?? "")))
        .accessibilityAddTraits(tile.space != nil ? .isButton : [])
        .accessibilityAction { if let id = tile.space { DispatchQueue.global().async { _ = goTo(id) } } }
        .accessibilityHint(tile.space != nil ? Text("Przejdź do tej przestrzeni") : Text(verbatim: ""))
        .accessibilityActions {   // the list toggle is inside the one element
            if tile.hasWindowList { Button(open ? "Zwiń listę okien" : "Pokaż wszystkie okna", action: toggleList) }
            if let w = fullScreenWindow {   // the tile's minimize button, for VoiceOver
                Button(String(localized: "Zminimalizuj okno: \(entry.app)")) { model.minimizeFullScreen(w) }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(GeometryReader { Color.clear.preference(key: TileHeight.self, value: $0.size.height) })   // its own height, before the frame
        .frame(maxWidth: .infinity, minHeight: minHeight)
        .background(RoundedRectangle(cornerRadius: 8).fill(.background))
        .overlay {   // under the pointer, when a click picks it
            if hover.on, tile.space != nil { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.4), lineWidth: 1) }
        }
        .overlay {
            if let mark { RoundedRectangle(cornerRadius: 8).strokeBorder(mark.color, lineWidth: 2) }
        }
        .overlay(alignment: .topLeading) {
            Text("\(index)").font(.caption2.bold()).foregroundStyle(.secondary).padding(5).accessibilityHidden(true)   // in the tile's label
        }
        .overlay(alignment: .topTrailing) {
            // A red app tile: open the app (if closed), full screen, and the restore puts it in place.
            // Not in a preview: it restores the layout on screen, not the one looked at.
            if !entry.isDesktop, tile.state == .missing || tile.state == .noFullScreen, !model.isPreview(model.selection ?? model.current) {
                Button { model.restoreNow(openApps: true, only: entry.bundleID) } label: {
                    Image(systemName: "arrow.up.forward.app").font(.system(size: 15))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.bad)
                .padding(4)
                .disabled(model.busy || !model.trusted)
                .help("Otwórz, włącz pełny ekran i ustaw jak w zapisie (przywraca cały układ)")
                .accessibilityLabel("Otwórz apkę")
            } else if let id = model.closable(tile, on: display) {
                // An empty desktop on screen, not its monitor's only one: ✕ closes it (Mission Control's ✕).
                Button { model.closeDesktop(id) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .padding(4)
                .disabled(model.busy || !model.trusted)
                .help("Zamknij puste biurko")
                .accessibilityLabel("Zamknij puste biurko")
            } else if hover.on, let w = fullScreenWindow {
                // A full-screen app under the pointer: the yellow minimize button, as on its window.
                Button { model.minimizeFullScreen(w) } label: {
                    Image(systemName: "minus.circle.fill").font(.system(size: 15))
                        .symbolRenderingMode(.palette).foregroundStyle(Color.black.opacity(0.6), Color(red: 1, green: 0.74, blue: 0.18))
                }
                .buttonStyle(.borderless)
                .padding(4)
                .disabled(!model.trusted)
                .help(String(localized: "Zminimalizuj okno: \(entry.app)"))
            }
        }
        .onHover { hover.on = $0 }   // after the button above: over it the tile stays hovered (no flicker)
        .overlay {   // picked by a click or the keyboard: a ring just outside the tile, so a colored mark stays visible
            if keyed || (model.kbTile == nil && tile.space != nil && tile.space == model.pickedSpace) {
                RoundedRectangle(cornerRadius: 12).strokeBorder(keyed && model.kbNote != nil ? Color.red : Color.primary, lineWidth: 2).padding(-4)
            }
        }
        .overlay(alignment: .bottom) {   // why Enter did not go there
            if keyed, let note = model.kbNote {
                Text(LocalizedStringKey(note)).font(.caption2.weight(.semibold)).foregroundStyle(.white).lineLimit(1).fixedSize()
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.red))
                    .offset(y: 12)
            }
        }
        .zIndex(keyed ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {   // double click: show this Space (its app, full screen)
            if let id = tile.space { DispatchQueue.global().async { _ = goTo(id) } }
        }
        .simultaneousGesture(TapGesture().onEnded { model.kbTile = nil; model.kbNote = nil; if let id = tile.space { model.pickedSpace = id } })
        .help(tile.space == nil ? (entry.title.isEmpty ? name : "\(name) — \(entry.title)")
              + (tile.isError && !entry.isDesktop && !model.isPreview(model.selection ?? model.current) ? "\n" + String(localized: "Otwórz apkę, żeby ją przesunąć") : "")
              : (entry.title.isEmpty ? name : "\(name) — \(entry.title)") + "\n" + String(localized: "Kliknij dwa razy, żeby przejść do tej przestrzeni"))
    }
}
