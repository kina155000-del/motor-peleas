extends Node
var failures := 0

func check(label: String, ok: bool) -> void:
	print("  %s: %s" % [label, ok])
	if not ok:
		failures += 1

func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	z.open(path)
	for n in files:
		z.start_file(n)
		z.write_file(files[n])
		z.close_file()
	z.close()

func _ready() -> void:
	MapPacks.remove("mapa/ciudad_aurora")
	var sample := "res://samples/mapa_ejemplo.cha"
	check("se reconoce como mapa", MapPacks.is_map(sample))
	var preview := CharDB.inspect_cha(sample)
	check("vista previa sin instalar", preview.ok and preview.character.id == "mapa/ciudad_aurora" and not StageDB.ids().has("mapa/ciudad_aurora"))
	var result := CharDB.import_cha(sample, false)
	check("se instala sin pedir permisos", result.ok and StageDB.ids().has("mapa/ciudad_aurora"))
	var stage := StageDB.get_stage("mapa/ciudad_aurora")
	var texture := MapPacks.background_texture(stage)
	check("trae fondo y plataformas", texture != null and texture.get_width() == 1280 and stage.platforms.size() == 2)
	check("no cuenta como personaje", not CharDB.ids().has("ciudad_aurora"))
	var json := '{"id":"roto","name":"Roto","background":"no.png"}'.to_utf8_buffer()
	_zip("user://roto.cha", {"carpeta/stage.json": json})
	check("fondo ausente se rechaza", not CharDB.import_cha("user://roto.cha").ok and not StageDB.ids().has("mapa/roto"))
	_zip("user://simple.cha", {"carpeta/stage.json": '{"id":"simple","name":"Simple"}'.to_utf8_buffer()})
	check("un mapa sin imagen y en carpeta vale", CharDB.import_cha("user://simple.cha").ok)
	Game.stage_id = "mapa/ciudad_aurora"
	Game.mode = "versus"
	Game.show_vs_intro = false
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	for i in 60:
		await get_tree().process_frame
	check("se puede pelear en él", str(fight.stage.id) == "mapa/ciudad_aurora")
	get_tree().paused = false
	fight.queue_free()
	await get_tree().process_frame
	var mods = load("res://scripts/mods_screen.gd").new()
	add_child(mods)
	await get_tree().process_frame
	check("aparece en el gestor", mods._map_ids().size() == 2)
	mods.queue_free()
	check("se puede eliminar", MapPacks.remove("mapa/ciudad_aurora") and MapPacks.remove("mapa/simple") and not StageDB.ids().has("mapa/ciudad_aurora"))
	print("MAPS %s" % ("OK" if failures == 0 else "FALLOS %d" % failures))
	get_tree().quit(1 if failures > 0 else 0)
