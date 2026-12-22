class_name TouchControls
extends Control
## Controles táctiles en pantalla (jugador 1). No conocen al personaje: solo
## inyectan las mismas acciones lógicas que usan teclado y mando
## ("p1_a1", "p1_ulti", "p1_shield"...), así que todo el combate funciona igual.
##
## - Joystick flotante en la mitad izquierda: izquierda/derecha; deslizar hacia arriba salta.
## - Botones: A1, A2, A3, SALTO, ESCUDO, ULTI y pausa. Multitáctil real: cada dedo es independiente
##   y se puede deslizar de un botón a otro.
## - Tamaño y transparencia salen de Controls.touch_scale / Controls.touch_opacity.

const PLAYER := 1
const DEAD_ZONE := 26.0
const STICK_MAX := 90.0
const JUMP_SWIPE := 70.0
var stick_home := Vector2(170, 560)

var fight = null                    # pantalla de combate (para la pausa)
var layout := {}                    # id -> {pos, r, label, col}
var fingers := {}                   # índice de dedo -> {"kind": "btn"|"stick", "id": String}
var pressed := {}                   # acción -> true mientras está pulsada
var press_counts := {}               # admite varios dedos sobre la misma acción
var stick_finger := -1
var stick_origin := Vector2(170, 560)
var stick_pos := Vector2(170, 560)
var jump_latched := false
var aim_finger := -1
var aim_origin := Vector2.ZERO
var aim_pos := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	get_viewport().size_changed.connect(_rebuild_layout)
	_rebuild_layout()
	modulate.a = Controls.touch_opacity
	set_process(true)


func _rebuild_layout() -> void:
	var size := get_viewport_rect().size
	var sx := size.x / 1280.0
	var sy := size.y / 720.0
	var scale := minf(sx, sy)
	var safe := UI.safe_insets()
	var left := float(safe.left)
	var right := float(safe.right)
	var top := float(safe.top)
	var bottom := float(safe.bottom)
	var w := size.x
	var h := size.y
	var x0 := w - right
	var y0 := h - bottom
	layout = {
		"a1": {"pos": Vector2(x0 - 400.0 * scale, y0 - 95.0 * scale), "r": 52.0 * scale, "label": "A1", "col": Color("#ff7a59")},
		"a2": {"pos": Vector2(x0 - 280.0 * scale, y0 - 95.0 * scale), "r": 52.0 * scale, "label": "A2", "col": Color("#ffd166")},
		"a3": {"pos": Vector2(x0 - 160.0 * scale, y0 - 95.0 * scale), "r": 52.0 * scale, "label": "A3", "col": Color("#46d17a")},
		"dash": {"pos": Vector2(x0 - 42.0 * scale, y0 - 95.0 * scale), "r": 44.0 * scale, "label": "DASH", "col": Color("#ff9f43")},
		"jump": {"pos": Vector2(x0 - 340.0 * scale, y0 - 220.0 * scale), "r": 50.0 * scale, "label": "SALTO", "col": Color("#8fd3ff")},
		"shield": {"pos": Vector2(x0 - 220.0 * scale, y0 - 220.0 * scale), "r": 50.0 * scale, "label": "ESCUDO", "col": Color("#4aa8ff")},
		"ulti": {"pos": Vector2(x0 - 100.0 * scale, y0 - 220.0 * scale), "r": 54.0 * scale, "label": "ULTI", "col": Color("#c06bff")},
		"pause": {"pos": Vector2(x0 - 30.0 * scale, top + 40.0 * scale), "r": 26.0 * scale, "label": "II", "col": Color("#aab3d6")},
	}
	stick_home = Vector2(left + 170.0 * scale, y0 - 160.0 * scale)
	if aim_finger == -1:
		aim_origin = Vector2(w - right - 150.0 * scale, top + 155.0 * scale)
		aim_pos = aim_origin
	stick_origin = stick_home
	stick_pos = stick_home


func _process(_delta: float) -> void:
	modulate.a = Controls.touch_opacity
	queue_redraw()


func _exit_tree() -> void:
	release_all()


# ---------------------------------------------------------------- acciones

func _act(name: String) -> String:
	return "p%d_%s" % [PLAYER, name]


func _press(name: String) -> void:
	if name == "pause":
		if fight != null and fight.has_method("_toggle_pause"):
			fight._toggle_pause()
		return
	var count := int(press_counts.get(name, 0))
	press_counts[name] = count + 1
	if count > 0:
		return
	var a := _act(name)
	if InputMap.has_action(a):
		Input.action_press(a)
		pressed[name] = true


func _release(name: String) -> void:
	if not press_counts.has(name):
		return
	var count := int(press_counts[name]) - 1
	if count > 0:
		press_counts[name] = count
		return
	press_counts.erase(name)
	pressed.erase(name)
	var a := _act(name)
	if InputMap.has_action(a):
		Input.action_release(a)


func release_all() -> void:
	for n in pressed.keys():
		var a := _act(str(n))
		if InputMap.has_action(a):
			Input.action_release(a)
	pressed.clear()
	press_counts.clear()
	fingers.clear()
	stick_finger = -1
	aim_finger = -1
	Controls.touch_aim = Vector2.ZERO
	jump_latched = false
	stick_origin = stick_home
	stick_pos = stick_home


# ---------------------------------------------------------------- geometría

func _radius(id: String) -> float:
	return float(layout[id].r) * Controls.touch_scale


func _hit(p: Vector2) -> String:
	var best := ""
	var best_d := 1e9
	for id in layout:
		var d: float = p.distance_to(layout[id].pos)
		if d <= _radius(id) * 1.12 and d < best_d:
			best = id
			best_d = d
	return best


func _in_stick_zone(p: Vector2) -> bool:
	return p.x < get_viewport_rect().size.x * 0.42 and p.y > get_viewport_rect().size.y * 0.28


# ---------------------------------------------------------------- entrada

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_move(event.index, event.position)


func _touch_down(idx: int, pos: Vector2) -> void:
	var id := _hit(pos)
	if id != "":
		fingers[idx] = {"kind": "btn", "id": id}
		_press(id)
	elif aim_finger == -1 and pos.x > get_viewport_rect().size.x * 0.58 and pos.y < get_viewport_rect().size.y * 0.62:
		aim_finger = idx
		aim_origin = pos
		aim_pos = pos
		fingers[idx] = {"kind": "aim", "id": ""}
	elif stick_finger == -1 and _in_stick_zone(pos):
		stick_finger = idx
		stick_origin = pos
		stick_pos = pos
		fingers[idx] = {"kind": "stick", "id": ""}


func _touch_up(idx: int) -> void:
	if not fingers.has(idx):
		return
	var f: Dictionary = fingers[idx]
	fingers.erase(idx)
	if f.kind == "btn":
		if f.id != "pause":
			_release(f.id)
	elif f.kind == "aim":
		aim_finger = -1
		Controls.touch_aim = Vector2.ZERO
		_rebuild_layout()
	else:
		stick_finger = -1
		stick_origin = stick_home
		stick_pos = stick_home
		_release("left")
		_release("right")
		if jump_latched:
			_release("jump")
		jump_latched = false


func _touch_move(idx: int, pos: Vector2) -> void:
	if not fingers.has(idx):
		return
	var f: Dictionary = fingers[idx]
	if f.kind == "aim":
		var d := pos - aim_origin
		var ui_scale := minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
		var aim_max := 76.0 * ui_scale
		if d.length() > aim_max:
			d = d.normalized() * aim_max
		aim_pos = aim_origin + d
		Controls.touch_aim = d.normalized() if d.length() > 18.0 * ui_scale else Vector2.ZERO
	elif f.kind == "stick":
		var d := pos - stick_origin
		var ui_scale := minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
		var stick_max := STICK_MAX * ui_scale
		if d.length() > stick_max:
			d = d.normalized() * stick_max
		stick_pos = stick_origin + d
		# Los eventos ScreenDrag se repiten mientras el dedo permanece en
		# la misma dirección. No contar cada movimiento como un dedo nuevo:
		# de lo contrario un solo touch_up deja la acción atascada.
		if d.x < -DEAD_ZONE * ui_scale:
			_release("right")
			if not pressed.has("left"):
				_press("left")
		elif d.x > DEAD_ZONE * ui_scale:
			_release("left")
			if not pressed.has("right"):
				_press("right")
		else:
			_release("left")
			_release("right")
		if d.y < -JUMP_SWIPE * ui_scale * 0.8 and not jump_latched:
			jump_latched = true
			_press("jump")
		elif d.y > -JUMP_SWIPE * ui_scale * 0.4 and jump_latched:
			jump_latched = false
			_release("jump")
	else:
		# Deslizar de un botón a otro: suelta el anterior y pulsa el nuevo.
		var id := _hit(pos)
		if id != f.id:
			if f.id != "pause":
				_release(f.id)
			f.id = id
			if id != "":
				_press(id)


# ---------------------------------------------------------------- dibujo

func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Zona táctil de apuntado (arriba a la derecha).
	var aim_scale := minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
	draw_circle(aim_origin, 58.0 * aim_scale, Color(0.3, 0.8, 1.0, 0.08))
	draw_arc(aim_origin, 58.0 * aim_scale, 0.0, TAU, 32, Color(0.3, 0.8, 1.0, 0.3), 2.0)
	draw_circle(aim_pos, 22.0 * aim_scale, Color(0.3, 0.8, 1.0, 0.35 if aim_finger != -1 else 0.12))
	# Joystick
	var base := stick_origin if stick_finger != -1 else stick_home
	var br := 100.0 * Controls.touch_scale * minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0)
	draw_circle(base, br, Color(1, 1, 1, 0.08))
	draw_arc(base, br, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	var knob := stick_pos if stick_finger != -1 else stick_home
	draw_circle(knob, 44.0 * Controls.touch_scale * minf(get_viewport_rect().size.x / 1280.0, get_viewport_rect().size.y / 720.0), Color(1, 1, 1, 0.35 if stick_finger != -1 else 0.2))

	for id in layout:
		var b: Dictionary = layout[id]
		var r := _radius(id)
		var on: bool = pressed.has(id)
		var c: Color = b.col
		draw_circle(b.pos, r, Color(c.r, c.g, c.b, 0.55 if on else 0.22))
		draw_arc(b.pos, r, 0.0, TAU, 40, Color(c.r, c.g, c.b, 0.9), 3.0)
		var fs := int(maxf(14.0, r * (0.5 if String(b.label).length() <= 3 else 0.32)))
		var ts := font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, b.pos + Vector2(-ts.x * 0.5, ts.y * 0.3), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
