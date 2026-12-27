extends Node
## Prueba la música de respaldo en un PCK exportado, no solo en el editor.
var checks := 0
var fails := 0

func check(label: String, passed: bool) -> void:
	checks += 1
	print("GLOBAL MUSIC ",label,": ",passed)
	if not passed:
		fails += 1

func _wait_frames(count: int = 4) -> void:
	for i in range(count):
		await get_tree().process_frame

func _fight(mode: String):
	Game.mode = mode
	Game.p1_id = "palito"
	Game.p2_id = "filo"
	Game.p1_skin = ""
	Game.p2_skin = ""
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	Game.show_vs_intro = false
	Game.announcer = false
	Game.random_events = false
	Game.stage_id = "arena"
	Game.unlimited_time = true
	var arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	return arena

func _is_looping(stream: AudioStream) -> bool:
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		return stream.loop
	if stream is AudioStreamWAV:
		return stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > stream.loop_begin
	return false

func _ready() -> void:
	# Full editions defer registration and AI until the player starts.
	if Game.deferred_startup() and CharDB.ids().is_empty():
		await CharDB.reload_for_startup(func(_message: String, _done: int, _total: int): pass)
	if not AITraining.startup_ready:
		await AITraining.initialize_for_startup(func(_message: String,_done: int,_total: int): pass)
	Game.music_volume = 0.65
	Game.sfx_volume = 0.0
	Game.voice_volume = 0.0
	AudioManager.stop_music()
	var names := CharDB._list_global_music_paths()
	check("imported resources discovered, including in exported builds", not names.is_empty() and names.all(func(path): return ResourceLoader.exists(path, "AudioStream")))
	print("GLOBAL MUSIC RESOURCE COUNT ", names.size(), " tv=", Game.tv_performance_enabled())
	check("both sample fighters have no character music", CharDB.get_music("palito") == null and CharDB.get_music("filo") == null)
	var fallback := CharDB.get_global_music()
	check("general fallback decodes", fallback != null and fallback.get_length() > 0.0)
	if fallback == null:
		print("GLOBAL MUSIC TOTAL ",checks," FAILS ",fails)
		get_tree().quit(1)
		return
	if Game.tv_performance_enabled():
		check("TV loads only the selected stream, not the whole collection", CharDB._global_music_cache.is_empty() and CharDB._global_music_paths.size() > 0)
	else:
		check("ordinary profile has a valid fallback pool", not CharDB._global_music_cache.is_empty())
	var arena = _fight("versus")
	await _wait_frames()
	check("versus starts global stream when both fighters lack music", arena._battle_music_stream != null and AudioManager.has_battle_music())
	var current: AudioStream = AudioManager._music.stream if is_instance_valid(AudioManager._music) else null
	check("global stream loops and was not mutated in the cache", current != null and current != arena._battle_music_stream and _is_looping(current))
	check("music volume is audible and separate from muted voice/effects", AudioManager._music.volume_db > -30.0)
	arena.round_no = 2
	arena._start_round()
	arena.set_physics_process(false)
	await _wait_frames()
	check("second round retains same playing track", AudioManager.has_battle_music() and AudioManager._music.stream == current)
	arena.keep_music_on_exit = true
	arena.queue_free()
	await _wait_frames()
	check("rematch transition keeps the music alive", AudioManager.has_battle_music() and AudioManager._music.stream == current)
	arena = _fight("versus")
	await _wait_frames()
	check("rematch does not restart a different track", AudioManager.has_battle_music() and AudioManager._music.stream == current)
	arena.queue_free()
	await _wait_frames()
	check("return to selection releases the music", not AudioManager.has_battle_music() and AudioManager._music.stream == null)
	for mode in ["training", "npc", "ai_vs_ai"]:
		arena = _fight(mode)
		await _wait_frames()
		check(mode + " selects and plays general music", arena._battle_music_stream != null and AudioManager.has_battle_music() and _is_looping(AudioManager._music.stream))
		arena.queue_free()
		await _wait_frames()
		check(mode + " releases track on exit", not AudioManager.has_battle_music())
	print("GLOBAL MUSIC TOTAL ",checks," FAILS ",fails)
	get_tree().quit(0 if fails == 0 else 1)
