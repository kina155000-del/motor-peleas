# Fight Clash Audio Studio

Herramienta de escritorio de audio, sin navegador, Python ni acceso a Internet.

- Abre archivos .HTML guardados por los editores de audio (formatos Doom, Bob y Steve), .CHA y .ZIP de personaje, y proyectos .FCAUDIO. Lee el HTML únicamente como texto: nunca ejecuta sus scripts.
- Selecciona un evento de la fase base, una fase alternativa, o la música. Escucha, reemplaza, añade hasta ocho variantes por evento, elimina o restaura el sonido que tenías al abrir el archivo.
- Una fase sin sonido propio hereda el sonido base.
- **Guardar proyecto** crea un archivo .FCAUDIO que puedes abrir en Audio Studio y seguir editando. **Exportar .CHA** crea el archivo listo para importar al juego. Ambos son ZIP de personaje estándar; el editor conserva los recursos originales y solo actualiza las referencias de audio. La restauración usa el estado al abrir el documento.
- Formatos compatibles con el motor: WAV PCM 16 bits mono/estéreo de 8 a 48 kHz, OGG Vorbis, MP3. Límites: efectos 64 MiB, música 256 MiB y paquete 512 MiB.

Windows: extrae todo el ZIP del programa y abre FightClash-Audio-Studio.exe. En Audio Studio pulsa «Abrir archivo…» y selecciona el HTML que Windows o el navegador no te permitía abrir. No cambies la configuración de seguridad de Windows. Si el archivo está en OneDrive, espera a que termine de descargarse. El ejecutable puede estar sujeto a las políticas de seguridad de Windows para aplicaciones descargadas.

Prueba de humo:
`godot --headless --path tools/audio_studio -- --audio-studio-smoke`
o `FightClash-Audio-Studio.exe --headless -- --audio-studio-smoke`.
La variable AUDIO_STUDIO_SMOKE_OUTPUT permite elegir la ruta del .CHA de prueba; la prueba genera sus propias muestras sin archivos externos. AUDIO_STUDIO_REAL_INPUTS (opcional) permite probar editores HTML específicos separados por |.
