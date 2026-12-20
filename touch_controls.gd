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
const STICK_HOME := Vector2(170, 560)

var fight = null                    # pantalla de combate (para la pausa)
var layout := {}                    # id -> {pos, r, label, col}
var fingers := {}                   # índice de dedo -> {"kind": "btn"|"stick", "id": String}
var pressed := {}                   # acción -> true mientras está pulsada
var stick_finger := -1
var stick_origin := STICK_HOME
var stick_pos := STICK_HOME
var jump_latched := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	layout = {
		"a1": {"pos": Vector2(880, 625), "r": 52.0, "label": "A1", "col": Color("#ff7a59")},
		"a2": {"pos": Vector2(1000, 625), "r": 52.0, "label": "A2", "col": Color("#ffd166")},
		"a3": {"pos": Vector2(1120, 625), "r": 52.0, "label": "A3", "col": Color("#46d17a")},
		"jump": {"pos": Vector2(940, 500), "r": 50.0, "label": "SALTO", "col": Color("#8fd3ff")},
		"shield": {"pos": Vector2(1060, 500), "r": 50.0, "label": "ESCUDO", "col": Color("#4aa8ff")},
		"ulti": {"pos": Vector2(1180, 500), "r": 54.0, "label": "ULTI", "col": Color("#c06bff")},
		"pause": {"pos": Vector2(640, 140), "r": 26.0, "label": "II", "col": Color("#aab3d6")},
	}
	modulate.a = Controls.touch_opacity
	set_process(true)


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
	if pressed.has(name):
		return
	var a := _act(name)
	if InputMap.has_action(a):
		Input.action_press(a)
		pressed[name] = true


func _release(name: String) -> void:
	if not pressed.has(name):
		return
	pressed.erase(name)
	var a := _act(name)
	if InputMap.has_action(a):
		Input.action_release(a)


func release_all() -> void:
	for n in pressed.keys():
		_release(n)
	fingers.clear()
	stick_finger = -1
	jump_latched = false
	stick_origin = STICK_HOME
	stick_pos = STICK_HOME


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
	return p.x < 520.0 and p.y > 200.0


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
	else:
		stick_finger = -1
		stick_origin = STICK_HOME
		stick_pos = STICK_HOME
		_release("left")
		_release("right")
		if jump_latched:
			_release("jump")
		jump_latched = false


func _touch_move(idx: int, pos: Vector2) -> void:
	if not fingers.has(idx):
		return
	var f: Dictionary = fingers[idx]
	if f.kind == "stick":
		var d := pos - stick_origin
		if d.length() > STICK_MAX:
			d = d.normalized() * STICK_MAX
		stick_pos = stick_origin + d
		if d.x < -DEAD_ZONE:
			_release("right")
			_press("left")
		elif d.x > DEAD_ZONE:
			_release("left")
			_press("right")
		else:
			_release("left")
			_release("right")
		if d.y < -JUMP_SWIPE * 0.8 and not jump_latched:
			jump_latched = true
			_press("jump")
		elif d.y > -JUMP_SWIPE * 0.4 and jump_latched:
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
	# Joystick
	var base := stick_origin if stick_finger != -1 else STICK_HOME
	var br := 100.0 * Controls.touch_scale
	draw_circle(base, br, Color(1, 1, 1, 0.08))
	draw_arc(base, br, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	var knob := stick_pos if stick_finger != -1 else STICK_HOME
	draw_circle(knob, 44.0 * Controls.touch_scale, Color(1, 1, 1, 0.35 if stick_finger != -1 else 0.2))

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
