import AppKit
import SwiftUI

/// Asks for support once after every update (WhatsNew.atLaunch), after What's New is closed, never
/// after a new install: that one gets the guide. Done, Return, Esc and the close button just close it.
final class SupportWindow: NSWindow {
    private static var shown: SupportWindow?

    static func show() {
        let w = SupportWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        w.title = String(localized: "Wesprzyj SpaceDock")   // for VoiceOver: the content has its own heading
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: SupportView { [weak w] in w?.close() })
        w.contentView = content
        w.setContentSize(content.fittingSize)
        w.center()
        shown = w
        NSApp.activate(ignoringOtherApps: true)   // no Dock icon: it would open behind
        w.makeKeyAndOrderFront(nil)
        log("Okno wsparcia")
    }

    override func cancelOperation(_ sender: Any?) { close() }
    /// Not a main window: the app looks for one of those to know that its own window is open.
    override var canBecomeMain: Bool { false }

    /// `support-shot <png>`: the window into a picture (`-AppleLanguages "(es)"`, `-shotDark YES`).
    static func shot(_ args: [String]) {
        guard let out = args.first else { print("support-shot <png>"); return }
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: UserDefaults.standard.bool(forKey: "shotDark") ? .darkAqua : .aqua)
        DispatchQueue.main.async {
            show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                shootOwnWindows([CGWindowID(shown?.windowNumber ?? 0)], to: out)
                print("Zapisano \(out)")
                exit(0)
            }
        }
        NSApp.run()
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
