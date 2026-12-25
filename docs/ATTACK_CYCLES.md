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

### Orden fijo con variante extra aleatoria

`cycle_mode: "ordered_bonus"` mantiene un recorrido normal y reserva el
último ataque de `cycle` como **bonificación**. Requiere al menos dos ataques
normales y una bonificación. La definición principal es el normal 1; en
la lista `cycle` se colocan los siguientes normales y, al final, el extra.
`cycle_bonus_chance` es obligatorio, numérico entre 0 y 1 (por ejemplo 0.10,
10%). No puede combinarse con `cycle_weights`.

En la primera oferta y tras cada lanzamiento real, el motor sortea una vez
si ofrecer el extra. Si no sale, ofrece el siguiente normal. Lanzar el
extra no consume el normal pendiente, aunque salga dos veces consecutivas.
Consultar coste, alcance, IA o barra no vuelve a sortear. Por ejemplo,
con secuencia normal 1→2→3→4 y bonificación B puede salir
1→2→B→3→B→B→4→1. El orden arranca en 1 en cada ronda, salvo que se sortee
B al comienzo. La semilla determina todos los sorteos.

Cada ataque tiene sus propios datos completos: `visual_key`, daño,
coste, hitbox, animación y sonido. Para cuatro puños individuales y un
golpe de cuatro brazos simultáneos, utilizar estas claves, en orden:
`ataque_1_puno_1`, `ataque_1_puno_2`, `ataque_1_puno_3`,
`ataque_1_puno_4`, `ataque_1_cuatro_punos`. Character Studio ofrece sus
ranuras de sprites y sonidos y admite `visual_key`, `cycle`,
`cycle_mode`, `cycle_bonus_chance` y `cycle_weights` en opciones
avanzadas del ataque. Audio Studio muestra las cinco ranuras por separado.
Las copias individuales conservan la variante concreta, una imitación
completa posee su propio orden y bonificación.

Cada variante se valida como una habilidad de la misma ranura, incluidas
sus capacidades protegidas. No combina transformaciones de fase, copia
al impactar ni transformación completa con un ciclo. Los mecanismos
existentes de copia de habilidad copian una sola variante; una imitación
completa conserva el ciclo con sus estadísticas aumentadas.

`visual_key` selecciona una animación y asset de proyectil/entidad
independientes para la habilidad actual. Claves admitidas:
`ataque_1_puno`, `ataque_1_patada`, `ataque_1_puno_1` …
`ataque_1_puno_4`, `ataque_1_cuatro_punos`, `ulti_1` … `ulti_8`; pueden declararse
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
El reflejo consume medidor según el daño entrante y devuelve el daño
base multiplicado por `reflect_damage_mult` (0–1; valor predeterminado 1).
Por ejemplo, 0.25 devuelve el 25 % del daño base, tanto en proyectiles como
en rayos; las resistencias y combos normales siguen aplicando.
`reflect_delay_ticks` (0–60, por defecto 0) retiene el proyectil en el
punto de reflexión y difiere el retorno del rayo. Seis ticks representan
0.10 s a 60 Hz. La captura consume el medidor al instante y no daña al
defensor; la devolución posterior respeta el final de la ronda.
`reflect_angle_degrees` (0–45, por defecto 0) desvía el retorno entre la
mitad de la apertura indicada y su valor completo, a ambos lados, con
la semilla del combate. Tanto proyectiles como rayos pueden fallar; la
trayectoria se fija al captar el ataque.
La guardia no refleja meteoritos, armas físicas, ataques inbloqueables ni un reflejo
previo. Los rayos se acortan visualmente en la guardia y regresan al origen.

La explosión planetaria admite `blast_bonus` (-300–300) como ajuste fijo de daño sobre el daño proporcional al máximo de vida rival, sin cambiar el radio.


## Audio independiente por variante

En `character.json`, el objeto `sounds` admite las claves de `visual_key`
(`ataque_1_puno`, `ataque_1_patada`, `ataque_1_puno_1`…
`ataque_1_puno_4`, `ataque_1_cuatro_punos`, `ulti_1`…`ulti_8`). Cada una
acepta una ruta de audio o hasta ocho variantes, igual que los eventos
normales. Audio Studio muestra cada variante declarada por su nombre,
aunque todavía no tenga clip. Los audios específicos se reproducen al
lanzar el ataque realmente elegido; si faltan, se usa el evento genérico
(`ataque_1` o `ulti`). La clave específica de la fase tiene prioridad,
seguida de la específica base y luego la genérica. Se conserva el canal
de ataque: solo otro ataque del mismo luchador o su derrota interrumpen
los clips. El diálogo de resultado es independiente. Las copias aleatorias
de Kirby conservan su sonido propio.

## Golpe serio y fondos temporales

`ultimate_special: "serious_punch"` exige damage + visual, una ulti melee
de un solo contacto, sin beam, ignore_guard, arc_slam ni copia. Se resuelve
mediante el hitbox ordinario. Una guardia activa orientada al atacante pierde
todo el medidor, incluso durante la ventana de parry, y no pierde vida.
Sin guardia activa, el daño equivale exactamente al 50% de la vida actual
al contacto, sin multiplicadores de combo, resistencia o armadura. Respeta
protecciones, invulnerabilidad y contraataques. El muñeco conserva vida infinita.

`attack_backdrop: "speedlines"` o `"impact"` requiere visual. El fondo se
dibuja temporalmente detrás de los luchadores mientras esté activo el ataque.
No altera el mapa ni sus colisiones; se retira al terminar o interrumpirse.
