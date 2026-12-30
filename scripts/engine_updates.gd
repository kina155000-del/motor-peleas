extends Node
## Deliberately independent of .CHA import. Only the official, fully published
## unified release is eligible; no executable downloads or launch without consent.
signal changed
const REPO := "kina155000-del/motor-peleas"
const RELEASE_API := "https://api.github.com/repos/" + REPO + "/releases/latest"
const RELEASE_ROOT := "https://github.com/" + REPO + "/releases/"
const BUILD := "res://engine_build.json"
const ROOT := "user://engine_downloads"
const PART := ROOT + "/engine.part"
const PENDING := ROOT + "/background.json"
const MAX_ASSET := 1024 * 1024 * 1024
const BLOCK := 512 * 1024
const PATCH_TMP := "user://patch/tmp"
const MAX_INDEX := 4 * 1024 * 1024
var state := "idle"
var detail := ""
var progress := 0.0
var candidate: Dictionary = {}
var notified := false
var local: Dictionary = {}
var _request: HTTPRequest
var _serial := 0
var _auto_started := false
var _last_bytes := 0
var _last_progress_at := 0
var _redirects := 0
var _hash_file: FileAccess
var _web_callback: JavaScriptObject
var _web_result: Array = []
var _delta_running := false
var _notice: CanvasLayer
var _android
var _android_id := -1
var _poll_at := 0
var _verify_thread: Thread
var _pending_restore: Dictionary = {}

func ready_key() -> String:
	return str(candidate.get("tag","")) + ":" + str(candidate.get("asset","")) + ":" + str(candidate.get("sha256","")) if not candidate.is_empty() else ""

func _make_notice() -> void:
	_notice = preload("res://scripts/engine_update_notice.gd").new()
	add_child(_notice)

func _pending() -> Dictionary:
	if not _safe_root():
		return {}
	var dir := DirAccess.open(ROOT)
	if dir == null or dir.is_link(PENDING.get_file()) or not FileAccess.file_exists(PENDING):
		return {}
	var f := FileAccess.open(PENDING, FileAccess.READ)
	if f == null or f.get_length() > 4096:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if not data is Dictionary or data.get("schema") != 1:
		return {}
	return data

func _save_pending(mode: String, job: int = -1) -> bool:
	if not _safe_root() or ready_key().is_empty() or not _matches("^release-[1-9][0-9]{0,9}$",str(candidate.get("tag",""))):
		return false
	var dir := DirAccess.open(ROOT)
	if dir == null or dir.is_link(PENDING.get_file()) or DirAccess.dir_exists_absolute(PENDING):
		return false
	var temp := PENDING + ".tmp"
	if dir.is_link(temp.get_file()) or DirAccess.dir_exists_absolute(temp):
		return false
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"schema":1,"key":ready_key(),"mode":mode,"job":job}))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	# Replace only our receipt; never trust it as an installation authorization.
	return DirAccess.rename_absolute(temp,PENDING) == OK

func _clear_pending() -> void:
	DirAccess.remove_absolute(PENDING)

func _android_bridge() -> bool:
	if _android != null:
		return true
	var bridge = preload("res://scripts/engine_android_download.gd").new()
	if not bridge.initialize():
		return false
	_android = bridge
	return true

func _drop_android() -> void:
	if _android_id > 0 and _android != null:
		_android.remove(_android_id)
	_android_id = -1

func _start_android() -> bool:
	if not _android_bridge():
		return false
	_android_id = _android.start(candidate)
	if _android_id <= 0:
		return false
	if not _save_pending("android_job", _android_id):
		_drop_android()
		return false
	detail = "Descargando en segundo plano. Puedes minimizar o seguir jugando."
	changed.emit()
	return true

func _poll_android() -> void:
	if Time.get_ticks_msec() < _poll_at:
		return
	_poll_at = Time.get_ticks_msec() + 600
	var row: Dictionary = _android.poll(_android_id)
	if row.is_empty():
		_fail("La descarga del sistema ya no está disponible. Reintenta.")
		return
	progress = clampf(float(row.bytes)/float(candidate.size),0.0,1.0)
	if int(row.bytes) > int(candidate.size) or (int(row.total) > 0 and int(row.total) != int(candidate.size)):
		_fail("El tamaño anunciado por Android no coincide con el oficial.")
	elif int(row.status) == 16:
		_fail("Android no pudo descargar la actualización. Revisa la conexión y el espacio.")
	elif int(row.status) == 8:
		_finish_android(_serial)

func _finish_android(serial: int) -> void:
	state = "verifying"
	detail = "Comprobando SHA-256 y tamaño de la descarga del sistema…"
	changed.emit()
	var source: String = _android.path(candidate)
	if not _safe_regular(source) or not _safe_root():
		_fail("No se pudo abrir la descarga privada del sistema.")
		return
	var input := FileAccess.open(source,FileAccess.READ)
	if input == null or input.get_length() != int(candidate.size) or not _clean_partial():
		_fail("La descarga del sistema está incompleta.")
		return
	var output := FileAccess.open(PART,FileAccess.WRITE)
	if output == null:
		_fail("No se pudo guardar la actualización.")
		return
	while input.get_position() < int(candidate.size):
		var bytes := input.get_buffer(mini(BLOCK,int(candidate.size)-input.get_position()))
		if bytes.is_empty():
			break
		output.store_buffer(bytes)
		if output.get_error() != OK:
			break
		await get_tree().process_frame
		if serial != _serial:
			input.close()
			output.close()
			return
	input.close()
	output.close()
	var digest := await _verify_file(PART,int(candidate.size),serial)
	if serial != _serial:
		return
	if digest != str(candidate.sha256):
		_fail("El archivo del sistema no coincide con la publicación.")
		return
	_drop_android()
	_mark_ready("full_ready","Descarga verificada. Confirma para instalar.")

func _mark_ready(mode: String, message: String) -> void:
	_save_pending(mode)
	state = "ready"
	progress = 1.0
	detail = message
	changed.emit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_make_notice")
	if Patch.rolled_back:
		detail = "La última actualización no abrió bien y se quitó. Puedes descargarla de nuevo."
	if FileAccess.file_exists(BUILD):
		var raw = JSON.parse_string(FileAccess.get_file_as_string(BUILD))
		if raw is Dictionary and raw.get("schema") == 1 and raw.get("kind") in ["normal", "bundle", "web"] and _positive_int(raw.get("number"), 2147483647) and _matches("^[0-9a-f]{40}$", str(raw.get("commit", ""))):
			local = raw
	if OS.get_name()=="Android" and not local.is_empty():
		call_deferred("_clean_installed_apk")
	if not local.is_empty() and not _pending().is_empty():
		call_deferred("schedule_auto_check")

func _exit_tree() -> void:
	if _verify_thread != null and _verify_thread.is_started():
		_verify_thread.wait_to_finish()
		_verify_thread = null

func _clean_installed_apk() -> void:
	var receipt := ROOT.path_join("apk_pending.json")
	if not FileAccess.file_exists(receipt):
		return
	var row = JSON.parse_string(FileAccess.get_file_as_string(receipt))
	var expected := select_asset(OS.get_name(),_platform_features())
	if row is Dictionary and row.get("asset")==expected and _positive_int(row.get("number"),2147483647) and int(local.number)>=int(row.number):
		var dir := DirAccess.open(ROOT)
		if dir != null and not dir.is_link(expected) and not DirAccess.dir_exists_absolute(ROOT.path_join(expected)):
			DirAccess.remove_absolute(ROOT.path_join(expected))
			DirAccess.remove_absolute(receipt)
			_clean_partial()
			_clear_pending()


func _matches(pattern: String, value: String) -> bool:
	var rx := RegEx.new()
	return rx.compile(pattern) == OK and rx.search(value) != null

func _positive_int(value, limit: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) > 0.0 and float(value) <= float(limit)

func select_asset(platform: String, features: Array) -> String:
	var stem := "FightCha"
	var ext := ".zip"
	match platform:
		"Android":
			ext = ".apk"
			if "fire_tv" in features:
				stem += "-Frt"
			elif "android_tv" in features:
				stem += "-tv"
			elif "mobile_lite" in features:
				stem += "-lite"
		"Windows": stem += "-win"
		"Linux": stem += "-lin"
		"Web": return "FightCha-web.zip"
		_: return ""
	if "bundled_roster" in features:
		stem += "-cha"
	return stem + ext

func _platform_features() -> Array:
	var features := []
	for feature in ["mobile_lite", "android_tv", "fire_tv", "bundled_roster"]:
		if OS.has_feature(feature):
			features.append(feature)
	return features

## The hidden release marker is generated by the trusted unified publisher
## after it has verified that all three builds have the same source commit.
## GitHub's asset digest binds the exact bytes to that release.
func parse_release(data, installed: Dictionary, asset: String) -> Dictionary:
	if installed.is_empty() or asset == "" or not data is Dictionary or data.get("draft") != false or data.get("prerelease") != false:
		return {"ok": false}
	var tag := str(data.get("tag_name", ""))
	if not _matches("^release-[1-9][0-9]{0,9}$", tag) or data.get("html_url") != RELEASE_ROOT + "tag/" + tag or not data.get("assets") is Array or data.assets.size() > 100:
		return {"ok": false}
	var body := str(data.get("body", ""))
	var rx := RegEx.new()
	rx.compile("<!-- FIGHTCLASH_UPDATE_V1 ([^\\r\\n]*?) -->")
	var matches := rx.search_all(body)
	if matches.size() != 1:
		return {"ok": false}
	var meta = JSON.parse_string(matches[0].get_string(1))
	if not meta is Dictionary or meta.get("schema") != 1 or not _matches("^[0-9a-f]{40}$", str(meta.get("commit", ""))) or not meta.get("runs") is Dictionary or not meta.get("files") is Dictionary:
		return {"ok": false}
	for kind in ["normal", "web"]:
		if not _positive_int(meta.runs.get(kind), 2147483647):
			return {"ok": false}
	if int(meta.runs.normal) != int(tag.trim_prefix("release-")):
		return {"ok": false}
	var kind := str(installed.get("kind", ""))
	if not kind in ["normal", "bundle", "web"] or not _positive_int(installed.get("number"), 2147483647):
		return {"ok": false}
	if (kind == "bundle") != asset.contains("-cha.") or (kind == "web") != (asset == "FightCha-web.zip"):
		return {"ok": false}
	if not _positive_int(meta.runs.get(kind), 2147483647):
		return {"ok": false}
	var number := int(meta.runs[kind])
	if number <= int(installed.number) or str(meta.commit) == str(installed.get("commit", "")):
		return {"ok": true, "available": false}
	var found: Array = data.assets.filter(func(a): return a is Dictionary and a.get("name") == asset)
	if found.size() != 1:
		return {"ok": false}
	var row: Dictionary = found[0]
	var url := RELEASE_ROOT + "download/" + tag + "/" + asset
	var info = meta.files.get(asset)
	if not info is Dictionary or not _matches("^[0-9a-f]{64}$",str(info.get("sha256",""))) or not _positive_int(info.get("size"),MAX_ASSET):
		return {"ok":false}
	var digest := str(row.get("digest", ""))
	if row.get("state") != "uploaded" or row.get("browser_download_url") != url or not _positive_int(row.get("size"), MAX_ASSET) or int(row.size)!=int(info.size):
		return {"ok": false}
	if row.get("digest") != null and digest != "" and digest != "sha256:"+str(info.sha256):
		return {"ok":false}
	var out := {"ok": true, "available": true, "asset": asset, "url": url, "sha256": info.sha256, "size": int(row.size), "tag": tag, "number": number, "commit": meta.commit}
	# Índice opcional para descargar solo los cambios.
	var index_name := asset + ".index.json"
	var index_info = meta.files.get(index_name)
	if index_info is Dictionary and _matches("^[0-9a-f]{64}$", str(index_info.get("sha256", ""))) and _positive_int(index_info.get("size"), MAX_INDEX):
		out["index"] = {"url": RELEASE_ROOT + "download/" + tag + "/" + index_name, "sha256": index_info.sha256}
	return out

func schedule_auto_check() -> void:
	if _auto_started:
		return
	_auto_started = true
	if local.is_empty():
		return
	await get_tree().create_timer(8.0).timeout
	# Reconcile an explicitly requested prior download even during combat.
	# A fresh passive check still waits for the menu.
	while _pending().is_empty() and Game.main != null and Game.main.current_name == "fight":
		await get_tree().create_timer(3.0).timeout
	if state == "idle":
		check_now()

func busy() -> bool:
	return state in ["checking", "downloading", "verifying", "installing", "canceling"]

func _stop() -> void:
	if is_instance_valid(_request):
		_request.cancel_request()
		_request.queue_free()
	_request = null
	if _hash_file != null:
		_hash_file.close()
		_hash_file = null

func _request_url(url: String, download: bool) -> void:
	_stop()
	var req := HTTPRequest.new()
	req.use_threads = not OS.has_feature("web")
	req.max_redirects = 0
	req.accept_gzip = false
	req.body_size_limit = int(candidate.size) if download else 1024 * 1024
	# Respect standard HTTPS proxy configuration on desktop, without disabling TLS.
	if not OS.has_feature("web") and url.begins_with("https://"):
		var proxy := OS.get_environment("HTTPS_PROXY")
		var rx := RegEx.new()
		rx.compile("^http://([A-Za-z0-9.-]+):([0-9]{1,5})/?$")
		var match_proxy := rx.search(proxy)
		if match_proxy != null and int(match_proxy.get_string(2)) >= 1 and int(match_proxy.get_string(2)) <= 65535:
			req.set_https_proxy(match_proxy.get_string(1),int(match_proxy.get_string(2)))
	req.timeout = 2700.0 if download else 25.0
	if download:
		req.download_file = PART
	add_child(req)
	_request = req
	var serial := _serial
	req.request_completed.connect(func(result, code, headers, body):
		if serial == _serial and req == _request:
			_completed(result, code, headers, body, serial))
	if req.request(url, PackedStringArray(["Accept: application/vnd.github+json"]) if not download else PackedStringArray()) != OK:
		_fail("No se pudo iniciar la conexión.")

func check_now() -> void:
	if busy() or state == "ready":
		return
	if local.is_empty():
		_fail("Esta ejecución no contiene identificación de una compilación oficial.")
		return
	if OS.get_name() not in ["Android", "Windows", "Linux", "Web"]:
		_fail("Esta plataforma no tiene descarga oficial.")
		return
	_serial += 1
	candidate.clear()
	_pending_restore = _pending()
	state = "checking"
	detail = "Buscando una versión oficial del motor…"
	progress = 0.0
	changed.emit()
	_request_url(RELEASE_API, false)

func _safe_root() -> bool:
	var user := DirAccess.open("user://")
	if user == null or user.is_link(ROOT.get_file()) or (FileAccess.file_exists(ROOT) and not DirAccess.dir_exists_absolute(ROOT)):
		return false
	return DirAccess.make_dir_recursive_absolute(ROOT) == OK

func _clean_partial() -> bool:
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return true
	if DirAccess.dir_exists_absolute(PART):
		return false
	if FileAccess.file_exists(PART) or dir.is_link(PART.get_file()):
		return DirAccess.remove_absolute(PART) == OK
	return true

func _size_text(bytes: int) -> String:
	return "%.0f KB" % ceilf(bytes / 1024.0) if bytes < 1048576 else "%.1f MB" % (bytes / 1048576.0)


func _delta_possible() -> bool:
	return OS.get_name() == "Android" and Patch.base_number > 0 and candidate.has("index") and local.get("kind") == "normal"


## Petición pequeña (índice o rango de la APK). Devuelve {} si falla o se cancela.
func _fetch(url: String, serial: int, from: int = -1, to: int = -1, redirect_ok: Callable = valid_redirect) -> Dictionary:
	for hop in range(4):
		_stop()
		var req := HTTPRequest.new()
		req.use_threads = not OS.has_feature("web")
		req.max_redirects = 0
		req.accept_gzip = false
		req.timeout = 120.0
		req.body_size_limit = MAX_INDEX if from < 0 else to - from + 1
		add_child(req)
		_request = req
		var answer: Array = []
		req.request_completed.connect(func(result, code, headers, body): answer.append([result, code, headers, body]))
		var send := PackedStringArray() if from < 0 else PackedStringArray(["Range: bytes=%d-%d" % [from, to]])
		if req.request(url, send) != OK:
			return {}
		while answer.is_empty() and serial == _serial:
			await get_tree().process_frame
		if serial != _serial:
			return {}
		var result: int = answer[0][0]
		var code: int = answer[0][1]
		if code in [301, 302, 303, 307, 308]:
			var next := ""
			for head in answer[0][2]:
				if head.to_lower().begins_with("location:"):
					next = head.substr(9).strip_edges()
			if next == "" or not redirect_ok.call(next):
				return {}
			url = next
			continue
		if result != HTTPRequest.RESULT_SUCCESS or code != (200 if from < 0 else 206):
			return {}
		var body: PackedByteArray = answer[0][3]
		if from >= 0 and body.size() != to - from + 1:
			return {}
		_stop()
		return {"body": body, "url": url}
	return {}


func _parse_index(body: PackedByteArray, number: int) -> Dictionary:
	var index: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not EngineDelta.valid_index(index) or int(index.get("number", 0)) != number:
		return {}
	return index


## Si algo falla aquí se conserva la descarga completa de siempre.
func _plan_delta(serial: int) -> void:
	var newer := await _fetch(str(candidate.index.url), serial)
	if newer.is_empty() or _bytes_hash(newer.body) != str(candidate.index.sha256):
		return
	var target := _parse_index(newer.body, int(candidate.number))
	var base_url := RELEASE_ROOT + "download/release-%d/%s.index.json" % [Patch.base_number, str(candidate.asset)]
	var older := await _fetch(base_url, serial)
	if older.is_empty() or target.is_empty():
		return
	var base := _parse_index(older.body, Patch.base_number)
	# Motor, permisos o nombres de autoload distintos: hace falta la APK entera.
	if base.is_empty() or base.shell != target.shell:
		return
	var sums := {}
	var count := 0
	for path in target.files:
		sums[path] = FileAccess.get_md5("res://" + path) if FileAccess.file_exists("res://" + path) else ""
		count += 1
		if count % 24 == 0:
			await get_tree().process_frame
			if serial != _serial:
				return
	var todo := EngineDelta.plan(base, target, Patch.active.get("paths", []), func(path): return sums[path])
	candidate["delta"] = {"target": target, "todo": todo}


func _clean_patch_tmp() -> void:
	if not DirAccess.dir_exists_absolute(PATCH_TMP):
		return
	for name in DirAccess.get_files_at(PATCH_TMP):
		DirAccess.remove_absolute(PATCH_TMP.path_join(name))


func _download_delta(redirect_ok: Callable = valid_redirect, resume: bool = false) -> void:
	_serial += 1
	var serial := _serial
	var target: Dictionary = candidate.delta.target
	var todo: Dictionary = candidate.delta.todo
	_delta_running = true
	state = "downloading"
	detail = "Descargando solo los cambios…"
	progress = 0.0
	changed.emit()
	var ok := DirAccess.make_dir_recursive_absolute(PATCH_TMP) == OK
	if not resume:
		_clean_patch_tmp()
	_save_pending("delta_pending")
	# Retain only files independently verified against the official target index
	# after a relaunch; never trust a local prebuilt PCK or its receipt.
	var remaining: Array = []
	var done := 0
	var inspected := 0
	for path in todo.fetch:
		var row: Array = target.files[path]
		var cached := PATCH_TMP.path_join(str(row[0]))
		if int(row[3]) == 0:
			ok = ok and _store(str(row[0]), PackedByteArray())
		elif resume and FileAccess.file_exists(cached) and FileAccess.get_md5(cached) == str(row[0]):
			done += int(row[3])
		else:
			remaining.append(path)
		inspected += 1
		if inspected % 12 == 0:
			await get_tree().process_frame
			if serial != _serial:
				return
	var url := str(candidate.url)
	for group in EngineDelta.ranges(target, remaining):
		if not ok:
			break
		var got := await _fetch(url, serial, group.from, group.to, redirect_ok)
		if got.is_empty() and serial == _serial and url != str(candidate.url):
			got = await _fetch(str(candidate.url), serial, group.from, group.to, redirect_ok) # enlace caducado
		if serial != _serial:
			return
		if got.is_empty():
			ok = false
			break
		url = got.url
		for path in group.paths:
			var row: Array = target.files[path]
			var start := int(row[2]) - int(group.from)
			var bytes := EngineDelta.inflate(got.body.slice(start, start + int(row[3])), row)
			if bytes.size() != int(row[1]) or EngineDelta.md5_of(bytes) != str(row[0]) or not _store(str(row[0]), bytes):
				ok = false
				break
			done += int(row[3])
			progress = float(done) / float(maxi(1, int(todo.bytes)))
		await get_tree().process_frame
		if serial != _serial:
			return
	_delta_running = false
	var pck := "user://patch/patch-%d.pck" % int(candidate.number)
	if ok:
		state = "verifying"
		detail = "Preparando el parche…"
		changed.emit()
		await get_tree().process_frame
		if serial != _serial:
			return
		ok = EngineDelta.build_pack(pck, target, todo, PATCH_TMP)
	if ok:
		candidate.delta["pck"] = pck
		candidate.delta["pck_sha256"] = FileAccess.get_sha256(pck)
		# Keep the independently verifiable pieces until installation/cancel.
		_mark_ready("delta_pending","Cambios descargados. Confirma para aplicarlos.")
		return
	else:
		_clean_patch_tmp()
		_clear_pending()
		# Se ofrece la descarga completa como alternativa.
		candidate.erase("delta")
		state = "available"
		progress = 0.0
		detail = "No se pudo preparar la actualización ligera. Puedes descargar la completa (%.0f MB)." % (float(candidate.size)/1048576.0)
	changed.emit()


func _store(name: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(PATCH_TMP.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	var ok := file.get_error() == OK
	file.close()
	return ok


func _apply_delta() -> void:
	var pck := str(candidate.delta.get("pck", ""))
	var row := {"base": Patch.base_number, "number": int(candidate.number), "commit": candidate.commit,
		"pck": pck.get_file(), "sha256": FileAccess.get_sha256(pck),
		"paths": candidate.delta.todo.copy + candidate.delta.todo.fetch}
	if not FileAccess.file_exists(pck) or row.sha256 != candidate.delta.get("pck_sha256","") or not _preserve_data() or not Patch.activate(row):
		_fail("No se pudo guardar el parche o tus datos. Sigue la versión actual.")
		return
	_clean_patch_tmp()
	_clear_pending()
	state = "installing"
	detail = "Listo. El juego se reiniciará; si no vuelve solo, ábrelo de nuevo."
	changed.emit()
	await get_tree().create_timer(1.5).timeout
	OS.set_restart_on_exit(true)
	get_tree().quit()


func download(full: bool = false) -> void:
	if state != "available" or candidate.is_empty():
		return
	if candidate.has("delta") and not full:
		_download_delta()
		return
	if full:
		candidate.erase("delta")
		_clean_patch_tmp()
		_clear_pending()
	if OS.has_feature("web"):
		# The browser cannot replace files on its host server. Open only the
		# exact official ZIP, with its SHA shown in the menu; no code execution.
		var win := JavaScriptBridge.get_interface("window")
		var opened := bool(win.fcEngineLink(str(candidate.url))) if win != null and bool(win.fcEngineCanApply()) else OS.shell_open(str(candidate.url)) == OK
		if not opened:
			_fail("El navegador bloqueó la descarga. Intenta de nuevo.")
		else:
			detail = "Descarga el ZIP oficial y elígelo con Aplicar ZIP descargado. El navegador exige este paso por seguridad."
			changed.emit()
		return
	if not _safe_root() or not _clean_partial():
		_fail("No se pudo preparar el almacenamiento de actualizaciones.")
		return
	var directory := DirAccess.open(ROOT)
	var free := directory.get_space_left() if directory != null else 0
	var reserve := int(candidate.size) * (2 if OS.get_name()=="Android" else 4) + 32*1024*1024
	if free > 0 and free < reserve:
		_fail("No hay espacio suficiente para descargar e instalar con seguridad. Libera %.0f MB." % (float(reserve-free)/1048576.0))
		return
	_serial += 1
	_redirects = 0
	_last_bytes = 0
	_last_progress_at = Time.get_ticks_msec()
	state = "downloading"
	detail = "Descargando la edición correcta…"
	progress = 0.0
	changed.emit()
	if OS.get_name() == "Android":
		if _start_android():
			return
		detail = "Descarga interna: sigue jugando. Si minimizas la app, Android puede suspenderla."
		changed.emit()
	_request_url(str(candidate.url), true)

func import_web(path: String) -> void:
	if not OS.has_feature("web") or state != "available" or candidate.is_empty():
		return
	if not _safe_root() or not _clean_partial():
		_fail("No se pudo preparar el almacenamiento del navegador.")
		return
	_serial += 1
	var serial := _serial
	var input := FileAccess.open(path,FileAccess.READ)
	if input == null or input.get_length() != int(candidate.size):
		_fail("El ZIP seleccionado no coincide con el tamaño oficial.")
		return
	input.close()
	if DirAccess.copy_absolute(path,PART) != OK:
		_fail("No se pudo preparar el ZIP del navegador.")
		return
	state = "verifying"
	detail = "Verificando el ZIP oficial…"
	changed.emit()
	var digest := await _verify_file(PART,int(candidate.size),serial)
	if serial != _serial:
		return
	if digest != str(candidate.sha256):
		_fail("SHA-256 distinto al oficial; no se cambió el juego.")
		return
	_mark_ready("full_ready","ZIP verificado. Confirma para actualizar y recargar.")


func _web_wait() -> bool:
	var until := Time.get_ticks_msec()+20000
	while _web_result.is_empty() and Time.get_ticks_msec()<until:
		await get_tree().process_frame
	return not _web_result.is_empty() and bool(_web_result[0])


func _web_set_result(args: Array) -> void:
	_web_result = args


func _apply_web() -> bool:
	var window := JavaScriptBridge.get_interface("window")
	if window == null or not bool(window.fcEngineCanApply()):
		return false
	var sizes = CharDB._zip_sizes(PART)
	if sizes == null:
		return false
	var required := ["index.html","index.js","index.wasm","index.pck","index.audio.worklet.js","index.audio.position.worklet.js","fc-engine-web.js"]
	var allowed := required + ["index.png","index.icon.png","index.apple-touch-icon.png","fc-engine-sw.js","LEEME.md","DejaVu-LICENSE.txt"]
	for name in required:
		if not sizes.has(name):
			return false
	var total := 0
	for name in sizes.keys():
		if name not in allowed or int(sizes[name]) <= 0 or int(sizes[name]) > 128*1024*1024:
			return false
		total += int(sizes[name])
	if total > 256*1024*1024:
		return false
	var zip := ZIPReader.new()
	if zip.open(PART)!=OK or zip.get_files().size()!=sizes.size():
		return false
	_web_callback = JavaScriptBridge.create_callback(_web_set_result)
	_web_result.clear()
	window.fcEngineBegin(candidate.tag,_web_callback)
	if not await _web_wait():
		zip.close()
		window.fcEngineAbort()
		return false
	var done := 0
	for name in sizes.keys():
		if name in ["LEEME.md","DejaVu-LICENSE.txt","fc-engine-sw.js"]:
			continue
		var bytes := zip.read_file(name)
		if bytes.size()!=int(sizes[name]):
			zip.close()
			window.fcEngineAbort()
			return false
		for offset in range(0,bytes.size(),BLOCK):
			if not bool(window.fcEngineAppend(name,Marshalls.raw_to_base64(bytes.slice(offset,mini(offset+BLOCK,bytes.size()))))):
				zip.close()
				window.fcEngineAbort()
				return false
			done += mini(BLOCK,bytes.size()-offset)
			progress = float(done)/float(total)
			await get_tree().process_frame
		_web_result.clear()
		window.fcEngineFinishFile(name,_web_callback)
		if not await _web_wait():
			zip.close()
			window.fcEngineAbort()
			return false
	zip.close()
	_web_result.clear()
	window.fcEngineCommit(_web_callback)
	if not await _web_wait():
		window.fcEngineAbort()
		return false
	_clean_partial()
	_clear_pending()
	await get_tree().create_timer(1.0).timeout
	JavaScriptBridge.eval("window.location.reload()", true)
	return true


func _process(_dt: float) -> void:
	if state == "downloading" and _android_id > 0:
		_poll_android()
		return
	if state == "downloading" and not _delta_running and is_instance_valid(_request):
		var count := _request.get_downloaded_bytes()
		progress = clampf(float(count) / float(candidate.size), 0.0, 1.0)
		if count != _last_bytes:
			_last_bytes = count
			_last_progress_at = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _last_progress_at > 90000:
			_fail("La descarga se detuvo. Puedes reintentar.")

func valid_redirect(url: String) -> bool:
	return (url.begins_with("https://release-assets.githubusercontent.com/") or url.begins_with("https://objects.githubusercontent.com/")) and not url.contains("\r") and not url.contains("\n")

func _completed(result: int, code: int, headers: PackedStringArray, body: PackedByteArray, serial: int) -> void:
	if serial != _serial:
		return
	if state == "checking":
		_stop()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_fail("No se pudo consultar GitHub (HTTP %d). El juego sigue disponible sin conexión." % code)
			return
		var parsed := parse_release(JSON.parse_string(body.get_string_from_utf8()), local, select_asset(OS.get_name(), _platform_features()))
		if not parsed.ok:
			_fail("GitHub todavía no ofrece una compilación compatible y verificada para esta edición.")
			return
		if not parsed.available:
			if _pending_restore.get("mode") == "android_job" and OS.get_name()=="Android" and _positive_int(_pending_restore.get("job"),9223372036854775807) and _android_bridge():
				_android.remove(int(_pending_restore.job))
			_clean_partial()
			_clear_pending()
			_clean_patch_tmp()
			_pending_restore = {}
			state = "idle"
			detail = "Ya tienes la versión más reciente."
		else:
			candidate = parsed
			var saved := _pending_restore
			_pending_restore = {}
			if saved.get("key") == ready_key():
				if saved.get("mode") == "full_ready" and FileAccess.file_exists(PART):
					state = "verifying"
					detail = "Verificando la descarga guardada…"
					changed.emit()
					var digest := await _verify_file(PART,int(candidate.size),serial)
					if serial != _serial:
						return
					if digest == str(candidate.sha256):
						_mark_ready("full_ready","Descarga guardada y verificada. Confirma para instalar.")
						return
					_clean_partial()
					_clear_pending()
				elif saved.get("mode") == "android_job" and OS.get_name() == "Android" and _positive_int(saved.get("job"),9223372036854775807) and _android_bridge():
					_android_id = int(saved.job)
					state = "downloading"
					detail = "Recuperando la descarga en segundo plano…"
					changed.emit()
					return
			elif not saved.is_empty():
				# A newer official release supersedes the saved candidate. Remove
				# only our previous job and never install it automatically.
				if saved.get("mode") == "android_job" and OS.get_name()=="Android" and _positive_int(saved.get("job"),9223372036854775807) and _android_bridge():
					_android.remove(int(saved.job))
				_clean_partial()
				_clear_pending()
				_clean_patch_tmp()
			if _delta_possible():
				detail = "Comparando con lo que ya tienes instalado…"
				changed.emit()
				await _plan_delta(serial)
				if serial != _serial:
					return
			state = "available"
			detail = "Nueva compilación %s · %.1f MB" % [candidate.tag.trim_prefix("release-"), float(candidate.size)/1048576.0]
			if candidate.has("delta") and saved.get("key") == ready_key() and saved.get("mode") == "delta_pending":
				_download_delta(valid_redirect,true)
				return
			if candidate.has("delta"):
				detail = "Nueva compilación %s · solo se descargarán los cambios: %s (en vez de %.0f MB)" % [candidate.tag.trim_prefix("release-"), _size_text(candidate.delta.todo.bytes), float(candidate.size)/1048576.0]
		changed.emit()
		return
	if state != "downloading":
		return
	if result in [HTTPRequest.RESULT_SUCCESS, HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED] and code in [301, 302, 303, 307, 308] and _redirects < 3:
		for head in headers:
			if head.to_lower().begins_with("location:"):
				var url := head.substr(9).strip_edges()
				if valid_redirect(url):
					_redirects += 1
					_last_progress_at = Time.get_ticks_msec()
					_request_url(url, true)
					return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Descarga incompleta o rechazada (HTTP %d). No se modificó el juego." % code)
		return
	_stop()
	state = "verifying"
	detail = "Comprobando SHA-256 y tamaño…"
	changed.emit()
	var digest := await _verify_file(PART, int(candidate.size), serial)
	if serial != _serial:
		return
	if digest != str(candidate.sha256):
		_fail("El archivo no coincide con la publicación. No se instalará.")
		return
	_mark_ready("full_ready","Descarga verificada. Confirma para aplicar la actualización.")

func _verify_worker(path: String, size: int) -> String:
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null or f.get_length() != size:
		return ""
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var remaining := size
	while remaining > 0:
		var bytes := f.get_buffer(mini(BLOCK,remaining))
		if bytes.is_empty():
			return ""
		h.update(bytes)
		remaining -= bytes.size()
	return h.finish().hex_encode()

func _safe_regular(path: String) -> bool:
	var dir := DirAccess.open(path.get_base_dir())
	return dir != null and not dir.is_link(path.get_file()) and not DirAccess.dir_exists_absolute(path) and FileAccess.file_exists(path)

func _verify_file(path: String, size: int, serial: int) -> String:
	if not _safe_regular(path):
		return ""
	if not OS.has_feature("web"):
		# Each request owns its worker. Cancellation invalidates its result, but
		# the worker retains only its open file handle; no writes or engine access.
		var worker := Thread.new()
		if worker.start(_verify_worker.bind(path,size)) == OK:
			_verify_thread = worker
			while worker.is_alive():
				await get_tree().process_frame
			var digest: String = worker.wait_to_finish()
			_verify_thread = null
			return digest if serial == _serial else ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != size:
		return ""
	_hash_file = f
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while f.get_position() < size:
		var bytes := f.get_buffer(mini(BLOCK, size-f.get_position()))
		if bytes.is_empty():
			_stop()
			return ""
		h.update(bytes)
		progress = float(f.get_position()) / float(size)
		await get_tree().process_frame
		if serial != _serial:
			return ""
	f.close()
	_hash_file = null
	return h.finish().hex_encode()

func cancel() -> void:
	if state in ["installing","canceling"]:
		return
	_serial += 1
	_stop()
	if _verify_thread != null:
		state = "canceling"
		detail = "Cancelando la comprobación…"
		changed.emit()
		while _verify_thread != null:
			await get_tree().process_frame
	_drop_android()
	if _pending_restore.get("mode") == "android_job" and OS.get_name()=="Android" and _positive_int(_pending_restore.get("job"),9223372036854775807) and _android_bridge():
		_android.remove(int(_pending_restore.job))
	_pending_restore = {}
	_clear_pending()
	_clean_partial()
	_clean_patch_tmp()
	_delta_running = false
	state = "available" if not candidate.is_empty() else "idle"
	detail = "Operación cancelada. No se modificó el juego."
	progress = 0.0
	changed.emit()

func _fail(message: String) -> void:
	_serial += 1
	_stop()
	if state != "checking":
		_drop_android()
		_clean_partial()
		_clear_pending()
	_pending_restore = {}
	state = "error"
	detail = message
	progress = 0.0
	changed.emit()

func _preserve_data() -> bool:
	# Do not load/overwrite deferred AI data at startup. Save only dirty models.
	if AITraining.startup_ready and AITraining._learning_dirty and not AITraining.save_local():
		return false
	return Game.save_settings() == OK

func _exe_name(platform: String) -> String:
	return "FightClash.exe" if platform == "Windows" else "FightClash.x86_64" if platform == "Linux" else ""

## Never extract arbitrary archive members or replace existing user files.
## The current desktop build stays in place until the new process has started.
func extract_desktop(archive: String, destination: String, platform: String) -> String:
	var executable := _exe_name(platform)
	if executable == "":
		return ""
	var sizes = CharDB._zip_sizes(archive)
	if sizes == null or not sizes.has(executable) or int(sizes[executable]) <= 0 or int(sizes[executable]) > MAX_ASSET:
		return ""
	var zip := ZIPReader.new()
	if zip.open(archive) != OK:
		return ""
	var names := zip.get_files()
	if names.count(executable) != 1 or names.size() > 16:
		zip.close()
		return ""
	for name in names:
		if name not in [executable, "Catalogo-Incluido.json"]:
			zip.close()
			return ""
	var bytes := zip.read_file(executable)
	zip.close()
	if bytes.size() != int(sizes[executable]):
		return ""
	if platform == "Windows" and (bytes.size()<2 or bytes.slice(0,2) != PackedByteArray([77,90])):
		return ""
	if platform == "Linux" and (bytes.size()<4 or bytes.slice(0,4) != PackedByteArray([127,69,76,70])):
		return ""
	var dir := DirAccess.open(destination.get_base_dir())
	if dir == null or dir.is_link(destination.get_file()) or DirAccess.dir_exists_absolute(destination) or FileAccess.file_exists(destination):
		return ""
	var out := FileAccess.open(destination, FileAccess.WRITE)
	if out == null:
		return ""
	out.store_buffer(bytes)
	var status := out.get_error()
	out.close()
	if status != OK or FileAccess.get_sha256(destination) != _bytes_hash(bytes):
		DirAccess.remove_absolute(destination)
		return ""
	if platform == "Linux" and FileAccess.set_unix_permissions(destination, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER) != OK:
		DirAccess.remove_absolute(destination)
		return ""
	return destination

func _bytes_hash(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

func apply() -> void:
	if state != "ready" or candidate.is_empty():
		return
	if candidate.has("delta"):
		_apply_delta()
		return
	state = "installing"
	detail = "Preparando la actualización; conservando tus datos…"
	changed.emit()
	await get_tree().process_frame
	# Recheck after the user confirmation; nothing executable is trusted from a
	# previous session. Android's package installer checks the installed signature.
	var serial := _serial
	var hash := await _verify_file(PART, int(candidate.size), serial)
	if serial != _serial or hash != str(candidate.sha256) or not _preserve_data():
		_fail("No se pudo verificar la descarga o guardar tus datos. No se instalará.")
		return
	if OS.has_feature("web"):
		if not await _apply_web():
			_fail("El navegador no pudo aplicar la actualización. Sigue funcionando la versión anterior; puedes reemplazar los archivos del sitio.")
		return
	if OS.get_name() == "Android":
		var apk := ROOT + "/" + str(candidate.asset)
		var dir := DirAccess.open(ROOT)
		if dir == null or dir.is_link(apk.get_file()) or DirAccess.dir_exists_absolute(apk):
			_fail("No se pudo preparar la APK verificada.")
			return
		if FileAccess.file_exists(apk) and DirAccess.remove_absolute(apk) != OK:
			_fail("Cierra el instalador anterior e inténtalo otra vez.")
			return
		if DirAccess.copy_absolute(PART, apk) != OK or await _verify_file(apk,int(candidate.size),serial) != str(candidate.sha256):
			_fail("No se pudo preparar la APK.")
			return
		var receipt := FileAccess.open(ROOT.path_join("apk_pending.json"),FileAccess.WRITE)
		if receipt != null:
			receipt.store_string(JSON.stringify({"asset":candidate.asset,"number":candidate.number}))
			receipt.close()
		if OS.shell_open(ProjectSettings.globalize_path(apk)) != OK:
			state = "ready"
			detail = "Android no abrió el instalador. Permite instalar apps desconocidas desde Fight Clash y vuelve a intentar."
		else:
			state = "ready"
			detail = "Confirma la actualización en el instalador de Android. Tus datos se conservan."
		changed.emit()
		return
	var stage := ROOT.path_join("v%d-%d" % [int(candidate.number), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(stage) != OK:
		_fail("No se pudo crear la carpeta de la nueva versión.")
		return
	var dest := extract_desktop(PART, stage.path_join(_exe_name(OS.get_name())), OS.get_name())
	if dest.is_empty():
		_fail("El ZIP no contiene el ejecutable esperado o falta espacio.")
		return
	_clean_partial()
	var previous := OS.get_executable_path()
	var staged := ProjectSettings.globalize_path(dest)
	var receipt := {"schema":1, "previous":previous, "old_pid":OS.get_process_id(),
		"old_sha":FileAccess.get_sha256(previous), "new_sha":FileAccess.get_sha256(staged),
		"number":candidate.number, "commit":candidate.commit, "asset":candidate.asset}
	var file := FileAccess.open(stage.path_join("install.json"),FileAccess.WRITE)
	if file == null or str(receipt.old_sha).length() != 64 or str(receipt.new_sha).length() != 64:
		_fail("No se pudo preparar la sustitución segura.")
		return
	file.store_string(JSON.stringify(receipt))
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		_fail("No se pudo guardar la instalación pendiente.")
		return
	var pid := OS.create_process(staged, PackedStringArray(["--","--fc-apply-update"]))
	if pid <= 0:
		_fail("No se pudo iniciar la nueva versión. La anterior continúa intacta.")
		return
	_clear_pending()
	get_tree().quit()


## Executed by the already-verified new desktop binary, never by a mod or
## downloaded script. Wait until the old executable is unlocked, then perform
## a reversible rename in its original folder so shortcuts still work.
func finish_desktop_update() -> bool:
	if OS.get_name() not in ["Windows","Linux"] or not OS.get_cmdline_user_args().has("--fc-apply-update"):
		return false
	var current := OS.get_executable_path()
	var stage := current.get_base_dir()
	var root := ProjectSettings.globalize_path(ROOT).simplify_path()
	if stage.get_base_dir().simplify_path() != root or not _matches("^v[0-9]+-[0-9]+$",stage.get_file()) or current.get_file() != _exe_name(OS.get_name()):
		return false
	var path := stage.path_join("install.json")
	if not FileAccess.file_exists(path):
		return false
	var receipt = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not receipt is Dictionary or receipt.get("schema") != 1 or local.is_empty() or receipt.get("number") != local.number or receipt.get("commit") != local.commit or receipt.get("asset") != select_asset(OS.get_name(),_platform_features()):
		return false
	var old := str(receipt.get("previous",""))
	if not old.is_absolute_path() or old.simplify_path() == current.simplify_path() or old.get_file() != current.get_file() or not _positive_int(receipt.get("old_pid"),2147483647) or not _matches("^[0-9a-f]{64}$",str(receipt.get("old_sha",""))) or not _matches("^[0-9a-f]{64}$",str(receipt.get("new_sha",""))):
		return false
	# Consume once, even if the original path is read-only.
	DirAccess.remove_absolute(path)
	var old_pid := int(receipt.old_pid)
	var deadline := Time.get_ticks_msec() + 15000
	while OS.is_process_running(old_pid) and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.25).timeout
	var dir := DirAccess.open(old.get_base_dir())
	if OS.is_process_running(old_pid) or dir == null or dir.is_link(old.get_file()) or FileAccess.get_sha256(old) != str(receipt.old_sha) or FileAccess.get_sha256(current) != str(receipt.new_sha):
		detail = "Estás en la nueva versión. La carpeta original no se pudo sustituir; conserva el ejecutable nuevo."
		return false
	var nonce := stage.get_file()
	var temp := old + ".new-" + nonce
	var backup := old + ".previous-" + nonce
	for target in [temp,backup]:
		if FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target) or dir.is_link(target.get_file()):
			return false
	if DirAccess.copy_absolute(current,temp) != OK:
		detail = "Estás en la versión nueva; no hay permiso para sustituir la carpeta anterior."
		return false
	if FileAccess.get_sha256(temp) != str(receipt.new_sha):
		DirAccess.remove_absolute(temp)
		return false
	if OS.get_name() == "Linux" and FileAccess.set_unix_permissions(temp,FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER) != OK:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(old,backup) != OK:
		DirAccess.remove_absolute(temp)
		detail = "Estás en la versión nueva; el ejecutable anterior continúa intacto."
		return false
	if DirAccess.rename_absolute(temp,old) != OK:
		DirAccess.rename_absolute(backup,old)
		DirAccess.remove_absolute(temp)
		return false
	var restart_args := PackedStringArray(["--headless","--quit-after","2"]) if DisplayServer.get_name()=="headless" else PackedStringArray()
	if OS.create_process(old,restart_args) <= 0:
		DirAccess.rename_absolute(old,temp)
		DirAccess.rename_absolute(backup,old)
		return false
	get_tree().quit()
	return true
