extends Node
## Catálogo de personajes (autoload "CharDB").
## Carga personajes integrados (res://characters/<id>/) y paquetes .CHA (ZIP)
## importados por el usuario (user://characters/<id>.cha). Todo se valida
## antes de registrarse; los errores se devuelven como texto legible.

const SLOTS := ["ataque_1", "ataque_2", "ataque_3", "ulti", "escudo"]
var MAX_CHA_BYTES := 512 * 1024 * 1024
var MAX_ENTRIES := 20000
const MAX_CENTRAL_DIRECTORY_BYTES := 64 * 1024 * 1024
var MAX_JSON_BYTES := 16 * 1024 * 1024
var MAX_IMAGE_BYTES := 64 * 1024 * 1024
const ENTITY_TYPES := ["turret", "barrier", "trap", "zone", "summon", "clone"]
## Permisos que un mod puede solicitar (se muestran al usuario al importar).
const PERMISSIONS := {
	"spawn": "Crear entidades: torretas, muros, trampas, zonas o invocaciones",
	"heal": "Curarse o ganar energía mediante scripts",
	"damage": "Causar daño directo mediante scripts",
	"status": "Aplicar estados mediante scripts (veneno, lentitud, bonificaciones...)",
	"movement": "Mover o teletransportar personajes mediante scripts",
	"environment": "Modificar el escenario, crear efectos ambientales y estructuras",
	"visual": "Alterar la apariencia, corrupción y efectos visuales de personajes",
	"phase": "Cambiar de fase: transformarse y cambiar de habilidades durante el combate",
	"time": "Detener el tiempo (el rival y sus entidades quedan congelados)",
}
const SCRIPT_EVENTS := ["round_start", "tick", "cast", "hit", "hurt", "block", "parry", "ko"]
const SCRIPT_ACTIONS := {
	"heal": "heal", "energy": "heal", "damage": "damage", "status": "status",
	"knockback": "movement", "teleport": "movement", "timestop": "time", "phase": "phase", "add_var": "", "heal_percent": "heal", "heal_all": "heal", "heal_area": "heal",
	"set_background": "environment", "shake_zone": "environment", "break_structure": "environment", "spawn_structure": "spawn",
	"visual_form": "visual", "set_skin": "visual", "corrupt": "visual", "disguise": "visual", "restore_visual": "visual",
	"copy_skill": "phase",
	"afterimage": "visual", "portal": "movement", "cinematic": "visual", "cinematic_cancel": "visual", "visual_event": "visual", "particles": "visual", "aura": "visual", "shockwave": "visual",
}
const MAX_RULES := 500
const MAX_DO := 100
const MAX_SCRIPT_FILES := 32
const MOD_LOG := "user://mod_log.txt"
const BUILTIN_DIR := "res://characters"
const GLOBAL_MUSIC_DIR := "res://music"
# --- assets por personaje (skins, sprites, sonidos, música) ---
var MAX_UNPACKED_BYTES := 2048 * 1024 * 1024    # total descomprimido de un .CHA (anti zip-bomb)
var MAX_ENTRY_BYTES := 256 * 1024 * 1024       # una sola entrada descomprimida
var MAX_AUDIO_BYTES := 64 * 1024 * 1024        # efectos de sonido / voces
var MAX_MUSIC_BYTES := 256 * 1024 * 1024        # música de combate
var MAX_SHEET_W := 16384
var MAX_SHEET_H := 16384
const MAX_FRAMES := 1024
const ANDROID_PAGE := 4096
var MAX_SKINS := 64
var MAX_SOUND_FILES := 1000
var MAX_TEXTURE_BYTES := 1024 * 1024 * 1024     # memoria de texturas decodificadas por skin
const IMAGE_EXTS := ["png", "webp", "jpg", "jpeg", "svg"]
const AUDIO_EXTS := ["ogg", "wav", "mp3"]
const ANIM_STATES := ["idle", "walk", "air", "attack", "hit", "guard", "ko", "timestop"]
const FLIGHT_SPRITE_STATES := ["fly", "fly_move"]
const LOOP_STATES := ["idle", "walk", "air", "guard", "timestop", "fly", "fly_move"]
const ATTACK_SLOTS := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
const ULTIMATE_SPECIAL_PERMS := {
	"chronoprison": ["time", "visual"], "meteor_rain": ["spawn", "visual"],
	"planetary_blast": ["damage", "visual"], "illusions": ["spawn", "damage", "visual"],
	"soul_drain": ["spawn", "damage", "heal", "status", "visual"],
	"mental_betrayal": ["damage", "status", "visual"], "snap": ["damage", "visual"], "serious_punch": ["damage", "visual"]
}
const ATTACK_VARIANT_KEYS := ["ataque_2_1", "ataque_2_2", "ataque_2_3", "ataque_2_4", "ataque_2_5", "ataque_2_6", "ataque_2_7", "ataque_1_puno", "ataque_1_patada", "ataque_1_puno_1", "ataque_1_puno_2", "ataque_1_puno_3", "ataque_1_puno_4", "ataque_1_cuatro_punos", "ulti_1", "ulti_2", "ulti_3", "ulti_4", "ulti_5", "ulti_6", "ulti_7", "ulti_8"]
const CINEMATIC_ART_KEYS := ["cinematic_1", "cinematic_2", "cinematic_3", "cinematic_4"]
const CINEMATIC_AUDIO_KEYS := CINEMATIC_ART_KEYS
const EFFECT_ANIM_KEYS := ["shield", "parry", "dash", "guard_break", "hit_flash", "ko_effect", "revive"]
const CARRY_ANIM_KEYS := ["carry_hold", "carry_release"]
const COPY_MOTIONS := ["copy_truck", "copy_charge", "copy_slash", "copy_beam", "copy_grab", "copy_transform", "copy_cast"]
const SOUND_EVENTS := [
	"jump", "dash", "hurt", "hit", "block", "parry", "guard_break", "ko", "intro", "win", "escudo",
	"ataque_1", "ataque_2", "ataque_3", "ulti",
	"ataque_1_hit", "ataque_2_hit", "ataque_3_hit", "ulti_hit",
	"phase_change", "attack_charge", "attack_release", "ultimate_charge", "ultimate_release",
	"projectile_spawn", "entity_spawn", "land", "taunt", "cancel", "revive",
]
const USER_DIR := "user://characters"
const BUNDLED_DIR := "res://bundled_characters"
const BUNDLED_MANIFEST := BUNDLED_DIR + "/manifest.json"
const BUNDLED_INDEX_SCHEMA := 1
const MAX_BUNDLED_INDEX_BYTES := 32 * 1024 * 1024
const TV_PORTRAIT_CACHE_LIMIT := 16
const TV_SKIN_CACHE_LIMIT := 4
const TV_ATLAS_PAGE := 2048
const TV_ATLAS_MIN_BYTES := 4 * 1024 * 1024
const TV_ATLAS_MIN_SAVING := 0.15

var characters := {}      # id -> Dictionary normalizado
var order: Array = []     # ids en orden de aparición
var load_errors: Array = []
var mod_log: Array = []
var _perms: Array = []    # permisos del paquete que se está validando

var portrait_revision := 0
var _portrait_cache := {}   # "personaje/skin" -> Texture2D
var _portrait_jobs := {}      # view ID -> weak view + latest request, one decode/frame
var _portrait_worker_running := false
var bundled_validation_count := 0
var bundled_asset_open_count := 0
var _skin_cache := {}       # "personaje/skin" -> recursos de la skin
var _phase_prefetch: Dictionary = {}
var _phase_prefetch_thread: Thread
var _phase_prefetch_disabled := false
var phase_prefetch_max_step_usec := 0 # profiling only; no gameplay timing

var _sound_cache := {}      # personaje -> {evento: [AudioStream]}
var _audio_load_warnings := {} # personaje -> errores de decodificación de audio
var _music_cache := {}      # personaje -> AudioStream
var _global_music_cache: Array[AudioStream] = []
var _global_music_paths: Array[String] = []
# Índices de ZIP de recursos integrados inmutables. Nunca cachear user://.
var _bundled_zip_sizes := {}
var _global_music_loaded := false


# ================================================================ paquetes (abstracción)

class DirPack:
	var root: String

	func _init(r: String) -> void:
		root = r

	func has(p: String) -> bool:
		var full := root.path_join(p)
		return FileAccess.file_exists(full) or ResourceLoader.exists(full)

	func read(p: String) -> PackedByteArray:
		var f := FileAccess.open(root.path_join(p), FileAccess.READ)
		if f == null:
			return PackedByteArray()
		return f.get_buffer(f.get_length())

	func texture(p: String, _limit: int = 512) -> Texture2D:
		var full := root.path_join(p)
		if ResourceLoader.exists(full):
			return load(full) as Texture2D
		return null

	## Hoja de sprites (paquete integrado: de confianza, sin límite de tamaño).
	func sheet(p: String) -> Texture2D:
		return texture(p)

	func audio(p: String) -> AudioStream:
		var full := root.path_join(p)
		if ResourceLoader.exists(full):
			return load(full) as AudioStream
		return null

	func size_of(_p: String) -> int:
		return 0

	func close() -> void:
		pass


class ZipPack:
	var z: ZIPReader
	var files: PackedStringArray
	var file_set := {}
	var sizes: Dictionary = {}     # rutas relativas -> tamaño descomprimido
	var prefix := ""

	func _init(reader: ZIPReader, names: PackedStringArray, unpacked_sizes: Dictionary = {}, root_prefix: String = "") -> void:
		z = reader
		prefix = root_prefix
		files = PackedStringArray()
		for name in names:
			if prefix == "" or name.begins_with(prefix):
				var rel := name.substr(prefix.length()) if prefix != "" else name
				if rel != "" and not rel.ends_with("/"):
					files.append(rel)
					file_set[rel] = true
		for name in unpacked_sizes.keys():
			if prefix == "" or str(name).begins_with(prefix):
				var rel := str(name).substr(prefix.length()) if prefix != "" else str(name)
				if rel != "":
					sizes[rel] = unpacked_sizes[name]

	func size_of(p: String) -> int:
		return int(sizes.get(p, 0))

	func close() -> void:
		if z != null:
			z.close()

	func _decode(p: String, limit: int = -1) -> Image:
		var bytes := read(p)
		if limit < 0:
			limit = CharDB.MAX_IMAGE_BYTES
		if bytes.is_empty() or bytes.size() > limit:
			return null
		var img := Image.new()
		var err := ERR_FILE_UNRECOGNIZED
		match p.get_extension().to_lower():
			"png":
				if bytes.size() < 8 or bytes.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
					return null
				err = img.load_png_from_buffer(bytes)
			"webp":
				if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WEBP":
					return null
				err = img.load_webp_from_buffer(bytes)
			"jpg", "jpeg":
				if bytes.size() < 3 or bytes[0] != 255 or bytes[1] != 216 or bytes[2] != 255:
					return null
				err = img.load_jpg_from_buffer(bytes)
			"svg":
				if not bytes.get_string_from_utf8().strip_edges().to_lower().contains("<svg"):
					return null
				err = img.load_svg_from_buffer(bytes)
		if err != OK:
			return null
		return img

	## Hoja de sprites: se rechaza si supera las dimensiones máximas.
	func sheet(p: String) -> Image:
		var img := _decode(p)
		if img == null or img.get_width() > CharDB.MAX_SHEET_W or img.get_height() > CharDB.MAX_SHEET_H:
			return null
		return img

	func audio(p: String) -> AudioStream:
		var bytes := read(p)
		if bytes.is_empty():
			return null
		match p.get_extension().to_lower():
			"ogg":
				return AudioStreamOggVorbis.load_from_buffer(bytes)
			"mp3":
				var m := AudioStreamMP3.new()
				m.data = bytes
				return m
			"wav":
				return CharDB.wav_from_bytes(bytes)
		return null

	func has(p: String) -> bool:
		return file_set.has(p)

	func read(p: String) -> PackedByteArray:
		if not files.has(p):
			return PackedByteArray()
		return z.read_file(prefix + p)

	func texture(p: String, limit: int = 512) -> Texture2D:
		var img := _decode(p)
		if img == null:
			return null
		if img.get_width() > limit or img.get_height() > limit:
			var s := float(limit) / float(maxi(img.get_width(), img.get_height()))
			img.resize(maxi(1, int(img.get_width() * s)), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_BILINEAR)
		return ImageTexture.create_from_image(img)


# ================================================================ carga del catálogo

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	if not Game.deferred_startup():
		reload()


func reload() -> void:
	_reload_catalog()


func reload_for_startup(progress: Callable) -> void:
	await _reload_catalog(true, progress)


func _reload_catalog(incremental: bool = false, progress: Callable = Callable()) -> void:
	clear_cache()
	characters.clear()
	order.clear()
	load_errors.clear()

	var dirs := Array(DirAccess.get_directories_at(BUILTIN_DIR))
	dirs.sort()
	for d in dirs:
		if incremental:
			progress.call("Preparando personajes integrados", order.size(), dirs.size())
			await get_tree().process_frame
		var dir_path := BUILTIN_DIR.path_join(d)
		var r := _build(DirPack.new(dir_path), "builtin", {"kind": "dir", "path": dir_path}, Game.deferred_startup())
		if r.ok:
			_register(r.character)
		else:
			load_errors.append("%s: %s" % [d, r.error])
			push_warning("Personaje integrado inválido %s: %s" % [d, r.error])

	_recover_interrupted_imports()
	var files := Array(DirAccess.get_files_at(USER_DIR))
	files.sort()
	for f in files:
		if f.get_extension().to_lower() != "cha":
			continue
		if incremental:
			progress.call("Comprobando personajes personales", files.find(f) + 1, files.size())
			await get_tree().process_frame
		var r := load_cha_file(USER_DIR.path_join(f), "user", Game.deferred_startup())
		if r.ok:
			if not characters.has(r.character.id):
				_register(r.character)
			elif characters[r.character.id].source=="user" and f==r.character.id+".cha":
				# A manually copied old filename must not hide a canonical online
				# update after restart. Keep both files; one ID remains registered.
				characters[r.character.id]=r.character
		else:
			load_errors.append("%s: %s" % [f, r.error])
			push_warning("Paquete inválido %s: %s" % [f, r.error])


	# Los archivos personales prevalecen sobre una versión incluida con la
	# aplicación. Los integrados originales nunca se reemplazan.
	if OS.has_feature("bundled_roster") or OS.get_environment("FIGHTCLASH_BUNDLE_TEST") == "1":
		if incremental:
			await _register_bundled(true, progress)
		else:
			_register_bundled()


## El repertorio completo es de solo lectura, no duplica archivos en user://.
## El manifiesto es generado durante la compilación tras validar los .CHA reales.
func _register_bundled(incremental: bool = false, progress: Callable = Callable()) -> void:
	if not FileAccess.file_exists(BUNDLED_MANIFEST):
		return
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(BUNDLED_MANIFEST))
	if not manifest is Dictionary or int(manifest.get("schema", 0)) != 1 or not manifest.get("characters", []) is Array:
		load_errors.append("Catálogo incluido: manifiesto inválido")
		return
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{2,32}$")
	var done := 0
	for row in manifest.characters:
		done += 1
		if incremental:
			progress.call("Preparando personajes incluidos", done, manifest.characters.size())
			await get_tree().process_frame
		if not row is Dictionary:
			continue
		var id := str(row.get("id", ""))
		if rx.search(id) == null or characters.has(id):
			continue
		var path := bundled_archive_path(id)
		var r := _read_bundled_index(row, path) if Game.deferred_startup() else {}
		if r.is_empty():
			r = load_cha_file(path, "bundled", Game.deferred_startup())
		if r.ok and r.character.id == id and str(r.character.version) == str(row.get("version", "")).substr(0, 16):
			_register(r.character)
		else:
			var why := str(r.get("error", ""))
			if why.is_empty():
				why = "El ID o la versión no corresponde al manifiesto"
			load_errors.append("Incluido %s: %s" % [id, why])
			push_warning("Paquete incluido inválido %s: %s" % [id, why])


## Internal packaged archives use .cha.jet so both the native Android
## exporter and Gradle can mmap/seek without inflating an entire ZIP. The
## bytes are untouched; older installations retain their original .cha path.
func bundled_archive_path(id: String) -> String:
	var stored := BUNDLED_DIR.path_join(id + ".cha.jet")
	return stored if FileAccess.file_exists(stored) else BUNDLED_DIR.path_join(id + ".cha")


## Build-time data comes from the same real validator, not from arbitrary mods.
## Read only the signed res:// catalog; no objects or scripts can be deserialized.
## Older catalogs and invalid/missing sidecars fall back to normal ZIP validation.
func _read_bundled_index(row: Dictionary, path: String) -> Dictionary:
	var checksum := str(row.get("startup_index_sha256", ""))
	if checksum.length() != 64 or not FileAccess.file_exists(path):
		return {}
	var index_path := path.get_base_dir().path_join(str(row.get("id", "")) + ".fci")
	var f := FileAccess.open(index_path, FileAccess.READ)
	if f == null or f.get_length() <= 0 or f.get_length() > MAX_BUNDLED_INDEX_BYTES:
		return {}
	if FileAccess.get_sha256(index_path) != checksum:
		return {}
	var data = f.get_var(false)
	if not data is Dictionary or int(data.get("schema", 0)) != BUNDLED_INDEX_SCHEMA or str(data.get("sha256", "")) != str(row.get("sha256", "")):
		return {}
	var ch = data.get("character")
	if not ch is Dictionary or str(ch.get("id", "")) != str(row.get("id", "")) or str(ch.get("version", "")) != str(row.get("version", "")).substr(0, 16) or not ch.get("pack_ref") is Dictionary or not ch.get("slots") is Dictionary or not ch.get("skins") is Array or ch.skins.is_empty():
		return {}
	ch.source = "bundled"
	ch.pack_ref.path = path
	ch.portrait = null
	return {"ok": true, "character": ch, "warnings": ch.get("build_warnings", []), "error": ""}


func _register(ch: Dictionary) -> void:
	characters[ch.id] = ch
	order.append(ch.id)
	StageDB._cache.clear()


func ids() -> Array:
	return order.duplicate()


## Orden de los menús: alfabético por el nombre visible, sin distinguir
## mayúsculas ni acentos, aunque el personaje se acabe de instalar.
func menu_ids() -> Array:
	var keys := {}
	for id in order:
		keys[id] = _menu_key(str(characters[id].get("name", id)))
	var out := order.duplicate()
	out.sort_custom(func(a, b):
		var cmp: int = str(keys[a]).naturalnocasecmp_to(str(keys[b]))
		return cmp < 0 if cmp != 0 else str(a) < str(b))
	return out


func _menu_key(text: String) -> String:
	var key := text.strip_edges().to_lower()
	var plain := {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u"}
	for accented in plain:
		key = key.replace(accented, plain[accented])
	return key


func get_character(id: String):
	return characters.get(id, null)


# ================================================================ importación

## Busca archivos CHA/ZIP en toda la carpeta seleccionada, sin seguir accesos
## directos ni enlaces simbólicos hacia carpetas externas o bucles.
func scan_character_folder(root: String) -> Dictionary:
	var paths := PackedStringArray()
	var unreadable := PackedStringArray()
	if root.is_empty():
		return {"paths": paths, "unreadable": unreadable, "truncated": false}
	var pending: Array[String] = [root.simplify_path()]
	var visited := {}
	var truncated := false
	while not pending.is_empty():
		var current: String = pending.pop_back()
		if visited.has(current):
			continue
		visited[current] = true
		if visited.size() > 100000 or paths.size() >= 50000:
			truncated = true
			break
		var dir := DirAccess.open(current)
		if dir == null:
			unreadable.append(current)
			continue
		dir.include_hidden = true
		dir.include_navigational = false
		for name in dir.get_files():
			if name.get_extension().to_lower() in ["cha", "zip"] and not dir.is_link(name):
				paths.append(current.path_join(name))
				if paths.size() >= 50000:
					truncated = true
					break
		if truncated:
			break
		for name in dir.get_directories():
			if not dir.is_link(name):
				pending.append(current.path_join(name).simplify_path())
	paths.sort()
	unreadable.sort()
	return {"paths": paths, "unreadable": unreadable, "truncated": truncated}


## Prevalidar sin instalar ni copiar archivos. El importador vuelve a validar
## el paquete antes de escribirlo, incluso si cambió desde la inspección.
func inspect_cha(path: String) -> Dictionary:
	if MapPacks.is_map(path):
		return MapPacks.read(path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _err("No se pudo abrir el archivo")
	var length := f.get_length()
	var signature := f.get_buffer(4)
	f.close()
	if length <= 0 or length > MAX_CHA_BYTES or signature.size() != 4 or signature[0] != 0x50 or signature[1] != 0x4b:
		return _err("El archivo no es un paquete compatible")
	var r := load_cha_file(path, "user")
	if r.ok and characters.has(r.character.id) and characters[r.character.id].source == "builtin":
		return _err("No se puede reemplazar un personaje integrado")
	return r


## Recover only engine-owned transaction artifacts. An interrupted rename may
## leave the old character in .cha.bak and a staged file; restore rather than
## loading an incomplete _importando or discarding the only previous copy.
func _recover_interrupted_imports() -> void:
	# Old engine versions staged to _importando.cha; that basename can
	# also be a legitimate ID. Never delete a legacy file blindly.
	var legacy := USER_DIR.path_join("_importando.cha")
	if FileAccess.file_exists(legacy):
		var old := load_cha_file(legacy,"user",true)
		if not old.ok or old.character.id != "_importando":
			var recovery := USER_DIR.path_join("_importando_recuperado-" + str(Time.get_unix_time_from_system()).replace(".","-") + ".bak")
			if DirAccess.rename_absolute(legacy,recovery)!=OK:
				load_errors.append("_importando.cha: archivo temporal anterior conservado; no se pudo mover")
	DirAccess.remove_absolute(USER_DIR.path_join("_importando.tmp"))
	var dir := DirAccess.open(USER_DIR)
	if dir == null:
		return
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{2,32}\\.cha\\.bak$")
	for filename in dir.get_files():
		if rx.search(filename)==null or dir.is_link(filename):
			continue
		var backup := USER_DIR.path_join(filename)
		var final_path := backup.trim_suffix(".bak")
		if not FileAccess.file_exists(final_path) and not DirAccess.dir_exists_absolute(final_path):
			if DirAccess.rename_absolute(backup,final_path)!=OK:
				load_errors.append("%s: no se pudo restaurar el respaldo; se conserva %s" % [filename.trim_suffix(".bak"),filename])


func import_cha(path: String, confirmed: bool = true, reload_after: bool = true, expected_id: String = "", allowed_permissions = null, expected_version: String = "", expected_sha256: String = "") -> Dictionary:
	# Los mapas usan el mismo botón: se reconocen por su stage.json.
	if MapPacks.is_map(path):
		if not expected_sha256.is_empty():
			return _err("Los mapas no se instalan desde el catálogo")
		return MapPacks.install(path, expected_id)
	# La extensión no se exige: Android puede entregar rutas/nombres sin .cha.
	# Copiar en bloques evita mantener el paquete completo en RAM (límite comprimido: 512 MB).
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _err("No se pudo abrir el archivo (permiso o ruta). Código %d" % FileAccess.get_open_error())
	var length := f.get_length()
	if length <= 0 or length > MAX_CHA_BYTES:
		f.close()
		return _err("Tamaño inválido (máximo %d MB)" % (MAX_CHA_BYTES / 1048576))
	var signature := f.get_buffer(4)
	if signature.size() != 4 or signature[0] != 0x50 or signature[1] != 0x4B:
		f.close()
		return _err("El archivo no es un paquete .CHA válido (debe ser un ZIP, aunque tenga otra extensión)")
	f.seek(0)

	var tmp := USER_DIR.path_join("_importando.tmp")
	if ProjectSettings.globalize_path(path).simplify_path() == ProjectSettings.globalize_path(tmp).simplify_path():
		f.close()
		return _err("El archivo temporal interno no se puede importar")
	var storage := DirAccess.open(USER_DIR)
	if storage==null or storage.is_link(tmp.get_file()):
		f.close()
		return _err("Almacenamiento de importación inválido. No se seguirá un enlace.")
	var w := FileAccess.open(tmp, FileAccess.WRITE)
	if w == null:
		f.close()
		return _err("No se pudo guardar el archivo temporal")
	var digest := HashingContext.new()
	if not expected_sha256.is_empty():
		digest.start(HashingContext.HASH_SHA256)
	var remaining := length
	while remaining > 0:
		var chunk_size := mini(1024 * 1024, remaining)
		var chunk := f.get_buffer(chunk_size)
		if chunk.size() != chunk_size:
			f.close()
			w.close()
			DirAccess.remove_absolute(tmp)
			return _err("No se pudo leer el archivo completo")
		w.store_buffer(chunk)
		if w.get_error()!=OK:
			f.close()
			w.close()
			DirAccess.remove_absolute(tmp)
			return _err("No se pudo escribir el paquete completo. Comprueba el almacenamiento.")
		if not expected_sha256.is_empty():
			digest.update(chunk)
		remaining -= chunk.size()
	f.close()
	w.flush()
	var write_error := w.get_error()
	w.close()
	var stored := FileAccess.open(tmp,FileAccess.READ)
	var actual_length := stored.get_length() if stored!=null else -1
	if stored!=null:
		stored.close()
	if write_error!=OK or actual_length!=length:
		DirAccess.remove_absolute(tmp)
		return _err("No se pudo guardar el paquete completo.")
	if not expected_sha256.is_empty() and (digest.finish().hex_encode()!=expected_sha256 or FileAccess.get_sha256(tmp)!=expected_sha256):
		DirAccess.remove_absolute(tmp)
		return _err("El paquete guardado no coincide con la integridad verificada.")

	var r := load_cha_file(tmp, "user")
	if not r.ok:
		DirAccess.remove_absolute(tmp)
		return r
	var id: String = r.character.id
	if (expected_id != "" and id != expected_id) or (expected_version != "" and str(r.character.version) != expected_version):
		DirAccess.remove_absolute(tmp)
		return _err("El paquete cambió después de la comprobación")
	if allowed_permissions != null:
		for permission in r.character.permissions:
			if not allowed_permissions.has(permission):
				DirAccess.remove_absolute(tmp)
				return _err("El paquete pide permisos que no se confirmaron")
	if not confirmed and r.character.permissions.size() > 0:
		DirAccess.remove_absolute(tmp)
		return {"ok": false, "needs_permissions": true, "character": r.character, "warnings": r.warnings, "error": ""}
	if characters.has(id) and characters[id].source == "builtin":
		DirAccess.remove_absolute(tmp)
		return _err("Ya existe un personaje integrado con el id '%s'" % id)
	var final_path := USER_DIR.path_join(id + ".cha")
	var backup_path := final_path + ".bak"
	if storage.is_link(final_path.get_file()) or storage.is_link(backup_path.get_file()):
		DirAccess.remove_absolute(tmp)
		return _err("No se puede reemplazar un enlace de almacenamiento.")
	var had_previous := FileAccess.file_exists(final_path)
	if not had_previous and FileAccess.file_exists(backup_path):
		# The previous import was interrupted after moving the original.
		if DirAccess.rename_absolute(backup_path,final_path)!=OK:
			DirAccess.remove_absolute(tmp)
			return _err("Hay un respaldo previo que no se pudo restaurar; se conserva intacto.")
		had_previous = true
	if FileAccess.file_exists(backup_path) and DirAccess.remove_absolute(backup_path)!=OK:
		DirAccess.remove_absolute(tmp)
		return _err("No se pudo liberar el respaldo temporal anterior. No se reemplazó nada.")
	if had_previous and DirAccess.rename_absolute(final_path, backup_path) != OK:
		DirAccess.remove_absolute(tmp)
		return _err("No se pudo respaldar la importación anterior; no se modificó el personaje instalado")
	if DirAccess.rename_absolute(tmp, final_path) != OK:
		var restored := true
		if had_previous and FileAccess.file_exists(backup_path):
			restored = DirAccess.rename_absolute(backup_path, final_path)==OK
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		if not restored:
			return _err("No se pudo instalar ni restaurar ahora. La copia anterior se conserva en el respaldo .bak.")
		return _err("No se pudo instalar el paquete; se conserva la versión anterior.")
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	if reload_after:
		reload()
	else:
		# El lote recarga todas las definiciones una sola vez al terminar.
		r.character.pack_ref["path"] = final_path
	return {"ok": true, "character": characters.get(id, r.character) if reload_after else r.character, "warnings": r.warnings, "error": ""}


## Publicar solo la copia ya validada por import_cha(..., reload_after=false).
## El catálogo en línea no vuelve a descomprimir los 45 paquetes al instalar uno.
func refresh_installed_character(ch: Dictionary) -> void:
	if ch.get("source") != "user" or str(ch.get("pack_ref",{}).get("path","")) != USER_DIR.path_join(str(ch.id) + ".cha"):
		return
	if characters.has(ch.id) and characters[ch.id].source == "builtin":
		return
	clear_cache()
	if characters.has(ch.id):
		characters[ch.id] = ch
		StageDB._cache.clear()
	else:
		_register(ch)
	var prefix := str(ch.id) + ".cha:"
	for i in range(load_errors.size() - 1, -1, -1):
		if str(load_errors[i]).begins_with(prefix):
			load_errors.remove_at(i)


## Elimina un personaje importado por el usuario (nunca uno integrado).
func remove_user(id: String) -> bool:
	if not characters.has(id) or characters[id].source != "user":
		return false
	var path := USER_DIR.path_join(id + ".cha")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	reload()
	return not FileAccess.file_exists(path)


## Solo copias instaladas en el directorio privado del motor. Incluye las
## copias inválidas, de forma que también se puedan limpiar los diagnósticos.
## No visita subcarpetas, archivos originales, respaldos ni enlaces.
func user_package_files() -> PackedStringArray:
	var files := PackedStringArray()
	var dir := DirAccess.open(USER_DIR)
	if dir == null:
		return files
	for name in dir.get_files():
		if name.get_extension().to_lower() == "cha" and not dir.is_link(name):
			files.append(name)
	files.sort()
	return files


## Recibe exclusivamente los nombres mostrados al usuario al confirmar.
## Elimina todas esas copias de una vez y recarga recursos una sola vez.
func remove_user_packages(confirmed_files: PackedStringArray) -> Dictionary:
	var removed := 0
	var failed := PackedStringArray()
	var dir := DirAccess.open(USER_DIR)
	var available := user_package_files()
	var processed := {}
	for name in confirmed_files:
		if processed.has(name):
			continue
		processed[name] = true
		if dir == null or not available.has(name) or name != name.get_file() or dir.is_link(name):
			failed.append(name)
			continue
		if dir.remove(name) == OK:
			removed += 1
		else:
			failed.append(name)
	if removed > 0:
		reload()
	return {"removed":removed, "failed":failed, "remaining":user_package_files().size()}


func load_cha_file(path: String, source: String, lazy_portrait: bool = false) -> Dictionary:
	if source == "bundled":
		bundled_validation_count += 1
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return _err("No es un archivo .CHA (ZIP) válido")
	var names := z.get_files()
	if names.size() == 0 or names.size() > MAX_ENTRIES:
		z.close()
		return _err("Número de entradas inválido en el paquete")
	for n in names:
		if not _safe_path(n):
			z.close()
			return _err("Ruta no permitida dentro del paquete: %s" % n)
	# Tamaños descomprimidos reales (directorio central): protege contra zip-bombs.
	var seen_paths := {}
	for n in names:
		if seen_paths.has(n):
			z.close()
			return _err("El paquete contiene una ruta duplicada: %s" % n)
		seen_paths[n] = true
	var sizes = _zip_sizes(path)
	if sizes == null:
		z.close()
		return _err("Estructura ZIP no compatible (usa un ZIP estándar, sin zip64)")
	for n in names:
		if not sizes.has(n):
			z.close()
			return _err("No se pudo verificar el tamaño de la entrada '%s'" % n)
	var total := 0
	for n in sizes.keys():
		total += int(sizes[n])
		if int(sizes[n]) > MAX_ENTRY_BYTES:
			z.close()
			return _err("El archivo '%s' es demasiado grande dentro del paquete" % n)
	if total > MAX_UNPACKED_BYTES:
		z.close()
		return _err("El paquete ocupa demasiado descomprimido (máximo %d MB)" % (MAX_UNPACKED_BYTES / 1048576))
	var root_prefix := _detect_pack_prefix(names)
	if root_prefix == "!INVALID_ROOT!":
		z.close()
		return _err("El paquete debe contener manifest.json en la raíz o dentro de una única carpeta principal")
	var r := _build(ZipPack.new(z, names, sizes, root_prefix), source, {"kind": "zip", "path": path, "prefix": root_prefix}, lazy_portrait)
	z.close()
	return r if r.has("ok") else _err("Paquete incompatible")


## Detecta paquetes ZIP exportados dentro de una carpeta contenedora.
## Devuelve "" para raíz, el prefijo terminado en / para una carpeta, o "!INVALID_ROOT!" si falta manifest.json.
func _detect_pack_prefix(names: PackedStringArray) -> String:
	if names.has("manifest.json"):
		return ""
	var candidates: Array[String] = []
	for name in names:
		if name.ends_with("/manifest.json"):
			var candidate := name.substr(0, name.length() - "manifest.json".length())
			if not candidates.has(candidate):
				candidates.append(candidate)
	# Se admite una carpeta contenedora aunque el ZIP incluya README, licencia o metadatos
	# junto a ella. Dos manifiestos en carpetas distintas son ambiguos y se rechazan.
	if candidates.size() == 1:
		return candidates[0]
	return "!INVALID_ROOT!"


## Lee el directorio central del ZIP y devuelve {nombre: tamaño descomprimido}, o null si no es válido.
func _zip_sizes(path: String):
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var flen := f.get_length()
	var tail_len := mini(flen, 65557)
	if tail_len < 22:
		return null
	f.seek(flen - tail_len)
	var tail := f.get_buffer(tail_len)
	var eocd := -1
	for i in range(tail.size() - 22, -1, -1):
		if tail[i] == 0x50 and tail[i + 1] == 0x4b and tail[i + 2] == 5 and tail[i + 3] == 6:
			eocd = i
			break
	if eocd < 0:
		return null
	var count := tail.decode_u16(eocd + 10)
	var cd_size := tail.decode_u32(eocd + 12)
	var cd_off := tail.decode_u32(eocd + 16)
	if count == 0xFFFF or cd_off == 0xFFFFFFFF or cd_size == 0xFFFFFFFF or cd_size > MAX_CENTRAL_DIRECTORY_BYTES:
		return null
	if cd_off + cd_size > flen:
		return null
	f.seek(cd_off)
	var cd := f.get_buffer(cd_size)
	var out := {}
	var p := 0
	for _i in range(count):
		if p + 46 > cd.size() or cd.decode_u32(p) != 0x02014b50:
			return null
		var usize := cd.decode_u32(p + 24)
		var nlen := cd.decode_u16(p + 28)
		var elen := cd.decode_u16(p + 30)
		var clen := cd.decode_u16(p + 32)
		if p + 46 + nlen > cd.size():
			return null
		out[cd.slice(p + 46, p + 46 + nlen).get_string_from_utf8()] = usize
		p += 46 + nlen + elen + clen
	return out


func _safe_path(n: String) -> bool:
	if n.is_empty() or n.length() > 1024 or n.begins_with("/") or n.contains("\\") or n.contains(":"):
		return false
	for part in n.split("/"):
		if part == "..":
			return false
	return true


# ================================================================ validación y normalización

func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "warnings": []}


func _read_json(pack, path: String):
	if not pack.has(path):
		return null
	var bytes: PackedByteArray = pack.read(path)
	if bytes.is_empty() or bytes.size() > MAX_JSON_BYTES:
		return null
	var j := JSON.new()
	if j.parse(bytes.get_string_from_utf8()) != OK:
		return null
	if typeof(j.data) != TYPE_DICTIONARY:
		return null
	return j.data


## Sin topes de balance: el límite superior solo se aplica a proporciones (hi <= 1) y a los
## valores marcados `strict` (los que multiplican trabajo, como el número de copias).
const FREE_HI := 1.0e7


func _num(d: Dictionary, key: String, lo: float, hi: float, default_value: float, label: String, errors: Array, strict: bool = false) -> float:
	if not strict:
		if hi > 1.0:
			hi = maxf(hi, FREE_HI)
		if lo < -1.0:
			lo = minf(lo, -FREE_HI)
	var v = d.get(key, default_value)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		errors.append("%s: '%s' debe ser un número" % [label, key])
		return default_value
	var f := float(v)
	if not is_finite(f):
		errors.append("%s: '%s' debe ser un número finito" % [label, key])
		return default_value
	if f < lo or f > hi:
		errors.append("%s: '%s' fuera de rango (%s a %s)" % [label, key, lo, hi])
		return clampf(f, lo, hi)
	return f


## Convierte campos opcionales que antes se convertían directamente con float/int.
## Un objeto, una lista o un valor no finito no deben interrumpir la importación.
func _number_value(value, fallback: float, label: String, errors: Array) -> float:
	if typeof(value) in [TYPE_INT, TYPE_FLOAT] or (typeof(value) == TYPE_STRING and value.is_valid_float()):
		var n := float(value)
		if is_finite(n):
			return n
	errors.append("%s: valor numérico inválido" % label)
	return fallback


func _color(v, fallback: Color) -> Color:
	if typeof(v) == TYPE_STRING and Color.html_is_valid(v):
		return Color(v)
	return fallback



## Visuales animados declarativos por personaje. No se ejecuta código GDScript del paquete.
## Formato: estado -> {fps, loop, frames:[[{type,x,y,w,h,r,color,points}]]}.
func _norm_code_visual(raw, errors: Array) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("character.json: 'code_visual' debe ser un objeto")
		return out
	var valid_states: Array = ANIM_STATES + ATTACK_SLOTS + ["attack"]
	for state_key in raw.keys():
		var state := str(state_key).to_lower()
		if not valid_states.has(state):
			errors.append("code_visual: estado desconocido '%s'" % state)
			continue
		var spec = raw[state_key]
		if typeof(spec) != TYPE_DICTIONARY or typeof(spec.get("frames", null)) != TYPE_ARRAY:
			errors.append("code_visual.%s: debe contener frames (lista)" % state)
			continue
		var raw_frames: Array = spec.frames
		if raw_frames.is_empty() or raw_frames.size() > 64:
			errors.append("code_visual.%s: debe tener entre 1 y 64 frames" % state)
			continue
		var frames: Array = []
		for frame in raw_frames:
			var parts = frame.get("parts", []) if typeof(frame) == TYPE_DICTIONARY else frame
			if typeof(parts) != TYPE_ARRAY or parts.size() > 128:
				errors.append("code_visual.%s: cada frame debe tener hasta 128 primitivas" % state)
				continue
			var clean: Array = []
			for part in parts:
				if typeof(part) != TYPE_DICTIONARY:
					continue
				var kind := str(part.get("type", "")).to_lower()
				if not ["rect", "circle", "line", "polygon"].has(kind):
					errors.append("code_visual.%s: tipo no permitido '%s'" % [state, kind])
					continue
				var item := {"type": kind, "color": _color(part.get("color", "#ffffff"), Color.WHITE)}
				for key in ["x", "y", "w", "h", "r", "x2", "y2"]:
					if part.has(key):
						var value = part[key]
						if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
							errors.append("code_visual.%s: '%s' debe ser numérico" % [state, key])
							value = 0.0
						item[key] = clampf(float(value), -512.0, 512.0)
				# Transformación local por pieza: escala no uniforme, giro y pivote.
				for key in ["scale_x", "scale_y", "rotation", "pivot_x", "pivot_y"]:
					if part.has(key):
						var value = part[key]
						if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
							errors.append("code_visual.%s: '%s' debe ser numérico" % [state, key])
							value = 1.0 if key.begins_with("scale_") else 0.0
						var low: float = 0.1 if key.begins_with("scale_") else (-180.0 if key == "rotation" else -512.0)
						var high: float = 3.0 if key.begins_with("scale_") else (180.0 if key == "rotation" else 512.0)
						item[key] = clampf(float(value), low, high)
				if kind == "polygon":
					var pts = part.get("points", [])
					if typeof(pts) != TYPE_ARRAY or pts.size() < 3 or pts.size() > 32:
						errors.append("code_visual.%s: polygon necesita de 3 a 32 puntos" % state)
						continue
					var clean_pts := PackedVector2Array()
					for pt in pts:
						if typeof(pt) == TYPE_ARRAY and pt.size() == 2:
							clean_pts.append(Vector2(clampf(float(pt[0]), -512.0, 512.0), clampf(float(pt[1]), -512.0, 512.0)))
					if clean_pts.size() < 3:
						errors.append("code_visual.%s: polygon contiene puntos inválidos" % state)
						continue
					item["points"] = clean_pts
				clean.append(item)
			frames.append(clean)
		if not frames.is_empty():
			out[state] = {
				"fps": _num(spec, "fps", 1.0, 60.0, 8.0, "code_visual." + state, errors),
				"loop": bool(spec.get("loop", LOOP_STATES.has(state))),
				"frames": frames,
			}
	return out


## Recurso opcional de solo lectura para una variable de ScriptRunner.
func _norm_script_meter(raw, errors: Array) -> Dictionary:
	if raw == null:
		return {}
	if typeof(raw) != TYPE_DICTIONARY or typeof(raw.get("variable")) != TYPE_STRING or raw.variable.strip_edges().is_empty() or raw.variable.length() > 16:
		errors.append("script_meter requiere variable de 1 a 16 caracteres")
		return {}
	var slot := str(raw.get("energy_guard_slot", ""))
	if slot != "" and slot not in ["ataque_1", "ataque_2", "ataque_3"]:
		errors.append("script_meter.energy_guard_slot requiere un ataque normal")
		return {}
	return {
		"variable": raw.variable,
		"energy_guard_slot": slot,
		"label": str(raw.get("label", "CARGA")).strip_edges().substr(0, 8),
		"maximum": _num(raw, "maximum", 1, 999, 100, "script_meter", errors, true),
		"color": _color(raw.get("color", ""), Color("#ef663f")),
	}


func _build(pack, source: String, ref: Dictionary = {}, lazy_portrait: bool = false) -> Dictionary:
	var warnings: Array = []
	var man = _read_json(pack, "manifest.json")
	if man == null:
		return _err("Falta manifest.json o es inválido")
	for k in ["id", "name", "version", "api_version"]:
		if not man.has(k):
			return _err("manifest.json: falta el campo '%s'" % k)
	var api_errors: Array = []
	var api_number := _number_value(man.api_version, 0.0, "manifest.json: api_version", api_errors)
	if not api_errors.is_empty() or api_number < 1.0 or api_number != floorf(api_number):
		return _err("manifest.json: api_version inválida")
	if api_number > Game.API_VERSION:
		return _err("Requiere una versión más nueva del motor (API %d, tienes %d)" % [int(api_number), Game.API_VERSION])
	var id := str(man.id)
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{2,32}$")
	if rx.search(id) == null:
		return _err("manifest.json: 'id' solo admite a-z, 0-9 y _ (2 a 32 caracteres)")

	var perms: Array = []
	var rawp = man.get("permissions", [])
	if typeof(rawp) != TYPE_ARRAY:
		return _err("manifest.json: 'permissions' debe ser una lista")
	for pm in rawp:
		if not PERMISSIONS.has(str(pm)):
			return _err("manifest.json: permiso desconocido '%s'" % str(pm))
		if not perms.has(str(pm)):
			perms.append(str(pm))
	_perms = perms

	var cj = _read_json(pack, "character.json")
	if cj == null:
		return _err("Falta character.json o es inválido")

	var errors: Array = []
	var raw_stats = cj.get("stats", {})
	if typeof(raw_stats) != TYPE_DICTIONARY:
		return _err("character.json: stats debe ser un objeto")
	var stats: Dictionary = raw_stats
	var ch := {
		"id": id,
		"name": str(cj.get("name", man.name)).substr(0, 32),
		"description": str(cj.get("description", "")).substr(0, 300),
		"author": str(man.get("author", "—")).substr(0, 40),
		"version": str(man.version).substr(0, 16),
		"color": _color(cj.get("color", ""), Color("#5aa9ff")),
		"health": _num(stats, "health", 1.0, 5000.0, 1000.0, "stats", errors),
		"speed": _num(stats, "speed", 0.1, 12.0, 5.0, "stats", errors),
		"jump": _num(stats, "jump", 0.0, 22.0, 15.0, "stats", errors),
		"body_mass": _num(stats, "body_mass", 1.0, 8.0, 1.0, "stats", errors, true),
		"knockback_resist": _num(stats, "knockback_resist", 0.0, 0.65, 0.0, "stats", errors, true),
		"energy_max": _num(stats, "energy_max", 1.0, 300.0, 100.0, "stats", errors),
		"round_protection_ticks": int(_num(stats, "round_protection_ticks", 0, 3600, 0, "stats", errors, true)),
		"w": _num(stats, "width", 4.0, 140.0, 58.0, "stats", errors),
		"h": _num(stats, "height", 4.0, 220.0, 120.0, "stats", errors),
		"hurtboxes": [],
		"resist": {},
		"immune": [],
		"slots": {},
		"portrait": null,
		"permissions": perms,
		"scripts": [],
		"stage_defs": [],
		"phases": {},
		"source": source,
		"pack_ref": ref,
		"api_version": int(api_number),
		"portrait_path": "",
		"skins": [],
		"script_meter": _norm_script_meter(cj.get("script_meter"), errors),
		"flight": bool(cj.get("flight", false)) and perms.has("movement"),
		"customizable_color": bool(cj.get("customizable_color", false)),
		"visual_mode": str(cj.get("visual_mode", man.get("visual_mode", "assets"))).to_lower(),
		"code_visual": {},
		"sounds": {},
		"music": "",
	}
	# Opcional y estricto: una cadencia de marcha no debe alterar el vuelo ni el dash.
	if stats.has("ground_speed"):
		ch["ground_speed"] = _num(stats, "ground_speed", 0.1, 12.0, ch.speed, "stats", errors, true)
	if not ["code", "assets", "hybrid", "rig", "stickman"].has(ch.visual_mode):
		errors.append("character.json: visual_mode debe ser code, assets, hybrid, rig o stickman")
		ch.visual_mode = "assets"
	if ch.round_protection_ticks > 0 and not perms.has("status"):
		errors.append("stats.round_protection_ticks requiere el permiso 'status'")
	var revival = cj.get("revive", {})
	if typeof(revival) != TYPE_DICTIONARY:
		errors.append("character.json: revive debe ser un objeto")
	elif not revival.is_empty() and not perms.has("heal"):
		errors.append("character.json: revive requiere el permiso 'heal'")
	elif not revival.is_empty():
		ch["revive"] = {
			"chance": _num(revival, "chance", 0, 1, 0, "revive", errors, true),
			"fraction": _num(revival, "fraction", 0.01, 1, 0.25, "revive", errors, true),
			"grace": int(_num(revival, "grace", 0, 120, 45, "revive", errors, true)),
		}
	ch.hurtboxes = _norm_hurtboxes(cj.get("hurtboxes", null), ch.w, ch.h, id, errors)
	ch.code_visual = _norm_code_visual(cj.get("code_visual", {}), errors)
	var res = cj.get("resistances", {})
	if typeof(res) == TYPE_DICTIONARY:
		for k in res.keys():
			ch.resist[str(k)] = clampf(_number_value(res[k], 0.0, "resistencias", errors), -1000.0, 1.0)
	var imm = cj.get("immunities", [])
	if typeof(imm) == TYPE_ARRAY:
		for k in imm:
			ch.immune.append(str(k))

	var slot_map = cj.get("slots", {})
	if typeof(slot_map) != TYPE_DICTIONARY:
		return _err("character.json: 'slots' debe ser un objeto")
	for s in SLOTS:
		if not slot_map.has(s):
			return _err("character.json: falta la ranura '%s'" % s)
		var rel := str(slot_map[s])
		if not _safe_path(rel):
			return _err("Ruta de ranura no permitida: %s" % rel)
		var data = _read_json(pack, rel)
		if data == null:
			return _err("No se pudo leer %s (ranura %s)" % [rel, s])
		if s == "escudo":
			ch.slots[s] = _norm_guard(data, s, errors)
		else:
			ch.slots[s] = _norm_attack(data, s, errors)
	var sound_budget := [MAX_SOUND_FILES]
	ch.sounds = _norm_sounds(cj.get("sounds", {}), pack, warnings, sound_budget)
	ch["empty_sound_slots"] = _empty_sound_slots(cj.get("sounds", {}))
	var raw_ph = cj.get("phases", [])
	if typeof(raw_ph) == TYPE_ARRAY and raw_ph.size() > 0:
		if not perms.has("phase"):
			errors.append("character.json declara 'phases' pero el manifiesto no declara el permiso 'phase'")
		elif raw_ph.size() > 16:
			errors.append("Demasiadas fases (máximo 16 además de la base)")
		else:
			var prx := RegEx.new()
			prx.compile("^[a-z0-9_]{2,24}$")
			for ph in raw_ph:
				if typeof(ph) != TYPE_DICTIONARY:
					errors.append("fase inválida")
					continue
				var pid := str(ph.get("id", ""))
				if prx.search(pid) == null or pid == "base" or ch.phases.has(pid):
					errors.append("fase: id inválido o repetido '%s'" % pid)
					continue
				var pst = ph.get("stats", {})
				if typeof(pst) != TYPE_DICTIONARY:
					pst = {}
				if ph.get("flight", false) and not perms.has("movement"):
					errors.append("fase %s: flight requiere el permiso 'movement'" % pid)
				var phase_width := _num(pst, "width", 4.0, 140.0, ch.w, "fase " + pid, errors)
				var phase_height := _num(pst, "height", 4.0, 220.0, ch.h, "fase " + pid, errors)
				var pd := {
					"name": str(ph.get("name", pid)).substr(0, 24),
					"color": _color(ph.get("color", ""), ch.color),
					"speed": _num(pst, "speed", 0.1, 12.0, ch.speed, "fase " + pid, errors),
					"jump": _num(pst, "jump", 0.0, 22.0, ch.jump, "fase " + pid, errors),
					"body_mass": _num(pst, "body_mass", 1.0, 8.0, ch.body_mass, "fase " + pid, errors, true),
					"knockback_resist": _num(pst, "knockback_resist", 0.0, 0.65, ch.knockback_resist, "fase " + pid, errors, true),
					"health": _num(pst, "health", 1.0, 5000.0, ch.health, "fase " + pid, errors),
					"w": phase_width,
					"h": phase_height,
					"hurtboxes": _norm_hurtboxes(ph.get("hurtboxes", cj.get("hurtboxes", null)), phase_width, phase_height, id + " fase " + pid, errors),
					"flight": bool(ph.get("flight", ch.flight)) and perms.has("movement"),
					"protection_ticks": int(_num(ph, "protection_ticks", 0, 3600, 0, "fase " + pid, errors, true)),
					"absolute_immunity": ph.get("absolute_immunity") == true,
					"duration": int(_num(ph, "duration", 0, 36000, 0, "fase " + pid, errors, true)),
					"skin_id": str(ph.get("skin_id", "default")).substr(0, 24),
					"slots": {},
				}
				if pst.has("ground_speed"):
					pd["ground_speed"] = _num(pst, "ground_speed", 0.1, 12.0, pd.speed, "fase " + pid, errors, true)
				if ph.has("health_floor_on_transform"):
					var floor_value := _num(ph, "health_floor_on_transform", 0.0, 1.0, 0.0, "fase " + pid, errors, true)
					if not perms.has("heal"):
						errors.append("fase %s: health_floor_on_transform requiere el permiso 'heal'" % pid)
					pd.health_floor_on_transform = floor_value
				var psl = ph.get("slots", {})
				if typeof(psl) == TYPE_DICTIONARY:
					for sk in psl.keys():
						if not SLOTS.has(str(sk)):
							errors.append("fase %s: ranura desconocida '%s'" % [pid, str(sk)])
							continue
						var prel := str(psl[sk])
						if not _safe_path(prel):
							errors.append("Ruta de fase no permitida: %s" % prel)
							continue
						var pdata = _read_json(pack, prel)
						if pdata == null:
							errors.append("No se pudo leer %s (fase %s)" % [prel, pid])
							continue
						pd.slots[str(sk)] = _norm_guard(pdata, str(sk), errors) if str(sk) == "escudo" else _norm_attack(pdata, str(sk), errors)
				ch.phases[pid] = pd
				# Claves internas separadas para compartir el caché de audio por ruta.
				var overrides := _norm_sounds(ph.get("sounds", {}), pack, warnings, sound_budget)
				for event in _empty_sound_slots(ph.get("sounds", {})):
					ch.empty_sound_slots.append(pid + "/" + event)
				for event in overrides:
					ch.sounds[pid + "/" + event] = overrides[event]
			# los ataques solo pueden cambiar a fases que existen
			var all_slots: Array = ch.slots.values()
			for pd2 in ch.phases.values():
				all_slots.append_array(pd2.slots.values())
			for sl in all_slots:
				var tgt: String = str(sl.get("phase", ""))
				if tgt != "" and tgt != "base" and not ch.phases.has(tgt):
					errors.append("%s: la fase '%s' no existe" % [sl.get("id", "?"), tgt])

	# Las transformaciones aleatorias solo pueden nombrar formas de este paquete,
	# no IDs del catálogo global. Validar también cuando el paquete no tiene fases.
	var phase_attacks: Array = ch.slots.values()
	for pd in ch.phases.values():
		phase_attacks.append_array(pd.slots.values())
	for sl in phase_attacks:
		for target in sl.get("random_phase", []):
			if not ch.phases.has(target):
				errors.append("%s: random_phase apunta a fase inexistente '%s'" % [sl.get("id", "?"), target])
			elif int(ch.phases[target].get("duration", 0)) <= 0:
				errors.append("%s: random_phase requiere fase temporal '%s'" % [sl.get("id", "?"), target])

	var script_files = cj.get("scripts", [])
	if typeof(script_files) == TYPE_ARRAY:
		if script_files.size() > MAX_SCRIPT_FILES:
			errors.append("Demasiados archivos de script (máximo %d)" % MAX_SCRIPT_FILES)
		else:
			for sf in script_files:
				var srel := str(sf)
				if not _safe_path(srel):
					errors.append("Ruta de script no permitida: %s" % srel)
					continue
				var sdata = _read_json(pack, srel)
				if sdata == null:
					errors.append("No se pudo leer el script %s" % srel)
					continue
				ch.scripts.append_array(_norm_rules(sdata, perms, errors))
			if ch.scripts.size() > MAX_RULES:
				errors.append("Demasiadas reglas de script en total (máximo %d)" % MAX_RULES)
	var stage_files = cj.get("stages", [])
	if typeof(stage_files) == TYPE_ARRAY:
		if stage_files.size() > StageDB.MAX_STAGES_PER_PACK:
			errors.append("Demasiados escenarios en el paquete (máximo %d)" % StageDB.MAX_STAGES_PER_PACK)
		else:
			for stf in stage_files:
				var strel := str(stf)
				if not _safe_path(strel):
					errors.append("Ruta de escenario no permitida: %s" % strel)
					continue
				var stdata = _read_json(pack, strel)
				if stdata == null:
					errors.append("No se pudo leer el escenario %s" % strel)
					continue
				var st_errs: Array = []
				var st: Dictionary = StageDB.normalize(stdata, strel, st_errs)
				errors.append_array(st_errs)
				if not st.is_empty():
					ch.stage_defs.append(st)
	if errors.size() > 0:
		return _err(errors[0] + ("  (+%d más)" % (errors.size() - 1) if errors.size() > 1 else ""))

	var ppath := str(cj.get("portrait", "assets/portraits/profile.png"))
	var has_portrait: bool = _safe_path(ppath) and pack.has(ppath)
	if has_portrait and not lazy_portrait:
		ch.portrait = pack.texture(ppath)
		if ch.portrait == null:
			warnings.append("No se pudo leer el retrato; se usará uno genérico")
	elif not has_portrait:
		warnings.append("Sin retrato; se usará uno genérico")
	ch.portrait_path = ppath if has_portrait and (lazy_portrait or ch.portrait != null) else ""
	ch.skins = _norm_skins(cj, pack, ch.portrait_path, ch, warnings)
	ch["presentation"] = _norm_presentation(cj.get("presentation", null), warnings)
	var mus := str(cj.get("music", ""))
	if mus != "" and _asset_ok(pack, mus, AUDIO_EXTS, MAX_MUSIC_BYTES, "música", warnings):
		ch.music = mus
	ch["build_warnings"] = warnings.duplicate()
	return {"ok": true, "character": ch, "warnings": warnings, "error": ""}

## Presentation data never executes combat or arbitrary package code.
## Offsets are relative to the legal round spawn, x is local to facing.
func _norm_presentation(raw, warnings: Array) -> Dictionary:
	if raw == null:
		return {}
	if typeof(raw) != TYPE_DICTIONARY:
		warnings.append("presentation debe ser un objeto; se usará la entrada automática")
		return {}
	var preset := str(raw.get("preset", "auto"))
	if not ["auto", "walk", "drop", "portal", "dash", "pose"].has(preset):
		warnings.append("presentation.preset desconocido; se usa auto")
		preset = "auto"
	var duration := int(_num(raw, "duration", 60, 600, 150, "presentation", warnings, true))
	var out := {"preset": preset, "duration": duration, "title": str(raw.get("title", "")).left(64),
		"color": _color(raw.get("color", ""), Color("#76cfff")),
		"zoom": _num(raw, "zoom", 1.05, 3.5, 2.1, "presentation", warnings, true), "timeline": []}
	var seq = raw.get("timeline", [])
	if typeof(seq) != TYPE_ARRAY:
		warnings.append("presentation.timeline debe ser una lista; se usará el preset")
		return out
	if seq.size() > 16:
		warnings.append("presentation.timeline admite hasta 16 puntos; se ignorará la lista")
		return out
	var last := -1
	var valid: Array = []
	for item in seq:
		if typeof(item) != TYPE_DICTIONARY:
			warnings.append("presentation.timeline: punto inválido; se usará el preset")
			return out
		var at := int(_num(item, "at", 0, duration, 0, "presentation.timeline", warnings, true))
		if at <= last or (last == -1 and at != 0):
			warnings.append("presentation.timeline: empieza en 0 y usa tiempos crecientes")
			return out
		var pose := str(item.get("pose", "intro"))
		if not ["intro", "walk", "air", "attack", "idle", "guard"].has(pose):
			warnings.append("presentation.timeline: pose desconocida; se usa idle")
			pose = "idle"
		var fx := str(item.get("fx", "none"))
		if not ["none", "aura", "burst", "ring"].has(fx):
			warnings.append("presentation.timeline: efecto desconocido; se ignora")
			fx = "none"
		valid.append({"at": at, "x": _num(item, "x", -300, 300, 0, "presentation.timeline", warnings, true),
			"y": _num(item, "y", -290, 0, 0, "presentation.timeline", warnings, true),
			"zoom": _num(item, "zoom", 1.05, 3.5, out.zoom, "presentation.timeline", warnings, true),
			"pose": pose, "fx": fx})
		last = at
	if not valid.is_empty():
		if last < duration:
			valid.append({"at": duration, "x": 0.0, "y": 0.0, "zoom": out.zoom, "pose": "idle", "fx": "none"})
		else:
			valid[-1].x = 0.0
			valid[-1].y = 0.0
			valid[-1].pose = "idle"
		out.timeline = valid
	return out


func _norm_effects(list, label: String, errors: Array) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for e in list:
		if typeof(e) != TYPE_DICTIONARY or not e.has("type"):
			errors.append("%s: efecto inválido" % label)
			continue
		out.append({
			"type": str(e.type),
			"duration": int(_num(e, "duration", 1, 900, 60, label + " efecto", errors, str(e.type) == "webbed")),
			"strength": _num(e, "strength", 0.0, 50.0, 1.0, label + " efecto", errors),
		})
	return out


func _norm_attack(a: Dictionary, slot: String, errors: Array, allow_cycle: bool = true) -> Dictionary:
	var label := slot
	var kind := str(a.get("kind", "melee"))
	if kind != "melee" and kind != "projectile" and kind != "spawn":
		errors.append("%s: 'kind' debe ser melee, projectile o spawn" % label)
		kind = "melee"
	var sp = a.get("spawn", null)
	var no_damage_ok: bool = kind == "spawn" and typeof(sp) == TYPE_DICTIONARY and str(sp.get("entity", "")) == "barrier"
	var max_dmg := 900.0 if slot == "ulti" else 400.0
	var dmg: Array = []
	var raw = a.get("damage", [])
	if typeof(raw) != TYPE_ARRAY:
		raw = []
	for e in raw:
		if typeof(e) != TYPE_DICTIONARY or not e.has("type"):
			errors.append("%s: entrada de daño inválida" % label)
			continue
		dmg.append({"type": str(e.type), "amount": _num(e, "amount", 0.0, max_dmg, 0.0, label + " daño", errors)})
	if dmg.is_empty() and not no_damage_ok:
		errors.append("%s: debe declarar al menos un daño" % label)

	var out := {
		"id": str(a.get("id", slot)),
		"slot": slot,
		"name": str(a.get("name", slot)).substr(0, 32),
		"kind": kind,
		"startup": int(_num(a, "startup", 1, 120, 8, label, errors)),
		"active": int(_num(a, "active", 1, 60, 3, label, errors)),
		"recovery": int(_num(a, "recovery", 1, 180, 12, label, errors)),
		"cooldown": int(_num(a, "cooldown", 0, 1800, 0, label, errors)),
		"cost": _num(a, "cost", 0.0, 300.0, 0.0, label, errors),
		"gain": _num(a, "gain", 0.0, 100.0, 7.0, label, errors),
		"beam": bool(a.get("beam", false)),
		"damage": dmg,
		"ignore_guard": (kind == "projectile" or (slot == "ulti" and _perms.has("damage"))) and a.get("ignore_guard") == true,
		"hitstun": int(_num(a, "hitstun", 4, 120, 16, label, errors)),
		"telekinesis": kind == "melee" and a.get("telekinesis") == true,
		"timestop": int(_num(a, "timestop", 0, 240, 0, label, errors)),
		"phase": str(a.get("phase", "")).substr(0, 24),
		"counter": int(_num(a, "counter", 0, 60, 0, label, errors)),
		"counter_mult": _num(a, "counter_mult", 1.0, 5.0, 2.0, label, errors),
		"rewind": _num(a, "rewind", 0.0, 6.0, 0.0, label, errors),
		"rewind_heal": _num(a, "rewind_heal", 0.0, 1.0, 0.35, label, errors),
		"hitstop": int(_num(a, "hitstop", 0, 30, 6, label, errors)),
		"lunge": _num(a, "lunge", -20.0, 20.0, 0.0, label, errors),
		"max_hits": int(_num(a, "max_hits", 1, 12, 1, label, errors)),
		"rehit": int(_num(a, "rehit", 1, 60, 8, label, errors)),
		"effects": _norm_effects(a.get("effects", []), label, errors),
		"self_effects": _norm_effects(a.get("self_effects", []), label, errors),
		"knockback": Vector2(4, -3),
		"hitbox": Rect2(20, -100, 80, 50),
		"projectile": {},
		"spawn": {},
		"color": _color(a.get("color", ""), Color("#ffffff")),
	}
	# Dos modificadores explícitos del lunge normal. Los ataques antiguos
	# conservan exactamente sus claves y comportamiento de movimiento.
	for flag in ["air_lunge", "lunge_stop_on_hit"]:
		if a.has(flag):
			if typeof(a[flag]) != TYPE_BOOL:
				errors.append(label + ": " + flag + " debe ser booleano")
			elif a[flag]:
				if kind != "melee" or out.lunge == 0.0 or out.beam or a.has("arc_slam"):
					errors.append(label + ": " + flag + " requiere melee con lunge distinto de cero, sin beam ni arc_slam")
				else:
					out[flag] = true
	# Rayo continuo genérico: solo el nuevo objeto habilita esta ruta.
	# Los rayos antiguos conservan sus controladores y sus tiempos.
	if a.has("beam_config"):
		var raw_beam = a.beam_config
		if typeof(raw_beam) != TYPE_DICTIONARY or kind != "melee" or typeof(a.get("beam")) != TYPE_BOOL or not out.beam:
			errors.append(label + ": beam_config requiere un objeto, kind melee y beam: true")
		elif a.has("arc_slam") or a.has("copy_on_hit") or a.has("mirror_stats") or a.has("ultimate_special") or out.telekinesis:
			errors.append(label + ": beam_config no se combina con agarre, absorción, copia total ni telequinesis/especiales")
		else:
			out["beam_config"] = {
				"origin_x": _num(raw_beam, "origin_x", 0.0, 400.0, 20.0, label + " beam_config", errors, true),
				"origin_y": _num(raw_beam, "origin_y", -400.0, 40.0, -90.0, label + " beam_config", errors, true),
				"range": _num(raw_beam, "range", 20.0, 2000.0, 1400.0, label + " beam_config", errors, true),
				"thickness": _num(raw_beam, "thickness", 2.0, 100.0, 18.0, label + " beam_config", errors, true),
				"interval": int(_num(raw_beam, "interval", 1, 180, 15, label + " beam_config", errors, true)),
			}
			# Estética optativa: nunca modifica la geometría, los pulsos o el daño.
			if raw_beam.has("visual_style"):
				if typeof(raw_beam.visual_style) != TYPE_STRING or raw_beam.visual_style not in ["energy", "ice"]:
					errors.append(label + ": beam_config.visual_style debe ser energy o ice")
				elif raw_beam.visual_style == "ice":
					out.beam_config.visual_style = "ice"
			if raw_beam.has("energy_per_tick"):
				out.beam_config.energy_per_tick = _num(raw_beam, "energy_per_tick", 0.01, 300.0, 0.5, label + " beam_config", errors, true)
				if a.has("gain") and float(out.gain) != 0.0:
					errors.append(label + ": energy_per_tick exige gain: 0")
				out.cost = 0.0 # coste original es fallback de motores anteriores
				out.gain = 0.0
			out.active = int(_num(a, "active", 1, 180, 60, label, errors, true))
			out.max_hits = int(_num(a, "max_hits", 1, 12, 1, label, errors, true))
			out.rehit = int(_num(a, "rehit", 1, 180, 8, label, errors, true))
	var special := str(a.get("ultimate_special", ""))
	if special != "":
		if slot != "ulti" or not ULTIMATE_SPECIAL_PERMS.has(special):
			errors.append(label + ": ultimate_special inválido")
		else:
			for perm in ULTIMATE_SPECIAL_PERMS[special]:
				if not _perms.has(perm):
					errors.append(label + ": ultimate_special requiere " + perm)
			if special in ["illusions", "soul_drain"] and kind != "spawn":
				errors.append(label + ": la habilidad requiere kind spawn")
			elif special not in ["illusions", "soul_drain", "meteor_rain"] and kind != "melee":
				errors.append(label + ": la habilidad requiere kind melee")
			elif special == "meteor_rain" and kind != "projectile":
				errors.append(label + ": meteor_rain requiere kind projectile")
			out["ultimate_special"] = special
			if special == "planetary_blast":
				out["blast_bonus"] = _num(a, "blast_bonus", -300.0, 300.0, 0.0, label, errors)
	if special == "serious_punch":
		if out.max_hits != 1 or out.beam or out.ignore_guard or a.has("arc_slam") or a.has("copy_on_hit") or a.has("mirror_stats"):
			errors.append(label + ": serious_punch requiere un único contacto cuerpo a cuerpo sin penetración ni agarre")
	var backdrop := str(a.get("attack_backdrop", ""))
	if backdrop != "":
		if not _perms.has("visual") or not backdrop in ["speedlines", "impact"]:
			errors.append(label + ": attack_backdrop requiere visual y un estilo speedlines o impact")
		else:
			out["attack_backdrop"] = backdrop
	var visual_key := str(a.get("visual_key", ""))
	if visual_key != "":
		if not ATTACK_VARIANT_KEYS.has(visual_key):
			errors.append(label + ": visual_key no reconocido")
		else:
			out["visual_key"] = visual_key
	if a.has("random_phase"):
		var pool = a.random_phase
		if typeof(pool) != TYPE_ARRAY or pool.is_empty() or pool.size() > 16 or slot != "ulti" or kind != "melee" or out.beam or a.has("mirror_stats") or a.has("random_roster") or a.has("copy_on_hit") or a.has("arc_slam") or a.has("ultimate_special") or a.has("cycle") or out.phase != "":
			errors.append(label + ": random_phase requiere 1..16 fases internas en ulti melee, sin otra transformación")
		elif not _perms.has("phase") or not _perms.has("visual"):
			errors.append(label + ": random_phase requiere phase y visual")
		else:
			var ids: Array[String] = []
			var rx := RegEx.new()
			rx.compile("^[a-z0-9_]{2,24}$")
			for id in pool:
				if typeof(id) != TYPE_STRING or id == "base" or rx.search(str(id)) == null or ids.has(id):
					errors.append(label + ": random_phase contiene id inválido o repetido")
				else:
					ids.append(id)
			out["random_phase"] = ids
	if a.has("random_roster"):
		var roster = a.random_roster
		if typeof(roster) != TYPE_DICTIONARY or slot != "ulti" or kind != "melee" or out.beam or a.has("mirror_stats") or a.has("copy_on_hit") or a.has("arc_slam") or a.has("ultimate_special") or a.has("cycle") or out.phase != "":
			errors.append(label + ": random_roster requiere ulti melee sin otro mecanismo de transformación")
		elif not _perms.has("phase") or not _perms.has("visual"):
			errors.append(label + ": random_roster requiere phase y visual")
		else:
			out["random_roster"] = {"duration": int(_num(roster, "duration", 1, 1800, 1800, label, errors, true))}
	if a.has("mirror_stats"):
		var mirror = a.mirror_stats
		if typeof(mirror) != TYPE_DICTIONARY or slot != "ulti" or kind != "melee" or a.has("copy_on_hit") or a.has("arc_slam"):
			errors.append(label + ": mirror_stats requiere ulti melee sin otra copia o agarre")
		elif not _perms.has("phase") or not _perms.has("visual"):
			errors.append(label + ": mirror_stats requiere phase y visual")
		else:
			out["mirror_stats"] = {"boost": _num(mirror, "boost", 1.0, 1.15, 1.15, label, errors, true)}
	if a.has("copy_on_hit"):
		var copy = a.copy_on_hit
		if typeof(copy) != TYPE_DICTIONARY or kind != "melee" or out.max_hits != 1 or a.has("arc_slam"):
			errors.append(label + ": copy_on_hit requiere un objeto y un golpe cuerpo a cuerpo único")
		elif not _perms.has("phase"):
			errors.append(label + ": copy_on_hit requiere el permiso phase")
		elif bool(copy.get("head", false)) and not _perms.has("visual"):
			errors.append(label + ": copy_on_hit.head requiere el permiso visual")
		else:
			out["copy_on_hit"] = {"duration": int(_num(copy, "duration", 1, 1800, 1800, label, errors, true)), "head": bool(copy.get("head", false))}
	if a.has("arc_slam"):
		var arc = a.arc_slam
		if typeof(arc) != TYPE_DICTIONARY or kind != "melee" or out.beam or out.max_hits != 1:
			errors.append(label + ": arc_slam requiere un objeto y un golpe cuerpo a cuerpo único")
		elif not _perms.has("movement"):
			errors.append(label + ": arc_slam requiere el permiso movement")
		else:
			var hover_end: bool = arc.get("hover_end") == true
			out["arc_slam"] = {
				"frames": int(_num(arc, "frames", 12, 360 if hover_end else 90, 36, label, errors, true)),
				"hover_end": hover_end,
				"drop_frames": int(_num(arc, "drop_frames", 8, 60, 18, label, errors, true)),
				"height": _num(arc, "height", 30, 400, 220, label, errors, true),
				"distance": _num(arc, "distance", 0, 600, 240, label, errors, true),
				"speed": _num(arc, "speed", 0, 60, 32, label, errors, true),
			}
	if out.phase != "" and not _perms.has("phase"):
		errors.append("%s usa 'phase' pero el manifiesto no declara el permiso 'phase'" % label)
	if out.rewind > 0.0 and not _perms.has("heal"):
		errors.append("%s usa 'rewind' pero el manifiesto no declara el permiso 'heal'" % label)
	if out.telekinesis and not _perms.has("movement"):
		errors.append("%s requiere movement para telequinesis" % label)
	if out.timestop > 0 and not _perms.has("time"):
		errors.append("%s usa 'timestop' pero el manifiesto no declara el permiso 'time'" % label)
	var kb = a.get("knockback", {})
	if typeof(kb) == TYPE_DICTIONARY:
		out.knockback = Vector2(_num(kb, "x", -25.0, 25.0, 4.0, label + " knockback", errors), _num(kb, "y", -25.0, 25.0, -3.0, label + " knockback", errors))
	if kind == "melee":
		var hb = a.get("hitbox", null)
		if typeof(hb) != TYPE_DICTIONARY:
			if not out.has("beam_config"):
				errors.append("%s: falta 'hitbox'" % label)
		else:
			out.hitbox = Rect2(
				_num(hb, "x", -400.0, 400.0, 20.0, label + " hitbox", errors),
				_num(hb, "y", -400.0, 50.0, -100.0, label + " hitbox", errors),
				_num(hb, "w", 4.0, 400.0, 80.0, label + " hitbox", errors),
				_num(hb, "h", 4.0, 400.0, 50.0, label + " hitbox", errors))
	elif kind == "projectile":
		var pj = a.get("projectile", null)
		if typeof(pj) != TYPE_DICTIONARY:
			errors.append("%s: falta 'projectile'" % label)
		else:
			out.projectile = _norm_projectile(pj, out.color, label, errors)
	else:
		if typeof(sp) != TYPE_DICTIONARY:
			errors.append("%s: falta 'spawn'" % label)
		else:
			if not _perms.has("spawn"):
				errors.append("%s usa 'spawn' pero el manifiesto no declara el permiso 'spawn'" % label)
			out.spawn = _norm_spawn(sp, out, label, errors)
	if a.has("cycle_weights") and not a.has("cycle"):
		errors.append(label + ": cycle_weights requiere cycle")
	var mode := str(a.get("cycle_mode", "ordered"))
	if a.has("cycle_mode") and (not a.has("cycle") or mode not in ["ordered", "random", "ordered_bonus"]):
		errors.append(label + ": cycle_mode debe ser ordered, random u ordered_bonus y requiere cycle")
	if a.has("cycle_bonus_chance") and (mode != "ordered_bonus" or not a.has("cycle")):
		errors.append(label + ": cycle_bonus_chance requiere cycle_mode ordered_bonus")
	if mode == "ordered_bonus" and not a.has("cycle_bonus_chance"):
		errors.append(label + ": ordered_bonus requiere cycle_bonus_chance (0..1)")
	if a.has("cycle"):
		var raw_cycle = a.cycle
		if not allow_cycle or typeof(raw_cycle) != TYPE_ARRAY or raw_cycle.is_empty() or raw_cycle.size() > 7:
			errors.append(label + ": cycle debe contener 1..7 variantes sin ciclos anidados")
		else:
			var options: Array = [out.duplicate(true)]
			for variant in raw_cycle:
				if typeof(variant) != TYPE_DICTIONARY:
					errors.append(label + ": variante inválida")
					continue
				var normalized := _norm_attack(variant, slot, errors, false)
				options.append(normalized)
			for variant in options:
				if variant.has("mirror_stats") or variant.has("random_roster") or variant.has("random_phase") or variant.has("copy_on_hit") or str(variant.get("phase", "")) != "":
					errors.append(label + ": cycle no se combina con transformaciones ni absorción")
			out["cycle"] = options
			out["_cycle_index"] = 0
			out["cycle_mode"] = mode
			if mode == "ordered_bonus":
				# The primary and preceding variants are normal; the last is
				# the bonus. The next normal index is independent of the offer.
				if options.size() < 3:
					errors.append(label + ": ordered_bonus requiere al menos dos ataques normales y uno extra al final")
				var chance = a.get("cycle_bonus_chance", null)
				if typeof(chance) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(chance)) or float(chance) < 0.0 or float(chance) > 1.0:
					errors.append(label + ": cycle_bonus_chance debe ser un número 0..1")
				else:
					out["cycle_bonus_chance"] = float(chance)
				out["_cycle_normal_index"] = 0
			if a.has("cycle_weights"):
				var weights = a.cycle_weights
				if out.cycle_mode != "random" or typeof(weights) != TYPE_ARRAY or weights.size() != options.size():
					errors.append(label + ": cycle_weights requiere una ponderación por variante aleatoria")
				else:
					var validated: Array = []
					for weight in weights:
						if typeof(weight) not in [TYPE_INT, TYPE_FLOAT] or float(weight) < 1 or float(weight) > 10000 or float(weight) != floorf(float(weight)):
							errors.append(label + ": cycle_weights requiere enteros 1..10000")
						else:
							validated.append(int(weight))
					if validated.size() == options.size():
						out["cycle_weights"] = validated
	return out


func _norm_projectile(pj: Dictionary, fallback: Color, label: String, errors: Array) -> Dictionary:
	var result := {
		"speed": _num(pj, "speed", 1.0, 30.0, 10.0, label + " proyectil", errors),
		"lifetime": int(_num(pj, "lifetime", 1, 300, 80, label + " proyectil", errors)),
		"w": _num(pj, "w", 4.0, 240.0, 30.0, label + " proyectil", errors),
		"h": _num(pj, "h", 4.0, 240.0, 30.0, label + " proyectil", errors),
		"spawn_x": _num(pj, "spawn_x", -100.0, 200.0, 50.0, label + " proyectil", errors),
		"spawn_y": _num(pj, "spawn_y", -250.0, 0.0, -80.0, label + " proyectil", errors),
		"vy": _num(pj, "vy", -10.0, 10.0, 0.0, label + " proyectil", errors),
		"pierce": bool(pj.get("pierce", false)),
		"burst_count": int(_num(pj, "burst_count", 1, 24, 1, label + " proyectil", errors, true)),
		"spread_degrees": _num(pj, "spread_degrees", 0.0, 60.0, 0.0, label + " proyectil", errors, true),
		"homing_ticks": int(_num(pj, "homing_ticks", 0, 600, 0, label, errors)),
		"barrel_gap": _num(pj, "barrel_gap", 0, 60, 0, label, errors),
		"align_velocity": bool(pj.get("align_velocity", false)),
		"steerable": bool(pj.get("steerable", false)),
		"turn_rate": _num(pj, "turn_rate", 0.0, 0.5, 0.08, label + " proyectil", errors),
		"color": _color(pj.get("color", ""), fallback),
	}
	# Opt-in: both fields are mandatory and strictly bounded. The usual
	# projectile dimensions remain untouched for legacy character packages.
	if pj.has("growth_ticks") or pj.has("growth_start"):
		var ticks = pj.get("growth_ticks")
		var start = pj.get("growth_start")
		var valid_ticks: bool = typeof(ticks) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(ticks)) and float(ticks) == floorf(float(ticks)) and float(ticks) >= 1.0 and float(ticks) <= 120.0
		var valid_start: bool = typeof(start) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(start)) and float(start) >= 0.1 and float(start) <= 1.0
		if not valid_ticks or not valid_start:
			errors.append(label + ": projectile requiere growth_ticks entero 1..120 y growth_start numérico 0.1..1")
		elif float(result.w) > 240.0 or float(result.h) > 240.0:
			errors.append(label + ": projectile con crecimiento requiere w/h finales <= 240")
		else:
			result["growth_ticks"] = int(ticks)
			result["growth_start"] = float(start)
	if pj.has("clashable"):
		if typeof(pj.clashable) != TYPE_BOOL:
			errors.append(label + ": projectile.clashable debe ser booleano")
		else:
			result["clashable"] = pj.clashable
	return result


## Entidades dinámicas (torreta, muro, trampa, zona, invocación). Todos los
## valores están acotados para que un mod no pueda saturar la partida.
func _norm_spawn(sp: Dictionary, atk: Dictionary, label: String, errors: Array) -> Dictionary:
	var lb := label + " spawn"
	var ent := str(sp.get("entity", ""))
	if not ENTITY_TYPES.has(ent):
		errors.append("%s: 'entity' debe ser turret, barrier, trap, zone o summon" % lb)
		ent = "zone"
	var out := {
		"entity": ent,
		"hex": ent == "zone" and sp.get("hex") == true,
		"solid": ent == "barrier" and bool(sp.get("solid", sp.get("persistent", false))),
		"stackable": ent == "barrier" and bool(sp.get("stackable", sp.get("solid", sp.get("persistent", false)))),
		"persistent": ent in ["barrier", "summon"] and bool(sp.get("persistent", false)),
		"fighter_ai": ent == "summon" and (bool(sp.get("persistent", false)) or sp.get("temporary_pilot", false) == true) and bool(sp.get("fighter_ai", false)),
		"target_summons": ent in ["summon", "clone"] and bool(sp.get("target_summons", true)),
		"invulnerable": ent in ["summon", "clone"] and not bool(sp.get("persistent", false)) and bool(sp.get("invulnerable", false)),
		"animations": sp.animations.duplicate() if typeof(sp.get("animations")) == TYPE_DICTIONARY else {},
		"duration": int(_num(sp, "duration", 20, 900, 300, lb, errors)),
		"x": _num(sp, "x", -100.0, 600.0, 120.0, lb, errors),
		"w": _num(sp, "w", 10.0, 400.0, 60.0, lb, errors),
		"h": _num(sp, "h", 6.0, 300.0, 80.0, lb, errors),
		"hp": _num(sp, "hp", 1.0, 2000.0, 150.0, lb, errors),
		"interval": int(_num(sp, "interval", 5, 180, 40, lb, errors)),
		"arm": int(_num(sp, "arm", 0, 300, 20, lb, errors)),
		"range": _num(sp, "range", 100.0, 900.0, 500.0, lb, errors),
		"speed": _num(sp, "speed", 0.5, 12.0, 3.0, lb, errors),
		"max_alive": int(_num(sp, "max_alive", 1, 50, 1, lb, errors, true)),
		"count": int(_num(sp, "count", 1, 20, 1, lb, errors, true)),
		"spread": _num(sp, "spread", 20.0, 300.0, 80.0, lb, errors),
		"projectile": {},
		"color": _color(sp.get("color", ""), atk.color),
	}
	# Opt-in only: old finite companions keep the lightweight AI.
	if sp.has("temporary_pilot"):
		if typeof(sp.temporary_pilot) != TYPE_BOOL or (sp.temporary_pilot and (ent != "summon" or out.persistent or not out.fighter_ai or out.invulnerable)):
			errors.append(lb + ": temporary_pilot requiere summon temporal atacable con fighter_ai")
	if sp.has("flight"):
		if typeof(sp.flight) != TYPE_BOOL or (sp.flight and (not out.fighter_ai or not _perms.has("movement") or out.invulnerable)):
			errors.append(lb + ": flight requiere un summon fighter_ai atacable y permiso movement")
		elif sp.flight:
			out["flight"] = true
	# Legacy Gojo marks the field through its muryo self effect; no repack needed.
	var legacy_domain: bool = ent == "zone" and atk.slot == "ulti" and atk.self_effects.any(func(effect): return effect.type == "muryo")
	var domain: bool = legacy_domain or sp.get("domain") == true
	if sp.has("domain") and typeof(sp.domain) != TYPE_BOOL:
		errors.append(lb + ": domain debe ser booleano")
	if sp.has("domain_lock") and typeof(sp.domain_lock) != TYPE_BOOL:
		errors.append(lb + ": domain_lock debe ser booleano")
	if sp.has("domain_lock") and not domain:
		errors.append(lb + ": domain_lock requiere domain")
	if domain:
		if ent != "zone" or atk.slot != "ulti" or out.hex or out.count != 1 or out.max_alive != 1:
			errors.append(lb + ": domain requiere una única zona ulti sin hex")
		var locked: bool = legacy_domain or sp.get("domain_lock") == true
		if locked and not _perms.has("time"):
			errors.append(lb + ": domain_lock requiere time")
		for effect in atk.self_effects:
			if effect.type not in ["might", "haste", "armor", "muryo"]:
				errors.append(lb + ": domain.self_effects admite might, haste y armor")
		# Domain-specific limits remain bounded even though many ordinary stats
		# allow wider author values. One field per team, no copies.
		out.w = _num(sp, "w", 60.0, 1280.0, 400.0, lb, errors, true)
		out.h = _num(sp, "h", 60.0, 720.0, 300.0, lb, errors, true)
		out.duration = int(_num(sp, "duration", 20, 3600, 900, lb, errors, true))
		out.interval = int(_num(sp, "interval", 5, 600, 30, lb, errors, true))
		out.arm = int(_num(sp, "arm", 0, mini(300, out.duration - 1), 0, lb, errors, true))
		out["domain"] = true
		out["domain_lock"] = locked
		out["legacy_domain"] = legacy_domain
	if sp.has("ray"):
		var ray = sp.ray
		if typeof(ray) != TYPE_DICTIONARY or ent != "summon" or out.fighter_ai or out.invulnerable or atk.get("ignore_guard", false):
			errors.append(lb + ": ray requiere summon atacable sin fighter_ai ni penetración")
		else:
			out["ray"] = {
				"charge": int(_num(ray, "charge", 0, 180, 24, lb, errors, true)),
				"duration": int(_num(ray, "duration", 5, 180, 90, lb, errors, true)),
				"cooldown": int(_num(ray, "cooldown", 10, 300, 60, lb, errors, true)),
				"width": _num(ray, "width", 2.0, 32.0, 12.0, lb, errors, true),
				"origin_x": _num(ray, "origin_x", 0.0, 200.0, out.w * 0.35, lb, errors, true),
				"origin_y": _num(ray, "origin_y", -300.0, 0.0, -out.h * 0.7, lb, errors, true),
				"min_distance": _num(ray, "min_distance", 0.0, 180.0, 0.0, lb, errors, true),
			}
			if ray.has("melee"):
				var melee = ray.melee
				if typeof(melee) != TYPE_DICTIONARY:
					errors.append(lb + ": ray.melee debe ser un objeto")
				else:
					out.ray["melee"] = {
						"damage": _num(melee, "damage", 1.0, 100.0, 12.0, lb, errors, true),
						"reach": _num(melee, "reach", 4.0, 80.0, 16.0, lb, errors, true),
						"frames": int(_num(melee, "frames", 10, 60, 18, lb, errors, true)),
						"interval": int(_num(melee, "interval", 20, 180, 40, lb, errors, true)),
					}
	if ent in ["summon", "clone"]:
		out["ai"] = _norm_summon_ai(sp.get("ai", {}), out.has("ray"), lb, errors)
	elif sp.has("ai"):
		errors.append(lb + ": ai solo se admite para summon o clone")
	if ent == "turret":
		var pj = sp.get("projectile", null)
		if typeof(pj) != TYPE_DICTIONARY:
			errors.append("%s: la torreta necesita 'projectile'" % lb)
		else:
			out.projectile = _norm_projectile(pj, out.color, lb, errors)
			out.projectile.pierce = false
	# An opt-in single strike targets the current rival rather than a
	# static field. It cannot be multiplied, persisted, chained or made unblockable.
	if sp.has("targeted_strike"):
		if typeof(sp.targeted_strike) != TYPE_BOOL:
			errors.append(lb + ": targeted_strike debe ser booleano")
		elif sp.targeted_strike:
			if ent != "zone" or out.hex or out.get("domain", false) or out.count != 1 or out.max_alive != 1 or out.arm < 1 or out.duration <= out.arm or out.duration - out.arm > 60 or atk.max_hits != 1 or atk.get("ignore_guard", false):
				errors.append(lb + ": targeted_strike requiere una zona única, arm>0, duración visual 1..60 y un solo impacto bloqueable")
			else:
				out["targeted_strike"] = true
	if out.hex:
		out.w = clampf(out.w, 60.0, 800.0)
		out.h = out.w
	out.stackable = out.stackable and out.solid
	out.count = mini(out.count, out.max_alive)
	return out


## IA declarativa de acompañantes; no ejecuta código externo ni permite
## modificar estadísticas, asignar daño arbitrario o saltarse cooldowns.
func _norm_summon_ai(raw, has_ray: bool, lb: String, errors: Array) -> Dictionary:
	var out := {"mode": "engine", "target": "summons_first", "rules": []}
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append(lb + ": ai debe ser un objeto")
		return out
	var mode := str(raw.get("mode", "custom" if raw.has("rules") else "engine"))
	var target := str(raw.get("target", "summons_first"))
	if mode not in ["engine", "custom"]:
		errors.append(lb + ": ai.mode debe ser engine o custom")
	else:
		out.mode = mode
	if target not in ["summons_first", "nearest", "fighter"]:
		errors.append(lb + ": ai.target inválido")
	else:
		out.target = target
	var rules = raw.get("rules", [])
	if typeof(rules) != TYPE_ARRAY or rules.size() > 16:
		errors.append(lb + ": ai.rules requiere una lista de máximo 16 reglas")
		return out
	for rule in rules:
		if typeof(rule) != TYPE_DICTIONARY:
			errors.append(lb + ": regla ai inválida")
			continue
		var condition := str(rule.get("when", "always"))
		var action := str(rule.get("action", ""))
		if condition not in ["always", "near", "far", "low_hp", "threat", "owner_far", "target_airborne", "ray_ready", "ray_cooldown"]:
			errors.append(lb + ": condición ai desconocida: " + condition)
			continue
		if action not in ["attack", "approach", "retreat", "guard", "wait", "follow_owner", "ray"] or (action == "ray" and not has_ray):
			errors.append(lb + ": acción ai incompatible: " + action)
			continue
		if condition in ["ray_ready", "ray_cooldown"] and not has_ray:
			errors.append(lb + ": condición ai de rayo requiere spawn.ray")
			continue
		out.rules.append({"when": condition, "action": action,
			"distance": _num(rule, "distance", 0.0, 900.0, 120.0, lb + " ai", errors, true),
			"hp_ratio": _num(rule, "hp_ratio", 0.0, 1.0, 0.3, lb + " ai", errors, true)})
	return out


func _norm_guard(g: Dictionary, slot: String, errors: Array) -> Dictionary:
	if g.has("anchor") and typeof(g.anchor) != TYPE_BOOL:
		errors.append("%s: anchor debe ser booleano" % slot)
	var by := {}
	var raw = g.get("mitigation_by", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for k in raw.keys():
			by[str(k)] = clampf(_number_value(raw[k], 0.0, slot + " mitigation_by", errors), 0.0, 1.0)
	return {
		"id": str(g.get("id", slot)),
		"name": str(g.get("name", "Guardia")).substr(0, 32),
		"kind": "guard",
		"anchor": typeof(g.get("anchor")) == TYPE_BOOL and bool(g.get("anchor", false)),
		"reflect_energy": g.get("reflect_energy") == true,
		"reflect_damage_mult": _num(g, "reflect_damage_mult", 0.0, 1.0, 1.0, slot, errors),
		"reflect_delay_ticks": int(_num(g, "reflect_delay_ticks", 0, 60, 0, slot, errors, true)),
		"reflect_angle_degrees": _num(g, "reflect_angle_degrees", 0.0, 45.0, 0.0, slot, errors),
		"mitigation": _num(g, "mitigation", 0.0, 1.0, 0.6, slot, errors),
		"by": by,
		"parry_window": int(_num(g, "parry_window", 0, 20, 6, slot, errors)),
		"meter": _num(g, "meter", 20.0, 300.0, 100.0, slot, errors),
		"regen": _num(g, "regen", 0.0, 2.0, 0.4, slot, errors),
		"color": _color(g.get("color", ""), Color("#8fd3ff")),
		"cost": 0.0,
		"cooldown": 0,
	}


# ================================================================ assets por personaje
## Todo es opcional: un personaje sin skins/sonidos se dibuja con formas y suena en silencio.
## Los problemas de assets son AVISOS (se ignora el asset y se usa el de respaldo), nunca errores.

func _asset_ok(pack, rel: String, exts: Array, max_bytes: int, label: String, warnings: Array) -> bool:
	if not _safe_path(rel):
		warnings.append("%s: ruta no permitida (%s)" % [label, rel])
		return false
	if not exts.has(rel.get_extension().to_lower()):
		warnings.append("%s: formato no admitido (%s); usa %s" % [label, rel, "/".join(exts)])
		return false
	if not pack.has(rel):
		warnings.append("%s: no existe %s" % [label, rel])
		return false
	if pack.size_of(rel) > max_bytes:
		warnings.append("%s: %s pesa demasiado (máx %d KB)" % [label, rel, max_bytes / 1024])
		return false
	return true


## Animación: {"file", "frames", "fps", "loop"}. Hoja horizontal de `frames` cuadros iguales.
func _norm_anim(pack, a, label: String, loop_default: bool, warnings: Array):
	if typeof(a) == TYPE_STRING:
		a = {"file": a}
	if typeof(a) != TYPE_DICTIONARY:
		warnings.append("%s: animación inválida" % label)
		return null
	var file := str(a.get("file", ""))
	if not _asset_ok(pack, file, IMAGE_EXTS, MAX_IMAGE_BYTES, label, warnings):
		return null
	var tmp: Array = []
	var frames := int(_num(a, "frames", 1, MAX_FRAMES, 1, label, tmp))
	var fps := _num(a, "fps", 1, 60, 8, label, tmp)
	warnings.append_array(tmp)
	return {"file": file, "frames": frames, "fps": fps, "loop": bool(a.get("loop", loop_default))}


func _norm_anim_map(pack, raw, keys: Array, label: String, loop_for_all: bool, warnings: Array) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var aliases := {"shield": "guard", "defend": "guard", "defense": "guard", "idle": "idle", "walk": "walk", "airborne": "air", "jump": "air", "hurt": "hit", "death": "ko", "attack_1": "ataque_1", "attack_2": "ataque_2", "attack_3": "ataque_3", "ultimate": "ulti"}
	for k in raw.keys():
		var source_key := str(k).to_lower()
		var canonical := str(aliases.get(source_key, source_key))
		if not keys.has(canonical) and keys.has(source_key):
			canonical = source_key
		if not keys.has(canonical):
			warnings.append("%s: clave desconocida '%s'" % [label, str(k)])
			continue
		if out.has(canonical):
			warnings.append("%s: alias duplicado para '%s'; se conserva el primero" % [label, canonical])
			continue
		var loop := loop_for_all or LOOP_STATES.has(canonical)
		var a = _norm_anim(pack, raw[k], "%s.%s" % [label, str(k)], loop, warnings)
		if a != null:
			out[canonical] = a
	return out


## Zonas anatómicas de daño en coordenadas locales del luchador.
## El origen es el centro de los pies; x crece hacia la derecha e y hacia arriba.
func _norm_hurtboxes(raw, width: float, height: float, label: String, errors: Array) -> Array:
	var out: Array = []
	if raw == null:
		# Geometría anatómica automática para personajes antiguos, de sprites,
		# rig, stickman y code_visual. Mantiene medidas proporcionales al stats.width/height.
		var w := width
		var h := height
		var defaults := [
			{"part":"head", "x":-0.19*w, "y":-h, "w":0.38*w, "h":0.23*h},
			{"part":"neck", "x":-0.10*w, "y":-0.79*h, "w":0.20*w, "h":0.09*h},
			{"part":"torso", "x":-0.30*w, "y":-0.72*h, "w":0.60*w, "h":0.37*h},
			{"part":"arm_l", "x":-0.49*w, "y":-0.72*h, "w":0.22*w, "h":0.43*h},
			{"part":"arm_r", "x":0.27*w, "y":-0.72*h, "w":0.22*w, "h":0.43*h},
			{"part":"leg_l", "x":-0.25*w, "y":-0.37*h, "w":0.23*w, "h":0.30*h},
			{"part":"leg_r", "x":0.02*w, "y":-0.37*h, "w":0.23*w, "h":0.30*h},
			{"part":"foot_l", "x":-0.30*w, "y":-0.08*h, "w":0.28*w, "h":0.08*h},
			{"part":"foot_r", "x":0.02*w, "y":-0.08*h, "w":0.28*w, "h":0.08*h}
		]
		for part in defaults:
			out.append(part)
		return out
	if typeof(raw) != TYPE_ARRAY:
		errors.append("%s.hurtboxes debe ser una lista" % label)
		return out
	if raw.size() > 16:
		errors.append("%s.hurtboxes: máximo 16 partes anatómicas" % label)
	var names := {}
	for i in range(mini(raw.size(), 16)):
		var part = raw[i]
		if typeof(part) != TYPE_DICTIONARY:
			errors.append("%s.hurtboxes[%d] debe ser un objeto" % [label, i])
			continue
		var name := str(part.get("part", "part_%d" % i)).to_lower()
		if name.length() > 20 or not name.is_valid_identifier() or names.has(name):
			errors.append("%s.hurtboxes[%d]: nombre anatómico inválido o repetido" % [label, i])
			continue
		var prefix := "%s.hurtboxes.%s" % [label, name]
		var item := {
			"part": name,
			"x": _num(part, "x", -160.0, 160.0, -width * 0.5, prefix, errors),
			"y": _num(part, "y", -260.0, 40.0, -height, prefix, errors),
			"w": _num(part, "w", 2.0, 180.0, width, prefix, errors),
			"h": _num(part, "h", 2.0, 260.0, height, prefix, errors),
		}
		names[name] = true
		out.append(item)
	return out


## Rig 2D declarativo: hasta 24 huesos, padre anterior y poses angulares por estado.
func _norm_rig(raw, label: String, warnings: Array) -> Dictionary:
	var out := {"bones": [], "poses": {}, "clips": {}}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var source = raw.get("bones", [])
	if typeof(source) != TYPE_ARRAY or source.is_empty():
		return out
	if source.size() > 24:
		warnings.append("%s.rig: máximo 24 huesos; se ignoran los restantes" % label)
	var source_indices: Array[int] = []
	var valid_source_indices := {}
	for i in range(mini(source.size(), 24)):
		var bone = source[i]
		if typeof(bone) != TYPE_DICTIONARY:
			warnings.append("%s.rig: hueso %d inválido" % [label, i])
			continue
		var parent := int(clampf(_number_value(bone.get("parent", -1), -1.0, label + ".rig parent", warnings), -1000000.0, 1000000.0))
		if parent < -1 or parent >= i or (parent >= 0 and not valid_source_indices.has(parent)):
			warnings.append("%s.rig: el padre del hueso %d debe ser una raíz o un hueso anterior válido" % [label, i])
			continue
		var normalized_parent := int(valid_source_indices[parent]) if parent >= 0 else -1
		var item := {
			"name": str(bone.get("name", "bone_%d" % i)).substr(0, 24),
			"parent": normalized_parent,
			"attach": clampf(_number_value(bone.get("attach", 1.0), 1.0, label + ".rig attach", warnings), 0.0, 1.0),
			"length": _num(bone, "length", 4.0, 240.0, 24.0, label + ".rig bone", warnings),
			"width": _num(bone, "width", 1.0, 32.0, 6.0, label + ".rig bone", warnings),
			"angle": deg_to_rad(clampf(_number_value(bone.get("angle", 0.0), 0.0, label + ".rig angle", warnings), -180.0, 180.0)),
		}
		valid_source_indices[i] = out.bones.size()
		source_indices.append(i)
		out.bones.append(item)
	var poses = raw.get("poses", {})
	if typeof(poses) == TYPE_DICTIONARY:
		for state_name in poses.keys():
			var state_key := str(state_name).to_lower()
			if not ANIM_STATES.has(state_key) and not ATTACK_SLOTS.has(state_key) and state_key != "attack":
				warnings.append("%s.rig: pose desconocida '%s'" % [label, state_key])
				continue
			if typeof(poses[state_name]) != TYPE_ARRAY:
				warnings.append("%s.rig: pose '%s' debe ser una lista de ángulos" % [label, state_key])
				continue
			var angles: Array = []
			for i in range(out.bones.size()):
				var source_index: int = source_indices[i]
				var fallback: float = rad_to_deg(float(out.bones[i].angle))
				var degrees: float = fallback
				if source_index < poses[state_name].size():
					degrees = clampf(_number_value(poses[state_name][source_index], fallback, label + ".rig pose", warnings), -180.0, 180.0)
				angles.append(deg_to_rad(degrees))
			out.poses[state_key] = angles
	var clips = raw.get("clips", {})
	if typeof(clips) == TYPE_DICTIONARY:
		for state_key in clips:
			if not ANIM_STATES.has(state_key) and not ATTACK_SLOTS.has(state_key) and state_key != "attack":
				warnings.append("%s.rig: clip desconocido '%s'" % [label, state_key])
				continue
			var clip = clips[state_key]
			if typeof(clip) != TYPE_DICTIONARY or typeof(clip.get("keys")) != TYPE_ARRAY or clip["keys"].size() < 2 or clip["keys"].size() > 32:
				warnings.append("%s.rig: clip '%s' necesita 2..32 claves" % [label, state_key])
				continue
			var keys: Array = []
			var previous := -1.0
			for frame in clip["keys"]:
				if typeof(frame) != TYPE_DICTIONARY or typeof(frame.get("angles")) != TYPE_ARRAY:
					break
				var at := _num(frame, "at", 0.0, 1.0, 0.0, label + ".rig clip", warnings, true)
				if at <= previous:
					break
				previous = at
				var angles: Array = []
				for i in range(out.bones.size()):
					var src: int = source_indices[i]
					var deg := rad_to_deg(float(out.bones[i].angle))
					if src < frame.angles.size():
						deg = clampf(_number_value(frame.angles[src], deg, label + ".rig clip angle", warnings), -180.0, 180.0)
					angles.append(deg_to_rad(deg))
				var offset := Vector2(_num(frame, "x", -200, 200, 0, label + ".rig clip x", warnings, true), _num(frame, "y", -200, 200, 0, label + ".rig clip y", warnings, true))
				keys.append({"at": at, "angles": angles, "offset": offset})
			if keys.size() != clip["keys"].size() or keys[0].at != 0.0 or keys.back().at != 1.0:
				warnings.append("%s.rig: clip '%s' debe cubrir 0..1 con claves crecientes" % [label, state_key])
				continue
			out.clips[state_key] = {"keys": keys, "ticks": int(_num(clip, "ticks", 1, 600, 60, label + ".rig clip ticks", warnings, true)), "loop": bool(clip.get("loop", false))}
	return out


## Piezas visuales modulares: cada pieza puede usar una hoja animada y unirse a un hueso.
## bone=-1 usa x/y locales desde los pies; bone>=0 sigue el extremo/porcentaje del hueso indicado.
func _norm_body_parts(raw, pack, label: String, warnings: Array) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		warnings.append("%s.body_parts debe ser una lista" % label)
		return out
	var ids := {}
	for i in range(mini(raw.size(), 16)):
		var part = raw[i]
		if typeof(part) != TYPE_DICTIONARY:
			warnings.append("%s.body_parts[%d] debe ser un objeto" % [label, i])
			continue
		var pid := str(part.get("id", "part_%d" % i)).to_lower()
		if pid.length() > 24 or not pid.is_valid_identifier() or ids.has(pid):
			warnings.append("%s.body_parts[%d]: id inválido o repetido" % [label, i])
			continue
		var bone := int(clampf(_number_value(part.get("bone", -1), -1.0, label + ".body_parts bone", warnings), -1000000.0, 1000000.0))
		if bone < -1 or bone >= 24:
			warnings.append("%s.body_parts.%s: bone debe estar entre -1 y 23" % [label, pid])
			bone = -1
		var plabel := "%s.body_parts.%s" % [label, pid]
		var item := {
			"id": pid,
			"bone": bone,
			"attach": _num(part, "attach", 0.0, 1.0, 1.0, plabel, warnings, true),
			"x": _num(part, "x", -300.0, 300.0, 0.0, plabel, warnings, true),
			"y": _num(part, "y", -300.0, 80.0, -60.0, plabel, warnings, true),
			"w": _num(part, "w", 2.0, 300.0, 24.0, plabel, warnings, true),
			"h": _num(part, "h", 2.0, 300.0, 24.0, plabel, warnings, true),
			"pivot_x": _num(part, "pivot_x", -300.0, 300.0, 0.0, plabel, warnings, true),
			"pivot_y": _num(part, "pivot_y", -300.0, 300.0, 0.0, plabel, warnings, true),
			"rotation": deg_to_rad(_num(part, "rotation", -180.0, 180.0, 0.0, plabel, warnings, true)),
			"scale": _num(part, "scale", 0.1, 4.0, 1.0, plabel, warnings, true),
			"z_index": int(_num(part, "z_index", -20.0, 20.0, 0.0, plabel, warnings, true)),
			"color": _color(part.get("color", ""), Color.WHITE),
			"anims": _norm_anim_map(pack, part.get("sprites", {}), ANIM_STATES + ATTACK_SLOTS + ["attack"], plabel + " sprites", false, warnings),
		}
		ids[pid] = true
		out.append(item)
	if raw.size() > 16:
		warnings.append("%s.body_parts: máximo 16 piezas; se ignoran las restantes" % label)
	return out


## Tamaño/alcance opcionales por skin. No se normalizan ni cambian las
## estadísticas del personaje: solo la geometría, que se materializa en
## una copia por luchador. Un objeto inválido se ignora por completo.
func _norm_skin_combat_geometry(raw, label: String, warnings: Array) -> Dictionary:
	if raw == null:
		return {}
	if typeof(raw) != TYPE_DICTIONARY or not raw.has("width") or not raw.has("height"):
		warnings.append(label + ".combat_geometry requiere width y height numéricos; se ignora")
		return {}
	var errors: Array = []
	var out := {
		"width": _num(raw, "width", 4.0, 280.0, 58.0, label + ".combat_geometry", errors, true),
		"height": _num(raw, "height", 4.0, 440.0, 120.0, label + ".combat_geometry", errors, true),
	}
	for axis in ["attack_scale_x", "attack_scale_y"]:
		if raw.has(axis):
			out[axis] = _num(raw, axis, 0.25, 4.0, 1.0, label + ".combat_geometry", errors, true)
	if not errors.is_empty():
		warnings.append_array(errors)
		return {}
	return out


func _scaled_skin_boxes(boxes: Array, sx: float, sy: float) -> Array:
	var out := boxes.duplicate(true)
	for box in out:
		box.x = float(box.x) * sx
		box.w = float(box.w) * sx
		box.y = float(box.y) * sy
		box.h = float(box.h) * sy
	return out


## Solamente las medidas de los ataques del luchador; no se escalan
## daño, velocidad, empuje, duración, tiempos ni entidades invocadas.
func _skin_attack_geometry(move: Dictionary, sx: float, sy: float) -> Dictionary:
	var out := move.duplicate(true)
	if move.has("hitbox"):
		var hb: Rect2 = move.hitbox
		out.hitbox = Rect2(
			clampf(hb.position.x * sx, -1600.0, 1600.0),
			clampf(hb.position.y * sy, -1600.0, 200.0),
			clampf(hb.size.x * sx, 1.0, 1600.0),
			clampf(hb.size.y * sy, 1.0, 1600.0))
	var pj: Dictionary = move.get("projectile", {})
	if not pj.is_empty():
		var q := pj.duplicate(false)
		q.spawn_x = clampf(float(pj.spawn_x) * sx, -400.0, 800.0)
		q.spawn_y = clampf(float(pj.spawn_y) * sy, -1000.0, 0.0)
		q.w = clampf(float(pj.w) * sx, 1.0, 960.0)
		q.h = clampf(float(pj.h) * sy, 1.0, 960.0)
		q.barrel_gap = clampf(float(pj.get("barrel_gap", 0.0)) * sy, 0.0, 240.0)
		out.projectile = q
	var beam: Dictionary = move.get("beam_config", {})
	if not beam.is_empty():
		var b := beam.duplicate(false)
		b.origin_x = clampf(float(beam.origin_x) * sx, 0.0, 1600.0)
		b.origin_y = clampf(float(beam.origin_y) * sy, -1600.0, 160.0)
		b.range = clampf(float(beam.range) * sx, 5.0, 8000.0)
		b.thickness = clampf(float(beam.thickness) * sy, 0.5, 400.0)
		out.beam_config = b
	if move.has("cycle"):
		var variants: Array = []
		for variant in move.cycle:
			variants.append(_skin_attack_geometry(variant, sx, sy))
		out.cycle = variants
	return out


## Usar solo desde datos canónicos de la forma, nunca desde una forma ya
## escalada. Las cajas explícitas de la skin están en coordenadas finales.
## La ruta antigua devuelve exactamente el mismo Dictionary.
func combat_data_for_skin(form: Dictionary, spec: Dictionary) -> Dictionary:
	var geometry: Dictionary = spec.get("combat_geometry", {})
	if geometry.is_empty() or form.get("skin_combat_geometry", false):
		return form
	var out := form.duplicate(false)
	var width := float(geometry.width)
	var height := float(geometry.height)
	var sx := width / maxf(1.0, float(form.w))
	var sy := height / maxf(1.0, float(form.h))
	out.w = width
	out.h = height
	out.hurtboxes = spec.hurtboxes.duplicate(true) if spec.get("hurtboxes_custom", false) else _scaled_skin_boxes(form.get("hurtboxes", []), sx, sy)
	var ax := float(geometry.get("attack_scale_x", clampf(sy, 0.25, 4.0)))
	var ay := float(geometry.get("attack_scale_y", clampf(sy, 0.25, 4.0)))
	var slots: Dictionary = form.slots.duplicate(false)
	if slots.has("escudo"):
		slots.escudo = slots.escudo.duplicate(true)
	for slot in ATTACK_SLOTS:
		if slots.has(slot):
			slots[slot] = _skin_attack_geometry(slots[slot], ax, ay)
	out.slots = slots
	out["skin_combat_geometry"] = true
	return out


func _norm_skins(cj: Dictionary, pack, base_portrait: String, ch: Dictionary, warnings: Array) -> Array:
	var out: Array = []
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{1,24}$")
	var raw = cj.get("skins", [])
	if typeof(raw) == TYPE_ARRAY:
		for s in raw:
			if out.size() >= MAX_SKINS:
				warnings.append("Máximo %d skins; se ignoran las demás" % MAX_SKINS)
				break
			if typeof(s) != TYPE_DICTIONARY:
				continue
			var sid := str(s.get("id", ""))
			var dup := false
			for o in out:
				if o.id == sid:
					dup = true
			if rx.search(sid) == null or dup:
				warnings.append("Skin con id inválido o repetido ('%s'); se ignora" % sid)
				continue
			var skin := {
				"id": sid,
				"name": str(s.get("name", sid)).substr(0, 24),
				"color": _color(s.get("color", ""), ch.color),
				"tint": _color(s.get("tint", ""), Color.WHITE),
				"portrait": base_portrait,
				"scale": 1.0,
				"anchor": Vector2.ZERO,
				"ko_result_animation": false,
				"anims": {}, "attacks": {}, "air_attacks": {}, "projectiles": {}, "entities": {}, "effects": {}, "props": {}, "rig": {}, "body_parts": [], "body_parts_hide_base": false, "hurtboxes": ch.get("hurtboxes", []).duplicate(true), "hurtboxes_custom": false,
			}
			# Herencia: una skin puede reutilizar las hojas de otra ("base") y cambiar solo el tinte, etc.
			var bid := str(s.get("base", ""))
			if bid != "":
				var found := false
				for o in out:
					if o.id == bid:
						found = true
						skin.portrait = o.portrait
						skin.scale = o.scale
						skin.anchor = o.anchor
						skin.ko_result_animation = bool(o.get("ko_result_animation", false))
						skin.anims = o.anims.duplicate()
						skin.attacks = o.attacks.duplicate()
						skin.air_attacks = o.air_attacks.duplicate()
						skin.projectiles = o.projectiles.duplicate()
						skin.entities = o.entities.duplicate()
						skin.effects = o.effects.duplicate()
						skin.props = o.props.duplicate()
						skin.rig = o.rig.duplicate(true)
						skin.body_parts = o.body_parts.duplicate(true)
						skin.body_parts_hide_base = o.body_parts_hide_base
						skin.hurtboxes = o.hurtboxes.duplicate(true)
						skin.hurtboxes_custom = o.hurtboxes_custom
					if o.has("combat_geometry"):
						skin["combat_geometry"] = o.combat_geometry.duplicate()
				if not found:
					warnings.append("Skin '%s': 'base' %s debe declararse antes" % [sid, bid])
			var lb := "skin " + sid
			var inherited_geometry: Dictionary = skin.get("combat_geometry", {})
			if s.has("combat_geometry"):
				skin.erase("combat_geometry")
				var normalized_geometry := _norm_skin_combat_geometry(s.combat_geometry, lb, warnings)
				if not normalized_geometry.is_empty():
					skin["combat_geometry"] = normalized_geometry
			var geometry: Dictionary = skin.get("combat_geometry", {})
			if s.has("ko_result_animation"):
				skin.ko_result_animation = s.get("ko_result_animation") == true
			var pr := str(s.get("portrait", ""))
			if pr != "" and _asset_ok(pack, pr, IMAGE_EXTS, MAX_IMAGE_BYTES, lb + " retrato", warnings):
				skin.portrait = pr
			var tmp: Array = []
			skin.scale = _num(s, "scale", 0.25, 4.0, skin.scale, lb, tmp)
			warnings.append_array(tmp)
			var anc = s.get("anchor", null)
			if typeof(anc) == TYPE_ARRAY and anc.size() == 2:
				skin.anchor = Vector2(clampf(_number_value(anc[0], 0.0, lb + " anchor", warnings), -200.0, 200.0), clampf(_number_value(anc[1], 0.0, lb + " anchor", warnings), -200.0, 200.0))
			skin.anims.merge(_norm_anim_map(pack, s.get("sprites", {}), ANIM_STATES + FLIGHT_SPRITE_STATES + ["intro"], lb + " sprites", false, warnings), true)
			skin.air_attacks.merge(_norm_anim_map(pack, s.get("air_attacks", {}), ATTACK_SLOTS + ATTACK_VARIANT_KEYS, lb + " air_attacks", false, warnings), true)
			skin.attacks.merge(_norm_anim_map(pack, s.get("attacks", {}), ATTACK_SLOTS + COPY_MOTIONS + ATTACK_VARIANT_KEYS + CARRY_ANIM_KEYS, lb + " attacks", false, warnings), true)
			skin.projectiles.merge(_norm_anim_map(pack, s.get("projectiles", {}), ATTACK_SLOTS + ATTACK_VARIANT_KEYS, lb + " projectiles", true, warnings), true)
			skin.entities.merge(_norm_anim_map(pack, s.get("entities", {}), ATTACK_SLOTS + ATTACK_VARIANT_KEYS, lb + " entities", true, warnings), true)
			skin.effects.merge(_norm_anim_map(pack, s.get("effects", {}), EFFECT_ANIM_KEYS + CINEMATIC_ART_KEYS, lb + " effects", true, warnings), true)
			skin.props.merge(_norm_anim_map(pack, s.get("props", {}), ["shield"], lb + " props", true, warnings), true)
			if s.has("rig"):
				skin.rig = _norm_rig(s.rig, lb, warnings)
			if s.has("body_parts"):
				skin.body_parts = _norm_body_parts(s.body_parts, pack, lb, warnings)
			if s.has("body_parts_hide_base"):
				skin.body_parts_hide_base = bool(s.body_parts_hide_base)
			if skin.body_parts_hide_base and skin.body_parts.is_empty():
				warnings.append("%s: body_parts_hide_base=true pero no hay piezas; se verá el personaje vacío" % lb)
			for body_part in skin.body_parts:
				var body_bone := int(body_part.get("bone", -1))
				if body_bone >= skin.rig.get("bones", []).size():
					warnings.append("%s.body_parts.%s: bone %d no existe en el rig; se usará x/y fijo" % [lb, body_part.id, body_bone])
			if s.has("hurtboxes"):
				skin.hurtboxes = _norm_hurtboxes(s.hurtboxes, float(geometry.get("width", ch.w)), float(geometry.get("height", ch.h)), lb, warnings)
				skin.hurtboxes_custom = true
			elif skin.hurtboxes_custom and inherited_geometry != geometry:
				# Una variante que hereda anatomía y cambia explícitamente de
				# tamaño ajusta esas cajas a la nueva escala una sola vez.
				var old_w := maxf(1.0, float(inherited_geometry.get("width", ch.w)))
				var old_h := maxf(1.0, float(inherited_geometry.get("height", ch.h)))
				skin.hurtboxes = _scaled_skin_boxes(skin.hurtboxes, float(geometry.get("width", ch.w)) / old_w, float(geometry.get("height", ch.h)) / old_h)
			out.append(skin)
	if out.is_empty():
		out.append({"id": "default", "name": "Clásica", "color": ch.color, "tint": Color.WHITE, "portrait": base_portrait,
			"scale": 1.0, "anchor": Vector2.ZERO, "anims": {}, "attacks": {}, "air_attacks": {}, "projectiles": {}, "entities": {}, "effects": {}, "props": {}, "rig": {}, "body_parts": [], "body_parts_hide_base": false, "hurtboxes": ch.get("hurtboxes", []).duplicate(true), "hurtboxes_custom": false})
	return out


## Empty, recognized events are audio-editor placeholders rather than missing
## engine functions. Keep metadata separate from the playable sound table.
func _empty_sound_slots(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in raw:
		var ev := str(key)
		if (SOUND_EVENTS.has(ev) or ATTACK_VARIANT_KEYS.has(ev) or CINEMATIC_AUDIO_KEYS.has(ev)) and typeof(raw[key]) == TYPE_ARRAY and raw[key].is_empty():
			out.append(ev)
	return out


func _norm_sounds(raw, pack, warnings: Array, budget: Array) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw.keys():
		var ev := str(k)
		if not SOUND_EVENTS.has(ev) and not ATTACK_VARIANT_KEYS.has(ev) and not CINEMATIC_AUDIO_KEYS.has(ev):
			warnings.append("sounds: evento desconocido '%s'" % ev)
			continue
		var v = raw[k]
		var paths: Array = v if typeof(v) == TYPE_ARRAY else [v]
		var list: Array = []
		for p in paths.slice(0, 8):     # hasta 8 variantes por evento (se elige una al azar)
			if budget[0] <= 0:
				warnings.append("sounds: máximo %d archivos de sonido" % MAX_SOUND_FILES)
				break
			if _asset_ok(pack, str(p), AUDIO_EXTS, MAX_AUDIO_BYTES, "sonido " + ev, warnings):
				list.append(str(p))
				budget[0] -= 1
		if not list.is_empty():
			out[ev] = list
	return out


# ---------------------------------------------------------------- carga diferida

func clear_cache() -> void:
	cancel_phase_prefetch()
	portrait_revision += 1
	_portrait_cache.clear()
	_skin_cache.clear()
	_sound_cache.clear()
	_audio_load_warnings.clear()
	_music_cache.clear()
	_global_music_cache.clear()
	_global_music_paths.clear()
	_bundled_zip_sizes.clear()
	_global_music_loaded = false


## Las miniaturas permanecen para el menú. Las hojas, fases y audios de combate
## se recargan bajo demanda al volver a luchar; no quedan residentes en selección.
func release_battle_resources() -> void:
	cancel_phase_prefetch()
	_skin_cache.clear()
	_sound_cache.clear()
	_music_cache.clear()
	_audio_load_warnings.clear()


## Orden estable: por z y, si coinciden, por orden original del paquete.
## El camino de una skin ya ordenada no asigna otra lista. No modifica el
## orden original, que también se usa para seleccionar accesorios copiables.
func body_parts_in_z_order(parts: Array) -> Array:
	var previous := -20
	var sorted := true
	for part in parts:
		var z := int(part.get("z_index", 0))
		if z < previous or z > 20:
			sorted = false
			break
		previous = z
	if sorted:
		return parts
	var ordered: Array = []
	for part in parts:
		var z := int(part.get("z_index", 0))
		if z < -20 or z > 20:
			continue
		var at := ordered.size()
		while at > 0 and int(ordered[at - 1].get("z_index", 0)) > z:
			at -= 1
		ordered.insert(at, part)
	return ordered


## Libera los recursos de todos los personajes salvo los indicados.
func trim_cache(keep_ids: Array) -> void:
	for cache in [_portrait_cache, _skin_cache]:
		for k in cache.keys():
			if not keep_ids.has(String(k).get_slice("/", 0)):
				cache.erase(k)
	for cache in [_sound_cache, _music_cache, _audio_load_warnings]:
		for k in cache.keys():
			if not keep_ids.has(k):
				cache.erase(k)


func _open_pack(ch: Dictionary):
	if ch.get("source") == "bundled":
		bundled_asset_open_count += 1
	var ref: Dictionary = ch.get("pack_ref", {})
	if ref.is_empty():
		return null
	if ref.kind == "dir":
		return DirPack.new(ref.path)
	var z := ZIPReader.new()
	if z.open(ref.path) != OK:
		return null
	var names := z.get_files()
	var bundled: bool = ch.get("source") == "bundled" and str(ref.path).begins_with(BUNDLED_DIR + "/")
	var sizes = _bundled_zip_sizes.get(ref.path) if bundled else null
	if sizes == null:
		sizes = _zip_sizes(ref.path)
	if sizes == null or names.size() > MAX_ENTRIES:
		z.close()
		return null
	var total := 0
	for entry in sizes.keys():
		var entry_size := int(sizes[entry])
		if entry_size > MAX_ENTRY_BYTES:
			z.close()
			return null
		total += entry_size
		if total > MAX_UNPACKED_BYTES:
			z.close()
			return null
	if bundled:
		_bundled_zip_sizes[ref.path] = sizes
	return ZipPack.new(z, names, sizes, str(ref.get("prefix", "")))


func skin_spec(ch: Dictionary, skin_id: String) -> Dictionary:
	for s in ch.skins:
		if s.id == skin_id:
			return s
	return ch.skins[0]


func skin_index(ch: Dictionary, skin_id: String) -> int:
	for i in range(ch.skins.size()):
		if ch.skins[i].id == skin_id:
			return i
	return 0


## La selección, la presentación y el luchador resuelven exactamente la misma skin.
func phase_skin_id(ch: Dictionary, phase_id: String, selected_skin: String = "") -> String:
	var phase: Dictionary = ch.get("phases", {}).get(phase_id, {})
	var wanted := str(phase.get("skin_id", selected_skin))
	return str(skin_spec(ch, wanted).id)


## Plan bounded to the battle's two fighters: base and chosen initial form
## always win, then at most the existing four-skin TV cache budget in total.
## A fighter with one alternate form (e.g. Esmeralda) gets priority over a
## many-form roster. Nothing here opens a ZIP or decodes a texture.
func match_skin_plan(choices: Array) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var seen := {}
	var groups: Array[Array] = []
	for choice in choices:
		var ch = characters.get(str(choice[0]), null)
		if ch == null:
			continue
		var selected := str(skin_spec(ch, str(choice[1])).id)
		var phase_id := str(choice[2])
		var initial := phase_skin_id(ch, phase_id, selected)
		for sid in [selected, initial]:
			var key := "%s/%s" % [ch.id, sid]
			if not seen.has(key):
				seen[key] = true
				plan.append({"id": str(ch.id), "skin": sid, "key": key, "name": str(ch.name), "required": true})
		# Prefer targets reachable from the selected form's skills and scripts.
		var slots: Dictionary = ch.slots.duplicate()
		if phase_id != "base":
			slots.merge(ch.get("phases", {}).get(phase_id, {}).get("slots", {}), true)
		var phase_order: Array = []
		for slot in ["ulti", "ataque_1", "ataque_2", "ataque_3"]:
			var atk: Dictionary = slots.get(slot, {})
			var options: Array = atk.get("cycle", [atk])
			for move in options:
				var direct := str(move.get("phase", ""))
				if not direct.is_empty():
					phase_order.append(direct)
				phase_order.append_array(move.get("random_phase", []))
		for rule in ch.get("scripts", []):
			for act in rule.get("do", []):
				if act.get("act", "") == "phase":
					phase_order.append(str(act.get("to", "")))
		phase_order.append_array(ch.get("phases", {}).keys())
		var candidates: Array = []
		var local_seen := {}
		for pid in phase_order:
			if not ch.get("phases", {}).has(pid):
				continue
			var sid := phase_skin_id(ch, pid, selected)
			var key := "%s/%s" % [ch.id, sid]
			if sid == selected or sid == initial or local_seen.has(key):
				continue
			local_seen[key] = true
			candidates.append({"id": str(ch.id), "skin": sid, "key": key, "name": str(ch.name), "required": false})
		if not candidates.is_empty():
			groups.append(candidates)
	# Single-form characters first; round-robin makes room for both fighters.
	groups.sort_custom(func(a: Array, b: Array): return a.size() < b.size())
	var pending := true
	while plan.size() < TV_SKIN_CACHE_LIMIT and pending:
		pending = false
		for group in groups:
			if group.is_empty():
				continue
			pending = true
			var entry: Dictionary = group.pop_front()
			if seen.has(entry.key):
				continue
			seen[entry.key] = true
			plan.append(entry)
			if plan.size() >= TV_SKIN_CACHE_LIMIT:
				break
	return plan


## The character selection is visible before the bundled ZIP portraits are
## decoded. At most one still-visible request is opened per process frame;
## outdated requests (rapid navigation, screen changes) are discarded.
func request_portrait(view: Control, char_id: String, skin_id: String, ticket: int, thumbnail: int = 0) -> void:
	_portrait_jobs[view.get_instance_id()] = {"view": weakref(view), "id": char_id, "skin": skin_id, "ticket": ticket, "thumbnail": thumbnail}
	if not _portrait_worker_running:
		_portrait_worker_running = true
		call_deferred("_drain_portraits")


func _drain_portraits() -> void:
	while not _portrait_jobs.is_empty():
		await get_tree().process_frame
		if _portrait_jobs.is_empty():
			break
		var next = _portrait_jobs.keys()[0]
		# The selected fighter has priority over background roster thumbnails.
		for key in _portrait_jobs:
			if int(_portrait_jobs[key].thumbnail) == 0:
				next = key
				break
		var req: Dictionary = _portrait_jobs[next]
		_portrait_jobs.erase(next)
		var view = req.view.get_ref()
		if is_instance_valid(view) and view.is_inside_tree() and view.is_visible_in_tree() and view._portrait_ticket == req.ticket:
			view.apply_deferred_portrait(req.ticket, get_thumbnail(req.id, req.skin, req.thumbnail) if req.thumbnail > 0 else get_portrait(req.id, req.skin))
	_portrait_worker_running = false


## Thumbnails never retain full-size mod textures or trigger full sprite loads.
func get_thumbnail(char_id: String, skin_id: String, limit: int) -> Texture2D:
	var ch = characters.get(char_id, null)
	if ch == null:
		return null
	var spec := skin_spec(ch, skin_id)
	var base_path := str(ch.get("portrait_path", ""))
	var wanted: String = spec.portrait if spec.portrait != "" else base_path
	var tex: Texture2D = ch.portrait
	if wanted != "" and (wanted != base_path or tex == null):
		var pack = _open_pack(ch)
		if pack != null:
			var selected = pack.texture(wanted, limit)
			if selected != null:
				tex = selected
			elif tex == null and wanted != base_path and base_path != "":
				tex = pack.texture(base_path, limit)
			pack.close()
	if tex != null and maxi(tex.get_width(), tex.get_height()) > limit:
		var img := tex.get_image()
		if img == null:
			return null
		var ratio := float(limit) / maxi(img.get_width(), img.get_height())
		img.resize(maxi(1, int(img.get_width() * ratio)), maxi(1, int(img.get_height() * ratio)), Image.INTERPOLATE_BILINEAR)
		return ImageTexture.create_from_image(img)
	return tex


## Retrato de una skin (barato: solo carga una imagen). Cae al retrato del personaje.
func get_portrait(char_id: String, skin_id: String = "") -> Texture2D:
	var ch = characters.get(char_id, null)
	if ch == null:
		return null
	var spec := skin_spec(ch, skin_id)
	var key := "%s/%s" % [char_id, spec.id]
	if _portrait_cache.has(key):
		var cached = _portrait_cache[key]
		if Game.deferred_startup():
			_portrait_cache.erase(key)
			_portrait_cache[key] = cached
		return cached
	var tex: Texture2D = ch.portrait
	var base_path := str(ch.get("portrait_path", ""))
	var wanted: String = spec.portrait if spec.portrait != "" else base_path
	if wanted != "" and (wanted != base_path or tex == null):
		var pack = _open_pack(ch)
		if pack != null:
			var selected = pack.texture(wanted)
			if selected != null:
				tex = selected
			elif tex == null and wanted != base_path and base_path != "":
				tex = pack.texture(base_path)
			pack.close()
	# A transient archive failure must not poison future requests.
	if tex != null:
		_portrait_cache[key] = tex
	if Game.deferred_startup():
		while _portrait_cache.size() > TV_PORTRAIT_CACHE_LIMIT:
			_portrait_cache.erase(_portrait_cache.keys()[0])
	return tex


## Separar ANTES de crear texturas. Cada página contiene cuadros enteros.
## Un cuadro excepcionalmente grande se distribuye en varias teselas.
static func _sheet_pages(img: Image, fw: int, limit: int, cpu_only: bool = false) -> Dictionary:
	var stride := maxi(1, limit / fw)
	var step_x := mini(limit, fw * stride)
	var textures: Array[Texture2D] = []
	var pages: Array = [] if cpu_only else textures
	var rows := ceili(float(img.get_height()) / limit)
	var cols := ceili(float(fw) / limit)
	for start in range(0, img.get_width(), fw * stride):
		for y in range(0, img.get_height(), limit):
			for col in range(cols):
				var x := start + col * limit
				var w := mini(step_x, mini(img.get_width() - x, fw * stride - col * limit))
				var h := mini(limit, img.get_height() - y)
				var part := img if img.get_size() == Vector2i(w, h) else img.get_region(Rect2i(x, y, w, h))
				var tex = part if cpu_only else ImageTexture.create_from_image(part)
				if tex == null:
					return {}
				pages.append(tex)
	return {"tex": pages[0], "pages": pages, "stride": stride, "cols": cols, "rows": rows, "limit": limit}


## Construye un atlas compacto sin reescalar ni cambiar un solo pixel visible.
## Cada cuadro conserva un rectángulo lógico original, su desplazamiento y su
## página. Se copia un margen transparente para que el filtrado no mezcle cuadros.
## Si no ahorra al menos 15% o un cuadro no cabe, se usa el cargador convencional.
static func _compact_tv_sheet(img: Image, fw: int, frame_count: int, preserve_first: bool = false, cpu_only: bool = false) -> Dictionary:
	if img == null or fw > TV_ATLAS_PAGE or img.get_height() > TV_ATLAS_PAGE or frame_count < 2:
		return {}
	var fh := img.get_height()
	var raw_bytes := img.get_width() * fh * 4
	if raw_bytes < TV_ATLAS_MIN_BYTES or not img.detect_alpha() in [Image.ALPHA_BIT, Image.ALPHA_BLEND]:
		return {}
	var frames: Array[Dictionary] = []
	var regions: Array[Dictionary] = []
	var first_bounds := Rect2i()
	var last_bounds := Rect2i()
	var full := Rect2i(0, 0, fw, fh)
	for i in range(frame_count):
		var source := img.get_region(Rect2i(i * fw, 0, fw, fh))
		var used := source.get_used_rect()
		if i == 0:
			first_bounds = used
		if i == frame_count - 1:
			last_bounds = used
		# El primer idle puede ser leído por la función de copiar accesorios.
		var rect := full if i == 0 and preserve_first else used.grow(1).intersection(full)
		if used.size == Vector2i.ZERO and not (i == 0 and preserve_first):
			rect = Rect2i()
		regions.append({"page": -1, "source": Rect2i(), "offset": rect.position})
		if rect.has_area():
			frames.append({"index": i, "rect": rect})
	if frames.is_empty():
		return {}
	# Alturas descendentes para aprovechar filas y no crear texturas 4096² vacías.
	frames.sort_custom(func(a, b):
		if a.rect.size.y != b.rect.size.y:
			return a.rect.size.y > b.rect.size.y
		if a.rect.size.x != b.rect.size.x:
			return a.rect.size.x > b.rect.size.x
		return a.index < b.index)
	var extents: Array[Vector2i] = [Vector2i.ZERO]
	var x := 0
	var y := 0
	var row_height := 0
	var page := 0
	for frame in frames:
		var rect: Rect2i = frame.rect
		if x + rect.size.x > TV_ATLAS_PAGE:
			x = 0
			y += row_height + 2
			row_height = 0
		if y + rect.size.y > TV_ATLAS_PAGE:
			page += 1
			extents.append(Vector2i.ZERO)
			x = 0
			y = 0
			row_height = 0
		var at := Vector2i(x, y)
		regions[frame.index] = {"page": page, "source": Rect2i(at, rect.size), "offset": rect.position}
		extents[page] = extents[page].max(at + rect.size)
		x += rect.size.x + 2
		row_height = maxi(row_height, rect.size.y)
	var packed_bytes := 0
	for extent in extents:
		packed_bytes += extent.x * extent.y * 4
	if packed_bytes >= raw_bytes * (1.0 - TV_ATLAS_MIN_SAVING):
		return {}
	# El formato de los originales se conserva durante el recorte; las páginas
	# usan RGBA8 como cualquier ImageTexture de una hoja con transparencia.
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var textures: Array[Texture2D] = []
	var pages: Array = [] if cpu_only else textures
	for page_index in range(extents.size()):
		var extent := extents[page_index]
		var cropped := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
		cropped.fill(Color(0, 0, 0, 0))
		for frame in frames:
			var region: Dictionary = regions[frame.index]
			if int(region.page) != page_index:
				continue
			var rect: Rect2i = frame.rect
			var original := Rect2i(Vector2i(int(frame.index) * fw, 0) + rect.position, rect.size)
			cropped.blit_rect(img, original, region.source.position)
		var tex = cropped if cpu_only else ImageTexture.create_from_image(cropped)
		if tex == null:
			return {}
		pages.append(tex)
	return {"tex": pages[0], "compact_pages": pages, "frame_regions": regions,
		"bounds_frames": frame_count, "first_bounds": first_bounds, "last_bounds": last_bounds,
		"texture_bytes": packed_bytes}


## Devuelve el recorte físico correspondiente a una región lógica del primer
## cuadro (copias de cabeza/accesorios). Idle conserva ese cuadro completo.
func first_frame_region(a: Dictionary, logical: Rect2) -> Dictionary:
	if a.has("frame_regions"):
		var entry: Dictionary = a.frame_regions[0]
		if int(entry.page) < 0:
			return {}
		var bound := Rect2(Vector2(entry.offset), Vector2(entry.source.size))
		var clipped := logical.intersection(bound)
		if not clipped.has_area():
			return {}
		var region := Rect2(Vector2(entry.source.position) + clipped.position - bound.position, clipped.size)
		return {"tex": a.compact_pages[entry.page], "region": region}
	var region := logical.intersection(Rect2(Vector2.ZERO, a.tex.get_size()))
	return {"tex": a.tex, "region": region} if region.has_area() else {}


func draw_frame(canvas: CanvasItem, a: Dictionary, frame: int, dest: Rect2, tint: Color) -> void:
	var fw: int = a.fw
	var fh: int = a.fh
	if a.has("frame_regions"):
		var entry: Dictionary = a.frame_regions[frame]
		if int(entry.page) < 0:
			return # el cuadro original era completamente transparente
		var scale_xy := dest.size / Vector2(fw, fh)
		var source := Rect2(entry.source)
		var cropped_dest := Rect2(dest.position + Vector2(entry.offset) * scale_xy, source.size * scale_xy)
		canvas.draw_texture_rect_region(a.compact_pages[entry.page], cropped_dest, source, tint)
		return
	if not a.has("pages"):
		canvas.draw_texture_rect_region(a.tex, dest, Rect2(frame * fw, 0, fw, fh), tint)
		return
	var stride: int = a.stride
	var cols: int = a.cols
	var rows: int = a.rows
	var idx := (frame / stride) * rows * cols
	if rows == 1 and cols == 1:
		canvas.draw_texture_rect_region(a.pages[idx], dest, Rect2((frame % stride) * fw, 0, fw, fh), tint)
		return
	var scale_xy := dest.size / Vector2(fw, fh)
	for row in range(rows):
		for col in range(cols):
			var page: Texture2D = a.pages[idx + row * cols + col]
			var size := Vector2(mini(fw, page.get_width()), page.get_height())
			var offset := Vector2(col, row) * float(a.limit)
			canvas.draw_texture_rect_region(page, Rect2(dest.position + offset * scale_xy, size * scale_xy), Rect2((frame % stride) * fw, 0, size.x, size.y), tint)


## Native background worker: read/decode and copy only CPU Image data.
## An independent ZipPack is used exclusively by the current task. The main
## thread never touches its reader until Thread.wait_to_finish has returned.
static func _prepare_phase_atlas(pack, a: Dictionary, label: String, tv: bool, mobile: bool, remaining: int, max_size: Vector2i, max_image_bytes: int) -> Dictionary:
	var sheet: Image = pack._decode(a.file, max_image_bytes)
	if sheet == null or sheet.get_width() > max_size.x or sheet.get_height() > max_size.y:
		return {"error": "%s: no se pudo leer %s (máx %dx%d px)" % [label, a.file, max_size.x, max_size.y]}
	var width := sheet.get_width()
	var height := sheet.get_height()
	var cost := width * height * 4
	var frame_count := int(a.frames)
	if remaining < cost:
		return {"error": "%s: la skin supera el presupuesto de memoria de texturas" % label}
	var data: Dictionary = {}
	if tv and frame_count > 1 and width % frame_count == 0 and width / frame_count >= 4 and height >= 4:
		data = _compact_tv_sheet(sheet, width / frame_count, frame_count, true, true)
	if data.is_empty() and mobile and (width > ANDROID_PAGE or height > ANDROID_PAGE):
		if frame_count < 1 or width % frame_count != 0 or width / frame_count < 4 or height < 4:
			return {"error": "%s: dimensiones de cuadros inválidas en %s" % [label, a.file]}
		data = _sheet_pages(sheet, width / frame_count, ANDROID_PAGE, true)
	elif data.is_empty():
		data = {"tex": sheet}
	if data.get("tex") == null:
		return {"error": "%s: no se pudo crear la textura %s" % [label, a.file]}
	data.width = width
	data.fh = height
	data.texture_bytes = int(data.get("texture_bytes", cost))
	if (label in ["idle", "ko"] or label.ends_with(" anims.idle") or label.ends_with(" anims.ko")) and frame_count > 0 and width % frame_count == 0 and not data.has("bounds_frames"):
		var frame_width: int = width / frame_count
		data.bounds_frames = frame_count
		data.first_bounds = sheet.get_region(Rect2i(0, 0, frame_width, height)).get_used_rect()
		data.last_bounds = sheet.get_region(Rect2i((frame_count - 1) * frame_width, 0, frame_width, height)).get_used_rect()
	return {"data": data, "cost": cost}


## Only the render/main thread may create or replace GPU textures.
func _upload_prepared_atlas(cpu: Dictionary) -> Dictionary:
	if cpu.has("error"):
		return {}
	var data: Dictionary = cpu.data
	for key in ["compact_pages", "pages"]:
		if not data.has(key):
			continue
		var textures: Array[Texture2D] = []
		for image in data[key]:
			var texture: Texture2D = image if image is Texture2D else ImageTexture.create_from_image(image)
			if texture == null:
				return {}
			textures.append(texture)
		data[key] = textures
		data.tex = textures[0]
		return data
	if data.tex is Image:
		data.tex = ImageTexture.create_from_image(data.tex)
	return data if data.tex != null else {}


func _load_anim(pack, a: Dictionary, loaded: Dictionary, budget: Array, label: String, warnings: Array, android: bool = OS.has_feature("android") or OS.has_feature("web"), prepared: Dictionary = {}):
	var frame_count := int(a.frames)
	var tv := Game.tv_performance_enabled() and pack is ZipPack
	var mobile := (android or tv) and pack is ZipPack
	var key := str(a.file) + ("#%d" % frame_count if mobile else "")
	if not loaded.has(key):
		if not prepared.is_empty():
			if prepared.has("error"):
				warnings.append(str(prepared.error))
				return null
			var data := _upload_prepared_atlas(prepared)
			if data.is_empty():
				warnings.append("%s: no se pudo crear la textura %s" % [label, a.file])
				return null
			loaded[key] = data
			budget[0] -= int(prepared.cost)
		else:
			var sheet = pack.sheet(a.file)
			if sheet == null:
				warnings.append("%s: no se pudo leer %s (máx %dx%d px)" % [label, a.file, MAX_SHEET_W, MAX_SHEET_H])
				return null
			var width: int = sheet.get_width()
			var height: int = sheet.get_height()
			if width > MAX_SHEET_W or height > MAX_SHEET_H:
				warnings.append("%s: %s supera las dimensiones máximas (%dx%d px)" % [label, a.file, MAX_SHEET_W, MAX_SHEET_H])
				return null
			var cost := width * height * 4
			if budget[0] < cost:
				warnings.append("%s: la skin supera el presupuesto de memoria de texturas" % label)
				return null
			var data: Dictionary = {}
			var keep_first := true
			if tv and frame_count > 1 and width % frame_count == 0 and width / frame_count >= 4 and height >= 4:
				data = _compact_tv_sheet(sheet, width / frame_count, frame_count, keep_first)
			if data.is_empty() and mobile and (width > ANDROID_PAGE or height > ANDROID_PAGE):
				if frame_count < 1 or width % frame_count != 0 or width / frame_count < 4 or height < 4:
					warnings.append("%s: dimensiones de cuadros inválidas en %s" % [label, a.file])
					return null
				data = _sheet_pages(sheet, width / frame_count, ANDROID_PAGE)
			elif data.is_empty():
				data = {"tex": ImageTexture.create_from_image(sheet) if sheet is Image else sheet}
			if data.get("tex") == null:
				warnings.append("%s: no se pudo crear la textura %s" % [label, a.file])
				return null
			data.width = width
			data.fh = height
			data.texture_bytes = int(data.get("texture_bytes", cost))
			# Solo metadatos de presentación: detectar un KO dibujado ya tumbado
			# y calcular su apoyo en el suelo, sin tocar la textura del paquete.
			if (label in ["idle", "ko"] or label.ends_with(" anims.idle") or label.ends_with(" anims.ko")) and frame_count > 0 and width % frame_count == 0 and not data.has("bounds_frames"):
				var image: Image = sheet if sheet is Image else sheet.get_image()
				if image != null and not image.is_empty():
					var frame_width: int = width / frame_count
					data.bounds_frames = frame_count
					data.first_bounds = image.get_region(Rect2i(0, 0, frame_width, height)).get_used_rect()
					data.last_bounds = image.get_region(Rect2i((frame_count - 1) * frame_width, 0, frame_width, height)).get_used_rect()
			loaded[key] = data
			budget[0] -= cost
	var anim: Dictionary = loaded[key].duplicate()
	var full_width: int = anim.width
	if frame_count < 1 or full_width % frame_count != 0:
		warnings.append("%s: el ancho de %s (%d px) no se divide exactamente entre %d cuadros" % [label, a.file, full_width, frame_count])
		return null
	var fw: int = full_width / frame_count
	if fw < 4 or anim.fh < 4:
		warnings.append("%s: %s tiene cuadros demasiado pequeños" % [label, a.file])
		return null
	anim.merge({"frames": frame_count, "fps": float(a.fps), "loop": bool(a.loop), "fw": fw})
	return anim


## Recursos visuales completos de una skin (se usan en combate). Siempre devuelve un diccionario;
## si algo falla queda vacío y el luchador se dibuja con formas.
func get_skin_res(char_id: String, skin_id: String = "") -> Dictionary:
	var key := "%s/%s" % [char_id, skin_id]
	if not _phase_prefetch.is_empty() and not _phase_prefetch.get("cancelled", false) and str(_phase_prefetch.job.key) == key:
		var active_job: Dictionary = _phase_prefetch.job
		if _phase_prefetch_thread != null:
			var prepared = _phase_prefetch_thread.wait_to_finish()
			_phase_prefetch_thread = null
			_skin_load_step(active_job, prepared if prepared is Dictionary else {})
		elif _phase_prefetch.has("prepared"):
			_skin_load_step(active_job, _phase_prefetch.prepared)
		_phase_prefetch = {}
		while int(active_job.next) < active_job.tasks.size():
			_skin_load_step(active_job)
		return _finish_skin_load(active_job)
	var job := _begin_skin_load(char_id, skin_id)
	if job.has("cached"):
		return job.cached
	while int(job.next) < job.tasks.size():
		_skin_load_step(job)
	return _finish_skin_load(job)


## Misma ruta de carga que la síncrona, en lotes pequeños. La pantalla TV
## puede mostrar el progreso y atender al SO entre hojas grandes.
func get_skin_res_incremental(char_id: String, skin_id: String, progress: Callable) -> Dictionary:
	var job := _begin_skin_load(char_id, skin_id)
	if job.has("cached"):
		return job.cached
	var total: int = job.tasks.size()
	progress.call(0, total)
	await get_tree().process_frame
	while int(job.next) < total:
		var begin := Time.get_ticks_usec()
		_skin_load_step(job)
		while int(job.next) < total and Time.get_ticks_usec() - begin < 5000:
			_skin_load_step(job)
		progress.call(int(job.next), total)
		await get_tree().process_frame
	return _finish_skin_load(job)


## One speculative native ZIP skin at a time. Caller accounts for the
## scene's strong references before opening it; normal on-demand loaders
## retain the original fallback and compatibility/permission behavior.
func request_phase_prefetch(owner: Node, char_id: String, skin_id: String) -> bool:
	if not phase_prefetch_allowed() or not is_instance_valid(owner):
		return false
	var ch = characters.get(char_id)
	var key := "%s/%s" % [char_id, skin_id]
	if ch == null or str(ch.get("pack_ref", {}).get("kind", "")) != "zip" or _skin_cache.has(key):
		return false
	var job := _begin_skin_load(char_id, skin_id)
	if job.has("cached") or not job.pack is ZipPack:
		if job.get("pack") != null:
			job.pack.close()
		return false
	_phase_prefetch = {"owner": weakref(owner), "job": job, "cancelled": false,
		"tv": Game.tv_performance_enabled(), "mobile": OS.has_feature("android") or Game.tv_performance_enabled()}
	return true


func cancel_phase_prefetch(owner: Node = null) -> void:
	if _phase_prefetch.is_empty():
		return
	if owner == null or _phase_prefetch.owner.get_ref() == owner:
		_phase_prefetch.cancelled = true


func phase_prefetch_pending() -> bool:
	return not _phase_prefetch.is_empty()


func phase_prefetch_allowed() -> bool:
	return not OS.has_feature("web") and not _phase_prefetch_disabled and _phase_prefetch.is_empty()


func phase_skin_is_cached(char_id: String, skin_id: String) -> bool:
	return _skin_cache.has("%s/%s" % [char_id, skin_id])


## Upload exactly one page of CPU results in a render frame. The ordinary
## synchronous path simply reuses pages already uploaded when a cast ends.
func _upload_phase_page(prepared: Dictionary) -> bool:
	if prepared.has("error"):
		return true
	var data: Dictionary = prepared.data
	for key in ["compact_pages", "pages"]:
		if not data.has(key):
			continue
		for i in range(data[key].size()):
			if data[key][i] is Image:
				var texture := ImageTexture.create_from_image(data[key][i])
				if texture == null:
					prepared.error = "No se pudo crear la textura de la fase"
					return true
				data[key][i] = texture
				if i == 0:
					data.tex = texture
				return i == data[key].size() - 1
		return true
	if data.tex is Image:
		data.tex = ImageTexture.create_from_image(data.tex)
		if data.tex == null:
			prepared.error = "No se pudo crear la textura de la fase"
	return true


func _process(_delta: float) -> void:
	if _phase_prefetch.is_empty():
		return
	var job: Dictionary = _phase_prefetch.job
	var owner = _phase_prefetch.owner.get_ref()
	if not is_instance_valid(owner) or not owner._phase_prefetch_still_wanted(str(job.key)):
		_phase_prefetch.cancelled = true
	if _phase_prefetch_thread != null:
		if _phase_prefetch_thread.is_alive():
			return
		var prepared = _phase_prefetch_thread.wait_to_finish()
		_phase_prefetch_thread = null
		if prepared is Dictionary and not prepared.is_empty():
			_phase_prefetch.prepared = prepared
		else:
			_phase_prefetch.cancelled = true
			_phase_prefetch_disabled = true
	# Close the ZIP once its private reader is no longer being used. Never
	# publish incomplete or canceled resources into a later match/catalog.
	if _phase_prefetch.cancelled:
		job.pack.close()
		_phase_prefetch = {}
		return
	if _phase_prefetch.has("prepared"):
		var prepared: Dictionary = _phase_prefetch.prepared
		var start := Time.get_ticks_usec()
		var uploaded := _upload_phase_page(prepared)
		if uploaded:
			_skin_load_step(job, prepared)
			_phase_prefetch.erase("prepared")
		phase_prefetch_max_step_usec = maxi(phase_prefetch_max_step_usec, Time.get_ticks_usec() - start)
		if not uploaded:
			return
	if int(job.next) >= job.tasks.size():
		if not _skin_cache.has(str(job.key)) and owner._phase_cache_slot_available(str(job.key)):
			_finish_skin_load(job)
		else:
			job.pack.close()
		_phase_prefetch = {}
		return
	var task: Dictionary = job.tasks[int(job.next)]
	var mobile: bool = _phase_prefetch.mobile
	var lookup := str(task.anim.file) + ("#%d" % int(task.anim.frames) if mobile else "")
	if job.loaded.has(lookup):
		_skin_load_step(job)
		return
	_phase_prefetch_thread = Thread.new()
	var err := _phase_prefetch_thread.start(_prepare_phase_atlas.bind(job.pack, task.anim, task.label, _phase_prefetch.tv, mobile, int(job.budget[0]), Vector2i(MAX_SHEET_W, MAX_SHEET_H), MAX_IMAGE_BYTES), Thread.PRIORITY_LOW)
	if err != OK:
		_phase_prefetch_thread = null
		_phase_prefetch.cancelled = true
		_phase_prefetch_disabled = true


func _exit_tree() -> void:
	# Only application shutdown waits for an in-flight CPU task.
	if _phase_prefetch_thread != null:
		_phase_prefetch_thread.wait_to_finish()
		_phase_prefetch_thread = null
	if not _phase_prefetch.is_empty():
		_phase_prefetch.job.pack.close()
		_phase_prefetch = {}


func _begin_skin_load(char_id: String, skin_id: String) -> Dictionary:
	var ch = characters.get(char_id, null)
	if ch == null:
		return {"cached": {}}
	var spec := skin_spec(ch, skin_id)
	var key := "%s/%s" % [char_id, spec.id]
	if _skin_cache.has(key):
		var cached: Dictionary = _skin_cache[key]
		if Game.deferred_startup():
			_skin_cache.erase(key)
			_skin_cache[key] = cached
		return {"cached": cached}
	if Game.deferred_startup():
		while _skin_cache.size() >= TV_SKIN_CACHE_LIMIT:
			_skin_cache.erase(_skin_cache.keys()[0])
	var res := {
		"id": spec.id, "name": spec.name, "color": spec.color, "tint": spec.tint,
		"scale": spec.scale, "anchor": spec.anchor, "ko_result_animation": bool(spec.get("ko_result_animation", false)), "rig": spec.get("rig", {}).duplicate(true), "body_parts_hide_base": bool(spec.get("body_parts_hide_base", false)), "body_parts": [],
		"hurtboxes": spec.get("hurtboxes", ch.get("hurtboxes", [])).duplicate(true), "hurtboxes_custom": bool(spec.get("hurtboxes_custom", false)),
		"anims": {}, "attacks": {}, "air_attacks": {}, "projectiles": {}, "entities": {}, "effects": {}, "props": {}, "warnings": [],
	}
	if spec.has("combat_geometry"):
		res["combat_geometry"] = spec.combat_geometry.duplicate()
	var pack = _open_pack(ch)
	var tasks: Array[Dictionary] = []
	if pack != null:
		for group in ["anims", "attacks", "air_attacks", "projectiles", "entities", "effects", "props"]:
			for k in spec[group].keys():
				tasks.append({"anim": spec[group][k], "dest": res[group], "key": k,
					"label": "%s %s.%s" % [char_id, group, k]})
		for part_spec in spec.get("body_parts", []):
			var loaded_part: Dictionary = part_spec.duplicate(true)
			loaded_part["anims"] = {}
			for state_key in part_spec.get("anims", {}).keys():
				tasks.append({"anim": part_spec.anims[state_key], "dest": loaded_part.anims, "key": state_key,
					"label": "%s body_parts.%s.%s" % [char_id, part_spec.id, state_key]})
			res.body_parts.append(loaded_part)
	else:
		res.warnings.append("No se pudo abrir el paquete de recursos; se usarán las formas de respaldo")
	return {"key": key, "res": res, "pack": pack, "tasks": tasks, "next": 0,
		"loaded": {}, "budget": [MAX_TEXTURE_BYTES]}


func _skin_load_step(job: Dictionary, prepared: Dictionary = {}) -> void:
	var task: Dictionary = job.tasks[int(job.next)]
	var a = _load_anim(job.pack, task.anim, job.loaded, job.budget, task.label, job.res.warnings, OS.has_feature("android") or OS.has_feature("web"), prepared)
	if a != null:
		task.dest[task.key] = a
	job.next = int(job.next) + 1


func _finish_skin_load(job: Dictionary) -> Dictionary:
	var res: Dictionary = job.res
	if job.pack != null:
		job.pack.close()
	for w in res.warnings:
		push_warning("Skin %s: %s" % [job.key, w])
	var has_part_sprites := false
	for body_part in res.body_parts:
		has_part_sprites = has_part_sprites or not body_part.get("anims", {}).is_empty()
	res["has_sprites"] = not (res.anims.is_empty() and res.attacks.is_empty() and res.effects.is_empty() and not has_part_sprites)
	_skin_cache[job.key] = res
	return res


## Sonidos del personaje: {evento: [AudioStream, ...]}. Los que no se puedan decodificar se omiten.
func get_sounds(char_id: String) -> Dictionary:
	var job := _begin_sound_load(char_id)
	if job.has("cached"):
		return job.cached
	while int(job.next) < job.events.size():
		_sound_load_step(job)
	return _finish_sound_load(job)


func get_sounds_incremental(char_id: String, progress: Callable) -> Dictionary:
	var job := _begin_sound_load(char_id)
	if job.has("cached"):
		return job.cached
	var total: int = job.events.size()
	progress.call(0, total)
	await get_tree().process_frame
	while int(job.next) < total:
		var begin := Time.get_ticks_usec()
		_sound_load_step(job)
		while int(job.next) < total and Time.get_ticks_usec() - begin < 5000:
			_sound_load_step(job)
		progress.call(int(job.next), total)
		await get_tree().process_frame
	return _finish_sound_load(job)


func _begin_sound_load(char_id: String) -> Dictionary:
	if _sound_cache.has(char_id):
		return {"cached": _sound_cache[char_id]}
	var ch = characters.get(char_id, null)
	var pack = _open_pack(ch) if ch != null and not ch.sounds.is_empty() else null
	var warnings: Array[String] = []
	return {"id": char_id, "out": {}, "warnings": warnings, "pack": pack,
		"sounds": ch.sounds if pack != null else {}, "events": ch.sounds.keys() if pack != null else [],
		"by_path": {}, "next": 0}


func _sound_load_step(job: Dictionary) -> void:
	var ev = job.events[int(job.next)]
	var list: Array = []
	for path in job.sounds[ev]:
		if not job.by_path.has(path):
			job.by_path[path] = job.pack.audio(path)
			if job.by_path[path] == null:
				var warning := "%s: no se pudo decodificar el sonido %s" % [job.id, path]
				job.warnings.append(warning)
				push_warning(warning)
		if job.by_path[path] != null:
			list.append(job.by_path[path])
	if not list.is_empty():
		job.out[ev] = list
	job.next = int(job.next) + 1


func _finish_sound_load(job: Dictionary) -> Dictionary:
	if job.pack != null:
		job.pack.close()
	_sound_cache[job.id] = job.out
	_audio_load_warnings[job.id] = job.warnings
	return job.out


## Preflight de los dos recursos seleccionados antes de construir el combate.
## Un sprite o sonido opcional dañado se informa como advertencia y usa el respaldo;
## solo un personaje inexistente se considera un error que impide iniciar.
func preflight_character_resources(char_id: String, skin_id: String = "") -> Dictionary:
	var ch = characters.get(char_id, null)
	if ch == null:
		return {"ok": false, "errors": ["Personaje '%s' no está registrado" % char_id], "warnings": []}
	var skin := get_skin_res(char_id, skin_id)
	var sounds := get_sounds(char_id)
	var warnings: Array = skin.get("warnings", []).duplicate()
	warnings.append_array(_audio_load_warnings.get(char_id, []))
	return {
		"ok": true,
		"errors": [],
		"warnings": warnings,
		"has_sprites": bool(skin.get("has_sprites", false)),
		"sound_events": sounds.keys(),
	}


## Informe de compatibilidad de un personaje (para el autor): cada entrada es
## {"level": "error"|"warn"|"info", "text": String}. No modifica nada ni cambia mecánicas.
func diagnose(char_id: String, skin_id: String = "", full_visuals: bool = true, metadata_only: bool = false) -> Array:
	var out: Array = []
	var ch = characters.get(char_id, null)
	if ch == null:
		out.append({"level": "error", "text": "El personaje '%s' no está registrado" % char_id})
		return out
	for w in ch.get("build_warnings", []):
		out.append({"level": "warn", "text": str(w)})
	var needed_perms := {}
	if ch.get("flight", false):
		needed_perms["movement"] = true
	if ch.has("revive"):
		needed_perms["heal"] = true
	if int(ch.get("round_protection_ticks", 0)) > 0:
		needed_perms["status"] = true
	# Audit effective slots (phase overrides + inherited base), not the base
	# attacks paired with an unrelated phase skin. This includes every variant.
	var forms: Dictionary = {"base": {"name": "Base", "slots": ch.slots}}
	for id in ch.get("phases", {}):
		var phase: Dictionary = ch.phases[id]
		var effective: Dictionary = ch.slots.duplicate(false)
		effective.merge(phase.slots, true)
		forms[id] = {"name": str(phase.name), "slots": effective}
		needed_perms["phase"] = true
		if phase.get("flight", false):
			needed_perms["movement"] = true
	for id in forms:
		var label := "" if id == "base" else "Fase %s · " % forms[id].name
		for slot in SLOTS:
			if not forms[id].slots.has(slot):
				out.append({"level": "error", "text": label + "Falta la ranura %s" % slot})
				continue
			if slot == "escudo":
				continue
			var a: Dictionary = forms[id].slots[slot]
			var variants: Array = a.get("cycle", [a])
			for i in range(variants.size()):
				var move: Dictionary = variants[i]
				var move_label: String = label + slot + (" (variante %d)" % [i + 1] if variants.size() > 1 else "")
				_diagnose_attack(move, slot, move_label, ch, needed_perms, out)
	# Script permissions (including cinematic pause).
	for rule in ch.scripts:
		for act in rule.get("do", []):
			var need: String = str(SCRIPT_ACTIONS.get(str(act.get("act", "")), ""))
			if need != "":
				needed_perms[need] = true
			if act.get("act", "") == "cinematic" and int(act.get("pause_frames", 0)) > 0:
				needed_perms["time"] = true
	for perm in needed_perms:
		if not ch.permissions.has(perm):
			out.append({"level": "error", "text": "Usa capacidades de '%s' sin declarar ese permiso en manifest.json" % perm})
	var optional: Array[String] = []
	for perm in ch.permissions:
		if not needed_perms.has(perm):
			optional.append(str(perm))
	if not optional.is_empty():
		out.append({"level": "info", "text": "Permisos opcionales autorizados pero no utilizados por sus habilidades: %s. No son requisitos faltantes." % ", ".join(optional)})
	for pair in [["health", 1.0, 5000.0], ["speed", 0.1, 12.0], ["jump", 0.0, 22.0], ["energy_max", 1.0, 300.0]]:
		var v: float = float(ch.get(pair[0], 0.0))
		if v < pair[1] or v > pair[2]:
			out.append({"level": "warn", "text": "%s=%s está fuera del rango recomendado %s–%s" % [pair[0], str(v), str(pair[1]), str(pair[2])]})
	# List cards never decode sprites; the explicit report checks every phase.
	# With a progress callback, yield between phases and permit cancellation.
	var selected := str(skin_spec(ch, skin_id).id)
	for id in forms:
		if metadata_only:
			break
		var resolved := phase_skin_id(ch, id, selected)
		if not full_visuals and id != "base":
			continue
		if skin_id != "" and id == "base":
			# When explicitly diagnosing a phase skin, use its phase rather than
			# the base attack set. The complete manager report passes no skin ID.
			var is_form_skin := false
			for pid in ch.get("phases", {}):
				if phase_skin_id(ch, pid, selected) == selected:
					is_form_skin = true
					break
			if is_form_skin and full_visuals:
				continue
		if skin_id != "" and id != "base" and resolved != selected:
			continue
		var key := "%s/%s" % [char_id, resolved]
		var cached := _skin_cache.has(key)
		var skin := get_skin_res(char_id, resolved)
		var prefix := "" if id == "base" else "Fase %s · " % forms[id].name
		_diagnose_visual(ch, skin, forms[id].slots, prefix, out)
		if full_visuals and not cached:
			_skin_cache.erase(key)
	# Empty audio placeholders are intentionally editable/silent, not unsupported.
	var snd: Dictionary = ch.sounds
	var empty_events: Array = ch.get("empty_sound_slots", [])
	if snd.is_empty():
		if not empty_events.is_empty():
			out.append({"level": "info", "text": "%d ranuras de audio editables todavía vacías. Puedes añadir sonidos; el motor sí las admite." % empty_events.size()})
		else:
			out.append({"level": "info", "text": "Sin archivos de audio: los sonidos son opcionales y pueden añadirse."})
	else:
		var missing: Array = []
		for ev in ["hurt", "hit", "ko", "win", "ataque_1", "ataque_2", "ataque_3", "ulti"]:
			if not snd.has(ev) and not empty_events.has(ev):
				missing.append(ev)
		if not missing.is_empty():
			out.append({"level": "info", "text": "Eventos de audio opcionales sin archivo: %s" % ", ".join(missing)})
		if not empty_events.is_empty():
			out.append({"level": "info", "text": "%d ranuras de audio editables todavía vacías." % empty_events.size()})
	for w in _audio_load_warnings.get(char_id, []):
		out.append({"level": "warn", "text": str(w)})
	if not metadata_only and not out.any(func(d): return d.level == "error" or d.level == "warn"):
		out.push_front({"level": "info", "text": "Compatible con el motor: sin errores ni avisos de compatibilidad%s." % (" (base y %d fases)" % (forms.size() - 1) if full_visuals and forms.size() > 1 and skin_id == "" else "")})
	if metadata_only:
		out.append({"level": "info", "text": "Resumen de datos; abre Diagnóstico para comprobar las hojas de animación."})
	return out


## Full report requested explicitly from the Mods modal. Metadata validation
## remains synchronous (also used by tools/tests); only the visual audit yields,
## one phase at a time. The callback can cancel between phases.
func diagnose_incremental(char_id: String, progress: Callable) -> Array:
	var ch = characters.get(char_id, null)
	var out := diagnose(char_id, "", true, true)
	if ch == null:
		return out
	out.pop_back() # metadata-only informational footer
	var selected := str(skin_spec(ch, "").id)
	var ids: Array = ["base"]
	ids.append_array(ch.get("phases", {}).keys())
	for id in ids:
		var name: String = "Base" if id == "base" else str(ch.phases[id].name)
		if not bool(progress.call("Revisando " + name)):
			return []
		await get_tree().process_frame
		if not bool(progress.call("Revisando " + name)):
			return []
		var slots: Dictionary = ch.slots.duplicate(false)
		if id != "base":
			slots.merge(ch.phases[id].slots, true)
		var resolved := phase_skin_id(ch, id, selected)
		var key := "%s/%s" % [char_id, resolved]
		var cached := _skin_cache.has(key)
		var skin := get_skin_res(char_id, resolved)
		_diagnose_visual(ch, skin, slots, "" if id == "base" else "Fase %s · " % name, out)
		if not cached:
			_skin_cache.erase(key)
	if not out.any(func(d): return d.level == "error" or d.level == "warn"):
		out.push_front({"level":"info", "text":"Compatible con el motor: sin errores ni avisos de compatibilidad%s." % (" (base y %d fases)" % (ids.size() - 1) if ids.size() > 1 else "")})
	return out


func _diagnose_attack(a: Dictionary, slot: String, label: String, ch: Dictionary, needed_perms: Dictionary, out: Array) -> void:
	var energy_max: float = ch.energy_max
	if float(a.get("cost", 0.0)) > energy_max:
		out.append({"level": "error" if slot == "ulti" else "warn", "text": "%s cuesta %d pero la energía máxima es %d: no se podrá usar" % [label, int(a.cost), int(energy_max)]})
	var total := 0.0
	for e in a.get("damage", []):
		total += float(e.amount)
	var rec := 900.0 if slot == "ulti" else 400.0
	if total * maxf(1.0, float(a.get("max_hits", 1))) > rec * 4.0:
		out.append({"level": "warn", "text": "%s puede infligir %d de daño por uso; revisa el balance (recomendado hasta %d por golpe)" % [label, int(total * maxf(1.0, float(a.get("max_hits", 1)))), int(rec)]})
	if str(a.get("kind", "")) == "spawn":
		needed_perms["spawn"] = true
		if a.get("spawn", {}).get("domain_lock", false):
			needed_perms["time"] = true
	if a.has("arc_slam") or bool(a.get("telekinesis", false)):
		needed_perms["movement"] = true
	if int(a.get("timestop", 0)) > 0:
		needed_perms["time"] = true
	if float(a.get("rewind", 0.0)) > 0:
		needed_perms["heal"] = true
	if str(a.get("phase", "")) != "" or a.has("copy_on_hit"):
		needed_perms["phase"] = true
	if bool(a.get("copy_on_hit", {}).get("head", false)) or a.has("attack_backdrop"):
		needed_perms["visual"] = true
	if slot == "ulti" and a.get("kind", "") == "melee" and a.get("ignore_guard", false):
		needed_perms["damage"] = true
	for perm in ULTIMATE_SPECIAL_PERMS.get(str(a.get("ultimate_special", "")), []):
		needed_perms[perm] = true
	if a.has("mirror_stats") or a.has("random_roster") or a.has("random_phase"):
		needed_perms["phase"] = true
		needed_perms["visual"] = true
	if a.has("copy_on_hit") or a.has("mirror_stats") or a.has("random_roster"):
		for perm in ["movement", "spawn", "time", "heal", "damage", "status", "environment", "visual"]:
			if ch.permissions.has(perm):
				needed_perms[perm] = true
	# Optional recommendations, not missing functionality.
	if int(a.get("cooldown", 0)) == 0 and float(a.get("cost", 0.0)) == 0.0 and slot != "ataque_1":
		out.append({"level": "info", "text": "%s no tiene coste ni enfriamiento: se podrá repetir sin límite" % label})


func _diagnose_visual(ch: Dictionary, skin: Dictionary, slots: Dictionary, prefix: String, out: Array) -> void:
	for warning in skin.get("warnings", []):
		out.append({"level": "warn", "text": prefix + str(warning)})
	var mode := str(ch.visual_mode)
	if mode == "assets" and not skin.get("has_sprites", false):
		out.append({"level": "info", "text": prefix + "Sin sprites: se dibuja con formas de respaldo (usa visual_mode code, stickman o añade hojas)"})
	elif mode == "assets" or mode == "hybrid":
		for st in ["idle", "walk", "air", "hit", "guard", "ko"]:
			if not skin.anims.has(st):
				out.append({"level": "info", "text": prefix + "Sin hoja para '%s': usará idle como respaldo" % st})
	for slot in ATTACK_SLOTS:
		if not slots.has(slot):
			continue
		var a: Dictionary = slots[slot]
		for variant in a.get("cycle", [a]):
			var key := str(variant.get("visual_key", slot))
			var label: String = prefix + slot + (" (%s)" % key if key != slot else "")
			if mode in ["assets", "hybrid"] and skin.get("has_sprites", false) and not skin.attacks.has(key) and not skin.attacks.has(slot) and not skin.anims.has("attack"):
				out.append({"level": "info", "text": label + " no tiene animación propia ni 'attack' genérica"})
			if not skin.get("has_sprites", false):
				continue
			if variant.get("kind", "") == "projectile" and not skin.projectiles.has(key) and not skin.projectiles.has(slot):
				out.append({"level": "info", "text": label + " dispara proyectiles sin sprite propio (usa el dibujo de respaldo)"})
			if variant.get("kind", "") == "spawn" and not skin.entities.has(key) and not skin.entities.has(slot) and not variant.get("spawn", {}).get("hex", false):
				out.append({"level": "info", "text": label + " crea una entidad sin sprite propio (usa el dibujo de respaldo)"})


func get_music(char_id: String) -> AudioStream:
	if _music_cache.has(char_id):
		return _music_cache[char_id]
	var st: AudioStream = null
	var ch = characters.get(char_id, null)
	if ch != null and ch.music != "":
		var pack = _open_pack(ch)
		if pack != null:
			st = pack.audio(ch.music)
			pack.close()
	_music_cache[char_id] = st
	return st

## En un PCK/APK los recursos importados se ven como .mp3.import/.remap
## para DirAccess. ResourceLoader devuelve el nombre original también en una
## compilación: el editor y todas las plataformas encuentran las mismas pistas.
func _list_global_music_paths() -> Array[String]:
	var paths: Array[String] = []
	if not DirAccess.dir_exists_absolute(GLOBAL_MUSIC_DIR):
		return paths
	var files := ResourceLoader.list_directory(GLOBAL_MUSIC_DIR)
	files.sort()
	for file in files:
		if not AUDIO_EXTS.has(str(file).get_extension().to_lower()):
			continue
		var path := GLOBAL_MUSIC_DIR.path_join(str(file))
		if ResourceLoader.exists(path, "AudioStream"):
			paths.append(path)
	return paths


func _music_allowed(path: String) -> bool:
	return not Game.disabled_music.has(path.get_file())


## Tras cambiar las canciones permitidas hay que rehacer la lista.
func reset_global_music() -> void:
	_global_music_cache.clear()
	_global_music_paths.clear()
	_global_music_loaded = false


## Música general de res://music. Se carga una sola vez y solo se usa como respaldo
## cuando ninguno de los dos personajes aporta una pista propia.
func get_global_music() -> AudioStream:
	if Game.tv_performance_enabled():
		if not _global_music_loaded:
			_global_music_loaded = true
			_global_music_paths.clear()
			_global_music_paths.append_array(_list_global_music_paths())
			_global_music_paths.assign(_global_music_paths.filter(_music_allowed))
		while not _global_music_paths.is_empty():
			var index := randi_range(0, _global_music_paths.size() - 1)
			var path := _global_music_paths[index]
			var track := ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
			if track != null:
				return track
			# Las pistas inválidas únicamente se eliminan de la lista de candidatos.
			_global_music_paths.remove_at(index)
		return null
	if not _global_music_loaded:
		_global_music_loaded = true
		_global_music_cache.clear()
		for path in _list_global_music_paths().filter(_music_allowed):
			var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
			if stream != null:
				_global_music_cache.append(stream)
		# La música global es opcional: si la carpeta está vacía, el combate
		# continúa en silencio cuando ninguno de los personajes aporta una pista.
	if _global_music_cache.is_empty():
		return null
	return _global_music_cache.pick_random()


## WAV PCM de 16 bits (mono o estéreo) -> AudioStreamWAV. Devuelve null si no es compatible.
func wav_from_bytes(b: PackedByteArray) -> AudioStreamWAV:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var pos := 12
	var channels := 0
	var rate := 0
	var bits := 0
	var fmt_tag := 0
	var data := PackedByteArray()
	while pos + 8 <= b.size():
		var cid := b.slice(pos, pos + 4).get_string_from_ascii()
		var csz := b.decode_u32(pos + 4)
		var body := pos + 8
		if cid == "fmt " and body + 16 <= b.size():
			fmt_tag = b.decode_u16(body)
			channels = b.decode_u16(body + 2)
			rate = b.decode_u32(body + 4)
			bits = b.decode_u16(body + 14)
		elif cid == "data":
			data = b.slice(body, mini(body + csz, b.size()))
			break
		pos = body + csz + (csz & 1)
	if fmt_tag != 1 or bits != 16 or channels < 1 or channels > 2 or rate < 8000 or rate > 48000 or data.size() < 2:
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = channels == 2
	w.data = data
	return w


func log_mod_error(mod_id: String, msg: String) -> void:
	var line := "[%s] %s" % [mod_id, msg]
	mod_log.append(line)
	if mod_log.size() > 30:
		mod_log.pop_front()
	var f := FileAccess.open(MOD_LOG, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(mod_log) + "\n")


# ================================================================ scripts de mods

func _norm_rules(data, perms: Array, errors: Array) -> Array:
	var out: Array = []
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("rules", null)) != TYPE_ARRAY:
		errors.append("script: debe contener 'rules' (lista)")
		return out
	var rules: Array = data.rules
	if rules.size() > MAX_RULES:
		errors.append("script: demasiadas reglas (máximo %d)" % MAX_RULES)
		return out
	for r in rules:
		if typeof(r) != TYPE_DICTIONARY:
			errors.append("script: regla inválida")
			continue
		var on := str(r.get("on", ""))
		if not SCRIPT_EVENTS.has(on):
			errors.append("script: evento desconocido '%s'" % on)
			continue
		var rule := {
			"on": on,
			"slot": str(r.get("slot", "")),
			"every": int(_num(r, "every", 5, 3600, 30, "script", errors)),
			"chance": _num(r, "chance", 0.0, 1.0, 1.0, "script", errors),
			"cooldown": int(_num(r, "cooldown", 0, 7200, 0, "script", errors)),
			"cond": _norm_cond(r.get("if", {}), errors),
			"do": [],
		}
		if rule.slot != "" and not SLOTS.has(rule.slot):
			errors.append("script: ranura desconocida '%s'" % rule.slot)
		var acts = r.get("do", [])
		if typeof(acts) != TYPE_ARRAY or acts.size() == 0 or acts.size() > MAX_DO:
			errors.append("script: cada regla necesita entre 1 y %d acciones" % MAX_DO)
		else:
			for a in acts:
				var na := _norm_action(a, perms, errors)
				if not na.is_empty():
					rule["do"].append(na)
		out.append(rule)
	return out


func _norm_cond(c, errors: Array) -> Dictionary:
	var out := {}
	if typeof(c) != TYPE_DICTIONARY:
		return out
	for k in c.keys():
		match str(k):
			"hp_lt", "hp_gt":
				out[k] = clampf(_number_value(c[k], 0.0, "script: condición " + str(k), errors), 0.0, 1.0)
			"energy_gte", "combo_gte", "enemy_dist_lt", "enemy_dist_gt":
				out[k] = _number_value(c[k], 0.0, "script: condición " + str(k), errors)
			"airborne":
				out[k] = bool(c[k])
			"phase_is":
				out[k] = str(c[k]).substr(0, 24)
			"attack_id":
				out[k] = str(c[k]).substr(0, 64)
			"has_status", "enemy_has_status":
				out[k] = str(c[k]).substr(0, 16)
			"var_gte":
				var arr = c[k]
				if typeof(arr) == TYPE_ARRAY and arr.size() == 2:
					out[k] = [str(arr[0]).substr(0, 16), _number_value(arr[1], 0.0, "script: var_gte", errors)]
				else:
					errors.append("script: 'var_gte' debe ser [nombre, valor]")
			_:
				errors.append("script: condición desconocida '%s'" % str(k))
	return out


func _norm_action(a, perms: Array, errors: Array) -> Dictionary:
	if typeof(a) != TYPE_DICTIONARY or not a.has("act"):
		errors.append("script: acción inválida (falta 'act')")
		return {}
	var act := str(a.act)
	if not SCRIPT_ACTIONS.has(act):
		errors.append("script: acción desconocida '%s'" % act)
		return {}
	var need: String = SCRIPT_ACTIONS[act]
	if need != "" and not perms.has(need):
		errors.append("El script usa '%s' pero el manifiesto no declara el permiso '%s'" % [act, need])
		return {}
	var tgt := str(a.get("target", "self"))
	if tgt != "self" and tgt != "enemy":
		errors.append("script: 'target' debe ser self o enemy")
		tgt = "self"
	var out := {"act": act, "target": tgt}
	var lab := "script " + act
	match act:
		"heal":
			out["amount"] = _num(a, "amount", 0.0, 300.0, 10.0, lab, errors)
		"energy":
			out["amount"] = _num(a, "amount", -100.0, 100.0, 10.0, lab, errors)
		"damage":
			out["type"] = str(a.get("type", "magic")).substr(0, 16)
			out["amount"] = _num(a, "amount", 0.0, 300.0, 10.0, lab, errors)
		"status":
			out["type"] = str(a.get("type", "regen")).substr(0, 16)
			out["duration"] = int(_num(a, "duration", 1, 900, 60, lab, errors, out.type == "webbed"))
			out["strength"] = _num(a, "strength", 0.0, 5.0, 1.0, lab, errors)
		"knockback":
			out["x"] = _num(a, "x", -20.0, 20.0, 5.0, lab, errors)
			out["y"] = _num(a, "y", -20.0, 20.0, -3.0, lab, errors)
		"teleport":
			var mode := str(a.get("mode", "offset"))
			if mode != "behind_enemy" and mode != "offset":
				errors.append("script: teleport.mode debe ser behind_enemy u offset")
				mode = "offset"
			out["mode"] = mode
			out["x"] = _num(a, "x", -400.0, 400.0, 100.0, lab, errors)
		"phase":
			out["to"] = str(a.get("to", "base")).substr(0, 24)
		"timestop":
			out["frames"] = int(_num(a, "frames", 10, 180, 60, lab, errors))
		"add_var":
			out["name"] = str(a.get("name", "v")).substr(0, 16)
			out["amount"] = _num(a, "amount", -50.0, 50.0, 1.0, lab, errors)
		"heal_percent", "heal_all":
			out["amount"] = _num(a, "amount", 0.0, 1.0, 0.5, lab, errors)
		"heal_area":
			out["amount"] = _num(a, "amount", 0.0, 1.0, 0.5, lab, errors)
			out["radius"] = _num(a, "radius", 20.0, 900.0, 260.0, lab, errors)
		"set_background":
			var theme := str(a.get("theme", "night"))
			if not ["night", "sunset", "storm", "void", "forest"].has(theme):
				errors.append("script: tema de fondo no permitido")
				theme = "night"
			out["theme"] = theme
		"shake_zone":
			out["radius"] = _num(a, "radius", 20.0, 900.0, 240.0, lab, errors)
			out["strength"] = _num(a, "strength", 1.0, 24.0, 8.0, lab, errors)
			out["frames"] = int(_num(a, "frames", 1, 180, 36, lab, errors))
		"break_structure":
			out["radius"] = _num(a, "radius", 20.0, 900.0, 240.0, lab, errors)
		"spawn_structure":
			out["w"] = _num(a, "w", 20.0, 400.0, 100.0, lab, errors)
			out["h"] = _num(a, "h", 20.0, 300.0, 120.0, lab, errors)
			out["hp"] = _num(a, "hp", 1.0, 2000.0, 300.0, lab, errors)
			out["duration"] = int(_num(a, "duration", 30, 900, 480, lab, errors))
		"shockwave":
			var shock_color := str(a.get("color", "#9fe8ff"))
			if not Color.html_is_valid(shock_color):
				errors.append("script: shockwave.color debe ser hexadecimal")
				shock_color = "#9fe8ff"
			out["color"] = Color(shock_color)
			out["radius"] = _num(a, "radius", 16.0, 360.0, 140.0, lab, errors, true)
			out["duration"] = int(_num(a, "duration", 4, 90, 24, lab, errors, true))
			out["thickness"] = _num(a, "thickness", 2.0, 40.0, 8.0, lab, errors, true)
			out["offset_x"] = _num(a, "offset_x", -500.0, 500.0, 0.0, lab, errors)
			out["offset_y"] = _num(a, "offset_y", -500.0, 500.0, -60.0, lab, errors)
		"aura":
			var aura_color := str(a.get("color", "#9fe8ff"))
			if not Color.html_is_valid(aura_color):
				errors.append("script: aura.color debe ser hexadecimal")
				aura_color = "#9fe8ff"
			out["color"] = Color(aura_color)
			out["radius"] = _num(a, "radius", 12.0, 180.0, 54.0, lab, errors, true)
			out["intensity"] = _num(a, "intensity", 0.05, 0.9, 0.55, lab, errors, true)
			out["duration"] = int(_num(a, "duration", 1, 3600, 300, lab, errors, true))
			out["pulse"] = _num(a, "pulse", 0.0, 0.5, 0.08, lab, errors, true)
		"particles":
			var particle_color := str(a.get("color", "#9fe8ff"))
			if not Color.html_is_valid(particle_color):
				errors.append("script: particles.color debe ser hexadecimal")
				particle_color = "#9fe8ff"
			out["color"] = Color(particle_color)
			out["count"] = int(_num(a, "count", 1, 64, 16, lab, errors, true))
			out["life"] = int(_num(a, "life", 2, 180, 36, lab, errors, true))
			out["speed"] = _num(a, "speed", 0.0, 24.0, 3.0, lab, errors, true)
			out["gravity"] = _num(a, "gravity", -1.5, 1.5, 0.08, lab, errors, true)
			out["size"] = _num(a, "size", 0.5, 12.0, 3.0, lab, errors, true)
			out["spread"] = _num(a, "spread", 0.0, TAU, TAU, lab, errors, true)
			out["offset_x"] = _num(a, "offset_x", -500.0, 500.0, 0.0, lab, errors)
			out["offset_y"] = _num(a, "offset_y", -500.0, 500.0, -60.0, lab, errors)
		"visual_event":
			var event_kind := str(a.get("event", "burst"))
			if not ["ring", "burst", "lightning", "smoke", "shards", "glitch"].has(event_kind):
				errors.append("script: visual_event no permitido")
				event_kind = "burst"
			var event_color := str(a.get("color", "#9fe8ff"))
			if not Color.html_is_valid(event_color):
				errors.append("script: visual_event.color debe ser hexadecimal")
				event_color = "#9fe8ff"
			out["event"] = event_kind
			out["color"] = Color(event_color)
			out["size"] = _num(a, "size", 8.0, 220.0, 64.0, lab, errors)
			out["duration"] = int(_num(a, "duration", 4, 180, 36, lab, errors, true))
			out["offset_x"] = _num(a, "offset_x", -500.0, 500.0, 0.0, lab, errors)
			out["offset_y"] = _num(a, "offset_y", -500.0, 500.0, -60.0, lab, errors)
		"visual_form":
			var form_style := str(a.get("style", "aura"))
			if not ["aura", "glitch", "shadow", "fire", "ice", "electric", "normal"].has(form_style):
				errors.append("script: estilo visual no permitido")
				form_style = "aura"
			var tint_text := str(a.get("tint", "#a78bfa"))
			if not Color.html_is_valid(tint_text):
				errors.append("script: visual_form.tint debe ser un color hexadecimal")
				tint_text = "#a78bfa"
			out["style"] = form_style
			out["tint"] = Color(tint_text)
			out["scale"] = _num(a, "scale", 0.5, 1.8, 1.0, lab, errors, true)
			out["duration"] = int(_num(a, "duration", 1, 3600, 300, lab, errors, true))
		"copy_skill":
			var copy_slot := str(a.get("slot", "ulti"))
			if not ATTACK_SLOTS.has(copy_slot):
				errors.append("script: copy_skill.slot debe ser una ranura de ataque")
				copy_slot = "ulti"
			out["slot"] = copy_slot
			out["duration"] = int(_num(a, "duration", 1, 1800, 300, lab, errors, true))
		"set_skin":
			var skin_id := str(a.get("skin", "default"))
			var skin_rx := RegEx.new()
			skin_rx.compile("^[a-z0-9_]{1,24}$")
			if skin_rx.search(skin_id) == null:
				errors.append("script: id de skin inválido")
				skin_id = "default"
			out["skin"] = skin_id
			out["duration"] = int(_num(a, "duration", 1, 1800, 300, lab, errors, true))
		"corrupt":
			var corrupt_style := str(a.get("style", "digital"))
			if not ["digital", "dark", "infected", "ice", "stone"].has(corrupt_style):
				errors.append("script: estilo de corrupción no permitido")
				corrupt_style = "digital"
			out["style"] = corrupt_style
			out["level"] = int(_num(a, "level", 1, 3, 1, lab, errors, true))
			out["duration"] = int(_num(a, "duration", 1, 3600, 300, lab, errors, true))
		"disguise":
			out["duration"] = int(_num(a, "duration", 1, 1800, 300, lab, errors, true))
		"restore_visual":
			pass
		"afterimage":
			out["count"] = int(_num(a, "count", 1, 8, 4, lab, errors, true))
			out["duration"] = int(_num(a, "duration", 6, 60, 24, lab, errors, true))
			var trail_color := str(a.get("color", "#9fe8ff"))
			if not Color.html_is_valid(trail_color):
				errors.append("script: afterimage.color debe ser hexadecimal")
				trail_color = "#9fe8ff"
			out["color"] = Color(trail_color)
		"portal":
			var portal_mode := str(a.get("mode", "behind_enemy"))
			if not ["behind_enemy", "offset"].has(portal_mode):
				errors.append("script: portal.mode debe ser behind_enemy u offset")
				portal_mode = "behind_enemy"
			out["mode"] = portal_mode
			out["x"] = _num(a, "x", -400.0, 400.0, 140.0, lab, errors)
		"cinematic":
			out.merge(_norm_cinematic(a, perms, errors), true)
		"cinematic_cancel":
			pass
	return out


func _norm_cinematic(a: Dictionary, perms: Array, errors: Array) -> Dictionary:
	var lab := "script cinematic"
	var extended := a.has("camera") or a.has("art") or a.has("pause_frames") or a.has("audio")
	var duration := _num(a, "frames", 10, 600 if extended else 240, 90, lab, errors, true)
	if duration != floorf(duration):
		errors.append(lab + ": frames debe ser entero")
	var out := {"frames": int(duration), "title": str(a.get("title", "¡TRANSFORMACIÓN!")).substr(0, 32)}
	for key in ["letterbox", "cancel_on_interrupt"]:
		if a.has(key) and typeof(a[key]) != TYPE_BOOL:
			errors.append(lab + ": " + key + " debe ser booleano")
		out[key] = bool(a.get(key, true))
	var pause := _num(a, "pause_frames", 0, mini(120, int(duration)), 0, lab, errors, true)
	if pause != floorf(pause):
		errors.append(lab + ": pause_frames debe ser entero")
	if pause > 0 and not perms.has("time"):
		errors.append(lab + ": pause_frames requiere permiso time")
	out["pause_frames"] = int(pause)
	out["camera"] = []
	if a.has("camera"):
		var camera = a.camera
		if typeof(camera) != TYPE_ARRAY or camera.is_empty() or camera.size() > 16:
			errors.append(lab + ": camera debe contener entre 1 y 16 planos")
		else:
			var last := -1
			for raw in camera:
				if typeof(raw) != TYPE_DICTIONARY:
					errors.append(lab + ": plano inválido")
					continue
				for key in raw:
					if str(key) not in ["at", "target", "zoom", "offset_x", "offset_y", "rotation", "ease"]:
						errors.append(lab + ": campo de plano desconocido " + str(key))
				var at := _num(raw, "at", 0, int(duration), 0, lab, errors, true)
				if not raw.has("at") or at != floorf(at) or int(at) <= last or (last == -1 and at != 0):
					errors.append(lab + ": at entero, primer plano 0 y orden estrictamente ascendente")
				last = int(at)
				var target := str(raw.get("target", "stage"))
				if target not in ["self", "enemy", "both", "stage"]:
					errors.append(lab + ": target de plano debe ser self, enemy, both o stage")
				var ease := str(raw.get("ease", "smooth"))
				if ease not in ["linear", "smooth", "in", "out"]:
					errors.append(lab + ": ease debe ser linear, smooth, in u out")
				out.camera.append({"at": int(at), "target": target, "ease": ease,
					"zoom": _num(raw, "zoom", 0.75, 3.0, 1.0, lab, errors, true),
					"offset_x": _num(raw, "offset_x", -400.0, 400.0, 0.0, lab, errors, true),
					"offset_y": _num(raw, "offset_y", -400.0, 400.0, 0.0, lab, errors, true),
					"rotation": _num(raw, "rotation", -20.0, 20.0, 0.0, lab, errors, true)})
	var art := str(a.get("art", ""))
	if art != "" and not CINEMATIC_ART_KEYS.has(art):
		errors.append(lab + ": art debe ser cinematic_1..cinematic_4")
	if a.has("art_opacity") and art == "":
		errors.append(lab + ": art_opacity requiere art")
	out["art"] = art
	out["art_opacity"] = _num(a, "art_opacity", 0.0, 1.0, 1.0, lab, errors, true)
	# An older visual cutscene with a named sheet can receive audio from the
	# editor without repackaging its rules. Explicit empty string is silence.
	var audio = a.get("audio", art)
	if typeof(audio) != TYPE_STRING or (audio != "" and not CINEMATIC_AUDIO_KEYS.has(audio)):
		errors.append(lab + ": audio debe ser cinematic_1..cinematic_4 o vacío")
		audio = ""
	out["audio"] = audio
	out["legacy"] = not extended
	return out
