# Fight Clash — locutor
Grabaciones de voz sintetizadas localmente con Piper y la voz española es_ES-davefx-medium.
Modelo y tarjeta: https://huggingface.co/rhasspy/piper-voices/tree/main/es/es_ES/davefx/medium
Dataset CC0: https://github.com/OHF-Voice/voice-datasets
SHA256 del modelo: d2c9224e122321aac3c33343957fff4d0f465226cb74c66b0f520ca3f8c0dd07

Los bancos contienen solo frases habladas originales del presentador, con un tratamiento moderado de voz grave, compresión y eco. No contienen música ni el modelo de síntesis. El motor abre el banco del luchador elegido bajo demanda. Para regenerar las grabaciones tras añadir personajes al catálogo, usar tools/gen_announcer.py con Piper >= 1.5, el modelo y FFmpeg. Sin grabación exacta, se usa la voz española del sistema; si no hay voz compatible, se anuncia la esquina y se muestra el nombre.
