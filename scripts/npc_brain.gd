class_name NpcBrain
extends RefCounted
## IA táctica adaptable: evalúa el kit real del luchador y ajusta su respuesta al rival.

var rng := RandomNumberGenerator.new()
var plan := "approach"
var plan_t := 0
var focus_seq := -1
var guard_t := 0
var jump_cd := 0
var recent_attack := ""
var last_foe_state := Fighter.S.IDLE
var threat_memory := 0.0
var foe_attack_memory := 0.0
var opponent_pressure := 0.0
var last_phase_seen := "base"
var flight_taps := 0
var flight_gap := 0
var flight_cd := 0
var land_taps := 0
var land_gap := 0


func _init(seed_value: int = 1337) -> void:
	rng.seed = seed_value


## Same seeded controller for lightweight companions. Packages may supply
## first-matching declarative rules; unmatched states use the game's AI.
func companion_match(profile: Dictionary, context: Dictionary) -> String:
	var distance := float(context.distance)
	var threat := bool(context.threat)
	if profile.get("mode", "engine") == "custom":
		for rule in profile.get("rules", []):
			var matches := false
			match str(rule.when):
				"always": matches = true
				"near": matches = distance <= float(rule.distance)
				"far": matches = distance >= float(rule.distance)
				"owner_far": matches = float(context.owner_distance) >= float(rule.distance)
				"low_hp": matches = float(context.hp_ratio) <= float(rule.hp_ratio)
				"threat": matches = threat
				"target_airborne": matches = bool(context.airborne)
				"ray_ready": matches = context.mode == "ray_ready"
				"ray_cooldown": matches = context.mode == "ray_cooldown"
			if matches:
				return str(rule.action)
	return ""


func companion_action(profile: Dictionary, context: Dictionary, owner: Fighter, foe: Fighter) -> String:
	var matched := companion_match(profile, context)
	if matched != "":
		return matched
	var threat := bool(context.threat)
	# The special ranged kit is handled by the shared AI without a second
	# controller, so the generic melee strategy cannot interrupt its beam.
	if context.mode == "ray_ready":
		return "ray"
	if context.mode == "ray_cooldown":
		return "attack" if context.near else "wait"
	threat_memory = clampf(threat_memory + (0.055 if threat else -0.012), 0.0, 1.0)
	if guard_t > 0:
		guard_t -= 1
		return "guard"
	if threat and context.near and context.get("can_guard", true):
		var learned := AITraining.defense_bias(str(owner.base_data.get("id", "")), str(foe.base_data.get("id", "")))
		if rng.randf() < clampf(0.10 + threat_memory * 0.30 + learned * 0.08, 0.05, 0.65):
			guard_t = rng.randi_range(5, 12)
			return "guard"
	return "attack" if context.near else "approach"


func _stage_gap_ahead(me: Fighter, direction: float) -> bool:
	if me.fight == null or not bool(me.fight.stage.get("custom_ground", false)) or me.data.jump <= 0.0:
		return false
	var segments: Array = me.fight.stage.get("ground_segments", [])
	for segment in segments:
		var left := float(segment.x)
		var right := left + float(segment.w)
		if me.pos.x < left or me.pos.x > right:
			continue
		var edge := right if direction > 0.0 else left
		var distance_to_edge := (edge - me.pos.x) * direction
		if distance_to_edge < 0.0 or distance_to_edge > 105.0:
			continue
		var next_gap := INF
		var next_y := float(segment.y)
		for target in segments:
			if target == segment:
				continue
			var target_edge := float(target.x) if direction > 0.0 else float(target.x) + float(target.w)
			var gap := (target_edge - edge) * direction
			if gap > 0.0 and gap < next_gap:
				next_gap = gap
				next_y = float(target.y)
		if next_gap <= 0.0 or next_gap > 220.0:
			return false
		var gravity_scale := float(me.fight.stage_gravity)
		var jump_height := (float(me.data.jump) * float(me.data.jump)) / maxf(0.1, 1.5 * 0.75 * gravity_scale)
		return absf(next_y - float(segment.y)) <= jump_height * 0.8
	return false


## En los mapas donde el suelo falla o hay mar, la CPU no camina al vacío,
## huye de la grieta y salta ante las olas.
func think(me: Fighter, foe: Fighter) -> Dictionary:
	var inp := _think(me, foe)
	_face_foe(inp, me, foe)
	_break_wall(inp, me, foe)
	if me == null or me.fight == null or me.state == Fighter.S.KO or not str(me.fight.stage.get("scene", "")) in ["quake", "ocean"]:
		return inp
	var events: StageEvents = me.fight.stage_events
	if not events.crack.is_empty() and events.crack.age < StageEvents.CRACK_WARNING and absf(me.pos.x - float(events.crack.x)) < StageEvents.CRACK_HALF + 60.0:
		inp.move = 1.0 if me.pos.x >= float(events.crack.x) else -1.0
		inp.down = false
		inp.jump = false
	if not events.sea.is_empty() and events.sea.age > 40 and absf(events.wave_x() - me.pos.x) < 230.0:
		inp.jump = true
		inp.down = false
	if not _floor_at(me, me.pos.x):
		# En el aire sobre el vacío: volver a tierra, saltando si aún puede.
		inp.move = signf(_nearest_floor(me) - me.pos.x)
		inp.down = false
		inp.jump = me.vel.y > 1.0
	else:
		var direction := signf(float(inp.move))
		if direction != 0.0 and not (_floor_at(me, me.pos.x + direction * 45.0) and _floor_at(me, me.pos.x + direction * 90.0)):
			inp.move = 0.0
	return inp


## La CPU mira hacia donde camina, pero encara a su objetivo para atacar,
## cubrirse o esperar.
func _face_foe(inp: Dictionary, me: Fighter, foe: Fighter) -> void:
	if me == null or foe == null:
		return
	var acting := false
	for key in ["a1", "a2", "a3", "ulti", "a1_hold", "a2_hold", "a3_hold", "ulti_hold", "shield"]:
		acting = acting or bool(inp.get(key, false))
	if acting or absf(float(inp.get("move", 0.0))) <= 0.2:
		var target: Vector2 = me.npc_focus.get("pos", foe.pos)
		inp["face"] = 1 if target.x >= me.pos.x else -1


## Las paredes y edificios no se empujan: si cortan el paso, la CPU los golpea.
func _break_wall(inp: Dictionary, me: Fighter, foe: Fighter) -> void:
	if me == null or foe == null or me.fight == null or me.state in [Fighter.S.KO, Fighter.S.HIT]:
		return
	var dir := 1 if foe.pos.x >= me.pos.x else -1
	for e in me.fight.entities:
		if not e.get("prop", "") in StageProps.STATIC or e.hp <= 0.0:
			continue
		var gap: float = (e.pos.x - me.pos.x) * dir - (float(e.w) + float(me.data.w)) * 0.5
		var box: Rect2 = me.fight.entity_rect(e)
		if gap >= -8.0 and gap <= 40.0 and (foe.pos.x - e.pos.x) * dir > 0.0 and me.pos.y > box.position.y + 6.0:
			inp["a1"] = true
			inp["shield"] = false
			inp["move"] = float(dir)
			inp["face"] = dir
			return


func _floor_at(me: Fighter, x: float) -> bool:
	for segment in me.fight.stage.get("ground_segments", []):
		if x >= float(segment.x) and x <= float(segment.x) + float(segment.w):
			return true
	return false


func _nearest_floor(me: Fighter) -> float:
	var best := 640.0
	var distance := INF
	for segment in me.fight.stage.get("ground_segments", []):
		var near := clampf(me.pos.x, float(segment.x) + 40.0, float(segment.x) + float(segment.w) - 40.0)
		if absf(near - me.pos.x) < distance:
			distance = absf(near - me.pos.x)
			best = near
	return best


func _think(me: Fighter, foe: Fighter) -> Dictionary:
	var inp := {"move": 0.0, "vertical": 0.0, "jump": false, "down": false, "a1": false, "a2": false, "a2_hold": false, "a3": false, "ulti": false, "shield": false, "aim": Vector2.ZERO, "aim_stick": false}
	if me == null or foe == null or me.state == Fighter.S.KO or me.state == Fighter.S.HIT:
		plan_t = 0
		guard_t = 0
		return inp

	if me.fight != null and me.fight.has_method("update_focus"):
		me.fight.update_focus(me)
	var seq: int = me.npc_focus.get("seq", -1)
	if seq != focus_seq:
		plan_t = 0
		guard_t = 0
		focus_seq = seq
	if me.npc_focus.has("pilot"):
		foe = me.npc_focus.pilot
	var destination: Vector2 = me.npc_focus.get("pos", foe.pos)
	var dx := destination.x - me.pos.x
	var dy := destination.y - me.pos.y
	var dist := absf(dx)
	var dir := 1.0 if dx >= 0.0 else -1.0
	_update_read(me, foe, dist)
	var flight_capable: bool = (me.form_character_id() == "superman") or bool(me.data.get("flight", false))
	var aerial_control: bool = flight_capable and me.flying
	if me.uses_energy_beam() or (me._using_heat() and me.attack.get("_copy_heat", false)):
		inp[str(Fighter.SLOT_ACT.get(me.slot_in_use, "ulti")) + "_hold"] = true
		_set_direct_aim(inp, me, foe)
	if flight_capable:
		flight_cd = maxi(0, flight_cd - 1)
		flight_gap = maxi(0, flight_gap - 1)
		land_gap = maxi(0, land_gap - 1)
		if me.form_character_id() == "superman" and me._using_heat():
			inp["a2_hold"] = true
			_set_direct_aim(inp, me, foe)
		if me.flying:
			flight_taps = 0
			# Sigue al rival en dos ejes y frena al entrar en distancia de combate.
			inp.move = dir if dist > 145.0 else 0.0
			inp.vertical = 0.0 if absf(dy) < 24.0 else clampf(dy / 145.0, -1.0, 1.0)
			var floor_y := Game.GROUND_Y
			if me.fight != null:
				floor_y = float(me.fight.stage_spawn_y(me.pos.x))
			# Solo aterriza cerca del rival y del suelo, sin abandonar una persecución aérea.
			if dist < 185.0 and absf(dy) < 55.0 and me.pos.y >= floor_y - 180.0 and me.pos.y <= floor_y + 24.0:
				if land_gap == 0 and land_taps < 3:
					inp.down = true
					land_taps += 1
					land_gap = 8
			else:
				land_taps = 0
		else:
			land_taps = 0
			var needs_air_route := foe.flying or dy < -95.0 or (dist > 330.0 and absf(dy) > 42.0)
			if me.fight != null and me.grounded() and _stage_gap_ahead(me, dir):
				needs_air_route = true
			if needs_air_route and flight_cd == 0 and flight_gap == 0 and me.state not in [Fighter.S.KO, Fighter.S.HIT]:
				# Tres pulsaciones activan el vuelo en cualquier luchador con flight=true.
				inp.jump = true
				flight_taps += 1
				flight_gap = 8
				if flight_taps >= 3:
					flight_taps = 0
					flight_cd = 90
			elif not needs_air_route:
				flight_taps = 0
	# Mantiene el guiado de proyectiles controlables mientras están cargando.
	if me.state == Fighter.S.ATTACK and me.attack != null and str(me.attack.get("kind", "")) == "projectile":
		_set_projectile_aim(inp, me, foe, me.attack)

	# Una transformación disponible tiene prioridad sobre los planes antiguos.
	# La propia habilidad de cambio también debe estar lista y poder pagarse.
	var phase_slot := _best_phase_transition(me, dist, dy)
	if phase_slot != "" and me.state != Fighter.S.ATTACK and me.state != Fighter.S.GUARD:
		inp[Fighter.SLOT_ACT[phase_slot]] = true
		recent_attack = phase_slot
		plan = "approach"
		plan_t = 8
		return inp

	if guard_t > 0 and me.can_guard_here():
		guard_t -= 1
		inp.shield = true
		return inp

	# Defensa anticipada contra proyectiles y ataques que realmente pueden alcanzar.
	if (_incoming_projectile(me, foe) or _foe_is_threatening(me, foe, dist)) and me.can_guard_here() and me.guard_meter > 12.0:
		var learned_defense := AITraining.defense_bias(str(me.base_data.get("id", "")), str(foe.base_data.get("id", "")))
		var defend_chance := clampf(0.30 + threat_memory * 0.45 + opponent_pressure * 0.22 + learned_defense * 0.12, 0.20, 0.94)
		if foe.state == Fighter.S.ATTACK and foe.attack != null and str(foe.attack.kind) == "projectile":
			defend_chance = maxf(defend_chance, 0.72)
		if rng.randf() < defend_chance:
			guard_t = rng.randi_range(9, 19)
			inp.shield = true
			return inp

	jump_cd = maxi(0, jump_cd - 1)
	# Detecta muros creados por el rival antes de chocar con ellos. La IA
	# comprueba que el muro esté entre ambos luchadores y calcula si su salto
	# puede superar la altura; no salta por estructuras propias ni ya rebasadas.
	var obstacle := _barrier_to_cross(me, foe, dir)
	if not obstacle.is_empty() and jump_cd == 0 and me.grounded():
		var barrier_height := float(obstacle.get("h", 0.0))
		var gravity_scale := float(me.fight.stage_gravity) if me.fight != null else 1.0
		var jump_height := (float(me.data.jump) * float(me.data.jump)) / maxf(0.1, 1.5 * 0.75 * gravity_scale)
		if me.data.jump > 0.0 and barrier_height <= jump_height * 1.65:
			inp.jump = true
			inp.move = dir
			jump_cd = 42
			plan = "approach"
			plan_t = 5
			return inp
	# Salta antes de los huecos cuando hay otro tramo alcanzable al otro lado.
	if jump_cd == 0 and me.grounded() and _stage_gap_ahead(me, dir):
		inp.jump = true
		inp.move = dir
		jump_cd = 48
		return inp
	# En escenarios con plataformas, busca la altura correcta y sabe descender.
	if me.fight != null and (not me.fight.stage.get("platforms", []).is_empty() or bool(me.fight.stage.get("custom_ground", false))) and jump_cd == 0 and me.grounded():
		if dy < -55.0 and me.data.jump > 0.0:
			inp.jump = true
			inp.move = dir
			jump_cd = 58
			return inp
		if dy > 65.0 and (me.fight.is_on_platform(me) or (bool(me.fight.stage.get("custom_ground", false)) and me.fight.is_on_ground_segment(me))):
			inp.down = true
			inp.jump = true
			jump_cd = 26
			return inp

	# Si el rival está en recuperación, castiga en lugar de esperar otro ciclo.
	if _foe_is_vulnerable(foe) and dist < 620.0:
		var punish_slot := _best_attack(me, foe, dist, dy, true)
		if punish_slot != "":
			if str(me.data.slots.get(punish_slot, {}).get("kind", "")) == "projectile":
				_set_projectile_aim(inp, me, foe, me.data.slots[punish_slot])
			inp[Fighter.SLOT_ACT[punish_slot]] = true
			recent_attack = punish_slot
			plan_t = 5
			return inp

	plan_t -= 1
	if plan_t <= 0:
		_choose(me, foe, dist, dy)

	match plan:
		"approach":
			inp.move = dir
		"retreat":
			inp.move = -dir
		"pressure":
			inp.move = dir * (0.22 if dist < 95.0 else 0.72)
		"jump":
			inp.jump = me.grounded()
			inp.move = dir
			jump_cd = 65
			plan = "approach"
		"wait":
			pass
		_:
			if plan.begins_with("atk:"):
				var slot := plan.substr(4)
				if Fighter.SLOT_ACT.has(slot) and me.can_use(slot):
					if str(me.data.slots.get(slot, {}).get("kind", "")) == "projectile":
						_set_projectile_aim(inp, me, foe, me.data.slots[slot])
					inp[Fighter.SLOT_ACT[slot]] = true
					recent_attack = slot
				plan = "approach"
				plan_t = rng.randi_range(4, 9)
	# El control aéreo prevalece sobre el plan horizontal, sin impedir ataques.
	if aerial_control and me.flying:
		inp.move = dir if dist > 145.0 else 0.0
		inp.vertical = 0.0 if absf(dy) < 24.0 else clampf(dy / 145.0, -1.0, 1.0)
	return inp


## Calcula una intercepción sencilla del rival para que la CPU apunte proyectiles
## en horizontal, diagonal o vertical, teniendo en cuenta su velocidad actual.
func _set_projectile_aim(inp: Dictionary, me: Fighter, foe: Fighter, attack_data: Dictionary) -> void:
	var projectile: Dictionary = attack_data.get("projectile", {})
	if projectile.is_empty():
		return
	var speed := maxf(1.0, float(projectile.get("speed", 1.0)))
	var lifetime := maxf(1.0, float(projectile.get("lifetime", 1.0)))
	var origin := me.pos + Vector2(float(me.facing) * float(projectile.get("spawn_x", 0.0)), float(projectile.get("spawn_y", 0.0)))
	var target := foe.pos + Vector2(0.0, -float(foe.data.get("h", 0.0)) * 0.5)
	if not me.npc_focus.is_empty():
		# Compartir la puntería automática del motor, incluso con invocaciones sin piloto.
		return
	var flight_time := clampf(origin.distance_to(target) / speed, 0.0, lifetime)
	# Iterar permite corregir el tiempo de vuelo al considerar el movimiento del rival.
	for i in range(3):
		var predicted := target + foe.vel * flight_time
		flight_time = clampf(origin.distance_to(predicted) / speed, 0.0, lifetime)
	var intercept := target + foe.vel * flight_time
	var direction := (intercept - origin).normalized()
	if direction.length_squared() < 0.01:
		direction = Vector2(float(me.facing), 0.0)
	inp["aim"] = direction
	inp["aim_stick"] = true


func _set_direct_aim(inp: Dictionary, me: Fighter, foe: Fighter) -> void:
	if not me.npc_focus.is_empty():
		return
	var origin := me.pos + Vector2(6.0 * me.facing, -148.0)
	var target := foe.pos + Vector2(0.0, -float(foe.data.h) * 0.55)
	var flight_time := clampf(origin.distance_to(target) / 18.0, 0.0, 50.0)
	for i in range(3):
		target = foe.pos + foe.vel * flight_time + Vector2(0.0, -float(foe.data.h) * 0.55)
		flight_time = clampf(origin.distance_to(target) / 18.0, 0.0, 50.0)
	inp["aim"] = (target - origin).normalized()
	inp["aim_stick"] = true


func _heat_ray_threatens(target: Fighter, source: Fighter) -> bool:
	var origin := source.pos + Vector2(6.0 * source.facing, -148.0)
	var finish := origin + source._heat_world_direction() * 1500.0
	if source.uses_continuous_beam():
		if source.atk_frame > int(source.attack.startup) + int(source.attack.active):
			return false
		var points := source.continuous_beam_points()
		var trace: Dictionary = source.fight.continuous_beam_trace(source, source.attack, points.start, points.end)
		return bool(trace.fighter) and target == source.opp
	var center := target.pos + Vector2(0.0, -float(target.data.h) * 0.55)
	var segment := finish - origin
	if segment.length_squared() < 1.0:
		return false
	var t := clampf((center - origin).dot(segment) / segment.length_squared(), 0.0, 1.0)
	var closest := origin + segment * t
	return center.distance_to(closest) <= float(target.data.w) * 0.65 + 30.0 and t > 0.0


func _update_read(me: Fighter, foe: Fighter, dist: float) -> void:
	opponent_pressure = maxf(0.0, opponent_pressure - 0.004)
	if foe.state == Fighter.S.ATTACK and foe.slot_in_use != "":
		var learned_pressure := AITraining.action_bias(str(foe.base_data.get("id", "")), str(me.base_data.get("id", "")), foe.slot_in_use)
		opponent_pressure = maxf(opponent_pressure, clampf((learned_pressure + 2.0) / 14.0, 0.0, 1.0))
	if foe.state == Fighter.S.ATTACK and last_foe_state != Fighter.S.ATTACK:
		threat_memory = minf(1.0, threat_memory + 0.24)
		foe_attack_memory = minf(1.0, foe_attack_memory + 0.18)
	elif foe.state != Fighter.S.ATTACK:
		threat_memory = maxf(0.0, threat_memory - 0.003)
		foe_attack_memory = maxf(0.0, foe_attack_memory - 0.0015)
	if dist < 210.0 and foe.state == Fighter.S.ATTACK:
		threat_memory = minf(1.0, threat_memory + 0.014)
	last_foe_state = foe.state


func _damage_value(attack_data: Dictionary) -> float:
	var total := 0.0
	for hit in attack_data.get("damage", []):
		if hit is Dictionary:
			total += float(hit.get("amount", 0.0))
	return total


func _best_phase_transition(me: Fighter, dist: float, dy: float) -> String:
	if me.base_data.is_empty():
		return ""
	var forms: Dictionary = (me.mirror_source if me.mirror_active else me.base_data).get("phases", {})
	for slot in ["ulti", "ataque_3", "ataque_2", "ataque_1"]:
		if not me.can_use(slot):
			continue
		var attack_data: Dictionary = me.data.slots.get(slot, {})
		if attack_data.is_empty():
			continue
		if (attack_data.has("mirror_stats") or attack_data.has("random_roster")) and not me.mirror_active and me.energy >= float(attack_data.get("cost", 0.0)):
			return slot
		if attack_data.has("random_phase") and not me._random_phase_choices(attack_data).is_empty():
			return slot
		var target := str(attack_data.get("_copy_phase", attack_data.get("phase", "")))
		var current_phase: String = me.borrowed_phase_id if attack_data.get("_random_copy", false) else me.phase_id
		if target == "" or target == current_phase:
			continue
		var available_forms: Dictionary = me.borrowed_source.get("phases", {}) if attack_data.get("_random_copy", false) else forms
		if target != "base" and not available_forms.has(target):
			continue
		# Cambiar de forma es una decisión estratégica: no exigir que el golpe
		# conecte, pero evitar gastar la transformación si el rival ya cayó.
		if me.energy < float(attack_data.get("cost", 0.0)) or me.state == Fighter.S.KO:
			continue
		if slot == "ulti" and not attack_data.get("_random_copy", false) and me.energy < me.energy_max * 0.98:
			continue
		return slot
	return ""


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
		var radius := (float(me.data.w) + float(projectile.get("w", 20.0))) * 0.5 + 30.0
		if closest.distance_to(me.pos) <= radius and offset.dot(velocity) > 0.0:
			return true
	return false


func _foe_is_threatening(me: Fighter, foe: Fighter, dist: float) -> bool:
	if foe.state == Fighter.S.ATTACK and foe.attack != null:
		if (foe.form_character_id() == "superman" and foe._using_heat()) or bool(foe.attack.get("beam", false)):
			return _heat_ray_threatens(me, foe)
		var kind := str(foe.attack.get("kind", ""))
		if kind == "projectile":
			return dist < 560.0
		if kind == "spawn":
			return dist < 390.0
		return dist < 320.0
	return foe.state == Fighter.S.WALK and dist < 110.0 and threat_memory > 0.55


func _foe_is_vulnerable(foe: Fighter) -> bool:
	if foe.state == Fighter.S.HIT:
		return true
	if foe.state == Fighter.S.ATTACK and foe.attack != null:
		return foe.atk_frame > int(foe.attack.get("startup", 0)) + int(foe.attack.get("active", 1))
	return foe.state == Fighter.S.GUARD and foe.guard_meter < 18.0


func _best_attack(me: Fighter, foe: Fighter, dist: float, dy: float, punish: bool = false) -> String:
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
				score = 39.0 if dist > 135.0 else 13.0
				if foe.state == Fighter.S.GUARD:
					score += 9.0
			"spawn":
				score = 31.0 if dist > 80.0 and dist < 700.0 else -18.0
				if me.fight != null and a.has("spawn") and me.fight.alive_count(me, a.id) < int(a.spawn.get("max_alive", 1)):
					score += 17.0
				else:
					score -= 38.0
			_:
				score = 43.0 if dist <= reach + 30.0 else -38.0
				if absf(dy) > 85.0:
					score -= 32.0
		if bool(a.get("beam", false)):
			if a.has("beam_config"):
				score = 46.0 if dist < reach else -38.0
			else:
				score = 46.0 if dist > 150.0 and dist < 1350.0 else 18.0
			if foe.state == Fighter.S.GUARD:
				score -= 8.0
		if absf(dy) > 105.0 and kind != "projectile" and not a.has("beam_config"):
			score -= 28.0
		var special := str(a.get("ultimate_special", ""))
		if special in ["meteor_rain", "illusions", "soul_drain", "mental_betrayal", "snap"]:
			score = 55.0 if not foe.state == Fighter.S.KO else -100.0
		elif special == "planetary_blast":
			score = 59.0 if dist < 520.0 else -38.0
		elif special == "chronoprison":
			score = 57.0 if dist < 275.0 else 22.0
		score += minf(16.0, _damage_value(a) * 0.035)
		# Explorar sólo ataques geométricamente viables; el historial de
		# derrotas permite comparar alternativas nunca probadas sin elegir
		# un golpe claramente fuera de alcance.
		if score > 15.0:
			score += AITraining.exploration_bonus(str(me.base_data.get("id", "")), str(foe.base_data.get("id", "")), slot)
		# Los dos controladores consultan la misma memoria persistente y compartida.
		score += AITraining.action_bias(str(me.base_data.get("id", "")), str(foe.base_data.get("id", "")), slot)
		score += AITraining.neural_score(me, foe, slot) * AITraining.neural_influence() * 9.0
		score -= float(a.get("cost", 0.0)) * 0.10
		if slot == recent_attack:
			score -= 12.0
		if slot == "ulti" and me.energy >= me.energy_max * 0.82:
			score += 20.0
		if punish:
			score += 22.0
		if score > best_score:
			best_score = score
			best_slot = slot
	return best_slot if best_score > 0.0 else ""


func _choose(me: Fighter, foe: Fighter, dist: float, dy: float) -> void:
	plan_t = rng.randi_range(6, 13)
	var best_slot := _best_attack(me, foe, dist, dy)
	if best_slot != "":
		plan = "atk:" + best_slot
		return
	if dist > 280.0:
		plan = "approach"
	elif dist > 135.0:
		if rng.randf() < 0.78:
			plan = "approach"
		elif jump_cd == 0 and me.data.jump > 0.0:
			plan = "jump"
		else:
			plan = "wait"
	else:
		plan = "retreat" if threat_memory > 0.68 and rng.randf() < 0.42 else "pressure"


## Devuelve la barrera enemiga más cercana que corta el camino hacia el rival.
func _barrier_to_cross(me: Fighter, foe: Fighter, dir: float) -> Dictionary:
	if me.fight == null:
		return {}
	var chosen: Dictionary = {}
	var nearest := INF
	for entity in me.fight.entities:
		if str(entity.get("kind", "")) != "barrier" or float(entity.get("hp", 0.0)) <= 0.0:
			continue
		# Los objetos del escenario estorban a cualquiera; los escombros, no.
		if entity.has("prop"):
			if not entity.get("solid", false):
				continue
		elif entity.get("owner") != foe:
			continue
		var center_x := float(entity.get("pos", Vector2.ZERO).x)
		var half_width := float(entity.get("w", 0.0)) * 0.5
		var near_edge := center_x - dir * half_width
		var gap := (near_edge - me.pos.x) * dir
		var foe_beyond := (foe.pos.x - center_x) * dir > half_width * 0.35
		if not foe_beyond or gap < -float(me.data.w) * 0.35 or gap > 190.0:
			continue
		if absf(me.pos.y - float(entity.get("pos", Vector2.ZERO).y)) > 28.0:
			continue
		if gap < nearest:
			nearest = gap
			chosen = entity
	return chosen
