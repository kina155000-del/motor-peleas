extends Node
## Exercise the real HTTPRequest signal, timeout, disk and stream path using
## a loopback-only fixture. Production URLs remain fixed, never configurable.
class LocalRepo extends "res://scripts/repo_updates.gd":
	var base := ""
	var requests: Array[String] = []
	func _request_package(request: HTTPRequest, row: Dictionary) -> Error:
		requests.append(str(row.id))
		return request.request(base + "/bulk/" + str(row.url).get_file())

var base := ""
var checks := 0
var fails := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	print("REPO TRANSPORT ",label,": ",ok)
	if not ok:
		fails += 1

func wait_state(states: Array, seconds: float = 6.0) -> bool:
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		if RepoUpdates.state in states:
			return true
		await get_tree().process_frame
	return false

func fixture_request(path: String, is_package: bool, row: Dictionary = {}, timeout: float = 3.0) -> void:
	RepoUpdates._serial += 1
	RepoUpdates._clean_temp()
	var req := RepoUpdates._new_request(RepoUpdates._serial)
	RepoUpdates.state="downloading" if is_package else "checking"
	if is_package:
		RepoUpdates.pending=row.duplicate()
		req.download_file=RepoUpdates.TEMP
		req.body_size_limit=int(row.size)
		RepoUpdates._last_bytes=0
		RepoUpdates._last_progress_at=Time.get_ticks_msec()
	else:
		req.download_file=""
		req.body_size_limit=RepoUpdates.MAX_CATALOG
	req.timeout=timeout
	check("local fixture request starts "+path,req.request(base+path)==OK)

func _ready() -> void:
	base=OS.get_environment("REPO_TRANSPORT_TEST_URL")
	if not base.begins_with("http://127.0.0.1:"):
		get_tree().quit(2)
		return
	RepoUpdates._auto_started=true
	fixture_request("/catalog",false)
	check("actual HTTP catalog response produces one row",await wait_state(["idle","error"]) and RepoUpdates.state=="idle" and RepoUpdates.available.size()==1)
	if RepoUpdates.available.is_empty():
		get_tree().quit(1)
		return
	var row: Dictionary=RepoUpdates.available[0]
	fixture_request("/malformed",false)
	check("actual malformed catalog response rejected",await wait_state(["error"]) and RepoUpdates.state=="error")
	fixture_request("/missing",true,row)
	check("actual 404 rejected, no temp",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/redirect",true,row)
	check("actual redirect rejected",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/oversized",true,row)
	check("actual oversized body rejected",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/partial",true,row)
	check("actual truncated body rejected",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/slow",true,row,0.25)
	check("actual timeout rejected",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/corrupt",true,row)
	check("actual same-length corrupt body rejected",await wait_state(["error"]) and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/slow",true,row)
	var old_serial:=RepoUpdates._serial
	await get_tree().create_timer(0.05).timeout
	RepoUpdates.cancel()
	check("actual in-flight transfer cancelled",RepoUpdates.state=="idle" and not FileAccess.file_exists(RepoUpdates.TEMP))
	fixture_request("/package",true,row)
	check("retry immediately receives exact package",await wait_state(["ready_install","error"]) and RepoUpdates.state=="ready_install" and FileAccess.get_sha256(RepoUpdates.TEMP)==row.sha256)
	await get_tree().create_timer(1.2).timeout
	check("old delayed request cannot mutate latest verified package",RepoUpdates.state=="ready_install" and RepoUpdates._serial!=old_serial)
	check("real network response still requires approval",CharDB.get_character(row.id)==null)
	await RepoUpdates.install([])
	check("explicitly approved real stream installed exact bytes",RepoUpdates.state=="idle" and FileAccess.get_sha256(CharDB.USER_DIR.path_join(row.id+".cha"))==row.sha256)
	await _test_bulk(row.sha256)
	print("REPO TRANSPORT TOTAL %d FAILS %d" % [checks,fails])
	get_tree().quit(0 if fails==0 else 1)

func wait_bulk(bulk: LocalRepo, states: Array, seconds: float = 12.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if bulk.state in states:
			return true
		await get_tree().process_frame
	return false

func _test_bulk(personal_sha: String) -> void:
	var bulk := LocalRepo.new()
	bulk.base = base
	add_child(bulk)
	bulk._serial += 1
	var req := bulk._new_request(bulk._serial)
	bulk.state = "checking"
	req.body_size_limit = bulk.MAX_CATALOG
	check("bulk test fetches real catalogue over HTTP", req.request(base + "/bulk_catalog") == OK)
	check("bulk catalogue validates seven pending rows", await wait_bulk(bulk, ["idle","error"]) and bulk.state == "idle" and bulk.available.size() == 7)
	if bulk.available.size() != 7:
		return
	var snapshot := bulk.available.duplicate(true)
	var first: Dictionary = snapshot[0]
	var last: Dictionary = snapshot[5]
	var slow: Dictionary = snapshot[6]
	var untouched = CharDB.get_character("palito")
	# Six entries: first + corrupted + unapproved + personal + HTTP 404 + last.
	bulk.start_batch(snapshot.slice(0,6), [])
	check("batch busy immediately locks external downloads and duplicate starts",bulk.batch_active and bulk.batch_total == 6)
	bulk.start_check()
	bulk.download(slow)
	bulk.start_batch([slow], [])
	check("cannot silently inject package or start new check while busy",bulk.batch_total == 6 and not bulk.requests.has("bulk_slow"))
	check("batch pauses for own package before replacement",await wait_bulk(bulk, ["ready_install","idle","error"]) and bulk.state=="ready_install" and bulk.pending.id=="sombra")
	check("success committed while invalid hash and unauthorized permissions skipped",bulk.batch_installed==1 and bulk.batch_failed.size()==2 and CharDB.get_character("bulk_bad")==null and CharDB.get_character("bulk_perm")==null)
	check("personal copy remains exact pending explicit approval",FileAccess.get_sha256(CharDB.USER_DIR.path_join("sombra.cha"))==personal_sha)
	bulk.skip_batch_personal()
	check("declining personal update continues to later items",await wait_bulk(bulk,["idle","error"]) and not bulk.batch_active and bulk.batch_installed==2 and bulk.batch_skipped==1 and bulk.batch_failed.size()==3)
	check("valid files installed bit for bit", FileAccess.get_sha256(CharDB.USER_DIR.path_join("bulk_first.cha"))==first.sha256 and FileAccess.get_sha256(CharDB.USER_DIR.path_join("bulk_last.cha"))==last.sha256)
	check("queue downloaded sequentially exactly once",bulk.requests==["bulk_first","bulk_bad","bulk_perm","sombra","bulk_missing","bulk_last"])
	check("batch did not rebuild unrelated roster and cleaned temp",is_same(untouched, CharDB.get_character("palito")) and not FileAccess.file_exists(bulk.TEMP))
	check("failed and skipped candidates remain available for retry",bulk.available.size()==5)
	check("batch summary shows exact counts",bulk.detail.contains("2 instalados") and bulk.detail.contains("1 omitidos") and bulk.detail.contains("3 errores"))
	# Retry pending permissions once approved; personal still requires new consent.
	var retry := bulk.available.filter(func(r): return r.id in ["bulk_perm","sombra"])
	bulk.start_batch(retry, ["spawn"])
	check("retry approved permission installed, personal still awaits explicit replacement",await wait_bulk(bulk,["ready_install","idle","error"]) and bulk.state=="ready_install" and bulk.pending.id=="sombra" and CharDB.get_character("bulk_perm")!=null)
	await bulk.install(bulk.pending.character.permissions)
	check("personal confirmation preserves exact backup",await wait_bulk(bulk,["idle","error"]) and bulk.batch_installed==2 and bulk.batch_failed.is_empty())
	var backups := DirAccess.get_files_at("user://repo_update_backups")
	check("backup matches personal original",backups.size()==1 and FileAccess.get_sha256("user://repo_update_backups".path_join(backups[0]))==personal_sha)
	# Simulate a stale offer after identical package was installed from another source.
	bulk.available.append(first)
	var before := bulk.requests.size()
	bulk.start_batch([first], ["spawn"])
	check("fresh local hash skips identical stale offer without download",await wait_bulk(bulk,["idle","error"]) and bulk.batch_skipped==1 and bulk.requests.size()==before)
	# Real delayed HTTP transfer, cancellation immediately frees the queue.
	var bad: Dictionary = bulk.available.filter(func(r): return r.id=="bulk_bad")[0]
	bulk.start_batch([slow,bad], [])
	check("batch starts delayed HTTP",await wait_bulk(bulk,["downloading"]))
	bulk.cancel()
	check("cancel keeps the remaining queue uninstalled",not bulk.batch_active and bulk.state=="idle" and bulk.detail.contains("2 pendientes") and not FileAccess.file_exists(bulk.TEMP))
	await get_tree().create_timer(1.2).timeout
	check("late cancelled download cannot restart batch",not bulk.batch_active and bulk.state=="idle" and CharDB.get_character("bulk_slow")==null)
	bulk.queue_free()
