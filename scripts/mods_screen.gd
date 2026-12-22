extends Control
## Gestor de personajes y mods: lista lo instalado, importa paquetes .CHA,
## elimina los importados y muestra los paquetes con errores.

const PER_PAGE := 4

var list_box: VBoxContainer
var page := 0
var page_lbl: Label
var import_btn: Button
var status_lbl: Label
var confirm_box: Control = null
var _batch_paths: Array[String] = []
var _batch_ok := 0
var _batch_failed: Array[String] = []


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))

	var margin := UI.make_screen_margin(18)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	outer.add_child(UI.make_label("PERSONAJES Y MODS", 48 if get_viewport_rect().size.x >= 760.0 else 30, UI.C_RED, HORIZONTAL_ALIGNMENT_CENTER))
	status_lbl = UI.make_label("", 20, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status_lbl)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	outer.add_child(list_box)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 24)
	outer.add_child(bar)
	bar.add_child(UI.back_button(func(): go_back(), "◄ Volver", Vector2(220, 60)))
	var imp := UI.make_button("Importar .CHA (varios)", func(): UI.pick_files(self, _import_many), Vector2(290, 60))
	bar.add_child(imp)
	import_btn = imp
	bar.add_child(UI.make_button("◀", func(): _turn(-1), Vector2(80, 60)))
	page_lbl = UI.make_label("", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	bar.add_child(page_lbl)
	bar.add_child(UI.make_button("▶", func(): _turn(1), Vector2(80, 60)))
	imp.grab_focus()
	_rebuild()


func go_back() -> void:
	if confirm_box != null:
		_close_confirm()
		return
	Game.goto("menu")


func _unhandled_input(event: InputEvent) -> void:
	var esc: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	var b: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if esc or b:
		go_back()


func _say(text: String, col: Color = Color("#aab3d6")) -> void:
	status_lbl.text = text
	status_lbl.add_theme_color_override("font_color", col)


func _pages() -> int:
	return maxi(1, ceili(float(CharDB.ids().size()) / PER_PAGE))


func _turn(d: int) -> void:
	page = posmod(page + d, _pages())
	_rebuild()


func _rebuild() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	var ids := CharDB.ids()
	page = clampi(page, 0, _pages() - 1)
	page_lbl.text = "%d / %d" % [page + 1, _pages()]
	for id in ids.slice(page * PER_PAGE, (page + 1) * PER_PAGE):
		list_box.add_child(_row(CharDB.get_character(id)))
	var errors: Array = CharDB.load_errors
	if errors.size() > 0:
		var l := UI.make_label("%d paquete(s) con errores: %s" % [errors.size(), str(errors[0])], 16, Color("#ff9a5a"))
		l.clip_text = true
		list_box.add_child(l)
	if status_lbl.text == "":
		_say("%d personajes instalados · los integrados no se pueden eliminar" % ids.size())


func _row(ch: Dictionary) -> Control:
	var narrow := get_viewport_rect().size.x < 620.0
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var content: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var identity := HBoxContainer.new()
	identity.add_theme_constant_override("separation", 12)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(identity)
	var pv := PortraitView.new()
	pv.custom_minimum_size = Vector2(72, 72)
	pv.set_character(ch)
	identity.add_child(pv)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(vb)
	vb.add_child(UI.make_label(ch.name, 22 if narrow else 26))
	var kind := "integrado" if ch.source == "builtin" else "mod importado"
	var stg: String = "" if ch.get("stage_defs", []).is_empty() else " · %d escenario(s)" % ch.stage_defs.size()
	var meta := UI.make_label("%s · v%s · %s · API %s · HP %d%s" % [ch.author, ch.version, kind, str(ch.get("api_version", "1")), int(ch.health), stg], 14 if narrow else 16, Color("#8a93b8"))
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(meta)
	var diag := CharDB.diagnose(ch.id)
	var n_err := 0
	var n_warn := 0
	for d in diag:
		if d.level == "error":
			n_err += 1
		elif d.level == "warn":
			n_warn += 1
	var diag_text := "DIAGNÓSTICO" if n_err + n_warn == 0 else "DIAGNÓSTICO (%d)" % (n_err + n_warn)
	var dbtn := UI.make_button(diag_text, func(): _show_diag(ch), Vector2(0 if narrow else 190, 44))
	dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_END
	if n_err > 0:
		UI.danger(dbtn)
	content.add_child(dbtn)
	if ch.source == "user":
		var del := UI.make_button("ELIMINAR PAQUETE", func(): _ask_delete(ch), Vector2(0 if narrow else 150, 44))
		del.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_END
		content.add_child(del)
	return panel


# ---------------------------------------------------------------- acciones

func _show_diag(ch: Dictionary) -> void:
	var report := CharDB.diagnose(ch.id)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	var vw := get_viewport_rect().size
	panel.custom_minimum_size = Vector2(minf(820.0, vw.x - 40.0), minf(520.0, vw.y - 40.0))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)
	vb.add_child(UI.make_label("Diagnóstico · %s" % ch.name, 28, UI.C_RED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var colors := {"error": Color("#ff6b78"), "warn": Color("#ffd166"), "info": Color("#a9b6d5")}
	var tags := {"error": "ERROR", "warn": "AVISO", "info": "INFO"}
	for d in report:
		var l := UI.make_label("%s · %s" % [tags[d.level], d.text], 16, colors[d.level])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(l)
	var close := UI.make_button("CERRAR", func(): shade.queue_free(), Vector2(0, 46))
	vb.add_child(close)
	close.grab_focus()


func _import(path: String) -> void:
	ModImport.begin(self, path, _on_import_done)


func _import_many(paths: PackedStringArray) -> void:
	_batch_paths.clear()
	for path in paths:
		if not path.is_empty() and not _batch_paths.has(path):
			_batch_paths.append(path)
	_batch_ok = 0
	_batch_failed.clear()
	if _batch_paths.is_empty():
		_say("No se seleccionaron archivos.", Color("#ffd166"))
		return
	_say("Preparando %d paquetes…" % _batch_paths.size())
	_import_next_batch()


func _import_next_batch() -> void:
	if _batch_paths.is_empty():
		var summary := "Importación terminada: %d instalados, %d con error." % [_batch_ok, _batch_failed.size()]
		if not _batch_failed.is_empty():
			summary += " " + " | ".join(_batch_failed.slice(0, 3))
		_say(summary, Color("#46d17a") if _batch_failed.is_empty() else Color("#ffd166"))
		_rebuild()
		_refocus()
		return
	var path: String = _batch_paths.pop_front()
	_say("Importando %s… (%d restantes)" % [path.get_file(), _batch_paths.size()])
	ModImport.begin(self, path, _on_batch_import_done)


func _on_batch_import_done(r: Dictionary) -> void:
	if r.get("cancel", false):
		_batch_failed.append("cancelado")
	elif r.get("ok", false):
		_batch_ok += 1
	else:
		_batch_failed.append("%s: %s" % [str(r.get("character", {}).get("name", "paquete")), str(r.get("error", "error desconocido"))])
	_rebuild()
	_import_next_batch()


func _on_import_done(r: Dictionary) -> void:
	if r.get("cancel", false):
		_say("Importación cancelada", Color("#ffd166"))
	elif r.ok:
		var extra := ""
		if r.warnings.size() > 0:
			extra = "  (aviso: %s)" % r.warnings[0]
		_say("Importado: %s%s" % [r.character.name, extra], Color("#46d17a"))
	else:
		_say("Error: %s" % r.error, Color("#ff5a5a"))
	_rebuild()
	_refocus()


func _ask_delete(ch: Dictionary) -> void:
	_close_confirm()
	confirm_box = Control.new()
	confirm_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.76)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_box.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_box.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(520.0, get_viewport_rect().size.x - 32.0)
	center.add_child(panel)
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	mc.add_child(vb)
	var title := UI.make_label("¿ELIMINAR A %s?" % ch.name, 25, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title)
	var detail := UI.make_label("Se borrará el paquete importado. Podrás volver a instalarlo cuando quieras.", 15, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(detail)
	var no := UI.make_button("NO, CONSERVAR", func(): _close_confirm(), Vector2(0, 48))
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(no)
	var yes := UI.make_button("SÍ, ELIMINAR", func(): _delete(ch), Vector2(0, 48))
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(yes)
	add_child(confirm_box)
	no.grab_focus()


func _delete(ch: Dictionary) -> void:
	_close_confirm()
	if CharDB.remove_user(ch.id):
		_say("Eliminado: %s" % ch.name, Color("#46d17a"))
	else:
		_say("No se pudo eliminar %s" % ch.name, Color("#ff5a5a"))
	_rebuild()


func _close_confirm() -> void:
	if confirm_box != null:
		confirm_box.queue_free()
		confirm_box = null
		_refocus()


## Sin un botón enfocado el mando no puede moverse: vuelve a "Importar".
func _refocus() -> void:
	if import_btn != null and import_btn.is_inside_tree():
		import_btn.grab_focus.call_deferred()
