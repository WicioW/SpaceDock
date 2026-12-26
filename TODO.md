# TODO: pomysły

Otwarte sprawy. Plan wydania jest w [docs/distribution.md](docs/distribution.md). Luźne pomysły bez decyzji: [docs/improvements.md](docs/improvements.md).

## Tłumaczenia README (2026-11-27)

- ✅ (2026-12-13) Całe README po polsku, hiszpańsku i chińsku: `README.pl.md`, `README.es.md`,
  `README.zh-Hans.md`, linki między językami na górze każdego. Utrzymujemy je sami: zasada w
  docs/app.md (sekcja o językach). Zrzuty i animacja zostają angielskie.

## Automatyczne przełączanie układów (2026-11-27) — pomysł

Na razie tylko pomysł, bez decyzji o kształcie; szczegóły w
[docs/improvements.md](docs/improvements.md). Wrócić po pewnym czasie z ręcznym przełączaniem i
skrótami, jeśli go brakuje: pora dnia / dzień tygodnia albo uruchomione apki wybierają układ.

## Promocja: SEO, strona, katalogi, kontakty (2026-11-28)

Powtórzyć to, co zrobiliśmy w InvertedCursor. Na razie tylko plan: nic nie publikować ani nie
wysyłać bez decyzji. Research (pisany pod InvertedCursor, poza gitem):
`~/IdeaProjects/inverted-cursor/research/` — `1-reddit-and-forums.md`,
`2-launch-sites-and-directories.md`, `3-youtube-and-creators.md` (ok. 100 twórców z publicznymi
kontaktami), `4-seo.md`, `5-writing-venues-and-hacker-news.md`. Listy miejsc, reguł i kontaktów są
wspólne dla darmowych apek na Maca; słowa kluczowe, konkurencję i wątki zbadać osobno dla
SpaceDock. Reguł Reddita nikt nie otworzył u źródła: przed każdym postem sprawdzić je ręcznie.

**Stan (2026-11-28):** opis repo jest („Saves the order of macOS Spaces per monitor set…”), brak
tematów i strony (`homepageUrl` pusty), 0 gwiazdek, repo od 2026-11-22. Ikona w pasku menu ma
`accessibilityLabel("SpaceDock")` (App.swift, `MenuBarExtra`); Ko-fi i `FUNDING.yml` są.

**Zadania** (w kolejności opłacalności):
- ✅ (a) (2026-11-28: opis 298 znaków, 20 tematów, adres strony) GitHub „About”: opis do 350 znaków z frazami, których ludzie szukają, + do 20 tematów
  (`gh repo edit --description … --add-topic …`). Wyszukiwarka GitHuba szuka tylko po nazwie,
  opisie i tematach.
- ✅ (b) (2026-11-28, `research/1-seo.md`, poza gitem) Research dla SpaceDock jak `4-seo.md`: słowa kluczowe (słowa użytkowników z wątków, nie
  nasze), konkurencja, istniejące wątki z pytaniami.
- ✅ (c) (2026-11-28: pierwszy akapit, FAQ jako zapytania, alt, title i meta strony; tabela porównania czeka na decyzję) README pod te frazy: tabela „Compared with other tools” (narzędzie, co robi, czy robi to co
  SpaceDock; wcześniej odpuszczone „Similar apps” — wrócić po researchu), pytania FAQ jak zapytania
  („How do I … on a Mac?”), alt obrazków ze słowami kluczowymi.
- ✅ (d) (2026-11-28) `tools/release.sh`: opis wydania z instrukcją instalacji (`--notes` + `--generate-notes`)
  zamiast samego „Full Changelog”; w każdym wydaniu dodatkowo `SpaceDock.dmg` o stałej nazwie,
  czyli stały link `…/releases/latest/download/SpaceDock.dmg` do README, strony i postów.
- ✅ (e) (2026-11-28, zrobione inaczej: `site/` + GitHub Actions, nie folder `docs/`; opis w
  docs/app.md, „Strona”; og:image = social.png z (f)) Strona GitHub Pages z `docs/` (`index.html`, `404.html`, `.nojekyll`, ikona): title, meta
  description, og:image, canonical, JSON-LD SoftwareApplication (bez wymyślonych ocen), FAQ w
  zwykłym HTML, tabela porównania, przycisk Download na stały link. Włączenie:
  `gh api -X POST repos/WicioW/SpaceDock/pages -f "source[branch]=main" -f "source[path]=/docs"`,
  potem `gh repo edit --homepage <adres>`. Wzór: `inverted-cursor/docs/index.html`. Uwaga:
  `docs/` ma już dokumentację po polsku — sprawdzić, czy strona nie wystawi jej publicznie (np.
  osobny folder albo wykluczenia). Dark Reader przebarwia tła z CSS: `<meta name="darkreader-lock">`.
- ✅ (f) (2026-11-28: `docs/readme/social.png` z `tools/readme/social.swift`, w `shots.sh`; og:image strony; do GitHuba wgrać ręcznie) Obrazek podglądu linków 1280×640 (`docs/readme/social.png`), wgrywany ręcznie: repo →
  Settings → General → Social preview (brak API).
- ✅ (g) (2026-11-28: etykiety przycisków z samą ikoną w obu wyglądach, kafelek = jeden element z akcją „przejdź”, komunikaty na ekranie czytane przez VoiceOver; opis w docs/app.md) VoiceOver: etykieta ikony paska jest; sprawdzić toolTip i czy VoiceOver czyta menu.
- (h) PR do list bez wymogu OSI: jaywcjlove/awesome-mac (jedna apka na PR, alfabetycznie, wpis w
  README i wersjach zh/ja/ko, ikona Freeware, nie OSS), iCHAIT/awesome-macOS (freeware),
  open-saas-directory/awesome-native-macosx-apps (szablon issue „App Suggestion”).
- (i) Katalogi: AlternativeTo (kolejka miesiące; nie zaznaczać Open Source), MacUpdate (bezpośredni
  URL do DMG), macmenubar.com (min. 3 prawdziwe zrzuty paska menu), thriftmac, formac.app,
  macapps.org.
- (j) [szkice: `research/2-listings-and-outreach.md`, poza gitem, też dla (h), (i), (k)] Lista maili do twórców i redakcji z plików 2 i 3 (kontakty trzymać poza repo).
- (k) Plan postów: r/macapps, forum MacRumors (Mac Apps), Show HN, polskie kanały.

**Zasady z researchu:**
- Licencja PolyForm Noncommercial: zawsze „source-available”, nigdy „open source”. Odpadają
  r/opensource, Lobsters, listy z „open source” w nazwie, OpenAlternative.
- Prywatne API (SkyLight) w pierwszym akapicie każdego posta. Od 0.4.4 (2026-12-11) wydania są
  notaryzowane: bez zdań o „Open Anyway”. Link Ko-fi tylko w README, nie w postach.
- Homebrew: SpaceDock ma własny tap (`wiciow/spacedock`). Oficjalne repo casków: notaryzacja już
  jest, brakuje 225 gwiazdek (albo 90 forków/obserwujących) i repo starszego niż 30 dni.
- Hacker News: Show HN ograniczone dla kont bez historii; tekst posta i komentarzy pisze
  człowiek (zakaz tekstu generowanego) — agent daje tylko konspekt. Tytuł „Show HN: SpaceDock –
  … for macOS”, pierwszy komentarz: po co, jak działa, ograniczenia, pytanie do czytelników.
- r/macapps: limit postów dewelopera (30 dni albo 3 miesiące, źródła się różnią), ujawnić
  autorstwo. MacRumors: jeden wątek na apkę, podpisać się jako deweloper. Swift Forums Community
  Showcase: tylko tekst techniczny. Lemmy (apple_enthusiast): tylko w przypiętym wątku miesięcznym.
- Redakcje: TidBITS (temat „PITCH: SpaceDock – …”, wersja, macOS, cena, konkurencja, udział AI w
  kodzie), 9to5Mac Indie App Spotlight, MacStories, Michael Tsai, iOS Dev Weekly (tylko artykuł
  techniczny), Changelog News. Polska: iMagazine, forum MyApple (Programy użytkowe), unknowNews,
  Wykop, kanał Michał Grodecki Tech.
- Twórcy: największa szansa w małych i średnich kanałach (np. Mostly Mac, A Better Computer,
  Fensy, Lewis Lovelock, podcast Mac Geek Gab). Mail krótko: dlaczego właśnie oni, 10–30 s
  nagrania albo GIF, link do strony.
- FAQPage nie daje już wyników rozszerzonych w Google; SoftwareApplication wymaga ocen — nie liczyć
  na to. Wyszukiwarki AI cytują głównie Reddit, Wikipedię, YouTube: najtańsze kroki to opis About,
  jasny pierwszy akapit README, FAQ jako pytania, wzmianki w katalogach.

## Pomysły z SnapState (2026-11-28)

[getsnapstate.com](https://getsnapstate.com) (płatny, $9.99, zamknięty) robi podobną rzecz od strony
okien: zapisuje okna, apki, karty i układ monitorów i przywraca je po śnie, restarcie albo zmianie
monitora. Warto podejrzeć (opis z ich strony, 2026-11-28, nie testowane):

**Strona i pokazanie problemu:**
- Ich film i scenka „Look familiar?” lepiej pokazują problem i apkę niż nasz `hero.gif`: najpierw
  bałagan po podłączeniu monitora („every window landed in one corner”), potem jedno kliknięcie i
  komunikat „Restored Work after wake: 3 apps, 3 windows…”. Zrobić nowy GIF / krótki film z
  prawdziwej apki: problem (przestrzenie na laptopie, pełny ekran na końcu paska), okno SpaceDock,
  przywrócenie, komunikat. Dane bez prywatnych tytułów (`-shotDemo` nie wystarczy, to musi być
  prawdziwy pulpit z przygotowanymi apkami).
  **Decyzja (2026-11-28):** film dopiero po kolejnych nowych funkcjach (np. okna na biurkach).
- Interaktywne demo na stronie („Try it right here”: pulpit w bałaganie, klik albo ⌃⌘1 układa).
- Tabela „Snapping isn't restoring” (macOS sam / Rectangle, Magnet / my) zamiast listy konkurencji
  z nazwy; dalej decyzja przy tabeli porównania z researchu (`research/1-seo.md`, sekcja 4b).
- Jedno zdanie pod przyciskiem z faktami (u nich: „One-time · up to 3 Macs · 14-day refund ·
  macOS 15.7+”), sekcja „Made by one person”, „Fix it” poradniki jako osobne strony pod frazy z
  wyszukiwarki.

**Funkcje do rozważenia:**
- Przywracanie po wybudzeniu ze snu (u nich wyzwalacz „wake”); sprawdzić, co SpaceDock robi dziś po
  śnie z odłączonym monitorem (pytanie z researchu SEO).
- „Ask first”: okienko Przywróć / Pomiń przez 10 s przed automatycznym przywróceniem.
- „Undo Last Restore”.
- Akcje w Skrótach (Shortcuts) i schemat URL (`spacedock://restore/Work`) → Raycast, Alfred,
  Stream Deck.
- Szybki przełącznik układów (wpisz litery, Return).
- „Display Memory”: zapamiętywanie bez nazywania układu.
- Otwieranie przy przywracaniu folderów, plików i linków (np. projekt w Terminalu / VS Code).
- Karty przeglądarki: u nich są, u nas odrzucone (docs/improvements.md, decyzja 2026-11-27) — nie
  wracać bez nowej decyzji.

## Okna na zwykłych biurkach (2026-11-28) — w toku, gałąź `desktop-windows`

Dziś SpaceDock przywraca kolejność przestrzeni: apki pełnoekranowe i biurka. Teraz także zwykłe
okna na biurkach: np. trzy okna Findera ułożone na lewą połowę, prawą górę i prawą dół wracają na
to samo biurko, monitor i miejsce. Konkurencja (LayoutKeeper, Volta, StickySpaces, SnapState;
`research/1-seo.md`, sekcja 4) robi okna, ale pomija pełny ekran — razem z naszym jest pełne.

**Wykonalność:** ✅ T65 / P10 (docs/experiments.md): `SLSBridgedMoveWindowsToManagedSpaceOperation`
przenosi cudze okno na inne biurko w ~80 ms, bez SIP i bez Mission Control (macOS 27.2.1).

**Ustalenia (2026-11-28/29):**
- Q1: przywracamy biurko, monitor **oraz pozycję i rozmiar** okna. Ułożone kafelkami i ustawione
  ręcznie to dla nas to samo (macOS nie wystawia „ułożone”); sprawdzić, czy po przywróceniu
  macOS traktuje je jak ułożone.
- Q2: liczą się zwykłe okna zwykłych apek, widoczne, niezminimalizowane (zmiana 2026-11-30: okno z zapisu zminimalizowane albo apka ukryta teraz przywrócenie rozwija/odkrywa, ręczne i automatyczne po zmianie monitorów); bez apek z samego paska
  menu, bez SpaceDock, bez okien na wszystkich biurkach.
- Q3: dopasowanie jak dla pełnego ekranu: numer okna, potem apka + tytuł, potem apka.
- Q4: okna spoza zapisu zostają, gdzie są („Zostaw / Schowaj” dalej tylko dla pełnego ekranu).
- Q5: brakujące biurko SpaceDock tworzy (`SLSBridgedSpaceCreateOperation`; ✅ 2026-12-15, P14 w
  docs/experiments.md: działa na laptopie i na dwóch monitorach); zapas: „+” w Mission Control.
- Q6: tylko macOS 26+; na starszych jak dziś, w ustawieniach dopisek.
- Q7: ustawienie „Przywracaj też okna na biurkach”, domyślnie włączone na 26+.
- Q8: kafelek biurka = miniatura ułożenia okien z małymi ikonami apek, do 4; przy więcej lista
  rozwijana pod spodem; w obu wyglądach.
- Q9: pozycja jako proporcja ekranu (2026-11-30: całego ekranu monitora, nie obszaru bez paska menu i Docka, bo ten zmienia się przy apce pełnoekranowej); jeśli w testach
  nie zadziała dobrze, zapis w pikselach i użytkownik poprawia sam.
- Q10: odtwarzamy też kolejność nakładania (podnoszenie okien w zapisanej kolejności).
- Q11: „układ inny niż zapis” tylko gdy okno jest na złym biurku / monitorze albo odbiega o
  więcej niż ~5% ekranu; drobne przesunięcia przywracamy bez ostrzeżenia.
- Q12: kolory w miniaturze jak na kafelkach: czerwony brak okna, żółty inne biurko / miejsce,
  niebieski spoza zapisu. 2026-12-01: w obu wyglądach numer drugiego biurka (gdzie okno stoi /
  skąd gość) i przerywana ramka miejsca z zapisu przy przesuniętym oknie; w zwykłym lista okien
  także przy różnicach, ze stanem słowami; w neonie biała obwódka wyboru strzałkami.

**Stan (2026-11-30):** ✅ 1–5, ustawienie i opis (docs/app.md); 3: brakujące biurka dodaje Mission Control („+” przez Dostępność, ~0,6 s, `addDesktops`); test na prawdziwym odłączeniu monitora do zrobienia.

**Etapy:** 1. dane i zapis okien biurek (zgodnie ze starymi zapisami); 2. przywracanie (biurko,
potem ramka przez Dostępność, potem kolejność); 3. tworzenie brakujących biurek; 4. stany i
„inny niż zapis”; 5. miniatura w zwykłym wyglądzie i w neonie; 6. ustawienie, macOS 26+,
dokumentacja, test na prawdziwym odłączeniu monitora.

## Aktualizacja widoczna w menu paska (2026-12-12)

- ✅ (2026-12-12) Menu po kliknięciu ikony w pasku: gdy jest nowsza wersja, na samej górze pozycja z
  zieloną kropką „Zainstaluj wersję 0.4.5…” (wzór: Multiverse, „● Install Update 0.1.17”), bez niej
  w tym miejscu „Sprawdź aktualizacje…” (zawsze pierwsza pozycja menu).
- ✅ (2026-12-12) Sprawdzenie raz po starcie (delegat Sparkle `willScheduleUpdateCheckAfterDelay`;
  z `applicationDidFinishLaunching` Sparkle odmawia: „sessionInProgress”). Wcześniej po starcie
  niebieska ikona mogła się nie pojawić przez dobę.

## Domyślny układ zestawu monitorów (2026-12-12)

- ✅ (2026-12-12) Pill „DOMYŚLNY” (EN „DEFAULT”) przy jednym układzie każdego zestawu: pierwszy
  zapisany, zmiana w ⋯ / prawym przyciskiem, po usunięciu przejmuje pierwszy na liście. Automat po
  podłączeniu zawsze przywraca domyślny. „TERAZ” zastąpione zieloną obwódką (zwinięty zestaw albo
  wiersz BIEŻĄCY rozwiniętego) i pillem „BIEŻĄCY”; ▲ przy wierszu BIEŻĄCY. Neon: bieżący = kolor
  wiersza, „DOMYŚLNY” w ramce, bez 現. Opis: docs/design-handoff-layouts.md.

## Podwójne kliknięcie (2026-12-12)

- ✅ (2026-12-12) Dwuklik w układ podłączonego zestawu przywraca go (oba wyglądy); jedno
  kliknięcie w zestaw monitorów zwija go albo rozwija (zwykły wygląd, 2026-12-13; najpierw był dwuklik).

## Kolejność apek w podglądzie monitora (2026-12-13)

- ✅ (2026-12-14, sprawdzone na dwóch monitorach 2026-12-26) Przeciąganie kafelków jak w Mission Control: przestawia przestrzenie od razu
  (Bezpośrednio), także między monitorami; zapis tylko przez „Zapisz”; tylko układ na ekranie,
  czerwone kafelki nie. Opis: docs/app.md, „Przeciąganie kafelków”. Po pierwszym teście (migotanie,
  podpisy „Przestawione › N” w kolejności zapisu): kafelki w kolejności z ekranu, „Przestawione z N”,
  rozsuwanie liczone od ramek sprzed przeciągania. Zostało: przeciąganie z laptopa i na laptopa.

## Układ monitorów: obok siebie albo jeden pod drugim (2026-12-17)

✅ (2026-12-26) Zrobione i sprawdzone na DELL G3223Q + PL2779Q, także ustawionych w macOS góra-dół.
Opis: docs/app.md. Niżej założenia, od których wyszliśmy.

Dziś (zwykły wygląd): monitory obok siebie, od lewej do prawej jak w ustawieniach macOS, w każdym
siatka kafelków (kolumny, ile się zmieści, potem kolejny rząd).

Pomysł: w Ustawieniach wybór „Monitory: obok siebie / jeden pod drugim”.
- **Obok siebie** (domyślnie, jak dziś): monitory w kolejności z macOS.
- **Jeden pod drugim**: każdy monitor to pełnej szerokości pas, jeden pod drugim, a w nim jeden rząd
  apek w linii od lewej do prawej, jak pasek przestrzeni u góry Mission Control (Biurko 1, Biurko 2,
  apki pełnoekranowe…). Nazwa monitora nad pasem albo przy nim. Za dużo apek na szerokość okna:
  rząd przewija się w bok (jak w Mission Control kafelki nie zawijają się do drugiego rzędu).
- W obu: „+ Nowe biurko” na końcu rzędu monitora, przeciąganie kafelków, otwierana lista okien
  biurka, „Przywróć wszystkie” jak dziś; podgląd niepodłączonego zestawu tak samo.
- Neon bez zmian (ma własny układ z paskami).

Kolejność monitorów: dziś `Model.displays` sortuje tylko po x, a `ScreenInfo` nie zapisuje y.
Monitor ustawiony w macOS nad albo pod laptopem (to samo x) staje w rzędzie w przypadkowej
kolejności. Zapisać też y: obok siebie sortować po x (przy równym x po y), jeden pod drugim po y
(od góry; przy równym y po x). Sprawdzić renderem i na prawdziwych monitorach ustawionych góra-dół.

## Okno po zmianie monitorów przechodzi na bieżący zestaw (2026-12-26) — do zrobienia

Dziś: po odłączeniu albo podłączeniu monitora okno SpaceDock zostaje na zestawie wybranym wcześniej
(`Model.selection`), a ten jest już tylko podglądem: kafelków nie da się przeciągać („Przesuwać można
tylko układ, który jest na ekranie”), trzeba kliknąć bieżący zestaw na liście.

Ma być: gdy zmienia się `Model.current`, a okno pokazywało dotychczasowy bieżący zestaw, wybór
przechodzi na nowy. Gdy oglądany był inny zestaw (podgląd wybrany ręcznie), zostaje. Oba wyglądy.

Przełącznik w Ustawieniach (w obu wyglądach): „Automatycznie przechodź na wykryty układ monitorów”,
włączony / wyłączony. Wyłączony: jak dziś, okno zostaje na wybranym zestawie. Do decyzji: stan
domyślny (propozycja: włączony). Dotyczy tylko tego, co pokazuje okno; przywracanie po zmianie
monitorów ma osobne ustawienie (`autoRestore`) i się nie zmienia.
