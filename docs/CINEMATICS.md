# Cinemáticas 2D declarativas

Un paquete CHA puede activar una toma de cámara en sus reglas JSON de
eventos. No hay código ejecutable ni cámara 3D. La toma transforma el
escenario, luchadores, proyectiles e imágenes de efectos en 2D, pero la
interfaz, barras, temporizador y controles permanecen fijos. La colocación
de cámaras no modifica hitboxes, daño, física ni estados del combate.

## Ejemplo: toma al lanzar una definitiva

Incluye permiso `visual` en manifest.json y un archivo de reglas en
`character.json/scripts`. El nombre de ranura es opcional para el evento
`cast`; para un impacto concreto usa `if: {"attack_id":"id_del_ataque"}`
en un evento `hit` o `hurt`.

```json
{
  "rules": [{
    "on": "cast",
    "slot": "ulti",
    "do": [{
      "act": "cinematic",
      "frames": 90,
      "title": "SANTUARIO",
      "letterbox": true,
      "camera": [
        {"at": 0, "target": "stage", "zoom": 1},
        {"at": 18, "target": "self", "zoom": 2.4, "offset_y": -24, "rotation": -4, "ease": "smooth"},
        {"at": 48, "target": "both", "zoom": 1.2, "rotation": 0, "ease": "smooth"},
        {"at": 90, "target": "stage", "zoom": 1, "rotation": 0, "ease": "out"}
      ],
      "art": "cinematic_1",
      "art_opacity": 0.72,
      "audio": "cinematic_1",
      "pause_frames": 0
    }]
  }]
}
```

- `frames`: 10–600 ticks de cámara (cada 60 ticks = un segundo nominal).
  Se mantiene la sintaxis anterior `{"act":"cinematic","frames":90,"title":"..."}`
  con su rótulo centrado, bandas y límite original de 240 ticks.
- `title`: texto de hasta 32 caracteres. Las tomas nuevas sitúan el
  título cerca del borde inferior; se oculta al aproximarse el final.
- `letterbox`: booleano, predeterminado true. Bandas oscuras fijas.
- `camera`: opcional. Uno a dieciséis planos ordenados. El primer
  `at` debe ser 0, los demás enteros ascendentes hasta `frames`.
  En cada plano se admiten:
  - `target`: `stage` (centro fijo del escenario, por defecto), `self`
    (torso del personaje que activa la regla), `enemy` (torso del rival)
    o `both` (punto medio). Los personajes se siguen en movimiento.
  - `zoom`: 0.75–3.0 (1 por defecto). Acerca el mundo completo sin
    modificar el tamaño mecánico de nadie.
  - `offset_x`, `offset_y`: desplazamientos del encuadre en unidades
    del escenario, de -400 a 400 (0). El zoom y la rotación conservan
    la pintura del escenario dentro del encuadre siempre que sea posible.
  - `rotation`: inclinación 2D de la toma en grados, de -20 a 20.
  - `ease`: curva de llegada al plano, `linear`, `smooth` (por defecto),
    `in`, `out`. Las tomas se interpolan; un plano final anterior al
    final se sostiene durante los ticks restantes. Para un regreso suave
    termina en `target:"stage",zoom:1,rotation:0`.
- `art`: opcional, `cinematic_1` a `cinematic_4`, clave de la hoja
  animada de `skins[].effects`. Puede usar arte con transparencia
  (letras, marcos, viñetas, destellos, ilustraciones originales). Se ajusta
  al encuadre 16:9 sin deformar su aspecto, por debajo del HUD, y respeta
  frames, fps y loop de la hoja. No se admiten URL, código o rutas externas.
  `art_opacity`: 0–1, predeterminado 1.
- `audio`: opcional, una de las ranuras nombradas `cinematic_1` a
  `cinematic_4`. En `character.json.sounds` asigna la ruta de un archivo
  de audio del propio CHA (WAV PCM, OGG Vorbis o MP3) o hasta ocho variantes
  válidas; se elige una sola, sin bucle. La voz empieza el mismo tick que
  la toma y usa el volumen de voces configurado. Si dura menos que la
  cinemática, termina naturalmente. Si dura más, se corta exactamente al
  finalizar, cancelar, quedar KO o salir/cambiar de ronda. Utiliza un
  reproductor exclusivo, por lo que no se detienen ni se sustituyen otros
  ataques, voces, efectos o música de la batalla. Si falta el clip, la toma
  sigue en silencio.
  Para paquetes previos que ya tengan `art:"cinematic_1"`, omitir
  `audio` usa automáticamente esa misma ranura de voz, permitiendo añadirla
  en Audio Studio sin reexportar las reglas. `audio:""` fuerza silencio
  incluso con arte. Un `audio` explícito puede elegir otra ranura. Sin
  `art` ni `audio` no se reproduce nada. No se admiten rutas ni eventos
  normales como `win` en el campo `audio`. Una fase puede declarar una
  voz propia con la misma clave en `phases[].sounds`; si no hay clip
  válido en esa fase, se utiliza la referencia base.
- `pause_frames`: 0 por defecto. Solo si el manifiesto autoriza `time`
  se permite congelar simétricamente ambos luchadores, el temporizador de
  combate y la simulación por un máximo de 120 ticks dentro de esa toma
  y 180 acumulados por ronda. La cámara y el audio siguen funcionando.
  Los controles de ambos se descartan durante esa pausa. La habilidad no
  gana invulnerabilidad, alcance ni daño por la cámara. Para sincronizar
  una animación de ataque con la cámara usa 0, salvo que se desee una
  pausa deliberada.
- `cancel_on_interrupt`: true por defecto para una toma iniciada en
  evento cast; si el ataque cargado es interrumpido o se encadena a uno
  nuevo, restaura la cámara inmediatamente. Puede declararse false para
  permitir que esa toma continúe. Una acción `{"act":"cinematic_cancel"}`
  permite al autor cancelar su propia toma explícitamente.

Solo hay una toma compartida a la vez: una regla posterior no puede
reiniciarla ni apilar otra hasta que termine. Los ángulos y cambios de zoom
usan exclusivamente la transformación visual del mundo. El reloj de
presentación avanza incluso durante hitstop, tiempo detenido o pausa
cinemática explícita; la introducción de voz del ataque conserva su canal
y sus reglas originales. La toma se limpia al expirar, cancelar, derrota
real de cualquier luchador, final o reinicio de ronda y cambio de escena.

## Recursos y prueba

Character Studio incluye ranuras de sprites de efecto `cinematic_1` …
`cinematic_4`. En el JSON avanzado apunta las reglas a archivos JSON
incluidos en el paquete. Character Studio incluye las cuatro ranuras de
audio de cinemáticas. Audio Studio identifica los nombres de las tomas
desde las reglas, muestra sus ranuras aun si no tienen un clip y permite
editar audio por fase, guardar FCAUDIO o exportar CHA sin cambiar ninguna
regla ni los demás archivos del personaje. Las cinemáticas que usan
solo arte también aparecen con su ranura de voz compatible.

Prueba automática: `res://tests/cinematics.tscn`. Genera e importa un CHA
real con hoja animada, ejecuta las reglas del juego, verifica límites,
interpolación, proyección, HUD y controles independientes, autorización y
presupuesto de pausa, cancelación y limpieza. `cinematic_view_state()`
expone el estado de las tomas (matriz, zoom, orientación, título, cuadro de
arte, evento de audio y estado del reproductor) para reproducciones y
diagnósticos, sin aplicar daño ni alterar el RNG. La regresión
`res://tests/cinematic_audio.tscn` importa un CHA con tonos de prueba,
comprueba reproducción real, final natural y corte exacto, cancelación,
KO, limpieza, sonido independiente y sobrescrituras por fase.
