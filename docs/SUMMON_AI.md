# Invocaciones con IA y combate entre equipos

- Una invocación persistente con `entity: "summon"` y `fighter_ai: true` tiene un Fighter y NpcBrain, con golpe y guardia; no duplica las habilidades del dueño ni invoca recursivamente.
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
