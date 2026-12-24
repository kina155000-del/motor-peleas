# Agarre y caída en arco

Cualquier personaje puede añadir `arc_slam` a un ataque cuerpo a cuerpo de un solo impacto. Incluye `movement` en los permisos de `manifest.json`. El vuelo libre es opcional. El ejemplo funciona en cualquier ranura de ataque.

```json
{
  "id": "caida",
  "name": "Caída en arco",
  "kind": "melee",
  "startup": 6,
  "active": 22,
  "recovery": 54,
  "max_hits": 1,
  "hitbox": {"x": 0, "y": -159, "w": 96, "h": 157},
  "damage": [{"type": "blunt", "amount": 250}],
  "knockback": {"x": 8, "y": -8},
  "arc_slam": {"speed": 44, "height": 255, "distance": 275, "frames": 38}
}
```

| Campo | Intervalo | Valor por defecto | Efecto |
|---|---|---|---|
| speed | 0–60 | 32 | Píxeles por ciclo durante la embestida. Sustituye a lunge. |
| height | 30–400 | 220 | Altura adicional en píxeles, limitada por el espacio superior disponible. |
| distance | 0–600 | 240 | Avance del atacante desde la captura, limitado por los bordes. |
| frames | 12–90 | 36 | Duración del agarre en ciclos de simulación a 60 Hz. |

En vuelo, el atacante fija la dirección al empezar la embestida. El rival puede esquivarla. El bloqueo, la parada, el contraataque y la inmunidad se resuelven antes de la captura. Si el golpe entra, el rival acompaña al atacante y recibe el daño al aterrizar con las reglas habituales de resistencias y combos. Una interrupción del atacante cancela la caída.

Para sincronizar la animación, reserva los primeros `frames` ciclos de `recovery` para el arco. Con 54 y 38 quedan 16 ciclos para recuperarse del impacto. Si falla se omite el tramo del agarre. El ataque no debe ser un rayo ni un proyectil.

En la raíz del proyecto, ejecuta `godot --headless --path . res://tests/arc_slam.tscn` para comprobar permisos, límites y aterrizajes con dos personajes integrados.


## Agarre prolongado con vuelo final

`arc_slam.hover_end: true` permite un transporte de hasta 360 ticks
(modo clásico conserva el límite de 90). La víctima permanece agarrada
durante `frames` ticks y cae aceleradamente hacia el suelo durante
`drop_frames` (8–60). El atacante queda suspendido en el punto de
lanzamiento si tiene vuelo. El daño se resuelve al aterrizar la víctima.
Las skins pueden aportar `attacks.carry_hold` (bucle durante el transporte)
y `attacks.carry_release` (lanzamiento sincronizado con la caída).
