# Hoja de ruta técnica de ightCHA

Este documento es el registro de implementación. Una tarea solo pasa a **completada** cuando existe código funcional, una prueba reproducible y documentación. La exportación de Android en CI no sustituye una prueba en un teléfono físico.

## Fase 1 — Estabilización

Estado: **en curso**

- [x] Corregir la documentación del tamaño máximo de `.CHA` (512 MB comprimidos) y los límites reales de entidades.
- [x] Aplicar el límite de 150 de daño por impacto a entidades de daño repetido.
- [x] Añadir prueba de regresión: 150 permitido y 151 rechazado.
- [ ] Ampliar pruebas de combate: colisiones simultáneas, KO en hitstop, guard break, proyectiles y entidades al límite, reinicio de ronda y persistencia de energía.
- [ ] Revisar presupuestos de CPU/memoria para Android de gama baja y medirlos antes de cambiar límites globales.
- [ ] Validar instalación, controles táctiles, audio, suspensión/reanudación y partidas largas en dispositivos Android físicos.

Criterio de salida: suite headless completa, exportaciones Android/Windows/Linux exitosas y matriz de pruebas físicas documentada.

## Fase 2 — Motor visual

Estado: **pendiente**

- [ ] Partículas declarativas con límites de cantidad, vida, velocidad, gravedad y presupuesto por efecto.
- [ ] Auras persistentes y ondas de choque con actualización determinista y colisiones opcionales.
- [ ] Esqueleto 2D por huesos y articulaciones, jerarquías acotadas y poses interpoladas.
- [ ] Transiciones entre animaciones, curvas de interpolación y cancelación segura de estados.
- [ ] Pruebas de límites, determinismo y rendimiento de cada sistema visual.

Criterio de salida: sistemas configurables desde `.CHA`, sin código arbitrario y con degradación segura si faltan recursos.

## Fase 3 — Combate

Estado: **pendiente**

- [ ] Agarre con validación de alcance, prioridad, escape y ventanas de invulnerabilidad.
- [ ] Lanzamientos con trayectoria, colisión, aterrizaje y recuperación.
- [ ] Combos aéreos con gravedad, límites de malabares y escalado de daño.
- [ ] Reacciones y remates con estados de combate explícitos y cancelaciones controladas.
- [ ] IA por estados: distancia, defensa, castigo, salto, recursos y recuperación; dificultad configurable.
- [ ] Pruebas de exploits, encadenamientos infinitos y equilibrio básico.

Criterio de salida: mecánicas compatibles con teclado, mando y táctil; reproducibles con semilla fija.

## Fase 4 — Contenido y herramientas

Estado: **pendiente**

- [ ] Escenarios seleccionables con límites de objetos, capas, colisiones y recursos.
- [ ] Editor de personajes: estadísticas, skins, animaciones, huesos y validación de paquetes.
- [ ] Editor de habilidades: hitboxes, tiempos, proyectiles, efectos y previsualización.
- [ ] Laboratorio de combate: seleccionar luchadores, grabar/reproducir entradas, reiniciar posiciones y mostrar hitboxes/datos.
- [ ] Importación/exportación `.CHA` validada y mensajes de error accionables.

Criterio de salida: las herramientas generan paquetes que pasan el mismo validador y pruebas que los paquetes importados.

## Reglas de ingeniería

1. Mantener la arquitectura y los sistemas existentes; preferir cambios pequeños y compatibles.
2. Los paquetes `.CHA` son declarativos: nunca ejecutar GDScript, expresiones ni código externo del paquete.
3. Toda colección dinámica y cada efecto deben tener límites explícitos y pruebas de saturación.
4. No reducir límites de forma arbitraria: medir primero y conservar un comportamiento razonable en Android.
5. Cada cambio debe pasar la prueba headless y las exportaciones CI antes de considerarse integrado.
6. Los dispositivos físicos requieren pruebas manuales o un laboratorio Android conectado; no se marcarán como validados por una compilación CI.
