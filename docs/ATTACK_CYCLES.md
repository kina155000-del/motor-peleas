# Ciclos declarativos de ataques

Una habilidad de ataque puede incluir `cycle`, una lista de entre 1 y 7
ataques completos adicionales, sin ciclos anidados. El campo opcional
`cycle_mode: "random"` elige una variante al azar desde el primer uso,
con probabilidades iguales e independientes (puede repetir). Conserva el
ataque elegido para que la IA consulte el alcance, coste y tipo reales.
Sin ese campo, el modo predeterminado es ordenado. El primer lanzamiento
usa la definición principal, y cada activación siguiente usa la próxima
variante; vuelve al inicio después de la última. La barra, enfriamiento,
IA y lanzamientos usan el ataque siguiente real, y la animación del
ataque en curso no cambia al avanzar la ranura. Se reinicia por ronda.

Cada variante se valida como una habilidad de la misma ranura, incluidas
sus capacidades protegidas. No combina transformaciones de fase, copia
al impactar ni transformación completa con un ciclo. Los mecanismos
existentes de copia de habilidad copian una sola variante; una imitación
completa conserva el ciclo con sus estadísticas aumentadas.

`visual_key` selecciona una animación y asset de proyectil/entidad
independientes para la habilidad actual. Claves admitidas:
`ataque_1_puno`, `ataque_1_patada`, `ulti_1` … `ulti_8`; pueden declararse
en las tablas `attacks`, `projectiles` y `entities` de una skin. Si falta
el recurso de una variante, se usa el de su ranura. Los eventos de audio
conservan el nombre de la ranura para compatibilidad con Audio Studio.

Ejemplo: una definitiva puede recorrer seis gemas, cada una con daño,
proyectil, efectos, teletransporte mediante reglas, o tiempo detenido
propios, sin cambiar fase ni estadísticas del luchador.

## Variantes ponderadas y definitivas especiales

En modo aleatorio, `cycle_weights` es opcional: una lista de enteros
positivos, uno por ataque (incluida la habilidad principal). La probabilidad
es el peso dividido por la suma. Por ejemplo, seis pesos de 99 y un peso
de 6 dan exactamente 1% a la séptima variante. El orden normal no cambia.

`ultimate_special` está reservado a definitivas y valida permisos antes
de cargar. Valores: `chronoprison` (240 ticks y guardia anulada),
`meteor_rain` (10 oleadas simultáneas de 10 meteoritos sobre todo el ancho jugable; impactos de suelo, contacto por tormenta limitado a una vez cada 12 cuadros), `planetary_blast`
(onda radial y destrucción de proyectiles), `illusions` (clones con
configuración spawn), `soul_drain` (zona centrada en el rival, daño,
inmovilización y robo de energía), `mental_betrayal` (sello de guardia
durante 180 ticks y daño directo), `snap` (fin inmediato del asalto,
sin resurrección ni voz KO del rival, destello de arena). Las protecciones
de combate se respetan salvo el KO excepcional del chasquido. El muñeco
de práctica conserva vida infinita. El permiso damage + visual permite
chasquido: solo debe concederse a paquetes de confianza.

## Guardia reflectante

Una defensa puede activar `reflect_energy: true` en su archivo de escudo.
Mientras mantiene guardia hacia el atacante y dispone de medidor, devuelve
proyectiles de energía, electricidad y magia sin componente físico hacia el
lanzador, y refleja los rayos de visión de calor (incluidas copias).
El reflejo consume medidor según el daño y conserva el daño del proyectil;
no refleja meteoritos, armas físicas, ataques inbloqueables ni un reflejo
previo. Los rayos se acortan visualmente en la guardia y regresan al origen.

La explosión planetaria admite `blast_bonus` (0–300) como daño adicional fijo sobre el daño proporcional al máximo de vida rival, sin cambiar el radio.


## Audio independiente por variante

En `character.json`, el objeto `sounds` admite las claves de `visual_key`
(`ataque_1_puno`, `ataque_1_patada`, `ulti_1`…`ulti_8`). Cada una
acepta una ruta de audio o hasta ocho variantes, igual que los eventos
normales. Audio Studio muestra cada variante declarada por su nombre,
aunque todavía no tenga clip. Los audios específicos se reproducen al
lanzar el ataque realmente elegido; si faltan, se usa el evento genérico
(`ataque_1` o `ulti`). La clave específica de la fase tiene prioridad,
seguida de la específica base y luego la genérica. Se conserva el canal
de ataque y la regla de no interrumpirlo salvo otro ataque del mismo
luchador. Las copias aleatorias de Kirby conservan su sonido propio.
