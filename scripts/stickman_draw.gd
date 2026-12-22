class_name StickmanDraw
extends RefCounted
## Luchador de palitos dibujado 100 % por código: cinemática directa con ángulos por articulación.
## Convención: ángulos en radianes medidos desde "recto hacia abajo", positivos hacia delante (+x).
## El nodo del luchador ya se voltea con `scale.x`, así que aquí siempre se mira hacia +x.

const STANCE_FA := [1.0, 1.9]      # brazo delantero: [hombro, codo relativo]
const STANCE_BA := [0.75, 2.0]
const STANCE_FL := [0.45, -0.45]   # pierna delantera: [cadera, rodilla relativa]
const STANCE_BL := [-0.4, 0.4]


static func _bell(x: float, a: float, b: float) -> float:
	if x <= a or x >= b:
		return 0.0
	return pow(sin((x - a) / (b - a) * PI), 0.65)


static func _mix(a: Array, b: Array, k: float) -> Array:
	return [lerpf(a[0], b[0], k), lerpf(a[1], b[1], k)]


## ctx: kind (idle, walk, air, hit, guard, ko, attack), t, state_t, af, slot, startup, active, recovery, dash
static func pose(ctx: Dictionary) -> Dictionary:
	var kind: String = ctx.kind
	var t: float = float(ctx.t)
	var p := {"hip_y": 0.0, "lean": 0.1, "tilt": 0.0, "fa": STANCE_FA.duplicate(), "ba": STANCE_BA.duplicate(),
		"fl": STANCE_FL.duplicate(), "bl": STANCE_BL.duplicate(), "glow_fa": 0.0, "glow_ba": 0.0, "glow_fl": 0.0,
		"fall": 0.0, "snap": true, "shake": 0.0, "aura": 0.0, "lines": 0.0, "trail": false}
	match kind:
		"idle":
			# Respiración y guardia viva: el luchador no queda congelado entre acciones.
			var br := sin(t * 0.085)
			var sway := sin(t * 0.045)
			p.hip_y = br * 1.8
			p.lean = 0.08 + sway * 0.035
			p.fa = [1.0 + br * 0.12, 1.85 + maxf(0.0, br) * 0.12]
			p.ba = [0.75 - br * 0.08, 2.0]
			p.fl = [0.45 + sway * 0.035, -0.45]
			p.bl = [-0.4 - sway * 0.035, 0.4]
		"walk":
			var ph := t * 0.28
			p.hip_y = absf(cos(ph)) * 2.5
			p.fl = [0.15 + 0.7 * sin(ph), -maxf(0.0, 1.0 * sin(ph + 1.5))]
			p.bl = [0.15 - 0.7 * sin(ph), -maxf(0.0, 1.0 * -sin(ph + 1.5))]
			p.fa = [1.0 - 0.3 * sin(ph), 1.9 + 0.12 * maxf(0.0, sin(ph))]
			p.ba = [0.75 + 0.3 * sin(ph), 2.0 - 0.1 * maxf(0.0, sin(ph))]
			p.lean = 0.1 + 0.045 * sin(ph)
			if ctx.get("dash", false):
				p.lean = 0.55
				p.fl = [1.0, -0.2]
				p.bl = [-0.9, 0.2]
				p.lines = 1.0
		"air":
			var rising: bool = ctx.get("vy", 0.0) < 0.0
			p.snap = false
			p.fl = [1.0, -1.3] if rising else [0.5, -0.5]
			p.bl = [-0.3, -1.0] if rising else [-0.5, -0.2]
			p.fa = [2.2, 0.6] if rising else [1.5, 1.2]
			p.ba = [1.7, 0.8] if rising else [1.0, 1.4]
			p.lean = 0.05
			p.hip_y = -0.0
		"hit":
			# Retroceso con recuperación progresiva en lugar de una pose estática.
			var recoil := exp(-maxf(0.0, float(ctx.state_t)) * 0.105)
			var pulse := sin(float(ctx.state_t) * 0.72) * recoil
			p.lean = -0.12 - 0.34 * recoil
			p.tilt = -0.32 * recoil + pulse * 0.08
			p.fa = [0.2 + 0.35 * recoil, 0.8 + 0.45 * recoil]
			p.ba = [-0.3 - 0.2 * recoil, 0.6]
			p.fl = [0.7 + 0.18 * pulse, -0.2]
			p.bl = [-0.6 - 0.12 * pulse, 0.3]
			p.hip_y = 2.0 + 2.5 * recoil
			p.shake = pulse * 2.0
		"guard":
			var brace := sin(t * 0.22)
			p.hip_y = 8.0 + absf(brace) * 1.5
			p.lean = 0.2 + brace * 0.025
			# Brazos cerrados frente al rostro y al centro del torso; las manos se protegen entre sí.
			p.fa = [2.45 + brace * 0.04, 1.55 - brace * 0.05]
			p.ba = [2.1 - brace * 0.03, 1.85 + brace * 0.04]
			p.fl = [0.9, -1.1]
			p.bl = [-0.5, 0.7]
			p.shake = brace * 0.45
		"ko":
			p.fall = clampf(float(ctx.state_t) / 14.0, 0.0, 1.0)
			p.shake = sin(float(ctx.state_t) * 0.3) * 0.35 * (1.0 - p.fall)
			p.fa = [-0.6, 0.5]
			p.ba = [-1.0, 0.3]
			p.fl = [0.3, -0.2]
			p.bl = [-0.2, 0.1]
			p.lean = 0.0
			p.snap = false
		"attack":
			_attack_pose(p, ctx)
	return p


static func _attack_pose(p: Dictionary, ctx: Dictionary) -> void:
	var af: float = float(ctx.af)
	var su: float = float(ctx.startup)
	var ac: float = float(ctx.active)
	var rc: float = float(ctx.recovery)
	var total := su + ac + rc
	var slot := str(ctx.slot)
	# 0→1 en la preparación, 1 durante la fase activa, 1→0 en la recuperación
	var e := 0.0
	if af < su:
		e = af / maxf(su, 1.0)
	elif af < su + ac:
		e = 1.0
	else:
		e = clampf(1.0 - (af - su - ac) / maxf(rc, 1.0), 0.0, 1.0)
	e = e * e * (3.0 - 2.0 * e)
	match slot:
		"ataque_1":    # puño directo
			p.fa = _mix(STANCE_FA, [1.57, 0.0], e)
			p.ba = _mix(STANCE_BA, [0.3, 2.3], e)
			p.lean = 0.1 + 0.25 * e
			p.fl = _mix(STANCE_FL, [0.8, -0.5], e)
			p.glow_fa = e if af >= su and af < su + ac + 2 else 0.0
			p.lines = p.glow_fa
		"ataque_2":    # patada frontal
			p.fl = _mix(STANCE_FL, [1.5, -0.05], e)
			p.bl = _mix(STANCE_BL, [-0.35, 0.15], e)
			p.lean = 0.1 - 0.3 * e
			p.fa = _mix(STANCE_FA, [0.2, 1.0], e)
			p.ba = _mix(STANCE_BA, [1.9, 1.2], e)
			p.snap = true
			p.glow_fl = e if af >= su and af < su + ac + 2 else 0.0
			p.lines = p.glow_fl
		"ataque_3":    # patada - puño - patada
			var kick := maxf(_bell(af, 0.0, 17.0), _bell(af, 29.0, 46.0))
			var punch := _bell(af, 15.0, 31.0)
			p.fl = _mix(STANCE_FL, [1.5, -0.05], kick)
			p.bl = _mix(STANCE_BL, [-0.35, 0.15], kick)
			p.fa = _mix(_mix(STANCE_FA, [0.2, 1.0], kick), [1.57, 0.0], punch)
			p.ba = _mix(STANCE_BA, [0.3, 2.3], punch)
			p.lean = 0.1 + 0.3 * punch - 0.25 * kick
			p.glow_fl = kick if kick > 0.7 else 0.0
			p.glow_fa = punch if punch > 0.7 else 0.0
			p.lines = maxf(p.glow_fl, p.glow_fa)
			p.hip_y = -3.0 * maxf(kick, punch)
		"ulti":        # lluvia de puños
			if af < su:
				p.hip_y = 10.0 * e
				p.lean = -0.1
				p.fa = _mix(STANCE_FA, [0.1, 2.4], e)
				p.ba = _mix(STANCE_BA, [0.0, 2.4], e)
				p.fl = _mix(STANCE_FL, [0.9, -1.2], e)
				p.bl = _mix(STANCE_BL, [-0.6, 0.9], e)
				p.aura = e * 0.6
			elif af < su + ac:
				var c := af - su
				var s := sin(c * PI / 4.0)          # un puñetazo cada 4 fotogramas, alternando brazos
				var ef := clampf(s * 1.6, 0.0, 1.0)
				var eb := clampf(-s * 1.6, 0.0, 1.0)
				var aim := sin(c * 0.55) * 0.35
				p.lean = 0.32
				p.hip_y = 4.0
				p.fa = _mix([0.3, 2.2], [1.57 + aim, 0.0], ef)
				p.ba = _mix([0.3, 2.2], [1.57 - aim, 0.0], eb)
				p.fl = [0.85, -0.7]
				p.bl = [-0.7, 0.5]
				p.glow_fa = ef
				p.glow_ba = eb
				p.shake = 1.8 * sin(c * 2.3)
				p.aura = 1.0
				p.lines = 1.0
				p.trail = true
			else:
				p.lean = 0.3 * e
				p.fa = _mix(STANCE_FA, [0.9, 1.0], e)
				p.ba = _mix(STANCE_BA, [0.6, 1.2], e)
				p.aura = e * 0.4
		_:
			p.fa = _mix(STANCE_FA, [1.57, 0.0], e)
			p.lean = 0.1 + 0.2 * e


## Posiciones de las articulaciones (origen en los pies, y negativo hacia arriba).
static func joints(p: Dictionary, h: float) -> Dictionary:
	var u := h / 120.0
	var hip := Vector2(p.shake, -54.0 * u + p.hip_y * u)
	var neck := hip + Vector2(sin(p.lean), -cos(p.lean)) * 33.0 * u
	var sh := hip.lerp(neck, 0.92)
	var head := neck + Vector2(sin(p.lean + p.tilt), -cos(p.lean + p.tilt)) * 11.0 * u
	var j := {"hip": hip, "neck": neck, "sh": sh, "head": head, "u": u}
	for key in ["fa", "ba"]:
		var a: Array = p[key]
		var el: Vector2 = sh + Vector2(sin(a[0]), cos(a[0])) * 17.0 * u
		var wr: Vector2 = el + Vector2(sin(a[0] + a[1]), cos(a[0] + a[1])) * 17.0 * u
		j[key + "_e"] = el
		j[key + "_w"] = wr
	for key in ["fl", "bl"]:
		var a: Array = p[key]
		var kn: Vector2 = hip + Vector2(sin(a[0]), cos(a[0])) * 26.0 * u
		var ft: Vector2 = kn + Vector2(sin(a[0] + a[1]), cos(a[0] + a[1])) * 26.0 * u
		j[key + "_k"] = kn
		j[key + "_f"] = ft
	if p.snap:
		var low := maxf(j.fl_f.y, j.bl_f.y)
		for k in j.keys():
			if j[k] is Vector2:
				j[k] = j[k] + Vector2(0.0, -low)
	return j


static func _limb(ci: CanvasItem, a: Vector2, b: Vector2, c: Vector2, col: Color, w: float, outline: Color) -> void:
	ci.draw_polyline(PackedVector2Array([a, b, c]), outline, w + 4.0, true)
	ci.draw_circle(a, (w + 4.0) * 0.5, outline)
	ci.draw_circle(c, (w + 4.0) * 0.5, outline)
	ci.draw_polyline(PackedVector2Array([a, b, c]), col, w, true)
	ci.draw_circle(a, w * 0.5, col)
	ci.draw_circle(c, w * 0.5, col)


static func render(ci: CanvasItem, p: Dictionary, col: Color, h: float, anim_t: int = 0, origin: Vector2 = Vector2.ZERO, scl: float = 1.0) -> void:
	var u: float = h / 120.0
	var w := 8.5 * u
	var outline := Color(0.04, 0.03, 0.08, 0.55)
	var rot: float = -PI * 0.5 * p.fall
	if p.fall > 0.0:
		ci.draw_set_transform(origin + Vector2(0, -6.0) * scl, rot, Vector2(scl, scl))
	else:
		ci.draw_set_transform(origin, 0.0, Vector2(scl, scl))
	var j := joints(p, h)
	# Aura de la ulti
	if p.aura > 0.0:
		var c: Vector2 = j.hip + Vector2(0, -10.0 * u)
		for i in range(3):
			var r := (34.0 + float((anim_t * 3 + i * 17) % 52)) * u
			ci.draw_arc(c, r, 0.0, TAU, 32, Color(col.lightened(0.5), 0.35 * p.aura * (1.0 - float((anim_t * 3 + i * 17) % 52) / 52.0)), 3.0)
	# Estela de brazos (imágenes residuales) durante la lluvia de puños
	if p.trail:
		for k in range(1, 4):
			var al := 0.28 / float(k)
			var off := Vector2(-6.0 * float(k) * u, 0.0)
			ci.draw_polyline(PackedVector2Array([j.sh + off, j.fa_e + off, j.fa_w + off]), Color(col, al), w * 0.8, true)
			ci.draw_polyline(PackedVector2Array([j.sh + off, j.ba_e + off, j.ba_w + off]), Color(col, al), w * 0.8, true)
	# Cuerpo: pierna trasera, brazo trasero, torso, cabeza, pierna delantera, brazo delantero
	var cb := col.darkened(0.18)
	_limb(ci, j.hip, j.bl_k, j.bl_f, cb, w, outline)
	_limb(ci, j.sh, j.ba_e, j.ba_w, cb, w, outline)
	ci.draw_line(j.hip, j.neck, outline, w + 4.0, true)
	ci.draw_line(j.hip, j.neck, col, w, true)
	var hr := 9.5 * u
	ci.draw_circle(j.head, hr + 2.0, outline)
	ci.draw_circle(j.head, hr, col)
	# Cara: ceja enfadada y ojo mirando hacia delante
	var eye: Vector2 = j.head + Vector2(hr * 0.42, -hr * 0.05)
	ci.draw_circle(eye, hr * 0.16, Color(0.05, 0.04, 0.1))
	ci.draw_line(eye + Vector2(-hr * 0.28, -hr * 0.32), eye + Vector2(hr * 0.34, -hr * 0.12), Color(0.05, 0.04, 0.1), maxf(1.5, hr * 0.16), true)
	_limb(ci, j.hip, j.fl_k, j.fl_f, col, w, outline)
	_limb(ci, j.sh, j.fa_e, j.fa_w, col, w, outline)
	# Puños y pies brillantes al impactar
	for pair in [["glow_fa", "fa_w"], ["glow_ba", "ba_w"], ["glow_fl", "fl_f"]]:
		var g: float = p[pair[0]]
		if g > 0.05:
			var at: Vector2 = j[pair[1]]
			ci.draw_circle(at, (8.0 + 8.0 * g) * u, Color(1.0, 0.95, 0.7, 0.35 * g))
			ci.draw_circle(at, 5.0 * u, Color(1, 1, 1, 0.9 * g))
	# Líneas de velocidad hacia delante
	if p.lines > 0.1:
		for i in range(5):
			var yy := -20.0 * u - float(i) * 17.0 * u + sin(float(anim_t) * 0.9 + float(i)) * 3.0
			var x0 := (28.0 + float((anim_t * 7 + i * 13) % 30)) * u
			ci.draw_line(Vector2(x0, yy), Vector2(x0 + 24.0 * u, yy), Color(1, 1, 1, 0.45 * p.lines), 2.0, true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
