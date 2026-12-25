class_name ScriptRunner
extends RefCounted
## Intérprete acotado de los scripts de mods (reglas JSON: evento -> condiciones -> acciones).
## No ejecuta código arbitrario: solo un conjunto fijo de acciones, sin bucles ni
## recursión, con presupuesto de acciones por tick. Si un mod excede el presupuesto
## repetidamente, su script se desactiva y se registra el fallo.

const MAX_ACTIONS_PER_TICK := 1000
const MAX_VIOLATIONS := 5

var fight = null
var me = null
var rules: Array = []
var mod_id := ""
var cooldown := {}
var vars := {}
var actions_this_tick := 0
var tick_marker := -1
var violations := 0
var disabled := false
var total_actions := 0
var borrowed := false
var mirrored := false
var borrowed_phase := "base"


func _init(s, f, r: Array, id: String) -> void:
	fight = s
	me = f
	rules = r
	mod_id = id


func reset() -> void:
	cooldown.clear()
	vars.clear()
	actions_this_tick = 0
	tick_marker = -1


func tick() -> void:
	if disabled:
		return
	for k in cooldown.keys():
		cooldown[k] -= 1
		if cooldown[k] <= 0:
			cooldown.erase(k)
	fire("tick", {})


func fire(event: String, ctx: Dictionary) -> void:
	if disabled:
		return
	if fight.tick_count != tick_marker:
		tick_marker = fight.tick_count
		actions_this_tick = 0
	# Una forma elegida en el menú prevalece sobre una transformación automática
	# de arranque; el resto de acciones de la regla y las fases durante lucha siguen normales.
	var preserve_initial: bool = event == "round_start" and me.phase_id != "base"
	for i in range(rules.size()):
		var r: Dictionary = rules[i]
		if r.on != event:
			continue
		if event == "cast" and r.slot != "" and r.slot != ctx.get("slot", ""):
			continue
		if cooldown.has(i):
			continue
		if event == "tick" and (fight.tick_count - me.born_tick) % r.every != 0:
			continue
		if not _check(r.cond, ctx):
			continue
		if r.chance < 1.0 and fight.rng.randf() >= r.chance:
			continue
		for a in r["do"]:
			if preserve_initial and a.act == "phase":
				continue
			if actions_this_tick >= MAX_ACTIONS_PER_TICK:
				_violation("demasiadas acciones en un tick")
				return
			actions_this_tick += 1
			total_actions += 1
			fight.script_stats.actions += 1
			_do(a, event)
		if r.cooldown > 0:
			cooldown[i] = r.cooldown


func _violation(msg: String) -> void:
	violations += 1
	fight.script_stats.violations += 1
	fight.log_line("⚠ script de '%s': %s (%d/%d)" % [mod_id, msg, violations, MAX_VIOLATIONS])
	if violations >= MAX_VIOLATIONS:
		disabled = true
		fight.log_line("⛔ script de '%s' desactivado" % mod_id)
		CharDB.log_mod_error(mod_id, "Script desactivado en combate: " + msg)


func _check(c: Dictionary, ctx: Dictionary) -> bool:
	var ratio: float = me.health / me.max_health
	if c.has("hp_lt") and not (ratio < c.hp_lt):
		return false
	if c.has("hp_gt") and not (ratio > c.hp_gt):
		return false
	if c.has("phase_is") and (borrowed_phase if borrowed else me.phase_id) != c.phase_is:
		return false
	if c.has("attack_id") and str(ctx.get("attack_id", "")) != c.attack_id:
		return false
	if c.has("energy_gte") and me.energy < c.energy_gte:
		return false
	if c.has("combo_gte") and int(ctx.get("combo", 0)) < c.combo_gte:
		return false
	if c.has("airborne") and (me.grounded() == c.airborne):
		return false
	if c.has("enemy_dist_lt") or c.has("enemy_dist_gt"):
		if me.opp == null:
			return false
		var d := absf(me.opp.pos.x - me.pos.x)
		if c.has("enemy_dist_lt") and not (d < c.enemy_dist_lt):
			return false
		if c.has("enemy_dist_gt") and not (d > c.enemy_dist_gt):
			return false
	if c.has("has_status") and not me.status.has(c.has_status):
		return false
	if c.has("enemy_has_status"):
		if me.opp == null or not me.opp.status.has(c.enemy_has_status):
			return false
	if c.has("var_gte"):
		var vg: Array = c.var_gte
		if float(vars.get(vg[0], 0.0)) < float(vg[1]):
			return false
	return true


func _do(a: Dictionary, event: String = "") -> void:
	var target = me
	if a.get("target", "self") == "enemy":
		target = me.opp
		if target == null:
			return
		# Protección inicial contra alteraciones hostiles directas, también sin impacto.
		if target.round_protection > 0 and a.act in ["damage", "status", "knockback", "portal", "corrupt", "disguise", "visual_form", "set_skin", "copy_skill", "restore_visual"]:
			return
	if mirrored:
		var permission := str(CharDB.SCRIPT_ACTIONS.get(a.act, ""))
		if permission != "" and not me.base_data.get("permissions", []).has(permission):
			return
	if borrowed:
		# Cada acción prestada conserva los permisos del receptor. El origen es
		# una regla JSON ya validada; nunca se instala el script del rival.
		var need: String = str(CharDB.SCRIPT_ACTIONS.get(a.act, ""))
		if need != "" and not me.base_data.get("permissions", []).has(need):
			return
		if a.act == "phase":
			if me.apply_borrowed_phase(str(a.to)):
				borrowed_phase = str(a.to)
			return
		if a.act == "set_skin":
			# La pose se selecciona en el repertorio visual de Kirby.
			return
		if a.act == "copy_skill":
			# Reemplazo acotado de la misma habilidad, sin copiar scripts recursivamente.
			if target == me:
				me.borrowed_copy_action(int(a.duration))
			return
		if a.act == "disguise" and target == me:
			return
	# Legacy domain scripts previously froze the entire simulation on cast
	# and injected zero-knockback HIT before a rival could declare a clash.
	# The domain entity owns this lock now. Other techniques are unchanged.
	if me.attack != null and me.attack.get("spawn", {}).get("domain", false):
		if a.act == "timestop" or (a.act == "knockback" and a.get("target", "self") == "enemy" and float(a.x) == 0.0 and float(a.y) == 0.0):
			return
	match a.act:
		"heal":
			me.health = minf(me.max_health, me.health + a.amount)
		"energy":
			me.energy = clampf(me.energy + a.amount, 0.0, me.energy_max)
		"damage":
			fight.damage_direct(me, target, [{"type": a.type, "amount": float(a.amount) * (me.mirror_factor if mirrored else 1.0)}], [], true)
		"status":
			target.add_status(a.type, a.duration, a.strength)
		"knockback":
			if target == me:
				me.vel.x += me.facing * a.x
				me.vel.y += a.y
			else:
				var dir := 1 if target.pos.x >= me.pos.x else -1
				target.start_hit(12, Vector2(a.x * dir, a.y))
		"teleport":
			var origin: Vector2 = me.pos
			if a.mode == "behind_enemy":
				if me.opp != null:
					me.pos.x = clampf(me.opp.pos.x - me.opp.facing * 70.0, Game.STAGE_LEFT, Game.STAGE_RIGHT)
			else:
				me.pos.x = clampf(me.pos.x + me.facing * a.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
			fight.resolve_solid_motion(me, origin)
			me.sync_node()
		"phase":
			me.set_phase(a.to)
		"timestop":
			fight.start_timestop(me, a.frames)
		"add_var":
			vars[a.name] = clampf(float(vars.get(a.name, 0.0)) + a.amount, -999.0, 999.0)
		"heal_percent":
			target.health = minf(target.max_health, target.health + target.max_health * a.amount)
		"heal_all":
			fight.heal_all(a.amount, me)
		"heal_area":
			fight.heal_area(me.pos, a.radius, a.amount, me)
		"set_background":
			fight.set_stage_theme(a.theme)
		"shake_zone":
			fight.shake_zone(me.pos, a.radius, a.strength, a.frames)
		"break_structure":
			fight.break_structure(me.pos, a.radius)
		"spawn_structure":
			fight.spawn_structure(me, a.w, a.h, a.hp, a.duration)
		"visual_form":
			target.apply_visual_form(a.style, a.tint, a.scale, a.duration)
		"copy_skill":
			target.copy_skill_from(me.opp, a.slot, a.duration)
		"set_skin":
			target.set_visual_skin(a.skin, a.duration)
		"corrupt":
			target.apply_corruption(a.style, a.level, a.duration)
		"disguise":
			target.disguise_with(me, a.duration)
		"restore_visual":
			target.restore_visual()
		"afterimage":
			fight.add_afterimages(target, a.count, a.duration, a.color)
		"portal":
			fight.portal_teleport(target, me, a.mode, a.x)
		"cinematic":
			fight.start_cinematic(a.frames, a.title, me, a, event == "cast")
		"cinematic_cancel":
			fight.cancel_cinematic(me)
		"visual_event":
			fight.emit_visual_event(target.pos + Vector2(a.offset_x, a.offset_y), a.event, a.color, a.size, a.duration)
		"particles":
			fight.emit_particles(target.pos + Vector2(a.offset_x, a.offset_y), a.color, a.count, a.life, a.speed, a.gravity, a.size, a.spread)
		"aura":
			fight.add_aura(target, a.color, a.radius, a.intensity, a.duration, a.pulse)
		"shockwave":
			fight.emit_shockwave(target.pos + Vector2(a.offset_x, a.offset_y), a.color, a.radius, a.duration, a.thickness)
