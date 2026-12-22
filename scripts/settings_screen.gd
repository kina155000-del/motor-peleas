extends Control
## Ajustes globales de audio y administración del paquete de aprendizaje de IA.
var music_value: HSlider
var voice_value: HSlider
var effects_value: HSlider
var status_label: Label
var file_dialog: FileDialog
var import_mode := false

func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#080d19")))
	var margin := UI.make_screen_margin(28)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)
	page.add_child(UI.make_label("AJUSTES", 40, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	page.add_child(UI.make_label("VOLUMEN DE AUDIO", 22, Color.WHITE))
	music_value = _add_slider(page, "Música del juego", Game.music_volume)
	voice_value = _add_slider(page, "Voces de personajes", Game.voice_volume)
	effects_value = _add_slider(page, "Efectos y sonidos de combate", Game.sfx_volume)
	music_value.value_changed.connect(func(v): Game.music_volume = v; Game.save_settings(); AudioManager.apply_volumes())
	voice_value.value_changed.connect(func(v): Game.voice_volume = v; Game.save_settings())
	effects_value.value_changed.connect(func(v): Game.sfx_volume = v; Game.save_settings())
	page.add_child(UI.make_label("ENTRENAMIENTO COMPARTIDO DE LA IA", 22, Color.WHITE))
	page.add_child(UI.make_label("Ambos luchadores alimentan la misma memoria. El aprendizaje se guarda automáticamente en este dispositivo.", 14, Color("#aab5d0")))
	var stats := UI.make_label("Asaltos registrados: %d   ·   Observaciones: %d" % [AITraining.matches, AITraining.observations], 15, Color("#ffd166"))
	page.add_child(stats)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 10)
	page.add_child(row)
	row.add_child(UI.make_small_button("EXPORTAR BLOQUE IA", _choose_export, Vector2(220, 48), 14))
	row.add_child(UI.make_small_button("IMPORTAR BLOQUE IA", _choose_import, Vector2(220, 48), 14))
	row.add_child(UI.make_small_button("GUARDAR MEMORIA", func(): _save_memory(), Vector2(190, 48), 14))
	status_label = UI.make_label("", 14, Color("#7bd957"), HORIZONTAL_ALIGNMENT_CENTER)
	page.add_child(status_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	page.add_child(UI.make_small_button("VOLVER", func(): Game.goto("select"), Vector2(240, 50), 18))
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.json", "Bloque de entrenamiento Fight Clash")
	file_dialog.file_selected.connect(_on_file_selected)
	add_child(file_dialog)

func _add_slider(parent: VBoxContainer, caption: String, initial: float) -> HSlider:
	var line := VBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	parent.add_child(line)
	line.add_child(UI.make_label(caption, 17, Color("#e6eaf5")))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = initial
	slider.custom_minimum_size = Vector2(300, 28)
	line.add_child(slider)
	return slider

func _choose_export() -> void:
	import_mode = false
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.current_file = "fight_clash_ai_training.json"
	file_dialog.popup_centered_ratio(0.75)

func _choose_import() -> void:
	import_mode = true
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.popup_centered_ratio(0.75)

func _on_file_selected(path: String) -> void:
	var ok := AITraining.import_file(path, true) if import_mode else AITraining.export_file(path)
	if ok:
		_status("Entrenamiento importado y combinado." if import_mode else "Bloque de IA exportado.")
	else:
		_status(AITraining.last_error)

func _status(message: String) -> void:
	status_label.text = message

func go_back() -> void:
	Game.goto("select")


func _save_memory() -> void:
	if AITraining.save_local():
		_status("Memoria guardada.")
	else:
		_status(AITraining.last_error)
