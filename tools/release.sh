#!/bin/sh
# Builds a release in dist/: universal SpaceDock.app (Apple Silicon + Intel) signed with the
# Developer ID Application certificate, a signed .dmg (drag to Applications) notarized by Apple and
# stapled (the app inside stapled too), SpaceDock-<version>.zip of that app, SHA-256 sums, and
# appcast.xml for in-app updates (Sparkle; the zip signed with the EdDSA key in the Keychain).
# Notarization: the notarytool profile SPACEDOCK_NOTARY_PROFILE (default "notary"), docs/release.md.
#   tools/release.sh 0.1.0             build only
#   tools/release.sh 0.1.0 --publish   also create GitHub release v0.1.0 with gh (public!)
# Every release must be signed with the same certificate, or users lose the Accessibility
# permission on update, so an ad-hoc signature is refused here.
set -e
cd "$(dirname "$0")/.."
VERSION="$1"
[ -n "$VERSION" ] || { echo "Użycie: tools/release.sh <wersja> [--publish]"; exit 1; }
IDENTITY="${SPACEDOCK_SIGN_IDENTITY:-Developer ID Application}"
PROFILE="${SPACEDOCK_NOTARY_PROFILE:-notary}"
security find-identity -v -p codesigning | grep -qF "$IDENTITY" || { echo "Brak certyfikatu \"$IDENTITY\" (docs/release.md)"; exit 1; }
# Without the update key the app would ship without an updater, and its users would stay on it.
[ -s assets/sparkle-public-key.txt ] || { echo "Brak assets/sparkle-public-key.txt (docs/app.md, aktualizacje)"; exit 1; }
SIGN_UPDATE=.build/sparkle-tools/bin/sign_update
[ -x "$SIGN_UPDATE" ] || { echo "Brak $SIGN_UPDATE (docs/app.md, aktualizacje)"; exit 1; }
# Where the app downloads this version from; SPACEDOCK_DOWNLOADS for local tests.
DOWNLOADS="${SPACEDOCK_DOWNLOADS:-https://github.com/WicioW/SpaceDock/releases/download/v$VERSION}"

if [ "$2" = "--publish" ]; then   # gh tags main as it is on GitHub, not what is built here
    [ -z "$(git status --porcelain -uno)" ] || { echo "Są niezacommitowane zmiany"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$(git ls-remote origin refs/heads/main | cut -f1)" ] || { echo "HEAD to nie origin/main: najpierw git push origin main"; exit 1; }
    [ -s "docs/releases/$VERSION.md" ] || { echo "Brak docs/releases/$VERSION.md (co nowego, po angielsku)"; exit 1; }
fi

rm -rf dist
SPACEDOCK_OUT="$PWD/dist" SPACEDOCK_VERSION="$VERSION" SPACEDOCK_UNIVERSAL=1 SPACEDOCK_SIGN_IDENTITY="$IDENTITY" SPACEDOCK_TIMESTAMP=1 tools/make-app.sh
APP=dist/SpaceDock.app
codesign --verify --strict --deep "$APP"   # --deep only to check the nested code, never to sign
codesign -dvv "$APP" 2>&1 | grep -q "Authority=$IDENTITY" || { echo "Podpis nie jest \"$IDENTITY\""; exit 1; }
codesign -dvv "$APP" 2>&1 | grep -q "flags=.*runtime" || { echo "Brak hardened runtime"; exit 1; }
echo "Architektury: $(lipo -archs "$APP/Contents/MacOS/spaces-layout")"

DMG="dist/SpaceDock-$VERSION.dmg"
tools/make-dmg.sh "$APP" "$DMG" "SpaceDock $VERSION"   # shuttle background, first-launch steps
codesign --force --timestamp -s "$IDENTITY" "$DMG"
# Notarizing the DMG covers the app inside (its ticket is looked up by the app's code hash).
RESULT="$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait 2>&1)" || true
echo "$RESULT"
if ! echo "$RESULT" | grep -q "status: Accepted"; then
    ID="$(echo "$RESULT" | awk '/^ *id:/ { print $2; exit }')"
    [ -n "$ID" ] && xcrun notarytool log "$ID" --keychain-profile "$PROFILE"
    echo "Notaryzacja nieudana"; exit 1
fi
xcrun stapler staple "$DMG"
xcrun stapler staple "$APP"   # the zip below (Sparkle updates) carries the ticket too, offline
spctl -a -vvv -t install "$DMG" 2>&1 | tee /dev/stderr | grep -q "source=Notarized Developer ID" || { echo "DMG: Gatekeeper nie widzi notaryzacji"; exit 1; }
spctl -a -vvv "$APP" 2>&1 | tee /dev/stderr | grep -q "source=Notarized Developer ID" || { echo "Apka: Gatekeeper nie widzi notaryzacji"; exit 1; }
(cd dist && shasum -a 256 "SpaceDock-$VERSION.dmg" > "SpaceDock-$VERSION.dmg.sha256")
cat "$DMG.sha256"

ZIP="dist/SpaceDock-$VERSION.zip"
ditto -c -k --keepParent "$APP" "$ZIP"   # ditto keeps the signature and the stapled ticket intact (zip may not)
(cd dist && shasum -a 256 "SpaceDock-$VERSION.zip" > "SpaceDock-$VERSION.zip.sha256")
cat "$ZIP.sha256"

# One item, the newest version: every older version updates straight to it.
SIGNATURE="$("$SIGN_UPDATE" --account spacedock "$ZIP")"   # sparkle:edSignature="…" length="…"
cat > dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>SpaceDock</title>
    <item>
      <title>SpaceDock $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/WicioW/SpaceDock/releases/tag/v$VERSION</sparkle:fullReleaseNotesLink>
      <enclosure url="$DOWNLOADS/SpaceDock-$VERSION.zip" type="application/octet-stream" $SIGNATURE/>
    </item>
  </channel>
</rss>
XML
echo "Appcast: dist/appcast.xml"

if [ "$2" = "--publish" ]; then
    # The same DMG under a name that never changes: …/releases/latest/download/SpaceDock.dmg
    # (website, README, posts) always gets the newest version.
    cp "$DMG" dist/SpaceDock.dmg
    # shortcut: the 0.4.3 line covers users who skipped 0.4.4 (certificate change); drop it once few are left.
    NOTES="$(cat "docs/releases/$VERSION.md")

**Install:** download \`SpaceDock-$VERSION.dmg\` below and drag SpaceDock to Applications. Homebrew: \`brew tap wiciow/spacedock && brew trust wiciow/spacedock && brew install --cask spacedock\`.

**Update:** SpaceDock offers this version on its own (or menu bar → Check for Updates…). Updating from 0.4.3 or earlier: SpaceDock is signed with a new certificate since 0.4.4, so it asks for the Accessibility permission once more (menu bar → Allow Accessibility…, on macOS 27: Allow Device Control and Data Access…).

Requires macOS 15 or later. Website: https://wiciow.github.io/SpaceDock/"
    gh release create "v$VERSION" "$ZIP" "$ZIP.sha256" "$DMG" "$DMG.sha256" dist/SpaceDock.dmg dist/appcast.xml \
        --title "SpaceDock $VERSION" --notes "$NOTES" --generate-notes
    tools/update-cask.sh "$VERSION" --publish   # Homebrew: brew install --cask wiciow/spacedock/spacedock
fi
