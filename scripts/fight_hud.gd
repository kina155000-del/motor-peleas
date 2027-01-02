class_name FightHud
extends Control
## HUD del combate: retrato, vida (con estela de daño), escudo, energía de ulti,
## temporizador, rondas, combos y mensajes.

var fight = null
var lag := [1.0, 1.0]            # estela de daño de cada barra de vida
var portraits := [null, null]
var _shown := [null, null]      # cambia con los relevos
var _t := 0
var _tv_hud_elapsed := 0.0
var _tv_last_key: Array = []
var _tv_last_hp := [0.0, 0.0]
const TV_HUD_PERIOD := 1.0 / 30.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if fight != null and fight.f1 != null:
		_show(0, fight.f1)
		_show(1, fight.f2)


func _show(i: int, f: Fighter) -> void:
	_shown[i] = f
	portraits[i] = CharDB.get_portrait(f.data.id, str(f.skin.get("id", "")))
	lag[i] = f.health / f.max_health


func _process(delta: float) -> void:
	_t += 1
	if fight != null and fight.f1 != null:
		var fs := [fight.f1, fight.f2]
		for i in range(2):
			if fs[i] != _shown[i]:
				_show(i, fs[i])
			var r: float = fs[i].health / fs[i].max_health
			if r >= lag[i]:
				lag[i] = r
			else:
				lag[i] = maxf(r, lag[i] - 0.006)
	if not Game.tv_performance_enabled() or _tv_hud_due(delta, _tv_urgent_change()):
		queue_redraw()


## Presentación exclusivamente. El HUD conserva todas sus barras e indicadores,
## pero no vuelve a crear texto/geometría a 60 Hz si el cambio no es urgente.
## A 30 fps o menos no se pierde ningún frame.
func _tv_hud_due(delta: float, urgent: bool) -> bool:
	_tv_hud_elapsed += maxf(0.0, delta)
	if urgent or _tv_hud_elapsed >= TV_HUD_PERIOD - 0.0001:
		_tv_hud_elapsed = 0.0 if urgent else maxf(0.0, fmod(_tv_hud_elapsed, TV_HUD_PERIOD))
		# Evitar un acumulador casi igual al período por error de redondeo.
		if _tv_hud_elapsed >= TV_HUD_PERIOD - 0.0001:
			_tv_hud_elapsed = 0.0
		return true
	return false


func _tv_urgent_change() -> bool:
	if fight == null or fight.f1 == null or fight.f2 == null:
		return false
	var key: Array = [fight.phase, fight.round_no, fight.msg if fight.msg_t > 0 else "", fight.wins[0], fight.wins[1], Game.rounds_to_win]
	var fs := [fight.f1, fight.f2]
	var urgent := false
	for i in range(2):
		var f: Fighter = fs[i]
		# Golpes y cambios de fase/estado visibles de inmediato; regeneración
		# fraccionaria y estelas siguen avanzando en cada _process.
		urgent = urgent or absf(f.health - float(_tv_last_hp[i])) >= 1.0
		key.append_array([f.phase_id, f.data.id, f.combo_display if f.combo_t > 0 else 0,
			f.energy >= f.energy_max * 0.999, f.guard_meter <= float(f.data.slots.escudo.meter) * 0.02,
			f.state == Fighter.S.GUARD, f.status.keys(), f.has_saitama_comeback()])
		_tv_last_hp[i] = f.health
	if key != _tv_last_key:
		urgent = true
		_tv_last_key = key
	return urgent


func _text(s: String, pos: Vector2, size: int, col: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var f := ThemeDB.fallback_font
	draw_string_outline(f, pos, s, align, width, size, maxi(3, size / 6), Color(0, 0, 0, 0.9))
	draw_string(f, pos, s, align, width, size, col)


## Barra con marco, brillo y (opcional) estela, marcas cada 25 % y etiqueta.
func _bar(r: Rect2, ratio: float, col: Color, from_right: bool, trail: float = -1.0, label: String = "", label_size: int = 14) -> void:
	draw_rect(r.grow(3), Color(0, 0, 0, 0.78))
	draw_rect(r.grow(3), Color(1, 1, 1, 0.16), false, 1.0)
	draw_rect(r, Color("#1b2033"))
	ratio = clampf(ratio, 0.0, 1.0)
	if trail > ratio:
		var tw := r.size.x * clampf(trail, 0.0, 1.0)
		draw_rect(Rect2(r.position.x + (r.size.x - tw if from_right else 0.0), r.position.y, tw, r.size.y), Color("#ffe08a", 0.85))
	var w := r.size.x * ratio
	var fr := Rect2(r.position.x + (r.size.x - w if from_right else 0.0), r.position.y, w, r.size.y)
	draw_rect(fr, col)
	draw_rect(Rect2(fr.position.x, fr.position.y, fr.size.x, r.size.y * 0.4), Color(1, 1, 1, 0.2))
	draw_rect(Rect2(fr.position.x, fr.end.y - r.size.y * 0.2, fr.size.x, r.size.y * 0.2), Color(0, 0, 0, 0.18))
	for q in [0.25, 0.5, 0.75]:
		var x: float = r.position.x + r.size.x * float(q)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.35), 1.0)
	if label != "":
		var al := HORIZONTAL_ALIGNMENT_RIGHT if from_right else HORIZONTAL_ALIGNMENT_LEFT
		var lx := r.position.x + (-6.0 if from_right else 6.0)
		_text(label, Vector2(lx, r.end.y - maxf(0.0, (r.size.y - label_size) * 0.5) - 2.0), label_size, Color(1, 1, 1, 0.9), al, r.size.x)


func _side(f: Fighter, idx: int, right: bool) -> void:
	var px := 1168.0 if right else 40.0                    # retrato
	var bx := 720.0 if right else 124.0                    # barras
	var bw := 436.0
	var hp := f.health / f.max_health
	# Retrato
	var box := Rect2(px, 24, 72, 72)
	draw_rect(box.grow(3), Color(0, 0, 0, 0.78))
	var tex = portraits[idx]
	if str(f.data.get("visual_mode", "")) == "stickman":
		var col: Color = f.custom_color if f.has_custom_color else Color(f.data.color)
		var ui_scale := minf(size.x / 1280.0, size.y / 720.0)
		var ui_offset := (size - Vector2(1280.0, 720.0) * ui_scale) * 0.5
		draw_rect(box, Color("#1b1b2e"))
		var ctx := {"kind": "idle", "t": 0, "state_t": 0, "af": 0, "slot": "", "vy": 0.0}
		StickmanDraw.render(self, StickmanDraw.pose(ctx), col, 58.0, 0, ui_offset + Vector2(px + 36.0, 92.0) * ui_scale, ui_scale)
		draw_set_transform(ui_offset, 0.0, Vector2(ui_scale, ui_scale))
	elif tex != null:
		draw_texture_rect(tex, PortraitView.fitted_rect(tex, box), false)
	else:
		draw_rect(box, Color(f.data.color).darkened(0.5))
		_text(str(f.data.name).substr(0, 1).to_upper(), Vector2(px, 74), 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 72)
	draw_rect(box, Color(f.data.color), false, 3.0)

	# Vida
	var low := hp < 0.25
	var hp_col := Color("#46d17a")
	if low:
		hp_col = Color("#ff5a5a").lerp(Color("#ffb0a0"), 0.5 + 0.5 * sin(_t * 0.25))
	elif hp < 0.5:
		hp_col = Color("#e6c84a")
	_bar(Rect2(bx, 26, bw, 26), hp, hp_col, right, lag[idx], "%d / %d" % [int(ceil(f.health)), int(f.max_health)], 15)

	# Escudo (guardia): se vacía al bloquear y se recarga solo
	var gmax := float(f.data.slots.escudo.meter)
	var gr := f.guard_meter / gmax
	var broken := gr <= 0.02
	var gcol := Color("#8fd3ff")
	if f.state == Fighter.S.GUARD:
		gcol = Color("#c8ecff")
	if broken:
		gcol = Color("#ff5a5a")
	elif gr < 0.3:
		gcol = Color("#ffa24a").lerp(Color("#ffd9a8"), 0.5 + 0.5 * sin(_t * 0.3))
	_bar(Rect2(bx, 62, bw * 0.7, 12), gr, gcol, right, -1.0, "ESCUDO ROTO" if broken else "ESCUDO", 12)

	# Energía de ulti: brilla cuando está lista
	var er := f.energy / f.energy_max
	var supers_allowed := Game.ultimates or Game.tutorial_active
	var full := er >= 0.999 and supers_allowed
	var ecol := Color("#4aa8ff")
	if full:
		ecol = Color("#ffd166").lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 0.2))
	_bar(Rect2(bx, 82, bw * 0.7, 12), er, ecol, right, -1.0, "¡ULTI LISTA!" if full else ("ULTI" if supers_allowed else "SIN ULTI"), 12)

	# La columna libre al final de las barras evita tapar victorias y estados.
	var meter: Dictionary = f.data.get("script_meter", {})
	if not meter.is_empty() and f.runner != null:
		var ratio := clampf(float(f.runner.vars.get(meter.variable, 0.0)) / meter.maximum, 0.0, 1.0)
		var fill: Color = meter.color
		if ratio >= 1.0:
			fill = fill.lerp(Color.WHITE, 0.18 + 0.12 * sin(_t * 0.15))
		_bar(Rect2(bx + bw * 0.73, 65, bw * 0.27, 26), ratio, fill, right, -1.0, "%s %d%%" % [meter.label, roundi(ratio * 100)], 12)

	# Victorias de la serie: debajo de las tres barras de este jugador.
	for i in range(0 if Game.tutorial_active else Game.rounds_needed()):
		var vx := bx + (bw - 10.0 - i * 22.0 if right else 10.0 + i * 22.0)
		draw_circle(Vector2(vx, 106.0), 7.0, Color("#ffd166") if fight.wins[idx] > i else Color("#3a3f58"))
		draw_arc(Vector2(vx, 106.0), 7.0, 0.0, TAU, 16, Color(1, 1, 1, 0.28), 1.0)

	# Estados activos (iconos de color)
	var sx := bx + (bw - 12.0 if right else 0.0)
	var i := 0
	for k in f.status.keys():
		var c := Color("#9fd4ff")
		match str(k):
			"burn": c = Color("#ff8a3d")
			"poison": c = Color("#7bd957")
			"bleed": c = Color("#d84a4a")
			"haste": c = Color("#ffe27a")
			"armor": c = Color("#b8c4d8")
			"might": c = Color("#ff7a59")
			"regen": c = Color("#69f0ae")
		var cx := sx + (-i * 16.0 if right else i * 16.0 + 6.0)
		draw_circle(Vector2(cx + (6.0 if right else 0.0), 126.0), 6.0, c)
		draw_arc(Vector2(cx + (6.0 if right else 0.0), 126.0), 6.0, 0.0, TAU, 12, Color(0, 0, 0, 0.7), 1.5)
		i += 1

	# Nombre
	var nm: String = f.data.name
	if idx == 1 and Game.mode == "npc":
		nm += "  (NPC)"
	elif idx == 1 and Game.mode == "training" and not Game.tutorial_active:
		nm += "  (MUÑECO DE PRUEBA)"
	if f.mirror_active:
		nm += "  ‹%s +15%%›" % str(f.data.get("phase_name", f.mirror_source_id))
	elif f.phase_id != "base":
		nm += "  ‹%s›" % str(f.data.get("phase_name", f.phase_id))
	if f.has_saitama_comeback():
		nm += "  ‹POWER-UP›"
	_text(nm, Vector2(px if not right else 720.0, 150), 24, Color("#ffd166") if f.has_saitama_comeback() else Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, 512.0 if right else 400.0)
	if f.randomized_copy and f.copied_slot_timer > 0:
		var copy_name: String = str(f.data.slots[f.copied_slot].name)
		var seconds := ceili(float(f.copied_slot_timer) / 60.0)
		_text("COPIA: %s · %ds" % [copy_name, seconds], Vector2(px if not right else 720.0, 173), 17, Color("#ffe39c"), HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, 512.0 if right else 400.0)
	# Combo
	if f.combo_t > 0 and f.combo_display >= 2:
		_text("%d HITS" % f.combo_display, Vector2(40 if not right else 840, 204), 40, Color("#ffd166"), HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, 400)


## Indicador flotante para distinguir a los jugadores cuando comparten personaje.
func _draw_player_marker(f: Fighter, player_index: int) -> void:
	var bob := sin(float(_t) * 0.12 + float(player_index - 1) * PI) * 3.0
	# Bars and controls stay fixed; only the floating identity marker follows
	# the projected fighter when the world is zoomed/tilted.
	var projected: Vector2 = fight.transform * Vector2(f.pos.x, f.pos.y - f.data.h - 38.0)
	var anchor_x := clampf(projected.x, 34.0, 1246.0)
	var anchor_y := clampf(projected.y + bob, 154.0, 625.0)
	var center := Vector2(anchor_x, anchor_y)
	var accent := Color.WHITE if player_index == 1 else Color("#ffe35b")
	var pill := Rect2(center.x - 19.0, center.y - 19.0, 38.0, 22.0)
	# Sombra, placa compacta y borde para que se lea sobre cualquier escenario.
	draw_rect(pill.grow(2.0), Color(0.0, 0.0, 0.0, 0.48))
	draw_rect(pill, Color("#171a2b", 0.94))
	draw_rect(pill, accent, false, 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(center.x - 6.0, center.y + 3.0),
		Vector2(center.x + 6.0, center.y + 3.0),
		Vector2(center.x, center.y + 12.0)
	]), accent)
	_text("P%d" % player_index, Vector2(center.x - 19.0, center.y - 3.0), 13, accent, HORIZONTAL_ALIGNMENT_CENTER, 38)


func _draw() -> void:
	if fight == null or fight.f1 == null:
		return
	# El HUD conserva su composición 16:9 y se centra sin deformarse en
	# pantallas con otra resolución o relación de aspecto.
	var ui_scale := minf(size.x / 1280.0, size.y / 720.0)
	var ui_offset := (size - Vector2(1280.0, 720.0) * ui_scale) * 0.5
	draw_set_transform(ui_offset, 0.0, Vector2(ui_scale, ui_scale))
	_side(fight.f1, 0, false)
	_side(fight.f2, 1, true)
	# Solo aparecen si ambos han elegido el mismo luchador; siguen su posición real.
	if fight.f1.data.id == fight.f2.data.id and fight.phase != "match_end":
		_draw_player_marker(fight.f1, 1)
		_draw_player_marker(fight.f2, 2)

	# Temporizador en un marco central
	var secs := int(ceil(float(fight.timer_frames) / 60.0))
	var tb := Rect2(588, 22, 104, 62)
	draw_rect(tb.grow(3), Color(0, 0, 0, 0.78))
	draw_rect(tb, Color("#1b2033"))
	draw_rect(tb, Color("#ffd166", 0.7), false, 2.0)
	var tcol := Color.WHITE if secs > 10 else Color("#ff5a5a")
	var unlimited := Game.unlimited_time or Game.tutorial_active
	_text("∞" if unlimited else str(maxi(secs, 0)), Vector2(588, 70), 46, Color("#ffd166") if unlimited else tcol, HORIZONTAL_ALIGNMENT_CENTER, 104)
	_text("TUTORIAL" if Game.tutorial_active else "RONDA %d" % fight.round_no, Vector2(588, 106), 16, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER, 104)
	var series_label := "PRÁCTICA" if Game.tutorial_active else "3 VS 3" if fight.relay != null else "UNA RONDA" if Game.rounds_to_win <= 1 else "MEJOR DE %d" % (Game.rounds_to_win * 2 - 1)
	_text(series_label, Vector2(588, 126), 11, Color("#d9b66e"), HORIZONTAL_ALIGNMENT_CENTER, 104)

	if fight.msg_t > 0:
		_text(fight.msg, Vector2(0, 340), 84, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER, 1280)
	if fight.phase == "intro":
		_text("Pausa: Esc / Start     Depuración: F3 / Select", Vector2(0, 690), 20, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 1280)
