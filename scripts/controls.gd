extends Node
## Entrada unificada (autoload "Controls").
## El personaje solo conoce acciones lógicas (ataque_1, ataque_2, ataque_3,
## ulti, escudo...). Aquí se traducen teclado y mando a esas acciones, por jugador.

const ACTIONS := ["left", "right", "up", "down", "jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause", "swap1", "swap2"]
const LABELS := {
	"left": "Izquierda", "right": "Derecha", "up": "Arriba", "down": "Abajo", "jump": "Saltar",
	"a1": "ataque_1", "a2": "ataque_2", "a3": "ataque_3",
	"ulti": "ulti", "shield": "escudo", "dash": "dash", "pause": "Pausa", "swap1": "Relevo 1", "swap2": "Relevo 2",
}
const CFG_PATH := "user://controls.cfg"
const DEVICE_AUTO := -2
const DEVICE_ANY := -1
const DEVICE_NONE := -3
const AIM_DEADZONE := 0.2        # radial: filtra la deriva de sticks gastados
const DOUBLE_TAP_TICKS := 18      # 0,3 s para el segundo toque

## Mapa de respaldo para Android sin GUID conocido. La cruceta puede llegar
## como hat o botones; L2/R2 digitales y analógicos conservan canales separados.
const ANDROID_PAD_MAP := "a:b0,b:b1,x:b2,y:b3,back:b4,start:b6,leftstick:b7,rightstick:b8,leftshoulder:b9,rightshoulder:b10,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,dpup:b11,dpdown:b12,dpleft:b13,dpright:b14,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5,misc1:b15,paddle1:b16,platform:Android,"

var bindings := {}        # bindings[p][accion] = {"key": int, "joy": int}
var device := {1: DEVICE_AUTO, 2: DEVICE_AUTO}
const DEFAULT_TRIGGERS := {"lt": "shield", "rt": "ulti"}
var triggers := {1: DEFAULT_TRIGGERS.duplicate(), 2: DEFAULT_TRIGGERS.duplicate()} # función de LT/L2 y RT/R2 ("" = ninguna)
var two_players := false
var relay := false        # en 3 contra 3 la cruceta ◀ ▶ releva en vez de mover
var _signature := {}         # mapeo aplicado a cada jugador
var _taps := {}               # "p_dir" -> {"was": bool, "tick": int}
var _guard_tap := {1: false, 2: false}
var _menu_suppressed := {} # acción -> evento consumido por menú, hasta soltarlo
var _mapped := {}             # GUID -> true si usa el mapa Android genérico
var _generic_android_devices := {}
var lost: Array = []         # lados cuyo mando se desconectó, en orden
var slot := {1: -1, 2: -1}     # mando que se unió a cada lado (-1 = todavía ninguno)
var _physical_bindings := {}   # acción -> eventos exactos, indexados al reconstruir
var _sampled_pressed := {}    # flancos de ataque según la entrada física agregada
var _pending_edges := {}      # taps físicos breves entre ticks, nunca flancos virtuales obsoletos
var _rearm := {}              # controles mantenidos al perder foco / pausar
var _disconnected := {}
var _focus_blocked := false
var _last_ui_cancel_msec := -10000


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
	if guid == "":
		return
	if _mapped.has(guid):
		if bool(_mapped[guid]):
			_generic_android_devices[id] = true
		return
	# Preserve SDL/Godot's per-GUID mappings (Xbox, Sony, Switch, etc.).
	# A single forced raw layout can turn a shoulder into Start or an axis.
	var generic := not Input.is_joy_known(id)
	_mapped[guid] = generic
	if not generic:
		return
	_generic_android_devices[id] = true
	# Digital Android L2/R2 (b15/b16) use independent button channels, so
	# their releases cannot overwrite the analog trigger value (a4/a5).
	Input.add_joy_mapping("%s,Mando Android,%s" % [guid, ANDROID_PAD_MAP], true)


func _on_pad_changed(id: int, connected: bool) -> void:
	if connected:
		_disconnected.erase(id)
		_fix_android_pad(id)
	else:
		_disconnected[id] = true
		_generic_android_devices.erase(id)
	# Rebuild even if a Bluetooth device reconnects with the same identifier.
	# Clear only the affected side; the rival keeps their held inputs.
	for p in [1, 2]:
		if device_for(p) in [id, DEVICE_ANY] or slot[p] == id or device[p] == id:
			_signature.erase(p)
			_reset_side_input(p)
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
	# Android remotes may report KEY_BACK rather than WM_GO_BACK_REQUEST.
	var back := InputEventKey.new()
	back.physical_keycode = KEY_BACK
	if not InputMap.action_has_event("ui_cancel", back):
		InputMap.action_add_event("ui_cancel", back)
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
	if slot[3 - p] == dev:
		slot[3 - p] = -1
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
			"swap1": {"key": KEY_Q, "joy": JOY_BUTTON_DPAD_LEFT},
			"swap2": {"key": KEY_E, "joy": JOY_BUTTON_DPAD_RIGHT},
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
			"swap1": {"key": KEY_BRACKETLEFT, "joy": JOY_BUTTON_DPAD_LEFT},
			"swap2": {"key": KEY_BRACKETRIGHT, "joy": JOY_BUTTON_DPAD_RIGHT},
		}
	device[p] = DEVICE_AUTO
	triggers[p] = DEFAULT_TRIGGERS.duplicate()


# ---------------------------------------------------------------- InputMap

func _reserved_device(p: int) -> int:
	var d: int = device[p]
	if d >= 0:
		return d if not _disconnected.has(d) else DEVICE_NONE
	if d == DEVICE_AUTO and slot[p] >= 0:
		return int(slot[p]) if not _disconnected.has(slot[p]) else DEVICE_NONE
	if lost.has(p):
		return DEVICE_NONE
	return DEVICE_AUTO


func device_for(p: int) -> int:
	var own := _reserved_device(p)
	var other := _reserved_device(3 - p)
	if own != DEVICE_AUTO:
		# A duplicate manual assignment never drives both fighters.
		return DEVICE_NONE if two_players and p == 2 and own >= 0 and own == other else own
	if not two_players:
		return DEVICE_ANY if p == 1 else 1
	var pads := Array(Input.get_connected_joypads())
	pads.sort()
	var candidates: Array = []
	for id in pads:
		if id != other and not _disconnected.has(id):
			candidates.append(id)
	if not pads.is_empty():
		var index := 0 if p == 1 or other >= 0 else 1
		return int(candidates[index]) if index < candidates.size() else DEVICE_NONE
	# No hardware enumerated: preserves synthetic test/keyboard setups and
	# the standard IDs until the first genuinely connected device is claimed.
	var fallback := p - 1
	if other == fallback:
		fallback = 2 - p
	return fallback if not _disconnected.has(fallback) else DEVICE_NONE


func rebuild() -> void:
	for p in [1, 2]:
		var dev := device_for(p)
		# Si nada cambió, no se toca: así un stick mantenido sigue contando.
		var relevant := Array(Input.get_connected_joypads()) if dev == DEVICE_ANY else [dev]
		relevant.sort()
		var generic: Array = relevant.filter(func(id): return _generic_android_devices.has(id))
		var signature := "%d|%s|%s|%s|%s|%s" % [dev, str(bindings[p]), str(relevant), str(generic), str(triggers[p]), relay]
		if _signature.get(p, "") == signature and InputMap.has_action("p%d_left" % p):
			continue
		_signature[p] = signature
		_reset_side_input(p)
		# Los gestos y flancos pertenecen al dispositivo anterior.
		for act in ACTIONS:
			var aname := "p%d_%s" % [p, act]
			if InputMap.has_action(aname):
				# Sin esto, una dirección mantenida al reasignar mandos queda "pulsada" para siempre.
				Input.action_release(aname)
				InputMap.erase_action(aname)
			InputMap.add_action(aname, 0.5)
			var b: Dictionary = bindings[p][act]
			if b.key != 0:
				_add_key(aname, b.key)
			if b.joy >= 0 and (relay or not act.begins_with("swap")):
				_add_joy_button(aname, b.joy, dev)
			# Extras fijos
			match act:
				"left":
					_add_fallback_button(p, act, aname, JOY_BUTTON_DPAD_LEFT, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_X, -1.0, dev)
				"right":
					_add_fallback_button(p, act, aname, JOY_BUTTON_DPAD_RIGHT, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_X, 1.0, dev)
				"up":
					_add_fallback_button(p, act, aname, JOY_BUTTON_DPAD_UP, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_Y, -1.0, dev)
				"down":
					_add_fallback_button(p, act, aname, JOY_BUTTON_DPAD_DOWN, dev)
					_add_joy_axis(aname, JOY_AXIS_LEFT_Y, 1.0, dev)
				"jump":
					if p == 1:
						_add_fallback_key(p, act, aname, KEY_SPACE)
				_:
					if p == 2:
						var kp := {"a1": KEY_KP_1, "a2": KEY_KP_2, "a3": KEY_KP_3, "ulti": KEY_KP_4, "shield": KEY_KP_5, "dash": KEY_KP_0}
						if kp.has(act):
							_add_fallback_key(p, act, aname, kp[act])

		_add_trigger_bindings(p, dev, triggers[p].lt, JOY_AXIS_TRIGGER_LEFT, JOY_BUTTON_MISC1)
		_add_trigger_bindings(p, dev, triggers[p].rt, JOY_AXIS_TRIGGER_RIGHT, JOY_BUTTON_PADDLE1)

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
		for act in ACTIONS + ["aim_left", "aim_right", "aim_up", "aim_down"]:
			var name := "p%d_%s" % [p, act]
			_physical_bindings[name] = InputMap.action_get_events(name)
			if act in ["jump", "a1", "a2", "a3", "ulti", "shield", "dash", "pause", "swap1", "swap2"] and _physical_strength(name) > 0.0:
				_rearm[name] = -1


## The two channels of a generic physical trigger always map to the same
## logical action, even if the user reassigns its digital button in Settings.
func _add_trigger_bindings(p: int, dev: int, default_action: String, axis: int, alias: int) -> void:
	var pads: Array = Array(Input.get_connected_joypads()) if dev == DEVICE_ANY else [dev]
	if pads.is_empty() and dev == DEVICE_ANY:
		pads = [DEVICE_ANY]
	for id in pads:
		var owner := default_action
		if _generic_android_devices.has(id):
			for act in ACTIONS:
				if int(bindings[p][act].joy) == alias:
					owner = act
					break
			if owner != "":
				_add_fallback_button(p, owner, "p%d_%s" % [p, owner], alias, id)
		if owner == "":
			continue
		_add_joy_axis("p%d_%s" % [p, owner], axis, 1.0, id)


func _add_fallback_button(p: int, act: String, action: String, button: int, dev: int) -> void:
	for other in ACTIONS:
		if other != act and int(bindings[p][other].joy) == button and (relay or not other.begins_with("swap")):
			return
	if int(bindings[p][act].joy) != button:
		_add_joy_button(action, button, dev)


func _add_fallback_key(p: int, act: String, action: String, key: int) -> void:
	for other in ACTIONS:
		if other != act and int(bindings[p][other].key) == key:
			return
	if int(bindings[p][act].key) != key:
		_add_key(action, key)


func _add_key(action: String, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode as Key
	InputMap.action_add_event(action, ev)


func _add_joy_button(action: String, button: int, dev: int) -> void:
	if dev == DEVICE_NONE:
		return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button as JoyButton
	ev.device = dev
	InputMap.action_add_event(action, ev)


func _add_joy_axis(action: String, axis: int, value: float, dev: int) -> void:
	if dev == DEVICE_NONE:
		return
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
	_sampled_pressed.clear()
	_pending_edges.clear()


func _reset_side_input(p: int) -> void:
	for act in ACTIONS + ["aim_left", "aim_right", "aim_up", "aim_down"]:
		var name := "p%d_%s" % [p, act]
		_sampled_pressed.erase(name)
		_pending_edges.erase(name)
		_rearm.erase(name)
		_menu_suppressed.erase(name)
	for d in ["left", "right", "up", "down"]:
		_taps.erase("%d_%s" % [p, d])
	_guard_tap[p] = false


## After pause/focus loss, release all logical actions and require neutral
## before the same held button/axis is allowed to attack or guard again.
func rearm_after_menu(include_movement: bool = true) -> void:
	for p in [1, 2]:
		_reset_side_input(p)
		var acts := ACTIONS + ["aim_left", "aim_right", "aim_up", "aim_down"] if include_movement else ["jump", "a1", "a2", "a3", "ulti", "shield", "dash", "swap1", "swap2"]
		for act in acts:
			var name := "p%d_%s" % [p, act]
			if _physical_strength(name) > 0.0:
				_rearm[name] = -1
			if InputMap.has_action(name):
				Input.action_release(name)


func _notification(what: int) -> void:
	if bindings.is_empty():
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_focus_blocked = true
		rearm_after_menu()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		if _focus_blocked:
			rearm_after_menu()
			_focus_blocked = false


## Android remotes/gamepads can send a Back notification alongside B.
## Share the UI cancellation timestamp so one press closes only one layer.
func note_ui_cancel(event: InputEvent = null) -> void:
	if event == null or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B) or (event is InputEventKey and event.pressed and (event.keycode == KEY_BACK or event.physical_keycode == KEY_BACK)):
		_last_ui_cancel_msec = Time.get_ticks_msec()


func recent_ui_cancel() -> bool:
	if Time.get_ticks_msec() - _last_ui_cancel_msec < 220:
		return true
	for id in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(id, JOY_BUTTON_B):
			return true
	return false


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
			if matches_press(event, name):
				_menu_suppressed[name] = {"event": id, "until": -1}
				_pending_edges.erase(name)
				Input.action_release(name)


func _menu_blocked(action: String) -> bool:
	if not _menu_suppressed.has(action):
		return false
	var block: Dictionary = _menu_suppressed[action]
	var until: int = block.until
	if until < 0 and not _source_pressed(str(block.event)):
		block.until = Engine.get_physics_frames() + 1
		until = block.until
	if until >= 0 and Engine.get_physics_frames() > until:
		_menu_suppressed.erase(action)
		return false
	return true


func _source_pressed(source: String) -> bool:
	var bits := source.split(":")
	if bits.size() == 3 and bits[0] == "joy":
		var dev := int(bits[1])
		return not _disconnected.has(dev) and Input.is_joy_button_pressed(dev, int(bits[2]) as JoyButton)
	if bits.size() == 2 and bits[0] == "key":
		return Input.is_physical_key_pressed(int(bits[1]) as Key)
	return false


## Read every underlying binding separately. InputMap's aggregated action can
## lose a release when D-pad + stick, bumper + trigger, or two aliases overlap.
## Never trust a latched logical action for sustained movement/guard/beam.
func _physical_strength(action: String) -> float:
	var result := 0.0
	var threshold := InputMap.action_get_deadzone(action) if InputMap.has_action(action) else 0.5
	for ev in _physical_bindings.get(action, []):
		if ev is InputEventKey:
			if Input.is_physical_key_pressed(ev.physical_keycode):
				return 1.0
		elif ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			var pads: Array = Array(Input.get_connected_joypads()) if ev.device == DEVICE_ANY else [ev.device]
			for dev in pads:
				if _disconnected.has(dev):
					continue
				if ev is InputEventJoypadButton:
					if Input.is_joy_button_pressed(dev, ev.button_index):
						return 1.0
				else:
					var raw := Input.get_joy_axis(dev, ev.axis) * signf(ev.axis_value)
					if raw > threshold:
						result = maxf(result, clampf((raw - threshold) / (1.0 - threshold), 0.0, 1.0))
	return result


func _blocked(action: String, strength: float) -> bool:
	if _focus_blocked or _menu_blocked(action):
		return true
	if _rearm.has(action):
		var until := int(_rearm[action])
		if until < 0:
			if strength <= 0.0:
				_rearm[action] = Engine.get_physics_frames() + 1
			return true
		if Engine.get_physics_frames() <= until:
			return true
		_rearm.erase(action)
	return false


func _game_strength(action: String) -> float:
	var strength := _physical_strength(action)
	return 0.0 if _blocked(action, strength) else strength


func _game_pressed(action: String) -> bool:
	return _game_strength(action) > 0.0


func _game_just_pressed(action: String) -> bool:
	var strength := _physical_strength(action)
	var was := bool(_sampled_pressed.get(action, false))
	var pressed := strength > 0.0
	_sampled_pressed[action] = pressed
	if _blocked(action, strength):
		_pending_edges.erase(action)
		return false
	var pending := bool(_pending_edges.get(action, false))
	_pending_edges.erase(action)
	return not was and (pressed or pending)


func matches_press(event: InputEvent, action: String) -> bool:
	for binding in _physical_bindings.get(action, []):
		if event is InputEventKey and binding is InputEventKey:
			var physical: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			if event.pressed and not event.echo and physical == binding.physical_keycode:
				return true
		elif event is InputEventJoypadButton and binding is InputEventJoypadButton:
			if event.pressed and event.button_index == binding.button_index and (binding.device == DEVICE_ANY or binding.device == event.device) and not _disconnected.has(event.device):
				return true
		elif event is InputEventJoypadMotion and binding is InputEventJoypadMotion:
			if event.axis == binding.axis and event.axis_value * signf(binding.axis_value) > InputMap.action_get_deadzone(action) and (binding.device == DEVICE_ANY or binding.device == event.device) and not _disconnected.has(event.device):
				return true
	return false


## Real events capture taps too short for the next physics tick. Polling still
## handles held actions even if a menu consumed or a platform delayed input.
func _input(event: InputEvent) -> void:
	if _focus_blocked or event.is_echo():
		return
	if event is InputEventJoypadMotion and event.axis not in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	for p in [1, 2]:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			var dev := device_for(p)
			if (dev != DEVICE_ANY and dev != event.device) or _disconnected.has(event.device):
				continue
		for act in ["jump", "a1", "a2", "a3", "ulti", "dash", "pause", "swap1", "swap2"]:
			var action := "p%d_%s" % [p, act]
			if matches_press(event, action) and not _menu_blocked(action) and not _rearm.has(action):
				_pending_edges[action] = true


func read(p: int) -> Dictionary:
	var pre := "p%d_" % p
	var move := _game_strength(pre + "right") - _game_strength(pre + "left")
	var vertical := _game_strength(pre + "down") - _game_strength(pre + "up")
	var aim := Vector2(
		_game_strength(pre + "aim_right") - _game_strength(pre + "aim_left"),
		_game_strength(pre + "aim_down") - _game_strength(pre + "aim_up")
	)
	var aim_stick := aim.length() > AIM_DEADZONE
	if not aim_stick:
		aim = Vector2.ZERO
	# Teclado: mantener arriba/abajo y combinar con izquierda/derecha para diagonales.
	if not aim_stick and absf(vertical) > 0.2:
		aim = Vector2(move if absf(move) > 0.2 else 0.0, vertical)
	if aim.length() > 1.0:
		aim = aim.normalized()
	var gesture := _gestures(p)
	var shield_button := _game_pressed(pre + "shield")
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
		"shield": shield_button or _guard_tap[p],
		# La cruceta no tiene que bajar al luchador cuando se mantiene la
		# segunda pulsación de abajo como escudo. El botón dedicado sí permite
		# mover libremente ambos ejes.
		"shield_from_down": _guard_tap[p] and not shield_button,
		"swap1": relay and _game_just_pressed(pre + "swap1"),
		"swap2": relay and _game_just_pressed(pre + "swap2"),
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

## A button is assigned to exactly one dedicated gameplay action per player.
## Move the previous action to the old binding, rather than leaving a conflict.
func assign_binding(p: int, act: String, kind: String, value: int) -> void:
	if not bindings.has(p) or not ACTIONS.has(act) or kind not in ["key", "joy"]:
		return
	var old := int(bindings[p][act][kind])
	var empty := 0 if kind == "key" else -1
	if old == value:
		return
	for other in ACTIONS:
		if other != act and int(bindings[p][other][kind]) == value and value != empty:
			bindings[p][other][kind] = old
			old = empty
	bindings[p][act][kind] = value


## Cambia qué hace un gatillo. En mandos genéricos de Android, una asignación
## antigua directa a su botón digital mandaría sobre esto: se le devuelve su botón.
func set_trigger(p: int, side: String, act: String) -> void:
	if not triggers.has(p) or not DEFAULT_TRIGGERS.has(side) or (act != "" and not ACTIONS.has(act)):
		return
	var alias := JOY_BUTTON_MISC1 if side == "lt" else JOY_BUTTON_PADDLE1
	for other in ACTIONS:
		if int(bindings[p][other].joy) == alias:
			var mine: Dictionary = bindings[p].duplicate(true)
			var pads: Dictionary = triggers[p].duplicate()
			var chosen: int = device[p]
			reset_player(p)
			var original := int(bindings[p][other].joy)
			bindings[p] = mine
			triggers[p] = pads
			device[p] = chosen
			assign_binding(p, other, "joy", original)
	triggers[p][side] = act


func save_cfg() -> void:
	var cf := ConfigFile.new()
	for p in [1, 2]:
		var sec := "p%d" % p
		for act in ACTIONS:
			cf.set_value(sec, act + "_key", bindings[p][act].key)
			cf.set_value(sec, act + "_joy", bindings[p][act].joy)
		cf.set_value(sec, "device", device[p])
		for side in DEFAULT_TRIGGERS:
			cf.set_value(sec, "trigger_" + side, triggers[p][side])
	cf.save(CFG_PATH)


func load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) != OK:
		return
	for p in [1, 2]:
		var sec := "p%d" % p
		var defaults: Dictionary = bindings[p].duplicate(true)
		for act in ACTIONS:
			var key := int(cf.get_value(sec, act + "_key", defaults[act].key))
			var joy := int(cf.get_value(sec, act + "_joy", defaults[act].joy))
			# Old configs allowed duplicate button assignments. Apply the custom
			# assignments through the same exchange logic as the settings UI.
			if key >= 0 and key != int(defaults[act].key):
				assign_binding(p, act, "key", key)
			if joy >= -1 and joy < JOY_BUTTON_MAX and joy != int(defaults[act].joy):
				assign_binding(p, act, "joy", joy)
		device[p] = maxi(DEVICE_AUTO, int(cf.get_value(sec, "device", DEVICE_AUTO)))
		for side in DEFAULT_TRIGGERS:
			var act := str(cf.get_value(sec, "trigger_" + side, DEFAULT_TRIGGERS[side]))
			triggers[p][side] = act if act == "" or ACTIONS.has(act) else DEFAULT_TRIGGERS[side]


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
	if _generic_android_devices.has(dev):
		if button == JOY_BUTTON_MISC1:
			return "L2"
		if button == JOY_BUTTON_PADDLE1:
			return "R2"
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
