extends Control
## Update actions are explicit. Works with touch, keyboard, and TV/gamepad.
var status: Label
var info: Label
var bar: ProgressBar
var check_btn: Button
var download_btn: Button
var full_btn: Button
var apply_btn: Button
var back_btn: Button
var cancel_btn: Button
var reload_btn: Button
var pick_btn: Button
var _focus_serial := 0

func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))
	var margin := UI.make_screen_margin(28)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)
	box.add_child(UI.make_label("ACTUALIZACIONES DEL MOTOR", 36, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	var description := UI.make_label("Descargas oficiales de Fight Clash · conserva personajes, ajustes y memorias de IA.", 20, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(description)
	info = UI.make_label("", 18, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	status = UI.make_label("", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(status)
	bar = ProgressBar.new()
	bar.max_value = 1.0
	bar.custom_minimum_size.y = 28
	box.add_child(bar)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	check_btn = UI.make_button("Buscar actualización", EngineUpdates.check_now, Vector2(0, 52))
	download_btn = UI.primary(UI.make_button("Descargar actualización", _download_primary, Vector2(0, 52)))
	full_btn = UI.make_button("Descargar solo cambios (mientras juegas)", EngineUpdates.download, Vector2(0, 52))
	apply_btn = UI.primary(UI.make_button("Aplicar actualización y reiniciar", EngineUpdates.apply, Vector2(0, 52)))
	cancel_btn = UI.make_button("Cancelar operación", EngineUpdates.cancel, Vector2(0, 52))
	reload_btn = UI.make_button("Recargar sitio (Web)", _reload_web, Vector2(0, 52))
	pick_btn = UI.make_button("Aplicar ZIP descargado", _pick_web, Vector2(0,52))
	back_btn = UI.back_button(go_back, "Volver", Vector2(0,52))
	for b in [check_btn, download_btn, full_btn, pick_btn, apply_btn, cancel_btn, reload_btn, back_btn]:
		actions.add_child(b)
	EngineUpdates.changed.connect(_refresh)
	_refresh()
	if EngineUpdates.state == "idle" and EngineUpdates.detail.is_empty():
		EngineUpdates.check_now()

func _process(_dt: float) -> void:
	bar.value = EngineUpdates.progress

func _refresh() -> void:
	if not is_instance_valid(status):
		return
	var state := EngineUpdates.state
	var row := EngineUpdates.candidate
	info.text = "Edición: %s  ·  compilación local %s" % [EngineUpdates.select_asset(OS.get_name(), EngineUpdates._platform_features()), str(EngineUpdates.local.get("number", "de desarrollo"))]
	if not row.is_empty():
		info.text += "\n%s · SHA-256: %s" % [str(row.tag), str(row.sha256)]
	status.text = EngineUpdates.detail if not EngineUpdates.detail.is_empty() else "Busca actualizaciones cuando quieras."
	if state in ["downloading","verifying"]:
		status.text += "\nPuedes volver al juego sin cancelar."
	check_btn.visible = state in ["idle", "available", "error"]
	download_btn.visible = state == "available"
	full_btn.visible = state == "available" and OS.get_name()=="Android" and row.has("delta")
	apply_btn.visible = state == "ready"
	apply_btn.text = "Aplicar cambios y reiniciar" if row.has("delta") else "Abrir instalador de Android" if OS.get_name() == "Android" else "Aplicar y recargar juego" if OS.has_feature("web") else "Aplicar y reiniciar"
	pick_btn.visible = OS.has_feature("web") and state == "available"
	download_btn.text = "Descargar ZIP oficial de Web" if OS.has_feature("web") else "Descargar APK completa en segundo plano" if OS.get_name()=="Android" else "Descargar actualización"
	cancel_btn.visible = state in ["checking", "downloading", "verifying", "ready"]
	reload_btn.visible = OS.has_feature("web") and not EngineUpdates.busy()
	back_btn.disabled = state == "installing"
	back_btn.text = "Volver al juego (la descarga continúa)" if state in ["downloading","verifying"] else "Volver"
	bar.visible = state in ["downloading", "verifying", "ready", "installing"]
	_focus_serial += 1
	var serial := _focus_serial
	await get_tree().process_frame
	if not is_inside_tree() or serial != _focus_serial:
		return
	UI.wire_focus_navigation(self)
	var focused := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focused) or not is_ancestor_of(focused) or not focused.is_visible_in_tree() or (focused is BaseButton and focused.disabled):
		for button in [download_btn, apply_btn, check_btn, cancel_btn, back_btn]:
			if button.visible and not button.disabled:
				button.grab_focus()
				break

func _download_primary() -> void:
	EngineUpdates.download(OS.get_name()=="Android")

func _pick_web() -> void:
	BrowserFiles.pick(self,EngineUpdates.import_web,"single",".zip,application/zip")


func _reload_web() -> void:
	if OS.has_feature("web"):
		AITraining.flush_learning()
		Game.save_settings()
		JavaScriptBridge.eval("window.location.reload()", true)

func go_back() -> void:
	if EngineUpdates.state == "installing":
		return
	Game.goto(Game.submenu_parent)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		Controls.note_ui_cancel(event)
		go_back()
