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
	if ids.size() < 4:
		fails += 1

	var combos := [["arcano", "filo"], ["filo", "sombra"], ["sombra", "arcano"], ["arcano", "arcano"], ["ingeniero", "filo"], ["arcano", "ingeniero"], ["ingeniero", "ingeniero"]]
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
		var ents_seen := 0
		for i in range(4000):
			var in1 := b1.think(fight.f1, fight.f2)
			var in2 := b2.think(fight.f2, fight.f1)
			fight.f1.record_input(in1)
			fight.f2.record_input(in2)
			fight._fight_tick(in1, in2)
			ticks += 1
			ents_seen = maxi(ents_seen, fight.entities.size())
			if fight.f1.combo_t > 0 or fight.f2.combo_t > 0:
				hits_seen += 1
			if fight.phase != "fight":
				break
		print("combate %s vs %s: ticks=%d hp1=%d hp2=%d frames_con_combo=%d fase=%s" % [c[0], c[1], ticks, int(fight.f1.health), int(fight.f2.health), hits_seen, fight.phase])
		if hits_seen == 0:
			fails += 1
		if (c[0] == "ingeniero" or c[1] == "ingeniero") and ents_seen == 0:
			print("  el Ingeniero no creó ninguna entidad")
			fails += 1
		for k in range(3):
			await get_tree().process_frame
		fight.queue_free()
		await get_tree().process_frame

	fails += await _entity_tests()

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


# ================================================================ entidades dinámicas

func _atk(d: Dictionary) -> Dictionary:
	var errors: Array = []
	var a: Dictionary = CharDB._norm_attack(d, "ataque_1", errors)
	if errors.size() > 0:
		print("  ataque de prueba inválido: ", errors)
	return a


func _new_fight():
	Game.mode = "versus"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	return fight


func _run(fight, n: int, in1: Dictionary, in2: Dictionary) -> void:
	for i in range(n):
		fight._fight_tick(in1, in2)


func _entity_tests() -> int:
	var fails := 0
	var base := {"kind": "spawn", "startup": 5, "active": 2, "recovery": 10, "damage": [{"type": "physical", "amount": 40}],
		"knockback": {"x": 2, "y": -2}, "hitstun": 10}

	# --- Validador
	var errs: Array = []
	var bad := base.duplicate(true)
	bad["spawn"] = {"entity": "volcan"}
	CharDB._norm_attack(bad, "ataque_1", errs)
	var rejects_entity := errs.size() > 0
	errs = []
	var heavy := base.duplicate(true)
	heavy["damage"] = [{"type": "fire", "amount": 300}]
	heavy["spawn"] = {"entity": "zone"}
	CharDB._norm_attack(heavy, "ataque_1", errs)
	var rejects_heavy := errs.size() > 0
	errs = []
	var wall := base.duplicate(true)
	wall["damage"] = []
	wall["spawn"] = {"entity": "barrier"}
	CharDB._norm_attack(wall, "ataque_1", errs)
	var wall_ok := errs.size() == 0
	print("validador spawn: entidad desconocida rechazada=", rejects_entity, " daño excesivo rechazado=", rejects_heavy, " muro sin daño ok=", wall_ok)
	if not (rejects_entity and rejects_heavy and wall_ok):
		fails += 1

	# --- Muro: bloquea al rival y absorbe proyectiles
	var fight = _new_fight()
	var barrier := base.duplicate(true)
	barrier["id"] = "muro"
	barrier["damage"] = []
	barrier["spawn"] = {"entity": "barrier", "x": 200, "w": 40, "h": 130, "hp": 150, "duration": 600}
	fight.spawn_entity(fight.f1, _atk(barrier))
	_run(fight, 220, {}, {"move": -1.0})
	var passed: bool = fight.f2.pos.x < fight.f1.pos.x + 200.0
	var shot := {"id": "bala", "kind": "projectile", "startup": 5, "active": 2, "recovery": 10,
		"damage": [{"type": "physical", "amount": 30}], "projectile": {"speed": 12, "lifetime": 90, "w": 20, "h": 20}}
	var hp_before: float = fight.entities[0].hp
	var f1_hp: float = fight.f1.health
	fight.f2.facing = -1
	fight.spawn_projectile(fight.f2, _atk(shot))
	_run(fight, 40, {}, {})
	var absorbed: bool = fight.entities.size() == 0 or fight.entities[0].hp < hp_before
	print("muro: rival atravesó=", passed, " proyectil absorbido=", absorbed, " dueño intacto=", fight.f1.health == f1_hp)
	if passed or not absorbed or fight.f1.health != f1_hp:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Trampa: se arma, golpea una vez y desaparece
	fight = _new_fight()
	var trap := base.duplicate(true)
	trap["id"] = "mina"
	trap["spawn"] = {"entity": "trap", "x": 420, "w": 80, "h": 16, "arm": 10, "duration": 600}
	fight.spawn_entity(fight.f1, _atk(trap))
	_run(fight, 60, {}, {})
	var trap_ok: bool = fight.f2.health < fight.f2.max_health and fight.entities.size() == 0
	print("trampa: daño=", fight.f2.max_health - fight.f2.health, " consumida=", fight.entities.size() == 0)
	if not trap_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Zona: golpea repetidamente y caduca
	fight = _new_fight()
	var zone := base.duplicate(true)
	zone["id"] = "charco"
	zone["spawn"] = {"entity": "zone", "x": 420, "w": 160, "h": 100, "interval": 20, "arm": 0, "duration": 120}
	fight.spawn_entity(fight.f1, _atk(zone))
	_run(fight, 100, {}, {})
	var dmg_zone: float = fight.f2.max_health - fight.f2.health
	_run(fight, 300, {}, {})      # el hitstop congela entidades unos frames: margen de sobra
	var zone_ok: bool = dmg_zone >= 80.0 and fight.entities.size() == 0
	print("zona: daño en 100 ticks=", dmg_zone, " caducó=", fight.entities.size() == 0)
	if not zone_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Torreta: dispara al rival dentro de su alcance
	fight = _new_fight()
	var turret := base.duplicate(true)
	turret["id"] = "torre"
	turret["damage"] = [{"type": "pierce", "amount": 25}]
	turret["spawn"] = {"entity": "turret", "x": 80, "w": 46, "h": 70, "hp": 100, "interval": 30, "arm": 5, "range": 700, "duration": 400,
		"projectile": {"speed": 10, "lifetime": 80, "w": 20, "h": 10}}
	fight.spawn_entity(fight.f1, _atk(turret))
	var shots_seen := false
	for i in range(220):
		fight._fight_tick({}, {})
		if fight.projectiles.size() > 0:
			shots_seen = true
	print("torreta: disparó=", shots_seen, " daño=", fight.f2.max_health - fight.f2.health)
	if not shots_seen or fight.f2.health >= fight.f2.max_health:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Invocación: camina hacia el rival y lo golpea
	fight = _new_fight()
	var minion := base.duplicate(true)
	minion["id"] = "dron"
	minion["spawn"] = {"entity": "summon", "x": 80, "w": 44, "h": 60, "hp": 100, "speed": 5, "interval": 25, "duration": 400}
	fight.spawn_entity(fight.f1, _atk(minion))
	var x0: float = fight.entities[0].pos.x
	_run(fight, 200, {}, {})
	var moved: bool = fight.entities.size() == 0 or fight.entities[0].pos.x > x0 + 100.0
	print("invocación: avanzó=", moved, " daño=", fight.f2.max_health - fight.f2.health)
	if not moved or fight.f2.health >= fight.f2.max_health:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Dibujo: las cinco entidades presentes durante varios frames reales
	fight = _new_fight()
	for kind in CharDB.ENTITY_TYPES:
		var d := base.duplicate(true)
		d["id"] = "draw_" + kind
		d["damage"] = [{"type": "physical", "amount": 20}]
		d["spawn"] = {"entity": kind, "x": 60 + 70 * CharDB.ENTITY_TYPES.find(kind), "w": 50, "h": 60, "duration": 300,
			"projectile": {"speed": 8, "lifetime": 60, "w": 14, "h": 8}}
		fight.spawn_entity(fight.f1, _atk(d))
	fight.debug = true
	for k in range(4):
		await get_tree().process_frame
	print("dibujo de entidades: ", fight.entities.size(), " entidades dibujadas sin errores")
	fight.queue_free()
	await get_tree().process_frame

	# --- Límites: max_alive por habilidad y tope global
	fight = _new_fight()
	var capped := base.duplicate(true)
	capped["id"] = "unica"
	capped["spawn"] = {"entity": "zone", "x": 100, "max_alive": 1, "duration": 600}
	var capped_atk := _atk(capped)
	for i in range(5):
		fight.spawn_entity(fight.f1, capped_atk)
	var one_only: bool = fight.alive_count(fight.f1, "unica") == 1
	for i in range(40):
		var spam := capped.duplicate(true)
		spam["id"] = "spam%d" % i
		spam["spawn"] = {"entity": "zone", "x": 100 + i, "max_alive": 4, "duration": 600}
		fight.spawn_entity(fight.f1 if i % 2 == 0 else fight.f2, _atk(spam))
	var capped_ok: bool = fight.entities.size() <= fight.MAX_ENTITIES
	print("límites: max_alive respetado=", one_only, " tope global respetado=", capped_ok, " (", fight.entities.size(), ")")
	if not one_only or not capped_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame
	return fails
