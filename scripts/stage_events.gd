class_name StageEvents
extends RefCounted
## Eventos aleatorios del escenario (meteoritos, rayos, terremotos, gravedad baja,
## tornado, géiseres, bombas y ventisca). Los botiquines van aparte, con su propio
## ajuste, y el volcán tiene erupciones propias. Usa su propio RNG sembrado con la semilla del combate y el asalto,
## así la simulación sigue siendo determinista.

const KINDS := ["meteors", "lightning", "quake", "low_gravity", "tornado", "geysers", "bombs", "blizzard"]
const NAMES := {"meteors": "Meteoritos", "lightning": "Rayos", "quake": "Terremotos",
	"low_gravity": "Gravedad baja", "tornado": "Tornado", "geysers": "Géiseres",
	"bombs": "Bombas", "blizzard": "Ventisca"}
const BANNERS := {"meteors": "¡LLUVIA DE METEORITOS!", "lightning": "¡TORMENTA DE RAYOS!",
	"quake": "¡TERREMOTO! ¡SALTA!", "medkit": "¡CAE UN BOTIQUÍN!", "low_gravity": "¡GRAVEDAD BAJA!",
	"tornado": "¡TORNADO!", "geysers": "¡GÉISERES! ¡CUIDADO CON EL SUELO!", "bombs": "¡BOMBAS!",
	"blizzard": "¡VENTISCA! ¡TE CONGELAS!", "eruption": "¡EL VOLCÁN ENTRA EN ERUPCIÓN!"}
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
const MEDKIT_INTERVAL := [720, 1080]
const TORNADO_WARNING := 60
const TORNADO_LENGTH := 420
const TORNADO_PULL := 240.0
const GEYSER_WARNING := 55
const GEYSER_LENGTH := 30
const GEYSER_HALF_WIDTH := 36.0
const BOMB_FUSE := 130
const BOMB_RADIUS := 115.0
const BLIZZARD_LENGTH := 420
const ERUPTION_PERIOD := 900       # ticks entre erupciones del volcán
const ERUPTION_WARNING := 120
const ERUPTION_LENGTH := 300

# Eventos propios de un mapa (son parte del escenario, no dependen del ajuste).
const CRACK_WARNING := 100
const CRACK_OPEN := 40
const CRACK_HOLD := 260
const CRACK_CLOSE := 90
const CRACK_HALF := 105.0
const TSUNAMI_WARNING := 170
const TSUNAMI_SPEED := 9.0
const TSUNAMI_CREST := 450.0       # quien tenga los pies más arriba se salva
const SWELL_WARNING := 60
const SWELL_SPEED := 7.0
const SWELL_CREST := 535.0
const WAVE_START := -220.0
const WAVE_END := 1500.0

var map_scene := ""                 # "quake" u "ocean"
var map_next := 0
var crack := {}                     # {age, x}: grieta en curso
var sea := {}                       # {age, kind, dir, hit}: ola en curso
var rng := RandomNumberGenerator.new()
var enabled: Array[String] = []
var frequency := 1
var next_in := 0
var items: Array[Dictionary] = []   # meteoritos, rayos, botiquines, terremoto, gravedad
var banner := ""
var banner_ticks := 0
var medkit_next := 0                # 0 = botiquines apagados
var volcano := false
var volcano_tick := 0
var eruption_age := -1              # -1 = volcán en calma
var lava_bombs := false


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
	medkit_next = rng.randi_range(MEDKIT_INTERVAL[0], MEDKIT_INTERVAL[1]) if Game.medkits and Game.mode != "training" else 0
	volcano = str(fight.stage.get("scene", "")) == "volcano"
	volcano_tick = 0
	eruption_age = -1
	lava_bombs = Game.random_events and Game.mode != "training"
	var kind := str(fight.stage.get("scene", ""))
	map_scene = kind if kind in ["quake", "ocean"] and Game.mode != "training" else ""
	crack = {}
	sea = {}
	map_next = _map_interval()
	if map_scene == "quake":
		# Cada asalto empieza con el suelo entero.
		if not fight.stage.has("base_ground"):
			fight.stage["base_ground"] = fight.stage.ground_segments.duplicate(true)
		fight.stage.ground_segments = fight.stage.base_ground.duplicate(true)


func _map_interval() -> int:
	var base := rng.randi_range(360, 620) if map_scene == "quake" else rng.randi_range(480, 780)
	return int(base * [1.4, 1.0, 0.65][frequency])


func active() -> bool:
	return not items.is_empty() or banner_ticks > 0 or not crack.is_empty() or not sea.is_empty()


## Media anchura actual de la grieta (0 = cerrada).
func crack_half() -> float:
	if crack.is_empty():
		return 0.0
	var t: int = crack.age - CRACK_WARNING
	if t < 0:
		return 0.0
	if t < CRACK_OPEN:
		return CRACK_HALF * float(t) / CRACK_OPEN
	if t < CRACK_OPEN + CRACK_HOLD:
		return CRACK_HALF
	return CRACK_HALF * clampf(1.0 - float(t - CRACK_OPEN - CRACK_HOLD) / CRACK_CLOSE, 0.0, 1.0)


func wave_x() -> float:
	if sea.is_empty():
		return WAVE_START
	var warning := TSUNAMI_WARNING if sea.kind == "tsunami" else SWELL_WARNING
	var speed := TSUNAMI_SPEED if sea.kind == "tsunami" else SWELL_SPEED
	var travel: float = maxf(0.0, float(sea.age - warning)) * speed
	return WAVE_START + travel if sea.dir > 0.0 else WAVE_END - travel


func open_crack(fight, x: float = -1.0) -> void:
	var base: Dictionary = fight.stage.base_ground[0]
	var low: float = float(base.x) + CRACK_HALF + 120.0
	var high: float = float(base.x) + float(base.w) - CRACK_HALF - 120.0
	if x < 0.0:
		x = rng.randf_range(low, high)
		if rng.randf() < 0.5:
			x = (fight.f1 if rng.randf() < 0.5 else fight.f2).pos.x
	crack = {"age": 0, "x": clampf(x, low, high)}
	banner = "¡TERREMOTO! ¡EL SUELO SE ROMPE!"
	banner_ticks = 100


func start_wave(fight, kind: String) -> void:
	sea = {"age": 0, "kind": kind, "dir": 1.0 if rng.randf() < 0.5 else -1.0, "hit": []}
	banner = "¡¡TSUNAMI!! ¡SÚBETE A LO ALTO!" if kind == "tsunami" else "¡MAREJADA! ¡SALTA!"
	banner_ticks = 130


func _tick_map(fight) -> void:
	if map_scene == "quake":
		if crack.is_empty():
			map_next -= 1
			if map_next <= 0:
				open_crack(fight)
			return
		crack.age += 1
		var half := crack_half()
		var total := CRACK_WARNING + CRACK_OPEN + CRACK_HOLD + CRACK_CLOSE
		if crack.age < CRACK_WARNING:
			fight.shake = maxf(fight.shake, 3.0 + 5.0 * float(crack.age) / CRACK_WARNING)
		elif crack.age < CRACK_WARNING + CRACK_OPEN:
			fight.shake = maxf(fight.shake, 14.0)
		if crack.age == CRACK_WARNING:
			fight.emit_particles(Vector2(crack.x, 590.0), Color("#c9a27a"), 34, 40, 7.0, 0.2)
		var base: Dictionary = fight.stage.base_ground[0]
		if half < 1.0:
			fight.stage.ground_segments = fight.stage.base_ground.duplicate(true)
		else:
			var left := base.duplicate()
			left.w = float(crack.x) - half - float(base.x)
			var right := base.duplicate()
			right.x = float(crack.x) + half
			right.w = float(base.x) + float(base.w) - float(right.x)
			fight.stage.ground_segments = [left, right]
		if crack.age >= total:
			crack = {}
			map_next = _map_interval()
	elif map_scene == "ocean":
		if sea.is_empty():
			map_next -= 1
			if map_next <= 0:
				var roll := rng.randf()
				if roll < 0.45:
					start_wave(fight, "tsunami")
				elif roll < 0.9:
					start_wave(fight, "swell")
				else:
					map_next = _map_interval()
			return
		sea.age += 1
		var big: bool = sea.kind == "tsunami"
		if sea.age < (TSUNAMI_WARNING if big else SWELL_WARNING):
			if big:
				fight.shake = maxf(fight.shake, 2.5)
			return
		var x := wave_x()
		for f in [fight.f1, fight.f2]:
			if not _can_move(f) or absf(f.pos.x - x) > (100.0 if big else 70.0) or f.pos.y <= (TSUNAMI_CREST if big else SWELL_CREST):
				continue
			f.pos.x += float(sea.dir) * (4.5 if big else 2.2)
			if big and not sea.hit.has(f.index):
				sea.hit.append(f.index)
				_launch(f, -9.0)
				_hurt(fight, f, "physical", 0.08)
		if x < WAVE_START - 1.0 or x > WAVE_END + 1.0 or (sea.dir > 0.0 and x >= WAVE_END) or (sea.dir < 0.0 and x <= WAVE_START):
			sea = {}
			map_next = _map_interval()


func _tick_volcano(fight) -> void:
	volcano_tick += 1
	var at := volcano_tick % ERUPTION_PERIOD - (ERUPTION_PERIOD - ERUPTION_WARNING - ERUPTION_LENGTH)
	eruption_age = at if at >= 0 else -1
	if eruption_age < 0:
		return
	if eruption_age < ERUPTION_WARNING:
		fight.shake = maxf(fight.shake, 2.5)
		return
	fight.shake = maxf(fight.shake, 4.0)
	if eruption_age == ERUPTION_WARNING:
		banner = BANNERS.eruption
		banner_ticks = 120
	if lava_bombs and (eruption_age - ERUPTION_WARNING) % 45 == 0:
		_add_strike(fight, "meteor", 0)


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
	if medkit_next > 0:
		medkit_next -= 1
		if medkit_next == 0:
			start(fight, "medkit")
			medkit_next = rng.randi_range(MEDKIT_INTERVAL[0], MEDKIT_INTERVAL[1])
	if volcano:
		_tick_volcano(fight)
	if map_scene != "":
		_tick_map(fight)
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
		"tornado":
			var dir := 1.0 if rng.randf() < 0.5 else -1.0
			var from: float = Game.STAGE_LEFT + 60.0 if dir > 0.0 else Game.STAGE_RIGHT - 60.0
			items.append({"kind": "tornado", "age": 0, "x": from, "dir": dir})
		"geysers":
			for i in range(4):
				_add_strike(fight, "geyser", -i * 30)
		"bombs":
			for i in range(3):
				var spot := _pick_point(fight)
				items.append({"kind": "bomb", "age": -i * 35, "x": spot.x, "floor": spot.y, "y": -40.0})
		"blizzard":
			items.append({"kind": "blizzard", "age": 0, "dir": 1.0 if rng.randf() < 0.5 else -1.0})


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
		"tornado":
			if age < TORNADO_WARNING:
				return true
			item.x += float(item.dir) * 3.0
			if item.x > Game.STAGE_RIGHT - 60.0 or item.x < Game.STAGE_LEFT + 60.0:
				item.dir = -float(item.dir)
			for f in [fight.f1, fight.f2]:
				if not _can_move(f):
					continue
				var away: float = item.x - f.pos.x
				if absf(away) < TORNADO_PULL:
					f.pos.x += signf(away) * minf(absf(away), 2.6)
				if absf(away) < 55.0 and (age - TORNADO_WARNING) % 40 == 0:
					_launch(f, -15.0)
					_hurt(fight, f, "physical", 0.03)
			return age < TORNADO_WARNING + TORNADO_LENGTH
		"geyser":
			if age == GEYSER_WARNING:
				fight.shake = maxf(fight.shake, 6.0)
				for f in [fight.f1, fight.f2]:
					if _can_move(f) and f.hurtbox_intersects(Rect2(item.x - GEYSER_HALF_WIDTH, item.floor - 250.0, GEYSER_HALF_WIDTH * 2.0, 254.0)):
						_launch(f, -17.0)
						_hurt(fight, f, "fire", 0.05)
			return age < GEYSER_WARNING + GEYSER_LENGTH
		"bomb":
			if age < 0:
				return true
			item.y = minf(item.floor, item.y + 9.0)
			if age < BOMB_FUSE:
				return true
			var center := Vector2(item.x, item.y)
			fight._meteor_impact(center, {"meteor_scale": 1.3, "meteor_seed": 7}, true)
			fight.emit_particles(center, Color("#ffd36a"), 22, 32, 7.0, 0.18)
			fight.shake = maxf(fight.shake, 13.0)
			for f in [fight.f1, fight.f2]:
				if _can_move(f) and f.hurtbox_intersects(Rect2(center.x - BOMB_RADIUS, center.y - 160.0, BOMB_RADIUS * 2.0, 165.0)):
					_launch(f, -12.0)
					_hurt(fight, f, "fire", 0.08)
			return false
		"blizzard":
			for f in [fight.f1, fight.f2]:
				if _can_move(f):
					f.pos.x += float(item.dir) * 0.8
					if age % 60 == 0:
						f.add_status("slow", 45, 0.4)
			return age < BLIZZARD_LENGTH
	return false


## Los empujes del escenario respetan el KO y las protecciones de ronda o fase.
func _can_move(f) -> bool:
	return f.state != Fighter.S.KO and f.round_protection <= 0 and f.phase_protection <= 0 and f.revive_grace <= 0 and not f.has_absolute_immunity()


func _launch(f, speed: float) -> void:
	f.pos.y -= 3.0
	f.vel.y = speed


func _hurt(fight, f, damage_type: String, fraction: float) -> void:
	fight.damage_direct(null, f, [{"type": damage_type, "amount": f.max_health * fraction}], [], true)


func draw(canvas: CanvasItem, font: Font) -> void:
	var fight_floor: float = Game.GROUND_Y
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
			"tornado":
				var ground: float = fight_floor
				if age < TORNADO_WARNING:
					_warning_ring(canvas, Vector2(item.x, ground), 70.0, Color("#cfd8e3"), age)
				var grow := clampf(float(age) / TORNADO_WARNING, 0.15, 1.0)
				for i in range(16):
					var h := float(i) / 15.0
					var half := (14.0 + 92.0 * h) * grow
					var sway := sin(float(age) * 0.16 + h * 5.0) * 20.0 * h
					var at := Vector2(item.x + sway, ground - h * 420.0 * grow)
					canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.22))
					canvas.draw_arc(Vector2.ZERO, half, float(age) * 0.3 + i, float(age) * 0.3 + i + 4.6, 20, Color(0.82, 0.86, 0.92, 0.75 - h * 0.3), 13.0)
					canvas.draw_set_transform(Vector2.ZERO)
					var a := float(age) * 0.25 + float(i) * 2.4
					canvas.draw_circle(at + Vector2(cos(a) * half, sin(a) * 8.0), 4.0, Color("#8a7358"))
			"geyser":
				var base := Vector2(item.x, item.floor)
				if age < GEYSER_WARNING:
					_warning_ring(canvas, base, GEYSER_HALF_WIDTH, Color("#ff5a1c"), age)
					for i in range(5):
						canvas.draw_circle(base + Vector2(float((i * 17 + age) % 50 - 25), -float((age * 2 + i * 13) % 30)), 4.0, Color("#ffb347"))
				else:
					var rise := minf(1.0, float(age - GEYSER_WARNING) / 6.0)
					var top := base.y - 250.0 * rise
					canvas.draw_rect(Rect2(base.x - GEYSER_HALF_WIDTH, top, GEYSER_HALF_WIDTH * 2.0, base.y - top), Color("#ff5a1c", 0.65))
					canvas.draw_rect(Rect2(base.x - 14.0, top, 28.0, base.y - top), Color("#ffd36a", 0.9))
					canvas.draw_circle(Vector2(base.x, top), GEYSER_HALF_WIDTH, Color("#ff8a2a", 0.9))
			"bomb":
				var p := Vector2(item.x, item.y - 18.0)
				if age > BOMB_FUSE - 60:
					_warning_ring(canvas, Vector2(item.x, item.floor), BOMB_RADIUS, Color("#ff4a55"), age)
				canvas.draw_circle(p, 18.0, Color("#c8303c") if age > BOMB_FUSE - 45 and (age / 5) % 2 == 0 else Color("#22242c"))
				canvas.draw_arc(p, 18.0, 0.0, TAU, 20, Color("#aab3c8"), 2.0, true)
				canvas.draw_line(p + Vector2(6, -16), p + Vector2(14, -28), Color("#d9c08a"), 3.0)
				canvas.draw_circle(p + Vector2(14, -29), 4.0 + float(age % 4), Color("#ffd36a"))
			"blizzard":
				canvas.draw_rect(Rect2(0, 0, 1280, 720), Color(0.75, 0.88, 1.0, 0.12))
				for i in range(110):
					var x := fposmod(float(i * 137) + float(item.dir) * float(age) * (9.0 + i % 5), 1380.0) - 50.0
					var y := fposmod(float(i * 71) + float(age) * (3.0 + i % 3), 700.0)
					canvas.draw_line(Vector2(x, y), Vector2(x - float(item.dir) * 16.0, y - 5.0), Color(1, 1, 1, 0.7), 2.0)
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
