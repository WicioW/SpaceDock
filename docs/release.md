# Wydanie nowej wersji

Nowa wersja trafia do użytkowników dwiema drogami, i jedno polecenie robi obie:

1. **Apka (GitHub Releases + Sparkle).** Wydanie `v<wersja>` w `WicioW/SpaceDock` z
   `SpaceDock-<wersja>.zip`, `.dmg`, sumami `.sha256` i `appcast.xml`. Zainstalowane apki czytają
   `releases/latest/download/appcast.xml` i same proponują aktualizację (zip podpisany EdDSA).
   Nowi użytkownicy pobierają `.dmg`.
2. **Homebrew (cask).** Plik `Casks/spacedock.rb` w osobnym repo `WicioW/homebrew-spacedock`
   (wersja + SHA-256 `.dmg` pobrana z opublikowanego wydania). Instalacja:
   `brew install --cask wiciow/spacedock/spacedock`.

## Kroki

0. Opis nowości po angielsku w `docs/releases/<wersja>.md` (trafia na początek opisu wydania). Skrypt z
   `--publish` odmawia bez niego, z niezacommitowanymi zmianami i gdy HEAD to nie `origin/main`.
1. Wszystko scommitowane i wypchnięte (`git push origin main`): `gh release create` tworzy tag
   z HEAD domyślnej gałęzi na GitHubie, nie z lokalnej. Strona (`site/`) wdraża się z `main` przy
   każdym pushu, a README widać od razu: gdy opisują nową wersję, push i zaraz po nim
   `--publish`, bez przerwy (inaczej stały link do DMG daje jeszcze starą wersję).
2. Wersja: ostatnia to `git describe --tags --abbrev=0`. Nowa zawsze wyższa, nigdy użyta drugi
   raz (Sparkle porównuje numery). Nowe funkcje: druga liczba (0.1.2 → 0.2.0), same poprawki:
   trzecia (0.2.0 → 0.2.1).
   Wersja z nowościami, które użytkownik zauważy, potrzebuje wpisu pod dokładnie tym numerem w
   `WhatsNew.entries` (`Sources/WhatsNew.swift`, 2–4 pozycje, teksty we wszystkich
   `Localizable.strings`), inaczej dymek „Co nowego” się nie pokaże.
3. Wydanie (publiczne, uruchamia właściciel):
   ```bash
   tools/release.sh 0.2.0 --publish
   ```
   - Buduje uniwersalną apkę (arm64 + x86_64) podpisaną certyfikatem Developer ID Application
     (hardened runtime, znacznik czasu, części Sparkle podpisane od środka), DMG
     (`tools/make-dmg.sh`) podpisany tym samym certyfikatem, wysyła DMG do notaryzacji
     (`notarytool --wait`, przy błędzie pokazuje log), przypina wynik do DMG i apki (`stapler`),
     sprawdza `spctl` („source=Notarized Developer ID”), potem zip, sumy i `dist/appcast.xml`, potem `gh release create` z notatkami z
     commitów (droga 1), na końcu `tools/update-cask.sh <wersja> --publish` (droga 2).
   - Zaczyna od `rm -rf dist`: poprzednie pliki z `dist/` znikają (są w poprzednim wydaniu).
   - Bez `--publish` tylko buduje do `dist/`, nic nie wysyła.
4. Lokalny tag: `git fetch --tags`.

Sam cask (np. gdy krok Homebrew się nie udał, a wydanie już jest):
```bash
tools/update-cask.sh 0.2.0 --publish
```
Bez `--publish` pisze tylko `dist/spacedock.rb`.

## Wymagania (raz, opisane w docs/app.md)

- Certyfikat „Developer ID Application” w pęku kluczy (ten sam przy każdym wydaniu, inaczej
  użytkownicy tracą zgodę Dostępność; od 2026-12-11 zamiast samopodpisanego `SpaceDock`); skrypt
  odmawia podpisu ad-hoc. Inna nazwa: `SPACEDOCK_SIGN_IDENTITY`.
- Profil notaryzacji `notary` w pęku kluczy (`xcrun notarytool store-credentials`; inna nazwa:
  `SPACEDOCK_NOTARY_PROFILE`). Sprawdzenie: `xcrun notarytool history --keychain-profile notary`.
- Klucz Sparkle: prywatny w pęku kluczy (`--account spacedock`), publiczny w
  `assets/sparkle-public-key.txt`, narzędzie `.build/sparkle-tools/bin/sign_update`.
- `gh` zalogowany z dostępem do obu repo.
- Zgoda Automatyzacja Terminal → Finder (układ okna DMG).

Test aktualizacji bez publikowania: docs/app.md, „Aktualizacje (Sparkle)”, test lokalny.
