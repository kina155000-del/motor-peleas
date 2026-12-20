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
	for p in fight.projectiles:
		var c: Color = p.color
		var r := Rect2(p.pos.x - p.w * 0.5, p.pos.y - p.h * 0.5, p.w, p.h)
		draw_line(Vector2(p.pos.x - p.dir * p.w * 1.2, p.pos.y), p.pos, Color(c, 0.45), maxf(2.0, p.h * 0.45))
		draw_rect(r.grow(4), Color(c, 0.25))
		if absf(p.w - p.h) < 8.0:
			draw_circle(p.pos, p.w * 0.5, c)
			draw_circle(p.pos, p.w * 0.25, Color.WHITE)
		else:
			draw_rect(r, c)
	for s in fight.sparks:
		var t := float(s.t) / float(s.dur)
		var rad: float = s.rad * (1.0 - t) * 60.0 + 8.0
		draw_arc(s.pos, rad, 0.0, TAU, 24, Color(s.color, t), 4.0)
		draw_circle(s.pos, rad * 0.35 * t, Color(1, 1, 1, t))
		if s.text != "":
			draw_string(font, s.pos + Vector2(-60, -44 - (1.0 - t) * 30.0), s.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 26, Color(1, 1, 1, t))
	if fight.debug:
		for f in [fight.f1, fight.f2]:
			draw_rect(f.hurtbox(), Color(0.2, 1, 0.4), false, 2.0)
			if f.is_active():
				draw_rect(Combat.world_hitbox(f.pos, f.facing, f.attack.hitbox), Color(1, 0.2, 0.2), false, 3.0)
		for p in fight.projectiles:
			draw_rect(Rect2(p.pos.x - p.w * 0.5, p.pos.y - p.h * 0.5, p.w, p.h), Color(1, 0.2, 0.2), false, 2.0)
		draw_string(font, Vector2(20, 700), "FPS %d  |  ticks 60 Hz fijos  |  F3 / Select: ocultar" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
