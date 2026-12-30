extends Node
## Estado global del juego (autoload "Game").

const API_VERSION := 1          # versión de la API de paquetes .CHA
const GROUND_Y := 600.0
const DEFAULT_STAGE_LEFT := 70.0
const DEFAULT_STAGE_RIGHT := 1210.0
var STAGE_LEFT := DEFAULT_STAGE_LEFT       # los fija cada escenario al empezar el combate
var STAGE_RIGHT := DEFAULT_STAGE_RIGHT

var main = null
var mode := "versus"               # "npc", "versus" o "ai_vs_ai" (observar dos IA)
var unlimited_time := true       # las peleas no terminan por tiempo; solo por K.O.
var rounds_to_win := 2            # mejor de 3 por defecto; opciones: 1, 2, 3 o 4 victorias
var random_fighter := {1: false, 2: false} # Persist the roster choice, never a fake fighter ID.
var p1_id := ""
var p2_id := ""
var p1_color := ""             # color personalizado "#rrggbb" ("" = el de la skin)
var p2_color := ""
var p1_skin := ""             # skin elegida por cada jugador ("" = la primera del personaje)
var p2_skin := ""
var p1_phase := "base"         # fase inicial elegida para J1
var p2_phase := "base"         # fase inicial elegida para J2 / CPU
var sfx_volume := 0.8           # 0..1
var music_volume := 0.5         # 0..1
var voice_volume := 0.85        # 0..1 voces de personajes
var show_vs_intro := true        # pantalla de presentación antes de la primera ronda
var announcer := true            # voz "<nombre> wins" al ganar (usa la voz del sistema)
var stage_id := "arena"          # id de escenario o "random"
var match_seed := 0             # 0 = aleatoria en cada combate
var ui_theme: Theme
var random_events := true          # meteoritos, rayos, etc. en los mapas
var event_frequency := 1           # 0 pocos, 1 normal, 2 muchos
var disabled_events: Array[String] = [] # tipos de StageEvents apagados
var medkits := false               # botiquines, aparte de los eventos aleatorios
var ultimates := true              # false = modo sin ultis
var victory_cinematic := true      # escena del ganador antes del menú
var aim_assist := true             # los tiros sin apuntar se inclinan hacia el rival
var disabled_music: Array[String] = [] # archivos de res://music que no deben sonar
var relay := false                 # modo 3 contra 3 por relevos
var relay_picks := {1: [], 2: []}  # peleadores ya elegidos en el selector
var relay_teams := {1: [], 2: []}  # equipos completos del combate
var submenu_parent := "select"     # a dónde vuelven .CHA, motor y entrenamiento IA
var tournament_excluded_ids: Array[String] = [] # selección local, independiente de la memoria IA
var return_to := "select"         # pantalla a la que vuelve "Controles"


## El 3 contra 3 se decide a una sola ronda.
func rounds_needed() -> int:
	return 1 if Relay.enabled() else maxi(1, rounds_to_win)


## Android (also phone/Lite) and every edition with embedded characters must
## never open archives or merge IA memory in the autoload/engine splash phase.
func deferred_startup() -> bool:
	var profile: Array[String] = []
	for feature in ["mobile_lite", "android_tv", "fire_tv", "bundled_roster"]:
		if OS.has_feature(feature):
			profile.append(feature)
	return needs_deferred_startup(OS.get_name(), profile) or OS.get_environment("FIGHTCLASH_TV_STARTUP_TEST") == "1"


func needs_deferred_startup(platform: String, profile: Array) -> bool:
	return platform == "Android" or profile.has("mobile_lite") or profile.has("android_tv") or profile.has("fire_tv") or profile.has("bundled_roster")


## Perfil de televisores: la simulación y el input conservan 60 ticks/s.
## La variable de pruebas permite probar el mismo camino en CI de escritorio.
func tv_performance_enabled() -> bool:
	return OS.has_feature("android_tv") or OS.has_feature("fire_tv") or OS.get_environment("FIGHTCLASH_TV_PERF_TEST") == "1"


func _ready() -> void:
	apply_optimized_display_profile(get_window(), OS.has_feature("mobile_lite") or tv_performance_enabled())
	# Evita que una TV con salida de 120 Hz gaste recursos dibujando fotogramas
	# idénticos entre ticks. No limita física, input o entrenamiento.
	if tv_performance_enabled():
		Engine.max_fps = 60
	_load_settings()
	ui_theme = UI.build_theme()


## Lite y TVs 1080p/4K conservan todas las coordenadas y efectos originales del motor.
## Se rasteriza el viewport 2D de diseño una vez a 1280x720 y se escala a salida;
## no se cambia la frecuencia de física ni los recursos o estados del combate.
func apply_optimized_display_profile(window: Window, enabled: bool) -> void:
	if not enabled or window == null:
		return
	window.content_scale_size = Vector2i(1280, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "effects", sfx_volume)), 0.0, 1.0)
		voice_volume = clampf(float(cfg.get_value("audio", "voices", voice_volume)), 0.0, 1.0)
		show_vs_intro = bool(cfg.get_value("match", "vs_intro", show_vs_intro))
		announcer = bool(cfg.get_value("match", "announcer", announcer))
		random_events = bool(cfg.get_value("events", "enabled", random_events))
		event_frequency = clampi(int(cfg.get_value("events", "frequency", event_frequency)), 0, 2)
		medkits = bool(cfg.get_value("match", "medkits", medkits))
		ultimates = bool(cfg.get_value("match", "ultimates", ultimates))
		victory_cinematic = bool(cfg.get_value("match", "victory_cinematic", victory_cinematic))
		aim_assist = bool(cfg.get_value("match", "aim_assist", aim_assist))
		disabled_music.clear()
		var muted: Variant = cfg.get_value("audio", "disabled_music", [])
		if muted is Array or muted is PackedStringArray:
			for file in muted:
				if file is String and not disabled_music.has(file):
					disabled_music.append(file)
		var off: Variant = cfg.get_value("events", "disabled", [])
		disabled_events.clear()
		if off is Array or off is PackedStringArray:
			for kind in off:
				if kind is String and not disabled_events.has(kind):
					disabled_events.append(kind)
		var excluded: Variant = cfg.get_value("tournament", "excluded_ids", [])
		tournament_excluded_ids.clear()
		if excluded is Array or excluded is PackedStringArray:
			for id in excluded:
				if id is String and not id.is_empty() and not tournament_excluded_ids.has(id):
					tournament_excluded_ids.append(id)


func save_tournament_exclusions(excluded: Array[String]) -> bool:
	var before := tournament_excluded_ids.duplicate()
	tournament_excluded_ids.assign(excluded)
	if save_settings() != OK:
		tournament_excluded_ids.assign(before)
		return false
	return true


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "effects", sfx_volume)
	cfg.set_value("audio", "voices", voice_volume)
	cfg.set_value("match", "vs_intro", show_vs_intro)
	cfg.set_value("match", "announcer", announcer)
	cfg.set_value("match", "medkits", medkits)
	cfg.set_value("match", "ultimates", ultimates)
	cfg.set_value("match", "victory_cinematic", victory_cinematic)
	cfg.set_value("match", "aim_assist", aim_assist)
	cfg.set_value("audio", "disabled_music", disabled_music)
	cfg.set_value("events", "enabled", random_events)
	cfg.set_value("events", "frequency", event_frequency)
	cfg.set_value("events", "disabled", disabled_events)
	cfg.set_value("tournament", "excluded_ids", tournament_excluded_ids)
	return cfg.save("user://settings.cfg")


func goto(screen: String) -> void:
	if main != null:
		main.show_screen(screen)


## Tutorial is session-only. The actual selected roster/mode/stage is restored
## on every departure; no tutorial setting or result is saved.
const TUTORIAL_DUMMY_ID := "tutorial_dummy"
var tutorial_active := false
var tutorial_previous: Dictionary = {}

func start_guided_tutorial() -> bool:
	if tutorial_active or not is_instance_valid(main) or main._transitioning:
		return false
	var dummy = CharDB.get_character(TUTORIAL_DUMMY_ID)
	if not dummy is Dictionary or dummy.get("source")!="builtin":
		return false
	var skins: Array = dummy.skins.map(func(s): return str(s.id))
	if not skins.has("yellow") or not skins.has("orange"):
		return false
	tutorial_previous = {
		"mode":mode,"stage_id":stage_id,"p1_id":p1_id,"p2_id":p2_id,
		"p1_skin":p1_skin,"p2_skin":p2_skin,"p1_phase":p1_phase,"p2_phase":p2_phase,
		"p1_color":p1_color,"p2_color":p2_color,"match_seed":match_seed,
		"random_fighter":random_fighter.duplicate(true)
	}
	tutorial_active = true
	mode = "training"
	stage_id = "arena"
	p1_id = TUTORIAL_DUMMY_ID
	p2_id = TUTORIAL_DUMMY_ID
	p1_skin = "yellow"
	p2_skin = "orange"
	p1_phase = "base"
	p2_phase = "base"
	p1_color = ""
	p2_color = ""
	match_seed = 71423
	random_fighter = {1:false,2:false}
	goto("fight")
	return true

func end_guided_tutorial() -> void:
	if not tutorial_active:
		return
	var saved := tutorial_previous
	tutorial_active = false
	tutorial_previous = {}
	for key in saved:
		set(str(key),saved[key])
