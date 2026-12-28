extends Control
## Controller-first individual or batch installation with explicit consent.
const PER_PAGE := 4
var rows: VBoxContainer
var status: Label
var paging: Label
var check_btn: Button
var cancel_btn: Button
var bulk_btn: Button
var prev_btn: Button
var next_btn: Button
var back_btn: Button
var bar: ProgressBar
var page := 0
var prompt: PermissionPrompt
var _serial := 0

func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))
	var margin := UI.make_screen_margin(18)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	box.add_child(UI.make_label("CATÁLOGO DE PERSONAJES", 36, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	var subtitle := UI.make_label("Repositorio oficial · instala solo los que tú elijas", 18, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(subtitle)
	status = UI.make_label("", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	bar = ProgressBar.new()
	bar.custom_minimum_size.y = 18
	bar.max_value = 1.0
	bar.show_percentage = false
	box.add_child(bar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 8)
	box.add_child(nav)
	prev_btn = UI.make_button("◀", func(): _turn(-1), Vector2(60,48))
	next_btn = UI.make_button("▶", func(): _turn(1), Vector2(60,48))
	paging = UI.make_label("", 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	nav.add_child(prev_btn)
	nav.add_child(paging)
	nav.add_child(next_btn)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	back_btn = UI.back_button(go_back, "Volver", Vector2(0,52))
	check_btn = UI.primary(UI.make_button("Buscar novedades", RepoUpdates.start_check, Vector2(0,52)))
	bulk_btn = UI.primary(UI.make_button("Descargar todos", _confirm_batch, Vector2(0,52)))
	cancel_btn = UI.make_button("Cancelar operación", RepoUpdates.cancel, Vector2(0,52))
	for b in [back_btn, bulk_btn, check_btn, cancel_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		actions.add_child(b)
	RepoUpdates.changed.connect(_refresh)
	_refresh()
	if RepoUpdates.state == "idle" and RepoUpdates.detail.is_empty():
		RepoUpdates.start_check()
	else:
		RepoUpdates.refresh_local()

func _process(_dt: float) -> void:
	bar.value = RepoUpdates.batch_progress() if RepoUpdates.batch_active else RepoUpdates.progress
	if RepoUpdates.state == "downloading":
		status.text = "%s  %d%%" % [RepoUpdates.detail, roundi(RepoUpdates.progress * 100.0)]

func _turn(amount: int) -> void:
	page = clampi(page + amount, 0, _pages()-1)
	_refresh()

func _pages() -> int:
	return maxi(1, ceili(float(RepoUpdates.available.size()) / PER_PAGE))

func _refresh() -> void:
	if not is_instance_valid(rows):
		return
	var busy := RepoUpdates.batch_active or RepoUpdates.state not in ["idle", "error"]
	status.text = RepoUpdates.detail if not RepoUpdates.detail.is_empty() else "Pulsa Buscar novedades."
	bar.visible = RepoUpdates.batch_active or RepoUpdates.state in ["downloading","verifying","installing"]
	check_btn.disabled = busy
	bulk_btn.disabled = busy or RepoUpdates.available.is_empty()
	bulk_btn.visible = not busy
	bulk_btn.text = "Descargar todos (%d)" % RepoUpdates.available.size()
	bulk_btn.tooltip_text = "Instala los pendientes del catálogo oficial, omitiendo los que ya tienes."
	status.tooltip_text = "\n".join(RepoUpdates.batch_failed)
	cancel_btn.text = "Detener lote" if RepoUpdates.batch_active else "Cancelar operación"
	cancel_btn.visible = busy and (RepoUpdates.batch_active or RepoUpdates.state != "installing")
	cancel_btn.disabled = RepoUpdates.batch_active and RepoUpdates._batch_stop_requested
	back_btn.disabled = RepoUpdates.state == "installing"
	page = clampi(page,0,_pages()-1)
	paging.text = "%d / %d" % [page+1,_pages()]
	prev_btn.disabled = busy or page == 0
	next_btn.disabled = busy or page >= _pages()-1
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()
	for r in RepoUpdates.available.slice(page*PER_PAGE,(page+1)*PER_PAGE):
		var panel := PanelContainer.new()
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation",12)
		panel.add_child(line)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(info)
		var title := UI.make_label(r.name, 24, Color.WHITE)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)
		var kind := "Nuevo" if r.kind == "new" else ("Copia personal diferente" if r.kind == "personal" else ("Actualización" if r.kind == "update" else "Revisión"))
		var version: String = ("v%s → " % r.local_version if not r.local_version.is_empty() else "") + "v" + r.version
		var desc := UI.make_label("%s · %s · %.1f MB" % [kind,version,float(r.size)/1048576.0], 16, UI.C_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc)
		var install_btn := UI.make_button("Revisar e instalar", RepoUpdates.download.bind(r), Vector2(190,54))
		install_btn.add_theme_font_size_override("font_size", 17)
		install_btn.disabled = busy
		line.add_child(install_btn)
		rows.add_child(panel)
	if RepoUpdates.state == "ready_install" and not is_instance_valid(prompt):
		_confirm()
	elif not is_instance_valid(prompt):
		_rewire()

func _rewire() -> void:
	_serial += 1
	var serial := _serial
	await get_tree().process_frame
	if not is_inside_tree() or serial != _serial or is_instance_valid(prompt):
		return
	UI.wire_focus_navigation(self)
	var focus := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focus) or not is_ancestor_of(focus) or not focus.is_visible_in_tree() or (focus is BaseButton and focus.disabled):
		(cancel_btn if cancel_btn.visible and not cancel_btn.disabled else check_btn if not check_btn.disabled else back_btn).grab_focus()

func _confirm_batch() -> void:
	if is_instance_valid(prompt) or RepoUpdates.batch_active or RepoUpdates.state not in ["idle", "error"] or RepoUpdates.available.is_empty():
		return
	var snapshot := RepoUpdates.available.duplicate(true)
	var permissions := CharDB.PERMISSIONS.keys()
	permissions.sort()
	var bytes := 0
	for row in snapshot:
		bytes += int(row.size)
	prompt = PermissionPrompt.new()
	prompt.configure("¿Descargar todos?", "Descargar e instalar %d personajes pendientes (%.1f MB) del catálogo oficial, uno por uno.\nAutorizarás los permisos de combate de la lista para este lote. Las copias personales se revisarán por separado. Puedes detenerlo en cualquier momento." % [snapshot.size(), float(bytes)/1048576.0],
		permissions, "", "Cancelar", "Permitir y descargar")
	prompt.canceled.connect(func():
		_close_prompt()
		bulk_btn.grab_focus()
		_rewire())
	prompt.confirmed.connect(func():
		_close_prompt()
		RepoUpdates.start_batch(snapshot, permissions)
		_rewire())
	add_child(prompt)

func _confirm() -> void:
	var row := RepoUpdates.pending
	var ch: Dictionary = row.character
	var note := "%s · versión %s · SHA-256 verificado" % [row.name,row.version]
	if row.kind == "personal":
		note += "\nReemplazará tu copia personal, incluidos audios/ajustes. Se guardará un respaldo o se conservará el original con su otro nombre."
	elif row.kind != "new":
		note += "\nLa copia incluida seguirá intacta; se instalará una copia personal más reciente."
	var warning := "" if row.warnings.is_empty() else str(row.warnings[0])
	prompt = PermissionPrompt.new()
	prompt.configure("Confirmar instalación",note,ch.permissions,warning,"Omitir personaje" if RepoUpdates.batch_active else "Cancelar","Permitir e instalar")
	prompt.canceled.connect(func():
		_close_prompt()
		if RepoUpdates.batch_active:
			RepoUpdates.skip_batch_personal()
		else:
			RepoUpdates.cancel())
	prompt.confirmed.connect(func():
		_close_prompt()
		RepoUpdates.install(ch.permissions))
	add_child(prompt)

func _close_prompt() -> void:
	if is_instance_valid(prompt):
		remove_child(prompt)
		prompt.queue_free()
	prompt = null

func go_back() -> void:
	if is_instance_valid(prompt):
		prompt._finish(false)
		return
	if RepoUpdates.state == "installing":
		if RepoUpdates.batch_active:
			RepoUpdates.cancel()
		return
	if RepoUpdates.state != "idle" and RepoUpdates.state != "error":
		RepoUpdates.cancel()
		return
	Game.goto(RepoUpdates.return_screen)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		Controls.note_ui_cancel(event)
		go_back()
