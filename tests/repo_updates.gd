extends Node
## Offline deterministically checks the real updater and actual controller UI.
const FIXTURE := "res://samples/sombra.cha"
const PAD := 3
var total := 0
var failures := 0
var main

func check(name: String, ok: bool) -> void:
	total += 1
	print("REPO UPDATE ",name,": ",ok)
	if not ok:
		failures += 1

func frames(n: int = 3) -> void:
	for i in range(n):
		await get_tree().physics_frame
		await get_tree().process_frame

func press(button: JoyButton) -> void:
	for down in [true,false]:
		var e := InputEventJoypadButton.new()
		e.device = PAD
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

func key(code: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

func find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var b := find_button(child,text)
		if b != null:
			return b
	return null

func wait_screen(name: String) -> bool:
	for i in range(180):
		if main.current_name == name and not main._transitioning:
			await frames()
			return true
		await frames(1)
	return false

func catalog(rows: Array) -> Dictionary:
	return {"schema":1,"api":1,"repository":RepoUpdates.REPO,"source_commit":"a".repeat(40),"characters":rows}

func item(path: String, version: String = "1.0.0") -> Dictionary:
	var f := FileAccess.open(path,FileAccess.READ)
	var length := f.get_length()
	f.close()
	return {"id":"sombra","name":"Sombra","latest":true,"api":1,"version":version,"size":length,
		"sha256":FileAccess.get_sha256(path),"file":"sub carpeta/Sombra.CHA",
		"download":"https://evil.invalid/ignored"}

func make_wrapped_fixture(path: String) -> bool:
	var src := ZIPReader.new()
	var dst := ZIPPacker.new()
	if src.open(FIXTURE)!=OK or dst.open(path)!=OK:
		return false
	for name in src.get_files():
		if name.ends_with("/"):
			continue
		var data := src.read_file(name)
		if name=="manifest.json":
			var manifest = JSON.parse_string(data.get_string_from_utf8())
			manifest.id="sombra_wrapper"
			manifest.version="1.10.0"
			manifest.permissions=["spawn"]
			data=JSON.stringify(manifest).to_utf8_buffer()
		if dst.start_file("carpeta externa/"+name)!=OK or dst.write_file(data)!=OK or dst.close_file()!=OK:
			dst.close()
			src.close()
			return false
	src.close()
	return dst.close()==OK

func verify_file(row: Dictionary, path: String) -> void:
	DirAccess.copy_absolute(path,RepoUpdates.TEMP)
	RepoUpdates.pending = row.duplicate()
	RepoUpdates.state = "downloading"
	await RepoUpdates._completed(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),PackedByteArray())

func graph_valid(screen: Control) -> bool:
	var nodes: Array[Control] = []
	UI._collect_focusable(screen,nodes)
	for c in nodes:
		for prop in ["focus_neighbor_left","focus_neighbor_right","focus_neighbor_top","focus_neighbor_bottom","focus_next","focus_previous"]:
			var t := c.get_node_or_null(c.get(prop))
			if not is_instance_valid(t) or not screen.is_ancestor_of(t):
				return false
	return not nodes.is_empty()

func _ready() -> void:
	OS.set_environment("FIGHTCLASH_TV_STARTUP_TEST", "1")
	RepoUpdates._auto_started = true
	check("fixture preserved", FileAccess.file_exists(FIXTURE) and CharDB.get_character("sombra") == null)
	var raw := item(FIXTURE)
	var parsed := RepoUpdates.parse_catalog(catalog([raw]))
	check("schema valid and ignores provided URL", parsed.ok and parsed.rows.size()==1 and parsed.rows[0].url == RepoUpdates.RAW+"a".repeat(40)+"/character-packs/sub%20carpeta/Sombra.CHA")
	var malformed := raw.duplicate()
	malformed.file = "../outside.cha"
	check("traversal rejected",RepoUpdates.parse_catalog(catalog([malformed])).rows.is_empty())
	malformed = raw.duplicate()
	malformed.sha256 = "x".repeat(64)
	check("invalid hash rejected",RepoUpdates.parse_catalog(catalog([malformed])).rows.is_empty())
	malformed = raw.duplicate()
	malformed.size = RepoUpdates.MAX_PACKAGE+1
	check("oversize rejected",RepoUpdates.parse_catalog(catalog([malformed])).rows.is_empty())
	malformed = raw.duplicate()
	malformed.latest = false
	check("historical versions ignored",RepoUpdates.parse_catalog(catalog([malformed])).rows.is_empty())
	var wrong := catalog([raw])
	wrong.repository = "other/repo"
	check("foreign repo rejected",not RepoUpdates.parse_catalog(wrong).ok)
	check("numeric ordering",RepoUpdates._version_cmp("1.2.0","1.10.0") < 0)
	check("publisher treats zero-padded tokens equally",RepoUpdates._version_cmp("v1.02","1.2")==0)
	check("publisher distinguishes lexical and numeric tokens",RepoUpdates._version_cmp("alpha","1")<0)
	check("publisher prefix ordering",RepoUpdates._version_cmp("1.2","1.2.0")<0)
	check("numeric ordering avoids overflow",RepoUpdates._version_cmp("12345678901234567890","12345678901234567891")<0)
	var long_version := raw.duplicate()
	long_version.version = "version-12345678901234567890"
	long_version.engine_version = "version-12345678"
	var normalized := RepoUpdates.parse_catalog(catalog([long_version]))
	check("catalog uses engine-normalized version",normalized.ok and RepoUpdates._engine_version(normalized.rows[0])=="version-12345678")
	var duplicate := RepoUpdates.parse_catalog(catalog([raw,raw.duplicate()]))
	check("duplicate latest ID is never arbitrarily selected",not duplicate.ok and duplicate.rows.is_empty() and duplicate.skipped==2)
	var invalid_row := raw.duplicate()
	invalid_row.id = "invalid id"
	var mixed := RepoUpdates.parse_catalog(catalog([raw,invalid_row]))
	check("malformed row is counted without hiding valid rows",mixed.ok and mixed.rows.size()==1 and mixed.skipped==1)
	await RepoUpdates._compare(parsed.rows,RepoUpdates._serial)
	check("new row detected; never installed automatically",RepoUpdates.available.size()==1 and RepoUpdates.available[0].kind=="new" and CharDB.get_character("sombra")==null)
	var row: Dictionary = RepoUpdates.available[0]
	# Actual main selection, loading and notification; navigate by remote to Mods.
	Game.mode = "versus"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if not main.startup_complete:
		main._begin_catalog()
	check("startup opens selection",await wait_screen("select") and main.startup_complete)
	check("one per-session notification",RepoUpdates.notified and main.current.toast_lbl.text.contains("novedades"))
	await key(KEY_MENU)
	for i in range(main.current._menu_ids().find("config")):
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	check("TV remote opens Configuration",await wait_screen("config"))
	main.current.mods_btn.grab_focus()
	await press(JOY_BUTTON_A)
	check("TV remote opens Mods",await wait_screen("mods"))
	if main.current_name != "mods":
		get_tree().quit(1)
		return
	var btn := find_button(main.current,"Catálogo en línea")
	check("catalog action reachable by focus graph",btn != null and graph_valid(main.current))
	btn.grab_focus()
	await press(JOY_BUTTON_A)
	check("controller opens catalog",await wait_screen("updates"))
	var screen = main.current
	check("catalog focus graph complete",graph_valid(screen))
	screen.check_btn.grab_focus()
	await press(JOY_BUTTON_DPAD_UP)
	check("search Up retains individual install shortcut",get_viewport().gui_get_focus_owner()==find_button(screen,"Revisar e instalar"))
	check("bulk action reachable without auto-download",not screen.bulk_btn.disabled and screen.bulk_btn.text.contains("Descargar todos"))
	screen.bulk_btn.grab_focus()
	await press(JOY_BUTTON_A)
	await frames()
	check("bulk action requires explicit confirmation before any download",is_instance_valid(screen.prompt) and not RepoUpdates.batch_active and screen.prompt._summary.contains("copias personales"))
	check("bulk consent lists every known permission",screen.prompt.permission_count==CharDB.PERMISSIONS.size() and get_viewport().gui_get_focus_owner()==screen.prompt.cancel_button)
	await press(JOY_BUTTON_B)
	await frames()
	check("bulk consent cancel preserves pending rows and focus",not is_instance_valid(screen.prompt) and not RepoUpdates.batch_active and RepoUpdates.available.size()==1 and get_viewport().gui_get_focus_owner()==screen.bulk_btn)
	await press(JOY_BUTTON_DPAD_UP)
	check("controller directional navigation stays in catalog",screen.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	# Simulate failed fetch; never downloads anything automatically.
	RepoUpdates.state = "checking"
	RepoUpdates._completed(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray())
	check("offline error recoverable; no install",RepoUpdates.state=="error" and CharDB.get_character("sombra")==null)
	# Late completion from a cancelled request must not alter the newer one.
	var stale := RepoUpdates._serial
	RepoUpdates.cancel()
	RepoUpdates.state = "checking"
	await RepoUpdates._completed(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(catalog([raw])).to_utf8_buffer(),stale)
	check("stale completion cannot mutate a newer operation",RepoUpdates.state=="checking")
	await RepoUpdates._completed(HTTPRequest.RESULT_TIMEOUT,0,PackedStringArray(),PackedByteArray())
	check("timeout permits a new check",RepoUpdates.state=="error" and RepoUpdates.detail.contains("tiempo"))
	RepoUpdates.state = "downloading"
	DirAccess.copy_absolute(FIXTURE,RepoUpdates.TEMP)
	await RepoUpdates._completed(HTTPRequest.RESULT_SUCCESS,404,PackedStringArray(),PackedByteArray())
	check("404 removes partial file",RepoUpdates.state=="error" and not FileAccess.file_exists(RepoUpdates.TEMP))
	RepoUpdates.state = "downloading"
	await RepoUpdates._completed(HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED,302,PackedStringArray(),PackedByteArray())
	check("redirect is rejected",RepoUpdates.state=="error")
	RepoUpdates.state = "downloading"
	DirAccess.copy_absolute(FIXTURE,RepoUpdates.TEMP)
	await RepoUpdates._completed(HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED,200,PackedStringArray(),PackedByteArray())
	check("oversized response deletes partial file",RepoUpdates.state=="error" and not FileAccess.file_exists(RepoUpdates.TEMP))
	RepoUpdates.state = "downloading"
	await RepoUpdates._completed(HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR,200,PackedStringArray(),PackedByteArray())
	check("storage error explained and recoverable",RepoUpdates.state=="error" and RepoUpdates.detail.contains("almacenamiento"))
	# Cancel exactly while hashing has an open file; the handle must be closed.
	DirAccess.copy_absolute(FIXTURE,RepoUpdates.TEMP)
	RepoUpdates.pending=row.duplicate()
	RepoUpdates.state="downloading"
	RepoUpdates._completed(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),PackedByteArray())
	check("hash verification started",RepoUpdates.state=="verifying" and RepoUpdates._hash_file!=null)
	RepoUpdates.cancel()
	check("cancel closes hash and deletes temp",RepoUpdates._hash_file==null and not FileAccess.file_exists(RepoUpdates.TEMP))
	await frames()
	check("cancelled verifier cannot reopen permission prompt",RepoUpdates.state=="idle" and not is_instance_valid(screen.prompt))
	var bad := row.duplicate()
	bad.sha256 = "b".repeat(64)
	await verify_file(bad,FIXTURE)
	check("hash mismatch leaves no package or install",RepoUpdates.state=="error" and not FileAccess.file_exists(RepoUpdates.TEMP) and CharDB.get_character("sombra")==null)
	bad = row.duplicate()
	bad.size += 1
	await verify_file(bad,FIXTURE)
	check("length mismatch rejected",RepoUpdates.state=="error" and not FileAccess.file_exists(RepoUpdates.TEMP))
	bad = row.duplicate()
	bad.id = "otro"
	await verify_file(bad,FIXTURE)
	check("unexpected ID rejected",RepoUpdates.state=="error" and CharDB.get_character("sombra")==null)
	await verify_file(row,FIXTURE)
	await frames()
	check("valid package awaits permission/approval",RepoUpdates.state=="ready_install" and is_instance_valid(screen.prompt) and CharDB.get_character("sombra")==null)
	check("permission dialog initial focus is cancel",get_viewport().gui_get_focus_owner()==screen.prompt.cancel_button)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check("permission dialog navigation confined",screen.prompt.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	await press(JOY_BUTTON_B)
	await frames()
	check("B cancels and closes permission modal",RepoUpdates.state=="idle" and not is_instance_valid(screen.prompt) and not FileAccess.file_exists(RepoUpdates.TEMP))
	await verify_file(row,FIXTURE)
	await frames()
	var untouched_builtin = CharDB.get_character("palito")
	screen.prompt.approve_button.grab_focus()
	await press(JOY_BUTTON_A)
	for i in range(180):
		if RepoUpdates.state != "installing":
			break
		await frames(1)
	check("one package installed with actual controller confirmation",RepoUpdates.state=="idle" and CharDB.get_character("sombra")!=null and CharDB.user_package_files().size()==1 and RepoUpdates.available.is_empty())
	var local := CharDB.USER_DIR.path_join("sombra.cha")
	check("installed exact original bytes",FileAccess.get_sha256(local)==raw.sha256)
	check("individual install did not rebuild unrelated roster", is_same(untouched_builtin, CharDB.get_character("palito")))
	check("permission modal removed and focus restored",not is_instance_valid(screen.prompt) and get_viewport().gui_get_focus_owner()!=null and screen.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	await RepoUpdates._compare(parsed.rows,RepoUpdates._serial)
	check("same local version and same hash not offered",RepoUpdates.available.is_empty())
	# Same-size modification of an installed version; no timestamp-only cache.
	var modified := FileAccess.open(local,FileAccess.READ_WRITE)
	modified.seek_end(-1)
	var last := modified.get_8()
	modified.seek_end(-1)
	modified.store_8(last^1)
	modified.close()
	await RepoUpdates._compare(parsed.rows,RepoUpdates._serial)
	check("same-size local edit detected by fresh SHA",RepoUpdates.available.size()==1 and RepoUpdates.available[0].kind=="personal")
	DirAccess.copy_absolute(FIXTURE,local)
	await RepoUpdates._compare(parsed.rows,RepoUpdates._serial)
	check("restored identical local copy no longer offered",RepoUpdates.available.is_empty())
	# Wrong verified SHA or unavailable transaction staging must leave old bytes.
	var wrong_copy := CharDB.import_cha(FIXTURE,true,false,"sombra",[],"1.0.0","0".repeat(64))
	check("transaction verifies saved SHA before overwrite",not wrong_copy.ok and FileAccess.get_sha256(local)==raw.sha256)
	var staging := CharDB.USER_DIR.path_join("_importando.tmp")
	DirAccess.make_dir_recursive_absolute(staging)
	var disk_fail := CharDB.import_cha(FIXTURE,true,false,"sombra",[],"1.0.0",raw.sha256)
	check("unwritable staging preserves prior package",not disk_fail.ok and FileAccess.get_sha256(local)==raw.sha256)
	DirAccess.remove_absolute(staging)
	# Crash between previous->backup and temp->final: recover old package.
	var internal_backup := local+".bak"
	DirAccess.rename_absolute(local,internal_backup)
	DirAccess.copy_absolute(FIXTURE,staging)
	CharDB._recover_interrupted_imports()
	check("interrupted import restores previous bytes",FileAccess.get_sha256(local)==raw.sha256 and not FileAccess.file_exists(internal_backup) and not FileAccess.file_exists(staging))
	# Re-review if the user's personal file changed while confirmation was open.
	var changing: Dictionary=parsed.rows[0].duplicate()
	changing.kind="personal"
	changing.local_version="1.0.0"
	await verify_file(changing,FIXTURE)
	await frames()
	var editor := FileAccess.open(local,FileAccess.READ_WRITE)
	editor.seek_end(-1)
	editor.store_8(last^1)
	editor.close()
	var changed_sha:=FileAccess.get_sha256(local)
	screen._close_prompt()
	await RepoUpdates.install([])
	check("local edit after consent screen blocks replacement",RepoUpdates.state=="error" and FileAccess.get_sha256(local)==changed_sha)
	DirAccess.copy_absolute(FIXTURE,local)
	# Full engine ZIP wrapper and permissions: fail without authorization,
	# then permit it using the real existing permission dialog.
	var wrapped_path := "user://audit_wrapped.zip"
	check("create harmless wrapped ZIP fixture",make_wrapped_fixture(wrapped_path))
	var wrapped_raw := item(wrapped_path,"1.10.0")
	wrapped_raw.id="sombra_wrapper"
	wrapped_raw.file="carpeta externa/Sombra.ZIP"
	var wrapped_parse := RepoUpdates.parse_catalog(catalog([wrapped_raw]))
	var wrapped: Dictionary=wrapped_parse.rows[0]
	wrapped.kind="new"
	wrapped.local_version=""
	await verify_file(wrapped,wrapped_path)
	await frames()
	check("wrapped ZIP opens original permission dialog",is_instance_valid(screen.prompt) and RepoUpdates.pending.character.permissions.has("spawn"))
	screen._close_prompt()
	await RepoUpdates.install([])
	check("missing accepted permission rejects transaction",RepoUpdates.state=="error" and CharDB.get_character("sombra_wrapper")==null)
	await verify_file(wrapped,wrapped_path)
	await frames()
	screen.prompt.approve_button.grab_focus()
	await press(JOY_BUTTON_A)
	for i in range(180):
		if RepoUpdates.state!="installing":
			break
		await frames(1)
	check("approved wrapped ZIP installed byte-for-byte",RepoUpdates.state=="idle" and CharDB.get_character("sombra_wrapper")!=null and FileAccess.get_sha256(CharDB.USER_DIR.path_join("sombra_wrapper.cha"))==wrapped.sha256)
	DirAccess.remove_absolute(wrapped_path)
	CharDB.remove_user("sombra_wrapper")
	# A full/inaccessible backup location must never replace a custom copy.
	var backup_folder := "user://repo_update_backups"
	var blocked := FileAccess.open(backup_folder,FileAccess.WRITE)
	blocked.store_string("storage blocked fixture")
	blocked.close()
	await verify_file(changing,FIXTURE)
	await frames()
	screen._close_prompt()
	await RepoUpdates.install([])
	check("blocked backup path preserves custom copy",RepoUpdates.state=="error" and FileAccess.get_sha256(local)==raw.sha256)
	DirAccess.remove_absolute(backup_folder)
	var revision: Dictionary = parsed.rows[0].duplicate()
	revision.sha256 = "c".repeat(64)
	var revise: Array[Dictionary] = [revision]
	await RepoUpdates._compare(revise,RepoUpdates._serial)
	check("same version different local content needs explicit replacement",RepoUpdates.available.size()==1 and RepoUpdates.available[0].kind=="personal")
	revision.version = "0.1.0"
	revision.engine_version = "0.1.0"
	await RepoUpdates._compare(revise,RepoUpdates._serial)
	check("downgrade suppressed",RepoUpdates.available.is_empty())
	# Same version package replacement needs confirmation and preserves old bytes.
	var copy: Dictionary = parsed.rows[0].duplicate()
	copy.kind = "personal"
	copy.local_version = "1.0.0"
	await verify_file(copy,FIXTURE)
	await frames()
	check("replacement warns about local custom audio",screen.prompt._summary.contains("audios/ajustes"))
	screen.prompt.approve_button.grab_focus()
	await press(JOY_BUTTON_A)
	for i in range(180):
		if RepoUpdates.state != "installing":
			break
		await frames(1)
	var backups := DirAccess.get_files_at("user://repo_update_backups")
	check("explicit replacement creates original backup",backups.size()==1 and FileAccess.get_sha256("user://repo_update_backups".path_join(backups[0]))==raw.sha256)
	# Test the comparison against bundled row: mark fixture as read-only only in
	# this isolated test, then use a synthetic manifest in the full-bundle CI.
	var ch: Dictionary = CharDB.get_character("sombra")
	ch.source = "bundled"
	await RepoUpdates._compare(revise,RepoUpdates._serial)
	check("bundled newer version not downgraded",RepoUpdates.available.is_empty())
	ch.source = "user"
	await press(JOY_BUTTON_B)
	check("controller returns from catalog to Mods",await wait_screen("mods"))
	check("existing package remains",CharDB.get_character("sombra")!=null)
	var legacy := CharDB.USER_DIR.path_join("000_legacy.cha")
	DirAccess.copy_absolute(local,legacy)
	CharDB.reload()
	check("canonical download wins alternate filename without deleting original",CharDB.get_character("sombra").pack_ref.path==local and FileAccess.get_sha256(legacy)==raw.sha256)
	DirAccess.remove_absolute(legacy)
	print("REPO UPDATE TOTAL %d FAILS %d" % [total,failures])
	get_tree().quit(0 if failures==0 else 1)
