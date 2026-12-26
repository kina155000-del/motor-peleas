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
	check("autoload has deferred catalog", CharDB.ids().is_empty())
	var started := Time.get_ticks_msec()
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	check("progress UI before catalog", is_instance_valid(main._boot_overlay) and CharDB.ids().is_empty())
	await get_tree().process_frame
	check("progress remains before work", not main.startup_complete)
	while not main.startup_complete and Time.get_ticks_msec() - started < 120000:
		await get_tree().process_frame
	print("TV STARTUP elapsed_ms ", Time.get_ticks_msec() - started)
	check("real menu reached", main.startup_complete and main.current_name == "select" and is_instance_valid(main.current))
	check("builtin exists", CharDB.get_character("palito") != null)
	check("no eager base portrait textures", CharDB.characters.values().all(func(ch): return ch.portrait == null))
	check("AI initialized before menu", AITraining.observations > 0 and AITraining.neural_samples > 0)
	var seeds: Array[String] = []
	for root in AITraining.SEED_PATHS:
		AITraining._collect_seed_paths(root, seeds)
	check("all original IA blocks preserved", seeds.all(func(path): return AITraining.imported_memories.has(FileAccess.get_sha256(path))))
	var retained := CharDB.get_skin_res("arcano")
	for id in CharDB.ids().slice(1, 7):
		CharDB.get_skin_res(id)
	check("skin cache bounded without discarding active references", CharDB._skin_cache.size() <= CharDB.TV_SKIN_CACHE_LIMIT and retained.get("has_sprites", false))
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(CharDB.BUNDLED_MANIFEST)) if FileAccess.file_exists(CharDB.BUNDLED_MANIFEST) and (OS.has_feature("bundled_roster") or OS.get_environment("FIGHTCLASH_BUNDLE_TEST") == "1") else {}
	var bundled: Array = manifest.get("characters", [])
	if not bundled.is_empty():
		check("no packaged characters lost", bundled.all(func(row): return CharDB.get_character(row.id) != null and CharDB.get_character(row.id).source == "bundled"))
		var parity := true
		var portraits := true
		for row in bundled:
			var path := CharDB.BUNDLED_DIR.path_join(str(row.id) + ".cha")
			var from_index := CharDB._read_bundled_index(row, path)
			var original := CharDB.load_cha_file(path, "bundled")
			if original.ok:
				original.character.portrait = null
			if from_index.is_empty() or not original.ok or original.character != from_index.character:
				print("TV STARTUP index discrepancy ", row.id)
				parity = false
			var ch = CharDB.get_character(row.id)
			if ch != null and ch.portrait_path != "":
				portraits = portraits and CharDB.get_portrait(row.id) != null
		check("every index equals full validation, including all abilities", parity)
		var bad_row: Dictionary = bundled[0].duplicate()
		bad_row.startup_index_sha256 = "0".repeat(64)
		check("bad index rejected for standard ZIP fallback", CharDB._read_bundled_index(bad_row, CharDB.BUNDLED_DIR.path_join(str(bad_row.id) + ".cha")).is_empty())
		check("original portraits remain available", portraits)
		check("portrait cache bounded", CharDB._portrait_cache.size() <= CharDB.TV_PORTRAIT_CACHE_LIMIT)
		var first := str(bundled[0].id)
		var r := CharDB.import_cha(CharDB.BUNDLED_DIR.path_join(first + ".cha"))
		check("personal override remains supported", r.ok and CharDB.get_character(first).source == "user")
		check("removing personal override restores bundle", CharDB.remove_user(first) and CharDB.get_character(first).source == "bundled")
	print("TV STARTUP TOTAL %d FAILS %d" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
