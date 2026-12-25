# Catálogo externo de personajes · Fight Clash

El sitio es estático, en GitHub Pages, y los personajes **no se integran dentro de la APK ni del ejecutable**. Los archivos originales .CHA / .ZIP se conservan en `character-packs/`. Godot ignora esa carpeta y las exportaciones excluyen explícitamente los archivos. Las cargas de personajes no disparan la compilación del motor.

## Activación inicial de Pages

1. En el repositorio [Settings → Pages](https://github.com/kina155000-del/motor-peleas/settings/pages), elige **Build and deployment → Source → GitHub Actions**.
2. Ejecuta [Catálogo de personajes](https://github.com/kina155000-del/motor-peleas/actions/workflows/character-catalog.yml) con **Run workflow** en main. El sitio será [Fight Clash / Personajes](https://kina155000-del.github.io/motor-peleas/).
3. En la propia página, abre **Subir personajes**, selecciona tus archivos y utiliza un token granular de GitHub limitado a este repositorio con Contents: Read and write. Recomendamos una caducidad corta. No uses un token clásico amplio, no lo publiques, no lo compartas por mensajes y revócalo si lo necesitas. No hay contraseña ni token guardado en HTML, cookies, localStorage, sessionStorage ni el repositorio. Se envía únicamente a la API oficial de GitHub y se limpia del formulario al comenzar la carga.
4. Confirma que los paquetes pueden publicarse. Se crea un único commit en `main`, sin sobrescribir archivos existentes salvo que lo autorices expresamente, y sin forzar la rama. Si hay un cambio concurrente o protección de rama, la página informa del error y no presenta la operación como confirmada.
5. Al finalizar el flujo, recarga el catálogo. La descarga general incluye la versión recomendada (más reciente según su número de versión) por ID. Desde el sitio puedes mostrar y descargar otras versiones. Si no hay personajes, el botón de descarga general permanece desactivado.

Es un **repositorio público**. Los .CHA/ZIP son archivos completos: incluyen sprites, datos y, si existen, voces, música y otros assets. Sube solamente material que puedas y quieras compartir públicamente. GitHub Pages no proporciona un servidor privado de subida: el acceso granular de GitHub autentica al propietario, que modifica su propio repositorio desde el navegador.

## Despliegue separado de la aplicación

- El flujo `character-catalog.yml` responde a cambios en `character-packs/`, al código del catálogo/publicación o a ejecución manual; los commits exclusivos de personajes no recompilan el juego.
- Se comprueba la estructura, JSON, rutas, CRC y límites de seguridad de cada archivo, seguido por el importador del motor Godot. Los paquetes no compatibles se registran como rechazados y no se incluyen.
- Se conserva cada paquete válido byte a byte. La descarga `FightClash-Personajes.zip` contiene un archivo por ID, sin extraer ni ejecutar el contenido. Las versiones anteriores válidas se publican individualmente.
- Se genera un release separado `characters-N` con archivos individuales, ZIP, catálogo y `SHA256SUMS.txt`. No se marca como latest para conservar la última versión del motor.
- Pages aloja únicamente HTML y metadatos, no los archivos grandes. Los enlaces apuntan al release de personajes. Si Pages todavía no está habilitado, el proceso deja las descargas y el artefacto preparados; habilítalo desde Settings y vuelve a ejecutar el flujo.
- El archivo fuente `catalog/index.html` es el cargador autocontenido. Si lo abres localmente, el catálogo público se muestra cuando Pages esté publicado. Para cargar se usa la API de GitHub directamente, con autenticación.

El catálogo no usa servicios externos de almacenamiento ni código de terceros en el navegador. Para lotes, acepta hasta 20 archivos de 50 MiB cada uno, 200 MiB totales desde la interfaz; archivos mayores a ese límite no se suben por la interfaz.
