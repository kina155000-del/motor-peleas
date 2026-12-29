class_name StageProps
extends RefCounted
## Objetos de calle (carros, paredes, edificios) y la "cinta" que se desplaza.
## Los objetos son bloques sólidos normales de FightScreen.entities: chocan,
## se pueden pisar, frenan disparos y reciben golpes. Aquí se añade empujarlos,
## lanzarlos, que caigan y que golpeen.
##
## La cinta no usa cámara: la simulación sigue en la pantalla de 1280 y, al
## avanzar, todo el mundo (luchadores, objetos, disparos) se corre a la vez.

const KINDS := {
	"car": {"w": 186.0, "h": 86.0, "hp": 340.0, "mass": 2.0, "color": "#d8433f"},
	"wall": {"w": 58.0, "h": 176.0, "hp": 280.0, "mass": 1.6, "color": "#b8663f"},
	"building": {"w": 168.0, "h": 292.0, "hp": 720.0, "mass": 4.0, "color": "#8593ab"},
}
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
	# Misma semilla de combate, misma calle: las repeticiones no cambian.
	fight.props_rng.seed = hash([fight.match_seed, fight.round_no, "props"])
	fight.props_next = fight.props_rng.randi_range(DROP_EVERY[0], DROP_EVERY[1])
	var items: Array = _random_layout(fight) if bool(stage.get("random_props", false)) else stage.get("props", [])
	for item in items:
		var color := Color(str(item.get("color", KINDS[item.kind].color)))
		_add(fight, item.kind, Vector2(float(item.x) - fight.scroll_x, Game.GROUND_Y), color)


static func _add(fight, kind: String, at: Vector2, color: Color) -> Dictionary:
	var def: Dictionary = KINDS[kind]
	var spec := {"hp": def.hp, "arm": 0, "interval": 60, "range": 0.0, "speed": 0.0, "projectile": {}, "color": color}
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
	var props := _props(fight)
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
		var ahead: float = (e.pos.x - actor.pos.x) * actor.facing
		var gap: float = absf(e.pos.x - actor.pos.x) - (float(e.w) + float(actor.data.w)) * 0.5
		var box: Rect2 = fight.entity_rect(e)
		if ahead > 0.0 and gap <= nearest and actor.pos.y > box.position.y + 6.0 and actor.pos.y - actor.data.h < box.end.y:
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
		if not e.solid:
			continue
		var gap: float = (e.pos.x - actor.pos.x) * move - (float(e.w) + float(actor.data.w)) * 0.5
		var box: Rect2 = fight.entity_rect(e)
		if gap < -6.0 or gap > 3.0 or actor.pos.y <= box.position.y + 6.0 or actor.pos.y - actor.data.h >= box.end.y:
			continue
		var target: float = e.pos.x + move * 3.6 / float(e.mass)
		var moved := Rect2(target - e.w * 0.5, box.position.y, e.w, e.h)
		if not props.any(func(o): return o != e and o.solid and moved.intersects(fight.entity_rect(o))):
			e.pos.x = target


static func _react_to_damage(fight, e: Dictionary) -> void:
	var lost: float = float(e.last_hp) - float(e.hp)
	e.last_hp = e.hp
	# El choque propio de un objeto lanzado no lo vuelve a lanzar.
	if lost < 1.0 or e.pos.y < Game.GROUND_Y or absf(e.vel.x) > FLY_SPEED:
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
		e.solid = true
		return
	vel.y += 0.75 * fight.stage_gravity
	e.pos += vel
	if e.pos.y >= Game.GROUND_Y:
		e.pos.y = Game.GROUND_Y
		if vel.y > 6.0:
			fight.shake = maxf(fight.shake, 3.0 * float(e.mass))
			fight.emit_particles(e.pos, Color("#c9b9a6"), 14, 26, 4.0, 0.1, 4.0, PI)
			e.hp -= vel.y * 2.0
			e.last_hp = e.hp
		vel.y = 0.0
		vel.x *= 0.86
	e.vel = vel
	e.solid = e.pos.y >= Game.GROUND_Y and absf(vel.x) <= FLY_SPEED
	if e.solid:
		return
	var box: Rect2 = fight.entity_rect(e)
	var thrower = e.thrower
	if thrower != null:
		var victim: Fighter = thrower.opp
		if victim != null and victim.state != Fighter.S.KO and victim.invuln <= 0 and victim.hurtbox_intersects(box):
			_strike(fight, e, victim)
			return
	for other in props:
		if other != e and other.hp > 0.0 and box.intersects(fight.entity_rect(other)):
			var force: float = HIT_PER_MASS * float(e.mass)
			fight._damage_entity(other, force)
			fight._damage_entity(e, force * 0.5)
			if other.hp > 0.0:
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
	fight._damage_entity(e, damage * 0.5)
	e.vel = Vector2(-e.vel.x * 0.25, -3.0)
	e.thrower = null


static func debris(fight, e: Dictionary) -> void:
	# Los restos se guardan en coordenadas de la cinta y se quedan en el suelo.
	if fight.stage.has("rubble"):
		fight.stage.rubble.append({"kind": e.prop, "x": float(e.pos.x) + fight.scroll_x, "w": float(e.w), "color": e.color, "seed": int(e.seq)})
		fight.queue_redraw()
	var middle: Vector2 = fight.entity_rect(e).get_center()
	fight.emit_particles(middle, e.color, 40, 55, 9.0, 0.3, 7.0)
	fight.emit_particles(middle, Color("#c9b9a6"), 24, 40, 5.0, 0.05, 9.0)
	fight.add_spark(middle, Color("#ffb347"), 2.2, "¡ROTO!")
	fight.shake = maxf(fight.shake, 6.0 * float(e.mass))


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
static func draw(canvas: CanvasItem, kind: String, r: Rect2, color: Color, health: float, flash: bool = false) -> void:
	var c := color.lerp(Color.WHITE, 0.6) if flash else color.darkened((1.0 - health) * 0.35)
	var dark := c.darkened(0.45)
	var glass := Color("#9fd8ff", 0.9) if health > 0.5 else Color("#3a4a5e")
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	match kind:
		"car":
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.2, y + h * 0.42), Vector2(x + w * 0.32, y), Vector2(x + w * 0.7, y), Vector2(x + w * 0.83, y + h * 0.42)]), c)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.26, y + h * 0.42), Vector2(x + w * 0.35, y + h * 0.09), Vector2(x + w * 0.49, y + h * 0.09), Vector2(x + w * 0.49, y + h * 0.42)]), glass)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.53, y + h * 0.09), Vector2(x + w * 0.68, y + h * 0.09), Vector2(x + w * 0.77, y + h * 0.42), Vector2(x + w * 0.53, y + h * 0.42)]), glass)
			canvas.draw_rect(Rect2(x, y + h * 0.4, w, h * 0.38), c)
			canvas.draw_rect(Rect2(x, y + h * 0.68, w, h * 0.1), dark)
			canvas.draw_rect(Rect2(x, y + h * 0.4, w, h * 0.38), dark, false, 2.0)
			canvas.draw_rect(Rect2(x + 3, y + h * 0.47, 10, 9), Color("#ffe9a3"))
			canvas.draw_rect(Rect2(x + w - 13, y + h * 0.47, 10, 9), Color("#ff6a5a"))
			for wx in [0.22, 0.78]:
				canvas.draw_circle(Vector2(x + w * wx, y + h * 0.77), h * 0.23, Color("#15161c"))
				canvas.draw_circle(Vector2(x + w * wx, y + h * 0.77), h * 0.1, Color("#aab2c0"))
		"wall":
			canvas.draw_rect(r, c)
			for row in range(int(h / 22.0)):
				var ry := y + row * 22.0
				canvas.draw_line(Vector2(x, ry), Vector2(x + w, ry), dark, 2.0)
				var jx := x + (w * 0.33 if row % 2 == 0 else w * 0.66)
				canvas.draw_line(Vector2(jx, ry), Vector2(jx, ry + 22.0), dark, 2.0)
			canvas.draw_rect(Rect2(x - 4, y, w + 8, 10), c.lightened(0.25))
		_:
			canvas.draw_rect(r, c)
			canvas.draw_rect(Rect2(x - 7, y, w + 14, 14), dark)
			for row in range(4):
				for col in range(3):
					var lit := (row * 5 + col * 3) % 4 != 0 and health > 0.4
					canvas.draw_rect(Rect2(x + 16 + col * 51, y + 32 + row * 52, 34, 34), Color("#ffe08a") if lit else Color("#26303f"))
			canvas.draw_rect(Rect2(x + w * 0.38, y + h - 56, w * 0.24, 56), dark)
	if kind != "car":
		canvas.draw_rect(r, dark, false, 2.0)
	# Grietas según el daño acumulado.
	var cracks := int((1.0 - health) * 7.0)
	for i in range(cracks):
		# En el carro solo sobre la carrocería, no en el aire a su alrededor.
		var tall := 0.3 if kind == "car" else 1.0
		var top := y + h * 0.42 if kind == "car" else y
		var p := Vector2(x + w * fposmod(0.17 + i * 0.37, 0.9), top + h * tall * fposmod(0.23 + i * 0.29, 0.8))
		canvas.draw_polyline(PackedVector2Array([p, p + Vector2(11, 9) * tall, p + Vector2(4, 20) * tall, p + Vector2(16, 30) * tall]), Color("#111018"), 2.5)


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
