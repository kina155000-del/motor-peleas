class_name UI
extends RefCounted
## Utilidades de interfaz: tema oscuro y constructores rápidos.


static func _box(bg: Color, border: Color, radius: int = 12, bw: int = 2, shadow: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.set_border_width_all(bw)
	sb.border_color = border
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.48)
		sb.shadow_size = 7
		sb.shadow_offset = Vector2(0, 2)
	return sb


static func _button_set(t: Theme, type_name: String, base: String, bg: Color, border: Color, hover_border: Color, font: Color) -> void:
	if base != "":
		t.set_type_variation(type_name, base)
	t.set_stylebox("normal", type_name, _box(bg, border))
	t.set_stylebox("hover", type_name, _box(bg.lightened(0.12), hover_border))
	var pr := _box(bg.darkened(0.15), hover_border, 12, 2, false)
	pr.content_margin_top = 10
	pr.content_margin_bottom = 6
	t.set_stylebox("pressed", type_name, pr)
	t.set_stylebox("focus", type_name, _box(bg.lightened(0.12), Color("#ffd166"), 12, 4))
	t.set_stylebox("disabled", type_name, _box(Color("#141824"), Color("#252b3d"), 12, 2, false))
	t.set_color("font_color", type_name, font)
	t.set_color("font_hover_color", type_name, Color.WHITE)
	t.set_color("font_pressed_color", type_name, Color.WHITE)
	t.set_color("font_focus_color", type_name, Color("#ffd166"))
	t.set_color("font_disabled_color", type_name, Color("#6b7390"))


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	t.set_color("font_color", "Label", Color("#e8ecff"))

	# Botones: normal y variantes (principal, peligro, volver)
	_button_set(t, "Button", "", Color("#182238"), Color("#526486"), Color("#8ea5d8"), Color.WHITE)
	_button_set(t, "PrimaryButton", "Button", Color("#3a2b16"), Color("#bd9146"), Color("#ffe0a0"), Color("#ffe6a8"))
	_button_set(t, "DangerButton", "Button", Color("#3a1a22"), Color("#a84a58"), Color("#ff6b7a"), Color("#ffc2c9"))
	_button_set(t, "BackButton", "Button", Color("#111a2b"), Color("#425675"), Color("#91a8d4"), Color("#c9d0ea"))

	# Paneles
	var panel := _box(Color("#111a2b"), Color("#394b6b"), 18, 2)
	panel.shadow_size = 8
	t.set_stylebox("panel", "PanelContainer", panel)

	# Deslizadores
	var track := _box(Color("#252c42"), Color("#3a4766"), 5, 1, false)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var fill := _box(Color("#c99a2e"), Color("#c99a2e"), 5, 1, false)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Color("#ffd166"), Color("#ffd166"), 5, 1, false))

	# Barras de desplazamiento (anchas para dedo)
	for kind in ["VScrollBar", "HScrollBar"]:
		var sc := _box(Color("#161c2e"), Color("#161c2e"), 6, 0, false)
		sc.content_margin_left = 8
		sc.content_margin_right = 8
		sc.content_margin_top = 8
		sc.content_margin_bottom = 8
		t.set_stylebox("scroll", kind, sc)
		var gr := _box(Color("#4a5a8c"), Color("#4a5a8c"), 6, 0, false)
		t.set_stylebox("grabber", kind, gr)
		t.set_stylebox("grabber_highlight", kind, _box(Color("#6f82bd"), Color("#6f82bd"), 6, 0, false))
		t.set_stylebox("grabber_pressed", kind, _box(Color("#ffd166"), Color("#ffd166"), 6, 0, false))
	return t


## Marca un botón como acción principal (dorado), peligrosa (roja) o de "volver".
static func primary(b: Button) -> Button:
	b.theme_type_variation = "PrimaryButton"
	return b


static func danger(b: Button) -> Button:
	b.theme_type_variation = "DangerButton"
	return b


static func back_button(cb: Callable, text: String = "◄ Volver", min_size: Vector2 = Vector2(220, 56)) -> Button:
	var b := make_button(text, cb, min_size)
	b.theme_type_variation = "BackButton"
	return b


static func make_button(text: String, cb: Callable, min_size: Vector2 = Vector2(260, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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


static func make_bg(color: Color) -> Control:
	var r := AnimBg.new()
	r.base = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Márgenes de zona segura (muescas, barras del sistema) en unidades del viewport 1280x720.
static func safe_insets() -> Dictionary:
	var out := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.get_name() != "Android":
		return out
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0.0 or win.y <= 0.0 or safe.size.x <= 0 or safe.size.y <= 0:
		return out
	var sc := minf(win.x / 1280.0, win.y / 720.0)
	var off := (win - Vector2(1280.0, 720.0) * sc) / 2.0
	out.left = clampf((float(safe.position.x) - off.x) / sc, 0.0, 120.0)
	out.top = clampf((float(safe.position.y) - off.y) / sc, 0.0, 120.0)
	out.right = clampf((off.x + 1280.0 * sc - float(safe.end.x)) / sc, 0.0, 120.0)
	out.bottom = clampf((off.y + 720.0 * sc - float(safe.end.y)) / sc, 0.0, 120.0)
	return out


## Contenedor de margen a pantalla completa que respeta la zona segura de Android.
static func make_screen_margin(base: int = 18) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ins := safe_insets()
	m.add_theme_constant_override("margin_left", base + int(ins.left))
	m.add_theme_constant_override("margin_right", base + int(ins.right))
	m.add_theme_constant_override("margin_top", base + int(ins.top))
	m.add_theme_constant_override("margin_bottom", base + int(ins.bottom))
	return m


## Abre el selector de archivos .CHA (nativo si existe, si no uno propio) y llama a cb(ruta).
static func pick_file(parent: Node, cb: Callable) -> void:
	if OS.get_name() == "Android":
		# Pide los permisos declarados en el preset (lectura de almacenamiento).
		OS.request_permissions()
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var filters := PackedStringArray()
		if OS.get_name() != "Android":
			filters = PackedStringArray(["*.cha,*.zip;Personajes CHA"])
		DisplayServer.file_dialog_show("Elegir personaje .CHA", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters,
			func(status: bool, paths: PackedStringArray, _i: int):
				if status and paths.size() > 0:
					cb.call_deferred(paths[0])
				elif status:
					_notify(parent, "El selector no devolvió ningún archivo."))
	else:
		var fd := FileDialog.new()
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.filters = PackedStringArray(["*.cha ; Personajes CHA", "*.zip ; ZIP", "* ; Todos los archivos"])
		fd.use_native_dialog = false
		fd.title = "Elegir personaje .CHA"
		fd.size = Vector2i(900, 560)
		if OS.get_name() == "Android":
			fd.current_dir = "/storage/emulated/0/Download"
			if not DirAccess.dir_exists_absolute(fd.current_dir):
				_notify(parent, "No puedo leer la carpeta Descargas. Activa 'Acceso a todos los archivos' para esta app en Ajustes > Apps > Permisos.")
		fd.file_selected.connect(cb)
		parent.add_child(fd)
		fd.popup_centered()


## Aviso sencillo en pantalla (para fallos que antes eran silenciosos).
static func _notify(parent: Node, text: String) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var d := AcceptDialog.new()
	d.title = "Importar .CHA"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	parent.add_child(d)
	d.popup_centered(Vector2i(700, 260))
