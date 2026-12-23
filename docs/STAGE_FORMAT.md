# Formato ampliado de escenarios

Los escenarios integrados viven en `res://stages/*.json`. Los paquetes `.CHA` pueden incluir escenarios declarativos en `character.json` mediante `"stages": ["stages/mi_mapa.json"]`. Los mapas de paquetes pasan por el mismo normalizador y no ejecutan código externo.

## Opciones del escenario

- `theme.preset`: `night`, `sunset`, `storm`, `void` o `forest`.
- `theme.floor`: `lines`, `tiles`, `grid`, `ice`, `hex`, `metal`, `wood`, `sand` o `neon`.
- `theme.top`, `horizon`, `ground`, `ridge`, `line`: colores HTML opcionales.
- `theme.mountains`, `theme.moon`, `theme.ridge_points`: silueta y decoración de fondo.
- `bounds.left/right`: límites laterales; al menos 300 unidades de ancho.
- `gravity`, `friction`: física global del escenario.
- `background`: textura de fondo del proyecto.
- `pit_edges`, `fall_y`: vacío y altura de KO por caída.
- `custom_ground: true` activa terreno discontinuo: el personaje solo aterriza en los tramos declarados y cae por los huecos. Requiere `ground_segments` y activa automáticamente `pit_edges`.
- `ground_segments`: hasta 64 superficies de suelo estáticas con `x`, `y`, `w`, `thickness`, `color` y `top_color`. Cada tramo tiene colisión superior de una sola dirección, puede situarse a una altura distinta y permite atravesarlo con abajo + salto; los huecos entre tramos son vacíos reales. La aparición inicial y los peligros de suelo respetan la altura de cada tramo. La IA también puede saltar entre alturas y descender.

## Plataformas

Hasta 64 plataformas unidireccionales por mapa. Todas permiten atravesarlas hacia abajo con abajo + salto. Cada entrada admite:

- `x`, `y`, `w`: posición base y ancho.
- `thickness`: grosor visual.
- `color`, `top_color`: colores propios.
- `motion_x`, `motion_y`: amplitud de movimiento horizontal/vertical en unidades.
- `motion_speed`, `motion_phase`: velocidad y fase del movimiento sinusoidal.

Las plataformas móviles transportan al luchador que permanece apoyado sobre ellas. El reloj ambiental es determinista y se detiene durante el timestop.

## Peligros

Hasta 64 peligros. Se conservan las zonas tradicionales de suelo. Si se define `y`, el peligro se convierte en un rectángulo situado en cualquier altura y comprueba la intersección con el cuerpo del luchador. Se mantienen `damage`, `heal`, `status`, temporizador `period/on`, `every`, `amount`, `damage_type`, `effects` y `color`.

## Decoración vectorial

Hasta 96 elementos decorativos, en capa `back` o `front`. No tienen colisión y no alteran la física. Formas permitidas:

- `rect`: `x`, `y`, `w`, `h`.
- `circle`: `x`, `y`, `r`.
- `line`: `x`, `y`, `x2`, `y2`, `width`.
- `polygon`: `points`, entre 3 y 24 pares `[x, y]`.

Todas las formas admiten `color`. Las coordenadas, tamaños, cantidad de puntos y colores se validan y limitan antes de dibujar. Los ejemplos `laboratorio_cinetico.json` y `puente_aereo.json` muestran combinaciones completas.
