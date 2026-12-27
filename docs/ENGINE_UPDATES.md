# Actualizar Fight Clash desde el juego

Abre **ACTUALIZAR MOTOR** en el menú principal. Tras iniciar el menú se consulta
GitHub en segundo plano; puedes jugar sin Internet. La actualización corresponde
a tu plataforma y edición (incluidos Lite, Google/Android TV, Fire OS y -cha).
El motor compara el número de compilación de su rama de exportación y solo
acepta versiones más nuevas de la publicación unificada, con tamaño y SHA-256.
La descarga e instalación requieren dos acciones del jugador, no se ejecutan
automáticamente. Las descargas parciales se pueden cancelar.

* Android/TV/Fire OS: se descarga la APK oficial y se abre el instalador de
  Android. Si el dispositivo lo solicita, autoriza instalaciones desde Fight
  Clash. No desinstales la aplicación. El sistema verifica identidad y firma.
* Windows/Linux: la versión nueva se prepara aparte, abre el ejecutable verificado
  y, cuando el anterior ha terminado, lo sustituye conservando una copia
  .previous. Si no tiene permiso de escritura en la carpeta original, se abre
  la nueva versión desde la carpeta de descargas del juego; la anterior queda
  intacta. Los datos del jugador permanecen en user://.
* Web: GitHub no permite leer el CDN de archivos de releases mediante CORS.
  Descarga el ZIP oficial desde el mismo menú, selecciónalo con Aplicar ZIP
  descargado y confirma. En HTTPS/localhost, el service worker del juego
  prepara íntegramente la versión nueva en caché y recarga el mismo sitio;
  no se pierde la ubicación de los datos guardados. Si el navegador no permite
  service workers/caché, extrae el ZIP e instala los archivos del servidor
  manualmente. El catálogo de GitHub Pages no necesita cambios.

La primera compilación que contiene el actualizador se instala una vez de
forma habitual. Las compilaciones de desarrollo no se autoactualizan.
