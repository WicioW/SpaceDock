<p align="center"><b>English</b> · <a href="README.pl.md">Polski</a> · <a href="README.es.md">Español</a> · <a href="README.zh-Hans.md">简体中文</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/AppIcon-dark-1024.png">
    <img src="assets/icon/AppIcon-1024.png" width="128" alt="SpaceDock icon">
  </picture>
</p>

<h1 align="center">SpaceDock</h1>

<p align="center">
  <b>Keeps your Spaces in order when monitors come and go.</b><br>
  A menu bar app for macOS that remembers the order of your Spaces for every set of displays
  and puts them back after you plug or unplug a monitor.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/WicioW/SpaceDock" alt="Latest release"></a>
  <a href="../../releases"><img src="https://img.shields.io/github/downloads/WicioW/SpaceDock/total" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-lightgrey" alt="License: PolyForm Noncommercial"></a>
</p>

<p align="center"><a href="https://wiciow.github.io/SpaceDock/"><b>Website</b></a> · <a href="../../releases/latest/download/SpaceDock.dmg"><b>Download</b></a></p>

<!-- Hero animation: tools/readme/shots.sh -->
<p align="center">
  <img src="docs/readme/hero.gif" width="800" alt="Unplugging an external monitor piles every Space on the MacBook; SpaceDock puts each desktop and full-screen app back on its display, in the saved order">
</p>

Unplug an external monitor and macOS piles its desktops and full-screen apps onto the laptop. Plug
it back in and they stay there, or come back in a different order, with full-screen apps at the end
of the Spaces bar. SpaceDock saves the order of your Spaces (desktops) and full-screen apps for each
set of monitors ("Laptop only", "Laptop + DELL", …) and puts every one back on its display when the
monitors settle, or when you click **Restore**. No Hammerspoon or yabai scripts, no changes to
System Integrity Protection.

- **Restores on its own** after a display is connected or disconnected, or by hand from the window,
  the menu bar or a shortcut
- **Several layouts per monitor set** ("Work", "Evening", "Presentation"): switch with a shortcut
  such as <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>–<kbd>9</kbd>, and a banner tells you which one is on
- **Reopens missing apps** if you want: **Restore with Missing Apps** launches closed apps first
- **Hides apps that aren't in the layout** (optional): they leave full screen and are minimized,
  never quit
- **Edits Spaces in its window** (macOS 26 or later): drag a tile to another place or monitor, **+** adds
  a desktop, **✕** closes an empty one
- Tells two windows of the same app apart (e.g. two browser windows) by window and title
- English, Polish, Spanish, Simplified Chinese

## Install

Requires macOS 15 or later. The fastest restore method needs macOS 26; older systems use a slower one.

1. Download [SpaceDock.dmg](../../releases/latest/download/SpaceDock.dmg) (latest version; all
   versions in [Releases](../../releases)) and drag `SpaceDock.app` to `/Applications`.
2. Open it, click **Grant Permission…** in SpaceDock's window and turn SpaceDock on in
   **System Settings → Privacy & Security → Accessibility** (on macOS 27: **Device Control and
   Data Access**).

Releases before 0.4.4 are not notarized: macOS blocks their first launch until you click
**Open Anyway** in **System Settings → Privacy & Security**.

Or with [Homebrew](https://brew.sh):
```bash
brew tap wiciow/spacedock
brew trust wiciow/spacedock
brew install --cask spacedock
```

Updates come inside the app: at launch and once a day SpaceDock checks the latest release and offers to install
a newer version (or **Check for Updates…** in the menu). Updates keep the Accessibility permission.

## Quick start

1. Arrange your Spaces the way you like them on the monitors you have now.
2. Click **Save Current Layout** and give the layout a name.
3. Do the same for every monitor set you use (laptop alone, laptop at the desk, …).
4. Unplug and plug as usual. SpaceDock puts the Spaces back when the displays settle.

More layouts for the same monitors: **Save as New…** in the window or the menu bar.

## A look inside

**Every monitor set with its layouts.** The one on screen has a green frame and the CURRENT tag;
DEFAULT marks the layout that comes back when you connect those monitors. The window shows its
Spaces display by display.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/window-dark.png">
  <img src="docs/readme/window-light.png" width="800" alt="SpaceDock, a Mac menu bar app: monitor sets with their layouts in the sidebar, and the Spaces of the current layout for the MacBook and a DELL external monitor">
</picture>

**Preview a layout before you switch.** Click another layout to see it without touching the screen.
Colors show what would change: blue is open now but not in the layout, red is in the layout but
not open.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/preview-dark.png">
  <img src="docs/readme/preview-light.png" width="800" alt="Preview of the Evening Spaces layout while Work is on screen; apps that would open or close are marked in color">
</picture>

## Shortcuts

None are set by default; pick them in **Settings → Shortcuts**. They work from any app. The arrow keys work only in SpaceDock's window.

| Shortcut | Does |
|---|---|
| Your choice | Save the layout on screen |
| Your choice | Restore |
| Your choice | Restore with missing apps |
| Modifiers + <kbd>1</kbd>–<kbd>9</kbd>, e.g. <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd> | Switch to layout 1–9 of the connected monitor set |
| <kbd>↑</kbd> <kbd>↓</kbd> in the SpaceDock window | Preview the previous / next layout (nothing moves) |
| <kbd>←</kbd> <kbd>→</kbd>, then <kbd>Return</kbd> | Pick a monitor, step into its Spaces; <kbd>Return</kbd> again shows that Space, <kbd>Esc</kbd> goes back |

<details>
<summary><b>Restore methods</b></summary>

Settings → **Method**:

| Method | How | Speed |
|---|---|---|
| **Direct** (default) | Moves each Space straight to its place and display through a private macOS 26+ window-management operation. No mouse, no Mission Control (from macOS 27.3 it opens for a moment to add a missing desktop). | ~0.1 s per Space |
| Drag | Drags thumbnails in Mission Control with a virtual mouse. Needs [Karabiner-Elements](https://karabiner-elements.pqrs.org) and a root helper (see `docs/app.md`). | ~1.2 s per Space |
| Full Screen | Takes windows out of full screen and back in the saved order (a new full-screen Space always goes to the end of the bar). | ~1.5–5 s per Space |

If Direct fails, SpaceDock tries Drag, then Full Screen. From macOS 27.3 it stops instead, leaves the
rest as it is and says so. <kbd>Esc</kbd> stops a restore.
</details>

## FAQ

### How do I keep my Spaces on the external monitor after I unplug it and plug it back in?
macOS moves the Spaces of a disconnected display to the laptop and doesn't split them back when the
display returns. Save a layout in SpaceDock for each monitor set: when the monitors settle, it puts
your desktops and full-screen apps back on their displays, in the saved order.

### Why do full-screen apps end up on the laptop, or at the end of the Spaces bar, after I reconnect a monitor?
When a display goes away, macOS moves its full-screen apps to the remaining one, and a full-screen
Space that macOS recreates always goes to the end of the bar. SpaceDock moves each one back to its
saved place.

### How do I stop my Mac from combining Spaces when I unplug a monitor?
macOS has no setting for it. SpaceDock can't prevent the merge, but it undoes it after you plug the
monitor back in.

### Can I save my Spaces layout on a Mac and restore it later?
Yes. **Save Current Layout** stores the order of your Spaces; **Restore** puts it back. Keep several
layouts per monitor set ("Work", "Evening") and switch with a shortcut such as <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>.

### Can I have different desktops for home and office monitors?
Yes. Each combination of connected displays is its own monitor set with its own layouts, and
SpaceDock picks the right one by the monitors it sees.

### Why does SpaceDock need the Accessibility permission?
To read which window is on which Space and to move windows in and out of full screen. Nothing
leaves your Mac.

### Does it use private APIs? Do I need to turn off SIP, like with yabai?
Yes: SkyLight, the framework macOS itself uses for Spaces, to read and move them. It needs no
changes to System Integrity Protection. A macOS update can break these calls. When a newer
SpaceDock is out after such an update, a window offers it.

### Why do my Mac desktops keep changing order?
Usually because of "Automatically rearrange Spaces based on most recent use": turn it off in
**System Settings → Desktop & Dock → Mission Control**. With it on, macOS reorders Spaces every time
you switch, so the saved order drifts even without a monitor change. The other cause is connecting
or disconnecting a display, which SpaceDock fixes.

### Does it quit or close my apps?
Never. Hiding apps that aren't in the layout only takes them out of full screen and minimizes them.
Restore with Missing Apps opens closed apps, but they start fresh: SpaceDock does not restore what
was open inside them (e.g. browser tabs).

### Something didn't restore. How do I report it?
Open an [issue](../../issues/new) and attach `~/Library/Logs/SpaceDock.log` (menu bar → **Show Log**).
The log has app names and window numbers, no window titles.

### How do I uninstall it?
Quit SpaceDock, delete the app, then optionally remove `~/Library/Application Support/SpaceDock`,
`~/Library/Logs/SpaceDock.log` and the permission:
```bash
tccutil reset Accessibility io.github.wiciow.spacedock
```

### Can I use it at work?
For noncommercial use, yes. Commercial use needs the author's permission: open an issue.

## Privacy

Everything stays on your Mac. Layouts are in
`~/Library/Application Support/SpaceDock/layout-sets.json` (`layouts.json` from versions before 0.3),
the log in `~/Library/Logs/SpaceDock.log`. Saved layouts contain app names and window titles (a
browser window's title is its open tab). The only network request is the update check (at launch and daily): it
downloads `appcast.xml` from this repository's latest release (turn it off in Settings).

<details>
<summary><b>Build from source</b></summary>

```bash
tools/make-app.sh && open ~/Applications/SpaceDock.app
```

Signing with your own code-signing certificate keeps the Accessibility permission across
rebuilds: create one in Keychain Access (Certificate Assistant → Create a Certificate, type
"Code Signing") and pass its name:

```bash
SPACEDOCK_SIGN_IDENTITY="My Code Signing" tools/make-app.sh
```

Command-line tools for debugging (`list`, `save`, `restore-bridge`, `spmove`, …) run with the
app's permission through `tools/run-in-app.sh <command>`. Design notes and experiments (in
Polish): `docs/app.md`, `docs/experiments.md`. README pictures: `tools/readme/shots.sh`.
</details>

## Contributing

Found a bug or have an idea? Open an issue first, then a pull request. Translations are welcome.

For fans of Neon Genesis Evangelion and Akira, there's an easter egg.

## Support

SpaceDock is free and stays free. If it saves you time, you can buy me a coffee. It's a tip:
it doesn't unlock features or buy priority for issues.

<a href="https://ko-fi.com/wiciow"><img src="https://img.shields.io/badge/Ko--fi-Support%20SpaceDock-FF5E5B?logo=kofi&logoColor=white" alt="Support SpaceDock on Ko-fi"></a>

## License

[PolyForm Noncommercial 1.0.0](LICENSE): SpaceDock is source-available, not open source in the OSI
sense. You may read, change and use it for any noncommercial purpose (personal use, study, hobby
projects, charities, schools). Selling it or using it commercially needs the author's permission:
open an issue.

Bundled third-party parts keep their own licenses: [Sparkle](https://sparkle-project.org) (MIT),
the fonts in `assets/fonts` (SIL Open Font License, texts next to them).
