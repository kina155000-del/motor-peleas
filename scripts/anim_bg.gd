class_name AnimBg
extends Control
## Fondo plano de los menús: degradado vertical morado muy oscuro (sin animación).

var base := Color("#0b0e17")   # se conserva por compatibilidad; el estilo es fijo


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var bands := 24
	for i in range(bands):
		var k := float(i) / float(bands - 1)
		draw_rect(Rect2(0, h * float(i) / bands, w, h / bands + 1.0), UI.C_BG_TOP.lerp(UI.C_BG_BOT, k))
