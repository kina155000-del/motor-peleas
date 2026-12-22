extends Control
## Gestor de personajes y mods: lista lo instalado, importa paquetes .CHA,
## elimina los importados y muestra los paquetes con errores.

var list_box: VBoxContainer
var status_lbl: Label
var confirm_box: Control = null


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))

	var margin := UI.make_screen_margin(18)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	outer.add_child(UI.make_label("PERSONAJES Y MODS", 40 if get_viewport_rect().size.x >= 760.0 else 28, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	status_lbl = UI.make_label("", 20, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(list_box)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 24)
	outer.add_child(bar)
	bar.add_child(UI.back_button(func(): go_back(), "◄ Volver", Vector2(220, 60)))
	var imp := UI.make_button("Importar .CHA", func(): UI.pick_file(self, _import), Vector2(260, 60))
	bar.add_child(imp)
	imp.grab_focus()
	_rebuild()


func go_back() -> void:
	if confirm_box != null:
		_close_confirm()
		return
	Game.goto("menu")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		go_back()


func _say(text: String, col: Color = Color("#aab3d6")) -> void:
	status_lbl.text = text
	status_lbl.add_theme_color_override("font_color", col)


func _rebuild() -> void:
	for c in list_box.get_children():
		c.queue_free()
	var ids := CharDB.ids()
	for id in ids:
		list_box.add_child(_row(CharDB.get_character(id)))
	if CharDB.load_errors.size() > 0:
		list_box.add_child(UI.make_label("Paquetes con errores (no se pueden usar)", 22, Color("#ff9a5a")))
		for e in CharDB.load_errors:
			var l := UI.make_label("• " + str(e), 18, Color("#ffb88a"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.custom_minimum_size = Vector2(120, 0)
			list_box.add_child(l)
	if status_lbl.text == "":
		_say("%d personajes instalados · los integrados no se pueden eliminar" % ids.size())


func _row(ch: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	panel.add_child(hb)

	var pv := PortraitView.new()
	pv.custom_minimum_size = Vector2(84, 84)
	pv.set_character(ch)
	hb.add_child(pv)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	vb.add_child(UI.make_label(ch.name, 28))
	var kind := "integrado" if ch.source == "builtin" else "mod importado"
	var stg: String = "" if ch.get("stage_defs", []).is_empty() else " · %d escenario(s)" % ch.stage_defs.size()
	var meta := UI.make_label("%s · v%s · %s · API %s · HP %d%s" % [ch.author, ch.version, kind, str(ch.get("api_version", "1")), int(ch.health), stg], 17, Color("#8a93b8"))
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(meta)

	if ch.source == "user":
		var del := UI.make_button("Eliminar", func(): _ask_delete(ch), Vector2(170, 56))
		del.focus_mode = Control.FOCUS_NONE
		hb.add_child(del)
	return panel


# ---------------------------------------------------------------- acciones

func _import(path: String) -> void:
	ModImport.begin(self, path, _on_import_done)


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


func _ask_delete(ch: Dictionary) -> void:
	_close_confirm()
	confirm_box = Control.new()
	confirm_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_box.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_box.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)
	vb.add_child(UI.make_label("¿Eliminar a %s?" % ch.name, 40, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UI.make_label("Se borra el paquete importado. Podrás volver a importarlo.", 20, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER))
	var no := UI.make_button("No, conservar", func(): _close_confirm(), Vector2(400, 66))
	vb.add_child(no)
	vb.add_child(UI.make_button("Sí, eliminar", func(): _delete(ch), Vector2(400, 66)))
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
