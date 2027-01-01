<p align="center"><a href="README.md">English</a> · <b>Polski</b> · <a href="README.es.md">Español</a> · <a href="README.zh-Hans.md">简体中文</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/AppIcon-dark-1024.png">
    <img src="assets/icon/AppIcon-1024.png" width="128" alt="Ikona SpaceDock">
  </picture>
</p>

<h1 align="center">SpaceDock</h1>

<p align="center">
  <b>Trzyma porządek w przestrzeniach, gdy monitory się zmieniają.</b><br>
  Apka w pasku menu macOS, która pamięta kolejność przestrzeni dla każdego zestawu monitorów
  i układa je z powrotem po podłączeniu albo odłączeniu monitora.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/WicioW/SpaceDock" alt="Najnowsza wersja"></a>
  <a href="../../releases"><img src="https://img.shields.io/github/downloads/WicioW/SpaceDock/total" alt="Pobrania"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15 lub nowszy">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-lightgrey" alt="Licencja: PolyForm Noncommercial"></a>
</p>

<p align="center"><a href="https://wiciow.github.io/SpaceDock/"><b>Strona</b></a> · <a href="../../releases/latest/download/SpaceDock.dmg"><b>Pobierz</b></a></p>

<!-- Animacja: tools/readme/shots.sh -->
<p align="center">
  <img src="docs/readme/hero.gif" width="800" alt="Po odłączeniu zewnętrznego monitora wszystkie przestrzenie lądują na MacBooku; SpaceDock odstawia każde biurko i apkę pełnoekranową na jej monitor, w zapisanej kolejności">
</p>

Odłączysz zewnętrzny monitor, a macOS zrzuca jego biurka i apki pełnoekranowe na laptopa. Podłączysz
go z powrotem, a one zostają na laptopie albo wracają w innej kolejności, z apkami pełnoekranowymi na
końcu paska przestrzeni. SpaceDock zapisuje kolejność przestrzeni (biurek) i apek pełnoekranowych
dla każdego zestawu monitorów („Sam laptop”, „Laptop + DELL”, …) i odstawia każdą na jej monitor,
gdy monitory się ustabilizują albo gdy klikniesz **Przywróć**. Bez skryptów Hammerspoon czy yabai,
bez zmian w System Integrity Protection.

- **Przywraca sam** po podłączeniu albo odłączeniu monitora, albo ręcznie: z okna, z paska menu
  lub skrótem
- **Kilka układów na zestaw monitorów** („Praca”, „Wieczór”, „Prezentacja”): przełączasz skrótem,
  np. <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>–<kbd>9</kbd>, a baner mówi, który jest włączony
- **Otwiera brakujące apki**, jeśli chcesz: **Przywróć z brakującymi** najpierw uruchamia zamknięte apki
- **Chowa apki spoza układu** (opcja): wychodzą z pełnego ekranu i są minimalizowane, nigdy
  zamykane
- **Zmienia przestrzenie w swoim oknie** (macOS 26 lub nowszy): przeciągasz kafelek w inne miejsce albo na
  inny monitor, **+** dodaje biurko, **✕** zamyka puste
- Odróżnia dwa okna tej samej apki (np. dwa okna przeglądarki) po numerze okna i tytule
- Po angielsku, polsku, hiszpańsku i chińsku (uproszczonym)

## Instalacja

Wymaga macOS 15 lub nowszego. Najszybsza metoda przywracania wymaga macOS 26; starsze systemy używają wolniejszej.

1. Pobierz [SpaceDock.dmg](../../releases/latest/download/SpaceDock.dmg) (najnowsza wersja; wszystkie
   wersje w [Releases](../../releases)) i przeciągnij `SpaceDock.app` do `/Applications`.
2. Otwórz ją, kliknij **Nadaj uprawnienie…** w oknie SpaceDock i włącz SpaceDock w
   **Ustawienia systemowe → Prywatność i ochrona → Dostępność** (na macOS 27: **Sterowanie
   urządzeniami i dostęp do danych**).

Wersje sprzed 0.4.4 nie są notaryzowane: macOS blokuje ich pierwsze uruchomienie, dopóki nie
klikniesz **Otwórz mimo to** w **Ustawienia systemowe → Prywatność i ochrona**.

Albo przez [Homebrew](https://brew.sh):
```bash
brew tap wiciow/spacedock
brew trust wiciow/spacedock
brew install --cask spacedock
```

Aktualizacje przychodzą w apce: po uruchomieniu i raz dziennie SpaceDock sprawdza najnowsze wydanie
i proponuje instalację nowszej wersji (albo **Sprawdź aktualizacje…** w menu). Aktualizacja zachowuje
uprawnienie Dostępność.

## Na start

1. Ułóż przestrzenie tak, jak lubisz, na monitorach, które masz teraz.
2. Kliknij **Zapisz obecny układ** i nazwij układ.
3. To samo dla każdego zestawu monitorów, którego używasz (sam laptop, laptop przy biurku, …).
4. Odłączaj i podłączaj jak zwykle. SpaceDock odstawia przestrzenie, gdy monitory się ustabilizują.

Więcej układów dla tych samych monitorów: **Zapisz jako nowy…** w oknie albo w pasku menu.

## Jak to wygląda

**Każdy zestaw monitorów z jego układami.** Ten, który jest na ekranie, ma zieloną
obwódkę i znacznik BIEŻĄCY; DOMYŚLNY oznacza układ, który wraca po podłączeniu tych monitorów. Okno
pokazuje jego przestrzenie monitor po monitorze.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/window-dark.png">
  <img src="docs/readme/window-light.png" width="800" alt="SpaceDock, apka w pasku menu Maca: zestawy monitorów z układami na pasku bocznym i przestrzenie bieżącego układu na MacBooku i zewnętrznym monitorze DELL">
</picture>

**Podgląd układu przed przełączeniem.** Kliknij inny układ, żeby go zobaczyć bez ruszania ekranu.
Kolory pokazują, co by się zmieniło: niebieski jest otwarty teraz, ale nie ma go w układzie,
czerwony jest w układzie, ale nie jest otwarty.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/preview-dark.png">
  <img src="docs/readme/preview-light.png" width="800" alt="Podgląd układu przestrzeni Evening, gdy na ekranie jest Work; apki, które by się otworzyły albo zamknęły, są oznaczone kolorem">
</picture>

## Skróty

Domyślnie żaden nie jest ustawiony; wybierz je w **Ustawienia → Skróty**. Działają z każdej apki.
Strzałki działają tylko w oknie SpaceDock.

| Skrót | Co robi |
|---|---|
| Twój wybór | Zapisuje układ, który jest na ekranie |
| Twój wybór | Przywraca |
| Twój wybór | Przywraca z brakującymi apkami |
| Modyfikatory + <kbd>1</kbd>–<kbd>9</kbd>, np. <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd> | Przełącza na układ 1–9 podłączonego zestawu monitorów |
| <kbd>↑</kbd> <kbd>↓</kbd> w oknie SpaceDock | Podgląd poprzedniego / następnego układu (nic się nie rusza) |
| <kbd>←</kbd> <kbd>→</kbd>, potem <kbd>Return</kbd> | Wybór monitora, wejście w jego przestrzenie; <kbd>Return</kbd> jeszcze raz pokazuje tę przestrzeń, <kbd>Esc</kbd> wraca |

<details>
<summary><b>Metody przywracania</b></summary>

Ustawienia → **Metoda**:

| Metoda | Jak | Szybkość |
|---|---|---|
| **Bezpośrednio** (domyślna) | Przenosi każdą przestrzeń prosto na jej miejsce i monitor prywatną operacją zarządzania oknami z macOS 26+. Bez myszy, bez Mission Control (od macOS 27.3 otwiera się na chwilę, żeby dodać brakujące biurko). | ~0,1 s na przestrzeń |
| Przeciąganie | Przeciąga miniatury w Mission Control wirtualną myszą. Wymaga [Karabiner-Elements](https://karabiner-elements.pqrs.org) i pomocnika z prawami roota (zob. `docs/app.md`). | ~1,2 s na przestrzeń |
| Pełny ekran | Wyprowadza okna z pełnego ekranu i wprowadza z powrotem w zapisanej kolejności (nowa przestrzeń pełnoekranowa zawsze trafia na koniec paska). | ~1,5–5 s na przestrzeń |

Gdy Bezpośrednio zawiedzie, SpaceDock próbuje Przeciągania, potem Pełnego ekranu. Od macOS 27.3
zamiast tego zatrzymuje się, resztę zostawia bez zmian i mówi o tym. <kbd>Esc</kbd> przerywa układanie.
</details>

## Pytania

### Jak zatrzymać przestrzenie na zewnętrznym monitorze po odłączeniu go i ponownym podłączeniu?
macOS przenosi przestrzenie odłączonego monitora na laptopa i nie rozdziela ich z powrotem, gdy monitor
wraca. Zapisz w SpaceDock układ dla każdego zestawu monitorów: gdy monitory się ustabilizują, odstawi
biurka i apki pełnoekranowe na ich monitory, w zapisanej kolejności.

### Czemu po ponownym podłączeniu monitora apki pełnoekranowe lądują na laptopie albo na końcu paska przestrzeni?
Gdy monitor znika, macOS przenosi jego apki pełnoekranowe na ten, który został, a przestrzeń
pełnoekranowa odtworzona przez macOS zawsze trafia na koniec paska. SpaceDock odstawia każdą na jej
zapisane miejsce.

### Jak sprawić, żeby Mac nie łączył przestrzeni po odłączeniu monitora?
macOS nie ma takiego ustawienia. SpaceDock nie zapobiegnie połączeniu, ale cofa je po ponownym
podłączeniu monitora.

### Czy da się zapisać układ przestrzeni na Macu i przywrócić go później?
Tak. **Zapisz obecny układ** zapisuje kolejność przestrzeni; **Przywróć** ją odtwarza. Możesz mieć kilka
układów na zestaw monitorów („Praca”, „Wieczór”) i przełączać je skrótem, np. <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>.

### Czy mogę mieć inne biurka przy monitorach w domu i w biurze?
Tak. Każde połączenie podłączonych monitorów to osobny zestaw z własnymi układami, a SpaceDock wybiera
właściwy po monitorach, które widzi.

### Po co SpaceDock uprawnienie Dostępność?
Żeby odczytać, które okno jest na której przestrzeni, i wprowadzać okna w pełny ekran i z niego
wyprowadzać. Nic nie opuszcza Twojego Maca.

### Czy używa prywatnych API? Czy trzeba wyłączyć SIP, jak przy yabai?
Tak: SkyLight, frameworku, którego sam macOS używa do przestrzeni, żeby je odczytać i przenosić. Nie
wymaga zmian w System Integrity Protection. Aktualizacja macOS może zepsuć te wywołania. Gdy po
takiej aktualizacji jest nowsza wersja SpaceDock, zaproponuje ją okno.

### Czemu biurka na Macu ciągle zmieniają kolejność?
Zwykle przez „Automatycznie zmieniaj kolejność przestrzeni na podstawie ostatniego użycia”: wyłącz to w
**Ustawienia systemowe → Biurko i Dock → Mission Control**. Gdy jest włączone, macOS przestawia
przestrzenie przy każdym przełączeniu, więc zapisana kolejność się rozjeżdża nawet bez zmiany
monitorów. Drugi powód to podłączenie albo odłączenie monitora, i to SpaceDock naprawia.

### Czy zamyka moje apki?
Nigdy. Chowanie apek spoza układu tylko wyprowadza je z pełnego ekranu i minimalizuje.
Przywróć z brakującymi otwiera zamknięte apki, ale startują od zera: SpaceDock nie odtwarza tego, co
było w nich otwarte (np. kart przeglądarki).

### Coś się nie przywróciło. Jak to zgłosić?
Otwórz [zgłoszenie](../../issues/new) i dołącz `~/Library/Logs/SpaceDock.log` (pasek menu → **Pokaż log**).
W logu są nazwy apek i numery okien, bez tytułów okien.

### Jak odinstalować?
Zamknij SpaceDock, usuń apkę, potem opcjonalnie `~/Library/Application Support/SpaceDock`,
`~/Library/Logs/SpaceDock.log` i uprawnienie:
```bash
tccutil reset Accessibility io.github.wiciow.spacedock
```

### Czy mogę używać jej w pracy?
Do celów niekomercyjnych tak. Użycie komercyjne wymaga zgody autora: otwórz zgłoszenie.

## Prywatność

Wszystko zostaje na Twoim Macu. Układy są w
`~/Library/Application Support/SpaceDock/layout-sets.json` (`layouts.json` w wersjach sprzed 0.3),
log w `~/Library/Logs/SpaceDock.log`. Zapisane układy zawierają nazwy apek i tytuły okien (tytuł okna
przeglądarki to jej otwarta karta). Jedyne zapytanie do sieci to sprawdzenie aktualizacji (po
uruchomieniu i raz dziennie): pobiera `appcast.xml` z najnowszego wydania tego repozytorium (wyłączysz
je w Ustawieniach).

<details>
<summary><b>Budowanie ze źródeł</b></summary>

```bash
tools/make-app.sh && open ~/Applications/SpaceDock.app
```

Podpis własnym certyfikatem do podpisywania kodu zachowuje uprawnienie Dostępność między
przebudowami: utwórz go w Pęku kluczy (Asystent certyfikatów → Utwórz certyfikat, typ
„Podpisywanie kodu”) i podaj jego nazwę:

```bash
SPACEDOCK_SIGN_IDENTITY="My Code Signing" tools/make-app.sh
```

Narzędzia wiersza poleceń do debugowania (`list`, `save`, `restore-bridge`, `spmove`, …) działają z
uprawnieniem apki przez `tools/run-in-app.sh <komenda>`. Notatki projektowe i eksperymenty:
`docs/app.md`, `docs/experiments.md`. Obrazki do README: `tools/readme/shots.sh`.
</details>

## Współpraca

Znalazłeś błąd albo masz pomysł? Najpierw otwórz zgłoszenie, potem pull request. Tłumaczenia mile
widziane.

Dla fanów Neon Genesis Evangelion i Akiry jest easter egg.

## Wsparcie

SpaceDock jest darmowy i taki zostanie. Jeśli oszczędza Ci czas, możesz postawić mi kawę. To
napiwek: nie odblokowuje funkcji ani nie daje pierwszeństwa zgłoszeniom.

<a href="https://ko-fi.com/wiciow"><img src="https://img.shields.io/badge/Ko--fi-Wesprzyj%20SpaceDock-FF5E5B?logo=kofi&logoColor=white" alt="Wesprzyj SpaceDock na Ko-fi"></a>

## Licencja

[PolyForm Noncommercial 1.0.0](LICENSE): SpaceDock ma udostępniony kod źródłowy (source-available),
ale nie jest open source w rozumieniu OSI. Możesz go czytać, zmieniać i używać do dowolnych celów
niekomercyjnych (użytek osobisty, nauka, projekty hobbystyczne, organizacje dobroczynne, szkoły).
Sprzedaż albo użycie komercyjne wymaga zgody autora: otwórz zgłoszenie.

Dołączone części innych autorów mają własne licencje: [Sparkle](https://sparkle-project.org) (MIT),
fonty w `assets/fonts` (SIL Open Font License, teksty obok nich).
