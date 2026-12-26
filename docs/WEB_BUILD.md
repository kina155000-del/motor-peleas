# Fight Clash · versión Web / HTML

El archivo **FightClash-Web.zip** contiene el juego completo como exportación
Godot 4.4.1 (HTML, JavaScript, WebAssembly y PCK). No es el índice del catálogo
de personajes: es el motor ejecutable en un navegador compatible con WebGL 2.

## Jugar

1. Extrae **todo** el ZIP a una sola carpeta. No renombres ni separes los
   archivos index.html/index.js/index.wasm/index.pck.
2. Para alojarlo, publica el contenido de esa carpeta en un servidor web
   HTTPS, o durante pruebas locales abre una terminal en la carpeta y ejecuta
   `python -m http.server 8000`.
3. Abre **http://localhost:8000/** (si usas el servidor local) o tu página
   HTTPS. El navegador necesita WebGL 2 y WebAssembly. Chrome, Edge y Firefox
   recientes son recomendados. No abras index.html con doble clic (file://);
   los navegadores restringen la carga local de WebAssembly/PCK.
4. Haz clic en el juego para activar el audio. Usa teclado o mando compatible;
   en un móvil puede ser necesario conectar un mando o teclado.

La exportación usa el renderer 2D Compatibility, sin hilos, sin exigir
SharedArrayBuffer ni cabeceras COEP/COOP. No requiere instalación ni servicios
externos. Un servidor de archivos debe servir .wasm como application/wasm;
los servidores HTTPS convencionales y el servidor Python actual lo hacen.

## Personajes y memorias IA

En **Personajes y mods → Importar .CHA / ZIP**, el navegador abre su selector
de archivos real. También se pueden seleccionar carpetas con subcarpetas
cuando el navegador admite webkitdirectory. Los archivos se leen localmente;
el motor valida los paquetes y pide los permisos exactamente como en las
ediciones de escritorio. No se suben a Internet. Por límites de memoria de
WebAssembly, la edición Web acepta hasta 128 MiB por personaje y 256 MiB por
selección (máximo 1024 archivos). Las importaciones de JSON de IA conservan
el límite existente de 64 MiB. Las memorias IA pueden descargarse desde Ajustes.

Los datos importados y las preferencias quedan en el almacenamiento de ese
navegador/origen (IndexedDB). Al borrar datos del sitio, usar modo privado,
cambiar puerto/dominio o navegador, el almacenamiento puede ser distinto;
descarga copias de tus memorias IA y conserva tus archivos .CHA originales.
Esta edición estándar no inserta personajes externos en el juego por defecto.

## Desarrolladores

Con Godot 4.4.1 y su plantilla web_nothreads_release.zip instalada, ejecuta:

```sh
GODOT_BIN=godot tools/web_build/export.sh /ruta/de/salida
```

Genera FightClash-Web.zip y su SHA-256. El flujo independiente web-build.yml
verifica la exportación y ejecuta una prueba con Chromium antes de publicar
una Release web-build-N (sin reemplazar la Release nativa más reciente).
La plantilla oficial se documenta en:
https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_web.html
