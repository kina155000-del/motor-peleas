extends CanvasLayer
## Non-modal, independent of the current match or menu. Never grabs gameplay focus.
var panel: PanelContainer
var title: Label
var install_button: Button
var later_button: Button
var displayed_key := ""
var confirming := false
var animation: Tween
var root: Control

func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Game.ui_theme
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -325
	panel.offset_right = 325
	panel.offset_top = -120
	var style := UI._box(Color("#161b29"), Color("#f1c85c"), 14, 2, true)
	panel.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	panel.add_child(col)
	title = UI.make_label("", 20, Color("#fff3cd"), HORIZONTAL_ALIGNMENT_CENTER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	install_button = UI.primary(UI.make_button("Instalar", _pressed, Vector2(210, 38)))
	later_button = UI.make_button("Más tarde", hide_notice, Vector2(180, 38))
	for b in [install_button, later_button]:
		b.focus_mode = Control.FOCUS_NONE
		row.add_child(b)
	panel.hide()
	EngineUpdates.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if EngineUpdates.state != "ready":
		confirming = false
		panel.hide()
		return
	var key := EngineUpdates.ready_key()
	if key == displayed_key or key.is_empty():
		return
	displayed_key = key
	show_notice(false)

func show_notice(confirm: bool = false) -> void:
	if EngineUpdates.state != "ready":
		return
	confirming = confirm
	title.text = "¿Instalar y reiniciar ahora? Se terminará el combate si estás jugando." if confirm else "¡Actualización del motor lista!\nMando: PAUSA o Configuración → Actualizar motor"
	install_button.text = "Instalar ahora" if confirm else "Instalar"
	later_button.text = "Seguir jugando" if confirm else "Más tarde"
	panel.show()
	if animation != null:
		animation.kill()
	panel.position.y = -panel.size.y - 28
	animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	animation.tween_property(panel,"position:y",12.0,0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not confirm:
		animation.tween_interval(12.0)
		animation.tween_property(panel,"position:y",-panel.size.y-28,0.25)
		animation.tween_callback(panel.hide)

func _pressed() -> void:
	if EngineUpdates.state != "ready":
		return
	if confirming:
		EngineUpdates.apply()
	else:
		show_notice(true)

func hide_notice() -> void:
	if animation != null:
		animation.kill()
	confirming = false
	panel.hide()
