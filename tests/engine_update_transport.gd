extends Node
var checks:=0
var fails:=0
var base: String
var fixture: PackedByteArray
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
	base=OS.get_environment("ENGINE_TRANSPORT_TEST_URL")
	if not base.begins_with("http://127.0.0.1:"):
		get_tree().quit(2)
		return
	fixture="Fight Clash official transport fixture".to_utf8_buffer()
	EngineUpdates.candidate={"size":fixture.size(),"sha256":EngineUpdates._bytes_hash(fixture),"url":base+"/ok"}
	check("safe storage",EngineUpdates._safe_root())
	for endpoint in ["/missing","/untrusted","/oversized","/partial","/corrupt"]:
		request_fixture(endpoint)
		check("reject "+endpoint,await wait_done() and EngineUpdates.state=="error" and not FileAccess.file_exists(EngineUpdates.PART))
	request_fixture("/slow")
	await get_tree().create_timer(0.05).timeout
	EngineUpdates.cancel()
	check("cancel",EngineUpdates.state=="available" and not FileAccess.file_exists(EngineUpdates.PART))
	request_fixture("/ok")
	check("real bytes verified and await consent",await wait_done() and EngineUpdates.state=="ready" and FileAccess.get_sha256(EngineUpdates.PART)==EngineUpdates.candidate.sha256)
	EngineUpdates.cancel()
	check("verified file still cancelable",not FileAccess.file_exists(EngineUpdates.PART))
	print("ENGINE TRANSPORT TOTAL %d FAILS %d"%[checks,fails])
	get_tree().quit(0 if fails==0 else 1)
