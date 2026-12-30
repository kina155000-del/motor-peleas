class_name RelayHud
extends Control
## Compañeros en espera: translúcidos a cada lado, con su vida (la parte roja es
## la que todavía recuperarán), su ulti y el control que los llama.

var fight = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.68


func _process(_delta: float) -> void:
	visible = fight != null and fight.relay != null and fight.phase in ["intro", "fight", "round_end"]
	if visible:
		queue_redraw()


func control_name(p: int, slot: int) -> String:
	var act := "swap%d" % (slot + 1)
	var button := int(Controls.bindings[p][act].joy)
	var human := p == 1 and Game.mode != "ai_vs_ai" or Game.mode == "versus"
	if not human:
		return "CPU"
	var keyboard := Controls.key_name(int(Controls.bindings[p][act].key)).replace("BracketLeft", "[").replace("BracketRight", "]")
	if Input.get_connected_joypads().is_empty() or button < 0:
		return keyboard
	match button:
		JOY_BUTTON_DPAD_LEFT: return "Cruceta ◀"
		JOY_BUTTON_DPAD_RIGHT: return "Cruceta ▶"
	return Controls.joy_label(button, Controls.device_for(p))


func _bar(r: Rect2, ratio: float, color: Color, extra: float = 0.0) -> void:
	draw_rect(r, Color(0, 0, 0, 0.8))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ratio + extra, 0.0, 1.0), r.size.y)), Color("#c2413f"))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0.0, 1.0), r.size.y)), color)


func _draw() -> void:
	var scale_ui := minf(size.x / 1280.0, size.y / 720.0)
	draw_set_transform((size - Vector2(1280, 720) * scale_ui) * 0.5, 0.0, Vector2(scale_ui, scale_ui))
	var font := ThemeDB.fallback_font
	for side in 2:
		var mates: Array = fight.relay.bench(side)
		for i in mates.size():
			var f: Fighter = mates[i]
			var at := Vector2(1014.0 if side == 1 else 26.0, 226.0 + i * 66.0)
			var out: bool = f.health <= 0.0
			draw_rect(Rect2(at, Vector2(240, 58)), Color(0.04, 0.05, 0.09, 0.85))
			draw_rect(Rect2(at, Vector2(240, 58)), Color(f.data.color), false, 2.0)
			var box := Rect2(at + Vector2(5, 5), Vector2(48, 48))
			var tex = CharDB.get_portrait(f.data.id, str(f.skin.get("id", "")))
			if tex != null:
				draw_texture_rect(tex, PortraitView.fitted_rect(tex, box), false, Color(0.35, 0.35, 0.35) if out else Color.WHITE)
			else:
				draw_rect(box, Color(f.data.color).darkened(0.7 if out else 0.3))
			draw_string(font, at + Vector2(60, 18), str(f.data.name), HORIZONTAL_ALIGNMENT_LEFT, 172, 15, Color.WHITE)
			var ratio := f.health / f.max_health
			_bar(Rect2(at + Vector2(60, 23), Vector2(172, 10)), ratio, Color("#46d17a"), 0.0 if out else f.relay_pool / f.max_health)
			var energy := f.energy / f.energy_max
			_bar(Rect2(at + Vector2(60, 36), Vector2(172, 6)), energy, Color("#ffd166") if energy >= 0.999 else Color("#4aa8ff"))
			var note := "K.O." if out else control_name(side + 1, i)
			draw_string(font, at + Vector2(60, 55), note, HORIZONTAL_ALIGNMENT_RIGHT, 172, 12, Color("#ff8a80") if out else Color("#d8ddf5"))
