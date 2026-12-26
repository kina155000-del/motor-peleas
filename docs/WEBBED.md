# Estado webbed (telaraña inmovilizadora)

El paquete puede declarar este efecto normal en un ataque que golpee al rival,
incluidas las trampas. Ejemplo para una trampa de Spider-Man:

```json
"effects": [{"type":"webbed","duration":180,"strength":1}]
```

- `duration`: 1..900 ticks de combate; 180 ticks corresponden a 3 segundos.
  El efecto empieza en el contacto. Después de 179 ticks posteriores sigue
  activo; en el tick 180 expira y se permiten de nuevo las entradas.
- `strength`: usa 1; es una inmovilización binaria, no un multiplicador.
  Otro contacto válido renueva al máximo de las duraciones restantes, no
  acumula tiempos de forma aditiva.
- Como otros efectos de impacto, un bloqueo/parry o una inmunidad al ataque
  impiden que se aplique. Los estados `ward` e `immune` también impiden
  la inmovilización; `cleanse` y `dispel` negativos la eliminan.
- Mientras dura, no se permite caminar, saltar, hacer dash, volar, atacar
  ni activar guardia. Se cancela ataque/carry que estuviera activo y se
  descartan las entradas acumuladas y los impulsos externos. Los empujes,
  agarres y portales no desplazan al enredado. Si estaba en el aire, cae
  por gravedad sin desplazamiento lateral. En la colisión de cuerpos
  cede solo el otro luchador, salvo que también esté inmovilizado.
- No proporciona inmunidad al daño: puede seguir recibiendo impactos y
  otros estados; sus temporizadores, curación y energía siguen activos.
  El reloj se detiene durante hitstop y otras pausas de simulación.
- El motor dibuja una trama plateada propia, escalada a la hurtbox, mientras
  el estado está presente. Desaparece al terminar, al KO o al reiniciar;
  no se necesita una textura del paquete. No afecta al atacante.

La regresión `res://tests/webbed.tscn` importa una trampa .CHA real,
comprueba ambas orientaciones y la duración exacta, entradas y movimientos
externos bloqueados, reactivación, defensas, caída segura y limpieza.
