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
	overlay = Control.new()
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.theme = Game.ui_theme
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 200
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.custom_minimum_size = Vector2(minf(760.0, host.get_viewport().get_visible_rect().size.x - 48.0), 0)
	mc.add_child(vb)
	vb.add_child(UI.make_label("Este mod pide permisos", 36, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UI.make_label("%s  ·  %s  ·  v%s" % [ch.name, ch.author, ch.version], 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	for p in perms:
		var l := UI.make_label("• " + str(CharDB.PERMISSIONS.get(p, p)), 22, Color("#c9d0ea"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(l)
	if warnings.size() > 0:
		vb.add_child(UI.make_label("Aviso: " + str(warnings[0]), 18, Color("#8a93b8")))
	vb.add_child(UI.make_label("Los scripts corren en un sandbox con límites; si abusan se desactivan solos.", 18, Color("#8a93b8")))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	var no := UI.make_button("Cancelar", func(): _finish({"cancel": true}), Vector2(260, 64))
	hb.add_child(no)
	var yes := UI.make_button("Permitir e instalar", func(): _finish(CharDB.import_cha(_path, true)), Vector2(300, 64))
	hb.add_child(yes)
	host.add_child(overlay)
	no.grab_focus()
