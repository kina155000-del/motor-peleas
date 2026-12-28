extends Control
## Menú único de CONFIGURACIÓN: partida, eventos aleatorios, audio y sistema.

const FREQUENCIES := ["POCOS", "NORMAL", "MUCHOS"]

var rounds_btn: Button
var time_btn: Button
var intro_btn: Button
var announcer_btn: Button
var events_btn: Button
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
	swap_btn = _button(match_col, func():
		Controls.swap_pads()
		swap_btn.text = "MANDOS J1 / J2 INTERCAMBIADOS")
	swap_btn.text = "CAMBIAR J1 / J2"

	var event_col := _column(columns, "EVENTOS EN LOS MAPAS")
	events_btn = _button(event_col, func(): _toggle("random_events"))
	frequency_btn = _button(event_col, func():
		Game.event_frequency = (Game.event_frequency + 1) % FREQUENCIES.size()
		_changed())
	for kind in StageEvents.KINDS:
		event_btns[kind] = _button(event_col, toggle_event.bind(kind))

	var system_col := _column(columns, "AUDIO")
	music_value = _slider(system_col, "Música", Game.music_volume)
	voice_value = _slider(system_col, "Voces", Game.voice_volume)
	effects_value = _slider(system_col, "Efectos", Game.sfx_volume)
	music_value.value_changed.connect(func(v): Game.music_volume = v; Game.save_settings(); AudioManager.apply_volumes())
	voice_value.value_changed.connect(func(v): Game.voice_volume = v; Game.save_settings())
	effects_value.value_changed.connect(func(v): Game.sfx_volume = v; Game.save_settings())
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
	announcer_btn.text = "LOCUTOR DE COMBATE: %s" % _yes(Game.announcer)
	events_btn.text = "EVENTOS ALEATORIOS: %s" % _yes(Game.random_events)
	frequency_btn.text = "FRECUENCIA: %s" % FREQUENCIES[clampi(Game.event_frequency, 0, 2)]
	frequency_btn.disabled = not Game.random_events
	for kind in StageEvents.KINDS:
		var button: Button = event_btns[kind]
		button.text = "%s: %s" % [StageEvents.NAMES[kind].to_upper(), _yes(not Game.disabled_events.has(kind))]
		button.disabled = not Game.random_events


func _yes(value: bool) -> String:
	return "SÍ" if value else "NO"


func go_back() -> void:
	Game.submenu_parent = "select"
	Game.goto("select")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		go_back()
