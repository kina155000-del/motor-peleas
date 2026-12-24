# Ciclos declarativos de ataques

Una habilidad de ataque puede incluir `cycle`, una lista de entre 1 y 7
ataques completos adicionales, sin ciclos anidados. El primer lanzamiento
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
