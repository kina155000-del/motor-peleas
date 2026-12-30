extends Control
## Gestor de personajes y mods: lista lo instalado, importa paquetes .CHA,
## elimina los importados y muestra los paquetes con errores.

const PER_PAGE := 4

var list_box: VBoxContainer
var page := 0
var page_lbl: Label
var import_btn: Button
var folder_btn: Button
var delete_all_btn: Button
var status_lbl: Label
var confirm_box: Control = null
var _batch_active := false
var _batch_root := ""
var _batch_ok := 0
var _batch_failed: Array[String] = []
var _batch_confirm: PermissionPrompt
var _batch_report: Control
var _diag_box: Control
var _dialog_scroll: Control
var _modal_return_focus: Control
var _rewire_serial := 0


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))

	var margin := UI.make_screen_margin(18)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	outer.add_child(UI.make_label("PERSONAJES Y MODS", 48 if get_viewport_rect().size.x >= 760.0 else 30, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	# Una fila independiente de la navegación inferior evita desbordar
	# los botones de importación y paginación en teléfonos.
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	outer.add_child(status_row)
	status_lbl = UI.make_label("", 20, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(status_lbl)
	delete_all_btn = UI.danger(UI.make_button("Eliminar todos", _ask_delete_all, Vector2(180, 44)))
	delete_all_btn.add_theme_font_size_override("font_size", 18)
	delete_all_btn.tooltip_text = "Eliminar todas las copias importadas; conserva los personajes integrados"
	status_row.add_child(delete_all_btn)
	var repo_btn := UI.primary(UI.make_button("Catálogo en línea", func():
		if not _batch_active:
			RepoUpdates.return_screen = "mods"
			Game.goto("updates"), Vector2(190,44)))
	repo_btn.add_theme_font_size_override("font_size",18)
	status_row.add_child(repo_btn)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	outer.add_child(list_box)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	outer.add_child(bar)
	bar.add_child(UI.back_button(func(): go_back(), "◄ Volver", Vector2(220, 60)))
	var imp := UI.make_button("Importar .CHA / ZIP", func(): UI.pick_files(self, _import_many), Vector2(245, 60))
	bar.add_child(imp)
	import_btn = imp
	folder_btn = UI.make_button("Importar carpeta", func(): UI.pick_character_folder(self, _import_folder), Vector2(230, 60))
	bar.add_child(folder_btn)
	bar.add_child(UI.make_button("◀", func(): _turn(-1), Vector2(80, 60)))
	page_lbl = UI.make_label("", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	bar.add_child(page_lbl)
	bar.add_child(UI.make_button("▶", func(): _turn(1), Vector2(80, 60)))
	imp.grab_focus()
	_rebuild()


func go_back() -> void:
	for child in get_children():
		if child is FileDialog and child.visible:
			child.hide()
			child.canceled.emit()
			_refocus()
			return
		if child is PermissionPrompt and not child._finished:
			child._finish(false)
			return
	if is_instance_valid(_diag_box):
		_close_diagnostic()
		return
	if is_instance_valid(_batch_report):
		_close_batch_report()
		return
	if _batch_active:
		return
	if confirm_box != null:
		_close_confirm()
		return
	Game.goto(Game.submenu_parent)


func _unhandled_input(event: InputEvent) -> void:
	var esc: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_BACK or event.physical_keycode == KEY_BACK)
	var b: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if esc or b:
		get_viewport().set_input_as_handled()
		Controls.note_ui_cancel(event)
		go_back()


# Report scrolling and modal cancellation are handled before GUI directional
# focus can escape to "Importar" or a delete button behind the overlay.
func _input(event: InputEvent) -> void:
	if not (is_instance_valid(_diag_box) or is_instance_valid(_batch_report) or is_instance_valid(confirm_box)):
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		Controls.note_ui_cancel(event)
		go_back()
		return
	if is_instance_valid(_dialog_scroll):
		var direction := -1 if event.is_action_pressed("ui_up") else (1 if event.is_action_pressed("ui_down") else 0)
		if direction != 0:
			get_viewport().set_input_as_handled()
			if _dialog_scroll is ScrollContainer:
				_dialog_scroll.scroll_vertical += direction * 90
			elif _dialog_scroll is TextEdit:
				_dialog_scroll.scroll_vertical += direction * 3.0


func _say(text: String, col: Color = Color("#aab3d6")) -> void:
	status_lbl.text = text
	status_lbl.add_theme_color_override("font_color", col)


func _pages() -> int:
	return maxi(1, ceili(float((CharDB.ids().size() + _map_ids().size())) / PER_PAGE))


func _turn(d: int) -> void:
	if _batch_active:
		return
	page = posmod(page + d, _pages())
	_rebuild()


func _rebuild() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	var ids := CharDB.menu_ids()
	_refresh_delete_all()
	page = clampi(page, 0, _pages() - 1)
	page_lbl.text = "%d / %d" % [page + 1, _pages()]
	var maps := _map_ids()
	for id in (maps + ids).slice(page * PER_PAGE, (page + 1) * PER_PAGE):
		list_box.add_child(_map_row(StageDB.get_stage(id)) if maps.has(id) else _row(CharDB.get_character(id)))
	var errors: Array = CharDB.load_errors
	if errors.size() > 0:
		var l := UI.make_label("%d paquete(s) con errores: %s" % [errors.size(), str(errors[0])], 16, Color("#ff9a5a"))
		l.clip_text = true
		list_box.add_child(l)
	if status_lbl.text == "":
		_say("%d personajes instalados%s · los integrados no se pueden eliminar" % [ids.size(), "" if maps.is_empty() else " · mapas: %d" % maps.size()])
	_queue_focus_graph()


## Mapas instalados desde .CHA; comparten lista y paginación con los personajes.
func _map_ids() -> Array:
	return StageDB.ids().filter(func(id): return str(id).begins_with(MapPacks.PREFIX))


func _map_row(stage: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var preview := StagePreview.new()
	preview.custom_minimum_size = Vector2(128, 72)
	content.add_child(preview)
	preview.show_stage(stage)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(text)
	text.add_child(UI.make_label(str(stage.name), 24))
	text.add_child(UI.make_label("%s · mapa importado" % stage.owner, 16, Color("#8a93b8")))
	var del := UI.make_button("ELIMINAR MAPA", func(): _ask_delete_map(stage), Vector2(150, 44))
	content.add_child(del)
	return panel


func _ask_delete_map(stage: Dictionary) -> void:
	if _batch_active:
		return
	_open_delete_confirmation("¿ELIMINAR EL MAPA %s?" % stage.name,
		"Se borrará el mapa importado. Podrás volver a instalarlo cuando quieras.",
		func():
			_close_confirm()
			if MapPacks.remove(stage.id):
				_say("Eliminado: %s" % stage.name, Color("#46d17a"))
			else:
				_say("No se pudo eliminar %s" % stage.name, Color("#ff5a5a"))
			_rebuild())


func _queue_focus_graph() -> void:
	_rewire_serial += 1
	var serial := _rewire_serial
	await get_tree().process_frame
	if serial != _rewire_serial or not is_inside_tree() or _has_modal():
		return
	UI.wire_focus_navigation(self)
	var focus := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focus) or not is_ancestor_of(focus) or not focus.is_visible_in_tree() or (focus is BaseButton and focus.disabled):
		_refocus()


func _has_modal() -> bool:
	return is_instance_valid(_diag_box) or is_instance_valid(_batch_report) or is_instance_valid(confirm_box) or is_instance_valid(_batch_confirm)


func _capture_modal_focus() -> void:
	_modal_return_focus = get_viewport().gui_get_focus_owner()


func _restore_modal_focus() -> void:
	if is_instance_valid(_modal_return_focus) and _modal_return_focus.is_inside_tree() and is_ancestor_of(_modal_return_focus) and _modal_return_focus.is_visible_in_tree() and not (_modal_return_focus is BaseButton and _modal_return_focus.disabled):
		_modal_return_focus.grab_focus()
	else:
		_refocus()
	_modal_return_focus = null
	_queue_focus_graph()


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
	var kind := "integrado" if ch.source == "builtin" else ("incluido en edición completa" if ch.source == "bundled" else "mod importado")
	var stg: String = "" if ch.get("stage_defs", []).is_empty() else " · %d escenario(s)" % ch.stage_defs.size()
	var meta := UI.make_label("%s · v%s · %s · API %s · HP %d%s" % [ch.author, ch.version, kind, str(ch.get("api_version", "1")), int(ch.health), stg], 14 if narrow else 16, Color("#8a93b8"))
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(meta)
	var diag := CharDB.diagnose(ch.id, "", false, true)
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
	if _batch_active or _has_modal():
		return
	_capture_modal_focus()
	var shade := ColorRect.new()
	_diag_box = shade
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
	vb.add_child(UI.make_label("Diagnóstico · %s" % ch.name, 28, UI.C_YELLOW))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_dialog_scroll = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var loading := UI.make_label("Preparando diagnóstico…", 18, UI.C_MUTED)
	list.add_child(loading)
	var close := UI.make_button("CERRAR", _close_diagnostic, Vector2(0, 46))
	vb.add_child(close)
	UI.wire_focus_navigation(shade)
	close.grab_focus()
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(shade) or _diag_box != shade:
		return
	var report := await CharDB.diagnose_incremental(ch.id, func(message: String) -> bool:
		if not is_instance_valid(shade) or _diag_box != shade:
			return false
		loading.text = message
		return true)
	if not is_instance_valid(shade) or _diag_box != shade:
		return
	loading.queue_free()
	var colors := {"error": Color("#ff6b78"), "warn": Color("#ffd166"), "info": Color("#a9b6d5")}
	var tags := {"error": "ERROR", "warn": "AVISO", "info": "INFO"}
	for d in report:
		var l := UI.make_label("%s · %s" % [tags[d.level], d.text], 16, colors[d.level])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(l)


func _close_diagnostic() -> void:
	if not is_instance_valid(_diag_box):
		return
	_diag_box.hide()
	_diag_box.queue_free()
	_diag_box = null
	_dialog_scroll = null
	_restore_modal_focus()


func _import(path: String) -> void:
	ModImport.begin(self, path, _on_import_done)


func _import_folder(path: String) -> void:
	if _batch_active:
		return
	_batch_root = path.simplify_path().trim_suffix("/")
	_set_batch_active(true)
	_batch_failed.clear()
	_batch_ok = 0
	_say("Buscando personajes en la carpeta y sus subcarpetas…")
	await get_tree().process_frame
	var scan := CharDB.scan_character_folder(path)
	for folder in scan.unreadable:
		_batch_failed.append("%s: no se pudo leer la carpeta" % _batch_label(folder))
	if scan.truncated:
		_batch_failed.append("Se alcanzó el límite de seguridad de la búsqueda.")
	if scan.paths.is_empty():
		_set_batch_active(false)
		_say("No se encontraron archivos .CHA o ZIP accesibles." + (" Si deberían aparecer, habilita el acceso a archivos en Ajustes de Android." if OS.get_name() == "Android" else ""), Color("#ffd166"))
		if not _batch_failed.is_empty():
			_show_batch_report()
		_refocus()
		return
	await _inspect_batch(scan.paths)


func _import_many(paths: PackedStringArray) -> void:
	if _batch_active:
		return
	_batch_root = ""
	_batch_failed.clear()
	_batch_ok = 0
	if paths.is_empty():
		_say("No se seleccionaron archivos.", Color("#ffd166"))
		return
	if paths.size() == 1:
		_import(paths[0])
		return
	_set_batch_active(true)
	await _inspect_batch(paths)


func _set_batch_active(active: bool) -> void:
	_batch_active = active
	if is_instance_valid(import_btn):
		import_btn.disabled = active
	if is_instance_valid(folder_btn):
		folder_btn.disabled = active
	_refresh_delete_all()


func _batch_label(path: String) -> String:
	if _batch_root != "" and path.begins_with(_batch_root + "/"):
		return path.trim_prefix(_batch_root + "/")
	return path.get_file() if path.get_file() != "" else path


## Inspecciona todos los paquetes primero y conserva solo una versión de cada ID.
## La confirmación conjunta recoge exactamente los permisos solicitados por los válidos.
func _inspect_batch(paths: PackedStringArray) -> void:
	var by_id := {}
	var seen_paths := {}
	var current := 0
	for path in paths:
		current += 1
		if path.is_empty() or seen_paths.has(path):
			continue
		seen_paths[path] = true
		_say("Comprobando %d/%d · %s" % [current, paths.size(), path.get_file()])
		await get_tree().process_frame
		var preview := CharDB.inspect_cha(path)
		if not preview.ok:
			_batch_failed.append("%s: archivo no compatible" % _batch_label(path))
			continue
		var ch: Dictionary = preview.character
		var id: String = ch.id
		var version: String = ch.version
		var existing = CharDB.get_character(id)
		if existing != null and str(existing.version).naturalnocasecmp_to(version) > 0:
			_batch_failed.append("%s: versión anterior a la instalada" % _batch_label(path))
			continue
		var entry := {"path": path, "id": id, "version": version, "permissions": ch.permissions.duplicate()}
		if by_id.has(id):
			var other: Dictionary = by_id[id]
			if str(other.version).naturalnocasecmp_to(version) >= 0:
				_batch_failed.append("%s: personaje duplicado" % _batch_label(path))
				continue
			_batch_failed.append("%s: personaje duplicado (se eligió versión más reciente)" % _batch_label(other.path))
		by_id[id] = entry
	var entries: Array = by_id.values()
	var all_permissions: Array[String] = []
	var permission_count := 0
	for entry in entries:
		if not entry.permissions.is_empty():
			permission_count += 1
			for permission in entry.permissions:
				if not all_permissions.has(permission):
					all_permissions.append(permission)
	if permission_count == 0:
		await _install_batch(entries, true)
		return
	var dialog := PermissionPrompt.new()
	_batch_confirm = dialog
	all_permissions.sort()
	dialog.configure("Permisos de los personajes",
		"%d de %d personajes compatibles solicitan permisos. Puedes aprobarlos juntos u omitir los que los piden." % [permission_count, entries.size()],
		all_permissions, "", "Omitir permisos", "Permitir e instalar")
	dialog.confirmed.connect(func():
		_batch_confirm = null
		dialog.queue_free()
		_install_batch.call_deferred(entries, true))
	dialog.canceled.connect(func():
		_batch_confirm = null
		dialog.queue_free()
		_install_batch.call_deferred(entries, false))
	add_child(dialog)


func _install_batch(entries: Array, allow_permissions: bool) -> void:
	var current := 0
	for entry in entries:
		current += 1
		var path: String = entry.path
		if not allow_permissions and not entry.permissions.is_empty():
			_batch_failed.append("%s: permisos no autorizados" % _batch_label(path))
			continue
		_say("Importando %d/%d · %s" % [current, entries.size(), path.get_file()])
		await get_tree().process_frame
		var result := CharDB.import_cha(path, true, false, entry.id, entry.permissions, entry.version)
		if result.ok:
			_batch_ok += 1
		else:
			_batch_failed.append("%s: archivo no compatible" % _batch_label(path))
	# Evita reconstruir el catálogo y todas las texturas por cada archivo del lote.
	if _batch_ok > 0:
		CharDB.reload()
	_set_batch_active(false)
	var summary := "Importación terminada: %d instalados · %d omitidos." % [_batch_ok, _batch_failed.size()]
	_say(summary, Color("#46d17a") if _batch_failed.is_empty() else Color("#ffd166"))
	_rebuild()
	if not _batch_failed.is_empty():
		_show_batch_report()
	else:
		_refocus()


func _show_batch_report() -> void:
	if is_instance_valid(_batch_report):
		_batch_report.hide()
		_batch_report.queue_free()
	_capture_modal_focus()
	var shade := ColorRect.new()
	_batch_report = shade
	shade.color = Color(0, 0, 0, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	var size := get_viewport_rect().size
	panel.custom_minimum_size = Vector2(minf(820, size.x - 32), minf(510, size.y - 32))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)
	vb.add_child(UI.make_label("Resultado de importación", 28, UI.C_YELLOW))
	vb.add_child(UI.make_label("%d instalados · %d omitidos" % [_batch_ok, _batch_failed.size()], 21, Color.WHITE))
	var results := TextEdit.new()
	results.editable = false
	results.focus_mode = Control.FOCUS_NONE
	_dialog_scroll = results
	results.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	results.text = "
".join(_batch_failed)
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(results)
	var close := UI.make_button("CERRAR", _close_batch_report, Vector2(0, 50))
	vb.add_child(close)
	UI.wire_focus_navigation(shade)
	close.grab_focus()


func _close_batch_report() -> void:
	if not is_instance_valid(_batch_report):
		return
	_batch_report.hide()
	_batch_report.queue_free()
	_batch_report = null
	_dialog_scroll = null
	_restore_modal_focus()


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


func _refresh_delete_all() -> void:
	if not is_instance_valid(delete_all_btn):
		return
	var count := CharDB.user_package_files().size()
	delete_all_btn.disabled = _batch_active or count == 0
	delete_all_btn.text = "Eliminar todos (%d)" % count


func _ask_delete_all() -> void:
	if _batch_active or is_instance_valid(_batch_report) or confirm_box != null:
		return
	var snapshot := CharDB.user_package_files()
	if snapshot.is_empty():
		_refresh_delete_all()
		return
	_open_delete_confirmation(
		"¿ELIMINAR LOS %d PAQUETES IMPORTADOS?" % snapshot.size(),
		"Esto borrará solo las copias .CHA instaladas en Fight Clash. Los personajes integrados, los archivos originales y el entrenamiento de IA se conservan.",
		func(): _delete_all(snapshot))


func _delete_all(snapshot: PackedStringArray) -> void:
	_close_confirm()
	var result := CharDB.remove_user_packages(snapshot)
	page = 0
	if result.failed.is_empty():
		_say("Eliminados: %d paquetes importados." % result.removed, Color("#46d17a"))
	else:
		_say("Eliminados: %d · no se pudieron eliminar: %d." % [result.removed, result.failed.size()], Color("#ff9a5a"))
	_rebuild()


func _ask_delete(ch: Dictionary) -> void:
	if _batch_active:
		return
	_open_delete_confirmation("¿ELIMINAR A %s?" % ch.name,
		"Se borrará el paquete importado. Podrás volver a instalarlo cuando quieras.",
		func(): _delete(ch))


func _open_delete_confirmation(title_text: String, detail_text: String, action: Callable) -> void:
	_close_confirm()
	_capture_modal_focus()
	confirm_box = Control.new()
	confirm_box.mouse_filter = Control.MOUSE_FILTER_STOP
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
	var title := UI.make_label(title_text, 25, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title)
	var detail := UI.make_label(detail_text, 15, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(detail)
	var no := UI.make_button("NO, CONSERVAR", func(): _close_confirm(), Vector2(0, 48))
	no.name = "CancelDelete"
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(no)
	var yes := UI.danger(UI.make_button("SÍ, ELIMINAR", action, Vector2(0, 48)))
	yes.name = "ConfirmDelete"
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(yes)
	add_child(confirm_box)
	# Two safe, deterministic choices even before layout is calculated.
	for b in [no, yes]:
		var other: Button = yes if b == no else no
		for property in ["focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom", "focus_next", "focus_previous"]:
			b.set(property, b.get_path_to(other))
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
		confirm_box.hide()
		confirm_box.queue_free()
		confirm_box = null
		_restore_modal_focus()


## Sin un botón enfocado el mando no puede moverse: vuelve a "Importar".
func _refocus() -> void:
	if import_btn != null and import_btn.is_inside_tree():
		import_btn.grab_focus.call_deferred()
