extends Node
var count := 0
var fails := 0

func check(label: String, success: bool) -> void:
	count += 1
	print("ENGINE UPDATE ", label, " ", success)
	if not success: fails += 1

func fixture() -> Dictionary:
	var root := EngineUpdates.RELEASE_ROOT
	var d := {"schema":1,"commit":"b".repeat(40),"runs":{"normal":880,"bundle":38,"web":37},"files":{}}
	var assets: Array = []
	for name in ["FightCha.apk","FightCha-cha.apk","FightCha-lite.apk","FightCha-lite-cha.apk","FightCha-tv.apk","FightCha-tv-cha.apk","FightCha-Frt.apk","FightCha-Frt-cha.apk","FightCha-win.zip","FightCha-win-cha.zip","FightCha-lin.zip","FightCha-lin-cha.zip","FightCha-web.zip"]:
		d.files[name]={"sha256":"c".repeat(64),"size":12345}
		assets.append({"name":name,"browser_download_url":root+"download/release-880/"+name,"digest":"sha256:"+"c".repeat(64),"size":12345,"state":"uploaded"})
	return {"tag_name":"release-880","draft":false,"prerelease":false,"html_url":root+"tag/release-880","body":"<!-- FIGHTCLASH_UPDATE_V1 "+JSON.stringify(d)+" -->","assets":assets}

func _ready() -> void:
	var r := fixture()
	var installed := {"kind":"normal","number":879,"commit":"a".repeat(40)}
	check("normal phone", EngineUpdates.select_asset("Android",[])=="FightCha.apk")
	check("complete phone", EngineUpdates.select_asset("Android",["bundled_roster"])=="FightCha-cha.apk")
	check("Lite", EngineUpdates.select_asset("Android",["mobile_lite"])=="FightCha-lite.apk")
	check("Lite complete", EngineUpdates.select_asset("Android",["mobile_lite","bundled_roster"])=="FightCha-lite-cha.apk")
	check("TV", EngineUpdates.select_asset("Android",["android_tv"])=="FightCha-tv.apk")
	check("TV complete", EngineUpdates.select_asset("Android",["android_tv","bundled_roster"])=="FightCha-tv-cha.apk")
	check("Fire", EngineUpdates.select_asset("Android",["android_tv","fire_tv"])=="FightCha-Frt.apk")
	check("Fire complete", EngineUpdates.select_asset("Android",["android_tv","fire_tv","bundled_roster"])=="FightCha-Frt-cha.apk")
	check("desktop", EngineUpdates.select_asset("Windows",[])=="FightCha-win.zip" and EngineUpdates.select_asset("Linux",["bundled_roster"])=="FightCha-lin-cha.zip")
	check("web", EngineUpdates.select_asset("Web",[])=="FightCha-web.zip")
	var result := EngineUpdates.parse_release(r,installed,"FightCha.apk")
	check("manifest exact version and digest", result.get("available",false) and result.number==880 and result.sha256=="c".repeat(64))
	var bundle := {"kind":"bundle","number":37,"commit":"a".repeat(40)}
	check("bundle uses own numbering, not global build", EngineUpdates.parse_release(r,bundle,"FightCha-Frt-cha.apk").get("number",0)==38)
	check("web uses its own numbering", EngineUpdates.parse_release(r,{"kind":"web","number":36,"commit":"a".repeat(40)},"FightCha-web.zip").get("number",0)==37)
	check("same version", not EngineUpdates.parse_release(r,{"kind":"normal","number":880,"commit":"a".repeat(40)},"FightCha.apk").get("available",false))
	check("downgrade", not EngineUpdates.parse_release(r,{"kind":"normal","number":900,"commit":"a".repeat(40)},"FightCha.apk").get("available",false))
	check("same commit", not EngineUpdates.parse_release(r,{"kind":"normal","number":879,"commit":"b".repeat(40)},"FightCha.apk").get("available",false))
	check("normal cannot use complete", not EngineUpdates.parse_release(r,installed,"FightCha-cha.apk").ok)
	check("complete cannot use normal", not EngineUpdates.parse_release(r,bundle,"FightCha.apk").ok)
	for key in ["draft","prerelease"]:
		var bad := r.duplicate(true)
		bad[key] = true
		check("reject "+key, not EngineUpdates.parse_release(bad,installed,"FightCha.apk").ok)
	for key in ["digest","browser_download_url","size","state"]:
		var bad := r.duplicate(true)
		bad.assets[0][key] = "invalid"
		check("reject wrong "+key, not EngineUpdates.parse_release(bad,installed,"FightCha.apk").ok)
	var missing_digest := r.duplicate(true)
	missing_digest.assets[0].erase("digest")
	check("verified publisher digest fallback",EngineUpdates.parse_release(missing_digest,installed,"FightCha.apk").get("available",false))
	var mismatch := r.duplicate(true)
	mismatch.assets[0].size = 12346
	check("metadata and actual asset length must agree",not EngineUpdates.parse_release(mismatch,installed,"FightCha.apk").ok)
	var duplicate := r.duplicate(true)
	duplicate.assets.append(duplicate.assets[0])
	check("reject duplicate asset", not EngineUpdates.parse_release(duplicate,installed,"FightCha.apk").ok)
	var wrong := r.duplicate(true)
	wrong.body = "<!-- FIGHTCLASH_UPDATE_V1 {} -->"
	check("reject invalid marker",not EngineUpdates.parse_release(wrong,installed,"FightCha.apk").ok)
	check("pinned HTTPS redirects only", EngineUpdates.valid_redirect("https://release-assets.githubusercontent.com/asset?q=1") and not EngineUpdates.valid_redirect("https://release-assets.githubusercontent.com.evil.test/asset") and not EngineUpdates.valid_redirect("http://release-assets.githubusercontent.com/asset"))
	# Real ZIPReader, exact member allowlist, file hash and unix executable flag.
	var dir := "user://update-test"
	DirAccess.make_dir_recursive_absolute(dir)
	var archive := dir.path_join("demo.zip")
	var dest := dir.path_join("FightClash.x86_64")
	var zip := ZIPPacker.new()
	zip.open(archive)
	zip.start_file("FightClash.x86_64")
	zip.write_file(PackedByteArray([127,69,76,70,1,2,3]))
	zip.close_file()
	zip.close()
	check("extract only expected binary", EngineUpdates.extract_desktop(archive,dest,"Linux")==dest)
	check("cannot overwrite existing file", EngineUpdates.extract_desktop(archive,dest,"Linux")=="")
	DirAccess.remove_absolute(dest)
	zip.open(archive)
	zip.start_file("FightClash.x86_64")
	zip.write_file(PackedByteArray([127,69,76,70,1]))
	zip.close_file()
	zip.start_file("../settings.cfg")
	zip.write_file(PackedByteArray([1]))
	zip.close_file()
	zip.close()
	check("traversal archive rejected", EngineUpdates.extract_desktop(archive,dest,"Linux")=="" and not FileAccess.file_exists(dest))
	DirAccess.remove_absolute(archive)
	check("download hash rejects truncated file", await EngineUpdates._verify_file(dest,10,EngineUpdates._serial)=="")
	# The same autoload must recover a saved update only after a new trusted
	# release response. This exercises the precise completion handler without
	# depending on an external service during CI.
	var asset := EngineUpdates.select_asset(OS.get_name(),EngineUpdates._platform_features())
	var bytes := "saved official engine bytes".to_utf8_buffer()
	var digest := EngineUpdates._bytes_hash(bytes)
	var recovery := fixture()
	var marker: Dictionary = JSON.parse_string(str(recovery.body).trim_prefix("<!-- FIGHTCLASH_UPDATE_V1 ").trim_suffix(" -->"))
	marker.files[asset] = {"sha256":digest,"size":bytes.size()}
	recovery.body = "<!-- FIGHTCLASH_UPDATE_V1 "+JSON.stringify(marker)+" -->"
	for a in recovery.assets:
		if a.name == asset:
			a.digest = "sha256:"+digest
			a.size = bytes.size()
	EngineUpdates.local = installed
	EngineUpdates.candidate = EngineUpdates.parse_release(recovery,installed,asset)
	EngineUpdates._safe_root()
	var f := FileAccess.open(EngineUpdates.PART, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	check("persist full verified candidate",EngineUpdates._save_pending("full_ready"))
	EngineUpdates._pending_restore = EngineUpdates._pending()
	EngineUpdates.state = "checking"
	EngineUpdates._completed(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray(),EngineUpdates._serial)
	check("network failure preserves pending bytes",FileAccess.file_exists(EngineUpdates.PART) and not EngineUpdates._pending().is_empty() and EngineUpdates.state=="error")
	EngineUpdates._pending_restore = EngineUpdates._pending()
	EngineUpdates.state = "checking"
	await EngineUpdates._completed(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(recovery).to_utf8_buffer(),EngineUpdates._serial)
	check("saved update revalidated against official response",EngineUpdates.state=="ready" and EngineUpdates.progress==1.0)
	f = FileAccess.open(EngineUpdates.PART,FileAccess.WRITE)
	f.store_buffer("corrupt but equal length......".to_utf8_buffer())
	f.close()
	EngineUpdates._pending_restore = EngineUpdates._pending()
	EngineUpdates.state = "checking"
	await EngineUpdates._completed(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(recovery).to_utf8_buffer(),EngineUpdates._serial)
	check("tampered saved update rejected, no ready",EngineUpdates.state=="available" and not FileAccess.file_exists(EngineUpdates.PART) and EngineUpdates._pending().is_empty())
	EngineUpdates.local = {}
	# Real selection UI: controller-visible updater entry and screen, without network.
	EngineUpdates.state = "available"
	EngineUpdates.candidate = result
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if Game.deferred_startup():
		main._begin_catalog()
	var until := Time.get_ticks_msec()+15000
	while main.current_name!="select" and Time.get_ticks_msec()<until:
		await get_tree().process_frame
	check("selection ready",main.current_name=="select")
	if main.current_name=="select":
		check("menu includes configuration",main.current._menu_ids().has("config"))
		main.current._press_item("config")
		until=Time.get_ticks_msec()+5000
		while (main.current_name!="config" or main._transitioning) and Time.get_ticks_msec()<until:
			await get_tree().process_frame
		check("configuration includes updater",main.current_name=="config" and main.current.engine_btn.visible)
		main.current.engine_btn.pressed.emit()
		until=Time.get_ticks_msec()+5000
		while (main.current_name!="engine_updates" or main._transitioning) and Time.get_ticks_msec()<until:
			await get_tree().process_frame
		check("real updater screen",main.current_name=="engine_updates" and main.current.download_btn.visible and not main.current.download_btn.disabled)
		if main.current_name=="engine_updates":
			EngineUpdates.state = "downloading"
			EngineUpdates.changed.emit()
			main.current.go_back()
			until=Time.get_ticks_msec()+5000
			while main.current_name!="config" and Time.get_ticks_msec()<until:
				await get_tree().process_frame
			check("back navigation during download without cancel",main.current_name=="config" and EngineUpdates.state=="downloading")
	print("ENGINE UPDATE TOTAL %d FAILS %d"%[count,fails])
	get_tree().quit(0 if fails==0 else 1)
