class_name ModImport
extends RefCounted
## Importación de paquetes .CHA: selector de archivos, vista previa y confirmación de permisos.

const PERM_TEXT := {
	"spawn": "Crear entidades (torretas, trampas, clones, invocaciones…)",
	"damage": "Hacer daño directo mediante scripts",
	"heal": "Curar o dar energía mediante scripts",
	"status": "Aplicar estados (veneno, lentitud, bonificaciones…)",
	"movement": "Mover personajes (empujar, teletransportar)",
}

var host: Node
var done: Callable        # done(result: Dictionary)  result = {ok, character, error} o {cancel:true}
var overlay: Control = null
var _prev_paused := false


## Valida el paquete; si declara permisos pide confirmación antes de instalar.
static func begin(host_node: Node, path: String, done_cb: Callable) -> void:
	var mi := ModImport.new()
	mi.host = host_node
	mi.done = done_cb
	mi._run(path)


var _path := ""


func _run(path: String) -> void:
	_path = path
	var r: Dictionary = CharDB.import_cha(path, false)
	if r.get("needs_permissions", false):
		_show_confirm(r.character, r.character.permissions, r.get("warnings", []))
		return
	done.call(r)


func _finish(res: Dictionary) -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	host.get_tree().paused = _prev_paused
	done.call(res)


func _show_confirm(ch: Dictionary, perms: Array, warnings: Array) -> void:
	_prev_paused = host.get_tree().paused
	var dialog := PermissionPrompt.new()
	var warning := "" if warnings.is_empty() else "Aviso: " + str(warnings[0])
	dialog.configure("Este mod pide permisos", "%s · %s · v%s" % [ch.name, ch.author, ch.version],
		perms, warning, "Cancelar", "Permitir e instalar")
	overlay = dialog
	dialog.canceled.connect(func(): _finish({"cancel": true}))
	dialog.confirmed.connect(func(): _finish(CharDB.import_cha(_path, true, true, ch.id, perms, ch.version)))
	host.add_child(dialog)
