class_name VictoryOverlay
extends Control
## Cinemática de victoria: cámara al ganador, focos, confeti y rótulos antes del
## menú de resultados. Cualquier botón o toque la salta.

const LENGTH := 330          # ticks (5,5 s)
const SKIP_AFTER := 45       # evita saltarla con el golpe que ganó
const CONFETTI := 90

var fight = null
var winner_name := ""
var subtitle := ""
var accent := Color("#ffd166")
var age := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func advance() -> bool:
	age += 1
	queue_redraw()
	return age >= LENGTH


func skip() -> void:
	if age >= SKIP_AFTER:
		age = LENGTH


func _input(event: InputEvent) -> void:
	var pressed := false
	if event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventScreenTouch:
		pressed = event.pressed
	elif event is InputEventKey:
		pressed = event.pressed and not event.echo
	if pressed and age >= SKIP_AFTER:
		skip()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var ui_scale := minf(size.x / 1280.0, size.y / 720.0)
	draw_set_transform((size - Vector2(1280, 720) * ui_scale) * 0.5, 0.0, Vector2.ONE * ui_scale)
	var font := ThemeDB.fallback_font
	var intro := smoothstep(0.0, 30.0, float(age))
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.02, 0.06, 0.28 * intro))
	# Rayos de luz girando detrás del rótulo.
	var hub := Vector2(640, 118)
	for i in range(14):
		var a := TAU * i / 14.0 + age * 0.006
		draw_colored_polygon(PackedVector2Array([hub, hub + Vector2.from_angle(a) * 620.0, hub + Vector2.from_angle(a + 0.17) * 620.0]), Color(accent, 0.07 * intro))
	draw_rect(Rect2(0, 0, 1280, 58 * intro), Color.BLACK)
	draw_rect(Rect2(0, 720 - 58 * intro, 1280, 58 * intro), Color.BLACK)
	# "¡VICTORIA!" cae con rebote.
	var drop := clampf(float(age - 20) / 22.0, 0.0, 1.0)
	if age > 20:
		var grow := 1.0 + (1.0 - drop) * 1.6
		var title := "¡VICTORIA!"
		var points := int(104 * grow)
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var at := Vector2(640.0 - width * 0.5, 150.0 + sin(drop * PI) * 14.0)
		draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 18, Color(0, 0, 0, drop))
		draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Color(accent, drop))
	# Banda con el nombre, que entra desde la izquierda.
	var slide := smoothstep(48.0, 78.0, float(age))
	if slide > 0.0:
		var x := -1300.0 * (1.0 - slide)
		draw_colored_polygon(PackedVector2Array([Vector2(x + 210, 566), Vector2(x + 1110, 566), Vector2(x + 1070, 654), Vector2(x + 170, 654)]), Color(0.04, 0.05, 0.1, 0.94))
		draw_line(Vector2(x + 210, 566), Vector2(x + 1110, 566), accent, 5.0)
		draw_string(font, Vector2(x + 190, 610), winner_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 900, 44, Color.WHITE)
		draw_string(font, Vector2(x + 170, 642), subtitle, HORIZONTAL_ALIGNMENT_CENTER, 900, 20, Color("#c4d3e8"))
	if age > 28 and age < 36:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1, 1, 1, (36 - age) / 10.0))
	for i in range(CONFETTI):
		var fall := float(age - 30) * (2.6 + i % 4) - float((i * 67) % 520)
		if fall < 0.0 or fall > 740.0:
			continue
		var px := float((i * 149) % 1280) + sin(age * 0.07 + i) * 26.0
		var turn := absf(sin(age * 0.18 + i))
		draw_rect(Rect2(px, fall - 20.0, 4.0 + 8.0 * turn, 7.0), Color.from_hsv(fmod(i * 0.137, 1.0), 0.72, 1.0))
	if age >= SKIP_AFTER:
		draw_string(font, Vector2(0, 701), "Pulsa cualquier botón o toca para continuar", HORIZONTAL_ALIGNMENT_CENTER, 1280, 18, Color(1, 1, 1, 0.5 + 0.3 * sin(age * 0.12)))
