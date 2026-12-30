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

func direction_event(button: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await frames(1)


func direction_axis(value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = JOY_AXIS_LEFT_X
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await frames(1)


func selector_order(screen: Control) -> void:
	var old_stage := Game.stage_id
	var old_rounds := Game.rounds_to_win
	var old_time := Game.unlimited_time
	var old_colors: Dictionary = screen.color_sel.duplicate()
	var old_idx: Dictionary = screen.idx.duplicate()
	var original := StageDB.ids()
	var unique := {}
	for id in original:
		unique[id] = true
	var arena := StageDB.get_stage("arena").duplicate(true)
	StageDB._register("arena", arena, "duplicate")
	StageDB._register("random", arena, "reserved")
	var deduplicated := StageDB.ids() == original
	StageDB.rebuild()
	check("stage order stable, duplicate IDs and Aleatorio sentinel are unique", deduplicated and unique.size() == original.size() and not original.has("random") and StageDB.ids() == original)
	check("nine new map IDs in stable selector", ["azoteas_neon","coliseo_dorado","dojo_cerezos","dunas_coloso","fondo_abisal","glaciar_roto","islas_cielo","torre_reloj","tren_expreso"].all(func(id): return StageDB.ids().has(id)))
	var maps: Array = screen._stage_options()
	Game.stage_id = "arena"
	var pos := maps.find(Game.stage_id)
	var good := true
	for i in range(maps.size()):
		var before := Game.stage_id
		screen._change_item("stage", 1)
		good = good and Game.stage_id == maps[posmod(pos + i + 1, maps.size())] and (screen.stage_preview.stage.is_empty() if Game.stage_id == "random" else screen.stage_preview.stage.id == Game.stage_id)
		screen._change_item("stage", -1)
		good = good and Game.stage_id == before
		screen._change_item("stage", 1)
	check("all maps cycle right then left to exact previous, wraps", good and Game.stage_id == "arena")
	good = true
	for i in range(maps.size()):
		var before := Game.stage_id
		screen._change_item("stage", -1)
		good = good and Game.stage_id == maps[posmod(pos - i - 1, maps.size())]
		screen._change_item("stage", 1)
		good = good and Game.stage_id == before
		screen._change_item("stage", -1)
	check("all maps cycle left then right to exact previous, wraps", good and Game.stage_id == "arena")
	Game.stage_id = "random"
	screen._refresh()
	check("Aleatorio explicit, no misleading selected map preview", screen.stage_preview.stage.is_empty() and screen._stage_name() == "ALEATORIO" and StageDB.ids().has(StageDB.resolve("random", 123).id))
	Game.stage_id = "arena"
	screen._refresh()
	# Actual independent controls wired to previous/next; emitting pressed
	# verifies their signal bindings without depending on a physical pointer.
	var item: Dictionary = screen.items[screen._menu_ids().find("stage")]
	item.prev.pressed.emit()
	var previous := str(maps[posmod(pos - 1, maps.size())])
	var clicked_back := Game.stage_id == previous
	item.next.pressed.emit()
	check("distinct arrow button signal bindings go opposite directions", clicked_back and Game.stage_id == "arena" and item.prev != item.next and item.prev.is_visible_in_tree() and item.next.is_visible_in_tree())
	screen.cursor[1] = screen._menu_ids().find("stage")
	await key(KEY_RIGHT)
	var stepped: bool = Game.stage_id == maps[posmod(pos + 1, maps.size())]
	await key(KEY_LEFT)
	check("remote arrow right then left exact map", stepped and Game.stage_id == "arena")
	Controls.claim_pad(1, PAD)
	await direction_event(JOY_BUTTON_DPAD_RIGHT, true)
	await direction_event(JOY_BUTTON_DPAD_RIGHT, true)
	await direction_axis(1.0)
	var single: bool = Game.stage_id == maps[posmod(pos + 1, maps.size())]
	await direction_event(JOY_BUTTON_DPAD_RIGHT, false)
	await direction_axis(0.0)
	await pad(JOY_BUTTON_DPAD_LEFT)
	check("duplicate D-pad+axis and repeated press coalesce; reverse restores map", single and Game.stage_id == "arena" and not screen._held.has(PAD))
	var modes: Array = screen.MODES
	good = true
	for i in range(modes.size()):
		var before := Game.mode
		screen._change_item("mode", 1)
		good = good and Game.mode == modes[posmod(i + 1,modes.size())]
		screen._change_item("mode", -1)
		good = good and Game.mode == before
		screen._change_item("mode", 1)
	check("all modes have a reversible fixed order including tournament", good and Game.mode == "versus")
	var cfg = load("res://scripts/config_screen.gd").new()
	add_child(cfg)
	Game.rounds_to_win = 1
	good = true
	for i in range(4):
		var before := Game.rounds_to_win
		cfg.change_rounds(-1)
		good = good and Game.rounds_to_win == posmod(before - 2,4)+1
		cfg.change_rounds(1)
		good = good and Game.rounds_to_win == before
		cfg.change_rounds(-1)
	check("rounds and wrap reversible", good and Game.rounds_to_win == 1)
	Game.unlimited_time = true
	cfg.toggle_time()
	good = not Game.unlimited_time
	cfg.toggle_time()
	check("time selector reversible", good and Game.unlimited_time)
	var events_before := Game.random_events
	cfg.events_btn.pressed.emit()
	check("random events button toggles and locks sub-options", Game.random_events != events_before and cfg.frequency_btn.disabled == not Game.random_events)
	cfg.events_btn.pressed.emit()
	remove_child(cfg)
	cfg.queue_free()
	Game.submenu_parent = "select"
	var ids: Array = screen._ids()
	good = true
	for p in [1, 2]:
		for i in range(ids.size() + 1):
			var before: int = screen.idx[p]
			screen._move(p, 1)
			good = good and screen.idx[p] == posmod(before + 1, ids.size() + 1)
			screen._move(p, -1)
			good = good and screen.idx[p] == before
			screen._move(p, 1)
	check("fighter lists both sides cycle in fixed reversible order", good and screen.idx == old_idx)
	var multi_skin := ids.filter(func(id): return CharDB.get_character(id).skins.size() > 1)
	if not multi_skin.is_empty():
		screen.idx[1] = ids.find(multi_skin[0])
		screen.skin_i[1] = 0
		var n: int = screen._skins_of(1).size()
		screen._next_skin(1, -1)
		good = screen.skin_i[1] == n-1
		screen._next_skin(1, 1)
		check("skin wraps and reverses", good and screen.skin_i[1] == 0)
	var multi_phase := ids.filter(func(id): return CharDB.get_character(id).get("phases",{}).size() > 0)
	if not multi_phase.is_empty():
		screen.idx[1] = ids.find(multi_phase[0])
		screen.phase_sel[1] = "base"
		var phases: Array = screen._phase_ids(CharDB.get_character(multi_phase[0]))
		screen._next_phase(1, -1)
		good = screen.phase_sel[1] == phases.back()
		screen._next_phase(1, 1)
		check("phase wraps and reverses", good and screen.phase_sel[1] == "base")
	var color_ids := ids.filter(func(id): return CharDB.get_character(id).customizable_color)
	if not color_ids.is_empty():
		screen.idx[1] = ids.find(color_ids[0])
		screen.color_sel[1] = "#123456"
		screen._next_color(1, 1)
		good = screen.color_sel[1] != "#123456"
		screen._next_color(1, -1)
		check("custom color remains part of reversible palette", good and screen.color_sel[1] == "#123456")
	Game.stage_id = old_stage
	Game.rounds_to_win = old_rounds
	Game.unlimited_time = old_time
	screen.idx = old_idx
	screen.color_sel = old_colors
	screen.skin_i = {1:0, 2:0}
	screen.phase_sel = {1:"base",2:"base"}
	screen.cursor = {1:-1,2:-1}
	screen._apply_mode()
	screen._build_menu()
	screen._refresh()


func clash_theme_audit(screen: Control) -> void:
	var all_loaded := true
	var state_textures := {}
	for role in ["steel", "strike", "danger", "back"]:
		for state in UI.BUTTON_STATES:
			var skin: StyleBox = UI.button_skin(role, state)
			if not skin is StyleBoxTexture:
				all_loaded = false
				continue
			var texture: Texture2D = skin.texture
			all_loaded = all_loaded and texture != null and texture.get_size() == Vector2(128, 48)
			if texture != null:
				state_textures[texture.resource_path] = true
	check("all twenty original button role/state assets load", all_loaded and state_textures.size() == 20)
	var compact := UI.make_small_button("Test", func(): pass, Vector2(0,28), 12)
	add_child(compact)
	var skin: StyleBox = compact.get_theme_stylebox("normal")
	check("compact button preserves padding and cached art", skin is StyleBoxTexture and skin.content_margin_top == 2 and skin == UI.button_skin("steel","normal",8,2))
	UI.primary(compact)
	check("compact primary actually uses its action skin", compact.get_theme_stylebox("normal") == UI.button_skin("strike","normal",8,2))
	UI.danger(compact)
	check("compact danger uses distinct skin", compact.get_theme_stylebox("normal") == UI.button_skin("danger","normal",8,2))
	var icon_button := UI.make_small_button("JUGAR", func(): pass, Vector2(0,32), 12)
	add_child(icon_button)
	var light: Texture2D = icon_button.icon
	UI.primary(icon_button)
	check("unique action icon changes ink on gold primary", light != null and icon_button.icon != null and light != icon_button.icon and icon_button.get_theme_color("font_color") == UI.DARK_INK)
	icon_button.queue_free()
	compact.queue_free()
	var p1: StyleBox = UI.button_skin("steel","p1",5,2)
	var p2: StyleBox = UI.button_skin("steel","p2",5,2)
	var dual: StyleBox = UI.button_skin("steel","dual",5,2)
	check("distinct red, blue and dual gamepad focus assets", p1 is StyleBoxTexture and p2 is StyleBoxTexture and dual is StyleBoxTexture and p1 != p2 and p1 != dual and p2 != dual)
	var fight: Button = screen.items[0].button
	check("selector primary action has actual gold strike asset and dark text", fight.get_theme_stylebox("normal") == UI.button_skin("strike","normal",10,2) and fight.get_theme_color("font_color") == UI.DARK_INK and fight.icon != null)
	var menu_icons := {}
	for item in screen.items:
		if item.button.icon != null:
			menu_icons[item.button.icon.resource_path] = true
	check("key combat menu buttons use different purpose-built icons", menu_icons.size() >= 6)
	check("static background and crest assets packaged", ResourceLoader.exists(UI.ART_DIR + "menu_backdrop.svg") and ResourceLoader.exists(UI.ART_DIR + "clash_crest.svg"))
	check("slider uses distinct normal/focus asset", Game.ui_theme.has_icon("grabber","HSlider") and Game.ui_theme.has_icon("grabber_highlight","HSlider") and Game.ui_theme.get_icon("grabber","HSlider") != Game.ui_theme.get_icon("grabber_highlight","HSlider"))


func roster_layout(screen: Control) -> void:
	var ids: Array = screen._ids()
	var original_idx: Dictionary = screen.idx.duplicate()
	var original_colors: Dictionary = screen.color_sel.duplicate()
	var original_skin: Dictionary = screen.skin_i.duplicate()
	var original_phase: Dictionary = screen.phase_sel.duplicate()
	var original_random: Dictionary = Game.random_fighter.duplicate()
	var original_game := [Game.p1_id, Game.p2_id, Game.p1_skin, Game.p2_skin, Game.p1_phase, Game.p2_phase, Game.p1_color, Game.p2_color]
	await frames(3)
	check("one roster tile per character plus random", screen.roster_tiles.size() == ids.size() + 1 and screen.roster_tiles.back().button.tooltip_text == "Personaje al azar")
	var roster_rect: Rect2 = screen.roster_scroll.get_global_rect()
	var square := true
	var large := true
	for item in screen.roster_tiles:
		var tile: Button = item.button
		var portrait: PortraitView = tile.get_child(0).get_child(0)
		square = square and is_equal_approx(tile.size.x, tile.size.y) and tile.size.x >= 66.0
		large = large and portrait.size.x >= 59.0 and portrait.size.y >= 59.0
	check("every roster cell is an exact square, with full-size portrait", square and large)
	check("roster has clean six-pixel gaps", screen.roster_grid.get_theme_constant("h_separation") >= 6 and screen.roster_grid.get_theme_constant("v_separation") >= 6)
	check("grid stays within horizontal viewport", screen.roster_grid.size.x <= roster_rect.size.x)
	var menu_rect: Rect2 = screen.items_box.get_global_rect()
	var head1: Rect2 = screen.views[1].head.get_global_rect()
	var head2: Rect2 = screen.views[2].head.get_global_rect()
	check("both player cards below roster, menu on right", head1.position.y >= roster_rect.end.y and head2.position.y >= roster_rect.end.y and head2.position.x > head1.position.x and menu_rect.position.x >= roster_rect.end.x)
	if ids.size() <= 30 and screen.get_viewport_rect().size == Vector2(1280, 720) and OS.get_name() != "Android":
		check("current roster fits without scrolling at 720p", screen.roster_grid.size.y <= screen.roster_scroll.size.y)
	check("bounded player card and options layout", screen.views[1].ready_btn.get_global_rect().end.y <= screen.get_viewport_rect().end.y and screen.views[2].ready_btn.get_global_rect().end.y <= screen.get_viewport_rect().end.y)
	screen._select_index(1, 0)
	screen._select_index(2, 1)
	if ids.size() >= screen.roster_grid.columns:
		screen._card_command(1, "down")
		check("vertical grid navigation preserves column", screen.idx[1] == screen.roster_grid.columns and screen.idx[2] == 1)
		screen._card_command(1, "up")
		check("vertical grid navigation reverses exactly", screen.idx[1] == 0 and screen.idx[2] == 1)
	screen.views[2].head.pressed.emit()
	screen.roster_tiles[0].button.pressed.emit()
	check("touch selects only active J2 and both markers coexist", screen.idx[1] == 0 and screen.idx[2] == 0 and screen.roster_tiles[0].badge.text == "J1 J2")
	screen.roster_tiles.back().button.pressed.emit()
	check("random selection is distinct from a fighter", screen.idx[2] == ids.size() and screen.views[2].name.text == "AL AZAR" and screen.views[2].phase.disabled and screen.views[2].skin.disabled and screen.views[2].color.disabled)
	screen._store_selection()
	check("settings remember random without creating an invalid fighter", Game.random_fighter[2] and ids.has(Game.p2_id))
	var picks := {}
	for i in range(32):
		screen._store_selection(true)
		picks[Game.p2_id] = true
	check("random resolves only to actual roster, base skin and phase", picks.size() > 1 and picks.keys().all(func(id): return ids.has(id)) and Game.p2_phase == "base" and Game.p2_skin == CharDB.get_character(Game.p2_id).skins[0].id and Game.p2_color == "")
	screen._card_command(2, "right")
	check("right from random wraps to first, left returns random", screen.idx[2] == 0)
	screen._card_command(2, "left")
	check("left from first reaches random", screen.idx[2] == ids.size())
	screen._select_index(1, ids.find("palito"))
	screen._command(1, "options")
	check("quick options shortcut reaches the skin from any tile", screen.row[1] == 1)
	screen._card_command(1, "back")
	check("options Back returns to same fighter", screen.row[1] == 0 and screen.idx[1] == ids.find("palito"))
	# Thumbnails must not use the combat sprite cache or retain large mod portraits.
	var thumbnails := true
	for item in screen.roster_tiles:
		var portrait: PortraitView = item.button.get_child(0).get_child(0)
		if portrait.texture != null:
			thumbnails = thumbnails and maxi(portrait.texture.get_width(), portrait.texture.get_height()) <= 160
	check("grid thumbnails bounded and no battle sprite loads", thumbnails and CharDB._skin_cache.is_empty())
	screen.idx = original_idx
	screen.color_sel = original_colors
	screen.skin_i = original_skin
	screen.phase_sel = original_phase
	Game.random_fighter = original_random
	Game.p1_id = original_game[0]
	Game.p2_id = original_game[1]
	Game.p1_skin = original_game[2]
	Game.p2_skin = original_game[3]
	Game.p1_phase = original_game[4]
	Game.p2_phase = original_game[5]
	Game.p1_color = original_game[6]
	Game.p2_color = original_game[7]
	screen.touch_player = 1
	screen.row = {1:0,2:0}
	screen._refresh()


func finish() -> void:
	print("UI AUDIT TOTAL %d FAILS %d" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

func _ready() -> void:
	Game.mode = "versus"
	Game.show_vs_intro = false
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if not main.startup_complete:
		main._begin_catalog()
	if not await await_screen("select"):
		check("boot selection", false)
		finish()
		return
	check("actual boot into selection", main.startup_complete)
	var screen = main.current
	await clash_theme_audit(screen)
	await roster_layout(screen)
	await selector_order(screen)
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
	for i in range(screen._menu_ids().find("config")):
		await key(KEY_DOWN)
	check("remote reaches configuration item", screen.items[screen.cursor[1]].id == "config")
	await key(KEY_ENTER)
	if not check("remote opens configuration", await await_screen("config")):
		finish()
		return
	check("configuration graph valid", graph_valid(main.current))
	var event_icons := {}
	for kind in main.current.event_btns:
		var event_button: Button = main.current.event_btns[kind]
		if event_button.icon != null:
			event_icons[event_button.icon.resource_path] = true
	check("each arena event has its own dedicated icon", event_icons.size() == StageEvents.KINDS.size())
	main.current.mods_btn.grab_focus()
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
	# Menú de mando: elegir qué hace un botón y cancelar con B.
	cs.pad_cells[JOY_BUTTON_Y].btn.grab_focus()
	await pad(JOY_BUTTON_A)
	check("button function picker opens", cs.choosing == JOY_BUTTON_Y and cs.picker.visible and graph_valid(cs.picker))
	await pad(JOY_BUTTON_B)
	check("gamepad B closes picker without changes", cs.choosing == null and main.current_name == "controls" and Controls.bindings[1].a2.joy == JOY_BUTTON_Y)
	cs.pad_cells[JOY_BUTTON_Y].btn.grab_focus()
	await pad(JOY_BUTTON_A)
	cs.picker_btns["a3"].grab_focus()
	await pad(JOY_BUTTON_A)
	check("choosing a function swaps buttons", Controls.bindings[1].a3.joy == JOY_BUTTON_Y and Controls.bindings[1].a2.joy == JOY_BUTTON_B)
	cs._choose("lt")
	cs._assign("dash")
	check("trigger function can be chosen", Controls.triggers[1].lt == "dash" and InputMap.action_get_events("p1_dash").any(func(e): return e is InputEventJoypadMotion and e.axis == JOY_AXIS_TRIGGER_LEFT))
	Controls.load_cfg()
	check("trigger choice is saved", Controls.triggers[1].lt == "dash")
	cs._reset(1)
	check("restore brings default functions back", Controls.triggers[1].lt == "shield" and Controls.bindings[1].a2.joy == JOY_BUTTON_Y)
	cs.show_view("key")
	await frames()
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
	settings.export_btn.grab_focus()
	settings._choose_import()
	await frames()
	check("AI import file picker visible", settings.file_dialog.visible)
	settings.go_back()
	await frames()
	check("Back closes file picker but stays in settings", not settings.file_dialog.visible and main.current_name == "settings" and get_viewport().gui_get_focus_owner() == settings.export_btn)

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
