import AppKit
import SwiftUI

/// Remembers when macOS was updated under the installed SpaceDock. A new macOS can break moving
/// Spaces (27.3 did, docs/experiments.md P16), so a newer SpaceDock is then worth a window of its
/// own, and looking for more often. The same rules as in Multiverse. Test: launch with
/// `-lastMacOS 27.2` while a newer release is out.
struct SystemUpdate {
    static let systemKey = "lastMacOS"
    private static let dateKey = "macOSUpdatedAt"
    /// The SpaceDock that was installed then: a later one does not count as older than this macOS.
    private static let appKey = "macOSUpdatedUnder"
    private static let offeredKey = "macOSUpdateOffered"

    var defaults = UserDefaults.standard
    var app = WhatsNew.version ?? ""
    var system = SystemUpdate.currentSystem

    static var currentSystem: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }

    /// At launch, before the update check. The first launch only remembers the version.
    func note(now: Date = Date()) {
        if let last = defaults.string(forKey: Self.systemKey), Updates.isNewer(system, than: last) {
            defaults.set(now, forKey: Self.dateKey)
            defaults.set(app, forKey: Self.appKey)
            log("macOS \(last) → \(system) pod SpaceDock \(app)")
        }
        defaults.set(system, forKey: Self.systemKey)
    }

    /// macOS is newer than this copy of SpaceDock, as far as the launches show.
    private var isAhead: Bool { defaults.string(forKey: Self.appKey) == app }

    /// Each hour in the week after a macOS update, until a newer version is found; else once a day.
    func checkInterval(found: Bool, now: Date = Date()) -> TimeInterval {
        guard !found, isAhead, let date = defaults.object(forKey: Self.dateKey) as? Date, now.timeIntervalSince(date) < 7 * 86400
        else { return 86400 }
        return 3600
    }

    /// True once for each release on each macOS.
    func shouldOffer(_ release: String) -> Bool {
        let offer = "\(system) \(release)"
        guard isAhead, defaults.string(forKey: Self.offeredKey) != offer else { return false }
        defaults.set(offer, forKey: Self.offeredKey)
        return true
    }
}

/// Offers the newer SpaceDock after macOS was updated, in place of Sparkle's own window
/// (`UpdateDriver`). Installs only on the click; closed in any other way it means "not now".
enum SystemUpdateWindow {
    private static var shown: CardWindow?

    static func show(system: String, current: String, new: String, answer: @escaping (_ install: Bool) -> Void) {
        var install = false
        let w = CardWindow(String(localized: "Zaktualizuj SpaceDock"), SystemUpdateView(
            system: system, current: current, new: new,
            later: { shown?.close() }, install: { install = true; shown?.close() }))
        w.onClose = { shown = nil; answer(install) }
        shown = w
        w.present()
        log("Okno aktualizacji po macOS \(system): \(current) → \(new)")
    }

    /// Brings the open window to the front; false: there is none.
    static func focus() -> Bool {
        shown?.present()
        return shown != nil
    }

    /// Without an answer: Sparkle has ended the update by itself.
    static func dismiss() {
        shown?.onClose = nil
        shown?.close()
        shown = nil
    }
}

private struct SystemUpdateView: View {
    let system: String, current: String, new: String
    let later: () -> Void, install: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color(nsColor: .systemBlue), in: RoundedRectangle(cornerRadius: 9))   // as the banner and the icon
                    .accessibilityHidden(true)
                Text("Zaktualizuj SpaceDock dla macOS \(system)").font(.system(size: 17, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            Text("Twój Mac ma nowy macOS. SpaceDock \(current) był zainstalowany przed nim i może źle układać przestrzenie. Wersja \(new) jest gotowa.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("To potrwa kilka sekund, a SpaceDock sam otworzy się ponownie.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Nie teraz", action: later)
                Button("Zainstaluj", action: install).keyboardShortcut(.defaultAction)
            }
        }
        .padding(EdgeInsets(top: 8, leading: 24, bottom: 20, trailing: 24))   // the clear title bar adds 28 on top
        .frame(width: 428)
    }
}
