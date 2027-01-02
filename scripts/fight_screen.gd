extends Node2D
## Pantalla de combate: bucle de simulación a 60 ticks fijos, rondas y resolución de impactos.

const ROUND_FRAMES := 99 * 60
const MAX_ENTITIES := 400       # tope técnico global (el rendimiento del dispositivo es el límite real)
const MAX_PER_OWNER := 200
const MAX_PROJECTILES := 1500
const MAX_PROJECTILES_PER_OWNER := 750
const MAX_SPARKS := 400
const MAX_PARTICLES := 1200
const MAX_PARTICLES_PER_EFFECT := 64
# Lluvia cósmica: diez columnas, diez oleadas. El límite por campo evita
# proyectiles ilimitados incluso si un personaje repite la habilidad.
const METEOR_WAVES := 10
const METEOR_COLUMNS := 10
const METEOR_INTERVAL := 10
const METEOR_FIELD_TICKS := 166
const METEOR_CONTACT_GAP := 12
const MAX_METEOR_IMPACTS := 80

var f1: Fighter
var f2: Fighter
var _phase_prefetch_failed: Dictionary = {}
var relay: Relay = null # solo en 3 contra 3
var projectiles: Array = []
var ultimate_fields: Array = []
var meteor_impacts: Array = []
var stage_events := StageEvents.new()
var stage_scene := StageScene.new()
var scroll_x := 0.0 # avance de los mapas en cinta (StageProps)
var props_rng := RandomNumberGenerator.new()
var props_next := 0 # ticks para el próximo obstáculo que cae
var pending_chunks: Array = [] # paredes y edificios que dejan escombros
var victory: VictoryOverlay
var _victor: Fighter
var _victor_floor := 0.0
var reflected_beams: Array = []
var pending_reflected_beams: Array = []
const BEAM_CLASH_TICKS := 300 # exactamente 5 segundos de simulación
const BEAM_CLASH_DAMAGE := 500.0
var tutorial_director = null
var beam_clash: Dictionary = {}
var beam_clash_burst: Dictionary = {}
# Choques de ataques discretos, independientes del reloj y daño fijo de rayos.
const PROJECTILE_CLASH_CELL := 128.0
const MAX_PROJECTILE_CLASH_BURSTS := 16
const PROJECTILE_CLASH_TYPES := ["energy", "magic", "holy", "dark", "anti_magic", "psychic", "sonic", "electric", "fire", "water", "ice", "wind"]
var projectile_clash_bursts: Array = []
var snap_flash := 0
var snap_defeated := 0
var chrono_prison := false
var entities: Array = []      # torretas, muros, trampas, zonas e invocaciones
var _entity_seq := 0
var sparks: Array = []
var particles: Array = []
var auras: Array = []
var hitstop := 0
const IMPACT_GAP := 10
var _last_impact_tick := -IMPACT_GAP
var round_no := 1
var wins := [0, 0]
# Consumido una sola vez al iniciar el próximo asalto de esta misma partida.
var _saitama_comeback_pending := [false, false]
var phase := "intro"
var phase_t := 0
const VS_WALK_FRAMES := 52
const VS_CHARACTER_FRAMES := 150
const VS_END_FRAMES := 36
const VS_FRAMES := VS_CHARACTER_FRAMES * 2 + VS_END_FRAMES + 3 # mínimo visual, no límite de audio
const ROUND_INTRO_FRAMES := 100
var vs_x1 := 0.0
var vs_x2 := 0.0
var timer_frames := ROUND_FRAMES
var msg := ""
var msg_t := 0
var debug := false
var shake := 0.0                # temblor de pantalla (solo presentación)
var stage_theme := "night"
var stage: Dictionary = {}               # escenario activo (StageDB)
# CanvasItem conserva comandos de dibujo entre redibujados. La arena estática
# no necesita reconstruir sus geometrías/texturas 60 veces por segundo.
var _stage_draw_key: Array = []
var _stage_draw_dynamic := false
var _stage_background_path := ""
var _stage_background_texture: Texture2D
var stage_gravity := 1.0
var stage_friction := 0.82
var zone_shakes: Array = []
var afterimages: Array = []
var portal_fx: Array = []
var visual_events: Array = []
var shockwaves: Array = []
var cinematic_t := 0
var cinematic_label := ""
var cinematic_owner: Fighter
var cinematic_age := 0
var cinematic_frames := 0
var cinematic_camera: Array = []
var cinematic_letterbox := true
var cinematic_legacy := true
var cinematic_cancel_bound := false
var cinematic_art_key := ""
var cinematic_art_data: Dictionary = {}
var cinematic_art_opacity := 1.0
var cinematic_audio_key := ""
var cinematic_audio_player: AudioStreamPlayer
var cinematic_pause_remaining := 0
var cinematic_pause_budget := 180
var cinematic_overlay: Control
var freeze_t := 0               # fotogramas restantes de tiempo detenido
var freezer = null              # luchador que detuvo el tiempo (el único que actúa)
var freeze_lock := 0            # enfriamiento global entre detenciones de tiempo
var tick_count := 0             # ticks de combate simulados (solo fase "fight")
var stage_tick_count := 0        # tiempo propio del escenario; se congela durante el timestop
var rng := RandomNumberGenerator.new()   # toda la aleatoriedad de la simulación sale de aquí
var match_seed := 1
var script_stats := {"actions": 0, "violations": 0}
var debug_log: Array = []
var resource_warnings: Array = [] # diagnóstico previo de sprites y sonidos de los luchadores
var brain = null
var brain1 = null
var fx: FxLayer
var sfx: Sfx
var hud: FightHud
var layer: CanvasLayer
var overlay = null
var ai_lab_panel: PanelContainer
var ai_lab_stats: Label
var ai_pause_button: Button
var pause_btn: Button
var ai_speed := 1
var ai_damage := [0.0, 0.0]
var ai_hits := [0, 0]
var ai_skills := [0, 0]
var versus_overlay: Control
var versus_cards: Array[ColorRect] = []
var versus_badge: Label
var versus_subtitle: Label
var _presentation_pending := false
var _presentation_index := 0
var _presentation_frame := 0
var _presentation_total_ticks := 0
var _entry_spec: Dictionary = {}
var _entry_duration := VS_CHARACTER_FRAMES
var _entry_zoom := 1.0
var _entry_camera_center := Vector2(640, 360)
var _entry_pose := ""
var _entry_pose_tick := 0
var _entry_fx_mark := -1
var _intro_audio_player: AudioStreamPlayer
var _intro_audio_done := true
var _intro_audio_ticks := 0
var _intro_clock_only := false
var _intro_audio_length := 0.0
var tournament_next: Dictionary = {}
var keep_music_on_exit := false
var _ai_music_lifecycle := false # laboratorio y torneo seleccionan música por enfrentamiento
var _battle_music_stream: AudioStream
var _result_audio_queue: Array[AudioStream] = []
var _result_audio_player: AudioStreamPlayer
var _result_audio_started := false
var _result_audio_clock_only := false
var _result_audio_ticks := 0
var _result_audio_elapsed := 0
var _result_audio_length := 0.0


## Si el combate no puede empezar, vuelve al menú en vez de dejar una pantalla vacía.
func _abort_to_menu() -> void:
	_stop_cinematic_audio()
	phase = "error"
	set_process(false)
	set_physics_process(false)
	set_process_unhandled_input(false)
	Game.call_deferred("goto", "menu")


func _exit_tree() -> void:
	CharDB.cancel_phase_prefetch(self)
	Controls.relay = false
	Controls.rebuild()
	# Stop the scene-owned channel before releasing other scene resources.
	_stop_cinematic_audio()
	_stop_intro_audio()
	_stop_result_audio()
	if is_instance_valid(AITraining) and not Game.tutorial_active:
		AITraining.flush_learning()
	# AudioManager es un Autoload y sobrevive al cambio de escena:
	# liberar música y voces evita que queden sonidos del combate en los menús.
	if AudioManager != null:
		if not keep_music_on_exit or _ai_music_lifecycle:
			AudioManager.stop_music()
		AudioManager.stop_all_custom_audio()
	Engine.time_scale = 1.0
	Game.STAGE_LEFT = Game.DEFAULT_STAGE_LEFT
	Game.STAGE_RIGHT = Game.DEFAULT_STAGE_RIGHT
	if Game.tutorial_active:
		Game.end_guided_tutorial()


func _ready() -> void:
	Controls.clear_menu_suppression()
	# Guardar el modo de esta escena: Game.mode puede cambiar antes de _exit_tree.
	_ai_music_lifecycle = Game.mode in ["ai_vs_ai", "ai_tournament"]
	if _ai_music_lifecycle:
		# Ni un combate anterior ni una revancha del laboratorio pueden heredar el tema.
		AudioManager.stop_music()
	var cpu := Game.mode != "versus"
	match_seed = Game.match_seed if Game.match_seed != 0 else randi()
	rng.seed = match_seed
	# Copia propia: algunos mapas cambian su suelo durante el combate.
	stage = StageDB.resolve(Game.stage_id, match_seed).duplicate(true)
	stage_theme = str(stage.preset)
	stage_gravity = float(stage.gravity)
	stage_friction = float(stage.friction)
	Game.STAGE_LEFT = float(stage.left)
	Game.STAGE_RIGHT = float(stage.right)
	Controls.two_players = not cpu
	Controls.relay = Relay.enabled()
	Controls.rebuild()
	var ids := CharDB.ids()
	if ids.is_empty():
		push_error("No hay personajes válidos cargados; no se puede iniciar el combate")
		_abort_to_menu()
		return
	if Game.mode == "ai_tournament":
		var saved_tournament: Dictionary = AITraining.resume_tournament(ids) if AITraining != null else {}
		if saved_tournament.is_empty():
			push_error("No se pudo iniciar el torneo de IA: faltan personajes válidos.")
			_abort_to_menu()
			return
		Game.p1_id = str(saved_tournament.get("champion_id", saved_tournament.get("p1_id", "")))
		Game.p2_id = str(saved_tournament.get("opponent_id", saved_tournament.get("p2_id", "")))
		Game.rounds_to_win = 1
		Game.unlimited_time = false
		Game.stage_id = "random"
		Game.match_seed = 0
	if Relay.enabled():
		for side in [1, 2]:
			Game.relay_teams[side] = Relay.fill(Game.relay_teams[side], ids)
			var lead: Dictionary = Game.relay_teams[side][0]
			Game.set("p%d_id" % side, lead.id)
			Game.set("p%d_skin" % side, lead.skin)
			Game.set("p%d_color" % side, lead.color)
			Game.set("p%d_phase" % side, lead.phase)
	var c1 = CharDB.get_character(Game.p1_id)
	var c2 = CharDB.get_character(Game.p2_id)
	if c1 == null:
		c1 = CharDB.get_character(ids[0])
	if c2 == null:
		c2 = CharDB.get_character(ids[ids.size() - 1])

	# Preflight antes de crear luchadores: los recursos opcionales dañados quedan
	# registrados y usan sus respaldos; un personaje inexistente sí bloquea la pelea.
	CharDB.trim_cache([c1.id, c2.id])
	var preflight_1: Dictionary = CharDB.preflight_character_resources(c1.id, Game.p1_skin)
	var preflight_2: Dictionary = CharDB.preflight_character_resources(c2.id, Game.p2_skin)
	if not preflight_1.get("ok", false) or not preflight_2.get("ok", false):
		push_error("No se puede iniciar el combate: %s %s" % [
			str(preflight_1.get("errors", [])), str(preflight_2.get("errors", []))
		])
		_abort_to_menu()
		return
	resource_warnings.append_array(preflight_1.get("warnings", []))
	resource_warnings.append_array(preflight_2.get("warnings", []))
	for choice in [[c1, Game.p1_phase, Game.p1_skin], [c2, Game.p2_phase, Game.p2_skin]]:
		var selected_skin := CharDB.phase_skin_id(choice[0], str(choice[1]), str(choice[2]))
		if selected_skin != str(CharDB.skin_spec(choice[0], str(choice[2])).id):
			var phase_preflight := CharDB.preflight_character_resources(str(choice[0].id), selected_skin)
			resource_warnings.append_array(phase_preflight.get("warnings", []))
			if not phase_preflight.get("ok", false):
				push_error("No se puede iniciar la fase: %s" % str(phase_preflight.get("errors", [])))
				_abort_to_menu()
				return

	# The menu normally warmed this plan with progress. For direct scene entry
	# and rematches, complete it here before any combat tick. Fighters retain
	# references even if LRU is subsequently touched by copy/mirror abilities.
	var phase_resources: Dictionary = {}
	var plan := CharDB.match_skin_plan([[c1.id, Game.p1_skin, Game.p1_phase], [c2.id, Game.p2_skin, Game.p2_phase]])
	for entry in plan:
		if not phase_resources.has(entry.id):
			phase_resources[entry.id] = {}
		var ready_skin := CharDB.get_skin_res(entry.id, entry.skin)
		phase_resources[entry.id][entry.skin] = ready_skin
		if not entry.required:
			resource_warnings.append_array(ready_skin.get("warnings", []))

	sfx = AudioManager

	# Tutorial-only stats and attacks are copies, never a modification to CharDB.
	if Game.tutorial_active:
		var kit = preload("res://scripts/tutorial_kit.gd")
		c1 = kit.make(c1,false)
		c2 = kit.make(c2,true)
	# Skins y sonidos de cada personaje (carga diferida: solo los dos que luchan quedan en memoria)
	f1 = Fighter.new()
	f1.fight = self
	f1.setup(c1, 1, CharDB.get_skin_res(c1.id, Game.p1_skin), CharDB.get_sounds(c1.id), phase_resources.get(c1.id, {}))
	f2 = Fighter.new()
	f2.fight = self
	f2.setup(c2, 2, CharDB.get_skin_res(c2.id, Game.p2_skin), CharDB.get_sounds(c2.id), phase_resources.get(c2.id, {}))
	CharDB.trim_cache([c1.id, c2.id])
	if c1.customizable_color and Game.p1_color != "" and Color.html_is_valid(Game.p1_color):
		f1.custom_color = Color.html(Game.p1_color)
		f1.has_custom_color = true
	if c2.customizable_color and Game.p2_color != "" and Color.html_is_valid(Game.p2_color):
		f2.custom_color = Color.html(Game.p2_color)
		f2.has_custom_color = true
	if c1.scripts.size() > 0 or c1.get("script_meter", {}).get("energy_guard_slot", "") != "":
		f1.runner = ScriptRunner.new(self, f1, c1.scripts, c1.id)
	if c2.scripts.size() > 0 or c2.get("script_meter", {}).get("energy_guard_slot", "") != "":
		f2.runner = ScriptRunner.new(self, f2, c2.scripts, c2.id)
	# Selección única de música para todo el combate:
	# - ambos personajes tienen tema: elegir uno de los dos;
	# - solo uno tiene tema: sortear entre ese tema y la compilación global;
	# - ninguno tiene tema: elegir una pista de la compilación global.
	# El inicio se difiere hasta que la escena y el reproductor estén completamente listos.
	var character_tracks: Array[AudioStream] = []
	var music_1: AudioStream = CharDB.get_music(c1.id)
	var music_2: AudioStream = CharDB.get_music(c2.id)
	if music_1 != null:
		character_tracks.append(music_1)
	if music_2 != null:
		character_tracks.append(music_2)
	var selected_music: AudioStream = null
	if character_tracks.size() >= 2:
		selected_music = character_tracks[rng.randi_range(0, character_tracks.size() - 1)]
	elif character_tracks.size() == 1:
		var global_candidate: AudioStream = CharDB.get_global_music()
		var options: Array[AudioStream] = [character_tracks[0]]
		if global_candidate != null:
			options.append(global_candidate)
		selected_music = options[rng.randi_range(0, options.size() - 1)]
	else:
		selected_music = CharDB.get_global_music()
	_battle_music_stream = null if Game.tutorial_active else selected_music
	f1.opp = f2
	f2.opp = f1
	add_child(f1)
	add_child(f2)
	if Relay.enabled():
		_build_relay()
	var guide := AimGuide.new()
	guide.fight = self
	add_child(guide)

	fx = FxLayer.new()
	fx.fight = self
	add_child(fx)

	layer = CanvasLayer.new()
	add_child(layer)
	# Listener persistente: Esc/Start/B deben funcionar tanto antes como durante la pausa.
	# PauseInput procesa siempre, sin reactivar el bucle de combate mientras el árbol está pausado.
	var pause_input := PauseInput.new()
	pause_input.name = "FightPauseInput"
	pause_input.cb = _pause_or_return
	pause_input.back_cb = _pause_or_return
	pause_input.can_cancel = func(): return get_tree().paused or phase == "match_end"
	add_child(pause_input)
	hud = FightHud.new()
	hud.fight = self
	# The overlay lives in the fixed UI canvas, before the HUD and touch controls.
	cinematic_overlay = load("res://scripts/cinematic_overlay.gd").new()
	cinematic_overlay.set("fight", self)
	layer.add_child(cinematic_overlay)
	layer.add_child(hud)
	if relay != null:
		var bench_hud := RelayHud.new()
		bench_hud.fight = self
		layer.add_child(bench_hud)
	if Game.mode != "ai_vs_ai":
		# Botón anclado al borde inferior: no invade barras, nombres ni temporizador.
		var pb := UI.make_small_button("☰  MENÚ", _toggle_pause, Vector2(124, 42), 15)
		pb.theme = Game.ui_theme
		pb.focus_mode = Control.FOCUS_NONE
		pb.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		pb.offset_left = -142
		pb.offset_top = -58
		pb.offset_right = -18
		pb.offset_bottom = -16
		layer.add_child(pb)
		pause_btn = pb

	if Game.mode == "npc":
		brain = NpcBrain.new(rng.randi())
	elif Game.mode == "training":
		f2.training_dummy = not Game.tutorial_active
	elif Game.mode in ["ai_vs_ai", "ai_tournament"]:
		brain1 = NpcBrain.new(rng.randi())
		brain = NpcBrain.new(rng.randi())
	_start_round()
	if Game.tutorial_active:
		tutorial_director = load("res://scripts/guided_tutorial.gd").new()
		tutorial_director.fight = self
		layer.add_child(tutorial_director)


## Crea a los dos compañeros de cada lado; esperan ocultos fuera del combate.
func _build_relay() -> void:
	relay = Relay.new()
	relay.fight = self
	relay.teams = [[f1], [f2]]
	var all_ids: Array = [f1.data.id, f2.data.id]
	for side in 2:
		for pick in Game.relay_teams[side + 1].slice(1):
			var ch: Dictionary = CharDB.get_character(pick.id)
			var ready: Dictionary = {}
			for entry in CharDB.match_skin_plan([[ch.id, pick.skin, pick.phase]]):
				ready[entry.skin] = CharDB.get_skin_res(entry.id, entry.skin)
			var f := Fighter.new()
			f.fight = self
			f.setup(ch, side + 1, CharDB.get_skin_res(ch.id, pick.skin), CharDB.get_sounds(ch.id), ready)
			if ch.customizable_color and Color.html_is_valid(str(pick.color)):
				f.custom_color = Color.html(pick.color)
				f.has_custom_color = true
			if ch.scripts.size() > 0 or ch.get("script_meter", {}).get("energy_guard_slot", "") != "":
				f.runner = ScriptRunner.new(self, f, ch.scripts, ch.id)
			f.set_meta("relay_phase", str(pick.phase))
			f.opp = f2 if side == 0 else f1
			relay.teams[side].append(f)
			add_child(f)
			all_ids.append(ch.id)
	CharDB.trim_cache(all_ids)


func _reset_bench() -> void:
	for side in 2:
		for f in relay.teams[side].slice(1):
			f.reset_round(f1.pos if side == 0 else f2.pos, 1 if side == 0 else -1)
			var wanted := str(f.get_meta("relay_phase", "base"))
			if wanted != "base":
				f.set_phase(wanted, true)
			f.visible = false
	relay.reset()
	f1.relay_entered = true
	f2.relay_entered = true


func _start_round() -> void:
	beam_clash.clear()
	beam_clash_burst.clear()
	projectile_clash_bursts.clear()
	ultimate_fields.clear()
	meteor_impacts.clear()
	stage_events.reset(self, hash([match_seed, round_no, "events"]))
	stage_scene.reset()
	reflected_beams.clear()
	pending_reflected_beams.clear()
	snap_flash = 0
	snap_defeated = 0
	chrono_prison = false
	_stop_intro_audio()
	_stop_result_audio()
	if ai_lab_panel != null:
		ai_lab_panel.visible = true
	if pause_btn != null:
		pause_btn.visible = true
	_clear_versus_overlay()
	_presentation_pending = round_no == 1
	_presentation_index = 0
	_presentation_frame = 0
	_presentation_total_ticks = 0
	# La velocidad de entrenamiento solo se aplica a la pelea real. La presentación
	# y la cuenta previa transcurren a velocidad normal, como los clips de audio.
	Engine.time_scale = 1.0
	f1.visible = true
	f2.visible = true
	f1.modulate.a = 1.0
	f2.modulate.a = 1.0
	shake = 0.0
	if Game.mode != "ai_vs_ai":
		stage_theme = str(stage.preset)
	zone_shakes.clear()
	freeze_t = 0
	freezer = null
	freeze_lock = 0
	# La ulti es un recurso de la serie completa: se conserva entre rondas.
	var saved_energy_1: float = f1.energy if round_no > 1 else 0.0
	var saved_energy_2: float = f2.energy if round_no > 1 else 0.0
	var spawn_x1 := stage_spawn_x(430.0)
	var spawn_x2 := stage_spawn_x(850.0)
	f1.reset_round(Vector2(spawn_x1, stage_spawn_y(spawn_x1)), 1)
	f2.reset_round(Vector2(spawn_x2, stage_spawn_y(spawn_x2)), -1)
	# La fase inicial elegida en selección se aplica después de cada reset de ronda.
	var initial_phase_1 := str(Game.p1_phase)
	var initial_phase_2 := str(Game.p2_phase)
	if initial_phase_1 != "base" and not f1.set_phase(initial_phase_1, true):
		push_warning("Fase inicial '%s' no válida para %s; se usa BASE" % [initial_phase_1, f1.base_data.name])
	if initial_phase_2 != "base" and not f2.set_phase(initial_phase_2, true):
		push_warning("Fase inicial '%s' no válida para %s; se usa BASE" % [initial_phase_2, f2.base_data.name])
	if relay != null:
		_reset_bench()
	_sync_palito_adaptation()
	_sync_saitama_growth(false)
	# Tras restablecer las fases y el potencial nominal del rival, fijar
	# el extra inmediato del asalto. La curva temporal sigue independiente.
	for fighter in [f1, f2]:
		if round_no > 1 and _saitama_comeback_pending[fighter.index - 1] and str(fighter.base_data.get("id", "")) == "saitama" and fighter.has_active_combat_growth():
			fighter.saitama_growth.activate_comeback()
	_saitama_comeback_pending = [false, false]
	if Game.mode == "training":
		f2.training_anchor = f2.pos
	if round_no > 1:
		f1.energy = clampf(saved_energy_1, 0.0, f1.energy_max)
		f2.energy = clampf(saved_energy_2, 0.0, f2.energy_max)
	projectiles.clear()
	_clear_entities()
	sparks.clear()
	particles.clear()
	auras.clear()
	afterimages.clear()
	portal_fx.clear()
	visual_events.clear()
	shockwaves.clear()
	cancel_cinematic()
	cinematic_pause_budget = 180
	hitstop = 0
	_last_impact_tick = -IMPACT_GAP
	timer_frames = ROUND_FRAMES
	phase = "intro"
	phase_t = ROUND_INTRO_FRAMES
	msg = "ROUND %d" % round_no
	msg_t = ROUND_INTRO_FRAMES
	if round_no == 1 and Game.show_vs_intro and Game.mode != "training":
		vs_x1 = f1.pos.x
		vs_x2 = f2.pos.x
		phase = "versus"
		if pause_btn != null:
			pause_btn.visible = false      # no tapa el nombre de J2 en la presentación
		phase_t = VS_FRAMES
		msg = ""
		msg_t = 0
		if hud != null:
			hud.visible = false
		_show_versus_intro()
	StageProps.spawn(self)
	if float(stage.get("scroll_length", 1280.0)) > 1280.0:
		# Los eventos al azar usan posiciones de pantalla fija: aquí no caen.
		stage_events.enabled.clear()
		stage_events.medkit_next = 0
		stage_events.banner = "ESCUDO + ATAQUE 1: LANZAR OBJETO"
		stage_events.banner_ticks = 240
	# El tema se elige al entrar y suena seguido entre asaltos, sin reiniciarse.
	# En IA termina al haber un ganador; el siguiente cruce elige sus temas.
	if _battle_music_stream != null and round_no == 1:
		call_deferred("_begin_battle_music", _battle_music_stream, round_no)


func _show_versus_intro() -> void:
	_clear_versus_overlay()
	var panel = preload("res://scenes/entrance_overlay.tscn").instantiate()
	layer.add_child(panel)
	versus_overlay = panel
	versus_cards.assign(panel.cards)
	versus_badge = panel.badge
	versus_subtitle = panel.subtitle
	_entry_camera_center = CINEMATIC_STAGE_CENTER
	_entry_zoom = 1.0
	f1.visible = false
	f2.visible = false


func _clear_versus_overlay() -> void:
	if is_instance_valid(versus_overlay):
		versus_overlay.hide()
		versus_overlay.queue_free()
	versus_overlay = null
	versus_cards.clear()
	versus_badge = null
	versus_subtitle = null


## El reproductor pertenece a este combate, no a la reserva de efectos.
## finished señala el final natural del clip (sin un tiempo máximo ni cambio de pitch).
func _start_intro_audio(who: Fighter) -> void:
	_stop_intro_audio()
	var stream: AudioStream = sfx.choose_intro_audio(_event_sounds(who, "intro")) if sfx != null else null
	if stream == null:
		return
	_intro_audio_length = stream.get_length()
	_intro_audio_done = false
	_intro_clock_only = DisplayServer.get_name() == "headless" or Game.voice_volume <= 0.001
	if _intro_clock_only:
		# En pruebas sin dispositivo y en silencio se conserva la duración exacta
		# en ticks a 60 Hz, para no bloquearse esperando una señal inaudible.
		_intro_audio_ticks = maxi(1, ceili(_intro_audio_length * 60.0))
		if sfx != null and Game.voice_volume > 0.001:
			sfx.played += 1
		return
	_play_intro_stream(stream)


func _play_intro_stream(stream: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.pitch_scale = 1.0
	player.volume_db = linear_to_db(Game.voice_volume)
	player.bus = &"Master"
	add_child(player)
	_intro_audio_player = player
	player.finished.connect(_on_intro_audio_finished.bind(player), CONNECT_ONE_SHOT)
	player.play()
	if sfx != null:
		sfx.played += 1


func _on_intro_audio_finished(player: AudioStreamPlayer) -> void:
	# Ignorar cualquier señal anterior después de salir, reiniciar o cambiar de ronda.
	if player != _intro_audio_player:
		return
	_intro_audio_done = true
	_intro_audio_player = null
	if is_instance_valid(player):
		player.queue_free()


func _stop_intro_audio() -> void:
	var old := _intro_audio_player
	_intro_audio_player = null
	if is_instance_valid(old):
		old.stop()
		old.queue_free()
	_intro_audio_done = true
	_intro_audio_ticks = 0
	_intro_clock_only = false
	_intro_audio_length = 0.0


func _tick_intro_audio() -> void:
	if _intro_audio_done:
		return
	if _intro_clock_only:
		_intro_audio_ticks = maxi(0, _intro_audio_ticks - 1)
		if _intro_audio_ticks == 0:
			_intro_audio_done = true
	elif not is_instance_valid(_intro_audio_player):
		_intro_audio_done = true
	elif not _intro_audio_player.playing:
		# Si el sistema no llegó a iniciar la reproducción, no deja el juego
		# bloqueado; espera el tiempo que habría durado el clip.
		# Si finished ya ocurrió, la señal habrá marcado _intro_audio_done.
		if _presentation_frame > 2:
			var remaining: float = maxf(0.0, _intro_audio_length - float(_presentation_frame) / 60.0)
			var old := _intro_audio_player
			_intro_audio_player = null
			old.queue_free()
			_intro_clock_only = true
			_intro_audio_ticks = ceili(remaining * 60.0)
			_intro_audio_done = _intro_audio_ticks == 0


func _begin_intro_character(index: int, visual: bool) -> void:
	_presentation_index = index
	_presentation_frame = 0
	var who: Fighter = f1 if index == 1 else f2
	if visual:
		_entry_spec = who.data.get("presentation", {}).duplicate(true)
		_entry_duration = int(_entry_spec.get("duration", VS_CHARACTER_FRAMES))
		var anim = who.skin.get("anims", {}).get("intro", null)
		if anim != null and _entry_spec.is_empty():
			_entry_duration = clampi(ceili(float(anim.frames) * 60.0 / maxf(1.0, float(anim.fps))), 90, 600)
		var preset := str(_entry_spec.get("preset", "auto"))
		if preset == "auto":
			preset = "pose" if anim != null else ("drop" if bool(who.data.get("flight", false)) else ("dash" if float(who.data.h) < 112.0 else "walk"))
		_entry_spec["preset"] = preset
		_entry_spec["color"] = _entry_spec.get("color", who.skin.get("color", who.data.get("color", Color("#76cfff"))))
		_entry_pose = ""
		_entry_pose_tick = 0
		_entry_fx_mark = -1
		who.visible = true
		who.modulate.a = 1.0
		var title := str(_entry_spec.get("title", ""))
		if title.is_empty():
			title = {"walk":"ENTRADA TRIUNFAL", "drop":"DESCENSO", "dash":"IRRUPCIÓN", "portal":"APARICIÓN", "pose":"PODER DESATADO"}.get(preset, "ENTRADA AL COMBATE")
		versus_overlay.call("show_entry", index, str(who.data.name), title, _entry_spec.color)
		_vs_step(0)
	else:
		msg = str(who.data.name).to_upper()
		msg_t = 2
	_start_intro_audio(who)


func _entry_fx(who: Fighter, event: String) -> void:
	var col: Color = _entry_spec.get("color", Color("#76cfff"))
	match event:
		"aura":
			add_aura(who, col, clampf(who.data.h * 0.46, 38.0, 130.0), 0.63, 65, 0.15)
		"burst":
			emit_particles(who.pos - Vector2(0, 8), col, 36, 40, 5.0, 0.05, 2.5)
			emit_particles(who.pos - Vector2(0, 15), col.lightened(0.55), 16, 28, 8.0, 0.15, 1.4)
			emit_visual_event(who.pos - Vector2(0, 8), "smoke", col.lightened(0.25), clampf(who.data.w, 35.0, 120.0), 36)
			shake = 2.5
		"ring":
			emit_particles(who.pos - Vector2(0, 7), col, 24, 35, 4.0, -0.05, 2.2)
			emit_visual_event(who.pos - Vector2(0, who.data.h * 0.5), "ring", col, clampf(who.data.h * 0.7, 40.0, 180.0), 25)
			add_aura(who, col, clampf(who.data.h * 0.40, 30.0, 110.0), 0.47, 38, 0.10)


func _vs_step(t: int) -> void:
	var who: Fighter = f1 if _presentation_index == 1 else f2
	var base_x: float = vs_x1 if _presentation_index == 1 else vs_x2
	var base_y: float = stage_spawn_y(base_x)
	var side: float = float(who.facing)
	var at := mini(t, _entry_duration)
	var progress := clampf(float(at) / maxf(1.0, float(_entry_duration)), 0.0, 1.0)
	var offset := Vector2.ZERO
	var pose := "idle"
	var zoom := float(_entry_spec.get("zoom", 2.15))
	var custom: bool = who.skin.get("anims", {}).has("intro")
	var fx_event := "none"
	var timeline: Array = _entry_spec.get("timeline", [])
	if not timeline.is_empty():
		var current := 0
		while current + 1 < timeline.size() and int(timeline[current + 1].at) <= at:
			current += 1
		var from: Dictionary = timeline[current]
		var to: Dictionary = timeline[mini(current + 1, timeline.size() - 1)]
		var phase_progress := clampf(float(at - int(from.at)) / maxf(1.0, float(int(to.at) - int(from.at))), 0.0, 1.0)
		var blend := smoothstep(0.0, 1.0, phase_progress)
		offset = Vector2(lerpf(float(from.x), float(to.x), blend), lerpf(float(from.y), float(to.y), blend))
		zoom = lerpf(float(from.zoom), float(to.zoom), blend)
		pose = str(from.pose)
		if _entry_fx_mark != current:
			_entry_fx_mark = current
			fx_event = str(from.fx)
	else:
		var preset := str(_entry_spec.get("preset", "walk"))
		var enter := clampf(float(at) / maxf(1.0, float(_entry_duration) * 0.40), 0.0, 1.0)
		var easing := smoothstep(0.0, 1.0, enter)
		match preset:
			"drop":
				offset = Vector2(-120.0 * (1.0 - easing), -190.0 * (1.0 - easing))
				pose = "air" if enter < 1.0 else "idle"
			"dash":
				offset.x = -250.0 * pow(1.0 - enter, 3.0)
				pose = "walk" if enter < 1.0 else "idle"
			"portal":
				who.modulate.a = smoothstep(0.0, 1.0, enter)
				offset.y = -30.0 * (1.0 - easing)
			"pose":
				pass
			_:
				offset.x = -210.0 * (1.0 - easing)
				pose = "walk" if enter < 1.0 else "idle"
		if not custom and enter >= 1.0 and progress < 0.86:
			var attack_data = who.data.slots.get("ataque_1")
			var attack_duration := int(attack_data.startup + attack_data.active + attack_data.recovery) if attack_data != null else 0
			var elapsed := at - int(float(_entry_duration) * 0.40)
			if elapsed < attack_duration:
				pose = "attack"
		if custom and at < _entry_duration:
			pose = "intro"
		if t == 0:
			fx_event = "aura"
		if t == ceili(float(_entry_duration) * 0.40):
			fx_event = "ring" if preset == "portal" else "burst"
	# Keep the actor inside the arena and never touch collision, velocity or attack execution.
	var entry_x := clampf(base_x + offset.x * side, Game.STAGE_LEFT + 12.0, Game.STAGE_RIGHT - 12.0)
	who.pos = Vector2(entry_x, stage_spawn_y(entry_x) + offset.y)
	if at >= _entry_duration:
		who.pos = Vector2(base_x, base_y)
		who.modulate.a = 1.0
		pose = "idle"
	if pose == "intro" and not custom:
		pose = "idle"
	if pose != _entry_pose:
		_entry_pose = pose
		_entry_pose_tick = at
	who.demo_step(pose, at - _entry_pose_tick)
	_entry_fx(who, fx_event)
	# Follow the complete figure, scaling down for giants; keep the camera fixed to the world,
	# not the HUD. On long voice clips the actor waits in idle with a subtle slow drift.
	var fit := clampf(490.0 / maxf(1.0, float(who.data.h)), 1.08, 3.5)
	zoom = clampf(minf(zoom, fit), 1.05, 3.5)
	var cinematic_zoom := lerpf(zoom * 0.88, zoom, smoothstep(0.0, 1.0, progress))
	_entry_zoom = cinematic_zoom
	var center := who.pos - Vector2(0, who.data.h * 0.56) + Vector2(0, 22.0 / maxf(1.0, _entry_zoom))
	var margin := Vector2(640.0, 360.0) - Vector2(640.0, 360.0) / _entry_zoom
	_entry_camera_center = center.clamp(CINEMATIC_STAGE_CENTER - margin, CINEMATIC_STAGE_CENTER + margin)


## Una entrada no puede empezar antes de que termine el audio y la animación de
## la anterior. La duración del audio no está limitada por VS_FRAMES.
func _step_presentation(visual: bool) -> void:
	if not _presentation_pending:
		return
	_presentation_total_ticks += 1
	if visual:
		phase_t = maxi(0, VS_FRAMES - _presentation_total_ticks)
	if _presentation_index == 0:
		_begin_intro_character(1, visual)
		return
	_presentation_frame += 1
	if _presentation_index <= 2:
		_tick_intro_audio()
		if visual:
			_vs_step(_presentation_frame)
		else:
			msg_t = 2
		if not _intro_audio_done or (visual and _presentation_frame < _entry_duration):
			return
		if _presentation_index == 1:
			if visual:
				f1.pos = Vector2(vs_x1, stage_spawn_y(vs_x1))
				f1.modulate.a = 1.0
				f1.demo_step("idle", 0)
			_begin_intro_character(2, visual)
			return
		if visual:
			f2.pos = Vector2(vs_x2, stage_spawn_y(vs_x2))
			f2.modulate.a = 1.0
			f2.demo_step("idle", 0)
			versus_overlay.call("show_faceoff")
			_presentation_index = 3
			_presentation_frame = 0
			return
		_finish_presentation(false)
		return
	if _presentation_frame >= VS_END_FRAMES:
		_finish_presentation(visual)


func _finish_presentation(visual: bool) -> void:
	_presentation_pending = false
	_stop_intro_audio()
	if visual:
		_end_versus()
	else:
		phase = "intro"
		phase_t = ROUND_INTRO_FRAMES
		msg = "ROUND %d" % round_no
		msg_t = ROUND_INTRO_FRAMES


func _end_versus() -> void:
	if pause_btn != null:
		pause_btn.visible = true
	# demo_step solo cambia la pose. No reiniciar estadísticas ni la fase inicial
	# que ya se aplicó antes de reproducir la presentación.
	for i in range(2):
		var who: Fighter = f1 if i == 0 else f2
		var x: float = vs_x1 if i == 0 else vs_x2
		who.visible = true
		who.modulate.a = 1.0
		who.pos = Vector2(x, stage_spawn_y(x))
		who.demo_step("idle", 0)
		who.atk_frame = 0
		who.slot_in_use = ""
	phase = "intro"
	phase_t = ROUND_INTRO_FRAMES
	msg = "ROUND %d" % round_no
	msg_t = ROUND_INTRO_FRAMES
	if hud != null:
		hud.visible = true
	_clear_versus_overlay()
	particles.clear()
	auras.clear()
	sparks.clear()
	visual_events.clear()
	shake = 0.0
	transform = Transform2D.IDENTITY


## Voz del anunciador con la síntesis de voz del sistema (Android/escritorio). Sin voz disponible no hace nada.
func announce(text: String) -> void:
	if not Game.announcer or Game.mode in ["ai_vs_ai", "ai_tournament"]:
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, voices[0], int(clampf(Game.voice_volume, 0.2, 1.0) * 100.0), 0.55, 0.8)


# Speculation is render-clock work, never a tick or gameplay transition.
# The pending ZIP worker is autoload-owned and can finish disposal after a
# rematch. No random phase/copy/relay prediction, no loading at boot.
func _process(_delta: float) -> void:
	if phase != "fight" or Game.tutorial_active or relay != null or not CharDB.phase_prefetch_allowed():
		return
	if not is_instance_valid(f1) or not is_instance_valid(f2) or _phase_prefetch_has_borrowed_resources():
		return
	for actor in [f1, f2]:
		if _prefetch_next_phase(actor):
			break


func _phase_prefetch_has_borrowed_resources() -> bool:
	for actor in [f1, f2]:
		if actor.mirror_active or actor.random_phase_active or not actor.visual_original_skin.is_empty() or not actor.borrowed_source.is_empty():
			return true
	return false


func _phase_prefetch_candidate(actor: Fighter) -> String:
	if actor.state == Fighter.S.KO or actor.mirror_active or actor.random_phase_active or actor.base_data.get("pack_ref", {}).get("kind") != "zip":
		return ""
	# The action already selected by a real cast outranks a future guess.
	var candidates: Array = []
	if actor.state == Fighter.S.ATTACK and actor.attack != null and not actor.attack.get("_random_copy", false):
		candidates.append(actor.attack)
	for slot in ["ulti", "ataque_1", "ataque_2", "ataque_3"]:
		var a: Dictionary = actor.data.slots.get(slot, {})
		if a.get("cycle", []).is_empty() and not a.has("random_phase") and not a.has("random_roster"):
			candidates.append(a)
	for a in candidates:
		var target := str(a.get("phase", ""))
		if target.is_empty() or target == "base" or target == actor.phase_id or not actor.base_data.get("phases", {}).has(target):
			continue
		var id := str(actor.base_data.id)
		var sid := CharDB.phase_skin_id(actor.base_data, target, str(actor.base_skin.get("id", "")))
		if sid != str(actor.skin.get("id", "")):
			return "%s/%s" % [id, sid]
	return ""


func _phase_prefetch_still_wanted(key: String) -> bool:
	if phase != "fight" or Game.tutorial_active or relay != null or not is_instance_valid(f1) or not is_instance_valid(f2) or _phase_prefetch_has_borrowed_resources():
		return false
	return _phase_prefetch_candidate(f1) == key or _phase_prefetch_candidate(f2) == key


func _prefetch_next_phase(actor: Fighter) -> bool:
	var key := _phase_prefetch_candidate(actor)
	if key.is_empty() or _phase_prefetch_failed.has(key):
		return false
	var id := key.get_slice("/", 0)
	var sid := key.get_slice("/", 1)
	if actor.prepared_phase_skins.has(sid) or CharDB.phase_skin_is_cached(id, sid):
		return false
	# Ditto/identical selections can keep a skin alive after LRU eviction.
	# Share that exact immutable resource dictionary instead of decoding a
	# second copy of the same key and silently exceeding the memory budget.
	for other in [f1, f2]:
		if str(other.base_data.id) != id:
			continue
		for res in [other.skin, other.base_skin, other.prepared_phase_skins.get(sid, {})]:
			if str(res.get("id", "")) == sid:
				actor.prepared_phase_skins[sid] = res
				return false
	if not _phase_cache_slot_available(key):
		return false
	if CharDB.request_phase_prefetch(self, id, sid):
		return true
	_phase_prefetch_failed[key] = true
	return false


## Cache budget counts both the LRU and the fighters' strong references,
## which otherwise keep evicted old forms permanently alive. The selected
## base and active form for each fighter can never be evicted by speculation.
func _phase_cache_slot_available(wanted: String) -> bool:
	var resident := {}
	var protect := {}
	for key in CharDB._skin_cache.keys():
		resident[key] = true
	for actor in [f1, f2]:
		var id := str(actor.base_data.id)
		var forecast := _phase_prefetch_candidate(actor)
		if not forecast.is_empty():
			protect[forecast] = true
		for res in [actor.base_skin, actor.skin]:
			var key := "%s/%s" % [id, str(res.get("id", ""))]
			protect[key] = true
			resident[key] = true
		for sid in actor.prepared_phase_skins.keys():
			resident["%s/%s" % [id, sid]] = true
	if resident.has(wanted):
		return false
	while resident.size() >= CharDB.TV_SKIN_CACHE_LIMIT:
		var victim := ""
		# Evict an entry that is not visible now or required by either fighter.
		for key in resident.keys():
			if not protect.has(key):
				victim = str(key)
				break
		if victim.is_empty():
			return false
		CharDB._skin_cache.erase(victim)
		for actor in [f1, f2]:
			if str(actor.base_data.id) == victim.get_slice("/", 0):
				actor.prepared_phase_skins.erase(victim.get_slice("/", 1))
		resident.erase(victim)
	return true


# ================================================================ bucle principal

func _physics_process(_delta: float) -> void:
	if f1 == null or f2 == null or not is_instance_valid(f1) or not is_instance_valid(f2):
		return
	var in1 := Controls.read(1)
	var in2 := {} if Game.mode == "training" else Controls.read(2)
	if is_instance_valid(tutorial_director) and phase == "fight":
		var instructions: Dictionary = tutorial_director.before_tick(in1)
		if not instructions.run:
			_tick_cinematic()
			f1.tick_frozen_visual()
			f2.tick_frozen_visual()
			_update_presentation_transform()
			_queue_stage_redraw()
			return
		in1 = instructions.player
		in2 = instructions.instructor
	if phase == "fight":
		if cinematic_pause_remaining > 0:
			in1 = {}
			in2 = {}
		else:
			if brain1 != null:
				in1 = brain1.think(f1, f2)
			if brain != null:
				in2 = brain.think(f2, f1)
			if relay != null:
				if brain1 != null:
					relay.cpu_choice(0, in1)
				if brain != null:
					relay.cpu_choice(1, in2)
			f1.record_input(in1)
			f2.record_input(in2)

	var hp_before := [f1.health, f2.health] if f1 != null and f2 != null else [0.0, 0.0]
	match phase:
		"versus":
			_step_presentation(true)
		"intro":
			if _presentation_pending:
				_step_presentation(false)
			else:
				phase_t -= 1
				if phase_t <= 0:
					phase = "fight"
					Engine.time_scale = float(ai_speed) if Game.mode in ["ai_vs_ai", "ai_tournament"] else 1.0
					msg = "¡LUCHA!"
					msg_t = 50
					fire(f1, "round_start", {})
					fire(f2, "round_start", {})

		"fight":
			_fight_tick(in1, in2)
			if is_instance_valid(tutorial_director):
				tutorial_director.after_tick(in1,in2)
		"round_end":
			_tick_expiring_effects(projectile_clash_bursts) # una explosión letal también termina su animación
			# Congelar toda la lógica. Los derrotados caen visualmente
			# sin retrasar las voces, la ronda ni el menú.
			f1.advance_result_ko_visual()
			f2.advance_result_ko_visual()
			# Relojes independientes: los diálogos ya empezaron con el rótulo.
			# Los ataques anteriores no los retrasan ni se cortan; ambos grupos
			# deben finalizar antes de cambiar de arena o mostrar el menú.
			phase_t = maxi(0, phase_t - 1)
			var results_done := _tick_result_audio()
			var combat_done := sfx == null or not sfx.has_active_combat_audio()
			if not results_done or not combat_done:
				msg_t = maxi(msg_t, 2)
			elif phase_t == 0:
				if Game.mode == "ai_tournament":
					_advance_tournament()
				elif wins[0] >= Game.rounds_needed() or wins[1] >= Game.rounds_needed():
					if Game.victory_cinematic:
						_start_victory()
					else:
						_match_end()
				else:
					round_no += 1
					_start_round()
		"victory":
			_tick_victory()
	if Game.mode in ["ai_vs_ai", "ai_tournament"] and phase == "fight" and relay == null:
		var dealt_1 := maxf(0.0, hp_before[1] - f2.health)
		var dealt_2 := maxf(0.0, hp_before[0] - f1.health)
		ai_damage[0] += dealt_1
		ai_damage[1] += dealt_2
		if dealt_1 > 0.0:
			ai_hits[0] += 1
		if dealt_2 > 0.0:
			ai_hits[1] += 1
		if bool(in1.get("a1", false)) or bool(in1.get("a2", false)) or bool(in1.get("a3", false)) or bool(in1.get("ulti", false)):
			ai_skills[0] += 1
		if bool(in2.get("a1", false)) or bool(in2.get("a2", false)) or bool(in2.get("a3", false)) or bool(in2.get("ulti", false)):
			ai_skills[1] += 1
		if ai_lab_stats != null:
			ai_lab_stats.text = _ai_lab_stats_text()
	if snap_flash > 0:
		snap_flash -= 1
	_tick_sparks()
	_tick_particles()
	_tick_auras()
	_tick_zone_shakes()
	_tick_visual_events()
	if msg_t > 0:
		msg_t -= 1
	var shake_offset := Vector2.ZERO
	if shake > 0.3:
		shake_offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
		shake *= 0.82
	_update_presentation_transform(shake_offset)
	stage_scene.step(self)
	_queue_stage_redraw()


## Detiene el tiempo: solo `who` (y sus proyectiles y entidades) se mueve. Sin enfriamiento global:
## lo limita el diseño de cada habilidad (coste y cooldown).
func start_timestop(who: Fighter, frames: int) -> void:
	if freeze_t > 0 or phase != "fight":
		return
	if who.opp != null and (who.opp.status.has("ward") or who.opp.round_protection > 0 or who.opp.has_absolute_immunity()):
		add_spark(Vector2(who.opp.pos.x, who.opp.pos.y - who.opp.data.h), Color("#ffd166"), 1.2, "BLOQUEADO")
		log_line("tiempo detenido bloqueado por ward de J%d" % who.opp.index)
		return
	freeze_t = clampi(frames, 1, 1000000)
	chrono_prison = false
	freezer = who
	# La detención no muestra un rótulo ni impone efectos visuales prefabricados.
	msg = ""
	msg_t = 0
	log_line("tiempo detenido %d f por J%d" % [freeze_t, who.index])


## Posición determinista de una plataforma: movimiento sinusoidal reproducible por tick.
func platform_position(p: Dictionary, at_tick: int = -1) -> Vector2:
	var t := stage_tick_count if at_tick < 0 else at_tick
	var phase := float(t) * float(p.get("motion_speed", 0.04)) + float(p.get("motion_phase", 0.0))
	return Vector2(float(p.x) + sin(phase) * float(p.get("motion_x", 0.0)), float(p.y) + cos(phase) * float(p.get("motion_y", 0.0)))


## Empuje del viento en este tick (determinista). Con 'period' sopla a ráfagas:
## media vuelta en calma y media soplando; 'alternate' cambia de lado cada vez.
func wind_velocity() -> float:
	var wind: Dictionary = stage.get("wind", {})
	if wind.is_empty():
		return 0.0
	var force := float(wind.force)
	var period := int(wind.period)
	if period <= 0:
		return force
	var gust := maxf(0.0, sin(TAU * float(stage_tick_count % period) / float(period)))
	if bool(wind.alternate) and (stage_tick_count / period) % 2 == 1:
		force = -force
	return force * gust


func _apply_wind(f: Fighter) -> void:
	var push := wind_velocity()
	if is_zero_approx(push) or f.state == Fighter.S.KO or f.motion_locked():
		return
	# En el suelo hay agarre: solo llega un tercio del empuje.
	if f.grounded():
		push *= 0.35
	var old_pos: Vector2 = f.pos
	f.pos.x = clampf(f.pos.x + push, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	resolve_solid_motion(f, old_pos)


func _carry_stage_platform(f: Fighter) -> void:
	if f.state == Fighter.S.KO or f.motion_locked():
		return
	for p in stage.get("platforms", []):
		var previous := platform_position(p, stage_tick_count - 1)
		var current := platform_position(p, stage_tick_count)
		if absf(f.pos.y - previous.y) <= 2.0 and f.pos.x >= previous.x - f.data.w * 0.5 and f.pos.x <= previous.x + float(p.w) + f.data.w * 0.5:
			var old_pos: Vector2 = f.pos
			f.pos += current - previous
			resolve_solid_motion(f, old_pos)
			return


func stage_spawn_x(preferred_x: float) -> float:
	if not bool(stage.get("custom_ground", false)):
		return clampf(preferred_x, Game.STAGE_LEFT + 40.0, Game.STAGE_RIGHT - 40.0)
	var chosen_x := clampf(preferred_x, Game.STAGE_LEFT + 40.0, Game.STAGE_RIGHT - 40.0)
	var nearest_distance := INF
	for segment in stage.get("ground_segments", []):
		var segment_left := float(segment.x)
		var segment_right := segment_left + float(segment.w)
		var margin := minf(40.0, float(segment.w) * 0.5)
		var candidate := clampf(preferred_x, segment_left + margin, segment_right - margin)
		var distance := absf(candidate - preferred_x)
		if distance < nearest_distance:
			nearest_distance = distance
			chosen_x = candidate
	return clampf(chosen_x, Game.STAGE_LEFT + 40.0, Game.STAGE_RIGHT - 40.0)


func stage_spawn_y(x: float) -> float:
	if not bool(stage.get("custom_ground", false)):
		return Game.GROUND_Y
	var nearest_y := Game.GROUND_Y
	var nearest_distance := INF
	for segment in stage.get("ground_segments", []):
		var left := float(segment.x)
		var right := left + float(segment.w)
		if x >= left and x <= right:
			return float(segment.y)
		var distance := minf(absf(x - left), absf(x - right))
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_y = float(segment.y)
	return nearest_y


func is_on_ground_segment(f: Fighter) -> bool:
	for segment in stage.get("ground_segments", []):
		if absf(f.pos.y - float(segment.y)) <= 1.5 and f.pos.x >= float(segment.x) - f.data.w * 0.5 and f.pos.x <= float(segment.x) + float(segment.w) + f.data.w * 0.5:
			return true
	return false


func ground_segment_landing_y(f: Fighter, previous_y: float, next_y: float) -> float:
	var landing := -1.0
	for segment in stage.get("ground_segments", []):
		var surface_y := float(segment.y)
		var left := float(segment.x) - float(f.data.w) * 0.5
		var right := float(segment.x) + float(segment.w) + float(f.data.w) * 0.5
		if f.pos.x >= left and f.pos.x <= right and previous_y <= surface_y and next_y >= surface_y:
			if landing < 0.0 or surface_y < landing:
				landing = surface_y
	return landing


func is_on_platform(f: Fighter) -> bool:
	for p in stage.get("platforms", []):
		var at := platform_position(p)
		if absf(f.pos.y - at.y) <= 1.5 and f.pos.x >= at.x - f.data.w * 0.5 and f.pos.x <= at.x + float(p.w) + f.data.w * 0.5:
			return true
	return false


func platform_landing_y(f: Fighter, previous_y: float, next_y: float) -> float:
	for p in stage.get("platforms", []):
		var at := platform_position(p)
		var left: float = at.x - float(f.data.w) * 0.5
		var right: float = at.x + float(p.w) + float(f.data.w) * 0.5
		if f.pos.x >= left and f.pos.x <= right and previous_y <= at.y and next_y >= at.y:
			return at.y
	return -1.0


func stage_surface_landing_y(f: Fighter, previous_y: float, next_y: float) -> float:
	var platform_y := platform_landing_y(f, previous_y, next_y)
	var ground_y := ground_segment_landing_y(f, previous_y, next_y) if bool(stage.get("custom_ground", false)) else -1.0
	if platform_y < 0.0:
		return ground_y
	if ground_y < 0.0:
		return platform_y
	return minf(platform_y, ground_y)


## Peligros del escenario: zonas que dañan, curan o aplican estados a quien las pisa.
func hazard_active(h: Dictionary) -> bool:
	return int(h.period) <= 0 or (tick_count % int(h.period)) < int(h.on)


func _tick_hazards() -> void:
	for h in stage.get("hazards", []):
		if not hazard_active(h) or tick_count % int(h.every) != 0:
			continue
		for f in [f1, f2]:
			if f.state == Fighter.S.KO:
				continue
			if float(h.get("y", -1.0)) >= 0.0:
				var hazard_rect := Rect2(float(h.x), float(h.y), float(h.w), float(h.height))
				var fighter_rect := Rect2(f.pos.x - f.data.w * 0.5, f.pos.y - f.data.h, f.data.w, f.data.h)
				if not hazard_rect.intersects(fighter_rect):
					continue
			else:
				var custom_ground := bool(stage.get("custom_ground", false))
				var floor_y := stage_spawn_y(f.pos.x)
				if f.pos.x < h.x or f.pos.x > h.x + h.w or (custom_ground and not is_on_ground_segment(f)) or floor_y - f.pos.y > h.height:
					continue
			match str(h.kind):
				"damage":
					damage_direct(null, f, [{"type": h.damage_type, "amount": h.amount}], h.effects, true)
					continue
				"heal":
					f.health = minf(f.max_health, f.health + h.amount)
					add_spark(Vector2(f.pos.x, f.pos.y - f.data.h), h.color, 0.5, "+%d" % int(h.amount))
			for e in h.effects:
				f.add_status(e.type, e.duration, e.strength)


func _stop_timestop() -> void:
	chrono_prison = false
	if freeze_t > 0 or freezer != null:
		freeze_lock = 0
	freeze_t = 0
	freezer = null


func _frozen_tick(in1: Dictionary, in2: Dictionary) -> void:
	beam_clash.clear() # no hay dos rayos activos mientras uno está congelado
	freeze_t -= 1
	tick_count += 1
	if freezer == f1:
		f1.tick(in1)
		_sync_palito_adaptation()
		if snap_defeated != 0:
			_end_round()
			return
		f2.tick_frozen_visual()
		if f1.carrying_arc():
			f1.resolve_arc_slam()
		elif f1.uses_continuous_beam():
			f1.resolve_continuous_beam()
		elif f1._using_heat():
			f1.resolve_krypton()
		var h1 = _melee_check(f1, f2)
		if h1 != null:
			_apply_hit(f1, f2, h1, f1.facing, true)
	else:
		f2.tick(in2)
		_sync_palito_adaptation()
		if snap_defeated != 0:
			_end_round()
			return
		f1.tick_frozen_visual()
		if f2.carrying_arc():
			f2.resolve_arc_slam()
		elif f2.uses_continuous_beam():
			f2.resolve_continuous_beam()
		elif f2._using_heat():
			f2.resolve_krypton()
		var h2 = _melee_check(f2, f1)
		if h2 != null:
			_apply_hit(f2, f1, h2, f2.facing, true)
	_tick_ultimate_fields()
	_tick_projectiles(false)
	_tick_entities()
	_tick_visual_fx()
	if freezer == null or freezer.state == Fighter.S.KO or freeze_t <= 0:
		_stop_timestop()
	if f1.health <= 0.0 or f2.health <= 0.0:
		_end_round()


const NPC_RADIUS := 300.0
const SWITCH_MARGIN := 24.0


## Distancia entre centros. Nunca sustituir opp (victoria, scripts y agarres).
func _summon_target(origin: Vector2, opponent: Fighter, previous: int, best: float = INF) -> Dictionary:
	var chosen: Dictionary = {}
	for e in entities:
		if e.owner != opponent or e.kind not in ["summon", "clone"] or not _targetable(e) or e.hp <= 0 or e.life <= 0:
			continue
		var distance := origin.distance_to(entity_rect(e).get_center())
		if distance > NPC_RADIUS:
			continue
		if e.seq == previous:
			distance -= SWITCH_MARGIN
		if distance < best:
			best = distance
			chosen = e
	return chosen


func _companion_target(e: Dictionary, opponent: Fighter, previous: int) -> Dictionary:
	var policy := str(e.spec.get("ai", {}).get("target", "summons_first"))
	if not e.spec.get("target_summons", true) or policy == "fighter":
		return {}
	var origin := entity_rect(e).get_center()
	var best := origin.distance_to(opponent.hurtbox().get_center()) if policy == "nearest" else INF
	return _summon_target(origin, opponent, previous, best)


func _companion_action(e: Dictionary, def: Fighter, target: Dictionary, near: bool, mode: String, match_only: bool = false) -> String:
	if not e.has("brain"):
		e["brain"] = NpcBrain.new(7919 + int(e.seq))
	var origin := entity_rect(e).get_center()
	var goal := entity_rect(target).get_center() if not target.is_empty() else def.hurtbox().get_center()
	var opponent: Fighter = target.get("pilot", def)
	var threat := opponent.state == Fighter.S.ATTACK and origin.distance_to(goal) < 215.0
	var context := {"distance": origin.distance_to(goal), "near": near, "mode": mode,
		"hp_ratio": float(e.hp) / maxf(1.0, float(e.spec.hp)),
		"owner_distance": e.pos.distance_to(e.owner.pos),
		"airborne": goal.y < origin.y - 70.0, "threat": threat,
		"can_guard": not bool(e.spec.get("invulnerable", false))}
	if match_only:
		return e.brain.companion_match(e.spec.get("ai", {}), context)
	return e.brain.companion_action(e.spec.get("ai", {}), context, e.owner, opponent)


func update_focus(actor: Fighter) -> void:
	var previous: int = actor.npc_focus.get("seq", -1)
	actor.npc_focus = {}
	if entities.is_empty() or actor.opp == null or actor.state == Fighter.S.KO:
		return
	var origin := actor.pos - Vector2(0, actor.data.h * 0.5)
	var opponent: Fighter = actor.opp
	if actor != f1 and actor != f2:
		# Un piloto es miembro del equipo de su dueño. Busca invocaciones
		# enemigas dentro del radio antes de acercarse al luchador principal.
		for e in entities:
			if e.get("pilot", null) == actor and e.get("spec", {}).get("target_summons", true):
				actor.npc_focus = _companion_target(e, opponent, previous)
				break
		return
	var best := origin.distance_to(opponent.pos - Vector2(0, opponent.data.h * 0.5))
	if previous == -1:
		best -= SWITCH_MARGIN
	actor.npc_focus = _summon_target(origin, opponent, previous, best)


func hit_npcs_with_ray(actor: Fighter, start: Vector2, end: Vector2, atk: Dictionary) -> void:
	for e in entities:
		if e.owner == actor.opp and e.kind in ["summon", "clone"] and _targetable(e) and e.hp > 0:
			var bounds := entity_rect(e).grow(4.0)
			if bounds.has_point(start) or _sweep_point(start, end - start, bounds).x != INF:
				_damage_entity(e, _damage_sum(atk))


func _sync_palito_adaptation() -> void:
	if is_instance_valid(f1) and f1.palito_adaptive:
		f1.sync_palito_adaptation()
	if is_instance_valid(f2) and f2.palito_adaptive:
		f2.sync_palito_adaptation()


func _sync_saitama_growth(advance: bool = false) -> void:
	if is_instance_valid(f1):
		f1.sync_saitama_growth(advance)
	if is_instance_valid(f2):
		f2.sync_saitama_growth(advance)


func _fight_tick(in1: Dictionary, in2: Dictionary) -> void:
	_sync_palito_adaptation()
	# Cinematic uses the presentation clock, even during a bounded explicit
	# pause, hitstop or time stop. It never changes the simulation on its own.
	if _tick_cinematic():
		for actor in [f1, f2]:
			actor.buffer.clear()
			actor.jump_buf = 0
			actor.tick_frozen_visual()
		_update_presentation_transform()
		return
	update_focus(f1)
	update_focus(f2)
	if hitstop > 0:
		hitstop -= 1
		_update_presentation_transform()
		return
	if freeze_t > 0:
		_frozen_tick(in1, in2)
		_tick_round_protection()
		_update_presentation_transform()
		return
	if freeze_lock > 0:
		freeze_lock -= 1
	if not Game.unlimited_time and Game.mode != "training":
		timer_frames -= 1
	tick_count += 1
	stage_tick_count += 1
	# Solo ticks activos: ni hitstop, ni tiempo detenido, ni cinemáticas,
	# presentación, pausa o KO acumulan fuerza.
	if phase == "fight":
		_sync_saitama_growth(true)
	if relay != null:
		relay.tick([in1, in2])
	in1 = StageProps.try_throw(self, f1, in1)
	in2 = StageProps.try_throw(self, f2, in2)
	_carry_stage_platform(f1)
	_carry_stage_platform(f2)
	_apply_wind(f1)
	_apply_wind(f2)
	_tick_domain_actor(f1, in1)
	if snap_defeated != 0:
		_end_round()
		return
	if freeze_t > 0 and freezer == f1:
		f2.tick_frozen_visual()
	else:
		_tick_domain_actor(f2, in2)
	_sync_palito_adaptation()
	_sync_saitama_growth(false)
	if snap_defeated != 0:
		_end_round()
		return
	if Game.mode != "training" and freeze_t == 0:
		_separate()
	# Resolver ambos rayos juntos, antes de que uno golpee/interrumpa al otro.
	var clash_intercepted := _tick_beam_clash(in1, in2)
	for actor in [f1, f2]:
		if clash_intercepted:
			continue
		if actor.carrying_arc():
			actor.resolve_arc_slam()
		elif actor.uses_continuous_beam():
			if freeze_t == 0 or freezer == actor:
				actor.resolve_continuous_beam()
		elif actor.form_character_id() == "superman" or actor._using_heat():
			actor.resolve_krypton()
	var h1 = _melee_check(f1, f2)
	var h2 = _melee_check(f2, f1)
	if h1 != null:
		_apply_hit(f1, f2, h1, f1.facing, true)
	if h2 != null:
		_apply_hit(f2, f1, h2, f2.facing, true)
	_tick_ultimate_fields()
	_tick_projectiles()
	StageProps.tick(self, in1, in2)
	_tick_entities()
	_tick_hazards()
	stage_events.tick(self)
	StageProps.scroll(self)
	_tick_visual_fx()
	_tick_round_protection()
	_sync_palito_adaptation()
	if not Game.tutorial_active and (f1.health <= 0.0 or f2.health <= 0.0 or (timer_frames <= 0 and Game.mode != "training")):
		_end_round()
	_update_presentation_transform()


func _tick_round_protection() -> void:
	for actor in [f1, f2]:
		if actor.round_protection > 0:
			actor.round_protection -= 1


func _separate() -> void:
	var min_dx: float = (f1.data.w + f2.data.w) * 0.5 * 0.9
	var dx := f2.pos.x - f1.pos.x
	if absf(dx) < min_dx and absf(f1.pos.y - f2.pos.y) < 90.0:
		var s := 1.0 if dx >= 0.0 else -1.0
		var push := (min_dx - absf(dx)) * 0.5
		var old1: Vector2 = f1.pos
		var old2: Vector2 = f2.pos
		# Una defensa plantada tiene masa infinita para la separación.
		# Dos escudos plantados no se desplazan, incluso al coincidir.
		if f1.motion_locked() and f2.motion_locked():
			return
		if f1.motion_locked():
			f2.pos.x = clampf(f1.pos.x + s * min_dx, Game.STAGE_LEFT, Game.STAGE_RIGHT)
			resolve_solid_motion(f2, old2)
			f2.sync_node()
			return
		if f2.motion_locked():
			f1.pos.x = clampf(f2.pos.x - s * min_dx, Game.STAGE_LEFT, Game.STAGE_RIGHT)
			resolve_solid_motion(f1, old1)
			f1.sync_node()
			return
		var mass1 := float(f1.data.get("body_mass", 1.0))
		var mass2 := float(f2.data.get("body_mass", 1.0))
		if not is_equal_approx(mass1, mass2):
			_separate_weighted(s, min_dx, mass1, mass2)
			return
		# Masas iguales: conservar exactamente la separación anterior.
		f1.pos.x = clampf(f1.pos.x - s * push, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		f2.pos.x = clampf(f2.pos.x + s * push, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		dx = f2.pos.x - f1.pos.x
		if absf(dx) < min_dx:
			if f1.pos.x <= Game.STAGE_LEFT + 0.5 or f1.pos.x >= Game.STAGE_RIGHT - 0.5:
				f2.pos.x = clampf(f1.pos.x + s * min_dx, Game.STAGE_LEFT, Game.STAGE_RIGHT)
			else:
				f1.pos.x = clampf(f2.pos.x - s * min_dx, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		resolve_solid_motion(f1, old1)
		resolve_solid_motion(f2, old2)
		f1.sync_node()
		f2.sync_node()


## Mueve un cuerpo no anclado sin atravesar bloques ni el límite del escenario.
func _separation_displace(actor: Fighter, delta: float) -> void:
	if absf(delta) < 0.001:
		return
	var origin := actor.pos
	actor.pos.x = clampf(actor.pos.x + delta, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	resolve_solid_motion(actor, origin)


## Masa desigual: la parte ligera recibe la mayor fracción de la corrección.
## En el borde, un pesado que intenta caminar hacia dentro no pierde su
## avance por el ligero que lo acorrala. El ligero cede el espacio disponible.
func _separate_weighted(side: float, spacing: float, mass1: float, mass2: float) -> void:
	var overlap := maxf(0.0, spacing - side * (f2.pos.x - f1.pos.x))
	var share1 := mass2 / (mass1 + mass2)
	var share2 := mass1 / (mass1 + mass2)
	var edge1 := f1.pos.x - Game.STAGE_LEFT if side > 0 else Game.STAGE_RIGHT - f1.pos.x
	var edge2 := Game.STAGE_RIGHT - f2.pos.x if side > 0 else f2.pos.x - Game.STAGE_LEFT
	# Solo el movimiento voluntario (caminar/dash en WALK), no el impulso
	# recibido durante HIT, recibe prioridad de salida del rincón.
	if mass1 > mass2 and edge1 < spacing and f1.state == Fighter.S.WALK and f1.vel.x * side > 0.0:
		share1 = 0.0
		share2 = 1.0
	elif mass2 > mass1 and edge2 < spacing and f2.state == Fighter.S.WALK and f2.vel.x * side < 0.0:
		share1 = 1.0
		share2 = 0.0
	_separation_displace(f1, -side * overlap * share1)
	_separation_displace(f2, side * overlap * share2)
	# Reasignar lo que no cupo por el borde o por un sólido, primero al
	# ligero y después al otro. Si físicamente no cabe, no teleportar.
	var light: Fighter = f1 if mass1 < mass2 else f2
	var heavy: Fighter = f2 if light == f1 else f1
	var light_dir := -side if light == f1 else side
	var remainder := maxf(0.0, spacing - side * (f2.pos.x - f1.pos.x))
	_separation_displace(light, light_dir * remainder)
	remainder = maxf(0.0, spacing - side * (f2.pos.x - f1.pos.x))
	_separation_displace(heavy, -light_dir * remainder)
	f1.sync_node()
	f2.sync_node()


# ================================================================ impactos

## Devuelve el ataque si el cuerpo a cuerpo de `att` conecta con `def`, o null.
func _melee_check(att: Fighter, def: Fighter):
	if domain_locked(att):
		return null
	if not att.is_active():
		return null
	var a = att.attack
	if a.kind != "melee" or bool(a.get("beam", false)) or (a.has("ultimate_special") and a.ultimate_special != "serious_punch"):
		return null
	if att.atk_hits >= a.max_hits:
		return null
	if att.atk_hits > 0 and (att.atk_frame - att.atk_last_hit) < a.rehit:
		return null
	if def.state == Fighter.S.KO or def.invuln > 0:
		return null
	var box := Combat.world_hitbox(att.pos, att.facing, a.hitbox)
	if def.hurtbox_intersects(box):
		return a
	return null


## Una sola pausa breve por ráfaga. El parry conserva su señal incluso en un combo.
## Los poderes de tiempo detenido tienen su propio reloj (freeze_t).
func _impact_pause(requested: int, parry: bool = false) -> void:
	if requested <= 0:
		return
	if not parry and tick_count - _last_impact_tick < IMPACT_GAP:
		return
	_last_impact_tick = tick_count
	hitstop = maxi(hitstop, mini(requested, 2))


## Guardia especial: desvía energía enfrentada mientras conserva medidor.
## No desvía armas físicas, meteoritos, ataques inbloqueables ni reflejos previos.
func _can_reflect(defender: Fighter, atk: Dictionary, dir: int, beam: bool = false) -> bool:
	if defender == null or defender.state != Fighter.S.GUARD or defender.facing != -dir:
		return false
	if defender.status.has("seal") or defender.invuln > 0 or defender.round_protection > 0 or defender.phase_protection > 0 or defender.has_absolute_immunity():
		return false
	if not bool(defender.data.slots.escudo.get("reflect_energy", false)) or atk.get("ignore_guard", false) or atk.get("_reflected", false):
		return false
	if not beam:
		if str(atk.get("kind", "")) != "projectile" or atk.get("ultimate_special", "") == "meteor_rain" or atk.get("damage", []).is_empty():
			return false
		for hit in atk.damage:
			if str(hit.get("type", "")) not in ["energy", "electric", "magic", "holy", "dark", "anti_magic", "psychic"]:
				return false
	return defender.guard_meter >= _reflect_cost(atk)


func _reflect_cost(atk: Dictionary) -> float:
	var damage := 0.0
	for hit in atk.get("damage", []):
		damage += float(hit.get("amount", 0.0))
	return clampf(4.0 + damage * 0.12, 4.0, 36.0)


func _reflected_attack(atk: Dictionary, defender: Fighter) -> Dictionary:
	var result := atk.duplicate(true)
	var factor := clampf(float(defender.data.slots.escudo.get("reflect_damage_mult", 1.0)), 0.0, 1.0)
	for component in result.get("damage", []):
		component.amount = float(component.amount) * factor
	result["_reflected"] = true
	result["id"] = "reflected_" + str(atk.get("id", "energy")).substr(0, 40)
	result["slot"] = "escudo"
	result["gain"] = 0.0
	result["ignore_guard"] = false
	result.erase("ultimate_special")
	result.erase("copy_on_hit")
	result.erase("random_roster")
	result.erase("random_phase")
	result.erase("cycle")
	result.erase("cycle_weights")
	result.erase("cycle_mode")
	result.erase("_cycle_index")
	result.erase("cycle_bonus_chance")
	result.erase("_cycle_normal_index")
	return result


func _on_reflect(attacker: Fighter, defender: Fighter, atk: Dictionary, at: Vector2) -> void:
	defender.guard_meter = maxf(0.0, defender.guard_meter - _reflect_cost(atk) * defender.rival_damage_factor(attacker))
	add_spark(at, Color("#ffe3a0"), 0.95, "¡REFLEJO!")
	emit_particles(at, Color("#fff2bd"), 8, 15, 3.5)
	play_sound(defender, "parry")
	fire(defender, "parry", {})
	if AITraining != null:
		AITraining.observe_attack(attacker, defender, str(atk.get("slot", attacker.slot_in_use)), 0.0, "parry")
		if (brain != null and defender == f2) or (brain1 != null and defender == f1):
			AITraining.observe_defense(defender, attacker, "parry")


## La desviación se decide al capturar el ataque con la semilla del combate.
## Cero conserva la trayectoria clásica; una apertura positiva evita volver
## siempre por la misma línea, sin corregir mágicamente hacia el objetivo.
func _reflection_direction(defender: Fighter, direction: Vector2) -> Vector2:
	var opening := clampf(float(defender.data.slots.escudo.get("reflect_angle_degrees", 0.0)), 0.0, 45.0)
	if opening <= 0.0:
		return direction
	var deviation := rng.randf_range(opening * 0.5, opening)
	if rng.randi_range(0, 1) == 0:
		deviation = -deviation
	return direction.rotated(deg_to_rad(deviation))


func _reflect_projectile(p: Dictionary, defender: Fighter) -> bool:
	if p.get("meteor", false) or p.get("uninterceptable", false):
		return false
	var atk: Dictionary = p.atk
	if not _can_reflect(defender, atk, int(p.dir)):
		return false
	var attacker: Fighter = p.owner
	var at: Vector2 = p.pos
	_on_reflect(attacker, defender, atk, at)
	var velocity: Vector2 = p.vel
	var direction := (attacker.hurtbox().get_center() - at).normalized()
	if direction.length_squared() < 0.01:
		direction = -velocity.normalized()
	if direction.length_squared() < 0.01:
		direction = Vector2(-p.dir, 0)
	direction = _reflection_direction(defender, direction)
	var speed := clampf(maxf(velocity.length(), 8.0), 8.0, 30.0)
	p.owner = defender
	p.atk = _reflected_attack(atk, defender)
	p.reflect_hold = int(defender.data.slots.escudo.get("reflect_delay_ticks", 0))
	p.vel = direction * speed
	p.speed = speed
	p.dir = 1 if direction.x > 0.0 else -1
	p.life = maxi(int(p.life), 120)
	p.max_life = maxi(int(p.get("max_life", p.life)), int(p.life))
	p.pos = at + direction * 4.0
	p.homing = false
	p.steerable = false
	p.ents = {}
	p.hit = false
	return true


## Move a growing sphere to the actual swept point only when the guard can
## reflect. Other hits/skips retain their normal end-of-tick position.
func _reflect_projectile_at_contact(p: Dictionary, defender: Fighter, path: Dictionary, time: float) -> bool:
	if path.is_empty():
		return _reflect_projectile(p, defender)
	var end: Vector2 = p.pos
	p.pos = path.pos + path.motion * time
	if _reflect_projectile(p, defender):
		return true
	p.pos = end
	return false


## Un choque solo enfrenta dos emisiones continuas reales. No convierte
## disparos únicos, proyectiles ni rayos reflejados en ataques sostenidos.
func _beam_clash_segment(actor: Fighter) -> Dictionary:
	if actor == null or actor.health <= 0.0 or domain_locked(actor):
		return {}
	var points := actor.clash_beam_points()
	if points.is_empty():
		return {}
	var a: Dictionary = actor.attack
	# La visión de calor preexistente usa su propia resolución; para detectar
	# choques aplicamos la misma geometría de obstáculos, sin cambiar su daño.
	var geometry := a if a.has("beam_config") else {"beam_config":{"thickness": points.width}}
	var trace := continuous_beam_trace(actor, geometry, points.start, points.end)
	points.end = trace.end
	return points


## Encuentro de segmentos finitos, no de rectas infinitas ni de rectángulos.
## Los rayos casi paralelos que se enfrentan convergen en mitad del tramo común.
func _beam_clash_contact(a: Dictionary, b: Dictionary) -> Vector2:
	var da: Vector2 = a.end - a.start
	var db: Vector2 = b.end - b.start
	if da.length_squared() < 1.0 or db.length_squared() < 1.0:
		return Vector2.INF
	var u := da.normalized()
	var v := db.normalized()
	var gap: Vector2 = b.start - a.start
	if gap.dot(u) <= 0.0 or gap.dot(v) >= 0.0:
		return Vector2.INF
	var tolerance := maxf(2.0, (float(a.width) + float(b.width)) * 0.5)
	var cross := u.cross(v)
	if absf(cross) < 0.025:
		var lo := maxf(0.0, minf(gap.dot(u), (b.end - a.start).dot(u)))
		var hi := minf(da.length(), maxf(gap.dot(u), (b.end - a.start).dot(u)))
		if hi < lo or absf(gap.cross(u)) > tolerance:
			return Vector2.INF
		var mid: Vector2 = a.start + u * (lo + hi) * 0.5
		var other := Geometry2D.get_closest_point_to_segment(mid, b.start, b.end)
		return (mid + other) * 0.5 if mid.distance_to(other) <= tolerance else Vector2.INF
	var closest := Geometry2D.get_closest_points_between_segments(a.start, a.end, b.start, b.end)
	if closest[0].distance_to(closest[1]) > tolerance:
		return Vector2.INF
	return (closest[0] + closest[1]) * 0.5


func beam_clash_holds(actor: Fighter) -> bool:
	if beam_clash.is_empty() or phase != "fight" or freeze_t > 0:
		return false
	var serial := int(beam_clash.get("cast1" if actor == f1 else "cast2", -1))
	return actor in [f1, f2] and actor.beam_cast_serial == serial and not actor.clash_beam_points().is_empty()


func beam_clash_endpoint(actor: Fighter) -> Vector2:
	return beam_clash.point if beam_clash_holds(actor) else Vector2.INF


func _tick_beam_clash(in1: Dictionary = {}, in2: Dictionary = {}) -> bool:
	if freeze_t > 0 or phase != "fight" or f1.clash_beam_points().is_empty() or f2.clash_beam_points().is_empty():
		beam_clash.clear()
		return false
	var a := _beam_clash_segment(f1)
	var b := _beam_clash_segment(f2)
	if a.is_empty() or b.is_empty():
		beam_clash.clear()
		return false
	var contact := _beam_clash_contact(a, b)
	if not contact.is_finite():
		beam_clash.clear()
		return false
	# La tolerancia gráfica entre dos rayos no autoriza extender la visión
	# de calor por encima de su alcance máximo.
	if (f1.form_character_id() == "superman" and f1._using_heat() and a.start.distance_to(contact) > f1.heat_max_range() + 0.0001) or (f2.form_character_id() == "superman" and f2._using_heat() and b.start.distance_to(contact) > f2.heat_max_range() + 0.0001):
		beam_clash.clear()
		return false
	for entity in entities:
		if _is_solid_block(entity) and entity_rect(entity).has_point(contact):
			beam_clash.clear()
			return false
	if not beam_clash_holds(f1) or not beam_clash_holds(f2):
		beam_clash = {"ticks": 0, "point": contact, "cast1": f1.beam_cast_serial, "cast2": f2.beam_cast_serial,
			"color1": a.color, "color2": b.color}
	beam_clash.point = contact
	beam_clash.ticks += 1
	if int(beam_clash.ticks) >= BEAM_CLASH_TICKS:
		_explode_beam_clash(in1, in2)
	return true


## Daño de la explosión según la distancia real al centro de cada hurtbox.
## Conserva el daño total original: 2 * base (antes de bloquear).
## El más cercano recibe hasta 150% de base; el más lejano al menos 50%.
## Si las distancias coinciden, ambos reciben exactamente base.
func _clash_damage_share(base: float, distance: float, other_distance: float) -> float:
	var balance := clampf((other_distance - distance) / maxf(distance + other_distance, 1.0), -1.0, 1.0)
	return maxf(0.0, base) * (1.0 + 0.5 * balance)


## Dirección de salida de la onda, no la dirección del rival o del disparo.
func _clash_side(actor: Fighter, point: Vector2) -> int:
	var dx := actor.hurtbox().get_center().x - point.x
	if absf(dx) < 0.001:
		return -actor.facing
	return -1 if dx < 0.0 else 1


## Resuelve todas las explosiones de este tick a partir de la posición y
## guardia previas a los impactos. Cada explosión conserva su propio centro.
## Es daño ambiental bruto, no un ataque de ninguno de los luchadores:
## no aplica combo, reflejo, armadura, resistencias de tipo ni on-hit.
## Excepción: la recuperación de Saitama reduce una vez el resultado del choque.
## La guardia frontal sí usa mitigación de energía, chip, medidor y parry
## habituales. Las guardias se evalúan antes de descontar el medidor total
## del tick, para no privilegiar un proyectil por orden de almacenamiento.
func _resolve_clash_damage(bursts: Array, stun_frames: int, knockback: Vector2, sparkle: float) -> void:
	var actors: Array[Fighter] = [f1, f2]
	var outcomes: Array[Dictionary] = []
	for actor in actors:
		var result := {"actor": actor, "raw": 0.0, "chip": 0.0, "guard_cost": 0.0, "parry": false, "block": false, "side": -actor.facing, "max": -1.0, "block_side": -actor.facing, "block_max": -1.0}
		if actor.health <= 0.0 or actor.state == Fighter.S.KO:
			outcomes.append(result)
			continue
		var other: Fighter = f2 if actor == f1 else f1
		var center := actor.hurtbox().get_center()
		var other_center := other.hurtbox().get_center()
		var guard: Dictionary = actor.data.slots.escudo
		var guarding := actor.state == Fighter.S.GUARD and actor.guard_meter > 0.0 and not actor.status.has("seal")
		for burst in bursts:
			var point: Vector2 = burst.point
			var amount := _clash_damage_share(float(burst.damage), center.distance_to(point), other_center.distance_to(point))
			if amount <= 0.0:
				continue
			var side := _clash_side(actor, point)
			if guarding and actor.facing == -side:
				if actor.guard_frames <= int(guard.parry_window):
					result.parry = true
					continue
				var mitigation := Combat.lookup(guard.get("by", {}), "energy", float(guard.mitigation))
				if inside_hex(actor):
					mitigation *= 0.5
				var guarded := amount * (1.0 - clampf(mitigation, 0.0, 1.0))
				result.chip += guarded * 0.08
				result.guard_cost += guarded * 0.6 + 4.0
				result.block = true
				if amount > float(result.block_max):
					result.block_max = amount
					result.block_side = side
			else:
				result.raw += amount
				if amount > float(result.max):
					result.max = amount
					result.side = side
		outcomes.append(result)
	# Descontar la vida de ambos antes de KO/revivir o invocar efectos.
	for result in outcomes:
		var actor: Fighter = result.actor
		var before := actor.health
		if before <= 0.0:
			continue
		var resistance := actor.rival_damage_factor(actor.opp)
		var chip_hp := minf(before, maxf(1.0, before - float(result.chip) * resistance))
		actor.health = maxf(0.0, chip_hp - float(result.raw) * resistance)
		result.loss = before - actor.health
		actor.guard_meter = maxf(0.0, actor.guard_meter - float(result.guard_cost) * resistance)
	# Reacciones y audio una sola vez por luchador, incluso con varias bolas.
	for result in outcomes:
		var actor: Fighter = result.actor
		if not result.has("loss"):
			continue
		var hit_pos := actor.hurtbox().get_center()
		var side := int(result.side)
		if float(result.raw) > 0.0:
			if actor.health <= 0.0:
				actor.ko(side)
			else:
				actor.start_hit(stun_frames, Vector2(knockback.x * side, knockback.y))
				actor.flash = 8
				play_sound(actor, "hurt")
			add_spark(hit_pos, Color.WHITE, sparkle, str(snappedf(float(result.loss), 0.01)))
		if actor.health <= 0.0 or actor.state == Fighter.S.KO:
			continue
		if bool(result.parry):
			actor.gain_energy(12.0)
			actor.flash = 4
			add_spark(hit_pos, Color.WHITE, 1.6, "¡PARRY!")
			play_sound(actor, "parry")
			fire(actor, "parry", {})
		if bool(result.block):
			add_spark(hit_pos, actor.data.slots.escudo.color, 0.8, "BLOQUEO")
			play_sound(actor, "block")
			fire(actor, "block", {})
			if actor.guard_meter <= 0.0:
				actor.guard_break_t = 42
				actor.start_hit(55, Vector2(float(result.block_side) * 5.0, -4.0))
				add_spark(hit_pos, Color("#ff5a5a"), 1.4, "¡GUARDIA ROTA!")
				play_sound(actor, "guard_break")
			elif float(result.raw) <= 0.0 and not actor.guard_anchored():
				actor.vel.x = float(result.block_side) * 3.5
	_impact_pause(2, outcomes.any(func(r): return bool(r.parry)))


## Los rayos dejan de atacar antes de liberar la esfera. Se puede mantener
## ESCUDO mientras se sostienen: al explotar, una guardia en tierra o vuelo
## entra sin parry gratuito, aunque el rayo estuviera consumiendo el ataque.
func _explode_beam_clash(in1: Dictionary = {}, in2: Dictionary = {}) -> void:
	var point: Vector2 = beam_clash.point
	var c1: Color = beam_clash.color1
	var c2: Color = beam_clash.color2
	var radius := maxf(240.0, maxf(point.distance_to(f1.hurtbox().get_center()), point.distance_to(f2.hurtbox().get_center())) + 75.0)
	beam_clash_burst = {"point": point, "radius": radius, "color1": c1, "color2": c2, "life": 38, "max": 38}
	beam_clash.clear()
	for actor: Fighter in [f1, f2]:
		var inp := in1 if actor == f1 else in2
		actor.atk_connected = true
		cancel_cinematic_interrupt(actor)
		actor._end_attack()
		if bool(inp.get("shield", false)) and actor.can_guard_here() and actor.guard_meter > 5.0 and not actor.status.has("seal"):
			actor.state = Fighter.S.GUARD
			actor.guard_frames = int(actor.data.slots.escudo.parry_window) + 1
			actor.vel = Vector2.ZERO
			play_sound(actor, "escudo")
	_resolve_clash_damage([{"point": point, "damage": BEAM_CLASH_DAMAGE}], 26, Vector2(9.0, -4.0), 1.5)
	emit_shockwave(point, c1.lerp(c2, 0.5).lerp(Color.WHITE, 0.55), radius, 28, 14)
	emit_particles(point, c1, 26, 34, 7.5, 0.03, 4.0)
	emit_particles(point, c2, 26, 34, 7.5, 0.03, 4.0)
	shake = maxf(shake, 18.0)


## Rayo continuo de un luchador: traza el primer obstáculo/objetivo real.
## Misma geometría para colisión, ancho del rayo y terminación visual.
func continuous_beam_trace(actor: Fighter, atk: Dictionary, start: Vector2, finish: Vector2) -> Dictionary:
	var padding := float(atk.beam_config.thickness) * 0.25
	var nearest := INF
	var entity: Dictionary = {}
	var hits_fighter := false
	for e in entities:
		if e.hp <= 0.0 or e.life <= 0:
			continue
		if not _is_solid_block(e) and (e.owner != actor.opp or not _targetable(e)):
			continue
		var hit := _ray_intersection(start, finish, entity_rect(e).grow(padding))
		if hit < nearest:
			nearest = hit
			entity = e
	if actor.opp != null and actor.opp.state != Fighter.S.KO:
		for part in actor.opp.hurtbox_parts():
			var hit := _ray_intersection(start, finish, part.rect.grow(padding))
			if hit < nearest:
				nearest = hit
				entity = {}
				hits_fighter = true
	return {"end": start.lerp(finish, nearest) if nearest != INF else finish, "contact": nearest != INF, "entity": entity, "fighter": hits_fighter}


## Devuelve el punto real donde el rayo choca con la guardia. INF = no refleja.
func beam_guard_intersection(attacker: Fighter, defender: Fighter, atk: Dictionary, start: Vector2, finish: Vector2) -> Vector2:
	var direction := finish - start
	var dir := 1 if direction.x > 0.0 else -1
	if atk.has("beam_config") and absf(direction.x) <= 0.0001:
		dir = attacker.facing
	if not _can_reflect(defender, atk, dir, true):
		return Vector2.INF
	if atk.has("beam_config"):
		var t := INF
		var padding := float(atk.beam_config.thickness) * 0.25
		for part in defender.hurtbox_parts():
			t = minf(t, _ray_intersection(start, finish, part.rect.grow(padding)))
		return start.lerp(finish, t) if t != INF else Vector2.INF
	var nearest := Vector2.INF
	var min_distance := INF
	for part in defender.hurtbox_parts():
		var box: Rect2 = part.rect.grow(4.0)
		var volume := AABB(Vector3(box.position.x, box.position.y, -1.0), Vector3(box.size.x, box.size.y, 2.0))
		var hit = volume.intersects_segment(Vector3(start.x,start.y,0.0), Vector3(finish.x,finish.y,0.0))
		if hit != null:
			var point := Vector2(hit.x,hit.y)
			var distance := start.distance_squared_to(point)
			if distance < min_distance:
				min_distance = distance
				nearest = point
	return nearest


func reflect_beam(attacker: Fighter, defender: Fighter, atk: Dictionary, start: Vector2, at: Vector2) -> void:
	_on_reflect(attacker, defender, atk, at)
	var reflected := _reflected_attack(atk, defender)
	var delay := int(defender.data.slots.escudo.get("reflect_delay_ticks", 0))
	var angled := float(defender.data.slots.escudo.get("reflect_angle_degrees", 0.0)) > 0.0
	var finish := start
	if angled:
		var direction := (start - at).normalized()
		if direction.length_squared() < 0.01:
			direction = Vector2(defender.facing, 0.0)
		finish = at + _reflection_direction(defender, direction) * (attacker.heat_max_range() if attacker.form_character_id() == "superman" and attacker._using_heat() else 1500.0)
	if delay > 0:
		# Absorbe el impacto ahora y conserva una instantánea del rayo.
		# Impacta al devolverlo, no al detectar la guardia.
		if pending_reflected_beams.size() >= 32:
			pending_reflected_beams.pop_front()
		pending_reflected_beams.append({"attacker":attacker, "defender":defender, "atk":reflected,
			"start":finish, "at":at, "source_pos":attacker.pos, "ready_tick":tick_count + delay, "angled":angled})
		return
	_return_reflected_beam(attacker, defender, reflected, finish, at, angled)


func _return_reflected_beam(attacker: Fighter, defender: Fighter, reflected: Dictionary, start: Vector2, at: Vector2, angled: bool = false) -> void:
	if attacker.state == Fighter.S.KO or defender.state == Fighter.S.KO or phase != "fight":
		return
	if reflected_beams.size() >= 12:
		reflected_beams.pop_front()
	var beam_fx := {"start":at, "finish":start, "color":reflected.color, "life":10, "max":10}
	if reflected.get("beam_config", {}).get("visual_style", "energy") == "ice":
		beam_fx["visual_style"] = "ice"
		beam_fx["width"] = float(reflected.beam_config.thickness)
	reflected_beams.append(beam_fx)
	var dir := 1 if attacker.pos.x >= defender.pos.x else -1
	if angled:
		# El rayo desviado puede fallar: mismo chequeo geométrico que el
		# rayo original, sin daño directo si la línea no toca al oponente.
		var contact := false
		var padding := float(reflected.beam_config.thickness) * 0.25 if reflected.has("beam_config") else 4.0
		for part in attacker.hurtbox_parts():
			var box: Rect2 = part.rect.grow(padding)
			var volume := AABB(Vector3(box.position.x,box.position.y,-1.0),Vector3(box.size.x,box.size.y,2.0))
			if volume.intersects_segment(Vector3(at.x,at.y,0.0),Vector3(start.x,start.y,0.0)) != null:
				contact = true
				break
		if not contact:
			return
		dir = 1 if start.x >= at.x else -1
	_apply_hit(defender, attacker, reflected, dir, false)


func _tick_pending_reflected_beams() -> void:
	for bounce in pending_reflected_beams.duplicate():
		var defender: Fighter = bounce.defender
		var attacker: Fighter = bounce.attacker
		if not is_instance_valid(defender) or not is_instance_valid(attacker) or defender.state == Fighter.S.KO or attacker.state == Fighter.S.KO or phase != "fight":
			pending_reflected_beams.erase(bounce)
			continue
		if freeze_t > 0 and freezer != defender:
			bounce.ready_tick += 1
			continue
		if tick_count < int(bounce.ready_tick):
			continue
		pending_reflected_beams.erase(bounce)
		if bounce.has("summon"):
			var summon: Dictionary = bounce.summon
			var return_end: Vector2 = bounce.start if bounce.get("angled", false) else bounce.start + summon.pos - bounce.source_pos
			_return_reflected_summon_ray(summon, bounce.atk, return_end, bounce.at)
			continue
		var angled := bool(bounce.get("angled", false))
		var finish: Vector2 = bounce.start if angled else bounce.start + attacker.pos - bounce.source_pos
		_return_reflected_beam(attacker, defender, bounce.atk, finish, bounce.at, angled)


## Aplica un impacto. Devuelve "hit", "block", "parry", "immune" o "skip".
## Opt-in script_meter. A successful guard stores energy independently of the ultimate.
func _store_guard_energy(who: Fighter, move: Dictionary, point: Vector2) -> void:
	var m: Dictionary = who.data.get("script_meter", {})
	if who.runner == null or m.get("energy_guard_slot", "") == "":
		return
	var absorbed := 0.0
	for part in move.get("damage", []):
		if part.type in ["energy", "electric", "fire", "magic", "holy", "dark", "anti_magic", "psychic", "sonic"] or move.has("beam_config"):
			absorbed += maxf(0.0, float(part.amount))
	if absorbed <= 0.0:
		return
	var prev := float(who.runner.vars.get(m.variable, 0.0))
	if prev >= m.maximum:
		return
	var total := minf(m.maximum, prev + clampf(absorbed * 0.5, 1.0, 40.0))
	who.runner.vars[m.variable] = total
	if total >= m.maximum:
		emit_shockwave(point, m.color, 116, 16, 7)
		add_spark(point, m.color, 1.3, str(m.label) + " 100%")

## Consume only on a confirmed melee impact. Never mutate a shared attack dictionary.
func _release_guard_energy(who: Fighter, move: Dictionary, point: Vector2) -> float:
	var m: Dictionary = who.data.get("script_meter", {})
	if who.runner == null or m.get("energy_guard_slot", "") == "" or move.get("slot", "") != m.energy_guard_slot or move.get("kind", "") != "melee":
		return 0.0
	var ratio := clampf(float(who.runner.vars.get(m.variable, 0.0)) / m.maximum, 0.0, 1.0)
	if ratio > 0.0:
		who.runner.vars[m.variable] = 0.0
	if ratio >= 1.0:
		emit_shockwave(point, Color.WHITE, 155.0, 13, 17.0)
		emit_shockwave(point, m.color, 340.0, 26, 14.0)
		add_spark(point, m.color, 2.8, "¡DESCARGA!")
		shake = maxf(shake, 16.0)
	return ratio


func _apply_hit(att: Fighter, def: Fighter, atk: Dictionary, dir: int, from_body: bool, source: Fighter = null) -> String:
	if def.state == Fighter.S.KO or def.invuln > 0:
		return "skip"
	if def.round_protection > 0 or def.phase_protection > 0 or def.has_absolute_immunity():
		add_spark(Vector2(def.pos.x, def.pos.y - def.data.h * 0.6), Color.WHITE, 0.7, "INMUNE")
		if AITraining != null and att != null:
			AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), 0.0, "immune")
		if from_body:
			att.atk_connected = true
			att.atk_hits += 1
			att.atk_last_hit = att.atk_frame
		return "immune"
	var power := hex_power(source if source != null else att)
	var guard: Dictionary = def.data.slots.escudo
	var hit_pos := Vector2(def.pos.x, def.pos.y - def.data.h * 0.6)
	# La penetración no anula invulnerabilidad ni resistencias.
	var bypass := bool(atk.get("ignore_guard", false))
	var blocking := not bypass and def.state == Fighter.S.GUARD and not def.status.has("seal") and def.facing == -dir

	var resistance := def.rival_damage_factor(att)
	var serious: bool = atk.get("ultimate_special", "") == "serious_punch"
	if serious and def.guard_meter <= 0.0:
		blocking = false
	# El golpe serio rompe una guardia realmente activa, incluso en parry.
	# La vida queda intacta; no se combina con el chip ni con daño porcentual.
	if serious and blocking:
		def.guard_meter = maxf(0.0, def.guard_meter * (1.0 - resistance))
		var broken := def.guard_meter <= 0.0
		if broken:
			def.guard_break_t = 42
			def.start_hit(55, Vector2(dir * 7.0, -3.0))
		elif not def.guard_anchored():
			def.vel.x = dir * 3.5
		if AITraining != null and att != null:
			AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), 0.0, "block")
		if from_body:
			att.atk_connected = true
			att.atk_hits += 1
			att.atk_last_hit = att.atk_frame
		_impact_pause(2, true)
		shake = maxf(shake, 16.0)
		add_spark(hit_pos, Color("#ff5a5a"), 1.8, "¡GUARDIA ROTA!" if broken else "BLOQUEO")
		emit_shockwave(hit_pos, Color.WHITE, 300.0, 24, 9)
		play_sound(def, "guard_break" if broken else "block")
		fire(def, "block", {})
		return "block"
	if blocking:
		_store_guard_energy(def, atk, hit_pos)
		if def.guard_frames <= guard.parry_window:
			def.gain_energy(12.0)
			if from_body:
				att.atk_connected = true
				att.start_hit(40, Vector2(-dir * 4.0, -2.0))
			def.flash = 4
			_impact_pause(2, true)
			add_spark(hit_pos, Color.WHITE, 1.6, "¡PARRY!")
			if AITraining != null and att != null:
				AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), 0.0, "parry")
				var parry_defender_is_cpu := (brain != null and def == f2) or (brain1 != null and def == f1)
				if parry_defender_is_cpu:
					AITraining.observe_defense(def, att, "parry")
			play_sound(def, "parry")
			fire(def, "parry", {})
			return "parry"
		if inside_hex(def):
			guard = guard.duplicate(true)
			guard.mitigation *= 0.5
			for key in guard.get("by", {}):
				guard.by[key] *= 0.5
		var dmg_b := Combat.compute_damage(atk.damage, def.data.resist, def.data.immune, guard, true) * power
		def.guard_meter -= (dmg_b * 0.6 + 4.0) * resistance
		if AITraining != null and att != null:
			AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), dmg_b * 0.08 * resistance, "block")
			var block_defender_is_cpu := (brain != null and def == f2) or (brain1 != null and def == f1)
			if block_defender_is_cpu:
				AITraining.observe_defense(def, att, "block")
		def.health = maxf(1.0, def.health - dmg_b * 0.08 * resistance)
		if not def.guard_anchored():
			def.vel.x = dir * 3.5
		_impact_pause(1)
		add_spark(hit_pos, guard.color, 0.8, "BLOQUEO")
		play_sound(def, "block")
		fire(def, "block", {})
		if from_body:
			att.atk_connected = true
			att.atk_hits += 1
			att.atk_last_hit = att.atk_frame
		if def.guard_meter <= 0.0:
			def.guard_meter = 0.0
			def.guard_break_t = 42
			def.start_hit(55, Vector2(dir * 5.0, -4.0))
			add_spark(hit_pos, Color("#ff5a5a"), 1.4, "¡GUARDIA ROTA!")
			play_sound(def, "guard_break")
		return "block"

	if not bypass and def.is_countering():
		def.trigger_counter()
		_impact_pause(2, true)
		shake = maxf(shake, 8.0)
		add_spark(hit_pos, Color("#ffd166"), 1.7, "¡CONTRAATAQUE!")
		play_sound(def, "parry")
		fire(def, "parry", {})
		if from_body:
			att.atk_connected = true
			att.start_hit(26, Vector2(-dir * 4.0, -2.0))
		return "parry"

	var raw := def.health * 0.5 if serious else Combat.compute_damage(atk.damage, def.data.resist, def.data.immune, {}, false)
	if def.training_dummy:
		if from_body and raw > 0.01:
			_release_guard_energy(att, atk, hit_pos)
		def.health = def.max_health
		def.state = Fighter.S.IDLE
		def.vel = Vector2.ZERO
		def.pos = def.training_anchor
		def.sync_node()
		if from_body:
			att.atk_connected = true
			att.atk_hits += 1
			att.atk_last_hit = att.atk_frame
		att.gain_energy(float(atk.get("gain", 0.0)))
		att.combo_display += 1
		att.combo_t = 90
		add_spark(hit_pos, atk.color, 0.9, "PRUEBA")
		_try_absorb(att, def, atk, from_body)
		return "hit"
	if raw <= 0.01 and not serious:
		add_spark(hit_pos, Color("#aaaaaa"), 0.7, "INMUNE")
		if AITraining != null and att != null:
			AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), 0.0, "immune")
		if from_body:
			att.atk_connected = true
			att.atk_hits += 1
			att.atk_last_hit = att.atk_frame
		return "immune"

	# Un agarre que ignora escudo puede dañar al anclado, pero no llevárselo.
	if from_body and atk.has("arc_slam") and not def.motion_locked():
		if att.attack != atk or att.state != Fighter.S.ATTACK:
			return "skip"
		att.begin_arc_slam()
		return "grab"
	if from_body and att.form_character_id() == "superman" and str(atk.get("id", "")) == "sky_slam" and not def.motion_locked():
		att.begin_lift()
		return "grab"

	var charge := _release_guard_energy(att, atk, hit_pos) if from_body and not serious else 0.0
	raw *= 1.0 + charge
	def.combo_taken += 1
	var combo_scale := maxf(0.35, 1.0 - 0.12 * (def.combo_taken - 1))
	# Legacy Void compensated combo scaling with scripted might thresholds.
	# Keep the intended double damage only while the field dominates.
	if domain_effect(att, "muryo") > 0.0:
		combo_scale = 1.0
	var dmg := raw * combo_scale * power * att.out_mult() * def.in_mult()
	if serious:
		dmg = raw # exactamente la mitad de la vida actual al contacto, no del máximo
	elif from_body and att.counter_riposte:
		dmg *= att.counter_mult_active
	dmg *= resistance
	if AITraining != null and att != null:
		AITraining.observe_attack(att, def, str(atk.get("slot", att.slot_in_use)), dmg, "hit")
	def.health = maxf(0.0, def.health - dmg)
	var kb: Vector2 = atk.knockback
	if charge >= 1.0:
		kb.x = maxf(kb.x, 29.0)
		kb.y = minf(kb.y, -12.0)
	# Resistencia de peso opt-in, solo al impulso horizontal de contactos
	# normales. Agarres, elevación, poderes especiales y guiones conservan
	# sus trayectorias; no se reduce daño, aturdimiento ni componente vertical.
	if not atk.has("arc_slam") and not atk.get("telekinesis", false) and not atk.has("ultimate_special") and not (att.form_character_id() == "superman" and str(atk.get("id", "")) == "sky_slam"):
		kb.x *= 1.0 - float(def.data.get("knockback_resist", 0.0))
	var stun := maxi(8, int(atk.hitstun) - 2 * (def.combo_taken - 1))
	def.start_hit(stun, Vector2(kb.x * dir, kb.y))
	if atk.get("telekinesis", false) and def.health > 0 and def.state == Fighter.S.HIT:
		def.lift_ticks = Fighter.LIFT_TIME
		def.stun = maxi(def.stun, Fighter.LIFT_TIME + 14)
		def.flying = false
		def.lift_velocity = def.vel
		def.vel = Vector2.ZERO
	for e in atk.effects:
		def.add_status(e.type, e.duration, e.strength, att)
	def.gain_energy(dmg * 0.06)
	if atk.get("ultimate_special", "") == "soul_drain":
		var stolen := minf(def.energy, 10.0)
		def.energy -= stolen
		att.gain_energy(stolen)
		att.health = minf(att.max_health, att.health + dmg * 0.7)
	att.gain_energy(float(atk.gain))
	att.combo_display = def.combo_taken
	att.combo_t = 90
	if from_body:
		att.atk_connected = true
		att.atk_hits += 1
		att.atk_last_hit = att.atk_frame
	def.flash = 5
	# Respetar hitstop=0 incluso con daño alto. Un golpe normal dura un tick.
	_impact_pause(mini(int(atk.hitstop), 2 if dmg >= 100.0 else 1))
	shake = maxf(shake, clampf(dmg / 10.0, 2.0, 16.0))
	if serious:
		emit_shockwave(hit_pos, Color.WHITE, 330.0, 22, 9)
	var c: Color = atk.color
	if c == Color.WHITE and atk.damage.size() > 0:
		c = Color("#ffd166")
	add_spark(hit_pos, c, 0.9 + dmg / 250.0, "%d" % int(round(dmg)))
	var hit_ev := ("ataque_2" if atk.get("_random_copy", false) else str(atk.get("slot", ""))) + "_hit"
	play_sound(att, hit_ev if _event_sounds(att, hit_ev).has(hit_ev) else "hit")
	play_sound(def, "hurt")
	att.borrowed_hit(atk, def.combo_taken)
	_try_absorb(att, def, atk, from_body)
	fire(att, "hit", {"combo": def.combo_taken, "attack_id": str(atk.get("id", ""))})
	fire(def, "hurt", {"combo": def.combo_taken, "attack_id": str(atk.get("id", ""))})
	if def.health <= 0.0:
		def.ko(dir)
	return "hit"


## Solo un impacto corporal real y no bloqueado puede conceder la copia.
func _try_absorb(att: Fighter, def: Fighter, atk: Dictionary, from_body: bool) -> void:
	if from_body and att != null and att.opp == def and atk.has("copy_on_hit"):
		att.copy_random_from(def, str(atk.get("slot", "")), atk.copy_on_hit)


# ================================================================ scripts de mods y depuración

func log_line(s: String) -> void:
	debug_log.append("[%d] %s" % [tick_count, s])
	if debug_log.size() > 16:
		debug_log.pop_front()


func fire(f, event: String, ctx: Dictionary) -> void:
	if is_instance_valid(tutorial_director):
		tutorial_director.combat_event(f,event)
	if f != null and f.runner != null:
		f.runner.fire(event, ctx)


## Daño directo (scripts de mods): respeta resistencias, inmunidades y los estados might/armor.
func damage_direct(att, def: Fighter, dmg_list: Array, effects: Array, show: bool) -> float:
	if def == null or def.state == Fighter.S.KO or def.round_protection > 0 or def.phase_protection > 0 or def.revive_grace > 0 or def.has_absolute_immunity():
		return 0.0
	var mult: float = hex_power(att) * att.out_mult() if att != null else 1.0
	var dmg := Combat.compute_damage(dmg_list, def.data.resist, def.data.immune, {}, false) * mult * def.in_mult() * def.rival_damage_factor(att)
	if dmg > 0.0:
		def.health = maxf(0.0, def.health - dmg)
		if show:
			add_spark(Vector2(def.pos.x, def.pos.y - def.data.h), Color("#ffb347"), 0.4, "%d" % int(round(dmg)))
		if def.health <= 0.0:
			def.ko(-def.facing)
	for e in effects:
		def.add_status(e.type, e.duration, e.strength, att)
	return dmg


## Huella del estado de la simulación: mismas entradas y semilla => mismo valor.
func state_hash() -> int:
	var s := "%d|" % tick_count
	for f in [f1, f2]:
		s += "%.2f,%.2f,%.1f,%.1f,%d,%s;" % [f.pos.x, f.pos.y, f.health, f.energy, f.state, f.phase_id]
	s += "E%d,P%d,W%d%d,F%d" % [entities.size(), projectiles.size(), wins[0], wins[1], freeze_t]
	for fighter in [f1, f2]:
		if fighter.has_saitama_comeback():
			s += "S%d:%.4f" % [fighter.index, fighter.saitama_growth.comeback_budget]
	if _saitama_comeback_pending.has(true):
		s += "P%s" % str(_saitama_comeback_pending)
	if not beam_clash.is_empty():
		s += "C%d,%.2f,%.2f" % [beam_clash.ticks, beam_clash.point.x, beam_clash.point.y]
	for e in entities:
		if e.spec.get("domain", false):
			s += "D%d:%d:%d:%.2f:%.2f:%.2f:%.2f;" % [e.owner.index, e.domain_cast_tick, e.life, e.pos.x, e.pos.y, e.w, e.h]
	return s.hash()


## Reproduce un evento de sonido del personaje (solo presentación; no afecta a la simulación).
# Conserva el nombre del evento para respetar los canales de voz y efectos.
func _event_sounds(who: Fighter, event: String, variant: String = "") -> Dictionary:
	# La variante elegida aporta el clip; el evento canónico conserva
	# el canal y el ciclo de vida de audio del ataque.
	if CharDB.ATTACK_VARIANT_KEYS.has(variant) and CharDB.ATTACK_SLOTS.has(event):
		for variant_key in [who.phase_id + "/" + variant, variant]:
			if who.sounds.has(variant_key) and not who.sounds[variant_key].is_empty():
				return {event: who.sounds[variant_key]}
	var key := who.phase_id + "/" + event
	if who.sounds.has(key):
		var override := {}
		override[event] = who.sounds[key]
		return override
	return who.sounds


func play_sound(who: Fighter, event: String, variant: String = "") -> void:
	# Proyectiles, invocaciones o callbacks tardíos no deben reactivar la
	# voz de combate de un luchador KO. El diálogo de derrota se encola
	# separadamente en _prepare_result_audio.
	if sfx != null and who != null and who.state != Fighter.S.KO and phase not in ["round_end", "victory", "match_end"]:
		sfx.play(_event_sounds(who, event, variant), event, 1.0, who.get_instance_id(), event == "phase_change" and who.state == Fighter.S.ATTACK)


func dot_damage(def: Fighter, amount: float, kind: String, rival_origin: bool = false) -> void:
	if def.state == Fighter.S.KO or def.round_protection > 0 or def.phase_protection > 0 or def.revive_grace > 0 or def.has_absolute_immunity():
		return
	var t := "physical"
	if kind == "burn":
		t = "fire"
	elif kind == "poison":
		t = "poison"
	var resistance := 0.55 if rival_origin and def.has_saitama_comeback() else 1.0
	var dmg := Combat.compute_damage([{"type": t, "amount": amount}], def.data.resist, def.data.immune, {}, false) * def.in_mult() * resistance
	if dmg > 0.0:
		def.health = maxf(0.0, def.health - dmg)
		add_spark(Vector2(def.pos.x, def.pos.y - def.data.h), Color("#ff8a3d") if kind == "burn" else Color("#7bd957"), 0.4, "%d" % int(round(dmg)))
		if def.health <= 0.0 and def.state != Fighter.S.KO:
			def.ko(-def.facing)


# ================================================================ proyectiles y chispas

func _append_projectile(projectile: Dictionary, spec: Dictionary = {}) -> bool:
	var owner = projectile.get("owner", null)
	if owner == null:
		return false
	var owner_count := 0
	var oldest_owner_index := -1
	for i in range(projectiles.size()):
		if projectiles[i].get("owner", null) == owner:
			owner_count += 1
			if oldest_owner_index < 0:
				oldest_owner_index = i
	if owner_count >= MAX_PROJECTILES_PER_OWNER and oldest_owner_index >= 0:
		projectiles.remove_at(oldest_owner_index)
	elif projectiles.size() >= MAX_PROJECTILES:
		projectiles.pop_front()
	if projectiles.size() >= MAX_PROJECTILES:
		return false
	if spec.has("growth_ticks") and spec.has("growth_start"):
		projectile["growth_ticks"] = int(spec.growth_ticks)
		projectile["growth_start"] = float(spec.growth_start)
		projectile["growth_age"] = 0
		projectile["growth_full_size"] = Vector2(projectile.w, projectile.h)
		var initial: Vector2 = projectile.growth_full_size * projectile.growth_start
		projectile.w = initial.x
		projectile.h = initial.y
	projectiles.append(projectile)
	return true


## Poderes de definitiva declarativos, de alcance y duración acotados.
func release_ultimate_special(who: Fighter, a: Dictionary) -> void:
	if phase != "fight" or who == null or who.opp == null or who.opp.state == Fighter.S.KO:
		return
	var rival: Fighter = who.opp
	if ultimate_fields.size() >= 16:
		ultimate_fields.pop_front()
	var center := who.pos - Vector2(0, who.data.h * 0.55)
	match str(a.get("ultimate_special", "")):
		"chronoprison":
			if rival.phase_protection > 0 or rival.revive_grace > 0 or rival.has_absolute_immunity():
				return
			start_timestop(who, 240)
			if freezer == who and freeze_t > 0:
				chrono_prison = true
				rival.invuln = 0
				rival.start_hit(2, Vector2.ZERO)
				rival.vel = Vector2.ZERO
				who.atk_connected = true
				emit_shockwave(rival.pos - Vector2(0, rival.data.h * 0.5), Color("#65ff84"), 220, 40, 8)
		"meteor_rain":
			ultimate_fields.append({
				"kind":"meteor", "owner":who, "atk":a, "age":0, "life":METEOR_FIELD_TICKS,
				"center":Vector2((Game.STAGE_LEFT + Game.STAGE_RIGHT) * 0.5, 84), "done":false,
				"width":maxf(160.0, Game.STAGE_RIGHT - Game.STAGE_LEFT), "launched":0,
				"contact":{"last_tick":-1000000}
			})
		"planetary_blast":
			ultimate_fields.append({"kind":"blast", "owner":who, "atk":a, "age":0, "life":32, "center":center, "done":false})
			emit_shockwave(center, a.color, 560, 32, 20)
			shake = maxf(shake, 19.0)
		"illusions":
			spawn_entity(who, a)
		"soul_drain":
			if rival.round_protection > 0 or rival.phase_protection > 0 or rival.revive_grace > 0 or rival.has_absolute_immunity():
				return
			spawn_entity(who, a)
			rival.start_hit(120, Vector2.ZERO)
			rival.vel = Vector2.ZERO
		"mental_betrayal":
			if rival.round_protection > 0 or rival.phase_protection > 0 or rival.revive_grace > 0 or rival.has_absolute_immunity():
				return
			if rival.add_status("seal", 180, 1.0, who):
				rival.guard_meter *= 1.0 - rival.rival_damage_factor(who)
				if rival.guard_meter <= 0.0:
					rival.guard_break_t = 180
				rival.start_hit(28, Vector2.ZERO)
				damage_direct(who, rival, a.damage, [], true)
				who.atk_connected = true
				ultimate_fields.append({"kind":"mind", "owner":who, "atk":a, "age":0, "life":180, "center":rival.pos, "done":true})
		"snap":
			# La variante excepcional termina el asalto y no ejecuta resurrecciones.
			# El muñeco de práctica conserva su modo de vida infinita.
			snap_flash = 24
			if rival.training_dummy:
				return
			if rival.has_absolute_immunity():
				add_spark(rival.pos - Vector2(0, rival.data.h * 0.6), Color.WHITE, 1.0, "INMUNE")
				return
			var resistance := rival.rival_damage_factor(who)
			if resistance < 1.0:
				# Una derrota previa permite soportar incluso este poder;
				# el daño equivalente a la vida actual recibe la misma reducción.
				var loss := rival.health * resistance
				rival.health -= loss
				rival.start_hit(28, Vector2.ZERO)
				add_spark(rival.hurtbox().get_center(), Color.WHITE, 1.0, "%d" % int(round(loss)))
				who.atk_connected = true
				return
			snap_defeated = rival.index
			rival.revive_used = true
			rival.health = 0.0
			rival.ko(-rival.facing)
			rival.health = 0.0
			who.atk_connected = true


func _tick_ultimate_fields() -> void:
	for field in ultimate_fields.duplicate():
		var owner: Fighter = field.owner
		if not is_instance_valid(owner) or owner.opp == null or phase != "fight":
			ultimate_fields.erase(field)
			continue
		if freeze_t > 0 and owner != freezer:
			continue
		field.age += 1
		field.life -= 1
		var atk: Dictionary = field.atk
		var rival: Fighter = owner.opp
		if field.kind == "meteor" and field.age <= (METEOR_WAVES - 1) * METEOR_INTERVAL + 1 and field.age % METEOR_INTERVAL == 1:
			_launch_meteor_wave(field)
		elif field.kind == "blast":
			var radius := 560.0 * float(field.age) / 32.0
			for i in range(projectiles.size() - 1, -1, -1):
				var projectile: Dictionary = projectiles[i]
				if projectile.owner == rival and projectile.pos.distance_to(field.center) <= radius:
					projectiles.remove_at(i)
			if not field.done and rival.hurtbox().get_center().distance_to(field.center) <= radius:
				var strike := atk.duplicate(true)
				strike.damage = [{"type":"energy", "amount":maxf(float(atk.damage[0].amount), rival.max_health * 0.34 + float(atk.get("blast_bonus", 0.0)))}]
				var direction := 1 if rival.pos.x >= owner.pos.x else -1
				var hit_result := _apply_hit(owner, rival, strike, direction, false)
				field.done = hit_result != "skip"
				owner.atk_connected = field.done
		if field.life <= 0:
			ultimate_fields.erase(field)


## Salvas simultáneas estratificadas sobre todo el ancho jugable. La
## posición dentro de cada columna y velocidad varían con la semilla.
func _launch_meteor_wave(field: Dictionary) -> void:
	var owner: Fighter = field.owner
	var atk: Dictionary = field.atk
	var p: Dictionary = atk.projectile
	var width: float = field.width
	var left: float = field.center.x - width * 0.5
	var lane := width / float(METEOR_COLUMNS)
	var animation = atk.get("_copy_projectile_anim", owner.skin.get("projectiles", {}).get(str(atk.get("visual_key", "ulti")), null))
	for column in range(METEOR_COLUMNS):
		var x := clampf(left + (float(column) + 0.5) * lane + rng.randf_range(-0.36, 0.36) * lane, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		var speed := clampf(float(p.speed) * rng.randf_range(0.82, 1.20), 12.0, 24.0)
		var velocity := Vector2(rng.randf_range(-1.9, 1.9), speed)
		var scale_factor := rng.randf_range(0.82, 1.16)
		var position := Vector2(x, field.center.y + rng.randf_range(-34.0, 31.0))
		var life := maxi(int(p.lifetime), 82)
		if _append_projectile({
			"owner":owner, "atk":atk, "pos":position, "vel":velocity, "speed":velocity.length(), "life":life,
			"w":p.w * scale_factor, "h":p.h * scale_factor, "dir":owner.facing, "color":p.color,
			"pierce":false, "hit":false, "ents":{}, "uninterceptable":true, "meteor":true,
			"storm_contact":field.contact, "meteor_scale":scale_factor, "meteor_seed":field.launched,
			"anim":animation, "anim_t":rng.randi_range(0, 17), "max_life":life
		}):
			field.launched += 1


## Impacto visual de roca también cuando no alcanza a ningún luchador.
func _meteor_impact(at: Vector2, projectile: Dictionary, on_floor: bool) -> void:
	if meteor_impacts.size() >= MAX_METEOR_IMPACTS:
		meteor_impacts.pop_front()
	var scale_factor := float(projectile.get("meteor_scale", 1.0))
	meteor_impacts.append({
		"pos":at, "floor":on_floor, "scale":scale_factor, "seed":int(projectile.get("meteor_seed", 0)),
		"life":22, "max":22
	})
	if not on_floor:
		shake = maxf(shake, 4.0)
		emit_particles(at, Color("#ffbb65"), 5, 13, 4.0)


func _meteor_ground(p: Dictionary) -> Vector2:
	var at: Vector2 = p.pos
	var ground := ground_point(at.x, at.y)
	# No hacer estallar rocas en huecos o fuera de un escenario con precipicios.
	if bool(stage.get("custom_ground", false)) and absf(ground.x - at.x) > 1.0:
		return Vector2.INF
	if bool(stage.get("pit_edges", false)) and (at.x < Game.STAGE_LEFT or at.x > Game.STAGE_RIGHT):
		return Vector2.INF
	if at.y + float(p.h) * 0.5 >= ground.y:
		return Vector2(at.x, ground.y)
	return Vector2.INF


func spawn_projectile(who: Fighter, atk: Dictionary) -> void:
	if who == null or not atk.has("projectile"):
		return
	var p: Dictionary = atk.projectile
	var count := int(p.get("burst_count", 1))
	var spread := deg_to_rad(float(p.get("spread_degrees", 0.0)))
	var spawn_x: float = p.spawn_x
	if not who.npc_focus.is_empty() and who.attack_aim.length() <= 0.2:
		var dx: float = who.npc_focus.pos.x - who.pos.x
		if absf(dx) > 1.0:
			who.facing = int(signf(dx))
		# A corta distancia, no crear el disparo al otro lado del objetivo.
		spawn_x = minf(spawn_x, maxf(0, absf(dx) - p.speed))
	var base_vel := _projectile_velocity(who, p)
	var tracking := int(p.get("homing_ticks", 0))
	var life := tracking if tracking > 0 else int(p.lifetime)
	var gap := float(p.get("barrel_gap", 0.0))
	for i in range(count):
		var offset := 0.0 if count <= 1 else (float(i) / float(count - 1) - 0.5) * spread
		var velocity := base_vel.rotated(offset)
		var direction := int(signf(velocity.x)) if absf(velocity.x) > 0.2 else who.facing
		var dy := clampf((i - (count - 1) * 0.5) * gap, -90.0, 90.0)
		_append_projectile({
			"homing": tracking > 0, "align_velocity": p.get("align_velocity", false),
			"owner": who, "atk": atk,
			"pos": Vector2(who.pos.x + who.facing * spawn_x, who.pos.y + p.spawn_y + dy),
			"vel": velocity, "speed": velocity.length(),
			"life": life, "w": p.w, "h": p.h, "dir": direction,
			"color": p.color, "pierce": p.pierce,
			"clashable": p.get("clashable", null),
			"steerable": bool(p.get("steerable", false)),
			"turn_rate": float(p.get("turn_rate", 0.08)),
			"hit": false, "ents": {},
			"anim": atk.get("_copy_projectile_anim", who.skin.get("projectiles", {}).get(str(atk.get("visual_key", atk.get("slot", ""))), who.skin.get("projectiles", {}).get(str(atk.get("slot", "")), null))),
			"anim_t": 0, "max_life": life,
		}, p)


func _projectile_velocity(who: Fighter, spec: Dictionary) -> Vector2:
	var speed := float(spec.speed)
	if who.attack_aim.length() > 0.2:
		return who.attack_aim.normalized() * speed
	if not who.npc_focus.is_empty():
		var dx: float = absf(who.npc_focus.pos.x - who.pos.x)
		var offset := minf(spec.spawn_x, maxf(0, dx - speed))
		var origin := who.pos + Vector2(who.facing * offset, spec.spawn_y)
		var delta := entity_rect(who.npc_focus).get_center() - origin
		if delta.length_squared() > 0.01:
			return delta.normalized() * speed
	var assisted := _assisted_aim(who, spec)
	if assisted != Vector2.ZERO:
		return assisted * speed
	return Vector2(who.facing * speed, float(spec.vy))


## Ayuda de puntería sin apuntar: si un tiro recto pasaría por arriba o por
## debajo del rival que se tiene delante, sale inclinado hacia él. No corrige
## ángulos muy abiertos, disparos parabólicos ni los que ya persiguen.
const AIM_ASSIST_LIMIT := deg_to_rad(40.0)

func _assisted_aim(who: Fighter, spec: Dictionary) -> Vector2:
	var foe: Fighter = who.opp
	if not Game.aim_assist or foe == null or foe.state == Fighter.S.KO or float(spec.vy) != 0.0 or int(spec.get("homing_ticks", 0)) > 0:
		return Vector2.ZERO
	var origin := who.pos + Vector2(who.facing * float(spec.spawn_x), float(spec.spawn_y))
	var box := foe.hurtbox()
	var delta := box.get_center() - origin
	if delta.x * who.facing <= 0.0 or (origin.y >= box.position.y and origin.y <= box.end.y):
		return Vector2.ZERO
	if absf(atan2(delta.y, absf(delta.x))) > AIM_ASSIST_LIMIT:
		return Vector2.ZERO
	return delta.normalized()


## Predicción pura del siguiente desplazamiento; también la usa el camino
## normal, para que la intersección vea exactamente el movimiento de ese tick.
func _projectile_next_motion(p: Dictionary) -> Vector3:
	var velocity: Vector2 = p.vel
	var direction := int(p.dir)
	if bool(p.get("homing", false)) and p.owner.opp != null:
		var target: Vector2 = p.owner.opp.hurtbox().get_center()
		if not p.owner.npc_focus.is_empty():
			target = entity_rect(p.owner.npc_focus).get_center()
		var delta_v: Vector2 = target - p.pos
		if delta_v.length_squared() > 0.01:
			var limit := float(p.turn_rate)
			velocity = velocity.rotated(clampf(velocity.angle_to(delta_v), -limit, limit))
			if absf(velocity.x) > 0.01:
				direction = int(signf(velocity.x))
	elif bool(p.get("steerable", false)) and p.owner.state == Fighter.S.ATTACK and p.owner.slot_in_use == "ulti" and p.owner.aim_input.length() > 0.2:
		var current_dir: Vector2 = velocity.normalized()
		var target_dir: Vector2 = p.owner.aim_input.normalized()
		var angle_delta := current_dir.angle_to(target_dir)
		var turn := clampf(angle_delta, -float(p.get("turn_rate", 0.08)), float(p.get("turn_rate", 0.08)))
		velocity = current_dir.rotated(turn) * float(p.get("speed", velocity.length()))
		direction = int(signf(velocity.x)) if absf(velocity.x) > 0.2 else p.owner.facing
	return Vector3(velocity.x, velocity.y, direction)


func _projectile_can_clash(p: Dictionary) -> bool:
	var owner = p.get("owner")
	if (owner != f1 and owner != f2) or p.get("meteor", false) or p.get("uninterceptable", false) or p.get("hit", false):
		return false
	if int(p.life) <= 1 or int(p.get("reflect_hold", 0)) > 1:
		return false
	# Los paquetes existentes no necesitan recompilarse: se reconocen los
	# poderes de energía, magia y elementos. Una bola ficticia de otro tipo
	# puede declarar clashable:true; un disparo que no deba chocar, false.
	if p.get("clashable") is bool:
		return p.clashable
	for component in p.atk.get("damage", []):
		if str(component.type) in PROJECTILE_CLASH_TYPES and float(component.amount) > 0.0:
			return true
	return false


## Dos rectángulos en movimiento, intersección en el MISMO instante 0..1.
## El movimiento relativo evita atravesarse entre ticks y descarta trayectos
## que pasan por el mismo lugar pero en tiempos diferentes.
## The same dimensions drive drawing, movement, and contact. Prediction is
## pure; reflection mutates ownership but deliberately never resets growth.
func _projectile_next_size(p: Dictionary) -> Vector2:
	if not p.has("growth_ticks"):
		return Vector2(p.w, p.h)
	var progress := minf(1.0, float(int(p.growth_age) + 1) / float(p.growth_ticks))
	var fraction := lerpf(float(p.growth_start), 1.0, progress)
	return p.growth_full_size * fraction


func _projectile_growth_path(p: Dictionary, start: Vector2, motion: Vector2) -> Dictionary:
	var size := Vector2(p.w, p.h)
	var next_size := _projectile_next_size(p)
	return {"pos":start, "motion":motion, "size":size, "end_size":next_size}


## Exact continuous AABB overlap for linearly expanding boxes in the same
## movement tick. Solve both sides of |gap+motion*t| <= half+growth*t.
func _expanding_rect_time(a: Dictionary, b: Dictionary) -> float:
	var gap: Vector2 = a.pos - b.pos
	var motion: Vector2 = a.motion - b.motion
	var half: Vector2 = (a.size + b.size) * 0.5
	var growth: Vector2 = (a.get("end_size", a.size) + b.get("end_size", b.size)) * 0.5 - half
	var entry := 0.0
	var exit := 1.0
	for axis in range(2):
		for sign_value in [-1.0, 1.0]:
			var slope: float = sign_value * motion[axis] - growth[axis]
			var distance: float = half[axis] - sign_value * gap[axis]
			if absf(slope) <= 0.000001:
				if distance < 0.0:
					return INF
			elif slope > 0.0:
				exit = minf(exit, distance / slope)
			else:
				entry = maxf(entry, distance / slope)
			if entry > exit:
				return INF
	return entry


func _projectile_rect_contact(path: Dictionary, rect: Rect2) -> float:
	if path.get("end_size", path.size) != path.size:
		return _expanding_rect_time(path, {"pos":rect.get_center(), "motion":Vector2.ZERO, "size":rect.size})
	var half: Vector2 = path.size * 0.5
	var expanded := rect.grow_individual(half.x, half.y, half.x, half.y)
	return 0.0 if expanded.has_point(path.pos) else _sweep_point(path.pos, path.motion, expanded).x


func _projectile_clash_time(a: Dictionary, b: Dictionary) -> float:
	if a.get("end_size", a.size) != a.size or b.get("end_size", b.size) != b.size:
		return _expanding_rect_time(a, b)
	var gap: Vector2 = a.pos - b.pos
	var motion: Vector2 = a.motion - b.motion
	var half: Vector2 = (a.size + b.size) * 0.5
	var entry := 0.0
	var exit := 1.0
	for axis in range(2):
		if absf(motion[axis]) <= 0.000001:
			if absf(gap[axis]) > half[axis]:
				return INF
		else:
			var t1: float = (-half[axis] - gap[axis]) / motion[axis]
			var t2: float = (half[axis] - gap[axis]) / motion[axis]
			entry = maxf(entry, minf(t1, t2))
			exit = minf(exit, maxf(t1, t2))
			if entry > exit:
				return INF
	return entry


func _projectile_clash_snapshot(p: Dictionary) -> Dictionary:
	var next := _projectile_next_motion(p)
	var motion := Vector2(next.x, next.y)
	var start: Vector2 = p.pos
	var end := start + motion
	if not bool(p.get("homing", false)) and (end.x <= -150.0 or end.x >= 1430.0):
		return {}
	var size := Vector2(p.w, p.h)
	var next_size := _projectile_next_size(p)
	var area := Rect2(start - size * 0.5, size).merge(Rect2(end - next_size * 0.5, next_size))
	return {"pos": start, "motion": motion, "size": size, "end_size": next_size, "area": area}


## Una barrera de la ruta gana si se toca antes (o a la vez) que el choque.
## El objetivo corporal o la invocación también tienen prioridad si ya fueron
## alcanzados. El camino de impactos normal no se toca si no hay choque.
func _projectile_path_precedes_clash(p: Dictionary, path: Dictionary, time: float) -> bool:
	var bypass := bool(p.atk.get("ignore_guard", false))
	for entity in entities:
		var solid := not bypass and _is_solid_block(entity)
		if not solid and (p.pierce or entity.owner == p.owner or not _targetable(entity) or entity.hp <= 0.0 or (bypass and entity.kind == "barrier")):
			continue
		if p.ents.has(entity.seq):
			continue
		var contact := _projectile_rect_contact(path, entity_rect(entity))
		if contact != INF and (contact <= time if solid else contact < time):
			return true
	var defender: Fighter = p.owner.opp
	if defender != null and defender.state != Fighter.S.KO and defender.invuln <= 0:
		for part in defender.hurtbox_parts():
			var contact := _projectile_rect_contact(path, part.rect)
			if contact < time:
				return true
	return false


func _projectile_clash_point(a: Dictionary, b: Dictionary, time: float) -> Vector2:
	var pa: Vector2 = a.pos + a.motion * time
	var pb: Vector2 = b.pos + b.motion * time
	# Centro de la zona de contacto real, incluso para bolas de tamaños distintos.
	var sa: Vector2 = a.size.lerp(a.get("end_size", a.size), time)
	var sb: Vector2 = b.size.lerp(b.get("end_size", b.size), time)
	return ((pa - sa * 0.5).max(pb - sb * 0.5) + (pa + sa * 0.5).min(pb + sb * 0.5)) * 0.5


## Broadphase por celdas: solo compara caminos de jugadores opuestos que ocupan
## celdas comunes. Orden cronológico y luego índice estable del proyectil.
## Se elimina cada par antes de la pasada normal, por lo que nunca puede además
## dañar al rival, aplicar sus estados en el impacto o explotar dos veces.
func _resolve_projectile_clashes() -> void:
	if phase != "fight" or freeze_t > 0 or projectiles.size() < 2 or f1.health <= 0.0 or f2.health <= 0.0:
		return
	var left: Array[int] = []
	var right: Array[int] = []
	for i in range(projectiles.size()):
		var p: Dictionary = projectiles[i]
		if _projectile_can_clash(p):
			if p.owner == f1:
				left.append(i)
			else:
				right.append(i)
	if left.is_empty() or right.is_empty():
		return
	var paths := {}
	var cells := {}
	for j in right:
		var path := _projectile_clash_snapshot(projectiles[j])
		if path.is_empty():
			continue
		paths[j] = path
		var area: Rect2 = path.area
		var lo := Vector2i((area.position / PROJECTILE_CLASH_CELL).floor())
		var hi := Vector2i((area.end / PROJECTILE_CLASH_CELL).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var key := Vector2i(x, y)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(j)
	var events: Array[Vector3] = []
	var used := {}
	var matches: Array[Vector3] = []
	for i in left:
		var path := _projectile_clash_snapshot(projectiles[i])
		if path.is_empty():
			continue
		paths[i] = path
		var area: Rect2 = path.area
		var lo := Vector2i((area.position / PROJECTILE_CLASH_CELL).floor())
		var hi := Vector2i((area.end / PROJECTILE_CLASH_CELL).floor())
		var nearby := {}
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for j in cells.get(Vector2i(x, y), []):
					if not used.has(j):
						nearby[j] = true
		# Las numerosas bolas ya superpuestas (t=0) se emparejan directamente
		# para no almacenar N² eventos simultáneos; empates por índice estable.
		var candidates := nearby.keys()
		candidates.sort()
		var pending: Array[Vector3] = []
		for j in candidates:
			var other: Dictionary = paths[j]
			if not area.intersects(other.area, true):
				continue
			var time := _projectile_clash_time(path, other)
			if not is_finite(time):
				continue
			if time <= 0.000001:
				if _projectile_path_precedes_clash(projectiles[i], path, time) or _projectile_path_precedes_clash(projectiles[j], other, time):
					continue
				matches.append(Vector3(time, i, j))
				used[i] = true
				used[j] = true
				pending.clear()
				break
			pending.append(Vector3(time, i, j))
		events.append_array(pending)
	events.sort_custom(func(a: Vector3, b: Vector3):
		if a.x != b.x:
			return a.x < b.x
		if a.y != b.y:
			return a.y < b.y
		return a.z < b.z)
	for event in events:
		var i := int(event.y)
		var j := int(event.z)
		if used.has(i) or used.has(j):
			continue
		if _projectile_path_precedes_clash(projectiles[i], paths[i], event.x) or _projectile_path_precedes_clash(projectiles[j], paths[j], event.x):
			continue
		used[i] = true
		used[j] = true
		matches.append(event)
	if matches.is_empty():
		return
	var bursts: Array = []
	for event in matches:
		var i := int(event.y)
		var j := int(event.z)
		var a: Dictionary = projectiles[i]
		var b: Dictionary = projectiles[j]
		var point := _projectile_clash_point(paths[i], paths[j], event.x)
		var damage := (_damage_sum(a.atk) + _damage_sum(b.atk)) * 0.5
		if damage > 0.0:
			bursts.append({"point": point, "damage": damage})
		_projectile_clash_visual(point, a.color, b.color, damage)
	var write := 0
	for i in range(projectiles.size()):
		if not used.has(i):
			projectiles[write] = projectiles[i]
			write += 1
	projectiles.resize(write)
	# Resolver cada punto real, no promediar centros de explosiones distintas.
	if not bursts.is_empty():
		_resolve_clash_damage(bursts, 18, Vector2(5.0, -2.0), 1.3)


func _projectile_clash_visual(point: Vector2, c1: Color, c2: Color, damage: float) -> void:
	var radius := clampf(70.0 + sqrt(maxf(0.0, damage)) * 9.0, 80.0, 320.0)
	if projectile_clash_bursts.size() >= MAX_PROJECTILE_CLASH_BURSTS:
		projectile_clash_bursts.pop_front()
	projectile_clash_bursts.append({"point": point, "radius": radius, "color1": c1, "color2": c2, "life": 26, "max": 26, "damage": damage})
	# Topes de presentación existentes; ningún tope reduce el daño.
	emit_particles(point, c1, 12, 24, 6.5, 0.025, 3.0)
	emit_particles(point, c2, 12, 24, 6.5, 0.025, 3.0)
	emit_shockwave(point, c1.lerp(c2, 0.5).lerp(Color.WHITE, 0.5), radius, 20, 8)
	shake = maxf(shake, clampf(5.0 + damage * 0.025, 5.0, 15.0))


func _tick_projectiles(allow_clashes: bool = true) -> void:
	_tick_pending_reflected_beams()
	while projectiles.size() > MAX_PROJECTILES:
		projectiles.pop_front()
	if allow_clashes:
		_resolve_projectile_clashes()
	var write_index := 0
	for read_index in range(projectiles.size()):
		var p: Dictionary = projectiles[read_index]
		if freeze_t > 0 and p.owner != freezer:
			projectiles[write_index] = p
			write_index += 1
			continue
		# Durante la captura por escudo no se mueve ni puede impactar.
		if int(p.get("reflect_hold", 0)) > 0:
			p.reflect_hold = int(p.reflect_hold) - 1
			if p.reflect_hold > 0:
				projectiles[write_index] = p
				write_index += 1
				continue
		var homing := bool(p.get("homing", false))
		var motion := _projectile_next_motion(p)
		p.vel = Vector2(motion.x, motion.y)
		p.dir = int(motion.z)
		var growing := p.has("growth_ticks")
		var growth_path := {}
		if growing:
			growth_path = _projectile_growth_path(p, p.pos, p.vel)
			p.growth_age = mini(int(p.growth_age) + 1, int(p.growth_ticks))
			p.w = growth_path.end_size.x
			p.h = growth_path.end_size.y
		p.pos = p.pos + p.vel
		p.life -= 1
		p.anim_t = int(p.get("anim_t", 0)) + 1
		var alive: bool = p.life > 0 and (homing or (p.pos.x > -150.0 and p.pos.x < 1430.0))
		var def: Fighter = p.owner.opp
		if alive and phase == "fight":
			alive = bool(p.get("uninterceptable", false)) or not _projectile_vs_entities(p, growth_path)
		if alive and not p.hit and phase == "fight":
			var box := Rect2(p.pos.x - p.w * 0.5, p.pos.y - p.h * 0.5, p.w, p.h)
			var contact_time := INF
			if growing:
				for part in def.hurtbox_parts():
					contact_time = minf(contact_time, _projectile_rect_contact(growth_path, part.rect))
			if (growing and is_finite(contact_time)) or (not growing and def.hurtbox_intersects(box)):
				var is_meteor := bool(p.get("meteor", false))
				var contact: Dictionary = p.get("storm_contact", {})
				# Muchas rocas visibles y reales, pero no se apilan daños simultáneos
				# de una misma tormenta; la guardia sigue pudiendo bloquear.
				if is_meteor and not contact.is_empty() and tick_count - int(contact.last_tick) < METEOR_CONTACT_GAP:
					_meteor_impact(p.pos, p, false)
					alive = false
				elif _reflect_projectile_at_contact(p, def, growth_path, contact_time):
					# El proyectil regresa con nuevo dueño y el factor de daño de la guardia.
					alive = true
				else:
					var r := _apply_hit(p.owner, def, p.atk, p.dir, false)
					if r != "skip":
						if is_meteor:
							if not contact.is_empty():
								contact.last_tick = tick_count
							_meteor_impact(p.pos, p, false)
						elif homing:
							emit_shockwave(p.pos, Color("#ffb336"), 48.0, 10, 4.0)
							emit_particles(p.pos, Color("#ff8232"), 9, 16, 4.0)
						if p.pierce:
							p.hit = true
						else:
							alive = false
		if alive and p.get("meteor", false):
			var ground := _meteor_ground(p)
			if ground.is_finite():
				_meteor_impact(ground, p, true)
				alive = false
			elif p.pos.y > 850.0:
				alive = false
		if alive:
			projectiles[write_index] = p
			write_index += 1
	projectiles.resize(write_index)


# ================================================================ entidades dinámicas
## Cada entidad es un diccionario: owner, atk, kind, spec, pos (centro inferior), w, h,
## life (frames), hp, t, cd, dir, melee_cd. Se simulan en el mismo tick fijo que todo lo demás.

func alive_count(who: Fighter, atk_id: String) -> int:
	var n := 0
	for e in entities:
		if e.owner == who and e.atk_id == atk_id:
			n += 1
	return n


const SPAWN_AIM_EXTRA := 260.0    # alcance adicional al colocar apuntando


func spawn_entity(who: Fighter, atk: Dictionary) -> void:
	var n: int = atk.spawn.get("count", 1)
	for i in range(n):
		_spawn_one(who, atk, (i - (n - 1) * 0.5) * float(atk.spawn.get("spread", 80.0)))


func _make_entity_room(who: Fighter) -> bool:
	var owned := 0
	var regular := 0
	for e in entities:
		if e.spec.get("domain", false) or e.has("prop"):
			continue # one separately bounded domain per fighter
		regular += 1
		if e.owner == who:
			owned += 1
	while owned >= MAX_PER_OWNER or regular >= MAX_ENTITIES:
		var victim := -1
		for i in range(entities.size()):
			var e: Dictionary = entities[i]
			if e.spec.get("domain", false) or e.has("prop") or e.get("persistent", false) or (owned >= MAX_PER_OWNER and e.owner != who):
				continue
			victim = i
			break
		if victim < 0:
			return false
		if entities[victim].owner == who:
			owned -= 1
		_discard_entity(entities[victim])
		entities.remove_at(victim)
		regular -= 1
	return regular < MAX_ENTITIES and owned < MAX_PER_OWNER


func _spawn_one(who: Fighter, atk: Dictionary, dx: float) -> void:
	var sp: Dictionary = atk.spawn
	var x := entity_spawn_x(who, sp, dx, who.attack_aim if who.attack_aimed else Vector2.ZERO)
	var kind: String = sp.entity
	if sp.get("domain", false):
		_spawn_domain(who, atk)
		return
	if atk.get("ultimate_special", "") == "soul_drain" and who.opp != null:
		x = clampf(who.opp.pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	var placement := ground_point(x, who.pos.y)
	if sp.get("targeted_strike", false):
		if not is_instance_valid(who.opp) or who.opp.state == Fighter.S.KO:
			return
		placement = who.opp.hurtbox().get_center()
	if kind == "barrier" and sp.get("solid", false):
		placement = _solid_block_placement(placement, sp)
		if not placement.is_finite():
			return
	if sp.get("fighter_ai", false):
		var allies := 0
		var persistent_allies := 0
		var same_temporary := 0
		for other in entities:
			if other.owner != who or not other.has("pilot"):
				continue
			allies += 1
			if other.get("persistent", false):
				persistent_allies += 1
			elif not sp.get("persistent", false) and other.atk_id == atk.id:
				same_temporary += 1
		# Only subtract pilots that the max_alive loop below will replace.
		# A single skill with max_alive > 1 must not bypass the total cap.
		if not sp.get("persistent", false):
			allies -= maxi(0, same_temporary - int(sp.max_alive) + 1)
		# Keep the original two-per-owner permanent cap and permit three
		# opt-in temporary fighters, never unlimited pilots.
		if allies >= 3 or (sp.get("persistent", false) and (persistent_allies >= 2 or allies >= 2)):
			return
		# Si el destino ya está ocupado por bloques, aparecer sobre la pila.
		for block in entities:
			if _is_solid_block(block) and absf(block.pos.x - placement.x) < (block.w + sp.w) * 0.5:
				placement.y = minf(placement.y, entity_rect(block).position.y)
		if placement.y < sp.h:
			return
	# Respetar el límite sin reemplazar entidades persistentes.
	var mine: Array = []
	for e in entities:
		if e.owner == who and e.atk_id == atk.id and e.get("persistent", false) == sp.get("persistent", false):
			mine.append(e)
	if sp.get("persistent", false) and mine.size() >= sp.max_alive:
		return
	while mine.size() >= sp.max_alive:
		var expired: Dictionary = mine.pop_front()
		_discard_entity(expired)
		entities.erase(expired)
	if not _make_entity_room(who):
		return
	_entity_seq += 1
	entities.append({
		"seq": _entity_seq,
		"owner": who,
		"atk": atk,
		"atk_id": atk.id,
		"kind": kind,
		"spec": sp,
		"pos": placement,
		"w": sp.w,
		"h": sp.h,
		"persistent": sp.get("persistent", false),
		"solid": sp.get("solid", false),
		"stackable": sp.get("stackable", false),
		"life": sp.duration,
		"hp": sp.hp,
		"t": 0,
		"cd": sp.interval if kind == "turret" else 0,
		"dir": who.facing,
		"melee_cd": 0,
		"flash": 0,
		"color": sp.color,
		"anim": atk.get("_copy_entity_anim", who.skin.get("entities", {}).get(str(atk.get("visual_key", atk.get("slot", ""))), who.skin.get("entities", {}).get(str(atk.get("slot", "")), null))),
	})
	if kind in ["summon", "clone"]:
		entities.back()["brain"] = NpcBrain.new(7919 + _entity_seq)
	if sp.get("fighter_ai", false):
		_setup_ally(entities.back())
		# A separately authored emergence sheet is shown while the pilot
		# is unarmed. The feet are still anchored at the actual floor.
		var emergence := str(sp.get("animations", {}).get("spawn", ""))
		if not emergence.is_empty():
			var art: Dictionary = atk.get("_copy_entity_art", who.skin.get("entities", {}))
			entities.back().anim = art.get(emergence, entities.back().anim)
	add_spark(placement - Vector2(0, 10.0), sp.color, 0.7, "")


## Sin apuntar, la invocación sale delante; apuntando, el stick elige lado y distancia.
func entity_spawn_x(who: Fighter, sp: Dictionary, dx: float, aim: Vector2) -> float:
	var x: float = who.pos.x + who.facing * (float(sp.x) + dx)
	if aim != Vector2.ZERO:
		var side := float(who.facing) if absf(aim.x) < 0.05 else signf(aim.x)
		x = who.pos.x + aim.x * (float(sp.x) + SPAWN_AIM_EXTRA) + side * dx
	return clampf(x, Game.STAGE_LEFT, Game.STAGE_RIGHT)


## Punto de suelo para una invocación: en mapas segmentados sigue la altura del tramo
## y, si cae en un hueco, la lleva al borde del tramo más cercano.
func ground_point(x: float, ref_y: float) -> Vector2:
	if not bool(stage.get("custom_ground", false)):
		return Vector2(x, Game.GROUND_Y)
	var best := Vector2(x, Game.GROUND_Y)
	var best_score := INF
	for segment in stage.get("ground_segments", []):
		var left := float(segment.x)
		var near := clampf(x, left, left + float(segment.w))
		var score := absf(near - x) * 1000.0 + absf(float(segment.y) - ref_y)
		if score < best_score:
			best_score = score
			best = Vector2(near, float(segment.y))
	return best


func entity_rect(e: Dictionary) -> Rect2:
	return Rect2(e.pos.x - e.w * 0.5, e.pos.y - e.h, e.w, e.h)


# Los bloques sólidos comparten colisión rectangular para ambos jugadores.
# Los muros anteriores conservan su comportamiento unilateral cuando solid=false.
func _is_solid_block(e: Dictionary) -> bool:
	return e.kind == "barrier" and e.get("solid", false) and e.hp > 0.0 and e.life > 0


func _body_rect(at: Vector2, width: float, height: float) -> Rect2:
	return Rect2(at.x - width * 0.5, at.y - height, width, height)


func _solid_block_placement(at: Vector2, sp: Dictionary) -> Vector2:
	var width: float = sp.w
	var height: float = sp.h
	if width > Game.STAGE_RIGHT - Game.STAGE_LEFT:
		return Vector2.INF
	at.x = clampf(at.x, Game.STAGE_LEFT + width * 0.5, Game.STAGE_RIGHT - width * 0.5)
	# Elegir la columna más próxima; al repetir la construcción se apila exactamente.
	if sp.get("stackable", false):
		var closest := INF
		var target_x := at.x
		for e in entities:
			if not _is_solid_block(e) or not e.get("stackable", false):
				continue
			var distance: float = absf(e.pos.x - target_x)
			if distance < (width + float(e.w)) * 0.5 - 0.001 and distance < closest:
				closest = distance
				at.x = e.pos.x
		at.x = clampf(at.x, Game.STAGE_LEFT + width * 0.5, Game.STAGE_RIGHT - width * 0.5)
		for e in entities:
			if not _is_solid_block(e):
				continue
			if absf(e.pos.x - at.x) < (float(e.w) + width) * 0.5 - 0.001:
				at.y = minf(at.y, float(e.pos.y) - float(e.h))
	var rect := _body_rect(at, width, height)
	# Nunca colocar fuera del espacio de combate, dentro de otra entidad o de un luchador.
	if rect.position.y < 0.0:
		return Vector2.INF
	for e in entities:
		if (e.kind == "barrier" or e.has("pilot")) and e.hp > 0.0 and rect.intersects(entity_rect(e)):
			return Vector2.INF
	for f in [f1, f2]:
		if f != null and rect.intersects(_body_rect(f.pos, f.data.w, f.data.h)):
			return Vector2.INF
	return at


func is_on_solid_block(f: Fighter) -> bool:
	for e in entities:
		if _is_solid_block(e) and absf(f.pos.y - (float(e.pos.y) - float(e.h))) <= 0.1:
			if absf(f.pos.x - e.pos.x) < (float(f.data.w) + float(e.w)) * 0.5 - 0.001:
				return true
	return false


# Punto contra caja ampliada. Devuelve tiempo y normal de entrada; INF si no choca.
func _sweep_point(origin: Vector2, delta: Vector2, rect: Rect2) -> Vector3:
	var near := Vector2(-INF, -INF)
	var far := Vector2(INF, INF)
	for i in range(2):
		if absf(delta[i]) <= 0.000001:
			if origin[i] <= rect.position[i] + 0.00001 or origin[i] >= rect.end[i] - 0.00001:
				return Vector3(INF, 0, 0)
		else:
			var a: float = (rect.position[i] - origin[i]) / delta[i]
			var b: float = (rect.end[i] - origin[i]) / delta[i]
			near[i] = minf(a, b)
			far[i] = maxf(a, b)
	var entry := maxf(near.x, near.y)
	var exit := minf(far.x, far.y)
	if entry < -0.00001 or entry > 1.0 or entry >= exit or exit < 0.0:
		return Vector3(INF, 0, 0)
	var normal := Vector2.ZERO
	if near.x >= near.y - 0.00001:
		normal.x = -signf(delta.x)
	if near.y >= near.x - 0.00001:
		normal.y = -signf(delta.y)
	return Vector3(maxf(entry, 0.0), normal.x, normal.y)


# Barrido continuo del cuerpo (centro de los pies) contra las cajas ampliadas.
# Tras tocar una cara se conserva el desplazamiento tangencial para poder deslizarse.
func _sweep_solid_body(origin: Vector2, target: Vector2, width: float, height: float) -> Vector2:
	var block_rects: Array[Rect2] = []
	for e in entities:
		if _is_solid_block(e):
			block_rects.append(entity_rect(e))
	if block_rects.is_empty():
		return target
	var half := width * 0.5
	var initial := _body_rect(origin, width, height)
	# Si un cambio de tamaño deja el cuerpo dentro de una pared, encuentra
	# la posición válida más cercana sin introducirlo en otro bloque.
	if block_rects.any(func(b): return initial.intersects(b)):
		var best := Vector2.INF
		var distance := INF
		for b in block_rects:
			for candidate: Vector2 in [Vector2(b.position.x - half, origin.y),
					Vector2(b.end.x + half, origin.y), Vector2(origin.x, b.position.y),
					Vector2(origin.x, b.end.y + height)]:
				if candidate.x < Game.STAGE_LEFT or candidate.x > Game.STAGE_RIGHT or candidate.y > maxf(Game.GROUND_Y, origin.y):
					continue
				var candidate_rect := _body_rect(candidate, width, height)
				if block_rects.any(func(other): return candidate_rect.intersects(other)):
					continue
				var d := origin.distance_squared_to(candidate)
				if d < distance:
					distance = d
					best = candidate
		if best.is_finite():
			return best
	var result := origin
	var remaining := target - origin
	for step in range(3):
		if remaining.length_squared() < 0.00000001:
			break
		var first := Vector3(INF, 0, 0)
		for b in block_rects:
			var expanded := b.grow_individual(half, 0.0, half, height)
			var hit := _sweep_point(result, remaining, expanded)
			if hit.x < first.x - 0.00001:
				first = hit
			elif hit.x < INF and absf(hit.x - first.x) < 0.00001:
				first.y = hit.y if hit.y != 0.0 else first.y
				first.z = hit.z if hit.z != 0.0 else first.z
		if first.x == INF:
			return result + remaining
		result += remaining * first.x
		remaining *= 1.0 - first.x
		if first.y != 0.0:
			remaining.x = 0.0
		if first.z != 0.0:
			remaining.y = 0.0
	return result


func resolve_solid_motion(f: Fighter, origin: Vector2) -> void:
	if f.guard_anchored() or (f.is_webbed() and not f._webbed_integrating):
		return
	var desired: Vector2 = f.pos
	var corrected := _sweep_solid_body(origin, desired, f.data.w, f.data.h)
	if not is_equal_approx(corrected.x, desired.x):
		f.vel.x = 0.0
	if not is_equal_approx(corrected.y, desired.y):
		f.vel.y = 0.0
		if corrected.y < desired.y and not f.flying and f.state == Fighter.S.AIR:
			f.state = Fighter.S.IDLE
	if corrected != desired:
		f.pos = corrected
		f.sync_node()


func _targetable(e: Dictionary) -> bool:
	return not bool(e.get("spec", {}).get("invulnerable", false)) and e.kind in ["barrier", "turret", "summon", "clone"]


func _damage_sum(atk: Dictionary) -> float:
	var total := 0.0
	for d in atk.damage:
		total += d.amount
	return total


func _damage_entity(e: Dictionary, amount: float) -> void:
	if bool(e.get("spec", {}).get("invulnerable", false)):
		return
	if e.has("pilot"):
		var pilot: Fighter = e.pilot
		if pilot.state == Fighter.S.GUARD and pilot.guard_meter > 0:
			pilot.guard_meter = maxf(0, pilot.guard_meter - amount)
			amount *= 0.65 if inside_hex(pilot) else 0.3
		else:
			pilot.start_hit(8, Vector2(-e.dir * 2, -1))
	elif e.get("ai_guard", false):
		amount *= 0.7
	e.hp -= amount
	e.flash = 4
	add_spark(Vector2(e.pos.x, e.pos.y - e.h * 0.6), Color("#cccccc"), 0.5, "%d" % int(round(amount)))


## Un proyectil rival choca con muros, torretas e invocaciones. Devuelve true si el proyectil se consume.
func _projectile_vs_entities(p: Dictionary, growth_path: Dictionary = {}) -> bool:
	var box := Rect2(p.pos.x - p.w * 0.5, p.pos.y - p.h * 0.5, p.w, p.h)
	var motion: Vector2 = p.get("vel", Vector2.ZERO)
	var bypass := bool(p.atk.get("ignore_guard", false))
	var first_solid: Dictionary = {}
	var first_time := INF
	for e in entities:
		if bypass or not _is_solid_block(e) or p.ents.has(e.seq):
			continue
		var block := entity_rect(e)
		var expanded := block.grow_individual(p.w * 0.5, p.h * 0.5, p.w * 0.5, p.h * 0.5)
		var previous: Vector2 = p.pos - motion
		var t := _projectile_rect_contact(growth_path, block) if not growth_path.is_empty() else (0.0 if expanded.has_point(previous) else _sweep_point(previous, motion, expanded).x)
		if t == INF and box.intersects(block):
			t = 1.0
		if t < first_time:
			first_time = t
			first_solid = e
	if not first_solid.is_empty():
		p.ents[first_solid.seq] = true
		_damage_entity(first_solid, _damage_sum(p.atk) * hex_power(p.owner))
		return true
	for e in entities:
		if bypass and e.kind == "barrier":
			continue
		if e.owner == p.owner or not _targetable(e) or e.hp <= 0.0:
			continue
		if p.ents.has(e.seq):
			continue
		if (not growth_path.is_empty() and is_finite(_projectile_rect_contact(growth_path, entity_rect(e)))) or (growth_path.is_empty() and box.intersects(entity_rect(e))):
			p.ents[e.seq] = true
			_damage_entity(e, _damage_sum(p.atk) * hex_power(p.owner))
			if not p.pierce:
				return true
	return false


func _tick_entities() -> void:
	# Age all domains before evaluating any pulse, making expiry independent
	# of owner order. Both keep their own duration through a clash.
	for field in entities:
		if field.spec.get("domain", false):
			field.t += 1
			field.life = maxi(0, int(field.spec.duration) - int(field.t) + 1)
	var write_index := 0
	for read_index in range(entities.size()):
		var e: Dictionary = entities[read_index]
		var is_domain: bool = e.spec.get("domain", false)
		if freeze_t > 0 and e.owner != freezer and not is_domain:
			entities[write_index] = e
			write_index += 1
			continue
		if not is_domain:
			e.t += 1
			if not e.get("persistent", false):
				e.life -= 1
		if e.flash > 0:
			e.flash -= 1
		if e.melee_cd > 0:
			e.melee_cd -= 1
		var def: Fighter = e.owner.opp
		var alive: bool = e.life > 0 and e.hp > 0.0
		if is_domain and e.owner.state == Fighter.S.KO:
			alive = false
			e.life = 0
		if alive:
			match e.kind:
				"barrier":
					_tick_barrier(e, def)
				"trap":
					alive = _tick_trap(e, def)
				"zone":
					_tick_zone(e, def)
				"turret":
					_tick_turret(e, def)
				"summon", "clone":
					_tick_summon(e, def)
		if alive and _targetable(e):
			_melee_vs_entity(e, def)
			if _is_solid_block(e):
				_melee_vs_entity(e, e.owner)
			alive = e.hp > 0.0
		if alive:
			entities[write_index] = e
			write_index += 1
		else:
			if e.has("prop"):
				StageProps.debris(self, e)
			_discard_entity(e)
			add_spark(Vector2(e.pos.x, e.pos.y - e.h * 0.5), e.color, 0.6, "")
	entities.resize(write_index)
	for actor in [f1, f2]:
		if not actor.npc_focus.is_empty() and (actor.npc_focus.hp <= 0 or actor.npc_focus.life <= 0):
			update_focus(actor)


func _dir_to(e: Dictionary, def: Fighter) -> int:
	return 1 if def.pos.x >= e.pos.x else -1


func _tick_barrier(e: Dictionary, def: Fighter) -> void:
	# Solo bloquea al rival; el dueño la atraviesa. Se puede saltar por encima.
	if e.has("prop") or _is_solid_block(e) or def.state == Fighter.S.KO or def.motion_locked():
		return
	var box := entity_rect(e)
	if not def.hurtbox_intersects(box) or def.pos.y <= box.position.y + 6.0:
		return
	var side := float(_dir_to(e, def))
	var gap: float = e.w * 0.5 + def.data.w * 0.5
	var target: float = e.pos.x + side * gap
	if target < Game.STAGE_LEFT or target > Game.STAGE_RIGHT:
		target = e.pos.x - side * gap      # contra la pared: empuja al otro lado
	def.pos.x = clampf(target, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	if def.vel.x * side < 0.0:
		def.vel.x = 0.0
	def.sync_node()


## Devuelve false cuando la trampa se consume.
func _tick_trap(e: Dictionary, def: Fighter) -> bool:
	if e.t < e.spec.arm or def.state == Fighter.S.KO or def.invuln > 0:
		return true
	if def.hurtbox_intersects(entity_rect(e)):
		var r := _apply_hit(e.owner, def, e.atk, _dir_to(e, def), false)
		if r != "skip":
			return false
	return true


## El Hex se evalúa en el impacto. No acumula ni deja estados al salir.
func inside_hex(actor: Fighter) -> bool:
	if actor.round_protection > 0:
		return false
	for zone in entities:
		if zone.spec.get("hex", false) and zone.life > 0 and zone.t >= zone.spec.arm and zone.owner.index != actor.index:
			if entity_rect(zone).has_point(actor.pos - Vector2(0, actor.data.h * 0.5)):
				return true
	return false


func hex_power(actor: Fighter) -> float:
	return 0.7 if actor != null and inside_hex(actor) else 1.0


# A domain is a single, non-targetable zone. Both owners' fields exist at
# once; queries use actual world geometry rather than the fighter's slot.
const DOMAIN_CLASH_WINDOW := 12
const DOMAIN_NEST_SCALE := 0.72


func _domain_live(e: Dictionary) -> bool:
	return e.spec.get("domain", false) and e.life > 0 and e.hp > 0.0 and e.t >= e.spec.arm and is_instance_valid(e.owner) and e.owner.state != Fighter.S.KO


func _domain_point(actor: Fighter) -> Vector2:
	return actor.pos - Vector2(0, float(actor.data.h) * 0.5)


func _domain_simultaneous(a: Dictionary, b: Dictionary) -> bool:
	return a.owner.index != b.owner.index and absi(int(a.domain_cast_tick) - int(b.domain_cast_tick)) <= DOMAIN_CLASH_WINDOW


func dominant_domain(point: Vector2) -> Dictionary:
	var newest: Dictionary = {}
	for other in entities:
		if not _domain_live(other) or not entity_rect(other).has_point(point):
			continue
		if newest.is_empty() or int(other.seq) > int(newest.seq):
			newest = other
	if newest.is_empty():
		return {}
	for other in entities:
		if other != newest and _domain_live(other) and _domain_simultaneous(newest, other) and entity_rect(other).has_point(point):
			return {} # equal domains cancel their special effects in the contested region
	return newest


func _domain_clash_partner(e: Dictionary) -> Dictionary:
	for other in entities:
		if other != e and _domain_live(other) and _domain_simultaneous(e, other) and entity_rect(e).intersects(entity_rect(other)):
			return other
	return {}


func _spawn_domain(who: Fighter, atk: Dictionary) -> void:
	var sp: Dictionary = atk.spawn
	var cast_tick := int(atk.get("_domain_cast_tick", tick_count))
	var parent: Dictionary = {}
	for field in entities:
		if _domain_live(field) and field.owner.index != who.index and entity_rect(field).has_point(_domain_point(who)):
			if absi(int(field.domain_cast_tick) - cast_tick) > DOMAIN_CLASH_WINDOW:
				parent = field
	# Reopening one's own domain replaces just that owner's prior field.
	for old in entities.duplicate():
		if old.owner == who and old.spec.get("domain", false):
			_discard_entity(old)
			entities.erase(old)
	# At most two from the primary fighters. A full summon roster cannot
	# evict or prevent a domain, and opening a domain cannot evict a summon.
	if who != f1 and who != f2:
		return
	var width: float = sp.w
	var height: float = sp.h
	var x: float = entity_spawn_x(who, sp, 0.0, Vector2.ZERO)
	if who.opp != null and absf(who.opp.pos.x - who.pos.x) <= width - 24.0:
		x = (who.pos.x + who.opp.pos.x) * 0.5
	var placement := ground_point(clampf(x, Game.STAGE_LEFT, Game.STAGE_RIGHT), who.pos.y)
	# In a nested field its full width and height lie inside the parent.
	# Anchor to the same floor when possible so feet never float.
	if not parent.is_empty():
		var outer := entity_rect(parent)
		width = minf(width, outer.size.x * DOMAIN_NEST_SCALE)
		height = minf(height, outer.size.y * DOMAIN_NEST_SCALE)
		placement.x = clampf(x, outer.position.x + width * 0.5, outer.end.x - width * 0.5)
		# If the caster is airborne, center the inner height on their body,
		# otherwise preserve the outer floor.
		placement.y = clampf(maxf(who.pos.y, _domain_point(who).y + height * 0.5), outer.position.y + height, outer.end.y)
	else:
		# Keep air-cast domains centered vertically on a high-flying caster.
		placement.y = minf(placement.y, maxf(who.pos.y, _domain_point(who).y + height * 0.5))
	_entity_seq += 1
	var e := {"seq": _entity_seq, "owner": who, "atk": atk, "atk_id": atk.id, "kind": "zone", "spec": sp,
		"pos": placement, "w": width, "h": height, "persistent": false, "solid": false, "stackable": false,
		"life": sp.duration, "hp": sp.hp, "t": 0, "cd": 0, "dir": who.facing, "melee_cd": 0,
		"flash": 0, "color": sp.color, "domain_cast_tick": cast_tick,
		"domain_parent": int(parent.get("seq", -1)),
		"anim": atk.get("_copy_entity_anim", who.skin.get("entities", {}).get(str(atk.get("visual_key", atk.slot)), who.skin.get("entities", {}).get(str(atk.slot), null)))}
	entities.append(e)
	emit_shockwave(entity_rect(e).get_center(), e.color, maxf(width, height), 23, 5)
	log_line("dominio J%d (%s)" % [who.index, "anidado" if not parent.is_empty() else ("choque" if not _domain_clash_partner(e).is_empty() else "abierto")])


func domain_effect(actor: Fighter, effect_name: String) -> float:
	if actor == null or actor.state == Fighter.S.KO:
		return 0.0
	var field := dominant_domain(_domain_point(actor))
	if field.is_empty() or field.owner != actor:
		return 0.0
	for effect in field.atk.get("self_effects", []):
		if effect.type == effect_name and field.t <= effect.duration:
			return float(effect.strength)
	return 0.0


func domain_locked(actor: Fighter) -> bool:
	if actor == null or actor.state == Fighter.S.KO or actor.round_protection > 0 or actor.phase_protection > 0 or actor.has_absolute_immunity() or actor.status.has("ward"):
		return false
	var field := dominant_domain(_domain_point(actor))
	return not field.is_empty() and field.owner.index != actor.index and field.spec.get("domain_lock", false)


func _charging_domain(actor: Fighter) -> bool:
	return actor.state == Fighter.S.ATTACK and actor.attack != null and actor.attack.get("spawn", {}).get("domain", false) and actor.atk_frame <= int(actor.attack.startup)


func _tick_domain_actor(actor: Fighter, inp: Dictionary) -> void:
	if not domain_locked(actor):
		actor.tick(inp)
		return
	var origin: Vector2 = actor.pos
	# A trapped fighter may activate a ready domain directly without needing
	# movement, attack cancel, or a free frame. Its own cast remains animated.
	if not _charging_domain(actor) and (inp.get("ulti", false) or actor.buffer.has("ulti")) and actor.data.slots.get("ulti", {}).get("spawn", {}).get("domain", false) and actor.can_use("ulti") and not actor.carrying_arc():
		actor.buffer.clear()
		actor.jump_buf = 0
		actor.start_attack("ulti")
	if _charging_domain(actor):
		actor.tick({})
	else:
		actor.buffer.clear()
		actor.jump_buf = 0
		actor.tick_frozen_visual()
	actor.vel = Vector2.ZERO
	# The newly released domain may have removed this lock during tick.
	if domain_locked(actor):
		actor.pos = origin
		actor.sync_node()


func _tick_domain(e: Dictionary, def: Fighter) -> void:
	# A field suppresses only another field's overlap, never unrelated attacks.
	if e.owner.state == Fighter.S.KO or def.state == Fighter.S.KO or e.t < e.spec.arm:
		return
	if _damage_sum(e.atk) <= 0.0:
		return
	e.cd = maxi(0, int(e.cd) - 1)
	if e.cd > 0 or _charging_domain(def):
		return
	var dominant := dominant_domain(_domain_point(def))
	if dominant.is_empty() or dominant.seq != e.seq:
		return
	if freeze_t > 0 and freezer != e.owner:
		return
	var r := _apply_hit(e.owner, def, e.atk, _dir_to(e, def), false)
	# Immunity, blocking and parrying consume the same pulse, no rapid retrial.
	e.cd = e.spec.interval
	if r == "hit" or r == "block":
		add_spark(_domain_point(def), e.color, 0.8, "")


func _draw_domains() -> void:
	# Draw at stage level, behind fighter sprites. Existing user-provided
	# atlases (including Gojo) map exactly to their mechanical field box.
	for e in entities:
		if not e.spec.get("domain", false) or e.life <= 0:
			continue
		var box := entity_rect(e)
		var clash := _domain_clash_partner(e)
		var contested := not clash.is_empty()
		var alpha := minf(1.0, minf(float(e.t + 1), float(e.life)) / 12.0)
		var color: Color = e.color
		draw_rect(box, Color(color.darkened(0.78), alpha * (0.28 if contested else 0.65)))
		var art = e.get("anim", null)
		if art != null:
			var frame := int(float(e.t) * float(art.fps) / 60.0)
			frame = frame % int(art.frames) if art.loop else mini(frame, int(art.frames) - 1)
			CharDB.draw_frame(self, art, frame, box, Color(1, 1, 1, alpha * (0.53 if contested else 0.95)))
		else:
			draw_rect(box, Color(color, alpha * 0.15))
			for i in range(16):
				var u := float(i) / 15.0
				var y := box.position.y + box.size.y * u
				var x := box.position.x + box.size.x * fposmod(u + float(e.t) * 0.007, 1.0)
				draw_line(Vector2(box.position.x, y), Vector2(x, box.end.y), Color(color, alpha * 0.32), 1.7, true)
		for thickness in [8.0, 3.0]:
			draw_rect(box, Color(color, alpha * (0.32 if thickness > 3 else 0.88)), false, thickness)
		# Preserve both outlines if the entire rectangles coincide.
		if contested and int(e.seq) > int(clash.seq):
			var intersection := box.intersection(entity_rect(clash))
			draw_rect(entity_rect(clash).grow(3.0), Color(clash.color, alpha * 0.85), false, 2.0)
			draw_rect(intersection, Color(1, 1, 1, alpha * 0.11))
			var text_string := "CHOQUE DE DOMINIOS"
			var font := ThemeDB.fallback_font
			var at := intersection.get_center() - Vector2(font.get_string_size(text_string, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x * 0.5, intersection.size.y * 0.5 + 10)
			draw_string(font, at + Vector2(1, 2), text_string, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
			draw_string(font, at, text_string, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


func _tick_zone(e: Dictionary, def: Fighter) -> void:
	if e.spec.get("targeted_strike", false):
		# Follow until activation, then freeze at the exact contact point.
		# Even dodge/immunity/parry consumes the attempt: never retry damage.
		if e.get("strike_done", false):
			return
		if not is_instance_valid(def) or def.state == Fighter.S.KO:
			e.life = 0
			return
		e.pos = def.hurtbox().get_center()
		if e.t < int(e.spec.arm):
			return
		e["strike_done"] = true
		var dir: int = e.owner.facing if is_equal_approx(def.pos.x, e.owner.pos.x) else (1 if def.pos.x > e.owner.pos.x else -1)
		e["strike_result"] = _apply_hit(e.owner, def, e.atk, dir, false)
		return
	if e.spec.get("domain", false):
		_tick_domain(e, def)
		return
	if e.spec.get("hex", false):
		return
	e.cd -= 1
	if e.t < e.spec.arm or e.cd > 0 or def.state == Fighter.S.KO:
		return
	if def.hurtbox_intersects(entity_rect(e)):
		var r := _apply_hit(e.owner, def, e.atk, _dir_to(e, def), false)
		if r != "skip":
			e.cd = e.spec.interval
			if r == "hit" and e.atk.get("ultimate_special", "") == "soul_drain" and def.state != Fighter.S.KO:
				def.stun = maxi(def.stun, min(120, int(e.life)))
				def.vel = Vector2.ZERO


func _tick_turret(e: Dictionary, def: Fighter) -> void:
	e.cd -= 1
	e.dir = _dir_to(e, def)
	if e.cd > 0 or def.state == Fighter.S.KO or e.t < e.spec.arm:
		return
	if absf(def.pos.x - e.pos.x) > e.spec.range:
		return
	var p: Dictionary = e.spec.projectile
	_append_projectile({
		"owner": e.owner,
		"atk": e.atk,
		"pos": Vector2(e.pos.x + e.dir * e.w * 0.5, e.pos.y - e.h * 0.7),
		"vel": Vector2(e.dir * p.speed, p.vy),
		"life": p.lifetime,
		"w": p.w,
		"h": p.h,
		"dir": e.dir,
		"color": p.color,
		"pierce": false,
		"clashable": p.get("clashable", null),
		"hit": false,
		"ents": {},
		"anim": e.owner.skin.get("projectiles", {}).get(str(e.atk.get("visual_key", e.atk.get("slot", ""))), e.owner.skin.get("projectiles", {}).get(str(e.atk.get("slot", "")), null)),
		"anim_t": 0,
		"max_life": p.lifetime,
	}, p)
	e.cd = e.spec.interval


func _discard_entity(e: Dictionary) -> void:
	# Las referencias de foco pueden vivir hasta el siguiente tick.
	e.life = 0
	if e.has("pilot") and is_instance_valid(e.pilot):
		e.pilot.queue_free()


func _clear_entities() -> void:
	for actor in [f1, f2]:
		if actor != null:
			actor.npc_focus = {}
	for e in entities:
		_discard_entity(e)
	entities.clear()


## El piloto usa los controles normales de Fighter. Solo dispone del golpe
## y la guardia, sin heredar scripts, fases ni invocaciones recursivas.
func _setup_ally(e: Dictionary) -> void:
	var pilot := Fighter.new()
	var d: Dictionary = e.owner.base_data.duplicate(false)
	var swing := CharDB._norm_attack({
		"kind": "melee", "damage": e.atk.damage, "startup": 10, "active": 6,
		"recovery": 16, "cooldown": e.spec.interval, "gain": 0,
		"hitbox": {"x": 0, "y": -e.h * 0.85, "w": e.w * 0.5 + 53, "h": e.h * 0.7}
	}, "ataque_1", [])
	d.merge({"id": "ally_" + str(d.id), "health": e.hp, "speed": e.spec.speed,
		"jump": 14.0, "w": e.w, "h": e.h, "flight": bool(e.spec.get("flight", false)), "phases": {},
		"hurtboxes": [], "slots": {"ataque_1": swing, "escudo": d.slots.escudo}}, true)
	d.erase("revive")
	d.erase("round_protection_ticks")
	pilot.setup(d, e.owner.index)
	pilot.fight = self
	pilot.opp = e.owner.opp
	pilot.reset_round(e.pos, e.dir)
	pilot.visible = false
	add_child(pilot)
	e["pilot"] = pilot
	e["brain"] = NpcBrain.new(7919 + e.seq)


func _tick_ally(e: Dictionary, def: Fighter) -> void:
	if def.state == Fighter.S.KO:
		return
	if not e.get("armed", false):
		if e.t < e.spec.arm:
			return
		e["armed"] = true
		if e.spec.get("flight", false):
			var flyer: Fighter = e.pilot
			var origin: Vector2 = flyer.pos
			flyer.flying = true
			flyer.state = Fighter.S.AIR
			flyer.vel = Vector2.ZERO
			flyer.pos.y = maxf(182.0, origin.y - 64.0)
			resolve_solid_motion(flyer, origin)
			flyer.sync_node()
	var pilot: Fighter = e.pilot
	pilot.health = e.hp
	var input: Dictionary = e.brain.think(pilot, def)
	if e.spec.get("ai", {}).get("mode", "engine") == "custom":
		var focus: Dictionary = pilot.npc_focus
		var goal: Vector2 = focus.get("pos", def.pos)
		var delta := goal - pilot.pos
		var near: bool = absf(delta.x) <= pilot.reach("ataque_1") and absf(delta.y) <= e.h
		var action := _companion_action(e, def, focus, near, "melee", true)
		if action != "":
			# Preserve NpcBrain's vertical flight/jump controls when custom
			# tactics choose an attack or horizontal movement.
			var vertical_inputs := {"vertical": input.get("vertical", 0.0), "jump": input.get("jump", false), "down": input.get("down", false)} if pilot.data.get("flight", false) else {}
			input = vertical_inputs
			match action:
				"attack": input["a1"] = true
				"approach": input["move"] = signf(delta.x)
				"retreat": input["move"] = -signf(delta.x)
				"guard": input["shield"] = true
				"follow_owner": input["move"] = signf(e.owner.pos.x - pilot.pos.x)
	pilot.record_input(input)
	pilot.tick(input)
	e.pos = pilot.pos
	e.dir = pilot.facing
	if pilot.state == Fighter.S.KO:
		e.hp = 0
		return
	var action: String = {Fighter.S.ATTACK: "attack", Fighter.S.WALK: "walk", Fighter.S.GUARD: "guard"}.get(pilot.state, "idle")
	if pilot.flying:
		if pilot.state == Fighter.S.ATTACK and e.spec.animations.has("fly_attack"):
			action = "fly_attack"
		elif pilot.state != Fighter.S.ATTACK:
			action = "fly"
	var fallback := str(e.atk.get("visual_key", e.atk.slot))
	var key: String = str(e.spec.animations.get(action, e.spec.animations.get("idle", fallback)))
	var art: Dictionary = e.atk.get("_copy_entity_art", e.owner.skin.get("entities", {}))
	e.anim = art.get(key, art.get(str(e.atk.get("_copy_source_slot", fallback))))
	e["anim_t"] = pilot.atk_frame if pilot.state == Fighter.S.ATTACK else e.t
	var target: Dictionary = pilot.npc_focus
	if not target.is_empty() and target.owner == e.owner.opp and target.hp > 0.0 and target.life > 0 and _targetable(target):
		if pilot.is_active() and pilot.atk_hits < pilot.attack.max_hits and (pilot.atk_hits == 0 or pilot.atk_frame - pilot.atk_last_hit >= pilot.attack.rehit):
			var box := Combat.world_hitbox(pilot.pos, pilot.facing, pilot.attack.hitbox)
			if box.intersects(entity_rect(target)):
				pilot.atk_hits += 1
				pilot.atk_last_hit = pilot.atk_frame
				_damage_entity(target, _damage_sum(e.atk) * hex_power(pilot))
		return
	if _melee_check(pilot, def) != null:
		pilot.atk_hits += 1
		pilot.atk_last_hit = pilot.atk_frame
		_apply_hit(e.owner, def, e.atk, e.dir, false, pilot)


## Invocación de alcance: camina, carga y mantiene un rayo visible. El rayo
## toca el primer obstáculo real; sus pulsos usan el intervalo normal de la entidad.
func _summon_ray_art(e: Dictionary, state_name: String, age: int) -> void:
	var art: Dictionary = e.atk.get("_copy_entity_art", e.owner.skin.get("entities", {}))
	var fallback := str(e.atk.get("_copy_source_slot", e.atk.get("visual_key", e.atk.slot)))
	var key := str(e.spec.animations.get(state_name, fallback))
	e.anim = art.get(key, art.get(fallback, e.get("anim", null)))
	e["anim_t"] = age


func _ray_intersection(start: Vector2, finish: Vector2, box: Rect2) -> float:
	if box.has_point(start):
		return 0.0
	return _sweep_point(start, finish - start, box).x


func _reflect_summon_ray(e: Dictionary, def: Fighter, start: Vector2, at: Vector2) -> void:
	_on_reflect(e.owner, def, e.atk, at)
	var reflected := _reflected_attack(e.atk, def)
	var direction := (start - at).normalized() if start.distance_squared_to(at) > 0.01 else Vector2(-e.dir, 0)
	var finish := at + _reflection_direction(def, direction) * 1500.0
	var delay := int(def.data.slots.escudo.get("reflect_delay_ticks", 0))
	if delay > 0:
		if pending_reflected_beams.size() >= 32:
			pending_reflected_beams.pop_front()
		pending_reflected_beams.append({"attacker": e.owner, "defender": def, "atk": reflected, "start": finish, "at": at, "source_pos": e.pos, "ready_tick": tick_count + delay, "angled": float(def.data.slots.escudo.get("reflect_angle_degrees", 0.0)) > 0.0, "summon": e})
	else:
		_return_reflected_summon_ray(e, reflected, finish, at)


func _return_reflected_summon_ray(e: Dictionary, reflected: Dictionary, finish: Vector2, at: Vector2) -> void:
	if phase != "fight" or e.hp <= 0 or e.life <= 0:
		return
	var contact := _ray_intersection(at, finish, entity_rect(e).grow(4.0))
	var end := at.lerp(finish, contact) if contact != INF else finish
	if reflected_beams.size() >= 12:
		reflected_beams.pop_front()
	reflected_beams.append({"start": at, "finish": end, "color": reflected.color, "life": 10, "max": 10})
	if contact != INF:
		_damage_entity(e, _damage_sum(reflected))


func _step_ray_summon(e: Dictionary, dx: float) -> void:
	var nx := clampf(e.pos.x + dx, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	var ground := ground_point(nx, e.pos.y)
	var destination := ground if is_equal_approx(ground.x, nx) else Vector2(nx, e.pos.y)
	e.pos = _sweep_solid_body(e.pos, destination, e.w, e.h)


func _ray_target_point(def: Fighter, target: Dictionary) -> Vector2:
	if not target.is_empty():
		return entity_rect(target).get_center()
	# A merged hurtbox can contain empty space between modular parts.
	# Select the real part nearest the middle of the rival, not the gap.
	var center := def.hurtbox().get_center()
	var point := center
	var best := INF
	for part in def.hurtbox_parts():
		var candidate: Vector2 = part.rect.get_center()
		var distance := candidate.distance_squared_to(center)
		if distance < best:
			best = distance
			point = candidate
	return point


func _ray_summon_melee(e: Dictionary, def: Fighter, target: Dictionary, remaining: int) -> bool:
	if not e.spec.ray.has("melee"):
		return false
	var cfg: Dictionary = e.spec.ray.melee
	var swing := int(e.get("ray_melee_remaining", 0))
	var cd := maxi(0, int(e.get("ray_melee_cd", 0)) - 1)
	e["ray_melee_cd"] = cd
	var box := entity_rect(e).grow(float(cfg.reach))
	var near := entity_rect(target).intersects(box) if not target.is_empty() else def.hurtbox_intersects(box)
	# Never start a swing that delays the next ray.
	if swing <= 0 and cd == 0 and near and remaining >= int(cfg.frames):
		swing = int(cfg.frames)
		e["ray_melee_alt"] = not bool(e.get("ray_melee_alt", true))
		e["ray_melee_cd"] = int(cfg.interval)
	if swing <= 0:
		return false
	var elapsed := int(cfg.frames) - swing
	_summon_ray_art(e, "melee_alt" if e.get("ray_melee_alt", false) else "melee", elapsed)
	if elapsed == floori(float(cfg.frames) * 0.5) and near:
		var origin := entity_rect(e).get_center()
		var goal := _ray_target_point(def, target)
		var barrier: Dictionary = {}
		var nearest := INF
		for other in entities:
			if _is_solid_block(other) and other.hp > 0 and other.life > 0 and box.intersects(entity_rect(other)):
				var t := _ray_intersection(origin, goal, entity_rect(other))
				if t < nearest:
					nearest = t
					barrier = other
		if not barrier.is_empty():
			_damage_entity(barrier, float(cfg.damage) * hex_power(e.owner))
		elif not target.is_empty():
			_damage_entity(target, float(cfg.damage) * hex_power(e.owner))
		else:
			# Bounded physical attack: no borrowed ray effects or energy reflection.
			var hit := {"id": "summon_melee", "slot": e.atk.slot, "kind": "melee",
				"damage": [{"type": "blunt", "amount": float(cfg.damage)}],
				"gain": 0.0, "effects": [], "hitstun": 8, "hitstop": 0,
				"knockback": Vector2(1.0, 0.0), "color": e.color}
			_apply_hit(e.owner, def, hit, e.dir, false)
	e["ray_melee_remaining"] = swing - 1
	return true


func _tick_summon_ray(e: Dictionary, def: Fighter) -> void:
	e["ray_visible"] = false
	if def.state == Fighter.S.KO:
		return
	if e.t < int(e.spec.arm):
		_summon_ray_art(e, "idle", int(e.t))
		return
	var ray: Dictionary = e.spec.ray
	var target := _companion_target(e, def, int(e.get("target_seq", -1)))
	e["target_seq"] = int(target.get("seq", -1))
	var target_pos := _ray_target_point(def, target)
	var direction := 1 if target_pos.x > e.pos.x else (-1 if target_pos.x < e.pos.x else int(e.dir))
	e.dir = direction
	e["ai_guard"] = false
	var mode := str(e.get("ray_mode", "idle"))
	var remaining := int(e.get("ray_remaining", 0))
	if mode == "cooldown":
		remaining -= 1
		if remaining <= 0:
			mode = "idle"
			e["ray_melee_remaining"] = 0
	if mode == "idle":
		var action := _companion_action(e, def, target, false, "ray_ready")
		var mouth: Vector2 = e.pos + Vector2(direction * float(ray.origin_x), float(ray.origin_y))
		if action in ["ray", "attack"] and mouth.distance_to(target_pos) <= float(e.spec.range) - 12.0:
			mode = "charge"
			remaining = int(ray.charge)
		else:
			_companion_move_or_guard(e, action, direction)
	# Keep the muzzle in front of the character, not inside/behind the target.
	# Advance or retreat only as needed; do not postpone the charged ray.
	if mode in ["charge", "fire"] and float(ray.get("min_distance", 0.0)) > 0.0:
		var gap := absf(target_pos.x - e.pos.x)
		var minimum := float(ray.min_distance)
		if gap < minimum:
			_step_ray_summon(e, -direction * minf(float(e.spec.speed), minimum - gap))
	if mode == "charge":
		_summon_ray_art(e, "charge", int(ray.charge) - remaining)
		remaining -= 1
		if remaining <= 0:
			mode = "fire"
			remaining = int(ray.duration)
	if mode == "fire":
		var start: Vector2 = e.pos + Vector2(direction * float(ray.origin_x), float(ray.origin_y))
		var delta := target_pos - start
		# Aim forward even at point blank: a beam must never go through its own body.
		var aim := delta.normalized() if delta.length_squared() > 0.01 else Vector2(direction, 0)
		if aim.x * direction <= 0.0:
			aim = Vector2(direction * 0.12, clampf(aim.y, -1.0, 1.0)).normalized()
		var finish := start + aim * float(e.spec.range)
		var nearest := INF
		var hit_entity: Dictionary = {}
		var hits_fighter := false
		for other in entities:
			if other.seq == e.seq or other.hp <= 0 or other.life <= 0:
				continue
			if not _is_solid_block(other) and (other.owner == e.owner or not _targetable(other)):
				continue
			var hit := _ray_intersection(start, finish, entity_rect(other).grow(float(ray.width) * 0.25))
			if hit < nearest:
				nearest = hit
				hit_entity = other
		for part in def.hurtbox_parts():
			var hit := _ray_intersection(start, finish, part.rect.grow(float(ray.width) * 0.25))
			if hit < nearest:
				nearest = hit
				hit_entity = {}
				hits_fighter = true
		var end := start.lerp(finish, nearest) if nearest != INF else finish
		e["ray_visible"] = true
		e["ray_start"] = start
		e["ray_end"] = end
		e["ray_contact"] = nearest != INF
		var elapsed := int(ray.duration) - remaining
		_summon_ray_art(e, "attack", elapsed)
		if elapsed % int(e.spec.interval) == 0:
			if not hit_entity.is_empty():
				_damage_entity(hit_entity, _damage_sum(e.atk) * hex_power(e.owner))
			elif hits_fighter:
				var beam_dir := 1 if aim.x >= 0.0 else -1
				if _can_reflect(def, e.atk, beam_dir, true):
					_reflect_summon_ray(e, def, start, end)
				else:
					_apply_hit(e.owner, def, e.atk, beam_dir, false)
		remaining -= 1
		if remaining <= 0:
			mode = "cooldown"
			remaining = int(ray.cooldown)
	elif mode == "cooldown":
		var reach := float(ray.get("melee", {}).get("reach", 0.0))
		var box := entity_rect(e).grow(reach)
		var near := entity_rect(target).intersects(box) if not target.is_empty() else def.hurtbox_intersects(box)
		var action := _companion_action(e, def, target, near, "ray_cooldown")
		var continuing := int(e.get("ray_melee_remaining", 0)) > 0
		if not ((action == "attack" or continuing) and _ray_summon_melee(e, def, target, remaining)):
			_companion_move_or_guard(e, action, direction)
	e["ray_mode"] = mode
	e["ray_remaining"] = remaining


func _companion_move_or_guard(e: Dictionary, action: String, direction: int) -> void:
	e["ai_guard"] = action == "guard"
	var dx := 0.0
	match action:
		"approach", "ray": dx = direction * float(e.spec.speed)
		"retreat": dx = -direction * float(e.spec.speed)
		"follow_owner":
			var gap: float = e.owner.pos.x - e.pos.x
			if absf(gap) > 45.0:
				dx = signf(gap) * minf(float(e.spec.speed), absf(gap) - 45.0)
	if dx != 0.0:
		_step_ray_summon(e, dx)
	_summon_ray_art(e, "walk" if dx != 0.0 else ("guard" if e.ai_guard else "idle"), int(e.t))


func _tick_summon(e: Dictionary, def: Fighter) -> void:
	if e.spec.has("ray"):
		_tick_summon_ray(e, def)
		return
	if e.has("pilot"):
		_tick_ally(e, def)
		return
	e.cd -= 1
	if def.state == Fighter.S.KO:
		return
	var target := _companion_target(e, def, int(e.get("target_seq", -1)))
	e["target_seq"] = int(target.get("seq", -1))
	var target_pos: Vector2 = target.get("pos", def.pos)
	var target_width: float = float(target.get("w", def.data.w))
	e.dir = 1 if target_pos.x >= e.pos.x else -1
	var reach_x: float = e.w * 0.5 + target_width * 0.5 - 6.0
	var near := absf(target_pos.x - e.pos.x) <= reach_x or (entity_rect(target).intersects(entity_rect(e).grow(14.0)) if not target.is_empty() else def.hurtbox_intersects(entity_rect(e).grow(14.0)))
	var action := _companion_action(e, def, target, near, "melee")
	_companion_move_or_guard(e, action, e.dir)
	if e.cd > 0 or action not in ["attack", "approach"]:
		return
	if not target.is_empty():
		if entity_rect(target).intersects(entity_rect(e).grow(14.0)):
			_damage_entity(target, _damage_sum(e.atk) * hex_power(e.owner))
			e.cd = e.spec.interval
			_summon_ray_art(e, "attack", 0)
		return
	if def.hurtbox_intersects(entity_rect(e).grow(14.0)):
		var r := _apply_hit(e.owner, def, e.atk, e.dir, false)
		if r != "skip":
			e.cd = e.spec.interval
			_summon_ray_art(e, "attack", 0)


## Los ataques cuerpo a cuerpo del rival dañan muros, torretas e invocaciones.
func _melee_vs_entity(e: Dictionary, def: Fighter) -> void:
	if e.melee_cd > 0 or not def.is_active() or def.attack.kind != "melee" or def.attack.has("beam_config"):
		return
	var box := Combat.world_hitbox(def.pos, def.facing, def.attack.hitbox)
	if box.intersects(entity_rect(e)):
		var charge := _release_guard_energy(def, def.attack, entity_rect(e).get_center())
		_damage_entity(e, _damage_sum(def.attack) * hex_power(def) * (1.0 + charge))
		e.melee_cd = 12


func add_spark(pos: Vector2, color: Color, rad: float, text: String = "") -> void:
	if sparks.size() >= MAX_SPARKS:
		sparks.pop_front()
	sparks.append({"pos": pos, "color": color, "t": 22, "dur": 22, "rad": rad, "text": text})


func _tick_sparks() -> void:
	var write_index := 0
	for read_index in range(sparks.size()):
		var s: Dictionary = sparks[read_index]
		s.t -= 1
		if s.t > 0:
			sparks[write_index] = s
			write_index += 1
	sparks.resize(write_index)



## Partículas declarativas: sin scripts externos, con topes y trayectoria determinista.
## spread es el arco total en radianes; speed/gravity se expresan por tick.
func emit_particles(at: Vector2, color: Color, count: int, life: int = 36, speed: float = 3.0, gravity: float = 0.08, size: float = 3.0, spread: float = TAU) -> int:
	var safe_count := clampi(count, 1, MAX_PARTICLES_PER_EFFECT)
	var safe_life := clampi(life, 2, 180)
	var safe_speed := clampf(speed, 0.0, 24.0)
	var safe_gravity := clampf(gravity, -1.5, 1.5)
	var safe_size := clampf(size, 0.5, 12.0)
	var safe_spread := clampf(spread, 0.0, TAU)
	var emitted := 0
	for i in range(safe_count):
		if particles.size() >= MAX_PARTICLES:
			break
		var angle := -safe_spread * 0.5 + safe_spread * (float(i) + 0.5) / float(safe_count)
		angle += float(tick_count % 97) * 0.013
		var velocity := Vector2(cos(angle), sin(angle)) * safe_speed
		particles.append({"pos": at, "vel": velocity, "gravity": safe_gravity,
			"life": safe_life, "max": safe_life, "size": safe_size, "color": color})
		emitted += 1
	return emitted


## Auras ligadas al luchador: se actualizan con su posición, sin tocar la simulación.
func add_aura(who: Fighter, color: Color, radius: float = 54.0, intensity: float = 0.55, duration: int = 300, pulse: float = 0.08) -> bool:
	if who == null or who.state == Fighter.S.KO:
		return false
	var owner_count := 0
	for aura in auras:
		if aura.owner == who:
			owner_count += 1
	if owner_count >= 4:
		return false
	if auras.size() >= 8:
		return false
	var safe_duration := clampi(duration, 1, 3600)
	auras.append({"owner": who, "pos": who.pos, "color": color,
		"radius": clampf(radius, 12.0, 180.0), "intensity": clampf(intensity, 0.05, 0.9),
		"life": safe_duration, "max": safe_duration, "pulse": clampf(pulse, 0.0, 0.5)})
	return true


func _tick_auras() -> void:
	var write_index := 0
	for read_index in range(auras.size()):
		var aura: Dictionary = auras[read_index]
		var owner: Fighter = aura.owner
		if owner == null or owner.state == Fighter.S.KO:
			continue
		aura.pos = owner.pos - Vector2(0.0, owner.data.h * 0.48)
		aura.life -= 1
		if aura.life > 0:
			auras[write_index] = aura
			write_index += 1
	auras.resize(write_index)


func _tick_particles() -> void:
	var write_index := 0
	for read_index in range(particles.size()):
		var particle: Dictionary = particles[read_index]
		particle.vel.y += particle.gravity
		particle.pos += particle.vel
		particle.life -= 1
		if particle.life > 0:
			particles[write_index] = particle
			write_index += 1
	particles.resize(write_index)


## API ambiental segura para paquetes .CHA. Las acciones se validan y limitan en CharDB.
func heal_all(ratio: float, source) -> void:
	for fighter in [f1, f2]:
		if fighter != null and fighter.state != Fighter.S.KO and (source == null or fighter == source or fighter == source.opp):
			fighter.health = minf(fighter.max_health, fighter.health + fighter.max_health * clampf(ratio, 0.0, 1.0))
			add_spark(Vector2(fighter.pos.x, fighter.pos.y - fighter.data.h), Color("#7bd957"), 1.0, "CURACIÓN")


func heal_area(center: Vector2, radius: float, ratio: float, source) -> void:
	for fighter in [f1, f2]:
		if fighter == null or fighter.state == Fighter.S.KO or fighter.pos.distance_to(center) > radius:
			continue
		if source != null and fighter != source and fighter != source.opp:
			continue
		fighter.health = minf(fighter.max_health, fighter.health + fighter.max_health * clampf(ratio, 0.0, 1.0))
		add_spark(Vector2(fighter.pos.x, fighter.pos.y - fighter.data.h), Color("#7bd957"), 0.9, "SANACIÓN")


func set_stage_theme(theme: String) -> void:
	if ["night", "sunset", "storm", "void", "forest"].has(theme):
		stage_theme = theme
		add_spark(Vector2(640, 360), Color("#9fe8ff"), 1.2, "ESCENARIO ALTERADO")


func shake_zone(center: Vector2, radius: float, strength: float, frames: int) -> void:
	if zone_shakes.size() >= 16:
		zone_shakes.pop_front()
	zone_shakes.append({"center": center, "radius": radius, "strength": strength, "life": frames, "max": frames})


func _tick_zone_shakes() -> void:
	var write_index := 0
	for read_index in range(zone_shakes.size()):
		var effect: Dictionary = zone_shakes[read_index]
		effect.life -= 1
		if effect.life > 0:
			zone_shakes[write_index] = effect
			write_index += 1
	zone_shakes.resize(write_index)


func emit_visual_event(at: Vector2, event_kind: String, color: Color, size: float, duration: int) -> void:
	if not ["ring", "burst", "lightning", "smoke", "shards", "glitch"].has(event_kind):
		return
	if visual_events.size() >= 64:
		visual_events.pop_front()
	var safe_duration := clampi(duration, 4, 180)
	visual_events.append({"kind": event_kind, "pos": at, "color": color, "size": clampf(size, 8.0, 220.0), "life": safe_duration, "max": safe_duration})


func emit_shockwave(at: Vector2, color: Color, radius: float, duration: int, thickness: float = 8.0) -> bool:
	if shockwaves.size() >= 32:
		return false
	var safe_duration := clampi(duration, 4, 90)
	shockwaves.append({"pos": at, "color": color, "radius": clampf(radius, 16.0, 360.0),
		"thickness": clampf(thickness, 2.0, 40.0), "life": safe_duration, "max": safe_duration})
	return true


func _tick_shockwaves() -> void:
	var write_index := 0
	for read_index in range(shockwaves.size()):
		var wave: Dictionary = shockwaves[read_index]
		wave.life -= 1
		if wave.life > 0:
			shockwaves[write_index] = wave
			write_index += 1
	shockwaves.resize(write_index)


func _tick_visual_events() -> void:
	var write_index := 0
	for read_index in range(visual_events.size()):
		var effect: Dictionary = visual_events[read_index]
		effect.life -= 1
		if effect.life > 0:
			visual_events[write_index] = effect
			write_index += 1
	visual_events.resize(write_index)


func add_afterimages(who: Fighter, count: int, duration: int, color: Color) -> void:
	if who == null:
		return
	for i in range(clampi(count, 1, 8)):
		if afterimages.size() >= 64:
			afterimages.pop_front()
		var offset := float(i + 1) * 13.0 * float(who.facing)
		afterimages.append({"pos": who.pos - Vector2(offset, 0), "w": who.data.w, "h": who.data.h,
			"color": color, "life": duration, "max": duration, "facing": who.facing})


func portal_teleport(who: Fighter, caster: Fighter, mode: String, offset: float) -> void:
	if who == null or who.motion_locked():
		return
	var origin: Vector2 = who.pos
	var destination := origin
	if mode == "behind_enemy" and who.opp != null:
		destination.x = who.opp.pos.x - who.opp.facing * 82.0
	else:
		var dir := caster.facing if caster != null else who.facing
		destination.x += dir * offset
	destination.x = clampf(destination.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	_add_portal(origin, Color("#a78bfa"))
	who.pos = destination
	resolve_solid_motion(who, origin)
	destination = who.pos
	who.vel = Vector2.ZERO
	who.sync_node()
	_add_portal(destination, Color("#9fe8ff"))


func _add_portal(at: Vector2, color: Color) -> void:
	if portal_fx.size() >= 16:
		portal_fx.pop_front()
	portal_fx.append({"pos": at, "color": color, "life": 28, "max": 28})
	add_spark(at, color, 1.1, "")


const CINEMATIC_STAGE_CENTER := Vector2(640, 360)


func start_cinematic(frames: int, label: String, owner: Fighter = null, options: Dictionary = {}, bound_cast: bool = false) -> bool:
	# Only one shared camera. First action wins until it completes; no
	# stacking, recursive playback or script refresh every combat tick.
	if phase != "fight" or cinematic_t > 0:
		return false
	if owner != null and owner != f1 and owner != f2:
		return false
	cinematic_frames = clampi(frames, 10, 600 if not options.get("legacy", true) else 240)
	cinematic_t = cinematic_frames
	cinematic_age = 0
	cinematic_label = label.substr(0, 32)
	cinematic_owner = owner
	cinematic_camera = options.get("camera", []).duplicate(true)
	cinematic_letterbox = bool(options.get("letterbox", true))
	cinematic_legacy = bool(options.get("legacy", true))
	cinematic_cancel_bound = bound_cast and bool(options.get("cancel_on_interrupt", true))
	cinematic_art_key = str(options.get("art", ""))
	cinematic_art_data = {}
	if owner != null and CharDB.CINEMATIC_ART_KEYS.has(cinematic_art_key):
		var art = owner.skin.get("effects", {}).get(cinematic_art_key, null)
		if art != null:
			cinematic_art_data = art
	cinematic_art_opacity = clampf(float(options.get("art_opacity", 1.0)), 0.0, 1.0)
	_start_cinematic_audio(owner, str(options.get("audio", cinematic_art_key)))
	# The base package must authorize time even for copied/mirrored scripts.
	# A per-round shared budget also bounds repeated valid cutscenes.
	cinematic_pause_remaining = 0
	if owner != null and owner.base_data.get("permissions", []).has("time"):
		cinematic_pause_remaining = clampi(int(options.get("pause_frames", 0)), 0, mini(120, mini(cinematic_frames, cinematic_pause_budget)))
	_update_presentation_transform()
	if cinematic_overlay != null:
		cinematic_overlay.queue_redraw()
	return true


func cancel_cinematic(owner: Fighter = null) -> void:
	if owner != null and cinematic_owner != owner:
		return
	_stop_cinematic_audio()
	cinematic_t = 0
	cinematic_label = ""
	cinematic_frames = 0
	cinematic_age = 0
	cinematic_owner = null
	cinematic_camera.clear()
	cinematic_letterbox = true
	cinematic_legacy = true
	cinematic_cancel_bound = false
	cinematic_art_data = {}
	cinematic_art_key = ""
	cinematic_art_opacity = 1.0
	cinematic_pause_remaining = 0
	transform = Transform2D.IDENTITY
	if cinematic_overlay != null:
		cinematic_overlay.queue_redraw()


# A dedicated scene-owned player, not a member of the battle voice pool.
# Reuse a single node; no finished callback can target a later cutscene.
func _start_cinematic_audio(owner: Fighter, event: String) -> void:
	_stop_cinematic_audio()
	if owner == null or not CharDB.CINEMATIC_AUDIO_KEYS.has(event):
		return
	cinematic_audio_key = event
	if Game.voice_volume <= 0.001 or sfx == null:
		return
	var stream := sfx.choose_event_audio(_event_sounds(owner, event), event)
	if stream == null:
		return
	if not is_instance_valid(cinematic_audio_player):
		cinematic_audio_player = AudioStreamPlayer.new()
		cinematic_audio_player.name = "CinematicAudio"
		cinematic_audio_player.max_polyphony = 1
		cinematic_audio_player.bus = &"Master"
		add_child(cinematic_audio_player)
	cinematic_audio_player.stream = stream
	cinematic_audio_player.pitch_scale = 1.0
	cinematic_audio_player.volume_db = linear_to_db(Game.voice_volume)
	cinematic_audio_player.play()


func _stop_cinematic_audio() -> void:
	cinematic_audio_key = ""
	if is_instance_valid(cinematic_audio_player):
		# stop does not wait for a signal, and releasing the stream prevents
		# holding old package data after expiry, KO or scene transition.
		cinematic_audio_player.stop()
		cinematic_audio_player.stream = null


func cancel_cinematic_interrupt(owner: Fighter) -> void:
	if cinematic_cancel_bound and cinematic_owner == owner:
		cancel_cinematic(owner)


func _tick_cinematic() -> bool:
	if cinematic_t <= 0:
		return false
	if phase != "fight" or (cinematic_owner != null and cinematic_owner.state == Fighter.S.KO):
		cancel_cinematic()
		return false
	var pause := cinematic_pause_remaining > 0 and cinematic_pause_budget > 0
	if pause:
		cinematic_pause_remaining -= 1
		cinematic_pause_budget -= 1
	cinematic_age += 1
	cinematic_t -= 1
	if cinematic_t <= 0:
		cancel_cinematic()
	return pause


func _cinematic_target(shot: Dictionary) -> Vector2:
	var point := CINEMATIC_STAGE_CENTER
	if is_instance_valid(cinematic_owner):
		var owner_point := cinematic_owner.pos - Vector2(0, float(cinematic_owner.data.h) * 0.5)
		var foe_point := owner_point
		if is_instance_valid(cinematic_owner.opp):
			foe_point = cinematic_owner.opp.pos - Vector2(0, float(cinematic_owner.opp.data.h) * 0.5)
		match str(shot.get("target", "stage")):
			"self": point = owner_point
			"enemy": point = foe_point
			"both": point = (owner_point + foe_point) * 0.5
	return point + Vector2(float(shot.get("offset_x", 0.0)), float(shot.get("offset_y", 0.0)))


func _cinematic_ease(k: float, mode: String) -> float:
	match mode:
		"smooth": return k * k * (3.0 - 2.0 * k)
		"in": return k * k
		"out": return 1.0 - (1.0 - k) * (1.0 - k)
	return k


func _cinematic_camera_pose() -> Dictionary:
	var pose := {"center": CINEMATIC_STAGE_CENTER, "zoom": 1.0, "rotation": 0.0}
	if cinematic_t <= 0 or cinematic_camera.is_empty():
		return pose
	var previous: Dictionary = cinematic_camera[0]
	var next: Dictionary = previous
	for shot in cinematic_camera:
		next = shot
		if int(shot.at) >= cinematic_age:
			break
		previous = shot
	var span := int(next.at) - int(previous.at)
	var k := 0.0 if span <= 0 else clampf(float(cinematic_age - int(previous.at)) / float(span), 0.0, 1.0)
	k = _cinematic_ease(k, str(next.get("ease", "smooth")))
	var center := _cinematic_target(previous).lerp(_cinematic_target(next), k)
	var zoom := lerpf(float(previous.get("zoom", 1.0)), float(next.get("zoom", 1.0)), k)
	var degrees := lerpf(float(previous.get("rotation", 0.0)), float(next.get("rotation", 0.0)), k)
	var angle := deg_to_rad(degrees)
	# Clamp to painted stage where possible, allowing an intentional dark
	# matte outside the arena on very wide/tilted shots.
	var extent := Vector2(absf(cos(angle)) * 640.0 + absf(sin(angle)) * 360.0,
		absf(sin(angle)) * 640.0 + absf(cos(angle)) * 360.0) / zoom
	var margin := Vector2(maxf(0.0, 640.0 - extent.x), maxf(0.0, 360.0 - extent.y))
	center = center.clamp(CINEMATIC_STAGE_CENTER - margin, CINEMATIC_STAGE_CENTER + margin)
	return {"center": center, "zoom": zoom, "rotation": degrees}


func _cinematic_world_transform(pose: Dictionary) -> Transform2D:
	var camera_basis := Transform2D(deg_to_rad(float(pose.rotation)), Vector2.ZERO).scaled_local(Vector2.ONE * float(pose.zoom))
	camera_basis.origin = CINEMATIC_STAGE_CENTER - camera_basis * Vector2(pose.center)
	return camera_basis


func _update_presentation_transform(shake_offset: Vector2 = Vector2.ZERO) -> void:
	if phase == "victory" and victory != null:
		transform = _victory_camera()
		return
	# Root contains only the 2D arena and world actors/FX. A CanvasLayer
	# ignores this CanvasItem transform, keeping the HUD and overlay fixed.
	if phase == "versus" and _presentation_index > 0:
		var zoom := _entry_zoom
		var center := _entry_camera_center
		if _presentation_index == 3:
			var k := smoothstep(0.0, 1.0, float(_presentation_frame) / float(VS_END_FRAMES))
			zoom = lerpf(zoom, 1.0, k)
			center = center.lerp(CINEMATIC_STAGE_CENTER, k)
		transform = _cinematic_world_transform({"center": center, "zoom": zoom, "rotation": 0.0})
		return
	if cinematic_t <= 0 or cinematic_camera.is_empty():
		var normal := Transform2D.IDENTITY
		normal.origin = shake_offset
		if transform != normal:
			transform = normal
		return
	var camera_transform := _cinematic_world_transform(_cinematic_camera_pose())
	camera_transform.origin += shake_offset
	transform = camera_transform


## JSON-ready camera state for replays, previews, and deterministic tests.
## World coordinates 1280x720; transform basis columns and then origin.
func cinematic_view_state() -> Dictionary:
	var pose := _cinematic_camera_pose()
	var t := _cinematic_world_transform(pose)
	var active := cinematic_t > 0
	var amount := clampf(float(cinematic_t) / 18.0, 0.0, 1.0) if active else 0.0
	var rect := Rect2()
	var frame := 0
	var alpha := 0.0
	if active and not cinematic_art_data.is_empty():
		var dims := Vector2(float(cinematic_art_data.fw), float(cinematic_art_data.fh))
		var fit := minf(1280.0 / maxf(1.0, dims.x), 720.0 / maxf(1.0, dims.y))
		rect.size = dims * fit
		rect.position = CINEMATIC_STAGE_CENTER - rect.size * 0.5
		frame = int(float(cinematic_age) * float(cinematic_art_data.fps) / 60.0)
		frame = frame % int(cinematic_art_data.frames) if cinematic_art_data.loop else mini(frame, int(cinematic_art_data.frames) - 1)
		alpha = cinematic_art_opacity * minf(1.0, float(cinematic_t) / 8.0)
	return {"active": active, "age": cinematic_age, "frames": cinematic_frames,
		"center": [pose.center.x, pose.center.y], "zoom": pose.zoom, "rotation": pose.rotation,
		"transform": [t.x.x, t.x.y, t.y.x, t.y.y, t.origin.x, t.origin.y],
		"letterbox_amount": amount if cinematic_letterbox else 0.0,
		"title": cinematic_label, "title_visible": active and cinematic_t > 24 and cinematic_label != "",
		"title_y": 360 if cinematic_legacy else 640,
		"art": cinematic_art_key if not cinematic_art_data.is_empty() else "", "art_frame": frame, "art_alpha": alpha,
		"art_rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		"pause_remaining": cinematic_pause_remaining,
		"audio": cinematic_audio_key,
		"audio_playing": is_instance_valid(cinematic_audio_player) and cinematic_audio_player.playing}


func _tick_expiring_effects(effects: Array) -> void:
	var write_index := 0
	for read_index in range(effects.size()):
		var effect: Dictionary = effects[read_index]
		effect.life -= 1
		if effect.life > 0:
			effects[write_index] = effect
			write_index += 1
	effects.resize(write_index)


func _tick_visual_fx() -> void:
	if not beam_clash_burst.is_empty():
		beam_clash_burst.life -= 1
		if beam_clash_burst.life <= 0:
			beam_clash_burst.clear()
	_tick_expiring_effects(projectile_clash_bursts)
	_tick_expiring_effects(reflected_beams)
	_tick_expiring_effects(meteor_impacts)
	_tick_shockwaves()
	_tick_expiring_effects(afterimages)
	_tick_expiring_effects(portal_fx)



func break_structure(center: Vector2, radius: float) -> void:
	var chosen = null
	var best := radius
	for entity in entities:
		if entity.kind != "barrier" and entity.kind != "turret":
			continue
		var distance: float = entity.pos.distance_to(center)
		if distance <= best:
			best = distance
			chosen = entity
	if chosen != null:
		_damage_entity(chosen, maxf(chosen.hp, 1.0))
		add_spark(chosen.pos - Vector2(0, chosen.h * 0.5), Color("#ffb347"), 2.0, "¡DESTRUIDO!")


func spawn_structure(who: Fighter, width: float, height: float, hp: float, duration: int) -> void:
	if who == null or not _make_entity_room(who):
		return
	var x := clampf(who.pos.x + who.facing * 100.0, Game.STAGE_LEFT + width * 0.5, Game.STAGE_RIGHT - width * 0.5)
	var spec := {"hp": hp, "arm": 0, "interval": 60, "range": 0.0, "speed": 0.0, "projectile": {}, "color": Color("#8fd3ff")}
	var atk := {"id": "estructura_ambiental", "damage": [], "effects": [], "hitstun": 1, "knockback": Vector2.ZERO, "color": Color("#8fd3ff"), "slot": "ambiente"}
	_entity_seq += 1
	entities.append({"seq": _entity_seq, "owner": who, "atk": atk, "atk_id": "estructura_ambiental",
		"kind": "barrier", "spec": spec, "pos": Vector2(x, Game.GROUND_Y), "w": width, "h": height,
		"life": duration, "hp": hp, "t": 0, "cd": 0, "dir": who.facing, "melee_cd": 0,
		"flash": 0, "color": Color("#8fd3ff"), "anim": null})
	add_spark(Vector2(x, Game.GROUND_Y - height), Color("#8fd3ff"), 1.4, "ESTRUCTURA")


# ================================================================ rondas

func _end_round() -> void:
	# Puede detectarse el KO desde el tick normal o desde tiempo detenido.
	# La fase evita contar dos veces la misma ronda.
	if phase != "fight":
		return
	if relay != null and relay.holds_round():
		_stop_timestop()
		return
	beam_clash.clear()
	_stop_timestop()
	freeze_lock = 0
	hitstop = 0
	Engine.time_scale = 1.0

	var w := 0
	if f1.health <= 0.0 and f2.health <= 0.0:
		w = 0
	elif f1.health <= 0.0:
		w = 2
	elif f2.health <= 0.0:
		w = 1
	else:
		var r1 := f1.health / f1.max_health
		var r2 := f2.health / f2.max_health
		if relay != null: # por tiempo cuenta todo el equipo
			r1 = relay.team_ratio(0)
			r2 = relay.team_ratio(1)
		if absf(r1 - r2) < 0.001:
			w = 0
		elif r1 > r2:
			w = 1
		else:
			w = 2
	# La derrota, incluso por tiempo, habilita SOLO el siguiente asalto.
	# Empate, victoria o nueva escena de combate dejan el estado vacío.
	_saitama_comeback_pending = [false, false]
	if w > 0:
		wins[w - 1] += 1
		var loser: Fighter = f2 if w == 1 else f1
		if str(loser.base_data.get("id", "")) == "saitama":
			_saitama_comeback_pending[loser.index - 1] = true
	# En laboratorio/torneo la música calla solo cuando el combate ya tiene
	# ganador; las voces y efectos de victoria y derrota siguen aparte.
	if _ai_music_lifecycle and sfx != null and maxi(wins[0], wins[1]) >= Game.rounds_needed():
		sfx.stop_music()
	# Cada asalto aporta datos de ambos personajes, incluso en combates manuales.
	if AITraining != null and relay == null:
		AITraining.record_round(f1, f2, w)
		if Game.mode == "ai_tournament":
			tournament_next = AITraining.record_tournament_round(f1, f2, w, CharDB.ids())

	for f in [f1, f2]:
		if f.health <= 0.0 and f.state != Fighter.S.KO:
			f.ko(-f.facing)
		# No dejar ataques cargando, buffers ni scripts pendientes durante el intermedio.
		f.attack = null
		f.buffer.clear()
		f.vel = Vector2.ZERO
		if f.random_phase_active:
			f.finish_random_phase()
		if f.roster_mirror_t > 0:
			f.end_roster_mirror()
		if f.state != Fighter.S.KO:
			f.state = Fighter.S.IDLE
		f.sync_node()
		if f.state == Fighter.S.KO or (w != 0 and f.index != w):
			f.begin_defeat_pose()
		if f.runner != null:
			f.runner.reset()
		if sfx != null:
			# Incluye la derrota por tiempo y limpia cualquier voz tardía
			# antes de iniciar el diálogo del resultado. No toca al ganador.
			if f.state == Fighter.S.KO or (w != 0 and f.index != w):
				sfx.stop_owner_voices(f.get_instance_id())
			else:
				sfx.finish_round_voices(f.get_instance_id())

	# Ningún objeto o efecto de la ronda anterior debe sobrevivir al cambio de asalto.
	projectiles.clear()
	ultimate_fields.clear()
	meteor_impacts.clear()
	stage_events.items.clear()
	stage_events.banner_ticks = 0
	stage_gravity = float(stage.get("gravity", 1.0))
	reflected_beams.clear()
	pending_reflected_beams.clear()
	_clear_entities()
	_stop_timestop()
	sparks.clear()
	particles.clear()
	auras.clear()
	afterimages.clear()
	portal_fx.clear()
	visual_events.clear()
	zone_shakes.clear()
	shockwaves.clear()
	cancel_cinematic()
	shake = 0.0

	if w == 0:
		msg = "EMPATE"
	else:
		var winner: Fighter = f1 if w == 1 else f2
		msg = "¡GANA %s!" % str(winner.data.get("name", "JUGADOR %d" % w)).to_upper()
	msg_t = 75
	phase = "round_end"
	_prepare_result_audio(w)
	# El nombre y la primera voz se disparan en el mismo tick del resultado.
	_tick_result_audio()
	if pause_btn != null:
		pause_btn.visible = false
	if ai_lab_panel != null:
		ai_lab_panel.visible = false
	# Intermedio corto y a velocidad normal: evita la pausa larga por cámara lenta de KO.
	phase_t = 75


## Las voces de resultado tienen una cola propia: victoria y, solo al
## finalizar ese clip, derrota. No dependen de la animación ni de la reserva SFX.
func _prepare_result_audio(winner: int) -> void:
	_stop_result_audio()
	_result_audio_clock_only = DisplayServer.get_name() == "headless" or Game.voice_volume <= 0.001
	# Una ronda intermedia (incluido doble KO) no es el resultado de la
	# partida. Solo el punto decisivo encola victoria y derrota.
	if sfx == null or winner == 0 or wins[winner - 1] < Game.rounds_needed():
		return
	var victor: Fighter = f1 if winner == 1 else f2
	var loser: Fighter = f2 if winner == 1 else f1
	_enqueue_result_voice(victor, "win")
	if loser.index != snap_defeated:
		_enqueue_result_voice(loser, "ko")


func _enqueue_result_voice(who: Fighter, event: String) -> void:
	var stream: AudioStream = sfx.choose_event_audio(_event_sounds(who, event), event)
	if stream != null:
		_result_audio_queue.append(stream)


func _start_next_result_voice() -> void:
	_result_audio_elapsed = 0
	_result_audio_length = 0.0
	if _result_audio_queue.is_empty():
		return
	var stream: AudioStream = _result_audio_queue.pop_front()
	_result_audio_length = stream.get_length()
	if _result_audio_clock_only:
		_result_audio_ticks = maxi(1, ceili(_result_audio_length * 60.0))
	else:
		_play_result_stream(stream)
	if sfx != null and Game.voice_volume > 0.001:
		sfx.played += 1


func _play_result_stream(stream: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.pitch_scale = 1.0
	player.volume_db = linear_to_db(maxf(0.001, Game.voice_volume))
	player.bus = &"Master"
	add_child(player)
	_result_audio_player = player
	player.finished.connect(_on_result_audio_finished.bind(player), CONNECT_ONE_SHOT)
	player.play()


func _on_result_audio_finished(player: AudioStreamPlayer) -> void:
	if player != _result_audio_player:
		return
	_result_audio_player = null
	if is_instance_valid(player):
		player.queue_free()


func _tick_result_audio() -> bool:
	if not _result_audio_started:
		_result_audio_started = true
		_start_next_result_voice()
		return _result_audio_player == null and _result_audio_ticks == 0 and _result_audio_queue.is_empty()
	if _result_audio_ticks > 0:
		_result_audio_ticks -= 1
		if _result_audio_ticks > 0:
			return false
	if is_instance_valid(_result_audio_player):
		_result_audio_elapsed += 1
		if _result_audio_player.playing or _result_audio_elapsed <= 2:
			return false
		# Si un dispositivo no inicia el sonido, esperar lo que faltaba del clip.
		# No hay límite artificial ni se recorta una voz que sigue en reproducción.
		var old := _result_audio_player
		_result_audio_player = null
		old.queue_free()
		_result_audio_ticks = maxi(0, ceili(_result_audio_length * 60.0) - _result_audio_elapsed)
		if _result_audio_ticks > 0:
			return false
	_start_next_result_voice()
	return _result_audio_player == null and _result_audio_ticks == 0 and _result_audio_queue.is_empty()


func _stop_result_audio() -> void:
	var old := _result_audio_player
	_result_audio_player = null
	if is_instance_valid(old):
		old.stop()
		old.queue_free()
	_result_audio_queue.clear()
	_result_audio_started = false
	_result_audio_clock_only = false
	_result_audio_ticks = 0
	_result_audio_elapsed = 0
	_result_audio_length = 0.0


func _advance_tournament() -> void:
	if tournament_next.is_empty():
		if AITraining != null:
			AITraining.stop_tournament()
		_to_select()
		return
	Game.p1_id = str(tournament_next.get("p1_id", ""))
	Game.p2_id = str(tournament_next.get("p2_id", ""))
	Game.p1_skin = ""
	Game.p2_skin = ""
	Game.p1_color = ""
	Game.p2_color = ""
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	Game.rounds_to_win = 1
	Game.unlimited_time = false
	Game.stage_id = "random"
	Game.match_seed = 0
	tournament_next.clear()
	Game.goto("fight")


func _stop_tournament() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if AITraining != null:
		AITraining.stop_tournament()
	Game.goto("select")


## Cinemática del ganador antes del menú de resultados.
func _start_victory() -> void:
	phase = "victory"
	msg = ""
	msg_t = 0
	shake = 0.0
	cancel_cinematic()
	var first: bool = wins[0] > wins[1]
	_victor = f1 if first else f2
	_victor_floor = _victor.pos.y
	_victor.facing = 1 if _victor.pos.x < 640.0 else -1
	victory = VictoryOverlay.new()
	victory.fight = self
	victory.winner_name = _victor.data.name
	var side := "JUGADOR %d" % _victor.index
	if Game.mode in ["ai_vs_ai"] or (not first and Game.mode == "npc"):
		side = "CPU"
	victory.subtitle = "%s  ·  %d - %d  ·  VIDA RESTANTE %d%%" % [side, wins[0] if first else wins[1], wins[1] if first else wins[0], ceili(100.0 * _victor.health / maxf(1.0, _victor.max_health))]
	victory.accent = Color("#ffd166") if first else Color("#7ec8ff")
	layer.add_child(victory)
	hud.visible = false


func _tick_victory() -> void:
	f1.advance_result_ko_visual()
	f2.advance_result_ko_visual()
	# El ganador celebra con saltos.
	var t: int = victory.age - 40
	if t >= 0 and _victor.state != Fighter.S.KO:
		_victor.pos.y = _victor_floor - absf(sin(t * 0.085)) * 46.0 * maxf(0.0, 1.0 - t / 260.0)
		_victor.anim_t += 1
		_victor.queue_redraw()
		if t % 37 == 0:
			emit_particles(_victor.pos - Vector2(0, 110), victory.accent, 16, 34, 6.0, 0.12)
	if victory.advance():
		_finish_victory()


func _finish_victory() -> void:
	_victor.pos.y = _victor_floor
	_victor.queue_redraw()
	victory.queue_free()
	victory = null
	hud.visible = true
	_match_end()
	_update_presentation_transform()


func _victory_camera() -> Transform2D:
	var k := smoothstep(0.0, 75.0, float(victory.age))
	var zoom := lerpf(1.0, 1.75, k)
	# El ganador queda centrado bajo el rótulo, sin salirse del escenario.
	var target := Vector2(640, 500)
	var focus := Vector2(_victor.pos.x, _victor_floor)
	var origin := target - focus * zoom
	origin.x = clampf(origin.x, 1280.0 - 1280.0 * zoom, 0.0)
	origin.y = clampf(origin.y, 720.0 - 720.0 * zoom, 0.0)
	return Transform2D(Vector2(zoom, 0), Vector2(0, zoom), origin)


func _match_end() -> void:
	phase = "match_end"
	# Cierre de seguridad: persiste el aprendizaje al finalizar la partida completa,
	# también en IA vs IA y aunque la última ronda haya terminado por empate.
	if AITraining != null and not AITraining.save_local():
		push_warning(AITraining.last_error)
	# La secuencia ya terminó. La música solo sigue en el resultado de un combate normal.
	var winner: String = f1.data.name if wins[0] > wins[1] else f2.data.name
	msg = "¡GANA %s!" % winner.to_upper()
	msg_t = 100000
	_show_menu("FIN DEL COMBATE", [
		["Revancha", _rematch],
		["Elegir personajes", _to_select],
	])



func _build_ai_lab() -> void:
	ai_lab_panel = PanelContainer.new()
	ai_lab_panel.name = "AILabControls"
	ai_lab_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport_width := get_viewport_rect().size.x
	var panel_width := minf(460.0, viewport_width - 24.0)
	ai_lab_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ai_lab_panel.offset_left = -panel_width * 0.5
	ai_lab_panel.offset_top = -182
	ai_lab_panel.offset_right = panel_width * 0.5
	ai_lab_panel.offset_bottom = -12
	ai_lab_panel.custom_minimum_size = Vector2(panel_width, 170)
	ai_lab_panel.theme = Game.ui_theme
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	ai_lab_panel.add_child(vb)
	var title := UI.make_label("LABORATORIO IA VS IA", 15, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(title)
	ai_lab_stats = UI.make_label(_ai_lab_stats_text(), 11, Color("#e6eaf5"), HORIZONTAL_ALIGNMENT_CENTER)
	ai_lab_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ai_lab_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(ai_lab_stats)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 5)
	row.add_theme_constant_override("v_separation", 5)
	vb.add_child(row)
	for speed in [1, 2, 4]:
		var speed_button := UI.make_small_button("x%d" % speed, _set_ai_speed.bind(speed), Vector2(48, 30), 12)
		row.add_child(speed_button)
	ai_pause_button = UI.make_small_button("PAUSAR", _toggle_ai_pause, Vector2(76, 30), 11)
	row.add_child(ai_pause_button)
	row.add_child(UI.make_small_button("REINICIAR", _rematch, Vector2(86, 30), 11))
	row.add_child(UI.make_small_button("ESCENARIO", _cycle_ai_stage, Vector2(90, 30), 10))
	layer.add_child(ai_lab_panel)


func _ai_lab_stats_text() -> String:
	if f1 == null or f2 == null:
		return ""
	return "%s  %d daño · %d impactos · %d skills     |     %s  %d daño · %d impactos · %d skills" % [
		f1.data.name, int(ai_damage[0]), ai_hits[0], ai_skills[0],
		f2.data.name, int(ai_damage[1]), ai_hits[1], ai_skills[1]
	]


func _set_ai_speed(speed: int) -> void:
	ai_speed = clampi(speed, 1, 4)
	Engine.time_scale = float(ai_speed) if phase == "fight" else 1.0


func _toggle_ai_pause() -> void:
	if phase in ["round_end", "victory", "match_end"]:
		return
	if get_tree().paused:
		get_tree().paused = false
		Engine.time_scale = float(ai_speed) if phase == "fight" else 1.0
		if ai_pause_button != null:
			ai_pause_button.text = "PAUSAR"
	else:
		get_tree().paused = true
		if ai_pause_button != null:
			ai_pause_button.text = "CONTINUAR"


func _cycle_ai_stage() -> void:
	var stages := ["night", "sunset", "storm", "void", "forest"]
	var index := stages.find(stage_theme)
	stage_theme = stages[(index + 1) % stages.size()]
	queue_redraw()


# ================================================================ menús superpuestos

func _unhandled_input(event: InputEvent) -> void:
	# No se saltan audios ni se inicia el combate por una pulsación durante
	# la presentación. El menú de pausa conserva su listener independiente.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			debug = not debug
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_BACK or event.button_index == JOY_BUTTON_TOUCHPAD:
			debug = not debug


func go_back() -> void:
	# Algunos mandos Android duplican B como solicitud del sistema «Atrás».
	# El evento B real ya fue atendido (o es ataque 3), no abrir/cerrar dos veces.
	var listener := get_node_or_null("FightPauseInput") as PauseInput
	if OS.get_name() == "Android" and listener != null:
		listener.schedule_android_back()
		return
	_pause_or_return()


func _pause_or_return() -> void:
	if phase == "victory":
		victory.skip()
	elif phase == "match_end":
		_to_menu()
	else:
		_toggle_pause()


func _toggle_pause() -> void:
	if phase in ["round_end", "victory", "match_end"]:
		return
	if get_tree().paused:
		if is_instance_valid(overlay) and overlay.has_method("is_embedded_tutorial"):
			_open_pause_menu()
		else:
			_resume()
	else:
		get_tree().paused = true
		_open_pause_menu()


func _open_pause_menu() -> void:
	if is_instance_valid(tutorial_director):
		_show_menu("TUTORIAL EN PAUSA", [
			["Continuar", _resume],
			["Repetir paso", _tutorial_repeat],
			["Omitir paso", _tutorial_skip],
			["Guía de botones", _show_pause_tutorial],
			["Salir del tutorial", _to_menu]
		])
		return
	var pause_items := [
		["Continuar", _resume],
		["Reiniciar combate", _rematch],
		["Elegir personajes", _to_select],
		["Cómo jugar", _show_pause_tutorial],
		["Salir al menú principal", _to_menu],
	]
	if EngineUpdates.state == "ready":
		pause_items.insert(1, ["Instalar actualización", _confirm_engine_update])
	if Game.mode == "ai_tournament":
		pause_items.insert(0, ["DETENER TORNEO", _stop_tournament])
	_show_menu("MENÚ" if Game.mode == "npc" else "PAUSA", pause_items)


func _tutorial_repeat() -> void:
	_resume()
	if is_instance_valid(tutorial_director):
		tutorial_director.repeat_step()

func _tutorial_skip() -> void:
	_resume()
	if is_instance_valid(tutorial_director):
		tutorial_director.skip_step()

func _show_pause_tutorial() -> void:
	if not get_tree().paused:
		return
	_close_overlay()
	var tutorial = load("res://scripts/tutorial_screen.gd").new()
	tutorial.embedded = true
	tutorial.close_callback = _open_pause_menu
	overlay = tutorial
	layer.add_child(tutorial)


func _confirm_engine_update() -> void:
	if EngineUpdates.state == "ready":
		_show_menu("¿INSTALAR Y REINICIAR?", [["Seguir jugando", _resume], ["Confirmar instalación", EngineUpdates.apply]])


func _resume() -> void:
	Controls.rearm_after_menu()
	get_tree().paused = false
	_close_overlay()
	if is_instance_valid(tutorial_director):
		tutorial_director.restore_focus()


func _rematch() -> void:
	get_tree().paused = false
	Game.goto("fight")


func _to_select() -> void:
	get_tree().paused = false
	Game.goto("select")


func _to_menu() -> void:
	get_tree().paused = false
	if is_instance_valid(tutorial_director):
		tutorial_director._exit()
	else:
		Game.goto("menu")


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _show_menu(title: String, items: Array) -> void:
	_close_overlay()
	overlay = Control.new()
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.theme = Game.ui_theme
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var compact_dropdown := Game.mode == "npc" and title == "MENÚ"
	if not compact_dropdown:
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.6)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.add_child(dim)
	var panel := PanelContainer.new()
	if compact_dropdown:
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		panel.offset_left = -330
		panel.offset_top = 72
		panel.offset_right = -18
		panel.offset_bottom = 430
	else:
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.add_child(center)
		center.add_child(panel)
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 20 if compact_dropdown else 28)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8 if compact_dropdown else 12)
	mc.add_child(vb)
	var ttl := UI.make_label(title, 27 if compact_dropdown else 44, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	ttl.add_theme_color_override("font_outline_color", Color("#2a1d4a"))
	ttl.add_theme_constant_override("outline_size", 6 if compact_dropdown else 8)
	vb.add_child(ttl)
	var first: Button = null
	var menu_buttons: Array[Button] = []
	for it in items:
		var b := UI.make_button(it[0], it[1], Vector2(280, 48) if compact_dropdown else Vector2(400, 66))
		vb.add_child(b)
		menu_buttons.append(b)
		if first == null:
			first = UI.primary(b)
	vb.add_child(UI.make_label("Esc / Start / B: cerrar", 13 if compact_dropdown else 16, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER))
	layer.add_child(overlay)
	# El foco no puede escapar al botón MENÚ ni al laboratorio bajo la ventana.
	for i in range(menu_buttons.size()):
		var b := menu_buttons[i]
		b.focus_neighbor_top = b.get_path_to(menu_buttons[posmod(i - 1, menu_buttons.size())])
		b.focus_neighbor_bottom = b.get_path_to(menu_buttons[posmod(i + 1, menu_buttons.size())])
		b.focus_neighbor_left = b.get_path_to(menu_buttons[posmod(i - 1, menu_buttons.size())])
		b.focus_neighbor_right = b.get_path_to(menu_buttons[posmod(i + 1, menu_buttons.size())])
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom
	if first != null:
		if phase == "match_end":
			_focus_menu_after_delay(first)
		else:
			first.grab_focus()


func _focus_menu_after_delay(button: Button) -> void:
	# El temporizador vive con el botón: al salir no quedan esperas huérfanas.
	# Evita que el botón de revancha reciba el A que terminó el combate.
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 1.1
	button.add_child(timer)
	timer.timeout.connect(func():
		if is_instance_valid(button) and button.is_inside_tree():
			button.grab_focus()
		timer.queue_free()
	, CONNECT_ONE_SHOT)
	timer.start()


# ================================================================ dibujo del escenario

## Conserva exactamente los comandos de dibujo mientras el escenario es igual.
## El transform de CanvasItem sigue aplicando cámara y sacudidas en cada frame.
func _stage_visuals_dynamic() -> bool:
	# Los escenarios con peligros pueden cambiar su opacidad en cada tick.
	if not stage.get("hazards", []).is_empty():
		return true
	for platform in stage.get("platforms", []):
		if float(platform.get("motion_x", 0.0)) != 0.0 or float(platform.get("motion_y", 0.0)) != 0.0:
			return true
	if not _active_attack_backdrop().is_empty():
		return true
	for entity in entities:
		if entity.spec.get("domain", false) and entity.life > 0:
			return true
	return false


func _stage_needs_redraw() -> bool:
	# El hash incluye decoraciones, paleta y geometría incluso si se cambiaron
	# datos del escenario dentro de una herramienta de prueba/editor.
	var key := [stage.hash(), stage_theme, Game.STAGE_LEFT, Game.STAGE_RIGHT]
	var dynamic := _stage_visuals_dynamic()
	var needed := dynamic or _stage_draw_dynamic or key != _stage_draw_key
	_stage_draw_key = key
	_stage_draw_dynamic = dynamic
	return needed


func _queue_stage_redraw() -> void:
	# Los fondos animados se redibujan a 30 fps para cuidar el teléfono.
	if _stage_needs_redraw() or (str(stage.get("scene", "")) != "" and stage_scene.tick % 2 == 0):
		queue_redraw()


func _stage_colors() -> Dictionary:
	if stage_theme == str(stage.preset):
		return stage.colors
	return StageDB.preset_colors(stage_theme)


func _draw_stage_decorations(layer_name: String) -> void:
	for item in stage.get("decorations", []):
		if str(item.get("layer", "back")) != layer_name:
			continue
		var color: Color = item.get("color", Color.WHITE)
		var x := float(item.get("x", 0.0))
		var y := float(item.get("y", 0.0))
		match str(item.get("shape", "rect")):
			"rect":
				draw_rect(Rect2(x, y, float(item.w), float(item.h)), color)
			"circle":
				draw_circle(Vector2(x, y), float(item.r), color)
			"line":
				draw_line(Vector2(x, y), Vector2(float(item.x2), float(item.y2)), color, float(item.width), true)
			"polygon":
				var points: PackedVector2Array = item.get("points", PackedVector2Array())
				if points.size() >= 3:
					draw_colored_polygon(points, color)
					var outline := points.duplicate()
					outline.append(points[0])
					draw_polyline(outline, color.lightened(0.18), 2.0, true)


func _active_attack_backdrop() -> Dictionary:
	if phase != "fight":
		return {}
	for actor in [f1, f2]:
		if is_instance_valid(actor) and actor.state == Fighter.S.ATTACK and actor.attack != null:
			var style := str(actor.attack.get("attack_backdrop", ""))
			if style != "":
				return {"style": style, "frame": actor.atk_frame, "facing": actor.facing}
	return {}


func _draw_attack_backdrop() -> void:
	var fx := _active_attack_backdrop()
	if fx.is_empty():
		return
	var age := float(fx.frame)
	var direction := float(fx.facing)
	var impact: bool = fx.style == "impact"
	var dark := Color("#20131b") if impact else Color("#121826")
	var light := Color("#704023") if impact else Color("#57492a")
	for band in range(12):
		draw_rect(Rect2(0, band * 50, 1280, 51), dark.lerp(light, sin(float(band)*PI/12.0) * 0.8))
	# Líneas de velocidad de manga, solamente presentación y sin cambiar la física del mapa.
	var center := Vector2(950.0 if direction > 0.0 else 330.0, 310.0)
	for i in range(44):
		var ang := TAU * float(i) / 44.0 + 0.045 * sin(age * 0.22)
		var v := Vector2.from_angle(ang)
		var gap := 104.0 + fmod(float(i * 73) + age * 29.0, 520.0)
		var width := 1.0 + float(i % 5) * 0.8
		var shade := Color("#ffdf9b") if i % 3 == 0 else Color("#fff6dd")
		shade.a = 0.18 + float(i % 4) * 0.14
		draw_line(center + v*gap, center + v*1000.0, shade, width, true)


func _draw() -> void:
	var pal := _stage_colors()
	var top: Color = pal.top
	var horizon: Color = pal.horizon
	var ground: Color = pal.ground
	var ridge: Color = pal.ridge
	for i in range(12):
		draw_rect(Rect2(0, i * 50, 1280, 51), top.lerp(horizon, i / 11.0))
	var bg_path := str(stage.get("background", ""))
	if bg_path != _stage_background_path:
		_stage_background_path = bg_path
		_stage_background_texture = MapPacks.background_texture(stage)
	# El recurso debe vivir mientras Godot conserva el comando de dibujo.
	# Si un script o el laboratorio cambia el tema, se ve el cielo de ese tema.
	if stage_theme == str(stage.preset) and _stage_background_texture != null:
		draw_texture_rect(_stage_background_texture, Rect2(0, 0, 1280, 720), false)
	if stage_theme == str(stage.preset):
		stage_scene.draw(self, stage, stage_events.eruption_age)
	_draw_stage_decorations("back")
	var moon: Dictionary = stage.moon
	if not moon.is_empty():
		draw_circle(Vector2(moon.x, moon.y), moon.r, Color(moon.color, 0.9))
		draw_circle(Vector2(moon.x + moon.r * 0.31, moon.y - moon.r * 0.2), moon.r * 0.89, Color(top, 0.25))
	if stage.mountains:
		var pts := PackedVector2Array()
		pts.append(Vector2(0, 600))
		for p in stage.ridge_points:
			pts.append(p)
		pts.append(Vector2(1280, 600))
		if pts.size() >= 3:
			draw_colored_polygon(pts, ridge)
	_draw_attack_backdrop()
	if not bool(stage.get("custom_ground", false)):
		draw_rect(Rect2(0, 600, 1280, 120), ground)
	var line: Color = pal.line
	var dark := ground.darkened(0.25)
	if not bool(stage.get("custom_ground", false)):
		match str(stage.floor):
			"tiles":
				for row in range(3):
					for i in range(-1, 17):
						if (i + row) % 2 == 0:
							draw_rect(Rect2(i * 80 + row * 20, 606 + row * 38, 80, 38), dark)
			"grid":
				for i in range(0, 1281, 80):
					draw_line(Vector2(i, 606), Vector2(i, 720), Color(line, 0.35), 2.0)
				for j in range(3):
					draw_line(Vector2(0, 640 + j * 36), Vector2(1280, 640 + j * 36), Color(line, 0.35), 2.0)
			"ice":
				draw_rect(Rect2(0, 606, 1280, 114), Color(line, 0.12))
				for i in range(0, 1280, 140):
					draw_line(Vector2(i + 20, 624), Vector2(i + 90, 618), Color(line, 0.5), 3.0)
					draw_line(Vector2(i + 60, 664), Vector2(i + 130, 658), Color(line, 0.3), 2.0)
			"hex":
				for row in range(4):
					for i in range(0, 1280, 72):
						var cx := float(i) + (36.0 if row % 2 else 0.0)
						draw_polyline(PackedVector2Array([Vector2(cx-18,610+row*28),Vector2(cx-9,594+row*28),Vector2(cx+9,594+row*28),Vector2(cx+18,610+row*28),Vector2(cx+9,626+row*28),Vector2(cx-9,626+row*28),Vector2(cx-18,610+row*28)]), Color(line,0.32),1.5)
			"metal":
				for y in range(616, 720, 26):
					draw_line(Vector2(0,y),Vector2(1280,y),Color(line,0.28),2.0)
				for x in range(24,1280,96):
					for y in range(620,720,52):
						draw_circle(Vector2(x,y),2.5,Color(line,0.5))
			"wood":
				for x in range(0,1280,160):
					draw_rect(Rect2(x,606,156,114),Color(line,0.07))
					draw_line(Vector2(x+156,606),Vector2(x+156,720),dark.lightened(0.1),3.0)
				for y in [640,680]:
					draw_line(Vector2(0,y),Vector2(1280,y),Color(dark,0.65),2.0)
			"sand":
				for i in range(160):
					var sx := float((i * 83) % 1280)
					var sy := 610.0 + float((i * 47) % 108)
					draw_circle(Vector2(sx,sy),1.2,Color(line,0.25))
			"neon":
				for x in range(0,1280,80):
					draw_line(Vector2(x,606),Vector2(x,720),Color(line,0.4),2.0)
				for y in range(620,720,28):
					draw_line(Vector2(0,y),Vector2(1280,y),Color(line,0.32),2.0)
				for x in range(0,1280,160):
					draw_circle(Vector2(x,606),4.0,line)
			_:
				for i in range(0, 1280, 80):
					draw_line(Vector2(i, 606), Vector2(i - 40, 720), dark.lightened(0.1), 2.0)
	if not bool(stage.get("custom_ground", false)):
		draw_rect(Rect2(0, 600, 1280, 6), line)
	if str(stage.get("scene", "")) == "city":
		StageProps.draw_street(self, scroll_x, float(stage.get("scroll_length", 1280.0)), stage.get("rubble", []))
	# Vacío visible en escenarios con caída lateral: el suelo termina en los
	# límites reales y los cantos quedan iluminados para que el peligro se lea.
	if bool(stage.get("pit_edges", false)) and not bool(stage.get("custom_ground", false)):
		var edge_left := float(stage.left)
		var edge_right := float(stage.right)
		var abyss := Color("#07101f")
		draw_rect(Rect2(0.0, 520.0, edge_left, 200.0), abyss)
		draw_rect(Rect2(edge_right, 520.0, 1280.0 - edge_right, 200.0), abyss)
		draw_colored_polygon(PackedVector2Array([Vector2(0,520),Vector2(edge_left,520),Vector2(edge_left-26,610),Vector2(edge_left-48,720),Vector2(0,720)]), Color("#102b43"))
		draw_colored_polygon(PackedVector2Array([Vector2(edge_right,520),Vector2(1280,520),Vector2(1280,720),Vector2(edge_right+48,720),Vector2(edge_right+26,610)]), Color("#102b43"))
		for edge_x in [edge_left, edge_right]:
			var outward := -1.0 if edge_x == edge_left else 1.0
			draw_line(Vector2(edge_x,510),Vector2(edge_x,615),Color("#a8f0c0",0.95),5.0)
			draw_line(Vector2(edge_x+outward*7,525),Vector2(edge_x+outward*34,710),Color("#4cc9a0",0.45),3.0)
			for spark_i in range(5):
				draw_circle(Vector2(edge_x+outward*(12.0+spark_i*3.0),545.0+spark_i*34.0),2.0,Color("#8df6d0",0.72))
	# Plataformas sólidas: sombra inferior, cuerpo y borde superior iluminado.
	for platform in stage.get("platforms", []):
		var at := platform_position(platform)
		var thickness := float(platform.get("thickness", 16.0))
		var platform_rect := Rect2(at.x, at.y, float(platform.w), thickness)
		var platform_color: Color = platform.get("color", ground)
		var top_color: Color = platform.get("top_color", line)
		draw_rect(platform_rect.grow(3.0), Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(platform_rect, platform_color.darkened(0.12))
		draw_rect(Rect2(platform_rect.position.x, platform_rect.position.y, platform_rect.size.x, 4.0), top_color.lightened(0.12))
		draw_line(Vector2(platform_rect.position.x, platform_rect.end.y), Vector2(platform_rect.end.x, platform_rect.end.y), top_color.darkened(0.35), 2.0)
	if bool(stage.get("custom_ground", false)):
		for segment in stage.get("ground_segments", []):
			var segment_rect := Rect2(float(segment.x), float(segment.y), float(segment.w), float(segment.thickness))
			var segment_color: Color = segment.get("color", ground)
			var segment_top: Color = segment.get("top_color", line)
			draw_rect(segment_rect.grow(4.0), Color(0.0, 0.0, 0.0, 0.48))
			draw_rect(segment_rect, segment_color.darkened(0.12))
			draw_rect(Rect2(segment_rect.position.x, segment_rect.position.y, segment_rect.size.x, 5.0), segment_top.lightened(0.14))
			draw_line(Vector2(segment_rect.position.x, segment_rect.end.y), Vector2(segment_rect.end.x, segment_rect.end.y), segment_top.darkened(0.35), 2.0)
	_draw_stage_decorations("front")
	_draw_domains()
	# Límites laterales del campo (solo si no ocupan todo el ancho por defecto)
	if not bool(stage.get("custom_ground", false)) and (Game.STAGE_LEFT > Game.DEFAULT_STAGE_LEFT + 1.0 or Game.STAGE_RIGHT < Game.DEFAULT_STAGE_RIGHT - 1.0):
		for wx in [Game.STAGE_LEFT - 24.0, Game.STAGE_RIGHT + 24.0]:
			draw_rect(Rect2(wx - 6, 440, 12, 160), Color(line, 0.55))
			draw_rect(Rect2(wx - 6, 440, 12, 6), Color(line, 0.9))


func _begin_battle_music(stream: AudioStream, expected_round: int) -> void:
	# Una llamada diferida no puede reactivar una canción después del KO ni
	# iniciar la pista de un asalto que ya terminó.
	if not is_inside_tree() or stream == null or sfx == null:
		return
	if round_no != expected_round or phase in ["round_end", "victory", "match_end", "error"]:
		return
	if _ai_music_lifecycle or not sfx.has_battle_music():
		sfx.play_music(stream)
