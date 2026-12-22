class_name Sfx
extends Node
## Reproductor de efectos y música del combate. Solo presentación: no influye en la simulación.
## Reserva un número fijo de voces (un mod no puede saturar el audio) y elige una variante al azar.

const VOICES := 10
const MIN_GAP_MS := 40          # evita que un mismo evento suene dos veces casi a la vez

var _players: Array = []
var _music: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _last_ms := {}
var _owner_players := {}       # una voz activa por luchador: evita superposición de sus propios efectos
var played := 0                 # sonidos reproducidos (útil para pruebas)


func _init() -> void:
	_rng.randomize()


func _ready() -> void:
	for i in range(VOICES):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)


## `sounds` es el diccionario de CharDB.get_sounds(): evento -> [AudioStream].
func play(sounds: Dictionary, event: String, pitch: float = 1.0, owner_id: int = 0) -> void:
	var list = sounds.get(event, null)
	if list == null or list.is_empty() or Game.sfx_volume <= 0.001:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(event, -1000)) < MIN_GAP_MS:
		return
	_last_ms[event] = now
	var player: AudioStreamPlayer = _owner_players.get(owner_id) if owner_id != 0 else null
	if player == null or not is_instance_valid(player):
		for candidate in _players:
			if not candidate.playing:
				player = candidate
				break
	if player == null:
		# Prioriza el sonido nuevo: reutiliza la voz más antigua en lugar de dejarlo sin reproducir.
		player = _players[0]
		for candidate in _players:
			if candidate.get_playback_position() > player.get_playback_position():
				player = candidate
	if player.playing:
		player.stop()
	player.stream = list[_rng.randi() % list.size()]
	player.volume_db = linear_to_db(Game.sfx_volume)
	player.pitch_scale = pitch
	player.play()
	if owner_id != 0:
		_owner_players[owner_id] = player
	played += 1


func stop_owner(owner_id: int) -> void:
	if owner_id == 0 or not _owner_players.has(owner_id):
		return
	var player: AudioStreamPlayer = _owner_players[owner_id]
	if is_instance_valid(player):
		player.stop()
	_owner_players.erase(owner_id)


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
