class_name BrowserFiles
extends RefCounted
## Browser-only local upload/download bridge. Nothing is transmitted to any
## service. Selected files are staged in WebAssembly's temporary file system
## and then passed through the normal .CHA/IA validators.
const TEMP_ROOT := "/tmp/fightclash-browser-files"
const MAX_SINGLE := 128 * 1024 * 1024
const MAX_BATCH := 256 * 1024 * 1024
const MAX_FILES := 1024
static var _active: BrowserFiles
var _js_callback: JavaScriptObject
var _parent: WeakRef
var _done: Callable
var _mode := "multiple"
var _paths := PackedStringArray()
var _issues := PackedStringArray()
var _directory := ""
var _total := 0
var _limit := MAX_SINGLE
var _count := 0
var _finished := false

## Keep the JavaScript callback alive across asynchronous browser File reads.
## Only the current selection owns it; cancellation closes the picker.
static func pick(parent: Node, callback: Callable, mode: String, accept: String, per_file: int = MAX_SINGLE) -> void:
	if not OS.has_feature("web") or not is_instance_valid(parent):
		return
	if _active != null and not _active._finished:
		UI._notify(parent, "Ya hay un selector de archivos abierto.")
		return
	_active = BrowserFiles.new()
	_active._parent = weakref(parent)
	_active._done = callback
	_active._mode = mode
	_active._limit = mini(MAX_SINGLE, per_file)
	_active._clear_temp()
	_active._directory = TEMP_ROOT
	if DirAccess.make_dir_recursive_absolute(TEMP_ROOT) != OK:
		_active._finished = true
		UI._notify(parent, "No se pudo preparar el almacenamiento temporal del navegador.")
		return
	# Fixed script, no interpolated path/filename or external scripts. The
	# FileList and ArrayBuffers stay in this page; the game owns the validation.
	JavaScriptBridge.eval("""
window.fightClashChooseFiles = function(callback, multiple, folder, accept, limit, batchLimit, countLimit) {
  const input = document.createElement("input");
  input.type = "file";
  input.multiple = multiple || folder;
  if (folder) input.setAttribute("webkitdirectory", "");
  if (accept && !folder) input.accept = accept;
  // Godot may defer a press to the next animation frame, after the
  // browser's transient user activation has elapsed. A real HTML button
  // provides a fresh trusted click on Chrome, Firefox and mobile browsers.
  const overlay = document.createElement("div");
  overlay.id = "fight-clash-file-dialog";
  overlay.setAttribute("role", "dialog");
  overlay.setAttribute("aria-modal", "true");
  overlay.style.cssText = "position:fixed;inset:0;z-index:2147483647;display:flex;align-items:center;justify-content:center;background:#080d19cc;color:#f2f0fa;font:18px system-ui,sans-serif;";
  const box = document.createElement("div");
  box.style.cssText = "width:min(90vw,500px);padding:28px;border:1px solid #42617e;border-radius:16px;background:#121d31;box-shadow:0 10px 50px #0008;text-align:center;";
  const heading = document.createElement("h2");
  heading.textContent = folder ? "Elegir carpeta" : "Elegir archivos";
  const detail = document.createElement("p");
  detail.textContent = "Selecciona archivos locales. No se subirán a Internet.";
  const button = document.createElement("button");
  button.textContent = folder ? "Seleccionar carpeta" : "Seleccionar archivos";
  button.id = "fight-clash-file-select";
  const cancel = document.createElement("button");
  cancel.textContent = "Cancelar";
  cancel.id = "fight-clash-file-cancel";
  for (const b of [button, cancel]) b.style.cssText = "margin:8px;padding:13px 19px;border:1px solid #526582;border-radius:10px;background:#23314a;color:white;font:inherit;cursor:pointer;";
  input.style.cssText = "position:absolute;left:-5000px;";
  box.append(heading, detail, input, button, cancel);
  overlay.appendChild(box);
  document.body.appendChild(overlay);
  let done = false, reading = false;
  const finish = () => {
    if (done) return;
    done = true;
    overlay.remove();
    const canvas = document.querySelector("canvas");
    if (canvas) canvas.focus();
    callback("done");
  };
  cancel.addEventListener("click", finish);
  overlay.addEventListener("keydown", e => { if (e.key === "Escape") { e.preventDefault(); finish(); } });
  input.addEventListener("cancel", finish, {once:true});
  button.addEventListener("click", () => {
    try { input.click(); }
    catch(e) { callback("skip", "Selector", "el navegador lo bloqueó"); finish(); }
  });
  button.focus();
  input.addEventListener("change", async () => {
    reading = true;
    button.disabled = true;
    cancel.disabled = true;
    detail.textContent = "Leyendo archivos…";
    let bytes = 0, count = 0;
    for (const file of input.files) {
      const name = folder ? (file.webkitRelativePath || file.name) : file.name;
      if (folder && !/[.](cha|zip)$/i.test(name)) continue;
      if (++count > countLimit) { callback("skip", "Carpeta", "demasiados archivos"); break; }
      if (!file.size || file.size > limit || bytes + file.size > batchLimit) {
        callback("skip", name, "tamaño no compatible con el navegador");
        continue;
      }
      bytes += file.size;
      try { callback("file", name, await file.arrayBuffer()); }
      catch (e) { callback("skip", name, "no se pudo leer"); }
    }
    finish();
  }, {once:true});
};
""", true)
	_active._js_callback = JavaScriptBridge.create_callback(_active._on_result)
	var window := JavaScriptBridge.get_interface("window")
	window.fightClashChooseFiles(_active._js_callback, mode == "multiple", mode == "folder", accept, _active._limit, MAX_BATCH, MAX_FILES)


## Erase only temporary upload staging, never installed user packages. This
## directory lives in the WebAssembly memory filesystem (not user://).
func _clear_temp() -> void:
	if DirAccess.dir_exists_absolute(TEMP_ROOT):
		_remove_dir(TEMP_ROOT)


func _remove_dir(path: String) -> void:
	for name in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(name))
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


## Never trust a browser-supplied filename as an absolute/path traversal.
## Each entry has its own numbered child directory; duplicate basenames
## remain separate, and the regular folder scanner still recurses.
func _stage_file(name: String, bytes: PackedByteArray) -> void:
	_count += 1
	if _count > MAX_FILES or bytes.is_empty() or bytes.size() > _limit or _total + bytes.size() > MAX_BATCH:
		_issues.append("%s: tamaño no compatible" % name.get_file())
		return
	var clean := name.replace("\\", "/").get_file().validate_filename()
	if clean.is_empty() or clean in [".", ".."]:
		clean = "archivo"
	var folder := _directory.path_join("%04d" % _count)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_issues.append("%s: no se pudo preparar el archivo" % clean)
		return
	var path := folder.path_join(clean)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		_issues.append("%s: no se pudo copiar el archivo" % clean)
		return
	out.store_buffer(bytes)
	out.close()
	_total += bytes.size()
	_paths.append(path)


func _on_result(args: Array) -> void:
	if _finished or args.is_empty():
		return
	var event := str(args[0])
	if event == "file" and args.size() == 3 and args[2] is JavaScriptObject:
		if JavaScriptBridge.is_js_buffer(args[2]):
			_stage_file(str(args[1]), JavaScriptBridge.js_buffer_to_packed_byte_array(args[2]))
	elif event == "skip" and args.size() >= 3:
		_issues.append("%s: %s" % [str(args[1]).replace("\\", "/").get_file(), str(args[2])])
	elif event == "done":
		_finished = true
		_finish.call_deferred()


func _finish() -> void:
	var parent = _parent.get_ref()
	if not is_instance_valid(parent) or not _done.is_valid():
		return
	if _paths.is_empty():
		if not _issues.is_empty():
			UI._notify(parent, "No se pudo abrir ningún archivo.\n" + "\n".join(_issues.slice(0, 8)))
		elif _mode == "folder":
			UI._notify(parent, "No se encontraron paquetes .CHA / ZIP en la carpeta seleccionada.")
		return
	if not _issues.is_empty():
		# One dialog, then continue with the accepted files. No overlap with
		# the usual permissions or import confirmation dialog.
		var dialog := AcceptDialog.new()
		dialog.title = "Archivos omitidos"
		dialog.dialog_text = "\n".join(_issues.slice(0, 8)) + ("\n…" if _issues.size() > 8 else "")
		dialog.confirmed.connect(func(): dialog.queue_free(); _forward.call_deferred())
		dialog.canceled.connect(func(): dialog.queue_free(); _forward.call_deferred())
		parent.add_child(dialog)
		dialog.popup_centered(Vector2i(620, 240))
	else:
		_forward()


func _forward() -> void:
	if not _done.is_valid():
		return
	if _mode == "folder":
		_done.call_deferred(_directory)
	elif _mode == "single":
		_done.call_deferred(_paths[0])
	else:
		_done.call_deferred(_paths)
