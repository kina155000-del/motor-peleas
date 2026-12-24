# Protección inicial por ronda

En `character.json`, dentro de `stats`, se puede declarar
`"round_protection_ticks": 1200`. A 60 ticks de simulación por segundo,
1200 equivale a 20 segundos de combate. Rango admitido: 0–3600; 0 es
el valor predeterminado. Requiere el permiso `status` en el manifiesto.

El contador se reinicia al inicio de cada ronda y no se consume durante
la presentación, pausa ni las pausas de impacto. Está separado de
`protection_ticks` de fases, por lo que cambiar de fase, transformar o
copiar habilidades no lo reinicia ni lo elimina. No se hereda al copiar
la forma ni al crear aliados.

Mientras está activo, el personaje puede luchar normalmente y se
protege de golpes incluso penetrantes, proyectiles, ataques de
invocaciones, zonas, daño directo y periódico, estados negativos,
agarres por impacto, teletransporte hostil y tiempo detenido del rival.
El Hex enemigo tampoco afecta al protegido. El marcador dorado sobre
el personaje señala la protección. No altera la física de plataformas
ni las reglas de victoria por tiempo.

Para aumentar la carga de definitiva se puede ajustar `gain` en cada
ataque y usar una regla validada de energía (permiso `heal`), por ejemplo
`{"rules":[{"on":"tick","every":60,"do":[{"act":"energy","amount":5}]}]}`.
La mitigación de la guardia base se declara en la habilidad de tipo
`guard` con `"mitigation": 0.8` (80%). Las transformaciones completas
mediante `mirror_stats` siguen copiando las estadísticas del rival y
aplicando su factor, independientemente de la protección inicial.


## Inmunidad absoluta de una fase

Una fase puede declarar `absolute_immunity: true` para bloquear todo daño
mientras permanezca activa, incluso el chasquido excepcional y caídas fuera
de escenario (el luchador se recoloca con su vida intacta). El campo es
opcional; otras fases y protecciones mantienen su comportamiento previo.
Para Creativo de Steve usamos duración y protección de 3600 ticks (60 s),
más inmunidad absoluta. Al volver a la forma base se pierde la inmunidad.
