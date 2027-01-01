<p align="center"><a href="README.md">English</a> · <a href="README.pl.md">Polski</a> · <b>Español</b> · <a href="README.zh-Hans.md">简体中文</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/AppIcon-dark-1024.png">
    <img src="assets/icon/AppIcon-1024.png" width="128" alt="Icono de SpaceDock">
  </picture>
</p>

<h1 align="center">SpaceDock</h1>

<p align="center">
  <b>Mantiene tus espacios en orden cuando conectas y desconectas monitores.</b><br>
  Una app de la barra de menús de macOS que recuerda el orden de tus espacios para cada conjunto de
  pantallas y los vuelve a colocar después de conectar o desconectar un monitor.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/WicioW/SpaceDock" alt="Última versión"></a>
  <a href="../../releases"><img src="https://img.shields.io/github/downloads/WicioW/SpaceDock/total" alt="Descargas"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15 o posterior">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-lightgrey" alt="Licencia: PolyForm Noncommercial"></a>
</p>

<p align="center"><a href="https://wiciow.github.io/SpaceDock/"><b>Web</b></a> · <a href="../../releases/latest/download/SpaceDock.dmg"><b>Descargar</b></a></p>

<!-- Animación: tools/readme/shots.sh -->
<p align="center">
  <img src="docs/readme/hero.gif" width="800" alt="Al desconectar un monitor externo todos los espacios se amontonan en el MacBook; SpaceDock devuelve cada escritorio y app a pantalla completa a su pantalla, en el orden guardado">
</p>

Desconecta un monitor externo y macOS amontona sus escritorios y apps a pantalla completa en el
portátil. Vuelve a conectarlo y se quedan ahí, o regresan en otro orden, con las apps a pantalla
completa al final de la barra de espacios. SpaceDock guarda el orden de tus espacios (escritorios)
y apps a pantalla completa para cada conjunto de pantallas («Solo el portátil», «Portátil + DELL»,
…) y devuelve cada uno a su pantalla cuando los monitores se estabilizan, o cuando haces clic en
**Restaurar**. Sin scripts de Hammerspoon ni yabai, sin tocar System Integrity Protection.

- **Restaura por sí sola** después de conectar o desconectar una pantalla, o a mano desde la
  ventana, la barra de menús o un atajo
- **Varios diseños por conjunto de pantallas** («Trabajo», «Noche», «Presentación»): cámbialos con un
  atajo como <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>–<kbd>9</kbd>, y un aviso te dice cuál está activo
- **Vuelve a abrir las apps que faltan** si quieres: **Restaurar con apps faltantes** abre primero las
  apps cerradas
- **Oculta las apps que no están en el diseño** (opcional): salen de pantalla completa y se
  minimizan, nunca se cierran
- **Edita los espacios en su ventana** (macOS 26 o posterior): arrastra una miniatura a otro lugar o
  pantalla, **+** añade un escritorio y **✕** cierra uno vacío
- Distingue dos ventanas de la misma app (p. ej., dos ventanas del navegador) por ventana y título
- En inglés, polaco, español y chino simplificado

## Instalación

Requiere macOS 15 o posterior. El método de restauración más rápido necesita macOS 26; los sistemas
anteriores usan uno más lento.

1. Descarga [SpaceDock.dmg](../../releases/latest/download/SpaceDock.dmg) (última versión; todas las
   versiones en [Releases](../../releases)) y arrastra `SpaceDock.app` a `/Applications`.
2. Ábrela, haz clic en **Conceder permiso…** en la ventana de SpaceDock y activa SpaceDock en
   **Ajustes del Sistema → Privacidad y seguridad → Accesibilidad** (en macOS 27: **Control de
   dispositivos y acceso a datos**).

Las versiones anteriores a 0.4.4 no están notarizadas: macOS bloquea su primer arranque hasta que
haces clic en **Abrir igualmente** en **Ajustes del Sistema → Privacidad y seguridad**.

O con [Homebrew](https://brew.sh):
```bash
brew tap wiciow/spacedock
brew trust wiciow/spacedock
brew install --cask spacedock
```

Las actualizaciones llegan dentro de la app: al arrancar y una vez al día SpaceDock comprueba la
última versión y ofrece instalar una más nueva (o **Buscar actualizaciones…** en el menú). Las
actualizaciones conservan el permiso de Accesibilidad.

## Primeros pasos

1. Ordena tus espacios como te gusten en los monitores que tienes ahora.
2. Haz clic en **Guardar diseño actual** y ponle un nombre.
3. Haz lo mismo con cada conjunto de pantallas que uses (solo el portátil, el portátil en el
   escritorio, …).
4. Conecta y desconecta como siempre. SpaceDock vuelve a colocar los espacios cuando las pantallas
   se estabilizan.

Más diseños para los mismos monitores: **Guardar como nuevo…** en la ventana o en la barra de menús.

## Un vistazo

**Cada conjunto de pantallas con sus diseños.** El que está en pantalla tiene un marco verde
y la etiqueta ACTUAL; PREDETERMINADO marca el diseño que vuelve al conectar esos monitores. La
ventana muestra sus espacios pantalla por pantalla.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/window-dark.png">
  <img src="docs/readme/window-light.png" width="800" alt="SpaceDock, una app de la barra de menús del Mac: conjuntos de pantallas con sus diseños en la barra lateral y los espacios del diseño actual en el MacBook y en un monitor externo DELL">
</picture>

**Previsualiza un diseño antes de cambiar.** Haz clic en otro diseño para verlo sin tocar la
pantalla. Los colores muestran qué cambiaría: azul está abierto ahora pero no está en el diseño,
rojo está en el diseño pero no está abierto.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/preview-dark.png">
  <img src="docs/readme/preview-light.png" width="800" alt="Vista previa del diseño de espacios Evening mientras Work está en pantalla; las apps que se abrirían o cerrarían están marcadas con color">
</picture>

## Atajos

Ninguno viene configurado; elígelos en **Ajustes → Atajos**. Funcionan desde cualquier app. Las
flechas solo funcionan en la ventana de SpaceDock.

| Atajo | Qué hace |
|---|---|
| El que elijas | Guarda el diseño que está en pantalla |
| El que elijas | Restaura |
| El que elijas | Restaura con las apps faltantes |
| Modificadores + <kbd>1</kbd>–<kbd>9</kbd>, p. ej. <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd> | Cambia al diseño 1–9 del conjunto de pantallas conectado |
| <kbd>↑</kbd> <kbd>↓</kbd> en la ventana de SpaceDock | Previsualiza el diseño anterior / siguiente (nada se mueve) |
| <kbd>←</kbd> <kbd>→</kbd>, luego <kbd>Return</kbd> | Elige un monitor y entra en sus espacios; <kbd>Return</kbd> otra vez muestra ese espacio, <kbd>Esc</kbd> vuelve |

<details>
<summary><b>Métodos de restauración</b></summary>

Ajustes → **Método**:

| Método | Cómo | Velocidad |
|---|---|---|
| **Directo** (predeterminado) | Mueve cada espacio directamente a su sitio y pantalla con una operación privada de gestión de ventanas de macOS 26+. Sin ratón, sin Mission Control (desde macOS 27.3 se abre un momento para añadir un escritorio que falta). | ~0,1 s por espacio |
| Arrastrar | Arrastra las miniaturas en Mission Control con un ratón virtual. Necesita [Karabiner-Elements](https://karabiner-elements.pqrs.org) y un ayudante con permisos de root (ver `docs/app.md`). | ~1,2 s por espacio |
| Pantalla completa | Saca las ventanas de pantalla completa y las vuelve a poner en el orden guardado (un espacio nuevo a pantalla completa siempre va al final de la barra). | ~1,5–5 s por espacio |

Si Directo falla, SpaceDock prueba Arrastrar y luego Pantalla completa. Desde macOS 27.3, en cambio, se
detiene, deja el resto como está y lo indica. <kbd>Esc</kbd> detiene una restauración.
</details>

## Preguntas frecuentes

### ¿Cómo mantengo mis espacios en el monitor externo después de desconectarlo y volver a conectarlo?
macOS pasa los espacios de una pantalla desconectada al portátil y no los separa cuando la pantalla
vuelve. Guarda un diseño en SpaceDock para cada conjunto de pantallas: cuando los monitores se
estabilizan, devuelve tus escritorios y apps a pantalla completa a sus pantallas, en el orden
guardado.

### ¿Por qué las apps a pantalla completa acaban en el portátil, o al final de la barra de espacios, al reconectar un monitor?
Cuando una pantalla desaparece, macOS pasa sus apps a pantalla completa a la que queda, y un espacio
a pantalla completa que macOS vuelve a crear siempre va al final de la barra. SpaceDock devuelve cada
uno a su sitio guardado.

### ¿Cómo evito que mi Mac junte los espacios al desconectar un monitor?
macOS no tiene ningún ajuste para eso. SpaceDock no puede evitar que se junten, pero lo deshace
cuando vuelves a conectar el monitor.

### ¿Puedo guardar el diseño de mis espacios en un Mac y restaurarlo más tarde?
Sí. **Guardar diseño actual** guarda el orden de tus espacios; **Restaurar** lo recupera. Ten varios
diseños por conjunto de pantallas («Trabajo», «Noche») y cámbialos con un atajo como
<kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>.

### ¿Puedo tener escritorios distintos para los monitores de casa y de la oficina?
Sí. Cada combinación de pantallas conectadas es un conjunto propio con sus propios diseños, y
SpaceDock elige el correcto según los monitores que ve.

### ¿Por qué SpaceDock necesita el permiso de Accesibilidad?
Para leer qué ventana está en qué espacio y para meter y sacar ventanas de pantalla completa. Nada
sale de tu Mac.

### ¿Usa API privadas? ¿Hay que desactivar SIP, como con yabai?
Sí: SkyLight, el framework que el propio macOS usa para los espacios, para leerlos y moverlos. No
requiere cambios en System Integrity Protection. Una actualización de macOS puede romper estas
llamadas. Si después hay una versión más nueva de SpaceDock, una ventana la ofrece.

### ¿Por qué los escritorios de mi Mac cambian de orden constantemente?
Normalmente por «Reorganizar Espacios automáticamente en función del uso más reciente»: desactívalo en
**Ajustes del Sistema → Escritorio y Dock → Mission Control**. Con esa opción activada, macOS
reordena los espacios cada vez que cambias, así que el orden guardado se desajusta incluso sin
cambiar de monitor. La otra causa es conectar o desconectar una pantalla, y eso lo arregla SpaceDock.

### ¿Cierra mis apps?
Nunca. Ocultar las apps que no están en el diseño solo las saca de pantalla completa y las minimiza.
Restaurar con apps faltantes abre las apps cerradas, pero empiezan de cero: SpaceDock no recupera lo
que tenían abierto (p. ej., las pestañas del navegador).

### Algo no se restauró. ¿Cómo lo informo?
Abre un [issue](../../issues/new) y adjunta `~/Library/Logs/SpaceDock.log` (barra de menús →
**Mostrar registro**). El registro tiene nombres de apps y números de ventana, sin títulos de
ventanas.

### ¿Cómo la desinstalo?
Cierra SpaceDock, borra la app y, si quieres, elimina `~/Library/Application Support/SpaceDock`,
`~/Library/Logs/SpaceDock.log` y el permiso:
```bash
tccutil reset Accessibility io.github.wiciow.spacedock
```

### ¿Puedo usarla en el trabajo?
Para uso no comercial, sí. El uso comercial necesita el permiso del autor: abre un issue.

## Privacidad

Todo se queda en tu Mac. Los diseños están en
`~/Library/Application Support/SpaceDock/layout-sets.json` (`layouts.json` en versiones anteriores
a 0.3), el registro en `~/Library/Logs/SpaceDock.log`. Los diseños guardados contienen nombres de
apps y títulos de ventanas (el título de una ventana del navegador es su pestaña abierta). La única
petición de red es la comprobación de actualizaciones (al arrancar y a diario): descarga
`appcast.xml` de la última versión de este repositorio (puedes desactivarla en Ajustes).

<details>
<summary><b>Compilar desde el código</b></summary>

```bash
tools/make-app.sh && open ~/Applications/SpaceDock.app
```

Firmar con tu propio certificado de firma de código mantiene el permiso de Accesibilidad entre
compilaciones: crea uno en Acceso a Llaveros (Asistente de certificados → Crear un certificado, tipo
«Firma de código») y pasa su nombre:

```bash
SPACEDOCK_SIGN_IDENTITY="My Code Signing" tools/make-app.sh
```

Las herramientas de línea de comandos para depurar (`list`, `save`, `restore-bridge`, `spmove`, …)
se ejecutan con el permiso de la app mediante `tools/run-in-app.sh <comando>`. Notas de diseño y
experimentos (en polaco): `docs/app.md`, `docs/experiments.md`. Imágenes del README:
`tools/readme/shots.sh`.
</details>

## Contribuir

¿Encontraste un error o tienes una idea? Abre primero un issue y luego un pull request. Las
traducciones son bienvenidas.

Para los fans de Neon Genesis Evangelion y Akira hay un huevo de Pascua.

## Apoyo

SpaceDock es gratis y seguirá siéndolo. Si te ahorra tiempo, puedes invitarme a un café. Es una
propina: no desbloquea funciones ni da prioridad a los issues.

<a href="https://ko-fi.com/wiciow"><img src="https://img.shields.io/badge/Ko--fi-Apoya%20SpaceDock-FF5E5B?logo=kofi&logoColor=white" alt="Apoya SpaceDock en Ko-fi"></a>

## Licencia

[PolyForm Noncommercial 1.0.0](LICENSE): SpaceDock es source-available (código fuente disponible),
no open source en el sentido de la OSI. Puedes leerlo, cambiarlo y usarlo para cualquier fin no
comercial (uso personal, estudio, proyectos personales, organizaciones benéficas, escuelas).
Venderlo o usarlo comercialmente requiere el permiso del autor: abre un issue.

Las partes de terceros incluidas conservan sus propias licencias: [Sparkle](https://sparkle-project.org)
(MIT), las fuentes de `assets/fonts` (SIL Open Font License, textos junto a ellas).
