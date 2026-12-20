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

	# Controles táctiles: multitáctil, joystick flotante y deslizar entre botones
	Controls.touch_force = true
	Game.mode = "npc"
	var tfight = load("res://scripts/fight_screen.gd").new()
	add_child(tfight)
	await get_tree().process_frame
	var tcs := []
	for n in tfight.layer.get_children():
		if n is TouchControls:
			tcs.append(n)
	print("overlay táctil creado: ", tcs.size())
	if tcs.size() != 1:
		fails += 1
	else:
		var tc: TouchControls = tcs[0]
		var down := func(i: int, pos: Vector2, pr: bool):
			var ev := InputEventScreenTouch.new()
			ev.index = i
			ev.position = pos
			ev.pressed = pr
			tc._input(ev)
		var drag := func(i: int, pos: Vector2):
			var ev := InputEventScreenDrag.new()
			ev.index = i
			ev.position = pos
			tc._input(ev)
		down.call(0, Vector2(880, 625), true)                  # A1
		down.call(1, Vector2(1180, 500), true)                 # ULTI a la vez
		var ok := Input.is_action_pressed("p1_a1") and Input.is_action_pressed("p1_ulti")
		down.call(0, Vector2(880, 625), false)
		ok = ok and not Input.is_action_pressed("p1_a1") and Input.is_action_pressed("p1_ulti")
		down.call(1, Vector2(1180, 500), false)
		down.call(2, Vector2(200, 500), true)                  # joystick flotante
		drag.call(2, Vector2(280, 500))
		ok = ok and Input.is_action_pressed("p1_right") and not Input.is_action_pressed("p1_left")
		drag.call(2, Vector2(120, 500))
		ok = ok and Input.is_action_pressed("p1_left") and not Input.is_action_pressed("p1_right")
		drag.call(2, Vector2(120, 400))                        # deslizar arriba = salto
		ok = ok and Input.is_action_pressed("p1_jump")
		down.call(2, Vector2(120, 400), false)
		ok = ok and not Input.is_action_pressed("p1_left") and not Input.is_action_pressed("p1_jump")
		down.call(3, Vector2(1000, 625), true)                 # A2 y deslizar a A3
		drag.call(3, Vector2(1120, 625))
		ok = ok and not Input.is_action_pressed("p1_a2") and Input.is_action_pressed("p1_a3")
		down.call(3, Vector2(1120, 625), false)
		ok = ok and not Input.is_action_pressed("p1_a3")
		print("táctil multitáctil/joystick: ", ok)
		if not ok:
			fails += 1
	tfight.queue_free()
	await get_tree().process_frame
	Controls.touch_force = false

	for s in ["menu", "select", "controls", "mods"]:
		Game.mode = "npc"
		var scr = load("res://scripts/%s_screen.gd" % s).new()
		add_child(scr)
		for k in range(3):
			await get_tree().process_frame
		scr.queue_free()
		await get_tree().process_frame
		print("pantalla ", s, " ok")

	# Eliminar un personaje importado (los integrados no se pueden borrar)
	var removed_builtin := CharDB.remove_user("arcano")
	var removed_user := CharDB.remove_user("sombra")
	print("eliminar integrado: ", removed_builtin, " · eliminar importado: ", removed_user, " · quedan: ", CharDB.ids())
	if removed_builtin or not removed_user or CharDB.ids().has("sombra") or CharDB.ids().size() != 2:
		fails += 1

	# Cancelar en Controles debe descartar los cambios
	var cs = load("res://scripts/controls_screen.gd").new()
	add_child(cs)
	await get_tree().process_frame
	var before: int = Controls.bindings[1].a1.key
	Controls.bindings[1].a1.key = KEY_Q
	Controls.touch_scale = 0.8
	cs._cancel()
	var cancel_ok: bool = Controls.bindings[1].a1.key == before and is_equal_approx(Controls.touch_scale, 1.0)
	print("cancelar controles restaura: ", cancel_ok)
	if not cancel_ok:
		fails += 1
	await get_tree().process_frame

	print("SMOKE OK" if fails == 0 else "SMOKE FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
