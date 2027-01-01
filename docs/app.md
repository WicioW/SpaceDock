# Apka: decyzje i plan

Cel: kolejność przestrzeni (Spaces) i ich przypisanie do monitorów zapisane osobno dla każdego
zestawu monitorów i przywracane automatycznie po podłączeniu / odłączeniu kabla.
Ustalenia techniczne i testy: [experiments.md](experiments.md).

## Decyzje (2026-11-16)

1. **Apka z oknem + ikonka w pasku menu.** Okno do przeglądania i edycji. Ikonka przy zegarze trzyma
   program w tle (pilnuje zmian monitorów) także po zamknięciu okna. Ikona w Docku i własne menu
   u góry tylko przy otwartym oknie i tylko na biurku, na którym ono stoi (`RootView`, zmiana
   biurka): zwykła apka nie otwiera menu ikonki nad apką na pełnym ekranie (2026-12-01). Menu
   ikonki kończy się jak w małych apkach z paska: „Wesprzyj na Ko-fi…” z koralową filiżanką
   (`MenuContent.kofiCup`, obrazek nie-szablon), szara wersja apki, „Zakończ”.
2. **Okno:**
   - po lewej lista zestawów monitorów („Sam laptop”, „Laptop + Dell”…), aktualny zaznaczony,
     z możliwością zmiany nazwy;
   - po prawej monitory zestawu narysowane tak, jak stoją na biurku, na każdym przestrzenie
     w kolejności, z ikonami apek;
   - przyciski „Zapisz obecny układ” i „Przywróć”, data ostatniego zapisu.
3. **Edycja przeciąganiem:** kolejność i przypisanie do monitora zmienia się, przeciągając ikony
   przestrzeni w oknie (także między monitorami). Edytuje to *zapisany* układ, nie rusza prawdziwych
   przestrzeni, dopóki nie klikniesz „Przywróć” (albo nie zadziała automat).
4. **Tryb zapisu:** ustawienie „Ręcznie” albo „Automatycznie” (szczegóły: experiments.md, P7).
5. **Zapis per zestaw monitorów:** klucz = posortowane UUID podłączonych ekranów.
6. **Przywracanie:** `restore-drag` (przeciąganie w Mission Control wirtualną myszą Karabinera,
   ~3,6 s), a gdy Karabiner niedostępny, zapasowo `restore` (pełny ekran, ~1,5 s na przestrzeń).

## Automat: `watch`

```bash
./.build/release/spaces-layout watch               # przywraca po zmianie monitorów, zapis ręczny (save)
./.build/release/spaces-layout watch --auto-save   # + automatyczny zapis zmian kolejności
```
Uruchamiać w iTerm (uprawnienie Dostępność). Co 1 s sprawdza listę ekranów; po zmianie czeka 3 s od ostatniej zmiany
i 2 s nieruchomego paska przestrzeni, potem `restore-drag` (jeden monitor) albo `restore`
(kilka monitorów albo brak wirtualnej myszy). `--auto-save`: zapis po 5 s stabilnej kolejności,
nigdy w ciągu 10 s od zmiany monitorów ani od własnego restore.
Brak ekranów (uśpienie, zgaszone ekrany) nie jest zestawem: nic nie przestawia, a wybudzenie liczy się
jako zmiana. Gdy monitory zmienią się w trakcie układania, układanie się przerywa i rusza od nowa
dla nowego zestawu.

### Wirtualna mysz bez hasła
`watch` nie może pytać o hasło, więc pomocnik wirtualnej myszy potrzebuje reguły `sudoers`.
**Reguła musi wskazywać kopię należącą do roota**, nie plik z `.build/` (ten może podmienić każdy
program działający jako Ty, i dostałby roota). Reguła pozwala uruchomić bez hasła tylko
`/usr/local/libexec/spaces-layout vhid-serve`, z dokładnie tym argumentem.

```bash
sudo install -d -o root -g wheel -m 755 /usr/local/libexec
sudo install -o root -g wheel -m 755 .build/release/spaces-layout /usr/local/libexec/spaces-layout
echo "$USER ALL=(root) NOPASSWD: /usr/local/libexec/spaces-layout vhid-serve" | sudo tee /etc/sudoers.d/spaces-layout
sudo chmod 440 /etc/sudoers.d/spaces-layout && sudo visudo -cf /etc/sudoers.d/spaces-layout
```
Po każdej przebudowie, która zmienia kod wirtualnej myszy, trzeba ponowić drugą komendę (`install`).
Usunięcie: `sudo rm /etc/sudoers.d/spaces-layout /usr/local/libexec/spaces-layout`.

## Apka

```bash
tools/make-app.sh && open ~/Applications/SpaceDock.app
```
Apka nazywa się **SpaceDock**. Instaluje `~/Applications/SpaceDock.app` (identyfikator `io.github.wiciow.spacedock`; do 2026-11-18 był `local.spaces-layout`: ustawienia apka przenosi sama przy pierwszym starcie, zgodę Dostępność i start przy logowaniu trzeba nadać od nowa). W apce działa automat (to samo co `watch`, więc `watch`
w iTerm trzeba wyłączyć). Ustawienia są w osobnym oknie (⌘, albo koło zębate pod zestawami; w
pasku zostaje tylko stan automatu), z paskiem bocznym jak Ustawienia systemowe (od 2026-12-09, zwykły wygląd;
`SettingsPanel`, sekcja w `settingsTab`): **Ogólne** = stan automatu z „Nadaj uprawnienie…”, przywracanie
Automatycznie (po zmianie monitorów) / Ręcznie (przycisk „Przywróć”), zapis Ręcznie / Automatycznie;
**Przywracanie** = metoda, apki spoza układu, okna na biurkach; **Skróty** = globalne skróty zapisu,
przywracania i przywracania z otwieraniem zamkniętych apek (`Sources/Hotkeys.swift`, domyślnie brak)
oraz skróty układów; **Wygląd** = język (i Wygląd, Motyw po odblokowaniu neon); **O aplikacji** = start
przy logowaniu, aktualizacje („Sprawdź teraz”), przewodnik, log, Ko-fi. Każdy wiersz ma opis pod
spodem (`Form` `.grouped`). Neon ma dalej własne okienko w panelu (pasek boczny dla neon: następna wersja). Kafelek obecnego zestawu: klik zaznacza go pierścieniem, dwuklik przenosi na
tę przestrzeń (podniesienie okna przez SkyLight + AX, `goTo`), ↗ na czerwonym kafelku otwiera zamkniętą apkę.
Przestrzeń z zapisu stojąca na innym monitorze (od 2026-12-13, `layoutDiff`: `elsewhere` / `guest`):
na monitorze z zapisu żółty kafelek „Na monitorze <nazwa>”, a tam, gdzie stoi teraz, niebieski
„Z monitora <nazwa>”; w neonie to samo wielkimi literami. Wcześniej znikała z monitora, na którym stoi.
Kafelki podłączonego zestawu (także w podglądzie innego jego układu) stoją w kolejności z ekranu,
jak pasek Mission Control (od 2026-12-14, `liveOrder`); kafelek bez przestrzeni na tym pasku
(czerwony, „Na monitorze …”) stoi za sąsiadem, za którym jest w zapisie. Kolejność zapisu widać w
neonie w polu połączeń (górny rząd). Żółte „Przestawione z N” (N = miejsce w zapisie) dostaje
najmniej przestrzeni, które tłumaczą różnicę (`outOfOrder`: najdłuższy ciąg w dobrej kolejności
zostaje, reszta żółta): przeciągnięcie jednej zaznacza tylko ją, zamiana dwóch jedną z nich.
Wcześniej kafelki stały w kolejności zapisu z „Przestawione › N” (N = miejsce teraz) i każda
przesunięta o jedno była żółta: po przeciągnięciu jednej przestrzeni wyglądało, jakby nic się nie
ruszyło, a żółte było prawie wszystko (test 2026-12-14).
Pasek boczny to płaska lista z własną strzałką zestawu, nie `DisclosureGroup` (2026-12-13): na
macOS 27 jego `NSOutlineView` przy rozwinięciu zestawu nad zaznaczonym wierszem zostawiał stary
widok tego wiersza w dawnym miejscu, na innych wierszach (dwa fioletowe, dwa BIEŻĄCY, nałożone
teksty; było też przed BIEŻĄCY/DOMYŚLNY, z animacją i bez; `.id(expanded)` też nie pomagało).
Sprawdzone na prawdziwym oknie (computer use), render offscreen tego nie pokazuje. Dwuklik łapie
monitor myszy (`Model.sidebarDoubleClick`, działa, gdy pierwszy klik zaznaczył ten wiersz), prawy
przycisk to `contextMenu` wiersza, zielona obwódka jest częścią treści wiersza.
Render paska: `panel-shot … -shotNormal YES -shotSidebar 300 [-shotFolded YES] [-shotSteps "3,3.2,1"]`
(kroki: „N” zwija/rozwija zestaw N, „N.M” zaznacza jego układ M; `-shotStepDelay` sekundy między nimi).
„Przywróć z brakującymi” najpierw otwiera zamknięte apki z zapisu i zostaje na nich (bez powrotu). Apka startuje jak po zwykłym uruchomieniu: stanu sprzed zamknięcia (np. kart przeglądarki) SpaceDock nie przywraca. Podczas układania na
każdym ekranie jest czerwony komunikat „Układam przestrzenie… nie ruszaj myszy”. Log:
`~/Library/Logs/SpaceDock.log` (menu: „Pokaż log”), bez tytułów okien (tylko numery), więc można go dołączyć do zgłoszenia. Zapisy: `~/Library/Application Support/SpaceDock/layout-sets.json` (od 2026-11-25: lista układów i wybrany dla każdego zestawu; przy pierwszym starcie budowany z `layouts.json`, który zostaje nietknięty dla starszych wersji apki), folder `~/Library/Application Support/SpaceDock/` (do 2026-11-21 folder `spaces-layout` i log `spaces-layout.log`; apka przenosi je sama przy pierwszym starcie).
Zapis obejmuje też biurka (wpis `desktop`), więc ich miejsce na pasku wraca razem z resztą; zapis
sprzed tej zmiany nie ma biurek i wtedy biurka idą na początek paska (trzeba zapisać jeszcze raz).
Dwa okna tej samej apki (np. dwa Brave) rozróżnia numer okna zapisany przy przestrzeni: nie zmienia
się przy odłączaniu kabla ani wyjściu z pełnego ekranu, ginie po zamknięciu apki. Dopasowanie idzie
od najpewniejszego: to samo okno, ta sama apka z tym samym tytułem, ta sama apka na tym samym
monitorze, ta sama apka gdziekolwiek. Zapis bez numerów okien (sprzed tej zmiany) działa jak dawniej.
Po restarcie Maca apki wracają jako zwykłe okna: przed ułożeniem apka sama wstawia na pełny ekran
okna z zapisu, których przestrzeni brakuje (szuka ich na wszystkich biurkach, także
zminimalizowanych), okno po oknie (~1 s każde), potem układa wszystko naraz. Numery okien po
restarcie są nadawane od nowa, więc liczą się tylko w obrębie tej samej apki.
Po ułożeniu apka wraca na przestrzenie, które były widoczne wcześniej, i do apki, która była na wierzchu.
**Esc przerywa układanie** (2026-12-31) z każdej apki, także przy otwartym Mission Control: globalny skrót
tylko na czas układania (`Hotkeys.escape`, `stopRestore`). Bieżący krok się kończy, następny nie rusza, ekran
i apka z przodu zostają, baner „Układanie przerwane”. Metoda „Pełny ekran”: okna już wyjęte z pełnego
ekranu zostają na biurku, dokłada je następne „Przywróć”. O Esc mówi czerwony baner (oba wyglądy).
Ustawienie **Metoda**: „Przeciąganie” (Mission Control + wirtualna mysz Karabinera, przestawia też
biurka; gdy się nie uda, zapasowo zwykły pełny ekran) albo „Pełny ekran” (bez Karabinera i roota:
okna wychodzą z pełnego ekranu bez przechodzenia na ich przestrzenie i wracają w kolejności zapisu;
biurek nie przestawia; CLI `restore-fast`, experiments.md P8) albo „Bezpośrednio” (**domyślna**; od macOS 27.3, gdy system odmówi pierwszego ruchu, przywracanie staje, na starszych przechodzi na przeciąganie i pełny ekran, bo na macOS 15 tej metody nie ma wcale; stając, niczego więcej nie rusza i
pokazuje pomarańczowy baner; do 2026-12-29 szło wtedy przeciąganiem i pełnym ekranem; prywatna operacja
SkyLight z macOS 26+, od 27.3 inną drogą, experiments.md P16, każda przestrzeń od razu na swoim miejscu i monitorze, ~0,1 s na ruch, bez
myszy i Karabinera; CLI `restore-bridge`, experiments.md P9).

### Kilka układów na zestaw (od 2026-11-26)

Zestaw monitorów ma listę nazwanych układów (np. „Praca”, „Wieczór”); jeden z nich jest
**wybrany** (BIEŻĄCY) i to on jest „na ekranie”. Zapis, przywracanie i porównanie z ekranem
działają tylko na wybranym układzie. Jeden układ zestawu jest **domyślny** (od 0.4.6, pole
`defaultID`; pierwszy zapisany, zmiana „Ustaw jako domyślny”): automat po podłączeniu monitorów
przywraca zawsze jego i robi go wybranym. Ustalenia i design:
[design-handoff-layouts.md](design-handoff-layouts.md).
- **Lista:** zwykły wygląd ma drzewko w pasku bocznym (zestaw rozwija się w swoje układy,
  „+ Zapisz jako nowy…” na końcu), Neon to samo drzewko w szynie pod wybranym zestawem; krawędzie
  heksu zestawu = liczba układów (do 6). ⋯ przy układzie: Zmień nazwę…, Ustaw jako domyślny, Usuń układ… (zwykły: menu, także pod prawym przyciskiem; Neon: przyciski pod wierszem). Dwuklik w układ podłączonego zestawu przywraca go; w zwykłym wyglądzie jedno kliknięcie w zestaw zwija go albo rozwija (cały wiersz to przycisk).
  Kolejność zmienia się przeciąganiem wiersza (kolejność = numer skrótu). Nazwa jest wymagana i inna niż pozostałe
  w zestawie; pole zapisuje się po wyjściu z niego, bez Entera.
- **Podgląd:** klik w inny układ pokazuje go bez ruszania ekranu (pasek „Oglądasz zapisany
  układ…”, kolory = różnica z ekranem). „Wczytaj „…”” przywraca go i robi wybranym, „Wróć do
  „…”” wraca do układu na ekranie. W podglądzie zapis jest wyłączony.
- **Przeciąganie kafelków** (od 2026-12-14, oba wyglądy, macOS 26+): jak w Mission Control.
  Kafelek przestrzeni, która jest na ekranie (zwykły, niebieski, żółty), chwytasz i upuszczasz w
  innym miejscu, także na innym monitorze. Kafelki rozsuwają się jak w Mission Control: chwycony
  staje się przerywanym polem tam, gdzie wyląduje (na swoim monitorze), na innym monitorze pole
  wchodzi przed albo za kafelek, nad którego połową jest kursor (`DragGrid`, `dragOrder`). Miejsce
  liczy `dropPlace` od ramek kafelków sprzed przeciągania (`DragState.frames`, nie od kafelków,
  które właśnie się odsuwają), najbliższa ramka wygrywa; cała siatka z marginesem to jeden cel
  upuszczenia. Historia: pierwsza wersja liczyła miejsce od kafelka pod kursorem, więc rozsunięcie
  zmieniało miejsce, a to znowu rozsunięcie (migotanie); druga dawała pionową kreskę bez
  rozsuwania. Stan przeciągania (`DragState`) jest poza `Model`: zmiana przy każdym ruchu myszy
  przerysowywała całe okno (liczenie `PanelData`), stąd zacinanie. Po upuszczeniu kafelki zostają
  tak, jak upuszczone, do odczytu paska po ruchu (inaczej na ~0,1 s wracały i skakały); gdy ruch
  się nie uda albo to podgląd, wracają z animacją.
  Pod kursorem jedzie w zwykłym wyglądzie ikona z nazwą (`TileDragPreview`), w neonie sam kafelek na
  czarnym tle (`PanelDragPreview`, od 2026-12-26; podgląd bez przeciągania: `panel-shot … -shotDrag YES`).
  Biurko na inny monitor jedzie jak w Mission Control, Bezpośrednio, razem z oknami. Gdy było
  ostatnim biurkiem swojego monitora, macOS dokłada tam nowe, puste (monitor zawsze ma jedno), a po
  odłączeniu monitora jego biurka (poza pierwszym) zjeżdżają na laptopa: tak samo przy przeciąganiu
  w Mission Control. Próba „nowe biurko na docelowym + okna + zamknięcie starego” (`dropDesktop`,
  2026-12-14) dawała tę samą liczbę biurek, a na dwóch monitorach nie działała: Mission Control
  nie podawał „+” (`mc.spaces.add`) w 2 s; wycofana. Nadmiarowe puste biurka zamyka ✕.
- **Minimalizacja apki pełnoekranowej (–)** (2026-12-15): kafelek apki pełnoekranowej pod kursorem
  ma w rogu żółty przycisk minimalizacji. Okno wychodzi z pełnego ekranu i się minimalizuje
  (`minimizeWindow`, jak AltTab: AX ignoruje minimalizację w czasie animacji wyjścia, więc ustawiana
  do skutku, do 3 s); nic się nie zamyka. Okien na mapie biurka nie ruszamy (za mało miejsca na
  przycisk). Zamykanie zamiast minimalizacji odrzucone: jedyna droga dla jednego okna to naciśnięcie
  czerwonej kropki przez Dostępność, a `terminate()` zamyka całą apkę ze wszystkimi oknami.
  Nie w podglądzie innego układu; VoiceOver: akcja „Zminimalizuj okno: X”. Neon: pod kursorem koniec
  paska apki to segment z „–” (lustro ↗ na czerwonym pasku, `openSegment(minus:)`).
- **Przywróć wszystkie** (2026-12-15): więcej niż jedna czerwona apka (zamknięta albo zminimalizowana,
  `PanelData.redApps`, wszystkie monitory) → czerwony przycisk „↗ Przywróć wszystkie (N)” pod
  monitorami po prawej; w neonie czerwony pasek „↗ PRZYWRÓĆ / WSZYSTKIE · N” za ostatnim kafelkiem
  (`PanelRestoreAll`, `DragGrid.trailing`, nie do przeciągania). Robi to samo co „Przywróć z
  brakującymi”. Render: pole `notFullScreen` w pliku `-shotDemo` (bundle ID apek bez pełnego ekranu).
- **Zamykanie biurka (✕)** (2026-12-15): od razu przez SkyLight (`bridgedDestroySpace`, P13, 0,09 s),
  Mission Control tylko jako zapas, gdy biurko nie zniknie w 2 s.
- **Dodawanie biurka** (2026-12-15): też od razu przez SkyLight (`addDesktopsDirect`, P14, ~0,1 s):
  nowe biurko na końcu paska monitora; każde sprawdzane, nieudane usuwane. „+” w Mission Control
  tylko dla tego, czego Direct nie dodał (na dwóch monitorach Mission Control otwierał się na tym
  drugim, a pierwszy „+” dodawał biurko tam).
- **Monitory obok siebie albo jeden pod drugim** (2026-12-17): Ustawienia › Wygląd › „Monitory”
  (`monitorsStacked`, tylko zwykły wygląd). Obok siebie: siatka kafelków jak dotąd. Jeden pod
  drugim: każdy monitor to pas na całą szerokość z jednym rzędem kafelków (140 pt) przewijanym w
  bok, jak pasek Mission Control (`AdaptiveGrid(oneRow:)`). Kolejność z macOS: `ScreenInfo.y`
  (górna krawędź, w dół od góry głównego monitora; zapisywane od 2026-12-17), obok siebie po x,
  przy równym x od góry; jeden pod drugim od góry, przy równym y po x (`Model.displays`).
- **Okno przechodzi na bieżący zestaw** (2026-12-26): Ustawienia › Ogólne › „Przechodź na wykryte
  monitory” (`followMonitors`, domyślnie włączone, oba wyglądy). Gdy zmieniają się monitory, a okno
  pokazywało dotychczasowy bieżący zestaw, przechodzi na nowy (`follows`, `Model.refresh`, do 2 s).
  Wcześniej zostawało na starym, który był już tylko podglądem, i kafelków nie dało się przeciągać.
  Zestaw wybrany ręcznie zostaje. Nie zmienia przywracania (`autoRestore`).
- **„+” na końcu monitora** (2026-12-16): w układzie na ekranie (nie w podglądzie, macOS z biurkami
  przez SkyLight) ostatni kafelek każdego monitora to „Nowe biurko” (przerywana ramka; w neonie
  „+ BIURKO / NOWE”), jak „+” w Mission Control: `Model.addDesktop(on:)` → `addDesktops` (P14,
  zapasowo Mission Control; od macOS 27.3 zawsze Mission Control, także ✕, P16). `DragGrid.trailing` to lista: w neonie obok „Przywróć wszystkie”.
- **Biurka przy przywracaniu i ✕** (2026-12-14): brakujące biurko monitora najpierw bierze się z
  innego monitora: puste biurko ponad to, co zapis trzyma na tamtym monitorze, przejeżdża
  Bezpośrednio (`borrowDesktops`, bez Mission Control; monitor nigdy nie oddaje ostatniego).
  Dopiero brakujące dalej dodaje `addDesktops` (SkyLight, zapasowo „+”). Który „+” należy do którego monitora, nie
  wynika pewnie z ramki AX: na dwóch monitorach „+” dodawał biurko na złym, przy każdym
  przywróceniu od nowa (z jednego biurka zrobiło się pięć). Teraz każde naciśnięcie jest
  sprawdzane: biurko, które wyrosło na innym monitorze, od razu się zamyka i idzie następny „+”;
  nieudane dodawanie nie powtarza się dla tego zestawu do restartu apki (`desktopsAddFailed`).
  Zamykanie (`removeDesktopInMissionControl`, `AXRemoveDesktop`): tylko puste biurko i nie ostatnie
  monitora; pasek monitora to ten z tyloma miniaturkami, ile monitor ma przestrzeni (ramka tylko
  rozstrzyga remis; dalej niepewne = nic). Pusty kafelek biurka w układzie na ekranie ma ✕
  („Zamknij puste biurko”, `Model.closeDesktop`; od 2026-12-26 także w neonie:
  po najechaniu koniec belki, jak „–” na apce pełnoekranowej; warunki wspólne, `Model.closable`). Po upuszczeniu przestrzeń od razu
  staje tam metodą Bezpośrednio (`dropSpace` → `bridgedMoveSpace`, ~0,1 s, bez baneru), zawsze
  ta, niezależnie od ustawionej metody, bez zapasowych. Zapis się nie zmienia: kafelki i ▲
  pokazują różnicę, utrwala ją dopiero „Zapisz” (automatyczny zapis, gdy włączony, jak po ruchu w
  Mission Control). Miejsce na pasku liczy `dropIndex`: za najbliższym kafelkiem z lewej, którego
  przestrzeń stoi na tym monitorze, inaczej przed najbliższym z prawej (czerwone pomijane).
  Czerwonego kafelka (apka zamknięta / nie na pełnym ekranie) w układzie na ekranie nie da się
  chwycić: podpowiedź „Otwórz apkę, żeby ją przesunąć”. W podglądzie innego układu albo
  niepodłączonego zestawu chwycić się da, ale upuszczenie tylko pokazuje komunikat („Przesuwać
  można tylko układ, który jest na ekranie”, ~4 s, VoiceOver go czyta); tak samo bez macOS 26 i
  gdy ruch się nie uda. Neon pokazuje jeden monitor: kafelek nad zakładką innego monitora otwiera
  go, puszczony na zakładce staje na końcu jego paska. VoiceOver: akcje „Przesuń w lewo / w prawo”.
  Koniec przeciągania poza kafelkami łapie timer (przycisk myszy puszczony), bo SwiftUI go nie zgłasza.
- **Klawiatura w oknie** (od 2026-11-28, oba wyglądy, okno na wierzchu), dwa poziomy:
  - ↑ / ↓: poprzedni / następny układ na liście, po kolei przez wszystkie zestawy (zestawy bez
    układu pominięte); tylko podgląd, nic nie przestawia. ← / →: obwódka na monitorze (→ zaczyna
    od lewego, ← od prawego); w neonie pokazuje ten monitor.
  - Enter: wejście w apki obwiedzionego monitora (pierwsza zaznaczona), ← / → po kolei po apkach
    (kolejność paska), ↑ / ↓ nic. Enter na apce przechodzi do jej przestrzeni, jak podwójny klik,
    ale tylko w układzie na ekranie; inaczej czerwona obwódka i podpis („Ten układ nie jest na
    ekranie”, „Ten zestaw monitorów nie jest podłączony”, „Nie otwarte”, „Brak biurka”; w neonie
    w wierszu nad kafelkami).
  - Esc: z apki do monitora, z monitora bez obwódki. Na końcach list strzałki stoją.
  - Nie działa przy wpisywaniu nazwy, w okienku nowego układu, usuwania i w ustawieniach neon.
    Klik myszą w kafelek albo w inny układ zdejmuje zaznaczenie z klawiatury.
  - **Ścieżka w numerach** (jak pasek ścieżki w Finderze): zestaw / układ / monitor od lewej /
    przestrzeń, np. `2 > 1 > 2 > 3`, tak głęboko, jak sięga zaznaczenie (bez obwódki: `2 > 1`).
    Ostatni numer czerwony, gdy Enter nie mógł przejść. Zwykły wygląd: pasek na dole okna (`PathText`);
    neon: w wierszu tytułu nad szyną zestawów, `02 > 01 > 02 > 03` z kursorem (`PanelPath`).
    Liczy `Model.pathNumbers()`.
  - Kod: lokalny monitor klawiszy w `Model.init`, `Model.key(_:)`, stan `kbMonitor`, `kbTile`,
    `kbNote`; render: `panel-shot … -shotKeys "2,1,Nie otwarte"`.
- **Pasek menu:** sekcja „Układy” z numerami i skrótami; klik przywraca układ.
- **Skróty układów** (Ustawienia → Skróty): same modyfikatory (np. ⌃⌥) + cyfra 1–9 = pozycja
  układu na liście podłączonego zestawu. Cyfra bez układu daje sygnał. Tryb: „tylko przestawia
  przestrzenie” (domyślnie) albo „przywraca z brakującymi apkami”. Same ⌘ ostrzega (⌘1–9 to karty
  w przeglądarkach). Zapis: `hotkeyLayouts` w ustawieniach (`"modyfikatory etykieta"`), cyfry
  rejestrowane jako skróty 101–109.
- **Komunikat:** każde przywrócenie pokazuje okienko „Zmieniono układ na „…”” (przy przełączeniu)
  albo „Przywrócono układ „…””, z dopiskiem „otwieram brakujące apki”, gdy otwiera apki. Widoczne
  przez całe układanie, co najmniej 0,3 s, potem znika w 0,2 s. Wygląd: zwykły, czerwony
  (ostrzeżenie „nie ruszaj myszy”) albo neonowy (RV-C) przy wyglądzie Neon. Test bez układania:
  `open ~/Applications/SpaceDock.app --args -bannerTest warn` (apka musi być wcześniej zamknięta).
  Po przywróceniu (1 s, przy otwieraniu apek 3 s) apka porównuje ekran z układem: gdy przestrzenie
  układu są nie na miejscu, brakuje ich albo nie są na pełnym ekranie, pokazuje na 2,5 s
  „Nie wszystko się ułożyło · Różnice: N” (pomarańczowy, w Neon czerwony 偏差). Apki spoza układu
  się nie liczą. Test: `-bannerTest result`.
- **Apki spoza układu** (Ustawienia → Przywracanie): „Zostaw” (domyślnie) albo „Schowaj”: po każdym
  przywróceniu apki pełnoekranowe spoza wybranego układu wychodzą z pełnego ekranu i są
  minimalizowane. Apek SpaceDock nigdy nie zamyka.
- **Wygląd Neon:** ustawienia nie siedzą w szynie, tylko w neonowym okienku nad panelem
  (przycisk w szynie, na czerwono z migającym „!”, gdy brak uprawnienia). Okienko to konsola
  (design C, 2026-12-09): pasek ze ścieżką `SPACEDOCK://設定 / 0N SEKCJA`, po lewej te same 5 sekcji
  co w zwykłych ustawieniach i SYS.LOG (automat, uprawnienie, wersja), wiersze z wartościami
  `[■AUTO]`, skrótami `<⌃⌘S>` (nagrywane w samym okienku), przyciskami `{POKAŻ ↵}` i opisem po `//`.
  Klawisze: ↑↓ sekcja, ⇥/⇧⇥ wiersz, ←→ wartość, Return akcja wiersza, Esc zamyka. Sekcja to wspólne
  `settingsTab`, więc zmiana wyglądu zostaje na tej samej sekcji. ⌘, i „Ustawienia…” w menu
  otwierają ustawienia aktualnego wyglądu. Zdjęcie: `panel-shot <plik> 1100 700 -shotSettings YES
  -settingsTab restore`.
- **Test na kopii zapisów:** `--args -setsFile /ścieżka/kopia.json` (apka pisze tylko do kopii).
- **Przewodnik** (od 2026-12-08, `Sources/Guide.swift`, projekt i teksty: `docs/przewodnik.md`):
  - dymki `NSPopover` ze strzałką przy prawdziwych elementach okna i Ustawień, po jednym;
  - 10 kroków, „Pomiń przewodnik” (Esc) na każdym, Wstecz i Dalej (Return), na końcu Ko-fi;
  - pokazuje się sam raz, przy pierwszym uruchomieniu bez zapisów (`guideShown`); po aktualizacji
    się nie pokazuje;
  - ponownie: menu w pasku i menu Pomoc („Jak używać SpaceDock…”), Ustawienia → O aplikacji;
  - na czas przewodnika wygląd zwykły, neon wraca po nim.
  - Test: `--args -guideStep N` pokazuje krok N. `--args -guideShot <folder>` przechodzi wszystkie
    kroki, zapisuje `step-N.png` (okno z dymkiem, własne okna apki, bez uprawnienia do nagrywania
    ekranu) i zamyka apkę. Z `-AppleLanguages "(es)"` w innym języku.
- **Co nowego** (od 2026-12-15, `Sources/WhatsNew.swift`, wzór z notatki „Jak tworzyć aplikację na Maca”):
  - systemowy dymek `NSPopover` przy ikonie w pasku (gdy jej nie widać: przy tytule okna), jeden dla
    obu wyglądów: „Nowe w SpaceDock X”, „Zaktualizowano z Y”, 2–4 nowości, „Pokaż” i „OK” (Return);
  - raz, przy pierwszym uruchomieniu wersji, która ma wpis w `WhatsNew.entries` (`lastVersion` w
    UserDefaults). Bez `lastVersion` (aktualizacja sprzed 0.6.0) pokazuje się, gdy jest `guideShown`
    albo zapisy; nowa instalacja dostaje przewodnik, nie „Co nowego”. Wersja bez wpisu (np. lokalna
    0.1) nie ma dymka;
  - „Pokaż”: dymki przewodnika tylko przy nowych miejscach (`GuideAnchor.monitors`, `.minimized`;
    brak miejsca = krok pominięty), na ich czas wygląd zwykły, jak w przewodniku;
  - ponownie: menu w pasku i menu Pomoc („Co nowego w X…”), Ustawienia → O aplikacji i konsola neon
    („Pokaż nowości”), tylko gdy bieżąca wersja ma wpis;
  - render: `SPACEDOCK_OUT=<folder> SPACEDOCK_VERSION=0.6.0 tools/make-app.sh`, potem
    `<folder>/SpaceDock.app/Contents/MacOS/spaces-layout whatsnew-shot <plik.png> [-whatsNewFrom 0.5.0]
    [-shotDark YES] [-AppleLanguages "(es)"]` (nic nie zapisuje w UserDefaults). Nie uruchamiaj takiej
    kopii jako apki: ma ten sam bundle id, więc zapisałaby `lastVersion` i prawdziwa aktualizacja by
    już dymka nie pokazała.
- **Okno wsparcia** (od 2026-12-22, `Sources/SupportWindow.swift`, ta sama notatka, rozdział 14): Ko-fi,
  gwiazdka na GitHubie, „Gotowe” (też Return, Esc i czerwony przycisk).
  - raz, przy pierwszym uruchomieniu po każdej aktualizacji (`WhatsNew.updated`: `lastVersion` starsza
    od bieżącej), nigdy po nowej instalacji ani po uruchomieniu starszej kopii;
  - gdy wersja ma „Co nowego”, dopiero po zamknięciu dymka, a po „Pokaż” na końcu jego kroków;
  - render: `<folder>/SpaceDock.app/Contents/MacOS/spaces-layout support-shot <plik.png>
    [-shotDark YES] [-AppleLanguages "(es)"]`.
- **Po przeglądzie designu (2026-12-10):**
  - okno główne zostaje z własnym wierszem tytułu (systemowy pasek z przyciskami na pasku narzędzi
    był wypróbowany i wycofany); Zapisz / Przywróć / Przywróć z brakującymi schodzą pod tytuł układu,
    gdy okno jest za wąskie (`ViewThatFits`);
  - zapis bez pytania „Nadpisać…?”: poprzedni zapis wraca przez ⌘Z („Zapis układu”); bez okna na
    ekranie krótki napis „Zapisano „…””;
  - baner przywracania liczy kroki („n z N” i pasek przy pełnym ekranie, „Krok n” przy przeciąganiu;
    `restoreStep` w `main.swift`);
  - zmiana języka pyta „Uruchomić SpaceDock ponownie?” (Później = nowy język od następnego startu);
  - usuwanie układu: Return = Anuluj;
  - kolory stanu w jasnym trybie ciemniejsze dla kontrastu (`Color.ok/warn/bad/new/moved`);
  - VoiceOver: ogłasza strzałki, kroki przewodnika i sekcje konsoli neon, akcje na kafelkach;
  - neon: taśmy banera i napis na kafelku chodzą w Core Animation, panel zasłonięty pauzuje
    animacje bez przebudowy (`panelPaused`).

Testy z uprawnieniem apki: `tools/run-in-app.sh <komenda>` (np. `restore-drag`, `mcbars`, `mcmove`).
Języki: polski (tekst w kodzie jest kluczem), angielski, hiszpański, chiński uproszczony, w
`Localization/<język>.lproj` (`Localizable.strings` + `.stringsdict` z odmianą „N przestrzeni”).
Apka idzie za językiem systemu; inny tylko dla niej: Ustawienia → Ogólne → Język i region → Aplikacje.
Nowy napis w UI = nowy klucz we wszystkich trzech `Localizable.strings`. Log zostaje po polsku. Ogon logu
w neon w innym języku pokazuje przetłumaczone odpowiedniki znanych wierszy (reszta pominięta).
README też jest w czterech językach (`README.md`, `README.pl.md`, `README.es.md`,
`README.zh-Hans.md`, linki na górze) i utrzymujemy je sami: zmiana w jednym = ta sama zmiana w
pozostałych trzech, w tym samym commicie. Nazwy przycisków i ustawień jak w `Localizable.strings`
danego języka, nazwy z Ustawień systemowych jak w macOS w tym języku. Zrzuty i animacja wspólne
(angielskie).

### Lokalny certyfikat (raz)
Uprawnienie Dostępność jest przypięte do podpisu apki. Przy podpisie ad-hoc każda przebudowa je
kasuje, a z własnym certyfikatem zostaje.
1. Otwórz Pęk kluczy: `open "/System/Library/CoreServices/Applications/Keychain Access.app"`.
2. Menu Pęk kluczy → Asystent certyfikatów → Utwórz certyfikat…
3. Nazwa `SpaceDock` (do 2026-11-19 był `Spaces Layout Dev`), typ tożsamości „Główny samopodpisany”, typ certyfikatu
   „Podpisywanie kodu”, Utwórz.
4. `tools/make-app.sh`. Przy pierwszym podpisie macOS pyta o dostęp `codesign` do klucza: „Zawsze pozwalaj”.
5. W apce „Nadaj uprawnienie…” i włącz SpaceDock na liście, która się otworzy. Ręcznie:
   `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`.
   Jeśli przełącznik jest włączony, a apka dalej nie ma zgody (stary wpis po innym podpisie):
   `tccutil reset Accessibility io.github.wiciow.spacedock`, potem znowu „Nadaj uprawnienie…”.
6. Kopia zapasowa (raz): Moje certyfikaty → prawy klik `SpaceDock` → Eksportuj → `.p12` z hasłem,
   do menedżera haseł. Tym certyfikatem są podpisane wydania: bez kopii utrata Maca = nowy
   certyfikat = każdy użytkownik nadaje zgodę od nowa.

**Stary certyfikat `Spaces Layout Dev`** (sprzed 2026-11-19) nic już nie podpisuje. Usunąć go
dopiero, gdy apka podpisana `SpaceDock` działa i ma zgodę Dostępność (usunięcie jest
nieodwracalne, chyba że wcześniej go wyeksportujesz):
1. Pęk kluczy → Moje certyfikaty → prawy klik `Spaces Layout Dev` → Usuń (usuwa certyfikat
   razem z kluczem prywatnym).
2. Stare wpisy na liście Dostępność (SpaceShips / Spaces Layout, identyfikator sprzed zmiany):
   zaznaczyć wpis i kliknąć „−” pod listą. `tccutil reset Accessibility local.spaces-layout`
   nie działa, gdy apki z tym identyfikatorem już nie ma (błąd -10814).

Uprawnienie dostaje każdy program z identyfikatorem `io.github.wiciow.spacedock` podpisany tym
certyfikatem, więc klucz prywatny certyfikatu zostaje tylko w Twoim pęku kluczy.

### Aktualizacje (Sparkle)

Apka po starcie, potem raz dziennie (i z menu „Sprawdź aktualizacje…”) czyta
`https://github.com/WicioW/SpaceDock/releases/latest/download/appcast.xml`, czyli `appcast.xml`
z najnowszego wydania. Wyższy `sparkle:version` niż własny `CFBundleVersion` = okno „Dostępna jest
nowa wersja”. Sparkle sprawdza podpis EdDSA pliku i podpis kodu, podmienia apkę i uruchamia ją
od nowa; zgoda Dostępność zostaje (ten sam certyfikat), Gatekeeper nie pyta (brak kwarantanny).
Sprawdzone lokalnie 2026-11-22: 0.1.0 → 0.1.1 z `localhost`; 2026-12-22 klik w baner:
0.5.0 → 0.6.0 na kopii z osobnym bundle id i testowym kluczem.

Znaleziona wersja zostaje w `updateAvailable` (UserDefaults, `UpdateNotice` w `Sources/Updates.swift`).
Dopóki jest nowsza od uruchomionej, ikona na pasku menu jest niebieska, a w menu zamiast
„Sprawdź aktualizacje…” (na dole, nad numerem wersji) stoi na samej górze niebieski baner
„Dostępna aktualizacja / Wersja X / Zainstaluj” (`UpdateBanner`), żeby tłumaczył niebieską ikonę.
- Klik w baner instaluje od razu (`Updates.install`): `UpdateDriver`, podklasa
  `SPUStandardUserDriver`, odpowiada „instaluj” zamiast pokazać okno wersji i „Instaluj i uruchom
  ponownie”; zostaje samo okno postępu Sparkle, a baner pokazuje „Aktualizowanie…”. Zgoda działa
  przez jeden cykl (`didFinishUpdateCycleFor` ją kasuje), więc automatyczne sprawdzenie dalej pyta.
  Gdy okno Sparkle jest już otwarte, klik wysuwa je na wierzch i instaluje się z niego.
- Menu SwiftUI nie rysuje własnych widoków: baner trafia do `NSMenuItem`, który SwiftUI robi dla
  wiersza, rozpoznanego po tytule (`UpdateBanner.watchMenus`). Gdyby macOS to zmienił, zostaje
  zwykły wiersz tekstu z tą samą akcją.

**Po aktualizacji macOS** (od 2027-01-01, `Sources/SystemUpdate.swift`, te same zasady co w Multiverse):
apka pamięta wersję systemu (`lastMacOS`). Gdy system jest nowszy niż ten, pod którym działała ta wersja
SpaceDock, a automatyczne sprawdzenie znajdzie nowsze wydanie, zamiast okna Sparkle otwiera się „Zaktualizuj
SpaceDock dla macOS X” (Nie teraz / Zainstaluj), raz na wydanie. Przez tydzień po zmianie systemu sprawdza co
godzinę, dopóki nic nie znajdzie. Nie ma pliku zgodności w sieci ani nowego połączenia.
- Render: `… system-update-shot <plik.png>` (argumenty jak `support-shot`). Na żywo: `-lastMacOS 27.2`, gdy jest
  nowsze wydanie.
- Sprawdzone 2027-01-01 na kopii z osobnym bundle id: „Nie teraz” (jedno okno, zostaje niebieski baner) i
  „Zainstaluj” (podmiana i ponowne uruchomienie).
- Gdy przyszły macOS usunie prywatne wywołanie SkyLight, apka działa dalej bez listy przestrzeni (dawniej
  padała przy starcie), więc może się zaktualizować; pusty odczyt nigdy nie nadpisuje zapisu.

Menu w pasku: każdy wiersz ma ikonę, więc tekst zaczyna się w
jednej kolumnie; numer układu jest ikoną (①), jego skrót w prawej kolumnie menu (`keyboardShortcut`), tak samo skróty Zapisz, Przywróć i Przywróć z
brakującymi z Ustawień (`Hotkeys.shortcut`; klawisze F bez podpisu w menu, skrót i tak działa),
„Przywracaj” i „Zapisuj” to przyciski z kwadracikiem w kolumnie ikon (pusty albo z ✓). Kasuje ją sprawdzenie bez wyniku i „Pomiń
tę wersję”; po instalacji przestaje być nowsza. Podgląd bez aktualizacji:
`open ~/Applications/SpaceDock.app --args -updateAvailable 9.9`.

- **Klucz EdDSA** (raz, 2026-11-22): narzędzia Sparkle 2.10.1 w `.build/sparkle-tools`
  (`Sparkle-2.10.1.tar.xz` z wydania sparkle-project/Sparkle, rozpakowany).
  `generate_keys --account spacedock` zapisuje klucz prywatny w pęku kluczy, publiczny idzie do
  `assets/sparkle-public-key.txt` (w repo, `make-app.sh` wpisuje go jako `SUPublicEDKey`).
  Kopia: `generate_keys --account spacedock -x <plik>` do menedżera haseł. Utrata klucza =
  użytkownicy nie dostaną już żadnej aktualizacji (muszą pobrać nową wersję ręcznie).
- **DMG:** `tools/make-dmg.sh` (wołany przez `release.sh`): tło z wahadłowcem i instrukcją
  pierwszego otwarcia (`dmg-background`, `Sources/DMGBackground.swift`), układ okna zapisuje
  Finder przez AppleScript (raz zgoda: Prywatność i ochrona → Automatyzacja → Terminal → Finder).
  Kto ma włączone pokazywanie ukrytych plików, widzi folder `.background` poza oknem i pasek
  przewijania; zwykły użytkownik nie.
- **Wydanie:** `tools/release.sh <wersja> [--publish]`. Wersja zawsze wyższa niż poprzednia i
  nigdy użyta drugi raz. Skrypt podpisuje zip (`sign_update`) i pisze `dist/appcast.xml` z jedną
  pozycją (najnowszą); `--publish` dołącza go do wydania i aktualizuje cask w tapie Homebrew
  (`tools/update-cask.sh`, suma SHA-256 brana z opublikowanego wydania). Kroki: docs/release.md.
- **Test lokalny:** `tools/release.sh <wersja>` (bez `--publish`: podpis, notaryzacja, `dist/`),
  potem `tools/test-update.sh <stary tag> [stara wersja]`. Skrypt buduje starą wersję z kanałem na
  `localhost`, odkłada zainstalowaną apkę na bok (ścieżkę wypisuje), podaje zip z `dist/` jako
  aktualizację i czeka (Ctrl-C kończy). W apce „Sprawdź aktualizacje…”. Dwa przypadki:
  `v0.4.3` (stary certyfikat → Developer ID: apka sama usuwa stary wpis Dostępność, uprawnienie
  nadaje się od nowa) i `HEAD 0.4.3` (Developer ID → Developer ID: uprawnienie zostaje).
  Po teście w `~/Applications` jest apka z `dist/` (prawdziwy adres kanału).

## Plan budowy

1. ✅ **Automat w CLI (`watch`)**, przetestowany z kablem (T33): wykrycie zmiany monitorów (lista ekranów sprawdzana co 1 s, T32),
   odczekanie, aż macOS skończy mieszać, `restore-drag` / zapasowo `restore`; tryb automatycznego zapisu
   z zabezpieczeniami. Wirtualna mysz bez hasła: na start reguła `sudoers` dla jednego programu.
2. 🔬 **Drugi monitor (P6):** profile z wieloma monitorami działają. Mission Control przyjmuje mysz
   tylko na monitorze, z którego go otwarto (T35), więc przestrzeń na złym monitorze idzie pełnym
   ekranem, a kolejność przeciąganiem w osobnej sesji Mission Control na każdy monitor. Czeka na
   test z kablem.
3. 🔬 **Apka SwiftUI:** okno + ikonka w pasku menu, logika z kroków 1–2 bez zmian, własne uprawnienie
   Dostępność (podpisana apka, stała tożsamość). Pierwsza wersja (`tools/make-app.sh`, `Sources/App.swift`):
   lista zestawów, monitory od lewej do prawej z ikonami przestrzeni, „Zapisz obecny układ”,
   „Przywróć” (tylko z uprawnieniem Dostępność), „Usuń zapis” w menu kontekstowym, ikonka w pasku menu.
   Nazwy i pozycje monitorów pamiętane w `screens.json`. Automat, tryb zapisu, log i start przy
   logowaniu w apce; podpis lokalnym certyfikatem. Czeka na test z kablem.
4. **Edycja przeciąganiem w oknie** (zapisany układ), zmiana nazw zestawów.
5. **Pomocnik systemowy** zamiast `sudoers` (SMAppService / LaunchDaemon) dla wirtualnej myszy.
6. **Drobne:** Split View w `list`/`restore`.

## Strona (GitHub Pages, od 2026-11-28)

`https://wiciow.github.io/SpaceDock/`, po angielsku, jasny i ciemny motyw według systemu. Źródło:
`site/index.html` i `site/404.html` (jeden plik HTML, czysty CSS, font Geist, ikony Phosphor);
obrazki nie mają własnych kopii, `tools/site/build.sh <folder>` składa stronę z `site/`,
`docs/readme/` (GIF, zrzuty) i ikony apki. Wdraża ją `.github/workflows/pages.yml` (GitHub Actions)
przy każdym pushu do `main`, który dotyka tych plików; źródło Pages w ustawieniach repo to
„GitHub Actions”, nie folder, więc reszta `docs/` (notatki po polsku) nie trafia na stronę.
Przycisk Download prowadzi na stały link `…/releases/latest/download/SpaceDock.dmg`:
`tools/release.sh` dokłada do każdego wydania kopię DMG o tej nazwie i opis wydania z instrukcją
instalacji (`--notes` + `--generate-notes`). Obrazek podglądu linków (og:image, Social preview na GitHubie): `docs/readme/social.png`, 1280 × 640, robi go `tools/readme/shots.sh` (`social.swift`); na GitHubie wgrywa się go ręcznie (Settings → General → Social preview). Podgląd lokalny: `tools/site/build.sh <tmp>/SpaceDock`
i `python3 -m http.server --directory <tmp>`, adres `http://localhost:<port>/SpaceDock/`.

## VoiceOver (od 2026-11-28)

Przyciski z samą ikoną mają etykiety (zębatka „Ustawienia”, ⋯ „Zmień nazwę albo usuń”, ↗ na
czerwonym kafelku „Otwórz apkę”, w neonie ✕ „Zamknij”); ikony obok tekstu są ukryte. Kafelek
zwykłego wyglądu to jeden element: „3. Pages, Quarterly report, Przestawione z 4”, a jego akcja
(VO-Spacja) przechodzi do tej przestrzeni, jak podwójny klik. Komunikaty na ekranie („Układam
przestrzenie…”, „Zmieniono układ na …”, „Nie wszystko się ułożyło”) siedzą w oknie bez fokusu,
więc `Overlay.announce` mówi je przez `NSAccessibility` (`announcementRequested`), raz na tekst.
Ikona w pasku menu ma etykietę „SpaceDock”.

## Okna na zwykłych biurkach (od 2026-11-29, macOS 26+)

Zapis biurka (`Entry.windows`, `layout-sets.json`) ma listę jego zwykłych okien od przodu: apka,
tytuł, numer okna i ramka jako proporcja całego ekranu monitora (lewa połowa zostaje lewą połową przy innej
rozdzielczości; nie obszaru bez paska menu i Docka, bo macOS podaje go inaczej przy apce
pełnoekranowej i okna „skakały” przy zmianie przestrzeni). Liczą się okna zwykłych apek, widoczne, co
najmniej 100 × 60, leżące na dokładnie jednym biurku (zminimalizowane są na żadnym, okna „na
wszystkich biurkach” na kilku); bez apek z paska menu i bez SpaceDock (`liveDesktopWindows`).
Stare zapisy nie mają listy i działają jak dawniej.

Które biurko na pasku jest którym z zapisu (`matchSpaces`, to samo dla kafelków i przywracania):
to, na którym stoi okno z zapisu (numer i apka), potem to, na którym stoi najwięcej apek z zapisu
(od 2026-12-26: apka uruchomiona ponownie ma nowe numery okien), a gdy nic nie pasuje, pierwsze
wolne. Biurka spoza zapisu przywracanie stawia na końcu paska, tam gdzie dodaje je „+”. Te dwie
reguły idą w parze: przy „pierwsze wolne” i nadmiarowych na początku każde przywrócenie przestawiało
biurka. Do 2026-12-26 było odwrotnie (ostatnie wolne, nadmiarowe na początek): biurko dodane przez
„+” uchodziło za zapisane Biurko 1, stare za „Nie zapisane”, a „Przywróć” przenosiło puste na początek.

Przywracanie (`restoreDesktopWindows`, po ułożeniu przestrzeni, każdą metodą): dopasowanie jak dla
pełnego ekranu (numer okna, potem apka + tytuł, potem apka; tytuły szukane tylko, gdy numer nie
pasuje), k-te zapisane biurko monitora = k-te z biurek z zapisu na pasku (`desktopTargets`; przy
za małej liczbie biurek ostatnie; zanim do tego dojdzie, brakujące biurka dodaje `addDesktops`:
SkyLight (P14), zapasowo Mission Control z „+” paska monitora naciskanym przez Dostępność, test
`mcadd`), przeniesienie `SLSBridgedMoveWindowsToManagedSpaceOperation`
(P10, ~80 ms, bez SIP; od macOS 27.3 tylko cała apka naraz, `SLSProcessAssignToSpace`, P16: gdy
wszystkie jej okna mają stać na tym samym biurku, żadne nie jest na pełnym ekranie, nie ma Split
View i apka nie jest przypisana do biurka w Docku; inaczej okna zostają i widać różnicę), potem pozycja i rozmiar przez Dostępność (pozycja, rozmiar, pozycja),
potem kolejność nakładania (`AXRaise`, tylko na widocznych biurkach). Okna z zapisu, które są
zminimalizowane, najpierw się rozwijają (po ↗ na czerwonym kafelku tylko okna tej jednej apki,
2026-12-15): na macOS 27 zminimalizowane okno dalej należy do swojego
biurka i ma ostatnią ramkę na liście okien; odróżnia je `SLSWindowIsOrderedIn` (bez Dostępności,
zapis i odczyt co 0,5 s je pomijają), a Dostępność jest potrzebna tylko dla okien do rozwinięcia
albo przestawienia. Tak samo wyglądają okna apki ukrytej (⌘H): taka apka jest odkrywana w całości
(`unhide`), bez szukania okna przez Dostępność (ukryta apka nie podaje okien, a przeszukiwanie jej
elementów trwało ~2 s). Stany okien w oknie apki czyta osobny odczyt co 0,5 s, gdy okno apki
widać, a co 2 s, gdy nie (sama lista okien i SkyLight, bez Dostępności; apki zwykłe zapamiętane
na 30 s, bo `activationPolicy` pyta LaunchServices przez XPC: ~0,8% CPU zamiast ~4%). Stan
zmienia się dopiero, gdy dwa kolejne odczyty się zgadzają (zmianę widać po ~0,5–1 s): w trakcie
animacji przestrzeni macOS podaje okna przesunięte w bok. Gdy biurka przesuwasz trzema palcami,
odczyt czeka do 0,5 s po końcu gestu (`DockSwipe`, nasłuch gestu Docka tylko do odczytu, P15 w
docs/experiments.md): palce trzymane w połowie stoją w miejscu, więc dwa zgodne odczyty nie
wystarczały i migało żółte „Okna nie na miejscu”. Okna spoza zapisu zostają. Od 2026-12-14
odczyt bierze też okna zminimalizowane i ukrytych apek (oznaczone, `minimized: .include`;
`isOrderedIn` i tak był czytany dla każdego okna): na mapie biurka siedzą w pasku Docka na dole
mapy, za kreską, małe prostokąty (do 3, dalej „+N”; w neonie z numerami jak w legendzie), pod
kafelkiem „zminimalizowane: N”, i nie liczą się jako różnica (wcześniej były czerwonym „brak”).
Pierwsza wersja rysowała je przerywane w ostatnim miejscu i zasłaniały otwarte okna (wariant A z
trzech: pasek Docka; B rząd miniaturek pod mapą, C plakietka z licznikiem). Biurko z samymi zminimalizowanymi oknami wyglądało na puste i miało ✕.
Biurko spoza zapisu też pokazuje swoje okna (wcześniej mapę miały tylko biurka z zapisu).
Ustawienie „Okna na biurkach” (`restoreWindows`, domyślnie włączone), wyłączone bez macOS 26.

W oknie: kafelek biurka to miniatura ułożenia okien z ikonami (do 4, z przodu), liczba okien i
rozwijana lista (`openDesktops`), gdy okien jest więcej niż 4 albo któreś odbiega od zapisu
(`PanelTile.hasWindowList`); w liście stan słowami pod nazwą okna: „Na biurku 1”
(gdzie stoi teraz), „Z biurka 1” (gość: gdzie jest zapisany), pod spodem monitor w osobnej linii,
tylko gdy inny niż kafelka (długa nazwa ucięta w środku, numer biurka zostaje cały w każdym
języku; po hiszpańsku jeden wiersz z monitorem się ucinał), „Przesunięte”, „Brak okna”, „Nie zapisane”. Przesunięte okno stoi w miniaturze tam, gdzie
jest teraz (`WindowTile.now`), a miejsce z zapisu to przerywana ramka nad oknami (oba wyglądy). W neonie (projekt WH, 2026-11-30) plakietka biurka
zamiast „BIURKO” ma nazwy apek od przodu (ta sama apka zliczona „FINDER ×3”, ile całych nazw się
zmieści, reszta „+N”, `PanelNames`), w kolorze najgorszego stanu okien (zielony zgodne, żółty
różnice, czerwony brak okna); pod nią „Biurko N” i liczba okien ze znakiem najgorszego stanu
(移 przesunięte, 他 na innym biurku, 新 spoza zapisu, 客 z innego biurka, 欠 brak); puste biurko
„PUSTE”, przygaszone. Najechanie albo wybór strzałkami pokazuje nad siatką plan ekranu z
ponumerowanymi oknami i legendą (`PanelWindowPlan`, do 8 okien, położenie z `PanelTileBounds`,
nad kafelkiem albo wyrównany do prawej, gdy się nie mieści); przy znaku drugie biurko
(`WindowTile.other`): „他→01” gdzie okno stoi teraz, „客←01” skąd jest gość, „→02·01” na monitorze
02. Kafelek wybrany strzałkami ma białą obwódkę (klik i mysz: kolor stanu). Stany okien
(odczyt bez Dostępności, `Model.liveWindows`): zgodne; na innym biurku / monitorze albo
ponad 5 % ekranu od zapisanej ramki (żółte, liczy się do „inny niż zapis”); brak (czerwone,
przerywane, też się liczy); nowe spoza zapisu (niebieskie, nie liczy się). Podwójny klik w kafelek biurka przechodzi tam od razu: biurko z oknami przez aktywację okna z
przodu, puste przez małe przezroczyste okienko SpaceDock przeniesione na nie na czas pobytu
(`jumpThroughHelperWindow`, P11); Ctrl+strzałka tylko w razie niepowodzenia. Na dwóch monitorach
(2026-12-15): okienko powstaje na monitorze biurka (na innym skok nie wychodził), apka nie
przechodzi wtedy w tryb samej ikony (`.accessory` oddawało fokus i ostatnia apka zabierała ekran),
a obserwator zmian biurka startuje dopiero po wylądowaniu. Testy:
`spaces-layout list` (okna pod biurkami), `winmove`, `restore-windows`, `spgo`; render `panel-shot …
-shotOpenDesktop "<monitor>#<kafelek>,…"`, okna demo w `tools/readme/demo-sets.json` („Work”);
okna w innych stanach: pole `windows` w pliku `-shotDemo` (`[{"window": 2202, "frame":
[[x, y], [w, h]]}, {"window": 2204, "gone": true}, {"window": 2205, "display": "<uuid>", "desk": 1}]`,
nowe okno też z `app` i `bundleID`).
