import AppKit
import ApplicationServices

// Experiment: reorder Spaces by dragging thumbnails in Mission Control's Spaces bar.
// macOS 27 notes (PaperWM.spoon #173 / PR #174):
// - the Mission Control AX tree lives in the WindowManager process, not the Dock;
// - a synthetic drag is ignored unless down/drag/up share one kCGMouseEventNumber and the
//   pointer actually moves in steps.

/// Opens Mission Control, or closes it when it is open (a toggle, as F3): the Dock's own private
/// notification, at once; `open -a` if it is ever gone. P17.
func openMissionControl() {
    typealias Send = @convention(c) (CFString, Int32) -> Int32
    if let symbol = dlsym(dlopen(nil, RTLD_NOW), "CoreDockSendNotification"),
       unsafeBitCast(symbol, to: Send.self)("com.apple.expose.awake" as CFString, 0) == 0 { return }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-a", "Mission Control"]
    try? p.run()
    p.waitUntilExit()
}

/// Closes Mission Control when it is open. A synthetic Esc did not reach it: it stayed open, and
/// the next `openMissionControl` closed it instead (2026-12-30, P17).
func closeMissionControl() {
    if spacesList() != nil { openMissionControl() }
}

func missionControlRoots() -> [AXUIElement] {
    ["com.apple.WindowManager", "com.apple.dock"].flatMap { id in
        NSRunningApplication.runningApplications(withBundleIdentifier: id).map { AXUIElementCreateApplication($0.processIdentifier) }
    }
}

func children(_ el: AXUIElement) -> [AXUIElement] { attr(el, kAXChildrenAttribute) ?? [] }

func frame(_ el: AXUIElement) -> CGRect? {
    guard let p: AXValue = attr(el, kAXPositionAttribute), let s: AXValue = attr(el, kAXSizeAttribute) else { return nil }
    var origin = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p, .cgPoint, &origin)
    AXValueGetValue(s, .cgSize, &size)
    return CGRect(origin: origin, size: size)
}

func describeAX(_ el: AXUIElement) -> String {
    let role: String = attr(el, kAXRoleAttribute) ?? "?"
    let ident: String = attr(el, kAXIdentifierAttribute) ?? ""
    let t: String = attr(el, kAXTitleAttribute) ?? attr(el, kAXDescriptionAttribute) ?? ""
    let f = frame(el).map { "(\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height)))" } ?? ""
    return "\(role) id=\(ident) '\(t)' \(f)"
}

/// Debug: print the top of the Mission Control AX tree.
func mcdump() {
    openMissionControl()
    Thread.sleep(forTimeInterval: 1)
    func walk(_ el: AXUIElement, _ depth: Int) {
        print(String(repeating: "  ", count: depth) + describeAX(el))
        guard depth < 5 else { return }
        children(el).prefix(30).forEach { walk($0, depth + 1) }
    }
    missionControlRoots().forEach { walk($0, 0) }
    closeMissionControl()
}

func spacesList() -> AXUIElement? {
    func find(_ el: AXUIElement, _ depth: Int) -> AXUIElement? {
        if (attr(el, kAXIdentifierAttribute) as String?) == "mc.spaces.list" { return el }
        guard depth < 8 else { return nil }
        for c in children(el) { if let hit = find(c, depth + 1) { return hit } }
        return nil
    }
    // Not `lazy.compactMap`: it looks twice, and crashed when Mission Control went away in between.
    for root in missionControlRoots() { if let hit = find(root, 0) { return hit } }
    return nil
}

/// Each display's desktops now (Space IDs in bar order).
private func desktopIDs() -> [String: [Int]] {
    Dictionary(liveDisplays().map { ($0.uuid, $0.spaces.filter { !$0.isFullScreen && !$0.isSplitView }.map(\.id)) }, uniquingKeysWith: { a, _ in a })
}

/// Adds desktops straight through SkyLight (P14, 2026-12-15): `SLSBridgedSpaceCreateOperation` with
/// options 0 makes a desktop on a bar, `bridgedMoveSpace` puts it at the end of the display's bar,
/// ~0.1 s, no Mission Control. Each one is checked; one that does not land as a desktop there is
/// destroyed again. What is left is for Mission Control.
private func addDesktopsDirect(_ counts: [String: Int]) -> [String: Int] {
    var left = counts
    for (uuid, n) in counts {
        for _ in 0..<n {
            guard let id = bridgedCreateSpace(options: 0) else { break }
            let end = liveBars()[uuid]?.count ?? 0
            let landed = bridgedMoveSpace(id, toDisplay: uuid, index: end) && waitUntil(timeout: 2) {
                liveDisplays().first { $0.uuid == uuid }?.spaces.contains { $0.id == id && !$0.isFullScreen && !$0.isSplitView } == true
            }
            guard landed else {
                _ = bridgedDestroySpace(id)
                log("  ✗ biurko \(id) nie stanęło na monitorze \(uuid.prefix(4)) (Direct), usunięte")
                break
            }
            log("  + biurko \(id) na monitorze \(uuid.prefix(4)) (Direct)")
            left[uuid]! -= 1
        }
    }
    return left.filter { $0.value > 0 }
}

/// Adds desktops at the end of displays' bars: `counts` = display UUID → how many. First straight
/// through SkyLight (`addDesktopsDirect`); for the rest Mission Control opens for a moment and a "+"
/// of a bar (`mc.spaces.add`) is pressed through Accessibility (no mouse). TODO.md, "Okna na
/// biurkach", Q5. Which "+" belongs to which display is not
/// trusted from its AX frame: on two monitors it added the desktops to the wrong one, again at
/// every restore (2026-12-14, one desktop became five). So the button whose frame sits on the
/// display goes first, and every press is checked: a desktop that appeared on another display is
/// closed again at once and the next "+" is tried. The bars come one after another, 8–20 ms apart
/// (2026-12-31): pressing before the last one is there added the desktop to the other monitor.
/// Mission Control closes right after the last press, before its check: each monitor draws it at its
/// own pace, so 40 ms more showed the bar on one monitor, another or all (2027-01-01, P17).
@discardableResult
func addDesktops(_ counts: [String: Int]) -> Bool {
    let wanted = addDesktopsDirect(counts.filter { $0.value > 0 })
    guard !wanted.isEmpty, AXIsProcessTrusted() else { return wanted.isEmpty }
    log("  Direct nie dodał wszystkich biurek, dodaję w Mission Control")
    var buttons: [AXUIElement] = []
    func find(_ el: AXUIElement, _ depth: Int) {
        if (attr(el, kAXIdentifierAttribute) as String?) == "mc.spaces.add" { buttons.append(el); return }
        guard depth < 8 else { return }
        children(el).forEach { find($0, depth + 1) }
    }
    var lists: [AXUIElement] = []
    let bars = liveDisplays().count
    var closed = true
    defer { if !closed { closeMissionControl() } }
    func show() {
        // Still sliding away after the last press: the toggle would only bring it back.
        if waitUntil(timeout: 2, every: 0.005, { spacesList() == nil }) { openMissionControl() }
        closed = false
        _ = waitUntil(timeout: 2, every: 0.005) {
            buttons = []; missionControlRoots().forEach { find($0, 0) }
            lists = spacesLists()
            return buttons.count >= bars && lists.count >= bars
        }
    }
    show()
    guard !buttons.isEmpty else { log("  ✗ Mission Control: brak przycisku dodawania biurka"); return false }
    let monitors = activeMonitors()
    var ok = true, left = wanted.values.reduce(0, +)
    for (uuid, n) in wanted {
        let bounds = monitors.first { $0.uuid == uuid }?.bounds
        // By its bar's frame, the same place in the tree: every "+" reports the same frame.
        let onIt = { (i: Int) in
            guard lists.count == buttons.count, let bounds, let f = frame(lists[i]) else { return false }
            return bounds.contains(CGPoint(x: f.midX, y: f.midY))
        }
        var added = 0
        candidates: for i in buttons.indices.filter(onIt) + buttons.indices.filter({ !onIt($0) }) {
            while added < n {
                if closed { show() }
                guard buttons.indices.contains(i) else { continue candidates }
                let before = desktopIDs()
                AXUIElementPerformAction(buttons[i], kAXPressAction as CFString)
                if left == 1 { openMissionControl(); closed = true }   // the toggle: closes it
                var grew = false, strays: [(String, Int)] = []
                _ = waitUntil(timeout: 2, every: 0.005) {
                    let now = desktopIDs()
                    grew = (now[uuid]?.count ?? 0) > (before[uuid]?.count ?? 0)
                    strays = now.flatMap { d, ids in d == uuid ? [] : ids.filter { !(before[d] ?? []).contains($0) }.map { (d, $0) } }
                    return grew || !strays.isEmpty
                }
                if grew { added += 1; left -= 1; log("  + biurko na monitorze \(uuid.prefix(4))"); continue }
                for (d, id) in strays {
                    log("  ✗ „+” dodał biurko \(id) na monitorze \(d.prefix(4)) zamiast \(uuid.prefix(4)), zamykam je")
                    if closed { show() }
                    removeDesktopInMissionControl(id)
                    Thread.sleep(forTimeInterval: 0.3)   // the bar settles before the next "+"
                }
                continue candidates   // this "+" is another display's (or does nothing): the next one
            }
            break
        }
        left -= n - added   // given up, the next display's last press is still the last
        if added < n { log("  ✗ nie udało się dodać biurka na monitorze \(uuid.prefix(4))"); ok = false }
    }
    return ok
}

/// Why desktop `id` can't be closed (nil: it can): not a desktop on the bar, its display's last
/// one (macOS keeps one), or windows on it, minimized ones too (they would drop next door).
func desktopClosable(_ id: Int) -> String? {
    let displays = liveDisplays()
    guard let d = displays.first(where: { $0.spaces.contains { $0.id == id } }),
          let sp = d.spaces.first(where: { $0.id == id }), !sp.isFullScreen, !sp.isSplitView else { return "to nie biurko na pasku" }
    if d.spaces.filter({ !$0.isFullScreen && !$0.isSplitView }).count < 2 { return "ostatnie biurko monitora" }
    if liveDesktopWindows(displays, titles: false, minimized: .include).contains(where: { $0.space == id }) { return "ma okna (także zminimalizowane)" }
    return nil
}

/// Closes desktop `id`: at once through SkyLight (`bridgedDestroySpace`, P13: 0.09 s, no Mission
/// Control); if that fails, in Mission Control for a moment (`removeDesktopInMissionControl`).
@discardableResult
func removeDesktop(_ id: Int) -> Bool {
    guard AXIsProcessTrusted(), desktopClosable(id) == nil else { return false }   // no Mission Control for a refusal
    if bridgedDestroySpace(id), waitUntil(timeout: 2, { !liveBars().values.contains { $0.contains(id) } }) {
        log("  − biurko \(id) zamknięte (Direct)"); return true
    }
    log("  Direct nie zamknął biurka \(id), zamykam w Mission Control")
    if waitUntil(timeout: 2, every: 0.005, { spacesList() == nil }) { openMissionControl() }
    return removeDesktopInMissionControl(id, closing: true)
}

/// Closes empty desktop `id` in an open Mission Control: its thumbnail gets `AXRemoveDesktop` (the
/// thumbnail's ✕; docs/experiments.md, T18). Only an empty desktop (windows on it would drop onto
/// the desktop next to it) and never a display's last one (macOS keeps one). Its bar is the one
/// with as many thumbnails as that display has Spaces, not the one its AX frame points at (see
/// `addDesktops`); two bars of the same length: the frame decides, still unsure: nothing happens.
/// Only once every bar is there in full, or another monitor's could pass for it. `closing`: Mission
/// Control closes too, right after the action (see `addDesktops`).
@discardableResult
func removeDesktopInMissionControl(_ id: Int, closing: Bool = false) -> Bool {
    var open = closing
    defer { if open { closeMissionControl() } }
    if let why = desktopClosable(id) { log("  ✗ biurka \(id) nie zamykam: \(why)"); return false }
    guard let d = liveDisplays().first(where: { $0.spaces.contains { $0.id == id } }),
          let i = d.spaces.firstIndex(where: { $0.id == id }) else { return false }
    let monitors = activeMonitors()
    let bounds = monitors.first { $0.uuid == d.uuid }?.bounds
    let lengths = liveDisplays().map(\.spaces.count).sorted()
    var thumb: AXUIElement?
    let found = waitUntil(timeout: 2, every: 0.005) {
        let bars = spacesLists().map { list in (list, children(list).compactMap { el in frame(el).map { (el, $0.minX) } }.sorted { $0.1 < $1.1 }.map(\.0)) }
        guard bars.map(\.1.count).sorted() == lengths else { return false }
        var fits = bars.filter { $0.1.count == d.spaces.count }
        if fits.count > 1 {
            fits = fits.filter { b in frame(b.0).map { f in bounds?.contains(CGPoint(x: f.midX, y: f.midY)) == true } ?? false }
        }
        guard fits.count == 1 else { return false }
        thumb = fits[0].1[i]
        return true
    }
    guard found, let thumb else { log("  ✗ nie wiem, która miniaturka to biurko \(id): nie zamykam"); return false }
    AXUIElementPerformAction(thumb, "AXRemoveDesktop" as CFString)
    if closing { openMissionControl(); open = false }   // the toggle: closes it
    let gone = waitUntil(timeout: 2, every: 0.005) { !liveBars().values.contains { $0.contains(id) } }
    log("  \(gone ? "−" : "✗") biurko \(id) zamknięte na monitorze \(d.uuid.prefix(4))")
    return gone
}

/// Missing desktops taken first from other displays: an empty desktop beyond what the save keeps on
/// its display moves over (Direct, ~0.1 s, no Mission Control). Restore used to add a new one even
/// with spare empty desktops on the other monitor (2026-12-14). A display never gives its last
/// desktop. Returns what is still missing, for `addDesktops`.
func borrowDesktops(_ missing: [String: Int], saved: Layout) -> [String: Int] {
    let displays = liveDisplays()
    let used = Set(liveDesktopWindows(displays, titles: false, minimized: .include).map(\.space))
    var spare: [(display: String, id: Int)] = displays.flatMap { d -> [(display: String, id: Int)] in
        let desks = d.spaces.filter { !$0.isFullScreen && !$0.isSplitView }
        let extra = desks.count - max((saved[d.uuid] ?? []).filter(\.isDesktop).count, 1)
        guard extra > 0, missing[d.uuid] == nil else { return [] }
        return desks.filter { !used.contains($0.id) }.suffix(extra).map { (d.uuid, $0.id) }   // the last empty ones
    }
    var left = missing
    for (d, n) in missing {
        for _ in 0..<n {
            guard !spare.isEmpty else { break }
            let s = spare.removeFirst()
            let end = liveBars()[d]?.count ?? 0
            let ok = bridgedMoveSpace(s.id, toDisplay: d, index: end) && waitUntil(timeout: 2) { liveBars()[d]?.contains(s.id) == true }
            log("  \(ok ? "⇢" : "✗") puste biurko \(s.id) z monitora \(s.display.prefix(4)) → monitor \(d.prefix(4))")
            if ok { left[d]! -= 1 }
        }
    }
    return left.filter { $0.value > 0 }
}

/// Saved desktops a display lacks now (macOS drops a display's first desktop when it goes away).
func missingDesktops(_ saved: Layout) -> [String: Int] {
    Dictionary(uniqueKeysWithValues: liveDisplays().compactMap { d -> (String, Int)? in
        let want = (saved[d.uuid] ?? []).filter(\.isDesktop).count
        let have = d.spaces.filter { !$0.isFullScreen && !$0.isSplitView }.count
        return want > have ? (d.uuid, want - have) : nil
    })
}

/// `mcadd <display prefix | .> [n]`: test, n desktops (1) at the end of that display's bar.
func mcaddCommand(_ args: [String]) {
    let displays = liveDisplays()
    guard let d = args.first == "." || args.isEmpty ? displays.first : displays.first(where: { $0.uuid.hasPrefix(args[0]) }) else { print("mcadd <monitor|.> [n]"); return }
    let n = args.dropFirst().first.flatMap(Int.init) ?? 1
    let t0 = Date()
    print("wynik: \(addDesktops([d.uuid: n]))", String(format: "(%.1f s)", Date().timeIntervalSince(t0)))
}

/// Every Spaces bar in Mission Control (one per display with "Displays have separate Spaces").
func spacesLists() -> [AXUIElement] {
    var out: [AXUIElement] = []
    func find(_ el: AXUIElement, _ depth: Int) {
        if (attr(el, kAXIdentifierAttribute) as String?) == "mc.spaces.list" { out.append(el); return }
        guard depth < 8 else { return }
        children(el).forEach { find($0, depth + 1) }
    }
    missionControlRoots().forEach { find($0, 0) }
    return out
}

/// Debug: every Spaces bar with its thumbnails, hovering over each display in turn
/// (a bar expands only under the cursor).
func mcbars() {
    // `mcbars <display prefix>`: Mission Control opened from that display, cursor over its bar,
    // AX thumbnail positions printed every 2 s for 12 s (time to take a screenshot to compare).
    guard let mouse = MouseHelper() else { return }
    defer { mouse.quit() }
    guard mouse.waitReady() else { return }
    let m = activeMonitors().first { $0.uuid.hasPrefix(CommandLine.arguments.dropFirst(2).first ?? "-") } ?? activeMonitors()[0]
    mouse.send("move \(m.bounds.midX) \(m.bounds.midY)")   // Mission Control takes input only on this display
    openMissionControl()
    guard waitUntil(timeout: 2, { !spacesLists().isEmpty }) else { print("Mission Control się nie otworzył"); return }
    mouse.send("move \(m.bounds.midX) \(m.bounds.minY + 20)")
    let t0 = Date()
    for wait in stride(from: 0.5, through: 12.5, by: 2.0) {
        Thread.sleep(forTimeInterval: max(0, wait - Date().timeIntervalSince(t0)))
        let bars = spacesLists().map { l -> String in
            let f = frame(l) ?? .zero
            let xs = children(l).compactMap(frame).map { "\(Int($0.minX))" }.joined(separator: ",")
            return "[x\(Int(f.minX)) y\(Int(f.minY)) h\(Int(f.height)): \(xs)]"
        }.joined(separator: " ")
        print(String(format: "+%.1fs ", wait) + bars)
    }
    openMissionControl()
}

/// Thumbnails of the Spaces bar (first display), left to right.
func spaceThumbnails() -> [AXUIElement] {
    guard let list = spacesList() else { return [] }
    return children(list).sorted { (frame($0)?.minX ?? 0) < (frame($1)?.minX ?? 0) }
}

// OpenJDK's Robot (and PaperWM) start above the real HID counters at 32000.
private var mouseEventNumber: Int64 = 32000 + Int64(Date().timeIntervalSince1970) % 10000

/// Hammerspoon (whose drags PaperWM uses on macOS 27) posts to the session tap with a nil
/// source and sleeps 1 ms after each post. `hid` in the arguments switches back for comparison.
let mouseTap: CGEventTapLocation = CommandLine.arguments.contains("hid") ? .cghidEventTap : .cgSessionEventTap

// macOS 27 checks synthetic input for an attached IOHIDEvent, the record real hardware
// events carry (Mac Mouse Fix f92d2d53a, MouseDragFix DockSwipe.swift do this for gestures).
// Experiment: attach a Pointer event with a child Button event to every mouse event.
// Enabled with `hidev` in the arguments.
private enum HID {
    typealias Create = @convention(c) (CFAllocator?, UInt32, UInt64, UInt32) -> Unmanaged<CFTypeRef>?
    typealias SetInt = @convention(c) (CFTypeRef, UInt32, Int) -> Void
    typealias SetDouble = @convention(c) (CFTypeRef, UInt32, Double) -> Void
    typealias Append = @convention(c) (CFTypeRef, CFTypeRef, UInt32) -> Void
    typealias Attach = @convention(c) (CGEvent, CFTypeRef) -> Void

    static func sym<T>(_ lib: String, _ name: String, _: T.Type) -> T? {
        guard let h = dlopen(lib, RTLD_LAZY), let p = dlsym(h, name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }
    static let iokit = "/System/Library/Frameworks/IOKit.framework/IOKit"
    static let create = sym(iokit, "IOHIDEventCreate", Create.self)
    static let setInt = sym(iokit, "IOHIDEventSetIntegerValue", SetInt.self)
    static let setDouble = sym(iokit, "IOHIDEventSetDoubleValue", SetDouble.self)
    static let append = sym(iokit, "IOHIDEventAppendEvent", Append.self)
    static let attach = sym("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLEventSetIOHIDEvent", Attach.self)

    // IOHIDEventTypes.h: field = type << 16 | index
    static let pointer: UInt32 = 17, button: UInt32 = 2
    static func field(_ type: UInt32, _ i: UInt32) -> UInt32 { type << 16 | i }

    static func attachMouse(to e: CGEvent, pressed: Bool, dx: Double, dy: Double) {
        guard let create, let setInt, let setDouble, let append, let attach else { return }
        let ts = mach_absolute_time()
        guard let ev = create(nil, pointer, ts, 0)?.takeRetainedValue() else { return }
        setDouble(ev, field(pointer, 0), dx)                // PointerX (relative)
        setDouble(ev, field(pointer, 1), dy)                // PointerY
        setInt(ev, field(pointer, 3), pressed ? 1 : 0)      // PointerButtonMask
        if let b = create(nil, button, ts, 0)?.takeRetainedValue() {
            setInt(b, field(button, 0), pressed ? 1 : 0)    // ButtonMask
            setDouble(b, field(button, 1), pressed ? 1 : 0) // ButtonPressure
            setInt(b, field(button, 2), 1)                  // ButtonNumber
            setInt(b, field(button, 3), 1)                  // ButtonClickCount
            setInt(b, field(button, 4), pressed ? 1 : 0)    // ButtonState
            append(ev, b, 0)
        }
        attach(e, ev)
    }
}
let attachHID = CommandLine.arguments.contains("hidev")

/// One mouse event of a left-button gesture; all events of a gesture share `number`.
private func postMouse(_ type: CGEventType, _ p: CGPoint, number: Int64?, dx: Int64 = 0, dy: Int64 = 0) {
    guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
    e.flags = []
    if let number {
        e.setIntegerValueField(.mouseEventNumber, value: number)
        e.setIntegerValueField(.mouseEventClickState, value: 1)
        e.setIntegerValueField(.mouseEventDeltaX, value: dx)
        e.setIntegerValueField(.mouseEventDeltaY, value: dy)
        e.setDoubleValueField(.mouseEventPressure, value: type == .leftMouseUp ? 0 : 1) // real presses carry it
    }
    if attachHID {
        HID.attachMouse(to: e, pressed: type == .leftMouseDown || type == .leftMouseDragged, dx: Double(dx), dy: Double(dy))
    }
    e.post(tap: mouseTap)
    usleep(1000)
}

private func nextNumber() -> Int64 { mouseEventNumber += 1; return mouseEventNumber }

func click(at p: CGPoint) {
    let n = nextNumber()
    postMouse(.mouseMoved, p, number: nil); Thread.sleep(forTimeInterval: 0.05)
    postMouse(.leftMouseDown, p, number: n); Thread.sleep(forTimeInterval: 0.08)
    postMouse(.leftMouseUp, p, number: n)
}

/// Default mirrors PaperWM's macOS 27 drag (mission_control.lua `mouseDrag`): an 8 px nudge
/// right after mouse-down, then ~100 px steps 10 ms apart. `slow` imitates a hand instead:
/// a short hold, 10 px steps at ~60 Hz and a pause before release.
func drag(from: CGPoint, to: CGPoint, slow: Bool = false) {
    let n = nextNumber()
    let vx = to.x - from.x, vy = to.y - from.y
    let distance = (vx * vx + vy * vy).squareRoot()
    guard distance > 8 else { return }
    let stepLength: CGFloat = slow ? 10 : 100
    let pause = slow ? 0.016 : 0.01

    postMouse(.mouseMoved, from, number: nil); Thread.sleep(forTimeInterval: pause)
    postMouse(.leftMouseDown, from, number: n); Thread.sleep(forTimeInterval: slow ? 0.25 : pause)
    var previous = from
    func step(_ p: CGPoint) {
        postMouse(.leftMouseDragged, p, number: n, dx: Int64(p.x.rounded(.down) - previous.x.rounded(.down)),
                  dy: Int64(p.y.rounded(.down) - previous.y.rounded(.down)))
        previous = p
        Thread.sleep(forTimeInterval: pause)
    }
    let first = CGPoint(x: from.x + vx * 8 / distance, y: from.y + vy * 8 / distance)
    step(first)
    let steps = max(Int(((distance - 8) / stepLength).rounded(.up)), 1)
    for i in 1...steps {
        let k = CGFloat(i) / CGFloat(steps)
        step(CGPoint(x: first.x + (to.x - first.x) * k, y: first.y + (to.y - first.y) * k))
    }
    Thread.sleep(forTimeInterval: slow ? 0.3 : pause)
    postMouse(.leftMouseUp, to, number: n)
}

/// Test: drag Spaces-bar thumbnail `from` onto the slot of thumbnail `to` (1-based, like `list`).
/// The thumbnails' AX frames report a Y below where they are drawn, so the drag row comes from
/// the Spaces-bar list itself; `y` overrides it for calibration.
/// Test: a plain synthetic click on thumbnail `n` should switch to that Space and close Mission Control.
func mcclick(_ n: Int) {
    openMissionControl()
    guard waitUntil(timeout: 2, { !spaceThumbnails().isEmpty }) else { print("Brak paska"); closeMissionControl(); return }
    Thread.sleep(forTimeInterval: 0.3)
    postMouse(.mouseMoved, CGPoint(x: 756, y: 20), number: nil)
    Thread.sleep(forTimeInterval: 0.6)
    let thumbs = spaceThumbnails()
    guard thumbs.indices.contains(n - 1), let f = frame(thumbs[n - 1]), let bar = spacesList().flatMap(frame) else {
        print("Złe numery"); closeMissionControl(); return
    }
    print("Klikam \(n) w (\(Int(f.midX)), \(Int(bar.midY)))")
    click(at: CGPoint(x: f.midX, y: bar.midY))
    Thread.sleep(forTimeInterval: 1)
    if spacesList() != nil { print("Mission Control dalej otwarte, klik zignorowany"); closeMissionControl() }
}

func mcdrag(_ from: Int, _ to: Int, y: CGFloat? = nil, slow: Bool = false) {
    let t0 = Date()
    openMissionControl()
    guard waitUntil(timeout: 2, { !spaceThumbnails().isEmpty }) else {
        print("Nie widzę paska przestrzeni w Mission Control (sprawdź mcdump)"); closeMissionControl(); return
    }
    Thread.sleep(forTimeInterval: 0.3) // opening animation
    // The bar shows only names until the pointer is over it; hover so the thumbnails expand,
    // then read their frames (the collapsed frames overlap and are useless as drag targets).
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 756, y: 20), mouseButton: .left)?
        .post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.6)
    let thumbs = spaceThumbnails()
    print("Miniaturek: \(thumbs.count)")
    thumbs.enumerated().forEach { print("  \($0.offset + 1). \(describeAX($0.element))") }
    guard thumbs.indices.contains(from - 1), thumbs.indices.contains(to - 1),
          let a = frame(thumbs[from - 1]), let b = frame(thumbs[to - 1]) else {
        print("Złe numery albo brak ramek"); closeMissionControl(); return
    }
    let bar = spacesList().flatMap(frame)
    print("Pasek: \(bar.map { "\($0)" } ?? "?")")
    let row = y ?? bar?.midY ?? a.midY
    print("Przeciągam na wysokości y=\(Int(row))")
    drag(from: CGPoint(x: a.midX, y: row), to: CGPoint(x: b.midX, y: row), slow: slow)
    Thread.sleep(forTimeInterval: 0.4)
    closeMissionControl()
    Thread.sleep(forTimeInterval: 0.5)
    print(String(format: "Gotowe w %.1f s", Date().timeIntervalSince(t0)))
}

/// Debug: `axwin`, the running SpaceDock window's top AX elements with frames (to check the
/// layout without a screenshot).
func axwin() {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.wiciow.spacedock")
            .first(where: { $0.processIdentifier != getpid() }) else { print("SpaceDock nie działa"); return }
    func walk(_ el: AXUIElement, _ depth: Int) {
        print(String(repeating: "  ", count: depth) + describeAX(el))
        guard depth < 4 else { return }
        children(el).prefix(12).forEach { walk($0, depth + 1) }
    }
    for w in axWindows(pid: app.processIdentifier) {
        if let close: AXUIElement = attr(w, kAXCloseButtonAttribute) { print("zamknij: " + describeAX(close)) }
        walk(w, 0)
    }
}


/// Debug: `mcorder`, Space order as Mission Control shows it (thumbnail AX identifiers, left to
/// right per bar), to compare with SkyLight after a WMBridge move. No mouse needed.
func mcorder() {
    openMissionControl()
    guard waitUntil(timeout: 2, { !spacesLists().isEmpty }) else { print("Mission Control się nie otworzył"); return }
    Thread.sleep(forTimeInterval: 0.6)
    for l in spacesLists() {
        let items = children(l).sorted { (frame($0)?.minX ?? 0) < (frame($1)?.minX ?? 0) }
        print("MC: " + items.map { el -> String in
            let id: String = attr(el, kAXIdentifierAttribute) ?? "?"
            let name: String = attr(el, kAXTitleAttribute) ?? attr(el, kAXDescriptionAttribute) ?? ""
            return "\(id.split(separator: ".").last ?? "?")(\(name.prefix(12)))"
        }.joined(separator: " "))
    }
    openMissionControl()
}
