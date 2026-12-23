class_name Sfx
extends Node
## Gestor global de efectos y música. Los audios personalizados viven
## independientemente de las animaciones y del ciclo de vida de cada luchador.

const VOICES := 10
const MAX_PROTECTED_VOICES := 64
const MIN_GAP_MS := 40

var _players: Array[AudioStreamPlayer] = []
var _protected_voices: Array[AudioStreamPlayer] = []
var _voice_owners: Dictionary = {} # instance_id -> fighter owner_id
var _music: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _last_ms := {}
var played := 0

func _init() -> void:
	_rng.randomize()

func _ready() -> void:
	# Reserva clásica para futuros efectos genéricos del motor.
	for i in range(VOICES):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)

## Cada reproductor tiene su propio cursor. Solo duplicar para cambiar el bucle.
func prepare_one_shot(audio: AudioStream) -> AudioStream:
	if audio == null:
		return null
	if audio is AudioStreamWAV and audio.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		return audio
	if (audio is AudioStreamOggVorbis or audio is AudioStreamMP3) and not audio.loop:
		return audio
	var stream := audio.duplicate() as AudioStream
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis:
		stream.loop = false
	elif stream is AudioStreamMP3:
		stream.loop = false
	return stream

## Cada sonido tiene su propio reproductor. Nunca roba ni corta una voz activa.
func play_custom_audio(audio: AudioStream, volume_db: float = 0.0, pitch: float = 1.0, owner_id: int = 0, mix_volume: float = -1.0) -> void:
	var channel_volume := Game.sfx_volume if mix_volume < 0.0 else mix_volume
	if audio == null or channel_volume <= 0.001:
		return
	# Las pruebas headless no reproducen audio: no crear reproductores que nunca
	# reciben la señal finished del dispositivo de sonido.
	if DisplayServer.get_name() == "headless":
		# Mantener el contador observable para las pruebas sin abrir un dispositivo de audio.
		played += 1
		return
	# Límite defensivo silencioso: los efectos nuevos no deben inundar el registro.
	if _protected_voices.size() >= MAX_PROTECTED_VOICES:
		return
	var voice := AudioStreamPlayer.new()
	voice.stream = prepare_one_shot(audio)
	if voice.stream == null:
		voice.queue_free()
		return
	voice.volume_db = volume_db + linear_to_db(channel_volume)
	voice.pitch_scale = pitch
	voice.bus = &"Master"
	voice.max_polyphony = 1
	add_child(voice)
	_protected_voices.append(voice)
	_voice_owners[voice.get_instance_id()] = owner_id
	voice.finished.connect(_on_custom_audio_finished.bind(voice), CONNECT_ONE_SHOT)
	voice.play()
	played += 1

func _on_custom_audio_finished(voice: AudioStreamPlayer) -> void:
	if is_instance_valid(voice):
		_voice_owners.erase(voice.get_instance_id())
	_protected_voices.erase(voice)
	if is_instance_valid(voice):
		voice.queue_free()

## Detiene únicamente las voces pertenecientes al luchador indicado.
## Solo debe usarse al cerrar un asalto; el fin de un ataque, el daño o una transformación
## NO cortan voces (por eso `stop_owner` sigue siendo una función sin efecto).
func stop_owner_voices(owner_id: int) -> void:
	if owner_id == 0:
		return
	for voice in _protected_voices.duplicate():
		if not is_instance_valid(voice):
			_protected_voices.erase(voice)
			continue
		if int(_voice_owners.get(voice.get_instance_id(), 0)) != owner_id:
			continue
		voice.stop()
		_voice_owners.erase(voice.get_instance_id())
		_protected_voices.erase(voice)
		voice.queue_free()

## Libera todos los efectos al abandonar un combate o reiniciar el motor.
func stop_all_custom_audio() -> void:
	for voice in _protected_voices.duplicate():
		if is_instance_valid(voice):
			voice.stop()
			voice.queue_free()
	_protected_voices.clear()
	_voice_owners.clear()

func active_custom_voice_count() -> int:
	return _protected_voices.size()

## Elegir una sola variante de presentación, sin el enfriamiento compartido de
## efectos. La pantalla de combate controla su reproducción hasta finished.
func choose_intro_audio(sounds: Dictionary) -> AudioStream:
	var candidates: Array[AudioStream] = []
	var clips = sounds.get("intro", [])
	if typeof(clips) != TYPE_ARRAY:
		return null
	for clip in clips:
		if clip is AudioStream:
			var length: float = clip.get_length()
			if is_finite(length) and length > 0.0:
				candidates.append(clip)
	if candidates.is_empty():
		return null
	return prepare_one_shot(candidates[_rng.randi() % candidates.size()])


## Reproduce sonidos asociados al dueño para permitir limpieza al cancelar acciones o rondas.
func play(sounds: Dictionary, event: String, pitch: float = 1.0, owner_id: int = 0) -> void:
	var list = sounds.get(event, null)
	var voice_events := ["intro", "win", "taunt", "hurt", "ko", "guard_break"]
	var channel_volume := Game.voice_volume if voice_events.has(event) else Game.sfx_volume
	if list == null or list.is_empty() or channel_volume <= 0.001:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(event, -1000)) < MIN_GAP_MS:
		return
	_last_ms[event] = now
	var audio: AudioStream = list[_rng.randi() % list.size()]
	play_custom_audio(audio, 0.0, pitch, owner_id, channel_volume)

## Compatibilidad: fin de ataque, daño o transformación no detienen voces.
func stop_owner(_owner_id: int) -> void:
	pass

func apply_volumes() -> void:
	if is_instance_valid(_music):
		_music.volume_db = linear_to_db(maxf(0.001, Game.music_volume))
		_music.volume_db = -80.0 if Game.music_volume <= 0.001 else linear_to_db(Game.music_volume)

func _ensure_music_player() -> void:
	# El autoload suele crear el reproductor en _ready; esta protección también
	# cubre llamadas tempranas durante transiciones o pruebas.
	if not is_instance_valid(_music):
		_music = AudioStreamPlayer.new()
		_music.name = "BattleMusicPlayer"
		_music.bus = &"Master"
		add_child(_music)

func play_music(stream: AudioStream) -> void:
	if stream == null:
		return
	_ensure_music_player()
	if Game.music_volume <= 0.001:
		_music.stop()
		return
	# No modificar el recurso compartido que mantiene CharDB en caché.
	var playback_stream := stream.duplicate() as AudioStream
	if playback_stream == null:
		return
	if playback_stream is AudioStreamOggVorbis:
		playback_stream.loop = true
	elif playback_stream is AudioStreamMP3:
		playback_stream.loop = true
	elif playback_stream is AudioStreamWAV:
		playback_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		playback_stream.loop_end = playback_stream.data.size() / (4 if playback_stream.stereo else 2)
	_music.stop()
	_music.stream = playback_stream
	_music.bus = &"Master"
	_music.volume_db = linear_to_db(Game.music_volume)
	_music.play()

func stop_music() -> void:
	if is_instance_valid(_music):
		_music.stop()
