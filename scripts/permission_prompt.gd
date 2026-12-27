class_name PermissionPrompt
extends Control
## Diálogo compartido de permisos. La lista empieza plegada y, al abrirse,
## ocupa el contenido desplazable, dejando los botones en un pie fijo.

signal confirmed
signal canceled

var panel: PanelContainer
var toggle_button: Button
var content_scroll: ScrollContainer
var permissions_list: VBoxContainer
var approve_button: Button
var cancel_button: Button
var title_label: Label
var summary_label: Label
var permission_count := 0
var _finished := false
var _title := ""
var _summary := ""
var _perms: Array = []
var _warning := ""
var _cancel_text := ""
var _approve_text := ""


func configure(title_text: String, summary_text: String, permissions: Array, warning: String, cancel_text: String, approve_text: String) -> void:
	_title = title_text
	_summary = summary_text
	_perms = permissions.duplicate()
	permission_count = _perms.size()
	_warning = warning
	_cancel_text = cancel_text
	_approve_text = approve_text


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var margin := UI.make_screen_margin(12)
	add_child(margin)
	var center := CenterContainer.new()
	margin.add_child(center)
	panel = PanelContainer.new()
	center.add_child(panel)
	var inner := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(inner)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	inner.add_child(box)

	var compact := get_viewport_rect().size.x < 650.0 or get_viewport_rect().size.y < 400.0
	var body_size := 16 if compact else 20
	# Todo el contenido explicativo se puede desplazar si la ventana es pequeña.
	# Su tamaño mínimo no depende de la longitud del texto ni de los permisos.
	content_scroll = ScrollContainer.new()
	content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_scroll.custom_minimum_size.y = 45
	content_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	content_scroll.follow_focus = true
	box.add_child(content_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	content_scroll.add_child(content)
	title_label = UI.make_label(_title, 22 if compact else 30, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title_label)
	toggle_button = UI.make_button("", _toggle, Vector2(0, 34 if compact else 46))
	toggle_button.add_theme_font_size_override("font_size", body_size)
	content.add_child(toggle_button)
	summary_label = UI.make_label(_summary, body_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(summary_label)
	permissions_list = VBoxContainer.new()
	permissions_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	permissions_list.add_theme_constant_override("separation", 7)
	content.add_child(permissions_list)
	for p in _perms:
		var label := UI.make_label("• " + str(CharDB.PERMISSIONS.get(p, p)), body_size, Color("#c9d0ea"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		permissions_list.add_child(label)
	if not _warning.is_empty():
		var warning_label := UI.make_label(_warning, body_size - 2, UI.C_YELLOW)
		warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		permissions_list.add_child(warning_label)
	var note := UI.make_label("Los scripts se ejecutan en un entorno aislado con límites.", body_size - 2, UI.C_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	permissions_list.add_child(note)

	# El pie nunca está dentro del ScrollContainer.
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)
	var narrow := get_viewport_rect().size.x < 520.0
	cancel_button = UI.make_button(("Omitir" if _cancel_text.begins_with("Omitir") else "Cancelar") if narrow else _cancel_text, func(): _finish(false), Vector2(0, 38 if compact else 56))
	approve_button = UI.primary(UI.make_button("Aprobar" if narrow else _approve_text, func(): _finish(true), Vector2(0, 38 if compact else 56)))
	for button in [cancel_button, approve_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", body_size)
		footer.add_child(button)

	# La navegación con teclado/mando se mantiene dentro del diálogo.
	toggle_button.focus_next = toggle_button.get_path_to(cancel_button)
	toggle_button.focus_previous = toggle_button.get_path_to(approve_button)
	toggle_button.focus_neighbor_bottom = toggle_button.get_path_to(cancel_button)
	cancel_button.focus_next = cancel_button.get_path_to(approve_button)
	cancel_button.focus_previous = cancel_button.get_path_to(toggle_button)
	cancel_button.focus_neighbor_top = cancel_button.get_path_to(toggle_button)
	cancel_button.focus_neighbor_right = cancel_button.get_path_to(approve_button)
	approve_button.focus_next = approve_button.get_path_to(toggle_button)
	approve_button.focus_previous = approve_button.get_path_to(cancel_button)
	approve_button.focus_neighbor_top = approve_button.get_path_to(toggle_button)
	approve_button.focus_neighbor_left = approve_button.get_path_to(cancel_button)
	# Evita que una dirección sin destino abandone el diálogo.
	for button in [toggle_button, cancel_button, approve_button]:
		for axis in ["focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom"]:
			if button.get(axis) == NodePath(""):
				button.set(axis, NodePath("."))

	permissions_list.hide()
	_update_toggle()
	_fit()
	resized.connect(_fit)
	cancel_button.grab_focus.call_deferred()


func _fit() -> void:
	if not is_instance_valid(panel):
		return
	var viewport_size := get_viewport_rect().size
	var insets := UI.safe_insets()
	var available_width := viewport_size.x - float(insets.left) - float(insets.right) - 24.0
	var available_height := viewport_size.y - float(insets.top) - float(insets.bottom) - 24.0
	if is_instance_valid(approve_button):
		var narrow := available_width < 496.0
		var compact := available_width < 626.0 or available_height < 376.0
		approve_button.text = "Aprobar" if narrow else _approve_text
		cancel_button.text = ("Omitir" if _cancel_text.begins_with("Omitir") else "Cancelar") if narrow else _cancel_text
		var font_size := 16 if compact else 20
		for button in [approve_button, cancel_button]:
			button.add_theme_font_size_override("font_size", font_size)
			button.custom_minimum_size.y = 38 if compact else 56
		toggle_button.add_theme_font_size_override("font_size", font_size)
		toggle_button.custom_minimum_size.y = 34 if compact else 46
		title_label.add_theme_font_size_override("font_size", 22 if compact else 30)
		summary_label.add_theme_font_size_override("font_size", font_size)
		for child in permissions_list.get_children():
			if child is Label:
				child.add_theme_font_size_override("font_size", font_size)
	panel.custom_minimum_size = Vector2(minf(760.0, maxf(200.0, available_width)),
		minf(480.0 if permissions_list.visible else 280.0, maxf(0.0, available_height)))


func _update_toggle() -> void:
	toggle_button.text = ("▾ Ocultar permisos" if permissions_list.visible else "▸ Ver permisos") + " (%d)" % permission_count
	if not _warning.is_empty():
		toggle_button.text += " · avisos"


func _toggle() -> void:
	permissions_list.visible = not permissions_list.visible
	content_scroll.scroll_vertical = 0
	_update_toggle()
	_fit()


func _finish(approve: bool) -> void:
	if _finished:
		return
	_finished = true
	approve_button.disabled = true
	cancel_button.disabled = true
	toggle_button.disabled = true
	if approve:
		confirmed.emit()
	else:
		canceled.emit()


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_BACK]) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		_finish(false)
