extends Control
## Configuración de controles: reasignar, probar y restaurar por jugador.

var waiting = null          # {"p": int, "act": String, "kind": "key"|"joy"}
var cells := {}             # "p_act" -> {"label", "key", "joy"}
var dev_btns := {}
var pad_lbl: Label
var info_lbl: Label
var _t := 0
var snap := {}              # estado al entrar, para poder cancelar


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Controls.two_players = true
	Controls.rebuild()
	snap = _snapshot()
	add_child(UI.make_bg(Color("#0b0e17")))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	margin.add_child(outer)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 24)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(head)
	head.add_child(UI.make_label("CONTROLES", 32, Color("#ffd166")))
	pad_lbl = UI.make_label(Controls.pads_summary(), 16, Color("#8a93b8"))
	head.add_child(pad_lbl)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	outer.add_child(row)
	row.add_child(_build_player(1))
	row.add_child(_build_player(2))

	outer.add_child(_build_touch_row())

	info_lbl = UI.make_label("Pulsa un botón de la tabla y luego la tecla o botón del mando que quieras. Esc cancela. Al pulsar en el juego, la fila se ilumina para probar.", 18, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 16)
	outer.add_child(info_lbl)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 24)
	outer.add_child(bar)
	bar.add_child(UI.make_button("Cancelar", func(): _cancel(), Vector2(260, 60)))
	var ok_btn := UI.make_button("Aceptar y guardar", func(): _accept(), Vector2(320, 60))
	bar.add_child(ok_btn)
	ok_btn.grab_focus()
	_refresh()


func _build_player(p: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	mc.add_child(vb)
	vb.add_child(UI.make_label("JUGADOR %d" % p, 24, Color("#46d17a") if p == 1 else Color("#ff7a59"), HORIZONTAL_ALIGNMENT_CENTER))

	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 10)
	vb.add_child(dev_row)
	dev_row.add_child(UI.make_label("Mando:", 17))
	var db := UI.make_small_button("", func(): _cycle_device(p), Vector2(260, 34))
	dev_row.add_child(db)
	dev_btns[p] = db

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(grid)
	grid.add_child(UI.make_label("Acción", 15, Color("#8a93b8")))
	grid.add_child(UI.make_label("Teclado", 15, Color("#8a93b8")))
	grid.add_child(UI.make_label("Mando", 15, Color("#8a93b8")))
	for act in Controls.ACTIONS:
		var l := UI.make_label(Controls.LABELS[act], 18)
		l.custom_minimum_size = Vector2(130, 0)
		grid.add_child(l)
		var kb := UI.make_small_button("", func(): _wait(p, act, "key"), Vector2(150, 32))
		grid.add_child(kb)
		var jb := UI.make_small_button("", func(): _wait(p, act, "joy"), Vector2(190, 32))
		if act == "left" or act == "right":
			jb.disabled = true
		grid.add_child(jb)
		cells["%d_%s" % [p, act]] = {"label": l, "key": kb, "joy": jb}

	vb.add_child(UI.make_small_button("Restaurar valores", func(): _reset(p), Vector2(260, 34)))
	return panel


func _build_touch_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(UI.make_label("Táctil · tamaño", 17, Color("#8a93b8")))
	row.add_child(_slider(0.7, 1.2, Controls.touch_scale, func(v): Controls.touch_scale = v; _update_info()))
	row.add_child(UI.make_label("transparencia", 17, Color("#8a93b8")))
	row.add_child(_slider(0.25, 1.0, Controls.touch_opacity, func(v): Controls.touch_opacity = v; _update_info()))
	return row


func _slider(lo: float, hi: float, val: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(260, 30)
	s.value_changed.connect(cb)
	return s


# ================================================================ acciones

func _wait(p: int, act: String, kind: String) -> void:
	if waiting != null and waiting.p == p and waiting.act == act and waiting.kind == kind:
		waiting = null          # tocar de nuevo la misma casilla cancela
		_refresh()
		return
	waiting = {"p": p, "act": act, "kind": kind}
	var c: Dictionary = cells["%d_%s" % [p, act]]
	c[kind].text = "Pulsa…"


func _cycle_device(p: int) -> void:
	var order := [Controls.DEVICE_AUTO, Controls.DEVICE_ANY, 0, 1, 2, 3]
	var cur := order.find(Controls.device[p])
	Controls.device[p] = order[(cur + 1) % order.size()]
	_apply()


func _reset(p: int) -> void:
	Controls.reset_player(p)
	_apply()


func _apply() -> void:
	Controls.rebuild()
	_refresh()


func _snapshot() -> Dictionary:
	return {
		"b": Controls.bindings.duplicate(true),
		"d": Controls.device.duplicate(),
		"s": Controls.touch_scale,
		"o": Controls.touch_opacity,
	}


func _is_dirty() -> bool:
	return hash(_snapshot()) != hash(snap)


func _leave() -> void:
	var dest: String = Game.return_to
	Game.return_to = "menu"
	Game.goto(dest)


func _accept() -> void:
	Controls.save_cfg()
	_leave()


func _cancel() -> void:
	Controls.bindings = snap.b.duplicate(true)
	Controls.device = snap.d.duplicate()
	Controls.touch_scale = snap.s
	Controls.touch_opacity = snap.o
	Controls.rebuild()
	_leave()


func go_back() -> void:
	# Botón "atrás" de Android / Esc: primero cancela una asignación en curso, luego descarta cambios
	if waiting != null:
		waiting = null
		_refresh()
	else:
		_cancel()


func _input(event: InputEvent) -> void:
	if waiting == null:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_cancel()
			get_viewport().set_input_as_handled()
		return
	var p: int = waiting.p
	var act: String = waiting.act
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			waiting = null
			_refresh()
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
	_update_info()


func _update_info() -> void:
	var conflicts := []
	for p in [1, 2]:
		var seen := {}
		for act in Controls.ACTIONS:
			var k: int = Controls.bindings[p][act].key
			if k != 0 and seen.has(k):
				conflicts.append("J%d: %s y %s comparten tecla" % [p, Controls.LABELS[seen[k]], Controls.LABELS[act]])
			seen[k] = act
	var dirty := _is_dirty()
	if conflicts.size() > 0:
		info_lbl.text = "⚠ Conflicto: " + "; ".join(conflicts)
		info_lbl.add_theme_color_override("font_color", Color("#ff9a5a"))
	elif dirty:
		info_lbl.text = "Hay cambios sin guardar: pulsa «Aceptar y guardar» para conservarlos o «Cancelar» para descartarlos."
		info_lbl.add_theme_color_override("font_color", Color("#ffd166"))
	else:
		info_lbl.text = "Pulsa un botón de la tabla y luego la tecla o botón que quieras (vuelve a pulsarlo para cancelar). Pulsa en el juego: la fila se ilumina para probar."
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
