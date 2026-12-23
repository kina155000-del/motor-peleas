# Hitboxes anatómicas por personaje

Los personajes pueden definir zonas de recepción de golpes independientes. El sistema funciona con paquetes `.CHA`, personajes de sprites (`assets`), híbridos, rigs, stickman y personajes dibujados por código (`code` / `code_visual`).

## Dónde declararlas

En `character.json`, en la raíz:

```json
{
  "hurtboxes": [
    {"part": "head", "x": -11, "y": -120, "w": 22, "h": 26},
    {"part": "neck", "x": -6, "y": -96, "w": 12, "h": 10},
    {"part": "torso", "x": -18, "y": -86, "w": 36, "h": 44},
    {"part": "arm_l", "x": -29, "y": -84, "w": 12, "h": 30},
    {"part": "arm_r", "x": 17, "y": -84, "w": 12, "h": 30},
    {"part": "forearm_l", "x": -32, "y": -58, "w": 11, "h": 24},
    {"part": "forearm_r", "x": 21, "y": -58, "w": 11, "h": 24},
    {"part": "leg_l", "x": -15, "y": -42, "w": 13, "h": 26},
    {"part": "leg_r", "x": 2, "y": -42, "w": 13, "h": 26},
    {"part": "foot_l", "x": -18, "y": -10, "w": 17, "h": 10},
    {"part": "foot_r", "x": 1, "y": -10, "w": 17, "h": 10}
  ]
}
```

Las cifras son ilustrativas: ajústalas a `stats.width`, `stats.height` y a la silueta real del personaje.

## Coordenadas

- El origen `(0, 0)` está en el centro de los pies del personaje.
- `x` positivo va hacia la derecha; `y` negativo sube hacia la cabeza.
- `w` y `h` son ancho y alto de cada rectángulo.
- El motor refleja automáticamente las zonas al cambiar la orientación del luchador.
- Cada zona se prueba por separado: un ataque puede tocar cabeza, brazo, torso o pierna sin que una caja invisible que cubra todo el cuerpo convierta los huecos en impactos.
- Las zonas son rectángulos; la forma visual de los sprites no se recorta automáticamente por píxel.

## Límites y validación

- Máximo 16 zonas por personaje o skin.
- `part`: identificador único, hasta 20 caracteres (por ejemplo `head`, `torso`, `forearm_l`, `leg_r`).
- `x`, `y`: cualquier posición; `w`, `h`: mínimo 2. Sin tope de tamaño (160×260 es lo recomendado).
- Nombres repetidos, dimensiones no válidas o valores fuera de rango generan errores de validación del paquete.

## Herencia y variantes

- Si se omite `hurtboxes`, el motor crea nueve zonas anatómicas proporcionales a `stats.width` y `stats.height`. Así también reciben hitboxes por partes los personajes antiguos sin editar sus archivos.
- Una fase puede definir su propia lista `hurtboxes`; si no lo hace, hereda la lista del personaje.
- Una skin puede definir `hurtboxes` dentro de su objeto en `skins[]`. Si no lo hace, hereda la geometría del personaje o de la skin base.
- Los paquetes `.CHA` pasan por la misma validación que los personajes incluidos en el juego.

## Combate y depuración

Los golpes cuerpo a cuerpo, proyectiles y entidades que dañan luchadores consultan las zonas anatómicas. La caja envolvente antigua sigue disponible para sistemas de compatibilidad y separación física. Al activar el modo de depuración del combate se dibuja cada zona con su nombre para ajustar sus medidas.

Las zonas anatómicas son áreas de recepción de impactos (*hurtboxes*); las cajas de ataque (*hitboxes*) siguen definiéndose en cada ataque, por lo que ambos lados del contacto permanecen configurables por separado.
