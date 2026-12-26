import AppKit
import Combine
import SwiftUI

// The guide (docs/przewodnik.md): numbered bubbles whose arrows point at the real parts of the main
// window and of Settings, one at a time, with Skip on every step. Shown once on the first launch,
// and again from the menu bar, the Help menu and Settings → App.

/// Places the guide points at. Each one is an `NSView` behind that part (`.guideAnchor(_:)`), so
/// the bubble hangs on the view itself and follows the window when it moves or resizes.
enum GuideAnchor: String {
    case title, permission, sets, saveAsNew, save, restore, autoMode, otherApps, shortcuts, kofi
    case monitors, minimized   // "Show Me" in What's New (WhatsNew.swift)
}

extension View {
    func guideAnchor(_ anchor: GuideAnchor) -> some View {
        background(GuideAnchorView(anchor: anchor))
    }
}

private struct GuideAnchorView: NSViewRepresentable {
    let anchor: GuideAnchor
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        Guide.shared.anchors[anchor] = WeakView(view: v)
        return v
    }
    func updateNSView(_ v: NSView, context: Context) { Guide.shared.anchors[anchor] = WeakView(view: v) }
}

struct WeakView { weak var view: NSView? }

final class Guide {
    static let shared = Guide()
    static let shownKey = "guideShown"

    struct Step {
        let anchor: GuideAnchor
        let title: String   // keys (the Polish text): VoiceOver reads them out too, so not LocalizedStringKey
        let text: String
        var settingsTab: String? = nil   // a step in the Settings window, in this sidebar section
        var edge: NSRectEdge = .maxX
    }

    // Order and texts: docs/przewodnik.md. Text keys are the Polish strings (Localization/*.lproj).
    let steps: [Step] = [
        Step(anchor: .title, title: "Witaj w SpaceDock",
             text: "SpaceDock zapamiętuje kolejność przestrzeni i apek pełnoekranowych dla każdego zestawu monitorów. Po podłączeniu lub odłączeniu monitora układa je z powrotem. Pokazać, jak działa i co da się ustawić?",
             edge: .minY),
        Step(anchor: .permission, title: "Uprawnienie Dostępność",
             text: "Bez niego SpaceDock nie przestawi przestrzeni. Kliknij „Nadaj uprawnienie…” i włącz SpaceDock w Ustawieniach systemowych. Przewodnik przejdzie dalej sam."),
        Step(anchor: .sets, title: "Zestawy monitorów",
             text: "Każdy zestaw monitorów ma swój zapis, np. „Sam laptop” i „Laptop + DELL”. TERAZ oznacza zestaw, który jest podłączony."),
        Step(anchor: .saveAsNew, title: "Kilka układów na zestaw",
             text: "Jeden zestaw monitorów może mieć kilka układów z różnymi apkami, np. „Praca” i „Wieczór”. „Zapisz jako nowy…” dodaje układ. Przełączysz je z menu w pasku albo skrótem."),
        Step(anchor: .save, title: "Zapisz układ",
             text: "Ułóż przestrzenie i apki pełnoekranowe tak, jak lubisz, i kliknij „Zapisz”. Przewodnik przejdzie dalej po zapisie.",
             edge: .minY),
        Step(anchor: .restore, title: "Przywróć",
             text: "Po zmianie monitorów SpaceDock sam ułoży przestrzenie jak w zapisie. Ręcznie: „Przywróć”. „Przywróć z brakującymi” najpierw otwiera zamknięte apki.",
             edge: .minY),
        Step(anchor: .autoMode, title: "Ręcznie albo automatycznie",
             text: "Zapis: automatycznie, gdy kolejność stoi 5 s, albo ręcznie przyciskiem „Zapisz”. Przywracanie: automatycznie po zmianie monitorów albo ręcznie przyciskiem „Przywróć”.",
             settingsTab: "general"),
        Step(anchor: .otherApps, title: "Inne apki i okna",
             text: "„Schowaj” minimalizuje apki pełnoekranowe spoza układu, nigdy ich nie zamykamy. „Okna na biurkach” przywraca też zwykłe okna (macOS 26+).",
             settingsTab: "restore"),
        Step(anchor: .shortcuts, title: "Skróty klawiszowe",
             text: "Ustaw skróty do zapisu i przywracania. Skróty układów, np. ⌃⌥1 i ⌃⌥2, przełączają pierwszy i drugi układ. Działają z każdej apki. Domyślnie żadnego skrótu nie ma.",
             settingsTab: "shortcuts", edge: .minY),
        Step(anchor: .kofi, title: "To wszystko",
             text: "SpaceDock jest darmowy. Jeśli oszczędza Ci czas, możesz wesprzeć jego rozwój na Ko-fi. Przewodnik otworzysz znowu z menu w pasku: „Jak używać SpaceDock…”.",
             settingsTab: "app", edge: .minY),
    ]

    var anchors: [GuideAnchor: WeakView] = [:]
    /// From the views (SwiftUI only hands these out in the environment): RootView sets them.
    var openSettings: (() -> Void)?
    var openMain: (() -> Void)?
    private weak var model: Model?
    private var popover: NSPopover?
    private var index = 0
    private var run: [Step] = []    // `steps`, or the new places from What's New
    private var news = false        // a What's New run: no question first, no Ko-fi last
    private var shown: [Int] = []   // the steps of this run: the permission step only without the permission
    private var panelWasOn = false
    private var watch: Set<AnyCancellable> = []
    private var then: (() -> Void)?   // once, when this run ends (skipped too)

    /// First launch: once, ever (Skip and Not Now count too, as Apple's HIG asks).
    func showOnce(_ model: Model) {
        let d = UserDefaults.standard
        // `-guideStep N`: that step at once; `-guideShot <folder>`: all of them into pictures.
        if d.integer(forKey: "guideStep") > 0 || d.string(forKey: "guideShot") != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start(model, at: max(1, d.integer(forKey: "guideStep")) - 1) }
            return
        }
        guard !d.bool(forKey: Self.shownKey), d.string(forKey: "shotDemo") == nil else { return }
        d.set(true, forKey: Self.shownKey)
        guard model.sets.isEmpty else { return }   // an update, not a first launch: the menu has it
        // The window has just appeared: let it lay out first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start(model) }
    }

    func start(_ model: Model, at first: Int = 0, steps: [Step]? = nil, then: (() -> Void)? = nil) {
        self.model = model
        self.then = then
        run = steps ?? self.steps
        news = steps != nil
        shown = run.indices.filter { run[$0].anchor != .permission || !model.trusted || first == $0 }
        index = shown.firstIndex { $0 >= first } ?? 0
        // The guide points at the normal look; the neon one comes back at the end.
        panelWasOn = UserDefaults.standard.bool(forKey: PanelKey.on) || panelWasOn
        UserDefaults.standard.set(false, forKey: PanelKey.on)
        model.panelSettingsOpen = false
        openMain?()
        watch = [
            model.$trusted.removeDuplicates().dropFirst().filter { $0 }.sink { [weak self] _ in
                guard let self, self.step.anchor == .permission else { return }
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: String(localized: "Uprawnienie nadane"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if self.step.anchor == .permission { self.go(1) } }
            },
            model.$sets.dropFirst().sink { [weak self] _ in
                guard let self, self.step.anchor == .save else { return }
                DispatchQueue.main.async { self.go(1) }
            },
        ]
        log("Przewodnik: start")
        present()
    }

    private var step: Step { run[shown[index]] }

    private func present() {
        popover?.close()
        guard let model else { return }
        let s = step
        log("Przewodnik: krok \(index + 1) z \(shown.count) (\(s.anchor.rawValue))")
        let view = GuideStepView(
            number: index + 1, count: shown.count, step: s, news: news,
            back: index > 0 ? { [weak self] in self?.go(-1) } : nil,
            next: { [weak self] in self?.go(1) },
            skip: { [weak self] in self?.finish(skipped: true) }
        ).environmentObject(model)
        let p = NSPopover()
        p.behavior = .applicationDefined   // stays while the user tries what it points at
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]   // without it the popover is 0×0 (Multiverse 0.1.12)
        p.contentViewController = hosting
        popover = p
        NSApp.activate(ignoringOtherApps: true)
        if let tab = s.settingsTab {
            UserDefaults.standard.set(tab, forKey: "settingsTab")
            openSettings?()
        } else {
            openMain?()
            if [.saveAsNew, .save, .restore, .monitors, .minimized].contains(s.anchor) {
                model.selection = model.current   // the buttons are on the connected set's page
                model.viewedID = nil
                model.expanded.insert(model.current)
            }
            if model.columns == .detailOnly, s.anchor == .sets || s.anchor == .saveAsNew || s.anchor == .permission {
                model.columns = .all
            }
        }
        show(p, s, tries: 30)
    }

    /// A window that just opened, or a tab just switched, lays out after this run loop: wait for
    /// the anchor's view to be in a visible window (up to 1.5 s).
    private func show(_ p: NSPopover, _ s: Step, tries: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, self.popover === p else { return }
            if let v = self.anchors[s.anchor]?.view, let w = v.window, w.isVisible, v.bounds.width > 0 {
                w.makeKeyAndOrderFront(nil)
                p.show(relativeTo: v.bounds, of: v, preferredEdge: s.edge)
                // VoiceOver stays where it was when a bubble opens: it says the bubble instead.
                speak(String(localized: "\(self.index + 1) z \(self.shown.count). \(NSLocalizedString(s.title, comment: "")). \(NSLocalizedString(s.text, comment: ""))"))
                if let dir = UserDefaults.standard.string(forKey: "guideShot") {   // `-guideShot <folder>`: every step into a picture
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        let ids = [p.contentViewController?.view.window?.windowNumber ?? 0, w.windowNumber].map { CGWindowID($0) }   // front first
                        shootOwnWindows(ids, to: "\(dir)/step-\(self.shown[self.index] + 1).png")
                        self.go(1)
                    }
                }
            } else if tries > 0 {
                self.show(p, s, tries: tries - 1)
            } else {
                log("Przewodnik: brak miejsca \(s.anchor.rawValue), krok pominięty")
                self.go(1)
            }
        }
    }

    private func go(_ delta: Int) {
        index += delta
        if shown.indices.contains(index) { present() } else { finish(skipped: false) }
    }

    func finish(skipped: Bool) {
        log(skipped ? "Przewodnik: pominięty na kroku \(index + 1)" : "Przewodnik: koniec")
        popover?.close()
        popover = nil
        watch = []
        if panelWasOn { UserDefaults.standard.set(true, forKey: PanelKey.on); panelWasOn = false }
        if UserDefaults.standard.string(forKey: "guideShot") != nil { NSApp.terminate(nil) }
        let ended = then
        then = nil
        ended?()
    }
}

/// The app's own windows, composed by the window server (a popover over its window), into a PNG.
/// A process may take its own windows without the screen recording permission; the call is gone
/// from the SDK, so it is looked up by name (as `panel-shot -panelShotLive` does).
func shootOwnWindows(_ ids: [CGWindowID], to path: String) {
    guard let symbol = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImageFromArray") else { return }
    typealias Take = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
    var pointers: [UnsafeRawPointer?] = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
    guard let list = CFArrayCreate(nil, &pointers, pointers.count, nil),
          let image = unsafeBitCast(symbol, to: Take.self)(.null, list, 0)?.takeRetainedValue() else { log("Przewodnik: brak zrzutu \(path)"); return }
    try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

private struct GuideStepView: View {
    @EnvironmentObject var model: Model
    let number: Int
    let count: Int
    let step: Guide.Step
    let news: Bool   // What's New's steps: no question first, no Ko-fi last
    let back: (() -> Void)?
    let next: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(verbatim: "\(number)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.accentColor))
                    .accessibilityHidden(true)
                Text(LocalizedStringKey(step.title)).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text("\(number) z \(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
            }
            Text(LocalizedStringKey(step.text))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if step.anchor == .permission {
                if model.trusted {
                    Label("Uprawnienie nadane", systemImage: "checkmark.circle.fill").foregroundStyle(Color.ok)
                } else {
                    Button("Nadaj uprawnienie…") { model.requestAccess() }
                }
            }
            // Long languages (es: "Omitir guía · Atrás · Siguiente"): Skip goes on a line of its own.
            ViewThatFits(in: .horizontal) {
                HStack { skipButton; Spacer(minLength: 8); mainButtons }
                VStack(alignment: .trailing, spacing: 8) { HStack { Spacer(); mainButtons }; HStack { skipButton; Spacer() } }
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    @ViewBuilder private var skipButton: some View {
        if (number > 1 || news) && number < count {
            Button("Pomiń przewodnik", action: skip).buttonStyle(.link).keyboardShortcut(.cancelAction)
        }
    }

    @ViewBuilder private var mainButtons: some View {
        HStack {
            if number == 1 && !news {
                // The first bubble asks: the guide is optional.
                Button("Nie teraz", action: skip).keyboardShortcut(.cancelAction)
                Button("Pokaż", action: next).keyboardShortcut(.defaultAction)
            } else {
                if let back { Button("Wstecz", action: back) }
                if number == count {
                    // Not the default button: Return must not open the browser by accident.
                    if !news { Button("Wesprzyj na Ko-fi") { NSWorkspace.shared.open(supportURL); next() } }
                    Button("Gotowe", action: next).keyboardShortcut(.defaultAction)
                } else {
                    Button("Dalej", action: next).keyboardShortcut(.defaultAction)
                }
            }
        }
        .fixedSize()
    }
}
