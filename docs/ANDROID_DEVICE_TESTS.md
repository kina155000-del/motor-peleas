# Validación de Fase 1 en Android físico

Esta matriz completa la parte reproducible de la validación, pero **no equivale a una prueba ya ejecutada**. Debe rellenarse en un teléfono Android real; una exportación de CI o una prueba headless no certifican rendimiento ni ciclo de vida móvil.

## Preparación

1. Instalar el APK de la compilación más reciente de GitHub Actions.
2. Conectar el teléfono por USB, habilitar depuración USB y comprobar `adb devices`.
3. Registrar modelo, versión de Android, RAM total, resolución y modo de ahorro de batería.
4. Desactivar temporalmente el ahorro de batería y cerrar aplicaciones no necesarias.
5. Guardar el identificador del commit y del workflow que generó el APK.

## Captura inicial

Sustituir `<paquete>` por el applicationId configurado en el proyecto:

```bash
adb shell dumpsys meminfo <paquete>
adb shell dumpsys cpuinfo
adb shell dumpsys gfxinfo <paquete> reset
```

## Prueba de carga sostenida

1. Ejecutar una partida de 1 jugador contra IA durante 10 minutos.
2. Repetir con IA contra IA durante 10 minutos.
3. En ambas partidas, provocar uso repetido de proyectiles, torretas, entidades, partículas y auras.
4. Cambiar de ronda varias veces y comprobar que los efectos temporales se limpian.
5. Repetir la prueba después de suspender la aplicación durante 30 segundos y reanudarla.
6. Registrar memoria y CPU al inicio, a los 5 minutos y al terminar:

```bash
adb shell dumpsys meminfo <paquete>
adb shell dumpsys cpuinfo
adb shell dumpsys gfxinfo <paquete>
```

## Prueba funcional del ciclo de vida

- [ ] Instalación limpia y primer inicio.
- [ ] Menús y selección de personajes.
- [ ] Controles táctiles: botones simultáneos, joystick y salto.
- [ ] Audio de efectos y música.
- [ ] Suspender y reanudar desde segundo plano.
- [ ] Bloquear/desbloquear la pantalla.
- [ ] Completar al menos 10 rondas sin cierre ni bloqueo.
- [ ] Volver al menú y comenzar otra partida.
- [ ] Verificar que no se acumulan proyectiles, entidades o efectos de rondas anteriores.

## Criterios de aceptación

- Sin cierres, ANR, errores fatales ni pantallas congeladas.
- Controles y audio funcionales antes y después de reanudar.
- Sin crecimiento continuo de memoria después del periodo inicial de calentamiento.
- Sin degradación progresiva que impida jugar con fluidez.
- Registrar cualquier caída de FPS, pico de CPU, pico de memoria o recurso visual ausente.

No se fija un límite universal de memoria/CPU sin conocer el modelo del dispositivo. El resultado debe interpretarse junto con RAM, versión Android, resolución y condiciones de la prueba.

## Registro de ejecución

| Campo | Resultado |
|---|---|
| Dispositivo / modelo | Pendiente |
| Android | Pendiente |
| RAM | Pendiente |
| Commit | Pendiente |
| Workflow / APK | Pendiente |
| CPU inicial / pico / final | Pendiente |
| Memoria inicial / pico / final | Pendiente |
| Prueba sostenida 20 min | No ejecutada |
| Suspensión / reanudación | No ejecutada |
| Controles / audio | No ejecutado |
| Cierres / ANR | No ejecutado |
| Resultado | Pendiente de dispositivo físico |
