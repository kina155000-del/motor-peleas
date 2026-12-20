class_name FightHud
extends Control
## HUD del combate: vida, energía, guardia, temporizador, rondas, combos y mensajes.

var fight = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _text(s: String, pos: Vector2, size: int, col: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var f := ThemeDB.fallback_font
	draw_string_outline(f, pos, s, align, width, size, maxi(4, size / 6), Color(0, 0, 0, 0.9))
	draw_string(f, pos, s, align, width, size, col)


func _bar(r: Rect2, ratio: float, col: Color, from_right: bool) -> void:
	draw_rect(r.grow(3), Color(0, 0, 0, 0.7))
	draw_rect(r, Color("#2a2f44"))
	var w := r.size.x * clampf(ratio, 0.0, 1.0)
	var fr := Rect2(r.position.x + (r.size.x - w if from_right else 0.0), r.position.y, w, r.size.y)
	draw_rect(fr, col)
	draw_rect(Rect2(fr.position.x, fr.position.y, fr.size.x, r.size.y * 0.35), Color(1, 1, 1, 0.18))


func _draw() -> void:
	if fight == null or fight.f1 == null:
		return
	var f1: Fighter = fight.f1
	var f2: Fighter = fight.f2
	var hp1 := f1.health / f1.max_health
	var hp2 := f2.health / f2.max_health
	_bar(Rect2(40, 34, 520, 30), hp1, Color("#ff5a5a") if hp1 < 0.25 else Color("#46d17a"), false)
	_bar(Rect2(720, 34, 520, 30), hp2, Color("#ff5a5a") if hp2 < 0.25 else Color("#46d17a"), true)
	_text(f1.data.name, Vector2(40, 100), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 400)
	_text(f2.data.name, Vector2(840, 100), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 400)
	if Game.mode == "npc":
		_text("NPC", Vector2(1100, 128), 18, Color("#ffd166"), HORIZONTAL_ALIGNMENT_RIGHT, 140)

	# Energía (ulti) y guardia
	_bar(Rect2(40, 76, 300, 12), f1.energy / f1.energy_max, Color("#4aa8ff") if f1.energy < f1.energy_max else Color("#ffd166"), false)
	_bar(Rect2(940, 76, 300, 12), f2.energy / f2.energy_max, Color("#4aa8ff") if f2.energy < f2.energy_max else Color("#ffd166"), true)
	_bar(Rect2(40, 112, 160, 6), f1.guard_meter / float(f1.data.slots.escudo.meter), Color("#8fd3ff"), false)
	_bar(Rect2(1080, 112, 160, 6), f2.guard_meter / float(f2.data.slots.escudo.meter), Color("#8fd3ff"), true)

	# Temporizador y rondas
	var secs := int(ceil(float(fight.timer_frames) / 60.0))
	_text(str(maxi(secs, 0)), Vector2(540, 70), 48, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200)
	for i in range(2):
		var on1: bool = fight.wins[0] > i
		var on2: bool = fight.wins[1] > i
		draw_circle(Vector2(560 - i * 26, 96), 8, Color("#ffd166") if on1 else Color("#3a3f58"))
		draw_circle(Vector2(720 + i * 26, 96), 8, Color("#ffd166") if on2 else Color("#3a3f58"))

	# Combos
	if f1.combo_t > 0 and f1.combo_display >= 2:
		_text("%d HITS" % f1.combo_display, Vector2(40, 190), 40, Color("#ffd166"))
	if f2.combo_t > 0 and f2.combo_display >= 2:
		_text("%d HITS" % f2.combo_display, Vector2(840, 190), 40, Color("#ffd166"), HORIZONTAL_ALIGNMENT_RIGHT, 400)

	# Mensaje central
	if fight.msg_t > 0:
		_text(fight.msg, Vector2(0, 340), 84, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER, 1280)

	# Ayuda inicial
	if fight.phase == "intro":
		_text("Pausa: Esc / Start     Hitboxes: F3 / Select", Vector2(0, 690), 20, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 1280)
