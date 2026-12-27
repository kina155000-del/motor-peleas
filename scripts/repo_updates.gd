extends Node
## Read-only official repository; no token, upload, arbitrary URL or automatic install.
signal changed
const CATALOG := "https://kina155000-del.github.io/motor-peleas/catalog.json"
const RAW := "https://raw.githubusercontent.com/kina155000-del/motor-peleas/"
const REPO := "kina155000-del/motor-peleas"
const TEMP := "user://repo_update_pending.cha"
const HASH_CACHE := "user://repo_update_hashes.cfg"
const MAX_CATALOG := 2 * 1024 * 1024
const MAX_PACKAGE := 128 * 1024 * 1024
const BLOCK := 512 * 1024
var available: Array[Dictionary] = []
var state := "idle"
var detail := ""
var progress := 0.0
var notified := false
var return_screen := "mods"
var pending: Dictionary = {}
var _request: HTTPRequest
var _serial := 0
var _auto_started := false
var _last_rows: Array[Dictionary] = []
var _cache := ConfigFile.new()

func _ready() -> void:
	_request = HTTPRequest.new()
	_request.max_redirects = 0
	_request.accept_gzip = false
	add_child(_request)
	_request.request_completed.connect(_completed)
	DirAccess.remove_absolute(TEMP)
	_cache.load(HASH_CACHE)

func _process(_delta: float) -> void:
	if state == "downloading" and not pending.is_empty():
		progress = clampf(float(_request.get_downloaded_bytes()) / float(pending.size), 0.0, 1.0)

func schedule_auto_check() -> void:
	if _auto_started:
		return
	_auto_started = true
	# Never add network I/O to the engine startup path.
	await get_tree().create_timer(5.0).timeout
	# Wait for selection/menu rather than competing with a live fight.
	while Game.main != null and Game.main.current_name == "fight":
		await get_tree().create_timer(3.0).timeout
	if state == "idle" and detail.is_empty():
		start_check()

func start_check() -> void:
	if state in ["checking", "comparing", "downloading", "verifying", "ready_install", "installing"]:
		return
	_serial += 1
	state = "checking"
	detail = "Consultando catálogo oficial…"
	_request.download_file = ""
	_request.timeout = 15.0
	_request.body_size_limit = MAX_CATALOG
	changed.emit()
	if _request.request(CATALOG) != OK:
		_fail("No se pudo iniciar la consulta. Puedes intentarlo de nuevo.")

func refresh_local() -> void:
	if state in ["idle", "error"] and not _last_rows.is_empty():
		_serial += 1
		await _compare(_last_rows, _serial)

func _matches(pattern: String, value: String) -> bool:
	var rx := RegEx.new()
	return rx.compile(pattern) == OK and rx.search(value) != null

func _safe_file(value: String) -> bool:
	if value.length() < 5 or value.length() > 240 or value.contains("\\") or value.contains(":"):
		return false
	for part in value.split("/", true):
		if part.is_empty() or part == "." or part == "..":
			return false
		for c in part:
			if c.unicode_at(0) < 32 or c.unicode_at(0) == 127:
				return false
	return value.get_extension().to_lower() in ["cha", "zip"]

## Only derive pinned raw URLs from our repository and commit. Ignore arbitrary
## catalog-provided download URLs, redirects and older duplicate catalog rows.
func parse_catalog(data) -> Dictionary:
	if not data is Dictionary or data.get("schema") != 1 or data.get("api") != 1 or data.get("repository") != REPO or not data.get("characters") is Array:
		return {"ok": false}
	var commit := str(data.get("source_commit", ""))
	if not _matches("^[0-9a-f]{40}$", commit) or data.characters.size() > 1000:
		return {"ok": false}
	var rows: Array[Dictionary] = []
	var ids := {}
	for r in data.characters:
		if not r is Dictionary or r.get("latest", false) != true:
			continue
		var id := str(r.get("id", ""))
		var version := str(r.get("version", ""))
		var name := str(r.get("name", ""))
		var sha := str(r.get("sha256", ""))
		var f := str(r.get("file", ""))
		var size = r.get("size")
		if not _matches("^[a-z0-9_]{2,32}$", id) or ids.has(id) or not _matches("^[vV]?[0-9][0-9a-zA-Z_.+-]{0,15}$", version) or name.is_empty() or name.length() > 96 or not _safe_file(f) or not _matches("^[0-9a-f]{64}$", sha) or r.get("api") != 1 or not (size is float or size is int) or float(size) != floorf(float(size)) or int(size) <= 0 or int(size) > MAX_PACKAGE:
			continue
		var parts := PackedStringArray()
		for part in f.split("/"):
			parts.append(part.uri_encode())
		ids[id] = true
		rows.append({"id":id, "name":name, "version":version, "sha256":sha, "size":int(size),
			"url":RAW + commit + "/character-packs/" + "/".join(parts)})
	return {"ok":true, "rows":rows}

func _version_cmp(local: String, remote: String) -> int:
	var a := local.trim_prefix("v").trim_prefix("V")
	var b := remote.trim_prefix("v").trim_prefix("V")
	# Match catalog's numeric token ordering and never offer an older version.
	return a.naturalnocasecmp_to(b)

func _bundle_hashes() -> Dictionary:
	var out := {}
	if FileAccess.file_exists(CharDB.BUNDLED_MANIFEST):
		var m = JSON.parse_string(FileAccess.get_file_as_string(CharDB.BUNDLED_MANIFEST))
		if m is Dictionary and m.get("characters") is Array:
			for row in m.characters:
				if row is Dictionary:
					out[str(row.get("id",""))] = str(row.get("sha256",""))
	return out

func _local_path(ch: Dictionary) -> String:
	return str(ch.get("pack_ref", {}).get("path", ""))

## Incremental hashing keeps the menu responsive on TV and single-thread Web.
## Cache comparisons between sessions, but always verify a downloaded file fresh.
func _sha(path: String, serial: int, cache: bool = false) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > CharDB.MAX_CHA_BYTES:
		return ""
	var length := file.get_length()
	var mtime := FileAccess.get_modified_time(path)
	var key := path.sha256_text()
	if cache and mtime > 0 and _cache.get_value(key,"mtime",-1) == mtime and _cache.get_value(key,"size",-1) == length:
		return str(_cache.get_value(key,"sha",""))
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var remaining := length
	while remaining > 0:
		while cache and Game.main != null and Game.main.current_name == "fight":
			if serial != _serial:
				return ""
			await get_tree().create_timer(1.0).timeout
		if serial != _serial:
			return ""
		var bytes := file.get_buffer(mini(remaining,BLOCK))
		if bytes.is_empty():
			return ""
		h.update(bytes)
		remaining -= bytes.size()
		await get_tree().process_frame
	var sha := h.finish().hex_encode()
	if cache:
		_cache.set_value(key,"mtime",mtime)
		_cache.set_value(key,"size",length)
		_cache.set_value(key,"sha",sha)
	return sha

func _compare(rows: Array[Dictionary], serial: int) -> void:
	state = "comparing"
	detail = "Comparando versiones instaladas…"
	changed.emit()
	var next: Array[Dictionary] = []
	var bundled := _bundle_hashes()
	for row in rows:
		if serial != _serial:
			return
		var r := row.duplicate()
		var ch = CharDB.get_character(r.id)
		if ch == null:
			# Invalid personal files are also protected by explicit replacement.
			r.kind = "personal" if FileAccess.file_exists(CharDB.USER_DIR.path_join(r.id + ".cha")) else "new"
			r.local_version = ""
		elif ch.source == "builtin" or _version_cmp(str(ch.version), r.version) > 0:
			continue
		else:
			r.local_version = str(ch.version)
			var newer := _version_cmp(str(ch.version), r.version) < 0
			if not newer:
				var hash := str(bundled.get(r.id,"")) if ch.source == "bundled" else await _sha(_local_path(ch), serial, true)
				if serial != _serial:
					return
				if hash == r.sha256:
					continue
			r.kind = "personal" if ch.source == "user" else ("update" if newer else "revision")
		next.append(r)
	_cache.save(HASH_CACHE)
	available = next
	state = "idle"
	detail = "No hay personajes nuevos ni actualizaciones." if next.is_empty() else "%d personaje(s) disponibles. Elige cuáles instalar." % next.size()
	changed.emit()

func download(row: Dictionary) -> void:
	if state not in ["idle", "error"] or not available.has(row):
		return
	if not str(row.url).begins_with(RAW):
		_fail("La dirección no pertenece al repositorio oficial.")
		return
	# Clear stale partial downloads and recheck the current roster.
	var ch = CharDB.get_character(row.id)
	if ch != null and (ch.source == "builtin" or _version_cmp(str(ch.version), row.version) > 0):
		_fail("La copia instalada no se puede reemplazar por una versión anterior.")
		return
	_serial += 1
	pending = row.duplicate()
	# The roster may have changed since the previous check in the Mods screen.
	if (ch != null and ch.source == "user") or FileAccess.file_exists(CharDB.USER_DIR.path_join(row.id + ".cha")):
		pending.kind = "personal"
	elif ch != null and pending.kind == "new":
		pending.kind = "update"
	progress = 0.0
	state = "downloading"
	detail = "Descargando %s…" % row.name
	DirAccess.remove_absolute(TEMP)
	_request.download_file = TEMP
	_request.timeout = 120.0
	_request.body_size_limit = int(row.size)
	changed.emit()
	if _request.request(row.url) != OK:
		_fail("No se pudo iniciar la descarga.")

func _completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var serial := _serial
	if state not in ["checking", "downloading"]:
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Sin conexión o descarga no disponible (HTTP %d). Puedes volver a intentar." % code)
		return
	if state == "checking":
		var parsed := parse_catalog(JSON.parse_string(body.get_string_from_utf8()))
		if not parsed.ok:
			_fail("El catálogo oficial no tiene un formato compatible.")
			return
		_last_rows = parsed.rows
		await _compare(_last_rows, serial)
		return
	state = "verifying"
	detail = "Verificando tamaño, integridad y compatibilidad…"
	progress = 1.0
	changed.emit()
	var row := pending.duplicate()
	var f := FileAccess.open(TEMP, FileAccess.READ)
	var length := f.get_length() if f != null else -1
	if f != null:
		f.close()
	if length != int(row.size):
		_fail("El tamaño descargado no coincide con el catálogo.")
		return
	var sha := await _sha(TEMP, serial)
	if serial != _serial:
		return
	if sha != row.sha256:
		_fail("La integridad SHA-256 no coincide. No se instaló nada.")
		return
	var r := CharDB.inspect_cha(TEMP)
	if not r.ok or str(r.character.id) != row.id or str(r.character.version) != row.version:
		_fail("Paquete incompatible, o ID/versión diferente del catálogo.")
		return
	pending.character = r.character
	pending.warnings = r.get("warnings", [])
	state = "ready_install"
	detail = "Paquete verificado. Confirma la instalación."
	changed.emit()

func _fail(message: String) -> void:
	_request.cancel_request()
	DirAccess.remove_absolute(TEMP)
	pending.clear()
	state = "error"
	detail = message
	changed.emit()

func cancel() -> void:
	if state == "installing":
		return
	_serial += 1
	_request.cancel_request()
	DirAccess.remove_absolute(TEMP)
	pending.clear()
	state = "idle"
	detail = "Operación cancelada. No se instaló nada."
	changed.emit()

func install(permissions: Array) -> void:
	if state != "ready_install":
		return
	var row := pending.duplicate()
	var ch = CharDB.get_character(row.id)
	if ch != null and (ch.source == "builtin" or _version_cmp(str(ch.version),row.version) > 0):
		_fail("La copia instalada cambió. No se reemplazará.")
		return
	state = "installing"
	detail = "Instalando %s…" % row.name
	changed.emit()
	await get_tree().process_frame
	var serial := _serial
	if await _sha(TEMP, serial) != row.sha256:
		_fail("El paquete cambió desde la verificación.")
		return
	# Keep an explicit backup outside the load directory, including custom audio.
	var old := CharDB.USER_DIR.path_join(row.id + ".cha")
	if FileAccess.file_exists(old):
		var folder := "user://repo_update_backups"
		if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
			_fail("No se pudo crear un respaldo. La copia local permanece intacta.")
			return
		var backup := folder.path_join(row.id + "-" + str(Time.get_unix_time_from_system()).replace(".","-") + ".cha")
		if DirAccess.copy_absolute(old, backup) != OK:
			_fail("No se pudo respaldar la copia personal. No se modificó nada.")
			return
	var result := CharDB.import_cha(TEMP, true, false, row.id, permissions, row.version)
	if not result.ok:
		_fail("No se pudo instalar: " + str(result.get("error", "paquete incompatible")))
		return
	CharDB.refresh_installed_character(result.character)
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
	DirAccess.remove_absolute(TEMP)
	available = available.filter(func(r): return r.id != row.id)
	pending.clear()
	state = "idle"
	detail = "%s v%s instalado." % [row.name, row.version]
	changed.emit()
