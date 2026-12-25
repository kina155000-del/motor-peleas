# Invocaciones con IA y combate entre equipos

- Toda entidad `summon` o `clone` recibe un NpcBrain con semilla propia incluso si el paquete no declara IA. Las unidades ligeras usan el controlador compartido para perseguir, atacar y defenderse adaptándose a amenazas y al sesgo de defensa aprendido del juego; no necesitan nodos Fighter adicionales. Los rayos usan su kit especializado.
- Una invocación persistente con `fighter_ai: true` tiene además un Fighter y el controlador táctico completo, con golpe, salto y guardia; no duplica habilidades del dueño ni invoca recursivamente. Se conserva su límite de dos pilotos físicos por equipo; las hordas ligeras mantienen sus límites y su duración original.
- Invocaciones y clones buscan dentro de 300 unidades otras invocaciones enemigas atacables antes de perseguir al luchador principal. No atacan aliados, invocaciones derrotadas ni aquellas declaradas invulnerables. `target_summons: false` permite conservar el comportamiento anterior de una invocación concreta.
- `max_alive: 1, count: 1, persistent: true` mantiene una única invocación hasta ser derrotada o terminar la ronda, sin reemplazarla al lanzar otra vez la habilidad.

## Invocación con rayo sostenido
Una entidad `summon` atacable sin `fighter_ai` admite `spawn.ray`:
- `charge` (0–180 ticks), `duration` (5–180), `cooldown` (10–300).
- `width` (2–32), `origin_x` (0–200, hacia delante), `origin_y` (-300–0).
- La entidad se aproxima al alcance `range`, carga, emite continuamente durante
  duration y se recupera. Cada `interval` ticks aplica su daño al primer
  cuerpo/bloque intersectado. El rayo respeta guardia, inmunidades y reflejos de energía.
- `min_distance` opcional (0–180, 0 por defecto) conserva separación del rival durante la carga y disparo; si se acerca, la invocación retrocede respetando bloques. Apunta a una caja de daño real, incluso con salto o cambio de lado, no a un hueco entre partes.
- `melee` opcional dentro de ray: `damage` 1–100 (contundente), `reach` 4–80 (ampliación de caja), `frames` 10–60, `interval` 20–180. Solo durante la espera entre rayos; el golpe ocurre a mitad de la animación, no refleja energía, no añade espera al rayo ni hereda sus efectos. No puede atravesar bloques sólidos.
- `animations` puede elegir claves de entities para idle, walk, charge, attack, melee y melee_alt (alternadas en cada golpe).
- `persistent:true,count:1,max_alive:1,hp:500` crea una única invocación hasta derrota o fin de ronda.


## IA personalizada dentro del paquete
En el objeto `spawn` de una habilidad `summon` o `clone`, opcionalmente declara:
```json
"ai": {
  "mode": "custom",
  "target": "summons_first",
  "rules": [
    {"when": "low_hp", "hp_ratio": 0.25, "action": "retreat"},
    {"when": "threat", "action": "guard"},
    {"when": "near", "distance": 100, "action": "attack"},
    {"when": "always", "action": "approach"}
  ]
}
```
- Sin `ai`, o con `mode: "engine"`, se usa NpcBrain. Si hay reglas y no se indica modo, se interpreta como custom. Las reglas se evalúan en orden y gana la primera condición cierta; si ninguna coincide se aplica el comportamiento del motor. Un piloto completo conserva toda su entrada táctica normal (incluidos salto y salto con desplazamiento), no se sustituye por las acciones de una unidad ligera.
- `target`: `summons_first` (por defecto, NPC rival dentro del radio), `nearest` (comparar distancia al rival principal), `fighter` (solo rival principal). Nunca se seleccionan aliados o unidades derrotadas. `target_summons: false` sigue prevaleciendo.
- Máximo 16 reglas. Condiciones: `always`, `near`, `far`, `low_hp`, `threat`, `owner_far`, `target_airborne`, `ray_ready`, `ray_cooldown`. Distancia 0–900 (120 por defecto); hp_ratio 0–1 (0.3 por defecto). Las dos condiciones de rayo requieren spawn.ray.
- Acciones: `attack`, `approach`, `retreat`, `guard`, `wait`, `follow_owner`, `ray` (solo si la entidad tiene un rayo). No se ejecuta código externo. La guardia ligera reduce daño de la entidad un 30%; no habilita invulnerabilidad ni refleja rayos. Los pilotos completos usan su propia guardia normal.
- Cada acción usa alcance, daño, ciclo, permisos y resistencia ya validados. No se pueden saltar tiempos ni cancelar un rayo ya cargándose/disparando. Ejemplo para priorizar rayo: `"rules":[{"when":"ray_ready","action":"ray"},{"when":"ray_cooldown","action":"attack"}]`.
- Para invocaciones existentes sin datos de IA no se requiere modificar su archivo. Se mantienen límites de entidad, vida, inmunidad, duración y arte incluidos en el paquete.
