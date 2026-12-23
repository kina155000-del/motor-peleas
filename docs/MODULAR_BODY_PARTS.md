# Piezas corporales modulares

Las skins pueden declarar hasta 16 piezas visuales independientes en `body_parts`.
Cada pieza puede tener su propia hoja de sprites y animaciones, un tamaño, pivote,
rotación, escala y orden de dibujo. Esto permite construir personajes por capas
sin exigir que todo el cuerpo esté en una única imagen.

## Ejemplo

```json
{
  "visual_mode": "rig",
  "skins": [
    {
      "id": "armadura",
      "rig": {
        "bones": [
          {"name":"torso","parent":-1,"length":42,"width":12},
          {"name":"brazo_izq","parent":0,"attach":0.25,"length":28,"width":8}
        ],
        "poses": {
          "idle": [0, 0],
          "walk": [0, 18],
          "attack": [0, -65]
        }
      },
      "body_parts_hide_base": true,
      "body_parts": [
        {
          "id":"torso",
          "bone":0,
          "attach":0.45,
          "w":48,
          "h":58,
          "pivot_x":24,
          "pivot_y":29,
          "z_index":0,
          "sprites":{"idle":{"file":"assets/parts/torso_idle.png","frames":1,"fps":8}}
        },
        {
          "id":"brazo_izq",
          "bone":1,
          "attach":1.0,
          "w":32,
          "h":36,
          "pivot_x":16,
          "pivot_y":18,
          "z_index":1,
          "sprites":{
            "idle":{"file":"assets/parts/arm_idle.png","frames":1},
            "attack":{"file":"assets/parts/arm_attack.png","frames":4,"fps":12}
          }
        },
        {
          "id":"cabeza",
          "bone":-1,
          "x":0,
          "y":-104,
          "w":34,
          "h":38,
          "pivot_x":17,
          "pivot_y":19,
          "z_index":2,
          "sprites":{"idle":"assets/parts/head.png"}
        }
      ]
    }
  ]
}
```

## Campos por pieza

- `id`: identificador único de la pieza dentro de la skin.
- `bone`: índice de hueso (0–23). Usa `-1` para colocarla con coordenadas fijas.
- `attach`: punto de unión sobre el hueso, de 0 a 1.
- `x`, `y`: desplazamiento local; el eje Y negativo apunta hacia arriba.
- `w`, `h`: tamaño visual de la pieza.
- `pivot_x`, `pivot_y`: pivote de rotación y escala dentro del sprite.
- `rotation`: rotación inicial en grados.
- `scale`: escala visual de 0.1 a 4.
- `z_index`: capa de dibujo de -20 a 20.
- `color`: color de respaldo cuando no hay sprite válido.
- `sprites`: animaciones por estado: idle, walk, air, attack, hit, guard, ko,
  timestop y ranuras ataque_1, ataque_2, ataque_3 y ulti.

`body_parts_hide_base: true` oculta el dibujo corporal principal y deja que las
piezas declaradas formen el personaje. Si es false, las piezas se dibujan como
capas adicionales sobre el cuerpo existente.

## Compatibilidad y límites

- Máximo 16 piezas por skin; cada pieza admite hojas animadas independientes.
- Una pieza unida a un hueso sigue su posición y orientación interpoladas.
- Sin rig, la pieza usa coordenadas locales fijas desde el centro de los pies.
- La herencia de skins copia piezas, animaciones y configuración de ocultación.
- Los recursos ausentes usan el color/rectángulo de respaldo y no impiden cargar
  el personaje.
- El sistema no separa todavía físicamente una extremidad durante el combate:
  esta función visual de ensamblaje no debe confundirse con una mecánica de
  desmembramiento o con las hurtboxes anatómicas.
- Las hitboxes anatómicas siguen siendo independientes; no se deforman
  automáticamente con cada hueso.

Las hojas de cada pieza son secuencias horizontales y siguen los límites y la
validación de hojas de sprites del cargador de skins.
