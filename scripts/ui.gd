class_name UI
extends RefCounted
## Utilidades de interfaz: tema oscuro y constructores rápidos.


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#1e2433")
	normal.set_corner_radius_all(10)
	normal.set_border_width_all(2)
	normal.border_color = Color("#3a4766")
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("#2a3350")

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("#3b4a78")

	var focus: StyleBoxFlat = normal.duplicate()
	focus.bg_color = Color("#2a3350")
	focus.border_color = Color("#ffd166")
	focus.set_border_width_all(4)

	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color("#161a26")

	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color("#ffd166"))
	t.set_color("font_disabled_color", "Button", Color("#6b7390"))

	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#141a2a")
	panel.set_corner_radius_all(14)
	panel.set_border_width_all(2)
	panel.border_color = Color("#2b3552")
	t.set_stylebox("panel", "PanelContainer", panel)
	return t


static func make_button(text: String, cb: Callable, min_size: Vector2 = Vector2(260, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.pressed.connect(cb)
	return b


## Botón compacto para tablas densas (menos alto y letra más pequeña).
static func make_small_button(text: String, cb: Callable, min_size: Vector2 = Vector2(150, 32), font_size: int = 18) -> Button:
	var b := make_button(text, cb, min_size)
	b.add_theme_font_size_override("font_size", font_size)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb: StyleBoxFlat = Game.ui_theme.get_stylebox(st, "Button").duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		b.add_theme_stylebox_override(st, sb)
	return b


static func make_label(text: String, font_size: int = 26, color: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func make_bg(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Abre el selector de archivos .CHA (nativo si existe, si no uno propio) y llama a cb(ruta).
static func pick_file(parent: Node, cb: Callable) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var filters := PackedStringArray()
		if OS.get_name() != "Android":
			filters = PackedStringArray(["*.cha,*.zip;Personajes CHA"])
		DisplayServer.file_dialog_show("Elegir personaje .CHA", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters,
			func(status: bool, paths: PackedStringArray, _i: int):
				if status and paths.size() > 0:
					cb.call_deferred(paths[0]))
	else:
		var fd := FileDialog.new()
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.filters = PackedStringArray(["*.cha ; Personajes CHA", "*.zip ; ZIP"])
		fd.use_native_dialog = false
		fd.title = "Elegir personaje .CHA"
		fd.size = Vector2i(900, 560)
		fd.file_selected.connect(cb)
		parent.add_child(fd)
		fd.popup_centered()
