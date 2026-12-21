class_name AnimBg
extends Control
## Fondo animado y barato para los menús: degradado, franjas diagonales que se desplazan
## lentamente y viñeta. Solo se redibuja unos 20 veces por segundo.

var base := Color("#0b0e17")
var _t := 0.0
var _acc := 0.0
const BACKDROP: Texture2D = preload("res://assets/ui/arena_backdrop.svg")


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	if _acc >= 0.05:
		_acc = 0.0
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var top := base.darkened(0.25)
	var bot := base.lerp(Color("#2a1d4a"), 0.55)
	var bands := 18
	for i in range(bands):
		var k := float(i) / float(bands - 1)
		draw_rect(Rect2(0, h * float(i) / bands, w, h / bands + 1.0), top.lerp(bot, k))
	# Ilustración vectorial de arena, con capas animadas por encima.
	draw_texture_rect(BACKDROP, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.58))
	# Franjas diagonales suaves en movimiento
	for i in range(7):
		var x := fposmod(float(i) * w / 5.0 + _t * 18.0, w + 400.0) - 200.0
		var col := Color("#8d7bff", 0.035 + 0.018 * float(i % 3))
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 0), Vector2(x + 90.0, 0), Vector2(x - 130.0, h), Vector2(x - 220.0, h)]), col)
	# Motas de luz que suben
	for i in range(26):
		var px := fposmod(float(i) * 197.0, w)
		var py := h - fposmod(_t * (14.0 + float(i % 5) * 6.0) + float(i) * 83.0, h + 40.0)
		draw_circle(Vector2(px + sin(_t * 0.6 + i) * 14.0, py), 1.5 + float(i % 3), Color("#f5d28a", 0.20))
	# Viñeta
	for i in range(6):
		var a := 0.09 * float(6 - i)
		var m := float(i) * 26.0
		draw_rect(Rect2(m, m, w - 2.0 * m, h - 2.0 * m), Color(0, 0, 0, a), false, 26.0)
