extends Control
## Fixed presentation layer. Drawn before the main HUD and controls.

var fight = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	if fight != null and fight.cinematic_t > 0:
		queue_redraw()

func _draw() -> void:
	if fight == null or fight.cinematic_t <= 0:
		return
	var view: Dictionary = fight.cinematic_view_state()
	var ui_scale := minf(size.x / 1280.0, size.y / 720.0)
	var ui_offset := (size - Vector2(1280.0, 720.0) * ui_scale) * 0.5
	draw_set_transform(ui_offset, 0.0, Vector2.ONE * ui_scale)
	if view.art != "":
		var r: Array = view.art_rect
		CharDB.draw_frame(self, fight.cinematic_art_data, int(view.art_frame), Rect2(r[0], r[1], r[2], r[3]), Color(1, 1, 1, float(view.art_alpha)))
	var amount: float = view.letterbox_amount
	if amount > 0.0:
		draw_rect(Rect2(0, 0, 1280, 42 * amount), Color(0, 0, 0, 0.92))
		draw_rect(Rect2(0, 720 - 42 * amount, 1280, 42 * amount), Color(0, 0, 0, 0.92))
	if view.title_visible:
		var font := ThemeDB.fallback_font
		var at := Vector2(160, float(view.title_y))
		draw_string_outline(font, at, view.title, HORIZONTAL_ALIGNMENT_CENTER, 960, 32, 4, Color.BLACK)
		draw_string(font, at, view.title, HORIZONTAL_ALIGNMENT_CENTER, 960, 32, Color("#ffd166"))
