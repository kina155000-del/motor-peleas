extends Control
## Panel de ajustes: la selección de combate es ahora la pantalla principal.

var exit_lbl: Label
var _exit_t := 0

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
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(620.0, get_viewport_rect().size.x - 48.0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UI.title("AJUSTES", 54))
	box.add_child(UI.make_label("Configura el juego sin salir de la selección de combate.", 16, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UI.make_button("CONTROLES DE JUGADORES", func(): Game.return_to = "menu"; Game.goto("controls"), Vector2(0, 54)))
	box.add_child(UI.make_button("PERSONAJES Y PAQUETES .CHA", func(): Game.goto("mods"), Vector2(0, 54)))
	box.add_child(UI.primary(UI.make_button("VOLVER A SELECCIÓN", func(): Game.goto("select"), Vector2(0, 58))))
	box.add_child(UI.danger(UI.make_button("SALIR", func(): get_tree().quit(), Vector2(0, 48))))
	exit_lbl = UI.make_label("Pulsa atrás otra vez para salir", 18, Color("#ffe0a0"), HORIZONTAL_ALIGNMENT_CENTER)
	exit_lbl.visible = false
	box.add_child(exit_lbl)

func go_back() -> void:
	Game.goto("select")
