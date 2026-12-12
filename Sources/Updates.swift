import Sparkle
import SwiftUI

/// In-app updates through Sparkle (docs/distribution.md, M5): at launch and once a day it reads the
/// appcast of the latest GitHub release and offers "a new version is available → install". An update must
/// carry our EdDSA signature (SUPublicEDKey) and the same code signature (SpaceDock certificate),
/// so the Accessibility grant stays. Feed and key come from Info.plist (tools/make-app.sh); without
/// them (`swift run`, CLI commands) there is no updater.
enum Updates {
    static let notice = UpdateNotice()
    static let controller: SPUStandardUpdaterController? =
        Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") == nil ? nil
            : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: notice, userDriverDelegate: nil)

    /// The version a check found, if it is newer than this one (after installing it, it is not).
    static func newer(_ found: String) -> String? {
        guard !found.isEmpty, let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              SUStandardVersionComparator.default.compareVersion(current, toVersion: found) == .orderedAscending else { return nil }
        return found
    }

    static func check() { controller?.checkForUpdates(nil) }
    static func setAutomaticChecks(_ on: Bool) { controller?.updater.automaticallyChecksForUpdates = on }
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
        UserDefaults.standard.set(item.displayVersionString, forKey: Self.key)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { UserDefaults.standard.removeObject(forKey: Self.key) }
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
        .disabled(Updates.controller == nil)
    }
}

/// Sparkle keeps this setting in our defaults under its own key, so the toggle just watches it.
struct AutoUpdateToggle: View {
    @AppStorage("SUEnableAutomaticChecks") private var on = true

    var body: some View {
        if let updater = Updates.controller?.updater {
            Toggle("Sprawdzaj aktualizacje automatycznie",
                   isOn: Binding(get: { on }, set: { updater.automaticallyChecksForUpdates = $0 }))
        }
    }
}
