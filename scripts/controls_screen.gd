extends Control
## Controles en una sola pantalla: una tabla con los dos jugadores, sin desplazamiento.

const ROWS := ["left", "right", "up", "down", "jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause"]

var waiting = null          # {"p": int, "act": String, "kind": "key"|"joy"}
var cells := {}             # "p_act" -> {"key", "joy"}
var dev_btns := {}
var info_lbl: Label
var test_lbl: Label


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Controls.two_players = Game.mode == "versus"
	Controls.rebuild()
	add_child(UI.make_bg(Color("#0b0e17")))
	var margin := UI.make_screen_margin(16)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)
	outer.add_child(UI.make_label("CONTROLES", 38, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER))

	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(grid_scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5)
	grid_scroll.add_child(grid)
	for t in ["ACCIÓN", "J1 · MANDO", "J1 · TECLA", "J2 · MANDO", "J2 · TECLA"]:
		grid.add_child(UI.make_label(t, 17, UI.C_YELLOW if t.begins_with("J2") else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	for act in ROWS:
		grid.add_child(UI.make_label(Controls.LABELS[act], 17, Color("#e7c77e")))
		for p in [1, 2]:
			var jb := _cell(func(): _wait(p, act, "joy"))
			var kb := _cell(func(): _wait(p, act, "key"))
			grid.add_child(jb)
			grid.add_child(kb)
			cells["%d_%s" % [p, act]] = {"joy": jb, "key": kb}
	grid.add_child(UI.make_label("Mando", 17, Color("#e7c77e")))
	for p in [1, 2]:
		var db := _cell(func(): _cycle_device(p))
		grid.add_child(db)
		dev_btns[p] = db
		grid.add_child(_cell(func(): _reset(p), "RESTAURAR"))

	info_lbl = UI.make_label("", 16, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	info_lbl.clip_text = true
	outer.add_child(info_lbl)
	test_lbl = UI.make_label("PROBADOR: pulsa cualquier botón, cruceta o stick y aquí verás qué detecta · Pausa también se puede reasignar", 16, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	test_lbl.clip_text = true
	outer.add_child(test_lbl)
	var back := UI.back_button(func(): _back(), "B · VOLVER", Vector2(260, 46))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(back)
	_refresh()
	cells["1_up"].joy.grab_focus()


func _cell(cb: Callable, text: String = "—") -> Button:
	var b := UI.make_small_button(text, cb, Vector2(0, 38), 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	return b


func _wait(p: int, act: String, kind: String) -> void:
	waiting = {"p": p, "act": act, "kind": kind}
	cells["%d_%s" % [p, act]][kind].text = "Pulsa…"
	info_lbl.text = "Pulsa el nuevo botón o tecla. Si estaba asignado, se intercambia. Esc cancela."


func _cycle_device(p: int) -> void:
	var order := [Controls.DEVICE_AUTO, Controls.DEVICE_ANY]
	for id in Input.get_connected_joypads():
		if not order.has(id) and not (Controls.two_players and Controls.device[3 - p] == id):
			order.append(id)
	Controls.device[p] = order[(order.find(Controls.device[p]) + 1) % order.size()]
	_apply()


func _reset(p: int) -> void:
	Controls.reset_player(p)
	_apply()


func _apply() -> void:
	Controls.rebuild()
	Controls.save_cfg()
	_refresh()


## Botón atrás de Android (lo llama main.gd).
func go_back() -> void:
	_back()


func _back() -> void:
	if waiting != null:
		waiting = null
		_refresh()
		return
	Controls.save_cfg()
	var dest: String = Game.return_to
	Game.return_to = "select"
	Game.goto(dest)


func _unhandled_input(event: InputEvent) -> void:
	if waiting != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_BACK]:
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		_back()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		_back()


## Probador: muestra lo que envía cada mando.
func _show_input(event: InputEvent) -> void:
	var what := ""
	if event is InputEventJoypadButton and event.pressed:
		what = Controls.joy_label(event.button_index, event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		match event.axis:
			JOY_AXIS_LEFT_X: what = "stick izquierdo " + ("→" if event.axis_value > 0 else "←")
			JOY_AXIS_LEFT_Y: what = "stick izquierdo " + ("↓" if event.axis_value > 0 else "↑")
			JOY_AXIS_RIGHT_X: what = "stick derecho " + ("→" if event.axis_value > 0 else "←")
			JOY_AXIS_RIGHT_Y: what = "stick derecho " + ("↓" if event.axis_value > 0 else "↑")
			JOY_AXIS_TRIGGER_LEFT: what = "L2"
			JOY_AXIS_TRIGGER_RIGHT: what = "R2"
			_: what = "eje %d" % event.axis
	elif event is InputEventKey and event.pressed and not event.echo:
		what = "tecla " + Controls.key_name(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	if what == "":
		return
	var who := "Teclado" if event is InputEventKey else "Mando %d" % event.device
	test_lbl.text = "PROBADOR · %s: %s" % [who, what]


func _input(event: InputEvent) -> void:
	_show_input(event)
	if waiting == null:
		return
	var p: int = waiting.p
	var act: String = waiting.act
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode not in [KEY_ESCAPE, KEY_BACK] and waiting.kind == "key":
			Controls.assign_binding(p, act, "key", event.physical_keycode if event.physical_keycode != 0 else event.keycode)
		elif event.keycode not in [KEY_ESCAPE, KEY_BACK]:
			return
		Controls.note_ui_cancel(event)
		waiting = null
		_apply()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		if waiting.kind != "joy":
			if event.button_index == JOY_BUTTON_B:
				Controls.note_ui_cancel(event)
				waiting = null
				_refresh()
			return
		Controls.assign_binding(p, act, "joy", event.button_index)
		waiting = null
		_apply()


func _refresh() -> void:
	var clash := []
	for p in [1, 2]:
		var dev := Controls.device_for(p)
		dev_btns[p].text = Controls.device_label(p)
		var seen := {}
		for act in ROWS:
			var b: Dictionary = Controls.bindings[p][act]
			cells["%d_%s" % [p, act]].key.text = Controls.key_name(b.key)
			cells["%d_%s" % [p, act]].joy.text = Controls.joy_label(b.joy, dev)
		for act in Controls.ACTIONS:
			var k: int = Controls.bindings[p][act].key
			if k != 0 and seen.has(k) and not (act == "jump" and seen[k] == "up"):
				clash.append("J%d: %s y %s comparten tecla" % [p, Controls.LABELS[seen[k]], Controls.LABELS[act]])
			seen[k] = act
	info_lbl.text = "Conflicto: " + "; ".join(clash) if clash.size() > 0 else Controls.pads_summary()
