extends Control
## Configuración de controles: reasignar, probar y restaurar por jugador.

var waiting = null          # {"p": int, "act": String, "kind": "key"|"joy"}
var cells := {}             # "p_act" -> {"label", "key", "joy"}
var dev_btns := {}
var pad_lbl: Label
var info_lbl: Label
var _t := 0


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Mantiene el enrutamiento correcto según el modo real: P1 puede usar
	# cualquier mando en modo NPC y cada jugador su propio mando en versus.
	Controls.two_players = Game.mode == "versus"
	Controls.rebuild()
	add_child(UI.make_bg(Color("#0b0e17")))

	var margin := UI.make_screen_margin(18)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	# Barra superior fija: "Volver" siempre queda visible y al alcance del dedo.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	outer.add_child(top)
	var back := UI.back_button(func(): _back(), "◄ Volver", Vector2(168, 56))
	top.add_child(back)
	var title := UI.make_label("CONTROLES", 40, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(168, 0)
	top.add_child(balance)

	pad_lbl = UI.make_label(Controls.pads_summary(), 18, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER)
	outer.add_child(pad_lbl)

	# El contenido va en un área desplazable: antes desbordaba la pantalla y el botón quedaba fuera.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)

	# En pantallas estrechas apila las tarjetas para evitar columnas comprimidas.
	var row: BoxContainer
	if get_viewport_rect().size.x < 1050.0:
		row = VBoxContainer.new()
	else:
		row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	row.add_child(_build_player(1))
	row.add_child(_build_player(2))

	body.add_child(_build_touch_row())

	info_lbl = UI.make_label("", 18, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.custom_minimum_size = Vector2(minf(900.0, get_viewport_rect().size.x - 60.0), 0)
	info_lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(info_lbl)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(bottom)
	bottom.add_child(UI.back_button(func(): _back(), "◄ Volver", Vector2(260, 60)))
	back.grab_focus()
	_refresh()


func _build_player(p: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	mc.add_child(vb)
	vb.add_child(UI.make_label("JUGADOR %d" % p, 28, Color("#46d17a") if p == 1 else Color("#ff7a59"), HORIZONTAL_ALIGNMENT_CENTER))

	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 10)
	vb.add_child(dev_row)
	dev_row.add_child(UI.make_label("Mando:", 20))
	var db := UI.make_button("", func(): _cycle_device(p), Vector2(260, 44))
	dev_row.add_child(db)
	dev_btns[p] = db

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)
	grid.add_child(UI.make_label("Acción", 18, Color("#8a93b8")))
	grid.add_child(UI.make_label("Teclado", 18, Color("#8a93b8")))
	grid.add_child(UI.make_label("Mando", 18, Color("#8a93b8")))
	for act in Controls.ACTIONS:
		var l := UI.make_label(Controls.LABELS[act], 22)
		l.custom_minimum_size = Vector2(130, 0)
		grid.add_child(l)
		var kb := UI.make_button("", func(): _wait(p, act, "key"), Vector2(150, 42))
		grid.add_child(kb)
		var jb := UI.make_button("", func(): _wait(p, act, "joy"), Vector2(190, 42))
		if act == "left" or act == "right":
			jb.disabled = true
		grid.add_child(jb)
		cells["%d_%s" % [p, act]] = {"label": l, "key": kb, "joy": jb}

	vb.add_child(UI.make_button("Restaurar valores", func(): _reset(p), Vector2(260, 48)))
	return panel


func _build_touch_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(UI.make_label("Táctil · tamaño", 20, Color("#8a93b8")))
	row.add_child(_slider(0.7, 1.2, Controls.touch_scale, func(v):
		Controls.touch_scale = v
		Controls.save_cfg()))
	row.add_child(UI.make_label("transparencia", 20, Color("#8a93b8")))
	row.add_child(_slider(0.25, 1.0, Controls.touch_opacity, func(v):
		Controls.touch_opacity = v
		Controls.save_cfg()))
	return row


func _slider(lo: float, hi: float, val: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(260, 52)
	s.value_changed.connect(cb)
	return s


# ================================================================ acciones

func _wait(p: int, act: String, kind: String) -> void:
	waiting = {"p": p, "act": act, "kind": kind}
	var c: Dictionary = cells["%d_%s" % [p, act]]
	c[kind].text = "Pulsa…"


func _cycle_device(p: int) -> void:
	var order := [Controls.DEVICE_AUTO, Controls.DEVICE_ANY]
	for id in Input.get_connected_joypads():
		if not order.has(id):
			order.append(id)
	var cur := order.find(Controls.device[p])
	Controls.device[p] = order[(cur + 1) % order.size()]
	_apply()


func _reset(p: int) -> void:
	Controls.reset_player(p)
	_apply()


func _apply() -> void:
	Controls.rebuild()
	Controls.save_cfg()
	_refresh()


func _hint() -> String:
	if Controls.touch_enabled():
		return "Toca un botón de la tabla y luego pulsa la tecla o el botón del mando. «Volver» cancela la asignación."
	return "Pulsa un botón de la tabla y luego la tecla o botón que quieras. Esc cancela. Pulsa en el juego: la fila se ilumina para probar."


## Botón atrás de Android (lo llama main.gd).
func go_back() -> void:
	_back()


func _back() -> void:
	if waiting != null:
		# Con una asignación en curso, "Volver" solo la cancela (útil sin teclado).
		waiting = null
		_refresh()
		return
	Controls.save_cfg()
	var dest: String = Game.return_to
	Game.return_to = "menu"
	Game.goto(dest)


func _unhandled_input(event: InputEvent) -> void:
	# Esc / B / Círculo vuelven (cuando no se está asignando un botón)
	if waiting != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_back()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		_back()


func _input(event: InputEvent) -> void:
	if waiting == null:
		return
	var p: int = waiting.p
	var act: String = waiting.act
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			waiting = null
			_refresh()
			get_viewport().set_input_as_handled()
		elif waiting.kind == "key":
			var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			Controls.bindings[p][act].key = k
			waiting = null
			_apply()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and waiting.kind == "joy":
		Controls.bindings[p][act].joy = event.button_index
		waiting = null
		_apply()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	for p in [1, 2]:
		var dev := Controls.device_for(p)
		dev_btns[p].text = Controls.device_label(p)
		for act in Controls.ACTIONS:
			var c: Dictionary = cells["%d_%s" % [p, act]]
			var b: Dictionary = Controls.bindings[p][act]
			c.key.text = Controls.key_name(b.key)
			c.joy.text = Controls.joy_label(b.joy, dev)
	var conflicts := []
	for p in [1, 2]:
		var seen := {}
		for act in Controls.ACTIONS:
			var k: int = Controls.bindings[p][act].key
			if k != 0 and seen.has(k):
				conflicts.append("J%d: %s y %s comparten tecla" % [p, Controls.LABELS[seen[k]], Controls.LABELS[act]])
			seen[k] = act
	if conflicts.size() > 0:
		info_lbl.text = "Conflicto: " + "; ".join(conflicts)
		info_lbl.add_theme_color_override("font_color", Color("#ff9a5a"))
	else:
		info_lbl.text = _hint()
		info_lbl.add_theme_color_override("font_color", Color("#aab3d6"))


func _process(_delta: float) -> void:
	_t += 1
	if _t % 30 == 0:
		pad_lbl.text = Controls.pads_summary()
		_refresh_devices_only()
	for p in [1, 2]:
		for act in Controls.ACTIONS:
			var c: Dictionary = cells["%d_%s" % [p, act]]
			var on := Input.is_action_pressed("p%d_%s" % [p, act])
			c.label.add_theme_color_override("font_color", Color("#ffd166") if on else Color.WHITE)


func _refresh_devices_only() -> void:
	if waiting == null:
		_refresh()
