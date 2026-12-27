# Perfil de rendimiento para Android TV / Google TV / Fire TV

Las exportaciones con `android_tv` o `fire_tv` usan el perfil automáticamente,
incluidas las ediciones que traen personajes. El móvil normal, Lite, Windows,
Linux y Web mantienen su presentación anterior.

- La resolución lógica de los controles y combate sigue siendo 1280 × 720 y la
  simulación permanece a 60 ticks por segundo, con un máximo de 60 fotogramas
  de presentación en TV. No se modifica ninguna habilidad, IA, tiempo,
  hitbox, daño, duración de fase, eventos aleatorios, controles ni audios.
- Las hojas .CHA grandes con transparencias se compactan en páginas <= 2048 px:
  se conserva cada pixel de color/alfa, cuadro, FPS, tamaño lógico, offset y
  anclaje original. Los cuadros vacíos permanecen en la secuencia. Se conserva
  el primer cuadro completo para recortes/accesorios. Si el recorte no ahorra
  >= 15 %, la hoja usa el cargador convencional, incluida la paginación
  Android de 4096 px. No se modifican los paquetes originales.
- Al iniciar una pelea desde selección, la pantalla muestra progreso real
  entre hojas y eventos de audio de los dos luchadores elegidos, sus skins
  iniciales y sus fases seleccionadas. La arena reutiliza esa misma caché sin
  volver a decodificar. Las otras fases se cargan al necesitarlas.
- Un cuadro plano repetido no vuelve a emitir comandos de dibujo en cada tick
  de reposo/caminata/salto: posición y orientación sí cambian cada tick. El
  HUD se dibuja a 30 Hz con excepciones inmediatas para daño, guardia, ulti,
  fase y ronda. Los FX conservan todos sus elementos y se agrupa la geometría
  de lluvia, tormenta y arena para reducir comandos, sin perder partículas.
- Índices ZIP de paquetes integrados inmutables se reutilizan; los paquetes
  personales se revalidan. Las búsquedas de archivos son O(1). Solo se carga
  una pista musical general elegida en TV, no toda la colección en RAM.
  No se recorta ningún audio.
- La ventana de juego mantiene todos sus modos y menús. Las animaciones y
  efectos de ataque siguen al ritmo físico original.

## Validación

`FIGHTCLASH_TV_PERF_TEST=1 godot --headless --path . res://tests/tv_performance.tscn`
comprueba la ruta TV con un atlas sintético y, cuando están disponibles, paquetes
Bumblebee y Megatron. `FC_TV_TEST_PACKS` permite indicar otros .CHA separados por
punto y coma. Si se ejecuta con una pantalla real, comprueba además pixel por pixel
las páginas compactadas, incluidos colores semitransparentes.

Las pruebas en escritorio comprueban exactitud, compatibilidad y reducción
determinista del área de textura. No equivalen a medir FPS o RAM real de un
televisor físico; el modelo y el sistema operativo del dispositivo influyen.
