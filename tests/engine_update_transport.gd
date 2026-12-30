extends Node
var checks:=0
var fails:=0
var base: String
var fixture: PackedByteArray
class FakeAndroid:
	extends RefCounted
	var removed := false
	var job := 456
	var row := {"status":8,"bytes":0,"total":0}
	func start(_candidate: Dictionary) -> int: return job
	func poll(_id: int) -> Dictionary: return row
	func path(_candidate: Dictionary) -> String: return "user://android_fixture.part"
	func remove(_id: int) -> void: removed = true
func check(label:String,ok:bool)->void:
	checks+=1
	print("ENGINE TRANSPORT ",label," ",ok)
	if not ok: fails+=1

func wait_done()->bool:
	var end:=Time.get_ticks_msec()+6000
	while EngineUpdates.busy() and Time.get_ticks_msec()<end:
		await get_tree().process_frame
	return not EngineUpdates.busy()

func request_fixture(path:String)->void:
	EngineUpdates._serial+=1
	EngineUpdates._stop()
	EngineUpdates._clean_partial()
	EngineUpdates.state="downloading"
	EngineUpdates._last_progress_at=Time.get_ticks_msec()
	EngineUpdates._last_bytes=0
	EngineUpdates._redirects=0
	EngineUpdates._request_url(base+path,true)

func _ready()->void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	base=OS.get_environment("ENGINE_TRANSPORT_TEST_URL")
	if not base.begins_with("http://127.0.0.1:"):
		get_tree().quit(2)
		return
	fixture="Fight Clash official transport fixture".to_utf8_buffer()
	EngineUpdates.candidate={"size":fixture.size(),"sha256":EngineUpdates._bytes_hash(fixture),"url":base+"/ok","tag":"release-999","asset":"FightCha-lin.zip","number":999}
	check("safe storage",EngineUpdates._safe_root())
	for endpoint in ["/missing","/untrusted","/oversized","/partial","/corrupt"]:
		request_fixture(endpoint)
		check("reject "+endpoint,await wait_done() and EngineUpdates.state=="error" and not FileAccess.file_exists(EngineUpdates.PART))
	request_fixture("/slow")
	await get_tree().create_timer(0.05).timeout
	EngineUpdates.cancel()
	check("cancel",EngineUpdates.state=="available" and not FileAccess.file_exists(EngineUpdates.PART))
	# In a paused match only always-processing nodes may run. Simulate leaving
	# the updater; download must complete without a screen or stealing focus.
	request_fixture("/slow")
	var holder := Control.new()
	holder.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(holder)
	var button := Button.new()
	holder.add_child(button)
	button.grab_focus()
	get_tree().paused = true
	get_window().notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	# Headless simulates the window focus change; actual minimize requires a
	# desktop window manager. Network and pause behavior use real HTTPRequest.
	var complete := await wait_done()
	get_window().notification(NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check("real bytes verified while match paused",complete and EngineUpdates.state=="ready" and FileAccess.get_sha256(EngineUpdates.PART)==EngineUpdates.candidate.sha256)
	check("global notice shown but gameplay focus unchanged",EngineUpdates._notice.panel.visible and get_viewport().gui_get_focus_owner()==button and EngineUpdates._notice.install_button.focus_mode==Control.FOCUS_NONE)
	check("ready receipt stores no authorization",EngineUpdates._pending().get("mode")=="full_ready" and EngineUpdates._pending().get("key")==EngineUpdates.ready_key())
	EngineUpdates._notice._pressed()
	check("first click requests consent but never installs",EngineUpdates._notice.confirming and EngineUpdates.state=="ready")
	EngineUpdates._notice.hide_notice()
	EngineUpdates.changed.emit()
	check("dismissal not repeatedly displayed",not EngineUpdates._notice.panel.visible and EngineUpdates.state=="ready")
	get_tree().paused = false
	EngineUpdates.cancel()
	check("verified file still cancelable",not FileAccess.file_exists(EngineUpdates.PART) and EngineUpdates._pending().is_empty())
	# Exercise the Android transfer reconciliation through an injected OS-port
	# fixture; actual Java/native device integration is covered by device testing.
	var android := FakeAndroid.new()
	android.row.bytes = fixture.size()
	android.row.total = fixture.size()
	EngineUpdates._android = android
	EngineUpdates.state = "downloading"
	var f := FileAccess.open(android.path({}),FileAccess.WRITE)
	f.store_buffer(fixture)
	f.close()
	check("system job persisted independently",EngineUpdates._start_android() and EngineUpdates._pending().get("job")==android.job)
	EngineUpdates._poll_at = 0
	EngineUpdates._poll_android()
	check("system download hash checked before ready",await wait_done() and EngineUpdates.state=="ready" and android.removed and FileAccess.get_sha256(EngineUpdates.PART)==EngineUpdates.candidate.sha256)
	EngineUpdates.cancel()
	android.removed=false
	EngineUpdates.state="downloading"
	f=FileAccess.open(android.path({}),FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1,2,3]))
	f.close()
	EngineUpdates._start_android()
	EngineUpdates._poll_at=0
	EngineUpdates._poll_android()
	check("truncated system download rejected",await wait_done() and EngineUpdates.state=="error" and android.removed and not FileAccess.file_exists(EngineUpdates.PART))
	DirAccess.remove_absolute(android.path({}))
	print("ENGINE TRANSPORT TOTAL %d FAILS %d"%[checks,fails])
	get_tree().quit(0 if fails==0 else 1)
