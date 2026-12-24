# Clips de rig y entidades invulnerables (2D)
 
El rig modular admite opcionalmente `rig.clips`, con un clip por estado o
ranura (`idle`, `walk`, `air`, `guard`, `hit`, `ko`, `ataque_1`,
`ataque_2`, `ataque_3`, `ulti`, `attack`). Cada clip contiene `ticks`
(1–600), `loop` (bool) y `keys` (2–32 claves estrictamente crecientes).
Cada clave contiene `at` (progreso de 0 a 1), `angles` (ángulos relativos
en grados, siguiendo el orden de los huesos) y opcionalmente `x` e `y`
(desplazamientos visuales de la raíz, no cambian colisiones). Las dos
claves extremas deben tener at=0 y at=1. Los ataques se sincronizan con sus
frames de arranque/actividad/recuperación; los estados restantes con ticks.
Las poses y los paquetes previos siguen siendo admitidos. Las piezas siguen
los huesos interpolados y las animaciones no cíclicas de piezas empiezan
con el estado o la habilidad. El clip KO puede avanzar durante el resultado
si la skin declara `ko_result_animation:true`.

Una habilidad spawn con `entity:"summon"` o `"clone"`, sin persistencia,
puede declarar `invulnerable:true`. La entidad no recibe daño, no absorbe
proyectiles ni se convierte en objetivo de atención, y conserva su duración
normal. Por ejemplo, `count:8, max_alive:8, duration:600, invulnerable:true`
genera ocho invocaciones de 10 segundos. No desactiva los límites de
cantidad, la limpieza de ronda ni el daño que la propia invocación inflige.
