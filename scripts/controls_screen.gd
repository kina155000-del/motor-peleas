extends Control
## Controles por jugador. En MANDO se ve cada botón y se elige qué hace; en
## TECLADO se toca una acción y se pulsa la tecla nueva. Todo sin desplazamiento.

const ROWS := ["left", "right", "up", "down", "jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause", "swap1", "swap2"]
const NAMES := {
	"": "Nada", "left": "Izquierda", "right": "Derecha", "up": "Arriba", "down": "Abajo", "jump": "Saltar",
	"a1": "Ataque 1", "a2": "Ataque 2", "a3": "Ataque 3", "ulti": "Ulti", "shield": "Escudo", "dash": "Dash", "pause": "Pausa",
	"swap1": "Relevo 1", "swap2": "Relevo 2",
}
## Botones del mando que se pueden configurar; "lt"/"rt" son los gatillos.
const PAD_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, "lt", "rt",
	JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_BACK, JOY_BUTTON_START,
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

var player := 1
var view := "joy"
var waiting = null          # {"p": int, "act": String, "kind": "key"}
var choosing = null         # botón del mando que se está configurando
var cells := {}             # "p_act" -> {"key"}
var pad_cells := {}         # botón -> {"name": Label, "btn": Button}
var player_btns := {}
var view_btns := {}
var dev_btn: Button
var aim_btn: Button
var info_lbl: Label
var test_lbl: Label
var help_lbl: Label
var page: VBoxContainer
var picker: VBoxContainer
var picker_title: Label
var picker_btns := {}
var pad_grid: GridContainer
var key_grid: GridContainer
var message := ""


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Controls.two_players = Game.mode == "versus"
	Controls.relay = false
	Controls.rebuild()
	add_child(UI.make_bg(Color("#0b0e17")))
	var margin := UI.make_screen_margin(16)
	add_child(margin)
	var holder := VBoxContainer.new()
	margin.add_child(holder)
	page = _column(holder)
	page.add_child(UI.make_label("CONTROLES", 36, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER))

	var tabs := _row(page)
	for p in [1, 2]:
		player_btns[p] = _cell(func(): _show_player(p))
		tabs.add_child(player_btns[p])
	var gap := Control.new()
	gap.custom_minimum_size.x = 30
	tabs.add_child(gap)
	for kind in ["joy", "key"]:
		view_btns[kind] = _cell(func(): show_view(kind))
		tabs.add_child(view_btns[kind])
	help_lbl = UI.make_label("", 17, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	page.add_child(help_lbl)

	pad_grid = _grid(page)
	for button in PAD_BUTTONS:
		var name_lbl := UI.make_label("", 20, Color("#e7c77e"), HORIZONTAL_ALIGNMENT_RIGHT)
		name_lbl.custom_minimum_size.x = 170
		pad_grid.add_child(name_lbl)
		var btn := _cell(func(): _choose(button))
		pad_grid.add_child(btn)
		pad_cells[button] = {"name": name_lbl, "btn": btn}
	key_grid = _grid(page)
	var made := {}
	for act in ROWS:
		var name_lbl := UI.make_label(NAMES[act], 20, Color("#e7c77e"), HORIZONTAL_ALIGNMENT_RIGHT)
		name_lbl.custom_minimum_size.x = 170
		key_grid.add_child(name_lbl)
		var btn := _cell(func(): _wait(player, act))
		key_grid.add_child(btn)
		made[act] = btn
	for p in [1, 2]:
		for act in ROWS:
			cells["%d_%s" % [p, act]] = {"key": made[act]}

	var options := _row(page)
	dev_btn = _cell(func(): _cycle_device(player))
	options.add_child(dev_btn)
	aim_btn = _cell(_toggle_aim)
	options.add_child(aim_btn)
	options.add_child(_cell(func(): _reset(player), "RESTAURAR"))

	info_lbl = UI.make_label("", 16, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	info_lbl.clip_text = true
	page.add_child(info_lbl)
	test_lbl = UI.make_label("PROBADOR: pulsa cualquier botón, cruceta o stick y aquí verás qué hace", 16, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	test_lbl.clip_text = true
	page.add_child(test_lbl)
	var back := UI.back_button(func(): _back(), "B · VOLVER", Vector2(260, 46))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(back)

	_build_picker(holder)
	_refresh()
	pad_cells[JOY_BUTTON_A].btn.grab_focus()


## Lista grande de funciones que sustituye a la pantalla mientras se elige.
func _build_picker(holder: VBoxContainer) -> void:
	picker = _column(holder)
	picker.alignment = BoxContainer.ALIGNMENT_CENTER
	picker.visible = false
	picker_title = UI.make_label("", 32, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	picker.add_child(picker_title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	picker.add_child(grid)
	for act in ["jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause", "swap1", "swap2", ""]:
		var btn := UI.make_small_button(NAMES[act], func(): _assign(act), Vector2(250, 62), 22)
		grid.add_child(btn)
		picker_btns[act] = btn
	var cancel := UI.back_button(func(): _close_picker(), "B · CANCELAR", Vector2(260, 46))
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picker.add_child(cancel)


func _column(parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	return box


func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	return row


func _grid(parent: Node) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	return grid


func _cell(cb: Callable, text: String = "—") -> Button:
	var b := UI.make_small_button(text, cb, Vector2(0, 42), 18)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	return b


func show_view(kind: String) -> void:
	view = kind
	waiting = null
	message = ""
	_refresh()


func _show_player(p: int) -> void:
	player = p
	waiting = null
	message = ""
	_refresh()


## Acción que hace ahora ese botón del mando ("" = ninguna).
func action_of(p: int, button) -> String:
	if button is String:
		return Controls.triggers[p][button]
	for act in Controls.ACTIONS:
		if int(Controls.bindings[p][act].joy) == int(button):
			return act
	return ""


func _pad_name(button) -> String:
	var dev := Controls.device_for(player)
	var ps := Controls.is_playstation(dev)
	if button is String:
		return ("L2" if ps else "LT") if button == "lt" else ("R2" if ps else "RT")
	match int(button):
		JOY_BUTTON_DPAD_LEFT: return "Cruceta ◀"
		JOY_BUTTON_DPAD_RIGHT: return "Cruceta ▶"
	return Controls.joy_label(int(button), dev)


func _choose(button) -> void:
	choosing = button
	picker_title.text = "J%d · ¿Qué hace el botón %s?" % [player, _pad_name(button)]
	# Solo los gatillos se pueden dejar sin función: así ninguna acción se pierde.
	picker_btns[""].visible = button is String
	var current := action_of(player, button)
	for act in picker_btns:
		picker_btns[act].text = ("✓ " if act == current else "") + NAMES[act]
	page.visible = false
	picker.visible = true
	UI.wire_focus_navigation(self)
	picker_btns[current if current != "" or button is String else "jump"].grab_focus()


func _assign(act: String) -> void:
	var button = choosing
	if button == null:
		return
	var before := action_of(player, button)
	message = "%s ahora hace: %s" % [_pad_name(button), NAMES[act]]
	if button is String:
		Controls.set_trigger(player, button, act)
	elif act != before:
		var old := int(Controls.bindings[player][act].joy)
		Controls.assign_binding(player, act, "joy", int(button))
		if old >= 0 and old in PAD_BUTTONS:
			message += " · %s pasa a: %s" % [_pad_name(old), NAMES[before]]
	_close_picker()
	_apply()


func _close_picker() -> void:
	var button = choosing
	choosing = null
	picker.visible = false
	page.visible = true
	UI.wire_focus_navigation(self)
	if button != null:
		pad_cells[button].btn.grab_focus()


func _wait(p: int, act: String) -> void:
	waiting = {"p": p, "act": act, "kind": "key"}
	cells["%d_%s" % [p, act]].key.text = "Pulsa una tecla…"
	info_lbl.text = "Pulsa la tecla nueva. Si ya se usaba, se intercambia. Esc o B cancela."


func _toggle_aim() -> void:
	Game.aim_assist = not Game.aim_assist
	Game.save_settings()
	_refresh()


func _cycle_device(p: int) -> void:
	var order := [Controls.DEVICE_AUTO, Controls.DEVICE_ANY]
	for id in Input.get_connected_joypads():
		if not order.has(id) and not (Controls.two_players and Controls.device[3 - p] == id):
			order.append(id)
	Controls.device[p] = order[(order.find(Controls.device[p]) + 1) % order.size()]
	_apply()


func _reset(p: int) -> void:
	Controls.reset_player(p)
	message = "Controles del jugador %d restaurados" % p
	_apply()


func _apply() -> void:
	Controls.rebuild()
	Controls.save_cfg()
	_refresh()


## Botón atrás de Android (lo llama main.gd).
func go_back() -> void:
	_back()


func _back() -> void:
	if choosing != null:
		_close_picker()
		return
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


## Probador: muestra lo que envía cada mando y qué función tiene.
func _show_input(event: InputEvent) -> void:
	var what := ""
	var does := ""
	if event is InputEventJoypadButton and event.pressed:
		what = Controls.joy_label(event.button_index, event.device)
		if event.button_index in PAD_BUTTONS:
			does = NAMES[action_of(player, event.button_index)]
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		match event.axis:
			JOY_AXIS_LEFT_X: what = "stick izquierdo " + ("→" if event.axis_value > 0 else "←")
			JOY_AXIS_LEFT_Y: what = "stick izquierdo " + ("↓" if event.axis_value > 0 else "↑")
			JOY_AXIS_RIGHT_X: what = "stick derecho " + ("→" if event.axis_value > 0 else "←")
			JOY_AXIS_RIGHT_Y: what = "stick derecho " + ("↓" if event.axis_value > 0 else "↑")
			JOY_AXIS_TRIGGER_LEFT:
				what = _pad_name("lt")
				does = NAMES[action_of(player, "lt")]
			JOY_AXIS_TRIGGER_RIGHT:
				what = _pad_name("rt")
				does = NAMES[action_of(player, "rt")]
			_: what = "eje %d" % event.axis
	elif event is InputEventKey and event.pressed and not event.echo:
		what = "tecla " + Controls.key_name(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	if what == "":
		return
	var who := "Teclado" if event is InputEventKey else "Mando %d" % event.device
	test_lbl.text = "PROBADOR · %s: %s%s" % [who, what, "  →  " + does if does != "" else ""]


func _input(event: InputEvent) -> void:
	_show_input(event)
	if waiting == null:
		return
	var p: int = waiting.p
	var act: String = waiting.act
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode not in [KEY_ESCAPE, KEY_BACK]:
			Controls.assign_binding(p, act, "key", event.physical_keycode if event.physical_keycode != 0 else event.keycode)
		Controls.note_ui_cancel(event)
		waiting = null
		_apply()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		if event.button_index == JOY_BUTTON_B:
			Controls.note_ui_cancel(event)
			waiting = null
			_refresh()


func _refresh() -> void:
	for p in [1, 2]:
		player_btns[p].text = ("▶ " if p == player else "") + "JUGADOR %d" % p
	view_btns.joy.text = ("▶ " if view == "joy" else "") + "MANDO"
	view_btns.key.text = ("▶ " if view == "key" else "") + "TECLADO"
	pad_grid.visible = view == "joy"
	key_grid.visible = view == "key"
	help_lbl.text = "Elige un botón y decide qué hace. El stick siempre mueve; los relevos son del modo 3 vs 3." if view == "joy" \
		else "Elige una acción y pulsa la tecla que quieras usar."
	for button in PAD_BUTTONS:
		pad_cells[button].name.text = _pad_name(button)
		pad_cells[button].btn.text = NAMES[action_of(player, button)]
	for act in ROWS:
		cells["%d_%s" % [player, act]].key.text = Controls.key_name(Controls.bindings[player][act].key)
	dev_btn.text = "MANDO: %s" % Controls.device_label(player)
	aim_btn.text = "AUTO APUNTADO: %s" % ("SÍ" if Game.aim_assist else "NO")
	var clash := []
	for p in [1, 2]:
		var seen := {}
		for act in Controls.ACTIONS:
			var k: int = Controls.bindings[p][act].key
			if k != 0 and seen.has(k) and not (act == "jump" and seen[k] == "up"):
				clash.append("J%d: %s y %s comparten tecla" % [p, NAMES[seen[k]], NAMES[act]])
			seen[k] = act
	if clash.size() > 0:
		info_lbl.text = "Conflicto: " + "; ".join(clash)
	else:
		info_lbl.text = message if message != "" else Controls.pads_summary()
	UI.wire_focus_navigation(self)
