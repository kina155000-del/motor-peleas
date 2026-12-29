class_name StageProps
extends RefCounted
## Objetos de calle (carros, paredes, edificios) y la "cinta" que se desplaza.
## Los objetos son bloques sólidos normales de FightScreen.entities: chocan,
## se pueden pisar, frenan disparos y reciben golpes. Los carros se empujan y se
## lanzan; paredes y edificios son fijos y, al romperse, dejan escombros que sí
## se pueden lanzar. Aquí están esas reglas, las caídas y los golpes.
##
## La cinta no usa cámara: la simulación sigue en la pantalla de 1280 y, al
## avanzar, todo el mundo (luchadores, objetos, disparos) se corre a la vez.

const KINDS := {
	"car": {"w": 186.0, "h": 86.0, "hp": 480.0, "mass": 2.0, "color": "#d8433f"},
	"wall": {"w": 58.0, "h": 176.0, "hp": 400.0, "mass": 1.6, "color": "#b8663f"},
	"building": {"w": 168.0, "h": 292.0, "hp": 1000.0, "mass": 4.0, "color": "#8593ab"},
	# Trozo suelto: no estorba ni se rompe a golpes; solo sirve para lanzarlo.
	"rubble": {"w": 46.0, "h": 34.0, "hp": 1.0, "mass": 0.8, "color": "#a9a29a"},
}
const STATIC := ["wall", "building"]   # ni se empujan ni se lanzan
const CHUNKS := {"wall": 3, "building": 5}
const MAX_RUBBLE := 24
const HIT_PER_MASS := 90.0      # daño de un objeto lanzado, por unidad de masa
const THROW_REACH := 34.0
const FLY_SPEED := 4.0          # más rápido que esto golpea y deja de ser sólido
const MAX_STEP := 8.0
const DEAD_ZONE := 90.0
const CAR_COLORS := ["#d8433f", "#3f7fd8", "#e0b13a", "#48a86a", "#8a5fc7", "#d9dde6"]
const MAX_ALIVE := 10
const DROP_EVERY := [360, 600]   # ticks entre obstáculos nuevos (6 a 10 s)


static func spawn(fight) -> void:
	var stage: Dictionary = fight.stage
	fight.scroll_x = maxf(0.0, (float(stage.get("scroll_length", 1280.0)) - 1280.0) * 0.5)
	stage["scroll_x"] = fight.scroll_x
	stage["rubble"] = [] # cada ronda empieza con la calle limpia
	fight.pending_chunks.clear()
	# Misma semilla de combate, misma calle: las repeticiones no cambian.
	fight.props_rng.seed = hash([fight.match_seed, fight.round_no, "props"])
	fight.props_next = fight.props_rng.randi_range(DROP_EVERY[0], DROP_EVERY[1])
	var items: Array = _random_layout(fight) if bool(stage.get("random_props", false)) else stage.get("props", [])
	for item in items:
		var color := Color(str(item.get("color", KINDS[item.kind].color)))
		_add(fight, item.kind, Vector2(float(item.x) - fight.scroll_x, Game.GROUND_Y), color)


static func _add(fight, kind: String, at: Vector2, color: Color) -> Dictionary:
	var def: Dictionary = KINDS[kind]
	var spec := {"hp": def.hp, "arm": 0, "interval": 60, "range": 0.0, "speed": 0.0, "projectile": {}, "color": color,
		"invulnerable": kind == "rubble"}
	var atk := {"id": "objeto_escenario", "damage": [], "effects": [], "hitstun": 1, "knockback": Vector2.ZERO, "color": color, "slot": "ambiente"}
	fight._entity_seq += 1
	var e := {"seq": fight._entity_seq, "owner": fight.f1, "atk": atk, "atk_id": "objeto_escenario",
		"kind": "barrier", "spec": spec, "pos": at, "w": def.w, "h": def.h, "life": 999999, "persistent": true,
		"solid": true, "stackable": false, "hp": def.hp, "t": 0, "cd": 0, "dir": 1, "melee_cd": 0, "flash": 0,
		"color": color, "anim": null, "prop": kind, "mass": def.mass, "vel": Vector2.ZERO, "last_hp": def.hp, "thrower": null}
	fight.entities.append(e)
	return e


static func _random_kind(rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	return "car" if roll < 0.5 else ("wall" if roll < 0.8 else "building")


static func _random_color(rng: RandomNumberGenerator, kind: String) -> Color:
	if kind == "car":
		return Color(CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)])
	var base := Color(str(KINDS[kind].color))
	return Color.from_hsv(fposmod(base.h + rng.randf_range(-0.06, 0.06), 1.0), base.s, base.v)


## Obstáculos repartidos por toda la cinta, dejando libres las dos salidas.
static func _random_layout(fight) -> Array:
	var rng: RandomNumberGenerator = fight.props_rng
	var length := float(fight.stage.get("scroll_length", 1280.0))
	var out: Array = []
	var x := rng.randf_range(160.0, 320.0)
	while x < length - 140.0:
		var kind := _random_kind(rng)
		var room: float = float(KINDS[kind].w) * 0.5 + 80.0
		var on_screen: float = x - fight.scroll_x
		if absf(on_screen - 430.0) > room and absf(on_screen - 850.0) > room:
			out.append({"kind": kind, "x": x, "color": _random_color(rng, kind).to_html(false)})
		x += rng.randf_range(300.0, 520.0)
	return out


## De vez en cuando cae un carro o una pared nueva, lejos de los luchadores.
static func _drop(fight) -> void:
	if not bool(fight.stage.get("random_props", false)):
		return
	fight.props_next -= 1
	if fight.props_next > 0:
		return
	var rng: RandomNumberGenerator = fight.props_rng
	fight.props_next = rng.randi_range(DROP_EVERY[0], DROP_EVERY[1])
	var props := _props(fight).filter(func(e): return e.prop != "rubble")
	if props.filter(func(e): return e.pos.x > -200.0 and e.pos.x < 1480.0).size() >= MAX_ALIVE:
		return
	var kind := "car" if rng.randf() < 0.6 else "wall"
	var width: float = KINDS[kind].w
	for attempt in range(12):
		var x := rng.randf_range(width * 0.5 + 20.0, 1260.0 - width * 0.5)
		if absf(x - fight.f1.pos.x) < width * 0.5 + 150.0 or absf(x - fight.f2.pos.x) < width * 0.5 + 150.0:
			continue
		if props.any(func(e): return absf(e.pos.x - x) < (float(e.w) + width) * 0.5 + 20.0):
			continue
		var e := _add(fight, kind, Vector2(x, -20.0), _random_color(rng, kind))
		e.solid = false
		return


static func _props(fight) -> Array:
	return fight.entities.filter(func(e): return e.has("prop") and e.hp > 0.0)


## ESCUDO + ATAQUE 1 junto a un objeto lo lanza hacia donde mira el luchador.
## Devuelve la entrada sin el ataque cuando se ha usado para lanzar.
static func try_throw(fight, actor: Fighter, inp: Dictionary) -> Dictionary:
	if not inp.get("shield", false) or not inp.get("a1", false):
		return inp
	if actor.state in [Fighter.S.HIT, Fighter.S.KO, Fighter.S.ATTACK]:
		return inp
	var chosen: Dictionary = {}
	var nearest := THROW_REACH
	for e in _props(fight):
		if e.prop in STATIC:
			continue
		var ahead: float = (e.pos.x - actor.pos.x) * actor.facing
		var gap: float = absf(e.pos.x - actor.pos.x) - (float(e.w) + float(actor.data.w)) * 0.5
		var box: Rect2 = fight.entity_rect(e)
		# Los escombros se pueden recoger también desde encima.
		var low := -float(e.w) * 0.5 if e.prop == "rubble" else 0.0
		if ahead > low and gap <= nearest and actor.pos.y > box.position.y + 6.0 and actor.pos.y - actor.data.h < box.end.y:
			nearest = gap
			chosen = e
	if chosen.is_empty():
		return inp
	launch(chosen, Vector2(actor.facing * 26.0 / sqrt(float(chosen.mass)), -11.0 / pow(float(chosen.mass), 0.25)), actor)
	chosen.pos.y -= 30.0
	fight.add_spark(fight.entity_rect(chosen).get_center(), Color("#ffd166"), 1.4, "¡LANZADO!")
	fight.play_sound(actor, "jump")
	var out := inp.duplicate()
	out["a1"] = false
	return out


static func launch(e: Dictionary, velocity: Vector2, thrower) -> void:
	e.vel = velocity
	e.thrower = thrower
	e.solid = false


static func tick(fight, in1: Dictionary, in2: Dictionary) -> void:
	for fallen in fight.pending_chunks:
		_spawn_chunks(fight, fallen)
	fight.pending_chunks.clear()
	_drop(fight)
	var props := _props(fight)
	if props.is_empty():
		return
	_push(fight, props, fight.f1, in1)
	_push(fight, props, fight.f2, in2)
	for e in props:
		_react_to_damage(fight, e)
		_move(fight, props, e)


## Caminar contra un objeto lo arrastra; cuanto más pesa, más despacio.
static func _push(fight, props: Array, actor: Fighter, inp: Dictionary) -> void:
	var move := signf(float(inp.get("move", 0.0)))
	if move == 0.0 or actor.state in [Fighter.S.HIT, Fighter.S.KO, Fighter.S.ATTACK, Fighter.S.GUARD]:
		return
	for e in props:
		if not e.solid or e.prop in STATIC:
			continue
		var gap: float = (e.pos.x - actor.pos.x) * move - (float(e.w) + float(actor.data.w)) * 0.5
		var box: Rect2 = fight.entity_rect(e)
		if gap < -6.0 or gap > 3.0 or actor.pos.y <= box.position.y + 6.0 or actor.pos.y - actor.data.h >= box.end.y:
			continue
		var target: float = e.pos.x + move * 3.6 / float(e.mass)
		var moved := Rect2(target - e.w * 0.5, box.position.y, e.w, e.h)
		if not props.any(func(o): return o != e and o.solid and moved.intersects(fight.entity_rect(o))):
			e.pos.x = target


## 0 intacto, 1 rayado, 2 muy dañado, 3 a punto de romperse.
static func damage_stage(health: float) -> int:
	return 0 if health > 0.75 else (1 if health > 0.5 else (2 if health > 0.25 else 3))


static func _react_to_damage(fight, e: Dictionary) -> void:
	var lost: float = float(e.last_hp) - float(e.hp)
	var full := float(e.spec.hp)
	if e.hp > 0.0 and damage_stage(float(e.hp) / full) > damage_stage(float(e.last_hp) / full):
		# Al pasar de fase saltan pedazos: el cambio se ve y se siente.
		var middle: Vector2 = fight.entity_rect(e).get_center()
		fight.emit_particles(middle, e.color, 18, 34, 6.0, 0.25, 6.0)
		fight.emit_particles(middle, Color("#c9b9a6"), 12, 30, 3.0, 0.04, 7.0)
		fight.shake = maxf(fight.shake, 3.0 + float(e.mass))
	e.last_hp = e.hp
	# El choque propio de un objeto lanzado no lo vuelve a lanzar.
	if e.prop in STATIC or lost < 1.0 or e.pos.y < Game.GROUND_Y or absf(e.vel.x) > FLY_SPEED:
		return
	var middle: Vector2 = fight.entity_rect(e).get_center()
	var actor: Fighter = fight.f1 if fight.f1.pos.distance_to(middle) <= fight.f2.pos.distance_to(middle) else fight.f2
	var away := 1.0 if e.pos.x >= actor.pos.x else -1.0
	var force: float = minf(lost, 200.0) / float(e.mass)
	# Los golpes fuertes los mandan por el aire; los flojos solo los arrastran.
	var up := -minf(force * 0.14, 11.0) if lost >= 60.0 else 0.0
	launch(e, Vector2(away * minf(force * 0.16, 15.0), up), actor)


static func _move(fight, props: Array, e: Dictionary) -> void:
	var airborne: bool = e.pos.y < Game.GROUND_Y - 0.01
	var vel: Vector2 = e.vel
	if not airborne and vel.length_squared() < 0.04:
		e.vel = Vector2.ZERO
		# Vuelve a ser sólido (y se puede pisar) al detenerse.
		e.solid = e.prop != "rubble"
		return
	vel.y += 0.75 * fight.stage_gravity
	e.pos += vel
	if e.pos.y >= Game.GROUND_Y:
		e.pos.y = Game.GROUND_Y
		if vel.y > 6.0 and e.prop != "rubble":
			fight.shake = maxf(fight.shake, 3.0 * float(e.mass))
			fight.emit_particles(e.pos, Color("#c9b9a6"), 14, 26, 4.0, 0.1, 4.0, PI)
			e.hp -= vel.y * 2.0
			e.last_hp = e.hp
		vel.y = 0.0
		vel.x *= 0.86
	e.vel = vel
	var resting: bool = e.pos.y >= Game.GROUND_Y and absf(vel.x) <= FLY_SPEED
	e.solid = resting and e.prop != "rubble"
	# Un escombro suelto solo golpea si alguien lo lanzó.
	if resting or (e.prop == "rubble" and e.thrower == null):
		return
	var box: Rect2 = fight.entity_rect(e)
	var thrower = e.thrower
	if thrower != null:
		var victim: Fighter = thrower.opp
		if victim != null and victim.state != Fighter.S.KO and victim.invuln <= 0 and victim.hurtbox_intersects(box):
			_strike(fight, e, victim)
			return
	for other in props:
		if other != e and other.prop != "rubble" and other.hp > 0.0 and box.intersects(fight.entity_rect(other)):
			var force: float = HIT_PER_MASS * float(e.mass)
			fight._damage_entity(other, force)
			_wear(fight, e, force * 0.5)
			if other.hp > 0.0 and not other.prop in STATIC:
				launch(other, Vector2(vel.x * 0.6 * float(e.mass) / float(other.mass), -4.0), thrower)
			e.vel = Vector2(-vel.x * 0.25, vel.y)
			e.thrower = null
			return


static func _strike(fight, e: Dictionary, victim: Fighter) -> void:
	var side := 1 if e.vel.x >= 0.0 else -1
	var damage: float = HIT_PER_MASS * float(e.mass)
	# El escudo de frente amortigua el golpe.
	var blocked: bool = victim.state == Fighter.S.GUARD and victim.facing == -side
	if blocked:
		damage *= 0.25
	fight.damage_direct(null, victim, [{"type": "physical", "amount": damage}], [], true)
	if victim.state != Fighter.S.KO and not blocked:
		victim.start_hit(int(16 + 5 * float(e.mass)), Vector2(side * (6.0 + float(e.mass) * 2.0), -7.0))
	fight.shake = maxf(fight.shake, 6.0 * float(e.mass))
	_wear(fight, e, damage * 0.5)
	e.vel = Vector2(-e.vel.x * 0.25, -3.0)
	e.thrower = null


## Lo que sufre un objeto al chocar; un escombro se deshace.
static func _wear(fight, e: Dictionary, amount: float) -> void:
	if e.prop == "rubble":
		e.hp = 0.0
	else:
		fight._damage_entity(e, amount)


## Al caer una pared o un edificio quedan trozos que se pueden lanzar.
static func _spawn_chunks(fight, e: Dictionary) -> void:
	var count: int = CHUNKS.get(e.prop, 0)
	var made: Array = []
	for i in range(count):
		var side := (float(i) / float(count - 1) - 0.5)
		var chunk := _add(fight, "rubble", Vector2(float(e.pos.x) + side * float(e.w), Game.GROUND_Y - 30.0 - i % 2 * 24.0), e.color)
		chunk.solid = false
		chunk.vel = Vector2(side * 6.0, -4.0 - i % 3)
		made.append(chunk)
	var loose := _props(fight).filter(func(o): return o.prop == "rubble")
	for i in range(loose.size() - MAX_RUBBLE):
		loose[i].hp = 0.0


static func debris(fight, e: Dictionary) -> void:
	if e.prop == "rubble":
		fight.emit_particles(fight.entity_rect(e).get_center(), e.color, 10, 24, 4.0, 0.25, 5.0)
		return
	# Los restos se guardan en coordenadas de la cinta y se quedan en el suelo.
	if fight.stage.has("rubble"):
		fight.stage.rubble.append({"kind": e.prop, "x": float(e.pos.x) + fight.scroll_x, "w": float(e.w), "color": e.color, "seed": int(e.seq)})
		fight.queue_redraw()
	var middle: Vector2 = fight.entity_rect(e).get_center()
	fight.emit_particles(middle, e.color, 40, 55, 9.0, 0.3, 7.0)
	fight.emit_particles(middle, Color("#c9b9a6"), 24, 40, 5.0, 0.05, 9.0)
	fight.add_spark(middle, Color("#ffb347"), 2.2, "¡ROTO!")
	fight.shake = maxf(fight.shake, 6.0 * float(e.mass))
	if CHUNKS.has(e.prop):
		# Se crean al siguiente tick: ahora se está recorriendo la lista.
		fight.pending_chunks.append(e)


## ¿Se puede correr la cinta? Solo con los dos libres, para no descolocar
## agarres, saltos especiales ni cinemáticas en curso.
static func _can_scroll(fight) -> bool:
	if fight.cinematic_t > 0 or fight.freeze_t > 0 or not fight.beam_clash.is_empty() or not fight.reflected_beams.is_empty() or not fight.ultimate_fields.is_empty():
		return false
	for actor in [fight.f1, fight.f2]:
		if not actor.state in [Fighter.S.IDLE, Fighter.S.WALK, Fighter.S.AIR, Fighter.S.GUARD] or actor.lift_ticks > 0:
			return false
	return not fight.entities.any(func(e): return e.spec.get("domain", false))


static func scroll(fight) -> void:
	var length := float(fight.stage.get("scroll_length", 1280.0))
	if length <= 1280.0 or not _can_scroll(fight):
		return
	var a: float = fight.f1.pos.x
	var b: float = fight.f2.pos.x
	var off := (a + b) * 0.5 - 640.0
	if absf(off) <= DEAD_ZONE:
		return
	var step := clampf((off - signf(off) * DEAD_ZONE) * 0.12, -MAX_STEP, MAX_STEP)
	# No arrastrar al rezagado fuera de la pantalla ni pasar los extremos.
	if step > 0.0:
		step = minf(step, minf(maxf(0.0, minf(a, b) - Game.STAGE_LEFT - 20.0), length - 1280.0 - fight.scroll_x))
	else:
		step = maxf(step, maxf(minf(0.0, maxf(a, b) - Game.STAGE_RIGHT + 20.0), -fight.scroll_x))
	if absf(step) < 0.01:
		return
	shift(fight, step)


static func shift(fight, step: float) -> void:
	var by := Vector2(-step, 0.0)
	fight.scroll_x += step
	fight.stage["scroll_x"] = fight.scroll_x
	for actor in [fight.f1, fight.f2]:
		actor.pos += by
		actor.sync_node()
	for e in fight.entities:
		e.pos += by
		if e.has("pilot") and is_instance_valid(e.pilot):
			e.pilot.pos += by
			e.pilot.sync_node()
	for list in [fight.projectiles, fight.sparks, fight.particles, fight.shockwaves, fight.afterimages,
			fight.portal_fx, fight.visual_events, fight.meteor_impacts, fight.projectile_clash_bursts, [fight.beam_clash_burst]]:
		for item in list:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			for key in ["pos", "point", "center", "origin"]:
				if item.get(key) is Vector2:
					item[key] += by


## Dibujo de un objeto; `canvas` es la capa de efectos o la miniatura del mapa.
## El daño se ve en cuatro fases (ver damage_stage); `t` anima humo y fuego.
static func draw(canvas: CanvasItem, kind: String, r: Rect2, color: Color, health: float, flash: bool = false, t: int = 0) -> void:
	var level := damage_stage(health)
	var c := color.lerp(Color.WHITE, 0.6) if flash else color.darkened((1.0 - health) * 0.3)
	match kind:
		"car": _draw_car(canvas, r, c, level, t)
		"wall": _draw_wall(canvas, r, c, level, t)
		"rubble":
			# Más grande y con borde claro para distinguirlo del montón de fondo.
			var chunk := [Vector2(0.0, 1.0), Vector2(0.06, 0.35), Vector2(0.36, 0.0), Vector2(0.78, 0.18), Vector2(1.0, 0.7), Vector2(0.86, 1.0)]
			_shape(canvas, r, chunk, c)
			var edge := PackedVector2Array()
			for p in chunk:
				edge.append(_at(r, p.x, p.y))
			edge.append(edge[0])
			canvas.draw_polyline(edge, Color("#f2e9dc"), 2.0)
			_crack(canvas, r, [Vector2(0.4, 0.15), Vector2(0.55, 0.5), Vector2(0.45, 0.85)], 2.0)
		_: _draw_building(canvas, r, c, level, t)


static func _at(r: Rect2, u: float, v: float) -> Vector2:
	return r.position + r.size * Vector2(u, v)


static func _part(r: Rect2, u: float, v: float, w: float, h: float) -> Rect2:
	return Rect2(_at(r, u, v), r.size * Vector2(w, h))


static func _shape(canvas: CanvasItem, r: Rect2, points: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(_at(r, p.x, p.y))
	canvas.draw_colored_polygon(out, color)


## Grieta en zigzag desde un punto, en proporciones del objeto.
static func _crack(canvas: CanvasItem, r: Rect2, points: Array, width: float) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(_at(r, p.x, p.y))
	canvas.draw_polyline(out, Color("#111018"), width)


static func _smoke(canvas: CanvasItem, at: Vector2, t: int, size: float) -> void:
	for i in range(4):
		var age := fposmod(float(t) * 0.014 + i * 0.25, 1.0)
		canvas.draw_circle(at + Vector2(sin(age * 7.0 + i) * 9.0, -age * 80.0), size * (0.5 + age), Color(0.16, 0.16, 0.19, 0.55 * (1.0 - age)))


static func _fire(canvas: CanvasItem, at: Vector2, t: int, size: float) -> void:
	for i in range(3):
		var x := at.x + (i - 1) * size * 0.7
		var tall := size * (1.5 + 0.5 * sin(t * 0.3 + i * 2.1))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - size * 0.5, at.y), Vector2(x, at.y - tall), Vector2(x + size * 0.5, at.y)]), Color("#ff6a1f", 0.9))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - size * 0.25, at.y), Vector2(x, at.y - tall * 0.55), Vector2(x + size * 0.25, at.y)]), Color("#ffd23f", 0.95))


static func _draw_car(canvas: CanvasItem, r: Rect2, c: Color, level: int, t: int) -> void:
	var dark := c.darkened(0.45)
	var glass := Color("#9fd8ff", 0.9) if level < 2 else Color("#141922")
	# El techo se hunde en las dos últimas fases.
	var roof: float = [0.0, 0.0, 0.1, 0.2][level]
	_shape(canvas, r, [Vector2(0.2, 0.42), Vector2(0.32, roof * 0.4), Vector2(0.5, roof), Vector2(0.7, roof * 0.3), Vector2(0.83, 0.42)], c)
	_shape(canvas, r, [Vector2(0.26, 0.42), Vector2(0.35, 0.09 + roof * 0.6), Vector2(0.49, 0.09 + roof), Vector2(0.49, 0.42)], glass)
	_shape(canvas, r, [Vector2(0.53, 0.09 + roof), Vector2(0.68, 0.09 + roof * 0.5), Vector2(0.77, 0.42), Vector2(0.53, 0.42)], glass)
	var hood: float = [0.4, 0.4, 0.47, 0.54][level]
	_shape(canvas, r, [Vector2(0, hood), Vector2(0.11, 0.4), Vector2(0.89, 0.4), Vector2(1, 0.4), Vector2(1, 0.78), Vector2(0, 0.78)], c)
	canvas.draw_rect(_part(r, 0.0, 0.68, 1.0, 0.1), dark)
	canvas.draw_rect(Rect2(_at(r, 0.0, maxf(0.47, hood + 0.03)) + Vector2(3, 0), Vector2(10, 9)), Color("#ffe9a3") if level == 0 else Color("#2a2a30"))
	canvas.draw_rect(Rect2(_at(r, 1.0, 0.47) - Vector2(13, 0), Vector2(10, 9)), Color("#ff6a5a") if level < 2 else Color("#2a2a30"))
	for i in range(2):
		var flat := level >= 2 and i == 0
		var wheel := _at(r, 0.22 if i == 0 else 0.78, 0.82 if flat else 0.77)
		var radius := r.size.y * (0.18 if flat else 0.23)
		canvas.draw_circle(wheel, radius, Color("#15161c"))
		canvas.draw_circle(wheel, radius * 0.43, Color("#aab2c0"))
	if level >= 1:
		# Parabrisas astillado y rayones.
		for end in [Vector2(0.29, 0.34), Vector2(0.45, 0.16), Vector2(0.47, 0.4), Vector2(0.34, 0.14)]:
			_crack(canvas, r, [Vector2(0.39, 0.27), end], 1.5)
		_crack(canvas, r, [Vector2(0.52, 0.52), Vector2(0.7, 0.6)], 2.0)
		_crack(canvas, r, [Vector2(0.56, 0.48), Vector2(0.68, 0.53)], 2.0)
	if level >= 2:
		_crack(canvas, r, [Vector2(0.1, 0.44), Vector2(0.18, 0.56), Vector2(0.12, 0.66)], 3.0)
		_crack(canvas, r, [Vector2(0.82, 0.41), Vector2(0.9, 0.55), Vector2(0.85, 0.67)], 3.0)
		_smoke(canvas, _at(r, 0.12, hood), t, 11.0)
	if level >= 3:
		_shape(canvas, r, [Vector2(0.4, 0.45), Vector2(0.6, 0.43), Vector2(0.55, 0.55), Vector2(0.63, 0.66), Vector2(0.43, 0.67), Vector2(0.47, 0.56)], Color("#15131a"))
		_fire(canvas, _at(r, 0.14, hood), t, 17.0)


static func _draw_wall(canvas: CanvasItem, r: Rect2, c: Color, level: int, t: int) -> void:
	var dark := c.darkened(0.45)
	# La parte alta se va desmoronando.
	var top: Array = [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.08, 0.02], [0.03, 0.14, 0.1, 0.2], [0.2, 0.12, 0.34, 0.26]][level]
	var outline := [Vector2(0, top[0]), Vector2(0.3, top[1]), Vector2(0.62, top[2]), Vector2(1, top[3]), Vector2(1, 1), Vector2(0, 1)]
	_shape(canvas, r, outline, c)
	var from: float = maxf(maxf(top[0], top[1]), maxf(top[2], top[3])) * r.size.y
	for row in range(int(ceil(from / 22.0)), int(r.size.y / 22.0)):
		var y := r.position.y + row * 22.0
		canvas.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), dark, 2.0)
		var x := r.position.x + r.size.x * (0.33 if row % 2 == 0 else 0.66)
		canvas.draw_line(Vector2(x, y), Vector2(x, y + 22.0), dark, 2.0)
	if level == 0:
		canvas.draw_rect(Rect2(r.position.x - 4, r.position.y, r.size.x + 8, 10), c.lightened(0.25))
	if level >= 1:
		_crack(canvas, r, [Vector2(0.55, 0.1), Vector2(0.4, 0.2), Vector2(0.6, 0.3), Vector2(0.45, 0.42)], 2.5)
	if level >= 2:
		_crack(canvas, r, [Vector2(0, 0.52), Vector2(0.3, 0.58), Vector2(0.2, 0.66), Vector2(0.6, 0.74)], 3.5)
		_shape(canvas, r, [Vector2(0.55, 0.38), Vector2(0.88, 0.4), Vector2(0.8, 0.5), Vector2(0.58, 0.49)], Color("#2a1b17"))
	if level >= 3:
		_shape(canvas, r, [Vector2(0.08, 0.7), Vector2(0.45, 0.66), Vector2(0.56, 0.78), Vector2(0.32, 0.86), Vector2(0.1, 0.82)], Color("#2a1b17"))
		_crack(canvas, r, [Vector2(0.8, 0.5), Vector2(0.6, 0.68), Vector2(0.75, 0.82), Vector2(0.55, 1.0)], 4.5)
		_smoke(canvas, _at(r, 0.4, 0.25), t, 10.0)


static func _draw_building(canvas: CanvasItem, r: Rect2, c: Color, level: int, t: int) -> void:
	var dark := c.darkened(0.45)
	var top: Array = [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.06, 0.13], [0.11, 0.04, 0.15, 0.22]][level]
	_shape(canvas, r, [Vector2(0, top[0]), Vector2(0.36, top[1]), Vector2(0.68, top[2]), Vector2(1, top[3]), Vector2(1, 1), Vector2(0, 1)], c)
	if level < 2:
		canvas.draw_rect(Rect2(r.position.x - 7, r.position.y, r.size.x + 14, 14), dark)
	for row in range(4):
		for col in range(3):
			var window := Rect2(r.position + Vector2(16 + col * 51, 32 + row * 52), Vector2(34, 34))
			if level >= 3 and row == 0:
				continue
			# En cada fase se rompen más ventanas.
			var broken: bool = (row * 5 + col * 7) % 12 < [0, 3, 7, 10][level]
			if broken:
				canvas.draw_rect(window, Color("#11151d"))
				canvas.draw_colored_polygon(PackedVector2Array([window.position, window.position + Vector2(14, 0), window.position + Vector2(4, 16)]), Color("#9fd8ff", 0.6))
				canvas.draw_colored_polygon(PackedVector2Array([window.end, window.end - Vector2(17, 0), window.end - Vector2(6, 12)]), Color("#9fd8ff", 0.6))
			else:
				canvas.draw_rect(window, Color("#ffe08a") if (row + col) % 3 != 0 else Color("#26303f"))
	canvas.draw_rect(_part(r, 0.38, 0.81, 0.24, 0.19), dark)
	if level >= 1:
		_crack(canvas, r, [Vector2(0.05, 0.3), Vector2(0.18, 0.38), Vector2(0.12, 0.47), Vector2(0.27, 0.55)], 3.0)
	if level >= 2:
		_crack(canvas, r, [Vector2(0.9, 0.2), Vector2(0.72, 0.33), Vector2(0.84, 0.46), Vector2(0.62, 0.62), Vector2(0.7, 0.75)], 4.5)
		_shape(canvas, r, [Vector2(0.0, 0.6), Vector2(0.2, 0.62), Vector2(0.27, 0.72), Vector2(0.12, 0.8), Vector2(0.0, 0.78)], Color("#161922"))
		_smoke(canvas, _at(r, 0.8, 0.2), t, 16.0)
	if level >= 3:
		_shape(canvas, r, [Vector2(0.48, 0.34), Vector2(0.8, 0.3), Vector2(0.92, 0.48), Vector2(0.72, 0.6), Vector2(0.52, 0.52)], Color("#161922"))
		_crack(canvas, r, [Vector2(0.5, 0.2), Vector2(0.34, 0.45), Vector2(0.46, 0.66), Vector2(0.28, 1.0)], 5.5)
		_fire(canvas, _at(r, 0.7, 0.57), t, 18.0)
		_fire(canvas, _at(r, 0.13, 0.78), t + 9, 14.0)


## Ciudad en paralaje que avanza con la cinta.
static func draw_city(canvas: CanvasItem, scroll_x: float, length: float) -> void:
	for layer in [[0.25, 190.0, Color("#1c2542"), 150.0], [0.55, 130.0, Color("#2a3354"), 190.0]]:
		var factor: float = layer[0]
		var spacing: float = layer[3]
		var first := int(floor(scroll_x * factor / spacing))
		for i in range(first, first + int(1280.0 / spacing) + 2):
			var bx := i * spacing - scroll_x * factor
			var bh: float = layer[1] + float(posmod(i * 73, 190))
			canvas.draw_rect(Rect2(bx + 8, 600.0 - bh, spacing - 22, bh), layer[2])
			for row in range(int(bh / 38.0)):
				for col in range(3):
					if posmod(i * 7 + row * 3 + col, 5) == 0:
						canvas.draw_rect(Rect2(bx + 24 + col * (spacing - 70) / 2.0, 614.0 - bh + row * 38, 14, 16), Color("#ffd97a", 0.55))


static func draw_street(canvas: CanvasItem, scroll_x: float, length: float, rubble: Array = []) -> void:
	canvas.draw_rect(Rect2(0, 600, 1280, 120), Color("#2c2f3a"))
	canvas.draw_rect(Rect2(0, 600, 1280, 8), Color("#8b90a0"))
	for i in range(int(floor(scroll_x / 160.0)), int(floor(scroll_x / 160.0)) + 10):
		canvas.draw_rect(Rect2(i * 160.0 - scroll_x, 656, 84, 9), Color("#e8c547"))
	for pile in rubble:
		var at := float(pile.x) - scroll_x
		if at > -200.0 and at < 1480.0:
			draw_rubble(canvas, pile, at)
	# Posición dentro de la cinta.
	if length > 1280.0:
		canvas.draw_rect(Rect2(540, 700, 200, 6), Color(1, 1, 1, 0.2))
		canvas.draw_rect(Rect2(540 + 200.0 * scroll_x / length, 700, 200.0 * 1280.0 / length, 6), Color("#8deaff"))


## Montón de restos de un objeto destruido. Es solo decoración: no estorba.
static func draw_rubble(canvas: CanvasItem, pile: Dictionary, at: float) -> void:
	var kind: String = pile.kind
	var color: Color = pile.color.darkened(0.25)
	var spread: float = float(pile.w) * (1.5 if kind == "wall" else 0.62)
	var count := 34 if kind == "building" else 16
	var size := 17.0 if kind == "building" else 11.0
	var height := 46.0 if kind == "building" else 18.0
	for i in range(count):
		var n: int = int(pile.seed) * 31 + i * 17
		var dx := (float(posmod(n * 37, 101)) / 50.0 - 1.0) * spread
		# Más alto en el centro del montón.
		var lift := height * (1.0 - absf(dx) / spread) * float(posmod(n * 13, 11)) / 10.0
		var c := Vector2(at + dx, 601.0 - lift)
		var turn := float(posmod(n * 7, 63)) / 10.0
		var piece := size * (0.6 + float(posmod(n * 11, 7)) / 10.0)
		var tone := color.lightened(float(posmod(n, 4)) * 0.08)
		if kind == "wall":
			canvas.draw_set_transform(c, turn * 0.25 - 0.8, Vector2.ONE)
			canvas.draw_rect(Rect2(-piece, -piece * 0.45, piece * 2.0, piece * 0.9), tone)
			canvas.draw_rect(Rect2(-piece, -piece * 0.45, piece * 2.0, piece * 0.9), color.darkened(0.5), false, 1.5)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var points := PackedVector2Array()
			for k in range(3 if i % 3 == 0 else 4):
				var angle := turn + TAU * k / (3.0 if i % 3 == 0 else 4.0)
				points.append(c + Vector2(cos(angle), sin(angle) * 0.6) * piece)
			canvas.draw_colored_polygon(points, tone)
	if kind == "car":
		for side in [-0.55, 0.45]:
			var wheel := Vector2(at + float(pile.w) * side, 595.0)
			canvas.draw_circle(wheel, 14.0, Color("#15161c"))
			canvas.draw_circle(wheel, 6.0, Color("#aab2c0"))
	elif kind == "building":
		# Vigas dobladas que asoman entre el hormigón.
		canvas.draw_line(Vector2(at - 46, 596), Vector2(at - 12, 540), Color("#3a3f4c"), 6.0)
		canvas.draw_line(Vector2(at + 18, 598), Vector2(at + 62, 556), Color("#3a3f4c"), 5.0)
