extends Node
## Entrada unificada (autoload "Controls").
## El personaje solo conoce acciones lógicas (ataque_1, ataque_2, ataque_3,
## ulti, escudo...). Aquí se traducen teclado y mando a esas acciones, por jugador.

const ACTIONS := ["left", "right", "up", "down", "jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause"]
const LABELS := {
	"left": "Izquierda", "right": "Derecha", "up": "Arriba", "down": "Abajo", "jump": "Saltar",
	"a1": "ataque_1", "a2": "ataque_2", "a3": "ataque_3",
	"ulti": "ulti", "shield": "escudo", "dash": "dash", "pause": "Pausa",
}
const CFG_PATH := "user://controls.cfg"
const DEVICE_AUTO := -2
const DEVICE_ANY := -1
const AIM_DEADZONE := 0.2        # radial: filtra la deriva de sticks gastados
const DOUBLE_TAP_TICKS := 18      # 0,3 s para el segundo toque

## Android: Godot solo lee la cruceta si llega como "hat"; muchos mandos la envían como
## botones (b11-b14), igual que L2/R2 (b15/b16). Este mapeo admite las dos formas.
const ANDROID_PAD_MAP := "a:b0,b:b1,x:b2,y:b3,back:b4,start:b6,leftstick:b7,rightstick:b8,leftshoulder:b9,rightshoulder:b10,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,dpup:b11,dpdown:b12,dpleft:b13,dpright:b14,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5,lefttrigger:b15,righttrigger:b16,platform:Android,"

var bindings := {}        # bindings[p][accion] = {"key": int, "joy": int}
var device := {1: DEVICE_AUTO, 2: DEVICE_AUTO}
var two_players := false
var _signature := {}         # mapeo aplicado a cada jugador
var _taps := {}               # "p_dir" -> {"was": bool, "tick": int}
var _guard_tap := {1: false, 2: false}
var _menu_suppressed := {} # acción -> evento consumido por menú, hasta soltarlo
var _mapped := {}             # mandos de Android ya remapeados
var lost: Array = []         # lados cuyo mando se desconectó, en orden
var slot := {1: -1, 2: -1}     # mando que se unió a cada lado (-1 = todavía ninguno)


func _ready() -> void:
	reset_player(1)
	reset_player(2)
	load_cfg()
	_add_menu_buttons()
	for id in Input.get_connected_joypads():
		_fix_android_pad(id)
	rebuild()
	Input.joy_connection_changed.connect(_on_pad_changed)


func _fix_android_pad(id: int) -> void:
	if OS.get_name() != "Android":
		return
	var guid := Input.get_joy_guid(id)
	if guid == "" or _mapped.has(guid):
		return
	_mapped[guid] = true
	Input.add_joy_mapping("%s,Mando Android,%s" % [guid, ANDROID_PAD_MAP], true)


func _on_pad_changed(id: int, connected: bool) -> void:
	if connected:
		_fix_android_pad(id)
	if not connected:
		for p in [1, 2]:
			if slot[p] == id:
				slot[p] = -1
				lost.append(p)
	elif not lost.is_empty() and slot[1] != id and slot[2] != id:
		var p: int = lost.pop_front()
		if slot[p] < 0:
			slot[p] = id
	rebuild()


## Navegación universal de menús con mando (Android, XInput y mandos genéricos).
## Se conservan los controles de combate: estas acciones solo alimentan el foco de UI.
func _add_menu_buttons() -> void:
	_add_ui_button("ui_accept", JOY_BUTTON_A)
	_add_ui_button("ui_cancel", JOY_BUTTON_B)
	for entry in [
		["ui_up", JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0],
		["ui_down", JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
		["ui_left", JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0],
		["ui_right", JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0]
	]:
		_add_ui_button(str(entry[0]), int(entry[1]))
		var motion := InputEventJoypadMotion.new()
		motion.device = -1
		motion.axis = int(entry[2])
		motion.axis_value = float(entry[3])
		if not InputMap.action_has_event(str(entry[0]), motion):
			InputMap.action_add_event(str(entry[0]), motion)
	for action in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		InputMap.action_set_deadzone(action, 0.35)


func _add_ui_button(action: String, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = -1
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)


func claim_pad(p: int, dev: int) -> void:
	lost.erase(p)
	slot[p] = dev
	device[p] = DEVICE_AUTO
	rebuild()


func swap_pads() -> void:
	var a := device_for(1) if slot[1] < 0 else int(slot[1])
	var b := int(slot[2]) if slot[2] >= 0 else 1
	slot = {1: b, 2: maxi(a, 0)}
	device = {1: DEVICE_AUTO, 2: DEVICE_AUTO}
	rebuild()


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
			"pause": {"key": KEY_ESCAPE, "joy": JOY_BUTTON_START},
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
			"pause": {"key": KEY_ESCAPE, "joy": JOY_BUTTON_START},
		}
	device[p] = DEVICE_AUTO


# ---------------------------------------------------------------- InputMap

func device_for(p: int) -> int:
	var d: int = device[p]
	if d == DEVICE_AUTO:
		if slot[p] >= 0:
			return slot[p]
		if two_players:
			var other: int = slot[3 - p]
			if other == p - 1:
				return 2 - p
			return p - 1
		return DEVICE_ANY if p == 1 else 1
	return d


func rebuild() -> void:
	for p in [1, 2]:
		var dev := device_for(p)
		# Si nada cambió, no se toca: así un stick mantenido sigue contando.
		var signature := "%d|%s" % [dev, str(bindings[p])]
		if _signature.get(p, "") == signature and InputMap.has_action("p%d_left" % p):
			continue
		_signature[p] = signature
		# Los gestos de doble toque y guardia pertenecen al dispositivo anterior.
		for direction in ["left", "right", "up", "down"]:
			_taps.erase("%d_%s" % [p, direction])
		_guard_tap[p] = false
		for act in ACTIONS:
			_menu_suppressed.erase("p%d_%s" % [p, act])
			var aname := "p%d_%s" % [p, act]
			if InputMap.has_action(aname):
				# Sin esto, una dirección mantenida al reasignar mandos queda "pulsada" para siempre.
				Input.action_release(aname)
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
					if p == 1:
						_add_key(aname, KEY_SPACE)
				_:
					if act == "shield":
						_add_joy_axis(aname, JOY_AXIS_TRIGGER_LEFT, 1.0, dev)
					elif act == "ulti":
						_add_joy_axis(aname, JOY_AXIS_TRIGGER_RIGHT, 1.0, dev)
					if p == 2:
						var kp := {"a1": KEY_KP_1, "a2": KEY_KP_2, "a3": KEY_KP_3, "ulti": KEY_KP_4, "shield": KEY_KP_5, "dash": KEY_KP_0}
						if kp.has(act):
							_add_key(aname, kp[act])

		# Stick derecho: apuntado analógico independiente del movimiento.
		for aim_act in ["aim_left", "aim_right", "aim_up", "aim_down"]:
			var aim_name := "p%d_%s" % [p, aim_act]
			if InputMap.has_action(aim_name):
				Input.action_release(aim_name)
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


# ---------------------------------------------------------------- lectura por tick

## InputMap registra flancos antes de que la GUI consuma los eventos. Una pulsación
## que cierra el menú no debe activar una técnica al reanudar, aunque se mantenga.
func clear_menu_suppression() -> void:
	_menu_suppressed.clear()


func _menu_event_key(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return "joy:%d:%d" % [event.device, event.button_index]
	if event is InputEventKey:
		return "key:%d" % (event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	return ""


func observe_menu_event(event: InputEvent) -> void:
	var id := _menu_event_key(event)
	if id.is_empty() or event.is_echo():
		return
	for action in _menu_suppressed.keys():
		var block: Dictionary = _menu_suppressed[action]
		if block.event != id:
			continue
		if not event.is_pressed():
			# El flanco de la pulsación anterior puede durar hasta el próximo tick.
			block.until = Engine.get_physics_frames() + 1
		elif block.until >= 0:
			# Una nueva pulsación después de soltarla es una acción nueva.
			_menu_suppressed.erase(action)


func consume_menu_event(event: InputEvent) -> void:
	var id := _menu_event_key(event)
	if id.is_empty():
		return
	for p in [1, 2]:
		for action in ACTIONS:
			var name := "p%d_%s" % [p, action]
			if InputMap.event_is_action(event, name):
				_menu_suppressed[name] = {"event": id, "until": -1}
				Input.action_release(name)


func _menu_blocked(action: String) -> bool:
	if not _menu_suppressed.has(action):
		return false
	var until: int = _menu_suppressed[action].until
	if until >= 0 and Engine.get_physics_frames() > until:
		_menu_suppressed.erase(action)
		return false
	return true


func _game_pressed(action: String) -> bool:
	return not _menu_blocked(action) and Input.is_action_pressed(action)


func _game_just_pressed(action: String) -> bool:
	return not _menu_blocked(action) and Input.is_action_just_pressed(action)


func read(p: int) -> Dictionary:
	var pre := "p%d_" % p
	var move := Input.get_axis(pre + "left", pre + "right")
	var vertical := Input.get_axis(pre + "up", pre + "down")
	var aim := Vector2(
		Input.get_axis(pre + "aim_left", pre + "aim_right"),
		Input.get_axis(pre + "aim_up", pre + "aim_down")
	)
	# En Android algunos mandos informan el stick derecho mediante el sondeo del
	# dispositivo aunque el evento equivalente del InputMap llegue tarde o no llegue.
	# Leer el eje normalizado directamente evita perder el apuntado en esos mandos.
	if OS.get_name() == "Android":
		var dev := device_for(p)
		for joy_id in Input.get_connected_joypads():
			if dev == DEVICE_ANY or joy_id == dev:
				var raw_aim := Vector2(
					Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_X),
					Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_Y)
				)
				if raw_aim.length() > aim.length():
					aim = raw_aim
	var aim_stick := aim.length() > AIM_DEADZONE
	if not aim_stick:
		aim = Vector2.ZERO
	# Teclado: mantener arriba/abajo y combinar con izquierda/derecha para diagonales.
	if not aim_stick and absf(vertical) > 0.2:
		aim = Vector2(move if absf(move) > 0.2 else 0.0, vertical)
	if aim.length() > 1.0:
		aim = aim.normalized()
	var gesture := _gestures(p)
	return {
		"move": move,
		"vertical": vertical,
		"a2_hold": _game_pressed(pre + "a2"),
		"ulti_hold": _game_pressed(pre + "ulti"),
		"a1_hold": _game_pressed(pre + "a1"),
		"a3_hold": _game_pressed(pre + "a3"),
		"aim": aim,
		"aim_stick": aim_stick,
		"jump": _game_just_pressed(pre + "jump") or gesture.up,
		"down": _game_pressed(pre + "down") or vertical > 0.55,
		"a1": _game_just_pressed(pre + "a1"),
		"a2": _game_just_pressed(pre + "a2"),
		"a3": _game_just_pressed(pre + "a3"),
		"ulti": _game_just_pressed(pre + "ulti"),
		"shield": _game_pressed(pre + "shield") or _guard_tap[p],
		"dash": _game_just_pressed(pre + "dash") or gesture.left or gesture.right,
	}


## Toque doble con stick o cruceta: arriba = saltar, lados = dash, abajo (mantener) = escudo.
func _gestures(p: int) -> Dictionary:
	var out := {"left": false, "right": false, "up": false, "down": false}
	var now := Engine.get_physics_frames()
	for d in out:
		var key := "%d_%s" % [p, d]
		var t: Dictionary = _taps.get(key, {"was": false, "tick": -1000})
		var held := _game_pressed("p%d_%s" % [p, d])
		if held and not t.was:
			if now - int(t.tick) <= DOUBLE_TAP_TICKS:
				out[d] = true
				t.tick = -1000
			else:
				t.tick = now
		t.was = held
		_taps[key] = t
	if out.down:
		_guard_tap[p] = true
	elif not _game_pressed("p%d_down" % p):
		_guard_tap[p] = false
	return out


func just(p: int, act: String) -> bool:
	return _game_just_pressed("p%d_%s" % [p, act])


# ---------------------------------------------------------------- guardado

func save_cfg() -> void:
	var cf := ConfigFile.new()
	for p in [1, 2]:
		var sec := "p%d" % p
		for act in ACTIONS:
			cf.set_value(sec, act + "_key", bindings[p][act].key)
			cf.set_value(sec, act + "_joy", bindings[p][act].joy)
		cf.set_value(sec, "device", device[p])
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
