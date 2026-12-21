extends Control
## Menú principal.

var pads_label: Label
var _t := 0


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.make_bg(Color("#0b0e17")))

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)

	var title := UI.make_label("MOTOR DE PELEAS", 68, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color("#2a1d4a"))
	title.add_theme_constant_override("outline_size", 10)
	vb.add_child(title)
	vb.add_child(UI.make_label("2D · modular · personajes .CHA", 24, Color("#aab3d6"), HORIZONTAL_ALIGNMENT_CENTER))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 18)
	vb.add_child(sp)

	var b1 := UI.make_button("1 Jugador  vs  NPC", func(): _start("npc"), Vector2(460, 64))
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

	var ver := UI.make_label("v0.3 · Pausa: Esc / Start · Depuración: F3 / Select", 16, Color("#4a5273"))
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position += Vector2(16, -30)
	add_child(ver)
	b1.grab_focus()


func _process(_delta: float) -> void:
	_t += 1
	if _t % 30 == 0 and pads_label != null:
		pads_label.text = Controls.pads_summary()


func go_back() -> void:
	get_tree().quit()


func _start(mode: String) -> void:
	Game.mode = mode
	Game.goto("select")
