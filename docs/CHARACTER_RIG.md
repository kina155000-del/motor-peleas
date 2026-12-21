# Rig esquelético 2D para personajes

El rig es una opción declarativa por skin. Los personajes existentes no necesitan cambios: si no incluyen `rig` y mantienen `visual_mode` en `assets`, `hybrid` o `code`, conservan su renderizado actual.

## Activación

En `character.json`:

```json
{
  "visual_mode": "rig",
  "skins": [
    {
      "id": "default",
      "rig": {
        "bones": [
          {"name": "torso", "parent": -1, "length": 42, "width": 12},
          {"name": "brazo_d", "parent": 0, "attach": 0.2, "length": 28, "width": 7, "angle": -25},
          {"name": "antebrazo_d", "parent": 1, "attach": 1, "length": 22, "width": 5, "angle": 35},
          {"name": "pierna_d", "parent": 0, "attach": 0.9, "length": 32, "width": 9, "angle": -12}
        ],
        "poses": {
          "idle": [0, 0, 0, 0],
          "walk": [0, -25, 35, 18],
          "air": [-8, -35, 20, -20],
          "attack": [8, -75, 25, -12],
          "hit": [-18, 22, 15, 35],
          "guard": [-5, -45, 65, 8],
          "ko": [75, 30, 20, 45]
        }
      }
    }
  ]
}
```

## Reglas del rig

- Máximo 24 huesos por skin.
- Cada hueso debe tener como padre `-1` (raíz) o un índice anterior al suyo; esto evita ciclos y referencias futuras.
- `attach` indica dónde se conecta al hueso padre (0 = inicio, 1 = extremo).
- `length` se limita a 4–240 unidades; `width`, a 1–32.
- `angle` y las poses se expresan en grados y se limitan a -180–180.
- Las poses aceptadas son `idle`, `walk`, `air`, `attack`, `hit`, `guard` y `ko`. Cada lista sigue el orden de `bones`.
- Los cambios de estado interpolan las articulaciones durante 8 ticks.
- Las skins derivadas heredan el rig de su skin base y pueden reemplazarlo con uno propio.

Esta primera versión dibuja huesos y articulaciones como segmentos y puntos. Todavía no deforma una malla ni dobla automáticamente un sprite; esas capacidades y un editor visual quedan como trabajo posterior.
