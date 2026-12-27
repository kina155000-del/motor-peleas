class_name StageEvents
extends RefCounted
## Eventos aleatorios del escenario: meteoritos, rayos, terremotos, botiquines y
## gravedad baja. Usa su propio RNG sembrado con la semilla del combate y el asalto,
## así la simulación sigue siendo determinista.

const KINDS := ["meteors", "lightning", "quake", "medkit", "low_gravity"]
const NAMES := {"meteors": "Meteoritos", "lightning": "Rayos", "quake": "Terremotos",
	"medkit": "Botiquines", "low_gravity": "Gravedad baja"}
const BANNERS := {"meteors": "¡LLUVIA DE METEORITOS!", "lightning": "¡TORMENTA DE RAYOS!",
	"quake": "¡TERREMOTO! ¡SALTA!", "medkit": "¡CAE UN BOTIQUÍN!", "low_gravity": "¡GRAVEDAD BAJA!"}
## Ticks (60 = 1 s) entre eventos, según la frecuencia: pocos, normal, muchos.
const INTERVALS := [[960, 1320], [540, 840], [270, 450]]
const METEOR_FALL := 55
const METEOR_RADIUS := 78.0
const BOLT_WARNING := 55
const BOLT_HALF_WIDTH := 38.0
const QUAKE_WARNING := 60
const QUAKE_LENGTH := 120
const LOW_GRAVITY_LENGTH := 480
const MEDKIT_LIFE := 420

var rng := RandomNumberGenerator.new()
var enabled: Array[String] = []
var frequency := 1
var next_in := 0
var items: Array[Dictionary] = []   # meteoritos, rayos, botiquines, terremoto, gravedad
var banner := ""
var banner_ticks := 0


func reset(fight, seed_value: int) -> void:
	items.clear()
	banner = ""
	banner_ticks = 0
	fight.stage_gravity = float(fight.stage.get("gravity", 1.0))
	rng.seed = seed_value
	enabled.clear()
	if Game.random_events and Game.mode != "training":
		for kind in KINDS:
			if not Game.disabled_events.has(kind):
				enabled.append(kind)
	frequency = clampi(Game.event_frequency, 0, INTERVALS.size() - 1)
	next_in = _interval()


func active() -> bool:
	return not items.is_empty() or banner_ticks > 0


func _interval() -> int:
	return rng.randi_range(INTERVALS[frequency][0], INTERVALS[frequency][1])


func tick(fight) -> void:
	if banner_ticks > 0:
		banner_ticks -= 1
	if not enabled.is_empty():
		next_in -= 1
		if next_in <= 0:
			start(fight, enabled[rng.randi_range(0, enabled.size() - 1)])
			next_in = _interval()
	var keep: Array[Dictionary] = []
	for item in items:
		item.age += 1
		if _tick_item(fight, item):
			keep.append(item)
	items = keep


func start(fight, kind: String) -> void:
	banner = BANNERS[kind]
	banner_ticks = 120
	match kind:
		"meteors":
			for i in range(rng.randi_range(4, 6)):
				_add_strike(fight, "meteor", -i * 22)
		"lightning":
			for i in range(3):
				_add_strike(fight, "bolt", -i * 40)
		"quake":
			items.append({"kind": "quake", "age": 0})
		"medkit":
			var at := _pick_point(fight)
			items.append({"kind": "medkit", "age": 0, "x": at.x, "floor": at.y, "y": -40.0})
		"low_gravity":
			items.append({"kind": "low_gravity", "age": 0})
			fight.stage_gravity = float(fight.stage.get("gravity", 1.0)) * 0.5


func _add_strike(fight, kind: String, delay: int) -> void:
	var at := _pick_point(fight)
	items.append({"kind": kind, "age": delay, "x": at.x, "floor": at.y,
		"slant": rng.randf_range(-220.0, 220.0), "seed": rng.randi_range(0, 999)})


## Punto del suelo dentro del escenario; la mitad de las veces cerca de un luchador.
func _pick_point(fight) -> Vector2:
	var left: float = Game.STAGE_LEFT + 50.0
	var right: float = Game.STAGE_RIGHT - 50.0
	var x := rng.randf_range(left, right)
	if rng.randf() < 0.5:
		var who = fight.f1 if rng.randf() < 0.5 else fight.f2
		x = clampf(who.pos.x + rng.randf_range(-110.0, 110.0), left, right)
	x = fight.stage_spawn_x(x)
	return Vector2(x, fight.stage_spawn_y(x))


func _tick_item(fight, item: Dictionary) -> bool:
	var age: int = item.age
	match str(item.kind):
		"meteor":
			if age < METEOR_FALL:
				return true
			var at := Vector2(item.x, item.floor)
			fight._meteor_impact(at, {"meteor_scale": 1.1, "meteor_seed": item.seed}, true)
			fight.emit_particles(at, Color("#ff8a3d"), 18, 30, 6.0, 0.18)
			fight.shake = maxf(fight.shake, 11.0)
			for f in [fight.f1, fight.f2]:
				if f.hurtbox_intersects(Rect2(at.x - METEOR_RADIUS, at.y - 130.0, METEOR_RADIUS * 2.0, 135.0)):
					_hurt(fight, f, "fire", 0.07)
			return false
		"bolt":
			if age == BOLT_WARNING:
				fight.shake = maxf(fight.shake, 7.0)
				fight.emit_particles(Vector2(item.x, item.floor), Color("#bfe9ff"), 14, 20, 5.0)
				for f in [fight.f1, fight.f2]:
					if f.hurtbox_intersects(Rect2(item.x - BOLT_HALF_WIDTH, 0.0, BOLT_HALF_WIDTH * 2.0, item.floor + 4.0)):
						_hurt(fight, f, "electric", 0.06)
			return age < BOLT_WARNING + 14
		"quake":
			if age > QUAKE_WARNING:
				fight.shake = maxf(fight.shake, 6.0)
				if (age - QUAKE_WARNING) % 30 == 0:
					for f in [fight.f1, fight.f2]:
						if f.pos.y >= fight.stage_spawn_y(f.pos.x) - 2.0 or fight.is_on_platform(f):
							_hurt(fight, f, "physical", 0.02)
			return age < QUAKE_WARNING + QUAKE_LENGTH
		"medkit":
			item.y = minf(item.floor, item.y + 3.5)
			for f in [fight.f1, fight.f2]:
				if f.state != Fighter.S.KO and f.hurtbox_intersects(Rect2(item.x - 20.0, item.y - 34.0, 40.0, 36.0)):
					var amount: float = f.max_health * 0.12
					f.health = minf(f.max_health, f.health + amount)
					fight.add_spark(Vector2(f.pos.x, f.pos.y - f.data.h), Color("#7bff8e"), 0.6, "+%d" % int(round(amount)))
					return false
			return age < MEDKIT_LIFE
		"low_gravity":
			if age < LOW_GRAVITY_LENGTH:
				return true
			fight.stage_gravity = float(fight.stage.get("gravity", 1.0))
			return false
	return false


func _hurt(fight, f, damage_type: String, fraction: float) -> void:
	fight.damage_direct(null, f, [{"type": damage_type, "amount": f.max_health * fraction}], [], true)


func draw(canvas: CanvasItem, font: Font) -> void:
	for item in items:
		var age: int = item.age
		if age < 0:
			continue
		match str(item.kind):
			"meteor":
				var at := Vector2(item.x, item.floor)
				var t := float(age) / float(METEOR_FALL)
				_warning_ring(canvas, at, METEOR_RADIUS, Color("#ff7a2f"), age)
				var from := Vector2(item.x + item.slant, -60.0)
				var rock := from.lerp(at, t * t)
				var back := (from - at).normalized()
				var side := back.orthogonal()
				canvas.draw_colored_polygon(PackedVector2Array([rock + side * 22, rock + back * 120, rock - side * 22]), Color("#ff6a1f", 0.55))
				canvas.draw_colored_polygon(PackedVector2Array([rock + side * 13, rock + back * 72, rock - side * 13]), Color("#ffd36a", 0.85))
				canvas.draw_circle(rock, 23.0, Color("#5a3b35"))
				canvas.draw_circle(rock + Vector2(-6, -5), 8.0, Color("#8a6355"))
				canvas.draw_arc(rock, 23.0, 0.0, TAU, 24, Color("#ffb05c"), 3.0, true)
			"bolt":
				if age < BOLT_WARNING:
					_warning_ring(canvas, Vector2(item.x, item.floor), BOLT_HALF_WIDTH, Color("#9fdcff"), age)
					canvas.draw_rect(Rect2(item.x - BOLT_HALF_WIDTH, 0, BOLT_HALF_WIDTH * 2.0, item.floor), Color(0.6, 0.85, 1.0, 0.05 + 0.10 * float(age) / BOLT_WARNING))
				else:
					var points := PackedVector2Array()
					for i in range(9):
						var jitter := 0.0 if i == 8 else float((int(item.seed) * (i + 3) * 37) % 61 - 30)
						points.append(Vector2(item.x + jitter, item.floor * float(i) / 8.0))
					canvas.draw_polyline(points, Color("#5ab8ff", 0.65), 18.0, true)
					canvas.draw_polyline(points, Color("#f4fdff"), 5.0, true)
			"quake":
				for i in range(14):
					var x := 60.0 + float((i * 197 + 31) % 1160)
					var fall := fmod(float(age) * (5.0 + i % 4) + i * 97.0, 620.0)
					canvas.draw_circle(Vector2(x, fall), 3.0 + float(i % 3) * 2.0, Color("#b79a78", 0.8 if age > QUAKE_WARNING else 0.35))
			"medkit":
				var p := Vector2(item.x, item.y)
				if age < MEDKIT_LIFE - 90 or (age / 6) % 2 == 0:
					canvas.draw_circle(p - Vector2(0, 15), 28.0, Color(0.45, 1.0, 0.55, 0.2))
					canvas.draw_rect(Rect2(p.x - 18, p.y - 30, 36, 30), Color("#f4f6fb"))
					canvas.draw_rect(Rect2(p.x - 4, p.y - 26, 8, 22), Color("#e5383b"))
					canvas.draw_rect(Rect2(p.x - 11, p.y - 19, 22, 8), Color("#e5383b"))
			"low_gravity":
				for i in range(24):
					var x := float((i * 283 + 71) % 1280)
					var y := 610.0 - fmod(float(age) * (1.2 + (i % 5) * 0.4) + i * 53.0, 560.0)
					canvas.draw_circle(Vector2(x, y), 2.0 + float(i % 3), Color("#c6a8ff", 0.6))
	if banner_ticks > 0:
		var alpha := minf(1.0, float(banner_ticks) / 25.0)
		canvas.draw_string_outline(font, Vector2(0, 190), banner, HORIZONTAL_ALIGNMENT_CENTER, 1280, 34, 8, Color(0, 0, 0, alpha))
		canvas.draw_string(font, Vector2(0, 190), banner, HORIZONTAL_ALIGNMENT_CENTER, 1280, 34, Color("#ffd166", alpha))


func _warning_ring(canvas: CanvasItem, at: Vector2, radius: float, color: Color, age: int) -> void:
	var pulse := 0.55 + 0.45 * sin(float(age) * 0.35)
	canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.25))
	canvas.draw_circle(Vector2.ZERO, radius, Color(color, 0.18))
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, Color(color, pulse), 6.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
