# Motor de Peleas 2D (Godot 4.4)

Prototipo jugable del motor descrito en el documento de diseño: peleas 2D para Android (y PC),
con personajes en paquetes `.CHA`, cinco ranuras universales y entrada por mando/teclado.

## Descargar el APK

Cada vez que se sube código a `main`, GitHub Actions compila y publica una *Release* con:

- `MotorPeleas.apk` → instalar en Android (permitir "instalar apps desconocidas").
- `MotorPeleas-Windows.zip` / `MotorPeleas-Linux.zip` → para probar en PC.

También en la pestaña **Actions → última ejecución → Artifacts**.

## Controles por defecto

| Acción | Mando (PS4 / genérico) | Jugador 1 (teclado) | Jugador 2 (teclado) |
|---|---|---|---|
| Mover | Stick izq. / cruceta | A · D | ← → |
| Saltar | X (cruz) / A | W · Espacio | ↑ |
| ataque_1 | Cuadrado / X | J | , |
| ataque_2 | Triángulo / Y | K | . |
| ataque_3 | Círculo / B | L | / |
| ulti | R1 / RB | U | ; |
| escudo | L1 / LB | I | ' |

Todo es reasignable en **Controles** y se guarda por jugador. Pausa: `Esc` / Start. Hitboxes: `F3` / Select.
Mando asignado por jugador: *Automático* (J1 = mando 0, J2 = mando 1), *Cualquiera* o un número.

## Mecánicas implementadas

- Simulación a **60 ticks fijos**, tiempos en **frames** (determinista, preparada para online).
- Ataques con startup / active / recovery, cooldown, coste de energía, hitstop, buffer de entrada
  y **cancelación al conectar** (ataque_1 → 2 → 3 → ulti), combos con escalado de daño.
- Guardia con **parry** (ventana inicial), medidor de guardia y *guard break*.
- Daño por tipos y familias, resistencias, vulnerabilidades e inmunidades; efectos `slow`, `burn`, `poison`, `bleed`.
- Proyectiles (con `pierce`), multi-golpe (`max_hits`/`rehit`), avance (`lunge`).
- NPC con IA básica, rondas al mejor de 3, pantalla de selección para dos jugadores independientes.
- **Controles táctiles** (se activan solos en pantallas táctiles): joystick flotante a la izquierda (deslizar arriba = salto),
  botones A1 · A2 · A3 · SALTO · ESCUDO · ULTI y pausa, multitáctil, con tamaño y transparencia ajustables en **Controles**.
  Usan las mismas acciones lógicas que teclado y mando. Controlan al jugador 1; el jugador 2 usa mando o teclado.

**Orden de resolución de un impacto:** invulnerabilidad → bloqueo/parry → inmunidades →
resistencias/vulnerabilidades → daño (con escalado de combo) → empuje y estados.

## Pantallas y navegación

Menú · Selección (1 o 2 jugadores) · Controles · Personajes y mods · Combate.
Cada pantalla tiene su botón **Volver**; el botón "atrás" de Android (o `Esc`) retrocede un paso.
**Controles** funciona con *Aceptar y guardar* / *Cancelar* (no se guarda nada hasta aceptar) y vuelve a la pantalla desde la que se abrió.
**Personajes y mods** lista lo instalado, importa `.CHA`, elimina los importados y muestra los paquetes con errores.
En combate, reiniciar o salir pide confirmación.

## Formato `.CHA`

ZIP renombrado. Ejemplo completo en `samples/sombra/` (ya empaquetado como `samples/sombra.cha`)
y en `characters/`. Estructura:

```
personaje.cha
├── manifest.json        id, name, version, api_version, author
├── character.json       stats, resistencias, color, retrato y ranuras
├── attacks/*.json       ataque_1, ataque_2, ataque_3, ulti
├── defenses/escudo.json guardia
└── assets/portraits/profile.png   (retrato 1:1, PNG/WebP/JPG, se reduce a 512 px)
```

Las cinco ranuras (`ataque_1`, `ataque_2`, `ataque_3`, `ulti`, `escudo`) son obligatorias. Si falta el
retrato se usa uno genérico y se muestra un aviso. Para empaquetar: `cd carpeta && zip -r ../mi_personaje.cha .`

**Validación al importar:** extensión y tamaño (≤ 20 MB), ZIP válido, rutas seguras (sin `..`, `/` inicial,
`\` ni `:`), ≤ 400 entradas, JSON ≤ 512 KB, `api_version` compatible y solo la **vida** está limitada (200–5000);
el resto de estadísticas y ataques (daño, tiempos, hitbox, proyectiles, empuje, resistencias…) no tienen tope superior. Quedan mínimos
técnicos para que el motor no falle (por ejemplo, tiempos de al menos 1 frame y tamaños mayores que 0). Los errores se muestran en pantalla.
Nada se extrae a disco ni se ejecuta código.

## Estructura del código

```
scripts/game.gd         estado global          scripts/fighter.gd     máquina de estados por frames
scripts/controls.gd     entrada y mapeo        scripts/combat.gd      reglas de daño
scripts/char_db.gd      catálogo + validador   scripts/npc_brain.gd    IA
scripts/fight_screen.gd bucle, rondas, hits    scripts/*_screen.gd    pantallas
tests/smoke.gd          prueba de humo (CI)
```

## Pendiente (siguientes etapas del diseño)

Mover botones táctiles de sitio, entidades dinámicas (clones, torretas, trampas, barreras, zonas), API de scripts con
sandbox para mods, tipos de daño registrables por mods, sprites y animaciones por hojas, audio, multijugador online.
