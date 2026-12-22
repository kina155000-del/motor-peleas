class_name NpcBrain
extends RefCounted
## IA táctica adaptable: evalúa el kit real del luchador y ajusta su respuesta al rival.

var rng := RandomNumberGenerator.new()
var plan := "approach"
var plan_t := 0
var guard_t := 0
var jump_cd := 0
var recent_attack := ""
var last_foe_state := Fighter.S.IDLE
var threat_memory := 0.0


func _init(seed_value: int = 1337) -> void:
	rng.seed = seed_value


func think(me: Fighter, foe: Fighter) -> Dictionary:
	var inp := {"move": 0.0, "jump": false, "down": false, "a1": false, "a2": false, "a3": false, "ulti": false, "shield": false}
	if me == null or foe == null or me.state == Fighter.S.KO or me.state == Fighter.S.HIT:
		plan_t = 0
		guard_t = 0
		return inp

	var dx := foe.pos.x - me.pos.x
	var dist := absf(dx)
	var dir := 1.0 if dx >= 0.0 else -1.0
	_update_read(foe, dist)

	if guard_t > 0 and me.grounded():
		guard_t -= 1
		inp.shield = true
		return inp

	# Reacción proporcional a la amenaza: no depende de un personaje concreto.
	if (_incoming_projectile(me, foe) or _foe_is_threatening(foe, dist)) and me.grounded() and me.guard_meter > 12.0:
		var defend_chance := clampf(0.22 + threat_memory * 0.48, 0.18, 0.78)
		if rng.randf() < defend_chance:
			guard_t = rng.randi_range(8, 20)
			inp.shield = true
			return inp

	jump_cd = maxi(0, jump_cd - 1)
	# En escenarios con plataformas, la CPU intenta alcanzar al rival en altura
	# o bajar de una plataforma si el rival está claramente debajo.
	if me.fight != null and not me.fight.stage.get("platforms", []).is_empty() and jump_cd == 0 and me.grounded():
		if foe.pos.y < me.pos.y - 55.0 and me.data.jump > 0.0:
			inp.jump = true
			inp.move = dir
			jump_cd = 70
			return inp
		if foe.pos.y > me.pos.y + 65.0 and me.fight.is_on_platform(me):
			inp.down = true
			inp.jump = true
			jump_cd = 28
			return inp
	plan_t -= 1
	if plan_t <= 0:
		_choose(me, foe, dist)

	match plan:
		"approach":
			inp.move = dir
		"retreat":
			inp.move = -dir
		"pressure":
			inp.move = dir * (0.25 if dist < 100.0 else 0.65)
		"jump":
			inp.jump = me.grounded()
			inp.move = dir
			jump_cd = 75
			plan = "approach"
		"wait":
			pass
		_:
			if plan.begins_with("atk:"):
				var slot := plan.substr(4)
				if Fighter.SLOT_ACT.has(slot) and me.can_use(slot):
					inp[Fighter.SLOT_ACT[slot]] = true
					recent_attack = slot
				plan = "approach"
				plan_t = rng.randi_range(5, 11)
	return inp


func _update_read(foe: Fighter, dist: float) -> void:
	if foe.state == Fighter.S.ATTACK and last_foe_state != Fighter.S.ATTACK:
		threat_memory = minf(1.0, threat_memory + 0.22)
	elif foe.state != Fighter.S.ATTACK:
		threat_memory = maxf(0.0, threat_memory - 0.004)
	if dist < 180.0 and foe.state == Fighter.S.ATTACK:
		threat_memory = minf(1.0, threat_memory + 0.012)
	last_foe_state = foe.state


func _damage_value(attack_data: Dictionary) -> float:
	var total := 0.0
	for hit in attack_data.get("damage", []):
		if hit is Dictionary:
			total += float(hit.get("amount", 0.0))
	return total


func _incoming_projectile(me: Fighter, foe: Fighter) -> bool:
	if me.fight == null:
		return false
	for projectile in me.fight.projectiles:
		if projectile.get("owner") != foe:
			continue
		var velocity: Vector2 = projectile.get("vel", Vector2.ZERO)
		if velocity.length_squared() < 0.1:
			continue
		var offset: Vector2 = me.pos - projectile.get("pos", me.pos)
		var frames := clampf(offset.dot(velocity) / velocity.length_squared(), 0.0, 18.0)
		var closest: Vector2 = projectile.pos + velocity * frames
		var radius := (float(me.data.w) + float(projectile.get("w", 20.0))) * 0.5 + 26.0
		if closest.distance_to(me.pos) <= radius and offset.dot(velocity) > 0.0:
			return true
	return false


func _foe_is_threatening(foe: Fighter, dist: float) -> bool:
	if foe.state == Fighter.S.ATTACK and foe.attack != null:
		var kind := str(foe.attack.kind)
		if kind == "projectile":
			return dist < 520.0
		if kind == "spawn":
			return dist < 360.0
		return dist < 300.0
	return foe.state == Fighter.S.WALK and dist < 105.0 and threat_memory > 0.55


func _choose(me: Fighter, foe: Fighter, dist: float) -> void:
	plan_t = rng.randi_range(7, 18)
	var best_slot := ""
	var best_score := -INF
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		if not me.can_use(slot):
			continue
		var a: Dictionary = me.data.slots.get(slot, {})
		if a.is_empty():
			continue
		var kind := str(a.get("kind", "melee"))
		var reach := me.reach(slot)
		var score := -100.0
		match kind:
			"projectile":
				score = 34.0 if dist > 150.0 else 8.0
				if foe.state == Fighter.S.GUARD:
					score += 5.0
			"spawn":
				score = 25.0 if dist > 85.0 and dist < 680.0 else -15.0
				if me.fight != null and me.fight.alive_count(me, a.id) < int(a.spawn.max_alive):
					score += 12.0
				else:
					score -= 45.0
			_:
				score = 38.0 if dist <= reach + 24.0 else -35.0
				if foe.state == Fighter.S.ATTACK:
					score += 5.0
		score += minf(12.0, _damage_value(a) * 0.03)
		score -= float(a.get("cost", 0.0)) * 0.12
		if slot == recent_attack:
			score -= 8.0
		if slot == "ulti" and me.energy >= me.energy_max * 0.82:
			score += 18.0
		if score > best_score:
			best_score = score
			best_slot = slot

	if best_slot != "" and best_score > 0.0 and rng.randf() < 0.72:
		plan = "atk:" + best_slot
		return
	if dist > 250.0:
		plan = "approach"
	elif dist > 125.0:
		if rng.randf() < 0.72:
			plan = "approach"
		elif jump_cd == 0 and me.data.jump > 0.0:
			plan = "jump"
		else:
			plan = "wait"
	else:
		plan = "retreat" if threat_memory > 0.65 and rng.randf() < 0.35 else "pressure"
