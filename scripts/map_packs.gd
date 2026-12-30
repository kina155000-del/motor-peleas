class_name MapPacks
extends RefCounted
## Mapas instalables: un .CHA (ZIP) con stage.json y, si se quiere, una imagen de
## fondo. Se importan por el mismo botón que los personajes y quedan en
## user://stages/<id>.cha. Su ID final es "mapa/<id>". Solo contienen datos.

const DIR := "user://stages"
const PREFIX := "mapa/"
const MAX_PACK := 64 * 1024 * 1024
const MAX_UNPACKED := 128 * 1024 * 1024
const MAX_IMAGE := 24 * 1024 * 1024
const MAX_SIDE := 4096
const IMAGE_EXTS := ["png", "jpg", "jpeg", "webp", "svg"]

static var _textures: Dictionary = {} # fondos ya decodificados, por ruta única del paquete


## True si el ZIP es un mapa (stage.json) y no un personaje (manifest.json).
static func is_map(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var head := f.get_buffer(2)
	f.close()
	if head.size() != 2 or head[0] != 0x50 or head[1] != 0x4b:
		return false
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return false
	var names := z.get_files()
	z.close()
	var has_stage := false
	for n in names:
		if n.get_file() == "manifest.json":
			return false
		has_stage = has_stage or n.get_file() == "stage.json"
	return has_stage


## Valida el paquete sin instalarlo. Devuelve el mismo formato que un personaje.
static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _err("No se pudo abrir el mapa")
	var length := f.get_length()
	f.close()
	if length <= 0 or length > MAX_PACK:
		return _err("El mapa es demasiado grande (máximo %d MB)" % (MAX_PACK / 1048576))
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return _err("El mapa no es un ZIP válido")
	var result := _read_open(z, path)
	z.close()
	return result


static func _read_open(z: ZIPReader, path: String) -> Dictionary:
	var sizes = CharDB._zip_sizes(path)
	if sizes == null:
		return _err("Estructura ZIP no compatible")
	var prefix := ""
	var found := 0
	var total := 0
	for n in z.get_files():
		if not CharDB._safe_path(n) or not sizes.has(n):
			return _err("Ruta no permitida dentro del mapa")
		total += int(sizes[n])
		if n.get_file() == "stage.json" and n.count("/") <= 1:
			found += 1
			prefix = n.trim_suffix("stage.json")
	if found != 1:
		return _err("El mapa debe tener un solo stage.json en la raíz o en una carpeta")
	if total > MAX_UNPACKED or int(sizes[prefix + "stage.json"]) > 512 * 1024:
		return _err("El contenido del mapa es demasiado grande")
	var json := JSON.new()
	if json.parse(z.read_file(prefix + "stage.json").get_string_from_utf8()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return _err("stage.json no es un JSON válido")
	var raw: Dictionary = json.data
	var errors: Array = []
	var stage := StageDB.normalize(raw, "stage.json", errors)
	if stage.is_empty() or not errors.is_empty():
		return _err("Mapa inválido: " + (str(errors[0]) if not errors.is_empty() else "sin datos"))
	var background := str(raw.get("background", ""))
	stage["background"] = ""
	if background != "":
		var entry := prefix + background
		if not z.get_files().has(entry) or not IMAGE_EXTS.has(background.get_extension().to_lower()):
			return _err("Falta la imagen de fondo '%s' (png, jpg, webp o svg)" % background)
		if int(sizes[entry]) > MAX_IMAGE or _decode(z.read_file(entry), background) == null:
			return _err("La imagen de fondo no se puede usar (máximo %d px por lado)" % MAX_SIDE)
		# Ruta propia por paquete: identifica la textura en las cachés de dibujo.
		stage["background"] = "cha:%s:%s:%d" % [path, entry, FileAccess.get_modified_time(path)]
		stage["background_pack"] = path
		stage["background_entry"] = entry
	var info := {"id": PREFIX + stage.id, "name": stage.name, "author": str(raw.get("author", "Desconocido")).substr(0, 40),
		"version": str(raw.get("version", "1.0")).substr(0, 16), "permissions": [], "source": "user", "kind": "map"}
	return {"ok": true, "character": info, "stage": stage, "warnings": [], "error": ""}


static func _decode(bytes: PackedByteArray, file_name: String) -> Image:
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	match file_name.get_extension().to_lower():
		"png": error = image.load_png_from_buffer(bytes)
		"jpg", "jpeg": error = image.load_jpg_from_buffer(bytes)
		"webp": error = image.load_webp_from_buffer(bytes)
		"svg": error = image.load_svg_from_buffer(bytes)
	if error != OK or image.is_empty() or image.get_width() > MAX_SIDE or image.get_height() > MAX_SIDE:
		return null
	return image


## Fondo de un escenario, venga del juego o de un mapa instalado.
static func background_texture(stage: Dictionary) -> Texture2D:
	if stage.has("background_pack"):
		var key := str(stage.background)
		if _textures.has(key):
			return _textures[key]
		var z := ZIPReader.new()
		if z.open(str(stage.background_pack)) != OK:
			return null
		var image := _decode(z.read_file(str(stage.background_entry)), str(stage.background_entry))
		z.close()
		if image == null:
			return null
		if _textures.size() >= 4:
			_textures.clear()
		_textures[key] = ImageTexture.create_from_image(image)
		return _textures[key]
	var path := str(stage.get("background", ""))
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else null


static func install(path: String, expected_id: String = "") -> Dictionary:
	var result := read(path)
	if not result.ok:
		return result
	var id: String = result.stage.id
	if expected_id != "" and result.character.id != expected_id:
		return _err("El paquete cambió después de la comprobación")
	DirAccess.make_dir_recursive_absolute(DIR)
	var bytes := FileAccess.get_file_as_bytes(path)
	var tmp := DIR.path_join("_importando.tmp")
	var w := FileAccess.open(tmp, FileAccess.WRITE)
	if w == null:
		return _err("No se pudo guardar el mapa")
	w.store_buffer(bytes)
	var failed := w.get_error() != OK
	w.close()
	# rename reemplaza la versión anterior en un solo paso.
	if failed or DirAccess.rename_absolute(tmp, DIR.path_join(id + ".cha")) != OK:
		DirAccess.remove_absolute(tmp)
		return _err("No se pudo instalar el mapa; comprueba el almacenamiento")
	StageDB._cache.clear()
	return result


## Mapas instalados y legibles, ordenados por nombre de archivo.
static func installed() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for file in files:
		if file.get_extension() != "cha":
			continue
		var result := read(DIR.path_join(file))
		if result.ok and file == result.stage.id + ".cha":
			out.append(result)
		else:
			push_warning("Mapa ignorado: %s %s" % [file, result.error])
	return out


static func remove(id: String) -> bool:
	var file := id.trim_prefix(PREFIX)
	if not StageDB._safe_id(file):
		return false
	var path := DIR.path_join(file + ".cha")
	var ok := FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK
	StageDB._cache.clear()
	return ok


static func _err(message: String) -> Dictionary:
	return {"ok": false, "error": message, "warnings": []}
