# Masa corporal y resistencia al empuje

Opciones en `character.json`, dentro de `stats`:

```json
"stats": {
  "health": 3000,
  "width": 140,
  "height": 260,
  "speed": 3,
  "body_mass": 4,
  "knockback_resist": 0.55
}
```

- `body_mass`: 1.0..8.0, por defecto 1.0. No se calcula automáticamente
  por tamaño, velocidad o vida: solo se activa con este valor explícito.
  Frente a un personaje de masa 1, uno de masa 4 recibe aproximadamente un
  quinto de la separación física, y el ligero los cuatro quintos restantes.
  Las masas iguales conservan la separación anterior.
- Al caminar/dash hacia el interior desde una esquina, el pesado no pierde
  su movimiento voluntario por la presión de un ligero: este último cede
  primero. La corrección sobrante se distribuye sin atravesar paredes,
  bloques sólidos ni límites. No se teletransporta cuando no hay espacio.
- La guardia anclada conserva prioridad absoluta si está activa, incluso
  frente a un luchador de mayor masa.
- `knockback_resist`: 0.0..0.65, por defecto 0.0. Reduce exclusivamente
  el impulso horizontal de un impacto normal en un 55 % para el ejemplo.
  Conserva daño, aturdimiento e impulso vertical. No altera el movimiento
  explícito de un agarre, telequinesis, poder especial o guion.
- Las fases heredan ambos valores de la forma base si no los declaran;
  las fases del espejo/copia de forma también conservan los valores.
  Una copia de habilidad aislada no cambia la masa del receptor.
- Character Studio permite editar los dos campos de estadísticas.
  Los personajes sin ellos conservan la física anterior.

La regresión `res://tests/body_mass.tscn` importa un .CHA real y comprueba
masa, resistencia, fases, las dos esquinas, los dos jugadores, masas iguales,
bloques, guardia anclada, golpe normal y agarres/guiones.
