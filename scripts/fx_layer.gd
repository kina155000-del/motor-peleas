class_name FxLayer
extends Node2D
## Capa de efectos dibujada sobre los luchadores: proyectiles, chispas y depuración.

var fight = null
var _had_effects := false
var _last_effect_physics_frame := -1


func _process(_delta: float) -> void:
	var active := _has_effects()
	if active or _had_effects:
		var physics_frame := Engine.get_physics_frames()
		# Las posiciones/edades de FX solo cambian en ticks de simulación.
		# Conservar todos los comandos entre ticks, incluidos meteoritos,
		# rayos, climas y partículas. El último efecto desaparece al instante.
		if not Game.tv_performance_enabled() or active != _had_effects or physics_frame != _last_effect_physics_frame:
			queue_redraw()
			_last_effect_physics_frame = physics_frame
	_had_effects = active


func _has_effects() -> bool:
	if fight == null:
		return false
	if fight.debug or fight.freeze_t > 0 or fight.snap_flash > 0 or not fight.beam_clash.is_empty() or not fight.beam_clash_burst.is_empty():
		return true
	if fight.phase == "versus" and not is_instance_valid(fight.versus_overlay):
		return true
	for victim in [fight.f1, fight.f2]:
		if victim != null and victim.lift_ticks > 0:
			return true
	if fight.stage_events.active() or str(fight.stage.get("scene", "")) == "ocean":
		return true
	if not fight.stage.get("weather", {}).is_empty() or not fight.stage.get("wind", {}).is_empty():
		return true
	return not (fight.stage.get("hazards", []).is_empty()
		and fight.ultimate_fields.is_empty() and fight.zone_shakes.is_empty()
		and fight.auras.is_empty() and fight.afterimages.is_empty()
		and fight.portal_fx.is_empty() and fight.entities.is_empty()
		and fight.meteor_impacts.is_empty() and fight.projectiles.is_empty() and fight.projectile_clash_bursts.is_empty()
		and fight.reflected_beams.is_empty() and fight.shockwaves.is_empty()
		and fight.visual_events.is_empty() and fight.particles.is_empty()
		and fight.sparks.is_empty())


func _draw() -> void:
	if fight == null:
		return
	var font := ThemeDB.fallback_font
	_draw_hazards()
	_draw_weather(font)
	fight.stage_scene.draw_front(self, fight)
	fight.stage_events.draw(self, font)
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
				_draw_cosmic_portal(field, age, opacity)
			"blast":
				_draw_planetary_wave(field, age, opacity)
			"mind":
				var target: Fighter = field.owner.opp
				var point := target.pos - Vector2(0, target.data.h + 14)
				draw_circle(point, 44.0, Color("#efba37", opacity * 0.13))
				for i in range(3):
					var angle := age * (0.045 + i * 0.013) * (-1.0 if i == 1 else 1.0) + i * TAU / 3.0
					draw_arc(point, 22.0 + i * 8.0, angle, angle + 4.4, 40, Color("#ffe55d", opacity * 0.88), 2.8, true)
					draw_arc(point, 25.0 + i * 8.0, angle + 0.4, angle + 2.6, 32, Color("#fff5c0", opacity * 0.7), 1.5, true)
				for i in range(4):
					var angle := age * 0.065 + float(i) * TAU / 4.0
					var dir := Vector2.from_angle(angle)
					var side := dir.orthogonal()
					var at := point + dir * 42.0
					draw_colored_polygon(PackedVector2Array([at + dir * 7, at + side * 5, at - dir * 7, at - side * 5]), Color("#fbd372", opacity))
	if fight.freeze_t > 0 and fight.freezer != null and fight.chrono_prison:
		var prisoner: Fighter = fight.freezer.opp
		var point := prisoner.pos - Vector2(0, prisoner.data.h * 0.5)
		var radius := float(prisoner.data.h) * 0.59
		var t := float(fight.freeze_t)
		draw_set_transform(point, 0.0, Vector2(0.83, 1.0))
		draw_circle(Vector2.ZERO, radius, Color("#1c6f49", 0.15))
		draw_arc(Vector2.ZERO, radius + 3, 0.0, TAU, 72, Color("#62ff91", 0.28), 13, true)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 72, Color("#a1ffbf", 0.92), 3.5, true)
		draw_arc(Vector2.ZERO, radius * 0.77, -PI * 0.5, -PI * 0.5 + TAU * t / 240.0, 72, Color("#e9ffdf"), 4, true)
		for i in range(12):
			var unit := Vector2.from_angle(float(i) * TAU / 12.0)
			var notch := 0.76 if i % 3 == 0 else 0.84
			draw_line(unit * radius * notch, unit * radius * 0.94, Color("#b9ffd3"), 3.0 if i % 3 == 0 else 1.8, true)
		draw_set_transform(Vector2.ZERO)
		for k in range(3):
			var ang := t * 0.035 + k * TAU / 3.0
			draw_set_transform(point + Vector2(0, (k - 1) * radius * 0.54), sin(ang) * 0.12, Vector2(1.0, 0.27))
			draw_arc(Vector2.ZERO, radius * 0.9, ang, ang + 4.3, 48, Color("#75ffac", 0.5), 5, true)
			draw_arc(Vector2.ZERO, radius * 0.9, ang + 0.5, ang + 2.0, 30, Color("#d7ffe2", 0.9), 2, true)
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
		if fight.phase == "fight" and e.get("ray_visible", false) and e.hp > 0:
			var from: Vector2 = e.ray_start
			var to: Vector2 = e.ray_end
			var width: float = e.spec.ray.width
			var pulse := 0.87 + 0.13 * sin(float(e.t)*0.65)
			var color: Color = e.color
			draw_line(from, to, Color(color, 0.18), width * 3.1 * pulse, true)
			draw_line(from, to, Color(color, 0.8), width * 1.65 * pulse, true)
			draw_line(from, to, Color.WHITE, width * 0.43, true)
			draw_circle(from, width * 0.85 * pulse, Color(color, 0.8))
			draw_circle(from, width * 0.39, Color.WHITE)
			if e.get("ray_contact", false):
				draw_circle(to, width * 0.65 * pulse, Color(color, 0.45))
				draw_circle(to, width * 0.22, Color.WHITE)
		if fight.phase == "fight" and e.kind in ["summon", "clone"]:
			var viewer: Fighter = e.owner.opp
			if viewer != null and viewer.npc_focus.get("seq", -1) == e.seq and not viewer.aim_guide:
				var marker: Vector2 = e.pos - Vector2(0, e.h + 10)
				var tint := Color("#65d9ff") if viewer == fight.f1 else Color("#ff8078")
				draw_line(marker + Vector2(-7, -6), marker, tint, 3.0)
				draw_line(marker + Vector2(7, -6), marker, tint, 3.0)
	for impact in fight.meteor_impacts:
		_draw_meteor_impact(impact)
	for p in fight.projectiles:
		if p.get("meteor", false):
			_draw_meteor(p)
			continue
		if p.anim != null:
			var align := bool(p.get("align_velocity", false))
			var angle: float = p.vel.angle() if align else 0.0
			var actual_size := Vector2(p.w, p.h) if p.has("growth_ticks") else Vector2.ZERO
			_draw_anim(p.anim, p.pos, 1 if align else p.dir, int(p.get("anim_t", p.max_life - p.life)), false, Color.WHITE, angle, actual_size)
			continue
		if p.has("growth_ticks"):
			# A fallback energy sphere follows the exact expanding hitbox.
			draw_set_transform(p.pos, 0.0, Vector2(p.w, p.h) * 0.5)
			draw_circle(Vector2.ZERO, 1.0, Color(p.color, 0.5))
			draw_circle(Vector2.ZERO, 0.8, p.color)
			draw_circle(Vector2.ZERO, 0.36, Color.WHITE)
			draw_set_transform(Vector2.ZERO)
		else:
			_draw_weapon_projectile(p)
	for beam in fight.reflected_beams:
		var alpha := float(beam.life) / float(beam.max)
		if beam.get("visual_style", "energy") == "ice":
			Fighter.draw_ice_stream_on(self, beam.start, beam.finish, float(beam.width), int(fight.tick_count), false, alpha)
			continue
		draw_line(beam.start, beam.finish, Color(beam.color, alpha * 0.30), 22.0, true)
		draw_line(beam.start, beam.finish, Color(beam.color, alpha), 8.0, true)
		draw_line(beam.start, beam.finish, Color("#fff3ce", alpha), 2.8, true)
		draw_circle(beam.start, 10.0 * alpha + 2.0, Color("#ffe0a1", alpha))
	_draw_beam_clash()
	_draw_projectile_clashes()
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


## Clima y viento. No guarda estado: cada partícula sale del tick actual.
func _draw_weather(font: Font) -> void:
	var weather: Dictionary = fight.stage.get("weather", {})
	var wind: float = fight.wind_velocity()
	var t := float(fight.stage_tick_count)
	if not weather.is_empty():
		var kind := str(weather.type)
		var power := float(weather.intensity)
		if kind == "fog":
			for i in range(9):
				var fx_x := fposmod(float(i) * 173.0 + t * (0.3 + 0.07 * (i % 3)), 1680.0) - 200.0
				draw_set_transform(Vector2(fx_x, 430.0 + float((i * 67) % 190)), 0.0, Vector2(2.6, 0.55))
				draw_circle(Vector2.ZERO, 90.0, Color(0.86, 0.9, 0.95, 0.07 * power))
				draw_circle(Vector2.ZERO, 55.0, Color(0.86, 0.9, 0.95, 0.06 * power))
				draw_set_transform(Vector2.ZERO)
		else:
			# velocidad de caída, deriva lateral, color y cantidad base
			var look: Array = {"rain": [17.0, -2.0, Color(0.72, 0.84, 1.0, 0.55), 90],
				"storm": [21.0, -5.0, Color(0.72, 0.84, 1.0, 0.6), 130],
				"snow": [1.6, 0.3, Color(1, 1, 1, 0.85), 90],
				"sand": [0.7, 9.0, Color(0.95, 0.8, 0.52, 0.6), 110],
				"leaves": [1.7, 1.2, Color(0.55, 0.8, 0.38, 0.85), 34],
				"petals": [1.3, 0.9, Color(1.0, 0.72, 0.82, 0.9), 45],
				"embers": [-1.4, 0.4, Color(1.0, 0.62, 0.22, 0.85), 50]}[kind]
			var drift: float = float(look[1]) + wind * 2.0
			var weather_lines := PackedVector2Array()
			var batch := Game.tv_performance_enabled() and kind in ["rain", "storm", "sand"]
			for i in range(mini(220, int(float(look[3]) * power))):
				var speed := 0.75 + float((i * 37) % 50) / 100.0
				var y := fposmod(float((i * 211) % 760) + t * float(look[0]) * speed, 760.0) - 20.0
				var x := fposmod(float((i * 397) % 1360) + t * drift * speed, 1360.0) - 40.0
				match kind:
					"rain", "storm":
						if batch:
							weather_lines.append(Vector2(x, y))
							weather_lines.append(Vector2(x - drift * 1.3, y - float(look[0]) * 1.3))
						else:
							draw_line(Vector2(x, y), Vector2(x - drift * 1.3, y - float(look[0]) * 1.3), look[2], 1.5)
					"sand":
						if batch:
							weather_lines.append(Vector2(x, y))
							weather_lines.append(Vector2(x - 12.0 - absf(wind) * 4.0, y))
						else:
							draw_line(Vector2(x, y), Vector2(x - 12.0 - absf(wind) * 4.0, y), look[2], 2.0)
					"leaves", "petals":
						x += sin(t * 0.05 + i) * 18.0
						draw_set_transform(Vector2(x, y), t * 0.04 * speed + i, Vector2(1.0, 0.5))
						draw_circle(Vector2.ZERO, 4.0 + float(i % 3), look[2])
						draw_set_transform(Vector2.ZERO)
					_:
						x += sin(t * 0.03 + i * 1.7) * 14.0
						draw_circle(Vector2(x, y), 1.4 + float(i % 3), look[2])
			if not weather_lines.is_empty():
				draw_multiline(weather_lines, look[2], 2.0 if kind == "sand" else 1.5)
			# Relámpago suave y poco frecuente (unos 7 s) para no molestar a la vista.
			if kind == "storm" and int(t) % 420 < 8:
				draw_rect(Rect2(0, 0, 1280, 720), Color(0.85, 0.92, 1.0, 0.16 * (1.0 - float(int(t) % 420) / 8.0)))
	if absf(wind) > 0.25:
		var arrows := ">>>" if wind > 0.0 else "<<<"
		draw_string(font, Vector2(540, 128), "VIENTO " + arrows, HORIZONTAL_ALIGNMENT_CENTER, 200, 20, Color(1, 1, 1, clampf(absf(wind) / 2.0, 0.35, 0.95)))


func _draw_hazards() -> void:
	for h in fight.stage.get("hazards", []):
		var on: bool = fight.hazard_active(h)
		var col: Color = h.color
		var a := 0.85 if on else 0.18
		var t := float(fight.tick_count)
		# El fuego sale de la zona que realmente daña, aunque esté elevada.
		var base_y := Game.GROUND_Y
		if float(h.get("y", -1.0)) >= 0.0:
			base_y = float(h.y) + float(h.height)
		elif bool(fight.stage.get("custom_ground", false)):
			base_y = fight.stage_spawn_y(float(h.x) + float(h.w) * 0.5)
		draw_rect(Rect2(h.x, base_y - 4.0, h.w, 12.0), Color(col, a * 0.8))
		draw_rect(Rect2(h.x, base_y - 4.0, h.w, 3.0), Color(col.lightened(0.4), a))
		if on:
			var n := int(h.w / 14.0) + 1
			for i in range(n):
				var x: float = h.x + 7.0 + i * 14.0
				if x > h.x + h.w:
					break
				var hgt := 10.0 + 14.0 * absf(sin(t * 0.09 + float(i) * 1.7))
				if str(h.kind) == "heal":
					draw_line(Vector2(x, base_y - 4.0), Vector2(x, base_y - 4.0 - hgt * 0.8), Color(col, 0.6), 2.0)
				else:
					draw_colored_polygon(PackedVector2Array([Vector2(x - 6, base_y - 4.0), Vector2(x, base_y - 4.0 - hgt), Vector2(x + 6, base_y - 4.0)]), Color(col, 0.75))


## Borde de portal y oleaje cósmico. Todo es 2D; no hay shaders ni
## modelos 3D, y la geometría está acotada también en Android Lite.
func _draw_cosmic_portal(field: Dictionary, age: float, opacity: float) -> void:
	var half_width := float(field.get("width", 1120.0)) * 0.51
	var open_amount := smoothstep(0.0, 10.0, age)
	var alpha := opacity * open_amount
	var point: Vector2 = field.center
	draw_rect(Rect2(0, 0, 1280, 720), Color("#15325b", alpha * 0.10))
	draw_set_transform(point, 0.0, Vector2(maxf(0.05, open_amount), 0.13))
	draw_circle(Vector2.ZERO, half_width * 1.05, Color("#356de5", alpha * 0.16))
	draw_circle(Vector2.ZERO, half_width, Color("#172447", alpha * 0.94))
	draw_circle(Vector2.ZERO, half_width * 0.83, Color("#292452", alpha * 0.82))
	draw_circle(Vector2.ZERO, half_width * 0.51, Color("#10182e", alpha * 0.94))
	for i in range(6):
		var radius := half_width * (1.0 - i * 0.13)
		var angle := age * (0.019 + i * 0.004) * (-1.0 if i % 2 else 1.0) + float(i) * 1.1
		draw_arc(Vector2.ZERO, radius, angle, angle + 5.25, 80, Color("#417ce3", alpha * (0.40 + 0.08 * float(i % 3))), 21.0 if i < 2 else 12.0, true)
		draw_arc(Vector2.ZERO, radius, angle + 0.2, angle + 4.8, 80, Color("#71e6ff", alpha * 0.95), 4.5 if i < 2 else 2.4, true)
		draw_arc(Vector2.ZERO, radius, angle + 0.7, angle + 1.9, 40, Color("#ddfbff", alpha), 6.0, true)
	draw_set_transform(Vector2.ZERO)
	# Estrellas pequeñas en el plano real para que no se deformen con la elipse.
	for i in range(26):
		var angle := float(i) * 2.39996 + age * 0.009
		var r := half_width * (0.16 + 0.76 * fposmod(float(i) * 0.61803, 1.0))
		var at := point + Vector2(cos(angle) * r * open_amount, sin(angle) * r * 0.115)
		var pulse := 0.4 + 0.6 * absf(sin(age * 0.07 + float(i) * 2.17))
		draw_circle(at, 1.1 + 2.1 * pulse, Color("#c5f3ff", alpha * pulse))
		if i % 5 == 0:
			draw_line(at - Vector2(5, 0), at + Vector2(5, 0), Color("#91e7ff", alpha * pulse), 1.0, true)
			draw_line(at - Vector2(0, 4), at + Vector2(0, 4), Color("#e4fbff", alpha * pulse), 1.0, true)


func _draw_meteor(p: Dictionary) -> void:
	var size := float(p.get("meteor_scale", 1.0))
	var angle: float = p.vel.angle() - PI * 0.5
	var seed_value := int(p.get("meteor_seed", 0))
	var t := float(p.get("anim_t", 0))
	var pulse := sin(t * 0.31 + float(seed_value)) * 0.12
	var drift := sin(t * 0.18 + float(seed_value) * 0.7) * 8.0
	draw_set_transform(p.pos, angle, Vector2.ONE * size)
	# Cola larga de plasma, sin ocultar el núcleo de roca.
	draw_colored_polygon(PackedVector2Array([Vector2(-37, -8), Vector2(-24, -62), Vector2(drift - 5, -139), Vector2(23, -58), Vector2(38, -4), Vector2(15, 23), Vector2(-20, 22)]), Color("#245fd7", 0.24 + pulse))
	draw_colored_polygon(PackedVector2Array([Vector2(-23, -6), Vector2(-14, -49), Vector2(drift, -115), Vector2(13, -52), Vector2(25, -8), Vector2(8, 13), Vector2(-10, 14)]), Color("#29b4ff", 0.49))
	draw_colored_polygon(PackedVector2Array([Vector2(-11, -9), Vector2(-5, -43), Vector2(drift, -80), Vector2(6, -47), Vector2(15, -9)]), Color("#d5fbff", 0.72))
	draw_circle(Vector2.ZERO, 32, Color("#48b6ff", 0.18))
	draw_set_transform(Vector2.ZERO)
	if p.anim != null:
		var a: Dictionary = p.anim
		var n := maxi(1, int(a.frames))
		var fr := int(t * float(a.fps) / 60.0) % n
		var fw := float(a.fw) * size
		var fh := float(a.fh) * size
		draw_set_transform(p.pos, angle, Vector2.ONE)
		CharDB.draw_frame(self, a, fr, Rect2(-fw * 0.5, -fh * 0.5, fw, fh), Color.WHITE)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_set_transform(p.pos, angle, Vector2.ONE * size)
		var points := PackedVector2Array([Vector2(-28,-9),Vector2(-15,-27),Vector2(15,-26),Vector2(29,-6),Vector2(21,23),Vector2(-7,29),Vector2(-27,12)])
		draw_colored_polygon(points, Color("#484764"))
		draw_polyline(PackedVector2Array([points[0],points[1],points[2],points[3],points[4],points[5],points[6],points[0]]), Color("#9be9ff"), 2.4, true)
		draw_colored_polygon(PackedVector2Array([Vector2(-15,-26),Vector2(15,-26),Vector2(10,-2),Vector2(-10,5),Vector2(-27,-8)]), Color("#858ba8"))
		draw_line(Vector2(10,-2), Vector2(-10,5), Color("#ffc182"), 3.0, true)
		draw_set_transform(Vector2.ZERO)


func _draw_meteor_impact(impact: Dictionary) -> void:
	var ratio := float(impact.life) / float(impact.max)
	var age := 1.0 - ratio
	var s := float(impact.scale)
	var at: Vector2 = impact.pos
	var ground: bool = impact.floor
	var radius := (9.0 + age * 71.0) * s
	var seed_value := float(impact.seed)
	draw_set_transform(at, 0.0, Vector2(1.0, 0.35 if ground else 1.0))
	draw_circle(Vector2.ZERO, radius * 0.7, Color("#367cff", ratio * 0.18))
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color("#72d9ff", ratio * 0.85), 2.6 + ratio * 5.0, true)
	draw_arc(Vector2.ZERO, radius * 0.72, 0, TAU, 32, Color("#ffc16b", ratio * 0.85), 2.1, true)
	draw_set_transform(Vector2.ZERO)
	if ratio > 0.65:
		draw_circle(at - Vector2(0, 7.0 if ground else 0.0), 22.0 * s * ratio, Color("#fff4ca", (ratio - 0.6) * 2.0))
	for i in range(6):
		var theta := float(i) * TAU / 6.0 + seed_value * 1.7
		var dir := Vector2.from_angle(theta)
		if ground:
			dir.y = -absf(dir.y)
		var at_shard := at + dir * radius * 0.85 + Vector2(0, -38.0 * sin(age * PI) if ground else 0.0)
		var side := dir.orthogonal()
		var r := (3.0 + 2.0 * float(i % 3)) * s * ratio
		draw_colored_polygon(PackedVector2Array([at_shard + dir * r * 1.8, at_shard + side * r, at_shard - dir * r, at_shard - side * r]), Color("#53627d", ratio))
		draw_line(at_shard - side * r, at_shard + dir * r * 1.8, Color("#c1edff", ratio), 1.5, true)


func _draw_planetary_wave(field: Dictionary, age: float, opacity: float) -> void:
	var radius := maxf(1.0, 560.0 * age / 32.0)
	var center: Vector2 = field.center
	draw_circle(center, radius, Color("#8436cc", opacity * 0.10))
	draw_arc(center, radius, 0, TAU, 100, Color("#6c3ad2", opacity * 0.4), 42.0 * opacity + 6.0, true)
	draw_arc(center, radius, 0, TAU, 100, Color("#d58aff", opacity * 0.95), 13.0, true)
	draw_arc(center, maxf(1.0, radius - 12.0), 0, TAU, 100, Color("#fff0ff", opacity), 3.0, true)
	for i in range(12):
		var ang := float(i) * TAU / 12.0 + age * 0.025
		var unit := Vector2.from_angle(ang)
		var side := unit.orthogonal()
		var edge := center + unit * radius
		var tail := center + unit * maxf(0.0, radius - 61.0)
		draw_colored_polygon(PackedVector2Array([tail, edge + side * 10, edge + unit * 29, edge - side * 8]), Color("#d9a6ff", opacity * 0.54))
		draw_line(tail, edge + unit * 16, Color("#fff0ff", opacity * 0.86), 2.0, true)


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
func _draw_anim(a: Dictionary, pos: Vector2, dir: int, t: int, bottom: bool, tint: Color = Color.WHITE, rotation_rad: float = 0.0, actual_size: Vector2 = Vector2.ZERO) -> void:
	var n: int = a.frames
	var fr := 0
	if n > 1:
		var k := int(float(t) * float(a.fps) / 60.0)
		fr = (k % n) if a.loop else mini(k, n - 1)
	var fw: float = actual_size.x if actual_size.x > 0.0 else a.fw
	var fh: float = actual_size.y if actual_size.y > 0.0 else a.fh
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
	if e.spec.get("domain", false):
		return # stage paints domains behind fighters
	if e.spec.get("targeted_strike", false):
		var target: Vector2 = e.pos
		var col: Color = e.color
		if not e.get("strike_done", false):
			# Honest, small tracking warning; no premature lightning/hit.
			var progress := clampf(float(e.t) / float(e.spec.arm), 0.0, 1.0)
			draw_arc(target, 30.0 - 10.0 * progress, 0.0, TAU, 20, Color(col, 0.48 + progress * 0.4), 2.0)
			return
		var age := maxi(0, int(e.t) - int(e.spec.arm))
		var bolt_height := maxf(96.0, target.y + 20.0)
		var fade := clampf(float(e.life) / 8.0, 0.0, 1.0)
		if e.anim != null:
			_draw_anim(e.anim, target, 1, age, true, Color(1, 1, 1, fade), 0.0, Vector2(e.w, bolt_height))
		else:
			var points := PackedVector2Array()
			for i in range(9):
				var u := float(i) / 8.0
				var dx := (0.0 if i == 8 else sin(float(i) * 2.9) * 12.0)
				points.append(target + Vector2(dx, -bolt_height * (1.0 - u)))
			draw_polyline(points, Color(col, fade * 0.4), 10.0)
			draw_polyline(points, Color.WHITE * Color(1,1,1,fade), 3.0)
		return
	if e.has("prop"):
		var area: Rect2 = fight.entity_rect(e)
		if area.end.x < -20.0 or area.position.x > 1300.0:
			return
		var health := clampf(float(e.hp) / float(e.spec.hp), 0.0, 1.0)
		StageProps.draw(self, e.prop, area, e.color, health, e.flash > 0, e.t)
		if health < 1.0:
			_hp_bar(e)
		return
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
		_draw_anim(e.anim, e.pos, e.dir, int(e.get("anim_t", e.t)), true, Color(2.0, 2.0, 2.0, fade) if e.flash > 0 else Color(1, 1, 1, fade))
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

## Núcleo blanco, coronas de ambos colores, arcos y chispas entrantes.
## El radio aumenta con el reloj de simulación, nunca con FPS de dibujo.
func _draw_beam_clash() -> void:
	var clash: Dictionary = fight.beam_clash
	if not clash.is_empty():
		var center: Vector2 = clash.point
		var ratio := clampf(float(clash.ticks) / 300.0, 0.0, 1.0)
		var age := float(clash.ticks)
		var r := lerpf(13.0, 67.0, pow(ratio, 0.75))
		var c1: Color = clash.color1
		var c2: Color = clash.color2
		var blend := c1.lerp(c2, 0.5)
		var pulse := 1.0 + 0.06 * sin(age * 0.32)
		draw_circle(center, r * 2.1, Color(blend, 0.07))
		draw_circle(center, r * 1.55, Color(blend, 0.12))
		draw_circle(center, r * pulse, Color(blend, 0.52))
		for i in range(6):
			var phase := age * (0.043 + i * 0.007) * (-1 if i % 2 else 1) + i * TAU / 6.0
			var col := c1 if i % 2 == 0 else c2
			draw_arc(center, r * (0.87 + i * 0.095), phase, phase + 1.85, 20, Color(col, 0.35), 7.5, true)
			draw_arc(center, r * (0.87 + i * 0.095), phase, phase + 1.85, 20, col.lerp(Color.WHITE, 0.45), 2.2, true)
		draw_circle(center, r * 0.76, blend.lerp(Color.WHITE, 0.60))
		draw_circle(center, r * 0.51, Color(1.0, 1.0, 1.0, 0.97))
		for i in range(12):
			var angle := float(i) * TAU / 12.0 + sin(age * 0.08 + i) * 0.18
			var d := Vector2.from_angle(angle)
			var dist := r * (1.12 + fposmod(float(i) * 0.37 - age * 0.025, 1.0))
			var col := c1 if i % 2 == 0 else c2
			draw_line(center + d * dist, center + d * (dist + r * 0.28), Color(col, 0.75), 2.0, true)
		draw_arc(center, r + 10.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 48, Color.WHITE, 2.5, true)
	var burst: Dictionary = fight.beam_clash_burst
	if not burst.is_empty():
		var center: Vector2 = burst.point
		var progress := 1.0 - float(burst.life) / float(burst.max)
		var r := lerpf(65.0, float(burst.radius), 1.0 - pow(1.0 - progress, 2.0))
		var opacity := 1.0 - progress
		var color: Color = burst.color1.lerp(burst.color2, 0.5)
		draw_circle(center, r * 0.94, Color(color.lerp(Color.WHITE, 0.7), opacity * 0.21))
		for i in range(3):
			draw_arc(center, r * (1.0 - i * 0.15), 0.0, TAU, 64, Color(color.lerp(Color.WHITE, 0.8), opacity * (0.85 - i * 0.21)), 7.0 - i * 2.0, true)
		draw_circle(center, r * 0.32, Color(1.0, 1.0, 1.0, opacity * opacity))



## Estallido instantáneo: dos coronas de los colores originales, núcleo blanco
## y onda expansiva. No depende de FPS, rayos continuos ni recursos externos.
func _draw_projectile_clashes() -> void:
	for burst in fight.projectile_clash_bursts:
		var center: Vector2 = burst.point
		var progress := 1.0 - float(burst.life) / float(burst.max)
		var opacity := 1.0 - progress
		var r := lerpf(18.0, float(burst.radius), 1.0 - pow(1.0 - progress, 2.0))
		var c1: Color = burst.color1
		var c2: Color = burst.color2
		var blend := c1.lerp(c2, 0.5)
		draw_circle(center, r * 0.9, Color(blend.lerp(Color.WHITE, 0.5), 0.16 * opacity))
		draw_circle(center, r * 0.32, Color(1.0, 1.0, 1.0, opacity * opacity))
		for i in range(4):
			var angle := float(i) * TAU / 4.0 + progress * 1.8
			var color := c1 if i % 2 == 0 else c2
			draw_arc(center, r, angle, angle + PI * 0.48, 20, Color(color, opacity), 5.0, true)
			draw_arc(center, r * 0.72, angle + 0.25, angle + PI * 0.58, 16, Color(color.lerp(Color.WHITE, 0.5), opacity * 0.75), 2.5, true)
