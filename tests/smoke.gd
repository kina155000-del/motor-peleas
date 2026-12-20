extends Node
## Prueba de humo automática (se ejecuta en CI): importa el .CHA de ejemplo,
## simula combates completos NPC vs NPC y construye todas las pantallas.

func _ready() -> void:
	var fails := 0

	var r := CharDB.import_cha("res://samples/sombra.cha")
	print("import sombra: ", r.ok, " ", r.error)
	if not r.ok:
		fails += 1

	# Un paquete con ruta peligrosa debe rechazarse
	var bad := CharDB._safe_path("../fuera.json")
	print("ruta peligrosa permitida: ", bad)
	if bad:
		fails += 1

	var ids := CharDB.ids()
	print("personajes: ", ids)
	if ids.size() < 3:
		fails += 1

	var combos := [["arcano", "filo"], ["filo", "sombra"], ["sombra", "arcano"], ["arcano", "arcano"]]
	for c in combos:
		Game.mode = "versus"
		Game.p1_id = c[0]
		Game.p2_id = c[1]
		var fight = load("res://scripts/fight_screen.gd").new()
		add_child(fight)
		fight.phase = "fight"
		var b1 := NpcBrain.new(11)
		var b2 := NpcBrain.new(22)
		var ticks := 0
		var hits_seen := 0
		for i in range(4000):
			var in1 := b1.think(fight.f1, fight.f2)
			var in2 := b2.think(fight.f2, fight.f1)
			fight.f1.record_input(in1)
			fight.f2.record_input(in2)
			fight._fight_tick(in1, in2)
			ticks += 1
			if fight.f1.combo_t > 0 or fight.f2.combo_t > 0:
				hits_seen += 1
			if fight.phase != "fight":
				break
		print("combate %s vs %s: ticks=%d hp1=%d hp2=%d frames_con_combo=%d fase=%s" % [c[0], c[1], ticks, int(fight.f1.health), int(fight.f2.health), hits_seen, fight.phase])
		if hits_seen == 0:
			fails += 1
		for k in range(3):
			await get_tree().process_frame
		fight.queue_free()
		await get_tree().process_frame

	for s in ["menu", "select", "controls"]:
		Game.mode = "npc"
		var scr = load("res://scripts/%s_screen.gd" % s).new()
		add_child(scr)
		for k in range(3):
			await get_tree().process_frame
		scr.queue_free()
		await get_tree().process_frame
		print("pantalla ", s, " ok")

	print("SMOKE OK" if fails == 0 else "SMOKE FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
