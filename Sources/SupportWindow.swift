import AppKit
import SwiftUI

/// A small window of our own with a clear title bar (support, update after a new macOS). Esc and
/// the close button just close it.
final class CardWindow: NSWindow {
    var onClose: (() -> Void)?

    convenience init(_ title: String, _ content: some View) {
        self.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        self.title = title   // for VoiceOver: the content has its own heading
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content)
        contentView = host
        setContentSize(host.fittingSize)
        center()
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)   // no Dock icon: it would open behind
        makeKeyAndOrderFront(nil)
    }

    override func close() {
        super.close()
        let done = onClose
        onClose = nil   // once
        done?()
    }
    override func cancelOperation(_ sender: Any?) { close() }
    /// Not a main window: the app looks for one of those to know that its own window is open.
    override var canBecomeMain: Bool { false }

    /// `support-shot <png>`, `system-update-shot <png>`: the window `show` opens, into a picture
    /// (`-AppleLanguages "(es)"`, `-shotDark YES`).
    static func shot(_ args: [String], _ show: @escaping () -> Void) {
        guard let out = args.first else { print("support-shot | system-update-shot <png>"); return }
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: UserDefaults.standard.bool(forKey: "shotDark") ? .darkAqua : .aqua)
        DispatchQueue.main.async {
            show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                shootOwnWindows([CGWindowID(NSApp.windows.first { $0 is CardWindow }?.windowNumber ?? 0)], to: out)
                print("Zapisano \(out)")
                exit(0)
            }
        }
        NSApp.run()
    }
}

/// Asks for support once after every update (WhatsNew.atLaunch), after What's New is closed, never
/// after a new install: that one gets the guide. Done and Return close it too.
enum SupportWindow {
    private static var shown: CardWindow?

    static func show() {
        let w = CardWindow(String(localized: "Wesprzyj SpaceDock"), SupportView { shown?.close() })
        shown = w
        w.present()
        log("Okno wsparcia")
    }
}

private struct SupportView: View {
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                // The heart in the window's colors swapped: the app's own theme.
                Image(systemName: "heart.fill").font(.system(size: 19)).foregroundStyle(Color(nsColor: .windowBackgroundColor))
                    .frame(width: 40, height: 40)
                    .background(Color(nsColor: .labelColor), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                Text("Pomóż SpaceDock się rozwijać").font(.system(size: 17, weight: .bold)).accessibilityAddTraits(.isHeader)
            }
            Text("SpaceDock jest darmowy, bez reklam i bez śledzenia. Jeśli Ci pomaga, Ko-fi to jedyny sposób na sfinansowanie jego rozwoju.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { NSWorkspace.shared.open(supportURL) } label: {
                Label("Wesprzyj na Ko-fi", systemImage: "cup.and.saucer.fill").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34)
                    .background(Color(red: 1, green: 0.37, blue: 0.36), in: RoundedRectangle(cornerRadius: 7))   // Ko-fi's coral
            }
            .buttonStyle(.plain)
            Button { NSWorkspace.shared.open(repoURL) } label: {
                Label("Gwiazdka na GitHubie pomaga innym go znaleźć.", systemImage: "star").font(.system(size: 12))
                    .foregroundStyle(.secondary).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack {
                Text("Dziękuję, że go używasz.").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button("Gotowe", action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(EdgeInsets(top: 8, leading: 24, bottom: 20, trailing: 24))   // the clear title bar adds 28 on top
        .frame(width: 428)
    }
}
