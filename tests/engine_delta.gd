extends Node
## Actualización incremental: rangos, descompresión, plan y carga real del parche.

var total := 0
var fails := 0


func check(name: String, ok: bool) -> void:
	total += 1
	if not ok:
		fails += 1
	print("ENGINE DELTA %s %s" % [name, ok])


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## Devuelve [datos comprimidos, fila de índice sin posición] usando un ZIP real.
func _zipped(content: PackedByteArray) -> Array:
	var packer := ZIPPacker.new()
	packer.open("user://delta_entry.zip")
	packer.start_file("x")
	packer.write_file(content)
	packer.close_file()
	packer.close()
	var zip := FileAccess.get_file_as_bytes("user://delta_entry.zip")
	var start := 30 + zip.decode_u16(26) + zip.decode_u16(28)
	var central := -1
	for i in range(start, zip.size() - 4):
		if zip.decode_u32(i) == 0x02014b50:
			central = i
	var csize := zip.decode_u32(central + 20)
	return [zip.slice(start, start + csize), [EngineDelta.md5_of(content), content.size(), 1, csize,
		zip.decode_u16(central + 10), zip.decode_u32(central + 16)]]


func _ready() -> void:
	var content := "cambio ".repeat(400).to_utf8_buffer()
	var entry := _zipped(content)
	check("inflate deflate entry", int(entry[1][4]) == 8 and EngineDelta.inflate(entry[0], entry[1]) == content)

	var row := func(md5: String, offset: int): return [md5, 4, offset, 4, 0, 0]
	var a := "a".repeat(32)
	var b := "b".repeat(32)
	var base := {"files": {"same": row.call(a, 10), "changed": row.call(a, 20), "gone": row.call(a, 30), "kept": row.call(a, 40)}}
	var target := {"files": {"same": row.call(a, 10), "changed": row.call(b, 20), "new": row.call(b, 500000), "kept": row.call(b, 40)}}
	var installed := {"same": a, "changed": a, "new": "", "kept": b} # "kept" ya vino en un parche anterior
	var todo := EngineDelta.plan(base, target, ["kept"], func(path): return installed[path])
	check("downloads only what differs", todo.fetch == ["changed", "new"] and todo.bytes == 8)
	check("keeps previous patch files without downloading", todo.copy == ["kept"])
	check("removes deleted files", todo.remove == ["gone"])
	var groups := EngineDelta.ranges(target, todo.fetch)
	check("separate distant ranges", groups.size() == 2 and groups[0].from == 20 and groups[0].to == 23)
	check("unsafe paths rejected", not EngineDelta.safe_path("../x") and not EngineDelta.safe_path("project.binary") and EngineDelta.safe_path(".godot/imported/a.ctex"))
	check("index validation", not EngineDelta.valid_index({"schema": 1, "shell": a + a, "files": {"../x": row.call(a, 1)}}) and EngineDelta.valid_index({"schema": 1, "shell": a + a, "files": {"ok": row.call(a, 1)}}))

	# Parche real: cambia un archivo del juego, añade otro y quita un tercero.
	DirAccess.make_dir_recursive_absolute("user://delta_tmp")
	var added := "nuevo".to_utf8_buffer()
	var changed := "{\"cambiado\":true}".to_utf8_buffer()
	_write("user://delta_tmp/" + EngineDelta.md5_of(added), added)
	_write("user://delta_tmp/" + EngineDelta.md5_of(changed), changed)
	var real := {"files": {"stages/zz_delta.json": [EngineDelta.md5_of(added), added.size(), 1, 1, 0, 0],
		"catalog.json": [EngineDelta.md5_of(changed), changed.size(), 1, 1, 0, 0]}}
	var stages_before := DirAccess.get_files_at("res://stages").size()
	var work := {"copy": [], "fetch": real.files.keys(), "remove": ["stages/arena.json"]}
	check("builds patch", EngineDelta.build_pack("user://delta_test.pck", real, work, "user://delta_tmp"))
	check("loads patch", ProjectSettings.load_resource_pack("user://delta_test.pck", true))
	check("changed file replaced", FileAccess.get_file_as_bytes("res://catalog.json") == changed)
	check("new file listed", DirAccess.get_files_at("res://stages").has("zz_delta.json"))
	check("removed file no longer listed", not DirAccess.get_files_at("res://stages").has("arena.json"))
	check("other files still available", DirAccess.get_files_at("res://stages").size() == stages_before and FileAccess.file_exists("res://scripts/game.gd"))

	print("ENGINE DELTA TOTAL %d FAILS %d" % [total, fails])
	get_tree().quit(0 if fails == 0 else 1)
