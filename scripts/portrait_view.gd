class_name PortraitView
extends Control
## Muestra el retrato de un personaje; si no tiene, dibuja uno genérico con su inicial.

var texture: Texture2D = null
var thumbnail_size := 0 # roster only: small decoded texture, even on desktop
var color := Color("#5aa9ff")
var initial := "?"
var stickman := false
var _portrait_ticket := 0
var _portrait_key := ""
var _portrait_id := ""
var _portrait_skin := ""
var _portrait_pending := false
var _portrait_resolved := false
var custom := Color(0, 0, 0, 0)     # alfa 0 = sin color personalizado


func _init() -> void:
	custom_minimum_size = Vector2(280, 280)
	visibility_changed.connect(_portrait_visibility_changed)


func _enter_tree() -> void:
	# Some rows/cards set their character before being attached to the tree.
	call_deferred("_request_if_visible")


func _exit_tree() -> void:
	_portrait_ticket += 1
	_portrait_pending = false


func _portrait_visibility_changed() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		if _portrait_pending:
			_portrait_ticket += 1
			_portrait_pending = false
		# Retry a failed read when the card is opened again.
		if texture == null:
			_portrait_resolved = false
		return
	_request_if_visible()


func _request_if_visible() -> void:
	if _portrait_id == "" or _portrait_pending or _portrait_resolved or not is_inside_tree() or not is_visible_in_tree():
		return
	_portrait_pending = true
	CharDB.request_portrait(self, _portrait_id, _portrait_skin, _portrait_ticket, thumbnail_size)


func _reset_request() -> void:
	_portrait_ticket += 1
	_portrait_pending = false
	_portrait_resolved = false
	_portrait_id = ""
	_portrait_skin = ""
	_portrait_key = ""


func set_character(ch, skin_id: String = "", custom_color: String = "") -> void:
	stickman = ch != null and str(ch.get("visual_mode", "")) == "stickman"
	custom = Color.html(custom_color) if ch != null and ch.get("customizable_color", false) and custom_color != "" and Color.html_is_valid(custom_color) else Color(0, 0, 0, 0)
	if ch == null:
		_reset_request()
		texture = null
		initial = "?"
	else:
		if thumbnail_size > 0 or (Game.deferred_startup() and ch.source != "builtin"):
			var chosen_skin := str(CharDB.skin_spec(ch, skin_id).id)
			var key := "%s/%s/%s/%d" % [ch.id, ch.version, chosen_skin, CharDB.portrait_revision]
			if key != _portrait_key:
				_reset_request()
				_portrait_key = key
				_portrait_id = ch.id
				_portrait_skin = chosen_skin
				texture = null
			_request_if_visible()
		else:
			_reset_request()
			texture = CharDB.get_portrait(ch.id, skin_id)
		color = CharDB.skin_spec(ch, skin_id).color
		initial = str(ch.name).substr(0, 1).to_upper()
	queue_redraw()


func apply_deferred_portrait(ticket: int, image: Texture2D) -> void:
	if ticket == _portrait_ticket:
		_portrait_pending = false
		_portrait_resolved = true
		texture = image
		queue_redraw()


## Keep even legacy rectangular portraits undistorted, in the HUD too.
static func fitted_rect(image: Texture2D, box: Rect2) -> Rect2:
	var src := image.get_size()
	if src.x <= 0 or src.y <= 0 or box.size.x <= 0 or box.size.y <= 0:
		return box
	var fitted := src * minf(box.size.x / src.x, box.size.y / src.y)
	return Rect2(box.position + (box.size - fitted) * 0.5, fitted)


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
		draw_texture_rect(texture, fitted_rect(texture, r.grow(-1 if thumbnail_size > 0 else -4)), false)
	else:
		draw_rect(r.grow(-4), color.darkened(0.55))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.62), size.x * 0.34, color.darkened(0.25))
		draw_circle(Vector2(size.x * 0.5, size.y * 0.34), size.x * 0.17, color.lightened(0.2))
		var f := ThemeDB.fallback_font
		var fs := int(size.y * 0.3)
		draw_string(f, Vector2(0, size.y * 0.5 + fs * 0.35), initial, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 1, 1, 0.9))
	# Roster selection supplies its own neutral/dual-player border. The
	# thumbnail itself should not add a second saturated frame.
	if thumbnail_size <= 0:
		draw_rect(r, color, false, 4.0)
