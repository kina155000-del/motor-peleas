class_name UI
extends RefCounted
## Utilidades de interfaz: tema oscuro y constructores rápidos.


const C_BG_TOP := Color("#111d35")
const C_BG_BOT := Color("#080d19")
const C_CARD := Color("#121d31")
const C_BTN := Color("#23314a")
const C_BTN_OFF := Color("#382b3c")
const C_RED := Color("#f05b70")
const C_YELLOW := Color("#ffd166")
const C_MUTED := Color("#9aa9c4")
const FONT_PATH := "res://assets/fonts/Poppins-Regular.ttf"


static func _box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 16, bw: int = 0, shadow: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.set_border_width_all(bw)
	sb.border_color = border
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 6
	return sb


static func _button_set(t: Theme, type_name: String, base: String, bg: Color, font: Color) -> void:
	if base != "":
		t.set_type_variation(type_name, base)
	t.set_stylebox("normal", type_name, _box(bg))
	t.set_stylebox("hover", type_name, _box(bg.lightened(0.10)))
	t.set_stylebox("pressed", type_name, _box(bg.darkened(0.2)))
	t.set_stylebox("focus", type_name, _box(bg.lightened(0.06), Color.WHITE, 16, 4))
	t.set_stylebox("disabled", type_name, _box(C_BTN_OFF))
	t.set_color("font_color", type_name, font)
	t.set_color("font_hover_color", type_name, Color.WHITE)
	t.set_color("font_pressed_color", type_name, Color.WHITE)
	t.set_color("font_focus_color", type_name, Color.WHITE)
	t.set_color("font_disabled_color", type_name, Color("#8a7a80"))


static func build_theme() -> Theme:
	var t := Theme.new()
	if ResourceLoader.exists(FONT_PATH):
		var f = load(FONT_PATH)
		if f is Font:
			if OS.has_feature("web"):
				var fallback: Font = load("res://assets/fonts/DejaVuSans.ttf")
				if fallback != null:
					f.fallbacks = [fallback]
			t.default_font = f
	t.default_font_size = 26
	t.set_color("font_color", "Label", Color("#f2f0fa"))

	# Botones planos: normal, principal (rojo), peligro (apagado) y volver
	_button_set(t, "Button", "", C_BTN, Color.WHITE)
	_button_set(t, "PrimaryButton", "Button", Color("#d9283a"), Color.WHITE)
	_button_set(t, "DangerButton", "Button", C_BTN_OFF, Color("#d8bcc3"))
	_button_set(t, "BackButton", "Button", C_BTN, Color("#dcd8ec"))

	# Tarjetas
	t.set_stylebox("panel", "PanelContainer", _box(C_CARD, Color("#34435e"), 18, 1, true))
	var popup := _box(C_CARD, Color("#40516e"), 16, 1, true)
	t.set_stylebox("panel", "PopupPanel", popup)

	# Deslizadores
	var track := _box(Color("#2b2b3d"), Color(0, 0, 0, 0), 6, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", _box(C_RED, Color(0, 0, 0, 0), 6, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Color("#ff6b78"), Color(0, 0, 0, 0), 6, 0))

	# Barras de desplazamiento (anchas para dedo)
	for kind in ["VScrollBar", "HScrollBar"]:
		var sc := _box(Color("#1d1d30"), Color(0, 0, 0, 0), 6, 0)
		sc.content_margin_left = 8
		sc.content_margin_right = 8
		sc.content_margin_top = 8
		sc.content_margin_bottom = 8
		t.set_stylebox("scroll", kind, sc)
		t.set_stylebox("grabber", kind, _box(Color("#4a4666"), Color(0, 0, 0, 0), 6, 0))
		t.set_stylebox("grabber_highlight", kind, _box(Color("#6a6590"), Color(0, 0, 0, 0), 6, 0))
		t.set_stylebox("grabber_pressed", kind, _box(C_RED, Color(0, 0, 0, 0), 6, 0))
	return t


## Tarjeta oscura con barra de color arriba (como las de jugador).
static func card(accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(C_CARD, accent, 24, 0)
	sb.border_width_top = 8
	sb.content_margin_top = 14
	p.add_theme_stylebox_override("panel", sb)
	return p


## Título grande en rojo.
static func title(text: String, size: int = 64) -> Label:
	return make_label(text, size, C_RED, HORIZONTAL_ALIGNMENT_CENTER)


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


## Construye un grafo explícito de foco para que el mando pueda recorrer también
## formularios, listas y controles que el cálculo automático de Godot suele saltarse.
static func wire_focus_navigation(root: Control) -> void:
	var controls: Array[Control] = []
	_collect_focusable(root, controls)
	if controls.is_empty():
		return
	for i in range(controls.size()):
		var control := controls[i]
		# Even a one-button modal must not leak directional or Tab focus
		# to controls underneath it.
		control.focus_next = control.get_path_to(controls[posmod(i + 1, controls.size())])
		control.focus_previous = control.get_path_to(controls[posmod(i - 1, controls.size())])
		var rect := control.get_global_rect()
		var center := rect.get_center()
		control.focus_neighbor_left = _focus_neighbor_path(control, controls, center, Vector2.LEFT)
		control.focus_neighbor_right = _focus_neighbor_path(control, controls, center, Vector2.RIGHT)
		control.focus_neighbor_top = _focus_neighbor_path(control, controls, center, Vector2.UP)
		control.focus_neighbor_bottom = _focus_neighbor_path(control, controls, center, Vector2.DOWN)


static func _collect_focusable(node: Node, out: Array[Control]) -> void:
	if node is Control:
		var c := node as Control
		var enabled := not (c is BaseButton and (c as BaseButton).disabled)
		if c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE and enabled:
			out.append(c)
	for child in node.get_children():
		_collect_focusable(child, out)


static func _focus_neighbor_path(source: Control, controls: Array[Control], origin: Vector2, direction: Vector2) -> NodePath:
	var best: Control = null
	var best_score := INF
	var wrap: Control = null
	var wrap_score := INF
	for candidate in controls:
		if candidate == source:
			continue
		var delta := candidate.get_global_rect().get_center() - origin
		var primary := delta.dot(direction)
		var perpendicular := absf(delta.x) if direction.y != 0.0 else absf(delta.y)
		var score := primary + perpendicular * 1.35
		if primary > 2.0 and score < best_score:
			best = candidate
			best_score = score
		var edge := -delta.dot(direction)
		var wrap_candidate_score := edge + perpendicular * 1.35
		if wrap_candidate_score < wrap_score:
			wrap = candidate
			wrap_score = wrap_candidate_score
	var target := best if best != null else wrap
	return source.get_path_to(target) if target != null else NodePath(".")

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
	if OS.has_feature("web"):
		BrowserFiles.pick(parent, cb, "single", ".cha,.zip")
		return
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
		var viewport_size := parent.get_viewport().get_visible_rect().size
		fd.size = Vector2i(maxi(280, mini(900, int(viewport_size.x) - 32)), maxi(240, mini(560, int(viewport_size.y) - 48)))
		if OS.get_name() == "Android":
			fd.current_dir = "/storage/emulated/0/Download"
			if not DirAccess.dir_exists_absolute(fd.current_dir):
				_notify(parent, "No puedo leer la carpeta Descargas. Activa 'Acceso a todos los archivos' para esta app en Ajustes > Apps > Permisos.")
		fd.file_selected.connect(cb)
		parent.add_child(fd)
		fd.popup_centered()


## Selecciona varios paquetes en una sola operación. La importación real se procesa en serie.
static func pick_files(parent: Node, cb: Callable) -> void:
	if OS.has_feature("web"):
		BrowserFiles.pick(parent, cb, "multiple", ".cha,.zip")
		return
	if OS.get_name() == "Android":
		OS.request_permissions()
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var filters := PackedStringArray()
		if OS.get_name() != "Android":
			filters = PackedStringArray(["*.cha,*.zip;Personajes CHA"])
		DisplayServer.file_dialog_show("Elegir personajes .CHA", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, filters,
			func(status: bool, paths: PackedStringArray, _i: int):
				if status and not paths.is_empty():
					cb.call_deferred(paths)
				elif status:
					_notify(parent, "El selector no devolvió archivos."))
	else:
		var fd := FileDialog.new()
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		fd.filters = PackedStringArray(["*.cha ; Personajes CHA", "*.zip ; ZIP", "* ; Todos los archivos"])
		fd.use_native_dialog = false
		fd.title = "Elegir personajes .CHA"
		fd.files_selected.connect(func(paths: PackedStringArray):
			if is_instance_valid(parent):
				cb.call_deferred(paths)
			fd.queue_free())
		fd.canceled.connect(func():
			Controls.note_ui_cancel()
			fd.queue_free()
			if is_instance_valid(parent) and parent.has_method("_refocus"):
				parent.call_deferred("_refocus"))
		parent.add_child(fd)
		fd.popup_centered()


## Selecciona una carpeta accesible. En Godot 4.4 Android la conversión de
## URI a ruta puede fallar; para enumerar archivos usa el selector local.
static func pick_character_folder(parent: Node, cb: Callable) -> void:
	if OS.has_feature("web"):
		BrowserFiles.pick(parent, cb, "folder", ".cha,.zip")
		return
	if OS.get_name() == "Android":
		OS.request_permissions()
	if OS.get_name() != "Android" and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var result := DisplayServer.file_dialog_show("Elegir carpeta de personajes", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
			func(status: bool, paths: PackedStringArray, _i: int):
				if not status or not is_instance_valid(parent):
					return
				if not paths.is_empty() and DirAccess.open(paths[0]) != null:
					cb.call_deferred(paths[0])
				else:
					_pick_character_folder_internal(parent, cb))
		if result == OK:
			return
	_pick_character_folder_internal(parent, cb)


static func _pick_character_folder_internal(parent: Node, cb: Callable) -> void:
	if not is_instance_valid(parent):
		return
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	fd.use_native_dialog = false
	fd.title = "Elegir carpeta de personajes"
	var viewport_size := parent.get_viewport().get_visible_rect().size
	fd.size = Vector2i(maxi(280, mini(900, int(viewport_size.x) - 32)), maxi(240, mini(560, int(viewport_size.y) - 48)))
	if OS.get_name() == "Android":
		var downloads := "/storage/emulated/0/Download"
		if DirAccess.open(downloads) != null:
			fd.current_dir = downloads
		else:
			_notify(parent, "Para leer carpetas en Android, permite el acceso a archivos en Ajustes > Apps > Fight Clash > Permisos.")
	fd.dir_selected.connect(func(path: String):
		if is_instance_valid(parent):
			cb.call_deferred(path)
		fd.queue_free())
	fd.canceled.connect(func():
		Controls.note_ui_cancel()
		fd.queue_free()
		if is_instance_valid(parent) and parent.has_method("_refocus"):
			parent.call_deferred("_refocus"))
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
	var viewport_size := parent.get_viewport().get_visible_rect().size
	d.popup_centered(Vector2i(maxi(280, mini(700, int(viewport_size.x) - 40)), maxi(180, mini(260, int(viewport_size.y) - 40))))
