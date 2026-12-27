extends Node
## Exercise the real HTTPRequest signal, timeout, disk and stream path using
## a loopback-only fixture. Production URLs remain fixed, never configurable.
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
	print("REPO TRANSPORT TOTAL %d FAILS %d" % [checks,fails])
	get_tree().quit(0 if fails==0 else 1)
