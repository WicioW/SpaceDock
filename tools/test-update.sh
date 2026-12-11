#!/bin/sh
# Local Sparkle update test, nothing published. Builds an older SpaceDock from a git ref with its
# update feed on localhost, puts it in ~/Applications (the installed app is moved aside, not
# deleted) and offers dist/ (tools/release.sh <version> without --publish: signed, notarized) to
# it as the update. Click Check for Updates… in the old app; Ctrl-C stops the feed.
#   tools/test-update.sh v0.4.3           old certificate → Developer ID (permission asked again)
#   tools/test-update.sh HEAD 0.4.3       Developer ID → Developer ID (permission kept)
set -e
cd "$(dirname "$0")/.."
REF="$1"; OLD="${2:-${1#v}}"; PORT=8765
[ -n "$REF" ] || { echo "Użycie: tools/test-update.sh <git ref> [stara wersja]"; exit 1; }
ZIP="$(ls dist/SpaceDock-*.zip 2>/dev/null | head -1)"
[ -n "$ZIP" ] && [ -f dist/appcast.xml ] || { echo "Brak dist/: najpierw tools/release.sh <wersja> (bez --publish)"; exit 1; }
[ -d /Applications/SpaceDock.app ] && echo "Uwaga: jest też /Applications/SpaceDock.app; test używa ~/Applications."

WORK="$(mktemp -d -t spacedock-update-test)"
# The installed app goes to .build/ (not the temp folder, which macOS empties after a few days).
BACKUP="$PWD/.build/update-test-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$WORK/src" "$WORK/feed" "$BACKUP"
git archive "$REF" | tar -x -C "$WORK/src"
(cd "$WORK/src" && SPACEDOCK_VERSION="$OLD" SPACEDOCK_FEED="http://localhost:$PORT/appcast.xml" SPACEDOCK_OUT="$WORK/old" tools/make-app.sh)
cp "$ZIP" "$WORK/feed/"
sed "s|url=\"[^\"]*/|url=\"http://localhost:$PORT/|" dist/appcast.xml > "$WORK/feed/appcast.xml"

pkill -x spaces-layout || true
sleep 1
[ -d "$HOME/Applications/SpaceDock.app" ] && mv "$HOME/Applications/SpaceDock.app" "$BACKUP/"
ditto "$WORK/old/SpaceDock.app" "$HOME/Applications/SpaceDock.app"
# The app removes a stale Accessibility entry once (flag); clear the flag so the test sees it again.
defaults delete io.github.wiciow.spacedock staleAccessibilityReset 2>/dev/null || true
open "$HOME/Applications/SpaceDock.app"

echo "Stara apka $OLD działa. Pasek menu → Sprawdź aktualizacje… → zainstaluj."
echo "Poprzednia apka: $BACKUP/SpaceDock.app"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/feed"
