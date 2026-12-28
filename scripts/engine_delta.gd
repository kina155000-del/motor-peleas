class_name EngineDelta
extends RefCounted
## Actualización incremental: compara el índice de archivos de la compilación
## nueva con lo instalado y construye un parche .pck solo con lo distinto. Los
## bytes se toman por rangos de la propia APK publicada.

const GAP := 48 * 1024            # unir rangos cercanos en una sola petición
const MAX_FILES := 20000
const MAX_FILE := 256 * 1024 * 1024


static func valid_index(index: Variant) -> bool:
	if not index is Dictionary or index.get("schema") != 1 or not index.get("files") is Dictionary:
		return false
	if str(index.get("shell", "")).length() != 64 or index.files.is_empty() or index.files.size() > MAX_FILES:
		return false
	for path in index.files:
		var row: Variant = index.files[path]
		if not safe_path(str(path)) or not row is Array or row.size() != 6:
			return false
		# [md5, tamaño, posición en la APK, tamaño comprimido, método, crc32]
		if str(row[0]).length() != 32 or int(row[1]) < 0 or int(row[1]) > MAX_FILE or int(row[2]) <= 0 \
				or int(row[3]) < 0 or int(row[3]) > MAX_FILE or not int(row[4]) in [0, 8]:
			return false
	return true


static func safe_path(path: String) -> bool:
	return not path.is_empty() and not path.begins_with("/") and not path.contains("..") \
		and not path.contains(":") and not path.contains("\\") and path != "project.binary"


## base = índice de la APK instalada; target = índice de la versión nueva;
## patched = rutas que ya trae el parche activo (hay que conservarlas).
static func plan(base: Dictionary, target: Dictionary, patched: Array, local_md5: Callable) -> Dictionary:
	var copy: Array[String] = []
	var fetch: Array[String] = []
	var remove: Array[String] = []
	var bytes := 0
	for path in target.files:
		var row: Array = target.files[path]
		var same: bool = str(local_md5.call(path)) == str(row[0])
		if not same:
			fetch.append(path)
			bytes += int(row[3])
		elif patched.has(path) or not base.files.has(path) or str(base.files[path][0]) != str(row[0]):
			copy.append(path)
	for path in base.files:
		if not target.files.has(path) and safe_path(str(path)):
			remove.append(path)
	return {"copy": copy, "fetch": fetch, "remove": remove, "bytes": bytes}


## Grupos de archivos contiguos: [{from, to, paths}] (to inclusive).
static func ranges(target: Dictionary, paths: Array) -> Array:
	var sorted := paths.duplicate()
	sorted.sort_custom(func(a, b): return int(target.files[a][2]) < int(target.files[b][2]))
	var out := []
	for path in sorted:
		var row: Array = target.files[path]
		if int(row[3]) == 0:
			continue
		var from := int(row[2])
		var to := from + int(row[3]) - 1
		if not out.is_empty() and from - int(out.back().to) <= GAP:
			out.back().to = maxi(int(out.back().to), to)
			out.back().paths.append(path)
		else:
			out.append({"from": from, "to": to, "paths": [path]})
	return out


## Bytes originales de una entrada ZIP (almacenada o DEFLATE).
static func inflate(data: PackedByteArray, row: Array) -> PackedByteArray:
	if int(row[4]) == 0 or int(row[1]) == 0:
		return data if int(row[4]) == 0 else PackedByteArray()
	var gzip := PackedByteArray([31, 139, 8, 0, 0, 0, 0, 0, 0, 3])
	gzip.append_array(data)
	var tail := PackedByteArray()
	tail.resize(8)
	tail.encode_u32(0, int(row[5]))
	tail.encode_u32(4, int(row[1]))
	gzip.append_array(tail)
	return gzip.decompress(int(row[1]), FileAccess.COMPRESSION_GZIP)


static func md5_of(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()


## Escribe el parche. `fetched` = carpeta temporal con los archivos descargados,
## nombrados por su md5.
static func build_pack(pck: String, target: Dictionary, todo: Dictionary, fetched: String) -> bool:
	var packer := PCKPacker.new()
	if packer.pck_start(pck) != OK:
		return false
	for path in todo.copy:
		if packer.add_file("res://" + path, "res://" + path) != OK:
			return false
	for path in todo.fetch:
		if packer.add_file("res://" + path, fetched.path_join(str(target.files[path][0]))) != OK:
			return false
	for path in todo.remove:
		if packer.add_file_removal("res://" + path) != OK:
			return false
	return packer.flush() == OK
