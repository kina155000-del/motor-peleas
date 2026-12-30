extends Control
## Menú único de CONFIGURACIÓN: partida, eventos aleatorios, audio y sistema.

const FREQUENCIES := ["POCOS", "NORMAL", "MUCHOS"]

var rounds_btn: Button
var time_btn: Button
var intro_btn: Button
var announcer_btn: Button
var events_btn: Button
var ultimates_btn: Button
var medkits_btn: Button
var victory_btn: Button
var aim_btn: Button
var music_btn: Button
var music_box: Control = null
var music_checks: Array[CheckBox] = []
var _page: Control
var _preview: AudioStreamPlayer
var frequency_btn: Button
var event_btns := {}
var music_value: HSlider
var voice_value: HSlider
var effects_value: HSlider
var controls_btn: Button
var mods_btn: Button
var engine_btn: Button
var training_btn: Button
var swap_btn: Button
var back_btn: Button


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Game.submenu_parent = "config"
	add_child(UI.make_bg(Color("#080d19")))
	var margin := UI.make_screen_margin(22)
	add_child(margin)
	_page = margin
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	page.add_child(UI.make_label("CONFIGURACIÓN", 36, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 28)
	scroll.add_child(columns)

	var match_col := _column(columns, "PARTIDA")
	rounds_btn = _button(match_col, func(): change_rounds(1))
	time_btn = _button(match_col, toggle_time)
	intro_btn = _button(match_col, func(): _toggle("show_vs_intro"))
	announcer_btn = _button(match_col, func(): _toggle("announcer"))
	ultimates_btn = _button(match_col, func(): _toggle("ultimates"))
	medkits_btn = _button(match_col, func(): _toggle("medkits"))
	victory_btn = _button(match_col, func(): _toggle("victory_cinematic"))
	aim_btn = _button(match_col, func(): _toggle("aim_assist"))
	swap_btn = _button(match_col, func():
		Controls.swap_pads()
		swap_btn.text = "MANDOS J1 / J2 INTERCAMBIADOS")
	swap_btn.text = "CAMBIAR J1 / J2"

	var event_col := _column(columns, "EVENTOS EN LOS MAPAS")
	events_btn = _button(event_col, func(): _toggle("random_events"))
	frequency_btn = _button(event_col, func():
		Game.event_frequency = (Game.event_frequency + 1) % FREQUENCIES.size()
		_changed())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	event_col.add_child(grid)
	for kind in StageEvents.KINDS:
		var toggle := UI.make_small_button("", toggle_event.bind(kind), Vector2(0, 42), 14)
		toggle.clip_text = true
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(toggle)
		event_btns[kind] = toggle

	var system_col := _column(columns, "AUDIO")
	music_value = _slider(system_col, "Música", Game.music_volume)
	voice_value = _slider(system_col, "Voces", Game.voice_volume)
	effects_value = _slider(system_col, "Efectos", Game.sfx_volume)
	music_value.value_changed.connect(func(v): Game.music_volume = v; Game.save_settings(); AudioManager.apply_volumes())
	voice_value.value_changed.connect(func(v): Game.voice_volume = v; Game.save_settings())
	effects_value.value_changed.connect(func(v): Game.sfx_volume = v; Game.save_settings())
	music_btn = _button(system_col, open_music)
	system_col.add_child(UI.make_label("SISTEMA", 20, Color.WHITE))
	controls_btn = _button(system_col, func():
		Game.return_to = "config"
		Game.goto("controls"))
	controls_btn.text = "CONTROLES"
	mods_btn = _button(system_col, func(): Game.goto("mods"))
	mods_btn.text = "PERSONAJES .CHA · %d NUEVOS" % RepoUpdates.available.size() if not RepoUpdates.available.is_empty() else "PERSONAJES .CHA"
	engine_btn = _button(system_col, func(): Game.goto("engine_updates"))
	engine_btn.text = "ACTUALIZAR MOTOR · NUEVO" if EngineUpdates.state in ["available", "ready"] else "ACTUALIZAR MOTOR"
	training_btn = _button(system_col, func(): Game.goto("settings"))
	training_btn.text = "ENTRENAMIENTO DE LA IA"

	for entry in [[rounds_btn,"round"],[time_btn,"clock"],[intro_btn,"film"],[announcer_btn,"voice"],[swap_btn,"swap"],[events_btn,"event"],[frequency_btn,"clock"],[controls_btn,"mode"],[mods_btn,"roster"],[engine_btn,"update"],[training_btn,"ai"]]:
		UI.action_icon(entry[0], entry[1], false, true)
	UI.action_icon(ultimates_btn, "event", false, true)
	UI.action_icon(medkits_btn, "medkit", false, true)
	UI.action_icon(victory_btn, "intro", false, true)
	UI.action_icon(music_btn, "voice", false, true)
	for kind in event_btns:
		UI.action_icon(event_btns[kind], kind, false, true)

	back_btn = UI.make_small_button("VOLVER", go_back, Vector2(260, 46), 18)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(back_btn)
	refresh()


func _column(parent: HBoxContainer, title: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	parent.add_child(column)
	column.add_child(UI.make_label(title, 20, Color.WHITE))
	return column


func _button(parent: VBoxContainer, callback: Callable) -> Button:
	var button := UI.make_small_button("", callback, Vector2(0, 42), 16)
	button.clip_text = true
	parent.add_child(button)
	return button


func _slider(parent: VBoxContainer, caption: String, initial: float) -> HSlider:
	parent.add_child(UI.make_label(caption, 16, Color("#e6eaf5")))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = initial
	slider.custom_minimum_size = Vector2(300, 28)
	parent.add_child(slider)
	return slider


func change_rounds(direction: int) -> void:
	Game.rounds_to_win = posmod(Game.rounds_to_win - 1 + direction, 4) + 1
	refresh()


func toggle_time() -> void:
	Game.unlimited_time = not Game.unlimited_time
	refresh()


func _toggle(property: String) -> void:
	Game.set(property, not Game.get(property))
	_changed()


func toggle_event(kind: String) -> void:
	if Game.disabled_events.has(kind):
		Game.disabled_events.erase(kind)
	else:
		Game.disabled_events.append(kind)
	_changed()


func _changed() -> void:
	Game.save_settings()
	refresh()


func refresh() -> void:
	var tournament := Game.mode == "ai_tournament"
	rounds_btn.text = "RONDAS: %s" % ("UNA" if Game.rounds_to_win <= 1 else "MEJOR DE %d" % (Game.rounds_to_win * 2 - 1))
	time_btn.text = "TIEMPO: %s" % ("SIN LÍMITE" if Game.unlimited_time else "99 SEGUNDOS")
	rounds_btn.disabled = tournament # el torneo fija sus propias reglas
	time_btn.disabled = tournament
	intro_btn.text = "ENTRADAS CINEMÁTICAS: %s" % _yes(Game.show_vs_intro)
	announcer_btn.text = "LOCUTOR: %s" % _yes(Game.announcer)
	ultimates_btn.text = "ULTIS: %s" % _yes(Game.ultimates)
	medkits_btn.text = "BOTIQUINES: %s" % _yes(Game.medkits)
	victory_btn.text = "CINEMÁTICA FINAL: %s" % _yes(Game.victory_cinematic)
	aim_btn.text = "AUTO APUNTADO: %s" % _yes(Game.aim_assist)
	var total := CharDB._list_global_music_paths()
	var active := total.filter(CharDB._music_allowed).size()
	music_btn.text = "CANCIONES ALEATORIAS: %d/%d" % [active, total.size()]
	events_btn.text = "EVENTOS ALEATORIOS: %s" % _yes(Game.random_events)
	frequency_btn.text = "FRECUENCIA: %s" % FREQUENCIES[clampi(Game.event_frequency, 0, 2)]
	frequency_btn.disabled = not Game.random_events
	for kind in StageEvents.KINDS:
		var button: Button = event_btns[kind]
		button.text = "%s: %s" % [StageEvents.NAMES[kind].to_upper(), _yes(not Game.disabled_events.has(kind))]
		button.disabled = not Game.random_events


func _yes(value: bool) -> String:
	return "SÍ" if value else "NO"


# ---------------------------------------------------------------- canciones

func open_music() -> void:
	if music_box != null:
		return
	_page.visible = false
	music_checks.clear()
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	var margin := UI.make_screen_margin(26)
	music_box = margin
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	page.add_child(UI.make_label("CANCIONES ALEATORIAS", 32, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	page.add_child(UI.make_label("Marca las que pueden sonar en las peleas. ▶ para escucharla.", 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var number := 0
	for path in CharDB._list_global_music_paths():
		number += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		var check := CheckBox.new()
		check.text = "CANCIÓN %d  ·  %s" % [number, path.get_file()]
		check.clip_text = true
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.custom_minimum_size.y = 46
		check.add_theme_font_size_override("font_size", 20)
		check.button_pressed = CharDB._music_allowed(path)
		check.toggled.connect(set_song.bind(path.get_file()))
		row.add_child(check)
		music_checks.append(check)
		row.add_child(UI.make_small_button("▶ ESCUCHAR", preview_song.bind(path), Vector2(200, 46), 18))
	var close := UI.make_small_button("LISTO", close_music, Vector2(260, 46), 18)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(close)
	if not music_checks.is_empty():
		music_checks[0].grab_focus()
	else:
		close.grab_focus()


func set_song(allowed: bool, file: String) -> void:
	if allowed:
		Game.disabled_music.erase(file)
	elif not Game.disabled_music.has(file):
		Game.disabled_music.append(file)
	CharDB.reset_global_music()
	_changed()


func preview_song(path: String) -> void:
	var stream := load(path) as AudioStream
	if stream == null:
		return
	AudioManager.stop_music()
	_preview.stream = stream
	_preview.volume_db = linear_to_db(maxf(Game.music_volume, 0.05))
	_preview.play()


func close_music() -> void:
	if music_box == null:
		return
	_preview.stop()
	_preview.queue_free()
	music_box.queue_free()
	music_box = null
	music_checks.clear()
	_page.visible = true
	music_btn.grab_focus()


func go_back() -> void:
	if music_box != null:
		close_music()
		return
	Game.submenu_parent = "select"
	Game.goto("select")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		go_back()
