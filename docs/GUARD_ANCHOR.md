# Guardia anclada (opt-in)

En el JSON que contiene la ranura `escudo` del personaje (por ejemplo
`defenses/escudo.json`), se puede añadir:

```json
{"id":"escudo","name":"Aguijón clavado","mitigation":0.75,"parry_window":6,"meter":120,"regen":0.4,"color":"#bec7d9","anchor":true}
```

El campo debe ser booleano; si se omite, vale `false` y el comportamiento
anterior no cambia. Character Studio incluye la casilla **Guardia anclada
(sin desplazamiento)**, que se conserva al guardar/cargar/exportar.

Solo durante el estado GUARD y mientras el escudo esté disponible, se
rechaza cualquier cambio de posición o velocidad: impactos, contacto entre
luchadores, arrastre de una plataforma, barreras, agarres, telequinesis,
teletransporte y acciones de movimiento. Si uno está anclado, la separación
de cuerpos mueve únicamente al otro; si ambos están anclados, ninguno cede.

No es invulnerabilidad: parry, bloqueo, chip, consumo de medidor, daño
directo, efectos y KO conservan sus reglas. Un impacto por la espalda o
que ignora la guardia hace daño sin lanzar al luchador; un agarre que
atraviesa la guardia hace daño al contacto pero no transporta. Al liberar
el botón, perder el apoyo (incluida una plataforma que se aleja), romperse
el escudo, aplicar sello o sufrir KO, desaparece el anclaje y vuelven las
reglas físicas normales, sin impulso almacenado.

El dibujo sigue siendo independiente: la animación `guard` del .CHA debe
representar el arma plantada; se pueden proporcionar efectos propios y
no hace falta declarar permisos adicionales por este campo.

La regresión `res://tests/guard_anchor.tscn` crea e importa un .CHA real,
prueba las dos orientaciones, guardias simultáneas, colisiones, golpes,
movimiento ajeno, agotamiento, KO y la compatibilidad de la guardia
anterior. Se ejecuta en los workflows de compatibilidad y compilación.
