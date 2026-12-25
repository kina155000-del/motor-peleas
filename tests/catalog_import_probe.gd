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
	for row in parsed.get("characters", []):
		var rel := str(row.get("file", ""))
		var path := source.path_join(rel).simplify_path()
		if rel.is_absolute_path() or not path.begins_with(source + "/"):
			result.append({"file":rel,"ok":false,"error":"Ruta incompatible","warnings":[]})
			continue
		var checked := CharDB.inspect_cha(path)
		result.append({"file":rel,"ok":checked.ok,"error":checked.error,"warnings":checked.warnings})
		print("CATALOG IMPORT ", rel, " ", checked.ok)
	var out := FileAccess.open(target, FileAccess.WRITE)
	if out == null:
		get_tree().quit(1)
		return
	out.store_string(JSON.stringify(result))
	out.close()
	print("CATALOG IMPORT OK")
	get_tree().quit()
