# Fight Clash — juego de combate 2D (Godot 4.4)

**Fight Clash** es un juego de combate 2D desarrollado con Godot 4.4 para Android y PC. Incluye combates locales, personajes modulares en paquetes `.CHA`, cinco ranuras universales de habilidades y controles por mando o teclado.

El proyecto conserva una simulación de combate a 60 ticks fijos y una arquitectura modular en GDScript. Esta documentación describe cómo jugar, configurar partidas, crear personajes y ejecutar las pruebas.

## Firma de aplicaciones Windows (SmartScreen)

El workflow firma automáticamente `FightClash.exe` y `CharacterStudio.exe` con Authenticode **si** se configuran estos dos secretos del repositorio:

- `WINDOWS_SIGNING_CERTIFICATE_BASE64`: certificado de firma de código en formato PFX/P12 codificado en Base64.
- `WINDOWS_SIGNING_CERTIFICATE_PASSWORD`: contraseña del archivo PFX/P12.

El certificado debe ser de **Code Signing** y proceder de una autoridad de certificación reconocida por Windows. Un certificado autofirmado no elimina de forma fiable la advertencia de SmartScreen. La firma tampoco garantiza que SmartScreen deje de advertir inmediatamente: la reputación del archivo/editor puede tardar en establecerse.

Para preparar el secreto Base64 en PowerShell, después de obtener el certificado PFX de tu proveedor:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("certificado-codesign.pfx")) | Set-Clipboard
```
Pega ese contenido como `WINDOWS_SIGNING_CERTIFICATE_BASE64` y guarda la contraseña como `WINDOWS_SIGNING_CERTIFICATE_PASSWORD` en **GitHub → Settings → Secrets and variables → Actions**. Nunca subas el PFX ni su contraseña al repositorio.

Si no existen ambos secretos, la compilación continúa y publica los ejecutables sin firma (GitHub Actions lo advierte en el registro). El workflow verifica la firma cuando está configurada y empaqueta los ZIP después de firmar. El fusionador de memorias incluye un ejecutable independiente generado en Windows; no se firma con el paso opcional de los ejecutables del motor.

## Descargar Fight Clash

[**Todas las descargas (última compilación estable)**](https://github.com/kina155000-del/motor-peleas/releases/latest).

GitHub Actions publica en un mismo menú las versiones normales, las que incluyen los personajes del catálogo y la versión Web, verificadas para el mismo commit. La edición con personajes lleva el sufijo `-cha` y su APK se puede instalar junto a la normal. La publicación actual solo cambia después de que todos los archivos están listos y verificados.

| Plataforma | Normal | Personajes cargados |
|---|---|---|
| Android | `FightCha.apk` | `FightCha-cha.apk` |
| Android ligero | `FightCha-lite.apk` | `FightCha-lite-cha.apk` |
| Android TV / Google TV | `FightCha-tv.apk` | `FightCha-tv-cha.apk` |
| Fire TV Stick | `FightCha-Frt.apk` | `FightCha-Frt-cha.apk` |
| Windows | `FightCha-win.zip` | `FightCha-win-cha.zip` |
| Linux | `FightCha-lin.zip` | `FightCha-lin-cha.zip` |

La versión HTML está en `FightCha-web.zip`. También se incluyen los tres programas independientes para Windows: editor de personajes, editor de audio y fusionador IA. `Catalogo-Incluido.json` indica los personajes preinstalados y `SHA256SUMS.txt` permite comprobar todas las descargas.

Los enlaces previos de las etiquetas históricas `build-*`, `bundle-*` y `web-build-*` se conservan.

**Compatibilidad de las versiones Android:**

- `FightCha.apk` → instalar en Android (permitir "instalar apps desconocidas").
- `FightCha-lite.apk` → versión optimizada para móviles de bajos recursos; conserva todas las mecánicas.
- `FightCha-tv.apk` → Android TV / Google TV, API 21 o superior y ARM de 32 o 64 bits (compatible con OpenGL ES 3.0). Aparece en el lanzador de la TV; conecta un mando Bluetooth/USB para jugar. Tiene ID propio (`com.kina.motorpeleas.tv`) y mantiene sus partidas y personajes por separado; no sustituye ninguna APK móvil.
- `FightCha-Frt.apk` → Fire TV Stick/Fire TV con **Fire OS basado en Android**, ARM de 32 o 64 bits y OpenGL ES 3.0. Identificador separado `com.kina.motorpeleas.firetv`; utiliza un mando de juego Bluetooth/USB. No compatible con dispositivos que ejecuten Vega OS (no admite APK Android).

**Rendimiento móvil/TV:** los APK Android se compilan en modo release. Lite, Android TV y Fire TV rasterizan el juego a su resolución lógica original de 1280×720 antes de escalar a la pantalla; mantienen la física a 60 ticks/s, las mecánicas, archivos de personajes, efectos, animaciones, audio y las cuatro memorias originales de IA. Android normal conserva el renderizado a resolución de salida. El motor reutiliza dibujo estático, evita redibujar capas vacías, reduce operaciones repetidas de IA sin cambiar sus pesos y libera cachés de combate al salir al menú. El control remoto de TV puede recorrer los menús; conecta un mando de juego para combatir.
- `FightCha-win.zip` / `FightCha-lin.zip` → versiones para PC.

También en la pestaña **Actions → última ejecución → Artifacts**.

Para que cada APK se instale como actualización, CI exige una clave PKCS12 permanente. No genera claves temporales: si falta la configuración de firma, la compilación se detiene antes de exportar APKs. **No subas la keystore ni compartas sus contraseñas.**

Genera una sola vez una keystore nueva (JDK instalado). `keytool` solicitará la contraseña del almacén y la de la clave; usa la misma en ambas (pulsa Enter en la segunda solicitud para reutilizar la primera) y consérvala de forma segura:

```bash
keytool -genkeypair -v -keystore fightclash-release.keystore -storetype PKCS12 -alias fightclash -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Fight Clash,O=Fight Clash,C=EC"
base64 -w 0 fightclash-release.keystore
```

Confirma los datos del certificado cuando `keytool` lo solicite. En Windows, usa `keytool` de forma interactiva y después convierte el archivo con PowerShell:

Crea estos secretos en **GitHub → Settings → Secrets and variables → Actions → New repository secret**:

- `ANDROID_KEYSTORE_B64`: el texto base64 generado arriba.
- `ANDROID_KEYSTORE_PASSWORD`: la contraseña que escribiste en `keytool`.

La keystore debe tener una entrada de clave privada con alias `fightclash`. Conserva copias de seguridad seguras tanto del archivo `fightclash-release.keystore` como de su contraseña: si se pierde cualquiera de ellos, no se podrán publicar actualizaciones compatibles con las instalaciones firmadas con esa clave.

En Windows PowerShell, convierte el archivo con:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("fightclash-release.keystore")) | Set-Clipboard
```

Las APK anteriores se generaron con claves temporales distintas; Android no las puede actualizar con la nueva firma. Desinstala la versión anterior una vez e instala la nueva APK. Desde entonces, las cuatro variantes de APK se firman con la misma keystore persistente y CI verifica la firma, la huella SHA-256 del certificado, el identificador de paquete y el número de versión.

## Fight Clash Audio Studio (Windows)

Descarga `FightClash-Audio-Studio-Windows.zip`, extrae el ZIP completo y ejecuta `FightClash-Audio-Studio.exe`. Es una aplicación independiente: no necesita Python, un navegador ni instalar el motor. Abre los editores de audio HTML generados para Fight Clash como **datos**, sin ejecutar sus scripts; también acepta paquetes .CHA/ZIP. Permite escuchar sonidos, reemplazarlos, añadir variantes, modificar música y voces de fases, guardar un proyecto editable y exportar otro .CHA. El archivo original se conserva. No es necesario desactivar la seguridad de Windows para utilizar los editores HTML. Como otros ejecutables del proyecto, si no se ha configurado un certificado Authenticode, Windows puede advertir que el editor es de origen desconocido.

## Audio personalizado de personajes

Los efectos definidos en los paquetes de personajes se reproducen con voces independientes administradas por el Autoload global `AudioManager`. Cada voz de ataque queda asociada al luchador que la lanzó y se reproduce completa aunque acabe la animación, reciba daño o termine el asalto. Solo un nuevo ataque de ese mismo luchador sustituye las voces de su ataque anterior; los sonidos de carga, liberación e impacto de una misma habilidad no se cortan entre sí. Al terminar la ronda, en el mismo tick en que aparece el nombre del ganador, comienza su voz de victoria (`win`); solo tras su final comienza la derrota del perdedor (`ko`), incluidas las variantes de fase. Las voces de combate anteriores continúan completas en paralelo, sin retrasar los diálogos de resultado. El menú o la siguiente ronda esperan todos los sonidos pendientes; los eventos ausentes se omiten. En combates normales la música se mantiene en bucle durante pausas, resultados y revancha, y se detiene al salir a otra pantalla. La canción no se reinicia entre asaltos. En laboratorio IA vs IA y torneo de entrenamiento se detiene al haber un ganador del combate (o al abandonar la arena), sin interrumpir las voces; cada nuevo cruce elige la música de los personajes actuales o la lista global. Al salir o reiniciar deliberadamente el combate se limpian los reproductores de efectos.

- Hasta 64 voces de ataque y 64 efectos restantes, en reservas independientes.
- Si se alcanza el límite, se rechaza el sonido nuevo; no se corta una voz de otro luchador.
- Cada efecto se reproduce una sola vez (sin bucle accidental) y su reproductor se libera al terminar o al limpiarse su propietario.
- Se conservan los eventos y variantes aleatorias de los paquetes `.CHA`.
- El control de volumen de efectos sigue aplicándose a las voces personalizadas.

## Controles por defecto

| Acción | Mando (PS4 / genérico) | Jugador 1 (teclado) | Jugador 2 (teclado) |
|---|---|---|---|
| Mover | Stick izq. / cruceta | A · D | ← → |
| Saltar | X (cruz) / A, o dos toques ↑ | W · Espacio | ↑ |
| ataque_1 | Cuadrado / X | J | , |
| ataque_2 | Triángulo / Y | K | . |
| ataque_3 | Círculo / B | L | / |
| ulti | R1 / RB | U | ; |
| escudo | L1 / LB | I | ' |
| dash | L3 (pulsar stick izq.) | Shift | 0 del teclado numérico |
| Apuntar proyectiles | Stick derecho | W/S + A/D para diagonales | ↑/↓ + ←/→ para diagonales |

Con stick izquierdo o cruceta, **dos toques rápidos**: ↑ salta, ← → hace dash en esa dirección y ↓ (mantener) levanta el escudo. Hay **doble salto**. R2 también lanza la ulti y L2 también cubre. El stick derecho apunta y muestra una línea de puntos hacia donde irá el disparo. En **Controles** hay un probador que muestra lo que envía cada mando.

Todo es reasignable en **Controles** y se guarda por jugador. Pausa: `Esc` / Start. Hitboxes: `F3` / Select.
Mando asignado por jugador: *Automático* (J1 = mando 0, J2 = mando 1), *Cualquiera* o un número.

Navegación de menús con mando Bluetooth/USB: cruceta o stick izquierdo para mover el foco, A/Cross para confirmar y B/Circle para cancelar. En combate, B conserva el ataque 3; únicamente cancela o vuelve desde la pausa y el menú de resultado. Start/Esc abre y cierra la pausa, y vuelve desde el resultado. Los menús de pausa/resultado mantienen el foco dentro de sus propias opciones. Android TV/Fire TV también aceptan la cruceta y el botón central del control remoto para navegar; para combate completo conecta un mando de juego. Las pruebas automáticas usan eventos de mando reales del sistema de entrada de Godot (inyectados), no un dispositivo físico.

La [edición completa](docs/CHARACTER_CATALOG.md#edición-completa-personajes-incluidos) se publica aparte cuando hay paquetes en el catálogo, y la [edición Web/HTML](docs/WEB_BUILD.md) se exporta también como ZIP para alojar sin instalar la aplicación.

## Personajes destacados

- **Operador**: luchador táctico de media distancia. A1 pistola, A2 escopeta, A3 lanzamisiles y ulti **Lluvia de balas** (16 proyectiles que puedes seguir guiando mientras están en vuelo). Su defensa cambia directamente a una pose con escudo antidisturbios blindado, sin burbuja genérica.

## Hacia dónde miran

Los luchadores (también la CPU y los aliados) miran hacia donde apuntan o caminan; sin indicar ninguna dirección vuelven a mirar al rival. Los ataques y el escudo salen hacia ese lado, así que un escudo de espaldas no protege. La CPU encara a su objetivo al atacar o cubrirse.

## Modo 3 contra 3 (relevos)

En el selector, activa **EQUIPOS 3 VS 3** (2 jugadores, contra la CPU o CPU vs CPU). Con **A** se añade cada peleador a la lista de tres de su panel, y con **B** sobre uno ya elegido (o tocando su hueco) se quita. Contra la CPU, al completar tu equipo el mismo mando elige el del rival; si pulsas **PELEAR** antes, los huecos se llenan al azar. Se juega a una sola ronda.

- Relevos: **cruceta ◀ / ▶** del mando (**Q / E** y **[ / ]** en teclado), configurables en Controles. En este modo se mueve con el stick.
- Quien espera conserva vida, ulti y fase, y recupera poco a poco la mitad del daño recibido (la parte roja de su barra).
- Tras un K.O. entra el siguiente; pierde el equipo que se queda sin peleadores.

## Mapas instalables (.CHA)

Se importan igual que los personajes: **Personajes y mods → Importar .CHA / ZIP**. Aparecen en el selector de escenarios y se eliminan desde esa misma pantalla.

Un mapa es un ZIP renombrado a `.cha` con:

- `stage.json`: obligatorio, con el mismo formato que los de `stages/` (`id`, `name`, `author`, tema, plataformas, peligros, gravedad, clima…).
- Una imagen de fondo opcional (PNG, JPG, WEBP o SVG; 1280×720 recomendado), indicada en `"background": "fondo.png"`.

No debe llevar `manifest.json`, que es lo que identifica a un personaje. Hay un ejemplo en `samples/mapa_ejemplo/` y ya empaquetado en `samples/mapa_ejemplo.cha`.

## Puntería de proyectiles

Sin apuntar, si un tiro recto pasaría por arriba o por debajo del rival que tienes delante (hasta 40°), sale inclinado hacia él. La dirección se puede corregir mientras se prepara el disparo, y la línea de puntos también aparece al apuntar arriba o abajo con teclado o cruceta. Apuntar a mano siempre manda; los tiros parabólicos y los teledirigidos no cambian. La ayuda se activa o desactiva con **AUTO APUNTADO** en Configuración o en Controles.

En **Controles** se elige el jugador y, en la vista de mando, qué función hace cada botón (incluidos LT/L2 y RT/R2); en la vista de teclado se cambia la tecla de cada acción.

## Eventos del escenario y opciones de partida

En CONFIGURACIÓN se activa cada evento aleatorio: meteoritos, rayos, terremotos, gravedad baja, tornado, géiseres, bombas y ventisca. Los botiquines son un ajuste aparte (apagado de fábrica) y **ULTIS: NO** desactiva las ultis de jugadores y CPU. El mapa **Volcán** entra en erupción cada 15 segundos (las rocas de lava solo caen con los eventos encendidos) y en el **Ring de Boxeo** el público reacciona a los golpes y celebra al ganador. **CANCIONES ALEATORIAS** permite elegir cuáles de las pistas generales pueden sonar; la música propia de cada personaje no cambia.

En **Falla Sísmica** el terremoto es el evento principal: tras el aviso, el piso se parte en dos y caer en la grieta es KO. En **Isla en el Océano** caer al agua es perder; llegan marejadas (se saltan) y tsunamis (hay que subir a las pasarelas). Estos dos eventos son parte del mapa y no dependen del ajuste de eventos aleatorios; la frecuencia sí les afecta.

**Avenida Destructible** es una calle en cinta: la vista avanza cuando los luchadores se desplazan. Los carros se empujan caminando y se lanzan con **escudo + ataque 1** estando pegado a ellos. Las paredes y edificios son fijos; al destruirlos dejan escombros que sí se pueden lanzar igual. Todo se puede pisar y se destruye a golpes o disparos, y sus restos quedan en el suelo hasta el final de la ronda. El daño se ve en cuatro fases: intacto, rayado, muy dañado y a punto de romperse (con humo y fuego). Los obstáculos se reparten al azar en cada ronda y de vez en cuando cae un carro o una pared nueva (`random_props`). En este mapa no caen eventos aleatorios. Un escenario usa `scroll_length` (ancho total) y `props` (`car`, `wall` o `building` con su posición `x`); la lógica está en `scripts/stage_props.gd`.

Al ganar el combate hay una **cinemática de victoria** (cámara al ganador, saltos, confeti y marcador) que se salta con cualquier botón o toque. Se apaga en CONFIGURACIÓN con **CINEMÁTICA FINAL**; el torneo IA no la usa.

## Eventos visuales personalizados

Los scripts `.CHA` pueden emitir `ring`, `burst`, `lightning`, `smoke`, `shards` y `glitch` con color, tamaño, duración y desplazamiento configurables. La cantidad de eventos y su duración están limitadas para proteger el rendimiento.

Ejemplo: `{"act":"visual_event","event":"lightning","color":"#9fe8ff","size":72,"duration":30}`.

## Hitboxes anatómicas configurables

Cada personaje recibe zonas de impacto independientes para cabeza, torso, brazos, piernas y pies. Se pueden ajustar en `character.json`, por skin o por fase; también funcionan en personajes de código, rigs, stickman y paquetes `.CHA`. Los personajes antiguos reciben una distribución anatómica proporcional automáticamente. En el modo de depuración (F3) se dibujan las zonas con sus nombres.

Formato, coordenadas y límites: [docs/ANATOMICAL_HURTBOXES.md](docs/ANATOMICAL_HURTBOXES.md).

Las skins también admiten piezas corporales visuales independientes (`body_parts`), con sprites y animaciones propios, unión a huesos del rig, pivotes y capas. Consulta [docs/MODULAR_BODY_PARTS.md](docs/MODULAR_BODY_PARTS.md).

## Mecánicas implementadas

- Simulación a **60 ticks fijos**, tiempos en **frames** (determinista, preparada para online).
- Ataques con startup / active / recovery, cooldown, coste de energía, hitstop, buffer de entrada
  y **cancelación al conectar** (ataque_1 → 2 → 3 → ulti), combos con escalado de daño.
- Guardia con **parry** (ventana inicial), medidor de guardia y *guard break*.
- **Dash terrestre y aéreo**: impulso en la dirección del movimiento (o hacia donde mira), duración de 10 ticks y enfriamiento de 42 ticks; reasignable en teclado y mando.
- Daño por tipos y familias, resistencias, vulnerabilidades e inmunidades; efectos `slow`, `burn`, `poison`, `bleed`.
- Proyectiles (con `pierce`), multi-golpe (`max_hits`/`rehit`), avance (`lunge`).
- **Choque de bolas de energía y poderes elementales:** si dos proyectiles de luchadores rivales se cruzan a la vez, ambos desaparecen y estallan en los colores de sus ataques. Cada luchador pierde exactamente (daño bruto A + daño bruto B) / 2 de vida, sin bloqueo, reflejo ni multiplicadores; por ejemplo 100 + 200 → 150 cada uno. Los rayos continuos siguen con su mecánica propia de 5 s / 500. Las bolas de energía, magia, elementos, sonido y poderes psíquicos de paquetes existentes funcionan automáticamente. El campo opcional booleano `projectile.clashable` permite incluir otras bolas ficticias o excluir un proyectil especial. Los meteoritos ininterceptables no participan.
- **Entidades dinámicas** creadas por habilidades (`"kind": "spawn"`): torreta, muro, trampa, zona e invocación (ver abajo).
  Límites actuales del motor: `max_alive` de 1–50 por habilidad, hasta 200 entidades por luchador y 400 en total. Hay hasta 1500 proyectiles simultáneos (750 por luchador).
- NPC con IA básica y pantalla de selección para dos jugadores independientes.
- Formatos de partida: una ronda o series al mejor de 3, 5 y 7; la energía de la ulti se conserva entre asaltos.
- Regeneración gradual de vida y carga automática de energía durante el combate; la pausa de cierre de ronda no concede regeneración adicional.
- Temporizador configurable: sin límite o con límite de 99 segundos. El modo ilimitado es el predeterminado.
- **Pantalla única estilo consola**: J1 a la izquierda, menú al centro y J2 a la derecha. En cada lado, ↑ ↓ elige la fila (luchador, skin, color), ← → la cambia, A confirma y B vuelve o abre el menú central (también Start). No hay controles táctiles de combate.

**Orden de resolución de un impacto:** invulnerabilidad → bloqueo/parry → inmunidades →
resistencias/vulnerabilidades → daño (con escalado de combo) → empuje y estados.

## Importación de carpetas

En **Personajes y mods → Importar carpeta** puedes elegir una carpeta completa. El motor busca archivos `.CHA` y `.ZIP` en todas sus subcarpetas, también con extensiones en mayúsculas, e intenta instalar los paquetes compatibles. Los incompatibles se omiten sin frenar el lote y se muestran por nombre al terminar. Los demás tipos de archivo se ignoran. Los permisos se pueden confirmar juntos. Tanto para un personaje como para una carpeta, pulsa «Ver permisos» para desplegarlos; los botones de aprobación quedan fijos fuera de la lista desplazable. Entre paquetes con el mismo ID se elige la versión más reciente y no se reemplaza una versión instalada por una anterior. En Android, selecciona una carpeta local accesible y permite el acceso a archivos si el sistema lo solicita.

## Formato `.CHA`

ZIP renombrado (máximo 512 MB comprimido, 20 000 entradas y 2 GB descomprimidos). Ejemplo completo en `samples/sombra/` (ya empaquetado como `samples/sombra.cha`)
y en `characters/`. Estructura:

```
personaje.cha
├── manifest.json        id, name, version, api_version, author
├── character.json       stats, resistencias, color, retrato y ranuras
├── attacks/*.json       ataque_1, ataque_2, ataque_3, ulti
├── defenses/escudo.json guardia
├── assets/portraits/profile.png   (retrato 1:1, PNG/WebP/JPG/SVG, se reduce a 512 px)
├── assets/skins/…       sprites y efectos visuales propios por skin (opcional)
└── audio/…              efectos, voces y música (opcional)
```

Las cinco ranuras (`ataque_1`, `ataque_2`, `ataque_3`, `ulti`, `escudo`) son obligatorias. Si falta el
retrato se usa uno genérico y se muestra un aviso. Para empaquetar: `cd carpeta && zip -r ../mi_personaje.cha .`

**Validación al importar:** extensión y tamaño (≤ 512 MB comprimidos), ZIP válido, rutas seguras (sin `..`, `/` inicial,
`\` ni `:`), ≤ 20 000 entradas, JSON ≤ 16 MB, `api_version` compatible y rangos de balance
(vida 1–5000, daño ≤ 400 por golpe / 900 la ulti, hasta 1024 frames por hoja, etc.). Los errores se muestran en pantalla.
Nada se extrae a disco ni se ejecuta código.

### Animaciones propias por código, assets o modo híbrido

Cada personaje puede elegir su sistema visual desde `character.json` (también se admite como valor predeterminado en `manifest.json`):

- `"visual_mode": "assets"`: usa las hojas de sprites de sus skins; es el modo predeterminado para paquetes antiguos.
- `"visual_mode": "code"`: dibuja el personaje desde `code_visual`, con frames propios para idle, caminar, salto, cada ataque, recibir daño, guardia y KO.
- `"visual_mode": "hybrid"`: usa el sprite si existe para el estado actual y completa los estados que falten con `code_visual`.

Ejemplo mínimo:

```json
{
  "visual_mode": "hybrid",
  "code_visual": {
    "idle": {
      "fps": 6,
      "loop": true,
      "frames": [
        [
          {"type": "circle", "x": 0, "y": -105, "r": 13, "color": "#ffd166"},
          {"type": "rect", "x": -14, "y": -88, "w": 28, "h": 48, "color": "#3867d6"}
        ],
        [
          {"type": "circle", "x": 0, "y": -108, "r": 13, "color": "#ffd166"},
          {"type": "rect", "x": -14, "y": -91, "w": 28, "h": 48, "color": "#3867d6"}
        ]
      ]
    },
    "walk": {
      "fps": 12,
      "loop": true,
      "frames": [
        [{"type": "rect", "x": -16, "y": -45, "w": 32, "h": 43, "color": "#3867d6"}],
        [{"type": "rect", "x": -16, "y": -48, "w": 32, "h": 43, "color": "#3867d6"}]
      ]
    },
    "ataque_1": {
      "fps": 12,
      "loop": false,
      "frames": [
        [{"type": "line", "x": 8, "y": -65, "x2": 35, "y2": -58, "w": 8, "color": "#ffd166"}],
        [{"type": "line", "x": 8, "y": -65, "x2": 65, "y2": -58, "w": 8, "color": "#ffd166"}]
      ]
    }
  }
}
```

Estados admitidos: `idle`, `walk`, `air`, `hit`, `guard`, `ko`, `attack` y las ranuras `ataque_1`, `ataque_2`, `ataque_3`, `ulti`. Las coordenadas se miden en píxeles respecto al centro de los pies; Y negativo apunta hacia arriba. Cada frame admite hasta 128 primitivas: `rect`, `circle`, `line` y `polygon`. Se validan tamaños, tipos y rangos; el paquete no ejecuta GDScript arbitrario. Los frames de ataque se sincronizan con startup, active y recovery. Los estados sin definición usan idle o el dibujo procedural de respaldo.

### Assets por personaje: skins, sprites, sonidos y música

Todo es **opcional**: un personaje sin assets se dibuja con formas y suena en silencio, y si un asset falla
(falta, está corrupto, pesa demasiado…) se muestra un aviso, se usa el respaldo y el combate sigue.
Los assets son solo presentación: **no alteran la simulación** (mismo resultado con cualquier skin o sonido).
Ejemplo completo: `characters/arcano/` (carpeta) y `samples/sombra.cha` (ZIP con WAV + OGG + MP3).
`python3 tools/gen_characters.py` los regenera (usa `tools/gen_assets.py`). El generador también crea recursos visuales y sonoros propios para Cronos y Titán sin sobrescribir sus ataques, fases ni scripts.

Se declaran en `character.json`:

```json
{
  "skins": [
    { "id": "default", "name": "Clásica", "color": "#5aa9ff", "tint": "#a6cfff",
      "portrait": "assets/portraits/profile.png", "scale": 1.0, "anchor": [0, 0],
      "sprites": {
        "idle":  { "file": "assets/skins/base/idle.png",  "frames": 4, "fps": 6 },
        "walk":  { "file": "assets/skins/base/walk.png",  "frames": 6, "fps": 12 },
        "air":   { "file": "assets/skins/base/air.png",   "frames": 2, "fps": 4 },
        "hit":   { "file": "assets/skins/base/hit.png",   "frames": 2, "fps": 8 },
        "guard": { "file": "assets/skins/base/guard.png", "frames": 2, "fps": 6 },
        "ko":    { "file": "assets/skins/base/ko.png",    "frames": 3, "fps": 7 } },
      "attacks":     { "ataque_1": { "file": "…", "frames": 5, "fps": 12 } },
      "projectiles": { "ataque_1": { "file": "…", "frames": 4, "fps": 12 } },
      "entities":    { "ulti":     { "file": "…", "frames": 4, "fps": 8 } },
      "props":       { "shield": { "file": "assets/skins/base/escudo_prop.png", "frames": 1, "fps": 1 } },
      "effects":     { "shield": { "file": "assets/skins/base/escudo_fx.png", "frames": 6, "fps": 12 },
                       "parry": { "file": "assets/skins/base/parry.png", "frames": 4, "fps": 16 },
                       "dash": { "file": "assets/skins/base/dash.png", "frames": 5, "fps": 14 },
                       "guard_break": { "file": "assets/skins/base/guard_break.png", "frames": 5, "fps": 12 },
                       "hit_flash": { "file": "assets/skins/base/hit_flash.png", "frames": 3, "fps": 12 },
                       "ko_effect": { "file": "assets/skins/base/ko_fx.png", "frames": 6, "fps": 10 } } },
    { "id": "hielo", "name": "Hielo", "base": "default", "tint": "#9fe8ff",
      "portrait": "assets/skins/hielo/portrait.png" }
  ],
  "sounds": {
    "jump": "audio/jump.ogg",
    "hit":  ["audio/hit.ogg", "audio/hit2.ogg"],
    "ataque_2": "audio/fuego.ogg", "ataque_2_hit": "audio/crepitar.ogg"
  },
  "music": "audio/musica.ogg"
}
```

**Escudos físicos propios:** declara `props.shield` en una skin para dibujar una hoja de sprite como el objeto que sostiene el personaje. Tiene prioridad sobre el escudo procedural y sobre `effects.shield`, evitando que se superpongan. Para un escudo dibujado por código, usa `visual_mode: "code"` y define el estado `guard` en `code_visual`; en personajes con dibujo especial como Operador, el prop de skin sustituye su escudo procedural.

**Skins** (hasta 64). Si no declaras ninguna, existe una skin `default` implícita. Una skin puede usar `"base": "<id anterior>"`
para heredar sus hojas y cambiar solo `tint` (tinte multiplicativo: dibuja los sprites en grises y una hoja sirve para muchas skins),
`color` (color de las formas de respaldo y del retrato sin imagen), `portrait`, `scale` (0.25–4) o `anchor`.
En la pantalla de selección cada jugador cambia de skin con los botones ◄ ► de su panel o con **escudo**.

**Sprites y efectos.** Una imagen PNG/WebP/JPG por animación con los `frames` cuadros iguales en horizontal (máx. 1024 cuadros, 16384×16384 px).
El personaje mira a la **derecha**; el anclaje es el **centro de los pies**; 1 px del sprite = 1 px del juego (el hurtbox mide
`stats.width × stats.height`). Estados: `idle`, `walk`, `air`, `hit`, `guard`, `ko` (y `attack` genérico). `idle`, `walk`, `air` y
`guard` hacen bucle; `hit` y `ko` no. En `attacks.<ranura>` (`ataque_1`…`ulti`) el ataque reparte sus cuadros a lo largo de
*startup + active + recovery*, así la animación queda sincronizada con los frames de juego. `projectiles.<ranura>` anima los
proyectiles (y los disparos de torretas) de esa ranura y `entities.<ranura>` las entidades que crea (tamaño nativo, anclaje en la base).
Si a un estado le falta hoja se usa `idle`; si no hay ninguna, el personaje se dibuja con formas. Cada skin puede declarar `effects.shield`, `effects.parry`, `effects.dash`, `effects.guard_break`, `effects.hit_flash` y `effects.ko_effect`. Son hojas horizontales con `file`, `frames`, `fps` y `loop`; se dibujan sobre el luchador y, si faltan, el motor conserva los efectos de respaldo.

**Sonidos.** Formatos `.ogg`, `.wav` (PCM 16 bits) y `.mp3`; máx. 64 MB cada uno, hasta 1000 archivos. Cada evento admite un archivo o
hasta 4 variantes (se elige una al azar). Eventos: `jump`, `hurt` (al recibir daño), `hit` (golpe conectado),
`block`, `parry`, `guard_break`, `ko`, `intro`, `win`, `escudo` (al levantar la guardia), `dash` (al impulsarse), una por ranura al lanzarla
(`ataque_1`, `ataque_2`, `ataque_3`, `ulti`) y `<ranura>_hit` para un sonido de impacto propio de esa habilidad (si falta, suena `hit`).
`music` (máx. 256 MB) suena en bucle durante el combate: la del jugador 1 o, si no tiene, la del 2. Los volúmenes están en
`Game.sfx_volume` / `Game.music_volume`. El motor reserva 10 voces y limita la repetición de un mismo evento.

**Seguridad.** Se aplican rutas de hasta 1024 caracteres, un directorio central ZIP de hasta 64 MB y, además: tamaño **descomprimido**
real de cada entrada (≤ 256 MB) y total (≤ 2048 MB), verificado antes de cargar recursos (anti zip-bomb). La importación copia el
paquete en bloques de 1 MiB para no duplicarlo completo en RAM. También se validan formatos, dimensiones y cuadros, con un
presupuesto de 1 GB de texturas por skin. Los recursos se decodifican bajo demanda (solo los dos personajes en combate permanecen en memoria).

### Habilidades que crean entidades (`"kind": "spawn"`)

La ranura sigue siendo la misma (`ataque_1`…`ulti`); lo que cambia es lo que hace la habilidad. Ejemplo: `characters/ingeniero/`.

| `entity` | Comportamiento | Campos de `spawn` que usa |
|---|---|---|
| `turret` | Dispara al rival dentro de su alcance. Tiene vida. | `projectile` (obligatorio), `interval`, `range`, `hp`, `arm` |
| `barrier` | Bloquea el paso del rival (se salta por encima) y absorbe proyectiles. Tiene vida; los golpes cuerpo a cuerpo la dañan. `damage` puede ir vacío. | `hp`, `w`, `h` |
| `trap` | Se arma tras `arm` frames y golpea una sola vez al rival que la pisa. | `arm`, `w`, `h` |
| `zone` | Área persistente que golpea cada `interval` frames mientras el rival está dentro. | `interval`, `arm`, `w`, `h` |
| `summon` | Camina hacia el rival y lo golpea cada `interval` frames. Tiene vida. | `speed`, `interval`, `hp` |

Comunes: `duration` (frames, 20–900), `x` (distancia delante del luchador), `w`, `h`, `max_alive` (1–50), `count` (1–20) y `color`.
El daño, empuje, aturdimiento y efectos salen de los campos normales del ataque (`damage`, `knockback`, `hitstun`, `effects`).
Una barrera con `spawn.persistent: true` dura hasta ser destruida o terminar la ronda; no se reemplaza al llegar a los límites de entidades. Por defecto es sólida para ambos luchadores (también el dueño) y apilable: `spawn.solid` y `spawn.stackable` permiten configurar ese comportamiento. Cada nueva colocación sobre una columna se alinea con la anterior; los bloques pueden servir de plataformas. Un muro no persistente conserva su comportamiento anterior salvo que declare `solid: true`.
El daño de las entidades repetitivas no tiene tope de balance (solo se rechazan valores absurdos, mayores de 10 millones).

## Clima y viento en los escenarios

Cualquier escenario (también los de un `.CHA`) puede llevar:

```json
"weather": { "type": "snow", "intensity": 1.0 },
"wind": { "force": 1.5, "period": 480, "alternate": true }
```

- `weather.type`: `rain`, `storm`, `snow`, `fog`, `sand`, `leaves`, `petals` o `embers`. Es solo visual; `intensity` va de 0.2 a 2.
- `wind.force`: de -4 a 4 (negativo sopla a la izquierda). Empuja a los luchadores; en el suelo llega un tercio.
- `wind.period`: ticks de cada ráfaga (0 = constante). Con `alternate`, cambia de lado en cada ráfaga.

## Configuración de partida y reglas de recuperación

En la pantalla de selección se define el formato de la serie y el temporizador. En modo ilimitado el HUD muestra `∞`; en modo limitado se utiliza el reloj de 99 segundos. La energía de la ulti se mantiene entre rondas de una misma serie. La curación y la carga pasivas avanzan durante el combate, no durante la presentación de fin de ronda.

## Compilar y probar desde el código

Se requiere Godot **4.4.1** (renderer Compatibility / GL Compatibility). Abre `project.godot` desde el Project Manager de Godot para ejecutar el juego. Para validar la lógica y las pantallas en modo headless:

```bash
godot --headless --path . res://tests/smoke.tscn
```

La integración continua ejecuta la prueba de humo y exporta Android, Windows y Linux al subir cambios a `main`. Los archivos exportados se publican como artefactos de GitHub Actions y, cuando corresponde, como una Release automática.

## Estructura del código

```
scripts/game.gd         estado global          scripts/fighter.gd     máquina de estados por frames
scripts/controls.gd     entrada y mapeo        scripts/combat.gd      reglas de daño
scripts/char_db.gd      catálogo, validador,   scripts/npc_brain.gd    IA
                        carga de skins/audio   scripts/sfx.gd          efectos y música
scripts/fight_screen.gd bucle, rondas, hits    scripts/*_screen.gd    pantallas
tests/smoke.gd          prueba de humo (CI)
```

## Hoja de ruta

La hoja de ruta activa está organizada en cuatro fases: (1) estabilización, coherencia de límites y pruebas de combate; (2) motor visual con partículas, auras, ondas y articulaciones; (3) agarres, lanzamientos, combos aéreos, remates e IA; (4) escenarios seleccionables y herramientas de edición/laboratorio. La Fase 2 ya incluye un emisor declarativo de partículas con límites de 1200 activas, 64 por emisión, vida, velocidad, gravedad y tamaño acotados; las demás funciones se incorporarán por etapas. Cada función se considerará disponible solo cuando tenga implementación, pruebas y documentación.

## Pendiente (siguientes etapas del diseño)

Entidades que se puedan controlar por órdenes o que dañen al propio equipo (2 contra 1),
API de scripts con sandbox para mods, tipos de daño registrables por mods, efectos visuales de impacto por personaje,
pantalla de opciones de volumen, multijugador online.

## Permisos y scripts de mods

El `manifest.json` declara `"permissions"`: `spawn`, `heal`, `damage`, `status`, `movement`. Al importar un `.CHA` que pide
permisos se muestra una pantalla de confirmación; sin permiso, el paquete se rechaza (p. ej. usar `spawn` o una acción de script).

`character.json` puede listar hasta 32 archivos JSON de reglas y 500 reglas en total. Cada regla admite hasta 100 acciones. Son **reglas JSON**, no código:

```json
{ "rules": [ { "on": "hurt", "if": {"hp_lt": 0.3}, "cooldown": 900,
               "do": [ {"act": "status", "type": "armor", "duration": 300, "strength": 0.4} ] } ] }
```

- Eventos: `round_start`, `tick` (con `every`), `cast` (con `slot`), `hit`, `hurt`, `block`, `parry`, `ko`.
- Acción visual `particles` (permiso `visual`): `count` (1–64), `life` (2–180), `speed` (0–24), `gravity` (-1.5–1.5), `size` (0.5–12), `spread` (0–2π), `color` hexadecimal y desplazamiento. Tope global: 1200 partículas. La acción `aura` crea un halo persistente ligado al luchador, con radio, intensidad, pulso y duración configurables; máximo 4 por personaje y 8 en combate.
- Condiciones: `hp_lt`, `hp_gt`, `energy_gte`, `combo_gte`, `airborne`, `enemy_dist_lt/gt`, `has_status`, `enemy_has_status`, `var_gte`.
- Acciones: `heal`, `energy` (permiso `heal`), `damage`, `status` (`slow`, `burn`, `poison`, `bleed`, `haste`, `might`, `armor`, `regen`),
  `knockback`, `teleport` (`movement`), `add_var`.
- Sandbox: máximo 1000 acciones por tick y por personaje; tras 5 infracciones de presupuesto el script se desactiva y se registra en `user://mod_log.txt`.

## Determinismo y depuración

Toda la aleatoriedad del combate sale de una semilla (`Game.match_seed`; 0 = aleatoria). Mismas entradas + misma semilla ⇒ mismo
`state_hash()` (verificado en la prueba automática). Con **F3 / Select** se muestran hitboxes y un panel con tick, semilla, hash,
estados, entidades, estadísticas de scripts y registro de eventos.

## Clones y tiempo detenido

- **Clon** (`"entity": "clone"` dentro de `spawn`, permiso `spawn`): copia translúcida del dueño que camina hacia el rival y lo golpea con el daño de la
  habilidad. Admite `count` (1–20, ≤ `max_alive`) y `spread`. Ejemplo: `characters/cronos/`.
- **Tiempo detenido** (`"timestop": 1–180` fotogramas en cualquier ataque, o acción de script `timestop`; permiso `time`): el rival, sus proyectiles
  y entidades quedan congelados y el reloj de la ronda se pausa; solo actúa el que lo lanzó. El coste y enfriamiento de la habilidad controlan su uso.


### Transformaciones, corrupción y manipulación visual (API de scripts)

Los paquetes pueden declarar el permiso `visual` para cambiar la presentación sin alterar las reglas de daño ni la identidad mecánica del personaje. Los efectos son temporales y vuelven automáticamente a su estado anterior; `restore_visual` los cancela de inmediato.

Acciones disponibles en `do`:

```json
[
  {"act":"phase","to":"coloso"},
  {"act":"visual_form","target":"self","style":"electric","tint":"#70eaff","scale":1.2,"duration":420},
  {"act":"corrupt","target":"enemy","style":"digital","level":3,"duration":360},
  {"act":"set_skin","target":"self","skin":"eclipse","duration":300},
  {"act":"copy_skill","slot":"ulti","duration":240},
  {"act":"disguise","target":"enemy","duration":240},
  {"act":"afterimage","count":5,"duration":28,"color":"#b58cff"},
  {"act":"portal","target":"self","mode":"behind_enemy"},
  {"act":"cinematic","frames":100,"title":"MUTACIÓN DESATADA"},
  {"act":"restore_visual","target":"enemy"}
]
```

- `visual_form`: estilos `aura`, `glitch`, `shadow`, `fire`, `ice`, `electric` y `normal`; admite tinte, escala y duración.
- `set_skin`: cambia temporalmente a una skin declarada en el propio paquete del objetivo.
- `copy_skill`: copia la última ranura de ataque usada por el rival en una ranura propia durante un tiempo limitado; no copia estados ni estadísticas.
- `corrupt`: corrupción progresiva de nivel 1–3, con estilos `digital`, `dark`, `infected`, `ice` y `stone`.
- `disguise`: el objetivo adopta temporalmente la skin visual del personaje que ejecuta la regla. No copia sus estadísticas ni ataques.
- `afterimage`: crea hasta 8 siluetas residuales.
- `portal`: teletransporta al objetivo detrás de su rival o mediante un desplazamiento.
- `cinematic`: presenta barras cinematográficas y un rótulo durante un máximo de 240 frames.
- `phase`: reutiliza el sistema de fases ya existente para cambiar estadísticas y ranuras; puede combinarse con `visual_form`.

Una fase puede declarar `duration` (ticks, 0 = sin vencimiento), `flight` (requiere permiso `movement`) y `protection_ticks` (hasta 3600 ticks de inmunidad al daño y estados negativos desde su entrada). Una fase temporal restaura la base al vencer. Las skins pueden declarar sprites opcionales `fly` (suspendido) y `fly_move` (desplazamiento): no reemplazan las animaciones de salto, ataque o daño. Sin esos sprites se conserva la animación aérea anterior.

Con el permiso `heal`, `character.json` admite `"revive": {"chance": 0.35, "fraction": 0.4, "grace": 60}`: un intento por ronda al recibir daño letal, vida restaurada como fracción del máximo y gracia en ticks. Las skins pueden incluir `effects.revive` y el personaje `sounds.revive`.

Los clones siguen disponibles como entidad `clone` dentro de `spawn`; las animaciones propias siguen declarándose mediante hojas de sprites o `code_visual`. Todos estos recursos son declarativos: el paquete no ejecuta GDScript arbitrario.

### Eventos ambientales y curación avanzada (API de scripts)

Los paquetes pueden declarar el permiso `environment` para usar `set_background`, `shake_zone` y `break_structure`. El permiso `spawn` habilita `spawn_structure`; el permiso `heal` habilita `heal_percent`, `heal_area` y `heal_all`.

Ejemplos de acciones en `do`:
```json
[
  {"act":"heal_percent","target":"self","amount":0.5},
  {"act":"heal_area","amount":0.5,"radius":260},
  {"act":"heal_all","amount":1.0},
  {"act":"set_background","theme":"storm"},
  {"act":"shake_zone","radius":300,"strength":12,"frames":45},
  {"act":"break_structure","radius":260},
  {"act":"spawn_structure","w":120,"h":150,"hp":350,"duration":600}
]
```

Los porcentajes de curación se calculan sobre la vida máxima. Los escenarios admitidos son `night`, `sunset`, `storm`, `void` y `forest`. Las acciones están limitadas por el validador y el presupuesto de scripts; no ejecutan código externo.


### Transformaciones por pieza en `code_visual`

Cada primitiva de un frame puede declarar transformaciones locales independientes:
`scale_x` y `scale_y` (0.1–3.0), `rotation` en grados (-180–180), y
`pivot_x` / `pivot_y` para definir el punto de giro. Los campos son opcionales
y conservan el dibujo anterior cuando se omiten. Se aplican por pieza y no
alteran las cajas de combate ni la física del personaje.

```json
{
  "type": "rect",
  "x": -12, "y": -60, "w": 24, "h": 48,
  "scale_x": 1.2, "scale_y": 0.8,
  "rotation": -18,
  "pivot_x": 0, "pivot_y": -60,
  "color": "#8fe8ff"
}
```


## Memoria compartida y fusión externa de IA

La memoria de aprendizaje se comparte entre los controladores y se alimenta durante los combates de todos los modos y escenarios. Los datos se acumulan para que todos los luchadores puedan aprovechar lo aprendido. La red principal se adapta con las experiencias nuevas y revisa muestras del historial; los expertos históricos conservan su especialización en lugar de sobrescribirse todos con las mismas observaciones. La memoria táctica guarda los resultados acumulados de cada ataque (impacto, bloqueo, parada, inmunidad y fallo) por atacante, rival y habilidad. Al volver a enfrentar la misma pareja, la IA compara la eficacia histórica, usa la confianza acumulada para ajustar decisiones y aprende de los siguientes resultados sin borrar el registro previo. Si ese rival ha ganado muchas rondas, concede una pequeña bonificación a las habilidades viables que todavía se han probado poco, para explorar alternativas sin ignorar los fallos conocidos ni el alcance del ataque. Los pesos y resultados de las memorias antiguas que no incluían estos contadores siguen sirviendo como conocimiento previo, no se inventan resultados individuales.

**Memorias de entrenamiento incluidas.** El motor busca recursivamente los archivos JSON en `memorias ia/`, `entrenamiento IA/` y `entrenamiento IAM/`. Los archivos de entrenamiento válidos se incorporan una sola vez por contenido, incluso si se renombran. La procedencia se registra con los datos de la IA en el mismo guardado; también se reconoce el marcador de instalaciones anteriores para no duplicar las cuatro memorias originales.

El conjunto inicial conserva las cuatro redes originales como especialistas congeladas y usa una copia adaptable para aprender en el dispositivo. La memoria de combate conserva hasta ocho redes (una principal y siete expertas) y hasta 12.000 experiencias para limitar el consumo de memoria, especialmente en Android Lite. Se seleccionan experiencias uniformemente de las distintas fuentes y de todo el historial temporal, sin una cola que elimine siempre las más antiguas. Los contadores históricos y los resultados acumulados por enfrentamiento no se eliminan al llenar el búfer de replay; no se afirma que todos los replays sin comprimir permanezcan simultáneamente en RAM. Las memorias originales conservadas en el repositorio mantienen el historial bruto completo. La pantalla Configuración > Entrenamiento de la IA muestra los asaltos, observaciones, muestras neuronales, número de redes, experiencias guardadas, historial evaluado, registros tácticos y bloques identificados; las cifras se actualizan al importar.

La memoria local se almacena como `user://ai_training.json`, con escritura atómica y recuperación de la última copia íntegra. No se sobrescribe una memoria dañada irrecuperable sin antes protegerla. Desde esa pantalla se puede exportar o importar un bloque JSON; las importaciones exactas repetidas no suman otra vez el entrenamiento. Cuando un agregado declara fuentes ya conocidas, la fusión es conservadora con los contadores para no sumar dos veces la misma historia y conserva las redes y experiencias disponibles. Los archivos antiguos sin procedencia no permiten reconstruir exactamente los componentes de un agregado. Guarda siempre los archivos originales fuera del almacenamiento de la aplicación.

### Fusionador externo de memorias

La descarga `Fusionador-Memorias-IA.zip` contiene un ejecutable autónomo de Windows de 64 bits, lanzadores y código Python portable. Extrae el ZIP completo y abre `Fusionador-Memorias-IA.exe` (o `FUSIONAR_MEMORIAS_IA.bat`). El ejecutable se genera y prueba de forma nativa en Windows y no requiere instalar Python. Si no tienes el ejecutable, utiliza Python 3.10+ con Tcl/Tk para la interfaz gráfica. El ejecutable no utiliza la clave de firma Android; puede mostrar la advertencia de editor desconocido de Windows.

- En Linux, ejecuta `sh FUSIONAR_MEMORIAS_IA.sh`, o utiliza la terminal sin GUI.
- Selecciona dos o más bloques JSON, paquetes CHA que contengan una memoria IA o carpetas de memorias al usar la terminal.
- Ejemplo: `python tools/merge_ai_memories.py "memorias ia" --output fusionada.json`.
- `--self-test` verifica Tcl/Tk y la fusión; `--help` muestra las opciones.
- La herramienta valida dimensiones, contadores, números finitos y paquetes ZIP, omite duplicados exactos y combina los agregados con procedencia superpuesta de manera conservadora para no sumar dos veces toda la historia compartida. Conserva los pesos de las redes originales y distribuye las experiencias entre todas las fuentes y a lo largo de su historial, sin priorizar únicamente las recientes.
- La salida se guarda de forma atómica, no sobrescribe los archivos de origen, y puede importarse en Configuración > Entrenamiento de la IA de Fight Clash. Mantiene compatibilidad con las versiones de memoria 1 y 2.

La compilación verifica el ZIP del fusionador después de extraerlo, ejecuta la versión de Windows sobre las memorias reales y comprueba la importación de la salida con Godot. Además, comprueba que las APK normal, Lite, Google TV y Fire TV incluyan los archivos de entrenamiento íntegros; si falta alguna memoria no se publica el APK.

## Contraataque y revisión (campos de ataque)

- `counter` (0–60 frames) y `counter_mult` (1–5): durante la ventana de preparación (siempre ≤ `startup`) un golpe recibido se anula, el atacante queda aturdido, se dispara el evento `parry` y la réplica sale de inmediato con daño × `counter_mult`.
- `rewind` (0–6 s) y `rewind_heal` (0–1): al empezar la fase activa recupera la vida de hace N segundos (hasta ese % de la vida máxima) y limpia estados negativos. Requiere el permiso `heal`.

Ambos son opcionales y se validan al importar. Prueba: `_claudius_tests` en `tests/smoke.gd` (paquete JSON en `tests/fixtures/claudius`, no es un personaje integrado).

## Anulación de poderes

Estados nuevos (se aplican con `effects` en un ataque, con `self_effects` sobre el propio atacante, o con la acción de script `status`):

- `silence`: no se pueden usar `ataque_1/2/3/ulti` (el escudo sí). Interrumpe un ataque que aún está cargándose.
- `seal`: no se puede usar el escudo.
- `ward`: barrera contra poderes; bloquea `silence`, `seal`, `dispel` y el tiempo detenido.
- `immune`: bloquea todos los estados negativos (`slow`, `burn`, `poison`, `bleed`, `silence`, `seal`).
- `dispel` (instantáneo): `strength` 0 quita bonificaciones, 1 quita estados negativos, 2 quita todo. `ward` lo bloquea.
- `cleanse` (instantáneo): quita los estados negativos propios.

Ejemplo: `characters/sellador`.

## Escenarios

Los escenarios integrados están en `stages/*.json`. Sus fondos (`assets/stages/*.svg`) y los JSON de los mapas nuevos se generan con `python3 tools/gen_stages.py`. Un paquete `.CHA` puede traer los suyos: en `character.json` añade `"stages": ["stages/cueva.json"]` (id final `personaje/cueva`, máximo 16 por paquete).

Campos: `id`, `name`, `theme` (`preset`: night, sunset, storm, void o forest; colores `top`, `horizon`, `ground`, `ridge`, `line`; `floor`: lines, tiles, grid o ice; `moon`: objeto o `false`; `mountains`; `ridge_points`), `bounds` (`left`, `right`, entre 0 y 1280, mínimo 300 de ancho), `gravity` (0.2–3), `friction` (0.5–0.99) y `hazards` (hasta 64).

Peligro: `kind` (damage, heal, status), `x`, `w`, `height`, `every` (frames entre aplicaciones), `amount`, `damage_type`, `effects`, `period`/`on` (ciclo de encendido) y `color`. El campo de combate cabe en la pantalla de 1280 px; no hay cámara que lo amplíe.

## Presentación VS y anunciador

Antes de la primera ronda, las presentaciones de los dos luchadores se muestran una después de otra: entra J1 y se reproduce por completo su audio `intro`, luego entra J2 y se reproduce por completo el suyo. El combate comienza tras ambas presentaciones y la cuenta previa. No se cortan las voces por pulsar una tecla ni por acelerar la IA; si un personaje no tiene audio, su entrada visual continúa normalmente. `Game.show_vs_intro = false` oculta la pantalla VS, pero conserva la reproducción consecutiva de los audios iniciales.

Al terminar el combate, una voz dice "<nombre> wins" usando la síntesis de voz del sistema (`DisplayServer.tts_speak`, voz en inglés, tono grave). Si el dispositivo no tiene voz en inglés instalada, no suena. Se desactiva con `Game.announcer = false`.

## Luchador de palitos y color personalizado

`visual_mode: "stickman"` dibuja al luchador como un palito totalmente por código (sin sprites): cinemática por ángulos, ciclo de caminata, salto, golpe recibido, guardia, caída al K.O. y una animación propia para cada ranura (puño, patada, combo patada-puño-patada y lluvia de puños con estelas y aura). Ver `characters/palito`.

`"customizable_color": true` en `character.json` muestra, bajo la tarjeta del jugador, una paleta de colores y un selector libre; el color elegido se aplica solo a ese jugador. Afecta a los luchadores dibujados por código (stickman y formas); los que usan sprites no cambian. Bajo la tarjeta también aparecen las skins del personaje.

Las skins pueden declarar `ko_result_animation: true` para avanzar una caída KO visual de una sola reproducción durante la espera de resultados, sin cambiar la simulación ni retrasar el menú. Las zonas Hex que traen hoja `skins[].entities.ulti` se dibujan ajustadas al rectángulo real del campo; los Hex anteriores conservan su efecto predeterminado.

## Configuración y eventos aleatorios

El botón **CONFIGURACIÓN** del menú principal reúne rondas, tiempo, presentación VS, locutor, cambio de mandos, audio, controles, personajes .CHA, actualización del motor y entrenamiento de la IA.

En los mapas pueden ocurrir meteoritos, rayos, terremotos (se esquivan saltando), botiquines y gravedad baja. Se pueden apagar todos o uno por uno, y elegir la frecuencia. No ocurren en el modo entrenamiento. La lógica está en `scripts/stage_events.gd`.

## Actualizaciones ligeras en Android

En el APK normal y Lite, "Actualizar motor" descarga solo los archivos que cambiaron desde lo instalado. Cada publicación incluye un índice (`FightCha.apk.index.json`, `FightCha-lite.apk.index.json`) creado con `tools/make_update_index.py`; el juego toma esos archivos por rangos de la APK publicada, crea un parche `.pck` y lo carga al arrancar (`scripts/patch_boot.gd`). Si el parche no abre tres veces seguidas, se descarta.

Se sigue pidiendo la APK completa la primera vez (instalaciones anteriores a esta función), cuando cambian la versión de Godot, los permisos de Android, `project.godot` o `patch_boot.gd`, y en las ediciones `-cha`, TV y Fire TV.

### Actualizar el motor sin dejar de jugar
En **Configuración → Actualizar motor**, elige la descarga y vuelve al juego.
El progreso continúa incluso con otros menús o durante un combate. Cuando el
archivo oficial (tamaño y SHA-256) esté verificado, aparecerá un aviso superior:
**Instalar** pide confirmación; **Más tarde** permite seguir jugando. Con mando,
usa el menú de pausa → **Instalar actualización**, o vuelve a Configuración.
No se instala ni se reinicia automáticamente. El archivo completo ya verificado
se puede recuperar al cerrar y abrir el juego, previa comprobación oficial.

* Android/Android TV/Fire TV: la APK completa usa DownloadManager del sistema
  cuando está disponible, incluida la descarga en segundo plano fuera de la
  aplicación. Si se limita o desactiva por el sistema, la descarga interna
  sigue funcionando mientras el juego esté activo. Para continuar minimizado
  elige la APK completa en vez del parche ligero; los cambios ya descargados
  del parche pueden recuperarse tras revalidar sus índices.
* Windows/Linux: la descarga sigue en el proceso del juego minimizado. Cerrar
  el proceso durante una transferencia completa exige volver a descargar; una
  descarga completa verificada se conserva.
* Web: el navegador descarga el ZIP oficial en segundo plano sin bloquear el
  juego. Por seguridad, el navegador no expone las descargas externas a una
  página; elige el ZIP descargado dentro del actualizador para verificarlo,
  tras lo cual aparece el mismo aviso. No se modifica el servidor de origen.

### Cómo jugar: tutorial real de combate
**CÓMO JUGAR** en el selector abre una pelea de práctica guiada. Dos maniquíes
crash-test (también disponibles como luchador normal), amarillo y naranja, enseñan movimiento, salto, dash,
vuelo, aterrizaje, los tres ataques, ulti, escudo, choques de proyectiles y
rayos (con y sin escudo), y el lanzamiento de autos en Avenida Destructible.
El tutorial usa el mismo motor de combate: los golpes, colisiones, explosiones
y daños se confirman por sus estados y valores reales. No registra partidas ni
enseña a la IA, usa una copia de estadísticas reforzada solo para practicar y restaura el modo, escenario y luchadores
al salir. Puedes practicar, ver una demostración, repetir u omitir cada paso.

Los pictogramas del atlas aportado por el jugador se recortan a su resolución
nativa con etiquetas legibles y filtrado nearest-neighbor. Se comprimen y se
iluminan cuando se pulsa su entrada real; los botones reasignados, gatillos y
ejes se consultan en InputMap. **Pausa → Guía de botones** ofrece además las
cinco páginas de referencia para teclado, Xbox, PlayStation y remoto TV. El
remoto y la pantalla táctil permiten navegar menús, no sustituyen a un teclado
o gamepad compatible para combatir.
