class_name StageScene
extends RefCounted
## Fondos animados (solo presentación; no tocan la simulación):
## "crowd": público del ring que reacciona a golpes, saltos y K.O.
## "volcano": volcán que humea, ruge y entra en erupción (ver StageEvents).

const CRATER := Vector2(645, 214)
## Curvas Bézier (dos tramos) iguales a las de assets/stages/volcan.svg.
const RIVERS := [
	[Vector2(575, 222), Vector2(560, 300), Vector2(600, 340), Vector2(555, 420), Vector2(510, 500), Vector2(520, 520), Vector2(470, 600)],
	[Vector2(660, 214), Vector2(690, 290), Vector2(650, 360), Vector2(720, 430), Vector2(790, 500), Vector2(760, 540), Vector2(830, 600)],
]
const SKIN := [Color("#d9a67e"), Color("#b98062"), Color("#8c5a43"), Color("#e8bd96")]
const SHIRTS := [Color("#5b4a68"), Color("#3f5482"), Color("#7a4650"), Color("#4d6b5a"), Color("#8a6d3b"), Color("#514d66")]
const SHOUTS := ["¡OOOH!", "¡DALE!", "¡VAMOS!", "¡QUÉ GOLPE!", "¡OTRA!", "¡UUUH!"]

var tick := 0
var excitement := 0.0             # 0 tranquilos, 1 de pie y gritando
var cheering := 0                 # 0 nadie, 1 gana J1 (rojo), 2 gana J2 (azul)
var shout := ""
var shout_ticks := 0
var shout_at := Vector2.ZERO
var focus_x := 640.0
var _last_health := -1.0
var _head: Texture2D
var _body: Texture2D


func reset() -> void:
	excitement = 0.0
	cheering = 0
	shout_ticks = 0
	_last_health = -1.0


func step(fight) -> void:
	tick += 1
	if str(fight.stage.get("scene", "")) != "crowd":
		return
	var health: float = fight.f1.health + fight.f2.health
	if _last_health >= 0.0 and health < _last_health - 0.5:
		var hit := (_last_health - health) / maxf(fight.f1.max_health, 1.0)
		excitement = minf(1.0, excitement + 0.18 + hit * 4.0)
		if hit > 0.045 and shout_ticks <= 0:
			shout = SHOUTS[tick % SHOUTS.size()]
			shout_ticks = 70
			shout_at = Vector2(180 + (tick * 131) % 920, 250 + (tick * 53) % 90)
	_last_health = health
	focus_x = lerpf(focus_x, (fight.f1.pos.x + fight.f2.pos.x) * 0.5, 0.06)
	if not fight.f1.grounded() or not fight.f2.grounded():
		excitement = maxf(excitement, 0.3)
	var ko1: bool = fight.f1.state == Fighter.S.KO
	var ko2: bool = fight.f2.state == Fighter.S.KO
	cheering = 1 if ko2 and not ko1 else (2 if ko1 and not ko2 else 0)
	if ko1 or ko2:
		excitement = 1.0
	excitement = maxf(0.0, excitement - 0.006)
	shout_ticks -= 1


func draw(canvas: CanvasItem, stage: Dictionary, eruption_age: int) -> void:
	match str(stage.get("scene", "")):
		"crowd": _draw_crowd(canvas)
		"volcano": _draw_volcano(canvas, eruption_age)
		"quake": _draw_fault(canvas, stage)
		"ocean": _draw_ocean(canvas, stage)
		"city": StageProps.draw_city(canvas, float(stage.get("scroll_x", 0.0)), float(stage.get("scroll_length", 1280.0)))


## Lo que va por delante de los luchadores: grieta anunciada y agua.
func draw_front(canvas: CanvasItem, fight) -> void:
	var events: StageEvents = fight.stage_events
	match str(fight.stage.get("scene", "")):
		"quake":
			if events.crack.is_empty() or events.crack.age >= StageEvents.CRACK_WARNING:
				return
			var grow := float(events.crack.age) / StageEvents.CRACK_WARNING
			var zig := PackedVector2Array()
			for i in range(11):
				zig.append(Vector2(events.crack.x + (i % 2) * 16.0 - 8.0, 590.0 + i * 13.0 * grow))
			canvas.draw_polyline(zig, Color("#140a06"), 4.0 + grow * 8.0)
			canvas.draw_polyline(zig, Color("#ff8a3d", 0.5 + 0.5 * sin(events.crack.age * 0.4)), 3.0)
			for side in [-1.0, 1.0]:
				canvas.draw_line(Vector2(events.crack.x + side * StageEvents.CRACK_HALF, 572), Vector2(events.crack.x + side * StageEvents.CRACK_HALF, 590), Color("#ff4a55", 0.5 + 0.5 * sin(events.crack.age * 0.3)), 5.0)
		"ocean":
			_water(canvas, 652.0, 9.0, 0.018, 0.07, Color(0.05, 0.42, 0.66, 0.78))
			_water(canvas, 680.0, 11.0, 0.013, -0.05, Color(0.03, 0.27, 0.47, 0.9))
			if not events.sea.is_empty():
				_draw_wave(canvas, events)


func _water(canvas: CanvasItem, level: float, amp: float, freq: float, speed: float, color: Color) -> void:
	var points := PackedVector2Array([Vector2(0, 720)])
	var crest := PackedVector2Array()
	for i in range(41):
		var x := i * 32.0
		var y := level + sin(x * freq + float(tick) * speed) * amp + sin(x * freq * 2.7 - float(tick) * speed * 1.6) * amp * 0.4
		points.append(Vector2(x, y))
		crest.append(Vector2(x, y))
	points.append(Vector2(1280, 720))
	canvas.draw_colored_polygon(points, color)
	canvas.draw_polyline(crest, Color(0.85, 0.97, 1.0, 0.75), 3.0)


func _draw_ocean(canvas: CanvasItem, stage: Dictionary) -> void:
	_water(canvas, 470.0, 4.0, 0.03, 0.03, Color("#2a86b8"))
	_water(canvas, 520.0, 7.0, 0.022, -0.045, Color("#1c6f9f"))
	# Cuerpo de la isla bajo la arena.
	for segment in stage.get("ground_segments", []):
		var l := float(segment.x)
		var r := l + float(segment.w)
		var y := float(segment.y)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(l, y), Vector2(r, y), Vector2(r - 45, y + 80), Vector2(r - 130, 720), Vector2(l + 130, 720), Vector2(l + 45, y + 80)]), Color("#8a6a45"))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(l + 8, y + 10), Vector2(r - 8, y + 10), Vector2(r - 40, y + 46), Vector2(l + 40, y + 46)]), Color("#c7a56b"))
	_water(canvas, 610.0, 8.0, 0.02, 0.055, Color(0.08, 0.5, 0.72, 0.6))


func _draw_wave(canvas: CanvasItem, events: StageEvents) -> void:
	var big: bool = events.sea.kind == "tsunami"
	var warning: int = StageEvents.TSUNAMI_WARNING if big else StageEvents.SWELL_WARNING
	var dir: float = events.sea.dir
	var edge := 0.0 if dir > 0.0 else 1280.0
	if events.sea.age < warning:
		# El mar se levanta en el lado por donde llegará.
		var rise := float(events.sea.age) / warning
		var height := (300.0 if big else 90.0) * rise
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(edge, 720), Vector2(edge, 660 - height), Vector2(edge + dir * 90.0 * rise, 690 - height * 0.6), Vector2(edge + dir * 150.0, 720)]), Color(0.06, 0.45, 0.7, 0.85))
		if (events.sea.age / 12) % 2 == 0:
			canvas.draw_string(ThemeDB.fallback_font, Vector2(edge + (30.0 if dir > 0.0 else -110.0), 300), "⚠", HORIZONTAL_ALIGNMENT_LEFT, -1, 90, Color("#ffd166"))
		return
	var x := events.wave_x()
	var top := (StageEvents.TSUNAMI_CREST if big else StageEvents.SWELL_CREST) + sin(float(tick) * 0.2) * 6.0
	var width := 1.0 if big else 0.6
	var shape := PackedVector2Array()
	for p in [Vector2(-330, 720), Vector2(-200, 620), Vector2(-90, 0), Vector2(20, -12), Vector2(95, 22), Vector2(120, 80), Vector2(70, 62), Vector2(60, 140), Vector2(130, 720)]:
		var py: float = p.y if p.y > 600.0 else top + p.y * (1.0 if big else 0.45)
		shape.append(Vector2(x + dir * p.x * width, py))
	canvas.draw_colored_polygon(shape, Color(0.07, 0.48, 0.72, 0.82))
	canvas.draw_polyline(shape.slice(2, 7), Color("#eafaff"), 14.0 if big else 7.0)
	for i in range(26):
		var off := Vector2(dir * (20.0 + (i * 37) % 120), float((i * 53) % 90) - 30.0 + sin(float(tick) * 0.3 + i) * 8.0)
		canvas.draw_circle(Vector2(x, top) + off, 3.0 + float(i % 4), Color(1, 1, 1, 0.8))


func _draw_fault(canvas: CanvasItem, stage: Dictionary) -> void:
	# Abismo con lava al fondo; cada tramo de suelo es un bloque de roca.
	canvas.draw_rect(Rect2(0, 590, 1280, 130), Color("#0d0604"))
	var glow := 0.55 + 0.2 * sin(float(tick) * 0.09)
	canvas.draw_rect(Rect2(0, 690, 1280, 30), Color("#ff5a1c", glow))
	canvas.draw_rect(Rect2(0, 706, 1280, 14), Color("#ffc24a", glow))
	var segments: Array = stage.get("ground_segments", [])
	for segment in segments:
		var l := float(segment.x)
		var r := l + float(segment.w)
		var y := float(segment.y)
		var block := PackedVector2Array([Vector2(l, y), Vector2(r, y), Vector2(r - 14, y + 34), Vector2(r + 4, y + 62), Vector2(r - 18, y + 96), Vector2(r - 6, 720), Vector2(l + 6, 720), Vector2(l + 18, y + 96), Vector2(l - 4, y + 62), Vector2(l + 14, y + 34)])
		if r - l > 45.0:
			canvas.draw_colored_polygon(block, Color("#4a2f22"))
			canvas.draw_line(Vector2(l + 20, y + 52), Vector2(r - 20, y + 52), Color("#35211a"), 8.0)
			canvas.draw_line(Vector2(l + 30, y + 90), Vector2(r - 30, y + 90), Color("#2a1912"), 10.0)


# ================================================================ público

func _disc(radius: int) -> Texture2D:
	var image := Image.create(radius * 2, radius * 2, false, Image.FORMAT_RGBA8)
	for y in range(radius * 2):
		for x in range(radius * 2):
			var d := Vector2(x + 0.5 - radius, y + 0.5 - radius).length()
			image.set_pixel(x, y, Color(1, 1, 1, clampf(radius - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


func _draw_crowd(canvas: CanvasItem) -> void:
	if _head == null:
		_head = _disc(10)
		_body = _disc(16)
	# Tapa el público fijo de la imagen (que queda para la vista previa).
	canvas.draw_rect(Rect2(0, 228, 1280, 372), Color("#17121f"))
	for row in range(7):
		var y := 262.0 + row * 40.0
		var shade := 0.48 + row * 0.075
		for i in range(33):
			var seed := row * 37 + i * 11
			var x := float(i * 40 + (row % 2) * 20)
			var fan_of := 1 if x < 640.0 else 2
			var winner := cheering == fan_of
			var energy := 1.0 if winner else (excitement * (0.35 if cheering != 0 else 1.0))
			var speed := 0.07 + float(seed % 5) * 0.012 + energy * 0.22
			var wave := sin(float(tick) * speed + float(seed))
			var jump := maxf(0.0, wave) * (3.0 + energy * 17.0)
			# Todos se inclinan hacia donde está la pelea.
			var lean := clampf((focus_x - x) / 90.0, -4.0, 4.0)
			var at := Vector2(x + wave * 2.0, y - jump + float(seed % 7))
			var shirt: Color = SHIRTS[seed % SHIRTS.size()]
			canvas.draw_texture(_body, at + Vector2(-16, 6), shirt.darkened(1.0 - shade))
			var head_at := at + Vector2(lean, -2)
			var skin: Color = SKIN[seed % SKIN.size()].darkened(1.0 - shade)
			canvas.draw_texture(_head, head_at - Vector2(10, 10), skin)
			if energy > 0.45 and (seed % 3 != 0 or winner):
				var swing := sin(float(tick) * 0.3 + seed) * 5.0
				for side in [-1.0, 1.0]:
					var shoulder := at + Vector2(side * 10.0, 14.0)
					var hand := at + Vector2(side * 17.0 + swing, -14.0 - energy * 6.0)
					canvas.draw_line(shoulder, hand, skin, 4.0)
			if winner and seed % 9 == 0:
				var pole := at + Vector2(12, -6)
				var flag := Color("#e5383b") if fan_of == 1 else Color("#3f7fe0")
				canvas.draw_line(pole, pole + Vector2(0, -38), Color("#d9dce8"), 2.0)
				var flap := sin(float(tick) * 0.25 + seed) * 5.0
				canvas.draw_colored_polygon(PackedVector2Array([pole + Vector2(0, -38), pole + Vector2(30, -31 + flap), pole + Vector2(0, -22)]), flag)
	# Flashes de cámaras, más frecuentes cuando hay emoción.
	for k in range(2 + int(excitement * 9.0)):
		var n := int(tick / 7) * 97 + k * 389
		if tick % 7 < 3:
			canvas.draw_circle(Vector2(float(n % 1280), 255.0 + float((n * 7) % 230)), 5.0, Color(1, 1, 1, 0.85))
	if shout_ticks > 0:
		var lift := float(70 - shout_ticks) * 0.3
		canvas.draw_string_outline(ThemeDB.fallback_font, shout_at - Vector2(0, lift), shout, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 6, Color.BLACK)
		canvas.draw_string(ThemeDB.fallback_font, shout_at - Vector2(0, lift), shout, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#ffd166"))
	if cheering != 0:
		for i in range(70):
			var x := float((i * 181) % 1280) + sin(float(tick) * 0.05 + i) * 20.0
			var y := fposmod(float(tick) * (2.0 + i % 3) + i * 47.0, 600.0)
			canvas.draw_rect(Rect2(x, y, 7, 4), Color.from_hsv(fmod(i * 0.13, 1.0), 0.7, 1.0))
	# Focos y cuerdas por delante de las gradas.
	for x in [280.0, 1000.0]:
		var sway := sin(float(tick) * 0.02 + x) * (20.0 + excitement * 90.0)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - 60, 40), Vector2(x + 60, 40), Vector2(x + 250 + sway, 600), Vector2(x - 250 + sway, 600)]), Color(1.0, 0.95, 0.8, 0.07))
	canvas.draw_rect(Rect2(100, 560, 1080, 40), Color("#101018"))
	for rope in [[450.0, Color("#ff4b55")], [496.0, Color("#eef0f6")], [542.0, Color("#2f67c9")]]:
		canvas.draw_line(Vector2(126, rope[0]), Vector2(1154, rope[0]), Color(0.02, 0.02, 0.04, 0.5), 12.0)
		canvas.draw_line(Vector2(126, rope[0] - 2.0), Vector2(1154, rope[0] - 2.0), rope[1], 7.0)
	for post in [[126.0, Color("#d8323c")], [1154.0, Color("#2f67c9")]]:
		canvas.draw_rect(Rect2(post[0] - 11.0, 420, 22, 180), Color("#8d93a6"))
		canvas.draw_rect(Rect2(post[0] - 20.0, 438, 40, 122), post[1])
		canvas.draw_circle(Vector2(post[0], 420), 13.0, Color("#d9dce8"))


# ================================================================ volcán

func _draw_volcano(canvas: CanvasItem, eruption_age: int) -> void:
	var rumble := 0.0
	var blast := 0.0
	var age := 0
	if eruption_age >= 0 and eruption_age < StageEvents.ERUPTION_WARNING:
		rumble = float(eruption_age) / StageEvents.ERUPTION_WARNING
	elif eruption_age >= 0:
		age = eruption_age - StageEvents.ERUPTION_WARNING
		var length := float(StageEvents.ERUPTION_LENGTH)
		blast = clampf(minf(age / 20.0, (length - age) / 40.0), 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(float(tick) * (0.05 + rumble * 0.35))
	# Humo: siempre sube; en erupción sale mucho más denso.
	for i in range(9):
		var h := fposmod(float(tick) * (0.7 + blast * 1.8) + i * 26.0, 235.0)
		var drift := sin(float(tick) * 0.02 + i * 1.7) * (10.0 + h * 0.25)
		canvas.draw_circle(CRATER + Vector2(drift, -h), 12.0 + h * (0.17 + blast * 0.12), Color(0.14, 0.09, 0.09, (0.55 + blast * 0.3) * (1.0 - h / 250.0)))
	canvas.draw_circle(CRATER, 26.0 + pulse * 8.0 + rumble * 22.0 + blast * 45.0, Color(1.0, 0.45, 0.1, 0.22 + rumble * 0.2 + blast * 0.25))
	canvas.draw_circle(CRATER + Vector2(0, 4), 16.0 + blast * 14.0, Color("#ffb347", 0.6 + pulse * 0.3))
	# Lava que baja por los dos ríos pintados en el fondo.
	for river in RIVERS:
		for i in range(6):
			var t := fposmod(float(tick) * (0.0025 + blast * 0.006) + i / 6.0, 1.0)
			var at := _river_point(river, t)
			canvas.draw_circle(at, 7.0 + blast * 8.0, Color("#ff7a2f", 0.45 + blast * 0.35))
			canvas.draw_circle(at, 3.0 + blast * 4.0, Color("#ffe08a", 0.9))
	if blast <= 0.0:
		return
	canvas.draw_rect(Rect2(0, 0, 1280, 600), Color(1.0, 0.35, 0.05, blast * (0.07 + pulse * 0.05)))
	# Columna de fuego y bombas de lava en parábola.
	var jet := 150.0 * blast
	canvas.draw_colored_polygon(PackedVector2Array([CRATER + Vector2(-32, 4), CRATER + Vector2(-58 - pulse * 14, -jet), CRATER + Vector2(0, -jet - 40 * blast), CRATER + Vector2(58 + pulse * 14, -jet), CRATER + Vector2(32, 4)]), Color("#ff5a1c", 0.8 * blast))
	canvas.draw_colored_polygon(PackedVector2Array([CRATER + Vector2(-15, 4), CRATER + Vector2(-20, -jet * 0.75), CRATER + Vector2(0, -jet), CRATER + Vector2(20, -jet * 0.75), CRATER + Vector2(15, 4)]), Color("#ffe08a", 0.9 * blast))
	for i in range(34):
		var t := float((age + i * 17) % 90)
		var vx := float((i * 53) % 21 - 10) * 0.75
		var vy := -(7.0 + float((i * 29) % 7))
		var at := CRATER + Vector2(vx * t, vy * t + 0.17 * t * t)
		if at.y < 600.0:
			canvas.draw_line(at, at - Vector2(vx, vy + 0.34 * t) * 2.5, Color("#ff7a2f", 0.7 * blast), 4.0)
			canvas.draw_circle(at, 3.0 + float(i % 4), Color("#ffcf5a", blast))


func _river_point(p: Array, t: float) -> Vector2:
	var first := 0 if t < 0.5 else 3
	var u := t * 2.0 if t < 0.5 else t * 2.0 - 1.0
	return (p[first] as Vector2).bezier_interpolate(p[first + 1], p[first + 2], p[first + 3], u)
