extends Control
## Ajustes globales de audio y administración del paquete de aprendizaje de IA.
var music_value: HSlider
var voice_value: HSlider
var effects_value: HSlider
var status_label: Label
var training_stats: Label
var file_dialog: FileDialog
var import_mode := false
var _file_return_focus: Control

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
	training_stats = UI.make_label("", 15, Color("#ffd166"))
	training_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(training_stats)
	_refresh_training_stats()
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 10)
	page.add_child(row)
	row.add_child(UI.make_small_button("EXPORTAR BLOQUE IA", _choose_export, Vector2(220, 48), 14))
	row.add_child(UI.make_small_button("IMPORTAR BLOQUE IA", _choose_import, Vector2(220, 48), 14))
	row.add_child(UI.make_small_button("GUARDAR MEMORIA", func(): _save_memory(), Vector2(190, 48), 14))
	status_label = UI.make_label("", 14, Color("#7bd957"), HORIZONTAL_ALIGNMENT_CENTER)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status_label)
	if not AITraining.last_error.is_empty():
		_status(AITraining.last_error, false)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	page.add_child(UI.make_small_button("VOLVER", func(): Game.goto("select"), Vector2(240, 50), 18))
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.json", "Bloque de entrenamiento Fight Clash")
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.canceled.connect(func():
		Controls.note_ui_cancel()
		_restore_file_focus())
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
	if OS.has_feature("web"):
		var path := "user://web_ai_export.json"
		if AITraining.export_file(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				JavaScriptBridge.download_buffer(bytes, "fight_clash_ai_training.json", "application/json")
				DirAccess.remove_absolute(path)
				_status("Bloque de IA exportado.")
				return
		_status("No se pudo exportar el bloque de IA.", false)
		return
	_file_return_focus = get_viewport().gui_get_focus_owner()
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.current_file = "fight_clash_ai_training.json"
	file_dialog.popup_centered_ratio(0.75)

func _choose_import() -> void:
	import_mode = true
	if OS.has_feature("web"):
		BrowserFiles.pick(self, _on_file_selected, "single", ".json", AITraining.MAX_MEMORY_BYTES)
		return
	_file_return_focus = get_viewport().gui_get_focus_owner()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.popup_centered_ratio(0.75)

func _on_file_selected(path: String) -> void:
	_restore_file_focus()
	var ok := AITraining.import_file(path, true) if import_mode else AITraining.export_file(path)
	if ok:
		var message := "Bloque de IA exportado."
		if import_mode:
			message = AITraining.last_import_status if not AITraining.last_import_status.is_empty() else "Entrenamiento importado y combinado."
		_status(message)
		_refresh_training_stats()
	else:
		_status(AITraining.last_error, false)


func _refresh_training_stats() -> void:
	training_stats.text = ("Asaltos: %d   ·   Observaciones: %d   ·   Muestras neuronales: %d\n" +
		"Redes: %d   ·   Replays guardados: %d/%d   ·   Historial evaluado: %d\n" +
		"Registros tácticos: %d   ·   Bloques identificados: %d") % [
		AITraining.matches, AITraining.observations, AITraining.neural_samples,
		0 if AITraining.neural_model.is_empty() else 1 + AITraining.neural_experts.size(),
		AITraining.replay_samples.size(), AITraining.MAX_REPLAY_SAMPLES, AITraining.replay_seen,
		AITraining.matchup_actions.size(), AITraining.imported_memories.size()]


func _status(message: String, success: bool = true) -> void:
	status_label.text = message
	status_label.add_theme_color_override("font_color", Color("#7bd957") if success else Color("#ff9b91"))

func _restore_file_focus() -> void:
	var target: Control = _file_return_focus if is_instance_valid(_file_return_focus) and is_ancestor_of(_file_return_focus) else music_value
	target.grab_focus.call_deferred()
	_file_return_focus = null


func go_back() -> void:
	if is_instance_valid(file_dialog) and file_dialog.visible:
		file_dialog.hide()
		Controls.note_ui_cancel()
		_restore_file_focus()
		return
	Game.goto("select")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		go_back()


func _save_memory() -> void:
	if AITraining.save_local():
		_status("Memoria guardada.")
		_refresh_training_stats()
	else:
		_status(AITraining.last_error, false)
