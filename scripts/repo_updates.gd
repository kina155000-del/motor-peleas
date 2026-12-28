extends Node
## Read-only official repository; packages install only after explicit individual or batch consent.
signal changed
const CATALOG := "https://kina155000-del.github.io/motor-peleas/catalog.json"
const RAW := "https://raw.githubusercontent.com/kina155000-del/motor-peleas/"
const REPO := "kina155000-del/motor-peleas"
const TEMP := "user://repo_update_pending.cha"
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
var _hash_file: FileAccess
var _last_skipped := 0
var _cached_only := false
var _last_progress_at := 0
var _last_bytes := 0
# Batch snapshots the rows selected at the explicit confirmation. It never
# changes the pinned URLs or bypasses the single-package validation pipeline.
var batch_active := false
var batch_total := 0
var batch_installed := 0
var batch_skipped := 0
var batch_failed: Array[String] = []
var _batch_rows: Array[Dictionary] = []
var _batch_permissions: Array = []
var _batch_current := 0
var _batch_failed_name := ""
var _batch_stop_requested := false

func batch_progress() -> float:
	if batch_total == 0:
		return 0.0
	var finished := batch_installed + batch_skipped + batch_failed.size()
	return clampf((float(finished) + progress) / float(batch_total), 0.0, 1.0)

func _batch_label(message: String) -> String:
	return "Lote %d/%d · %s" % [_batch_current, batch_total, message] if batch_active else message

func start_batch(rows: Array, approved_permissions: Array) -> void:
	if batch_active or state not in ["idle", "error"] or rows.is_empty():
		return
	var selected: Array[Dictionary] = []
	var seen := {}
	for row in rows:
		if not row is Dictionary or not available.has(row) or seen.has(row.id):
			return
		seen[row.id] = true
		selected.append(row.duplicate(true))
	for permission in approved_permissions:
		if not CharDB.PERMISSIONS.has(permission):
			return
	batch_active = true
	batch_total = selected.size()
	batch_installed = 0
	batch_skipped = 0
	batch_failed.clear()
	_batch_rows = selected
	_batch_permissions = approved_permissions.duplicate()
	_batch_current = 0
	_batch_stop_requested = false
	_schedule_batch_next()

func _schedule_batch_next() -> void:
	state = "batch_next"
	progress = 0.0
	changed.emit()
	_batch_next.call_deferred(_serial)

func _batch_next(expected_serial: int) -> void:
	if expected_serial != _serial or not batch_active or state != "batch_next":
		return
	if _batch_stop_requested or _batch_rows.is_empty():
		_finish_batch(_batch_stop_requested)
		return
	var row: Dictionary = _batch_rows.pop_front()
	_batch_current += 1
	_batch_failed_name = str(row.name)
	state = "batch_check"
	_serial += 1
	var serial := _serial
	detail = _batch_label("Comprobando %s…" % row.name)
	changed.emit()
	var ch = CharDB.get_character(row.id)
	var identical := false
	if ch != null:
		var cmp := _version_cmp(str(ch.version), _engine_version(row))
		if ch.source == "builtin" or cmp > 0:
			identical = true # nothing to install, never downgrade
		elif cmp == 0:
			var hash := str(_bundle_hashes().get(row.id, "")) if ch.source == "bundled" else await _sha(_local_path(ch), serial)
			if serial != _serial or not batch_active:
				return
			identical = hash == row.sha256
	if identical:
		available = available.filter(func(r): return r.id != row.id)
		batch_skipped += 1
		_schedule_batch_next()
		return
	_download_row(row)

func _finish_batch(cancelled: bool, fatal: String = "") -> void:
	batch_active = false
	_batch_rows.clear()
	_batch_permissions.clear()
	_batch_stop_requested = false
	progress = 0.0
	state = "error" if not fatal.is_empty() else "idle"
	var remaining := maxi(0, batch_total - batch_installed - batch_skipped - batch_failed.size())
	detail = "%s: %d instalados · %d omitidos · %d errores · %d pendientes." % [
		"Lote cancelado" if cancelled else "Lote terminado", batch_installed, batch_skipped, batch_failed.size(), remaining]
	if not fatal.is_empty():
		detail += " " + fatal
	if not batch_failed.is_empty():
		detail += " Primer error: " + batch_failed[0] + " Reintenta con Descargar todos."
	changed.emit()

func skip_batch_personal() -> void:
	# Rejecting a personal replacement skips only this entry. The global Cancel
	# button remains available for stopping the whole batch.
	if not batch_active or state != "ready_install" or pending.get("kind") != "personal":
		return
	_serial += 1
	var clean := _clean_temp()
	pending.clear()
	batch_skipped += 1
	if clean:
		_schedule_batch_next()
	else:
		_finish_batch(true, "No se pudo borrar el archivo temporal.")


func _ready() -> void:
	# Only known temporary files belonging to this updater are removed.
	DirAccess.remove_absolute(TEMP)
	DirAccess.remove_absolute("user://repo_update_hashes.cfg") # legacy stale cache

func _new_request(serial: int) -> HTTPRequest:
	_stop_request()
	var request := HTTPRequest.new()
	request.max_redirects = 0
	request.accept_gzip = false
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, headers: PackedStringArray, body: PackedByteArray):
		if serial == _serial and is_instance_valid(request) and request == _request:
			_completed(result, code, headers, body, serial))
	_request = request
	return request

func _stop_request() -> void:
	if is_instance_valid(_request):
		_request.cancel_request()
		_request.queue_free()
	_request = null

func _close_hash() -> void:
	if _hash_file != null:
		_hash_file.close()
	_hash_file = null

func _clean_temp() -> bool:
	_stop_request()
	_close_hash()
	var dir := DirAccess.open("user://")
	if DirAccess.dir_exists_absolute(TEMP):
		return false
	return not (FileAccess.file_exists(TEMP) or (dir!=null and dir.is_link(TEMP.get_file()))) or DirAccess.remove_absolute(TEMP) == OK

func _process(_delta: float) -> void:
	if state == "downloading" and not pending.is_empty() and is_instance_valid(_request):
		var received := _request.get_downloaded_bytes()
		progress = clampf(float(received) / float(pending.size), 0.0, 1.0)
		if received != _last_bytes:
			_last_bytes = received
			_last_progress_at = Time.get_ticks_msec()
		# Large packages tolerate slow links, but a stopped transfer remains cancelable.
		if Time.get_ticks_msec() - _last_progress_at > 45000:
			_fail("La descarga dejó de recibir datos. Reintenta con una conexión estable.")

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
	if batch_active or state in ["checking", "comparing", "downloading", "verifying", "ready_install", "installing"]:
		return
	_serial += 1
	state = "checking"
	detail = "Consultando catálogo oficial…"
	var request := _new_request(_serial)
	request.download_file = ""
	request.timeout = 20.0
	request.body_size_limit = MAX_CATALOG
	changed.emit()
	if request.request(CATALOG + "?consulta=" + str(Time.get_unix_time_from_system())) != OK:
		_fail("No se pudo iniciar la consulta. Puedes intentarlo de nuevo.")

func refresh_local() -> void:
	if not batch_active and state in ["idle", "error"] and not _last_rows.is_empty():
		_serial += 1
		await _compare(_last_rows, _serial, _last_skipped)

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
func _text_ok(value, limit: int) -> bool:
	if not value is String or value.strip_edges().is_empty() or value.length() > limit:
		return false
	for c in value:
		if c.unicode_at(0) < 32 or c.unicode_at(0) == 127:
			return false
	return true

func parse_catalog(data) -> Dictionary:
	var failure := {"ok":false,"rows":[],"skipped":0}
	if not data is Dictionary or data.get("schema") != 1 or data.get("api") != 1 or data.get("repository") != REPO or not data.get("characters") is Array:
		return failure
	var commit := str(data.get("source_commit", ""))
	if not _matches("^[0-9a-f]{40}$", commit) or data.characters.size() > 1000:
		return failure
	var rows: Array[Dictionary] = []
	var counts := {}
	var skipped := 0
	for r in data.characters:
		if r is Dictionary and r.get("latest") is bool and r.latest and r.get("id") is String:
			counts[r.id] = int(counts.get(r.id,0))+1
	for r in data.characters:
		if not r is Dictionary or not r.get("latest") is bool:
			skipped += 1
			continue
		if not r.latest:
			continue
		var id = r.get("id")
		var version = r.get("version")
		var engine_version = r.get("engine_version",str(version).substr(0,16))
		var name = r.get("name")
		var sha = r.get("sha256")
		var f = r.get("file")
		var size = r.get("size")
		if not id is String or not _matches("^[a-z0-9_]{2,32}$", id) or counts.get(id,0)!=1 or not _text_ok(version,80) or not _text_ok(engine_version,16) or not _text_ok(name,120) or not f is String or not _safe_file(f) or not sha is String or not _matches("^[0-9a-f]{64}$", sha) or r.get("api") != 1 or not (size is float or size is int) or not is_finite(float(size)) or float(size) != floorf(float(size)) or float(size) <= 0 or float(size) > MAX_PACKAGE:
			skipped += 1
			continue
		var parts := PackedStringArray()
		for part in f.split("/"):
			parts.append(part.uri_encode())
		rows.append({"id":id,"name":name,"version":version,"engine_version":engine_version,"sha256":sha,"size":int(size),
			"url":RAW + commit + "/character-packs/" + "/".join(parts)})
	return {"ok":not rows.is_empty() or skipped==0,"rows":rows,"skipped":skipped}

func _engine_version(row: Dictionary) -> String:
	return str(row.get("engine_version",str(row.version).substr(0,16)))

## Match publisher's version_key: runs of digits (numeric) and other chars
## (lexical), prefix v stripped once. Compare numeric strings without overflow.
func _version_cmp(local: String, remote: String) -> int:
	var rx := RegEx.new()
	rx.compile("[0-9]+|[^0-9]+")
	var a := local.substr(1) if local.begins_with("v") or local.begins_with("V") else local
	var b := remote.substr(1) if remote.begins_with("v") or remote.begins_with("V") else remote
	var left := rx.search_all(a)
	var right := rx.search_all(b)
	for i in range(mini(left.size(),right.size())):
		var x := left[i].get_string()
		var y := right[i].get_string()
		var xd := x[0].is_valid_int()
		var yd := y[0].is_valid_int()
		if xd != yd:
			return 1 if xd else -1
		if xd:
			while x.length()>1 and x.begins_with("0"):
				x=x.substr(1)
			while y.length()>1 and y.begins_with("0"):
				y=y.substr(1)
			if x.length()!=y.length():
				return signi(x.length()-y.length())
		var order := x.to_lower().casecmp_to(y.to_lower())
		if order!=0:
			return order
	return signi(left.size()-right.size())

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

## Every check hashes personal same-version files afresh (not just size/mtime).
## Yield between blocks and close the handle immediately on cancellation, even
## on Windows where removing an open file fails.
func _sha(path: String, serial: int, pause_during_fight: bool = false) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > CharDB.MAX_CHA_BYTES:
		return ""
	_hash_file = file
	var length := file.get_length()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var remaining := length
	while remaining > 0:
		while pause_during_fight and is_instance_valid(Game.main) and Game.main.current_name == "fight":
			if serial != _serial:
				return ""
			await get_tree().create_timer(1.0).timeout
		if serial != _serial:
			return ""
		var wanted := mini(remaining,BLOCK)
		var bytes := file.get_buffer(wanted)
		if bytes.size()!=wanted:
			_close_hash()
			return ""
		h.update(bytes)
		remaining -= bytes.size()
		await get_tree().process_frame
	if serial != _serial:
		return ""
	_close_hash()
	return h.finish().hex_encode()

func _snapshot(id: String, serial: int) -> Dictionary:
	var current = CharDB.get_character(id)
	var path := CharDB.USER_DIR.path_join(id + ".cha")
	var exists := FileAccess.file_exists(path)
	var dir := DirAccess.open(CharDB.USER_DIR)
	var linked := dir!=null and dir.is_link(path.get_file())
	var hash := await _sha(path,serial) if exists and not linked else ""
	var active := _local_path(current) if current!=null and current.source=="user" else ""
	var alternate := active!="" and active!=path
	var active_hash := await _sha(active,serial) if alternate and serial==_serial else ""
	return {"source":str(current.source) if current!=null else "",
		"version":str(current.version) if current!=null else "",
		"personal":exists or linked,"sha256":hash,"alternate":active if alternate else "",
		"alternate_sha256":active_hash}

func _compare(rows: Array[Dictionary], serial: int, skipped: int = 0) -> void:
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
		elif ch.source == "builtin" or _version_cmp(str(ch.version), _engine_version(r)) > 0:
			continue
		else:
			r.local_version = str(ch.version)
			var newer := _version_cmp(str(ch.version), _engine_version(r)) < 0
			if not newer:
				var hash := str(bundled.get(r.id,"")) if ch.source == "bundled" else await _sha(_local_path(ch), serial, true)
				if serial != _serial:
					return
				if hash == r.sha256:
					continue
			r.kind = "personal" if ch.source == "user" else ("update" if newer else "revision")
		next.append(r)
	if serial != _serial:
		return
	available = next
	state = "idle"
	detail = "No hay personajes nuevos ni actualizaciones." if next.is_empty() else "%d personaje(s) disponibles. Elige cuáles instalar." % next.size()
	if _cached_only:
		detail += " · Último catálogo verificado; busca novedades para actualizarlo."
	if skipped > 0:
		detail += " · %d entrada(s) incompatibles omitidas." % skipped
	changed.emit()

func download(row: Dictionary) -> void:
	if batch_active or state not in ["idle", "error"] or not available.has(row):
		return
	batch_failed.clear()
	_download_row(row)

func _download_row(row: Dictionary) -> void:
	if not str(row.url).begins_with(RAW):
		_fail("La dirección no pertenece al repositorio oficial.")
		return
	# Clear stale partial downloads and recheck the current roster.
	var ch = CharDB.get_character(row.id)
	if ch != null and (ch.source == "builtin" or _version_cmp(str(ch.version), _engine_version(row)) > 0):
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
	detail = _batch_label("Descargando %s…" % row.name)
	if not _clean_temp():
		_fail("No se pudo limpiar la descarga temporal. Comprueba el almacenamiento.")
		return
	var request := _new_request(_serial)
	request.download_file = TEMP
	# 64 KiB/s plus setup time, up to 30 minutes; idle transfers time out sooner.
	request.timeout = clampf(30.0 + float(row.size)/65536.0,120.0,1800.0)
	request.body_size_limit = int(row.size)
	_last_bytes = 0
	_last_progress_at = Time.get_ticks_msec()
	changed.emit()
	if _request_package(request, row) != OK:
		_fail("No se pudo iniciar la descarga.")

# Separate transport call for offline tests; production accepts only pinned RAW.
func _request_package(request: HTTPRequest, row: Dictionary) -> Error:
	return request.request(row.url)

func _completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, request_serial: int = -1) -> void:
	var serial := _serial if request_serial < 0 else request_serial
	if serial != _serial:
		return
	if state not in ["checking", "downloading"]:
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		var message := "Sin conexión o descarga no disponible (HTTP %d). Puedes volver a intentar." % code
		if result == HTTPRequest.RESULT_TIMEOUT:
			message = "Se agotó el tiempo de espera. Puedes volver a intentar."
		elif result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			message = "El servidor envió más datos de los permitidos."
		elif result in [HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN,HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR]:
			message = "No se pudo guardar la descarga. Comprueba el almacenamiento."
		elif code == 404:
			message = "El personaje no está disponible en esta versión del catálogo. Busca novedades."
		_fail(message)
		return
	if state == "checking":
		var json := JSON.new()
		if body.size()>MAX_CATALOG or json.parse(body.get_string_from_utf8())!=OK:
			_fail("El catálogo oficial no tiene un formato compatible.")
			return
		var parsed := parse_catalog(json.data)
		if not parsed.ok:
			_fail("El catálogo oficial no tiene un formato compatible.")
			return
		_cached_only = false
		_last_rows = parsed.rows
		_last_skipped = parsed.skipped
		await _compare(_last_rows, serial,_last_skipped)
		return
	state = "verifying"
	detail = _batch_label("Verificando tamaño, integridad y compatibilidad…")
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
	if not r.ok or str(r.character.id) != row.id or str(r.character.version) != _engine_version(row):
		_fail("Paquete incompatible, o ID/versión diferente del catálogo.")
		return
	pending.character = r.character
	pending.warnings = r.get("warnings", [])
	var snapshot := await _snapshot(row.id,serial)
	if serial != _serial:
		return
	if (snapshot.personal and snapshot.sha256.is_empty()) or (not snapshot.alternate.is_empty() and snapshot.alternate_sha256.is_empty()):
		_fail("No se pudo comprobar tu copia personal. No se reemplazará.")
		return
	if snapshot.personal or not snapshot.alternate.is_empty():
		pending.kind = "personal"
	pending.snapshot = snapshot
	state = "ready_install"
	detail = _batch_label("Paquete verificado. Confirma la instalación.")
	if batch_active and pending.kind != "personal":
		# Bulk permission scope is fixed once, at the initial explicit prompt.
		for permission in r.character.permissions:
			if not _batch_permissions.has(permission):
				_fail("Permisos no autorizados. Revisa este personaje individualmente.")
				return
		await install(_batch_permissions)
	else:
		changed.emit()

func _fail(message: String) -> void:
	if state == "checking":
		_cached_only = true
	_serial += 1
	var clean := _clean_temp()
	pending.clear()
	if batch_active:
		batch_failed.append(_batch_failed_name + ": " + message)
		if clean:
			_schedule_batch_next()
		else:
			_finish_batch(true, message + " No se pudo borrar el archivo temporal.")
		return
	state = "error"
	detail = message if clean else message + " No se pudo borrar el archivo temporal."
	changed.emit()

func cancel() -> void:
	if state == "installing":
		if batch_active:
			_batch_stop_requested = true
			detail = _batch_label("Terminando instalación actual antes de cancelar…")
			changed.emit()
		return
	if batch_active:
		_serial += 1
		var batch_clean := _clean_temp()
		pending.clear()
		_finish_batch(true, "" if batch_clean else "No se pudo borrar el archivo temporal.")
		return
	_serial += 1
	var clean := _clean_temp()
	pending.clear()
	state = "idle" if clean else "error"
	detail = "Operación cancelada. No se instaló nada." if clean else "Operación cancelada, pero no se pudo limpiar el archivo temporal."
	changed.emit()

func install(permissions: Array) -> void:
	if state != "ready_install":
		return
	var row := pending.duplicate()
	var ch = CharDB.get_character(row.id)
	if ch != null and (ch.source == "builtin" or _version_cmp(str(ch.version),_engine_version(row)) > 0):
		_fail("La copia instalada cambió. No se reemplazará.")
		return
	state = "installing"
	detail = _batch_label("Instalando %s…" % row.name)
	changed.emit()
	await get_tree().process_frame
	var serial := _serial
	var snapshot := await _snapshot(row.id,serial)
	if snapshot != row.get("snapshot",{}):
		_fail("La copia local cambió desde la revisión. Comprueba el catálogo y vuelve a confirmar.")
		return
	if await _sha(TEMP, serial) != row.sha256:
		_fail("El paquete cambió desde la verificación.")
		return
	# Keep an explicit backup outside the load directory, including custom audio.
	var old := CharDB.USER_DIR.path_join(row.id + ".cha")
	if FileAccess.file_exists(old):
		var folder := "user://repo_update_backups"
		if not DirAccess.dir_exists_absolute(folder):
			DirAccess.make_dir_recursive_absolute(folder)
		if not DirAccess.dir_exists_absolute(folder):
			_fail("No se pudo crear un respaldo. La copia local permanece intacta.")
			return
		var backup := folder.path_join(row.id + "-" + str(Time.get_unix_time_from_system()).replace(".","-") + ".cha")
		var backup_temp := backup + ".tmp"
		if DirAccess.copy_absolute(old, backup_temp) != OK or await _sha(backup_temp,serial) != snapshot.sha256 or DirAccess.rename_absolute(backup_temp,backup) != OK:
			DirAccess.remove_absolute(backup_temp)
			_fail("No se pudo respaldar íntegramente la copia personal. No se modificó nada.")
			return
		# Do not overwrite a personal copy modified outside the app during backup.
		if await _sha(old,serial) != snapshot.sha256:
			_fail("La copia personal cambió durante el respaldo. No se reemplazará.")
			return
	var result := CharDB.import_cha(TEMP, true, false, row.id, permissions, _engine_version(row), row.sha256)
	if not result.ok:
		_fail("No se pudo instalar: " + str(result.get("error", "paquete incompatible")))
		return
	CharDB.refresh_installed_character(result.character)
	var clean := _clean_temp()
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
	available = available.filter(func(r): return r.id != row.id)
	pending.clear()
	if batch_active:
		batch_installed += 1
		if clean:
			_schedule_batch_next()
		else:
			_finish_batch(true, "No se pudo borrar el archivo temporal.")
		return
	state = "idle"
	detail = "%s v%s instalado." % [row.name, row.version]
	changed.emit()
