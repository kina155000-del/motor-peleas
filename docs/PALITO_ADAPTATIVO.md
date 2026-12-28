# Palito 1.1 — Adaptación del rival

Mecánica propia del Palito integrado, sin copia de movimientos, cosméticos, velocidad, defensa ni invocaciones.

- **Altura:** igual a la del rival principal en su forma actual. Se escala el ancho de Palito proporcionalmente a su cuerpo original, junto con su caja de daño y alcance de los golpes.
- **Vida máxima:** igual a la del rival. Conserva su propia proporción de vida al cambiar el máximo (40 % sigue siendo 40 %); no copia la vida actual del rival, no cura gratis ni resucita.
- **Potencia:** se suman los daños nominales de las cuatro habilidades del rival (ataque 1, ataque 2, ataque 3 y ulti). La mitad de esa suma se divide entre cuatro; esa cantidad se añade al daño completo de **cada** habilidad de Palito. Ejemplo: 100 + 200 + 300 + 400 = 1000; 1000/2/4 = **125 adicionales por habilidad**. En combos se reparte entre los golpes declarados, sin multiplicar la bonificación por cada impacto.
- Para un botón con variantes alternadas se usa su promedio; para variantes aleatorias ponderadas se usan sus pesos. Se cuentan componentes, impactos múltiples y ráfagas declarados; no se estiman efectos secundarios indefinidos, invocaciones o K.O. instantáneos.
- Se actualiza al empezar cada ronda, al elegir una fase inicial y en combate, incluidas transformaciones y tiempo detenido. Dos Palitos parten de sus estadísticas originales para evitar un bucle de daño creciente.

La vida variable se indica también en la selección. Los cuatro ataques, la guardia y la animación de Palito conservan sus características originales.
