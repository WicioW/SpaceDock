import AppKit
import SwiftUI

// "What's new" after an update (docs/app.md, "Co nowego"): a bubble at the menu bar icon, once, on
// the first launch of a version that has an entry below. "Show Me" runs the guide's bubbles at the
// new places only. One system bubble for both looks; the guide's steps switch to the normal look.

enum WhatsNew {
    struct Item {
        let symbol: String
        let title: String   // keys (the Polish text), as in the guide
        let text: String
        var anchor: GuideAnchor? = nil   // a place in the window for "Show Me"
    }

    /// Version → what is new in it. Written in the app, not read from the release notes: works
    /// offline and always matches the installed version. A version with something new needs its
    /// entry, under its exact number, before it is released.
    static let entries: [String: [Item]] = [
        "0.6.0": [
            Item(symbol: "checkmark.seal", title: "Działa na macOS 27.3",
                 text: "Ten macOS zablokował dawny sposób przenoszenia przestrzeni, więc SpaceDock robi to teraz inaczej. Układanie przerwiesz klawiszem Esc."),
            Item(symbol: "hand.draw", title: "Przeciągaj kafelki",
                 text: "Jak w Mission Control, w układzie na ekranie: kafelki się rozsuwają, a przestrzeń przestawia się od razu, także na inny monitor. Kafelki stoją w kolejności z ekranu, a żółte „Przestawione z N” ma tylko przesunięty.",
                 anchor: .monitors),
            Item(symbol: "plus.rectangle.on.rectangle", title: "Dodawaj i zamykaj biurka",
                 text: "„+” za kafelkami monitora dodaje na nim biurko, a ✕ na kafelku zamyka puste."),
            Item(symbol: "dock.rectangle", title: "Zminimalizowane okna",
                 text: "Na mapie biurka stoją w pasku Docka na dole i nie zasłaniają otwartych okien. Biurko spoza zapisu też pokazuje swoje okna.",
                 anchor: .minimized),
        ],
    ]

    static let lastKey = "lastVersion"
    static var version: String? { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String }
    /// This version's entry, if it has one (menu items and Settings show only then).
    static var current: [Item]? { version.flatMap { entries[$0] } }
    /// The version this launch came from, for "Updated from …" (this session only).
    static var from: String?
    private static var popover: NSPopover?

    /// The first launch after an update? Without a remembered version (before 0.6.0 nothing kept
    /// it) a known user is updating, anyone else is new: the guide is theirs instead.
    static func updated(current: String, last: String?, knownUser: Bool) -> Bool {
        last.map { Updates.isNewer(current, than: $0) } ?? knownUser
    }

    /// At launch, before `Guide.showOnce` marks the guide as shown (that flag tells a new install).
    static func atLaunch(_ model: Model) {
        let d = UserDefaults.standard
        guard let v = version, d.string(forKey: "shotDemo") == nil, d.string(forKey: "guideShot") == nil else { return }
        let last = d.string(forKey: lastKey)
        d.set(v, forKey: lastKey)
        guard updated(current: v, last: last, knownUser: d.bool(forKey: Guide.shownKey) || !model.sets.isEmpty) else { return }
        from = last
        log("Aktualizacja: \(last ?? "?") → \(v)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {   // after the window and the menu bar icon are up
            // One at a time: the support window waits until What's New (and its steps) is closed.
            if entries[v] != nil { show(model, then: SupportWindow.show) } else { SupportWindow.show() }
        }
    }

    /// The bubble at the menu bar icon; at the window's title when the icon cannot be found
    /// (hidden by the system, or behind the notch).
    /// `then`: once the bubble is closed in any way, after "Show Me" when its steps end.
    static func show(_ model: Model, then: (() -> Void)? = nil, done: ((NSPopover) -> Void)? = nil) {
        guard let v = version, let items = entries[v] else { return }
        popover?.close()
        let p = NSPopover()
        p.behavior = .transient
        var steps = false, token: NSObjectProtocol?
        token = NotificationCenter.default.addObserver(forName: NSPopover.didCloseNotification, object: p, queue: .main) { _ in
            token.map(NotificationCenter.default.removeObserver)
            if !steps { then?() }
        }
        let hosting = NSHostingController(rootView: WhatsNewView(
            version: v, from: from == v ? nil : from, items: items,
            showMe: items.contains { $0.anchor != nil } ? {
                steps = true
                p.close()
                Guide.shared.start(model, steps: items.compactMap { i in
                    i.anchor.map { Guide.Step(anchor: $0, title: i.title, text: i.text, edge: .minY) }
                }, then: then)
            } : nil,
            close: { p.close() }))
        hosting.sizingOptions = [.preferredContentSize]   // without it the popover is 0×0 (Multiverse 0.1.12)
        p.contentViewController = hosting
        popover = p
        NSApp.activate(ignoringOtherApps: true)
        // MenuBarExtra hands out no status item: its button is the content of our status bar window.
        let icon = NSApp.windows.first { $0.className == "NSStatusBarWindow" && $0.isVisible && $0.screen != nil }?.contentView
        guard let anchor = icon ?? Guide.shared.anchors[.title]?.view, anchor.window != nil else { log("Co nowego: brak ikony i okna"); then?(); return }
        p.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        hosting.view.window?.makeKey()
        log("Co nowego: dymek \(v)" + (icon == nil ? " przy oknie" : ""))
        done?(p)
    }
}

struct WhatsNewView: View {
    let version: String
    let from: String?
    let items: [WhatsNew.Item]
    let showMe: (() -> Void)?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Nowe w SpaceDock \(version)").font(.headline).accessibilityAddTraits(.isHeader)
                if let from { Text("Zaktualizowano z \(from)").font(.caption).foregroundStyle(.secondary) }
            }
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: items[i].symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 26)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(items[i].title)).fontWeight(.semibold)
                        Text(LocalizedStringKey(items[i].text)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            HStack {
                Spacer()
                if let showMe { Button("Pokaż", action: showMe) }
                Button("OK", action: close).keyboardShortcut(.defaultAction)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 380)
    }
}

/// "What's New in 0.6.0…" (menu bar menu, Help menu), only while this version has an entry.
struct WhatsNewCommand: View {
    @EnvironmentObject var model: Model

    var body: some View {
        if WhatsNew.current != nil, let v = WhatsNew.version {
            Button { WhatsNew.show(model) } label: { Label("Co nowego w \(v)…", systemImage: "sparkles") }
        }
    }
}

/// `whatsnew-shot <png>`: the bubble of this bundle's version, hung from a small window, into a
/// picture (Bundle language: `-AppleLanguages "(es)"`; dark: `-shotDark YES`; "Updated from":
/// `-whatsNewFrom 0.5.0`). Nothing is written to the defaults.
func whatsNewShot(_ args: [String]) {
    guard let out = args.first else { print("whatsnew-shot <png>"); return }
    guard WhatsNew.current != nil else { print("Brak wpisu dla wersji \(WhatsNew.version ?? "–")"); return }
    // The app's own run loop: only a running app becomes active, and only then Return's button is in color.
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApp.appearance = NSAppearance(named: UserDefaults.standard.bool(forKey: "shotDark") ? .darkAqua : .aqua)
    DispatchQueue.main.async {
        // A window under the bubble, so its material has something to blend with; a small view at
        // its top stands in for the menu bar icon.
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 900)
        let back = NSWindow(contentRect: NSRect(x: screen.minX + 80, y: screen.maxY - 540, width: 520, height: 540), styleMask: .borderless, backing: .buffered, defer: false)
        let icon = NSView(frame: NSRect(x: 245, y: 516, width: 30, height: 22))
        back.contentView?.addSubview(icon)
        back.orderFrontRegardless()
        Guide.shared.anchors[.title] = WeakView(view: icon)
        WhatsNew.from = UserDefaults.standard.string(forKey: "whatsNewFrom")
        WhatsNew.show(Model()) { p in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                let ids = [p.contentViewController?.view.window?.windowNumber ?? 0, back.windowNumber].map { CGWindowID($0) }   // front first
                shootOwnWindows(ids, to: out)
                print("Zapisano \(out)")
                exit(0)
            }
        }
    }
    NSApp.run()
}
