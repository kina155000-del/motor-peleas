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
- `animations` puede elegir claves de entities para idle, walk, charge y attack.
- `persistent:true,count:1,max_alive:1,hp:500` crea una única invocación hasta derrota o fin de ronda.
