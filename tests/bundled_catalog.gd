extends Node
## Tests the actual generated (or exported) catalog through startup, ZIP loading
## and the personal import path. Run with isolated XDG_DATA_HOME.
var failed := 0

func check(label: String, ok: bool) -> void:
	print("BUNDLE ", label, ": ", ok)
	if not ok:
		failed += 1

func _ready() -> void:
	# Direct execution of this test bypasses the real startup menu.
	if Game.deferred_startup():
		var no_progress := func(_message: String, _done: int, _total: int): pass
		await CharDB.reload_for_startup(no_progress)
		await AITraining.initialize_for_startup(no_progress)
	var raw = JSON.parse_string(FileAccess.get_file_as_string(CharDB.BUNDLED_MANIFEST))
	if not raw is Dictionary or raw.get("characters", []).is_empty():
		print("BUNDLED CATALOG FAIL: missing or empty manifest")
		get_tree().quit(1)
		return
	var ids := {}
	var first: String = ""
	for row in raw.characters:
		var id := str(row.id)
		var ch = CharDB.get_character(id)
		var path := CharDB.bundled_archive_path(id)
		check(id + " packaged file exists", FileAccess.file_exists(path))
		check(id + " original archive hash", FileAccess.get_sha256(path) == str(row.sha256))
		check(id + " appears in selection", ch != null and CharDB.ids().has(id) and ch.source == "bundled")
		if ch == null:
			continue
		check(id + " original version", str(ch.version) == str(row.version).substr(0, 16))
		check(id + " all skill slots", ch.slots.size() >= 5)
		check(id + " unique id", not ids.has(id) and CharDB.ids().count(id) == 1)
		ids[id] = true
		if first == "":
			first = id
	check("no copies installed in personal storage", CharDB.user_package_files().is_empty())
	if first != "":
		var resource_id := CharDB.bundled_archive_path(first)
		var imported := CharDB.import_cha(resource_id)
		check("personal import can override included pack", imported.ok and CharDB.get_character(first).source == "user" and CharDB.ids().count(first) == 1)
		check("remove custom override restores included pack", CharDB.remove_user(first) and CharDB.get_character(first).source == "bundled")
		check("included pack is read-only", not CharDB.remove_user(first) and CharDB.get_character(first) != null)
		# Online updater compares read-only metadata, not every bundled archive.
		# The actual full roster is loaded by the same engine above.
		var included: Dictionary = {}
		for row in raw.characters:
			if row.id == first:
				included = row.duplicate()
				break
		var catalog: Array[Dictionary] = [included]
		await RepoUpdates._compare(catalog, RepoUpdates._serial)
		check("online catalog skips identical bundled package", RepoUpdates.available.is_empty())
		var revision := included.duplicate()
		revision.sha256 = "f".repeat(64)
		catalog = [revision]
		await RepoUpdates._compare(catalog, RepoUpdates._serial)
		check("online catalog offers same-version bundled revision", RepoUpdates.available.size() == 1 and RepoUpdates.available[0].kind == "revision")
		revision.version = "999.0"
		catalog = [revision]
		await RepoUpdates._compare(catalog, RepoUpdates._serial)
		check("online catalog offers newer bundled version without modifying included archive", RepoUpdates.available.size() == 1 and RepoUpdates.available[0].kind == "update" and CharDB.user_package_files().is_empty() and FileAccess.get_sha256(resource_id) == included.sha256)
		# Actual character loads and enters a fight, not only manifest parsing.
		Game.show_vs_intro = false
		Game.announcer = false
		Game.mode = "versus"
		Game.p1_id = first
		Game.p2_id = "palito"
		Game.p1_skin = "default"
		Game.p2_skin = "default"
		var arena = load("res://scripts/fight_screen.gd").new()
		add_child(arena)
		arena.set_physics_process(false)
		check("fight starts with included character", is_instance_valid(arena.f1) and arena.f1.base_data.id == first)
		if is_instance_valid(arena.f1):
			arena.phase = "fight"
			for i in range(20):
				arena._fight_tick({}, {})
			check("fight progresses", arena.tick_count == 20)
		arena.queue_free()
		await get_tree().process_frame
	print("BUNDLED CATALOG OK" if failed == 0 else "BUNDLED CATALOG FAIL: %d" % failed)
	get_tree().quit(0 if failed == 0 else 1)
