extends Node
## Actual menu entry, synthetic input events, full roster, mod pages/modal focus,
## remapping cancellation, and Android-Back ordering. Isolated test profile.
var checks := 0
var failures := 0
var main
const PAD := 3

func check(label: String, ok: bool) -> bool:
	checks += 1
	print("UI AUDIT ", label, ": ", ok)
	if not ok:
		failures += 1
	return ok

func frames(n: int = 3) -> void:
	for i in range(n):
		await get_tree().physics_frame
		await get_tree().process_frame

func pad(btn: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = PAD
		e.button_index = btn
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(1)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(1)

func await_screen(name: String) -> bool:
	for i in range(700):
		if main.current_name == name and not main._transitioning and is_instance_valid(main.current):
			await frames(3)
			return true
		await frames(1)
	return false

func find_button(root: Node, text: String, prefix: bool = false) -> Button:
	if root is Button and ((prefix and root.text.begins_with(text)) or (not prefix and root.text == text)):
		return root
	for child in root.get_children():
		var b := find_button(child, text, prefix)
		if b != null:
			return b
	return null

func graph_valid(root: Control) -> bool:
	var controls: Array[Control] = []
	UI._collect_focusable(root, controls)
	for c in controls:
		for prop in ["focus_neighbor_left","focus_neighbor_right","focus_neighbor_top","focus_neighbor_bottom","focus_next","focus_previous"]:
			var path: NodePath = c.get(prop)
			var target := c.get_node_or_null(path)
			if not is_instance_valid(target) or not (root.is_ancestor_of(target) or root == target):
				return false
	return not controls.is_empty()

func finish() -> void:
	print("UI AUDIT TOTAL %d FAILS %d" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

func _ready() -> void:
	Game.mode = "versus"
	Game.show_vs_intro = false
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if not await await_screen("select"):
		check("boot selection", false)
		finish()
		return
	check("actual boot into selection", main.startup_complete)
	var screen = main.current
	Controls.claim_pad(1, PAD)
	Controls.claim_pad(2, 7)
	Controls.device = {1:7, 2:PAD}
	Controls.rebuild()
	var old1: int = screen.idx[1]
	var old2: int = screen.idx[2]
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check("manual device assignment overrides old menu slot", screen.idx[1] == old1 and screen.idx[2] != old2)
	Controls.device = {1:Controls.DEVICE_AUTO, 2:Controls.DEVICE_AUTO}
	Controls.rebuild()
	# TV remote keys navigate J1 even without claiming a controller.
	var old: int = screen.idx[1]
	await key(KEY_RIGHT)
	check("TV remote direction works on J1", screen.idx[1] != old)
	await key(KEY_MENU)
	check("TV remote opens central menu", screen.cursor[1] == 0)
	for i in range(screen._menu_ids().find("mods")):
		await key(KEY_DOWN)
	check("remote reaches mod manager item", screen.items[screen.cursor[1]].id == "mods")
	await key(KEY_ENTER)
	if not check("remote opens mod manager", await await_screen("mods")):
		finish()
		return
	var mods = main.current
	check("entry preserves Importar button focus", get_viewport().gui_get_focus_owner() == mods.import_btn)
	check("initial focus graph complete", graph_valid(mods))
	check("no combat textures loaded by listing", CharDB._skin_cache.is_empty())
	# All catalog pages with an actual button event. Never decode combat sprites.
	var next := find_button(mods, "▶")
	var pages: int = mods._pages()
	var page_ok := true
	var graph_ok := true
	for i in range(pages):
		next.grab_focus()
		await pad(JOY_BUTTON_A)
		await frames()
		page_ok = page_ok and mods.page == posmod(i + 1, pages)
		graph_ok = graph_ok and graph_valid(mods)
	check("all %d pages reachable, wraps" % pages, page_ok)
	check("every dynamic page has valid focus links", graph_ok)
	check("all pages leave combat texture cache empty", CharDB._skin_cache.is_empty())
	if CharDB.get_character("ben10") != null:
		var normal := CharDB.diagnose("ben10")
		var progressive := await CharDB.diagnose_incremental("ben10", func(_message: String): return true)
		var a := normal.map(func(v): return JSON.stringify(v))
		var b := progressive.map(func(v): return JSON.stringify(v))
		a.sort()
		b.sort()
		check("all Ben 10 phase diagnostics exactly preserved", a == b and CharDB._skin_cache.is_empty())
	# Up from page control should reach actual list rather than a removed button.
	await pad(JOY_BUTTON_DPAD_UP)
	check("direction after page rebuild retains visible focus", is_instance_valid(get_viewport().gui_get_focus_owner()) and mods.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	var diag := find_button(mods.list_box, "DIAGNÓSTICO", true)
	diag.grab_focus()
	await pad(JOY_BUTTON_A)
	await frames()
	check("diagnostic opens with controller", is_instance_valid(mods._diag_box))
	if is_instance_valid(mods._diag_box):
		check("diagnostic focus trapped", graph_valid(mods._diag_box))
		await pad(JOY_BUTTON_DPAD_LEFT)
		check("diagnostic direction cannot reach underlying buttons", mods._diag_box.is_ancestor_of(get_viewport().gui_get_focus_owner()))
		main._schedule_ui_back(mods)
		await pad(JOY_BUTTON_B)
		await get_tree().create_timer(0.25, true).timeout
		check("B closes diagnostic only, paired Android Back ignored", main.current_name == "mods" and not is_instance_valid(mods._diag_box))
		check("diagnostic restores opener focus", get_viewport().gui_get_focus_owner() == diag)
	# Imported fixture in this isolated profile, never a real user's saved copy.
	var imported := CharDB.import_cha("res://samples/sombra.cha")
	check("isolated fixture available", imported.ok and CharDB.user_package_files().size() == 1)
	mods._rebuild()
	await frames()
	mods.delete_all_btn.grab_focus()
	await pad(JOY_BUTTON_A)
	await frames()
	check("confirmation opens with safe cancel selected", is_instance_valid(mods.confirm_box) and str(get_viewport().gui_get_focus_owner().name) == "CancelDelete")
	check("destructive confirmation traps all directions and tabs", graph_valid(mods.confirm_box))
	await pad(JOY_BUTTON_DPAD_DOWN)
	check("can reach confirm without leaving dialog", str(get_viewport().gui_get_focus_owner().name) == "ConfirmDelete")
	await pad(JOY_BUTTON_B)
	await frames()
	check("cancel preserves fixture and screen", CharDB.user_package_files().size() == 1 and mods.confirm_box == null and main.current_name == "mods")
	# Failed batch message is also a bounded modal.
	mods._batch_failed.assign(["archivo de prueba no compatible"])
	mods._show_batch_report()
	await frames()
	check("batch report has bounded focus", graph_valid(mods._batch_report))
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_B)
	await frames()
	check("batch report closes only its own layer", not is_instance_valid(mods._batch_report) and main.current_name == "mods")
	# Permission dialog's system Back cancels rather than leaving Mods.
	var prompt := PermissionPrompt.new()
	var canceled := [false]
	prompt.configure("Permisos", "Prueba", ["spawn","movement"], "", "Cancelar", "Aprobar")
	prompt.canceled.connect(func(): canceled[0] = true; prompt.queue_free())
	mods.add_child(prompt)
	await frames()
	mods.go_back()
	await frames()
	check("remote system Back cancels permissions", canceled[0] and main.current_name == "mods")

	main.show_screen("controls")
	if not check("controls screen opens", await await_screen("controls")):
		finish()
		return
	var cs = main.current
	check("controls graph valid", graph_valid(cs))
	var key_cell: Button = cs.cells["1_a1"].key
	key_cell.grab_focus()
	await pad(JOY_BUTTON_A)
	check("keyboard binding capture begins", cs.waiting != null and cs.waiting.kind == "key")
	var before = Controls.bindings[1].a1.key
	await pad(JOY_BUTTON_B)
	check("gamepad B cancels accidental keyboard remapping", cs.waiting == null and Controls.bindings[1].a1.key == before and main.current_name == "controls")
	main.show_screen("settings")
	if not check("settings opens", await await_screen("settings")):
		finish()
		return
	var settings = main.current
	check("settings graph valid", graph_valid(settings))
	var value: float = settings.music_value.value
	settings.music_value.grab_focus()
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check("settings slider responds", settings.music_value.value > value)
	settings._choose_import()
	await frames()
	check("AI import file picker visible", settings.file_dialog.visible)
	settings.go_back()
	await frames()
	check("Back closes file picker but stays in settings", not settings.file_dialog.visible and main.current_name == "settings" and get_viewport().gui_get_focus_owner() == settings.music_value)

	Game.mode = "ai_tournament"
	main.show_screen("select")
	if not check("tournament select opens", await await_screen("select")):
		finish()
		return
	screen = main.current
	await key(KEY_MENU)
	for i in range(screen._menu_ids().find("exclusions")):
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	check("remote opens tournament exclusions list", is_instance_valid(screen.exclusions_box))
	if is_instance_valid(screen.exclusions_box):
		check("all roster entries present", screen.exclusion_checks.size() == CharDB.ids().size())
		for i in range(screen.exclusion_checks.size() + 2):
			await key(KEY_DOWN)
		check("remote scroll reaches apply footer", get_viewport().gui_get_focus_owner() == screen.exclusion_apply)
		await key(KEY_BACK)
		check("remote cancels exclusions without changing preferences", screen.exclusions_box == null and Game.tournament_excluded_ids.is_empty())

	finish()
