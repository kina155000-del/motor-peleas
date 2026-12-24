class_name FxLayer
extends Node2D
## Capa de efectos dibujada sobre los luchadores: proyectiles, chispas y depuración.

var fight = null


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if fight == null:
		return
	var font := ThemeDB.fallback_font
	_draw_hazards()
	for victim in [fight.f1, fight.f2]:
		if victim != null and victim.lift_ticks > 0:
			var center: Vector2 = victim.pos - Vector2(0, victim.data.h * 0.5)
			var radius := float(victim.data.w) * (0.39 + 0.65 * smoothstep(1.0, 19.0, victim.lift_ticks))
			for i in range(5):
				var pulse := float(victim.lift_ticks) * 0.33 + i * 1.3
				draw_set_transform(center + Vector2(0, (i - 2) * radius * 0.56), sin(pulse) * 0.35, Vector2(1, 0.36))
				draw_arc(Vector2.ZERO, radius, pulse, pulse + 5.6, 36, Color("ff002e85"), 13, true)
				draw_arc(Vector2.ZERO, radius, pulse, pulse + 4.6, 36, Color("ffc1cb"), 3, true)
			draw_set_transform(Vector2.ZERO)
	if fight.phase == "versus" and not is_instance_valid(fight.versus_overlay):
		_draw_versus(font)
	if fight.freeze_t > 0:
		# Mantiene la señal ambiental del tiempo detenido sin dibujar cajas ni etiquetas sobre los luchadores.
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.25, 0.4, 0.8, 0.2))
	# Portal celeste, onda cósmica y sello mental permanecen en el escenario.
	for field in fight.ultimate_fields:
		var age := float(field.age)
		var opacity := minf(1.0, float(field.life) / 22.0)
		match field.kind:
			"meteor":
				draw_set_transform(Vector2(640, 96), 0, Vector2(1.0, 0.115))
				draw_circle(Vector2.ZERO, 560, Color("#1c2d70", opacity * 0.78))
				for i in range(4):
					var angle := age * 0.035 + i * TAU / 4.0
					draw_arc(Vector2.ZERO, 555.0 - i * 36.0, angle, angle + 5.1, 80, Color("#59dbff", opacity * 0.8), 12.0 if i == 0 else 5.0, true)
				draw_set_transform(Vector2.ZERO)
			"blast":
				var radius := maxf(1.0, 560.0 * age / 32.0)
				draw_circle(field.center, radius, Color("#c671ff", opacity * 0.11))
				draw_arc(field.center, radius, 0, TAU, 96, Color("#e5a9ff", opacity * 0.9), 17.0, true)
				draw_arc(field.center, maxf(1.0, radius - 12.0), 0, TAU, 96, Color.WHITE, 3.5, true)
			"mind":
				var target: Fighter = field.owner.opp
				var point := target.pos - Vector2(0, target.data.h + 10)
				for i in range(3):
					var angle := age * 0.07 + i * TAU / 3.0
					draw_arc(point, 23.0 + i * 6.0, angle, angle + 3.7, 32, Color("#ffe55d", opacity), 3.0, true)
	if fight.freeze_t > 0 and fight.freezer != null and fight.chrono_prison:
		var prisoner: Fighter = fight.freezer.opp
		var point := prisoner.pos - Vector2(0, prisoner.data.h * 0.5)
		draw_set_transform(point, float(fight.tick_count) * 0.02, Vector2(0.75, 1.0))
		draw_arc(Vector2.ZERO, prisoner.data.h * 0.57, 0, TAU, 72, Color("#68ff93", 0.8), 4.0, true)
		for i in range(12):
			var unit := Vector2.from_angle(float(i) * TAU / 12.0)
			draw_line(unit * prisoner.data.h * 0.49, unit * prisoner.data.h * 0.57, Color("#ddffdb"), 3.0, true)
		draw_set_transform(Vector2.ZERO)
	for effect in fight.zone_shakes:
		var ratio := float(effect.life) / float(effect.max)
		var radius: float = effect.radius * (0.35 + 0.65 * ratio)
		draw_arc(effect.center, radius, 0.0, TAU, 48, Color("#ffd166", 0.55 * ratio), 3.0)
		for ray in range(8):
			var angle := TAU * float(ray) / 8.0
			var inner: Vector2 = effect.center + Vector2(cos(angle), sin(angle)) * radius * 0.82
			var outer: Vector2 = effect.center + Vector2(cos(angle), sin(angle)) * (radius + 10.0 * sin(float(effect.life) * 0.7))
			draw_line(inner, outer, Color("#ffd166", 0.45 * ratio), 2.0)
	for aura in fight.auras:
		var ratio := float(aura.life) / float(aura.max)
		var pulse: float = 1.0 + sin(float(fight.tick_count) * 0.12) * float(aura.pulse)
		var alpha: float = float(aura.intensity) * minf(1.0, ratio * 4.0)
		var radius: float = float(aura.radius) * pulse
		draw_arc(aura.pos, radius, 0.0, TAU, 48, Color(aura.color, alpha), 3.0)
		draw_arc(aura.pos, radius * 0.78, 0.0, TAU, 40, Color(aura.color, alpha * 0.45), 6.0)
	for trail in fight.afterimages:
		var alpha := float(trail.life) / float(trail.max) * 0.42
		var c: Color = trail.color
		var w: float = trail.w
		var h: float = trail.h
		draw_rect(Rect2(trail.pos.x - w * 0.35, trail.pos.y - h, w * 0.7, h * 0.78), Color(c, alpha * 0.45))
		draw_circle(trail.pos + Vector2(0, -h * 0.9), w * 0.2, Color(c, alpha))
	for portal in fight.portal_fx:
		var ratio := float(portal.life) / float(portal.max)
		var radius := 18.0 + (1.0 - ratio) * 34.0
		draw_arc(portal.pos, radius, 0.0, TAU, 40, Color(portal.color, ratio), 4.0)
		draw_arc(portal.pos, radius * 0.68, 0.0, TAU, 32, Color.WHITE, 1.5)
	for e in fight.entities:
		_draw_entity(e)
		if fight.phase == "fight" and e.kind in ["summon", "clone"]:
			var viewer: Fighter = e.owner.opp
			if viewer != null and viewer.npc_focus.get("seq", -1) == e.seq and not viewer.aim_guide:
				var marker: Vector2 = e.pos - Vector2(0, e.h + 10)
				var tint := Color("#65d9ff") if viewer == fight.f1 else Color("#ff8078")
				draw_line(marker + Vector2(-7, -6), marker, tint, 3.0)
				draw_line(marker + Vector2(7, -6), marker, tint, 3.0)
	for p in fight.projectiles:
		if p.anim != null:
			var align := bool(p.get("align_velocity", false))
			var angle: float = p.vel.angle() if align else 0.0
			_draw_anim(p.anim, p.pos, 1 if align else p.dir, int(p.get("anim_t", p.max_life - p.life)), false, Color.WHITE, angle)
			continue
		_draw_weapon_projectile(p)
	for wave in fight.shockwaves:
		var ratio: float = float(wave.life) / float(wave.max)
		var progress: float = 1.0 - ratio
		var wave_radius: float = float(wave.radius) * progress
		var wave_color: Color = wave.color
		draw_arc(wave.pos, maxf(1.0, wave_radius), 0.0, TAU, 48, Color(wave_color, ratio * 0.9), float(wave.thickness) * (0.35 + ratio * 0.65))
		draw_arc(wave.pos, maxf(1.0, wave_radius - float(wave.thickness) * 0.7), 0.0, TAU, 48, Color(wave_color, ratio * 0.22), 1.5)
	for event in fight.visual_events:
		var ratio := float(event.life) / float(event.max)
		var age := 1.0 - ratio
		var radius: float = event.size * (0.25 + age * 0.75)
		var color: Color = event.color
		match event.kind:
			"ring":
				draw_arc(event.pos, radius, 0.0, TAU, 40, Color(color, ratio), 3.0 + 2.0 * ratio)
			"burst":
				draw_arc(event.pos, radius * 0.55, 0.0, TAU, 24, Color(color, ratio), 2.0)
				for ray in range(12):
					var angle := TAU * float(ray) / 12.0
					draw_line(event.pos + Vector2(cos(angle), sin(angle)) * radius * 0.25, event.pos + Vector2(cos(angle), sin(angle)) * radius, Color(color, ratio), 2.0)
			"lightning":
				for bolt in range(3):
					var x0: float = event.pos.x + float(bolt - 1) * radius * 0.35
					var prev := Vector2(x0, event.pos.y - radius)
					for seg in range(1, 6):
						var next := Vector2(x0 + sin(float(seg * 9 + bolt * 13 + event.life) * 1.7) * radius * 0.22, event.pos.y - radius + float(seg) * radius * 0.4)
						draw_line(prev, next, Color(color, ratio), 2.5)
						prev = next
			"smoke":
				for puff in range(5):
					var drift := Vector2(sin(float(puff * 17 + event.life) * 0.08) * radius * 0.35, -age * radius * 0.6 - float(puff) * radius * 0.12)
					draw_circle(event.pos + drift, radius * (0.12 + float(puff) * 0.035), Color(color.darkened(0.3), ratio * 0.35))
			"shards":
				for shard in range(7):
					var angle := TAU * float(shard) / 7.0 + age * 1.4
					var center: Vector2 = event.pos + Vector2(cos(angle), sin(angle)) * radius * 0.6
					var tip: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius * 0.18
					draw_colored_polygon(PackedVector2Array([center, tip, center + Vector2(-sin(angle), cos(angle)) * radius * 0.08]), Color(color, ratio))
			"glitch":
				for strip in range(5):
					var yy: float = event.pos.y - radius * 0.5 + float(strip) * radius * 0.25
					var shift := sin(float(strip * 19 + event.life * 7)) * radius * 0.35
					draw_rect(Rect2(event.pos.x - radius * 0.65 + shift, yy, radius * 1.3, 3.0 + ratio * 3.0), Color(color, ratio * 0.75))
	for particle in fight.particles:
		var ratio := float(particle.life) / float(particle.max)
		var color: Color = particle.color
		draw_circle(particle.pos, particle.size * (0.35 + ratio * 0.65), Color(color, ratio))
	for s in fight.sparks:
		var t := float(s.t) / float(s.dur)
		var rad: float = s.rad * (1.0 - t) * 60.0 + 8.0
		draw_arc(s.pos, rad, 0.0, TAU, 24, Color(s.color, t), 4.0)
		draw_circle(s.pos, rad * 0.35 * t, Color(1, 1, 1, t))
		if s.rad >= 0.8:                       # rayos de impacto en golpes y bloqueos
			for k in range(8):
				var ang := TAU * float(k) / 8.0 + float(s.dur - s.t) * 0.05
				draw_line(s.pos + Vector2(cos(ang), sin(ang)) * rad * 0.6, s.pos + Vector2(cos(ang), sin(ang)) * rad * (1.0 + 0.5 * (1.0 - t)), Color(s.color, t), 3.0)
		if s.text != "":
			draw_string(font, s.pos + Vector2(-60, -44 - (1.0 - t) * 30.0), s.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 26, Color(1, 1, 1, t))
	if fight.cinematic_t > 0:
		var amount := clampf(float(fight.cinematic_t) / 18.0, 0.0, 1.0)
		draw_rect(Rect2(0, 0, 1280, 42 * amount), Color(0, 0, 0, 0.92))
		draw_rect(Rect2(0, 720 - 42 * amount, 1280, 42 * amount), Color(0, 0, 0, 0.92))
		if fight.cinematic_t > 24 and fight.cinematic_label != "":
			draw_string(font, Vector2(360, 360), fight.cinematic_label, HORIZONTAL_ALIGNMENT_CENTER, 560, 32, Color("#ffd166"))
	if fight.snap_flash > 0:
		var alpha := clampf(float(fight.snap_flash) / 24.0, 0.0, 1.0)
		draw_rect(Rect2(-20, -20, 1320, 760), Color(1.0, 0.98, 0.87, alpha))
	if fight.debug:
		for f in [fight.f1, fight.f2]:
			for part in f.hurtbox_parts():
				var part_rect: Rect2 = part.rect
				draw_rect(part_rect, Color(0.2, 1, 0.4), false, 2.0)
				draw_string(font, part_rect.position + Vector2(2, -3), str(part.part), HORIZONTAL_ALIGNMENT_LEFT, 100, 10, Color(0.65, 1.0, 0.72, 0.9))
			if f.is_active() and f.attack.kind == "melee":
				draw_rect(Combat.world_hitbox(f.pos, f.facing, f.attack.hitbox), Color(1, 0.2, 0.2), false, 3.0)
		for p in fight.projectiles:
			draw_rect(Rect2(p.pos.x - p.w * 0.5, p.pos.y - p.h * 0.5, p.w, p.h), Color(1, 0.2, 0.2), false, 2.0)
		for e in fight.entities:
			draw_rect(fight.entity_rect(e), Color(1, 0.8, 0.1), false, 2.0)
		_draw_debug_panel(font)



func _draw_versus(font: Font) -> void:
	var t: int = fight.VS_FRAMES - fight.phase_t
	var k: float = 1.0 - pow(1.0 - clampf(float(t) / 24.0, 0.0, 1.0), 3.0)
	var c1: Color = Color(fight.f1.data.color).darkened(0.25)
	var c2: Color = Color(fight.f2.data.color).darkened(0.25)
	draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, 0.38 * k))
	var ox := (1.0 - k) * 760.0
	# Bandas superiores en diagonal, una por jugador
	draw_colored_polygon(PackedVector2Array([Vector2(-ox, 0), Vector2(665 - ox, 0), Vector2(565 - ox, 150), Vector2(-ox, 150)]), Color(c1, 0.92))
	draw_colored_polygon(PackedVector2Array([Vector2(1280 + ox, 0), Vector2(615 + ox, 0), Vector2(715 + ox, 150), Vector2(1280 + ox, 150)]), Color(c2, 0.92))
	# Rayo central que parpadea
	if k > 0.9:
		var flick := 1.0 if (t / 3) % 4 != 0 else 0.45
		var bolt := PackedVector2Array([Vector2(668, 0), Vector2(612, 70), Vector2(660, 92), Vector2(600, 170), Vector2(650, 190), Vector2(640, 230)])
		draw_polyline(bolt, Color("#fff2a8", 0.35 * flick), 16.0)
		draw_polyline(bolt, Color("#ffffff", flick), 5.0)
	# "VS"
	var pulse := 1.0 + (0.25 * (1.0 - float(t - 24) / 12.0) if t >= 24 and t < 36 else 0.0)
	var vs_size := int(96.0 * pulse)
	var vs_a := clampf(float(t - 14) / 10.0, 0.0, 1.0)
	draw_string_outline(font, Vector2(540, 112), "VS", HORIZONTAL_ALIGNMENT_CENTER, 200, vs_size, 12, Color(0.05, 0.05, 0.1, vs_a))
	draw_string(font, Vector2(540, 112), "VS", HORIZONTAL_ALIGNMENT_CENTER, 200, vs_size, Color(1.0, 0.86, 0.3, vs_a))
	# Placas de nombre inferiores
	var oy := (1.0 - k) * 140.0
	draw_colored_polygon(PackedVector2Array([Vector2(-ox, 632 + oy), Vector2(620 - ox, 632 + oy), Vector2(580 - ox, 720), Vector2(-ox, 720)]), Color(c1, 0.95))
	draw_colored_polygon(PackedVector2Array([Vector2(1280 + ox, 632 + oy), Vector2(660 + ox, 632 + oy), Vector2(700 + ox, 720), Vector2(1280 + ox, 720)]), Color(c2, 0.95))
	var n1: String = str(fight.f1.data.name).to_upper()
	var n2: String = str(fight.f2.data.name).to_upper()
	var s1 := 56 if n1.length() <= 10 else 40
	var s2 := 56 if n2.length() <= 10 else 40
	draw_string_outline(font, Vector2(28 - ox, 696 + oy), n1, HORIZONTAL_ALIGNMENT_LEFT, 560, s1, 8, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(28 - ox, 696 + oy), n1, HORIZONTAL_ALIGNMENT_LEFT, 560, s1, Color.WHITE)
	draw_string_outline(font, Vector2(692 + ox, 696 + oy), n2, HORIZONTAL_ALIGNMENT_RIGHT, 560, s2, 8, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(692 + ox, 696 + oy), n2, HORIZONTAL_ALIGNMENT_RIGHT, 560, s2, Color.WHITE)
	var tag1 := "JUGADOR 1"
	var tag2 := "JUGADOR 2" if Game.mode == "versus" else "CPU"
	draw_string(font, Vector2(30 - ox, 654 + oy), tag1, HORIZONTAL_ALIGNMENT_LEFT, 300, 18, Color(1, 1, 1, 0.8))
	draw_string(font, Vector2(950 + ox, 654 + oy), tag2, HORIZONTAL_ALIGNMENT_RIGHT, 300, 18, Color(1, 1, 1, 0.8))


func _draw_hazards() -> void:
	for h in fight.stage.get("hazards", []):
		var on: bool = fight.hazard_active(h)
		var col: Color = h.color
		var a := 0.85 if on else 0.18
		var t := float(fight.tick_count)
		draw_rect(Rect2(h.x, Game.GROUND_Y - 4.0, h.w, 12.0), Color(col, a * 0.8))
		draw_rect(Rect2(h.x, Game.GROUND_Y - 4.0, h.w, 3.0), Color(col.lightened(0.4), a))
		if on:
			var n := int(h.w / 14.0) + 1
			for i in range(n):
				var x: float = h.x + 7.0 + i * 14.0
				if x > h.x + h.w:
					break
				var hgt := 10.0 + 14.0 * absf(sin(t * 0.09 + float(i) * 1.7))
				if str(h.kind) == "heal":
					draw_line(Vector2(x, Game.GROUND_Y - 4.0), Vector2(x, Game.GROUND_Y - 4.0 - hgt * 0.8), Color(col, 0.6), 2.0)
				else:
					draw_colored_polygon(PackedVector2Array([Vector2(x - 6, Game.GROUND_Y - 4.0), Vector2(x, Game.GROUND_Y - 4.0 - hgt), Vector2(x + 6, Game.GROUND_Y - 4.0)]), Color(col, 0.75))


func _draw_weapon_projectile(p: Dictionary) -> void:
	var c: Color = p.color
	var id := str(p.atk.get("id", ""))
	draw_set_transform(p.pos, p.vel.angle(), Vector2.ONE)
	if id == "lanzamisiles":
		draw_line(Vector2(-28, 0), Vector2(-7, 0), Color(c, 0.55), 8.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-12, -7), Vector2(17, -7), Vector2(28, 0), Vector2(17, 7), Vector2(-12, 7)]), Color("#465548"))
		draw_colored_polygon(PackedVector2Array([Vector2(17, -7), Vector2(29, 0), Vector2(17, 7)]), Color("#d97842"))
		draw_line(Vector2(-11, -4), Vector2(12, -4), Color("#c6cda8"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-15, -4), Vector2(-29, 0), Vector2(-15, 4)]), Color("#ff8a3d"))
	elif id == "escopeta":
		for yy in [-5.0, 0.0, 5.0]:
			draw_line(Vector2(-14, yy), Vector2(3, yy), Color(c, 0.55), 2.0)
			draw_circle(Vector2(6, yy), 2.2, c)
	else:
		draw_line(Vector2(-p.w * 1.4, 0), Vector2(-2, 0), Color(c, 0.5), maxf(2.0, p.h * 0.6))
		draw_rect(Rect2(-p.w * 0.5, -p.h * 0.5, p.w * 0.75, p.h), Color("#39433d"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.w * 0.2, -p.h * 0.5), Vector2(p.w * 0.5, 0), Vector2(p.w * 0.2, p.h * 0.5)]), c)
		draw_line(Vector2(-p.w * 0.25, -p.h * 0.2), Vector2(p.w * 0.12, -p.h * 0.2), Color.WHITE, 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Dibuja un cuadro de una animación de sprites (hoja horizontal). `bottom`: ancla en la base
## (entidades); si no, centrada (proyectiles). `dir` voltea horizontalmente.
func _draw_anim(a: Dictionary, pos: Vector2, dir: int, t: int, bottom: bool, tint: Color = Color.WHITE, rotation_rad: float = 0.0) -> void:
	var n: int = a.frames
	var fr := 0
	if n > 1:
		var k := int(float(t) * float(a.fps) / 60.0)
		fr = (k % n) if a.loop else mini(k, n - 1)
	var fw: float = a.fw
	var fh: float = a.fh
	draw_set_transform(pos, rotation_rad, Vector2(float(dir), 1.0))
	var dest := Rect2(-fw * 0.5, -fh if bottom else -fh * 0.5, fw, fh)
	CharDB.draw_frame(self, a, fr, dest, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Clon: copia translúcida del dueño (su sprite de reposo/andar o una silueta con su color).
func _draw_clone(e: Dictionary, fade: float) -> void:
	var owner_f: Fighter = e.owner
	var tint := Color(0.75, 0.9, 1.0, 0.7 * fade)
	var sk: Dictionary = owner_f.skin
	if not sk.is_empty() and sk.get("has_sprites", false) and sk.anims.has("idle"):
		var moving: bool = e.t % 40 < 30 and sk.anims.has("walk")
		_draw_anim(sk.anims.walk if moving else sk.anims.idle, e.pos, e.dir, e.t, true, tint)
	else:
		var oc: Color = owner_f.data.color
		var body := Rect2(e.pos.x - e.w * 0.5, e.pos.y - e.h * 0.62, e.w, e.h * 0.62)
		draw_rect(body, Color(oc.darkened(0.2), 0.6 * fade))
		draw_circle(Vector2(e.pos.x, e.pos.y - e.h * 0.78), e.w * 0.3, Color(oc.lightened(0.3), 0.65 * fade))
		draw_rect(Rect2(e.pos.x + e.dir * e.w * 0.1, e.pos.y - e.h * 0.84, e.dir * e.w * 0.3, 4), Color(0, 0, 0, 0.8))
	draw_arc(Vector2(e.pos.x, e.pos.y - e.h * 0.5), e.h * 0.55, 0.0, TAU, 20, Color(0.75, 0.9, 1.0, 0.25 * fade), 2.0)
	_hp_bar(e)


func _hp_bar(e: Dictionary) -> void:
	if bool(e.get("spec", {}).get("invulnerable", false)):
		return
	var ratio := clampf(e.hp / float(e.spec.hp), 0.0, 1.0)
	var w := maxf(36.0, e.w)
	var top: float = e.pos.y - e.h - 12.0
	draw_rect(Rect2(e.pos.x - w * 0.5, top, w, 5), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(e.pos.x - w * 0.5, top, w * ratio, 5), Color("#7bd957").lerp(Color("#ff5a5a"), 1.0 - ratio))


func _draw_entity(e: Dictionary) -> void:
	if e.spec.get("hex", false):
		var box: Rect2 = fight.entity_rect(e)
		var fade_hex := minf(1.0, minf(e.t + 1, e.life) / 16.0)
		# Los paquetes pueden ilustrar su propio Hex: la hoja ocupa exactamente
		# el área mecánica del campo. Si no hay hoja, conservar el efecto previo.
		var custom = e.get("anim", null)
		if custom != null:
			var count: int = maxi(1, int(custom.frames))
			var index := int(float(e.t) * float(custom.fps) / 60.0)
			index = index % count if custom.loop else mini(index, count - 1)
			CharDB.draw_frame(self, custom, index, box, Color(1.0, 1.0, 1.0, fade_hex))
			return
		draw_rect(box, Color(0.94, 0, 0.14, 0.14 * fade_hex))
		for i in range(1, int(box.size.y), 5):
			var y := box.position.y + i
			var shift := fposmod(float(i * 91 + e.t * 5), box.size.x)
			draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(1, 0.15, 0.3, 0.12 * fade_hex))
			if i % 3 == 0:
				draw_line(Vector2(box.position.x + shift, y), Vector2(minf(box.end.x, box.position.x + shift + 45), y), Color(1, 0.5, 0.6, 0.42 * fade_hex), 2)
		for width in [18, 9, 4]:
			draw_rect(box, Color(1, 0, 0.13, fade_hex * 2.8 / width), false, width)
		draw_rect(box, Color(1, 0.8, 0.87, fade_hex), false, 1.6)
		return
	var c: Color = e.color
	if e.flash > 0:
		c = c.lerp(Color.WHITE, 0.7)
	# parpadeo durante el último segundo de vida
	var fade := 1.0
	if e.life < 60 and (e.life / 4) % 2 == 0:
		fade = 0.45
	if e.anim != null:
		_draw_anim(e.anim, e.pos, e.dir, e.t, true, Color(2.0, 2.0, 2.0, fade) if e.flash > 0 else Color(1, 1, 1, fade))
		if e.kind == "barrier" or e.kind == "turret" or e.kind == "summon" or e.kind == "clone":
			_hp_bar(e)
		return
	var r: Rect2 = fight.entity_rect(e)
	var pulse := 0.5 + 0.5 * sin(e.t * 0.2)
	match e.kind:
		"barrier":
			draw_rect(r, Color(c, 0.35 * fade))
			draw_rect(r, Color(c, 0.95 * fade), false, 3.0)
			draw_line(r.position, r.end, Color(c, 0.4 * fade), 2.0)
			_hp_bar(e)
		"trap":
			var armed: bool = e.t >= e.spec.arm
			var plate := Rect2(r.position.x, e.pos.y - 8.0, r.size.x, 8.0)
			draw_rect(plate, Color(c, (0.9 if armed else 0.35) * fade))
			if armed:
				draw_circle(Vector2(e.pos.x, e.pos.y - 12.0), 4.0 + 3.0 * pulse, Color(c, 0.8 * fade))
		"zone":
			draw_rect(r, Color(c, (0.14 + 0.12 * pulse) * fade))
			draw_rect(r, Color(c, 0.8 * fade), false, 2.0)
			for i in range(3):
				var yy: float = r.end.y - fmod(e.t * 1.5 + i * r.size.y / 3.0, r.size.y)
				draw_line(Vector2(r.position.x + 6.0, yy), Vector2(r.end.x - 6.0, yy), Color(c, 0.35 * fade), 2.0)
		"turret":
			draw_rect(Rect2(e.pos.x - e.w * 0.5, e.pos.y - e.h * 0.45, e.w, e.h * 0.45), Color(c.darkened(0.35), fade))
			var head := Vector2(e.pos.x, e.pos.y - e.h * 0.7)
			draw_circle(head, e.w * 0.36, Color(c, fade))
			draw_line(head, head + Vector2(e.dir * e.w * 0.8, 0), Color(c.lightened(0.3), fade), 7.0)
			_hp_bar(e)
		"clone":
			_draw_clone(e, fade)
		"summon":
			var bob := sin(e.t * 0.4) * 2.0
			draw_rect(Rect2(e.pos.x - e.w * 0.5, e.pos.y - e.h * 0.8 + bob, e.w, e.h * 0.8), Color(c.darkened(0.2), fade))
			draw_circle(Vector2(e.pos.x, e.pos.y - e.h * 0.9 + bob), e.w * 0.3, Color(c.lightened(0.2), fade))
			draw_rect(Rect2(e.pos.x + e.dir * e.w * 0.1, e.pos.y - e.h * 0.95 + bob, e.dir * e.w * 0.3, 4), Color.BLACK)
			_hp_bar(e)


func _draw_debug_panel(font: Font) -> void:
	draw_rect(Rect2(8, 150, 520, 470), Color(0, 0, 0, 0.62))
	var lines: Array = []
	lines.append("FPS %d · tick %d · semilla %d · hash %d" % [Engine.get_frames_per_second(), fight.tick_count, fight.match_seed, fight.state_hash() % 100000])
	lines.append("fase %s · ronda %d · entidades %d · proyectiles %d" % [fight.phase, fight.round_no, fight.entities.size(), fight.projectiles.size()])
	lines.append("scripts: acciones %d · violaciones %d" % [fight.script_stats.actions, fight.script_stats.violations])
	for f in [fight.f1, fight.f2]:
		var st: Array = []
		for k in f.status.keys():
			st.append("%s%d" % [k, int(f.status[k].t)])
		lines.append("J%d %s[%s] %s hp%d en%d %s" % [f.index, f.data.id, f.phase_id, Fighter.S.keys()[f.state], int(f.health), int(f.energy), " ".join(st)])
		if f.runner != null and f.runner.disabled:
			lines.append("   ! script desactivado")
	lines.append("--- registro ---")
	lines.append_array(fight.debug_log)
	var y := 176.0
	for l in lines:
		if y > 610.0:
			break
		draw_string(font, Vector2(16, y), str(l), HORIZONTAL_ALIGNMENT_LEFT, 504, 16, Color.WHITE)
		y += 20.0
	draw_string(font, Vector2(20, 700), "F3 / Select: ocultar depuración", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
