class_name NpcBrain
extends RefCounted
## IA sencilla del NPC. Produce el mismo diccionario de entrada que un jugador.

var rng := RandomNumberGenerator.new()
var plan := "approach"
var plan_t := 0
var guard_t := 0
var jump_cd := 0


func _init(seed_value: int = 1337) -> void:
	rng.seed = seed_value


func think(me: Fighter, foe: Fighter) -> Dictionary:
	var inp := {"move": 0.0, "jump": false, "a1": false, "a2": false, "a3": false, "ulti": false, "shield": false}
	if me.state == Fighter.S.KO or me.state == Fighter.S.HIT:
		plan_t = 0
		guard_t = 0
		return inp
	var dx := foe.pos.x - me.pos.x
	var dist := absf(dx)
	var dir := 1.0 if dx >= 0.0 else -1.0

	if guard_t > 0:
		guard_t -= 1
		inp.shield = true
		return inp
	if foe.state == Fighter.S.ATTACK and dist < 260.0 and me.grounded() and rng.randf() < 0.035:
		guard_t = rng.randi_range(14, 34)
		inp.shield = true
		return inp

	jump_cd = maxi(0, jump_cd - 1)
	plan_t -= 1
	if plan_t <= 0:
		_choose(me, dist)

	match plan:
		"approach":
			inp.move = dir
		"retreat":
			inp.move = -dir
		"pressure":
			inp.move = dir * 0.35
		"jump":
			inp.jump = true
			inp.move = dir
			jump_cd = 90
			plan = "approach"
		"wait":
			pass
		_:
			if plan.begins_with("atk:"):
				var slot := plan.substr(4)
				inp[Fighter.SLOT_ACT[slot]] = true
				plan = "approach"
				plan_t = rng.randi_range(6, 14)
	return inp


func _choose(me: Fighter, dist: float) -> void:
	plan_t = rng.randi_range(8, 28)
	var ready: Array = []
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		if not me.can_use(slot):
			continue
		var a = me.data.slots[slot]
		if a.kind == "projectile":
			if dist > 220.0:
				ready.append(slot)
		elif a.kind == "spawn":
			if dist > 90.0 and dist < 700.0 and me.fight != null and me.fight.alive_count(me, a.id) < a.spawn.max_alive:
				ready.append(slot)
		elif dist <= me.reach(slot) + 25.0:
			ready.append(slot)
	if ready.size() > 0 and rng.randf() < 0.65:
		var pick: String = ready[rng.randi() % ready.size()]
		if ready.has("ulti") and rng.randf() < 0.7:
			pick = "ulti"
		plan = "atk:" + pick
		return
	if dist > 300.0:
		plan = "approach"
	elif dist > 140.0:
		if rng.randf() < 0.6:
			plan = "approach"
		elif jump_cd == 0:
			plan = "jump"
		else:
			plan = "wait"
	else:
		plan = "retreat" if rng.randf() < 0.3 else "pressure"
