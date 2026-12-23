# Fight Clash Character Studio (Windows)

Aplicación de escritorio independiente para crear y empaquetar personajes del motor Fight Clash. No requiere abrir el editor de Godot para usarla.

## Ejecutar

Extrae y ejecuta CharacterStudio.exe. La aplicación se distribuye separada del juego y solo para Windows x86_64.

## Flujo de trabajo

1. **Perfil y estadísticas:** define ID interno, nombre, autor, versión, color, descripción, salud, velocidad, salto, energía, dimensiones, vuelo y permisos.
2. **Visual y animaciones:** elige code, assets, hybrid, rig o stickman. Los modos de sprites permiten importar hojas horizontales para idle, caminar, aire, ataque, golpe, guardia, KO y cada ranura de ataque; configura frames y FPS.
3. **Personaje modular:** configura un rig de hasta 24 huesos y crea piezas corporales desde el propio formulario. Cada pieza admite hueso, posición, tamaño y sprite independiente. También se puede editar el JSON completo para pivotes, rotación, escala, orden Z y animaciones.
4. **Ataques y defensa:** configura los cuatro ataques, hitbox, daño, costes, tiempos, knockback, defensa y parry. El bloque JSON avanzado permite definir proyectiles, entidades/invocaciones, efectos, autoefectos, beam, detención del tiempo, fases y reimpacto.
5. **Audio:** asigna archivos OGG, WAV o MP3 a los eventos de sonido y música propia.
6. **Recursos y documentos:** importa varios archivos de una vez. Imágenes, audio, JSON, Markdown, TXT y PDF se incluyen dentro del paquete.
7. **Validación y exportación:** valida campos básicos, ranuras obligatorias, permisos de vuelo, tipos de ataque, JSON visual, rig, piezas y existencia de recursos. Guarda un proyecto editable y exporta el paquete ZIP con extensión .CHA.

## Estructura exportada

    <id>/
      manifest.json
      character.json
      attacks/ (ataque_1, ataque_2, ataque_3, ulti)
      defenses/escudo.json
      assets/ (sprites, parts, resources)
      audio/
      docs/

El paquete conserva el contrato que consume CharDB: cinco ranuras obligatorias (cuatro ataques y escudo), API 1, modos visuales declarativos y recursos con rutas relativas. Los scripts de personaje siguen siendo declarativos y limitados por la lista de acciones/permisos del motor; el diseñador no ejecuta GDScript arbitrario.

## Compatibilidad y límites

- Imágenes: PNG, WebP, JPG, JPEG y SVG.
- Audio: OGG, WAV y MP3.
- Rig: máximo 24 huesos; cada padre debe ser una raíz o un hueso anterior.
- Piezas: máximo 16; se pueden vincular a un hueso o usar coordenadas fijas.
- Animaciones de hoja: hasta 1024 cuadros, FPS de 1 a 60.
- El diseñador genera el paquete y valida sus datos de autoría. La validación definitiva del motor se realiza al importar el .CHA dentro de Fight Clash; los permisos solicitados se confirman desde el juego.
- El proyecto se guarda en la carpeta elegida, incluyendo los recursos copiados y el archivo local studio_project.json para reabrirlo. Ese archivo local no se incluye dentro del .CHA exportado.

## Nota

Esta herramienta se compila únicamente en el job de escritorio Windows. No se añade a la APK Android ni cambia el juego Android.
