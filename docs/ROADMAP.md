# Hoja de ruta técnica de ightCHA

Este documento es el registro de implementación. Una tarea solo pasa a **completada** cuando existe código funcional, una prueba reproducible y documentación. La exportación de Android en CI no sustituye una prueba en un teléfono físico.

## Fase 1 — Estabilización

Estado: **en curso — endurecimiento del código y pruebas automatizadas ampliadas; validación física pendiente**.

- [x] Corregir la documentación del tamaño máximo de `.CHA` (512 MB comprimidos), entidades, proyectiles y presupuesto de scripts.
- [x] Aplicar el límite de 150 de daño por impacto a entidades de daño repetido.
- [x] Añadir prueba de regresión: 150 permitido y 151 rechazado.
- [x] Centralizar la admisión de proyectiles: máximo 1500 globales y 750 por luchador, incluidos los disparos de torretas.
- [x] Aplicar el mismo límite de 200 entidades por luchador a estructuras ambientales y entidades de habilidades.
- [x] Limpiar proyectiles, entidades, estados visuales transitorios y cinemáticas al iniciar cada ronda, conservando la energía de ulti.
- [x] Copiar paquetes `.CHA` en bloques de 1 MiB para evitar duplicar en memoria archivos de hasta 512 MB.
- [x] Rechazar rutas duplicadas y verificar tamaños de todas las entradas del ZIP antes de validar el contenido.
- [x] Acotar rutas de paquetes a 1024 caracteres y directorios centrales ZIP a 64 MiB para limitar memoria durante la validación.
- [x] Limitar el intérprete de mods a 128 acciones por tick y por personaje.
- [x] Añadir regresiones para impactos simultáneos, guard break, KO durante hitstop, límites de proyectiles/entidades y reinicio de ronda.
- [x] Añadir regresiones para rechazar paquetes `.CHA` por tamaño comprimido y archivos que no tienen cabecera ZIP.
- [x] Documentar una matriz reproducible de pruebas Android físicas en [ANDROID_DEVICE_TESTS.md](ANDROID_DEVICE_TESTS.md); su ejecución real sigue pendiente.
- [ ] Medir CPU y memoria en Android de gama baja bajo carga sostenida antes de modificar los límites de texturas y recursos.
- [ ] Validar instalación, controles táctiles, audio, suspensión/reanudación y partidas largas en dispositivos Android físicos.

Criterio de salida: suite headless completa, exportaciones Android/Windows/Linux exitosas y matriz de pruebas físicas ejecutada y registrada. La documentación de la matriz está disponible, pero no sustituye su ejecución.

## Fase 2 — Motor visual

Estado: **en curso — partículas declarativas y auras persistentes integradas; ondas de choque, esqueleto 2D y transiciones pendientes**

- [x] Partículas declarativas con límites de cantidad (1200 globales, 64 por emisión), vida, velocidad, gravedad, tamaño y actualización determinista.
- [x] Añadir pruebas de saturación global (1200), múltiples emisores simultáneos y rechazo de parámetros/color inválidos.
- [ ] Medir coste sostenido de partículas en Android físico.
- [x] Auras persistentes ligadas al luchador, con límite de 4 por luchador/8 globales, radio, intensidad, pulso y duración acotados; accesibles desde `.CHA`.
- [ ] Ondas de choque con actualización determinista y colisiones opcionales.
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
