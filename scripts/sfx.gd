class_name Sfx
extends Node
## Gestor global de efectos y música. Los audios personalizados viven
## independientemente de las animaciones y del ciclo de vida de cada luchador.

const VOICES := 10
const MAX_PROTECTED_VOICES := 64
const MAX_ATTACK_VOICES := 64 # reserva independiente: los impactos no saturan las voces de ataques
const MIN_GAP_MS := 40
const ATTACK_CAST_EVENTS := ["ataque_1", "ataque_2", "ataque_3", "ulti", "attack_charge",
	"attack_release", "ultimate_charge", "ultimate_release", "projectile_spawn", "entity_spawn"]
const ATTACK_HIT_EVENTS := ["ataque_1_hit", "ataque_2_hit", "ataque_3_hit", "ulti_hit", "hit"]

var _players: Array[AudioStreamPlayer] = []
var _protected_voices: Array[AudioStreamPlayer] = []
var _voice_owners: Dictionary = {} # instance_id -> fighter owner_id
var _attack_voices: Dictionary = {} # instance_id -> fighter owner_id; grupo del ataque vigente
var _music: AudioStreamPlayer
var _announcer_duck_owners: Dictionary = {}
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
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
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

## Cada sonido tiene su propio reproductor. Un nuevo ataque del mismo dueño
## sustituye las voces de su ataque anterior; una derrota también las corta.
## Un impacto no letal o el final de la animación no las interrumpe.
func play_custom_audio(audio: AudioStream, volume_db: float = 0.0, pitch: float = 1.0, owner_id: int = 0, mix_volume: float = -1.0, attack_audio: bool = false) -> void:
	var channel_volume := Game.sfx_volume if mix_volume < 0.0 else mix_volume
	if audio == null or channel_volume <= 0.001:
		return
	# En pruebas a ticks sin dispositivo, no crear voces que dependen del reloj real.
	if DisplayServer.get_name() == "headless":
		played += 1
		return
	_create_custom_voice(audio, volume_db, pitch, owner_id, channel_volume, attack_audio)


func _create_custom_voice(audio: AudioStream, volume_db: float, pitch: float, owner_id: int, channel_volume: float, attack_audio: bool) -> AudioStreamPlayer:
	if audio == null or channel_volume <= 0.001:
		return null
	# Reservas separadas, sin cortar otros sonidos cuando se alcanza el límite.
	if attack_audio and _attack_voices.size() >= MAX_ATTACK_VOICES:
		return null
	if not attack_audio and _protected_voices.size() - _attack_voices.size() >= MAX_PROTECTED_VOICES:
		return null
	var stream := prepare_one_shot(audio)
	if stream == null:
		return null
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = volume_db + linear_to_db(channel_volume)
	voice.pitch_scale = pitch
	voice.bus = &"Master"
	voice.max_polyphony = 1
	add_child(voice)
	_protected_voices.append(voice)
	var voice_id := voice.get_instance_id()
	_voice_owners[voice_id] = owner_id
	if attack_audio:
		_attack_voices[voice_id] = owner_id
	voice.finished.connect(_on_custom_audio_finished.bind(voice), CONNECT_ONE_SHOT)
	voice.play()
	played += 1
	return voice


func _forget_voice(voice: AudioStreamPlayer) -> void:
	if is_instance_valid(voice):
		var voice_id := voice.get_instance_id()
		_voice_owners.erase(voice_id)
		_attack_voices.erase(voice_id)
		voice.queue_free()
	_protected_voices.erase(voice)


func _on_custom_audio_finished(voice: AudioStreamPlayer) -> void:
	_forget_voice(voice)


## Se invoca exclusivamente al lanzar otra habilidad. Los sonidos del rival,
## daño recibido y demás eventos independientes no se detienen.
func begin_attack_audio(owner_id: int) -> void:
	if owner_id == 0:
		return
	for voice in _protected_voices.duplicate():
		if not is_instance_valid(voice):
			continue
		if int(_attack_voices.get(voice.get_instance_id(), 0)) == owner_id:
			voice.stop()
			_forget_voice(voice)


func active_attack_voice_count(owner_id: int = 0) -> int:
	var count := 0
	for value in _attack_voices.values():
		if owner_id == 0 or int(value) == owner_id:
			count += 1
	return count


## Un final automático de ronda o torneo espera solamente a las voces de
## ataques todavía reproduciéndose. No impone ningún máximo de duración.
func has_active_attack_audio() -> bool:
	for voice in _protected_voices:
		if is_instance_valid(voice) and _attack_voices.has(voice.get_instance_id()) and voice.playing:
			return true
	return false


## La ronda espera únicamente las voces de combate que sobreviven al
## resultado. El derrotado se silencia en el instante del KO.
func has_active_combat_audio() -> bool:
	for voice in _protected_voices:
		if is_instance_valid(voice) and voice.playing:
			return true
	return false


func finish_round_voices(owner_id: int) -> void:
	for voice in _protected_voices.duplicate():
		if not is_instance_valid(voice):
			_protected_voices.erase(voice)
			continue
		if int(_voice_owners.get(voice.get_instance_id(), 0)) == owner_id and not voice.playing:
			_forget_voice(voice)
	_last_ms.erase(owner_id)


## Silencio inmediato de un propietario al quedar KO o perder la ronda.
func stop_owner_voices(owner_id: int) -> void:
	if owner_id == 0:
		return
	for voice in _protected_voices.duplicate():
		if not is_instance_valid(voice):
			_protected_voices.erase(voice)
			continue
		if int(_voice_owners.get(voice.get_instance_id(), 0)) == owner_id:
			voice.stop()
			_forget_voice(voice)
	_last_ms.erase(owner_id)


## Libera todos los efectos únicamente al abandonar/reiniciar el combate.
func stop_all_custom_audio() -> void:
	for voice in _protected_voices.duplicate():
		if is_instance_valid(voice):
			voice.stop()
			voice.queue_free()
	_protected_voices.clear()
	_voice_owners.clear()
	_attack_voices.clear()
	_last_ms.clear()


func active_custom_voice_count() -> int:
	return _protected_voices.size()


## Elegir una sola variante de presentación, sin el enfriamiento compartido de
## efectos. La pantalla de combate controla su reproducción hasta finished.
func choose_intro_audio(sounds: Dictionary) -> AudioStream:
	return choose_event_audio(sounds, "intro")


func choose_event_audio(sounds: Dictionary, event: String) -> AudioStream:
	var candidates: Array[AudioStream] = []
	var clips = sounds.get(event, [])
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


## Los eventos de un mismo lanzamiento comparten grupo, sin cortarse entre
## sí (carga, liberación, proyectil, golpe...). Distintos dueños tienen debounce aislado.
func play(sounds: Dictionary, event: String, pitch: float = 1.0, owner_id: int = 0, cast_related: bool = false) -> void:
	var list = sounds.get(event, null)
	var voice_events := ["intro", "win", "taunt", "hurt", "ko", "guard_break"]
	var channel_volume := Game.voice_volume if voice_events.has(event) else Game.sfx_volume
	if list == null or list.is_empty() or channel_volume <= 0.001:
		return
	var cast_event := ATTACK_CAST_EVENTS.has(event)
	if not cast_event:
		var now := Time.get_ticks_msec()
		var owner_events: Dictionary = _last_ms.get(owner_id, {})
		if now - int(owner_events.get(event, -1000)) < MIN_GAP_MS:
			return
		owner_events[event] = now
		_last_ms[owner_id] = owner_events
	var audio: AudioStream = list[_rng.randi() % list.size()]
	var attack_audio := cast_event or ATTACK_HIT_EVENTS.has(event) or cast_related
	play_custom_audio(audio, 0.0, pitch, owner_id, channel_volume, attack_audio)

## Compatibilidad: fin de ataque, daño no letal o transformación no detienen voces.
func stop_owner(_owner_id: int) -> void:
	pass

## Lower the backing track without stopping or resetting it while the
## independent narrator speaks. The scene owns its duck token.
func set_announcer_duck(owner: int, enabled: bool) -> void:
	if enabled:
		_announcer_duck_owners[owner] = true
	else:
		_announcer_duck_owners.erase(owner)
	apply_volumes()


func apply_volumes() -> void:
	if is_instance_valid(_music):
		_music.volume_db = -80.0 if Game.music_volume <= 0.001 else linear_to_db(Game.music_volume) - (7.0 if not _announcer_duck_owners.is_empty() else 0.0)

func _ensure_music_player() -> void:
	# El autoload suele crear el reproductor en _ready; esta protección también
	# cubre llamadas tempranas durante transiciones o pruebas.
	if not is_instance_valid(_music):
		_music = AudioStreamPlayer.new()
		_music.name = "BattleMusicPlayer"
		_music.process_mode = Node.PROCESS_MODE_ALWAYS
		_music.bus = &"Master"
		add_child(_music)

func play_music(stream: AudioStream) -> void:
	if stream == null:
		return
	_ensure_music_player()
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
		playback_stream.loop_begin = 0
		playback_stream.loop_end = maxi(1, roundi(playback_stream.get_length() * playback_stream.mix_rate))
	_music.stop()
	_music.stream = playback_stream
	_music.bus = &"Master"
	apply_volumes()
	_music.play()

func has_battle_music() -> bool:
	return is_instance_valid(_music) and _music.playing


func stop_music() -> void:
	if is_instance_valid(_music):
		_music.stop()
		_music.stream = null # liberar la pista anterior; no reutilizarla en el siguiente cruce
