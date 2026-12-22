extends Control
## Menú principal.

var pads_label: Label
var exit_lbl: Label
var _exit_t := 0
var _t := 0


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#080d19")))

	var margin := UI.make_screen_margin(20)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var viewport := get_viewport_rect().size
	var compact := viewport.y < 640.0
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vb)

	vb.add_child(UI.title("ightCHA", 72 if compact else 104))
	var sub := UI.make_label("Elige un modo de juego", 20, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	vb.add_child(gap)

	var button_w := clampf(viewport.x - 80.0, 260.0, 640.0)
	var bh := 46 if compact else 52
	var b1 := UI.make_button("1 JUGADOR  ·  VS CPU", func(): _start("npc"), Vector2(button_w, bh))
	vb.add_child(b1)
	vb.add_child(UI.make_button("2 JUGADORES  ·  LOCAL", func(): _start("versus"), Vector2(button_w, bh)))
	vb.add_child(UI.make_button("IA VS IA  ·  OBSERVAR", func(): _start("ai_vs_ai"), Vector2(button_w, bh)))
	vb.add_child(UI.make_button("ENTRENAMIENTO", func(): _start("training"), Vector2(button_w, bh)))
	vb.add_child(UI.make_button("PERSONAJES Y MODS", func(): Game.goto("mods"), Vector2(button_w, bh)))
	vb.add_child(UI.make_button("CONTROLES", func(): Game.goto("controls"), Vector2(button_w, bh)))
	vb.add_child(UI.danger(UI.make_button("SALIR", func(): get_tree().quit(), Vector2(button_w, bh))))
	pads_label = UI.make_label(Controls.pads_summary(), 15, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(pads_label)
	var info := "%d luchadores disponibles" % CharDB.characters.size()
	if CharDB.load_errors.size() > 0:
		info += " · %d avisos" % CharDB.load_errors.size()
	vb.add_child(UI.make_label(info, 14, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	var ver_text := "ightCHA" if Controls.touch_enabled() else "ightCHA  ·  Pausa: Esc / Start  ·  Depuración: F3 / Select"
	var ver := UI.make_label(ver_text, 13, UI.C_MUTED)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position += Vector2(12, -22)
	add_child(ver)

	exit_lbl = UI.make_label("Pulsa atrás otra vez para salir", 20, Color("#ffe0a0"), HORIZONTAL_ALIGNMENT_CENTER)
	exit_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	exit_lbl.position += Vector2(-200, -58)
	exit_lbl.custom_minimum_size = Vector2(400, 0)
	exit_lbl.visible = false
	add_child(exit_lbl)
	b1.grab_focus()

func _process(_delta: float) -> void:
	if _exit_t > 0:
		_exit_t -= 1
		if _exit_t == 0:
			exit_lbl.visible = false
	_t += 1
	if _t % 30 == 0 and pads_label != null:
		pads_label.text = Controls.pads_summary()


func go_back() -> void:
	# Atrás en el menú: pide confirmar con una segunda pulsación (evita cierres accidentales).
	if _exit_t > 0:
		get_tree().quit()
		return
	_exit_t = 120
	exit_lbl.visible = true


func _start(mode: String) -> void:
	Game.mode = mode
	Controls.two_players = mode == "versus"
	Controls.rebuild()
	Game.goto("select")
