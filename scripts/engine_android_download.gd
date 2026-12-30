extends RefCounted
## Android OS-owned transfer. No installer invocation here; the autoload verifies
## the complete byte stream first. All paths are under this app's external files.
var java
var context
var manager
var folder := ""
func initialize() -> bool:
	if not OS.has_feature("android") or not Engine.has_singleton("JavaClassWrapper") or not Engine.has_singleton("AndroidRuntime"):
		return false
	java = Engine.get_singleton("JavaClassWrapper")
	var runtime = Engine.get_singleton("AndroidRuntime")
	context = runtime.getApplicationContext()
	if context == null:
		return false
	manager = context.getSystemService("download")
	var dir = context.getExternalFilesDir("Download")
	if manager == null or dir == null:
		return false
	folder = str(dir.getAbsolutePath())
	return folder.is_absolute_path()

func file_name(row: Dictionary) -> String:
	return "fc_engine_%d_%s.part" % [int(row.number),str(row.sha256).substr(0,24)]

func path(row: Dictionary) -> String:
	return folder.path_join(file_name(row))

func start(row: Dictionary) -> int:
	var official := "https://github.com/kina155000-del/motor-peleas/releases/download/%s/%s" % [str(row.tag),str(row.asset)]
	if str(row.url) != official or not str(row.asset).ends_with(".apk"):
		return -1
	var uri_class = java.wrap("android.net.Uri")
	var request_class = java.wrap("android.app.DownloadManager$Request")
	if uri_class == null or request_class == null:
		return -1
	var uri = uri_class.parse(str(row.url))
	var req = request_class.call("DownloadManager$Request",uri)
	if req == null:
		return -1
	# Visible during transfer, but never show a system completion message before
	# our own SHA-256 verification. Godot source maps Java long[] to PackedInt64Array.
	if req.setDestinationInExternalFilesDir(context,"Download",file_name(row)) == null:
		return -1
	req.setTitle("Fight Clash · actualización")
	req.setDescription("Descargando el motor oficial en segundo plano")
	req.setNotificationVisibility(0)
	req.setAllowedOverRoaming(false)
	var id = manager.enqueue(req)
	return int(id) if id is int and id > 0 else -1

func poll(id: int) -> Dictionary:
	var cls = java.wrap("android.app.DownloadManager$Query")
	if cls == null:
		return {}
	var q = cls.call("DownloadManager$Query")
	if q == null:
		return {}
	q.setFilterById(PackedInt64Array([id]))
	var cursor = manager.query(q)
	if cursor == null:
		return {}
	var result := {}
	if cursor.moveToFirst() and int(cursor.getLong(cursor.getColumnIndexOrThrow("_id"))) == id:
		result = {"status": int(cursor.getInt(cursor.getColumnIndexOrThrow("status"))),
			"bytes":int(cursor.getLong(cursor.getColumnIndexOrThrow("bytes_so_far"))),
			"total":int(cursor.getLong(cursor.getColumnIndexOrThrow("total_size")))}
	cursor.close()
	return result

func remove(id: int) -> void:
	if id > 0 and manager != null:
		manager.remove(PackedInt64Array([id]))
