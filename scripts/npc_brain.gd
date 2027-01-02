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
# Estado táctico por CPU, no por tipo de personaje. Pulsos y ejes son los
# mismos que enviaría un mando; la física y los permisos siguen en Fighter.
const AIR_TOP := 182.0
const AIR_GROUND_INITIATIVE := 50
const AIR_MIN_SORTIE := 180
const AIR_MAX_SORTIE := 420
var air_age := 0
var ground_age := 0
var air_plan := "ground"
var air_plan_t := 0
var air_dodge_y := 0.0
var air_dodge_cd := 0
var air_takeoff := false
var air_was_flying := false
var air_form := ""
var air_landing := false
var air_land_x := 0.0
var air_land_retry := 0
var air_hold_frames := 0
var air_strategy := "melee"
var air_strategy_t := 0
var air_round := -1
var air_actor := -1
var air_last_capable := false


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
	# El vuelo puede cruzar un hueco. No convertir el eje vertical en saltos
	# o impedir la persecución sobre el mar; las amenazas del mapa sí cuentan.
	if me.flying and _can_fly(me):
		if not events.crack.is_empty() and events.crack.age < StageEvents.CRACK_WARNING and absf(me.pos.x - float(events.crack.x)) < StageEvents.CRACK_HALF + 60.0:
			inp.vertical = -maxf(0.65, absf(float(inp.vertical)))
			inp.down = false
		if not events.sea.is_empty() and events.sea.age > 40 and absf(events.wave_x() - me.pos.x) < 230.0:
			inp.vertical = -maxf(0.65, absf(float(inp.vertical)))
			inp.down = false
		return inp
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
	# Una pared rebasable por vuelo se resuelve en _air_steer, sin
	# interrumpir el plan ni atacar el aire contra su cara lateral.
	if me.flying and _can_fly(me):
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
		air_takeoff = false
		air_landing = false
		air_plan_t = 0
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
	var flight_capable := _can_fly(me)
	_update_air_clock(me, flight_capable)
	if me.uses_energy_beam() or (me._using_heat() and (me.attack.get("_copy_heat", false) or flight_capable)):
		inp[str(Fighter.SLOT_ACT.get(me.slot_in_use, "ulti")) + "_hold"] = true
		_set_direct_aim(inp, me, foe)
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

	# El piloto aéreo conserva prioridad de fase y no interviene en ningún
	# luchador sin permiso de vuelo (incluida una fase temporal que terminó).
	if flight_capable and not me.is_webbed():
		if me.flying:
			return _air_think(inp, me, foe, dist, dy, dir)
		if _try_takeoff(inp, me, foe, dist, dy, dir):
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
	return inp

## Permiso efectivo de la forma actual, igual que Fighter._flight_input.
## No se concede vuelo a un salto, ni al dueño de una invocación terrestre.
func _can_fly(me: Fighter) -> bool:
	return me.form_character_id() == "superman" or bool(me.data.get("flight", false))


func _update_air_clock(me: Fighter, capable: bool) -> void:
	var form := me.form_character_id() + "/" + str(me.phase_id) + "/" + str(me.borrowed_phase_id)
	var round_index: int = int(me.fight.round_no) if me.fight != null else 0
	var actor_id := me.get_instance_id()
	if round_index != air_round or actor_id != air_actor:
		air_round = round_index
		air_actor = actor_id
		air_form = ""
		air_was_flying = false
		air_last_capable = false
		air_age = 0
		air_dodge_cd = 0
		air_land_retry = 0
		air_hold_frames = 0
	if form != air_form:
		# Ganar vuelo en plena pelea activa inmediatamente la intención
		# de despegar; no volver a esperar el plazo de iniciativa terrestre.
		var gained := capable and not air_last_capable and air_form != ""
		air_form = form
		air_takeoff = false
		air_landing = false
		air_plan_t = 0
		air_strategy_t = 0
		flight_gap = 0
		land_gap = 0
		flight_cd = 0
		ground_age = AIR_GROUND_INITIATIVE if gained else 0
	air_last_capable = capable
	if not capable:
		air_age = 0
		ground_age = 0
		air_takeoff = false
		air_landing = false
		air_plan = "ground"
		air_was_flying = false
		return
	flight_cd = maxi(0, flight_cd - 1)
	flight_gap = maxi(0, flight_gap - 1)
	land_gap = maxi(0, land_gap - 1)
	air_dodge_cd = maxi(0, air_dodge_cd - 1)
	air_land_retry = maxi(0, air_land_retry - 1)
	if me.flying:
		if not air_was_flying:
			air_age = 0
			air_plan_t = 0
			air_strategy_t = 0
		air_age += 1
		ground_age = 0
		air_takeoff = false
		flight_taps = 0
	else:
		ground_age += 1
		if air_was_flying:
			# Pausa terrestre real después de aterrizar; tras una caída
			# involuntaria, una pausa menor permite recuperar altura.
			flight_cd = 110 if air_landing else 24
			air_plan_t = 0
		air_age = 0
		air_landing = false
		land_taps = 0
		air_plan = "ground"
	air_was_flying = me.flying


func _try_takeoff(inp: Dictionary, me: Fighter, foe: Fighter, dist: float, dy: float, dir: float) -> bool:
	if me.is_webbed() or me._carry > 0:
		return false
	var pursuit := foe.flying or dy < -75.0
	var gap := me.grounded() and _stage_gap_ahead(me, dir)
	# También despega por iniciativa propia frente a un enemigo terrestre:
	# al disponer de espacio o tras un breve intercambio cuerpo a cuerpo.
	var initiative := dist > 145.0 or ground_age >= AIR_GROUND_INITIATIVE
	# Una persecución no debe anular el descanso después de aterrizar.
	# Solo la seguridad del escenario permite acortarlo.
	if flight_cd > 0 and not gap and not air_takeoff:
		return false
	if not air_takeoff:
		if not (pursuit or gap or initiative):
			return false
		air_takeoff = true
		flight_gap = 0
		plan_t = 0
		guard_t = 0
	air_plan = "takeoff"
	# Terminar un ataque/defensa legal antes de pulsar. No seguir
	# encadenando ataques que retrasarían indefinidamente la maniobra.
	# Tampoco borrar el buffer de Fighter: sus entradas expiran normalmente.
	if me.state in [Fighter.S.ATTACK, Fighter.S.GUARD] or me.motion_locked() or me.guard_break_t > 0:
		if me.state == Fighter.S.ATTACK and me.attack != null and (me.uses_energy_beam() or me._using_heat()):
			air_hold_frames += 1
			var sustaining: bool = me.fight != null and me.fight.beam_clash_holds(me)
			if air_hold_frames >= 60 and me.atk_frame > int(me.attack.startup) and not sustaining:
				inp[str(Fighter.SLOT_ACT.get(me.slot_in_use, "ulti")) + "_hold"] = false
		return true
	air_hold_frames = 0
	# Consultar los taps aceptados (no los intentos): hitstop, congelación
	# y cambios de estado pueden haber descartado una pulsación.
	flight_taps = me._lift_taps
	if flight_gap == 0:
		inp.jump = true
		flight_gap = 7
	inp.move = dir * (0.38 if dist > 115.0 else 0.0)
	inp.vertical = -0.8
	inp.face = int(dir)
	return true


func _air_target_box(me: Fighter, foe: Fighter) -> Rect2:
	if me.fight != null and not me.npc_focus.is_empty():
		return me.fight.entity_rect(me.npc_focus)
	return foe.hurtbox()


func _air_floor(me: Fighter, x: float) -> float:
	return float(me.fight.stage_spawn_y(x)) if me.fight != null else Game.GROUND_Y


func _air_axis(error: float, dead: float, span: float) -> float:
	if absf(error) <= dead:
		return 0.0
	return signf(error) * clampf((absf(error) - dead) / maxf(1.0, span), 0.10, 1.0)


func _air_steer(inp: Dictionary, me: Fighter, goal: Vector2, dir: float, detour: bool = true) -> void:
	var x := clampf(goal.x, Game.STAGE_LEFT + 12.0, Game.STAGE_RIGHT - 12.0)
	var y := clampf(goal.y, AIR_TOP + 12.0, Game.GROUND_Y - 20.0)
	var wall_attack := false
	if detour and me.fight != null:
		var travel := signf(x - me.pos.x)
		if travel != 0.0:
			for entity in me.fight.entities:
				if str(entity.get("kind", "")) != "barrier" or not bool(entity.get("solid", false)) or float(entity.get("hp", 0.0)) <= 0.0:
					continue
				var box: Rect2 = me.fight.entity_rect(entity)
				var edge := box.position.x if travel > 0.0 else box.end.x
				var gap := (edge - me.pos.x) * travel - float(me.data.w) * 0.5
				if gap < -8.0 or gap > 145.0 or (x - edge) * travel <= 0.0:
					continue
				if box.position.y < me.pos.y + 18.0 and box.end.y > me.pos.y - float(me.data.h):
					var safe_y := box.position.y - 22.0
					if safe_y >= AIR_TOP + 8.0:
						y = minf(y, safe_y)
						if me.pos.y > safe_y + 5.0:
							x = me.pos.x
					elif gap <= 48.0 and me.state != Fighter.S.ATTACK and me.can_use("ataque_1"):
						# Si el techo de vuelo no permite pasar, usar el
						# ataque normal a la pared, sin cruzarla a la fuerza.
						wall_attack = true
					break
	inp.move = _air_axis(x - me.pos.x, 10.0, 105.0)
	inp.vertical = _air_axis(y - me.pos.y, 9.0, 82.0)
	inp.face = int(dir)
	if wall_attack:
		inp.a1 = true


func _air_melee_fits(me: Fighter, target: Rect2, a: Dictionary, dir: float) -> bool:
	var local: Rect2 = a.hitbox
	var box := Combat.world_hitbox(me.pos, int(dir), local)
	if bool(a.get("air_lunge", false)):
		# La embestida declarada recorre esta distancia por sus propios
		# frames activos. No atribuir alcance extra al resto de ataques.
		var advance := maxf(0.0, float(a.get("lunge", 0.0))) * float(a.get("active", 1))
		box = box.merge(Combat.world_hitbox(me.pos + Vector2(dir * advance, 0), int(dir), local))
	elif a.has("arc_slam"):
		# El agarre existente dirige la embestida al objetivo al emitir.
		var advance := minf(260.0, float(a.arc_slam.speed) * float(a.get("active", 1)))
		box = box.merge(Combat.world_hitbox(me.pos + (target.get_center() - box.get_center()).limit_length(advance), int(dir), local))
	return box.grow(6.0).intersects(target)


func _air_is_ranged(a: Dictionary) -> bool:
	return str(a.get("kind", "")) == "projectile" or bool(a.get("beam", false)) or str(a.get("kind", "")) == "spawn"


func _air_is_heat(me: Fighter, a: Dictionary) -> bool:
	# La visión calorífica clásica declara kind=projectile, pero su
	# emisión es instantánea y no la geometría de una bola de energía.
	return not a.has("beam_config") and (bool(a.get("_copy_heat", false)) or (me.form_character_id() == "superman" and (str(a.get("slot", "")) == "ataque_2" or me._using_heat())))


func _air_attack_fits(me: Fighter, foe: Fighter, target: Rect2, a: Dictionary, dir: float) -> bool:
	var special := str(a.get("ultimate_special", ""))
	var dist := absf(target.get_center().x - me.pos.x)
	if special in ["meteor_rain", "illusions", "soul_drain", "mental_betrayal", "snap"]:
		return foe.state != Fighter.S.KO
	if special == "planetary_blast":
		return dist < 520.0
	if special == "chronoprison":
		return dist < 275.0
	if a.get("spawn", {}).get("targeted_strike", false):
		return foe.state != Fighter.S.KO and me.fight != null and me.fight.alive_count(me, a.id) == 0
	if a.has("beam_config"):
		var b: Dictionary = a.beam_config
		var origin := me.pos + Vector2(dir * float(b.origin_x), float(b.origin_y))
		return origin.distance_to(target.get_center()) < float(b.range) + target.size.length() * 0.25
	if _air_is_heat(me, a):
		var eye_y := -float(me.data.h) * 0.68 if a.get("_copy_heat", false) else -148.0
		return (me.pos + Vector2(dir * 6.0, eye_y)).distance_to(target.get_center()) <= me.heat_max_range()
	if bool(a.get("beam", false)):
		return dist < 1250.0
	match str(a.get("kind", "melee")):
		"projectile":
			var p: Dictionary = a.get("projectile", {})
			if p.is_empty():
				return false
			var origin := me.pos + Vector2(dir * float(p.spawn_x), float(p.spawn_y))
			var travel := maxf(1.0, float(p.speed)) * float(p.get("homing_ticks", p.lifetime) if int(p.get("homing_ticks", 0)) > 0 else p.lifetime)
			return origin.distance_to(target.get_center()) <= travel + target.size.length() * 0.32
		"spawn":
			return dist < 650.0 and me.fight != null and not a.get("spawn", {}).is_empty() and me.fight.alive_count(me, a.id) < int(a.spawn.get("max_alive", 1))
	return _air_melee_fits(me, target, a, dir)


func _air_ranged_slot(me: Fighter) -> String:
	for slot in ["ataque_2", "ataque_3", "ataque_1", "ulti"]:
		if me.can_use(slot):
			var a: Dictionary = me.data.slots[slot]
			if _air_is_ranged(a) and str(a.get("kind", "")) != "spawn":
				return slot
	return ""


func _air_melee_slot(me: Fighter) -> String:
	var fallback := ""
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		var a: Dictionary = me.data.slots.get(slot, {})
		if not a.is_empty() and not _air_is_ranged(a) and a.has("hitbox") and not a.has("ultimate_special"):
			if fallback == "":
				fallback = slot
			if me.can_use(slot):
				return slot
	return fallback


func _air_position(me: Fighter, foe: Fighter, target: Rect2, dir: float, ranged: bool, current: Dictionary = {}) -> Vector2:
	var center := target.get_center()
	var minimum := maxf(34.0, (float(me.data.w) + target.size.x) * 0.48)
	if ranged:
		# Un diestro a distancia conserva espacio y cambia de altura para
		# disparar diagonalmente; no necesita estar a la altura de los pies.
		var range_slot := _air_ranged_slot(me)
		var standoff := 290.0
		if not current.is_empty() or range_slot != "":
			var a: Dictionary = current if not current.is_empty() else me.data.slots[range_slot]
			if a.has("beam_config"):
				standoff = clampf(float(a.beam_config.range) * 0.43, 130.0, 360.0)
			elif str(a.get("kind", "")) == "projectile" and not _air_is_heat(me, a):
				var p: Dictionary = a.get("projectile", {})
				if not p.is_empty():
					standoff = clampf(float(p.speed) * float(p.lifetime) * 0.42, 110.0, 330.0)
		var safe_top := maxf(AIR_TOP + 42.0, float(me.data.h) + 88.0)
		var aligned_y := center.y + float(me.data.h) * 0.5
		var y := aligned_y - 115.0
		if not foe.grounded():
			# Dos tiradores no deben intentar estar siempre por encima del
			# otro: eso los empujaba juntos al techo. Una banda media y un
			# desnivel distinto por lado preservan espacio y tiros diagonales.
			var neutral := clampf(_air_floor(me, me.pos.x) - 145.0, safe_top + 26.0, Game.GROUND_Y - 65.0)
			var offset := -28.0 if me.index % 2 == 1 else 28.0
			y = lerpf(aligned_y, neutral, 0.30) + offset
		return Vector2(center.x - dir * maxf(standoff, minimum), clampf(y, safe_top, Game.GROUND_Y - 35.0))
	# Puños, espadas y patadas necesitan solapamiento real del hitbox
	# con el cuerpo rival. Centro de su hurtbox menos centro del propio ataque.
	var slot := _air_melee_slot(me)
	if current.has("hitbox") or slot != "":
		var hitbox: Rect2 = current.hitbox if current.has("hitbox") else me.data.slots[slot].hitbox
		var preferred := clampf(hitbox.get_center().x, minimum, maxf(minimum, hitbox.end.x + target.size.x * 0.24))
		return Vector2(center.x - dir * preferred, center.y - hitbox.get_center().y)
	return Vector2(center.x - dir * minimum, center.y + float(me.data.h) * 0.5)


func _air_projectile_threat(me: Fighter, foe: Fighter) -> bool:
	if me.fight == null:
		return false
	var body := me.hurtbox()
	for p in me.fight.projectiles:
		if p.get("owner") != foe or int(p.get("life", 0)) <= 0:
			continue
		var velocity: Vector2 = p.get("vel", Vector2.ZERO)
		if velocity.length_squared() < 0.1:
			continue
		var origin: Vector2 = p.pos
		var expanded := body.grow_individual(float(p.get("w", 20.0)) * 0.5 + 10.0, float(p.get("h", 20.0)) * 0.5 + 10.0, float(p.get("w", 20.0)) * 0.5 + 10.0, float(p.get("h", 20.0)) * 0.5 + 10.0)
		if expanded.has_point(origin) or me.fight._sweep_point(origin, velocity * 15.0, expanded).x != INF:
			return true
	return false


func _air_close_threat(me: Fighter, foe: Fighter) -> bool:
	if foe.state != Fighter.S.ATTACK or foe.attack == null:
		return false
	if (foe.form_character_id() == "superman" and foe._using_heat()) or bool(foe.attack.get("beam", false)):
		return _heat_ray_threatens(me, foe)
	if str(foe.attack.get("kind", "")) != "melee" or foe.atk_frame > int(foe.attack.startup) + int(foe.attack.active):
		return false
	return Combat.world_hitbox(foe.pos, foe.facing, foe.attack.hitbox).grow(28.0).intersects(me.hurtbox())


func _air_aim(inp: Dictionary, me: Fighter, foe: Fighter, a: Dictionary, dir: float) -> void:
	if a.has("beam_config"):
		var b: Dictionary = a.beam_config
		var origin := me.pos + Vector2(dir * float(b.origin_x), float(b.origin_y))
		var target := _air_target_box(me, foe).get_center()
		inp.aim = (target - origin).normalized()
		inp.aim_stick = true
	elif _air_is_heat(me, a):
		var eye_y := -float(me.data.h) * 0.68 if a.get("_copy_heat", false) else -148.0
		var origin := me.pos + Vector2(dir * 6.0, eye_y)
		inp.aim = (_air_target_box(me, foe).get_center() - origin).normalized()
		inp.aim_stick = true
	elif str(a.get("kind", "")) == "projectile":
		_set_projectile_aim(inp, me, foe, a)


func _air_land(inp: Dictionary, me: Fighter, foe: Fighter, dir: float) -> bool:
	if not air_landing:
		return false
	# Al cambiar el riesgo se aborta la maniobra; no se solicitan más
	# pulsos abajo y el motor expira por sí mismo los anteriores.
	if foe.flying or foe.pos.y < _air_floor(me, foe.pos.x) - 80.0 or me.is_webbed() or _air_close_threat(me, foe):
		air_landing = false
		air_land_retry = 90
		land_gap = 0
		return false
	var floor_y := _air_floor(me, air_land_x)
	_air_steer(inp, me, Vector2(air_land_x, floor_y - 36.0), dir)
	air_plan = "land"
	var safe_x := me.fight == null or not bool(me.fight.stage.get("custom_ground", false)) or (_floor_at(me, me.pos.x - 18.0) and _floor_at(me, me.pos.x + 18.0))
	if absf(air_land_x - me.pos.x) < 36.0 and safe_x and absf(floor_y - me.pos.y) < 100.0 and me.state != Fighter.S.ATTACK:
		land_taps = me._drop_taps
		if land_gap == 0:
			inp.down = true
			land_gap = 7
	return true


func _air_think(inp: Dictionary, me: Fighter, foe: Fighter, dist: float, _dy: float, dir: float) -> Dictionary:
	var target := _air_target_box(me, foe)
	var has_ranged := _air_ranged_slot(me) != ""
	air_strategy_t = maxi(0, air_strategy_t - 1)
	# Mantener una distancia durante varios ticks, aunque una ranura entre
	# en cooldown o el coste pase justo por el umbral de energía.
	if air_strategy_t == 0:
		air_strategy = "ranged" if has_ranged and (dist > 130.0 or me.guard_meter < 35.0) else "melee"
		air_strategy_t = 34
	var ranged := air_strategy == "ranged"
	var bullet := _air_projectile_threat(me, foe)
	var close := _air_close_threat(me, foe)
	var danger := bullet or close
	air_plan_t = maxi(0, air_plan_t - 1)
	var goal := _air_position(me, foe, target, dir, ranged)
	if me.state == Fighter.S.ATTACK:
		# No se cambia de táctica ni se encadenan poderes al azar durante
		# una preparación. El mismo ataque conserva su objetivo y dirección.
		var a: Dictionary = me.attack if me.attack != null else {}
		var current_ranged := _air_is_ranged(a)
		goal = _air_position(me, foe, target, dir, current_ranged, a)
		air_plan = "cast" if current_ranged else "strike"
		_air_steer(inp, me, goal, dir)
		_air_aim(inp, me, foe, a, dir)
		if me.uses_energy_beam() or me._using_heat():
			air_hold_frames += 1
			var hold_key := str(Fighter.SLOT_ACT.get(me.slot_in_use, "ulti")) + "_hold"
			var clash: bool = me.fight != null and me.fight.beam_clash_holds(me)
			# Sostener una emisión que conecta o choca; guardar recursos
			# si el rival la ha evitado o se protege durante mucho tiempo.
			var release := air_hold_frames >= 48 and (foe.state == Fighter.S.GUARD or not _air_attack_fits(me, foe, target, a, dir))
			inp[hold_key] = not release or clash
		if me.atk_connected and not current_ranged:
			var order := Fighter.CANCEL_ORDER.find(me.slot_in_use)
			for i in range(order + 1, Fighter.CANCEL_ORDER.size()):
				var combo: String = Fighter.CANCEL_ORDER[i]
				if me.can_use(combo) and _air_attack_fits(me, foe, target, me.data.slots[combo], dir):
					inp[Fighter.SLOT_ACT[combo]] = true
					_air_aim(inp, me, foe, me.data.slots[combo], dir)
					recent_attack = combo
					break
		return inp
	air_hold_frames = 0
	# Guardias breves con histéresis, no un escudo perpetuo. Frente a un
	# disparo se alternan desplazamientos verticales y defensa existente.
	if guard_t > 0 and me.can_guard_here() and me.guard_meter > 5.0 and not me.status.has("seal"):
		guard_t -= 1
		air_plan = "guard"
		inp.shield = true
		_air_steer(inp, me, me.pos, dir, false)
		return inp
	guard_t = 0
	if danger and air_dodge_cd == 0 and not me.motion_locked():
		air_landing = false
		air_land_retry = 90
		var learned := AITraining.defense_bias(str(me.base_data.get("id", "")), str(foe.base_data.get("id", "")))
		var defend := clampf(0.38 + threat_memory * 0.25 + learned * 0.09, 0.22, 0.8)
		var top_room := me.pos.y - (AIR_TOP + 12.0)
		var bottom_room := Game.GROUND_Y - 20.0 - me.pos.y
		if me.guard_meter > 18.0 and not me.status.has("seal") and (rng.randf() < defend or maxf(top_room, bottom_room) < 65.0):
			guard_t = rng.randi_range(8, 15)
			air_plan = "guard"
			air_dodge_cd = 20
			inp.shield = true
			_air_steer(inp, me, me.pos, dir, false)
			return inp
		var evade_up := me.pos.y >= foe.pos.y - 30.0
		if top_room < 72.0:
			evade_up = false
		elif bottom_room < 72.0:
			evade_up = true
		air_dodge_y = clampf(me.pos.y + (-115.0 if evade_up else 115.0), AIR_TOP + 12.0, Game.GROUND_Y - 20.0)
		air_plan = "evade"
		air_plan_t = 20
		air_dodge_cd = 34
	if air_plan == "evade" and air_plan_t > 0:
		_air_steer(inp, me, Vector2(me.pos.x - dir * 110.0, air_dodge_y), dir)
		return inp
	if me.state == Fighter.S.GUARD:
		# Soltar el botón es una acción real; se recupera control en el
		# siguiente tick, sin saltarse la salida del escudo.
		return inp
	if _air_land(inp, me, foe, dir):
		return inp
	# Salidas aéreas sostenidas, no aterrizar inmediatamente al alcanzar al
	# rival. Volver al suelo si conviene recuperar recursos o variar el ritmo.
	var low_resources := me.energy < me.energy_max * 0.18 or me.guard_meter < 18.0
	var long_sortie := air_age >= AIR_MAX_SORTIE
	if air_age >= AIR_MIN_SORTIE and air_land_retry == 0 and foe.grounded() and not foe.flying and not danger and ((low_resources and air_age >= 270) or long_sortie) and dist > 105.0:
		var preferred := me.pos.x
		if dist < 200.0:
			preferred = me.pos.x - dir * 75.0
		air_land_x = me.fight.stage_spawn_x(preferred) if me.fight != null else clampf(preferred, Game.STAGE_LEFT + 40.0, Game.STAGE_RIGHT - 40.0)
		air_landing = true
		land_gap = 0
		if _air_land(inp, me, foe, dir):
			return inp
	# Selección real de habilidades: respetar cooldown, coste y geometría.
	# Sobre todo, no lanzar un puñetazo por debajo de un objetivo que está
	# varios cuerpos más arriba, ni abandonar una distancia eficaz para rayos.
	var attack_slot := _best_attack(me, foe, dist, target.get_center().y - (me.pos.y - float(me.data.h) * 0.5), _foe_is_vulnerable(foe), true)
	if attack_slot != "":
		var a: Dictionary = me.data.slots[attack_slot]
		var ranged_attack := _air_is_ranged(a)
		air_plan = "cast" if ranged_attack else "strike"
		goal = _air_position(me, foe, target, dir, ranged_attack, a)
		_air_steer(inp, me, goal, dir)
		_air_aim(inp, me, foe, a, dir)
		inp[Fighter.SLOT_ACT[attack_slot]] = true
		recent_attack = attack_slot
		return inp
	air_plan = "space" if ranged else "close"
	_air_steer(inp, me, goal, dir)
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
	if source.form_character_id() == "superman" and source._using_heat():
		var points := source._heat_points()
		origin = points.start
		finish = points.end
		# El defensor no esquiva un rayo ficticio más allá de su extremo.
		for part in target.hurtbox_parts():
			if source.fight._ray_intersection(origin, finish, part.rect.grow(4.0)) != INF:
				return true
		return false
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
			return foe.attack.get("spawn", {}).get("targeted_strike", false) or dist < 390.0
		return dist < 320.0
	return foe.state == Fighter.S.WALK and dist < 110.0 and threat_memory > 0.55


func _foe_is_vulnerable(foe: Fighter) -> bool:
	if foe.state == Fighter.S.HIT:
		return true
	if foe.state == Fighter.S.ATTACK and foe.attack != null:
		return foe.atk_frame > int(foe.attack.get("startup", 0)) + int(foe.attack.get("active", 1))
	return foe.state == Fighter.S.GUARD and foe.guard_meter < 18.0


func _best_attack(me: Fighter, foe: Fighter, dist: float, dy: float, punish: bool = false, airborne: bool = false) -> String:
	var best_slot := ""
	var best_score := -INF
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		if not me.can_use(slot):
			continue
		var a: Dictionary = me.data.slots.get(slot, {})
		if a.is_empty():
			continue
		if airborne:
			var target := _air_target_box(me, foe)
			var dir := 1.0 if target.get_center().x >= me.pos.x else -1.0
			if not _air_attack_fits(me, foe, target, a, dir):
				continue
		# También en tierra: no elegir la visión de calor desde fuera del alcance real.
		if me.form_character_id() == "superman" and _air_is_heat(me, a):
			var target := _air_target_box(me, foe)
			var dir := 1.0 if target.get_center().x >= me.pos.x else -1.0
			if not _air_attack_fits(me, foe, target, a, dir):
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
		if airborne and not _air_is_ranged(a) and not a.has("ultimate_special"):
			score = maxf(score, 40.0)
		if not airborne and absf(dy) > 105.0 and kind != "projectile" and not a.has("beam_config"):
			score -= 28.0
		if a.get("spawn", {}).get("targeted_strike", false):
			score = 52.0 if foe.state != Fighter.S.KO and me.fight != null and me.fight.alive_count(me, a.id) == 0 else -100.0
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
