extends Node
## Inspect external packs with the same importer the player uses. Never execute
## character scripts or add a pack to persistence; return only sanitized diagnostics.
func _ready() -> void:
	var input_path := OS.get_environment("CATALOG_INPUT")
	var source := OS.get_environment("CATALOG_SOURCE").simplify_path()
	var target := OS.get_environment("CATALOG_OUTPUT")
	var txt := FileAccess.get_file_as_string(input_path)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY or source.is_empty() or target.is_empty():
		get_tree().quit(1)
		return
	var result: Array = []
	var index_dir := OS.get_environment("CATALOG_INDEX_DIR")
	if index_dir != "":
		DirAccess.make_dir_recursive_absolute(index_dir)
	for row in parsed.get("characters", []):
		var rel := str(row.get("file", ""))
		var path := source.path_join(rel).simplify_path()
		if rel.is_absolute_path() or not path.begins_with(source + "/"):
			result.append({"file":rel,"ok":false,"error":"Ruta incompatible","warnings":[]})
			continue
		var checked := CharDB.inspect_cha(path)
		var report := {"file":rel,"ok":checked.ok,"error":checked.error,"warnings":checked.warnings}
		if checked.ok:
			report["engine_version"] = str(checked.character.version)
		if checked.ok and index_dir != "":
			var ch: Dictionary = checked.character.duplicate(true)
			var digest := FileAccess.get_sha256(path)
			ch.portrait = null
			ch.source = "bundled"
			ch.pack_ref.path = CharDB.BUNDLED_DIR.path_join(ch.id + ".cha.jet")
			var index_path := index_dir.path_join(digest + ".fci")
			var index_file := FileAccess.open(index_path, FileAccess.WRITE)
			if index_file == null:
				get_tree().quit(1)
				return
			index_file.store_var({"schema":CharDB.BUNDLED_INDEX_SCHEMA, "sha256":digest, "character":ch}, false)
			index_file.close()
			report["index_sha256"] = FileAccess.get_sha256(index_path)
		result.append(report)
		print("CATALOG IMPORT ", rel, " ", checked.ok)
	var out := FileAccess.open(target, FileAccess.WRITE)
	if out == null:
		get_tree().quit(1)
		return
	out.store_string(JSON.stringify(result))
	out.close()
	print("CATALOG IMPORT OK")
	get_tree().quit()
