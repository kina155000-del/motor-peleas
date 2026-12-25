# Dominios 2D, anidación y choque

Los dominios son zonas de una definitiva. Son genéricos: no dependen del
nombre o ID del personaje ni de un script externo. Se mantienen por separado,
con una única zona por cada luchador principal.

## Configuración de una definitiva

El manifiesto necesita el permiso `spawn`; si se declara bloqueo de
movimiento (`domain_lock:true`), también `time`. Los efectos de estado
requieren los permisos habituales. Ejemplo de una zona ofensiva:

```json
{
  "id": "santuario",
  "name": "Santuario",
  "kind": "spawn",
  "startup": 36,
  "active": 1,
  "recovery": 16,
  "cooldown": 1800,
  "cost": 100,
  "gain": 0,
  "damage": [{"type": "magic", "amount": 36}],
  "knockback": {"x": 0, "y": 0},
  "hitstop": 0,
  "hitstun": 4,
  "color": "#ef5c65",
  "spawn": {
    "entity": "zone",
    "domain": true,
    "domain_lock": false,
    "duration": 900,
    "interval": 30,
    "arm": 0,
    "x": 65,
    "w": 400,
    "h": 300,
    "hp": 2000,
    "max_alive": 1,
    "count": 1,
    "color": "#c93f59"
  }
}
```

- Solo `ulti`, con `entity:"zone"`, una entidad única (`count` y
  `max_alive` ambos 1) y sin `hex`. No son obstáculos sólidos.
- Todas las unidades son 2D y las duraciones se expresan en ticks de 60 Hz:
  900 ticks equivalen a 15 segundos. Tamaño permitido 60–1280 de ancho y
  60–720 de alto; duración 20–3600; intervalo 5–600; armado 0–300 (menor
  que la duración). Un dominio queda anclado al abrirse.
- Los pulsos emplean el daño, los efectos, las resistencias, la guardia y
  las inmunidades normales del combate. Un daño total cero desactiva los
  pulsos. No se dañan enemigos que estén fuera del campo.
- El dueño puede definir `self_effects` de tipo `might`, `haste` o
  `armor`. Solo actúan en su campo dominante y durante su duración
  declarada. No son estados permanentes y no perduran al salir.
- `domain_lock:true` impide movimiento y ataques normales de rivales en
  la zona dominante; no consume la ulti ni altera sus stats. Si el rival
  tiene energía y su propia ulti de dominio disponible, puede abrirla
  incluso mientras se encuentra bloqueado. Las protecciones iniciales,
  inmunidad absoluta y ward protegen contra el bloqueo.
- Para la apariencia, proporciona una animación en `skins[].entities.ulti`
  (o la clave `visual_key` del ataque). Una hoja transparente con la misma
  relación de aspecto de la zona produce la composición más fiel. Se escala
  al rectángulo mecánico real, detrás de los cuerpos, con borde de color.
  No necesita dibujar sobre el sprite del luchador ni alterar el escenario.

## Reglas de interacción

1. Al abrir un dominio dentro de otro enemigo ya activo, el interior se
   reduce hasta un 72% del ancho y alto del exterior y queda enteramente
   dentro de este. En el solapamiento prevalece el más reciente: sus pulsos,
   bloqueo y mejoras, no los del exterior. Fuera del interior, pero aún
   dentro del exterior, este último sigue activo.
2. Al declarar ambos lanzamientos con una diferencia máxima de 12 ticks
   (0.2 segundos), si sus campos se solapan aparece un **choque de dominios**.
   Los dos conservan sus tamaños normales y ambas artes y colores se muestran
   a la vez. En la región compartida se neutralizan los efectos especiales
   de ambos; fuera de ella cada uno funciona con normalidad. No se decide
   un ganador por orden de los jugadores ni se interrumpen las otras
   habilidades del combate.
3. Los temporizadores corren independientemente; si uno termina, el otro
   recupera los efectos en su zona restante. Se limpian al derrotar al
   dueño o al terminar/reiniciar la ronda. Las invocaciones no pueden
   expulsar los dominios del límite técnico de entidades.

El motor reconoce los paquetes anteriores de Gojo que declaraban una
definitiva `spawn zone` y el estado propio `muryo`: conserva su arte,
dimensiones, duración y daño doble mientras el Vacío Infinito domine,
sustituyendo su bloqueo global por uno local para permitir anidaciones y
choques. No hace falta reexportar su archivo ni sus audios.

Prueba automatizada: `res://tests/domains.tscn`. También admite las
variables de entorno `DOMAIN_GOJO` y `DOMAIN_SUKUNA` con rutas a paquetes
reales para verificar importación, arte y combates de ambas orientaciones.
