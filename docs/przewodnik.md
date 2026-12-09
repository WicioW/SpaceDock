# Przewodnik po apce: projekt (2026-12-08)

Status: **zaimplementowane** 2026-12-08 (`Sources/Guide.swift`), opis działania w `docs/app.md` („Przewodnik”).

Źródła:
- research `research/3-onboarding.md` (poza gitem): Apple HIG, NN/g, kod Rectangle, Loop, AltTab, Ice;
- przewodnik w Multiverse (`~/IdeaProjects/multiverse/Sources/Multiverse/GuideWindow.swift`, wydany 0.1.12).

## Teraz

- Pierwsze uruchomienie: w głównym oknie stoi „Pierwsze kroki” (`FirstSteps` w `Sources/App.swift`). Są tam dwa kroki z ptaszkiem: uprawnienie Dostępność i „Zapisz obecny układ”.
- Nic nie tłumaczy zestawów monitorów, kilku układów, przywracania ani ustawień. Opisy są tylko w dymkach `.help` po najechaniu myszą i w drobnym druku w Ustawieniach.
- Po pierwszym zapisie „Pierwsze kroki” znikają na zawsze. Nie da się do nich wrócić.

## Propozycja

Dymki ze strzałką (`NSPopover`) przy prawdziwych elementach okna, po jednym naraz, bez przyciemniania. Ten sam wzór co w Multiverse.

Jeden przewodnik, 10 kroków:
- kroki 1–6 w głównym oknie;
- kroki 7–10 w oknie Ustawień.

Research mówi: 3–4 kroki kończy ok. 72–74% osób, 7 i więcej tylko 16%. Dane pochodzą od firmy sprzedającej przewodniki. Przewodnik jest długi z wyboru: ma pokazać też ustawienia i Ko-fi. Ratują go dwie rzeczy: „Pomiń” na każdym kroku i licznik, który pokazuje, ile zostało.

### Zasady

- **Startuje sam raz**, przy pierwszym uruchomieniu, ok. 1 s po pokazaniu okna. Pierwszy dymek pyta, czy pokazać: **Nie teraz** albo **Pokaż**. Wzór z HIG: przewodnik ma być opcjonalny.
- `UserDefaults` `guideShown = true` ustawiamy przy starcie, nie na końcu. Pominięty przewodnik nie wraca sam (HIG). Po aktualizacjach się nie pokazuje.
- **Pomiń przewodnik** jest na każdym kroku jako link po lewej, a Esc działa tak samo. Są też **Wstecz** i **Dalej** (Return). Tekst „3 z 10” pokazuje postęp słowami, nie kropkami.
- **Uczenie przez robienie**: krok 2 przechodzi dalej sam po nadaniu uprawnienia, a krok 5 sam po pierwszym zapisie. „Dalej” działa zawsze, więc nie da się utknąć.
- **Ponowne otwarcie** z trzech miejsc:
  - menu ikony w pasku: „Jak używać SpaceDock…”, nad „Ustawienia…”;
  - menu Pomoc apki;
  - Ustawienia → O aplikacji → „Pokaż przewodnik”.
- **Krok bez sensu jest pomijany**. Na przykład krok 2, gdy uprawnienie już jest. Licznik wtedy liczy tylko pokazane kroki: „1 z 9”.
- Zastępuje „Pierwsze kroki”? **Nie.** `FirstSteps` zostaje jako stała lista w pustym oknie, a przewodnik pokazuje na nią strzałką w krokach 2 i 5.

### Kroki

| # | Strzałka przy | Okno, sekcja | Kiedy | Przejście dalej |
|---|---|---|---|---|
| 1 | tytuł „SpaceDock” w pasku tytułu | główne | zawsze | Pokaż / Nie teraz |
| 2 | „Nadaj uprawnienie…” (`FirstSteps` albo `SidebarStatus`) | główne | tylko bez uprawnienia | samo po nadaniu, albo Dalej |
| 3 | nagłówek „Zestawy monitorów” | główne | zawsze | Dalej |
| 4 | „Zapisz jako nowy…” pod obecnym zestawem | główne | zawsze | Dalej |
| 5 | „Zapisz” (albo „Zapisz obecny układ” w `FirstSteps`) | główne | zawsze | samo po zapisie, albo Dalej |
| 6 | „Przywróć” | główne | zawsze | Dalej (otwiera Ustawienia) |
| 7 | wiersze „Przywracanie” i „Zapis” | Ustawienia → Ogólne | zawsze | Dalej |
| 8 | wiersze „Apki spoza układu” i „Okna na biurkach” | Ustawienia → Przywracanie | zawsze | Dalej |
| 9 | skróty układów (dymek pod nimi, skróty akcji nad nim widać) | Ustawienia → Skróty | zawsze | Dalej |
| 10 | „Wesprzyj na Ko-fi” (dymek pod przyciskiem) | Ustawienia → O aplikacji | zawsze | Wesprzyj na Ko-fi / Gotowe |

Krok 10 ma dwa przyciski:
- „Wesprzyj na Ko-fi” otwiera stronę Ko-fi i kończy przewodnik;
- „Gotowe” tylko kończy przewodnik.

Przycisk Ko-fi nie jest domyślny. Return naciska „Gotowe”, żeby nikt nie otworzył przeglądarki niechcący.

## Teksty (PL = klucz, EN, ES, zh-Hans)

Każdy tekst ma 1–2 zdania i najwyżej ok. 200 znaków. Nazwy przycisków są dokładnie takie jak w apce, w każdym języku.

### Przyciski i stałe

| PL (klucz) | EN | ES | zh-Hans |
|---|---|---|---|
| Nie teraz | Not Now | Ahora no | 以后再说 |
| Pokaż | Show Me Around | Muéstramelo | 带我看看 |
| Pomiń przewodnik | Skip Guide | Omitir guía | 跳过指南 |
| Wstecz | Back | Atrás | 上一步 |
| Dalej | Next | Siguiente | 下一步 |
| Gotowe | Done | Hecho | 完成 |
| Wesprzyj na Ko-fi (już jest) | Support on Ko-fi | Apoyar en Ko-fi | 在 Ko-fi 上支持 |
| %lld z %lld | %lld of %lld | %lld de %lld | %lld / %lld |
| Uprawnienie nadane | Permission granted | Permiso concedido | 已授予权限 |
| Jak używać SpaceDock… | How to Use SpaceDock… | Cómo usar SpaceDock… | 如何使用 SpaceDock… |
| Pokaż przewodnik | Show Guide | Mostrar guía | 显示指南 |

### 1. Witaj

- **PL:** **Witaj w SpaceDock.** SpaceDock zapamiętuje kolejność przestrzeni i apek pełnoekranowych dla każdego zestawu monitorów. Po podłączeniu lub odłączeniu monitora układa je z powrotem. Pokazać, jak działa i co da się ustawić?
- **EN:** **Welcome to SpaceDock.** SpaceDock remembers the order of your Spaces and full-screen apps for each set of displays. When you plug in or unplug a monitor, it puts them back. Want a tour of how it works and what you can set?
- **ES:** **Te damos la bienvenida a SpaceDock.** SpaceDock recuerda el orden de tus espacios y apps a pantalla completa para cada conjunto de pantallas. Al conectar o desconectar un monitor, los vuelve a ordenar. ¿Te mostramos cómo funciona y qué puedes ajustar?
- **zh-Hans:** **欢迎使用 SpaceDock。** SpaceDock 会为每组显示器记住空间和全屏应用的顺序，并在连接或断开显示器后恢复。要看看它如何工作以及可以设置什么吗？

### 2. Uprawnienie Dostępność

- **PL:** **Uprawnienie Dostępność.** Bez niego SpaceDock nie przestawi przestrzeni. Kliknij „Nadaj uprawnienie…” i włącz SpaceDock w Ustawieniach systemowych. Przewodnik przejdzie dalej sam.
- **EN:** **Accessibility permission.** Without it, SpaceDock can't move your Spaces. Click Grant Permission… and turn SpaceDock on in System Settings. The guide moves on by itself.
- **ES:** **Permiso de Accesibilidad.** Sin él, SpaceDock no puede mover los espacios. Haz clic en Conceder permiso… y activa SpaceDock en Ajustes del Sistema. La guía seguirá sola.
- **zh-Hans:** **“辅助功能”权限。** 没有它，SpaceDock 无法移动空间。点按“授予权限…”，然后在“系统设置”中打开 SpaceDock。指南会自动继续。

### 3. Zestawy monitorów

- **PL:** **Zestawy monitorów.** Każdy zestaw monitorów ma swój zapis, np. „Sam laptop” i „Laptop + DELL”. TERAZ oznacza zestaw, który jest podłączony.
- **EN:** **Display Sets.** Each set of displays is saved on its own, like “Laptop only” and “Laptop + DELL”. NOW marks the set that is connected.
- **ES:** **Conjuntos de pantallas.** Cada conjunto de pantallas se guarda por separado, como «Solo el portátil» y «Portátil + DELL». AHORA marca el conjunto conectado.
- **zh-Hans:** **显示器组合。** 每组显示器单独保存，例如“仅笔记本电脑”和“笔记本电脑 + DELL”。“当前”标出已连接的组合。

### 4. Kilka układów na zestaw (nowy)

- **PL:** **Kilka układów na zestaw.** Jeden zestaw monitorów może mieć kilka układów z różnymi apkami, np. „Praca” i „Wieczór”. „Zapisz jako nowy…” dodaje układ. Przełączysz je z menu w pasku albo skrótem.
- **EN:** **Several layouts per set.** One set of displays can have several layouts with different apps, like “Work” and “Evening”. Save as New… adds one. Switch between them from the menu bar or with a shortcut.
- **ES:** **Varios diseños por conjunto.** Un conjunto de pantallas puede tener varios diseños con apps distintas, como «Trabajo» y «Noche». Guardar como nuevo… añade uno. Cambia entre ellos desde la barra de menús o con un atajo.
- **zh-Hans:** **每个组合可有多个布局。** 同一组显示器可以有多个包含不同应用的布局，例如“工作”和“晚上”。“另存为新布局…”可添加布局。可从菜单栏或用快捷键切换。

### 5. Zapisz układ

- **PL:** **Zapisz układ.** Ułóż przestrzenie i apki pełnoekranowe tak, jak lubisz, i kliknij „Zapisz”. Przewodnik przejdzie dalej po zapisie.
- **EN:** **Save a layout.** Arrange your Spaces and full-screen apps the way you like, then click Save. The guide moves on once it's saved.
- **ES:** **Guarda un diseño.** Ordena los espacios y las apps a pantalla completa como prefieras y haz clic en Guardar. La guía seguirá cuando se guarde.
- **zh-Hans:** **保存布局。** 按你喜欢的方式排列空间和全屏应用，然后点按“保存”。保存后指南会自动继续。

### 6. Przywróć

- **PL:** **Przywróć.** Po zmianie monitorów SpaceDock sam ułoży przestrzenie jak w zapisie. Ręcznie: „Przywróć”. „Przywróć z brakującymi” najpierw otwiera zamknięte apki.
- **EN:** **Restore.** When your displays change, SpaceDock puts your Spaces back as saved. By hand: Restore. Restore with Missing Apps opens closed apps first.
- **ES:** **Restaurar.** Cuando cambian las pantallas, SpaceDock vuelve a ordenar los espacios como se guardaron. A mano: Restaurar. Restaurar con apps faltantes abre primero las apps cerradas.
- **zh-Hans:** **恢复。** 显示器变化后，SpaceDock 会按保存的样子重新排列空间。手动：点按“恢复”。“恢复（含缺失的应用）”会先打开已退出的应用。

### 7. Ręcznie albo automatycznie (Ustawienia → Ogólne)

- **PL:** **Ręcznie albo automatycznie.** Zapis: automatycznie, gdy kolejność stoi 5 s, albo ręcznie przyciskiem „Zapisz”. Przywracanie: automatycznie po zmianie monitorów albo ręcznie przyciskiem „Przywróć”.
- **EN:** **Manual or automatic.** Save: automatically once the order stays put for 5 s, or by hand with Save. Restore: automatically after displays change, or by hand with Restore.
- **ES:** **Manual o automático.** Guardado: automático cuando el orden no cambia durante 5 s, o a mano con Guardar. Restauración: automática al cambiar las pantallas, o a mano con Restaurar.
- **zh-Hans:** **手动或自动。** 保存：顺序保持 5 秒不变后自动保存，或手动点按“保存”。恢复：显示器变化后自动恢复，或手动点按“恢复”。

### 8. Inne apki i okna (Ustawienia → Przywracanie)

- **PL:** **Inne apki i okna.** „Schowaj” minimalizuje apki pełnoekranowe spoza układu, nigdy ich nie zamykamy. „Okna na biurkach” przywraca też zwykłe okna (macOS 26+).
- **EN:** **Other apps and windows.** Hide minimizes full-screen apps that aren't in the layout; we never quit them. Desktop windows also puts regular windows back (macOS 26+).
- **ES:** **Otras apps y ventanas.** Ocultar minimiza las apps a pantalla completa que no están en el diseño; nunca las cerramos. Ventanas en escritorios también restaura las ventanas normales (macOS 26+).
- **zh-Hans:** **其他应用和窗口。** “隐藏”会最小化不在布局中的全屏应用，从不退出它们。“桌面窗口”还会恢复普通窗口（macOS 26+）。

### 9. Skróty klawiszowe (Ustawienia → Skróty)

- **PL:** **Skróty klawiszowe.** Ustaw skróty do zapisu i przywracania. Skróty układów, np. ⌃⌥1 i ⌃⌥2, przełączają pierwszy i drugi układ. Działają z każdej apki. Domyślnie żadnego skrótu nie ma.
- **EN:** **Keyboard shortcuts.** Set shortcuts to save and restore. Layout shortcuts such as ⌃⌥1 and ⌃⌥2 switch to the first and second layout. They work from any app. None are set by default.
- **ES:** **Atajos de teclado.** Define atajos para guardar y restaurar. Los atajos de diseños, como ⌃⌥1 y ⌃⌥2, cambian al primer y al segundo diseño. Funcionan desde cualquier app. Por omisión no hay ninguno.
- **zh-Hans:** **键盘快捷键。** 可设置保存和恢复的快捷键。布局快捷键（如 ⌃⌥1 和 ⌃⌥2）可切换到第一个和第二个布局，在任何应用中都有效。默认未设置任何快捷键。

### 10. Wesprzyj na Ko-fi (Ustawienia → O aplikacji) (nowy)

- **PL:** **To wszystko.** SpaceDock jest darmowy. Jeśli oszczędza Ci czas, możesz wesprzeć jego rozwój na Ko-fi. Przewodnik otworzysz znowu z menu w pasku: „Jak używać SpaceDock…”.
- **EN:** **That's it.** SpaceDock is free. If it saves you time, you can support its development on Ko-fi. To see this guide again, choose How to Use SpaceDock… in the menu bar menu.
- **ES:** **Eso es todo.** SpaceDock es gratis. Si te ahorra tiempo, puedes apoyar su desarrollo en Ko-fi. Para ver esta guía otra vez, elige Cómo usar SpaceDock… en el menú de la barra.
- **zh-Hans:** **就这些。** SpaceDock 是免费的。如果它为你节省了时间，可以在 Ko-fi 上支持它的开发。要再次查看本指南，请在菜单栏菜单中选择“如何使用 SpaceDock…”。

## Implementacja (szkic)

- Nowy plik `Sources/Guide.swift`:
  - `GuideController` z krokami;
  - `GuideAnchor` i modyfikator `.guideAnchor(_:)` (GeometryReader zapisuje ramkę w `.named(...)`), jak w Multiverse;
  - `StepView`.
- `NSPopover`:
  - `behavior = .applicationDefined`, żeby dymek nie znikał, gdy użytkownik klika to, co pokazuje;
  - `hosting.sizingOptions = [.preferredContentSize]`. **Bez tego popover ma 0×0 i jest niewidoczny**; ten błąd zablokował wydanie Multiverse.
- Szerokość dymku 340 pt. Rząd przycisków w `ViewThatFits`: gdy „Omitir guía · Atrás · Siguiente” się nie mieści, link „Pomiń” schodzi wiersz niżej.
- Krok 2 reaguje na `model.trusted` (już odświeżane w `Model`). Krok 5 reaguje na pierwszy zapis w `model.saved`.
- Kroki 7–10:
  - otwierają okno Ustawień (`openSettings`) i ustawiają `settingsTab`, czyli sekcję paska bocznego (`general`, `restore`, `shortcuts`, `app`; jest też `look`);
  - po 0,15 s, gdy okno się ułoży, pokazują dymek przy oknie Ustawień;
  - strzałka z boku (`.maxX`), żeby dymek nie zasłaniał przełącznika.
- Krok 4: „Zapisz jako nowy…” widać tylko pod obecnym zestawem, więc przewodnik rozwija ten zestaw (`model.expanded`).
- Krok 10: przycisk Ko-fi używa `supportURL` (już jest w `App.swift`).
- **Wygląd neonowy**: na czas przewodnika pokazujemy zwykły wygląd (pytanie 1).
- Dostępność:
  - VoiceOver dostaje fokus na tytule kroku i ogłoszenie „Uprawnienie nadane”;
  - numer kroku jest `accessibilityHidden`, licznik jest tekstem;
  - Reduce Motion: tylko systemowa animacja popovera.
- Teksty: klucze PL w kodzie, tłumaczenia w trzech `Localizable.strings` (zasada z `docs/app.md`). Licznik „%lld z %lld” nie potrzebuje `.stringsdict`, bo nie ma rzeczownika do odmiany.
- Log: start, każdy krok, pominięcie i koniec, po polsku, tak jak reszta logu.
- Test bez patrzenia:
  - argument `-guideStep N` pokazuje krok N, tak jak `-shotDemo`;
  - `CGWindowListCopyWindowInfo` sprawdza, że popover ma rozmiar większy niż 0;
  - zrzuty wszystkich 10 kroków w 4 językach.

## Otwarte pytania

1. Co robi przewodnik w wyglądzie neonowym? Propozycja: na czas przewodnika pokazać zwykły wygląd.
2. Czy strzałka ma wskazywać ikonę w pasku menu? `MenuBarExtra` w SwiftUI nie daje dostępu do przycisku. Trzeba by go szukać w `NSApp.windows`, a to krucha sztuczka. Propozycja: strzałka przy tytule okna, a pasek menu tylko w tekście.
3. Czy pokazać przewodnik raz także obecnym użytkownikom po aktualizacji? Propozycja: nie. Wystarczy wpis w opisie wydania o „Jak używać SpaceDock…”.
