extends Control
## Menú principal.

var pads_label: Label
var exit_lbl: Label
var _exit_t := 0
var _t := 0


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(vb)

	var button_w := clampf(get_viewport_rect().size.x - 64.0, 280.0, 460.0)
	var title_size := int(clampf(get_viewport_rect().size.x * 0.053, 34.0, 68.0))
	var title := UI.make_label("MOTOR DE PELEAS", title_size, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color("#2a1d4a"))
	title.add_theme_constant_override("outline_size", 10)
	vb.add_child(title)
	vb.add_child(UI.make_label("2D · modular · personajes .CHA", 20, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	vb.add_child(sp)

	var b1 := UI.make_button("1 Jugador  vs  NPC", func(): _start("npc"), Vector2(button_w, 58))
	vb.add_child(UI.primary(b1))
	vb.add_child(UI.make_button("2 Jugadores (local)", func(): _start("versus"), Vector2(460, 64)))
	vb.add_child(UI.make_button("Personajes y mods", func(): Game.goto("mods"), Vector2(460, 64)))
	vb.add_child(UI.make_button("Controles", func(): Game.goto("controls"), Vector2(460, 64)))
	vb.add_child(UI.danger(UI.make_button("Salir", func(): get_tree().quit(), Vector2(460, 64))))

	pads_label = UI.make_label(Controls.pads_summary(), 20, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(pads_label)
	var info := "Personajes cargados: %d" % CharDB.characters.size()
	if CharDB.load_errors.size() > 0:
		info += "   (⚠ %d con errores)" % CharDB.load_errors.size()
	vb.add_child(UI.make_label(info, 20, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER))

	var ver_text := "v0.3" if Controls.touch_enabled() else "v0.3 · Pausa: Esc / Start · Depuración: F3 / Select"
	var ver := UI.make_label(ver_text, 16, Color("#4a5273"))
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position += Vector2(16, -30)
	add_child(ver)

	exit_lbl = UI.make_label("Pulsa atrás otra vez para salir", 24, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	exit_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	exit_lbl.position += Vector2(-200, -70)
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
