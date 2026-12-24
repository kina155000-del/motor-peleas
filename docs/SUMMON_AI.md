# Invocaciones con IA y combate entre equipos

- Una invocación persistente con `entity: "summon"` y `fighter_ai: true` tiene un Fighter y NpcBrain, con golpe y guardia; no duplica las habilidades del dueño ni invoca recursivamente.
- Invocaciones y clones buscan dentro de 300 unidades otras invocaciones enemigas atacables antes de perseguir al luchador principal. No atacan aliados, invocaciones derrotadas ni aquellas declaradas invulnerables. `target_summons: false` permite conservar el comportamiento anterior de una invocación concreta.
- `max_alive: 1, count: 1, persistent: true` mantiene una única invocación hasta ser derrotada o terminar la ronda, sin reemplazarla al lanzar otra vez la habilidad.
