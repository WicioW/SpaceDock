import SwiftUI
import AppKit

// Hidden alternative look of the window ("R", docs/design-handoff.md): black control panel with
// neon frames. Unlocked by the shuttle easter egg, fed by the same Model as the normal look.
// One monitor at a time: tiles, connection field and ribbon show the picked monitor; status,
// ratio, banner and deviation bar the whole set.

/// How strong the band sweeping down the panel is at its brightest (PanelSweep). Barely there.
let panelSweepOpacity: CGFloat = 0.1
/// How strong the still grid behind the panel is (PanelGrid): lines every 24 pt, lines every 96 pt.
let panelGridFine = 0.04, panelGridCoarse = 0.07
/// The neon glow under the big elements and the lines: a blurred copy in the element's own color,
/// a tight one and a wide one (blur in pt, strength 0…1). Three strengths: strong for the set's
/// number and mark; mid for the set's name, the connection field and the ribbon; soft for the
/// status text.
struct PanelNeon { let tight: CGFloat, tightOpacity: Double, wide: CGFloat, wideOpacity: Double }
let panelGlowStrong = PanelNeon(tight: 2.5, tightOpacity: 1, wide: 8, wideOpacity: 0.6)
let panelGlowMid = PanelNeon(tight: 2, tightOpacity: 0.8, wide: 6, wideOpacity: 0.42)
let panelGlowSoft = PanelNeon(tight: 1.6, tightOpacity: 0.6, wide: 5, wideOpacity: 0.28)
/// How dark the horizontal lines on every filled field are (PanelScanned).
let panelScanOpacity = 0.1

enum PanelKey {
    static let unlocked = "panelUnlocked", on = "panelOn", theme = "panelTheme"
}

struct PanelTheme {
    let s, k, t, e, w: Color   // frames/save, match/now, captions, error, excess

    static func number(_ n: Int) -> PanelTheme {
        let hex = { (v: UInt32) in Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255) }
        switch n {
        case 2: return PanelTheme(s: hex(0xFF3FB4), k: hex(0x3FF0FF), t: hex(0xD6F7FF), e: hex(0xFF4A1C), w: hex(0xFFD60A))
        case 3: return PanelTheme(s: hex(0xFF2A2A), k: hex(0x5CF0B0), t: hex(0xFF8A1E), e: hex(0xFFFFFF), w: hex(0x4DA6FF))   // excess blue: yellow sat too close to the orange captions
        default: return PanelTheme(s: hex(0x9B6CFF), k: hex(0xB4FF39), t: hex(0xD9C9FF), e: hex(0xFF3B30), w: hex(0xFFD60A))
        }
    }
}

/// The design's fonts: Orbitron (numbers), Chakra Petch (labels), JetBrains Mono (data), shipped
/// in the app's Resources/Fonts (assets/fonts, OFL) and registered for this process only, nothing
/// is installed on the Mac. Outside the bundle (swift run) or if that fails: system fonts.
enum PanelFont {
    private static let shipped: Bool = {
        let files = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for url in files { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        return !files.isEmpty
    }()
    private static func has(_ family: String) -> Bool { _ = shipped; return NSFontManager.shared.availableFontFamilies.contains(family) }
    private static let orbitron = has("Orbitron"), chakra = has("Chakra Petch"), jetbrains = has("JetBrains Mono")

    // By face name: asking a family for a weight does not always pick the right face
    // (Orbitron's "black" came back as ExtraBold).
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        orbitron ? .custom(weight == .bold ? "Orbitron-Bold" : "Orbitron-Black", fixedSize: size) : .system(size: size, weight: weight).width(.expanded)
    }
    static func ui(_ size: CGFloat = 13, _ weight: Font.Weight = .semibold) -> Font {
        chakra ? .custom(weight == .bold ? "ChakraPetch-Bold" : weight == .medium ? "ChakraPetch-Medium" : "ChakraPetch-SemiBold", fixedSize: size)
            : .system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat = 11, _ weight: Font.Weight = .regular) -> Font {
        jetbrains ? .custom(weight == .medium ? "JetBrainsMono-Medium" : "JetBrainsMono-Regular", fixedSize: size)
            : .system(size: size, weight: weight, design: .monospaced)
    }
    static func kanji(_ size: CGFloat) -> Font { .custom("Hiragino Mincho ProN", fixedSize: size).weight(.heavy) }
    /// A big mark: two Japanese characters, or in Chinese an English word in the numbers' font,
    /// small enough for the same two-character field (it still shrinks to fit).
    static func mark(_ size: CGFloat) -> Font { panelChinese ? display(size * 0.42, .black) : kanji(size) }
    static func nsUI(_ size: CGFloat) -> NSFont {   // bold, for text drawn on a layer
        (chakra ? NSFont(name: "ChakraPetch-Bold", size: size) : nil) ?? .systemFont(ofSize: size, weight: .bold)
    }
    static func nsMono(_ size: CGFloat) -> NSFont {
        (jetbrains ? NSFont(name: "JetBrainsMono-Regular", size: size) : nil) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
    static func outline(_ size: CGFloat) -> NSFont {
        (orbitron ? NSFont(name: "Orbitron-Black", size: size) : nil) ?? .systemFont(ofSize: size, weight: .black)
    }
}

/// Localized like the rest of the app (the Polish text is the key), in the panel's capitals.
private func U(_ key: String.LocalizationValue) -> String { String(localized: key).uppercased() }

private func frac(_ x: Double) -> Double { x - x.rounded(.down) }

/// The panel's Japanese marks are decoration next to the label in the app's language. In Chinese
/// the label is already the same characters, so an English word stands there instead.
private let panelChinese = Bundle.main.preferredLocalizations.first?.hasPrefix("zh") ?? false
private let panelMarks = ["配置": "LAYOUT", "接続中": "ONLINE", "保存": "SAVE", "復元": "RESTORE", "相違": "DIFF", "一致": "MATCH",
                          "未保存": "UNSAVED", "未起動": "NOT OPEN", "画面": "SCREEN", "一致率": "RATIO", "手動": "MANUAL", "自動": "AUTO",
                          "設定": "SETTINGS", "方式": "METHOD", "言語": "LANGUAGE", "起動": "LOGIN", "監視": "WATCH", "偏差": "DEVIATION",
                          "切替": "SWITCH", "配置中": "BUSY", "操作禁止": "HANDS OFF",
                          "閲覧": "PREVIEW", "現": "NOW", "新規": "NEW", "初回": "FIRST", "削除": "DELETE", "改名": "RENAME",
                          "外": "OTHER", "残": "LEAVE", "隠": "HIDE", "鍵": "KEYS", "系": "SYSTEM", "支援": "SUPPORT", "窓": "WINDOWS",
                          "外観": "LOOK", "更新": "UPDATES"]
private func J(_ mark: String) -> String { panelChinese ? panelMarks[mark] ?? mark : mark }

/// The restore banner in the panel look (design RV-C, docs/design-handoff-layouts.md): a console
/// line in a black field with corner marks, a blinking cursor; the warning (a slow method, hands
/// off) adds a red strip with a scrolling "don't touch" line. Still with Reduce motion.
struct PanelRestoreBanner: View {
    let warning: Bool
    let info: BannerInfo?
    @AppStorage(PanelKey.theme) private var themeNumber = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let th = PanelTheme.number(themeNumber)
        let problems = info?.problems   // the result after a restore: not all of it landed
        let role = warning || problems != nil ? th.e : th.k
        let name = info?.name.map { $0.uppercased() }
        let mark = problems != nil ? J("偏差") : warning ? J("配置中") : J(info?.switched == true ? "切替" : "復元")
        let line = problems != nil ? U("Nie wszystko się ułożyło")
            : warning ? (name.map { U("Układam przestrzenie… „\($0)”") } ?? U("Układam przestrzenie…"))
            : info?.switched == true ? U("Zmieniono układ na „\(name ?? U("Bez nazwy"))”") : U("Przywrócono układ „\(name ?? U("Bez nazwy"))”")
        let tape = J("操作禁止") + " · " + U("Nie ruszaj myszy ani klawiatury") + " · " + U("potrwa kilka sekund") + " · "
        VStack(alignment: .leading, spacing: 0) {
            (Text(verbatim: "SPACEDOCK // ").font(PanelFont.mono(10))
                + Text(verbatim: mark).font(panelChinese ? PanelFont.mono(10) : .custom("Hiragino Mincho ProN", fixedSize: 10)))
                .tracking(0.8).foregroundStyle(th.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) {
                    if warning { Text(verbatim: "[ESC] " + U("Przerwij")).font(PanelFont.mono(10, .medium)).tracking(0.8).foregroundStyle(th.e) }
                }
                .padding(.bottom, 5)
            HStack(spacing: 8) {
                Text(verbatim: ">")
                Text(verbatim: line).lineLimit(1).truncationMode(.tail)
                // Only the cursor follows a clock, one that wakes twice per 1.2 s.
                TimelineView(.periodic(from: .distantPast, by: 0.6)) { t in
                    Rectangle().fill(role).frame(width: 8, height: 15)
                        .opacity(reduceMotion || Int((t.date.timeIntervalSinceReferenceDate / 0.6).rounded()) % 2 == 0 ? 1 : 0)
                }
            }
            .font(PanelFont.ui(warning ? 15 : 16, .bold)).tracking(0.64).foregroundStyle(role)
            if let problems {
                HStack(spacing: 8) {
                    Text(verbatim: ">")
                    Text(verbatim: U("Różnice: \(problems) · szczegóły w oknie SpaceDock")).lineLimit(1)
                }
                .font(PanelFont.mono(11)).foregroundStyle(th.t)
                .padding(.top, 4)
            } else if !warning, info?.opening == true {
                HStack(spacing: 8) {
                    Text(verbatim: ">")
                    Text(verbatim: (panelChinese ? "OPEN" : "起動") + " " + U("otwieram brakujące apki") + "…").lineLimit(1)
                }
                .font(PanelFont.mono(11)).foregroundStyle(th.t)
                .padding(.top, 4)
            }
            if warning {
                PanelLayers(key: "\(tape)|\(reduceMotion)") { layer, size in
                    // One copy of the line slides left per 9 s; enough copies cover the strip.
                    let attributes: [NSAttributedString.Key: Any] = [.font: PanelFont.nsUI(11), .kern: 0.66, .foregroundColor: NSColor.black]
                    let unitW = NSAttributedString(string: tape, attributes: attributes).size().width
                    let text = NSAttributedString(string: String(repeating: tape, count: Int(size.width / max(unitW, 1)) + 2), attributes: attributes)
                    let strip = CATextLayer()
                    strip.string = text
                    strip.frame = CGRect(x: 0, y: (size.height - text.size().height) / 2, width: text.size().width.rounded(.up), height: text.size().height.rounded(.up))
                    layer.addSublayer(strip)
                    if !reduceMotion { strip.add(panelLoop("transform.translation.x", from: 0, to: -unitW, 9), forKey: "run") }
                }
                .background(PanelScanned(color: th.e))
                .frame(height: 18)
                .padding(.top, 7)
                .padding(.horizontal, -13)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: 440, height: 76, alignment: .leading)
        .background(Color.black)
        .overlay(Canvas { c, size in
            // Corner marks, 12 × 12 pt, 2 pt lines inside the edge.
            let w = size.width, h = size.height, a: CGFloat = 12, i: CGFloat = 1
            var p = Path()
            p.addLines([CGPoint(x: i, y: a), CGPoint(x: i, y: i), CGPoint(x: a, y: i)])
            p.addLines([CGPoint(x: w - a, y: i), CGPoint(x: w - i, y: i), CGPoint(x: w - i, y: a)])
            p.addLines([CGPoint(x: i, y: h - a), CGPoint(x: i, y: h - i), CGPoint(x: a, y: h - i)])
            p.addLines([CGPoint(x: w - a, y: h - i), CGPoint(x: w - i, y: h - i), CGPoint(x: w - i, y: h - a)])
            c.stroke(p, with: .color(role), lineWidth: 2)
        })
    }
}

// MARK: - Data

/// `moved`: saved and on the bar, but at another place among the saved Spaces than in the save.
enum SpaceState { case ok, moved, unsaved, missing, noFullScreen }

/// A window on a desktop tile (TODO.md, Q11/Q12): in place, on another desktop or display, more
/// than 5 % of the screen off its saved place or size, not there (app closed or window gone),
/// or open there but not in the save, or a guest: a saved window of another desktop standing
/// here (shown on both desktops, counted once, on its own).
enum WindowState {
    case ok, elsewhere, moved, missing, unsaved, guest

    /// Worst first: what a desktop's plaque and count show (design WH, 2026-11-30).
    static let worstFirst: [WindowState] = [.missing, .elsewhere, .moved, .guest, .unsaved, .ok]
    /// The neon look's mark for the state (none when it is fine).
    var sign: String {
        switch self {
        case .ok: ""
        case .moved: J("移")
        case .elsewhere: J("他")
        case .unsaved: J("新")
        case .guest: J("客")
        case .missing: J("欠")
        }
    }
}

struct WindowTile {
    let window: SavedWindow   // saved one, or for an unsaved window its place now
    var state: WindowState
    /// A moved window's place now (its saved place is `window.frame`).
    var now: CGRect? = nil
    /// The other desktop: where an elsewhere window stands now, where a guest is saved. `desk`
    /// is its place on that display's bar, `monitor` that display's number in the set (1 = left),
    /// nil when it is the tile's own display.
    var other: (desk: Int, monitor: Int?)? = nil
    /// Minimized, or its app hidden: still on its desktop (macOS 27), drawn dashed and dimmed at its
    /// last place; not a difference from the save (2026-12-14).
    var minimized = false
    /// Counts as "the layout differs": an unsaved window does not (new windows come and go).
    var differs: Bool { state == .elsewhere || state == .moved || state == .missing }
}

struct PanelTile {
    var index: Int           // place among the monitor's tiles
    let num: String          // place in the save, "+" for a Space not saved
    let entry: Entry
    var state: SpaceState
    var from = 0             // a moved Space's place in the save
    var space: Int? = nil    // the Space on the bar now (connected set), to go to it
    var windows: [WindowTile] = []   // a desktop's ordinary windows, front to back
    /// The other monitor's name: where a saved Space stands now (moved), or where a Space standing
    /// here is saved (unsaved here, a guest). Nil: this monitor.
    var other: String? = nil

    var isError: Bool { state == .missing || state == .noFullScreen }
    /// The normal look's window list under the tile: more windows than its map shows, or one
    /// that is not as saved (its state in words there).
    var hasWindowList: Bool { windows.count > 4 || windows.contains { $0.state != .ok } }
    var app: String { (entry.isDesktop ? String(localized: "Biurko") : entry.app).uppercased() }
    /// A desktop's worst window state (nil: no windows).
    var windowsWorst: WindowState? { WindowState.worstFirst.first { s in windows.contains { $0.state == s } } }
    /// A desktop's apps for its plaque, front to back, one app counted once with its windows:
    /// ["FINDER ×3", "FOOBAR2000"].
    var windowApps: [String] {
        var order: [String] = [], count: [String: Int] = [:]
        for w in windows { let a = w.window.app.uppercased(); if count[a] == nil { order.append(a) }; count[a, default: 0] += 1 }
        return order.map { count[$0]! > 1 ? "\($0) ×\(count[$0]!)" : $0 }
    }
    var word: String {
        switch state {
        case .ok: U("Zgodny")
        case .moved: other.map { U("Na monitorze") + " " + $0.uppercased() } ?? U("Przestawione z \(from)")
        case .unsaved: other.map { U("Z monitora") + " " + $0.uppercased() } ?? U("Nie zapisane")
        case .missing: entry.isDesktop ? U("Brak biurka") : U("Nie otwarte")
        case .noFullScreen: U("Nie na pełnym ekranie")
        }
    }
    var short: String {
        switch state {
        case .ok: ""
        case .moved: other.map { U("Na monitorze") + " " + $0.uppercased() } ?? U("Przestawione z \(from)")
        case .unsaved: other.map { U("Z monitora") + " " + $0.uppercased() } ?? U("Nowa") + (" " + J("未保存"))
        case .missing: U("Brak") + (" " + J("未起動"))
        case .noFullScreen: U("Okno") + (" " + J("相違"))
        }
    }
    var kanji: String {
        switch state {
        case .ok: J("一致")
        case .unsaved: J("未保存")
        case .missing: J("未起動")
        case .moved, .noFullScreen: J("相違")
        }
    }
    func color(_ th: PanelTheme) -> Color { state == .ok ? th.t : isError ? th.e : th.w }
    /// The color of the Space's state, for the rings around whatever stands for it under the pointer.
    func ring(_ th: PanelTheme) -> Color { state == .ok ? th.k : color(th) }
}

struct PanelCell {
    let label: String
    let state: SpaceState
}

struct PanelMonitor {
    let uuid: String
    let name: String
    let tiles: [PanelTile]
    let top: [PanelCell]        // Spaces in saved order
    let bottom: [PanelCell]     // Spaces on the bar now
    let links: [(Int, Int)]     // top index → bottom index, the same Space

    var diffs: Int { tiles.filter { $0.state != .ok }.count + windowDiffs }
    var windowDiffs: Int { tiles.flatMap(\.windows).filter(\.differs).count }
    var hasError: Bool { tiles.contains { $0.isError } }

    let savedTiles: [Int]       // the tiles in the save, in save order (top cell i = tile savedTiles[i])

    // The same Space as a tile and as cells of the connection field (a tile's index = its place in `tiles`).
    // ponytail: the k-th tile "not saved" is taken for the k-th "+" cell of the now row; carry the
    // Space ID in both if they ever come in different orders.
    private var newTiles: [Int] { tiles.indices.filter { tiles[$0].state == .unsaved } }
    private var newCells: [Int] { bottom.indices.filter { bottom[$0].state == .unsaved } }

    func cells(of tile: Int) -> (top: Int?, bottom: Int?) {
        if let i = savedTiles.firstIndex(of: tile) { return (i, links.first { $0.0 == i }?.1) }
        guard let k = newTiles.firstIndex(of: tile), k < newCells.count else { return (nil, nil) }
        return (nil, newCells[k])
    }
    func tile(top i: Int) -> Int? { savedTiles.indices.contains(i) ? savedTiles[i] : nil }
    func tile(bottom j: Int) -> Int? {
        if let i = links.first(where: { $0.1 == j })?.0 { return tile(top: i) }
        guard let k = newCells.firstIndex(of: j), k < newTiles.count else { return nil }
        return newTiles[k]
    }
    var differs: Bool { diffs > 0 }
}

struct PanelStatus {
    let color: Color
    let top, kanji, word, sub: String
    let active: Bool   // blinks, tapes run
}

/// `links`: (place in the save, place on the bar) of each saved Space on the bar, in save order.
/// Returns the places in the save of the fewest Spaces whose moving explains the bar, like Mission
/// Control shows it: one Space dragged elsewhere is the only one marked (not every one it shifted).
/// The rest is the longest run that kept its order. Missing and unsaved Spaces don't count.
func outOfOrder(_ links: [(Int, Int)]) -> [Int] {
    // Longest increasing run of bar places, in save order (patience sorting, O(n log n)).
    var tails: [Int] = [], prev = [Int](repeating: -1, count: links.count)
    for k in links.indices {
        let p = links[k].1
        var lo = 0, hi = tails.count
        while lo < hi { let m = (lo + hi) / 2; if links[tails[m]].1 < p { lo = m + 1 } else { hi = m } }
        if lo > 0 { prev[k] = tails[lo - 1] }
        if lo == tails.count { tails.append(k) } else { tails[lo] = k }
    }
    var keep = Set<Int>(), k = tails.last ?? -1
    while k >= 0 { keep.insert(k); k = prev[k] }
    return links.indices.filter { !keep.contains($0) }.map { links[$0].0 }
}

/// The order a connected monitor's tiles show in: as on its bar now (`bar`, Space IDs). A tile
/// with no Space on this bar (missing, or standing on another monitor) follows the tile before it
/// in `spaces` (save order) that is on the bar, or comes first. Returns indices into `spaces`.
func liveOrder(spaces: [Int?], bar: [Int]) -> [Int] {
    let pos = Dictionary(bar.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
    var after: [Int: [Int]] = [:], anchor = -1   // bar place (-1 = first) → off-bar tiles behind it
    for (i, s) in spaces.enumerated() {
        if let s, let p = pos[s] { anchor = p } else { after[anchor, default: []].append(i) }
    }
    let onBar = spaces.indices.filter { spaces[$0].flatMap { pos[$0] } != nil }.sorted { pos[spaces[$0]!]! < pos[spaces[$1]!]! }
    return (after[-1] ?? []) + onBar.flatMap { [$0] + (after[pos[spaces[$0]!]!] ?? []) }
}

struct PanelData {
    let key: String
    let connected: Bool
    let hasSave: Bool
    let monitors: [PanelMonitor]
    /// Saved apps not on screen in full screen (closed or minimized), all monitors: past one,
    /// "Przywróć wszystkie" under the monitors (both looks).
    var redApps: Int { monitors.flatMap(\.tiles).filter { !$0.entry.isDesktop && $0.isError }.count }

    /// `layout`: the one to compare with the screen (a previewed one); default the selected one.
    init(_ model: Model, key: String, layout: Layout? = nil) {
        self.key = key
        let connected = key == model.current
        self.connected = connected
        let layout = layout ?? model.saved[key]
        hasSave = layout != nil
        // A connected set with no save yet: everything on the bars shows as "not saved".
        let tiles: [String: [Tile]] = connected
            ? layoutDiff(saved: layout ?? [:], live: model.liveSpaces, describe: model.describe)
            : (layout ?? [:]).mapValues { $0.map { Tile(entry: $0, mark: .none) } }
        let pick = connected ? matchSpaces(current: model.liveSpaces, saved: layout ?? [:]).pick : [:]
        monitors = model.displays(key).map { d in
            var n = 0
            var ts: [PanelTile] = (tiles[d] ?? []).enumerated().map { i, t in
                var other: String? = nil
                let state: SpaceState = switch t.mark {
                case .none: .ok
                case .unsaved: .unsaved
                case .guest(let o): { other = model.name(o); return .unsaved }()   // not saved on this display
                case .elsewhere(let o): { other = model.name(o); return .moved }()
                case .missing: t.entry.isDesktop || NSRunningApplication.runningApplications(withBundleIdentifier: t.entry.bundleID).isEmpty
                    ? .missing : .noFullScreen
                }
                if state != .unsaved { n += 1 }
                return PanelTile(index: i, num: state == .unsaved ? "+" : String(format: "%02d", n), entry: t.entry, state: state, space: t.space, other: other)
            }
            let saved = ts.indices.filter { ts[$0].state != .unsaved }   // tiles in the save: index here = place in the save
            var bottom: [PanelCell] = [], links: [(Int, Int)] = []
            if connected {
                let live = model.liveSpaces[d] ?? []
                let place = Dictionary(uniqueKeysWithValues: (pick[d] ?? [:]).map { ($0.value, $0.key) })   // Space ID → saved index
                // A Space here that the save keeps on another monitor is "+" on the bar; its tile says which monitor.
                bottom = live.map { s in
                    place[s.id].map { PanelCell(label: String(format: "%02d", $0 + 1), state: .ok) } ?? PanelCell(label: "+", state: .unsaved)
                }
                links = saved.indices.compactMap { i in
                    guard let id = pick[d]?[i], let j = live.firstIndex(where: { $0.id == id }) else { return nil }
                    return (i, j)
                }
                // Out of order: every Space whose place among the saved ones on the bar is not its
                // place in the save (two swapped Spaces are both marked). Missing and unsaved
                // Spaces do not count, so they shift nobody's place.
                for i in outOfOrder(links) {
                    ts[saved[i]].state = .moved
                    ts[saved[i]].from = i + 1
                }
            }
            ts = PanelData.withWindows(ts, model: model, display: d, layout: layout, connected: connected)
            if connected {   // a desktop not in the save shows its windows too (it used to look empty)
                for k in ts.indices where ts[k].entry.isDesktop && ts[k].state == .unsaved && ts[k].windows.isEmpty {
                    guard let id = ts[k].space else { continue }
                    ts[k].windows = PanelData.minimizedLast(model.liveWindows.filter { $0.space == id }.compactMap { l in
                        PanelData.share(l, model).map { WindowTile(window: SavedWindow(bundleID: l.bundleID, app: l.app, title: "", window: l.id, frame: $0),
                                                                   state: .ok, minimized: l.minimized) }
                    })
                }
            }
            let top = saved.map { PanelCell(label: ts[$0].num, state: ts[$0].state) }
            var savedTiles = saved
            if connected {   // the tiles as on the bar now (the save's order is in the field's top row)
                let order = liveOrder(spaces: ts.map(\.space), bar: (model.liveSpaces[d] ?? []).map(\.id))
                var at = [Int](repeating: 0, count: ts.count)
                for (k, j) in order.enumerated() { at[j] = k }
                ts = order.enumerated().map { k, j in var t = ts[j]; t.index = k; return t }
                savedTiles = saved.map { at[$0] }
            }
            return PanelMonitor(uuid: d, name: model.name(d).uppercased(), tiles: ts,
                                top: top, bottom: bottom, links: links, savedTiles: savedTiles)
        }
    }

    var tiles: [PanelTile] { monitors.flatMap(\.tiles) }
    var windowDiffs: Int { monitors.map(\.windowDiffs).reduce(0, +) }

    /// The saved desktops of display `d` get their windows; on the connected set each with its
    /// state against the windows now (matched over all displays, like a restore: a window on
    /// another display is "elsewhere"), plus the unsaved windows standing on that desktop.
    static func withWindows(_ tiles: [PanelTile], model: Model, display d: String, layout: Layout?, connected: Bool) -> [PanelTile] {
        var ts = tiles
        let entries = layout?[d] ?? []
        let desks = ts.indices.filter { ts[$0].entry.isDesktop && ts[$0].state != .unsaved }   // saved desktops, in save order
        guard connected, let layout else {
            for (k, e) in entries.filter(\.isDesktop).enumerated() where k < desks.count {
                ts[desks[k]].windows = (e.windows ?? []).map { WindowTile(window: $0, state: .ok) }
            }
            return ts
        }
        let live = model.liveWindows

        // Every saved window of the layout, matched once over all displays.
        let all = layout.keys.sorted().flatMap { disp in (layout[disp] ?? []).filter(\.isDesktop).flatMap { $0.windows ?? [] }.map { (disp, $0) } }
        // Each saved window's desktop: its display and place in the save (its tile's number).
        let homes = layout.keys.sorted().flatMap { disp in
            (layout[disp] ?? []).enumerated().filter(\.element.isDesktop).flatMap { k, e in (e.windows ?? []).map { _ in (disp, k + 1) } }
        }
        let monitors = model.displays(model.current)
        func ref(_ disp: String, _ desk: Int) -> (desk: Int, monitor: Int?) {
            (desk, disp == d ? nil : monitors.firstIndex(of: disp).map { $0 + 1 })
        }
        let pairs = matchWindows(saved: all.map(\.1), live: live)
        let pairOf = Dictionary(pairs.map { ($0.saved, $0.live) }, uniquingKeysWith: { a, _ in a })
        let savedOf = Dictionary(pairs.map { ($0.live, $0.saved) }, uniquingKeysWith: { a, _ in a })
        let taken = Set(pairs.map(\.live))
        var offset = all.firstIndex { $0.0 == d } ?? all.count
        func share(_ w: LiveWindow) -> CGRect? { PanelData.share(w, model) }
        for (k, e) in entries.filter(\.isDesktop).enumerated() {
            let saved = e.windows ?? []
            defer { offset += saved.count }
            guard k < desks.count else { continue }
            let target = ts[desks[k]].space   // the desktop the Spaces match took for it (its windows first)
            var wins = saved.enumerated().map { i, w -> WindowTile in
                guard let j = pairOf[offset + i] else { return WindowTile(window: w, state: .missing) }
                let l = live[j]
                if l.space != target {
                    let desk = model.liveSpaces[l.display]?.firstIndex { $0.id == l.space }
                    return WindowTile(window: w, state: .elsewhere, other: desk.map { ref(l.display, $0 + 1) })
                }
                if l.minimized { return WindowTile(window: w, state: .ok, minimized: true) }   // at its saved place, dimmed
                guard let now = share(l) else { return WindowTile(window: w, state: .ok) }
                let off = [now.minX - w.frame.minX, now.minY - w.frame.minY, now.width - w.frame.width, now.height - w.frame.height].contains { abs($0) > 0.05 }
                return WindowTile(window: w, state: off ? .moved : .ok, now: off ? now : nil)
            }
            if let target {
                // Standing here now: windows not in the save, and saved windows of another desktop.
                let mine = Set((0..<saved.count).compactMap { pairOf[offset + $0] })
                wins += live.indices.filter { !mine.contains($0) && live[$0].space == target }.compactMap { j in
                    share(live[j]).map { WindowTile(window: SavedWindow(bundleID: live[j].bundleID, app: live[j].app, title: "", window: live[j].id, frame: $0),
                                                    state: taken.contains(j) ? .guest : .unsaved,
                                                    other: savedOf[j].map { ref(homes[$0].0, homes[$0].1) }, minimized: live[j].minimized) }
                }
            }
            ts[desks[k]].windows = minimizedLast(wins)
        }
        return ts
    }
    /// A live window's frame as shares of its display's visible area. A window whose middle is off
    /// its display is mid Space switch: macOS slides the desktops' windows aside while it animates
    /// (log 2026-11-30: x + 1566); no frame then.
    static func share(_ w: LiveWindow, _ model: Model) -> CGRect? {
        guard let a = model.visible[w.display], a.width > 0, a.height > 0, a.contains(CGPoint(x: w.bounds.midX, y: w.bounds.midY)) else { return nil }
        return CGRect(x: (w.bounds.minX - a.minX) / a.width, y: (w.bounds.minY - a.minY) / a.height,
                      width: w.bounds.width / a.width, height: w.bounds.height / a.height)
    }

    /// Minimized windows after the ones on screen: the map draws the front ones.
    static func minimizedLast(_ w: [WindowTile]) -> [WindowTile] { w.filter { !$0.minimized } + w.filter(\.minimized) }

    var diffs: Int { monitors.map(\.diffs).reduce(0, +) }
    var savedCount: Int { tiles.filter { $0.state != .unsaved }.count }
    var okCount: Int { tiles.filter { $0.state == .ok }.count }
    var hasError: Bool { monitors.contains { $0.hasError } }
    var hasUnsaved: Bool { tiles.contains { $0.state == .unsaved } }
    var differs: Bool { monitors.contains { $0.differs } }
    /// First monitor with a difference, else the first one.
    var defaultMonitor: Int { monitors.firstIndex { $0.differs } ?? 0 }
    var deviation: String { diffs > 0 ? U("\(diffs) różn.") : "0" }

    func status(_ th: PanelTheme, busy: Bool) -> PanelStatus {
        if connected && busy {
            return PanelStatus(color: th.s, top: U("Procedura"), kanji: J("復元"), word: U("Przywracam…").replacingOccurrences(of: "…", with: ""),
                               sub: U("Układam przestrzenie…"), active: true)
        }
        if !hasSave {
            return PanelStatus(color: th.w, top: U("Uwaga"), kanji: J("未保存"), word: U("Brak zapisu"),
                               sub: connected ? U("Podłączony, brak zapisu") : U("Niepodłączony"), active: connected)
        }
        if !connected {
            return PanelStatus(color: th.s, top: U("Stan"), kanji: J("保存"), word: U("Zapis"), sub: U("Niepodłączony"), active: false)
        }
        if differs {
            return PanelStatus(color: hasError ? th.e : th.w, top: U("Uwaga"), kanji: J("相違"), word: U("Różnica"),
                               sub: U("Układ inny niż zapis"), active: true)
        }
        return PanelStatus(color: th.k, top: U("Stan"), kanji: J("一致"), word: U("Zgodny"), sub: U("Układ zgodny z zapisem"), active: false)
    }

    /// Looking at a layout that is not on screen: the save's color, still; the banner reads
    /// "PREVIEW · EVENING · ON SCREEN: WORK · 閲覧".
    func previewStatus(_ th: PanelTheme, viewed: String, onScreen: String?) -> PanelStatus {
        PanelStatus(color: th.s, top: U("Podgląd"), kanji: J("閲覧"), word: viewed.uppercased(),
                    sub: viewed.uppercased() + (onScreen.map { " · " + U("Na ekranie") + ": " + $0.uppercased() } ?? ""), active: false)
    }
}

/// What the panel remembers while it is open (no @State: see Model.columns).
final class PanelState: ObservableObject {
    @Published var monitorPick: [String: String] = [:]   // set key → monitor UUID chosen by hand
    /// The Space under the pointer (tile index on the picked monitor), shared by its tile, its
    /// cells in the connection field, the detail bar and its label on the ribbon.
    /// `-panelShotHover n` sets it for `panel-shot`, where there is no pointer.
    @Published var hover: Int? = UserDefaults.standard.object(forKey: "panelShotHover") == nil ? nil : UserDefaults.standard.integer(forKey: "panelShotHover")
    private var fieldHover: Int?   // what the connection field pointed at last
    /// The tile under the pointer itself (not through the field): a desktop's window plan shows for it.
    @Published var tileHover: Int? = UserDefaults.standard.object(forKey: "panelShotHover") == nil ? nil : UserDefaults.standard.integer(forKey: "panelShotHover")
    @Published var armed = false                         // save cover lifted
    @Published var boot = 0.0                            // seconds since the window opened, in steps
    @Published var logTail: [String] = []
    @Published var onScreen = true                       // motion stops while the window is covered or the app inactive
    private var timers: [Timer] = []
    private var armCount = 0
    private var watching: [NSObjectProtocol] = []

    /// Leaving puts the highlight out only if it still shows the Space that was left.
    func point(_ tile: Int, _ inside: Bool) {
        if inside { if hover != tile { hover = tile } } else if hover == tile { hover = nil }
    }

    /// The connection field reports the Space under the pointer on every move, nil for none.
    func pointField(_ tile: Int?) {
        guard tile != fieldHover else { return }
        if let was = fieldHover { point(was, false) }
        fieldHover = tile
        if let tile { point(tile, true) }
    }

    init() {
        // A minimized or fully covered window is not `.visible` either.
        for name in [NSWindow.didChangeOcclusionStateNotification, NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Only the main window counts: the status item and the banners are windows too.
                let shown = NSApp.isActive && NSApp.windows.contains { $0.identifier?.rawValue.contains("main") == true && $0.occlusionState.contains(.visible) }
                if self?.onScreen != shown { self?.onScreen = shown }
            })
        }
        readLog()
        timers.append(.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.readLog() })
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { boot = 2; return }
        timers.append(.scheduledTimer(withTimeInterval: 0.075, repeats: true) { [weak self] t in
            guard let self, self.boot < 1.1 else { t.invalidate(); return }
            self.boot += 0.075
        })
    }

    deinit {
        timers.forEach { $0.invalidate() }
        watching.forEach(NotificationCenter.default.removeObserver)
    }

    /// First click lifts the cover; it drops back by itself after 5 s.
    func arm() {
        armed = true
        armCount += 1
        let mine = armCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.armCount == mine { self?.armed = false }
        }
    }

    /// Last lines of the app's log: what the last restore really did.
    private func readLog() {
        guard let h = try? FileHandle(forReadingFrom: logFile) else { return }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 1500 ? size - 1500 : 0)
        let text = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
        var lines = text.split(separator: "\n").map(String.init)
        if !(Bundle.main.preferredLocalizations.first?.hasPrefix("pl") ?? true) { lines = lines.compactMap(Self.told) }
        let tail = Array(lines.suffix(3).map { $0.uppercased() })
        if tail != logTail { logTail = tail }
    }

    /// The log is written in Polish: in another language a line shows as its time and what it
    /// means in the app's words; lines without such words are left out.
    private static func told(_ line: String) -> String? {
        let meanings = [("Pilnuję zmian monitorów", "Automat pilnuje monitorów"), ("Zmiana monitorów", "Ten zestaw monitorów jest teraz podłączony"),
                        ("Brak zapisu", "Brak zapisu"), ("Przywracanie ręczne", "Ręcznie"), ("Metoda:", "Przywracam…"),
                        ("Po przywróceniu różnice", "Nie wszystko się ułożyło")]
        guard let end = line.firstIndex(of: "]"),
              let key = meanings.first(where: { line[line.index(after: end)...].trimmingCharacters(in: .whitespaces).hasPrefix($0.0) })?.1 else { return nil }
        return line[...end] + " " + String(localized: String.LocalizationValue(key))
    }
}

// MARK: - Motion pieces

/// No motion: the system's Reduce Motion (the window off screen only pauses it: `panelPaused`).
private struct PanelStillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var panelStill: Bool {
        get { self[PanelStillKey.self] }
        set { self[PanelStillKey.self] = newValue }
    }
    /// The window covered or minimized, or the app not active: layers hold their motion where it is.
    var panelPaused: Bool {
        get { self[PanelPausedKey.self] }
        set { self[PanelPausedKey.self] = newValue }
    }
}
private struct PanelPausedKey: EnvironmentKey { static let defaultValue = false }

// Smooth motion runs on Core Animation layers: a layer is drawn once and gets one looping
// animation, so the render server moves it at the display's rate and the app does nothing per
// frame. (A SwiftUI Canvas redrawn per step cost ~20 ms of CPU each time, and TimelineView's
// `.animation` schedule redraws the window at the display's rate whatever its interval.)

/// A view made of plain layers. `build` fills the root layer for a size (origin top left); it
/// runs again when `key` or the size changes.
struct PanelLayers: NSViewRepresentable {
    let key: String
    let build: (CALayer, CGSize) -> Void

    func makeNSView(context: Context) -> PanelLayerHost { PanelLayerHost() }

    func updateNSView(_ view: PanelLayerHost, context: Context) {
        view.key = key
        view.build = build
        view.paused = context.environment.panelPaused
        view.needsLayout = true
    }
}

final class PanelLayerHost: NSView {
    var key = ""
    var build: (CALayer, CGSize) -> Void = { _, _ in }
    private var built = ""
    /// Stops the layer's clock without building again, so the loops go on from where they stood.
    var paused = false {
        didSet {
            guard paused != oldValue, let layer else { return }
            if paused {
                layer.timeOffset = layer.convertTime(CACurrentMediaTime(), from: nil)
                layer.speed = 0
            } else {
                let stopped = layer.timeOffset
                layer.speed = 1
                layer.timeOffset = 0
                layer.beginTime = 0
                layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - stopped
            }
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not in a nib") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // clicks belong to the SwiftUI views around
    override func viewDidMoveToWindow() { built = ""; needsLayout = true }

    override func layout() {
        super.layout()
        let stamp = "\(key)|\(bounds.size)"
        guard let layer, let window, stamp != built, bounds.width > 0, bounds.height > 0 else { return }
        built = stamp
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayers = nil
        build(layer, bounds.size)
        func sharpen(_ l: CALayer) {
            l.contentsScale = window.backingScaleFactor
            l.rasterizationScale = window.backingScaleFactor
            l.sublayers?.forEach(sharpen)
        }
        sharpen(layer)
        CATransaction.commit()
    }
}

/// A shape drawn once: kept as a bitmap, so moving or scaling it costs the window server no
/// new drawing (a bare CAShapeLayer is drawn again in every frame while anything animates).
private func panelShape(_ path: Path, stroke: Color? = nil, fill: Color? = nil, width: CGFloat = 1, dash: [NSNumber]? = nil) -> CAShapeLayer {
    let l = CAShapeLayer()
    let box = path.boundingRect.insetBy(dx: -width - 1, dy: -width - 1).integral
    l.frame = box
    l.path = path.offsetBy(dx: -box.minX, dy: -box.minY).cgPath
    l.shouldRasterize = true
    l.strokeColor = stroke.map { NSColor($0).cgColor }
    l.fillColor = fill.map { NSColor($0).cgColor }
    l.lineWidth = width
    l.lineDashPattern = dash
    return l
}

/// Frames per second of the smooth motion; 0 = the display's own rate. The app itself does no
/// work per frame, but the window server composes the whole window for each one. Measured for
/// the panel in a 1450 × 749 window on a 120 Hz display, in percent of one core added to
/// WindowServer: 120 fps +29, 60 fps +23, 30 fps +10, 20 fps +8.
let panelFrameRate: Float = 30

/// One value running from `from` to `to`, over and over.
private func panelLoop(_ keyPath: String, from: CGFloat, to: CGFloat, _ duration: Double) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: keyPath)
    a.fromValue = from
    a.toValue = to
    a.duration = duration
    a.repeatCount = .infinity
    if panelFrameRate > 0 { a.preferredFrameRateRange = CAFrameRateRange(minimum: panelFrameRate, maximum: panelFrameRate, preferred: panelFrameRate) }
    return a
}

/// Values held one after another (no easing between them), over and over.
private func panelSteps(_ keyPath: String, _ values: [CGFloat], every: Double, offset: Double = 0) -> CAKeyframeAnimation {
    let a = CAKeyframeAnimation(keyPath: keyPath)
    a.values = values
    a.calculationMode = .discrete
    a.duration = every * Double(values.count)
    a.timeOffset = offset
    a.repeatCount = .infinity
    return a
}

// MARK: - Glow

extension View {
    /// The glow for a still view (number, mark, name, status text): drawn again only with the view.
    func panelGlow(_ color: Color, _ neon: PanelNeon) -> some View {
        shadow(color: color.opacity(neon.tightOpacity), radius: neon.tight).shadow(color: color.opacity(neon.wideOpacity), radius: neon.wide)
    }
}

/// A Canvas context in which whatever is drawn glows in `color`.
func panelGlowing(_ context: GraphicsContext, _ color: Color, _ neon: PanelNeon = panelGlowMid) -> GraphicsContext {
    var glowing = context
    glowing.addFilter(.shadow(color: color.opacity(neon.wideOpacity), radius: neon.wide))
    glowing.addFilter(.shadow(color: color.opacity(neon.tightOpacity), radius: neon.tight))
    return glowing
}

/// The glow of a shape (`outline`: its filled area; for a line, its stroked path) as a layer to
/// put under the shape itself: shadows only, drawn once and kept as a bitmap, so a line that
/// moves over it (running dashes, a pulse) costs nothing more.
private func panelGlowLayer(_ outline: Path, color: Color, _ neon: PanelNeon = panelGlowMid) -> CALayer {
    let holder = CALayer()
    let box = outline.boundingRect.insetBy(dx: -3 * neon.wide, dy: -3 * neon.wide).integral
    guard !box.isNull, !box.isInfinite else { return holder }
    holder.frame = box
    let path = outline.offsetBy(dx: -box.minX, dy: -box.minY).cgPath
    for (radius, opacity) in [(neon.tight, neon.tightOpacity), (neon.wide, neon.wideOpacity)] {
        let shadow = CALayer()
        shadow.frame = holder.bounds
        shadow.shadowPath = path
        shadow.shadowColor = NSColor(color).cgColor
        shadow.shadowOffset = .zero
        shadow.shadowRadius = radius
        shadow.shadowOpacity = Float(opacity)
        holder.addSublayer(shadow)
    }
    // The shadow of a path also fills the path itself; the shape drawn over it covers that.
    holder.shouldRasterize = true
    return holder
}

// MARK: - Hover

private final class PanelHoverFlag: ObservableObject { @Published var on = false }

/// Everything clickable under the pointer: `content` gets `hot` and draws itself inverted (filled
/// with its own color, text black), as a table row in a terminal does. 0.075 s, linear.
private struct PanelHot<Content: View>: View {
    var enabled = true
    @ViewBuilder let content: (Bool) -> Content
    @StateObject private var flag = PanelHoverFlag()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hot = flag.on && enabled
        content(hot).onHover { flag.on = $0 }.animation(reduceMotion ? nil : .linear(duration: 0.075), value: hot)
    }
}

/// The set under the pointer, shared by its hexagon in the header and its row in the rail, so
/// both light up together.
private final class PanelSetHover: ObservableObject {
    static let shared = PanelSetHover()
    @Published var key: AnyHashable?
}

/// `PanelHot` for a set's hexagon and row: hot when the pointer is over either of the two.
private struct PanelSetHot<Content: View>: View {
    let key: AnyHashable
    @ViewBuilder let content: (Bool) -> Content
    @ObservedObject private var hover = PanelSetHover.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hot = hover.key == key
        content(hot)
            .onHover { inside in
                if inside { hover.key = key } else if hover.key == key { hover.key = nil }   // leaving must not put out the next one
            }
            .animation(reduceMotion ? nil : .linear(duration: 0.075), value: hot)
    }
}

/// An element that is filled already cannot invert: under the pointer it gets lighter instead.
private struct PanelGlow<S: Shape>: View {
    let on: Bool
    var shape: S

    var body: some View { shape.fill(Color.white.opacity(on ? 0.15 : 0)).allowsHitTesting(false) }
}

/// The panel's fill, used for everything filled with a theme color: the color with still
/// horizontal lines over it, under the text: 2 pt clean, 2 pt darkened, counted from the fill's
/// top edge. Black lines, so any role color in any theme works, and on black they do not show:
/// an element that is filled only when picked or under the pointer can keep this as its background.
struct PanelScanned: View {
    let color: Color

    /// The lines as a tile drawn once (2 × 8 px = 1 × 4 pt), repeated by the system.
    private static let lines: Image = {
        let context = CGContext(data: nil, width: 2, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(gray: 0, alpha: panelScanOpacity))
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 4))   // the lower half: Core Graphics counts from the bottom
        return Image(decorative: context.makeImage()!, scale: 2)
    }()

    var body: some View { color.overlay(Rectangle().fill(ImagePaint(image: Self.lines))) }
}

/// The same lines inside a Canvas, over a rectangle already filled with a color.
/// `top`: where the lines are counted from, for plates stacked into one fill.
func panelScan(_ context: inout GraphicsContext, _ rect: CGRect, top: CGFloat? = nil) {
    var lines = Path()
    for y in stride(from: (top ?? rect.minY) + 2, to: rect.maxY, by: 4) where y >= rect.minY {
        lines.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: min(2, rect.maxY - y)))
    }
    context.fill(lines, with: .color(.black.opacity(panelScanOpacity)))
}

/// Still grid in the frame color on the panel's bare black, under everything: 1 pt lines every
/// 24 pt and stronger ones every 96 pt. Drawn again only when the size or the theme changes.
struct PanelGrid: View {
    let th: PanelTheme

    var body: some View {
        Canvas { context, size in
            var fine = Path(), coarse = Path()
            for x in stride(from: 0, to: size.width, by: 24) {
                if Int(x) % 96 == 0 { coarse.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)) } else { fine.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)) }
            }
            for y in stride(from: 0, to: size.height, by: 24) {
                if Int(y) % 96 == 0 { coarse.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) } else { fine.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) }
            }
            context.fill(fine, with: .color(th.s.opacity(panelGridFine)))
            context.fill(coarse, with: .color(th.s.opacity(panelGridCoarse)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One soft band in the frame color going down the whole panel under the title row, 180 pt/s,
/// over and over; it only lightens what is under it. Not there at all without motion.
struct PanelSweep: View {
    let th: PanelTheme
    @Environment(\.panelStill) private var still

    var body: some View {
        PanelLayers(key: "\(th.s)|\(still)") { layer, size in
            guard !still else { return }
            layer.masksToBounds = true
            let band = CAGradientLayer()
            let color = NSColor(th.s)
            band.colors = [color.withAlphaComponent(0).cgColor, color.withAlphaComponent(panelSweepOpacity).cgColor, color.withAlphaComponent(0).cgColor]
            band.locations = [0, 0.44, 1]
            band.frame = CGRect(x: 0, y: -96, width: size.width, height: 96)
            band.compositingFilter = "screenBlendMode"   // ponytail: plain blending where the filter is not applied; at 10% the difference is small
            band.add(panelLoop("position.y", from: -48, to: size.height + 48, (size.height + 96) / 180), forKey: "sweep")
            layer.addSublayer(band)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Diagonal warning stripes, sliding when `moving`.
struct PanelTape: View {
    let color: Color
    var stripe: CGFloat = 10
    var period = 0.5
    var moving = true
    var reverse = false
    @Environment(\.panelStill) private var still

    var body: some View {
        let run = moving && !still
        PanelLayers(key: "\(color)|\(stripe)|\(period)|\(run)|\(reverse)") { layer, size in
            let w = stripe * 2.0.squareRoot()
            let stripes = panelShape(PanelStripes(w: w).path(in: CGRect(origin: .zero, size: size)), fill: color)
            layer.addSublayer(stripes)
            if run { stripes.add(panelLoop("transform.translation.x", from: reverse ? 2 * w : 0, to: reverse ? 0 : 2 * w, period), forKey: "run") }
        }
        .allowsHitTesting(false)
    }
}

/// Running stripes for a tile's bar. The bar is tilted by SwiftUI, which an NSView does not
/// follow, so this view is `rise` taller than the bar (upward) and cuts the tilted bar out itself.
struct PanelHatch: View {
    static let rise: CGFloat = 26, tilt: CGFloat = 0.0875   // 5°; the rise covers bars up to ~290 pt wide
    let color: Color
    @Environment(\.panelStill) private var still

    var body: some View {
        PanelLayers(key: "\(color)|\(still)") { layer, size in
            let w = 5 * 2.0.squareRoot(), drop = size.width * Self.tilt
            let stripes = panelShape(PanelStripes(w: w).path(in: CGRect(origin: .zero, size: size)), fill: color)
            let bar = CAShapeLayer()
            bar.path = Path { p in
                p.addLines([CGPoint(x: 0, y: Self.rise), CGPoint(x: size.width, y: Self.rise - drop),
                            CGPoint(x: size.width, y: size.height - drop), CGPoint(x: 0, y: size.height)])
                p.closeSubpath()
            }.cgPath
            let box = CALayer()
            box.frame = CGRect(origin: .zero, size: size)
            box.mask = bar
            box.addSublayer(stripes)
            layer.addSublayer(box)
            if !still { stripes.add(panelLoop("transform.translation.x", from: 0, to: 2 * w, 0.7), forKey: "run") }
        }
        .allowsHitTesting(false)
    }
}

/// Stripes leaning right, from two periods before the frame's left edge.
struct PanelStripes: Shape {
    let w: CGFloat

    func path(in r: CGRect) -> Path {
        var path = Path(), x = -r.height - 4 * w
        while x < r.width {
            path.addLines([CGPoint(x: x, y: r.height), CGPoint(x: x + w, y: r.height), CGPoint(x: x + w + r.height, y: 0), CGPoint(x: x + r.height, y: 0)])
            path.closeSubpath()
            x += 2 * w
        }
        return path
    }
}

/// What jumps by design and is drawn by SwiftUI keeps a clock in the app, one that wakes only at
/// the two moments in every 1.2 s when a blinking light changes.
struct PanelBlinkClock: TimelineSchedule {
    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var t = (start.timeIntervalSinceReferenceDate / 1.2).rounded(.down) * 1.2, dim = false
        return AnyIterator {
            defer { t += dim ? 0.54 : 0.66; dim.toggle() }
            return Date(timeIntervalSinceReferenceDate: t)
        }
    }
}

/// Hard blink every 1.2 s, like the status bar.
struct PanelBlink: ViewModifier {
    let on: Bool
    @Environment(\.panelStill) private var reduceMotion
    @Environment(\.panelPaused) private var paused

    func body(content: Content) -> some View {
        if on && !reduceMotion && !paused {
            TimelineView(PanelBlinkClock()) { timeline in
                content.opacity(frac((timeline.date.timeIntervalSinceReferenceDate + 0.01) / 1.2) < 0.55 ? 1 : 0.4)
            }
        } else {
            content
        }
    }
}

extension View {
    func panelBlink(_ on: Bool) -> some View { modifier(PanelBlink(on: on)) }

    /// Zone revealed from the left when the window opens: 0.6 s in 8 steps.
    @ViewBuilder func panelBoot(_ boot: Double, delay: Double) -> some View {
        let p = min(1, max(0, ((boot - delay) / 0.6 * 8).rounded(.down) / 8))
        // A rectangle clip, not a mask: a masked zone is drawn off screen whenever it changes. One
        // branch, so the zone is not built again (its log typed again) when it opens.
        clipShape(PanelReveal(p: p))
    }
}

/// The part of a zone shown while it opens, 30 pt more around for the glow; open, no edge at all.
struct PanelReveal: Shape {
    let p: Double

    func path(in r: CGRect) -> Path {
        p >= 1 ? Path(r.insetBy(dx: -1e5, dy: -1e5)) : Path(CGRect(x: r.minX - 30, y: r.minY - 30, width: (r.width + 60) * p, height: r.height + 60))
    }
}

private func glyphPath(_ text: String, font: NSFont) -> Path {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    var path = Path()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let runFont = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(), &glyphs)
        CTRunGetPositions(run, CFRange(), &at)
        for i in 0..<n {
            guard let g = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) else { continue }
            path.addPath(Path(g), transform: CGAffineTransform(translationX: at[i].x, y: at[i].y))
        }
    }
    return path.applying(CGAffineTransform(scaleX: 1, y: -1))   // baseline at y = 0, glyphs above it
}

// MARK: - Window

struct PanelView: View {
    @EnvironmentObject var model: Model
    @StateObject private var state = PanelState()
    @AppStorage(PanelKey.theme) private var themeNumber = 1
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        // Designed at 1100 × 700: a bigger window gives the room to the monitor zone, a smaller
        // one (down to the app's 780 × 420) scales the whole panel down.
        GeometryReader { geo in
            let scale = min(1, geo.size.width / 1100, geo.size.height / 700)
            content(scale)
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .background(Color.black)
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 780, minHeight: 420)
    }

    private func content(_ scale: CGFloat) -> some View {
        let th = PanelTheme.number(themeNumber)
        let key = model.selection ?? model.current
        let viewed = model.viewed(key)
        let data = PanelData(model, key: key, layout: viewed?.layout)
        let preview = key == model.current && viewed != nil && model.isPreview(key) && !model.busy
        let status = preview ? data.previewStatus(th, viewed: viewed.map { model.name(of: $0) } ?? "",
                                                  onScreen: model.sets[key]?.current.map { model.name(of: $0) })
            : data.status(th, busy: model.busy)
        let picked = (model.kbMonitor ?? state.monitorPick[key]).flatMap { u in data.monitors.firstIndex { $0.uuid == u } } ?? data.defaultMonitor   // ← / → show the framed one
        let monitor = data.monitors.indices.contains(picked) ? data.monitors[picked] : nil
        return VStack(spacing: 0) {
            ZStack {
                HStack {
                    Text(verbatim: "SPACEDOCK").font(PanelFont.display(12)).tracking(3).foregroundStyle(th.t)
                    Spacer()
                    PanelPath(th: th).frame(width: 264, alignment: .leading)   // above the sets rail
                }
                .padding(.leading, 82 / scale)   // the window buttons do not scale
                .padding(.trailing, 14)
                PanelShuttle(th: th)
            }
            .frame(height: 30)
            .overlay(alignment: .bottom) { th.s.frame(height: 1) }
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 10) {
                    PanelHeader(th: th, data: data, status: status, preview: preview)
                        .frame(height: 96)
                        .panelBoot(state.boot, delay: 0)
                    PanelZone(th: th, data: data, picked: picked, state: state)
                        .frame(maxHeight: .infinity)
                        .panelBoot(state.boot, delay: 0.2)
                    PanelBanner(th: th, status: status)
                    PanelRibbonBlock(th: th, data: data, tiles: monitor?.tiles ?? [], hover: state.hover)
                        .panelBoot(state.boot, delay: 0.4)
                }
                PanelRail(th: th, data: data, state: state)
                    .frame(width: 264)
                    .panelBoot(state.boot, delay: 0.3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(PanelGrid(th: th))
            .overlay(PanelSweep(th: th))
        }
        .accessibilityHidden(model.panelSettingsOpen)   // VoiceOver stays in the settings while they are open
        .overlay(alignment: .top) {
            if model.panelSettingsOpen {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.001).onTapGesture { model.panelSettingsOpen = false }   // a click outside closes
                    PanelSettingsWindow(th: th).padding(.top, 92)
                }
                .accessibilityAddTraits(.isModal)
            }
        }
        .foregroundStyle(th.t)
        .font(PanelFont.ui())
        .environment(\.panelStill, systemReduceMotion)
        .environment(\.panelPaused, !state.onScreen)
    }
}

/// The shuttle in outline. Same 10 quick clicks as the normal look: here they switch back to it.
struct PanelShuttle: View {
    let th: PanelTheme
    @StateObject private var egg = ShuttleEggState()

    var body: some View {
        Button {
            egg.tap { UserDefaults.standard.set(false, forKey: PanelKey.on) }
        } label: {
            Canvas { context, _ in
                var hull = Path()
                hull.addLines([CGPoint(x: 26, y: 7), CGPoint(x: 18, y: 4.5), CGPoint(x: 9, y: 0.5), CGPoint(x: 6, y: 0.5), CGPoint(x: 6, y: 7)])
                hull.addLines([CGPoint(x: 26, y: 13), CGPoint(x: 18, y: 15.5), CGPoint(x: 9, y: 19.5), CGPoint(x: 6, y: 19.5), CGPoint(x: 6, y: 13)])
                hull.move(to: CGPoint(x: 4, y: 7))
                hull.addLine(to: CGPoint(x: 34, y: 7))
                hull.addCurve(to: CGPoint(x: 44, y: 10), control1: CGPoint(x: 40, y: 7), control2: CGPoint(x: 43, y: 9))
                hull.addCurve(to: CGPoint(x: 34, y: 13), control1: CGPoint(x: 43, y: 11), control2: CGPoint(x: 40, y: 13))
                hull.addLine(to: CGPoint(x: 4, y: 13))
                hull.closeSubpath()
                context.stroke(hull, with: .color(egg.lit ? .white : th.k), lineWidth: 1)
                context.stroke(Path(CGRect(x: 12, y: 8.4, width: 18, height: 3.2)), with: .color(th.s), lineWidth: 1)
                for x in [50, 62, 74] as [CGFloat] {
                    context.stroke(Path(CGRect(x: x, y: 6.5, width: 8, height: 7)), with: .color(th.t), lineWidth: 1)
                }
            }
            .frame(width: 86, height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(ShuttlePress(egg: egg))
        .accessibilityHidden(true)   // decoration; the look also switches in Settings
    }
}

// MARK: - Header

struct PanelHex: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([CGPoint(x: r.minX + r.width * 0.25, y: r.minY), CGPoint(x: r.minX + r.width * 0.75, y: r.minY),
                        CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.minX + r.width * 0.75, y: r.maxY),
                        CGPoint(x: r.minX + r.width * 0.25, y: r.maxY), CGPoint(x: r.minX, y: r.midY)])
            p.closeSubpath()
        }
    }
}

/// The set's layout count on its hexagon: the first `count` edges (from the top one, clockwise)
/// filled inwards to about 4 pt, the other edges the same band left empty (its inner line
/// only), like slots to fill; 6 or more = the whole outline filled.
struct PanelHexEdges: View {
    let count: Int
    let color: Color

    var body: some View {
        Canvas { c, size in
            let hex = PanelHex().path(in: CGRect(origin: .zero, size: size))
            let w = size.width, h = size.height
            let corners = [CGPoint(x: w * 0.25, y: 0), CGPoint(x: w * 0.75, y: 0), CGPoint(x: w, y: h / 2),
                           CGPoint(x: w * 0.75, y: h), CGPoint(x: w * 0.25, y: h), CGPoint(x: 0, y: h / 2)]
            let filled = min(max(count, 0), 6)
            c.clip(to: hex)   // an 8 pt line on the edge, cut by the hexagon: 4 pt inside show
            if filled < 6 {
                // Empty edges, one path (they follow each other): the band drawn, then all but its
                // inner 1 pt cleared, so what is under the hexagon shows through.
                var empty = Path()
                empty.move(to: corners[filled])
                for i in filled..<6 { empty.addLine(to: corners[(i + 1) % 6]) }
                if filled == 0 { empty.closeSubpath() }
                c.stroke(empty, with: .color(color), style: StrokeStyle(lineWidth: 8, lineCap: .butt, lineJoin: .miter))
                c.blendMode = .clear
                c.stroke(empty, with: .color(.black), style: StrokeStyle(lineWidth: 6, lineCap: .butt, lineJoin: .miter))
                c.blendMode = .normal
            }
            var edges = Path()
            for i in 0..<filled { edges.move(to: corners[i]); edges.addLine(to: corners[(i + 1) % 6]) }
            c.stroke(edges, with: .color(color), style: StrokeStyle(lineWidth: 8, lineCap: .square))
        }
        .allowsHitTesting(false)
    }
}

struct PanelHeader: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme
    let data: PanelData
    let status: PanelStatus
    var preview = false

    private var number: String {
        model.profiles.firstIndex(of: data.key).map { String(format: "%02d", $0 + 1) } ?? "--"
    }

    var body: some View {
        let name = model.title(data.key).uppercased()
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Canvas { context, _ in
                    context.translateBy(x: 2, y: 66)
                    context.stroke(glyphPath(number, font: PanelFont.outline(76)), with: .color(th.s), lineWidth: 2)
                }
                .frame(height: 76)
                .panelGlow(th.s, panelGlowStrong)
                PanelTape(color: th.s, moving: status.active).frame(height: 12)
            }
            .frame(width: 130)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    Text(verbatim: J("配置")).font(PanelFont.mark(40)).foregroundStyle(th.s)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(width: 80, height: 42)
                        .panelGlow(th.s, panelGlowStrong)
                    PanelTape(color: th.s, stripe: 6, moving: status.active).frame(width: 30)
                    let ls = model.layouts(data.key)
                    let rows = [model.viewed(data.key).flatMap { v in ls.firstIndex { $0.id == v.id } }
                                    .map { "\(U("Układ")) \($0 + 1)/\(ls.count) " + J(preview ? "閲覧" : "現") } ?? "\(U("Zestaw")): \(number)",
                                "\(U("Monitory")): \(data.monitors.count)"] + (data.connected ? [J("接続中")] : [])
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows, id: \.self) { Text(verbatim: $0) }
                    }
                    .font(PanelFont.mono()).foregroundStyle(th.s).lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail)
                    .help(rows.joined(separator: "\n"))
                }
                .frame(height: 42)
                Text(verbatim: name).font(PanelFont.ui(name.count > 22 ? 13 : 15, .bold)).tracking(0.5)
                    .foregroundStyle(th.k).lineLimit(2).frame(maxHeight: 34, alignment: .top)
                    .panelGlow(th.k, panelGlowMid)
            }
            .frame(width: 214, alignment: .leading)
            VStack(spacing: 5) {
                HStack(spacing: 0) {
                    Text(verbatim: status.kanji).font(PanelFont.mark(28)).foregroundStyle(.black)
                        .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(PanelScanned(color: status.color))
                        .panelBlink(status.active)
                        .frame(width: 66)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: status.word).font(PanelFont.ui(20, .bold)).tracking(0.8)
                        if preview, let onScreen = model.sets[data.key]?.current {
                            Button { model.viewedID = nil } label: { PanelHot { hot in
                                Text(verbatim: "↩ " + U("Wróć do „\(model.name(of: onScreen))”")).font(PanelFont.mono())
                                    .foregroundStyle(hot ? .black : status.color)
                                    .padding(.horizontal, 5)
                                    .background(PanelScanned(color: hot ? status.color : .black))
                                    .overlay(Rectangle().strokeBorder(status.color, lineWidth: 1))
                            } }
                            .buttonStyle(.plain)
                        } else {
                            Text(verbatim: status.sub).font(PanelFont.mono())
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail)
                    .help(status.word + " · " + status.sub)
                    .panelGlow(status.color, panelGlowSoft)   // the word and the line under it
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                // Double frame, which does not blink: a 1 pt line the content is cut to, 3 pt of
                // black, a 2 pt line, and a still glow in the state's color around it.
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(status.color, lineWidth: 1))
                .padding(5)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(status.color, lineWidth: 2)
                    .shadow(color: status.color.opacity(0.6), radius: 5))   // ponytail: one shadow on the line glows outwards and inwards; split in two if the inner glow must be weaker
                HStack {
                    Text(verbatim: status.top).font(PanelFont.ui(13, .bold)).tracking(2.6)
                    Spacer()
                    Text(verbatim: data.deviation).font(PanelFont.mono(11, .medium))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(PanelScanned(color: status.color))
                .panelBlink(status.active)
            }
            .foregroundStyle(status.color)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            // Honeycomb: number only, 5 per row; sets past the 10th are in the rail's list.
            ZStack(alignment: .topLeading) {
                ForEach(Array(model.profiles.prefix(10).enumerated()), id: \.element) { i, key in
                    let selected = key == data.key, connected = key == model.current
                    Button { model.selection = key } label: {
                        PanelSetHot(key: key) { hot in
                            Text(verbatim: String(format: "%02d", i + 1)).font(PanelFont.display(12))
                                .foregroundStyle(selected || hot ? .black : connected ? th.k : th.t)
                                .frame(width: 37, height: 29)
                                .background(PanelScanned(color: selected || hot && connected ? th.k : hot ? th.s : .black).clipShape(PanelHex()))
                                .panelBlink(connected && !hot)   // stands still, fully shown, under the pointer
                                .frame(width: 40, height: 32)
                                .background(PanelHex().fill(connected && !selected ? th.k : th.s))
                                .overlay(PanelHexEdges(count: model.layouts(key).count, color: th.s))
                                .overlay(PanelGlow(on: hot && selected, shape: PanelHex()))
                                .contentShape(PanelHex())
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.title(key) + ", " + U("Układy").lowercased() + ": \(model.layouts(key).count)")
                    .offset(x: CGFloat(i % 5) * 31 + 4, y: CGFloat(i / 5) * 34 + ((i % 5) % 2 == 1 ? 16 : 0))
                }
            }
            .frame(width: 172, height: 84, alignment: .topLeading)
            .padding(.top, 6)
        }
    }
}

/// Where the window is, in numbers: "02 > 01 > 02 > 03" and a cursor (set / layout / monitor
/// from the left / Space on it); the last one red when Enter could not go there.
struct PanelPath: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme

    var body: some View {
        let p = model.pathNumbers().map { String(format: "%02d", $0) }
        HStack(spacing: 0) {
            Text(verbatim: p.dropLast().map { $0 + " > " }.joined()).foregroundStyle(th.k)
            Text(verbatim: p.last ?? "").foregroundStyle(model.kbNote != nil ? th.e : th.k)
            th.k.frame(width: 8, height: 13).padding(.leading, 3).accessibilityHidden(true)
        }
        .font(PanelFont.mono(12, .bold)).lineLimit(1)
        .help(String(localized: "Zestaw > układ > monitor od lewej > przestrzeń"))
    }
}

// MARK: - Monitor zone

struct PanelZone: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme
    let data: PanelData
    let picked: Int
    @ObservedObject var state: PanelState

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Array(data.monitors.enumerated()), id: \.element.uuid) { i, m in tab(i, m) }
            }
            .frame(height: 26)
            if data.monitors.indices.contains(picked) {
                let m = data.monitors[picked]
                detail(m)
                if m.tiles.isEmpty {
                    Text(data.hasSave ? "Tylko biurka" : "Ten zestaw nie ma zapisu. Ułóż przestrzenie i kliknij „Zapisz obecny układ”.")
                        .font(PanelFont.mono()).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    GeometryReader { geo in
                        // Tiles take what they need, the connection field keeps at least 66 pt.
                        let perRow = max(1, Int((geo.size.width + 8) / 132))
                        let rows = (m.tiles.count + perRow - 1) / perRow
                        let wanted = CGFloat(20 + rows * 48 - 8)
                        VStack(spacing: 6) {
                            ScrollView(.vertical) {
                                DragGrid(ds: model.dragState, display: m.uuid, tiles: m.tiles, minWidth: 124,
                                         preview: model.isPreview(data.key), holeColor: th.k, holeRadius: 2,
                                         trailing: (data.connected && !model.isPreview(data.key) && data.redApps > 1
                                            ? [AnyView(PanelRestoreAll(th: th, count: data.redApps, enabled: !model.busy && model.trusted) { model.restoreNow(openApps: true) })] : [])
                                            + (data.connected && !model.isPreview(data.key) && desktopWindowsSupported
                                            ? [AnyView(PanelAddDesktop(th: th, enabled: !model.busy) { model.addDesktop(on: m.uuid) })] : []),
                                         ghost: { i in AnyView(PanelDragPreview(th: th, tile: m.tiles[i], width: { [ds = model.dragState] in ds.frames[m.uuid]?[i]?.width })) }) { i in
                                    tile(m.tiles[i])
                                }
                                .padding(.top, 20)
                            }
                            .frame(height: max(60, min(wanted, geo.size.height - 72)))
                            PanelField(th: th, monitor: m, connected: data.connected, hover: state.hover) { state.pointField($0) }
                                .overlay(alignment: .top) {
                                    Rectangle().stroke(th.s, style: StrokeStyle(lineWidth: 1, dash: [4, 3])).frame(height: 1)
                                }
                        }
                        .overlayPreferenceValue(PanelTileBounds.self) { anchors in windowPlan(m, anchors) }
                        .overlay(alignment: .top) {   // why a drop moved nothing
                            if let note = model.dropNote {
                                Text(verbatim: "■ " + note.uppercased()).font(PanelFont.mono()).foregroundStyle(th.e)
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Color.black).overlay(Rectangle().strokeBorder(th.e, lineWidth: 1))
                            }
                        }
                    }
                }
            } else {
                Text("Wybierz zestaw monitorów").font(PanelFont.mono()).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 6)
        .overlay(alignment: .top) { th.s.frame(height: 1) }
    }

    /// A desktop's window plan (design WH): over the grid, under the desktop under the pointer or
    /// picked with the arrows, 6 pt off it; above it or right-aligned where it would not fit.
    @ViewBuilder private func windowPlan(_ m: PanelMonitor, _ anchors: [Int: Anchor<CGRect>]) -> some View {
        let keyed = model.kbMonitor == m.uuid ? model.kbTile.flatMap { m.tiles.indices.contains($0) ? m.tiles[$0] : nil } : nil
        let t = m.tiles.first { $0.index == state.tileHover } ?? keyed
        if let t, t.entry.isDesktop, !t.windows.isEmpty, let anchor = anchors[t.index] {
            GeometryReader { g in
                let r = g[anchor], size = PanelWindowPlan.size(t)
                let x = r.minX + size.width <= g.size.width ? r.minX : max(0, r.maxX - size.width)
                let y = r.maxY + 6 + size.height <= g.size.height ? r.maxY + 6 : max(0, r.minY - 6 - size.height)
                PanelWindowPlan(th: th, tile: t).offset(x: x, y: y)
            }
            .allowsHitTesting(false)
        }
    }

    /// Same actions as the normal look: click marks the tile, double click shows its Space,
    /// ↗ on a missing app opens it and restores.
    private func tile(_ t: PanelTile) -> some View {
        let openable = data.connected && !t.entry.isDesktop && (t.state == .missing || t.state == .noFullScreen)
        // A full-screen app on screen (not a preview): its window, for the minimize segment.
        let fullScreen = data.connected && !model.isPreview(data.key) && !t.entry.isDesktop
            ? t.space.flatMap { id in model.liveSpaces[data.monitors[picked].uuid]?.first { $0.id == id }?.window } : nil
        let closable = data.connected ? model.closable(t, on: data.monitors[picked].uuid) : nil
        let keyed = model.kbMonitor == data.monitors[picked].uuid && model.kbTile.map { data.monitors[picked].tiles.indices.contains($0) && data.monitors[picked].tiles[$0].index == t.index } == true
        return PanelTileView(th: th, tile: t, lit: state.hover == t.index,
                             picked: keyed || (model.kbTile == nil && t.space != nil && t.space == model.pickedSpace), keyed: keyed,
                             open: openable ? { model.restoreNow(openApps: true, only: t.entry.bundleID) } : nil,
                             openEnabled: !model.busy && model.trusted,
                             minimize: fullScreen.map { w in { model.minimizeFullScreen(w) } },
                             close: closable.map { id in { model.closeDesktop(id) } }, display: data.monitors[picked].uuid)
            .anchorPreference(key: PanelTileBounds.self, value: .bounds) { [t.index: $0] }
            .onHover { inside in
                state.point(t.index, inside)
                if inside { state.tileHover = t.index } else if state.tileHover == t.index { state.tileHover = nil }
            }
            .onTapGesture(count: 2) { if let id = t.space { DispatchQueue.global().async { _ = goTo(id) } } }
            .simultaneousGesture(TapGesture().onEnded { model.kbTile = nil; model.kbNote = nil; if let id = t.space { model.pickedSpace = id } })
            .help(t.space == nil ? "" : String(localized: "Kliknij dwa razy, żeby przejść do tej przestrzeni"))
            // VoiceOver as in the normal look: the tile goes to its Space, a missing app opens.
            .accessibilityAddTraits(t.space != nil ? .isButton : [])
            .accessibilityAction { if let id = t.space { DispatchQueue.global().async { _ = goTo(id) } } }
            .accessibilityHint(t.space != nil ? Text("Przejdź do tej przestrzeni") : Text(verbatim: ""))
            .accessibilityActions {
                if openable && !model.busy && model.trusted {
                    Button("Otwórz apkę") { model.restoreNow(openApps: true, only: t.entry.bundleID) }
                }
                if let w = fullScreen { Button(String(localized: "Zminimalizuj okno: \(t.entry.app)")) { model.minimizeFullScreen(w) } }
                if let closable, !model.busy && model.trusted { Button("Zamknij puste biurko") { model.closeDesktop(closable) } }
            }
    }

    private func tab(_ i: Int, _ m: PanelMonitor) -> some View {
        let selected = i == picked
        let color = selected ? th.k : m.hasError ? th.e : m.differs ? th.w : th.k
        let number = String(format: "%02d", i + 1)
        return Button { state.monitorPick[data.key] = m.uuid; state.hover = nil; model.clearKeyboard() } label: { PanelHot { hot in
            HStack(spacing: 6) {
                Text(verbatim: (data.monitors.count >= 3 ? "" : (J("画面") + " ")) + number + " · " + m.name)
                    .font(PanelFont.ui(data.monitors.count >= 3 ? 11 : 12, .bold)).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: "\(m.tiles.count) · " + (m.diffs > 0 ? U("\(m.diffs) różn.") : m.differs ? "≠" : "OK"))
                    .font(PanelFont.mono(11, .medium)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(selected || hot ? .black : color)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PanelScanned(color: selected || hot ? color : .black))
            .overlay(Rectangle().strokeBorder(color, lineWidth: selected || m.differs ? 1.5 : 1))
            .overlay(PanelGlow(on: hot && selected, shape: Rectangle()))
            .overlay(Rectangle().stroke(th.k, lineWidth: 2).padding(-3).opacity(model.kbMonitor == m.uuid ? 1 : 0))   // framed by ← / →
            .contentShape(Rectangle())
        } }
        .buttonStyle(.plain)
        // A dragged tile over another monitor's tab opens that monitor (one at a time here);
        // let go on the tab: the end of its bar.
        .onDrop(of: [.text], delegate: MonitorTabDrop(model: model, display: m.uuid, tiles: m.tiles) {
            if state.monitorPick[data.key] != m.uuid { state.monitorPick[data.key] = m.uuid; state.hover = nil }
        })
    }

    /// The hovered tile in full; with nothing hovered, the monitor's first difference.
    private func detail(_ m: PanelMonitor) -> some View {
        let keyed = model.kbMonitor == m.uuid ? model.kbTile.flatMap { k in m.tiles.first { $0.index == k } } : nil   // picked with the keyboard
        let t = m.tiles.first { $0.index == state.hover } ?? keyed ?? m.tiles.first { $0.state != .ok } ?? m.tiles.first
        let name = t.map { $0.entry.isDesktop ? String(localized: "Biurko") : $0.entry.app } ?? ""
        let title = t.map { $0.entry.title.isEmpty ? "" : " — " + $0.entry.title } ?? ""
        let window = t?.entry.window.map { " · #\($0)" } ?? ""
        let pointed = t.map { $0.index == state.hover } ?? false   // under the pointer: the number on its state color
        return HStack(spacing: 10) {
            Text(verbatim: t?.num ?? "--").font(PanelFont.display(11)).foregroundStyle(pointed ? .black : th.k)
                .padding(.horizontal, 5).frame(height: 16)
                .background(pointed ? t.map { PanelScanned(color: $0.ring(th)) } : nil)
                .padding(.horizontal, -5)
            Text(verbatim: name + title + window).foregroundStyle(.white).truncationMode(.tail)
            Spacer(minLength: 0)
            if let note = model.kbNote, keyed != nil, t?.index == keyed?.index {   // why Enter did not go there
                Text(verbatim: U(String.LocalizationValue(note))).foregroundStyle(.black).padding(.horizontal, 5)
                    .background(th.e).fixedSize()
            } else if let t { Text(verbatim: t.word + " " + t.kanji).foregroundStyle(t.color(th)).fixedSize() }
        }
        .font(PanelFont.mono()).lineLimit(1)
        .padding(.horizontal, 8)
        .frame(height: 22)
        .overlay(Rectangle().strokeBorder(th.s, lineWidth: 1))
    }
}

/// The neon look's monitor tab under a dragged tile (docs/app.md, "Przeciąganie kafelków").
struct MonitorTabDrop: DropDelegate {
    let model: Model
    let display: String
    let tiles: [PanelTile]
    let open: () -> Void

    func validateDrop(info: DropInfo) -> Bool { model.dragState.drag != nil }
    func dropEntered(info: DropInfo) { open() }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        model.drop(on: display, left: tiles.map(\.space), right: [])
        return true
    }
}

struct PanelTileView: View {
    let th: PanelTheme
    let tile: PanelTile
    var lit = false   // pointer over this Space: a ring around the bar, nothing else changes
    var picked = false   // clicked once (double click goes there): the same ring, kept
    var keyed = false    // picked with the arrows: the ring white (design WH 3)
    var open: (() -> Void)? = nil   // a missing app: the end of the bar is a button that opens it
    var openEnabled = true
    var minimize: (() -> Void)? = nil   // a full-screen app on screen: under the pointer the end of the bar minimizes it
    var close: (() -> Void)? = nil   // an empty desktop: under the pointer the end of the bar closes it (the normal look's ✕)
    /// What the end of the bar does now, if anything.
    private var segment: (kind: Segment, action: () -> Void)? {
        if let open { return (.open, open) }
        guard lit else { return nil }
        return minimize.map { (.minimize, $0) } ?? close.map { (.close, $0) }
    }
    private enum Segment { case open, minimize, close }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var display = ""

    var body: some View { bars }

    /// A desktop with windows: its plaque in the color of its worst window (design WH);
    /// an empty desktop: "PUSTE", dimmed (with desktop windows on).
    private var worst: WindowState? { tile.entry.isDesktop && tile.state == .ok ? tile.windowsWorst : nil }
    private var empty: Bool { tile.entry.isDesktop && tile.state == .ok && tile.windows.isEmpty && desktopWindowsSupported }
    private var nameColor: Color { tile.state == .moved ? th.w : tile.state == .unsaved ? .black : tile.isError ? th.e : tile.entry.isDesktop ? plaque : .black }
    private var plaque: Color { worst.map { $0 == .missing ? th.e : $0 == .ok ? th.k : th.w } ?? th.k }

    static func windowColor(_ s: WindowState, _ th: PanelTheme) -> Color {
        switch s {
        case .ok: th.s
        case .elsewhere, .moved, .unsaved, .guest: th.w
        case .missing: th.e
        }
    }

    private var bars: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(verbatim: tile.num).font(PanelFont.display(14)).lineLimit(1).minimumScaleFactor(0.6).frame(width: 24, height: 22, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    if worst != nil {
                        PanelNames(names: tile.windowApps, font: PanelFont.ui(13, .bold), measure: PanelFont.nsUI(13), tracking: 0.5)
                    } else {
                        PanelSlide(text: empty ? U("Puste") : tile.app, font: PanelFont.ui(13, .bold), measure: PanelFont.nsUI(13), tracking: 0.5, color: nameColor, tiltedAt: 8, on: lit)
                    }
                }
                    .foregroundStyle(nameColor)
                    .opacity(empty ? 0.6 : 1)
                    .padding(.leading, 8).padding(.trailing, segment == nil ? 8 : 30)   // the name ends 6 pt before the segment
                    .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                    .background(bar)
                    .overlay(alignment: .trailing) {
                        if let segment { endSegment(segment.kind, segment.action) }
                    }
                    .overlay(Rectangle().stroke(keyed ? (th.e == .white ? th.k : .white) : tile.ring(th), lineWidth: 2).padding(-3).opacity(lit || picked ? 1 : 0))   // 2 pt, 2 pt off the bar
                HStack(spacing: 6) {
                    PanelSlide(text: tile.state == .ok ? tile.entry.title : tile.word, font: PanelFont.mono(), measure: PanelFont.nsMono(11), color: tile.color(th), tiltedAt: 8, on: lit)
                        .foregroundStyle(tile.color(th))
                    if let worst {   // window count and the worst state's mark
                        Text(verbatim: "\(tile.windows.count)" + (worst == .ok ? "" : " " + worst.sign))
                            .font(PanelFont.mono(11, .medium)).foregroundStyle(worst == .ok ? th.t : plaque).fixedSize()
                    }
                }
                .padding(.leading, 8).frame(height: 15)
            }
            .transformEffect(CGAffineTransform(a: 1, b: -PanelHatch.tilt, c: 0, d: 1, tx: 0, ty: 0))   // bar tilted 5°
            .background(alignment: .top) {
                if tile.isError {
                    PanelHatch(color: th.e.opacity(0.2)).frame(height: 22 + PanelHatch.rise).offset(y: -PanelHatch.rise)
                }
            }
        }
        .frame(height: 40, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .linear(duration: 0.075), value: lit)
    }

    /// Design RO variant A: the last 24 pt of the bar, inside its outline, tilted with it. Black
    /// over the stripes, a 1.5 pt line on the left, a drawn arrow; hover inverts like every panel
    /// button; disabled dims the arrow only. The same segment in the bar's color, shown under the
    /// pointer: a dash minimizes a full-screen app (the normal look's yellow button), a ✕ closes an
    /// empty desktop.
    private func endSegment(_ kind: Segment, _ action: @escaping () -> Void) -> some View {
        let inset: CGFloat = tile.state == .missing ? 1.5 : 2
        let color = kind == .open ? th.e : kind == .close && tile.state != .ok ? th.w : th.k
        let enabled = kind == .minimize || openEnabled
        let label = switch kind {
        case .open: String(localized: "Otwórz apkę")
        case .minimize: String(localized: "Zminimalizuj okno: \(tile.entry.app)")
        case .close: String(localized: "Zamknij puste biurko")
        }
        return Button(action: action) { PanelHot(enabled: enabled) { hot in
            Group {
                switch kind {
                case .minimize: Rectangle().fill(hot ? Color.black : color).frame(width: 10, height: 1.8)
                case .open: PanelOpenArrow().stroke(hot ? Color.black : color, style: StrokeStyle(lineWidth: 1.8, lineCap: .square))
                case .close: PanelCross().stroke(hot ? Color.black : color, style: StrokeStyle(lineWidth: 1.8, lineCap: .square))
                }
            }
                .frame(width: 11, height: 11)
                .opacity(enabled ? 1 : 0.35)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(hot ? AnyView(PanelScanned(color: color)) : AnyView(Color.black))
                .overlay(alignment: .leading) { color.frame(width: 1.5) }
                .contentShape(Rectangle())
        } }
        .buttonStyle(.plain)
        .allowsHitTesting(enabled)   // not .disabled: that would dim the black and the line too
        .accessibilityAddTraits(enabled ? [] : .isStaticText)
        .accessibilityLabel(label)
        .frame(width: 24 - inset)
        .padding([.top, .bottom, .trailing], inset)
        .help(kind == .open ? String(localized: "Otwórz, włącz pełny ekran i ustaw jak w zapisie (przywraca cały układ)") : label)
    }

    /// State by shape, not only color: full bar, outline, excess color, outline with running stripes.
    @ViewBuilder private var bar: some View {
        switch tile.state {
        case .unsaved: PanelScanned(color: th.w)
        case .moved: Rectangle().strokeBorder(th.w, lineWidth: 2)
        case .missing, .noFullScreen:
            Rectangle().strokeBorder(th.e, lineWidth: tile.state == .missing ? 1.5 : 2)   // the stripes: PanelHatch, behind
        case .ok:
            if empty { Rectangle().strokeBorder(th.k.opacity(0.6), lineWidth: 1) }
            else if tile.entry.isDesktop { Rectangle().strokeBorder(plaque, lineWidth: 2) } else { PanelScanned(color: th.k) }
        }
    }
}

/// What follows the pointer while a neon tile is dragged: the tile itself, as wide as in the grid,
/// on the panel's black. `width` is asked when the drag starts (frames come after the first layout).
struct PanelDragPreview: View {
    let th: PanelTheme
    let tile: PanelTile
    let width: () -> CGFloat?

    var body: some View {
        PanelTileView(th: th, tile: tile)
            .environment(\.panelStill, true)
            .frame(width: width() ?? 124)
            .padding(EdgeInsets(top: 14, leading: 8, bottom: 4, trailing: 8))   // the tilted bar rises past the top right corner
            .background(Color.black)
            .overlay(Rectangle().strokeBorder(th.k, lineWidth: 1))
            .environment(\.colorScheme, .dark)
    }
}

/// Several red apps (closed or minimized): after the last tile, a red bar like theirs, "↗ PRZYWRÓĆ"
/// over "WSZYSTKIE · N"; the normal look's "Przywróć wszystkie" under the monitors.
struct PanelRestoreAll: View {
    let th: PanelTheme
    let count: Int
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Color.clear.frame(width: 24, height: 22)   // where a tile's number stands
            Button(action: action) { PanelHot(enabled: enabled) { hot in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        PanelOpenArrow().stroke(hot ? Color.black : th.e, style: StrokeStyle(lineWidth: 1.8, lineCap: .square)).frame(width: 11, height: 11)
                        Text(verbatim: U("Przywróć")).font(PanelFont.ui(13, .bold)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.6)   // a tile is 124 pt at the least
                    }
                    .foregroundStyle(hot ? Color.black : th.e)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                    .background(hot ? AnyView(PanelScanned(color: th.e)) : AnyView(Rectangle().strokeBorder(th.e, lineWidth: 2)))
                    Text(verbatim: U("Wszystkie") + " · \(count)").font(PanelFont.mono()).foregroundStyle(th.e).lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.leading, 8).frame(height: 15)
                }
                .opacity(enabled ? 1 : 0.35)
                .transformEffect(CGAffineTransform(a: 1, b: -PanelHatch.tilt, c: 0, d: 1, tx: 0, ty: 0))   // tilted like the bars
                .background(alignment: .top) { PanelHatch(color: th.e.opacity(0.2)).frame(height: 22 + PanelHatch.rise).offset(y: -PanelHatch.rise) }
                .contentShape(Rectangle())
            } }
            .buttonStyle(.plain)
            .allowsHitTesting(enabled)
        }
        .frame(height: 40, alignment: .top)
        .help("Otwiera zamknięte apki z zapisu i włącza im pełny ekran, potem ustawia przestrzenie (jak „Przywróć z brakującymi”)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Przywróć wszystkie (\(count))"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { action() } }
    }
}

/// After a monitor's tiles, as Mission Control's "+": "+ BIURKO" over "NOWE", the empty desktop's
/// dim outline dashed; hover inverts like every panel button.
struct PanelAddDesktop: View {
    let th: PanelTheme
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(verbatim: "+").font(PanelFont.display(14)).foregroundStyle(th.k.opacity(0.6)).frame(width: 24, height: 22, alignment: .leading)
            Button(action: action) { PanelHot(enabled: enabled) { hot in
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "+ " + U("Biurko")).font(PanelFont.ui(13, .bold)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(hot ? Color.black : th.k)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                        .background(hot ? AnyView(PanelScanned(color: th.k)) : AnyView(Rectangle().strokeBorder(th.k.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))))
                    Text(verbatim: U("Nowe")).font(PanelFont.mono()).foregroundStyle(th.k.opacity(0.6)).lineLimit(1)
                        .padding(.leading, 8).frame(height: 15)
                }
                .opacity(enabled ? 1 : 0.35)
                .transformEffect(CGAffineTransform(a: 1, b: -PanelHatch.tilt, c: 0, d: 1, tx: 0, ty: 0))   // tilted like the bars
                .contentShape(Rectangle())
            } }
            .buttonStyle(.plain)
            .allowsHitTesting(enabled)
        }
        .frame(height: 40, alignment: .top)
        .help("Dodaje puste biurko na końcu tego monitora, jak „+” w Mission Control")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Nowe biurko"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { action() } }
    }
}

/// Where each tile of the grid is, for the window plan drawn over the grid.
struct PanelTileBounds: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// A desktop's apps on its plaque (design WH): as many whole names as fit, the rest "+N";
/// when not even the first fits, it is cut with "…" and "+N" stays.
struct PanelNames: View {
    let names: [String]
    let font: Font
    let measure: NSFont
    var tracking: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let width = { (t: String) in NSAttributedString(string: t, attributes: [.font: measure, .kern: tracking]).size().width }
            let rest = { (k: Int) in names.count > k ? " +\(names.count - k)" : "" }
            let k = (1...max(1, names.count)).reversed().first { width(names.prefix($0).joined(separator: ", ") + rest($0)) <= geo.size.width }
            HStack(spacing: 0) {
                if let k {
                    Text(verbatim: names.prefix(k).joined(separator: ", ") + rest(k))
                } else {
                    Text(verbatim: names.first ?? "").truncationMode(.tail)
                    Text(verbatim: rest(1)).fixedSize()
                }
            }
            .font(font).tracking(tracking).lineLimit(1)
            .frame(maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// A desktop's windows over the grid (design WH, plan of version A): the screen with every
/// window numbered from the front, the legend beside it (number, app, mark), its state by line.
struct PanelWindowPlan: View {
    let th: PanelTheme
    let tile: PanelTile
    static let width: CGFloat = 262
    static func size(_ t: PanelTile) -> CGSize {
        CGSize(width: width, height: 8 + 14 + 6 + max(60, CGFloat(min(t.windows.count, 9)) * 13) + 8)
    }

    var body: some View {
        let worst = tile.windowsWorst ?? .ok
        let diffs = tile.windows.filter { $0.state != .ok }.count
        let color = worst == .missing ? th.e : worst == .ok ? th.k : th.w
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: J("窓") + " " + U("Biurko") + " " + tile.num).foregroundStyle(th.t)
                Spacer(minLength: 6)
                Text(verbatim: U("Okna") + " \(tile.windows.count)" + (diffs > 0 ? " · " + U("\(diffs) różn.") : "")).foregroundStyle(color)
            }
            .font(PanelFont.mono(10, .bold)).lineLimit(1).frame(height: 14)
            HStack(alignment: .top, spacing: 10) {
                plan.frame(width: 96, height: 60)
                legend
            }
        }
        .padding(8)
        .frame(width: Self.width, alignment: .topLeading)
        .background(Color.black)
        .overlay(Rectangle().strokeBorder(th.s, lineWidth: 1.5))
        .shadow(color: th.s.opacity(0.7), radius: 8)
        .accessibilityHidden(true)   // the tile's label names the windows
    }

    private func color(_ s: WindowState) -> Color { s == .ok ? th.s : s == .missing ? th.e : th.w }

    /// The other desktop after the mark (design WH): "→01" where an elsewhere window stands now,
    /// "←01" where a guest is saved; "→02·01" on monitor 02.
    static func ref(_ t: WindowTile) -> String {
        guard let o = t.other else { return "" }
        let place = (o.monitor.map { String(format: "%02d·", $0) } ?? "") + String(format: "%02d", o.desk)
        return (t.state == .guest ? "←" : "→") + place
    }

    /// Each window's number in its middle, front first; a number that would cover one already
    /// placed (windows of one size in one place) moves a line down, up or a step aside.
    static func numberSpots(_ frames: [CGRect], in size: CGSize) -> [CGPoint] {
        let clamp = { (p: CGPoint) in CGPoint(x: min(max(p.x, 6), size.width - 6), y: min(max(p.y, 7), size.height - 7)) }
        let steps: [(CGFloat, CGFloat)] = [(0, 0), (0, 13), (0, -13), (12, 0), (-12, 0), (12, 13), (-12, 13), (12, -13), (-12, -13)]
        var placed: [CGPoint] = []
        for f in frames {
            let mid = CGPoint(x: (max(0, f.minX) + min(1, f.width) / 2) * size.width, y: (max(0, f.minY) + min(1, f.height) / 2) * size.height)
            let free = steps.lazy.map { clamp(CGPoint(x: mid.x + $0.0, y: mid.y + $0.1)) }
                .first { p in !placed.contains { abs($0.x - p.x) < 11 && abs($0.y - p.y) < 12 } }
            placed.append(free ?? clamp(mid))
        }
        return placed
    }

    private var plan: some View {
        GeometryReader { g in
            // Minimized windows in a Dock strip along the bottom, numbered like the legend (design A,
            // 2026-12-14): drawn at their last place they covered the open windows.
            let listed = Array(tile.windows.prefix(8).enumerated())
            let shown = listed.filter { !$0.element.minimized }, docked = listed.filter(\.element.minimized)
            let dock: CGFloat = docked.isEmpty ? 0 : 16
            let h = g.size.height - dock
            ZStack(alignment: .topLeading) {
                let rect = { (f: CGRect) in CGRect(x: max(0, f.minX) * g.size.width, y: max(0, f.minY) * h,
                                                   width: max(10, min(1, f.width) * g.size.width), height: max(9, min(1, f.height) * h)) }
                ForEach(shown.reversed(), id: \.offset) { i, t in
                    let r = rect(t.now ?? t.window.frame)
                    let dash: [CGFloat] = switch t.state { case .elsewhere, .missing: [3, 2]; case .guest: [1, 2]; default: [] }
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(t.state == .unsaved ? th.w.opacity(0.25) : .black)
                        Rectangle().strokeBorder(color(t.state), style: StrokeStyle(lineWidth: 1, dash: dash))
                    }
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
                }
                // A moved window's saved place (design WH 2): a thin dashed outline over the windows.
                ForEach(shown, id: \.offset) { _, t in
                    if t.now != nil {
                        let r = rect(t.window.frame)
                        Rectangle().strokeBorder(color(t.state).opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                    }
                }
                // Numbers over all windows, in the middle of each: a window behind keeps its number in sight.
                let spots = Self.numberSpots(shown.map { $0.element.now ?? $0.element.window.frame }, in: CGSize(width: g.size.width, height: h))
                ForEach(Array(shown.enumerated()), id: \.offset) { k, w in
                    Text(verbatim: "\(w.offset + 1)").font(PanelFont.mono(11, .bold)).foregroundStyle(color(w.element.state))
                        .padding(.horizontal, 2).background(Color.black)
                        .position(spots[k])
                }
                if !docked.isEmpty {
                    HStack(spacing: 3) {
                        Spacer(minLength: 0)
                        Rectangle().fill(th.s).frame(width: 1, height: 10).padding(.trailing, 2)
                        ForEach(docked, id: \.offset) { i, t in
                            Text(verbatim: "\(i + 1)").font(PanelFont.mono(9, .bold)).foregroundStyle(color(t.state))
                                .frame(width: 16, height: 11)
                                .overlay(Rectangle().strokeBorder(color(t.state), lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 4)
                    .frame(width: g.size.width, height: dock)
                    .overlay(alignment: .top) { Rectangle().fill(th.s.opacity(0.6)).frame(height: 1) }
                    .offset(y: h)
                }
            }
        }
        .clipped()
        .overlay(Rectangle().strokeBorder(th.s.opacity(0.6), lineWidth: 1))
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tile.windows.prefix(8).enumerated()), id: \.offset) { i, t in
                HStack(spacing: 6) {
                    Text(verbatim: "\(i + 1)").foregroundStyle(color(t.state)).frame(width: 10, alignment: .leading)
                    Text(verbatim: t.window.app.uppercased()).foregroundStyle(th.t).truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(verbatim: t.state.sign + Self.ref(t)).foregroundStyle(color(t.state)).fixedSize()
                }
                .frame(height: 13)
            }
            if tile.windows.count > 8 {
                Text(verbatim: "+\(tile.windows.count - 8)").foregroundStyle(th.t).frame(height: 13)
            }
        }
        .font(PanelFont.mono(10, .medium)).lineLimit(1)
    }
}

/// Open arrow, drawn on a 10×10 grid: the diagonal, then the head in the top right corner.
struct PanelOpenArrow: Shape {
    func path(in r: CGRect) -> Path {
        let x = { (v: CGFloat) in r.minX + v / 10 * r.width }, y = { (v: CGFloat) in r.minY + v / 10 * r.height }
        var p = Path()
        p.move(to: CGPoint(x: x(2), y: y(8))); p.addLine(to: CGPoint(x: x(8), y: y(2)))
        p.move(to: CGPoint(x: x(3.6), y: y(2))); p.addLine(to: CGPoint(x: x(8), y: y(2))); p.addLine(to: CGPoint(x: x(8), y: y(6.4)))
        return p
    }
}

/// The ✕ that closes an empty desktop, drawn as strong as the arrow.
struct PanelCross: Shape {
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: r.width * 0.2, dy: r.height * 0.2)
        var p = Path()
        p.move(to: CGPoint(x: b.minX, y: b.minY)); p.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        p.move(to: CGPoint(x: b.minX, y: b.maxY)); p.addLine(to: CGPoint(x: b.maxX, y: b.minY))
        return p
    }
}

/// One line of a tile. Too long: cut with "…"; under the pointer it slides to its end, waits,
/// slides back and again, while the pointer stays. Only the hovered tile moves (a whole bar of
/// sliding names is noise); with Reduce Motion it stays cut and the detail strip has it whole.
struct PanelSlide: View {
    let text: String
    let font: Font
    let measure: NSFont   // the same face as `font`
    var tracking: CGFloat = 0
    let color: Color   // the sliding line is a layer, which does not take the view's foreground style
    /// The line's x in a bar tilted by SwiftUI, which the layer does not follow: it tilts itself.
    var tiltedAt: CGFloat? = nil
    let on: Bool
    @Environment(\.panelStill) private var still

    var body: some View {
        GeometryReader { geo in
            let full = NSAttributedString(string: text, attributes: [.font: measure, .kern: tracking]).size().width
            let over = max(0, ceil(full) - geo.size.width)
            Group {
                if on && !still && over > 0 {
                    PanelLayers(key: "\(text)|\(color)|\(over)") { layer, size in
                        let string = NSAttributedString(string: text, attributes: [.font: measure, .kern: tracking, .foregroundColor: NSColor(color)])
                        let line = CATextLayer()
                        line.string = string
                        line.frame = CGRect(x: 0, y: ((size.height - string.size().height) / 2).rounded(), width: ceil(full), height: ceil(string.size().height))
                        let clip = CALayer()   // the line's own frame, tilted with it
                        clip.frame = CGRect(origin: .zero, size: size)
                        clip.masksToBounds = true
                        clip.addSublayer(line)
                        let tilt = CALayer()
                        tilt.anchorPoint = .zero
                        tilt.frame = clip.frame
                        if let x = tiltedAt {
                            layer.masksToBounds = false
                            tilt.sublayerTransform = CATransform3DMakeAffineTransform(CGAffineTransform(a: 1, b: -PanelHatch.tilt, c: 0, d: 1, tx: 0, ty: -PanelHatch.tilt * x))
                        }
                        tilt.addSublayer(clip)
                        layer.addSublayer(tilt)
                        // Waits 0.5 s, slides to its end at 40 pt/s, waits 1.2 s, slides back.
                        let run = Double(over) / 40, total = 1.7 + 2 * run
                        let slide = CAKeyframeAnimation(keyPath: "transform.translation.x")
                        slide.values = [0, 0, -over, -over, 0]
                        slide.keyTimes = [0, 0.5, 0.5 + run, 1.7 + run, total].map { NSNumber(value: $0 / total) }
                        slide.duration = total
                        slide.repeatCount = .infinity
                        if panelFrameRate > 0 { slide.preferredFrameRateRange = CAFrameRateRange(minimum: panelFrameRate, maximum: panelFrameRate, preferred: panelFrameRate) }
                        line.add(slide, forKey: "slide")
                    }
                } else {
                    Text(verbatim: text).lineLimit(1)
                }
            }
            .font(font).tracking(tracking)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
        .clipped()
    }
}

/// Saved order above, the bar now below, a line for each Space in both; bars with both counts.
struct PanelField: View {
    let th: PanelTheme
    let monitor: PanelMonitor
    let connected: Bool
    var hover: Int? = nil                          // tile index of the Space under the pointer
    var onHover: (Int?) -> Void = { _ in }         // the Space whose cell the pointer is over, nil for none
    @Environment(\.panelStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack {
                PanelLayers(key: "\(th.s)|\(monitor.links.map { "\($0.0)-\($0.1)" })|\(monitor.top.count)|\(monitor.bottom.count)|\(still)", build: moving)
                Canvas { context, size in draw(&context, size) }
                if connected { lost(geo.size) } else { noData(geo.size) }
                highlight(geo.size)
            }
            .animation(reduceMotion ? nil : .linear(duration: 0.075), value: hover)
            .onContinuousHover { phase in   // the cells only answer the pointer, they are not buttons
                if case .active(let at) = phase { onHover(tile(at: at, geo.size)) } else { onHover(nil) }
            }
        }
        .frame(minHeight: 66, maxHeight: .infinity)
        .accessibilityHidden(true)   // the tiles above say the same in words
    }

    private func topCell(_ i: Int, _ size: CGSize) -> CGRect { CGRect(x: layout(size).fx(i) - 12, y: 4, width: 24, height: 18) }
    private func bottomCell(_ j: Int, _ size: CGSize) -> CGRect { CGRect(x: layout(size).fx(j) - 12, y: size.height - 20, width: 24, height: 18) }

    private func tile(at point: CGPoint, _ size: CGSize) -> Int? {
        if let i = monitor.top.indices.first(where: { topCell($0, size).contains(point) }) { return monitor.tile(top: i) }
        if let j = monitor.bottom.indices.first(where: { bottomCell($0, size).contains(point) }) { return monitor.tile(bottom: j) }
        return nil
    }

    /// "SIGNAL LOST" where the line of a Space that is not open breaks off. Always in English.
    /// Left out when the plates would not fit: past 10 columns, columns closer than a plate and
    /// 6 pt, or no room above the now row; the broken line alone stays then.
    @ViewBuilder private func lost(_ size: CGSize) -> some View {
        let (fieldW, y0, y1, fx) = layout(size), h = y1 - y0, top = y0 + h * 0.4
        let columns = max(monitor.top.count, monitor.bottom.count, 1)
        let plate = CGSize(width: 54, height: 28)
        let missing = monitor.top.indices.filter { i in monitor.tile(top: i).map { monitor.tiles[$0].state == .missing } ?? false }
        if columns <= 10, (fieldW - 76) / CGFloat(columns) >= plate.width + 6, top + plate.height <= size.height - 22 {
            ForEach(missing, id: \.self) { i in
                VStack(spacing: 0) {
                    Text(verbatim: "SIGNAL").frame(height: 10)
                    Text(verbatim: "LOST").frame(height: 10)
                }
                .font(PanelFont.ui(10, .bold)).tracking(0.6).foregroundStyle(th.e)
                .frame(width: plate.width - 6, height: plate.height - 6)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(th.e, lineWidth: 1))
                .padding(3)   // 1.5 pt of black, then the 1.5 pt outer line
                .background(RoundedRectangle(cornerRadius: 5).fill(.black))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(th.e, lineWidth: 1.5).shadow(color: th.e.opacity(0.6), radius: 3))
                .panelBlink(true)   // the status block's clock: all plates together with it
                .position(x: fx(i), y: top + plate.height / 2)
                .allowsHitTesting(false)
            }
        }
    }

    /// A set that is not connected has no now row and no lines: "NO DATA" (always in English)
    /// with a turning sign in the middle of the empty field, smaller in a low field.
    @ViewBuilder private func noData(_ size: CGSize) -> some View {
        let (fieldW, y0, y1, _) = layout(size), room = y1 - y0 - 8
        if room >= 14 {
            let sign = room >= 24, scale = min(1, room / (sign ? 48 : 40))
            HStack(spacing: 14) {
                if sign {
                    PanelLayers(key: "\(th.s)|\(still)") { layer, size in
                        let u = size.width / 100, turning = CALayer()
                        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * u, y: y * u) }
                        func lines(_ points: [[CGFloat]], close: Bool = false) -> Path {
                            Path { p in
                                for l in points {
                                    p.addLines(stride(from: 0, to: l.count, by: 2).map { at(l[$0], l[$0 + 1]) })
                                    if close { p.closeSubpath() }
                                }
                            }
                        }
                        turning.frame = CGRect(origin: .zero, size: size)
                        turning.addSublayer(panelShape(lines([[50, 5, 75, 50], [50, 5, 25, 50], [50, 95, 75, 50], [50, 95, 25, 50]]), stroke: th.s.opacity(0.35), width: 1.5 * u))
                        turning.addSublayer(panelShape(lines([[5, 50, 95, 50], [50, 5, 50, 95]]), stroke: th.s.opacity(0.5), width: 2 * u))
                        turning.addSublayer(panelShape(lines([[50, 25, 75, 50, 50, 75, 25, 50]], close: true), stroke: th.s.opacity(0.5), width: 2 * u))
                        turning.addSublayer(panelShape(lines([[50, 5, 95, 50, 50, 95, 5, 50]], close: true), stroke: th.s, width: 3 * u))
                        turning.shadowColor = NSColor(th.s).cgColor   // a light glow
                        turning.shadowOffset = .zero
                        turning.shadowRadius = 2
                        turning.shadowOpacity = 0.6
                        var depth = CATransform3DIdentity
                        depth.m34 = -1 / 300
                        layer.sublayerTransform = depth   // perspective for the turn about the upright axis
                        layer.addSublayer(turning)
                        if !still { turning.add(panelLoop("transform.rotation.y", from: 0, to: 2 * .pi, 4.5), forKey: "turn") }
                    }
                    .frame(width: 48, height: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "NO DATA").font(PanelFont.ui(18, .bold)).tracking(3.6)
                    Text(verbatim: "未接続").font(PanelFont.kanji(15))   // Japanese in Chinese too: its English stand-in would say "NO DATA" twice
                }
                .foregroundStyle(th.s).fixedSize()
            }
            .scaleEffect(scale)
            .position(x: (76 + fieldW) / 2, y: (y0 + y1) / 2)
            .allowsHitTesting(false)
        }
    }

    /// The Space under the pointer: a ring around its cell in each row (2 pt, 2 pt off) and its
    /// line solid and thicker. Nothing else is dimmed.
    @ViewBuilder private func highlight(_ size: CGSize) -> some View {
        if let hover, monitor.tiles.indices.contains(hover) {
            let t = monitor.tiles[hover], (i, j) = monitor.cells(of: hover)
            let (_, y0, y1, fx) = layout(size), h = y1 - y0
            ZStack {
                if let i {
                    let r = topCell(i, size)
                    Rectangle().stroke(t.isError ? th.e : th.s, lineWidth: 2).frame(width: 30, height: 24).position(x: r.midX, y: r.midY)
                }
                if let j {
                    let r = bottomCell(j, size)
                    Rectangle().stroke(t.state == .unsaved ? th.w : th.k, lineWidth: 2).frame(width: 30, height: 24).position(x: r.midX, y: r.midY)
                }
                if let i, let j {
                    Path { p in
                        p.move(to: CGPoint(x: fx(i), y: y0))
                        p.addCurve(to: CGPoint(x: fx(j), y: y1), control1: CGPoint(x: fx(i), y: y0 + h * 0.55), control2: CGPoint(x: fx(j), y: y0 + h * 0.45))
                    }.stroke(th.k, lineWidth: 2.5).panelGlow(th.k, panelGlowMid)
                } else if let i, connected {
                    Path { p in p.move(to: CGPoint(x: fx(i), y: y0)); p.addLine(to: CGPoint(x: fx(i), y: y0 + h * 0.4)) }.stroke(th.e, lineWidth: 2.5).panelGlow(th.e, panelGlowMid)
                } else if let j {
                    Path { p in p.move(to: CGPoint(x: fx(j), y: y1)); p.addLine(to: CGPoint(x: fx(j), y: y0 + h * 0.6)) }.stroke(th.w, lineWidth: 2.5).panelGlow(th.w, panelGlowMid)
                }
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    private func layout(_ size: CGSize) -> (fieldW: CGFloat, y0: CGFloat, y1: CGFloat, fx: (Int) -> CGFloat) {
        let fieldW = size.width - 114, left: CGFloat = 76, linkW = fieldW - left
        let count = CGFloat(max(monitor.top.count, monitor.bottom.count, 1))
        return (fieldW, 26, size.height - 24, { left + linkW * (CGFloat($0) + 0.5) / count })
    }

    /// Level of the "save" and "now" bars, full height = the bigger count.
    private func bars(_ size: CGSize) -> [(x: CGFloat, level: CGFloat, count: Int)] {
        let most = CGFloat(max(monitor.top.count, monitor.bottom.count, 1))
        return [monitor.top.count, monitor.bottom.count].enumerated().map { k, n in
            (layout(size).fieldW + 14 + CGFloat(k) * 55, (size.height - 36) * CGFloat(n) / most, n)
        }
    }

    /// The lines flow from the save down to now; the bars twitch in 4 steps.
    private func moving(_ layer: CALayer, _ size: CGSize) {
        let (_, y0, y1, fx) = layout(size), h = y1 - y0
        var links = Path()
        for (i, j) in monitor.links {
            links.move(to: CGPoint(x: fx(i), y: y0))
            links.addCurve(to: CGPoint(x: fx(j), y: y1), control1: CGPoint(x: fx(i), y: y0 + h * 0.55), control2: CGPoint(x: fx(j), y: y0 + h * 0.45))
        }
        layer.addSublayer(panelGlowLayer(links.strokedPath(StrokeStyle(lineWidth: 1.5)), color: th.k))
        let flow = panelShape(links, stroke: th.k, width: 1.5, dash: [6, 4])
        layer.addSublayer(flow)
        if !still {   // the one shape drawn again per frame: dashes cannot slide along a curve any other way
            flow.shouldRasterize = false
            flow.add(panelLoop("lineDashPhase", from: 0, to: -10, 0.4), forKey: "flow")
        }

        for (k, bar) in bars(size).enumerated() {
            var stripes = Path(), y: CGFloat = 0
            while y < bar.level {
                stripes.addRect(CGRect(x: 0, y: bar.level - y - min(5, bar.level - y), width: 45, height: min(5, bar.level - y)))
                y += 7
            }
            let column = panelShape(stripes, fill: k == 0 ? th.s : th.k)
            column.path = stripes.cgPath
            column.anchorPoint = CGPoint(x: 0.5, y: 1)   // grows from its foot
            column.frame = CGRect(x: bar.x, y: size.height - 16 - bar.level, width: 45, height: bar.level)
            column.addSublayer(panelGlowLayer(stripes, color: k == 0 ? th.s : th.k))   // same color over the stripes: only the halo shows; twitches along
            layer.addSublayer(column)
            if !still {
                column.add(panelSteps("transform.scale.y", [1, 0.965, 0.93, 0.895, 0.86, 0.895, 0.93, 0.965], every: 0.2, offset: k == 0 ? 0 : 1.2), forKey: "level")
            }
        }
    }

    private func draw(_ c: inout GraphicsContext, _ size: CGSize) {
        let mono = PanelFont.mono(), left: CGFloat = 76
        let (_, y0, y1, fx) = layout(size), h = y1 - y0
        c.draw(Text(verbatim: U("Zapis") + (" " + J("保存"))).font(mono).foregroundColor(th.t), at: CGPoint(x: 0, y: 6), anchor: .topLeading)
        c.draw(Text(verbatim: U("TERAZ")).font(mono).foregroundColor(th.t), at: CGPoint(x: 0, y: size.height - 4), anchor: .bottomLeading)

        var gone = Path(), new = Path()
        let linked = Set(monitor.links.map(\.0))
        if connected {
            for i in monitor.top.indices where !linked.contains(i) {
                gone.move(to: CGPoint(x: fx(i), y: y0)); gone.addLine(to: CGPoint(x: fx(i), y: y0 + h * 0.4))
            }
        }
        for (j, cell) in monitor.bottom.enumerated() where cell.state == .unsaved {
            new.move(to: CGPoint(x: fx(j), y: y1)); new.addLine(to: CGPoint(x: fx(j), y: y0 + h * 0.6))
        }
        panelGlowing(c, th.e).stroke(gone, with: .color(th.e), style: StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
        panelGlowing(c, th.w).stroke(new, with: .color(th.w), style: StrokeStyle(lineWidth: 1.5, dash: [2, 3]))

        // ponytail: cells are 24 pt wide and overlap past ~25 Spaces on one monitor; shrink them then.
        for (i, cell) in monitor.top.enumerated() {
            let r = topCell(i, size)
            let here = cell.state == .ok || cell.state == .moved   // on the bar now
            let color = here ? th.s : th.e
            let lit = panelGlowing(c, color)
            lit.stroke(Path(r.insetBy(dx: 0.5, dy: 0.5)), with: .color(color), style: StrokeStyle(lineWidth: 1, dash: here ? [] : [3, 2]))
            lit.draw(Text(verbatim: cell.label).font(mono).foregroundColor(color), at: CGPoint(x: r.midX, y: r.midY))
        }
        for (j, cell) in monitor.bottom.enumerated() {
            let r = bottomCell(j, size)
            let color = cell.state == .unsaved ? th.w : th.k
            panelGlowing(c, color).fill(Path(r), with: .color(color))
            panelScan(&c, r)
            c.draw(Text(verbatim: cell.label).font(mono).foregroundColor(.black), at: CGPoint(x: r.midX, y: r.midY))
        }
        if !connected {
            c.draw(Text(verbatim: U("Niepodłączony")).font(mono).foregroundColor(th.t), at: CGPoint(x: left, y: size.height - 4), anchor: .bottomLeading)
        }
        for (k, bar) in bars(size).enumerated() {
            let lit = panelGlowing(c, th.t)
            lit.draw(Text(verbatim: "\(bar.count)").font(mono).foregroundColor(th.t), at: CGPoint(x: bar.x + 22.5, y: size.height - 18 - bar.level), anchor: .bottom)
            lit.draw(Text(verbatim: k == 0 ? U("Zapis") : U("TERAZ")).font(mono).foregroundColor(th.t), at: CGPoint(x: bar.x + 22.5, y: size.height), anchor: .bottom)
        }
    }
}

// MARK: - Banner and ribbon

struct PanelBanner: View {
    let th: PanelTheme
    let status: PanelStatus
    @Environment(\.panelStill) private var still

    var body: some View {
        let unit = "\(status.top) · \(status.sub) · \(status.kanji) · "
        HStack(spacing: 0) {
            PanelTape(color: status.color, moving: status.active).frame(width: 110)
            PanelLayers(key: "\(status.color)|\(unit)|\(still)") { layer, size in
                // One strip of text, laid out once, sliding left by one repeat every 6.5 s (the
                // prototype's 26 s for four repeats).
                let attributes: [NSAttributedString.Key: Any] = [.font: PanelFont.nsUI(12), .kern: 2.4, .foregroundColor: NSColor.black]
                let unitW = NSAttributedString(string: unit, attributes: attributes).size().width
                let text = NSAttributedString(string: String(repeating: unit, count: Int(size.width / max(unitW, 1)) + 2), attributes: attributes)
                let strip = CATextLayer()
                strip.string = text
                strip.frame = CGRect(x: 0, y: (size.height - text.size().height) / 2, width: text.size().width.rounded(.up), height: text.size().height.rounded(.up))
                layer.addSublayer(strip)
                if !still { strip.add(panelLoop("transform.translation.x", from: 0, to: -unitW, 6.5), forKey: "run") }
            }
            .background(PanelScanned(color: status.color))   // the lines stand, only the text runs
            PanelTape(color: status.color, moving: status.active, reverse: true).frame(width: 110)
        }
        .frame(height: 18)
        .accessibilityHidden(true)   // repeats the status block
    }
}

struct PanelRibbonBlock: View {
    let th: PanelTheme
    let data: PanelData
    let tiles: [PanelTile]
    var hover: Int? = nil

    var body: some View {
        let percent = data.savedCount > 0 ? Int((Double(data.okCount) / Double(data.savedCount) * 100).rounded()) : 0
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: "\(J("一致率")) \(U("Współczynnik zgodności")) \(data.okCount)/\(data.savedCount) · \(percent)%")
                    .font(PanelFont.ui(13, .semibold)).tracking(1.8).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Group {
                    th.s.frame(width: 18, height: 2)
                    Text(verbatim: U("Zapis") + (" " + J("保存")))
                    th.k.frame(width: 18, height: 2).padding(.leading, 8)
                    Text(verbatim: U("TERAZ"))
                }
                .font(PanelFont.mono()).fixedSize()
            }
            .frame(height: 18)
            PanelRibbon(th: th, tiles: tiles, hover: hover)
        }
        .padding(.top, 4)
        .overlay(alignment: .top) { th.s.frame(height: 1) }
    }
}

/// Two bundles of 9 lines, save and now, in opposite phase: they cross in one node per Space of
/// the picked monitor, and a difference bends its own bundle away from the node.
struct PanelRibbon: View {
    let th: PanelTheme
    let tiles: [PanelTile]
    var hover: Int? = nil   // the Space under the pointer: its label gets a thin ring
    @Environment(\.panelStill) private var still

    var body: some View {
        ZStack {
            PanelLayers(key: "\(th.s)|\(th.k)|\(tiles.map(\.state))|\(still)", build: moving)
            Canvas { context, size in draw(&context, size) }   // nodes and labels stay put, on top
                .padding(.horizontal, -Self.edge)              // room for the ring around a label at the chart's edge
        }
        .frame(height: 160)
        .accessibilityHidden(true)   // the tiles say the same in words
    }

    private static let H: CGFloat = 138, c: CGFloat = 69, amp: CGFloat = 26, x0: CGFloat = 36, edge: CGFloat = 6

    /// Node positions, and the wave's half period (few nodes: extra crossings between them).
    private func nodes(_ W: CGFloat) -> (xs: [CGFloat], wstep: CGFloat) {
        let step = (W - 72) / CGFloat(max(tiles.count - 1, 1))
        return (tiles.indices.map { Self.x0 + CGFloat($0) * step }, step / max(1, (step / 80).rounded()))
    }

    private func line(_ W: CGFloat, _ sign: CGFloat, _ saved: Bool, _ off: CGFloat, _ sc: CGFloat) -> Path {
        let (xs, wstep) = nodes(W)
        let bent: [CGFloat] = zip(tiles, xs).compactMap { t, x in t.state != .ok && (t.state == .unsaved) == saved ? x : nil }
        var p = Path()
        for x in stride(from: CGFloat(0), through: W, by: 6) {
            var y = sign * Self.amp * sc * sin(.pi * (x - Self.x0 + off) / wstep)
            for b in bent { y += (saved ? -1 : 1) * 0.95 * Self.amp * exp(-pow((x - b) / (0.3 * wstep), 2)) }
            let point = CGPoint(x: x, y: Self.c + y)
            if x == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        return p
    }

    /// The bundles are computed once per data and size. Their layer is scaled about the middle
    /// line for the "breathing" (in steps of 140 ms, the nodes stay put; the bends at differences
    /// breathe along); a bright pulse runs along each middle line and a scanner crosses the chart.
    private func moving(_ layer: CALayer, _ size: CGSize) {
        let W = size.width
        let waves = CALayer()
        waves.frame = CGRect(x: 0, y: 0, width: W, height: Self.H)
        for (sign, saved, color) in [(CGFloat(-1), true, th.s), (1, false, th.k)] {
            var bundle = Path()
            for j in 0..<9 { bundle.addPath(line(W, sign, saved, CGFloat(j - 4) * 3.5, 1 - CGFloat(abs(j - 4)) * 0.04)) }
            waves.addSublayer(panelGlowLayer(bundle.strokedPath(StrokeStyle(lineWidth: 0.8)), color: color))
            waves.addSublayer(panelShape(bundle, stroke: color.opacity(0.8), width: 0.8))
        }
        layer.addSublayer(waves)
        guard !still else { return }
        // The pulse: both middle lines in white, seen through 46 pt windows that run to the right
        // (the prototype's 50 pt dash every 620 pt of line, which is about 575 pt across).
        // Its glow: the still glow of both whole lines, seen through the same running windows.
        let every: CGFloat = 575
        for glow in [true, false] {
            let pulse = CALayer(), windows = CALayer()
            pulse.frame = waves.bounds
            for (sign, saved) in [(CGFloat(-1), true), (1, false)] {
                let middle = line(W, sign, saved, 0, 1)
                pulse.addSublayer(glow ? panelGlowLayer(middle.strokedPath(StrokeStyle(lineWidth: 2)), color: .white) : panelShape(middle, stroke: .white, width: 2))
            }
            for n in 0...Int(W / every) + 1 {
                let window = CALayer()
                window.backgroundColor = NSColor.black.cgColor
                window.frame = CGRect(x: CGFloat(n - 1) * every, y: 0, width: 46, height: Self.H)
                windows.addSublayer(window)
            }
            windows.add(panelLoop("transform.translation.x", from: 0, to: every, 3.2), forKey: "pulse")
            pulse.mask = windows
            waves.addSublayer(pulse)
        }
        waves.add(panelSteps("transform.scale.y", (0..<21).map { CGFloat(0.72 + 0.28 * cos(Double($0) * 0.3)) }, every: 0.14), forKey: "breathe")

        let scanner = CAGradientLayer()
        scanner.colors = [NSColor.white.withAlphaComponent(0).cgColor, NSColor.white.withAlphaComponent(0.22).cgColor]
        scanner.startPoint = CGPoint(x: 0, y: 0.5)
        scanner.endPoint = CGPoint(x: 1, y: 0.5)
        scanner.frame = CGRect(x: -28, y: 0, width: 28, height: Self.H)
        let edge = CALayer()
        edge.backgroundColor = NSColor.white.cgColor
        edge.frame = CGRect(x: 27, y: 0, width: 1, height: Self.H)
        scanner.addSublayer(edge)
        scanner.add(panelLoop("position.x", from: -14, to: W - 14, 7), forKey: "scan")
        layer.addSublayer(scanner)
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let W = size.width - 2 * Self.edge, H = Self.H, c = Self.c, amp = Self.amp
        ctx.translateBy(x: Self.edge, y: 0)
        let xs = nodes(W).xs
        var plus = Path(), calls = Path()
        for (i, x) in xs.enumerated() {
            let up = i % 2 == 0
            calls.move(to: CGPoint(x: x, y: up ? c - 8 : c + 8))
            calls.addLine(to: CGPoint(x: x, y: up ? c - amp - 12 : c + amp + 12))
            // "+" opposite the node's label, not next to a difference
            if [i - 1, i + 1].contains(where: { tiles.indices.contains($0) && tiles[$0].state != .ok }) { continue }
            let py = up ? c + amp + 21 : c - amp - 21
            plus.move(to: CGPoint(x: x - 5, y: py)); plus.addLine(to: CGPoint(x: x + 5, y: py))
            plus.move(to: CGPoint(x: x, y: py - 5)); plus.addLine(to: CGPoint(x: x, y: py + 5))
        }
        panelGlowing(ctx, th.k).stroke(plus, with: .color(th.k), lineWidth: 1)
        panelGlowing(ctx, th.t).stroke(calls, with: .color(th.t), lineWidth: 1)

        let mono = PanelFont.mono(), dense = tiles.count > 10
        for (i, t) in tiles.enumerated() {
            let x = xs[i], up = i % 2 == 0, ok = t.state == .ok
            let mark = CGRect(x: x - 5, y: 64, width: 10, height: 10)
            switch t.state {
            case .unsaved:
                ctx.fill(Path { p in
                    p.addLines([CGPoint(x: x, y: c - 7), CGPoint(x: x + 7, y: c), CGPoint(x: x, y: c + 7), CGPoint(x: x - 7, y: c)])
                    p.closeSubpath()
                }, with: .color(th.w))
            case .ok where !t.entry.isDesktop: ctx.fill(Path(mark), with: .color(th.k))
            default:
                ctx.fill(Path(mark), with: .color(.black))
                ctx.stroke(Path(mark.insetBy(dx: 1, dy: 1)), with: .color(ok ? th.k : t.color(th)), lineWidth: 2)
            }
            // Past 10 nodes a matching one keeps only its number; a difference keeps name and word.
            var y = up ? (ok ? c - amp - 28 : c - amp - 38) : c + amp + 14
            var around = CGRect.null
            for text in [(dense && ok) ? t.num : t.num + " " + t.app] + (ok ? [] : [dense ? t.short : t.word]) {
                let label = ctx.resolve(Text(verbatim: text).font(mono).foregroundColor(ok ? th.t : .black))
                let w = label.measure(in: CGSize(width: 600, height: 14)).width
                let cx = min(max(x, w / 2 + 5), W - w / 2 - 5)   // long labels stay inside the chart
                if !ok {
                    let plate = CGRect(x: cx - w / 2 - 5, y: y, width: w + 10, height: 14)
                    ctx.fill(Path(plate), with: .color(t.color(th)))
                    panelScan(&ctx, plate, top: around.isNull ? y : around.minY)
                }
                ctx.draw(label, at: CGPoint(x: cx, y: y + 7))
                around = around.union(CGRect(x: cx - w / 2 - 5, y: y, width: w + 10, height: 14))
                y += 14
            }
            if i == hover { ctx.stroke(Path(around.insetBy(dx: -3.75, dy: -3.75)), with: .color(t.ring(th)), lineWidth: 1.5) }   // 1.5 pt, 3 pt off
            ctx.fill(Path(CGRect(x: x - 0.5, y: H, width: 1, height: 5)), with: .color(th.t))
            ctx.draw(Text(verbatim: "\(i + 1)").font(mono).foregroundColor(th.t), at: CGPoint(x: x, y: H + 6), anchor: .top)
        }
        ctx.fill(Path(CGRect(x: 0, y: H - 0.75, width: W, height: 1.5)), with: .color(th.t))
    }
}

// MARK: - Rail

struct PanelRail: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme
    let data: PanelData
    @ObservedObject var state: PanelState
    @AppStorage("autoSave") private var autoSave = false
    @AppStorage("autoRestore") private var autoRestore = true
    @AppStorage("restoreMethod") private var restoreMethod = "bridge"
    @AppStorage("outsideApps") private var outsideApps = "leave"
    @AppStorage("settingsTab") private var settingsTab = "general"
    @Environment(\.panelStill) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var hotkeys = Hotkeys.shared   // redraws the shortcut row once one is recorded

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sets   // takes the free height and scrolls: the actions always stay in the window
            deviation
            log
            settingsButton
            actions
        }
    }

    private func heading(_ title: String, _ trailing: String = "", kanji: Bool = false) -> some View {
        HStack {
            Text(verbatim: title).font(PanelFont.ui(13, .semibold)).tracking(1.8)
            Spacer()
            Text(verbatim: trailing).font(kanji && !panelChinese ? PanelFont.kanji(13) : PanelFont.ui(13, .semibold)).foregroundStyle(kanji ? th.s : th.t)
        }
        .lineLimit(1)
        .frame(height: 20, alignment: .top)
        .overlay(alignment: .bottom) { th.s.frame(height: 1) }
    }

    /// Full names; the connected set keeps the match color. Past 7 sets the list scrolls.
    private var sets: some View {
        VStack(spacing: 0) {
            heading(U("Zestawy"), J("配置"), kanji: true)
            ScrollViewReader { scroll in ScrollView(.vertical) {
                VStack(spacing: 2) {
                    ForEach(Array(model.profiles.enumerated()), id: \.element) { i, key in
                        let selected = key == data.key, connected = key == model.current
                        Button { model.selection = key } label: { PanelSetHot(key: key) { hot in
                            HStack(spacing: 6) {
                                Text(verbatim: String(format: "%02d", i + 1)).font(PanelFont.display(11)).frame(width: 22, alignment: .leading)
                                Text(verbatim: model.title(key).uppercased()).font(PanelFont.ui(11, .semibold)).lineLimit(1)
                                Spacer(minLength: 0)
                                if connected, !selected, model.differs(key) {   // its rows are hidden: the warning here
                                    Text(verbatim: "▲").font(PanelFont.mono(9)).foregroundStyle(hot ? .black : th.w)
                                        .accessibilityLabel("Obecny układ jest inny niż zapis")
                                }
                                Text(verbatim: (connected ? (J("接続中") + " ") : "") + "\(model.spaceCount(key))").font(PanelFont.mono()).fixedSize()
                            }
                            .foregroundStyle(selected || hot ? .black : connected ? th.k : th.t)
                            .padding(.horizontal, 6)
                            .frame(height: 19)
                            .background(PanelScanned(color: selected || hot && connected ? th.k : hot ? th.t : .black))
                            .overlay(Rectangle().strokeBorder(selected || connected ? th.k : th.t, lineWidth: selected ? 1.5 : 1))
                            .overlay(PanelGlow(on: hot && selected, shape: Rectangle()))
                            .contentShape(Rectangle())
                        } }
                        .buttonStyle(.plain)
                        .id(key)
                        if selected { layoutBlock(key) }
                    }
                }
                .padding(.top, 2)
            }
            .frame(maxHeight: .infinity)
            .onAppear { scroll.scrollTo(data.key, anchor: .top) }
            .onChange(of: data.key) { _, k in scroll.scrollTo(k, anchor: .top) }
            }
        }
    }

    /// The selected set's layouts under it (design QA): a 1.5 pt line on the left, a row each,
    /// "+ save as new" last on the connected set.
    private func layoutBlock(_ key: String) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(model.layouts(key).enumerated()), id: \.element.id) { i, l in
                PanelLayoutRow(th: th, key: key, layout: l, position: i + 1)
                    .draggable(l.id)
                    .dropDestination(for: String.self) { ids, _ in
                        guard let id = ids.first, let from = model.layouts(key).firstIndex(where: { $0.id == id }) else { return false }
                        model.move(key, IndexSet(integer: from), from < i ? i + 1 : i)
                        return true
                    }
            }
            if key == model.current {
                Button { model.askNew() } label: { PanelHot { hot in
                    Text(verbatim: "+ " + J("新規") + " " + U("Zapisz jako nowy"))
                        .font(PanelFont.ui(11, .bold)).tracking(0.33).lineLimit(1)
                        .foregroundStyle(hot ? .black : th.s)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 19, maxHeight: 19, alignment: .leading)
                        .background(PanelScanned(color: hot ? th.s : .black))
                        .overlay(Rectangle().strokeBorder(th.s, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                        .contentShape(Rectangle())
                } }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 9)
        .overlay(alignment: .leading) { th.s.frame(width: 1.5) }
        .padding(EdgeInsets(top: 2, leading: 9, bottom: 3, trailing: 0))
    }

    private var deviation: some View {
        VStack(spacing: 6) {
            heading(U("Odchylenie") + (" " + J("偏差")), data.deviation)
            HStack(spacing: 4) {
                zone(U("Zgodny"), data.hasSave && !data.differs, th.k)
                zone(U("Nadmiar"), data.hasUnsaved, th.w)
                zone(U("Braki"), data.hasError, th.e)
            }
            .padding(.trailing, 6.5)   // the lean takes the top 6.5 pt to the right: the top right corner ends at the column's edge
            .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.325, d: 1, tx: 6.5, ty: 0))   // leaning 18°
        }
    }

    private func zone(_ label: String, _ on: Bool, _ color: Color) -> some View {
        Text(verbatim: label).font(PanelFont.ui(12, .bold)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(on ? .black : th.t)
            .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20)
            .background(PanelScanned(color: on ? color : .black))
            .overlay(Rectangle().strokeBorder(on ? color : th.t, lineWidth: 1))
    }

    /// The first differences, then the end of the app's log; while restoring, the log alone.
    private var log: some View {
        let diffs = model.busy ? [] : data.tiles.filter { $0.state != .ok }.prefix(2).map { ($0.state == .unsaved ? "+ " : $0.state == .moved ? "↔ " : "− ") + $0.app + " · " + $0.word }
        let found = diffs + state.logTail.suffix(3 - diffs.count).map { "> " + $0 }
        let lines = found.isEmpty ? ["> "] : found   // nothing to show: the prompt and the cursor alone
        // Typed out character by character, again every 9 s, each line 0.8 s after the one above:
        // the text sits on a layer and a mask uncovers it one character per step (a SwiftUI Text
        // retyped per character made the whole rail lay out again, ~20% of a core while typing).
        return PanelLayers(key: "\(th.t)|\(lines)|\(reduceMotion)") { layer, size in
            let font = PanelFont.nsMono(11)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(th.t)]
            let charW = NSAttributedString(string: "0", attributes: attributes).size().width
            let fits = max(1, Int(size.width / charW))
            for (i, full) in lines.enumerated() {
                let last = i == lines.count - 1
                let room = last ? max(1, Int((size.width - 2) / charW) - 1) : fits   // the last line leaves room for the cursor
                let line = full.count > room ? full.prefix(room - 1) + "…" : full   // cut here: one font, one width per character
                let text = CATextLayer()
                text.string = NSAttributedString(string: line, attributes: attributes)
                text.frame = CGRect(x: 0, y: CGFloat(i) * 15, width: size.width, height: 15)
                layer.addSublayer(text)
                let shown = line.count
                // A terminal's block cursor after the last line: decoration only, 0.5 s on, 0.5 s off.
                let cursor = CALayer()
                if last {
                    cursor.backgroundColor = NSColor(th.k).cgColor
                    cursor.anchorPoint = .zero
                    cursor.frame = CGRect(x: CGFloat(shown) * charW + 2, y: CGFloat(i) * 15 + 2, width: charW, height: 11)
                    layer.addSublayer(cursor)
                }
                guard !reduceMotion else { continue }
                cursor.add(panelSteps("opacity", [1, 0], every: 0.6), forKey: "blink")
                let cover = CALayer()
                cover.backgroundColor = NSColor.black.cgColor
                cover.anchorPoint = .zero
                cover.frame = text.bounds
                text.mask = cover
                let typing = CAKeyframeAnimation(keyPath: "bounds.size.width")
                typing.values = (0...shown).map { CGFloat($0) * charW } + [size.width]
                typing.keyTimes = (0...shown + 1).map { NSNumber(value: Double($0) / Double(shown + 1) * 0.1) } + [1]
                typing.calculationMode = .discrete
                typing.duration = 9
                typing.beginTime = cover.convertTime(CACurrentMediaTime(), from: nil) + Double(i) * 0.8
                typing.fillMode = .backwards   // nothing shown until the line's turn
                typing.repeatCount = .infinity
                cover.add(typing, forKey: "type")
                let follow = typing.copy() as! CAKeyframeAnimation   // the cursor rides just behind the typed text
                follow.keyPath = "position.x"
                follow.values = (0...shown).map { CGFloat($0) * charW + 2 } + [CGFloat(shown) * charW + 2]
                follow.beginTime = cursor.convertTime(CACurrentMediaTime(), from: nil) + Double(i) * 0.8
                cursor.add(follow, forKey: "follow")
            }
        }
        .allowsHitTesting(false)
        .accessibilityLabel(lines.joined(separator: ", "))
        .frame(height: 45, alignment: .top)
        .padding(.top, 4)
        .overlay(alignment: .top) { th.s.frame(height: 1) }
    }

    /// Opens the settings window (design RU-B): with the restore mode and method on the right; red
    /// with a blinking "!" while the Accessibility permission is missing.
    private var settingsButton: some View {
        let color = model.trusted ? th.s : th.e
        let method = ["drag": "Przeciąganie", "fullscreen": "Pełny ekran"][UserDefaults.standard.string(forKey: "restoreMethod") ?? "bridge"] ?? "Bezpośrednio"
        let summary = (autoRestore ? U("Auto") : U("Ręcznie")) + " · " + String(localized: String.LocalizationValue(method)).uppercased() + " ▸"
        return Button { model.panelSettingsOpen.toggle() } label: { PanelHot { hot in
            let on = hot || model.panelSettingsOpen
            HStack(spacing: 6) {
                if !model.trusted { Text(verbatim: "!").font(PanelFont.ui(12, .bold)).panelBlink(true) }
                Text(verbatim: J("設定") + " " + U("Ustawienia")).font(PanelFont.ui(11, .bold)).tracking(1.1)
                Spacer(minLength: 4)
                Text(verbatim: summary).font(PanelFont.mono(10)).foregroundStyle(on ? .black : th.t)
            }
            .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail)
            .help(J("設定") + " " + U("Ustawienia") + " · " + summary)
            .foregroundStyle(on ? .black : color)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(PanelScanned(color: on ? color : .black))
            .overlay(Rectangle().strokeBorder(color, lineWidth: 1))
            .contentShape(Rectangle())
        } }
        .buttonStyle(.plain)
    }

    /// Save sits under a cover: the first click lifts it, the second saves (and replaces the save,
    /// so no extra question as in the normal look). Both act on the connected set only.
    private var actions: some View {
        let here = data.connected
        let viewed = model.viewed(data.key)
        let preview = here && viewed != nil && model.isPreview(data.key)
        let selectedName = model.sets[data.key]?.current.map { model.name(of: $0) }
        let canRestore = here && viewed != nil && !model.busy && model.trusted
        let differs = here && data.differs && data.hasSave || preview
        let restoreColor = model.busy ? th.t : th.k
        let restore = { (open: Bool) in
            if preview, let viewed { model.restore(data.key, viewed.id, openApps: open) } else { model.restoreNow(openApps: open) }
        }
        return VStack(spacing: 8) {
            Button {
                if state.armed { state.armed = false; model.save(ask: false) } else { state.arm() }
            } label: { PanelHot(enabled: here && !preview) { hot in
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    Text(verbatim: U("Zapisz obecny układ")).font(PanelFont.ui(18, .bold)).tracking(1.4).lineLimit(1).minimumScaleFactor(0.6)
                        .strikethrough(preview).opacity(here && !preview ? 1 : 0.4)
                    Text(verbatim: J("保存") + (preview ? " · " + U("Tylko wybrany układ") : selectedName.map { " · " + U("Nadpisuje „\($0)”") } ?? ""))
                        .font(PanelFont.mono())
                }
                .foregroundStyle(state.armed || hot ? .black : th.s)
                .padding(.horizontal, 10).padding(.bottom, 8)
                .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .leading)
                .background(PanelScanned(color: state.armed || hot ? th.s : .black))
                .overlay(PanelGlow(on: hot && state.armed, shape: Rectangle()))
                .overlay(Rectangle().strokeBorder(th.s, style: StrokeStyle(lineWidth: 1.5, dash: preview ? [4, 3] : [])).opacity(here && !preview ? 1 : 0.4))
                .overlay(alignment: .top) {
                    if !state.armed {
                        PanelTape(color: th.s, stripe: 8, period: 0.9, moving: !preview)
                            .overlay {
                                Text(verbatim: preview ? U("Osłona · zablokowana") : U("Osłona · podnieś")).font(PanelFont.ui(12, .bold)).tracking(1.2)
                                    .foregroundStyle(th.s).padding(.horizontal, 8).background(Color.black)
                            }
                            .overlay(Rectangle().strokeBorder(th.s, lineWidth: 1.5))
                            .frame(height: 24)
                            .opacity(here && !preview ? 1 : 0.4)
                    }
                }
                .contentShape(Rectangle())
            } }
            .buttonStyle(PanelUndimmed())
            .disabled(!here || preview)
            .accessibilityHint(state.armed ? "" : U("Osłona · podnieś"))
            Button { restore(false) } label: { PanelHot(enabled: canRestore) { hot in
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: model.busy ? U("Przywracam…") : U("Przywróć")).font(PanelFont.ui(22, .bold)).tracking(1.8)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .opacity(canRestore ? 1 : 0.4)
                    Text(verbatim: (J("復元") + " · ") + (!here ? U("Tylko podłączony zestaw") : !model.trusted ? U("Wymaga uprawnienia Dostępność dla tej apki")
                                               : preview ? U("Wczytaj „\(viewed.map { model.name(of: $0) } ?? "")”")
                                               : differs ? U("Układ z zapisu") : data.hasSave ? U("Układ zgodny") : U("Brak zapisu")))
                        .font(PanelFont.mono())
                        .foregroundStyle(here ? (differs && !model.busy || hot ? .black : restoreColor) : th.s)   // why it is off: not dimmed
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(differs && !model.busy || hot ? .black : restoreColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(PanelScanned(color: differs && !model.busy || hot ? th.k : .black))
                .overlay(PanelGlow(on: hot && differs, shape: Rectangle()))
                .overlay(Rectangle().strokeBorder(restoreColor, lineWidth: differs || model.busy ? 1.5 : 1).opacity(canRestore ? 1 : 0.4))
                .contentShape(Rectangle())
            } }
            .buttonStyle(PanelUndimmed())
            .disabled(!canRestore)
            Button { restore(true) } label: { PanelHot(enabled: canRestore) { hot in
                Text(verbatim: U("Przywróć z brakującymi")).font(PanelFont.ui(15, .bold)).tracking(1.2)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .foregroundStyle(hot ? .black : restoreColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .background(PanelScanned(color: hot ? th.k : .black))
                    .overlay(Rectangle().strokeBorder(restoreColor, lineWidth: 1))
                    .contentShape(Rectangle())
            } }
            .buttonStyle(.plain)
            .disabled(!canRestore)
            .opacity(here ? 1 : 0.4)
            .help("Najpierw otwiera zamknięte apki z zapisu, potem ustawia przestrzenie. Apki startują jak zwykle: ich stanu sprzed zamknięcia (np. kart przeglądarki) SpaceDock nie przywraca")
        }
    }
}

/// A plain button that is not dimmed when off: the panel dims the title and frame itself, and
/// keeps the line that says why at full strength.
private struct PanelUndimmed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

// MARK: - Settings window (design RU)

/// The panel's settings, out of the rail so the sets and layouts get its height: a window over
/// the panel (the dialogs' frame), three groups, every change applies at once. Esc, ✕, CLOSE or a
/// click outside close it.
/// The neon look's settings (design C "console", 2026-12-09): the normal window's sections
/// (`settingsTab`, so switching looks keeps the section), a path bar on top, the sections and
/// SYS.LOG on the left, rows as console lines with [■VALUE] options and `// notes`.
/// Keys: ↑ / ↓ section, ⇥ / ⇧⇥ row, ← / → value, Return the row's action, Esc closes.
struct PanelSettingsWindow: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme
    @AppStorage("autoSave") private var autoSave = false
    @AppStorage("autoRestore") private var autoRestore = true
    @AppStorage("restoreMethod") private var restoreMethod = "bridge"
    @AppStorage("outsideApps") private var outsideApps = "leave"
    @AppStorage("restoreWindows") private var restoreWindows = true
    @AppStorage("followMonitors") private var followMonitors = true
    @AppStorage("layoutHotkeyMode") private var layoutHotkeyMode = "move"
    @AppStorage("settingsTab") private var settingsTab = "general"
    @AppStorage("SUEnableAutomaticChecks") private var autoUpdates = true   // Sparkle's own key
    @AppStorage(Hotkeys.layoutsKey) private var layoutKeys = ""
    @AppStorage(Hotkeys.key(.save)) private var keySave = ""                 // these three redraw the
    @AppStorage(Hotkeys.key(.restore)) private var keyRestore = ""           // lines once a shortcut
    @AppStorage(Hotkeys.key(.restoreOpen)) private var keyRestoreOpen = ""   // is recorded
    @AppStorage(PanelKey.theme) private var themeNumber = 1
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var hotkeys = Hotkeys.shared
    @StateObject private var chosen = PanelLinePick()   // the line picked with ⇥ (no @State: the command line tools lack its macro)
    @FocusState private var focused: Bool

    private static let sections = ["general", "restore", "shortcuts", "look", "app"]

    /// One console line: options to pick from, a shortcut, a button, or a state.
    struct Line {
        enum Kind {
            case options([String], picked: Int, off: Set<Int> = [], pick: (Int) -> Void)
            case keys(String?, recording: Bool, record: () -> Void, clear: (() -> Void)?)
            case button(String, () -> Void)
            case state(ok: Bool)
        }
        let label: String
        let kind: Kind
        var note: String?
        var warn: String?   // in the error color
        var accent = false  // filled in the match color (Ko-fi)
        var picks: Bool {   // ⇥ stops here
            switch kind { case .state: false; default: true }
        }
    }

    struct LineGroup { let title: String; let lines: [Line]; var note: String? }

    private var section: String { Self.sections.contains(settingsTab) ? settingsTab : "general" }

    var body: some View {
        let shown = groups(section)
        let lines = shown.flatMap(\.lines)
        VStack(spacing: 0) {
            pathBar
            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(th.s).frame(width: 1).mask(PanelDashes())
                ScrollView {
                    content(shown)
                        .padding(EdgeInsets(top: 4, leading: 14, bottom: 10, trailing: 14))
                }
                .scrollIndicators(.never)
            }
            footer
        }
        .frame(width: 760, height: 470)
        .background(Color.black)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name(section))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(th.s, lineWidth: 1.5).shadow(color: th.s.opacity(0.6), radius: 5))
        .contentShape(Rectangle())
        .onTapGesture {}   // a click inside does not reach the "click outside closes" layer
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { key($0, lines) }
        .offset(chosen.offset)
    }

    // MARK: Frame

    private var pathBar: some View {
        let i = Self.sections.firstIndex(of: section) ?? 0
        return HStack(spacing: 10) {
            Text(verbatim: "SPACEDOCK://" + J("設定"))
            Text(verbatim: "/ 0\(i + 1) " + name(section))
            Spacer(minLength: 8)
            Text(verbatim: subtitle(section)).lineLimit(1)
            Button { model.panelSettingsOpen = false } label: {
                Text(verbatim: "✕").font(PanelFont.ui(12, .bold)).frame(width: 26, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Zamknij")
            .overlay(alignment: .leading) { Color.black.frame(width: 1.5) }
        }
        .font(PanelFont.mono(11, .medium))
        .foregroundStyle(.black)
        .padding(.leading, 10)
        .frame(height: 22)
        .background(th.s)
        // The bar moves the box inside the main window (it is a view over the panel, not a window of its own).
        // shortcut: no clamp to the main window's edges, closing and opening again puts it back in place.
        .gesture(DragGesture(coordinateSpace: .global)
            .onChanged { chosen.offset = CGSize(width: chosen.start.width + $0.translation.width, height: chosen.start.height + $0.translation.height) }
            .onEnded { _ in chosen.start = chosen.offset })
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(Self.sections.enumerated()), id: \.offset) { i, s in
                let on = s == section
                Button { settingsTab = s; chosen.row = nil } label: { PanelHot { hot in
                    Text(verbatim: (on ? "▶ " : "  ") + "\(i + 1). " + name(s))
                        .font(PanelFont.mono(12, .medium)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(on || hot ? th.k : th.t)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4).frame(height: 22)
                        .background(on ? th.k.opacity(0.1) : .clear)
                        .contentShape(Rectangle())
                } }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 12)
            Text(verbatim: "SYS.LOG").foregroundStyle(th.s)
            logLine(String(localized: "automat"), model.trusted ? "OK" : "--", model.trusted)
            logLine(String(localized: "uprawnienie"), model.trusted ? "OK" : U("Brak"), model.trusted)
            logLine(String(localized: "wersja"), Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "--", true)
        }
        .font(PanelFont.mono())
        .padding(10)
        .frame(width: 180, alignment: .leading)
    }

    private func logLine(_ name: String, _ value: String, _ ok: Bool) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: "> " + name + " ").foregroundStyle(th.t)
            Text(verbatim: value).foregroundStyle(ok ? th.k : th.e)
        }
        .lineLimit(1)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            hint("↑↓", String(localized: "sekcja"))
            hint("⇥", String(localized: "wiersz"))
            hint("←→", String(localized: "wartość"))
            hint("↵", String(localized: "akcja"))
            Spacer(minLength: 8)
            hint("ESC", String(localized: "zamknij"))
        }
        .font(PanelFont.mono())
        .padding(.horizontal, 12)
        .frame(height: 22)
        .overlay(alignment: .top) { Rectangle().fill(th.s).frame(height: 1).mask(PanelDashes(horizontal: true)) }
    }

    private func hint(_ keys: String, _ word: String) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: keys).foregroundStyle(th.k)
            Text(verbatim: word).foregroundStyle(th.t)
        }
    }

    // MARK: Lines

    private func content(_ groups: [LineGroup]) -> some View {
        var start = 0
        let offsets = groups.map { g in defer { start += g.lines.count }; return start }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.offset) { gi, g in
                HStack(spacing: 6) {
                    Text(verbatim: "┌─ " + g.title.uppercased()).fixedSize()
                    Rectangle().fill(th.s.opacity(0.6)).frame(height: 1)
                }
                .font(PanelFont.mono()).foregroundStyle(th.s)
                .padding(.top, 10).padding(.bottom, 3)
                ForEach(Array(g.lines.enumerated()), id: \.offset) { li, line in
                    lineView(line, index: offsets[gi] + li)
                }
                if let note = g.note {
                    Text(verbatim: "// " + note).font(PanelFont.mono()).foregroundStyle(th.s).lineSpacing(3)
                        .frame(maxWidth: 520, alignment: .leading).padding(.leading, 12).padding(.top, 2)
                }
            }
        }
    }

    private func lineView(_ l: Line, index: Int) -> some View {
        let on = chosen.row == index
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(verbatim: l.label).font(PanelFont.ui(12, .semibold)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.85)
                    .foregroundStyle(on ? th.k : th.t)
                Spacer(minLength: 8)
                value(l, index: index)
            }
            if let note = l.note {
                Text(verbatim: "// " + note).font(PanelFont.mono()).foregroundStyle(th.s).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            if let warn = l.warn {
                Text(verbatim: "!! " + warn).font(PanelFont.mono()).foregroundStyle(th.e).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 5).padding(.leading, 10).padding(.trailing, 4)
        .background(on ? th.k.opacity(0.08) : .clear)
        .overlay(alignment: .leading) { (on ? th.k : th.s).frame(width: on ? 2 : 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(l.label)
    }

    @ViewBuilder private func value(_ l: Line, index: Int) -> some View {
        switch l.kind {
        case let .options(options, picked, off, pick):
            HStack(spacing: 5) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                    let enabled = !off.contains(i)
                    Button { chosen.row = index; pick(i) } label: { PanelHot(enabled: enabled) { hot in
                        Text(verbatim: "[" + (i == picked ? "■" : " ") + option + "]")
                            .strikethrough(!enabled)
                            .foregroundStyle(i == picked ? .black : !enabled ? th.t.opacity(0.35) : hot ? th.k : th.t)
                            .padding(.horizontal, 2)
                            .background(i == picked ? th.k : .clear)
                    } }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                    .accessibilityLabel(option)
                    .accessibilityAddTraits(i == picked ? .isSelected : [])
                }
            }
            .font(PanelFont.mono(12, .medium)).lineLimit(1).fixedSize()
        case let .keys(keys, recording, record, clear):
            HStack(spacing: 6) {
                Button { chosen.row = index; record() } label: { PanelHot { hot in
                    Text(verbatim: "<" + (recording ? String(localized: "Naciśnij skrót…") : keys ?? String(localized: "Bez skrótu")) + ">")
                        .foregroundStyle(recording || hot ? .black : keys == nil ? th.t : th.k)
                        .padding(.horizontal, 4)
                        .background(recording || hot ? th.k : .clear)
                        .overlay(Rectangle().strokeBorder(th.s, style: StrokeStyle(lineWidth: 1, dash: keys == nil ? [3, 2] : [])))
                        .panelBlink(recording)
                } }
                .buttonStyle(.plain)
                .accessibilityLabel(recording ? String(localized: "Naciśnij skrót…") : keys ?? String(localized: "Bez skrótu"))
                if let clear {
                    Button(action: clear) { Text(verbatim: "✕").foregroundStyle(th.s).frame(width: 22, height: 22).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Usuń skrót")
                }
            }
            .font(PanelFont.mono(12, .medium)).lineLimit(1).fixedSize()
        case let .button(title, action):
            Button { chosen.row = index; action() } label: { PanelHot { hot in
                Text(verbatim: "{" + title.uppercased() + " ↵}")
                    .foregroundStyle(hot || l.accent ? .black : th.t)
                    .padding(.horizontal, l.accent ? 6 : 2)
                    .padding(.vertical, l.accent ? 2 : 0)
                    .background(hot ? th.t : l.accent ? th.k : .clear)
            } }
            .buttonStyle(.plain)
            .font(PanelFont.mono(12, .medium)).lineLimit(1).fixedSize()
        case let .state(ok):
            Text(verbatim: ok ? "[ OK ]" : "[ " + U("Brak") + " ]").font(PanelFont.mono(12, .medium))
                .foregroundStyle(ok ? th.k : th.e)
        }
    }

    // MARK: Keys

    private func key(_ press: KeyPress, _ lines: [Line]) -> KeyPress.Result {
        guard hotkeys.recording == nil, !hotkeys.recordingLayouts else { return .ignored }   // its own monitor has the keys
        switch press.key {
        case .upArrow, .downArrow:
            let i = (Self.sections.firstIndex(of: section) ?? 0) + (press.key == .upArrow ? -1 : 1)
            guard Self.sections.indices.contains(i) else { return .handled }   // the ends stay, like the window's arrows
            settingsTab = Self.sections[i]
            chosen.row = nil
            announce(name(Self.sections[i]))
        case .tab:
            guard !NSWorkspace.shared.isVoiceOverEnabled else { return .ignored }   // VoiceOver moves between the lines itself
            let stops = lines.indices.filter { lines[$0].picks }
            guard !stops.isEmpty else { return .handled }
            if press.modifiers.contains(.shift) {
                chosen.row = stops.last { $0 < (chosen.row ?? Int.max) } ?? stops.last
            } else {
                chosen.row = stops.first { $0 > (chosen.row ?? -1) } ?? stops.first
            }
            if let r = chosen.row { announce(lines[r].label + ", " + spoken(lines[r])) }
        case .leftArrow, .rightArrow:
            guard let r = chosen.row, lines.indices.contains(r), case let .options(options, picked, off, pick) = lines[r].kind else { return .handled }
            let step = press.key == .leftArrow ? -1 : 1
            var n = picked + step
            while options.indices.contains(n), off.contains(n) { n += step }
            if options.indices.contains(n) { pick(n) }
        case .return:
            guard let r = chosen.row, lines.indices.contains(r) else { return .handled }
            switch lines[r].kind {
            case let .keys(_, _, record, _): record()
            case let .button(_, action): action()
            default: break
            }
        default:
            return .ignored
        }
        return .handled
    }

    /// What a line is set to, said after its label.
    private func spoken(_ l: Line) -> String {
        switch l.kind {
        case let .options(options, picked, _, _): options.indices.contains(picked) ? options[picked] : ""
        case let .keys(keys, _, _, _): keys ?? String(localized: "Bez skrótu")
        case let .button(title, _): title
        case let .state(ok): ok ? "OK" : String(localized: "Brak")
        }
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: Sections

    private func name(_ s: String) -> String {
        switch s {
        case "restore": U("Przywracanie")
        case "shortcuts": U("Skróty")
        case "look": U("Wygląd")
        case "app": U("O aplikacji")
        default: U("Ogólne")
        }
    }

    private func subtitle(_ s: String) -> String {
        switch s {
        case "restore": U("Jak układam przestrzenie")
        case "shortcuts": U("Działają z każdej apki")
        case "look": U("Język i motyw")
        case "app": "SPACEDOCK " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
        default: U("Automat i zapis")
        }
    }

    private func groups(_ s: String) -> [LineGroup] {
        switch s {
        case "restore": restoreGroups
        case "shortcuts": shortcutGroups
        case "look": lookGroups
        case "app": appGroups
        default: generalGroups
        }
    }

    private func onOff(_ label: String, _ on: Bool, off: Set<Int> = [], note: String? = nil, _ set: @escaping (Bool) -> Void) -> Line {
        Line(label: label, kind: .options([U("Wył"), U("Wł")], picked: on ? 1 : 0, off: off, pick: { set($0 == 1) }), note: note)
    }

    private func modes(_ label: String, _ value: Binding<Bool>, note: String) -> Line {
        Line(label: label, kind: .options([U("Ręcznie"), U("Auto")], picked: value.wrappedValue ? 1 : 0, pick: { value.wrappedValue = $0 == 1 }), note: note)
    }

    private var generalGroups: [LineGroup] {
        let state = model.trusted
            ? Line(label: U("Automat pilnuje monitorów") + " " + J("監視"), kind: .state(ok: true))
            : Line(label: U("Automat wyłączony") + " " + J("監視"), kind: .button(String(localized: "Nadaj uprawnienie…"), { model.requestAccess() }),
                   warn: String(localized: "Bez uprawnienia Dostępność SpaceDock nie przestawia przestrzeni."))
        return [LineGroup(title: String(localized: "Automat"), lines: [
            state,
            modes(U("Przywracanie") + " " + J("復元"), $autoRestore,
                  note: String(localized: "Automatycznie: po podłączeniu lub odłączeniu monitora. Ręcznie: przycisk Przywróć")),
            modes(U("Zapis") + " " + J("保存"), $autoSave,
                  note: String(localized: "Automatycznie: zapisuje zmianę kolejności, gdy stoi 5 s, nigdy tuż po zmianie monitorów")),
            onOff(U("Przechodź na wykryte monitory"), followMonitors,
                  note: String(localized: "Po podłączeniu lub odłączeniu monitora okno samo pokazuje bieżący zestaw. Zestaw wybrany ręcznie zostaje.")) { followMonitors = $0 },
        ])]
    }

    private var restoreGroups: [LineGroup] {
        let methods = ["drag", "fullscreen", "bridge"]
        return [
            LineGroup(title: String(localized: "Metoda"), lines: [
                Line(label: U("Metoda") + " " + J("方式"),
                     kind: .options([U("Przeciąganie"), U("Pełny ekran"), U("Bezpośrednio")], picked: methods.firstIndex(of: restoreMethod) ?? 2,
                                    off: dragAvailable ? [] : [0], pick: { restoreMethod = methods[$0] }),
                     note: String(localized: "Przeciąganie: Mission Control i wirtualna mysz Karabinera. Pełny ekran: bez Karabinera, okna na chwilę wychodzą z pełnego ekranu, biurka zostają. Bezpośrednio: prywatna funkcja macOS 26+, bez myszy i Karabinera, ułamek sekundy"),
                     warn: dragAvailable ? nil : String(localized: "Przeciąganie wymaga Karabiner-Elements")),
            ]),
            LineGroup(title: String(localized: "Po przywróceniu"), lines: [
                Line(label: U("Apki spoza układu") + " " + J("外"),
                     kind: .options([U("Zostaw"), U("Schowaj")], picked: outsideApps == "hide" ? 1 : 0, pick: { outsideApps = $0 == 1 ? "hide" : "leave" }),
                     note: String(localized: "Schowaj: przy każdym przywróceniu apki pełnoekranowe spoza układu wychodzą z pełnego ekranu i są minimalizowane. Automat schowa też świeżo otwartą, niezapisaną apkę. Apek nigdy nie zamykamy.")),
                onOff(U("Okna na biurkach") + " " + J("窓"), restoreWindows && desktopWindowsSupported, off: desktopWindowsSupported ? [] : [0, 1],
                      note: desktopWindowsSupported
                          ? String(localized: "Zwykłe okna wracają na swoje biurko, monitor i miejsce. Okien spoza zapisu nie ruszamy.")
                          : String(localized: "Wymaga macOS 26 lub nowszego.")) { restoreWindows = $0 },
            ]),
        ]
    }

    private func shortcut(_ label: String, _ a: Hotkeys.Action) -> Line {
        let recording = hotkeys.recording == a
        var warn: String?
        if recording, let hint = hotkeys.hint {
            warn = hint == .needsModifier
                ? String(localized: "Dodaj ⌘, ⌃ lub ⌥, sam klawisz zabrałby zwykłe pisanie.")
                : String(localized: "Ten skrót nie dotarł do SpaceDock: zajmuje go macOS (np. ⌃⌘D to Słownik, ⌃⌘Q blokada ekranu) albo inna apka. Wybierz inny, np. z ⌃⌥⌘.")
        } else if hotkeys.taken.contains(a) {
            warn = String(localized: "Zajęty przez inną apkę, wybierz inny.")
        }
        let keys = Hotkeys.label(a)
        return Line(label: label,
                    kind: .keys(keys, recording: recording, record: { recording ? hotkeys.stop() : hotkeys.record(a) },
                                clear: keys == nil ? nil : { hotkeys.clear(a) }),
                    note: recording ? String(localized: "Esc: anuluj") : nil, warn: warn)
    }

    private var shortcutGroups: [LineGroup] {
        let layouts = Hotkeys.layoutModifiers().map { $0.label + " + 1–9" }
        var warn: String?
        if !layoutKeys.isEmpty, Hotkeys.layoutsCommandOnly() {
            warn = String(localized: "⌘1–9 przełącza karty w przeglądarkach i okna w IntelliJ. SpaceDock przejmie te skróty we wszystkich apkach. Dodaj ⌃ albo ⌥.")
        } else if hotkeys.layoutsTaken {
            warn = String(localized: "Część tych skrótów zajmuje inna apka, wybierz inne modyfikatory.")
        }
        return [
            LineGroup(title: String(localized: "Akcje"), lines: [
                shortcut(U("Zapisz") + " " + J("保存"), .save),
                shortcut(U("Przywróć") + " " + J("復元"), .restore),
                shortcut(U("Przywróć z brakującymi"), .restoreOpen),
            ], note: String(localized: "Działają z każdej apki. Domyślnie bez skrótów.")),
            LineGroup(title: String(localized: "Układy"), lines: [
                Line(label: U("Skróty układów") + " " + J("鍵"),
                     kind: .keys(layouts, recording: hotkeys.recordingLayouts,
                                 record: { hotkeys.recordingLayouts ? hotkeys.stop() : hotkeys.recordLayouts() },
                                 clear: layouts == nil ? nil : { UserDefaults.standard.removeObject(forKey: Hotkeys.layoutsKey); hotkeys.stop() }),
                     note: hotkeys.recordingLayouts
                         ? String(localized: "Kliknij, przytrzymaj modyfikatory (np. ⌃⌥) i puść. Esc: anuluj, Delete: usuń")
                         : String(localized: "Numer to pozycja układu na liście obecnego zestawu: ⌃⌥1 pierwszy, ⌃⌥2 drugi. Numer bez układu daje sygnał dźwiękowy."),
                     warn: warn),
                Line(label: U("Skrót układu"),
                     kind: .options([U("Przestawia"), U("Z apkami")], picked: layoutHotkeyMode == "open" ? 1 : 0,
                                    pick: { layoutHotkeyMode = $0 == 1 ? "open" : "move" }),
                     note: layoutHotkeyMode == "open" ? String(localized: "przywraca z brakującymi apkami") : String(localized: "tylko przestawia przestrzenie")),
            ]),
        ]
    }

    private var lookGroups: [LineGroup] {
        let language = appLanguage().isEmpty ? (Bundle.main.preferredLocalizations.first ?? "") : appLanguage()
        let languages = ["pl", "en", "es", "zh-Hans"]
        return [LineGroup(title: String(localized: "Wygląd"), lines: [
            Line(label: U("Język") + " " + J("言語"),
                 kind: .options(languages.map { String($0.prefix(2)).uppercased() }, picked: languages.firstIndex { language.hasPrefix($0) } ?? -1,
                                off: model.busy ? [0, 1, 2, 3] : [], pick: { setAppLanguage(languages[$0]) }),
                 note: String(localized: "Nowy język działa po ponownym uruchomieniu SpaceDock.")),
            Line(label: U("Wygląd") + " " + J("外観"),
                 kind: .options([U("Zwykły"), U("Neon")], picked: 1, pick: { i in
                     guard i == 0 else { return }   // the settings follow the look: the normal window, same section
                     model.panelSettingsOpen = false
                     UserDefaults.standard.set(false, forKey: PanelKey.on)
                     NSApp.activate(ignoringOtherApps: true)
                     openSettings()
                 })),
            Line(label: U("Motyw"), kind: .options(["1", "2", "3"], picked: themeNumber - 1, pick: { themeNumber = $0 + 1 })),
        ])]
    }

    private var appGroups: [LineGroup] {
        var lines = [onOff(U("Uruchamiaj przy logowaniu") + " " + J("起動"), model.loginItem) { model.setLoginItem($0) }]
        if Updates.updater != nil {
            lines.append(onOff(U("Sprawdzaj aktualizacje automatycznie") + " " + J("更新"), autoUpdates) { Updates.setAutomaticChecks($0) })
            lines.append(Line(label: U("Aktualizacje"), kind: .button(String(localized: "Sprawdź teraz"), { Updates.check() })))
        }
        lines.append(Line(label: U("Przewodnik"), kind: .button(String(localized: "Pokaż przewodnik"), {
            model.panelSettingsOpen = false
            Guide.shared.start(model)
        }), note: String(localized: "Okno, zestawy, zapis, przywracanie i ustawienia, krok po kroku.")))
        if WhatsNew.current != nil {
            lines.append(Line(label: U("Nowości"), kind: .button(String(localized: "Pokaż nowości"), {
                model.panelSettingsOpen = false
                WhatsNew.show(model)
            }), note: String(localized: "Co się zmieniło w tej wersji.")))
        }
        lines.append(Line(label: U("Log"), kind: .button(String(localized: "Pokaż log"), { NSWorkspace.shared.open(logFile) }),
                          note: String(localized: "Bez tytułów okien, można go dołączyć do zgłoszenia.")))
        return [
            LineGroup(title: String(localized: "Apka"), lines: lines),
            LineGroup(title: String(localized: "Wsparcie"), lines: [
                Line(label: U("Wesprzyj SpaceDock") + " " + J("支援"), kind: .button(String(localized: "Wesprzyj na Ko-fi"), { NSWorkspace.shared.open(supportURL) }),
                     note: String(localized: "Apka jest darmowa. Wpłata nic nie odblokowuje."), accent: true),
            ]),
        ]
    }
}

final class PanelLinePick: ObservableObject {
    @Published var row: Int?
    @Published var offset = CGSize.zero   // moved by dragging the path bar
    var start = CGSize.zero
}

/// A dashed 1 pt line as a mask (vertical by default), for the console's separators.
private struct PanelDashes: View {
    var horizontal = false
    var body: some View {
        GeometryReader { g in
            Path { p in
                if horizontal { p.move(to: .zero); p.addLine(to: CGPoint(x: g.size.width, y: 0)) }
                else { p.move(to: .zero); p.addLine(to: CGPoint(x: 0, y: g.size.height)) }
            }
            .stroke(style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        }
    }
}

// MARK: - Layouts (design QA)

/// A layout in the rail's tree: number, name (a field when unnamed or being renamed), 現 on the
/// one on screen, its shortcut. Looked at = filled in the save's color; under the pointer inverted.
struct PanelLayoutRow: View {
    @EnvironmentObject var model: Model
    let th: PanelTheme
    let key: String
    let layout: NamedLayout
    let position: Int
    @AppStorage(Hotkeys.layoutsKey) private var layoutKeys = ""   // redraws the shortcut when it changes
    @FocusState private var focused: Bool

    var body: some View {
        let open = model.rowMenu == layout.id
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                row
                // ⋯ opens rename / delete under the row (no right click needed).
                Button { model.rowMenu = open ? nil : layout.id } label: { PanelHot { hot in
                    Text(verbatim: "⋯").font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(open || hot ? .black : th.t)
                        .frame(width: 19, height: 19)
                        .background(PanelScanned(color: open || hot ? th.s : .black))
                        .overlay(Rectangle().strokeBorder(th.s, lineWidth: 1))
                        .contentShape(Rectangle())
                } }
                .buttonStyle(.plain)
                .help("Zmień nazwę, ustaw jako domyślny albo usuń")
                .accessibilityLabel("Zmień nazwę, ustaw jako domyślny albo usuń")
            }
            if open {
                HStack(spacing: 4) {
                    action(U("Zmień nazwę") + " " + J("改名"), color: th.s) {
                        model.rowMenu = nil; model.commitRenaming(); model.drafts[layout.id] = layout.name ?? ""; model.renaming = layout.id
                    }
                    if model.sets[key]?.defaultID != layout.id {
                        action(U("Ustaw jako domyślny"), color: th.s) { model.rowMenu = nil; model.setDefault(key, layout.id) }
                    }
                    action(U("Usuń") + " " + J("削除"), color: th.e) { model.rowMenu = nil; model.deleteLayout(key, layout.id) }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12)
            }
        }
    }

    /// A rename / delete button under the row: framed in its color, filled under the pointer.
    private func action(_ label: String, color: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { PanelHot { hot in
            Text(verbatim: label).font(PanelFont.ui(10, .bold)).tracking(0.3).lineLimit(1).fixedSize()
                .foregroundStyle(hot ? .black : color)
                .padding(.horizontal, 8)
                .frame(minHeight: 18)
                .background(PanelScanned(color: hot ? color : .black))
                .overlay(Rectangle().strokeBorder(color, lineWidth: 1))
                .contentShape(Rectangle())
        } }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var row: some View {
        let viewed = model.viewed(key)?.id == layout.id
        let onScreen = key == model.current && model.sets[key]?.selected == layout.id
        let editing = layout.name == nil || model.renaming == layout.id
        PanelHot { hot in
            let fill: Color = viewed ? th.s : hot && !editing ? (onScreen ? th.k : th.s) : .black
            let text: Color = fill != .black ? .black : onScreen ? th.k : th.t
            HStack(spacing: 6) {
                Text(verbatim: String(format: "%02d", position)).font(PanelFont.display(10))
                if editing { field(text) } else {
                    Text(verbatim: (layout.name ?? "").uppercased()).font(PanelFont.ui(11, .bold)).tracking(0.33)
                        .lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 0)
                // CURRENT is the row's own color (lime frame and text); the default has its word.
                if onScreen, model.differs(key) {
                    Text(verbatim: "▲").font(PanelFont.mono(9)).foregroundStyle(fill != .black ? .black : th.w)
                        .padding(.horizontal, 2).frame(height: 14)
                        .overlay(Rectangle().strokeBorder(fill != .black ? .black : th.w, lineWidth: 1))
                        .help("Obecny układ jest inny niż zapis")
                        .accessibilityLabel("Obecny układ jest inny niż zapis")
                }
                if model.sets[key]?.defaultID == layout.id {
                    Text(verbatim: U("Domyślny")).font(PanelFont.mono(9, .medium)).lineLimit(1).fixedSize()
                        .foregroundStyle(fill != .black ? .black : th.s)
                        .padding(.horizontal, 3).frame(height: 14)
                        .overlay(Rectangle().strokeBorder(fill != .black ? .black : th.s, lineWidth: 1))
                        .help("Ten układ wraca po podłączeniu tych monitorów")
                }
                if key == model.current, let s = Hotkeys.layoutLabel(position) { Text(verbatim: s).font(PanelFont.mono(10, .medium)).fixedSize() }
            }
            .foregroundStyle(text)
            .padding(.horizontal, 6)
            .frame(height: 19)
            .background(PanelScanned(color: fill))
            .overlay(Rectangle().strokeBorder(onScreen ? th.k : th.s, lineWidth: onScreen && viewed ? 1.5 : 1))   // CURRENT: lime, also when viewed
            .contentShape(Rectangle())
        }
        .onTapGesture { if !editing { model.viewedID = layout.id } }
        .simultaneousGesture(TapGesture(count: 2).onEnded {   // double click on the connected set: restore it
            if !editing, key == model.current, model.trusted, !model.busy { model.restore(key, layout.id) }
        })
        .accessibilityValue(onScreen ? Text("Bieżący") : Text(verbatim: ""))
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityAddTraits(viewed ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if !editing { model.viewedID = layout.id } }
    }

    /// Dashed field "NAME IT"; leaving it saves (shared rules: Model.commitDraft).
    private func field(_ color: Color) -> some View {
        let t = model.draft(layout).trimmingCharacters(in: .whitespaces)
        let error = !model.draftInvalid(key, layout) ? nil
            : t.isEmpty ? String(localized: "Wpisz nazwę układu.") : String(localized: "Ten zestaw ma już układ „\(t)”. Wpisz inną nazwę.")
        return TextField(U("Nadaj nazwę"), text: Binding(get: { model.draft(layout) }, set: { model.drafts[layout.id] = $0 }),
                  onEditingChanged: { editing in if !editing { model.commitDraft(key, layout, keepIfBad: false) } },
                  onCommit: { model.commitDraft(key, layout, keepIfBad: true) })
            .textFieldStyle(.plain)
            .font(PanelFont.ui(11, .bold))
            .padding(.horizontal, 3)
            .frame(height: 15)
            .overlay(Rectangle().strokeBorder(error != nil ? th.e : color, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
            .accessibilityValue(error.map { model.draft(layout) + ", " + $0 } ?? model.draft(layout))   // the red border alone says nothing to VoiceOver
            .help(error ?? "")
            .onExitCommand { model.renaming = nil; model.drafts[layout.id] = nil }
            .focused($focused)
            .onAppear { focusAtEnd($focused) }
    }
}

/// Window frame of the neon look's dialogs: the status block's double frame, a title bar in the
/// frame's color, black inside.
private struct PanelDialog<Content: View>: View {
    let color: Color
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).font(PanelFont.ui(12, .bold)).tracking(1.7).foregroundStyle(.black)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                .background(color)
            VStack(alignment: .leading, spacing: 10) { content() }.padding(14)
        }
        .frame(width: 300)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(color, lineWidth: 1))
        .padding(5)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color, lineWidth: 2).shadow(color: color.opacity(0.6), radius: 5))
        .padding(10)
        .background(Color.black)
    }
}

/// A dialog button: filled (the main action) or framed; off = dashed, struck through, 0.4.
private func panelDialogButton(_ label: String, _ color: Color, filled: Bool, enabled: Bool = true, action: @escaping () -> Void) -> some View {
    Button(action: action) { PanelHot(enabled: enabled) { hot in
        Text(verbatim: label).font(PanelFont.ui(12, .bold)).tracking(1).strikethrough(!enabled)
            .foregroundStyle(filled || hot ? .black : color)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .background(PanelScanned(color: filled || hot ? color : .black))
            .overlay(Rectangle().strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: enabled ? [] : [3, 2])))
            .contentShape(Rectangle())
    } }
    .buttonStyle(.plain)
    .disabled(!enabled)
    .opacity(enabled ? 1 : 0.4)
}

/// "Save as new" / first save in the neon look: the name is required and unique in the set.
struct PanelNameSheet: View {
    @EnvironmentObject var model: Model
    let first: Bool
    @AppStorage(PanelKey.theme) private var themeNumber = 1

    var body: some View {
        let th = PanelTheme.number(themeNumber)
        let t = model.newName.trimmingCharacters(in: .whitespaces)
        let taken = model.nameTaken(t, in: model.current), ok = !t.isEmpty && !taken
        let save = { if ok { model.saveAsNew(t); model.naming = nil } }
        PanelDialog(color: th.s, title: first ? J("初回") + " " + U("Pierwszy układ") : J("新規") + " " + U("Nowy układ")) {
            VStack(alignment: .leading, spacing: 2) {
                if first {
                    Text(verbatim: U("\(model.title(model.current)) nie ma jeszcze żadnego układu."))
                    Text(verbatim: U("Nadaj nazwę pierwszemu."))
                } else {
                    Text(verbatim: U("Nazwa układu · inna niż pozostałe"))
                }
            }
            .font(PanelFont.mono()).foregroundStyle(th.t)
            TextField(U("np. Praca"), text: $model.newName)
                .textFieldStyle(.plain)
                .font(PanelFont.ui(14, .bold)).foregroundStyle(th.k)
                .padding(.horizontal, 6)
                .frame(height: 26)
                .overlay(Rectangle().strokeBorder(taken ? th.e : th.t, lineWidth: 1))
                .onSubmit(save)
            if taken { Text(verbatim: "✕ " + U("Ten zestaw ma już układ „\(t)”. Wpisz inną nazwę.")).font(PanelFont.mono()).foregroundStyle(th.e) }
            HStack(spacing: 8) {
                Spacer()
                panelDialogButton(U("Anuluj"), th.t, filled: false) { model.naming = nil }.keyboardShortcut(.cancelAction)
                panelDialogButton(U("Zapisz") + " " + J("保存"), th.k, filled: true, enabled: ok, action: save).keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// "Delete layout?" in the neon look; says which layout moves up and its new shortcut.
struct PanelDeleteSheet: View {
    @EnvironmentObject var model: Model
    let request: DeleteRequest
    @AppStorage(PanelKey.theme) private var themeNumber = 1

    var body: some View {
        let th = PanelTheme.number(themeNumber)
        let ls = model.layouts(request.key)
        let i = ls.firstIndex { $0.id == request.layout } ?? 0
        PanelDialog(color: th.e, title: J("削除") + " " + U("Usunąć układ?")) {
            if ls.indices.contains(i) {
                Text(verbatim: String(format: "%02d ", i + 1) + model.name(of: ls[i]).uppercased())
                    .font(PanelFont.ui(16, .bold)).foregroundStyle(th.e).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: U("Tego nie da się cofnąć."))
                if ls.indices.contains(i + 1) {
                    Text(verbatim: String(format: "%02d ", i + 2) + model.name(of: ls[i + 1]).uppercased() + " › " + U("poz.")
                         + String(format: " %02d", i + 1) + (Hotkeys.layoutLabel(i + 1).map { " · " + U("skrót") + " " + $0 } ?? ""))
                }
            }
            .font(PanelFont.mono()).foregroundStyle(th.t).lineLimit(1)
            HStack(spacing: 8) {
                Spacer()
                panelDialogButton(U("Anuluj"), th.t, filled: false) { model.deleting = nil }.keyboardShortcut(.cancelAction)
                panelDialogButton(U("Usuń") + " " + J("削除"), th.e, filled: true) {
                    model.performDelete(request.key, request.layout)
                    model.deleting = nil
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - Check

/// `panel-shot <png> [width height [set]]`: the panel look drawn off screen from the real saves
/// and bars, to check it without a screen recording permission. Theme and language come from
/// the usual arguments (`-panelTheme 2 -AppleLanguages '(en)'`). `-shotNormal YES`: the normal look;
/// `-shotLayout N`: look at layout N of the set (a preview when it is not the selected one);
/// `-shotRowMenu YES`: with its ⋯ open; `-shotDemo <file>`: made-up monitors (Model.demo);
/// `-shotKeys "2,1,Nie otwarte"`: monitor 2 framed, its first Space picked, with that note.
/// `-shotDrag YES`: what follows the pointer while each tile is dragged (neon).
/// `-shotKeys "monitor[,tile[,note]]"` (1-based): the keyboard state for panel-shot.
private func shotKeys(_ model: Model) {
    guard let k = UserDefaults.standard.string(forKey: "shotKeys") else { return }
    let p = k.split(separator: ",", maxSplits: 2).map(String.init), ms = model.displays(model.selection ?? model.current)
    if let m = Int(p[0]), ms.indices.contains(m - 1) { model.kbMonitor = ms[m - 1] }
    if p.count > 1, let t = Int(p[1]) { model.kbTile = t - 1 }
    if p.count > 2 { model.kbNote = p[2] }
}

private extension Double { func nonZeroOr(_ d: Double) -> Double { self == 0 ? d : self } }

func panelShot(_ args: [String]) {
    guard let out = args.first else { print("panel-shot <png> [width height [set]]"); return }
    let number = { (i: Int) in args.count > i ? Double(args[i]) : nil }
    NSApplication.shared.setActivationPolicy(.accessory)
    let model = Model()
    if let demo = UserDefaults.standard.string(forKey: "shotDemo") { model.demo(demo) }
    if let i = number(3).map({ Int($0) - 1 }), model.profiles.indices.contains(i) { model.selection = model.profiles[i] }
    let n = UserDefaults.standard.integer(forKey: "shotLayout"), ls = model.layouts(model.selection ?? model.current)
    if ls.indices.contains(n - 1) { model.viewedID = ls[n - 1].id }
    if UserDefaults.standard.bool(forKey: "shotRowMenu"), ls.indices.contains(n - 1) { model.rowMenu = ls[n - 1].id }   // its ⋯ open
    shotKeys(model)
    if let k = UserDefaults.standard.string(forKey: "shotOpenDesktop") { model.openDesktops = Set(k.split(separator: ",").map(String.init)) }   // "display#tile": its window list open
    if UserDefaults.standard.string(forKey: "shotDemo") == nil { model.expanded = UserDefaults.standard.bool(forKey: "shotFolded") ? [] : Set(model.profiles) }
    let size = NSSize(width: number(1) ?? 1100, height: number(2) ?? 700)
    let window = NSWindow(contentRect: NSRect(origin: UserDefaults.standard.bool(forKey: "shotOnScreen") ? CGPoint(x: 60, y: 60) : CGPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    let normal = UserDefaults.standard.bool(forKey: "shotNormal")
    let dark = UserDefaults.standard.bool(forKey: "shotDark")   // the normal look in dark mode
    if normal { NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }
    let banner = UserDefaults.standard.string(forKey: "shotBanner")   // warn | info | open: the restore banner alone
    let picked = model.selection, opened = model.expanded
    if normal { model.selection = nil; model.expanded = [] }   // rows come after the sidebar's width (below)
    let host = NSHostingView(rootView: Group {
        if let banner { PanelRestoreBanner(warning: banner == "warn", info: BannerInfo(name: UserDefaults.standard.string(forKey: "shotBannerName") ?? "Wieczór", switched: true, opening: banner == "open",
                                                                       problems: banner == "result" ? 2 : nil)) }
        else if UserDefaults.standard.bool(forKey: "shotDrag") {
            let th = PanelTheme.number(UserDefaults.standard.integer(forKey: PanelKey.theme))
            VStack(spacing: 10) { ForEach(Array(PanelData(model, key: model.selection ?? model.current).tiles.enumerated()), id: \.offset) { PanelDragPreview(th: th, tile: $0.element, width: { 150 }) } }
        } else if normal { ContentView().background(Color(nsColor: .windowBackgroundColor)) } else { PanelView() } }   // the window's background, which the bitmap leaves out
        .environmentObject(model).environment(\.colorScheme, normal && !dark ? .light : .dark))
    window.contentView = host
    if UserDefaults.standard.bool(forKey: "shotKey") {   // a real, active window on screen: the list animates and highlights as when clicked
        window.styleMask = [.titled, .resizable]; window.setFrameOrigin(CGPoint(x: 60, y: 60))
        NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
    }
    window.orderFrontRegardless()
    if normal {   // off screen the sidebar starts narrower than its minimum: widen it before its rows
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        func split(_ v: NSView) -> NSSplitView? { v as? NSSplitView ?? v.subviews.lazy.compactMap(split).first }
        split(host)?.setPosition(max(260, CGFloat(UserDefaults.standard.double(forKey: "shotSidebar"))), ofDividerAt: 0)   // `-shotSidebar 300`
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        model.selection = picked; model.expanded = opened
        shotKeys(model)   // the selection change above cleared them
        // `-shotSteps "2,3.1,2"`: clicks in the sidebar one after another, "N" folds or opens set N,
        // "N.M" picks its layout M (stale rows after folding showed only this way, 2026-12-13).
        for step in (UserDefaults.standard.string(forKey: "shotSteps") ?? "").split(separator: ",") {
            if step == "u" || step == "d" {   // ↑ / ↓ in the window
                model.stepLayout(step == "d" ? 1 : -1)
                RunLoop.main.run(until: Date().addingTimeInterval(UserDefaults.standard.double(forKey: "shotStepDelay").nonZeroOr(0.4)))
                continue
            }
            let p = step.split(separator: ".").compactMap { Int($0) }
            guard let i = p.first, model.profiles.indices.contains(i - 1) else { continue }
            let key = model.profiles[i - 1]
            if p.count == 2, model.layouts(key).indices.contains(p[1] - 1) {
                model.selection = key; model.viewedID = model.layouts(key)[p[1] - 1].id
            } else { withAnimation { if model.expanded.contains(key) { model.expanded.remove(key) } else { model.expanded.insert(key) } } }
            RunLoop.main.run(until: Date().addingTimeInterval(UserDefaults.standard.double(forKey: "shotStepDelay").nonZeroOr(0.4)))
        }
    }
    RunLoop.main.run(until: Date().addingTimeInterval(2))   // past the opening reveal
    // `-panelShotLive YES`: the picture the window server composed (layer shadows, blending), which
    // drawing the view into a bitmap leaves out. A process may take its own window without the
    // screen recording permission; the call is gone from the SDK, so it is looked up by name.
    if UserDefaults.standard.bool(forKey: "panelShotLive"), let symbol = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage") {
        typealias Take = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let take = unsafeBitCast(symbol, to: Take.self)
        if let image = take(.null, 1 << 3, UInt32(window.windowNumber), 1)?.takeRetainedValue() {   // this window only, without its frame
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
            return
        }
        print("panel-shot: the window server gave no picture, drawing the view instead")
    }
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
}
