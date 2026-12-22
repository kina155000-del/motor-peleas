class_name Sfx
extends Node
## Gestor global de efectos y música. Los audios personalizados viven
## independientemente de las animaciones y del ciclo de vida de cada luchador.

const VOICES := 10
const MAX_PROTECTED_VOICES := 64
const MIN_GAP_MS := 40

var _players: Array[AudioStreamPlayer] = []
var _protected_voices: Array[AudioStreamPlayer] = []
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

## Duplica el recurso y desactiva cualquier repetición accidental.
func prepare_one_shot(audio: AudioStream) -> AudioStream:
	if audio == null:
		return null
	var stream := audio.duplicate() as AudioStream
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis:
		stream.loop = false
	elif stream is AudioStreamMP3:
		stream.loop = false
	return stream

## Cada sonido tiene su propio reproductor. Nunca roba ni corta una voz activa.
func play_custom_audio(audio: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if audio == null or Game.sfx_volume <= 0.001:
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
	voice.volume_db = volume_db + linear_to_db(Game.sfx_volume)
	voice.pitch_scale = pitch
	voice.bus = &"Master"
	voice.max_polyphony = 1
	add_child(voice)
	_protected_voices.append(voice)
	voice.finished.connect(_on_custom_audio_finished.bind(voice), CONNECT_ONE_SHOT)
	voice.play()
	played += 1

func _on_custom_audio_finished(voice: AudioStreamPlayer) -> void:
	_protected_voices.erase(voice)
	if is_instance_valid(voice):
		voice.queue_free()

## owner_id se conserva por compatibilidad, pero ya no corta sonidos anteriores.
func play(sounds: Dictionary, event: String, pitch: float = 1.0, owner_id: int = 0) -> void:
	var list = sounds.get(event, null)
	if list == null or list.is_empty() or Game.sfx_volume <= 0.001:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(event, -1000)) < MIN_GAP_MS:
		return
	_last_ms[event] = now
	var audio: AudioStream = list[_rng.randi() % list.size()]
	play_custom_audio(audio, 0.0, pitch)

## Compatibilidad: fin de ataque, daño o transformación no detienen voces.
func stop_owner(_owner_id: int) -> void:
	pass

func play_music(stream: AudioStream) -> void:
	if stream == null or Game.music_volume <= 0.001:
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = stream.data.size() / (4 if stream.stereo else 2)
	_music.stream = stream
	_music.volume_db = linear_to_db(Game.music_volume)
	_music.play()

func stop_music() -> void:
	_music.stop()
