class_name Relay
extends RefCounted
## Modo 3 contra 3 por relevos. f1/f2 de la pelea son siempre los luchadores en
## el campo; los compañeros esperan fuera conservando vida, ulti, fase y escudo.

const SIZE := 3
const SWAP_COOLDOWN := 90      # 1,5 s entre relevos voluntarios
const ENTRY_INVULN := 30
const KO_DELAY := 60           # tiempo que se ve la caída antes de que entre otro
const RECOVERABLE := 0.5       # parte del daño que se recupera esperando
const RECOVERY_PER_TICK := 0.02 / 60.0 # 2 % de la vida máxima por segundo

var fight = null
var teams: Array = [[], []]
var cooldown := [0, 0]
var ko_wait := [0, 0]


static func enabled() -> bool:
	return Game.relay and Game.mode in ["versus", "npc", "ai_vs_ai"] and not Game.tutorial_active


## Completa un equipo hasta tres con luchadores al azar (sin repetir si alcanza).
static func fill(picks: Array, ids: Array) -> Array:
	var out: Array = picks.filter(func(p): return ids.has(p.id)).slice(0, SIZE)
	while out.size() < SIZE:
		var used: Array = out.map(func(p): return p.id)
		var free: Array = ids.filter(func(id): return not used.has(id))
		if free.is_empty():
			free = ids
		var id: String = free[randi() % free.size()]
		out.append({"id": id, "skin": str(CharDB.get_character(id).skins[0].id), "color": "", "phase": "base"})
	return out


func reset() -> void:
	cooldown = [0, 0]
	ko_wait = [0, 0]
	for side in 2:
		for f in teams[side]:
			f.relay_pool = 0.0
			f.relay_last_hp = f.health
			f.relay_entered = false


func active(side: int) -> Fighter:
	return fight.f1 if side == 0 else fight.f2


## Compañeros en espera, en el orden fijo del equipo.
func bench(side: int) -> Array:
	return teams[side].filter(func(f): return f != active(side))


func alive(f: Fighter) -> bool:
	return f.health > 0.0


func team_ratio(side: int) -> float:
	var total := 0.0
	for f in teams[side]:
		total += maxf(0.0, f.health) / f.max_health
	return total / teams[side].size()


func can_swap(side: int, target: Fighter) -> bool:
	var out := active(side)
	return cooldown[side] == 0 and target != out and alive(target) and alive(out) \
		and out.state in [Fighter.S.IDLE, Fighter.S.WALK, Fighter.S.AIR, Fighter.S.GUARD] \
		and not out.carrying_arc() and out.lift_ticks == 0 and not out.status.has("webbed") \
		and not fight.domain_locked(out) and fight.freeze_t == 0 and fight.beam_clash.is_empty()


func tick(inputs: Array) -> void:
	for side in 2:
		var on := active(side)
		var lost := on.relay_last_hp - on.health
		if lost > 0.0:
			on.relay_pool += lost * RECOVERABLE
		elif lost < 0.0: # una curación ya recuperó parte
			on.relay_pool = minf(on.relay_pool, on.max_health - on.health)
		on.relay_last_hp = on.health
		for f in bench(side):
			for key in f.cooldowns.keys():
				f.cooldowns[key] = maxi(0, int(f.cooldowns[key]) - 1)
			if alive(f) and f.relay_pool > 0.0:
				var gain := minf(f.relay_pool, minf(f.max_health * RECOVERY_PER_TICK, f.max_health - f.health))
				f.health += gain
				f.relay_pool = f.relay_pool - gain if gain > 0.0 else 0.0
				f.relay_last_hp = f.health
		if cooldown[side] > 0:
			cooldown[side] -= 1
		if ko_wait[side] > 0:
			ko_wait[side] -= 1
			if ko_wait[side] == 0:
				for f in bench(side):
					if alive(f):
						_enter(side, f)
						break
			continue
		for i in 2:
			if bool(inputs[side].get("swap%d" % (i + 1), false)):
				var mates := bench(side)
				if i < mates.size() and can_swap(side, mates[i]):
					_enter(side, mates[i])
					cooldown[side] = SWAP_COOLDOWN
				break


## La CPU releva cuando va muy tocada y alguien del banquillo está mejor.
func cpu_choice(side: int, inp: Dictionary) -> void:
	var on := active(side)
	var mine := on.health / on.max_health
	if mine > 0.4:
		return
	var mates := bench(side)
	for i in mates.size():
		if can_swap(side, mates[i]) and mates[i].health / mates[i].max_health > mine + 0.2:
			if fight.rng.randf() < 0.02:
				inp["swap%d" % (i + 1)] = true
			return


## Se llama cuando la ronda iba a terminar. true = todavía hay relevos.
func holds_round() -> bool:
	var fallen := []
	for side in 2:
		if not alive(active(side)):
			if not bench(side).any(alive):
				return false
			fallen.append(side)
	if fallen.is_empty():
		return false # fin por tiempo
	for side in fallen:
		var f := active(side)
		if f.state != Fighter.S.KO:
			f.ko(-f.facing)
		if not alive(f) and ko_wait[side] == 0:
			ko_wait[side] = KO_DELAY
	fight.snap_defeated = 0
	return true


func _enter(side: int, inn: Fighter) -> void:
	var out := active(side)
	fight.cancel_cinematic()
	if out.random_phase_active:
		out.finish_random_phase()
	if out.roster_mirror_t > 0:
		out.end_roster_mirror()
	out.attack = null
	out.buffer.clear()
	out.vel = Vector2.ZERO
	out.flying = false
	out.dash_t = 0
	out.stun = 0
	out.combo_t = 0
	out.status.erase("webbed")
	out.visible = false
	if alive(out):
		out.state = Fighter.S.IDLE
	# Sus invocaciones y campos se van con él; los objetos del mapa se quedan.
	for e in fight.entities.duplicate():
		if e.owner == out and not e.has("prop"):
			fight._discard_entity(e)
	fight.ultimate_fields = fight.ultimate_fields.filter(func(field): return field.owner != out)

	var x := clampf(out.pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	var y := out.pos.y
	if y > float(fight.stage.get("fall_y", 850.0)) - 1.0 or not alive(out):
		x = fight.stage_spawn_x(x)
		y = fight.stage_spawn_y(x)
	inn.pos = Vector2(x, y)
	inn.vel = Vector2.ZERO
	inn.facing = out.facing
	inn.attack = null
	inn.buffer.clear()
	inn.jump_buf = 0
	inn.npc_focus = {}
	inn.invuln = maxi(inn.invuln, ENTRY_INVULN)
	inn.state = Fighter.S.IDLE if inn.grounded() else Fighter.S.AIR
	inn.visible = true
	inn.modulate.a = 1.0
	if side == 0:
		fight.f1 = inn
	else:
		fight.f2 = inn
	for s in 2:
		for f in teams[s]:
			f.opp = active(1 - s)
	inn.relay_last_hp = inn.health
	inn.sync_node()
	fight.emit_particles(inn.pos - Vector2(0, inn.data.h * 0.5), Color("#9fe8ff"), 24, 30, 4.0, 0.05, 4.0, TAU)
	if not inn.relay_entered:
		inn.relay_entered = true
		fight.fire(inn, "round_start", {})
