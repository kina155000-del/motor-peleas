extends Node
## Exercise the actual startup scene with the TV profile forced on desktop.
var checks := 0
var fails := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	print("TV STARTUP ", label, ": ", ok)
	if not ok:
		fails += 1

func _ready() -> void:
	check("TV profile enabled", Game.deferred_startup())
	check("standard Android, Lite, Android TV and Fire TV defer startup", Game.needs_deferred_startup("Android", []) and Game.needs_deferred_startup("Android", ["mobile_lite"]) and Game.needs_deferred_startup("Android", ["android_tv"]) and Game.needs_deferred_startup("Android", ["android_tv","fire_tv"]))
	check("complete desktop profiles defer startup; ordinary desktop/Web unchanged", Game.needs_deferred_startup("Windows", ["bundled_roster"]) and Game.needs_deferred_startup("Linux", ["bundled_roster"]) and not Game.needs_deferred_startup("Linux", []) and not Game.needs_deferred_startup("Windows", []) and not Game.needs_deferred_startup("Web", []))
	check("autoload has deferred catalog", CharDB.ids().is_empty())
	check("autoload has deferred AI", not AITraining.startup_ready and AITraining.imported_memories.is_empty())
	var started := Time.get_ticks_msec()
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	check("real navigation before character or IA I/O", is_instance_valid(main._boot_overlay) and main._boot_start_btn.has_focus() and CharDB.ids().is_empty())
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		print("TV STARTUP graphical_first_draw_ms ", Time.get_ticks_msec())
	for i in range(6):
		await get_tree().process_frame
	print("TV STARTUP first_menu_ms ", main._boot_open_msec, " elapsed_ms ", Time.get_ticks_msec() - started)
	check("no automatic archive/index/portrait opens after first frames", not main.startup_complete and CharDB.ids().is_empty() and CharDB.bundled_validation_count == 0 and CharDB.bundled_asset_open_count == 0 and CharDB._portrait_cache.is_empty() and not AITraining.startup_ready)
	# Confirm controller/D-pad reaches and activates the real Play button.
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	check("remote center activates loading exactly once", main._boot_started and is_instance_valid(main._boot_overlay))
	started = Time.get_ticks_msec()
	while not main.startup_complete and Time.get_ticks_msec() - started < 120000:
		await get_tree().process_frame
	print("TV STARTUP catalog_ms ", Time.get_ticks_msec() - started)
	check("real selection reached", main.startup_complete and main.current_name == "select" and is_instance_valid(main.current))
	check("builtin exists", CharDB.get_character("palito") != null)
	check("no eager base portrait textures", CharDB.characters.values().all(func(ch): return ch.portrait == null))
	check("AI remains completely deferred in selection", not AITraining.startup_ready and AITraining.imported_memories.is_empty())
	check("bundled indexes never opened full archives during catalog load", CharDB.bundled_validation_count == 0 and CharDB.bundled_asset_open_count == 0)
	var preview_ids: Array = CharDB.ids().filter(func(id): return CharDB.get_character(id).source == "bundled" and CharDB.get_character(id).portrait_path != "")
	if preview_ids.size() > 1:
		# Quick two successive choices before the one-archive-per-frame queue starts.
		main.current.idx[1] = CharDB.menu_ids().find(preview_ids[0])
		main.current._refresh()
		main.current.idx[1] = CharDB.menu_ids().find(preview_ids[1])
		main.current._refresh()
		var portrait_view = main.current.views[1].portrait
		var portrait_deadline := Time.get_ticks_msec() + 5000
		while (portrait_view.texture == null or not CharDB._portrait_jobs.is_empty()) and Time.get_ticks_msec() < portrait_deadline:
			await get_tree().process_frame
		check("deferred preview renders the latest selection, not stale request", portrait_view.texture != null and portrait_view.texture == CharDB.get_portrait(preview_ids[1], main.current._skins_of(1)[main.current.skin_i[1]].id))
		# Versus cards and some library rows are configured while hidden or
		# detached. A discarded request must be retried on first visibility.
		var old_ch: Dictionary = CharDB.get_character(preview_ids[0])
		await _check_portrait_lifecycle(old_ch)
	# Navigate immediately to controls, without waiting for AI or portraits.
	main.current._open_controls()
	var limit := Time.get_ticks_msec() + 5000
	while (main.current_name != "controls" or main._transitioning) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	check("controls usable without AI", main.current_name == "controls" and not AITraining.startup_ready)
	main.show_screen("select")
	limit = Time.get_ticks_msec() + 5000
	while (main.current_name != "select" or main._transitioning) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	check("return to character selection without AI", main.current_name == "select" and not AITraining.startup_ready)
	# AI is only loaded on first real request for settings/fight.
	started = Time.get_ticks_msec()
	main.show_screen("settings")
	limit = Time.get_ticks_msec() + 120000
	while (main.current_name != "settings" or main._transitioning) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	print("TV STARTUP ai_ms ", Time.get_ticks_msec() - started)
	check("AI initialized before AI settings", main.current_name == "settings" and AITraining.startup_ready and AITraining.observations > 0 and AITraining.neural_samples > 0)
	var checkpoints := AITraining.get_child_count()
	await main.ensure_ai_ready()
	check("repeat AI gate does not reimport or duplicate checkpoint timers", AITraining.get_child_count() == checkpoints)
	var seeds: Array[String] = []
	for root in AITraining.SEED_PATHS:
		AITraining._collect_seed_paths(root, seeds)
	check("all original IA blocks preserved", seeds.all(func(path): return AITraining.imported_memories.has(FileAccess.get_sha256(path))))
	# Arcano ahora usa render procedural: Filo conserva hojas reales.
	var retained := CharDB.get_skin_res("filo")
	for id in CharDB.ids().slice(1, 7):
		CharDB.get_skin_res(id)
	check("skin cache bounded without discarding active references", CharDB._skin_cache.size() <= CharDB.TV_SKIN_CACHE_LIMIT and retained.get("has_sprites", false))
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(CharDB.BUNDLED_MANIFEST)) if FileAccess.file_exists(CharDB.BUNDLED_MANIFEST) and (OS.has_feature("bundled_roster") or OS.get_environment("FIGHTCLASH_BUNDLE_TEST") == "1") else {}
	var bundled: Array = manifest.get("characters", [])
	if not bundled.is_empty():
		check("all archives use seekable internal suffix", bundled.all(func(row): return CharDB.bundled_archive_path(row.id).ends_with(".cha.jet")))
		var zip_rows: Array = bundled.filter(func(row): return str(row.file).get_extension().to_lower() == "zip")
		check("all source .zip wrappers preserve exact accepted archive bytes", zip_rows.all(func(row): return FileAccess.get_sha256(CharDB.bundled_archive_path(row.id)) == str(row.sha256)))
		check("no packaged characters lost", bundled.all(func(row): return CharDB.get_character(row.id) != null and CharDB.get_character(row.id).source == "bundled"))
		var parity := true
		var portraits := true
		for row in bundled:
			var path := CharDB.bundled_archive_path(str(row.id))
			var from_index := CharDB._read_bundled_index(row, path)
			var original := CharDB.load_cha_file(path, "bundled")
			if original.ok:
				original.character.portrait = null
			if from_index.is_empty() or not original.ok or original.character != from_index.character:
				print("TV STARTUP index discrepancy ", row.id)
				parity = false
			var ch = CharDB.get_character(row.id)
			if ch != null:
				for skin in ch.skins:
					if str(skin.get("portrait", "")) != "" or ch.portrait_path != "":
						var actual := CharDB.get_portrait(row.id, str(skin.id))
						if actual == null:
							print("TV STARTUP missing portrait ", row.id, "/", skin.id)
							portraits = false
		check("every index equals full validation, including all abilities", parity)
		var legacy_dir := "user://legacy_startup_test"
		DirAccess.make_dir_recursive_absolute(legacy_dir)
		var first_id := str(bundled[0].id)
		var legacy_cha := legacy_dir.path_join(first_id + ".cha")
		var legacy_fci := legacy_dir.path_join(first_id + ".fci")
		DirAccess.copy_absolute(CharDB.bundled_archive_path(first_id), legacy_cha)
		DirAccess.copy_absolute(CharDB.BUNDLED_DIR.path_join(first_id + ".fci"), legacy_fci)
		check("legacy .cha index and archive still supported", CharDB._read_bundled_index(bundled[0], legacy_cha).get("ok", false) and CharDB.load_cha_file(legacy_cha, "bundled", true).ok)
		DirAccess.remove_absolute(legacy_cha)
		DirAccess.remove_absolute(legacy_fci)
		var bad_row: Dictionary = bundled[0].duplicate()
		bad_row.startup_index_sha256 = "0".repeat(64)
		check("bad index rejected for standard ZIP fallback", CharDB._read_bundled_index(bad_row, CharDB.bundled_archive_path(str(bad_row.id))).is_empty())
		check("original portraits remain available", portraits)
		check("portrait cache bounded", CharDB._portrait_cache.size() <= CharDB.TV_PORTRAIT_CACHE_LIMIT)
		var first := str(bundled[0].id)
		var r := CharDB.import_cha(CharDB.bundled_archive_path(first))
		check("personal override remains supported", r.ok and CharDB.get_character(first).source == "user")
		if r.ok and str(r.character.get("portrait_path", "")) != "":
			await _check_portrait_lifecycle(CharDB.get_character(first))
		check("removing personal override restores bundle", CharDB.remove_user(first) and CharDB.get_character(first).source == "bundled")
	print("TV STARTUP TOTAL %d FAILS %d" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)


func _check_portrait_lifecycle(ch: Dictionary) -> void:
	var holder := Control.new()
	add_child(holder)
	holder.hide()
	var view := PortraitView.new()
	view.set_character(ch, str(ch.skins[0].id))
	holder.add_child(view)
	for i in range(4):
		await get_tree().process_frame
	check("hidden card postpones portrait decode", view.texture == null)
	holder.show()
	for i in range(4):
		await get_tree().process_frame
	check("previously hidden card loads original portrait", view.texture != null and view.texture == CharDB.get_portrait(ch.id, str(ch.skins[0].id)))
	# Hide during a request, change selection, then show without set_character.
	CharDB.clear_cache()
	view.set_character(ch, str(ch.skins[-1].id))
	holder.hide()
	for i in range(4):
		await get_tree().process_frame
	holder.show()
	for i in range(4):
		await get_tree().process_frame
	check("hidden pending request resumes with latest skin", view.texture != null and view.texture == CharDB.get_portrait(ch.id, str(ch.skins[-1].id)))
	var image := Image.create(80, 160, false, Image.FORMAT_RGBA8)
	var rect := PortraitView.fitted_rect(ImageTexture.create_from_image(image), Rect2(0, 0, 100, 100))
	check("legacy rectangular portrait preserves aspect ratio", rect == Rect2(25, 0, 50, 100))
	holder.queue_free()
