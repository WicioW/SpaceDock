import AppKit
import ApplicationServices

// MARK: - Private, read-only SkyLight calls (no public API lists Spaces)

private let skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)

/// `missing`: stands in when a macOS update drops the call. No Spaces to show then, but the app
/// still runs, so it can offer its newer version (`SystemUpdate`).
private func sym<T>(_ name: String, missing: T) -> T {
    guard let p = dlsym(skylight, name) else { log("Brak \(name) w SkyLight"); return missing }
    return unsafeBitCast(p, to: T.self)
}

let SLSMainConnectionID: @convention(c) () -> Int32 = sym("SLSMainConnectionID", missing: { 0 })
private let SLSCopyManagedDisplaySpaces: @convention(c) (Int32) -> Unmanaged<CFArray>? = sym("SLSCopyManagedDisplaySpaces", missing: { _ in nil })
private let SLSCopySpacesForWindows: @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>? = sym("SLSCopySpacesForWindows", missing: { _, _, _ in nil })
private let SLSWindowIsOrderedIn: @convention(c) (Int32, UInt32, UnsafeMutablePointer<UInt8>) -> Int32 = sym("SLSWindowIsOrderedIn", missing: { _, _, _ in 0 })

/// A desktop switch by a three-finger swipe is on: from the Dock gesture's Began until 0.5 s after
/// it ends (the slide finishing). Window frames read meanwhile are slid aside, also while the
/// fingers hold still halfway (no events then). Listen-only tap: it never holds the user's
/// events. Fields as in Multiverse's dockswipe.c (55 event type, 110 HID type, 132 phase).
enum DockSwipe {
    private static var until = Date.distantPast
    private static var tap: CFMachPort?
    static var on: Bool { Date() < until }
    private static func field(_ n: UInt32) -> CGEventField { unsafeBitCast(n, to: CGEventField.self) }

    static func listen() {
        guard tap == nil else { return }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                eventsOfInterest: (1 << 29) | (1 << 30), callback: { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = DockSwipe.tap { CGEvent.tapEnable(tap: t, enable: true) }
            } else if event.getIntegerValueField(DockSwipe.field(55)) == 30, event.getIntegerValueField(DockSwipe.field(110)) == 23 {
                switch event.getIntegerValueField(DockSwipe.field(132)) {
                // 10 s, not forever: a lost Ended (tap disabled) must not stop window reads for good
                case 1, 2: DockSwipe.until = Date() + 10
                case 4, 8: DockSwipe.until = Date() + 0.5
                default: break
                }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: nil)
        guard let tap else { log("Nasłuch gestu Docka: nie włączony"); return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        log("Nasłuch gestu Docka: włączony")
    }
}

/// A window is ordered in: on its desktop, shown or not. Minimized windows (and windows of a
/// hidden app) are ordered out, while macOS 27 keeps them on their desktop in the window list
/// (probe 2026-11-30). No AX, so cheap enough for every window every 2 s.
func isOrderedIn(_ id: CGWindowID) -> Bool {
    var v: UInt8 = 1
    return SLSWindowIsOrderedIn(SLSMainConnectionID(), id, &v) != 0 || v != 0
}

/// Spaces a window is on (selector 7: all of them), e.g. the desktop holding an ordinary window.
func spaces(ofWindow id: CGWindowID) -> [Int] {
    let ids = [NSNumber(value: id)] as CFArray
    return (SLSCopySpacesForWindows(SLSMainConnectionID(), 7, ids)?.takeRetainedValue() as? [NSNumber])?.map(\.intValue) ?? []
}

/// AX element from a remote token (pid, 0, "coco", element ID): reaches windows on other Spaces,
/// which kAXWindowsAttribute leaves out. Same trick window switchers (AltTab) use.
@_silgen_name("_AXUIElementCreateWithRemoteToken")
private func _AXUIElementCreateWithRemoteToken(_ token: CFData) -> Unmanaged<AXUIElement>?

/// Process serial number of a pid, for SkyLight's front-process call (deprecated in the SDK,
/// so Swift hides it; still exported).
@_silgen_name("GetProcessForPID")
private func processForPID(_ pid: pid_t, _ psn: UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

// MARK: - Model

struct Space {
    let id: Int
    let pid: pid_t?      // set only for full-screen Spaces
    let windowID: CGWindowID?
    var type = 0         // 0 = desktop, 4 = full screen (a Split View Space is 4 without one pid)
    var isFullScreen: Bool { pid != nil }
    var isSplitView: Bool { type == 4 && pid == nil }
}

struct Display {
    let uuid: String
    let spaces: [Space]
    let current: Int     // ManagedSpaceID shown on this display now
}

struct Entry: Codable, Equatable {
    let bundleID: String
    let app: String
    let title: String
    /// Window number of a full-screen Space: tells two windows of one app apart (two Brave
    /// windows). Kept across cable changes and full screen off/on, lost when the app quits.
    /// Saves from before it have none.
    var window: CGWindowID? = nil

    /// Ordinary windows on a desktop, front to back (TODO.md, "Okna na zwykłych biurkach").
    /// nil: a full-screen Space, or a desktop saved before windows were (nothing to restore).
    var windows: [SavedWindow]? = nil

    /// Compared with `liveAppOrder()`: app plus window, so swapping two windows of one app
    /// counts as a change.
    var key: String { window.map { "\(bundleID)#\($0)" } ?? bundleID }
}

/// An ordinary window on a desktop: whose, which one, where.
struct SavedWindow: Codable, Equatable {
    let bundleID: String
    let app: String
    var title: String
    var window: CGWindowID?
    /// Position and size as shares of the display's area, 0…1 from its top left: a left half
    /// stays a left half at another resolution.
    var frame: CGRect
}

/// Marks a desktop (not full-screen) Space in a saved layout, so its place in the bar is kept too.
let desktopID = "desktop"

extension Entry {
    var isDesktop: Bool { bundleID == desktopID }
}

/// display UUID -> Spaces in bar order: full-screen windows and desktops
typealias Layout = [String: [Entry]]

func liveDisplays() -> [Display] {
    let raw = SLSCopyManagedDisplaySpaces(SLSMainConnectionID())?.takeRetainedValue() as? [[String: Any]] ?? []
    return raw.map { d in
        let spaces = (d["Spaces"] as? [[String: Any]] ?? []).map { s in
            Space(id: s["ManagedSpaceID"] as? Int ?? -1,
                  pid: (s["pid"] as? Int).map(pid_t.init),
                  windowID: (s["fs_wid"] as? Int).map(CGWindowID.init),
                  type: s["type"] as? Int ?? 0)
        }
        let current = (d["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int ?? -1
        return Display(uuid: d["Display Identifier"] as? String ?? "?", spaces: spaces, current: current)
    }
}

// MARK: - Monitors

func activeMonitors() -> [(uuid: String, bounds: CGRect)] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    return ids.prefix(Int(count)).compactMap { id in
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return (CFUUIDCreateString(nil, u) as String, CGDisplayBounds(id))
    }
}

/// Same set of monitors = same profile, regardless of which one is main.
func profileKey() -> String {
    activeMonitors().map(\.uuid).sorted().joined(separator: "+")
}

// MARK: - Accessibility

func attr<T>(_ el: AXUIElement, _ name: String) -> T? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v as? T : nil
}

/// Only windows on the currently shown Space(s) are listed.
func axWindows(pid: pid_t) -> [AXUIElement] {
    attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) ?? []
}

/// One window of the app by its number, also on a Space that is not shown (e.g. the title of a
/// full-screen Brave window behind another Space).
// ponytail: brute force over AX element IDs 0..<50000, ~10 µs each: ~0.5 s for a window not
// found. Chromium numbers every AX element from one counter, so a Brave window opened after long
// use sits past 2000 (6063, 2026-11-23); cache per pid if it ever runs out or feels slow.
func axWindow(pid: pid_t, id: CGWindowID) -> AXUIElement? {
    if let w = axWindows(pid: pid).first(where: { windowID($0) == id }) { return w }
    // Chromium and Electron apps (Brave, Claude, Bitwarden) give the window's number to inner
    // elements too (role AXUnknown, no title, ignore AXFullScreen), and those come first (T60).
    return remoteElements(pid: pid).first { windowID($0) == id && (attr($0, kAXRoleAttribute) as String?) == kAXWindowRole as String }
}

/// AX elements of an app reached through remote tokens (element IDs from `range`), lazily.
private func remoteElements(pid: pid_t, _ range: Range<UInt64> = 0..<50_000) -> AnySequence<AXUIElement> {
    var token = Data(count: 20)
    token.replaceSubrange(0..<4, with: withUnsafeBytes(of: pid) { Data($0) })
    token.replaceSubrange(4..<8, with: withUnsafeBytes(of: Int32(0)) { Data($0) })
    token.replaceSubrange(8..<12, with: withUnsafeBytes(of: Int32(0x636f636f)) { Data($0) })
    return AnySequence(range.lazy.compactMap { element -> AXUIElement? in
        token.replaceSubrange(12..<20, with: withUnsafeBytes(of: element) { Data($0) })
        return _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue()
    })
}

/// Every standard window of an app: also on other Spaces, on desktops not shown, minimized.
/// kAXWindowsAttribute lists only windows of the shown Spaces (after a restart the windows are
/// spread over desktops and that list misses most of them).
func axAllWindows(pid: pid_t) -> [AXUIElement] { Array(axWindowsLazy(pid: pid)) }

/// `axAllWindows` found one by one: the shown ones first, then the element scan, which takes
/// seconds for an app with many elements (Fork: 2.4 s), so a caller can stop at the one it needs.
func axWindowsLazy(pid: pid_t) -> AnySequence<AXUIElement> {
    let shown = axWindows(pid: pid)
    var seen = Set(shown.compactMap(windowID))
    let rest = remoteElements(pid: pid).lazy.filter { el in
        guard let id = windowID(el), !seen.contains(id),
              (attr(el, kAXSubroleAttribute) as String?) == kAXStandardWindowSubrole as String else { return false }
        seen.insert(id); return true
    }
    return AnySequence([AnySequence(shown), AnySequence(rest)].joined())
}

/// An ordinary (not full-screen) window of the app, wherever it is, the one with `title` first.
/// Minimized windows come back, so they can go full screen.
func normalWindow(_ bundleID: String, title wanted: String = "", excluding: Set<CGWindowID>) -> Taken? {
    // Lazy: the scan stops at the titled window; a second, short pass takes the first one.
    let all = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).lazy.flatMap { app in
        axWindowsLazy(pid: app.processIdentifier).lazy.map { (pid: app.processIdentifier, w: $0) }
    }.filter { c in windowID(c.w).map { !excluding.contains($0) } == true && !isFullScreen(c.w) }
    guard let c = all.first(where: { wanted.isEmpty || title($0.w) == wanted }) ?? all.first(where: { _ in true }) else { return nil }
    if (attr(c.w, kAXMinimizedAttribute) as Bool?) == true {
        AXUIElementSetAttributeValue(c.w, kAXMinimizedAttribute as CFString, false as CFBoolean)
    }
    return Taken(bundleID: bundleID, title: title(c.w), window: c.w, id: windowID(c.w), pid: c.pid)
}

/// Window `id` out of full screen, then minimized (as ⌘M). AX ignores minimizing during the
/// full-screen exit animation (AltTab waits 1 s), so it is set again until it holds.
func minimizeWindow(pid: pid_t, id: CGWindowID) -> Bool {
    guard let w = axWindow(pid: pid, id: id) else { return false }
    if isFullScreen(w), !setFullScreen(w, false) { return false }
    return waitUntil(timeout: 3) {
        AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, true as CFBoolean)
        return (attr(w, kAXMinimizedAttribute) as Bool?) == true
    }
}

func windowID(_ w: AXUIElement) -> CGWindowID? {
    var id: CGWindowID = 0
    return _AXUIElementGetWindow(w, &id) == .success ? id : nil
}

func title(_ w: AXUIElement) -> String { attr(w, kAXTitleAttribute) ?? "" }
func spacesLayoutTitle(_ w: AXUIElement) -> String { title(w) }   // the global one, from where a local `title` hides it

func isFullScreen(_ w: AXUIElement) -> Bool { attr(w, "AXFullScreen") ?? false }

func setFullScreen(_ w: AXUIElement, _ on: Bool, timeout: TimeInterval = 2) -> Bool {
    AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, on as CFBoolean)
    return waitUntil(timeout: timeout) { isFullScreen(w) == on }
}

func move(_ w: AXUIElement, to p: CGPoint) {
    var p = p
    if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
}

@discardableResult
func waitUntil(timeout: TimeInterval = 4, every step: TimeInterval = 0.05, _ cond: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if cond() { return true }
        Thread.sleep(forTimeInterval: step)
    }
    return cond()
}

// MARK: - Space navigation

/// Presses Ctrl+←/→ ("Move left/right a space" in Keyboard Shortcuts, on by default).
/// The Space hotkey reacts only to a real-looking sequence: Control down, arrow (with the
/// fn/numpad flags a physical arrow key carries), Control up. A bare flagged arrow just
/// reaches the frontmost app as text.
func pressCtrlArrow(right: Bool) {
    let src = CGEventSource(stateID: .hidSystemState)
    let control: CGKeyCode = 59, arrow: CGKeyCode = right ? 124 : 123
    let steps: [(CGKeyCode, Bool, CGEventFlags)] = [
        (control, true, .maskControl),
        (arrow, true, [.maskControl, .maskSecondaryFn, .maskNumericPad]),
        (arrow, false, [.maskControl, .maskSecondaryFn, .maskNumericPad]),
        (control, false, []),
    ]
    for (key, down, flags) in steps {
        let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.02)
    }
}

func isShown(_ spaceID: Int) -> Bool { liveDisplays().contains { $0.current == spaceID } }

/// Brings one window of an app to the front, by its number: macOS jumps to that window's Space,
/// also when the app has several full-screen windows (activating the app picks its last used
/// one). Private SkyLight, as window switchers do (AltTab): front process with that window, then
/// a key-window event record. False when a symbol is missing.
func focusWindow(pid: pid_t, id: CGWindowID) -> Bool {
    typealias Front = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    typealias Post = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError
    guard let f = dlsym(skylight, "_SLPSSetFrontProcessWithOptions"), let p = dlsym(skylight, "SLPSPostEventRecordTo") else { return false }
    var psn = ProcessSerialNumber()
    guard processForPID(pid, &psn) == noErr else { return false }
    _ = unsafeBitCast(f, to: Front.self)(&psn, id, 0x200)   // kCPSUserGenerated
    // Record as AltTab writes it (2026): declared 0xF8 bytes in a zeroed 0x100 buffer, because
    // WindowServer on macOS 14.7.4+ reads past 0xF8 (paneru#123); both point fields a finite spot
    // off any content, not NaN, so no app takes it for a click into the window (AltTab#5381).
    var bytes = [UInt8](repeating: 0, count: 0x100)
    bytes[0x04] = 0xF8
    bytes[0x3A] = 0x10
    withUnsafeBytes(of: id) { bytes.replaceSubrange(0x3C..<0x40, with: $0) }
    withUnsafeBytes(of: CGPoint(x: 300_000, y: 300_000)) {
        bytes.replaceSubrange(0x10..<0x20, with: $0)
        bytes.replaceSubrange(0x20..<0x30, with: $0)
    }
    for kind: UInt8 in [1, 2] {   // key window: press, release
        bytes[0x08] = kind
        _ = unsafeBitCast(p, to: Post.self)(&psn, &bytes)
    }
    // The raise is what makes macOS switch to the window's Space; the two calls above alone
    // front the app but leave the screen where it is (JumpTest, 2026-11-23).
    if let w = axWindow(pid: pid, id: id) { AXUIElementPerformAction(w, kAXRaiseAction as CFString) }
    else { print("  AX okno \(windowLabel(id)): nie znalezione, skok nie przełączy przestrzeni") }
    return true
}

/// Shows `spaceID`. For a full-screen Space, focusing its window jumps there in one animation;
/// when that does not land there, steps with Ctrl+arrows.
/// Ctrl+arrows act on the display under the pointer, so the pointer is moved there first.
func goTo(_ spaceID: Int) -> Bool {
    if isShown(spaceID) { return true }
    let start = Date()
    let took = { String(format: "%.1f s", Date().timeIntervalSince(start)) }
    if let s = liveDisplays().flatMap(\.spaces).first(where: { $0.id == spaceID }), let pid = s.pid {
        let app = bundleID(pid) ?? "?"
        let how: String
        if let id = s.windowID, focusWindow(pid: pid, id: id) {
            how = "okno \(windowLabel(id))"
        } else {
            NSRunningApplication(processIdentifier: pid)?.activate()
            how = "aktywacja apki"
        }
        if waitUntil(timeout: 1.5, { isShown(spaceID) }) {
            print("  → przestrzeń \(spaceID) (\(app)): skok, \(how)  (\(took()))")
            Thread.sleep(forTimeInterval: 0.1)
            return true
        }
        let at = liveDisplays().map { String($0.current) }.joined(separator: ", ")
        print("  → przestrzeń \(spaceID) (\(app)): skok (\(how)) wylądował na \(at)")
    }
    // A desktop with windows: focus its front window, macOS jumps there at once like for a
    // full-screen app. An empty desktop still goes by Ctrl+arrow, one Space at a time.
    let displays = liveDisplays()
    if displays.flatMap(\.spaces).contains(where: { $0.id == spaceID && !$0.isFullScreen }),
       let w = liveDesktopWindows(displays, titles: false).first(where: { $0.space == spaceID }), focusWindow(pid: w.pid, id: w.id),
       waitUntil(timeout: 1.5, { isShown(spaceID) }) {
        print("  → biurko \(spaceID): skok, okno \(w.app)  (\(took()))")
        Thread.sleep(forTimeInterval: 0.1)
        return true
    }
    // An empty desktop: nothing there to focus, so put a window of our own there for a moment
    // and focus that (only in the app: it needs a running AppKit). Showing the Space straight
    // through the window manager (P11, `bridgedShowSpace`) changes its state but not the screen
    // until a trackpad gesture (2026-11-29).
    if displays.flatMap(\.spaces).contains(where: { $0.id == spaceID && !$0.isFullScreen }), Bundle.main.bundlePath.hasSuffix(".app"),
       jumpThroughHelperWindow(spaceID) {
        print("  → biurko \(spaceID): skok przez okienko pomocnicze  (\(took()))")
        Thread.sleep(forTimeInterval: 0.1)
        return true
    }
    var steps = 0
    for _ in 0..<30 where !stopRestore {
        guard let d = liveDisplays().first(where: { $0.spaces.contains { $0.id == spaceID } }),
              let cur = d.spaces.firstIndex(where: { $0.id == d.current }),
              let dst = d.spaces.firstIndex(where: { $0.id == spaceID }) else { return false }
        if cur == dst {
            if steps > 0 { print("  → przestrzeń \(spaceID): strzałki ×\(steps)  (\(took()))") }
            Thread.sleep(forTimeInterval: 0.1) // let the slide animation finish before AX calls
            return true
        }
        if let b = activeMonitors().first(where: { $0.uuid == d.uuid })?.bounds,
           let at = CGEvent(source: nil)?.location, !b.contains(at) {
            CGWarpMouseCursorPosition(CGPoint(x: b.midX, y: b.midY))
        }
        pressCtrlArrow(right: dst > cur)
        steps += 1
        let moved = waitUntil(timeout: 2) { liveDisplays().first { $0.uuid == d.uuid }?.current != d.current }
        if !moved { print("Skrót Ctrl+strzałka nie przełączył przestrzeni"); return false }
    }
    return false
}

/// A borderless, see-through window that can take focus.
final class HelperWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

/// Goes to an empty desktop at once: a tiny see-through window of ours is moved there (P10) and
/// focused, macOS switches to it like to any focused window. It stays there until the next Space
/// change: closed at once, SpaceDock (still frontmost) would pull the screen back to its main
/// window's desktop (2026-11-29).
private var helperWindow: HelperWindow?
private var helperWatch: NSObjectProtocol?

func jumpThroughHelperWindow(_ spaceID: Int) -> Bool {
    var window: HelperWindow?
    // On the desktop's own monitor: a window left on another one did not take the screen there
    // (two monitors, 2026-12-15: every empty desktop on the second monitor went by arrows).
    let uuid = liveDisplays().first { $0.spaces.contains { $0.id == spaceID } }?.uuid
    let make = {
        closeHelperWindow()
        let screen = NSScreen.screens.first { sc in
            (sc.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID)
                .flatMap { CGDisplayCreateUUIDFromDisplayID($0)?.takeRetainedValue() }
                .map { CFUUIDCreateString(nil, $0) as String } == uuid
        }
        let at = screen.map { NSPoint(x: $0.frame.midX, y: $0.frame.midY) } ?? .zero
        let w = HelperWindow(contentRect: NSRect(origin: at, size: NSSize(width: 2, height: 2)), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false
        w.orderFrontRegardless()
        window = w
    }
    if Thread.isMainThread { make() } else { DispatchQueue.main.sync(execute: make) }
    guard let w = window else { return false }
    let id = Int(w.windowNumber)
    guard bridgedMoveWindows([id], toSpace: spaceID), waitUntil(timeout: 1, { spaces(ofWindow: CGWindowID(id)) == [spaceID] }) else {
        print("  okienko pomocnicze nie przeszło na biurko \(spaceID)")
        DispatchQueue.main.async { w.close() }; return false
    }
    let focus = {
        helperWindow = w
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    // Not sync: nothing here needs the main thread's answer (a sync wait locked the app up once).
    if Thread.isMainThread { focus() } else { DispatchQueue.main.async(execute: focus) }
    guard waitUntil(timeout: 1.5, { isShown(spaceID) }) else {
        print("  okienko pomocnicze na biurku \(spaceID) nie przełączyło ekranu")
        return false
    }
    // Closed on the first Space change that leaves this desktop, watched only once there: on two
    // monitors the jump's own change came before SkyLight showed the desktop, the window closed,
    // and the last app took the screen back (2026-12-15).
    let watch = {
        helperWatch = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            if !isShown(spaceID) { log("  okienko pomocnicze zamknięte: biurko \(spaceID) już nie na ekranie"); closeHelperWindow() }
        }
    }
    if Thread.isMainThread { watch() } else { DispatchQueue.main.async(execute: watch) }
    return true
}

private func closeHelperWindow() {
    if let o = helperWatch { NSWorkspace.shared.notificationCenter.removeObserver(o) }
    helperWatch = nil
    helperWindow?.close(); helperWindow = nil
}

// MARK: - Commands

func describe(_ s: Space) -> Entry? {
    guard let pid = s.pid, let app = NSRunningApplication(processIdentifier: pid) else { return nil }
    let w = s.windowID.flatMap { axWindow(pid: pid, id: $0) }
    return Entry(bundleID: app.bundleIdentifier ?? "?", app: app.localizedName ?? "?", title: w.map(title) ?? "", window: s.windowID)
}

func list() {
    print("Accessibility:", AXIsProcessTrusted() ? "OK" : "BRAK")
    print("Profil:", profileKey())
    let displays = liveDisplays(), windows = desktopWindows(displays)
    for d in displays {
        print("\nMONITOR \(d.uuid)")
        for (i, s) in d.spaces.enumerated() {
            let mark = s.id == d.current ? " ← teraz" : ""
            guard s.isFullScreen else {
                print("  \(i + 1). [\(s.id)] Biurko\(mark)")
                for w in windows[s.id] ?? [] {
                    print(String(format: "       %@ — %@ #%d  x %.2f y %.2f  %.2f × %.2f", w.app, w.title, Int(w.window ?? 0), w.frame.minX, w.frame.minY, w.frame.width, w.frame.height))
                }
                continue
            }
            let e = describe(s)
            print("  \(i + 1). [\(s.id)] \(e?.app ?? "?") — \(e?.title ?? "")\(mark)")
        }
    }
}

/// Moves a file or folder from its name before the 0.1 release (spaces-layout) to the new one,
/// once: only when the new one does not exist yet.
func movedFromOldName(_ old: String, _ new: String, in dir: String) -> URL {
    let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(dir)
    let to = base.appendingPathComponent(new)
    if !FileManager.default.fileExists(atPath: to.path) { try? FileManager.default.moveItem(at: base.appendingPathComponent(old), to: to) }
    return to
}

let store = movedFromOldName("spaces-layout", "SpaceDock", in: "Library/Application Support").appendingPathComponent("layouts.json")

/// One saved layout of a monitor set. `name` is nil only for a save from before named layouts
/// (2026-11-25), until the user names it.
struct NamedLayout: Codable, Equatable {
    var id = UUID().uuidString
    var name: String?
    var layout: Layout
}

/// A monitor set's layouts in list order, and the selected one: the one last restored or created,
/// which saving, restoring, auto-save and the monitor watcher act on.
struct LayoutSet: Codable, Equatable {
    var layouts: [NamedLayout]
    var selected: String
    /// The layout the watcher restores after this set is connected (DEFAULT in the window). nil
    /// only in files from before 0.4.6, where `loadSets` sets it to the selected one.
    var defaultID: String? = nil
    var current: NamedLayout? { layouts.first { $0.id == selected } }

    /// Every set with layouts has a default: an old file's (none yet) is its selected layout, and
    /// one that is gone (deleted) passes to the first layout on the list.
    mutating func fixDefault() {
        if layouts.contains(where: { $0.id == defaultID }) { return }
        defaultID = defaultID == nil && layouts.contains(where: { $0.id == selected }) ? selected : layouts.first?.id
    }
}

/// Several layouts per set. The old `layouts.json` (one layout per set) stays as it was, so an
/// older app version still finds its saves; it is read once to build this file.
/// `-setsFile <path>` (launch argument) points it elsewhere, for `panel-shot` checks on a copy.
let setsStore = UserDefaults.standard.string(forKey: "setsFile").map { URL(fileURLWithPath: $0) }
    ?? store.deletingLastPathComponent().appendingPathComponent("layout-sets.json")

func loadSets() -> [String: LayoutSet] {
    if let data = try? Data(contentsOf: setsStore) {
        let read = (try? JSONDecoder().decode([String: LayoutSet].self, from: data)) ?? [:]
        let sets = read.mapValues { var s = $0; s.fixDefault(); return s }
        if sets != read { try? writeSets(sets) }   // once: the defaults stay put from now on
        return sets
    }
    let legacy = (try? JSONDecoder().decode([String: Layout].self, from: Data(contentsOf: store))) ?? [:]
    let sets = migrate(legacy)
    if !sets.isEmpty { try? writeSets(sets) }   // written once, so the new ids stay the same from now on
    return sets
}

/// Each old save becomes the one, unnamed, selected layout of its set.
func migrate(_ legacy: [String: Layout]) -> [String: LayoutSet] {
    legacy.mapValues { l in
        let n = NamedLayout(name: nil, layout: l)
        return LayoutSet(layouts: [n], selected: n.id, defaultID: n.id)
    }
}

/// The selected layout of every set: what everything that restores or compares reads.
func loadAll() -> [String: Layout] {
    loadSets().compactMapValues { $0.current?.layout }
}

/// Saves every Space per display in bar order: app, window title, window number (desktops as
/// `desktop`, with their ordinary windows). Titles of windows on other Spaces come through `axWindow`.
func currentLayout() -> Layout {
    var layout = Layout()
    let displays = liveDisplays(), windows = desktopWindows(displays)
    for d in displays {
        layout[d.uuid] = d.spaces.compactMap { s in
            s.isFullScreen ? describe(s) : s.isSplitView ? nil : Entry(bundleID: desktopID, app: "Biurko", title: "", windows: windows[s.id] ?? [])
        }
    }
    return layout
}

/// Each connected display's whole area in window-server coordinates (top left of the main
/// display = 0, y down), like `kCGWindowBounds`: what window frames are shares of. Not the area
/// without menu bar and Dock: macOS reports that one larger while a full-screen app is shown, so
/// windows seemed to move whenever the shown Space changed (2026-11-30).
func visibleFrames() -> [String: CGRect] {
    Dictionary(activeMonitors().map { ($0.uuid, $0.bounds) }, uniquingKeysWith: { a, _ in a })
}

/// An ordinary window on a desktop now: where it is in window-server coordinates.
struct LiveWindow: Equatable {
    let id: CGWindowID
    let pid: pid_t
    let bundleID: String
    let app: String
    let title: String
    let space: Int
    let display: String
    let bounds: CGRect
    var minimized = false   // ordered out: minimized, or its app hidden
}

/// Ordinary windows on desktops, front to back. Only windows of regular apps (not menu bar
/// apps, not SpaceDock), visible (alpha > 0), at least 100 × 60 pt, on exactly one Space that
/// is a desktop: minimized windows are on none, windows on all desktops on several, and the
/// toolbars of full-screen apps on their own full-screen Space (probe 2026-11-29).
/// Titles come through Accessibility: without Screen Recording the window list has none.
/// Minimized windows: on macOS 27 they keep their desktop and last frame in the window list
/// (probe 2026-11-30); `isOrderedIn` tells them apart. `.include` (restore: it brings them
/// back, marked `minimized`), `.skip` (save, the 2 s poll).
enum MinimizedWindows { case include, skip }

/// The app of a pid when it is a regular one (Dock icon), remembered: `activationPolicy` asks
/// LaunchServices over XPC on every read, most of the 0.5 s window poll's cost (sample
/// 2026-11-30); so does `isTerminated`. Forgotten every 30 s (a reused pid, a policy changed).
private var regularApps: [pid_t: NSRunningApplication?] = [:]
private var regularAppsSince = Date()
func regularApp(_ pid: pid_t) -> NSRunningApplication? {
    if Date().timeIntervalSince(regularAppsSince) > 30 { regularApps = [:]; regularAppsSince = Date() }
    if let known = regularApps[pid] { return known }
    let app = NSRunningApplication(processIdentifier: pid).flatMap { $0.activationPolicy == .regular ? $0 : nil }
    regularApps[pid] = app
    return app
}

func liveDesktopWindows(_ displays: [Display], titles wantTitles: Bool = true, minimized: MinimizedWindows = .skip) -> [LiveWindow] {
    let desktops = Dictionary(displays.flatMap { d in d.spaces.filter { !$0.isFullScreen && !$0.isSplitView }.map { ($0.id, d.uuid) } },
                              uniquingKeysWith: { a, _ in a })
    let me = ProcessInfo.processInfo.processIdentifier
    let info = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    // Titles only help to match a window after its app restarted (new numbers), so they are
    // looked up cheaply: the shown desktops' windows first, a window elsewhere one by one
    // (`axWindow`, stops when found), and nothing without Accessibility (every lookup would fail).
    let trusted = AXIsProcessTrusted()
    var elements = AXCache()
    func title(_ pid: pid_t, _ id: CGWindowID) -> String {
        guard wantTitles, trusted else { return "" }
        return elements.window(pid, id).map(spacesLayoutTitle) ?? ""
    }
    return info.compactMap { w in
        guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowAlpha as String] as? Double ?? 0) > 0,
              let b = w[kCGWindowBounds as String] as? [String: Double], (b["Width"] ?? 0) >= 100, (b["Height"] ?? 0) >= 60,
              let pidInt = w[kCGWindowOwnerPID as String] as? Int, pid_t(pidInt) != me,
              let app = regularApp(pid_t(pidInt)),
              app.bundleIdentifier != Bundle.main.bundleIdentifier, app.bundleIdentifier != "io.github.wiciow.spacedock",
              let num = w[kCGWindowNumber as String] as? Int else { return nil }
        let bounds = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        let on = spaces(ofWindow: CGWindowID(num))
        guard on.count == 1, let display = desktops[on[0]] else { return nil }
        let out = !isOrderedIn(CGWindowID(num))
        if out, minimized == .skip { return nil }
        return LiveWindow(id: CGWindowID(num), pid: app.processIdentifier, bundleID: app.bundleIdentifier ?? "?", app: app.localizedName ?? "?",
                          title: title(app.processIdentifier, CGWindowID(num)), space: on[0], display: display, bounds: bounds, minimized: out)
    }
}

/// Windows per desktop (Space ID), number: app. Tells desktops apart when matching them to a save.
func windowsByDesktop(_ windows: [LiveWindow]) -> [Int: [CGWindowID: String]] {
    Dictionary(grouping: windows, by: \.space).mapValues { Dictionary($0.map { ($0.id, $0.bundleID) }, uniquingKeysWith: { a, _ in a }) }
}
/// The same now, minimized windows too, like the tiles: a restore takes the desktops the window shows.
func liveWindowsByDesktop(_ displays: [Display] = liveDisplays()) -> [Int: [CGWindowID: String]] {
    windowsByDesktop(liveDesktopWindows(displays, titles: false, minimized: .include))
}

/// AX elements of windows, looked up once: an app's shown windows first, a window elsewhere by
/// `axWindow` (which stops at the window, not at the end of the app's elements).
struct AXCache {
    private var shown: [pid_t: [CGWindowID: AXUIElement]] = [:]
    private var found: [CGWindowID: AXUIElement?] = [:]
    mutating func window(_ pid: pid_t, _ id: CGWindowID) -> AXUIElement? {
        if shown[pid] == nil { shown[pid] = Dictionary(axWindows(pid: pid).compactMap { w in windowID(w).map { ($0, w) } }, uniquingKeysWith: { a, _ in a }) }
        if let w = shown[pid]?[id] { return w }
        if let w = found[id] { return w }
        let w = axWindow(pid: pid, id: id)
        found[id] = w
        return w
    }
}

/// Ordinary windows per desktop (Space ID), front to back, their frames as shares of their
/// display's visible area.
func desktopWindows(_ displays: [Display]) -> [Int: [SavedWindow]] {
    let visible = visibleFrames()
    // Mid Space switch macOS reports the desktops' windows slid off their display: read again
    // once the animation is over (up to ~1.5 s), so a save never keeps a frame from it.
    var live = liveDesktopWindows(displays)
    for _ in 0..<5 where live.contains(where: { w in visible[w.display].map { !$0.contains(CGPoint(x: w.bounds.midX, y: w.bounds.midY)) } ?? false }) {
        Thread.sleep(forTimeInterval: 0.3)
        live = liveDesktopWindows(displays)
    }
    var out: [Int: [SavedWindow]] = [:]
    for w in live {
        guard let area = visible[w.display], area.width > 0, area.height > 0 else { continue }
        let frame = CGRect(x: (w.bounds.minX - area.minX) / area.width, y: (w.bounds.minY - area.minY) / area.height,
                           width: w.bounds.width / area.width, height: w.bounds.height / area.height)
        out[w.space, default: []].append(SavedWindow(bundleID: w.bundleID, app: w.app, title: w.title, window: w.id, frame: frame))
    }
    return out
}

/// Which saved window is which live one: the window number first, then app + title, then the
/// app (a weak match never takes a window a stronger one needs, like `matchSpaces`).
func matchWindows(saved: [SavedWindow], live: [LiveWindow]) -> [(saved: Int, live: Int)] {
    var pairs: [(saved: Int, live: Int)] = [], usedSaved = Set<Int>(), usedLive = Set<Int>()
    let passes: [(SavedWindow, LiveWindow) -> Bool] = [
        { s, l in s.window != nil && s.window == l.id },
        { s, l in !s.title.isEmpty && s.title == l.title },
        { _, _ in true },
    ]
    for same in passes {
        for (i, s) in saved.enumerated() where !usedSaved.contains(i) {
            guard let j = live.indices.first(where: { !usedLive.contains($0) && live[$0].bundleID == s.bundleID && same(s, live[$0]) }) else { continue }
            pairs.append((i, j)); usedSaved.insert(i); usedLive.insert(j)
        }
    }
    return pairs.sorted { $0.saved < $1.saved }
}

/// The live desktop that stands in for each saved one of a display: desktops are alike, so the
/// k-th saved desktop is the k-th on the bar (`targetLayout` puts desktops that are not in the save
/// last); with fewer desktops than saved the last one takes the rest.
func desktopTargets(saved: [Entry], live: [Int]) -> [Int] {
    let n = saved.filter(\.isDesktop).count
    guard !live.isEmpty else { return [] }
    return (0..<n).map { live[min($0, live.count - 1)] }
}

/// macOS 27.3+ moves another app only as a whole: true when each of its windows (`target`: its
/// saved desktop, nil: not in the save, stays) belongs on desktop `to`.
func wholeApp(_ windows: [(space: Int, target: Int?)], to: Int) -> Bool { windows.allSatisfy { ($0.target ?? $0.space) == to } }

/// The private operation that moves windows between desktops is there (macOS 26+).
var desktopWindowsSupported: Bool { NSClassFromString("SLSBridgedMoveWindowsToManagedSpaceOperation") != nil }

/// Ordinary windows back to their desktop, then their place and size, then their stacking
/// (TODO.md, "Okna na zwykłych biurkach"), after the Spaces are in order. macOS 26+ (WMBridge,
/// P10) and Accessibility (frames); windows not in the save stay where they are. `only` (a red
/// tile's ↗ for one app): minimized windows of other apps stay minimized.
func restoreDesktopWindows(_ saved: Layout, only: String? = nil) {
    guard desktopWindowsSupported, AXIsProcessTrusted() else { return }
    let displays = liveDisplays()
    var want: [(window: SavedWindow, space: Int, display: String)] = []
    // Which live desktop stands for each saved one: the same match as the Spaces restore (the
    // desktop holding its windows first); a saved desktop with no match takes a desktop by place.
    let windows = liveWindowsByDesktop(displays)
    let bars = Dictionary(uniqueKeysWithValues: displays.map { d in
        (d.uuid, d.spaces.filter { !$0.isSplitView }.map { s in
            s.isFullScreen ? LiveSpace(id: s.id, bundle: bundleID(s.pid) ?? "?", window: s.windowID) : LiveSpace(id: s.id, bundle: desktopID, windows: windows[s.id] ?? [:])
        })
    })
    let pick = matchSpaces(current: bars, saved: saved).pick
    for d in displays {
        let entries = saved[d.uuid] ?? []
        let byPlace = desktopTargets(saved: entries, live: d.spaces.filter { !$0.isFullScreen && !$0.isSplitView }.map(\.id))
        for (k, i) in entries.indices.filter({ entries[$0].isDesktop }).enumerated() {
            guard let target = pick[d.uuid]?[i] ?? (k < byPlace.count ? byPlace[k] : nil) else { continue }
            want += (entries[i].windows ?? []).map { ($0, target, d.uuid) }
        }
    }
    guard !want.isEmpty else { return }
    let t0 = Date()
    // Titles cost an AX search per window on a desktop not shown: only when a window lost its
    // number (its app restarted) and its title has to tell it apart.
    var live = liveDesktopWindows(liveDisplays(), titles: false, minimized: .include), pairs = matchWindows(saved: want.map(\.window), live: live)
    let unmatchedLive = Set(live.indices).subtracting(pairs.map(\.live)).map { live[$0].bundleID }
    if want.indices.contains(where: { i in !pairs.contains { $0.saved == i } && !want[i].window.title.isEmpty && unmatchedLive.contains(want[i].window.bundleID) }) {
        live = liveDesktopWindows(displays, minimized: .include); pairs = matchWindows(saved: want.map(\.window), live: live)
    }
    // AX elements of the matched windows, one search per app (`axAllWindows` only when one is
    // not among the shown desktops' windows).
    var elements = AXCache()
    func element(_ l: LiveWindow) -> AXUIElement? { elements.window(l.pid, l.id) }
    // 0. minimized saved windows come back (TODO.md, Q2 changed 2026-11-30: a restore shows the
    // layout's windows): on macOS 27 a minimized window keeps its desktop and its last frame in
    // the window list (probe 2026-11-30). Out of the window order is minimized or a hidden app
    // (⌘H): a hidden app is shown again whole, with no AX search (a hidden app lists no
    // windows, and the search over its elements took ~2 s).
    var shown = 0
    var unhidden = Set<pid_t>()
    for p in pairs where !stopRestore && live[p.live].minimized && (only == nil || live[p.live].bundleID == only) {
        let pid = live[p.live].pid
        if let app = NSRunningApplication(processIdentifier: pid), app.isHidden {
            if unhidden.insert(pid).inserted { app.unhide() }
            continue
        }
        guard let ax = element(live[p.live]), (attr(ax, kAXMinimizedAttribute) as Bool?) == true else { continue }
        AXUIElementSetAttributeValue(ax, kAXMinimizedAttribute as CFString, false as CFBoolean)
        shown += 1
    }
    if !unhidden.isEmpty { print("  ↑ odkryte apki: \(unhidden.count)") }
    if shown > 0 || !unhidden.isEmpty {
        // macOS brings an un-minimized window to the desktop shown now: read the windows again,
        // so the move below takes it to its own desktop.
        Thread.sleep(forTimeInterval: shown > 0 ? 0.6 : 0.2)   // the Dock animation
        if shown > 0 { print("  ↑ zminimalizowane z zapisu: \(shown)") }
        let again = liveDesktopWindows(liveDisplays(), titles: false, minimized: .include)
        let index = Dictionary(again.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        pairs = pairs.compactMap { p in index[live[p.live].id].map { (saved: p.saved, live: $0) } }
        live = again
    }
    // 1. desktop (and display): one move per target desktop
    // Not an app with a full-screen window (it could be pulled out; with a Split View we can't tell
    // whose it is), nor one the user assigned to a desktop in the Dock.
    let now = liveDisplays().flatMap(\.spaces)
    let fullScreen = Set(now.compactMap(\.pid)), tiled = now.contains(where: \.isSplitView)
    let bindings = CFPreferencesCopyAppValue("app-bindings" as CFString, "com.apple.spaces" as CFString) as? [String: Any] ?? [:]
    let moves = Dictionary(grouping: pairs.filter { live[$0.live].space != want[$0.saved].space }) { want[$0.saved].space }
    for (space, ps) in moves where !stopRestore {
        let ids = ps.map { Int(live[$0.live].id) }
        if #available(macOS 27.3, *) {   // one window of another app can't be moved any more, a whole app can
            let target = Dictionary(pairs.map { (live[$0.live].id, want[$0.saved].space) }, uniquingKeysWith: { a, _ in a })
            let apps = Dictionary(grouping: ps.map { live[$0.live] }, by: \.pid).filter { pid, ws in
                !tiled && !fullScreen.contains(pid) && bindings[ws[0].bundleID.lowercased()] == nil
                    && wholeApp(live.filter { $0.pid == pid }.map { (space: $0.space, target: target[$0.id]) }, to: space)
            }
            let stay = ps.map { live[$0.live] }.filter { apps[$0.pid] == nil }
            if !stay.isEmpty { print("  ✗ zostają na swoim biurku (macOS 27.3 przenosi tylko całą apkę): \(stay.map { "\($0.app)#\($0.id)" }.joined(separator: ", "))") }
            let ids = apps.values.joined().map { Int($0.id) }
            guard !ids.isEmpty else { continue }
            let sent = apps.keys.allSatisfy { assignProcess($0, toSpace: space) }
            defer { apps.keys.forEach { _ = assignProcess($0, toSpace: 0) } }   // released: later windows open where the user is
            let ok = sent && waitUntil(timeout: 2) { ids.allSatisfy { spaces(ofWindow: CGWindowID($0)) == [space] } }
            print("  \(ok ? "⇢" : "✗") apki z oknami \(ids) → biurko \(space)")
            continue
        }
        let ok = bridgedMoveWindows(ids, toSpace: space) && waitUntil(timeout: 2) { ids.allSatisfy { spaces(ofWindow: CGWindowID($0)) == [space] } }
        print("  \(ok ? "⇢" : "✗") okna \(ids) → biurko \(space)")
    }
    // 2. place and size, from the shares of the display's visible area now
    let visible = visibleFrames()
    var placed = 0
    for p in pairs where !stopRestore {
        let w = want[p.saved], l = live[p.live]
        guard let area = visible[w.display] else { continue }
        let f = w.window.frame
        let target = CGRect(x: area.minX + f.minX * area.width, y: area.minY + f.minY * area.height,
                            width: f.width * area.width, height: f.height * area.height).integral
        // Read again (the move may have changed it); mid Space switch macOS reports it slid aside,
        // and then it is set anyway, to the same place.
        let now = CGWindowListCopyWindowInfo([.optionIncludingWindow], l.id).flatMap { ($0 as? [[String: Any]])?.first?[kCGWindowBounds as String] as? [String: Double] }
            .map { CGRect(x: $0["X"] ?? 0, y: $0["Y"] ?? 0, width: $0["Width"] ?? 0, height: $0["Height"] ?? 0) } ?? l.bounds
        guard abs(now.minX - target.minX) > 2 || abs(now.minY - target.minY) > 2 || abs(now.width - target.width) > 2 || abs(now.height - target.height) > 2,
              let ax = element(l) else { continue }
        var origin = target.origin, size = target.size
        // Position, size, then position again: a window grown at its old place may be pushed
        // back inside the screen, and a window moved first may not fit its size yet.
        AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        AXUIElementSetAttributeValue(ax, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
        AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        placed += 1
    }
    // 3. stacking, back to front, only on the desktops shown now: raising a window elsewhere
    // could switch to its desktop.
    let current = Set(displays.map(\.current))
    for p in pairs.reversed() where !stopRestore && current.contains(want[p.saved].space) {
        let l = live[p.live]
        if let ax = element(l) { AXUIElementPerformAction(ax, kAXRaiseAction as CFString) }
    }
    print(String(format: "Okna na biurkach: %d dopasowane z %d, %d przeniesione, %d ustawione (%.2f s)",
                 pairs.count, want.count, moves.values.map(\.count).reduce(0, +), placed, Date().timeIntervalSince(t0)))
}

func storeLayout(_ layout: Layout) throws {
    guard !layout.isEmpty else { return }   // no bars read: never over a saved layout
    try writeSets(storing(layout, in: loadSets(), key: profileKey()))
}

/// `layout` replaces the selected layout of set `key`; a set with none gets it as a new,
/// unnamed, selected layout.
func storing(_ layout: Layout, in sets: [String: LayoutSet], key: String) -> [String: LayoutSet] {
    var sets = sets
    if var s = sets[key], let i = s.layouts.firstIndex(where: { $0.id == s.selected }) {
        s.layouts[i].layout = layout
        sets[key] = s
    } else {
        let n = NamedLayout(name: nil, layout: layout)
        sets[key] = LayoutSet(layouts: (sets[key]?.layouts ?? []) + [n], selected: n.id, defaultID: sets[key]?.defaultID)
        sets[key]?.fixDefault()   // a set's first layout is its default
    }
    return sets
}

/// Before the watcher's restore: the set's default becomes its selected layout, so the restore
/// (which reads the selected one) puts the default on screen. True when that changed the layout.
func selectDefault(_ key: String) -> Bool {
    var sets = loadSets()
    guard let d = sets[key]?.defaultID, sets[key]?.selected != d else { return false }
    sets[key]?.selected = d
    try? writeSets(sets)
    return true
}

func writeSets(_ sets: [String: LayoutSet]) throws {
    try FileManager.default.createDirectory(at: setsStore.deletingLastPathComponent(), withIntermediateDirectories: true)
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    try enc.encode(sets).write(to: setsStore, options: .atomic)
}

func save() throws {
    let layout = currentLayout()
    try storeLayout(layout)
    print("Zapisano profil \(profileKey()) do \(setsStore.path)")
    for (d, entries) in layout {
        print("  \(d):")
        entries.enumerated().forEach { print("    \($0.offset + 1). \($0.element.app) — \($0.element.title)") }
    }
}

/// Window number for the app log, which leaves titles out: they carry browser tabs, documents
/// and e-mail addresses, and people attach the log to bug reports.
func windowLabel(_ id: CGWindowID?) -> String { id.map { "#\($0)" } ?? "" }

struct Taken {
    let bundleID: String
    let title: String
    let window: AXUIElement
    let id: CGWindowID?
    let pid: pid_t
}

func goToDesktop() {
    if let desktop = liveDisplays().first?.spaces.first(where: { !$0.isFullScreen }) { _ = goTo(desktop.id) }
}

/// Brings the Space holding a (non-full-screen) window into view: raise + activate jumps
/// there in one animation; stepping to the desktop is the fallback.
/// Puts a window into full screen (on `bounds`' display), the new Space at the end of its bar.
/// First straight away, without showing the window's Space: that works for a window on a desktop
/// not shown, and the screen stays where it is (T56). Activating the app first, the old way, is
/// the fallback only: with another full-screen window of the same app (two Brave windows) macOS
/// jumps to that one instead and drops the request (T53).
func enterFullScreen(_ t: Taken, on bounds: CGRect?) -> Bool {
    let place = { if let b = bounds { move(t.window, to: CGPoint(x: b.minX + 50, y: b.minY + 50)) } }
    let onBar = { liveDisplays().flatMap(\.spaces).contains { $0.windowID == t.id } }
    place()
    let t0 = Date()
    let shown = { liveDisplays().contains { d in d.spaces.contains { $0.windowID == t.id && $0.id == d.current } } }
    if setFullScreen(t.window, true, timeout: 1.5) && waitUntil(timeout: 1.5, onBar) {
        // macOS then switches to the new Space (~0.7 s) and drops a request made meanwhile (T66).
        waitUntil(timeout: 1.5, shown)
        return true
    }
    print(String(format: "    %@ %@: bez pokazywania nie weszło (%.1f s), pokazuję jego biurko", t.bundleID, windowLabel(t.id), Date().timeIntervalSince(t0)))
    // Some apps (Brave, IntelliJ) ignore it for a window on a desktop not shown (T58): show that
    // desktop. Its Space comes from SkyLight; activating the app is the last resort only.
    if let id = t.id, let space = spaces(ofWindow: id).first, goTo(space) {
        AXUIElementPerformAction(t.window, kAXRaiseAction as CFString)
        Thread.sleep(forTimeInterval: 0.2)
    } else {
        show(t)
    }
    place()
    guard setFullScreen(t.window, true), waitUntil(timeout: 3, onBar) else { return false }
    // Shown now: macOS switches to the new Space; the next window must not start meanwhile (T44).
    waitUntil(shown)
    return true
}

func show(_ t: Taken) {
    let visible = { axWindows(pid: t.pid).contains { windowID($0) == t.id } }
    if visible() { return }
    AXUIElementPerformAction(t.window, kAXRaiseAction as CFString)
    NSRunningApplication(processIdentifier: t.pid)?.activate()
    if waitUntil(timeout: 1.5, visible) { Thread.sleep(forTimeInterval: 0.1); return }
    goToDesktop()
}

func bundleID(_ pid: pid_t?) -> String? {
    pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
}


/// Greedy match of the saved order against the bar: returns how many saved entries can stay
/// and which current positions must be redone.
func keepPlan(current: [String], saved: [String]) -> (keep: Int, redo: [Int]) {
    var j = 0, redo: [Int] = []
    for (i, app) in current.enumerated() {
        if j < saved.count, app == saved[j] { j += 1 } else { redo.append(i) }
    }
    return (j, redo)
}

func selftest() {
    assert(keepPlan(current: ["A", "B", "C"], saved: ["A", "B", "C"]) == (3, []))
    assert(keepPlan(current: ["A", "X", "B", "C"], saved: ["A", "B", "C", "X"]) == (3, [1]))
    assert(keepPlan(current: ["B", "A"], saved: ["A", "B"]) == (1, [0]))
    assert(keepPlan(current: ["A"], saved: ["A", "B"]) == (1, []))  // B is on the desktop
    // restore-drag: saved apps in order (two of the same app), extras last; a Space already on
    // the display wins over the same app elsewhere
    func sp(_ id: Int, _ b: String, _ w: CGWindowID? = nil, _ t: String = "") -> LiveSpace { LiveSpace(id: id, bundle: b, window: w, title: t) }
    func en(_ b: String, _ w: CGWindowID? = nil, _ t: String = "") -> Entry { Entry(bundleID: b, app: b, title: t, window: w) }
    func tl(_ c: [String: [LiveSpace]], _ s: [String: [Entry]]) -> Bars { targetLayout(current: c, saved: s) }
    precondition(tl(["L": [sp(5, "X"), sp(2, "A"), sp(3, "B")], "M": [sp(4, "A")]],
                    ["L": [en("A"), en("B")], "M": [en("A"), en("X")]]) == ["L": [2, 3], "M": [4, 5]])
    // desktops: saved place kept; never taken from another display
    let d = desktopID
    precondition(tl(["L": [sp(1, d), sp(2, "A"), sp(3, "B")]], ["L": [en("A"), en(d), en("B")]]) == ["L": [2, 1, 3]])
    precondition(tl(["L": [sp(2, "A"), sp(1, d)], "M": [sp(4, d), sp(3, "B")]],
                    ["L": [en("A"), en("B")], "M": [en(d), en(d)]]) == ["L": [1, 2, 3], "M": [4]])
    // two windows of one app: the window number decides, also across displays
    precondition(tl(["L": [sp(10, "A", 1), sp(11, "A", 2)]], ["L": [en("A", 2), en("A", 1)]]) == ["L": [11, 10]])
    precondition(tl(["L": [sp(10, "A", 1), sp(11, "A", 2)], "M": []],
                    ["L": [en("A", 2)], "M": [en("A", 1)]]) == ["L": [11], "M": [10]])
    // window reopened (new number): the title decides; the weak match of the first place must
    // not take the Space the second place's title needs
    precondition(tl(["L": [sp(10, "A", 7, "x"), sp(11, "A", 8, "y")]], ["L": [en("A", 1, "z"), en("A", 2, "x")]]) == ["L": [11, 10]])
    precondition(en("A", 5).key == "A#5" && en("A").key == "A")
    // window diff: saved order, gaps marked, unsaved Spaces where they stand now (after their
    // live neighbour, or first)
    let diff = layoutDiff(saved: ["L": [en(d), en("A"), en("B")]], live: ["L": [sp(4, "Y"), sp(1, d), sp(3, "X"), sp(2, "A")]]) { en($0.bundle) }
    precondition(diff["L"]!.map { "\($0.entry.bundleID):\($0.mark)" } == ["Y:unsaved", "\(d):none", "X:unsaved", "A:none", "B:missing"])
    // A saved Space standing on the other display: elsewhere at its saved place, a guest where it is.
    let cross = layoutDiff(saved: ["L": [en("A")], "R": [en("B")]], live: ["L": [sp(1, "B")], "R": [sp(2, "A")]]) { en($0.bundle) }
    precondition(cross["L"]!.map(\.mark) == [.guest("R"), .elsewhere("R")] && cross["R"]!.map(\.mark) == [.guest("L"), .elsewhere("L")])
    // a dropped tile: after the nearest tile on the left standing on this bar, else before the right one
    precondition(dropIndex(bar: [1, 2, 3], moving: 3, left: [1], right: [2, 3]) == 1)        // 3 between 1 and 2
    precondition(dropIndex(bar: [1, 2, 3], moving: 1, left: [1, 2, 3], right: []) == 2)      // 1 to the end
    precondition(dropIndex(bar: [1, 2, 3], moving: 2, left: [], right: [1, 2, 3]) == 0)      // 2 first
    precondition(dropIndex(bar: [1, 2], moving: 9, left: [1, nil], right: [nil, 2]) == 1)    // from another display; red tiles skipped
    precondition(dropIndex(bar: [1, 2], moving: 9, left: [nil, 7], right: [2]) == 1)         // 7 stands elsewhere: before 2
    precondition(dropIndex(bar: [1, 2], moving: 9, left: [nil], right: [nil]) == 2)          // no anchor: last
    // after a restart window numbers are reused: B's old number now on an A window must not win
    precondition(tl(["L": [sp(10, "A", 93), sp(11, "B", 7)]], ["L": [en("B", 93), en("A", 1)]]) == ["L": [11, 10]])
    // drag check: placed right after `after` (or first); aim error from what really moved
    precondition(placed(3, after: 1, in: [1, 3, 2]) && !placed(3, after: 1, in: [1, 2, 3]) && placed(3, after: nil, in: [3, 1]))
    precondition(aimError(before: [1, 2, 3, 4], after: [1, 2, 3, 4], intended: 2) == 0.5)   // gap: nothing moved
    precondition(aimError(before: [1, 2, 3, 4], after: [1, 2, 4, 3], intended: 2) == 1)     // grabbed 3 (right neighbour)
    precondition(aimError(before: [1, 2, 3, 4, 5], after: [1, 3, 4, 2, 5], intended: 3) == -1) // grabbed 2 (left neighbour)
    // nextMove across displays: applying its drags reaches the target
    func multiDrags(_ start: Bars, _ target: Bars) -> Int {
        var cur = start, n = 0
        while let m = nextMove(cur: cur, target: target) {
            for d in cur.keys { cur[d]!.removeAll { $0 == m.item } }
            let bar = cur[m.display]!
            cur[m.display]!.insert(m.item, at: m.after.flatMap { bar.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
            n += 1
            precondition(n <= 20, "nextMove does not converge")
        }
        precondition(cur == target)
        return n
    }
    precondition(multiDrags(["L": [1, 2, 3, 4], "M": [5, 6]], ["L": [1, 2, 3, 4], "M": [5, 6]]) == 0)
    precondition(multiDrags(["L": [1, 2, 3, 4, 6], "M": [5]], ["L": [1, 2, 3, 4], "M": [5, 6]]) == 1) // one Space on the wrong display
    precondition(multiDrags(["L": [6, 5, 1], "M": [2]], ["L": [1, 2], "M": [5, 6]]) == 3)
    // nextMove: applying its drags reaches the target in count - longest-in-order-run moves
    func drags(_ start: [Int], _ target: [Int]) -> Int {
        // single bar, as used inside each display
        var cur = start, n = 0
        while let m = nextMove(cur: cur, target: target) {
            cur.removeAll { $0 == m.item }
            cur.insert(m.item, at: m.after.flatMap { cur.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
            n += 1
            assert(n <= start.count, "nextMove does not converge")
        }
        assert(cur == target)
        return n
    }
    assert(drags([0, 6, 1, 2, 3, 4, 5], [0, 1, 2, 3, 4, 5, 6]) == 1)  // one Space jumped ahead
    assert(drags([0, 2, 3, 4, 5, 6, 1], [0, 1, 2, 3, 4, 5, 6]) == 1)  // first app ended up last
    assert(drags([0, 6, 5, 4, 3, 2, 1], [0, 1, 2, 3, 4, 5, 6]) == 5)  // fully reversed
    assert(drags([0, 1, 2], [0, 1, 2]) == 0)
    // watch --auto-save guard
    let t = Date(), old = t.addingTimeInterval(-60)
    let a = ["d": ["A", "B"]], b = ["d": ["B", "A"]]
    assert(autoSaveDue(now: t, lastDisplayChange: old, lastRestore: old, stableSince: old, current: b, saved: a))
    assert(!autoSaveDue(now: t, lastDisplayChange: t.addingTimeInterval(-3), lastRestore: old, stableSince: old, current: b, saved: a)) // monitor just changed
    assert(!autoSaveDue(now: t, lastDisplayChange: old, lastRestore: t.addingTimeInterval(-3), stableSince: old, current: b, saved: a)) // own restore
    assert(!autoSaveDue(now: t, lastDisplayChange: old, lastRestore: old, stableSince: t.addingTimeInterval(-2), current: b, saved: a)) // still moving
    assert(!autoSaveDue(now: t, lastDisplayChange: old, lastRestore: old, stableSince: old, current: a, saved: a))                    // nothing new
    // easter egg: the 10th quick click flies (and unlocks the panel look), not the 9th
    let egg = ShuttleEggState()
    var flights = 0
    for _ in 1...9 { egg.tap { flights += 1 } }
    assert(flights == 0)
    egg.tap { flights += 1 }
    assert(flights == 1 && egg.flightStart != nil)
    // "moved": the fewest Spaces that explain the bar; gaps from unsaved or missing ones do not count
    assert(outOfOrder([(0, 0), (1, 2), (2, 3)]).isEmpty)           // unsaved Space at place 1
    assert(outOfOrder([(0, 0), (2, 1)]).isEmpty)                   // saved Space 1 missing
    assert(outOfOrder([(0, 1), (1, 0)]).count == 1)                // swap: one of the two
    assert(outOfOrder([(0, 2), (1, 0), (2, 1)]) == [0])            // first one went last: only it
    assert(outOfOrder((0..<9).map { ($0, [0, 1, 3, 4, 5, 6, 7, 8, 2][$0]) }) == [8])   // last one dragged to place 3 (T: 2026-12-14)
    // tiles in bar order; one off the bar (missing, on another monitor) behind its saved neighbor
    assert(liveOrder(spaces: [1, 2, 3], bar: [3, 1, 2]) == [2, 0, 1])
    assert(liveOrder(spaces: [1, nil, 2], bar: [2, 1]) == [2, 0, 1])          // missing follows Space 1
    assert(liveOrder(spaces: [nil, 1, 2], bar: [2, 1]) == [0, 2, 1])          // missing first stays first
    assert(liveOrder(spaces: [1, 9, 2], bar: [1, 2]) == [0, 1, 2])            // 9 stands on another bar
    // dragging: the place from the frames before the drag (2 × 2 grid, 100 × 80 tiles, 8 apart)
    let grid = [CGRect(x: 0, y: 0, width: 100, height: 80), CGRect(x: 108, y: 0, width: 100, height: 80),
                CGRect(x: 0, y: 88, width: 100, height: 80), CGRect(x: 108, y: 88, width: 100, height: 80)]
    assert(dropPlace(CGPoint(x: 150, y: 120), frames: grid, own: true) == 3)
    assert(dropPlace(CGPoint(x: 104, y: 40), frames: grid, own: true) == 0)    // in the gap: nearest, left wins a tie
    assert(dropPlace(CGPoint(x: 400, y: 300), frames: grid, own: true) == 3)   // past the end: last place
    assert(dropPlace(CGPoint(x: 190, y: 120), frames: grid, own: false) == 4)  // other monitor: right half = after
    assert(dropPlace(CGPoint(x: 10, y: 10), frames: grid, own: false) == 0)
    assert(dropPlace(.zero, frames: [], own: false) == 0)
    assert(dragOrder(count: 4, from: 3, to: 1) == [0, 3, 1, 2])
    assert(dragOrder(count: 4, from: 0, to: 3) == [1, 2, 3, 0])
    assert(dragOrder(count: 3, from: nil, to: 3) == [0, 1, 2, -1])           // from another monitor, at the end
    assert(dragOrder(count: 3, from: 1, to: nil) == [0, 1, 2])               // pointer elsewhere: as it was
    // stored shortcut
    assert(Hotkeys.parse("1 4352 ⌃⌥⌘S")! == (1, 4352, "⌃⌥⌘S"))
    assert(Hotkeys.parse("49 256 ⌘Space")?.label == "⌘Space")
    assert(Hotkeys.parse("") == nil && Hotkeys.parse("x 256 ⌘S") == nil && Hotkeys.parse("1 256") == nil)
    // layouts per set: migration and saving into the selected one
    let l1: Layout = ["d": [Entry(bundleID: "a", app: "A", title: "")]], l2: Layout = ["d": [Entry(bundleID: "b", app: "B", title: "")]]
    let m = migrate(["k": l1])
    assert(m["k"]!.layouts.count == 1 && m["k"]!.layouts[0].name == nil && m["k"]!.current?.layout == l1)
    var two = m["k"]!
    two.layouts.append(NamedLayout(name: "Praca", layout: l1))
    two.selected = two.layouts[1].id
    let after = storing(l2, in: ["k": two], key: "k")["k"]!
    assert(after.layouts.map(\.layout) == [l1, l2] && after.selected == two.selected)   // only the selected one changes
    let fresh = storing(l2, in: [:], key: "new")["new"]!
    assert(fresh.layouts.count == 1 && fresh.current?.layout == l2 && fresh.current?.name == nil)
    let round = try! JSONDecoder().decode([String: LayoutSet].self, from: JSONEncoder().encode(["k": after]))
    assert(round["k"] == after)
    // desktop windows: a save from before them decodes with none; frames survive a round trip
    let before = try! JSONDecoder().decode(Entry.self, from: Data(#"{"bundleID":"desktop","app":"Biurko","title":""}"#.utf8))
    precondition(before.windows == nil && before.isDesktop)
    let half = Entry(bundleID: d, app: "Biurko", title: "", windows: [SavedWindow(bundleID: "F", app: "Finder", title: "a", window: 7, frame: CGRect(x: 0, y: 0, width: 0.5, height: 1))])
    precondition(try! JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(half)) == half)
    // desktops by their windows: each saved desktop takes the live one holding its windows,
    // not the first one on the bar
    func dk(_ id: Int, _ w: Set<CGWindowID>, _ app: String = "F") -> LiveSpace { LiveSpace(id: id, bundle: d, windows: Dictionary(uniqueKeysWithValues: w.map { ($0, app) })) }
    func de(_ w: CGWindowID) -> Entry { Entry(bundleID: d, app: "Biurko", title: "", windows: [SavedWindow(bundleID: "F", app: "F", title: "", window: w, frame: .zero)]) }
    let dp = matchSpaces(current: ["L": [dk(1, [9]), sp(2, "A"), dk(3, [7]), dk(4, [])]], saved: ["L": [de(7), en("A"), de(9)]]).pick["L"]!
    precondition(dp[0] == 3 && dp[2] == 1 && dp[1] == 2)
    // an app that restarted has new window numbers: its desktop is known by the app, not taken for
    // an empty one added at the end; a reused number of another app does not count
    precondition(matchSpaces(current: ["L": [dk(1, [70]), sp(2, "A"), dk(3, [])]], saved: ["L": [de(7), en("A")]]).pick["L"] == [0: 1, 1: 2])
    precondition(matchSpaces(current: ["L": [dk(1, [70]), dk(3, [7], "X")]], saved: ["L": [de(7)]]).pick["L"] == [0: 1])
    // the most shared apps win, whichever comes first
    let fg = Entry(bundleID: d, app: "Biurko", title: "", windows: ["F", "G"].map { SavedWindow(bundleID: $0, app: $0, title: "", window: 7, frame: .zero) })
    let both = LiveSpace(id: 5, bundle: d, windows: [80: "F", 81: "G"])
    precondition(matchSpaces(current: ["L": [both, dk(6, [82])]], saved: ["L": [de(7), fg]]).pick["L"] == [0: 6, 1: 5])
    // equal ones: the first, in saved order, the extra one stays last
    precondition(tl(["L": [dk(1, [80]), dk(2, [81]), dk(3, [82])]], ["L": [de(7), de(8)]]) == ["L": [1, 2, 3]])
    // a saved desktop with nothing to tell it by takes the first free one; one added with "+" at
    // the end is the extra one and stays there, and a second restore moves nothing
    precondition(tl(["L": [dk(1, []), sp(2, "A"), dk(3, [])]], ["L": [de(55), en("A")]]) == ["L": [1, 2, 3]])
    precondition(tl(["L": [dk(1, []), sp(2, "A"), dk(3, [])]], ["L": [en("A"), de(55)]]) == ["L": [2, 1, 3]])
    precondition(tl(["L": [sp(2, "A"), dk(1, []), dk(3, [])]], ["L": [en("A"), de(55)]]) == ["L": [2, 1, 3]])
    // an extra desktop in front goes behind the saved Spaces; a save without desktops keeps them first
    precondition(tl(["L": [dk(3, []), dk(1, [7]), sp(2, "A")]], ["L": [de(7), en("A")]]) == ["L": [1, 2, 3]])
    precondition(tl(["L": [sp(2, "A"), dk(1, []), dk(3, [])]], ["L": [en("A")]]) == ["L": [1, 3, 2]])
    // saved desktop k → live desktop: extras (not in the save) stand last; too few → the last
    let fs = en("A")
    precondition(desktopTargets(saved: [en(d), fs, en(d)], live: [1, 2]) == [1, 2])
    precondition(desktopTargets(saved: [en(d), en(d)], live: [1, 2, 9]) == [1, 2])
    precondition(desktopTargets(saved: [en(d), en(d), en(d)], live: [1, 2]) == [1, 2, 2])
    precondition(desktopTargets(saved: [en(d)], live: []) == [])
    // windows: number first, then title, then app; a weak match leaves the strong one its window
    func sw(_ b: String, _ w: CGWindowID?, _ t: String) -> SavedWindow { SavedWindow(bundleID: b, app: b, title: t, window: w, frame: .zero) }
    func lw(_ b: String, _ w: CGWindowID, _ t: String) -> LiveWindow { LiveWindow(id: w, pid: 1, bundleID: b, app: b, title: t, space: 1, display: "L", bounds: .zero) }
    let pairs = matchWindows(saved: [sw("F", 9, "a"), sw("F", 1, "b"), sw("G", nil, "")],
                             live: [lw("F", 5, "b"), lw("F", 6, "a"), lw("G", 7, ""), lw("F", 1, "x")])
    precondition(pairs.map(\.saved) == [0, 1, 2] && pairs.map(\.live) == [1, 3, 2])
    // default layout: an old file's is the selected one; a deleted one passes to the first
    // layout; a set's first save is its default, a later save into it keeps the default
    let la = NamedLayout(name: "a", layout: [:]), lb = NamedLayout(name: "b", layout: [:])
    var legacySet = LayoutSet(layouts: [la, lb], selected: lb.id); legacySet.fixDefault()
    precondition(legacySet.defaultID == lb.id)
    var gone = LayoutSet(layouts: [la, lb], selected: la.id, defaultID: "deleted"); gone.fixDefault()
    precondition(gone.defaultID == la.id)
    let first = storing([:], in: [:], key: "K")["K"]!
    precondition(first.defaultID == first.selected)
    var unselected = LayoutSet(layouts: [la], selected: "", defaultID: la.id)
    let second = storing([:], in: ["K": unselected], key: "K")["K"]!
    precondition(second.defaultID == la.id && second.selected != la.id)
    unselected.layouts = []; unselected.fixDefault()
    precondition(unselected.defaultID == nil)
    // macOS 27.3: an app moves to desktop 2 only if no window of it belongs elsewhere
    precondition(wholeApp([(1, 2), (2, nil)], to: 2) && !wholeApp([(1, 2), (1, nil)], to: 2) && !wholeApp([(1, 2), (1, 3)], to: 2))
    // monitors changed: the window follows from the old set, a set picked by hand stays
    precondition(follows("old", from: "old") && follows(nil, from: "old") && !follows("other", from: "old"))
    // What's New and the support window: once after an update; a new install gets the guide
    func updated(_ last: String?, known: Bool = true) -> Bool { WhatsNew.updated(current: "0.10.0", last: last, knownUser: known) }
    precondition(updated("0.9.0") && updated(nil))   // nil: updated from a version that did not keep it
    precondition(!updated("0.10.0") && !updated("0.11.0") && !updated(nil, known: false))   // same, older copy, new install
    precondition(WhatsNew.entries.values.allSatisfy { (2...4).contains($0.count) })   // 2–4 items a bubble
    // the window after a macOS update: once per release, never for a SpaceDock installed after it
    let box = UserDefaults(suiteName: "spacedock.selftest")!, now = Date()
    box.removePersistentDomain(forName: "spacedock.selftest")
    func on(_ macOS: String, _ app: String) -> SystemUpdate { SystemUpdate(defaults: box, app: app, system: macOS) }
    on("27.9", "1.0").note(now: now); precondition(!on("27.9", "1.0").shouldOffer("1.1"))   // first launch
    on("27.10", "1.0").note(now: now)   // as numbers: newer than 27.9
    precondition(on("27.10", "1.0").checkInterval(found: false, now: now) == 3600 && on("27.10", "1.0").checkInterval(found: true, now: now) == 86400)
    precondition(on("27.10", "1.0").checkInterval(found: false, now: now.addingTimeInterval(8 * 86400)) == 86400)
    precondition(on("27.10", "1.0").shouldOffer("1.1") && !on("27.10", "1.0").shouldOffer("1.1") && on("27.10", "1.0").shouldOffer("1.2"))
    precondition(!on("27.10", "1.1").shouldOffer("1.3"))   // updated since
    box.removePersistentDomain(forName: "spacedock.selftest")
    // Menu items show save's and restore's shortcuts: key from the stored label, modifiers from Carbon's
    // AdaptiveGrid: as LazyVGrid .adaptive (120 pt, 8 apart): 2 columns from 248 pt, never 0.
precondition(AdaptiveGrid.columns(247, minWidth: 120, spacing: 8) == 1 && AdaptiveGrid.columns(248, minWidth: 120, spacing: 8) == 2)
precondition(AdaptiveGrid.columns(10, minWidth: 120, spacing: 8) == 1 && AdaptiveGrid.columns(1000, minWidth: 124, spacing: 8) == 7 && AdaptiveGrid.columns(.infinity, minWidth: 120, spacing: 8) == 1)
let menuKey = Hotkeys.shortcut(stored: "2 4864 ⌃⇧⌘D")!
    precondition(menuKey.key.character == "d" && menuKey.modifiers == [.control, .shift, .command])
    precondition(Hotkeys.shortcut(stored: "49 4352 ⌃⌘Space")?.key == .space)
    precondition(Hotkeys.shortcut(stored: "122 256 ⌘F1") == nil && Hotkeys.shortcut(stored: "") == nil)
    print("selftest OK")
}

/// Called (off the main thread) after each step of a slow restore: steps done, of `total`
/// (0 = not known up front). The app's red banner counts them.
var restoreStep: (_ done: Int, _ total: Int) -> Void = { _, _ in }

/// `fast` (P8, T43): windows of other Spaces are reached through `axWindow`, so a window
/// leaves full screen without visiting its Space (no Ctrl+arrow scrolling), and the next window
/// goes full screen as soon as the previous Space is on the bar, not after macOS has shown it.
@discardableResult
func restore(fast: Bool = false) -> Bool {
    guard AXIsProcessTrusted() else { print("Brak uprawnienia Dostępność."); return false }
    guard let layout = loadAll()[profileKey()] else { print("Brak zapisanego układu dla tych monitorów."); return false }
    let monitors = Dictionary(uniqueKeysWithValues: activeMonitors().map { ($0.uuid, $0.bounds) })
    let t0 = Date()

    // 0. New Spaces can only be appended, so the Spaces that may stay are the longest start of
    // the saved order that already appears (in order) on the bar. Everything else is redone.
    var keep: [String: Int] = [:]
    var redo = Set<Int>()
    let liveWindows = Set(liveDisplays().flatMap(\.spaces).compactMap(\.windowID))
    for d in liveDisplays() {
        let fs = d.spaces.filter(\.isFullScreen)
        let saved = (layout[d.uuid] ?? []).filter { !$0.isDesktop }
        // Window number where the save has it and the window is still open, else just the app.
        let known = Set(saved.compactMap(\.window)).intersection(liveWindows)
        // App + window number: numbers are reused after a restart, by any app.
        let plan = keepPlan(current: fs.map { s in let b = bundleID(s.pid) ?? "?"; return s.windowID.flatMap { known.contains($0) ? "\(b)#\($0)" : nil } ?? b },
                            saved: saved.map { e in e.window.flatMap { known.contains($0) ? e.key : nil } ?? e.bundleID })
        keep[d.uuid] = plan.keep
        plan.redo.forEach { redo.insert(fs[$0].id) }
    }
    let missing = layout.reduce(0) { $0 + $1.value.filter { !$0.isDesktop }.count - (keep[$1.key] ?? 0) }
    if redo.isEmpty && missing == 0 { print("Już ułożone"); return true }
    print("Zostaje \(keep.values.reduce(0, +)), do przestawienia \(missing)")
    // Out of full screen, then in again; windows outside the save add their steps at the end.
    var step = 0, steps = redo.count + missing
    func tick() { step += 1; restoreStep(step, steps) }

    // 1. Take the out-of-place windows out of full screen. They land on the desktop.
    // A Space that can't be handled is skipped (left as is), never a reason to stop halfway:
    // stopping here would leave windows stranded off full screen.
    var taken: [Taken] = []
    var skipped = Set<Int>()
    while !stopRestore, let s = liveDisplays().flatMap(\.spaces).first(where: { redo.contains($0.id) && !skipped.contains($0.id) }) {
        let found: AXUIElement? = fast
            ? s.pid.flatMap { pid in s.windowID.flatMap { axWindow(pid: pid, id: $0) } }
            : goTo(s.id) ? s.pid.flatMap { pid in axWindows(pid: pid).first { windowID($0) == s.windowID } } : nil
        guard let pid = s.pid, let w = found else {
            print("  ? pomijam przestrzeń \(s.id)"); skipped.insert(s.id); tick(); continue
        }
        let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "?"
        guard setFullScreen(w, false) else {
            print("  ? \(bundleID) nie wyszło z pełnego ekranu, pomijam"); skipped.insert(s.id); tick(); continue
        }
        taken.append(Taken(bundleID: bundleID, title: title(w), window: w, id: windowID(w), pid: pid))
        // AX flips the flag before the Space is gone; wait for the bar to settle.
        waitUntil { !liveDisplays().flatMap(\.spaces).contains { $0.id == s.id } }
        Thread.sleep(forTimeInterval: 0.05)
        print(String(format: "  ↓ %@ %@  (%.1f s)", bundleID, windowLabel(windowID(w)), Date().timeIntervalSince(t0)))
        tick()
    }

    // 2. Full-screen them again in saved order; each new Space goes to the end of the bar.
    func fullScreen(_ t: Taken, on bounds: CGRect?) {
        let ok = enterFullScreen(t, on: bounds)
        print(String(format: "  %@ %@ %@  (%.1f s)", ok ? "↑" : "✗", t.bundleID, windowLabel(t.id), Date().timeIntervalSince(t0)))
        tick()
    }
    for (display, entries) in layout.sorted(by: { $0.key < $1.key }) {
        let bounds = monitors[display]
        if bounds == nil { print("Monitor \(display) niepodłączony, jego okna idą na bieżący ekran") }
        for e in entries.filter({ !$0.isDesktop }).dropFirst(keep[display] ?? 0) where !stopRestore {
            let i = taken.firstIndex { e.window != nil && $0.id == e.window && $0.bundleID == e.bundleID }
                ?? taken.firstIndex { $0.bundleID == e.bundleID && $0.title == e.title }
                ?? taken.firstIndex { $0.bundleID == e.bundleID }
            let t = i.map { taken.remove(at: $0) }
                ?? normalWindow(e.bundleID, title: e.title, excluding: Set(taken.compactMap(\.id)))
            guard let t else { print("  ✗ \(e.app) \(windowLabel(e.window)): brak takiego okna"); tick(); continue }
            fullScreen(t, on: bounds)
        }
    }
    // 3. Full-screen windows that were not in the saved layout go back at the end.
    steps = step + taken.count
    for t in taken where !stopRestore { fullScreen(t, on: nil) }
    if stopRestore { print("Przerwane, okna poza pełnym ekranem zostają na biurku"); return false }
    print(String(format: "Gotowe w %.1f s", Date().timeIntervalSince(t0)))
    return true
}

// MARK: - Main

signal(SIGPIPE, SIG_IGN)   // a dead helper's pipe must fail a write, not kill the app

// Launched from the .app bundle (tools/make-app.sh) without arguments = the window app.
// A first argument starting with "-" is a setting for the app (`open SpaceDock.app --args
// -bannerTest warn`, read through UserDefaults), not a command.
switch CommandLine.arguments.dropFirst().first.flatMap({ $0.hasPrefix("-") ? nil : $0 }) ?? (Bundle.main.bundlePath.hasSuffix(".app") ? "app" : nil) {
case "app": runApp()
case "list": list()
case "spmove": spmoveCommand(Array(CommandLine.arguments.dropFirst(2)))
case "spdestroy": spdestroyCommand(Array(CommandLine.arguments.dropFirst(2)))
case "spcreate": spcreateCommand(Array(CommandLine.arguments.dropFirst(2)))   // test P14
case "restore-windows": if let saved = loadAll()[profileKey()] { restoreDesktopWindows(saved) } else { print("Brak zapisu dla tych monitorów.") }
case "winmove": winmoveCommand(Array(CommandLine.arguments.dropFirst(2)))
case "spgo": spgoCommand(Array(CommandLine.arguments.dropFirst(2)))
case "mcadd": mcaddCommand(Array(CommandLine.arguments.dropFirst(2)))
case "fstest":   // T43: full screen off and on again for one window, without visiting its Space
    let t0 = Date(), arg = CommandLine.arguments.dropFirst(2).first ?? "Fork"
    func shown() -> [Int] { liveDisplays().map(\.current) }
    func at(_ msg: String) { print(String(format: "%5.2f s  %@  pokazane=%@", Date().timeIntervalSince(t0), msg, "\(shown())")) }
    guard let s = liveDisplays().flatMap(\.spaces).first(where: { $0.isFullScreen && (String($0.id) == arg || (bundleID($0.pid) ?? "").localizedCaseInsensitiveContains(arg)) }),
          let pid = s.pid, let id = s.windowID, let w = axWindow(pid: pid, id: id) else { print("nie ma takiej przestrzeni: \(arg)"); exit(1) }
    at("start: przestrzeń \(s.id) \(bundleID(pid) ?? "?"), widoczne=\(axWindows(pid: pid).contains { windowID($0) == id })")
    AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, false as CFBoolean)
    at("ustawione off")
    let gone = waitUntil(timeout: 5) { !liveDisplays().flatMap(\.spaces).contains { $0.id == s.id } }
    at("przestrzeń zniknęła=\(gone), AXFullScreen=\(isFullScreen(w))")
    Thread.sleep(forTimeInterval: 0.3)
    AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, true as CFBoolean)
    at("ustawione on")
    let back = waitUntil(timeout: 5) { liveDisplays().flatMap(\.spaces).contains { $0.windowID == id } }
    at("nowa przestrzeń=\(back), AXFullScreen=\(isFullScreen(w))")
    Thread.sleep(forTimeInterval: 1)
    at("po 1 s")
case "fson":   // T56/T66: full screen on for windows by number, all requests at once, no Space shown first
    let args = CommandLine.arguments.dropFirst(2), on = args.last != "off"   // `fson <id…> off`: leave full screen
    let t0 = Date(), ws: [(CGWindowID, AXUIElement)] = args.compactMap(CGWindowID.init).compactMap { id in
        // The owner from the window list: asking every app over AX stalls on a busy one.
        let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first
        return (info?[kCGWindowOwnerPID as String] as? pid_t).flatMap { axWindow(pid: $0, id: id) }.map { (id, $0) }
    }
    guard !ws.isEmpty else { print("nie ma takich okien"); exit(1) }
    print("pokazane przed: \(liveDisplays().map(\.current))")
    ws.forEach { AXUIElementSetAttributeValue($0.1, "AXFullScreen" as CFString, on as CFBoolean) }
    var pending = Set(ws.map(\.0))
    _ = waitUntil(timeout: 6) {
        let bar = Set(liveDisplays().flatMap(\.spaces).compactMap(\.windowID))
        for id in pending where bar.contains(id) == on {
            pending.remove(id); print(String(format: "  #%d po %.2f s", id, Date().timeIntervalSince(t0)))
        }
        return pending.isEmpty
    }
    print(String(format: "nie weszło: %@, po %.2f s, pokazane po: %@", "\(pending.sorted())", Date().timeIntervalSince(t0), "\(liveDisplays().map(\.current))"))
    // What enterFullScreen waits for: the AX attribute, and macOS showing the new Space.
    if on, let (id, w) = ws.first {
        let ax = waitUntil(timeout: 5) { isFullScreen(w) }
        print(String(format: "  #%d AXFullScreen=%@ po %.2f s", id, ax ? "tak" : "nie", Date().timeIntervalSince(t0)))
        let shown = waitUntil(timeout: 5) { liveDisplays().contains { d in d.spaces.contains { $0.windowID == id && $0.id == d.current } } }
        print(String(format: "  #%d pokazane=%@ po %.2f s", id, shown ? "tak" : "nie", Date().timeIntervalSince(t0)))
    }
case "axwhich":   // debug: role and title of what axWindow returns for every full-screen Space
    for s in liveDisplays().flatMap(\.spaces) where s.isFullScreen {
        guard let pid = s.pid, let id = s.windowID, let w = axWindow(pid: pid, id: id) else { continue }
        print("[\(s.id)] \(bundleID(pid) ?? "?") #\(id): rola=\((attr(w, kAXRoleAttribute) as String?) ?? "?") podrola=\((attr(w, kAXSubroleAttribute) as String?) ?? "?") „\(title(w).prefix(30))”")
    }
case "allwin":   // debug: every window of an app the restore can find (`allwin com.brave.Browser`)
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: CommandLine.arguments.dropFirst(2).first ?? "") {
        for w in axAllWindows(pid: app.processIdentifier) {
            var settable: DarwinBoolean = false
            AXUIElementIsAttributeSettable(w, "AXFullScreen" as CFString, &settable)
            var size = CGSize.zero
            if let v: AXValue = attr(w, kAXSizeAttribute) { AXValueGetValue(v, .cgSize, &size) }
            print("#\(windowID(w) ?? 0) „\(title(w).prefix(40))” pełny=\(isFullScreen(w)) ustawialny=\(settable.boolValue) min=\((attr(w, kAXMinimizedAttribute) as Bool?) ?? false) \(Int(size.width))×\(Int(size.height)) przycisk=\((attr(w, kAXFullScreenButtonAttribute) as AXUIElement?) != nil)")
        }
    }
case "fsprobe":   // read-only: can full screen be toggled on windows of Spaces not shown?
    for s in liveDisplays().flatMap(\.spaces) where s.isFullScreen {
        guard let pid = s.pid, let id = s.windowID, let w = axWindow(pid: pid, id: id) else { print("[\(s.id)] brak elementu AX"); continue }
        var settable: DarwinBoolean = false
        let err = AXUIElementIsAttributeSettable(w, "AXFullScreen" as CFString, &settable)
        let shown = axWindows(pid: pid).contains { windowID($0) == id }
        print("[\(s.id)] \(bundleID(pid) ?? "?") widoczne=\(shown) AXFullScreen=\(isFullScreen(w)) ustawialne=\(settable.boolValue) (\(err.rawValue))")
    }
case "save": try save()
case "restore": withOverlay { restore() }; list()
case "restore-fast": withOverlay { restore(fast: true) }; list()
case "restore-bridge": withOverlay { restoreBridge() }; list()
case "goto": print(goTo(Int(CommandLine.arguments.last ?? "") ?? -1) ? "OK" : "Nie udało się")
case "panel-shot": panelShot(Array(CommandLine.arguments.dropFirst(2)))
case "support-shot": CardWindow.shot(Array(CommandLine.arguments.dropFirst(2)), SupportWindow.show)
case "system-update-shot": CardWindow.shot(Array(CommandLine.arguments.dropFirst(2))) { SystemUpdateWindow.show(system: "27.4", current: "0.6.0", new: "0.6.1") { _ in } }
case "whatsnew-shot": whatsNewShot(Array(CommandLine.arguments.dropFirst(2)))
case "dmg-background": MainActor.assumeIsolated { dmgBackground(Array(CommandLine.arguments.dropFirst(2))) }
case "selftest": selftest()
case "mcdump": mcdump()
case "mcbars": mcbars()
case "mcorder": mcorder()
case "axwin": axwin()
case "mcmove": mcmove(Array(CommandLine.arguments.dropFirst(2))); list()
case "mcdrag":
    let a = CommandLine.arguments.dropFirst(2).compactMap { Int($0) }
    guard a.count >= 2 else { print("Użycie: mcdrag <z> <na> [y] [slow]"); exit(1) }
    mcdrag(a[0], a[1], y: a.count > 2 ? CGFloat(a[2]) : nil, slow: CommandLine.arguments.contains("slow")); list()
case "watch":
    watch(autoSave: CommandLine.arguments.contains("--auto-save"))
case "vhid-serve":
    vhidServe()
case "restore-drag":
    withOverlay { _ = restoreDrag() }; list()
case "vhid-click", "vhid-drag":
    vhidCommand(Array(CommandLine.arguments.dropFirst()))
case "mcclickv":
    mcclickV(CommandLine.arguments.dropFirst(2).compactMap { Int($0) }.first ?? -1); list()
case "mcdragv":
    let a = CommandLine.arguments.dropFirst(2).compactMap { Int($0) }
    guard a.count == 2 else { print("Użycie: mcdragv <z> <na>"); exit(1) }
    mcdragV(a[0], a[1]); list()
case "mcrecord":
    record(seconds: Double(CommandLine.arguments.dropFirst(2).compactMap { Int($0) }.first ?? 10)); list()
case "mcreplay":
    replay(); list()
case "mcclick":
    mcclick(CommandLine.arguments.dropFirst(2).compactMap { Int($0) }.first ?? -1); list()
default: print("Użycie: spaces-layout app | list | save | restore | goto <ID> | mcdump | mcdrag <z> <na>")
}
