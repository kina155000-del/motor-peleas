class_name UI
extends RefCounted
## Sistema visual Fight Clash: assets SVG escalables, tema y controles compartidos.


const C_BG_TOP := Color("#201e19")
const C_BG_BOT := Color("#080808")
const C_CARD := Color("#1b1a18")
const C_BTN := Color("#292724")
const C_BTN_OFF := Color("#28211a")
const C_RED := Color("#f05b70")
const C_YELLOW := Color("#f0ca72")
const C_MUTED := Color("#b9b6ae")
const FONT_PATH := "res://assets/fonts/Poppins-Regular.ttf"
const ART_DIR := "res://assets/ui/clash/"
const BUTTON_STATES := ["normal", "hover", "pressed", "focus", "disabled"]
static var _art_styles := {}
static var _action_icons := {}
const DARK_INK := Color("#181409")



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


## Immutable, shared nine-slice button skins. Fixed beveled caps and
## distinct action/focus/disabled assets survive narrow and wide layouts.
static func button_skin(role: String, state: String, margin_x: int = 16, margin_y: int = 9) -> StyleBox:
	var key := "%s/%s/%d/%d" % [role, state, margin_x, margin_y]
	if _art_styles.has(key):
		return _art_styles[key]
	var path := ART_DIR + "button_%s_%s.svg" % [role, state]
	var out: StyleBox
	if ResourceLoader.exists(path):
		var sb := StyleBoxTexture.new()
		sb.texture = load(path) as Texture2D
		sb.set_texture_margin(SIDE_LEFT, 12.0)
		sb.set_texture_margin(SIDE_RIGHT, 12.0)
		sb.set_texture_margin(SIDE_TOP, 8.0)
		sb.set_texture_margin(SIDE_BOTTOM, 8.0)
		out = sb
	else:
		# Safe import/editor fallback; no button becomes unusable.
		out = _box(Color("#e9bb54") if role == "strike" else C_BTN, C_YELLOW, 4, 2)
	out.content_margin_left = margin_x
	out.content_margin_right = margin_x
	out.content_margin_top = margin_y
	out.content_margin_bottom = margin_y
	_art_styles[key] = out
	return out


static func skin_button(b: Button, role: String = "steel", mark: String = "", margin_x: int = 8, margin_y: int = 2) -> void:
	for st in BUTTON_STATES:
		var look: String = mark if mark != "" and st != "disabled" else st
		b.add_theme_stylebox_override(st, button_skin(role, look, margin_x, margin_y))
	var ink := DARK_INK if role == "strike" else Color("#fbf9f2")
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(name, ink)
	b.add_theme_color_override("font_disabled_color", Color("#8d8981"))


static func _button_set(t: Theme, type_name: String, base: String, role: String, font: Color) -> void:
	if base != "":
		t.set_type_variation(type_name, base)
	for st in BUTTON_STATES:
		t.set_stylebox(st, type_name, button_skin(role, st))
	t.set_color("font_color", type_name, font)
	t.set_color("font_hover_color", type_name, font)
	t.set_color("font_pressed_color", type_name, font)
	t.set_color("font_focus_color", type_name, font)
	t.set_color("font_disabled_color", type_name, Color("#8d8981"))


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
	t.set_color("font_color", "Label", Color("#fbf9f2"))

	# Botones: carbono, acción principal dorada, peligro y retorno.
	_button_set(t, "Button", "", "steel", Color.WHITE)
	_button_set(t, "PrimaryButton", "Button", "strike", DARK_INK)
	_button_set(t, "DangerButton", "Button", "danger", Color("#f2dfbc"))
	_button_set(t, "BackButton", "Button", "back", Color("#f5f3ee"))
	_button_set(t, "OptionButton", "", "steel", Color.WHITE)

	# Tarjetas
	t.set_stylebox("panel", "PanelContainer", _box(C_CARD, Color("#635c4e"), 4, 1, true))
	var popup := _box(C_CARD, Color("#82704b"), 4, 1, true)
	t.set_stylebox("panel", "PopupPanel", popup)

	# Search and text inputs match the rest of the carbon theme.
	t.set_stylebox("normal", "LineEdit", _box(Color("#111110"), Color("#635c4e"), 3, 1))
	t.set_stylebox("focus", "LineEdit", _box(Color("#111110"), C_YELLOW, 3, 2))
	t.set_color("font_color", "LineEdit", Color("#fbf9f2"))
	t.set_color("font_placeholder_color", "LineEdit", C_MUTED)

	# Deslizadores
	var track := _box(Color("#101010"), Color("#6b6354"), 2, 1)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", _box(Color("#d1a344"), Color("#ffdd85"), 2, 1))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Color("#e9bf60"), Color("#ffd370"), 2, 1))

	for state in ["normal", "highlight", "disabled"]:
		var art := load(ART_DIR + "slider_" + state + ".svg") as Texture2D
		if art != null:
			t.set_icon("grabber" if state == "normal" else "grabber_" + state, "HSlider", art)
	var progress_bg := _box(Color("#0c0c0c"), Color("#645a48"), 2, 1)
	var progress_fill := _box(Color("#d5aa49"), Color("#ffe0a0"), 2, 1)
	for style in [progress_bg, progress_fill]:
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		style.content_margin_left = 3
		style.content_margin_right = 3
	t.set_stylebox("background", "ProgressBar", progress_bg)
	t.set_stylebox("fill", "ProgressBar", progress_fill)

	# Barras de desplazamiento (anchas para dedo)
	for kind in ["VScrollBar", "HScrollBar"]:
		var sc := _box(Color("#101010"), Color("#3f3b34"), 2, 1)
		sc.content_margin_left = 8
		sc.content_margin_right = 8
		sc.content_margin_top = 8
		sc.content_margin_bottom = 8
		t.set_stylebox("scroll", kind, sc)
		t.set_stylebox("grabber", kind, _box(Color("#665d4b"), Color("#a99b7b"), 2, 1))
		t.set_stylebox("grabber_highlight", kind, _box(Color("#b59d64"), Color("#ffd370"), 2, 1))
		t.set_stylebox("grabber_pressed", kind, _box(C_YELLOW, Color(0, 0, 0, 0), 3, 0))
	return t


## Tarjeta oscura con barra de color arriba (como las de jugador).
static func card(accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(C_CARD, accent.darkened(0.26), 4, 1)
	sb.border_width_top = 5
	sb.content_margin_top = 14
	p.add_theme_stylebox_override("panel", sb)
	return p


## Título grande dorado.
static func title(text: String, size: int = 64) -> Label:
	return make_label(text, size, C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)


## Purpose-built glyphs are independent of text (preserves localization and input).
## The gold action uses dark ink; charcoal actions use luminous white.
static func action_icon(b: Button, action: String, on_gold: bool = false, compact: bool = false) -> void:
	if action == "":
		return
	var key := action + ("_dark" if on_gold else "_light")
	if not _action_icons.has(key):
		var path := ART_DIR + "icon_" + key + ".svg"
		if not ResourceLoader.exists(path):
			return
		_action_icons[key] = load(path) as Texture2D
	if b.icon != _action_icons[key]:
		b.icon = _action_icons[key]
	b.set_meta("clash_action", action)
	b.add_theme_constant_override("icon_max_width", 17 if compact else 24)
	b.add_theme_constant_override("h_separation", 5)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT


static func _text_action(value: String) -> String:
	var t := value.to_lower()
	if t.begins_with("jugar") or t.begins_with("pelear"):
		return "fight"
	if t.begins_with("catálogo"):
		return "catalog"
	if t.begins_with("importar carpeta"):
		return "folder"
	if t.begins_with("importar"):
		return "import"
	if t.begins_with("buscar"):
		return "search"
	if t.begins_with("descargar"):
		return "download"
	if t.begins_with("aplicar actualización") or t.begins_with("reiniciar") or t.begins_with("revancha"):
		return "update"
	if t.begins_with("eliminar") or t.contains("sí, eliminar"):
		return "delete"
	if t.begins_with("diagnóstico"):
		return "diagnostic"
	if t.begins_with("aprobar") or t.begins_with("aplicar"):
		return "check"
	if t.begins_with("salir"):
		return "exit"
	if t.begins_with("volver") or t.begins_with("cancelar"):
		return "back"
	if t.begins_with("pausar") or t == "☰  menú":
		return "pause"
	if t.begins_with("continuar"):
		return "play"
	if t.begins_with("configuración"):
		return "config"
	return ""


## Marca acciones con skins propias sin perder el tamaño compacto.
static func primary(b: Button) -> Button:
	b.theme_type_variation = "PrimaryButton"
	if b.has_meta("clash_compact"):
		skin_button(b, "strike")
	action_icon(b, str(b.get_meta("clash_action", "")), true, b.has_meta("clash_compact"))
	return b


static func danger(b: Button) -> Button:
	b.theme_type_variation = "DangerButton"
	if b.has_meta("clash_compact"):
		skin_button(b, "danger")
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
	action_icon(b, _text_action(text))
	return b


## Botón compacto para tablas densas (menos alto y letra más pequeña).
static func make_small_button(text: String, cb: Callable, min_size: Vector2 = Vector2(150, 32), font_size: int = 18) -> Button:
	var b := make_button(text, cb, min_size)
	b.add_theme_font_size_override("font_size", font_size)
	b.set_meta("clash_compact", true)
	skin_button(b)
	action_icon(b, str(b.get_meta("clash_action", "")), false, true)
	return b


static func make_label(text: String, font_size: int = 26, color: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## Original geometric Fight Clash emblem, reused without a layout dependency.
static func brand_mark(edge: int = 40) -> TextureRect:
	var mark := TextureRect.new()
	mark.texture = load(ART_DIR + "clash_crest.svg") as Texture2D
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(edge, edge)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark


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
