# Rayos continuos de luchadores (opt-in)

Un ataque puede mantener un rayo visible durante su fase activa, con pulsos
de daño y puntería continua. No crea proyectiles ni reutiliza el controlador
especial de Superman o el de las invocaciones.

Ejemplo de JSON de ataque:

```json
{
  "id": "aliento_atomico",
  "name": "Aliento atómico",
  "kind": "melee",
  "beam": true,
  "beam_config": {
    "origin_x": 75,
    "origin_y": -235,
    "range": 1400,
    "thickness": 22,
    "interval": 15
  },
  "startup": 30,
  "active": 90,
  "recovery": 29,
  "max_hits": 6,
  "rehit": 15,
  "damage": [{"type": "energy", "amount": 30}],
  "knockback": {"x": 1, "y": 0},
  "color": "#24bcff"
}
```

- `beam_config` es opcional; exige `kind: "melee"` y `beam: true`. El
  antiguo campo `beam` por sí solo no cambia su comportamiento.
- `origin_x` (0..400), `origin_y` (-400..40) desplazan la boca desde los
  pies del personaje. X se refleja con la orientación; Y negativo es arriba.
- `range`: 20..2000 unidades. `thickness`: 2..100 unidades. El núcleo y el
  halo toman el color declarado en el ataque.
- `active`: 1..180 ticks de simulación. `max_hits`: 1..12 pulsos posibles.
  `interval` y `rehit`: 1..180 ticks. Un pulso se evalúa al primer tick
  activo y cada `max(interval, rehit)` ticks, hasta `max_hits` pulsos
  posibles (incluso los que fallan). No se acumula daño por cuadros fallidos.
  En el ejemplo: 1, 16, 31, 46, 61, 76 de los 90 cuadros activos,
  seis pulsos de 30 unidades nominales antes de resistencias/combo.
- El rayo de duración fija no requiere mantener presionado el botón. Sigue al objetivo automáticamente
  (la parte anatómica principal del rival o el NPC seleccionado), o sigue el
  vector del joystick derecho. En ambos sentidos, el rayo sale de la boca.
- La línea se corta en el primer objetivo/obstáculo real: NPC enemigo,
  entidad vulnerable, bloque sólido o luchador. Nunca aplica un golpe de
  melee paralelo; el `hitbox` rectangular es opcional.
- Cada pulso usa la defensa normal, incluida inmunidad, bloqueos y parry.
  Las guardias de reflejo energético (como Thanos) lo interceptan y lo devuelven
  con su configuración de fuerza, ángulo y retraso. Un reflejo capturado puede
  volver después de la emisión según el retraso ya existente.
- Hitstop, congelación del tiempo, interrupción, KO y final de ataque respetan
  el reloj de combate, sin pulsos originales tardíos. La recuperación no
  dibuja un rayo. Se respeta el encadenamiento normal de ataques.
- No necesita un permiso adicional. No se combina con `arc_slam`,
  `copy_on_hit`, `mirror_stats`, `ultimate_special` ni telequinesis.
  Las copias de habilidad normales adaptan el origen a la altura/anchura del
  receptor.

Character Studio permite editar los cuadros activos y el objeto
`beam_config` en el JSON avanzado de cada ataque. La regresión
`res://tests/continuous_beam.tscn` se ejecuta en CI y verifica importación
de .CHA, 90 cuadros activos y seis pulsos exactos en ambos sentidos, color,
puntería, reflexión inmediata y diferida, NPC/bloques y final de emisión.

## Rayo sostenido por energía (opt-in)

Añada `"energy_per_tick": 0.5` dentro de `beam_config` y declare
`gain: 0`. Debe mantener pulsado el botón de su ranura. Solo puede comenzar
si dispone al menos del coste de un tick (0.01..300). Cada tick de emisión,
incluido el primero, consume esa cantidad de la barra de definitiva; durante
preparación/emisión se suspende la recarga pasiva propia. Los efectos externos
pueden recargarla. `active` define la animación y `max_hits` la compatibilidad
con motores antiguos, no limitan la emisión; el pulso se evalúa cada
`max(interval, rehit)` ticks efectivamente pagados. Con barra 100 y 0.5/tick,
200 ticks (3.33 s a 60 Hz) sin recarga externa. Soltar o quedarse sin energía
finaliza la emisión, con recuperación/enfriamiento habituales; no hay pulso
sin energía ni avance durante hitstop. En motores antiguos, conserve
`cost: 30` (o el coste del ataque de duración fija) como fallback; el motor
nuevo ignora ese coste inicial exclusivamente para esta modalidad y no da
energía por impacto. No extiende gratuitamente el choque de rayos.

Regresión: `res://tests/energy_beam.tscn`.

## Choque global de rayos (sin modificar los .CHA)

Dos luchadores que emiten rayos continuos simultáneamente los interceptan
si sus segmentos reales convergen y el encuentro no queda detrás de un
bloque sólido. Funciona con `beam_config` (fuego, plasma, aliento atómico,
etc.), la visión de calor mantenida de Superman y su copia. No se activa
con proyectiles, ráfagas de disparos separados o reflejos.

Los rayos terminan en una esfera de sus dos colores. Mientras el contacto
es continuo, se suspenden los pulsos contra el rival y se mantiene la fase
activa de un rayo de duración fija si fuese a agotarse; no se alteran sus
cuadros normales fuera del choque. La visión de calor requiere mantener
el botón, consume su energía habitual hasta 0 y puede sostener el choque
mientras siga pulsado. Soltar la visión, separar los rayos, interrumpir
a uno de los emisores o detener el tiempo cancela la acumulación. Una
pausa de impacto o cinemática no avanza el contador.

Con 300 ticks consecutivos (5 segundos a 60 Hz) la esfera explota y resta
una base de 500 puntos por luchador, repartida según su distancia al centro
(real: 50–150% de la base, total 1000 antes de defensas). Los escudos pueden
mitigar el daño según sus reglas normales; no se aplican resistencias ni
multiplicadores propios de ataques. El KO y la resurrección conservan su
lógica habitual. La explosión termina ambos ataques; no vuelve a
aplicarse al desaparecer el efecto. El contador se reinicia al perder el
contacto o comenzar otra ronda.
Regresión: `res://tests/beam_clash.tscn`.
