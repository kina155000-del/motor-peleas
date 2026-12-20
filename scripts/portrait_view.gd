class_name PortraitView
extends Control
## Muestra el retrato de un personaje; si no tiene, dibuja uno genérico con su inicial.

var texture: Texture2D = null
var color := Color("#5aa9ff")
var initial := "?"


func _init() -> void:
	custom_minimum_size = Vector2(280, 280)


func set_character(ch, skin_id: String = "") -> void:
	if ch == null:
		texture = null
		initial = "?"
	else:
		texture = CharDB.get_portrait(ch.id, skin_id)
		color = CharDB.skin_spec(ch, skin_id).color
		initial = str(ch.name).substr(0, 1).to_upper()
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.07, 0.11))
	if texture != null:
		draw_texture_rect(texture, r.grow(-4), false)
	else:
		draw_rect(r.grow(-4), color.darkened(0.55))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.62), size.x * 0.34, color.darkened(0.25))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.34), size.x * 0.17, color.lightened(0.2))
		var f := ThemeDB.fallback_font
		var fs := int(size.y * 0.3)
		draw_string(f, Vector2(0, size.y * 0.5 + fs * 0.35), initial, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 1, 1, 0.9))
	draw_rect(r, color, false, 4.0)
