extends Node
var checks := 0
var fails := 0
func check(label: String, ok: bool) -> void:
	checks += 1
	print(label, ": ", ok)
	if not ok:
		fails += 1
func text_has(rep: Array, phrase: String, level: String = "") -> bool:
	return rep.any(func(row): return (level == "" or row.level == level) and phrase in row.text)
func _json(z: ZIPPacker, path: String, val: Dictionary) -> void:
	z.start_file(path)
	z.write_file(JSON.stringify(val).to_utf8_buffer())
	z.close_file()
func _fixture() -> String:
	var path := "user://phase_diagnostics_fixture.CHA"
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return ""
	var image := Image.create(20, 30, false, Image.FORMAT_RGBA8)
	image.fill(Color("#aaff55"))
	z.start_file("art.png"); z.write_file(image.save_png_to_buffer()); z.close_file()
	var atk := {"kind":"melee","id":"melee","name":"Melee","damage":[{"type":"physical","amount":40}],"hitbox":{"x":0,"y":-30,"w":20,"h":30},"cooldown":9}
	var projectile := atk.duplicate(true)
	projectile.kind = "projectile"
	projectile.id = "projectile"
	projectile["projectile"] = {"speed":12}
	var random := atk.duplicate(true)
	random["random_phase"] = ["alien"]
	random.cost = 100
	_json(z,"attack.json",atk)
	_json(z,"projectile.json",projectile)
	_json(z,"ulti.json",random)
	_json(z,"guard.json",{"meter":100,"regen":0.4,"mitigation":0.6})
	var anims := {}
	var attacks := {}
	for key in ["idle","walk","air","hit","guard","ko"]:
		anims[key] = "art.png"
	for key in CharDB.ATTACK_SLOTS:
		attacks[key] = "art.png"
	var slots := {"ataque_1":"attack.json","ataque_2":"projectile.json","ataque_3":"attack.json","ulti":"ulti.json","escudo":"guard.json"}
	var skin_base := {"id":"default","portrait":"art.png","sprites":anims,"attacks":attacks,"projectiles":{"ataque_2":"art.png"}}
	var skin_alien := {"id":"alien","portrait":"art.png","sprites":anims,"attacks":attacks}
	var c := {"name":"Phase Diagnostic","visual_mode":"assets","portrait":"art.png","stats":{"health":1000,"width":50,"height":150,"energy_max":100},"slots":slots,"sounds":{"intro":[],"win":[],"ko":[]},"skins":[skin_base,skin_alien],"phases":[{"id":"alien","name":"Alien","skin_id":"alien","duration":1800,"slots":{"ataque_2":"attack.json","ulti":"attack.json"},"sounds":{"ulti":[]}}]}
	_json(z,"character.json",c)
	_json(z,"manifest.json",{"id":"phase_diagnostics_fixture","name":"Phase Diagnostic","version":"1.0.0","author":"Fixture","api_version":1,"permissions":["phase","visual","time"]})
	z.close()
	return path
func _labels(node: Node) -> String:
	var text := ""
	if node is Label:
		text += node.text + "\n"
	for child in node.get_children():
		text += _labels(child)
	return text
func _ready() -> void:
	var r := CharDB.import_cha(_fixture())
	check("actual CHA imported",r.ok)
	if not r.ok:
		print(r); get_tree().quit(1);return
	var id: String = r.character.id
	var rep := CharDB.diagnose(id)
	check("complete report covers base and phase",text_has(rep,"base y 1 fases") and not text_has(rep,"", "error") and not text_has(rep,"","warn"))
	check("phase uses own melee instead of base projectile",not text_has(rep,"dispara proyectiles sin sprite"))
	check("explicit alien skin uses its phase slots",not text_has(CharDB.diagnose(id,"alien"),"dispara proyectiles sin sprite"))
	check("optional permission is not framed as unsupported",text_has(rep,"Permisos opcionales") and text_has(rep,"time") and not text_has(rep,"time","error"))
	check("empty audio slots actually recognized",text_has(rep,"4 ranuras de audio editables") and CharDB.get_sounds(id).is_empty())
	var ch: Dictionary = CharDB.get_character(id)
	var before: Dictionary = ch.phases.alien.slots.ulti.duplicate(true)
	ch.phases.alien.slots.ulti.cost = 200.0
	check("unreachable phase ultimate remains an error",text_has(CharDB.diagnose(id),"Fase Alien · ulti cuesta 200","error"))
	ch.phases.alien.slots.ulti = before
	ch.phases.alien.slots.ataque_2 = ch.slots.ataque_2.duplicate(true)
	check("genuine missing alien projectile sprite is still reported",text_has(CharDB.diagnose(id),"Fase Alien · ataque_2 dispara proyectiles sin sprite"))
	ch.phases.alien.slots.ataque_2 = ch.slots.ataque_1.duplicate(true)
	ch.phases.alien.slots.ulti["rewind"] = 1.0
	check("phase missing heal permission reported",text_has(CharDB.diagnose(id),"sin declarar ese permiso","error") and text_has(CharDB.diagnose(id),"'heal'","error"))
	ch.phases.alien.slots.ulti.erase("rewind")
	var screen = load("res://scripts/mods_screen.gd").new()
	add_child(screen)
	# The modal now performs real visual checks incrementally after painting
	# its loading screen. Wait for that coroutine to finish, not an arbitrary
	# number of render frames, before asserting the original report content.
	await screen._show_diag(ch)
	var labels := _labels(screen)
	check("actual diagnostic GUI presents compatibility, optional slots", "Compatible con el motor" in labels and "4 ranuras de audio editables" in labels and "Permisos opcionales" in labels)
	screen._close_diagnostic()
	screen.queue_free()
	await get_tree().process_frame
	print("PHASE_DIAGNOSTICS: ", checks-fails, "/", checks)
	get_tree().quit(0 if fails == 0 else 1)
