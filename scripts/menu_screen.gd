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

	var margin := UI.make_screen_margin(28)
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
	var compact := viewport.x < 900.0 or viewport.y < 680.0
	var layout: BoxContainer
	if compact:
		layout = VBoxContainer.new()
	else:
		layout = HBoxContainer.new()
	layout.add_theme_constant_override("separation", 22)
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(layout)

	# Panel de identidad: marca, subtítulo y detalle visual.
	var hero := PanelContainer.new()
	hero.custom_minimum_size = Vector2(minf(viewport.x - 56.0, 440.0), 260.0 if compact else 390.0)
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(hero)
	var hero_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		hero_margin.add_theme_constant_override("margin_" + side, 14 if compact else 28)
	hero.add_child(hero_margin)
	var brand := VBoxContainer.new()
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	brand.add_theme_constant_override("separation", 6 if compact else 12)
	hero_margin.add_child(brand)
	var eyebrow := UI.make_label("EL COMBATE COMIENZA AQUÍ", 15, Color("#d9b66e"), HORIZONTAL_ALIGNMENT_CENTER)
	brand.add_child(eyebrow)
	var emblem := Control.new()
	emblem.custom_minimum_size = Vector2(140, 74) if compact else Vector2(180, 112)
	emblem.draw.connect(func():
		var c := emblem.size * 0.5
		var k := minf(emblem.size.x / 180.0, emblem.size.y / 112.0)
		emblem.draw_arc(c, 43.0 * k, 0.0, TAU, 64, Color("#d8b76d", 0.85), 2.0 * k, true)
		emblem.draw_arc(c, 32.0 * k, 0.0, TAU, 64, Color("#8b7bce", 0.9), 2.0 * k, true)
		emblem.draw_colored_polygon(PackedVector2Array([c + Vector2(0,-30) * k, c + Vector2(23,0) * k, c + Vector2(0,30) * k, c + Vector2(-23,0) * k]), Color("#d8b76d"))
	)
	brand.add_child(emblem)
	var title := UI.make_label("MOTOR\nDE PELEAS", 38 if compact else 48, Color("#fff0c8"), HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color("#10172a"))
	title.add_theme_constant_override("outline_size", 7)
	brand.add_child(title)
	brand.add_child(UI.make_label("2D  /  MODULAR  /  .CHA", 17, Color("#9eacd0"), HORIZONTAL_ALIGNMENT_CENTER))
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(110, 2)
	rule.color = Color("#b99150")
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	brand.add_child(rule)
	brand.add_child(UI.make_label("ELIGE TU ESTILO.\nDOMINA LA ARENA.", 16, Color("#aab5d0"), HORIZONTAL_ALIGNMENT_CENTER))

	# Panel de acciones con jerarquía clara y zonas táctiles amplias.
	var actions_panel := PanelContainer.new()
	actions_panel.custom_minimum_size = Vector2(minf(viewport.x - 56.0, 460.0), 0 if compact else 390.0)
	actions_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(actions_panel)
	var actions_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		actions_margin.add_theme_constant_override("margin_" + side, 12 if compact else 24)
	actions_panel.add_child(actions_margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	actions_margin.add_child(vb)
	vb.add_child(UI.make_label("MODO DE JUEGO", 16, Color("#d9b66e")))
	var button_w := clampf(viewport.x - (112.0 if compact else 80.0), 210.0, 420.0)
	var b1 := UI.primary(UI.make_button("⚔   1 JUGADOR  ·  VS CPU", func(): _start("npc"), Vector2(button_w, 54 if compact else 62)))
	vb.add_child(b1)
	vb.add_child(UI.make_button("⚔   2 JUGADORES  ·  LOCAL", func(): _start("versus"), Vector2(button_w, 50 if compact else 58)))
	vb.add_child(UI.make_button("🤖   IA VS IA  ·  OBSERVAR", func(): _start("ai_vs_ai"), Vector2(button_w, 50 if compact else 58)))
	vb.add_child(UI.make_button("🎯   ENTRENAMIENTO  ·  NPC INFINITO", func(): _start("training"), Vector2(button_w, 50 if compact else 58)))
	var sep := ColorRect.new()
	sep.custom_minimum_size.y = 1
	sep.color = Color("#3b4965")
	vb.add_child(sep)
	vb.add_child(UI.make_label("PERSONALIZA TU EXPERIENCIA", 14, Color("#9eacd0")))
	vb.add_child(UI.make_button("PERSONAJES Y MODS", func(): Game.goto("mods"), Vector2(button_w, 46 if compact else 52)))
	vb.add_child(UI.make_button("CONTROLES", func(): Game.goto("controls"), Vector2(button_w, 52)))
	vb.add_child(UI.danger(UI.make_button("SALIR", func(): get_tree().quit(), Vector2(button_w, 44 if compact else 48))))
	pads_label = UI.make_label(Controls.pads_summary(), 14, Color("#9aa8c8"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(pads_label)
	var info := " %d luchadores disponibles " % CharDB.characters.size()
	if CharDB.load_errors.size() > 0:
		info += " · ⚠ %d avisos" % CharDB.load_errors.size()
	vb.add_child(UI.make_label(info, 13, Color("#7786a9"), HORIZONTAL_ALIGNMENT_CENTER))

	var ver_text := "v0.3" if Controls.touch_enabled() else "v0.3  ·  Pausa: Esc / Start  ·  Depuración: F3 / Select"
	var ver := UI.make_label(ver_text, 13, Color("#657493"))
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
