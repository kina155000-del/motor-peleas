class_name PortraitView
extends Control
## Muestra el retrato de un personaje; si no tiene, dibuja uno genérico con su inicial.

var texture: Texture2D = null
var color := Color("#5aa9ff")
var initial := "?"
var stickman := false
var _portrait_ticket := 0
var _portrait_key := ""
var custom := Color(0, 0, 0, 0)     # alfa 0 = sin color personalizado


func _init() -> void:
	custom_minimum_size = Vector2(280, 280)


func set_character(ch, skin_id: String = "", custom_color: String = "") -> void:
	stickman = ch != null and str(ch.get("visual_mode", "")) == "stickman"
	custom = Color.html(custom_color) if ch != null and ch.get("customizable_color", false) and custom_color != "" and Color.html_is_valid(custom_color) else Color(0, 0, 0, 0)
	if ch == null:
		_portrait_ticket += 1
		_portrait_key = ""
		texture = null
		initial = "?"
	else:
		if Game.deferred_startup() and ch.source != "builtin":
			var key := "%s/%s/%s" % [ch.id, ch.version, CharDB.skin_spec(ch, skin_id).id]
			if key != _portrait_key:
				_portrait_key = key
				_portrait_ticket += 1
				texture = null
				CharDB.request_portrait(self, ch.id, skin_id, _portrait_ticket)
		else:
			_portrait_key = ""
			_portrait_ticket += 1
			texture = CharDB.get_portrait(ch.id, skin_id)
		color = CharDB.skin_spec(ch, skin_id).color
		initial = str(ch.name).substr(0, 1).to_upper()
	queue_redraw()


func apply_deferred_portrait(ticket: int, image: Texture2D) -> void:
	if ticket == _portrait_ticket:
		texture = image
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.07, 0.11))
	if stickman:
		draw_rect(r.grow(-4), Color("#1b1b2e"))
		var c := color if custom.a == 0.0 else custom
		var ctx := {"kind": "idle", "t": 0, "state_t": 0, "af": 0, "slot": "", "vy": 0.0}
		StickmanDraw.render(self, StickmanDraw.pose(ctx), c, size.y * 0.76, 0, Vector2(size.x * 0.5, size.y * 0.93))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif texture != null:
		draw_texture_rect(texture, r.grow(-4), false)
	else:
		draw_rect(r.grow(-4), color.darkened(0.55))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.62), size.x * 0.34, color.darkened(0.25))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.34), size.x * 0.17, color.lightened(0.2))
		var f := ThemeDB.fallback_font
		var fs := int(size.y * 0.3)
		draw_string(f, Vector2(0, size.y * 0.5 + fs * 0.35), initial, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 1, 1, 0.9))
	draw_rect(r, color, false, 4.0)
