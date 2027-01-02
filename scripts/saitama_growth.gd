class_name SaitamaGrowth
extends RefCounted
## Fuerza nominal del rival, una utilización máxima de cada una de las cuatro
## ranuras activas. Nunca se ejecuta el código del rival para medirlo ni se
## modifica su kit. El presupuesto se cachea por arsenal/fase efectivos.
##
## Saitama: A1/A2/A3 reciben D/12 a los 30 s, con curva cuadrática de ticks de
## combate; la definitiva porcentual NO recibe daño adicional. Las tres
## ranuras suman D/4 al alcanzar ese punto de la curva. Garou cósmico usa
## D/15 por ranura (D/5 total), únicamente desde su transformación.
## El bonus pertenece a
## un uso completo, no a cada contacto de un combo.
const SCALE_TICKS := 1800
const MAX_TICKS := 216000 # una hora activa; protección para partidas infinitas
const MAX_POTENTIAL := 100000000.0 # techo numérico, no de balance corriente
const BASICS := ["ataque_1", "ataque_2", "ataque_3"]
const ALL_SLOTS := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
const DOTS := ["burn", "poison", "bleed"]

var divisor := 12.0
var ticks := 0
var budget := 0.0
var last_budget := 0.0
# Al perder un asalto, la mitad del potencial de inicio del siguiente se
# divide entre los tres ataques básicos; no se acumula entre asaltos.
var comeback_active := false
var comeback_budget := 0.0
var _key := ""
var last_slots: Dictionary = {}


func reset() -> void:
	ticks = 0
	budget = 0.0
	last_budget = 0.0
	comeback_active = false
	comeback_budget = 0.0
	_key = ""
	last_slots.clear()


static func extra(total: float, elapsed_ticks: int, slot: String) -> float:
	if not BASICS.has(slot):
		return 0.0
	var elapsed := float(clampi(elapsed_ticks, 0, MAX_TICKS)) / float(SCALE_TICKS)
	return clampf(total, 0.0, MAX_POTENTIAL) / 12.0 * elapsed * elapsed


func activate_comeback() -> void:
	comeback_active = true
	comeback_budget = last_budget


func bonus(slot: String) -> float:
	if not BASICS.has(slot):
		return 0.0
	var recovery := comeback_budget / 6.0 if comeback_active else 0.0
	return recovery + extra(budget, ticks, slot) * 12.0 / divisor


func sync(opponent, target_hp: float, advance: bool = false) -> void:
	if not is_instance_valid(opponent) or opponent.health <= 0.0:
		return
	# Palito tiene ranuras potenciadas por otro luchador: medir su kit
	# original evita que ambas adaptaciones se realimenten. Saitama aplica
	# su extra a la copia de ataque, nunca a data.slots, incluso en espejo.
	var nominal: Dictionary = opponent.base_data if opponent.palito_adaptive and not opponent.mirror_active else opponent.data
	if nominal.is_empty():
		return
	var context := _context(opponent, nominal, target_hp)
	var parts: Array = [context.form, context.phase, str(context.get("borrowed_phase", "")),
		str(context.get("copied_slot", "")), str(context.get("borrowed_id", "")),
		context.energy, context.mult, context.script_mult, target_hp]
	for slot in ALL_SLOTS:
		var move: Dictionary = nominal.get("slots", {}).get(slot, {})
		# La oferta aleatoria actual no cambia el presupuesto de una ranura:
		# analizar todas sus variantes una vez y elegir la más potente.
		var cycle: Array = move.get("cycle", [])
		parts.append(hash(cycle) if not cycle.is_empty() else hash(move))
	parts.append(hash(context.rules))
	var signature := str(parts)
	if signature != _key:
		_key = signature
		last_slots = slot_potentials(nominal.get("slots", {}), context)
		last_budget = 0.0
		for slot in ALL_SLOTS:
			last_budget += float(last_slots.get(slot, 0.0))
		last_budget = clampf(last_budget, 0.0, MAX_POTENTIAL)
		budget = maxf(budget, last_budget)
	if advance:
		ticks = mini(ticks + 1, MAX_TICKS)


static func _context(opponent, data: Dictionary, target_hp: float) -> Dictionary:
	var rules: Array = data.get("scripts", [])
	if opponent.runner != null and not opponent.runner.disabled:
		rules = opponent.runner.rules
	return {"form": opponent.form_character_id(), "phase": str(opponent.phase_id),
		"borrowed_phase": str(opponent.borrowed_phase_id), "copied_slot": str(opponent.copied_slot),
		"borrowed_id": str(opponent.borrowed_attack_id), "energy": float(opponent.energy_max),
		"mult": float(opponent.borrowed_stats.get("damage_factor", 1.0)),
		"script_mult": float(opponent.mirror_factor) if opponent.mirror_active else 1.0,
		"target_hp": target_hp, "rules": rules, "script_meter": data.get("script_meter", {})}


static func slot_potentials(slots: Dictionary, context: Dictionary) -> Dictionary:
	var out := {}
	for slot in ALL_SLOTS:
		var offered: Dictionary = slots.get(slot, {})
		var variants: Array = offered.get("cycle", [])
		var best := 0.0
		if variants.is_empty():
			best = move_potential(offered, slot, context)
		else:
			for variant in variants:
				best = maxf(best, move_potential(variant, slot, context))
		out[slot] = best
	return out


static func raw_amount(damage: Array) -> float:
	var total := 0.0
	for part in damage:
		if part is Dictionary:
			total += maxf(0.0, float(part.get("amount", 0.0)))
	return total


static func _pulse_count(frames: int, cadence: int) -> int:
	return ceili(float(maxi(0, frames)) / float(maxi(1, cadence)))


static func _heat(move: Dictionary, slot: String, context: Dictionary) -> bool:
	return not move.has("beam_config") and (bool(move.get("_copy_heat", false)) or (str(context.get("form", "")) == "superman" and slot == "ataque_2"))


## Pulsos y ventana temporal nominal sin resistencia ni parry del defensor.
static func attack_window(move: Dictionary, slot: String, context: Dictionary = {}) -> Dictionary:
	if move.is_empty():
		return {"contacts":0, "cadence":1, "span":0, "extra_melee":0.0}
	var active := maxi(1, int(move.get("active", 1)))
	var cadence := maxi(1, int(move.get("rehit", 1)))
	var count := mini(maxi(1, int(move.get("max_hits", 1))), _pulse_count(active, cadence))
	var span := maxi(0, (count - 1) * cadence)
	var extra_melee := 0.0
	var special := str(move.get("ultimate_special", ""))
	var kind := str(move.get("kind", "melee"))
	if special == "chronoprison":
		# La prisión congela; no ejecuta sus componentes de daño declarados.
		count = 0
	elif special in ["serious_punch", "planetary_blast", "mental_betrayal", "snap"]:
		count = 1
	elif special == "meteor_rain":
		# La tormenta tiene 10x10 rocas, pero una sola conexión por
		# METEOR_CONTACT_GAP=12 ticks, ventana de campo+proyectiles acotada.
		cadence = 12
		var lifetime := maxi(82, int(move.get("projectile", {}).get("lifetime", 82)))
		var meteor_span := 90 + lifetime - 1 # última salva t91, vida finita
		count = mini(100, 1 + floori(float(meteor_span) / float(cadence)))
		span = (count - 1) * cadence
	elif special in ["illusions", "soul_drain"] or kind == "spawn":
		var spawn: Dictionary = move.get("spawn", {})
		var entity := str(spawn.get("entity", ""))
		var copies := mini(int(spawn.get("count", 1)), int(spawn.get("max_alive", 1)))
		var last := int(spawn.get("duration", 1)) - (0 if spawn.get("domain", false) else 1)
		var first := maxi(1, int(spawn.get("arm", 0)))
		cadence = maxi(1, int(spawn.get("interval", 1)))
		if spawn.get("fighter_ai", false):
			copies = mini(copies, 2 if spawn.get("persistent", false) else 3)
			first += 10 # startup=10 de Fighter._setup_ally
			cadence += 32 # startup10+active6+recovery16 antes del cooldown
		if entity == "barrier" or spawn.get("hex", false) or last < first:
			count = 0
		elif entity == "trap":
			count = copies
			span = 0
		elif spawn.has("ray"):
			var ray: Dictionary = spawn.ray
			var charge := maxi(1, int(ray.get("charge", 1)))
			var duration := maxi(1, int(ray.get("duration", 1)))
			var recovery := maxi(1, int(ray.get("cooldown", 1)))
			var cycle := maxi(1, charge + duration + recovery - 2)
			count = 0
			var end_last := 0
			var ready := first + charge - 1
			# Un único uso de invocación persistente se valora en su ventana
			# declarada de duración, no en una vida futura infinita.
			while ready <= last:
				var fire_ticks := mini(duration, last - ready + 1)
				var pulses := _pulse_count(fire_ticks, cadence)
				count += pulses * copies
				end_last = ready + (pulses - 1) * cadence
				var melee: Dictionary = ray.get("melee", {})
				if not melee.is_empty() and fire_ticks == duration:
					var free_ticks := mini(recovery - 1, last - (ready + duration) + 1)
					var swing := maxi(1, int(melee.get("frames", 18)))
					var interval := maxi(swing, int(melee.get("interval", 40)))
					if free_ticks > floori(float(swing) / 2.0):
						var hits := 1 + floori(float(free_ticks - floori(float(swing) / 2.0) - 1) / float(interval))
						extra_melee += float(hits * copies) * float(melee.get("damage", 0.0))
				ready += cycle
			span = maxi(0,end_last - (first + charge - 1))
		else:
			count = (1 + floori(float(last - first) / float(cadence))) * copies
			span = floori(float(last - first) / float(cadence)) * cadence
	elif _heat(move, slot, context):
		# Calor clásico: frame0 gratuito y cada 15 frames. Resta 0.5/tick;
		# regenera pasivamente .025% del máximo, también en startup.
		cadence = 15
		if move.get("_copy_heat", false):
			active = 121 # copia permite hasta _heat_frame=120 inclusive
		else:
			var maximum := maxf(1.0,float(context.get("energy", 100.0)))
			var regen := maximum * 0.00025
			var reserve := minf(maximum, maxf(0.0,maximum - float(move.get("cost",0.0))) + regen * float(int(move.get("startup",0)) + 1))
			var paid := floori((reserve + 0.000001) / maxf(0.000001,0.5 - regen))
			# Si hay ganancia declarada por pulso, puede prolongar el calor:
			# simular solo la barra, sin ejecutar combate ni scripts. Una
			# emisión sin consumo neto se limita a 60s (caso no estándar).
			if float(move.get("gain",0.0)) > 0.0:
				var energy := minf(maximum, reserve + float(move.gain))
				paid = 0
				while paid < 3600:
					energy = minf(maximum,energy + regen)
					if energy + 0.000001 < 0.5:
						break
					energy -= 0.5
					paid += 1
					if paid % cadence == 0:
						energy = minf(maximum,energy + float(move.gain))
			active = paid + 1
		count = _pulse_count(active, cadence)
		span = (count - 1) * cadence
	elif move.has("beam_config"):
		var beam: Dictionary = move.beam_config
		cadence = maxi(cadence, int(beam.get("interval", 1)))
		if beam.has("energy_per_tick"):
			active = floori((float(context.get("energy",100.0)) + 0.000001) / maxf(0.01,float(beam.energy_per_tick)))
			count = _pulse_count(active,cadence) # max_hits no limita energía continua
		else:
			count = mini(maxi(1,int(move.get("max_hits",1))),_pulse_count(active,cadence))
		span = maxi(0,(count - 1) * cadence)
	elif kind == "projectile":
		# Cada proyectil puede contactar al mismo rival una sola vez; ráfaga
		# cuenta sus proyectiles, no vuelve a multiplicar por max_hits.
		count = maxi(1,int(move.get("projectile",{}).get("burst_count",1)))
		span = 0
		cadence = 1
	elif move.has("arc_slam"):
		count = 1
		span = 0
	return {"contacts":maxi(0,count),"cadence":cadence,"span":span,"extra_melee":extra_melee}


static func _rule_matches(rule: Dictionary, move: Dictionary, slot: String, context: Dictionary) -> bool:
	if float(rule.get("chance",1.0)) <= 0.0 or (str(rule.get("slot","")) != "" and str(rule.slot) != slot):
		return false
	var condition: Dictionary = rule.get("cond",{})
	if condition.has("attack_id") and str(condition.attack_id) != str(move.get("id","")):
		return false
	var phase := str(context.get("borrowed_phase","base")) if str(context.get("copied_slot","")) == slot else str(context.get("phase","base"))
	if condition.has("phase_is") and str(condition.phase_is) != phase:
		return false
	return true


static func _dot_cost(effects: Array, span: int) -> float:
	var dots := {}
	for effect in effects:
		var t := str(effect.get("type",""))
		if DOTS.has(t):
			var previous: Dictionary = dots.get(t,{"duration":0,"strength":0.0})
			previous.duration = maxi(int(previous.duration),int(effect.get("duration",0)))
			previous.strength = maxf(float(previous.strength),float(effect.get("strength",0.0)))
			dots[t] = previous
	var total := 0.0
	# Un estado del mismo tipo se renueva, no se multiplica por contacto.
	for t in dots:
		var dot: Dictionary = dots[t]
		total += float(floori(float(int(dot.duration)+span)/30.0))*float(dot.strength)
	return total


static func move_potential(move: Dictionary, slot: String, context: Dictionary) -> float:
	if move.is_empty():
		return 0.0
	var window := attack_window(move,slot,context)
	var hits: int = window.contacts
	var raw := raw_amount(move.get("damage",[]))
	var special := str(move.get("ultimate_special",""))
	var hp := maxf(1.0,float(context.get("target_hp",2500.0)))
	if special == "serious_punch":
		raw = hp * 0.5
	elif special == "planetary_blast":
		var listed: Array = move.get("damage",[])
		raw = maxf(float(listed[0].get("amount",0.0)) if not listed.is_empty() else 0.0, hp*0.34+float(move.get("blast_bonus",0.0)))
	elif special == "snap":
		raw = hp
	var direct := raw * float(hits) + float(window.extra_melee)
	# Las contras y la descarga de guardia tienen multiplicadores
	# declarados. Un presupuesto nominal mide su máximo uso posible.
	if int(move.get("counter",0)) > 0:
		direct *= maxf(1.0,float(move.get("counter_mult",1.0)))
	if str(context.get("script_meter",{}).get("energy_guard_slot","")) == slot:
		direct *= 2.0
	var might := 0.0
	var dots: Array = move.get("effects",[]).duplicate(true) if hits > 0 else []
	for e in move.get("self_effects",[]):
		if str(e.get("type","")) == "might":
			might = maxf(might,float(e.strength))
	# Solo efectos vinculados a un uso; excluye daño ambiental/tick
	# independiente, hurto o repeticiones hipotéticas de reglas indefinidas.
	var scripts := 0.0
	for rule in context.get("rules",[]):
		if not _rule_matches(rule,move,slot,context):
			continue
		var event := str(rule.get("on",""))
		var executions := 0
		if event == "cast":
			executions = 1
		elif event == "hit":
			var threshold := maxi(1,ceili(float(rule.get("cond",{}).get("combo_gte",1))))
			executions = maxi(0,hits-threshold+1)
			var cooldown := int(rule.get("cooldown",0))
			if cooldown > 0:
				executions = mini(executions,1+floori(float(window.span)/float(cooldown)))
		for action in rule.get("do",[]):
			var act := str(action.get("act",""))
			var target := str(action.get("target","self"))
			if target == "enemy" and executions > 0:
				if act == "damage":
					scripts += float(action.get("amount",0.0))*float(executions)*float(context.get("script_mult",1.0))
				elif act == "status" and DOTS.has(str(action.get("type",""))):
					dots.append(action)
			elif target == "self" and act == "status" and str(action.get("type","")) == "might" and (executions > 0 or event in ["tick","round_start"]):
				might = maxf(might,float(action.get("strength",0.0)))
	var multiplier := maxf(0.0,float(context.get("mult",1.0)))
	if special in ["serious_punch","snap"]:
		# El golpe serio y el chasquido tienen regla fija, no escala might.
		multiplier = 1.0
		might = 0.0
	var result := (direct + scripts) * multiplier * (1.0 + might) + _dot_cost(dots, int(window.span))
	return clampf(result,0.0,MAX_POTENTIAL) if is_finite(result) else MAX_POTENTIAL


func add_to_move(move: Dictionary, slot: String) -> void:
	var amount := bonus(slot)
	if amount <= 0.0 or not BASICS.has(slot):
		return
	# El combo consecutivo de Saitama tiene ocho impactos. Repartir el
	# extra una sola vez entre los contactos máximos de ese uso.
	var hits := maxi(1,int(attack_window(move,slot).contacts))
	var each := amount / float(hits)
	var list: Array = move.get("damage",[])
	if list.is_empty():
		return
	list[0].amount = float(list[0].get("amount",0.0)) + each
	move["_saitama_growth_bonus"] = amount
	move["_saitama_growth_per_hit"] = each
