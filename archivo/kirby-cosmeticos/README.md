# Cosméticos de copia de Kirby — archivo pausado

**No habilitado en el juego.** PARRA pidió guardar el trabajo y continuar después el 28 de diciembre de 2026. Se guardan exclusivamente ocho diseños aprobados, sin publicar el lote anterior rechazado ni cambiar Kirby en main.

## Aprobados (en orden alfabético)

| N.º | Personaje | Diseño | Fuente |
|---:|---|---|---|
| 1 | Alba | Mini hacha blanca de dos filos | [01_Alba.zip](01_Alba.zip) |
| 2 | Arcano | Capucha ajustada azul oscuro y visor celeste fino | [02_Arcano.zip](02_Arcano.zip) |
| 3 | Asta | Mini espada negra de antimagia | [03_Asta.zip](03_Asta.zip) |
| 4 | Ben 10 | Pelo castaño ajustado y Omnitrix con correa alrededor de su manito | [04_Ben_10.zip](04_Ben_10.zip) |
| 5 | Bob Esponja | Corbata roja sola en base; casco azul con aro elevado en Invincibubble | [05_Bob_Esponja.zip](05_Bob_Esponja.zip) |
| 6 | Bowser | Pelo naranja y cuernos marfil en base; cresta y cuernos más afilados en Giga | [06_Bowser.zip](06_Bowser.zip) |
| 7 | Bruja Escarlata | Solo diadema roja de dos puntas | [07_Bruja_Escarlata.zip](07_Bruja_Escarlata.zip) |
| 8 | Bumblebee | Brazo mecánico de energón que sustituye el brazo rosa y el martillo visual | [08_Bumblebee.zip](08_Bumblebee.zip) |

## Punto de reanudación

Siguiente: **Byte Prime**. Su modelo real fue inspeccionado: gato mecha azul, verde lima, visor celeste, garra fotónica. Aún no se eligió accesorio. Continuar de uno en uno en orden alfabético, revisando el .CHA actual antes de diseñar.

## Reglas de integración posterior

- No cambiar habilidades, daños, duración de la copia, tamaño o hitbox de Kirby; la copia mantiene sus 30 segundos.
- Los cosméticos deben formar parte de cada fotograma del sprite, no moverse como capas independientes. Los accesorios de arma sustituyen visualmente el martillo y se mantienen en la mano que lo empuña. El brazo de Bumblebee reemplaza realmente la mano rosa.
- Ben 10, Bob, Bowser, Wanda y Bumblebee tienen atlas de poses fusionados, recortados y con offsets originales. Alba y Asta tienen los montajes de mano probados y aprobados; todavía deben consolidarse a fotogramas fusionados sin alterar su diseño. La diadema fina de Arcano (v3) aún necesita fusionarse pose por pose.
- Prototipo de pruebas basado en el commit 605641cac0713694e3b3843ad9196cc49d07a776. Sus cosméticos genéricos NO fueron aprobados. Los ZIP conservan parches y fuentes; no incorporar el atlas genérico. Los parches se aplican como referencia, en orden, sobre el motor actual una vez revisados.
- Se incluye una instantánea del código de prueba (solo referencia, no instalarla directamente); adaptar a main actual y comprobar carga y memoria en PC/TV simulada. Verificar ambas orientaciones, fotogramas, fases, copia/expiración y todas las habilidades.
- Los cosméticos siguen archivados hasta autorización posterior. La actualización de Bob 2.2 (tamaño de Invincibubble) es independiente y ya fue publicada.

## Integridad

[indice.json](indice.json) conserva el orden, la elección aprobada, SHA-256 y tamaño de cada fuente.

Los scripts y logs de revisión fueron adaptados a rutas portables (review-work/); preparar los paquetes originales y el directorio de pruebas antes de ejecutar. El arte aprobado no fue modificado.
