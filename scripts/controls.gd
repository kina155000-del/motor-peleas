extends Node
## Entrada unificada (autoload "Controls").
## El personaje solo conoce acciones lógicas (ataque_1, ataque_2, ataque_3,
## ulti, escudo...). Aquí se traducen teclado y mando a esas acciones, por jugador.

const ACTIONS := ["left", "right", "up", "down", "jump", "a1", "a2", "a3", "ulti", "shield", "dash"]
const LABELS := {
	"left": "Izquierda", "right": "Derecha", "up": "Arriba", "down": "Abajo", "jump": "Saltar",
	"a1": "ataque_1", "a2": "ataque_2", "a3": "ataque_3",
	"ulti": "ulti", "shield": "escudo", "dash": "dash",
}
const CFG_PATH := "user://controls.cfg"
const DEVICE_AUTO := -2
const DEVICE_ANY := -1

var bindings := {}        # bindings[p][accion] = {"key": int, "joy": int}
var device := {1: DEVICE_AUTO, 2: DEVICE_AUTO}
var two_players := false
var touch_scale := 1.0          # tamaño de los botones táctiles (0.7 – 1.2)
var touch_opacity := 0.75       # transparencia de los botones táctiles (0.25 – 1.0)
var touch_force := false        # forzar controles táctiles (pruebas)
var touch_aim := Vector2.ZERO   # dirección del joystick táctil de apuntado (jugador 1)


func _ready() -> void:
	reset_player(1)
	reset_player(2)
	load_cfg()
	rebuild()
	Input.joy_connection_changed.connect(func(_id, _connected): rebuild())


# ---------------------------------------------------------------- valores por defecto

func reset_player(p: int) -> void:
	if p == 1:
		bindings[1] = {
			"left": {"key": KEY_A, "joy": -1},
			"right": {"key": KEY_D, "joy": -1},
			"up": {"key": KEY_W, "joy": JOY_BUTTON_DPAD_UP},
			"down": {"key": KEY_S, "joy": JOY_BUTTON_DPAD_DOWN},
			"jump": {"key": KEY_SPACE, "joy": JOY_BUTTON_A},
			"a1": {"key": KEY_J, "joy": JOY_BUTTON_X},
			"a2": {"key": KEY_K, "joy": JOY_BUTTON_Y},
			"a3": {"key": KEY_L, "joy": JOY_BUTTON_B},
			"ulti": {"key": KEY_U, "joy": JOY_BUTTON_RIGHT_SHOULDER},
			"shield": {"key": KEY_I, "joy": JOY_BUTTON_LEFT_SHOULDER},
			"dash": {"key": KEY_SHIFT, "joy": JOY_BUTTON_LEFT_STICK},
		}
	else:
		bindings[2] = {
			"left": {"key": KEY_LEFT, "joy": -1},
			"right": {"key": KEY_RIGHT, "joy": -1},
			"up": {"key": KEY_UP, "joy": JOY_BUTTON_DPAD_UP},
			"down": {"key": KEY_DOWN, "joy": JOY_BUTTON_DPAD_DOWN},
			"jump": {"key": KEY_UP, "joy": JOY_BUTTON_A},
			"a1": {"key": KEY_COMMA, "joy": JOY_BUTTON_X},
			"a2": {"key": KEY_PERIOD, "joy": JOY_BUTTON_Y},
			"a3": {"key": KEY_SLASH, "joy": JOY_BUTTON_B},
			"ulti": {"key": KEY_SEMICOLON, "joy": JOY_BUTTON_RIGHT_SHOULDER},
			"shield": {"key": KEY_APOSTROPHE, "joy": JOY_BUTTON_LEFT_SHOULDER},
			"dash": {"key": KEY_KP_0, "joy": JOY_BUTTON_LEFT_STICK},
		}
	device[p] = DEVICE_AUTO


# ---------------------------------------------------------------- InputMap

func device_for(p: int) -> int:
	var d: int = device[p]
	if d == DEVICE_AUTO:
		if two_players:
			return p - 1
		return DEVICE_ANY if p == 1 else 1
	return d


func rebuild() -> void:
	for p in [1, 2]:
		var dev := device_for(p)
		for act in ACTIONS:
			var aname := "p%d_%s" % [p, act]
			if InputMap.has_action(aname):
				InputMap.erase_action(aname)
			InputMap.add_action(aname, 0.5)
			var b: Dictionary = bindings[p][act]
			if b.key != 0:
				_add_key(aname, b.key)
			if b.joy >= 0:
				_add_joy_button(aname, b.joy, dev)
			# Extras fijos
			match act:
				"left":
					_add_joy_button(aname, JOY_BUTTON_DPAD_LEFT, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_X, -1.0, dev)
				"right":
					_add_joy_button(aname, JOY_BUTTON_DPAD_RIGHT, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_X, 1.0, dev)
				"up":
					_add_joy_button(aname, JOY_BUTTON_DPAD_UP, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_Y, -1.0, dev)
				"down":
					_add_joy_button(aname, JOY_BUTTON_DPAD_DOWN, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_Y, 1.0, dev)
				"jump":
					_add_joy_button(aname, JOY_BUTTON_DPAD_UP, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_Y, -1.0, dev)
					if p == 1:
						_add_key(aname, KEY_SPACE)
				_:
					if p == 2:
						var kp := {"a1": KEY_KP_1, "a2": KEY_KP_2, "a3": KEY_KP_3, "ulti": KEY_KP_4, "shield": KEY_KP_5, "dash": KEY_KP_0}
						if kp.has(act):
							_add_key(aname, kp[act])

		# Stick derecho: apuntado analógico independiente del movimiento.
		for aim_act in ["aim_left", "aim_right", "aim_up", "aim_down"]:
			var aim_name := "p%d_%s" % [p, aim_act]
			if InputMap.has_action(aim_name):
				InputMap.erase_action(aim_name)
			InputMap.add_action(aim_name, 0.25)
		_add_joy_axis("p%d_aim_left" % p, JOY_AXIS_RIGHT_X, -1.0, dev)
		_add_joy_axis("p%d_aim_right" % p, JOY_AXIS_RIGHT_X, 1.0, dev)
		_add_joy_axis("p%d_aim_up" % p, JOY_AXIS_RIGHT_Y, -1.0, dev)
		_add_joy_axis("p%d_aim_down" % p, JOY_AXIS_RIGHT_Y, 1.0, dev)


func _add_key(action: String, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode as Key
	InputMap.action_add_event(action, ev)


func _add_joy_button(action: String, button: int, dev: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button as JoyButton
	ev.device = dev
	InputMap.action_add_event(action, ev)


func _add_joy_axis(action: String, axis: int, value: float, dev: int) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = value
	ev.device = dev
	InputMap.action_add_event(action, ev)


# ---------------------------------------------------------------- táctil

func touch_enabled() -> bool:
	return touch_force or DisplayServer.is_touchscreen_available()


# ---------------------------------------------------------------- lectura por tick

func read(p: int) -> Dictionary:
	var pre := "p%d_" % p
	var move := Input.get_axis(pre + "left", pre + "right")
	var vertical := Input.get_axis(pre + "up", pre + "down")
	var aim := Vector2(
		Input.get_axis(pre + "aim_left", pre + "aim_right"),
		Input.get_axis(pre + "aim_up", pre + "aim_down")
	)
	# Teclado: mantener arriba/abajo y combinar con izquierda/derecha para diagonales.
	if aim.length() < 0.2 and absf(vertical) > 0.2:
		aim = Vector2(move if absf(move) > 0.2 else 0.0, vertical)
	if p == 1 and touch_aim.length() > 0.2:
		aim = touch_aim
	if aim.length() > 1.0:
		aim = aim.normalized()
	return {
		"move": move,
		"aim": aim,
		"jump": Input.is_action_just_pressed(pre + "jump"),
		"a1": Input.is_action_just_pressed(pre + "a1"),
		"a2": Input.is_action_just_pressed(pre + "a2"),
		"a3": Input.is_action_just_pressed(pre + "a3"),
		"ulti": Input.is_action_just_pressed(pre + "ulti"),
		"shield": Input.is_action_pressed(pre + "shield"),
		"dash": Input.is_action_just_pressed(pre + "dash"),
	}


func just(p: int, act: String) -> bool:
	return Input.is_action_just_pressed("p%d_%s" % [p, act])


# ---------------------------------------------------------------- guardado

func save_cfg() -> void:
	var cf := ConfigFile.new()
	for p in [1, 2]:
		var sec := "p%d" % p
		for act in ACTIONS:
			cf.set_value(sec, act + "_key", bindings[p][act].key)
			cf.set_value(sec, act + "_joy", bindings[p][act].joy)
		cf.set_value(sec, "device", device[p])
	cf.set_value("touch", "scale", touch_scale)
	cf.set_value("touch", "opacity", touch_opacity)
	cf.save(CFG_PATH)


func load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) != OK:
		return
	for p in [1, 2]:
		var sec := "p%d" % p
		for act in ACTIONS:
			bindings[p][act].key = int(cf.get_value(sec, act + "_key", bindings[p][act].key))
			bindings[p][act].joy = int(cf.get_value(sec, act + "_joy", bindings[p][act].joy))
		device[p] = int(cf.get_value(sec, "device", DEVICE_AUTO))
	touch_scale = clampf(float(cf.get_value("touch", "scale", 1.0)), 0.7, 1.2)
	touch_opacity = clampf(float(cf.get_value("touch", "opacity", 0.75)), 0.25, 1.0)


# ---------------------------------------------------------------- nombres para la interfaz

func key_name(k: int) -> String:
	if k == 0:
		return "—"
	var s := OS.get_keycode_string(k as Key)
	return s if s != "" else "Tecla %d" % k


func is_playstation(dev: int) -> bool:
	var d := maxi(dev, 0)
	var n := Input.get_joy_name(d).to_lower()
	for w in ["ps4", "ps5", "playstation", "dualshock", "dualsense", "sony", "wireless controller"]:
		if n.contains(w):
			return true
	return false


func joy_label(button: int, dev: int) -> String:
	if button < 0:
		return "(stick / cruceta)"
	var ps := is_playstation(dev)
	match button:
		JOY_BUTTON_A: return "X (cruz)" if ps else "A"
		JOY_BUTTON_B: return "Círculo" if ps else "B"
		JOY_BUTTON_X: return "Cuadrado" if ps else "X"
		JOY_BUTTON_Y: return "Triángulo" if ps else "Y"
		JOY_BUTTON_LEFT_SHOULDER: return "L1" if ps else "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "R1" if ps else "RB"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_BACK: return "Share" if ps else "Back"
		JOY_BUTTON_START: return "Options" if ps else "Start"
		JOY_BUTTON_DPAD_UP: return "Cruceta ↑"
		JOY_BUTTON_DPAD_DOWN: return "Cruceta ↓"
		JOY_BUTTON_DPAD_LEFT: return "Cruceta ←"
		JOY_BUTTON_DPAD_RIGHT: return "Cruceta →"
	return "Botón %d" % button


func device_label(p: int) -> String:
	var d: int = device[p]
	if d == DEVICE_AUTO:
		return "Automático"
	if d == DEVICE_ANY:
		return "Cualquier mando"
	return "Mando %d" % d


func pads_summary() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "Mandos detectados: ninguno"
	var parts := []
	for id in pads:
		parts.append("%d: %s" % [id, Input.get_joy_name(id)])
	return "Mandos detectados → " + " | ".join(parts)
