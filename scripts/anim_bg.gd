class_name AnimBg
extends Control
## Static, low-overhead arena-themed backdrop. One draw call, no animation.
var base := Color("#0b0e17")
var _art: Texture2D

func _ready() -> void:
	_art = load(UI.ART_DIR + "menu_backdrop.svg") as Texture2D
	queue_redraw()

func _draw() -> void:
	if _art != null:
		draw_texture_rect(_art, Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), base)
