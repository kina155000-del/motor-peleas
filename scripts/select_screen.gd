extends Control
## Selección de personajes: dos zonas independientes (J1 / J2 o NPC).

var idx := {1: 0, 2: 0}
var skin_i := {1: 0, 2: 0}      # índice de la skin elegida por jugador
var ready_flag := {1: false, 2: false}
var cpu := false
var views := {}
var color_sel := {1: "", 2: ""}   # color personalizado "#rrggbb" por jugador ("" = el de la skin)
var custom_key := {1: "", 2: ""}
const SWATCHES := ["#f4f4f4", "#ffe83a", "#ff4a55", "#ff8a3d", "#7bd957", "#55e0ff", "#5a7bff", "#b36bff", "#ff6bd6", "#2a2a35"]
var toast_lbl: Label
var toast_t := 0
var start_t := -1
var pending_player := 1
var hint_lbl: Label
var roster_grid: GridContainer
var roster_grids := {}
var roster_cards := {}
var selected_player := 1
var stage_option: OptionButton
var rounds_option: OptionButton
var time_option: OptionButton
var mode_option: OptionButton


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cpu = Game.mode == "npc" or Game.mode == "training" or Game.mode == "ai_vs_ai"
	Controls.two_players = not cpu
	Controls.rebuild()
	var ids := CharDB.ids()
	if ids.is_empty():
		return
	color_sel[1] = Game.p1_color
	color_sel[2] = Game.p2_color
	idx[1] = maxi(0, ids.find(Game.p1_id))
	idx[2] = maxi(0, ids.find(Game.p2_id))
	if cpu:
		idx[2] = randi() % ids.size()
		ready_flag[2] = true
	if Game.mode == "ai_vs_ai":
		idx[1] = randi() % ids.size()
		ready_flag[1] = true
	for p in [1, 2]:
		var ch = CharDB.get_character(ids[idx[p]])
		skin_i[p] = CharDB.skin_index(ch, Game.p1_skin if p == 1 else Game.p2_skin)
	if cpu:
		_random_skin(2)
	if Game.mode == "ai_vs_ai":
		_random_skin(1)

	add_child(UI.make_bg(Color("#080d19")))
	var margin := UI.make_screen_margin(16)
	add_child(margin)
	var page_scroll := ScrollContainer.new()
	page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(page_scroll)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 8)
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_scroll.add_child(outer)

	var vw := get_viewport_rect().size.x
	var big := vw >= 900.0
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 52
	outer.add_child(header)
	var left_box := HBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.0
	header.add_child(left_box)
	left_box.add_child(UI.back_button(func(): go_back(), "⚙ AJUSTES", Vector2(108, 38) if vw < 760.0 else Vector2(160, 48)))
	var title := UI.make_label("VERSUS", 24 if vw < 760.0 else (32 if vw < 850.0 else 46), UI.C_RED, HORIZONTAL_ALIGNMENT_CENTER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = 1.0
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	var mode := UI.make_label("LUCHADORES" if vw < 760.0 else "SELECCIÓN DE LUCHADORES", 10 if vw < 760.0 else 16, Color("#8fa6d6"), HORIZONTAL_ALIGNMENT_RIGHT)
	mode.visible = vw >= 760.0
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode.size_flags_stretch_ratio = 1.0
	mode.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(mode)

	# Selector de modalidad integrado en la pantalla principal de selección.
	mode_option = OptionButton.new()
	mode_option.custom_minimum_size = Vector2(150 if vw < 760.0 else 210, 42 if big else 36)
	mode_option.add_theme_font_size_override("font_size", 15 if big else 12)
	mode_option.add_item("JUGADOR VS JUGADOR")
	mode_option.set_item_metadata(0, "versus")
	mode_option.add_item("JUGADOR VS IA")
	mode_option.set_item_metadata(1, "npc")
	mode_option.add_item("IA VS IA")
	mode_option.set_item_metadata(2, "ai_vs_ai")
	mode_option.add_item("IA VS ENTRENAMIENTO")
	mode_option.set_item_metadata(3, "training")
	var mode_ids := ["versus", "npc", "ai_vs_ai", "training"]
	mode_option.select(maxi(0, mode_ids.find(Game.mode)))
	mode_option.item_selected.connect(_on_mode_selected)

	# Formato de la serie: una ronda o enfrentamiento al mejor de 3/5/7.
	var narrow := get_viewport_rect().size.x < 760.0
	var match_setup := HFlowContainer.new()
	match_setup.alignment = FlowContainer.ALIGNMENT_CENTER
	match_setup.add_theme_constant_override("h_separation", 10 if narrow else 16)
	match_setup.add_theme_constant_override("v_separation", 6)
	var setup_title := UI.make_label("FORMATO DEL COMBATE", 14 if big else 13, Color("#d9b66e"), HORIZONTAL_ALIGNMENT_CENTER)
	match_setup.add_child(setup_title)
	rounds_option = OptionButton.new()
	rounds_option.custom_minimum_size = Vector2(190, 44 if big else 36)
	rounds_option.add_theme_font_size_override("font_size", 18 if big else 14)
	rounds_option.add_item("UNA RONDA")
	rounds_option.set_item_metadata(0, 1)
	rounds_option.add_item("MEJOR DE 3")
	rounds_option.set_item_metadata(1, 2)
	rounds_option.add_item("MEJOR DE 5")
	rounds_option.set_item_metadata(2, 3)
	rounds_option.add_item("MEJOR DE 7")
	rounds_option.set_item_metadata(3, 4)
	var round_values := [1, 2, 3, 4]
	rounds_option.select(maxi(0, round_values.find(Game.rounds_to_win)))
	rounds_option.item_selected.connect(_on_rounds_selected)
	match_setup.add_child(rounds_option)
	time_option = OptionButton.new()
	time_option.custom_minimum_size = Vector2(230, 44 if big else 36)
	time_option.add_theme_font_size_override("font_size", 18 if big else 14)
	time_option.add_item("TIEMPO ILIMITADO")
	time_option.set_item_metadata(0, true)
	time_option.add_item("TIEMPO 99 SEG")
	time_option.set_item_metadata(1, false)
	time_option.select(0 if Game.unlimited_time else 1)
	time_option.item_selected.connect(_on_time_selected)
	match_setup.add_child(time_option)
	stage_option = OptionButton.new()
	stage_option.custom_minimum_size = Vector2(300, 44 if big else 36)
	stage_option.add_theme_font_size_override("font_size", 18 if big else 14)
	stage_option.add_item("ESCENARIO: ALEATORIO")
	stage_option.set_item_metadata(0, "random")
	var sel := 0
	var stage_ids := StageDB.ids()
	for i in range(stage_ids.size()):
		var sd := StageDB.get_stage(stage_ids[i])
		stage_option.add_item(str(sd.name).to_upper() + ("" if str(sd.owner) == "" else "  (" + str(sd.owner) + ")"))
		stage_option.set_item_metadata(i + 1, stage_ids[i])
		if stage_ids[i] == Game.stage_id:
			sel = i + 1
	if Game.stage_id == "random":
		sel = 0
	stage_option.select(sel)
	stage_option.item_selected.connect(func(i: int): Game.stage_id = str(stage_option.get_item_metadata(i)))
	match_setup.add_child(stage_option)
	match_setup.add_child(UI.make_label("La ulti se conserva entre rondas", 13 if big else 11, Color("#8fa6d6"), HORIZONTAL_ALIGNMENT_CENTER))

	# Dos selectores independientes: cada jugador desplaza y elige su propia lista.
	var players: BoxContainer = VBoxContainer.new() if get_viewport_rect().size.x < 760.0 else HBoxContainer.new()
	players.size_flags_vertical = Control.SIZE_EXPAND_FILL
	players.add_theme_constant_override("separation", 12)
	outer.add_child(players)
	for pl in [1, 2]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		col.add_child(_build_player_bar(pl))
		col.add_child(_build_roster(pl))
		col.add_child(_build_custom_panel(pl))
		players.add_child(col)
		if pl == 1:
			var center_panel := UI.card(UI.C_RED)
			center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			center_panel.custom_minimum_size.x = 260 if get_viewport_rect().size.x >= 760.0 else 0
			var center_margin := MarginContainer.new()
			for side in ["left", "right", "top", "bottom"]:
				center_margin.add_theme_constant_override("margin_" + side, 10)
			center_panel.add_child(center_margin)
			var center_box := VBoxContainer.new()
			center_box.add_theme_constant_override("separation", 9)
			center_margin.add_child(center_box)
			center_box.add_child(UI.make_label("MODO DE JUEGO", 15, Color("#d9b66e"), HORIZONTAL_ALIGNMENT_CENTER))
			center_box.add_child(mode_option)
			center_box.add_child(match_setup)
			center_box.add_child(UI.make_label("La ulti se conserva entre rondas", 12, Color("#8fa6d6"), HORIZONTAL_ALIGNMENT_CENTER))
			center_box.add_child(UI.make_button("CONFIGURAR CONTROLES", func(): _open_controls(), Vector2(0, 42)))
			center_box.add_child(UI.make_button("AJUSTES GENERALES", func(): Game.goto("menu"), Vector2(0, 42)))
			players.add_child(center_panel)

	hint_lbl = UI.make_label("", 17 if get_viewport_rect().size.x >= 900.0 else 15, Color("#a7b4d4"), HORIZONTAL_ALIGNMENT_CENTER)
	outer.add_child(hint_lbl)
	toast_lbl = UI.make_label("", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast_lbl.position.y -= 150
	toast_lbl.custom_minimum_size = Vector2(minf(900.0, get_viewport_rect().size.x - 32.0), 0)
	toast_lbl.position.x = -toast_lbl.custom_minimum_size.x * 0.5
	add_child(toast_lbl)
	_refresh()



func _on_mode_selected(index: int) -> void:
	if mode_option == null:
		return
	Game.mode = str(mode_option.get_item_metadata(index))
	cpu = Game.mode == "npc" or Game.mode == "training" or Game.mode == "ai_vs_ai"
	Controls.two_players = Game.mode == "versus"
	Controls.rebuild()
	ready_flag[1] = Game.mode == "ai_vs_ai"
	ready_flag[2] = Game.mode != "versus"
	if Game.mode == "ai_vs_ai":
		var ids := _ids()
		idx[1] = randi() % ids.size()
		idx[2] = randi() % ids.size()
		_random_skin(1)
		_random_skin(2)
	elif Game.mode != "versus":
		var ids := _ids()
		idx[2] = randi() % ids.size()
		_random_skin(2)
	start_t = -1
	_refresh()


func _on_rounds_selected(index: int) -> void:
	if rounds_option != null:
		Game.rounds_to_win = int(rounds_option.get_item_metadata(index))


func _on_time_selected(index: int) -> void:
	if time_option != null:
		Game.unlimited_time = bool(time_option.get_item_metadata(index))


func _roster_cols() -> int:
	var vw := get_viewport_rect().size.x
	var cols := 4 if vw >= 1120 else (3 if vw >= 760 else 2)
	return maxi(1, mini(cols, CharDB.ids().size()))


func _card_size() -> Vector2:
	var viewport := get_viewport_rect().size
	var cols := float(_roster_cols())
	var side_width := viewport.x if viewport.x < 760.0 else viewport.x * 0.5
	var w := clampf((side_width - 54.0) / cols - 7.0, 54.0, 112.0)
	var h := clampf(w * 0.88, 54.0, 100.0)
	return Vector2(w, h)


func _build_roster(p: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 7)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.columns = _roster_cols()
	scroll.add_child(grid)
	roster_grids[p] = grid
	if p == 1:
		roster_grid = grid
	var cards := {}
	for id in _ids():
		var ch = CharDB.get_character(id)
		if ch == null:
			continue
		var card := Button.new()
		var compact := get_viewport_rect().size.x < 900.0 or get_viewport_rect().size.y < 620.0
		var card_size := _card_size()
		card.custom_minimum_size = card_size
		card.focus_mode = Control.FOCUS_ALL
		card.pressed.connect(_select_card.bind(id, p))
		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 3
		content.offset_right = -3
		content.offset_top = 3
		content.offset_bottom = -3
		content.add_theme_constant_override("separation", 2)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(content)
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(card_size.x - 10.0, card_size.y * 0.68)
		portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(portrait)
		var name_l := UI.make_label(ch.name.to_upper(), 11 if compact else 13, Color("#f4f5fb"), HORIZONTAL_ALIGNMENT_CENTER)
		name_l.clip_text = true
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_l)
		grid.add_child(card)
		cards[id] = {"button": card, "portrait": portrait, "label": name_l}
	roster_cards[p] = cards
	_refresh_grid()
	return panel

func _build_player_bar(p: int) -> Control:
	var panel := UI.card(Color.WHITE if p == 1 else UI.C_YELLOW)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	var portrait := PortraitView.new()
	portrait.custom_minimum_size = Vector2(72, 84) if get_viewport_rect().size.x < 760.0 else (Vector2(96, 108) if get_viewport_rect().size.x < 900.0 else Vector2(140, 156))
	row.add_child(portrait)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var player_name := UI.make_small_button("J%d · SELECCIONAR" % p, _set_active_player.bind(p), Vector2(150, 34), 13 if get_viewport_rect().size.x >= 900.0 else 11)
	info.add_child(player_name)
	var name_l := UI.make_label("", 30 if get_viewport_rect().size.x >= 900.0 else 23, Color.WHITE)
	info.add_child(name_l)
	var meta_l := UI.make_label("", 14 if get_viewport_rect().size.x >= 900.0 else 12, Color("#a9b6d5"))
	info.add_child(meta_l)
	var desc_l := UI.make_label("", 11 if get_viewport_rect().size.x < 760.0 else (15 if get_viewport_rect().size.x >= 900.0 else 12), Color("#d3daed"))
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_l.visible = get_viewport_rect().size.x >= 620.0
	info.add_child(desc_l)
	var actions := FlowContainer.new()
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 3)
	info.add_child(actions)
	var skin_prev := UI.make_small_button("◀", func(): _next_skin(p, -1), Vector2(44, 38), 16)
	actions.add_child(skin_prev)
	var skin_l := UI.make_label("SKIN", 14 if get_viewport_rect().size.x >= 900.0 else 11, Color("#f0d18c"), HORIZONTAL_ALIGNMENT_CENTER)
	skin_l.custom_minimum_size.x = 78 if get_viewport_rect().size.x < 760.0 else 120
	actions.add_child(skin_l)
	var skin_next := UI.make_small_button("▶", func(): _next_skin(p, 1), Vector2(44, 38), 16)
	actions.add_child(skin_next)
	var load_btn: Button
	if p == 2 and cpu:
		load_btn = UI.make_small_button("RIVAL", func(): _move(2, 1), Vector2(84, 38), 14)
	else:
		load_btn = UI.make_small_button(".CHA", func(): _pick_file(p), Vector2(70, 38), 14)
	actions.add_child(load_btn)
	var ready_btn: Button = null
	if not (p == 2 and cpu):
		ready_btn = UI.primary(UI.make_small_button("LISTO", func(): _toggle_ready(p), Vector2(90, 38), 14))
		actions.add_child(ready_btn)
	var status_l := UI.make_label("ELIGIENDO", 16 if get_viewport_rect().size.x >= 900.0 else 13, Color("#ffda7a"))
	info.add_child(status_l)
	views[p] = {"portrait": portrait, "skin": skin_l, "skin_row": actions, "name": name_l, "meta": meta_l, "desc": desc_l, "slots": null, "status": status_l, "ready_btn": ready_btn}
	return panel


## Panel bajo la tarjeta de cada jugador: skins del personaje y, si lo permite, su color.
func _build_custom_panel(p: int) -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	views[p]["custom_box"] = box
	views[p]["custom_panel"] = panel
	return panel


func _locked(p: int) -> bool:
	return ready_flag[p] and not (p == 2 and cpu)


func _chip(text: String, on: bool, accent: Color, cb: Callable) -> Button:
	var b := UI.make_small_button(text, cb, Vector2(0, 40), 15)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UI.C_BTN
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	if on:
		sb.border_color = accent
		sb.set_border_width_all(3)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	return b


func _rebuild_custom(p: int) -> void:
	var box: VBoxContainer = views[p].custom_box
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var ch = CharDB.get_character(_ids()[idx[p]])
	var accent: Color = Color.WHITE if p == 1 else UI.C_YELLOW
	var shown := false
	if ch.skins.size() > 1:
		shown = true
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		box.add_child(row)
		row.add_child(UI.make_label("SKIN", 15, UI.C_MUTED))
		for i in range(ch.skins.size()):
			var sk: Dictionary = ch.skins[i]
			row.add_child(_chip(str(sk.name), i == skin_i[p], accent, func():
				if _locked(p):
					return
				skin_i[p] = i
				_refresh()))
	if ch.customizable_color:
		shown = true
		var crow := HFlowContainer.new()
		crow.add_theme_constant_override("h_separation", 8)
		crow.add_theme_constant_override("v_separation", 6)
		box.add_child(crow)
		crow.add_child(UI.make_label("COLOR LIBRE" if ch.id == "palito" else "COLOR", 15, UI.C_MUTED))
		for hex in SWATCHES:
			var sw := Button.new()
			sw.custom_minimum_size = Vector2(40, 40)
			sw.focus_mode = Control.FOCUS_ALL
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(hex)
			sb.set_corner_radius_all(20)
			sb.set_border_width_all(4 if str(color_sel[p]) == hex else 0)
			sb.border_color = accent
			for st in ["normal", "hover", "pressed", "focus"]:
				sw.add_theme_stylebox_override(st, sb)
			sw.pressed.connect(func():
				if _locked(p):
					return
				color_sel[p] = hex
				custom_key[p] = ""
				_refresh())
			crow.add_child(sw)
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(96, 40)
		picker.text = "OTRO"
		picker.edit_alpha = false
		picker.color = Color(str(color_sel[p])) if str(color_sel[p]) != "" else Color("#f4f4f4")
		picker.color_changed.connect(func(c: Color):
			if _locked(p):
				return
			color_sel[p] = "#" + c.to_html(false)
			var chn = CharDB.get_character(_ids()[idx[p]])
			views[p].portrait.set_character(chn, _skins_of(p)[skin_i[p]].id, str(color_sel[p]))
			_refresh_grid())
		crow.add_child(picker)
		crow.add_child(_chip("AUTO", str(color_sel[p]) == "", accent, func():
			if _locked(p):
				return
			color_sel[p] = ""
			custom_key[p] = ""
			_refresh()))
	views[p].custom_panel.visible = shown


func _set_active_player(p: int) -> void:
	selected_player = p
	_refresh_grid()


func _select_card(id: String, p: int) -> void:
	selected_player = p
	_move_to_id(p, id)


func _move_to_id(p: int, id: String) -> void:
	if ready_flag[p] and not (p == 2 and cpu):
		return
	var pos := _ids().find(id)
	if pos < 0:
		return
	idx[p] = pos
	skin_i[p] = 0
	_refresh()


# ================================================================ lógica

func _ids() -> Array:
	return CharDB.ids()


func _move_vertical(p: int, d: int) -> void:
	if ready_flag[p] and not (p == 2 and cpu):
		return
	var n := _ids().size()
	var grid: GridContainer = roster_grids.get(p, roster_grid)
	var step := grid.columns if grid != null else 1
	idx[p] = posmod(idx[p] + d * step, n)
	skin_i[p] = 0
	_refresh()


func _move(p: int, d: int) -> void:
	if ready_flag[p] and not (p == 2 and cpu):
		return
	var n := _ids().size()
	idx[p] = posmod(idx[p] + d, n)
	skin_i[p] = 0
	if p == 2 and cpu:
		_random_skin(2)
	_refresh()


func _skins_of(p: int) -> Array:
	return CharDB.get_character(_ids()[idx[p]]).skins


func _random_skin(p: int) -> void:
	skin_i[p] = randi() % _skins_of(p).size()


func _next_skin(p: int, d: int) -> void:
	if ready_flag[p] and not (p == 2 and cpu):
		return
	var n := _skins_of(p).size()
	if n <= 1:
		return
	skin_i[p] = posmod(skin_i[p] + d, n)
	_refresh()


func _toggle_ready(p: int) -> void:
	ready_flag[p] = not ready_flag[p]
	start_t = -1
	_refresh()


func _refresh() -> void:
	var ids := _ids()
	for p in [1, 2]:
		var ch = CharDB.get_character(ids[idx[p]])
		var v: Dictionary = views[p]
		skin_i[p] = clampi(skin_i[p], 0, ch.skins.size() - 1)
		var skin: Dictionary = ch.skins[skin_i[p]]
		v.portrait.set_character(ch, skin.id, str(color_sel[p]))
		v.name.text = ch.name
		v.skin.text = "◀  %s  ▶" % skin.name
		v.meta.text = "%s · HP %d%s" % ["PERSONAJE INTEGRADO" if ch.source == "builtin" else "PERSONAJE MOD", int(ch.health), " · AUDIO" if not ch.sounds.is_empty() or ch.music != "" else ""]
		v.desc.text = ch.description
		if Game.mode == "ai_vs_ai":
			v.status.text = "IA · COMBATE AUTOMÁTICO"
		elif p == 2 and cpu:
			v.status.text = "RIVAL CPU · ALEATORIO"
		elif ready_flag[p]:
			v.status.text = "✔ JUGADOR %d LISTO" % p
		else:
			v.status.text = "JUGADOR %d · ELIGE TU LUCHADOR" % p
		if v.ready_btn != null:
			v.ready_btn.visible = Game.mode != "ai_vs_ai"
			v.ready_btn.text = "CANCELAR" if ready_flag[p] else "LISTO"
		var key := "%s|%d|%s" % [ch.id, skin_i[p], str(color_sel[p])]
		if custom_key[p] != key:
			custom_key[p] = key
			_rebuild_custom(p)
	_refresh_grid()
	var k1 := "%s" % Controls.key_name(Controls.bindings[1].a1.key)
	if Controls.touch_enabled():
		hint_lbl.text = "Toca un retrato para elegir · LISTO para confirmar · ◀ ▶ cambia la skin"
	else:
		hint_lbl.text = "J1/J2: direcciones para moverse por la cuadrícula · %s confirma · ESC vuelve" % k1


func _refresh_grid() -> void:
	if roster_grids.is_empty():
		return
	for p in [1, 2]:
		var cards: Dictionary = roster_cards.get(p, {})
		for id in cards.keys():
			var data: Dictionary = cards[id]
			var ch = CharDB.get_character(id)
			var player_id: String = _ids()[idx[p]]
			var skin_id := "default"
			var card_color := ""
			if id == player_id:
				skin_id = _skins_of(p)[skin_i[p]].id
				card_color = str(color_sel[p])
			data.portrait.set_character(ch, skin_id, card_color)
			var selected: bool = id == player_id
			var accent: Color = Color.WHITE if p == 1 else UI.C_YELLOW
			var style := StyleBoxFlat.new()
			style.bg_color = Color("#34344a") if selected else UI.C_BTN
			style.border_color = accent if selected else Color(0, 0, 0, 0)
			style.set_border_width_all(4 if selected else 0)
			style.set_corner_radius_all(14)
			style.anti_aliasing = true
			var hover: StyleBoxFlat = style.duplicate()
			hover.bg_color = style.bg_color.lightened(0.13)
			data.button.add_theme_stylebox_override("normal", style)
			data.button.add_theme_stylebox_override("hover", hover)
			data.button.add_theme_stylebox_override("pressed", hover)
			data.button.add_theme_stylebox_override("focus", hover)
			data.label.text = ch.name.to_upper() + ("  ✓" if selected else "")
			data.label.add_theme_color_override("font_color", accent if selected else Color("#f4f5fb"))


func _process(_delta: float) -> void:
	if toast_t > 0:
		toast_t -= 1
		if toast_t == 0:
			toast_lbl.text = ""
	for p in [1, 2]:
		if Game.mode == "ai_vs_ai" or (p == 2 and cpu):
			continue
		if Controls.just(p, "left"):
			_move(p, -1)
		if Controls.just(p, "right"):
			_move(p, 1)
		if Controls.just(p, "up"):
			_move_vertical(p, -1)
		if Controls.just(p, "down"):
			_move_vertical(p, 1)
		if Controls.just(p, "a1"):
			_toggle_ready(p)
		if Controls.just(p, "shield") and not ready_flag[p]:
			_next_skin(p, 1)
		elif Controls.just(p, "a2") or Controls.just(p, "shield"):
			if ready_flag[p]:
				_toggle_ready(p)
			elif not ready_flag[1] and not ready_flag[2] or (cpu and not ready_flag[1]):
				Game.goto("menu")
				return
		if Controls.just(p, "a3") and not ready_flag[p]:
			_pick_file(p)
		if Controls.just(p, "ulti") and not ready_flag[p]:
			_open_controls()
			return
	if cpu and Controls.just(1, "jump") and not ready_flag[1]:
		_move(2, 1)

	if ready_flag[1] and ready_flag[2]:
		if start_t < 0:
			start_t = 45
			_toast("¡Preparados!", Color("#ffd166"), 60)
		start_t -= 1
		if start_t == 0:
			_start_fight()


func go_back() -> void:
	Game.goto("menu")


func _open_controls() -> void:
	# Conserva la selección actual al ir a Controles y volver
	var ids := _ids()
	Game.p1_id = ids[idx[1]]
	Game.p1_skin = _skins_of(1)[skin_i[1]].id
	Game.p1_color = str(color_sel[1])
	Game.p2_color = str(color_sel[2])
	if not cpu:
		Game.p2_id = ids[idx[2]]
		Game.p2_skin = _skins_of(2)[skin_i[2]].id
	Game.return_to = "select"
	Game.goto("controls")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Game.goto("menu")
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_toggle_ready(1)


func _start_fight() -> void:
	var ids := _ids()
	var a: String = ids[idx[1]]
	var b: String = ids[idx[2]]
	if CharDB.get_character(a) == null or CharDB.get_character(b) == null:
		_toast("Algún personaje no es válido", Color("#ff5a5a"), 180)
		ready_flag[1] = false
		ready_flag[2] = cpu
		start_t = -1
		_refresh()
		return
	Game.p1_id = a
	Game.p2_id = b
	Game.p1_skin = _skins_of(1)[skin_i[1]].id
	Game.p2_skin = _skins_of(2)[skin_i[2]].id
	Game.p1_color = str(color_sel[1])
	Game.p2_color = str(color_sel[2])
	Game.goto("fight")


func _toast(text: String, col: Color, frames: int = 240) -> void:
	toast_lbl.text = text
	toast_lbl.add_theme_color_override("font_color", col)
	toast_t = frames


# ================================================================ importar .CHA

func _pick_file(p: int) -> void:
	pending_player = p
	UI.pick_file(self, func(path: String): ModImport.begin(self, path, _on_import_done))


func _on_import_done(r: Dictionary) -> void:
	if r.get("cancel", false):
		_toast("Importación cancelada", Color("#ffd166"), 120)
	elif r.ok:
		var ids := _ids()
		idx[pending_player] = maxi(0, ids.find(r.character.id))
		skin_i[pending_player] = 0
		var extra := ""
		if r.warnings.size() > 0:
			extra = "  (aviso: %s)" % r.warnings[0]
		_toast("Importado: %s%s" % [r.character.name, extra], Color("#46d17a"))
		_refresh()
	else:
		_toast("Error: %s" % r.error, Color("#ff5a5a"), 420)
