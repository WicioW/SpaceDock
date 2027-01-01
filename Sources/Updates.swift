import Sparkle
import SwiftUI

/// In-app updates through Sparkle (docs/distribution.md, M5): at launch and once a day it reads the
/// appcast of the latest GitHub release and offers "a new version is available → install". An update must
/// carry our EdDSA signature (SUPublicEDKey) and the same code signature (SpaceDock certificate),
/// so the Accessibility grant stays. Feed and key come from Info.plist (tools/make-app.sh); without
/// them (`swift run`, CLI commands) there is no updater.
enum Updates {
    static let notice = UpdateNotice()
    static let driver = UpdateDriver(hostBundle: .main, delegate: nil)
    static let updater: SPUUpdater? = {
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil else { return nil }
        SystemUpdate().note()
        let u = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: notice)
        do { try u.start() } catch { log("Aktualizacje: Sparkle nie ruszył: \(error)") }
        setInterval(u)
        return u
    }()

    /// The version a check found, if it is newer than this one (after installing it, it is not).
    static func newer(_ found: String) -> String? {
        guard !found.isEmpty, let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              isNewer(found, than: current) else { return nil }
        return found
    }

    static func isNewer(_ version: String, than other: String) -> Bool {
        SUStandardVersionComparator.default.compareVersion(other, toVersion: version) == .orderedAscending
    }

    /// Sparkle's own window: the release notes, Install, Skip This Version.
    static func check() { updater?.checkForUpdates() }

    /// The menu's banner: installs at once, with Sparkle's progress window only. With a session
    /// already running the choice stays in Sparkle's window (this brings it to the front).
    static func install() {
        guard let updater else { return }
        driver.oneClick = !updater.sessionInProgress
        NSApp.activate(ignoringOtherApps: true)   // no Dock icon: the progress window would open behind
        updater.checkForUpdates()
    }

    /// More often for a while after a macOS update (`SystemUpdate`).
    static func setInterval(_ u: SPUUpdater) {
        let wanted = SystemUpdate().checkInterval(found: newer(UserDefaults.standard.string(forKey: UpdateNotice.key) ?? "") != nil)
        if u.updateCheckInterval != wanted { u.updateCheckInterval = wanted }
    }

    static func setAutomaticChecks(_ on: Bool) { updater?.automaticallyChecksForUpdates = on }
}

/// Sparkle's windows, except that after a click on the banner nothing is asked: found → install,
/// ready → relaunch. `oneClick` holds for one update cycle (UpdateNotice clears it), so a later
/// scheduled check never installs by itself.
final class UpdateDriver: SPUStandardUserDriver {
    var oneClick = false
    private(set) var installing = false

    func cycleEnded() { oneClick = false; installing = false }

    override func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        if !oneClick { super.showUserInitiatedUpdateCheck(cancellation: cancellation) }
    }

    override func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if !state.userInitiated, !item.isInformationOnlyUpdate, SystemUpdate().shouldOffer(item.displayVersionString) {
            return SystemUpdateWindow.show(system: SystemUpdate.currentSystem, current: WhatsNew.version ?? "", new: item.displayVersionString) { install in
                self.oneClick = install
                self.installing = install
                reply(install ? .install : .dismiss)   // not now: the blue banner stays
            }
        }
        guard oneClick, !item.isInformationOnlyUpdate else { return super.showUpdateFound(with: item, state: state, reply: reply) }
        log("Aktualizacje: instaluję \(item.displayVersionString) z banera")
        installing = true
        reply(.install)
    }

    override func showUpdateInFocus() {
        if !SystemUpdateWindow.focus() { super.showUpdateInFocus() }
    }

    override func dismissUpdateInstallation() {
        SystemUpdateWindow.dismiss()
        super.dismissUpdateInstallation()
    }

    override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if oneClick { reply(.install) } else { super.showReady(toInstallAndRelaunch: reply) }
    }
}

/// A newer version found by a check, kept in defaults (`updateAvailable`) so the blue menu bar icon
/// survives a restart. Cleared when a check finds nothing or the user skips that version.
/// `-updateAvailable 9.9` shows it without a real update.
final class UpdateNotice: NSObject, SPUUpdaterDelegate {
    static let key = "updateAvailable"
    private var launchCheckDone = false

    /// One check soon after launch: the daily one counts from the last check, so the blue icon and
    /// the menu's update item could be missing for up to a day. Not from applicationDidFinishLaunching:
    /// Sparkle's start-up session is still running then and refuses the check. Skipped when Sparkle
    /// checks soon anyway (an overdue check).
    func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
        guard !launchCheckDone else { return }
        launchCheckDone = true
        if delay > 60 { DispatchQueue.main.async { updater.checkForUpdatesInBackground() } }
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        launchCheckDone = true   // an overdue check ran by itself: a second one would ask again at once
        UserDefaults.standard.set(item.displayVersionString, forKey: Self.key)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        launchCheckDone = true
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { UserDefaults.standard.removeObject(forKey: Self.key) }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        Updates.driver.cycleEnded()
        Updates.setInterval(updater)
    }
}

/// The first row of the menu while an update waits. The whole row installs, not only its button.
/// systemBlue, not the user's accent color: it must match the blue menu bar icon.
/// A SwiftUI menu draws no views of our own, so this one is put into the NSMenuItem SwiftUI makes
/// for the row. If that ever stops working, the row is still there as plain text, with its action.
final class UpdateBanner: NSView {
    private static var waiting: String? { UserDefaults.standard.string(forKey: UpdateNotice.key).flatMap(Updates.newer) }
    /// The row's title: how the item is found, and what VoiceOver says.
    static func title(_ version: String) -> String { String(localized: "Dostępna aktualizacja \(version), zainstaluj") }

    /// Once, at launch. SwiftUI may build its menu anew or reuse an item for another row.
    static func watchMenus() {
        for name in [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { n in
                guard let menu = n.object as? NSMenu else { return }
                let title = waiting.map(title)
                for item in menu.items where (item.title == title) != (item.view is UpdateBanner) {
                    if item.title == title { item.view = UpdateBanner() } else { item.view = nil }
                }
            }
        }
    }

    private var installing: Bool { Updates.driver.installing }
    private let label = text(String(localized: "Zainstaluj"), 12, .semibold, .systemBlue)
    private static func text(_ t: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor = .white) -> NSAttributedString {
        NSAttributedString(string: t, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }
    private var heading: NSAttributedString {
        Self.text(installing ? String(localized: "Aktualizowanie…") : String(localized: "Dostępna aktualizacja"), 13, .semibold)
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 52))
        // The longest translation has to fit: arrow, heading, gap, button.
        frame.size.width = max(280, 5 + 38 + heading.size().width + 16 + label.size().width + 20 + 10 + 5)
        autoresizingMask = .width   // the menu's width
        setAccessibilityElement(true)
    }
    required init?(coder: NSCoder) { nil }
    override var allowsVibrancy: Bool { false }   // the menu would wash the blue out

    override func draw(_ dirty: NSRect) {
        let box = bounds.insetBy(dx: 5, dy: 3), lit = !installing && enclosingMenuItem?.isHighlighted == true
        let blue = NSColor.systemBlue
        (lit ? blue.blended(withFraction: 0.15, of: .black) ?? blue : blue).setFill()
        NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()

        let look = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold).applying(.init(paletteColors: [.white]))
        if let arrow = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)?.withSymbolConfiguration(look) {
            arrow.draw(in: NSRect(x: box.minX + 20 - arrow.size.width / 2, y: box.midY - arrow.size.height / 2,
                                  width: arrow.size.width, height: arrow.size.height))
        }
        heading.draw(at: NSPoint(x: box.minX + 38, y: box.midY))
        Self.text(String(localized: "Wersja \(Self.waiting ?? "")"), 11, .regular).draw(at: NSPoint(x: box.minX + 38, y: box.midY - 16))
        guard !installing else { return }
        let size = label.size(), button = NSRect(x: box.maxX - 10 - size.width - 20, y: box.midY - 11, width: size.width + 20, height: 22)
        NSColor.white.setFill()
        NSBezierPath(roundedRect: button, xRadius: 5, yRadius: 5).fill()
        label.draw(at: NSPoint(x: button.minX + 10, y: button.midY - size.height / 2))
    }

    override func accessibilityRole() -> NSAccessibility.Role? { installing ? .staticText : .button }
    override func accessibilityLabel() -> String? {
        installing ? String(localized: "Aktualizowanie do wersji \(Self.waiting ?? "")") : Self.waiting.map(Self.title)
    }
    override func mouseUp(with event: NSEvent) { _ = accessibilityPerformPress() }
    /// A row with its own view neither closes the menu nor sends its action: do both here.
    override func accessibilityPerformPress() -> Bool {
        guard !installing, let item = enclosingMenuItem, let action = item.action else { return false }
        item.menu?.cancelTracking()
        DispatchQueue.main.async { NSApp.sendAction(action, to: item.target, from: item) }
        return true
    }
}

/// The menu bar icon: orange without the Accessibility permission (the automat is off), else
/// blue while a newer version waits.
struct MenuBarIcon: View {
    var trusted: Bool
    @AppStorage(UpdateNotice.key) private var found = ""

    var body: some View {
        let newer = Updates.newer(found) != nil
        // The "Template" suffix makes AppKit treat it as a template image (recolored for the bar).
        // Outside the bundle (swift run) there is no resource, so fall back to a system symbol.
        let icon = NSImage(named: "MenuBarIconTemplate") ?? NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: nil)!
        Image(nsImage: !trusted ? Self.tinted(icon, .systemOrange) : newer ? Self.tinted(icon, .systemBlue) : icon)
            .accessibilityLabel(!trusted ? String(localized: "SpaceDock, brak uprawnienia Dostępność")
                                : newer ? String(localized: "SpaceDock, dostępna aktualizacja") : "SpaceDock")
    }

    /// A copy in one color, not a template, so the bar keeps the color.
    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        let out = NSImage(size: image.size, flipped: false) { r in
            image.draw(in: r)
            color.set()
            r.fill(using: .sourceAtop)
            return true
        }
        out.isTemplate = false
        return out
    }
}

struct CheckForUpdatesButton: View {
    @AppStorage(UpdateNotice.key) private var found = ""

    var body: some View {
        Button { Updates.check() } label: {
            if let v = Updates.newer(found) {
                Label(String(localized: "Zainstaluj wersję \(v)…"), systemImage: "arrow.down.circle")
            } else {
                Label("Sprawdź aktualizacje…", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .disabled(Updates.updater == nil)
    }
}

/// Sparkle keeps this setting in our defaults under its own key, so the toggle just watches it.
struct AutoUpdateToggle: View {
    @AppStorage("SUEnableAutomaticChecks") private var on = true

    var body: some View {
        if let updater = Updates.updater {
            Toggle("Sprawdzaj aktualizacje automatycznie",
                   isOn: Binding(get: { on }, set: { updater.automaticallyChecksForUpdates = $0 }))
        }
    }
}
