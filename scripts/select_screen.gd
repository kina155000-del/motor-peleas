extends Control
## Plantel compartido, tarjetas compactas de ambos jugadores y menú lateral.
## Todo cabe en 1280x720 sin desplazamiento. Cada mando maneja su propio lado:
##   ↑ ↓ elegir fila (luchador, skin, color, listo) · ← → cambiar · A aceptar · B volver
##   B en la fila del luchador (o Start) abre el menú derecho.

const REPEAT_DELAY := 0.4             # al mantener una dirección se repite
const REPEAT_EVERY := 0.13
const SWATCHES := ["", "#f4f4f4", "#ffe83a", "#ff4a55", "#ff8a3d", "#7bd957", "#55e0ff", "#5a7bff", "#b36bff", "#ff6bd6", "#2a2a35"]
const COLOR_NAMES := ["ORIGINAL", "BLANCO", "AMARILLO", "ROJO", "NARANJA", "VERDE", "CELESTE", "AZUL", "MORADO", "ROSA", "NEGRO"]
const MODES := ["versus", "npc", "ai_vs_ai", "training", "ai_tournament"]
const MODE_NAMES := ["2 JUGADORES", "CONTRA LA CPU", "CPU VS CPU", "ENTRENAMIENTO", "TORNEO IA"]
const CYCLE_ITEMS := ["mode", "stage", "fighter1", "rival"]
const DIRECTIONS := ["left", "right", "up", "down"]
const ROSTER_TILE := 92       # casilla base: las columnas reparten todo el ancho
const ROSTER_TILE_MAX := 150  # con pocos personajes crecen hasta este tope
const ROSTER_GAP := 6
const P1_ACCENT := Color("#ff526a")
const P2_ACCENT := Color("#53bfff")
static var _wide_screens := 0         # selectores vivos usando la pantalla completa
var roster_tiles: Array[Dictionary] = []
var roster_scroll: ScrollContainer
var roster_grid: GridContainer
var touch_player := 1
var roster_caption: Label
var _highlighted_tiles := {}

var idx := {1: 0, 2: 0}
var skin_i := {1: 0, 2: 0}            # índice de la skin elegida por jugador
var phase_sel := {1: "base", 2: "base"} # fase inicial elegida por jugador
var ready_flag := {1: false, 2: false}
var cpu := false
var views := {}
var color_sel := {1: "", 2: ""}       # color personalizado "#rrggbb" ("" = el de la skin)
var cursor := {1: -1, 2: -1}          # fila del menú derecho por jugador (-1 = en su panel)
var row := {1: 0, 2: 0}               # 0 luchador, 1 skin, 2 color, 3 fase, 4 listo
var _held := {}                       # dev -> {cmd, wait}: dirección mantenida
var _direction_sources := {}          # dev -> {source: cmd}; hat may also emit axis
var _custom_swatch := {1: "", 2: ""}
var mixer := {1: {}, 2: {}}           # mezclador de color abierto: {h, s, v, row, before}
var items: Array = []                 # [{id, button}]
var items_box: VBoxContainer
var stage_preview: StagePreview
var help_box: Control = null
var exclusions_box: Control = null
var exclusion_draft: Array[String] = []
var exclusion_checks: Array[CheckBox] = []
var exclusion_count: Label
var exclusion_apply: Button
var exclusion_scroll: ScrollContainer
var exclusion_controls: Array[Control] = []
var exclusion_cursor := 0
var toast_lbl: Label
var toast_t := 0
var start_t := -1
var _axis := {}                       # "dev_eje" -> -1, 0 o 1


func _ready() -> void:
	Game.submenu_parent = "select"
	Controls.clear_menu_suppression()
	theme = Game.ui_theme.duplicate()
	# Compact roster typography has predictable line height even on exported TVs.
	var roster_font = load("res://assets/fonts/DejaVuSans.ttf")
	if roster_font is Font:
		theme.default_font = roster_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not MODES.has(Game.mode):
		Game.mode = MODES[0]
	if Game.stage_id != "random" and not StageDB.ids().has(Game.stage_id):
		Game.stage_id = StageDB.DEFAULT_ID
	_apply_mode()
	var ids := _ids()
	if ids.is_empty():
		return
	color_sel[1] = Game.p1_color
	color_sel[2] = Game.p2_color
	idx[1] = maxi(0, ids.find(Game.p1_id))
	idx[2] = maxi(0, ids.find(Game.p2_id)) if Game.p2_id != "" else mini(1, ids.size() - 1)
	for p in [1, 2]:
		var ch = CharDB.get_character(ids[idx[p]])
		skin_i[p] = CharDB.skin_index(ch, Game.p1_skin if p == 1 else Game.p2_skin)
		phase_sel[p] = _valid_phase(ch, Game.p1_phase if p == 1 else Game.p2_phase)
		if Game.random_fighter[p]:
			idx[p] = ids.size()

	add_child(UI.make_bg(Color("#080d19")))
	var margin := UI.make_screen_margin(14)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	margin.add_child(page)

	var layout := HBoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 12)
	page.add_child(layout)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	layout.add_child(left)
	var heading := HBoxContainer.new()
	left.add_child(heading)
	heading.add_child(UI.brand_mark(30))
	var title := UI.make_label("FIGHT CLASH  /  ELIGE TU LUCHADOR", 20, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	roster_caption = UI.make_label("", 13, UI.C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	heading.add_child(roster_caption)
	roster_scroll = ScrollContainer.new()
	roster_scroll.name = "Roster"
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(roster_scroll)
	roster_grid = GridContainer.new()
	roster_grid.columns = 12
	roster_grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	roster_grid.add_theme_constant_override("h_separation", ROSTER_GAP)
	roster_grid.add_theme_constant_override("v_separation", ROSTER_GAP)
	roster_scroll.add_child(roster_grid)
	roster_scroll.resized.connect(_reflow_roster)
	roster_scroll.get_v_scroll_bar().visibility_changed.connect(_reflow_roster)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	left.add_child(cards)
	cards.add_child(_build_player(1))
	cards.add_child(_build_player(2))
	var settings := UI.card(Color("#e5b34b"))
	settings.custom_minimum_size.x = 302
	layout.add_child(settings)
	var menu_column := VBoxContainer.new()
	menu_column.add_theme_constant_override("separation", 8)
	settings.add_child(menu_column)
	menu_column.add_child(UI.make_label("COMBATE", 26, Color("#e5b34b"), HORIZONTAL_ALIGNMENT_CENTER))
	items_box = VBoxContainer.new()
	items_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items_box.alignment = BoxContainer.ALIGNMENT_CENTER
	items_box.add_theme_constant_override("separation", 5)
	menu_column.add_child(items_box)
	_build_roster()

	# Una única línea de ayuda y avisos conserva una sexta fila de retratos.
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	page.add_child(footer)
	var help := UI.make_label("Cruceta: plantel  ·  A listo  ·  Y / AvPág: ajustes  ·  B volver  ·  Start / Tab: menú", 14, UI.C_MUTED)
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.clip_text = true
	help.tooltip_text = help.text
	footer.add_child(help)
	toast_lbl = UI.make_label("", 14, Color("#b8b4aa"), HORIZONTAL_ALIGNMENT_RIGHT)
	toast_lbl.clip_text = true
	toast_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toast_lbl.size_flags_stretch_ratio = 0.64
	footer.add_child(toast_lbl)

	_build_menu()
	Input.joy_connection_changed.connect(_on_pads_changed)
	RepoUpdates.changed.connect(_repo_changed)
	EngineUpdates.changed.connect(_engine_changed)
	_refresh()
	_repo_changed()
	_engine_changed()


func _repo_changed() -> void:
	if not is_inside_tree() or not is_instance_valid(toast_lbl):
		return
	for item in items:
		if item.id == "config":
			item.button.text = _item_text("config")
	if not RepoUpdates.available.is_empty() and not RepoUpdates.notified:
		RepoUpdates.notified = true
		_toast("¡Hay %d novedades! Entra en CONFIGURACIÓN > PERSONAJES .CHA para revisar." % RepoUpdates.available.size(), UI.C_YELLOW, 600)


func _engine_changed() -> void:
	if not is_inside_tree() or not is_instance_valid(toast_lbl):
		return
	for item in items:
		if item.id == "engine_updates":
			item.button.text = _item_text("engine_updates")
	if EngineUpdates.state == "available" and not EngineUpdates.notified:
		EngineUpdates.notified = true
		_toast("¡Nueva actualización del motor! Abre ACTUALIZAR MOTOR.", UI.C_YELLOW, 600)


## En teléfonos alargados el selector usa también las franjas negras laterales.
## Las demás pantallas (y el combate) conservan su encuadre 16:9.
func _enter_tree() -> void:
	_wide_screens += 1
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _exit_tree() -> void:
	_wide_screens -= 1
	if _wide_screens <= 0:
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	if Input.joy_connection_changed.is_connected(_on_pads_changed):
		Input.joy_connection_changed.disconnect(_on_pads_changed)


func _on_pads_changed(dev: int, connected: bool) -> void:
	if not connected:
		# No repetir una dirección tras desenchufar y reconectar el mando.
		_held.erase(dev)
		_direction_sources.erase(dev)
		for axis_key in _axis.keys():
			if str(axis_key).begins_with("%d_" % dev):
				_axis.erase(axis_key)
	_refresh()


func _apply_mode() -> void:
	cpu = Game.mode != "versus"
	Controls.two_players = Game.mode == "versus"
	Controls.relay = false # en los menús la cruceta navega
	Controls.rebuild()
	ready_flag[1] = false
	ready_flag[2] = cpu
	if Relay.enabled():
		_sync_team_ready()
	row = {1: 0, 2: 0}
	mixer = {1: {}, 2: {}}
	start_t = -1


# ================================================================ construcción

func _build_player(p: int) -> Control:
	var accent := P1_ACCENT if p == 1 else P2_ACCENT
	var panel := UI.card(accent)
	var style: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate()
	style.content_margin_top = 7
	style.content_margin_bottom = 6
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.border_width_top = 4
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	var head := _value_button(_select_touch_player.bind(p))
	head.custom_minimum_size = Vector2(136, 26)
	head.add_theme_font_size_override("font_size", 14)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	header.add_child(head)
	var pad := UI.make_label("", 11, UI.C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pad.clip_text = true
	header.add_child(pad)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 6)
	box.add_child(mid)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 2)
	mid.add_child(identity)
	var portrait := PortraitView.new()
	portrait.custom_minimum_size = Vector2(104, 72)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	identity.add_child(portrait)
	var name_l := _value_button(_select_touch_player.bind(p))
	name_l.custom_minimum_size.y = 24
	name_l.add_theme_font_size_override("font_size", 13)
	identity.add_child(name_l)
	var meta := UI.make_label("", 11, Color("#c7c1b1"), HORIZONTAL_ALIGNMENT_CENTER)
	meta.clip_text = true
	identity.add_child(meta)
	var options := VBoxContainer.new()
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.custom_minimum_size.x = 175
	options.add_theme_constant_override("separation", 3)
	mid.add_child(options)
	var skin_b := _value_button(func(): _tap_row(p, 1))
	var skin_cycle := _cycle_row(skin_b, _tap_delta.bind(p, 1, -1), _tap_delta.bind(p, 1, 1), 28)
	options.add_child(skin_cycle.row)
	var color_b := _value_button(func(): _tap_row(p, 2))
	var color_cycle := _cycle_row(color_b, _tap_delta.bind(p, 2, -1), _tap_delta.bind(p, 2, 1), 28)
	options.add_child(color_cycle.row)
	var phase_b := _value_button(func(): _tap_row(p, 3))
	var phase_cycle := _cycle_row(phase_b, _tap_delta.bind(p, 3, -1), _tap_delta.bind(p, 3, 1), 28)
	options.add_child(phase_cycle.row)
	var ready_b := _value_button(func(): _tap_row(p, 4))
	ready_b.custom_minimum_size.y = 29
	options.add_child(ready_b)
	for b in [skin_b, color_b, phase_b, ready_b]:
		b.custom_minimum_size.y = 28
		b.add_theme_font_size_override("font_size", 12)
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 4)
	box.add_child(team_row)
	var slots: Array[Button] = []
	for n in Relay.SIZE:
		var slot := _value_button(_remove_slot.bind(p, n))
		slot.custom_minimum_size = Vector2(0, 40)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_font_size_override("font_size", 11)
		slot.add_theme_constant_override("icon_max_width", 30)
		slot.expand_icon = true
		slot.clip_text = true
		slot.focus_mode = Control.FOCUS_NONE
		team_row.add_child(slot)
		slots.append(slot)
	views[p] = {"team_row": team_row, "slots": slots, "portrait": portrait, "name": name_l, "meta": meta, "head": head, "pad": pad,
		"skin": skin_b, "color": color_b, "phase": phase_b, "ready_btn": ready_b, "cycles": [skin_cycle, color_cycle, phase_cycle]}
	return panel


## Match the grid navigation to the number of whole square cells that fit.
## Smaller safe areas use more rows, never distort/crop a tile horizontally.
func _reflow_roster() -> void:
	if not is_instance_valid(roster_grid) or roster_scroll.size.x < ROSTER_TILE:
		return
	var available := roster_scroll.size.x
	var bar := roster_scroll.get_v_scroll_bar()
	if bar.visible:
		available -= bar.get_combined_minimum_size().x
	var count := roster_tiles.size()
	if count == 0:
		return
	# Si todo el plantel cabe sin desplazar, se usan las casillas más grandes posibles.
	var side := 0
	var columns := 1
	var full := roster_scroll.size.x
	for s in range(ROSTER_TILE_MAX, ROSTER_TILE, -1):
		var c := maxi(1, floori((full + ROSTER_GAP) / float(s + ROSTER_GAP)))
		var rows := ceili(count / float(c))
		if rows * (s + ROSTER_GAP) - ROSTER_GAP <= roster_scroll.size.y:
			side = s
			columns = c
			break
	if side == 0: # plantel grande: casillas grandes que llenan el ancho, con desplazamiento
		columns = maxi(1, floori((available + ROSTER_GAP) / float(ROSTER_TILE + ROSTER_GAP)))
		side = floori((available - ROSTER_GAP * (columns - 1)) / float(columns))
	if roster_grid.columns != columns:
		roster_grid.columns = columns
	for tile in roster_tiles:
		tile.button.custom_minimum_size = Vector2(side, side)


func _build_roster() -> void:
	var ids := _ids()
	for i in range(ids.size() + 1):
		var ch = CharDB.get_character(ids[i]) if i < ids.size() else null
		var tile := Button.new()
		tile.name = "Roster_%d" % i
		tile.focus_mode = Control.FOCUS_NONE
		tile.custom_minimum_size = Vector2(ROSTER_TILE, ROSTER_TILE)
		tile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.tooltip_text = str(ch.name) if ch != null else "Personaje al azar"
		tile.pressed.connect(_choose_tile.bind(i))
		roster_grid.add_child(tile)
		var content := Control.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.clip_contents = true
		tile.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 3
		content.offset_right = -3
		content.offset_top = 3
		content.offset_bottom = -3
		var portrait := PortraitView.new()
		portrait.thumbnail_size = 160
		portrait.custom_minimum_size = Vector2.ZERO
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(portrait)
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portrait.set_character(ch)
		if ch == null:
			portrait.color = Color("#c6a052")
		# Name over the bottom edge, rather than a second row stealing height.
		var nameplate := ColorRect.new()
		nameplate.color = Color(0.025, 0.025, 0.025, 0.90)
		nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(nameplate)
		nameplate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		nameplate.offset_top = -19
		var label := UI.make_label(str(ch.name) if ch != null else "AL AZAR", 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nameplate.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var badge := UI.make_label("", 11, Color.WHITE)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(4, 2)
		badge.add_theme_color_override("font_outline_color", Color("#101010"))
		badge.add_theme_constant_override("outline_size", 6)
		tile.add_child(badge)
		roster_tiles.append({"button": tile, "badge": badge})
	_reflow_roster.call_deferred()


func _refresh_roster() -> void:
	roster_caption.text = "%d LUCHADORES  ·  SELECCIÓN J%d" % [_ids().size(), touch_player]
	for i in range(roster_tiles.size()):
		var mask: int = (1 if idx[1] == i else 0) + (2 if idx[2] == i else 0)
		if _highlighted_tiles.get(i, -1) == mask:
			continue
		_highlighted_tiles[i] = mask
		var t: Dictionary = roster_tiles[i]
		var one: bool = idx[1] == i
		var two: bool = idx[2] == i
		var random_tile: bool = i == roster_tiles.size() - 1
		t.badge.text = ("J1 " if one else "") + ("J2" if two else "")
		t.badge.add_theme_color_override("font_color", Color.WHITE if one and two else (P1_ACCENT if one else P2_ACCENT))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#30291a") if random_tile else Color("#1c1b19")
		sb.set_corner_radius_all(5)
		sb.set_border_width_all(3 if one or two else 1)
		sb.border_color = P1_ACCENT if one else (P2_ACCENT if two else Color("#514b40"))
		if one and two:
			sb.border_width_left = 4
			sb.border_color = Color("#d8a5ff")
		var hover := sb.duplicate()
		hover.bg_color = sb.bg_color.lightened(0.2)
		t.button.add_theme_stylebox_override("normal", sb)
		t.button.add_theme_stylebox_override("hover", hover)
		t.button.add_theme_stylebox_override("pressed", hover)


func _select_touch_player(p: int) -> void:
	touch_player = p
	_refresh()
	_reveal_tile(p)


func _choose_tile(i: int) -> void:
	var p := touch_player
	if _locked(p):
		ready_flag[p] = false
		start_t = -1
	row[p] = 0
	cursor[p] = -1
	_select_index(p, i)


func _reveal_tile(p: int) -> void:
	if idx[p] >= 0 and idx[p] < roster_tiles.size():
		roster_scroll.ensure_control_visible(roster_tiles[idx[p]].button)


## Separate real arrow buttons: previously both drawn arrows were part
## of the same "next" button. Preserve the central button for A/Enter.
func _cycle_row(value: Button, previous: Callable, following: Callable, height: int = 36) -> Dictionary:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	var prev := UI.make_small_button("◀", previous, Vector2(26 if height < 30 else 34, height), 16)
	var next := UI.make_small_button("▶", following, Vector2(26 if height < 30 else 34, height), 16)
	for arrow in [prev, next]:
		arrow.focus_mode = Control.FOCUS_NONE
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(prev)
	line.add_child(value)
	line.add_child(next)
	return {"row": line, "prev": prev, "next": next}


func _value_button(cb: Callable) -> Button:
	var b := UI.make_small_button("", cb, Vector2(0, 36), 16)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	return b


func _menu_ids() -> Array:
	if Game.mode == "ai_tournament":
		return ["fight", "mode", "exclusions", "config", "help", "exit"]
	var out := ["fight", "mode", "stage"]
	if Game.mode in ["versus", "npc", "ai_vs_ai"]:
		out.insert(2, "teams")
	if Game.mode == "ai_vs_ai":
		out.append("fighter1")
	if cpu:
		out.append("rival")
	out.append_array(["config", "help", "exit"])
	return out


func _build_menu() -> void:
	stage_preview = null
	for c in items_box.get_children():
		items_box.remove_child(c)
		c.queue_free()
	items.clear()
	for id in _menu_ids():
		# La vista previa va justo encima del nombre del mapa.
		if id == "stage":
			_build_stage_preview()
		var b := UI.make_small_button("", _press_item.bind(id), Vector2(0, 30), 16)
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		var glyph: String = {"teams":"roster", "exclusions":"roster", "fighter1":"roster", "rival":"roster"}.get(id, id)
		UI.action_icon(b, glyph, id == "fight", true)
		if id == "fight":
			b.theme_type_variation = "PrimaryButton"
			b.custom_minimum_size.y = 40
		if id in CYCLE_ITEMS:
			var controls := _cycle_row(b, _change_item.bind(id, -1), _change_item.bind(id, 1), 30)
			items_box.add_child(controls.row)
			items.append({"id": id, "button": b, "prev": controls.prev, "next": controls.next})
		else:
			items_box.add_child(b)
			items.append({"id": id, "button": b})


func _build_stage_preview() -> void:
	stage_preview = StagePreview.new()
	stage_preview.custom_minimum_size = Vector2(226, 127)
	stage_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	items_box.add_child(stage_preview)


# ================================================================ refresco

func _ids() -> Array:
	return CharDB.menu_ids()


func _skins_of(p: int) -> Array:
	return [] if _random_selected(p) else CharDB.get_character(_ids()[idx[p]]).skins


func _random_selected(p: int) -> bool:
	return idx[p] == _ids().size()


func _selected_name(p: int) -> String:
	return "AL AZAR" if _random_selected(p) else str(CharDB.get_character(_ids()[idx[p]]).name)


func _phase_ids(ch: Dictionary) -> Array:
	var out: Array = ["base"]
	for id in ch.get("phases", {}).keys():
		out.append(str(id))
	out.sort()
	out.erase("base")
	out.push_front("base")
	return out


func _valid_phase(ch: Dictionary, wanted: String) -> String:
	var options := _phase_ids(ch)
	return wanted if options.has(wanted) else "base"


func _phase_label(ch: Dictionary, id: String) -> String:
	if id == "base":
		return "BASE"
	var spec: Dictionary = ch.get("phases", {}).get(id, {})
	return str(spec.get("name", id)).to_upper()


func _pads_missing() -> int:
	var needed := 2 if Game.mode == "versus" else (0 if Game.mode in ["ai_vs_ai", "ai_tournament"] else 1)
	return maxi(0, needed - Input.get_connected_joypads().size())


func _stage_name() -> String:
	if Game.stage_id == "random":
		return "ALEATORIO"
	return str(StageDB.get_stage(Game.stage_id).name).to_upper()


func _stage_options() -> Array:
	return ["random"] + StageDB.ids()


func _item_text(id: String) -> String:
	match id:
		"fight":
			if ready_flag[1] and ready_flag[2]:
				return "¡PREPARADOS!"
			if Game.mode == "ai_tournament":
				if not AITraining.startup_ready:
					return "ABRIR TORNEO"
				return "REANUDAR TORNEO" if AITraining.tournament.get("active", false) else "INICIAR TORNEO"
			return "PELEAR"
		"exclusions":
			return "EXCLUIR PERSONAJES (%d)" % (_ids().size() - AITraining.tournament_eligible(_ids()).size())
		"teams": return "EQUIPOS 3 VS 3: %s" % ("SÍ" if Game.relay else "NO")
		"mode": return "%s" % MODE_NAMES[maxi(0, MODES.find(Game.mode))]
		"stage": return _stage_name()
		"fighter1": return "CPU 1: %s" % _selected_name(1)
		"rival": return "RIVAL: %s" % _selected_name(2)
		"config":
			var news: bool = not RepoUpdates.available.is_empty() or EngineUpdates.state in ["available", "ready"]
			return "CONFIGURACIÓN · NOVEDADES" if news else "CONFIGURACIÓN"
		"help": return "CÓMO JUGAR"
		"exit": return "SALIR"
	return id


func _refresh() -> void:
	if views.is_empty():
		return
	var ids := _ids()
	for p in [1, 2]:
		idx[p] = clampi(idx[p], 0, ids.size())
		var random_pick := _random_selected(p)
		var ch = CharDB.get_character(ids[0] if random_pick else ids[idx[p]])
		var v: Dictionary = views[p]
		skin_i[p] = clampi(skin_i[p], 0, ch.skins.size() - 1)
		var skin: Dictionary = ch.skins[skin_i[p]]
		phase_sel[p] = _valid_phase(ch, str(phase_sel[p]))
		var phase_options := _phase_ids(ch)
		var is_cpu: bool = Game.mode in ["ai_vs_ai", "ai_tournament"] or (p == 2 and cpu)
		var phase_id: String = "base" if Game.mode == "ai_tournament" else str(phase_sel[p])
		var preview_skin: String = CharDB.phase_skin_id(ch, phase_id, skin.id)
		v.portrait.set_character(null if random_pick or Game.mode == "ai_tournament" else ch, preview_skin, str(color_sel[p]))
		if Game.mode == "ai_tournament":
			v.name.text = "SELECCIÓN ALEATORIA"
			v.meta.text = "%d PERSONAJES HABILITADOS · 1 RONDA" % AITraining.tournament_eligible(ids).size()
		elif random_pick:
			v.name.text = "AL AZAR"
			v.meta.text = "Se elige al iniciar"
		else:
			v.name.text = "%s" % ch.name
			var life_label := "VIDA VARIABLE" if ch.id == "palito" and ch.source == "builtin" else "VIDA %d" % int(ch.get("phases", {}).get(phase_id, {}).get("health", ch.health))
			v.meta.text = "%d / %d  ·  %s  ·  %s" % [idx[p] + 1, ids.size(), life_label, "INTEGRADO" if ch.source == "builtin" else ("INCLUIDO" if ch.source == "bundled" else "MOD")]
		if Game.mode in ["ai_vs_ai", "ai_tournament"]:
			v.head.text = "CPU %d" % p
		else:
			v.head.text = "CPU" if is_cpu else "JUGADOR %d" % p
		v.head.text += "  ◀" if touch_player == p else ""
		v.head.add_theme_color_override("font_color", P1_ACCENT if p == 1 else P2_ACCENT)
		if is_cpu:
			v.pad.text = "Rival aleatorio en cada ronda" if Game.mode == "ai_tournament" else ("Selecciona RIVAL · L1/R1 fase" if p == 2 else "Se elige en el menú derecho")
		elif cursor[p] >= 0:
			v.pad.text = "En el menú derecho · B para volver"
		elif _has_pad(p):
			v.pad.text = Input.get_joy_name(Controls.device_for(p))
		else:
			v.pad.text = "Pulsa un botón de tu mando"
		# Crash-test manikin palettes are full, painted sprite skins, not
		# an arbitrary tint over the yellow texture. Select independently.
		v.skin.text = ("COLOR: %s" % skin.name) if ch.id==Game.TUTORIAL_DUMMY_ID else ("SKIN: %s" % skin.name if phase_id == "base" else "SKIN BASE: %s" % skin.name)
		v.skin.disabled = random_pick or ch.skins.size() <= 1
		var ci := maxi(0, SWATCHES.find(str(color_sel[p])))
		var custom: bool = SWATCHES.find(str(color_sel[p])) < 0
		var color_name: String = "A TU GUSTO " + str(color_sel[p]).to_upper() if custom else COLOR_NAMES[ci]
		v.color.text = "PALETA PINTADA" if ch.id==Game.TUTORIAL_DUMMY_ID else ("COLOR: %s" % color_name if ch.customizable_color else "COLOR FIJO")
		v.color.disabled = random_pick or not ch.customizable_color
		v.phase.text = "FASE: %s" % _phase_label(ch, phase_id) if Game.mode != "ai_tournament" else "FASE: BASE (TORNEO)"
		v.phase.disabled = random_pick or Game.mode == "ai_tournament" or phase_options.size() <= 1
		if random_pick:
			v.skin.text = "SKIN: BASE"
			v.color.text = "COLOR: ORIGINAL"
			v.phase.text = "FASE: BASE"
		v.ready_btn.text = "AUTOMÁTICO" if is_cpu else ("✔ LISTO" if ready_flag[p] else "A  ·  ¡LISTO!")
		var teams := Relay.enabled()
		v.team_row.visible = teams
		if teams:
			var picks: Array = Game.relay_picks[p]
			for n in Relay.SIZE:
				var slot: Button = v.slots[n]
				var filled: bool = n < picks.size()
				var info = CharDB.get_character(picks[n].id) if filled else null
				slot.text = str(info.name) if info != null else "%d · vacío" % (n + 1)
				slot.icon = CharDB.get_portrait(picks[n].id, str(picks[n].skin)) if info != null else null
				slot.tooltip_text = "Quitar a %s" % info.name if info != null else ""
				slot.disabled = info == null
			v.ready_btn.text = "✔ EQUIPO LISTO" if _team_full(p) else "A  ·  ELEGIR %d DE 3" % (picks.size() + 1)
			if touch_player == p and cursor[1] < 0 and is_cpu:
				v.pad.text = "A añade · B quita"
		v.ready_btn.disabled = is_cpu and not teams
		v.ready_btn.theme_type_variation = "PrimaryButton" if ready_flag[p] and not is_cpu else "Button"
		var mixing: bool = not mixer[p].is_empty()
		if mixing:
			var m: Dictionary = mixer[p]
			v.pad.text = "COLOR A TU GUSTO · A guardar · B cancelar"
			v.skin.text = "TONO %d°" % int(round(m.h * 360.0))
			v.color.text = "SATURACIÓN %d %%" % int(round(m.s * 100.0))
			v.ready_btn.text = "◀  BRILLO %d %%  ▶" % int(round(m.v * 100.0))
			v.skin.disabled = false
			v.color.disabled = false
		v.pad.tooltip_text = v.pad.text
		for i in range(v.cycles.size()):
			var blocked: bool = _locked(p) or [v.skin.disabled, v.color.disabled, v.phase.disabled][i]
			if mixing and i in [0, 1]:
				blocked = false
			v.cycles[i].prev.disabled = blocked
			v.cycles[i].next.disabled = blocked
		for b in [v.skin, v.color, v.phase]:
			b.tooltip_text = b.text
		var buttons: Array = [v.name, v.skin, v.color, v.phase, v.ready_btn]
		var marked: int = ([1, 2, 4][mixer[p].row] if mixing else row[p])
		for i in range(buttons.size()):
			var b: Button = buttons[i]
			var role := "strike" if b.theme_type_variation == &"PrimaryButton" else "steel"
			var picking_cpu: bool = teams and touch_player == p and cursor[1] < 0
			var mark := ("p1" if p == 1 else "p2") if i == marked and (not is_cpu or picking_cpu) and cursor[p] < 0 else ""
			UI.skin_button(b, role, mark, 5, 2)

	_refresh_roster()
	for i in range(items.size()):
		var b: Button = items[i].button
		b.text = _item_text(items[i].id)
		b.tooltip_text = "MAPA: %s" % b.text if items[i].id == "stage" else b.text
		b.disabled = items[i].id == "fight" and Game.mode == "ai_tournament" and AITraining.tournament_eligible(ids).size() < 2
		_style_item(b, items[i].id, cursor[1] == i, cursor[2] == i)
	if stage_preview != null:
		# An empty preview denotes only the actual Aleatorio selection.
		stage_preview.show_stage({} if Game.stage_id == "random" else StageDB.get_stage(Game.stage_id))

	if toast_t <= 0:
		var missing := _pads_missing()
		toast_lbl.text = "Conecta %d mando(s) por Bluetooth" % missing if missing > 0 else "Cada jugador con su mando"
		toast_lbl.tooltip_text = toast_lbl.text
		toast_lbl.add_theme_color_override("font_color", Color("#b8b4aa"))


func _style_item(b: Button, id: String, by1: bool, by2: bool) -> void:
	var role := "strike" if id == "fight" else "steel"
	var mark := "dual" if by1 and by2 else ("p1" if by1 else ("p2" if by2 else ""))
	UI.skin_button(b, role, mark, 10, 2)


func _has_pad(p: int) -> bool:
	return Input.get_connected_joypads().has(Controls.device_for(p))


# ================================================================ acciones

func _locked(p: int) -> bool:
	if Relay.enabled():
		return false # se puede seguir recorriendo la lista para quitar o cambiar
	return ready_flag[p] and not (p == 2 and cpu)


func _select_index(p: int, target: int) -> void:
	mixer[p] = {}
	if _locked(p):
		return
	idx[p] = clampi(target, 0, _ids().size())
	skin_i[p] = 0
	phase_sel[p] = "base"
	if _random_selected(p):
		color_sel[p] = ""
	_refresh()
	_reveal_tile(p)


func _move(p: int, d: int) -> void:
	_select_index(p, posmod(idx[p] + d, _ids().size() + 1))


func _grid_vertical(p: int, d: int) -> void:
	var target: int = idx[p] + d * roster_grid.columns
	if target >= 0 and target <= _ids().size():
		if _locked(p):
			ready_flag[p] = false
			start_t = -1
		_select_index(p, target)
	elif d > 0:
		_step_row(p, 1)


func _next_skin(p: int, d: int) -> void:
	if _locked(p):
		return
	var n := _skins_of(p).size()
	if n <= 1:
		return
	skin_i[p] = posmod(skin_i[p] + d, n)
	_refresh()


func _next_color(p: int, d: int) -> void:
	if _locked(p) or _random_selected(p) or not CharDB.get_character(_ids()[idx[p]]).customizable_color:
		return
	if not SWATCHES.has(str(color_sel[p])):
		_custom_swatch[p] = str(color_sel[p])
	var options := SWATCHES.duplicate()
	if _custom_swatch[p] != "" and not options.has(_custom_swatch[p]):
		options.append(_custom_swatch[p])
	var i := maxi(0, options.find(str(color_sel[p])))
	color_sel[p] = options[posmod(i + d, options.size())]
	_refresh()


func _next_phase(p: int, d: int) -> void:
	if _locked(p) or _random_selected(p) or Game.mode == "ai_tournament":
		return
	var ch: Dictionary = CharDB.get_character(_ids()[idx[p]])
	var options := _phase_ids(ch)
	if options.size() <= 1:
		return
	var current := options.find(str(phase_sel[p]))
	phase_sel[p] = options[posmod(maxi(0, current) + d, options.size())]
	_refresh()


func _toggle_ready(p: int) -> void:
	if Game.mode == "ai_tournament" and AITraining.tournament_eligible(_ids()).size() < 2:
		_open_exclusions()
		return
	if Relay.enabled():
		_add_pick(p) # también para la CPU: se eligen sus tres a mano
		return
	if p == 2 and cpu:
		return
	ready_flag[p] = not ready_flag[p]
	if ready_flag[p] and touch_player == p and not ready_flag[3-p]:
		touch_player = 3-p
	start_t = -1
	_refresh()


# ---------------------------------------------------------------- equipos 3 contra 3

func _team_full(p: int) -> bool:
	return Game.relay_picks[p].size() >= Relay.SIZE


## Un lado está listo exactamente cuando tiene sus tres.
func _sync_team_ready() -> void:
	for p in [1, 2]:
		ready_flag[p] = _team_full(p)
	start_t = -1


func _add_pick(p: int) -> void:
	if _team_full(p):
		return
	Game.relay_picks[p].append(_current_pick(p))
	_sync_team_ready()
	# Completado un equipo, el control pasa al que falta.
	if _team_full(p) and touch_player == p and not _team_full(3 - p):
		touch_player = 3 - p
		row[touch_player] = 0
	_refresh()


func _remove_slot(p: int, n: int) -> void:
	if n >= Game.relay_picks[p].size():
		return
	Game.relay_picks[p].remove_at(n)
	touch_player = p
	_sync_team_ready()
	_refresh()


## B: quita al luchador señalado si está en el equipo; si no, el último.
func _remove_pick(p: int) -> bool:
	var picks: Array = Game.relay_picks[p]
	if picks.is_empty():
		return false
	var target := picks.size() - 1
	if not _random_selected(p):
		var id := str(_ids()[idx[p]])
		for n in range(picks.size() - 1, -1, -1):
			if picks[n].id == id:
				target = n
				break
	_remove_slot(p, target)
	return true


# ---------------------------------------------------------------- tarjeta del jugador

func _row_enabled(p: int, i: int) -> bool:
	if _random_selected(p) and i in [1, 2, 3]:
		return false
	if i == 1:
		return _skins_of(p).size() > 1
	if i == 2:
		return CharDB.get_character(_ids()[idx[p]]).customizable_color
	if i == 3:
		return Game.mode != "ai_tournament" and _phase_ids(CharDB.get_character(_ids()[idx[p]])).size() > 1
	return true


func _step_row(p: int, d: int) -> void:
	var i: int = row[p] + d
	while i >= 0 and i <= 4:
		if _row_enabled(p, i):
			# Moverse a otra fila estando listo quita el "listo" para poder cambiarla.
			if ready_flag[p] and not Relay.enabled():
				ready_flag[p] = false
				start_t = -1
			row[p] = i
			break
		i += d
	_refresh()


func _open_mixer(p: int) -> void:
	# La edición de color es una fila independiente de la selección de skin.
	if _locked(p) or not _row_enabled(p, 2):
		return
	var start := str(color_sel[p])
	var c := Color(start) if start != "" else Color.WHITE
	var s := c.s
	var v := c.v
	if s < 0.1:                    # desde blanco o negro el tono no se notaría
		s = 0.8
		v = 1.0
	mixer[p] = {"h": c.h, "s": s, "v": v, "row": 0, "before": start}
	row[p] = 2
	_apply_mixer(p)


func _apply_mixer(p: int) -> void:
	var m: Dictionary = mixer[p]
	color_sel[p] = "#" + Color.from_hsv(m.h, m.s, m.v).to_html(false)
	_refresh()


func _mixer_command(p: int, cmd: String) -> void:
	var m: Dictionary = mixer[p]
	match cmd:
		"up": m.row = posmod(m.row - 1, 3)
		"down": m.row = posmod(m.row + 1, 3)
		"left", "right":
			var d := -1 if cmd == "left" else 1
			if m.row == 0:
				m.h = fposmod(m.h + d / 24.0, 1.0)
			elif m.row == 1:
				m.s = clampf(snappedf(m.s + d * 0.1, 0.1), 0.0, 1.0)
			else:
				m.v = clampf(snappedf(m.v + d * 0.1, 0.1), 0.2, 1.0)
			_apply_mixer(p)
			return
		"accept": mixer[p] = {}
		"back", "menu":
			color_sel[p] = m.before
			mixer[p] = {}
	_refresh()


func _tap_delta(p: int, i: int, d: int) -> void:
	if _locked(p):
		return
	if not mixer[p].is_empty():
		if i in [1, 2]:
			mixer[p].row = [1, 2].find(i)
			_mixer_command(p, "left" if d < 0 else "right")
		return
	match i:
		1: _next_skin(p, d)
		2: _next_color(p, d)
		3: _next_phase(p, d)


## Toque o clic sobre un botón de la tarjeta.
func _tap_row(p: int, i: int) -> void:
	if p == 2 and cpu and i == 4 and not Relay.enabled():
		return
	if not mixer[p].is_empty():
		if i in [1, 2, 4]:
			mixer[p].row = [1, 2, 4].find(i)
			_mixer_command(p, "right")
	elif i == 0:
		_move(p, 1)
	elif i == 1:
		_next_skin(p, 1)
	elif i == 2:
		_open_mixer(p)
	elif i == 3:
		_next_phase(p, 1)
	else:
		_toggle_ready(p)


func _card_command(p: int, cmd: String) -> void:
	match cmd:
		"up":
			if row[p] == 0:
				_grid_vertical(p, -1)
			else:
				_step_row(p, -1)
		"down":
			if row[p] == 0:
				_grid_vertical(p, 1)
			else:
				_step_row(p, 1)
		"left", "right":
			var d := -1 if cmd == "left" else 1
			if row[p] == 0:
				_move(p, d)
			elif row[p] == 1:
				_next_skin(p, d)
			elif row[p] == 2:
				_next_color(p, d)
			elif row[p] == 3:
				_next_phase(p, d)
		"lb": _next_color(p, -1)
		"rb": _next_color(p, 1)
		"accept":
			if ready_flag[p]:
				return
			if row[p] == 2:
				_open_mixer(p)
			elif row[p] == 3:
				_next_phase(p, 1)
			else:
				_toggle_ready(p)
		"back":
			if Relay.enabled() and _remove_pick(p):
				pass
			elif Relay.enabled() and cpu and p == 2 and touch_player == 2:
				touch_player = 1 # el rival quedó vacío: volver a tu equipo
				_refresh()
			elif ready_flag[p] and not Relay.enabled():
				_toggle_ready(p)
			elif row[p] > 0:
				row[p] = 0
				_refresh()
			else:
				cursor[p] = 0
				_refresh()


## Cambia el valor de una fila del menú derecho (← →).
func _change_item(id: String, d: int) -> void:
	match id:
		"mode":
			Game.mode = MODES[posmod(maxi(0, MODES.find(Game.mode)) + d, MODES.size())]
			_apply_mode()
			_build_menu()
			for p in [1, 2]:
				if cursor[p] >= 0:
					cursor[p] = _menu_ids().find("mode")
		"teams":
			Game.relay = not Game.relay
			Game.relay_picks = {1: [], 2: []}
			ready_flag[1] = false
			ready_flag[2] = cpu and not Game.relay
			start_t = -1
		"stage":
			var list := _stage_options()
			var current := list.find(Game.stage_id)
			if current < 0:
				current = maxi(0, list.find(StageDB.DEFAULT_ID))
			Game.stage_id = str(list[posmod(current + d, list.size())])
		"fighter1":
			_move(1, d)
		"rival":
			_move(2, d)
	_refresh()


func _press_item(id: String, p: int = 1) -> void:
	match id:
		"fight":
			if Game.mode == "ai_tournament" and AITraining.tournament_eligible(_ids()).size() < 2:
				_open_exclusions()
				return
			# El botón central PELEAR es una confirmación global: no deja al J2
			# esperando una segunda pulsación accidental. Las tarjetas siguen
			# permitiendo que cada jugador confirme su lado por separado.
			cursor[1] = -1
			cursor[2] = -1
			ready_flag[1] = true
			ready_flag[2] = true
			start_t = -1
			_refresh()
		"exclusions":
			_open_exclusions()
		"config":
			_store_selection()
			Game.goto("config")
		"help":
			_show_help()
		"rival", "fighter1":
			if Relay.enabled():
				# Lleva el control a la lista para elegir el equipo de ese lado.
				touch_player = 2 if id == "rival" else 1
				cursor[p] = -1
				row[touch_player] = 0
				_refresh()
				_reveal_tile(touch_player)
			else:
				_change_item(id, 1)
		"exit":
			get_tree().quit()
		_:
			_change_item(id, 1)


## Lista desplazable, accesible por ratón, pantalla táctil, teclado y mando.
func _open_exclusions() -> void:
	if exclusions_box != null:
		return
	ready_flag[1] = false
	start_t = -1
	exclusion_draft.assign(Game.tournament_excluded_ids)
	exclusion_checks.clear()
	exclusion_controls.clear()
	exclusion_cursor = 0
	var bg := ColorRect.new()
	bg.color = Color("#0c0c0c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	exclusions_box = bg
	add_child(bg)
	var margin := UI.make_screen_margin(26)
	bg.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)
	var title := UI.make_label("TORNEO IA · EXCLUIR PERSONAJES", 32, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(title)
	var description := UI.make_label("Marca los personajes que NO quieres que peleen. No se borrará ningún personaje ni su aprendizaje.", 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(description)
	exclusion_count = UI.make_label("", 19, UI.C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	exclusion_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(exclusion_count)
	exclusion_scroll = ScrollContainer.new()
	exclusion_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	exclusion_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(exclusion_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	exclusion_scroll.add_child(list)
	for id in _ids():
		var check := CheckBox.new()
		check.text = str(CharDB.get_character(id).get("name", id))
		# Stable character identity is independent of visible alphabetical order.
		check.set_meta("character_id", id)
		check.tooltip_text = check.text
		check.clip_text = true
		check.custom_minimum_size.y = 44
		check.add_theme_font_size_override("font_size", 22)
		check.button_pressed = exclusion_draft.has(id)
		check.toggled.connect(_toggle_exclusion.bind(id))
		list.add_child(check)
		exclusion_checks.append(check)
		exclusion_controls.append(check)
	var buttons := HFlowContainer.new()
	buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("h_separation", 14)
	buttons.add_theme_constant_override("v_separation", 6)
	page.add_child(buttons)
	var clear := UI.make_small_button("INCLUIR A TODOS", _clear_exclusions, Vector2(230, 52), 20)
	var cancel := UI.make_small_button("CANCELAR", _close_exclusions, Vector2(200, 52), 20)
	exclusion_apply = UI.make_small_button("APLICAR", _apply_exclusions, Vector2(230, 52), 20)
	for button in [clear, cancel, exclusion_apply]:
		buttons.add_child(button)
		exclusion_controls.append(button)
	var keys := UI.make_label("↑ ↓ elegir · A / Enter marcar · B / Esc cancelar", 16, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(keys)
	_update_exclusions()
	exclusion_controls[0].grab_focus()


func _toggle_exclusion(excluded: bool, id: String) -> void:
	if excluded and not exclusion_draft.has(id):
		exclusion_draft.append(id)
	elif not excluded:
		exclusion_draft.erase(id)
	_update_exclusions()


func _clear_exclusions() -> void:
	exclusion_draft.clear()
	for check in exclusion_checks:
		check.set_pressed_no_signal(false)
	_update_exclusions()


func _update_exclusions() -> void:
	var excluded := 0
	var ids := _ids()
	for id in ids:
		if exclusion_draft.has(id):
			excluded += 1
	var remaining := ids.size() - excluded
	exclusion_count.text = "%d habilitados · %d excluidos · mínimo 2 habilitados" % [remaining, excluded]
	exclusion_count.add_theme_color_override("font_color", UI.C_YELLOW if remaining >= 2 else UI.C_RED)
	exclusion_apply.disabled = remaining < 2


func _apply_exclusions() -> void:
	if exclusion_apply.disabled:
		return
	if not Game.save_tournament_exclusions(exclusion_draft):
		exclusion_count.text = "No se pudieron guardar las exclusiones. Inténtalo de nuevo."
		exclusion_count.add_theme_color_override("font_color", UI.C_RED)
		return
	_close_exclusions()


func _close_exclusions() -> void:
	if exclusions_box == null:
		return
	exclusions_box.queue_free()
	exclusions_box = null
	exclusion_controls.clear()
	exclusion_checks.clear()
	_refresh()


func _exclusion_command(cmd: String) -> void:
	if cmd in ["back", "menu"]:
		_close_exclusions()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if exclusion_controls.has(focus):
		exclusion_cursor = exclusion_controls.find(focus)
	if cmd in ["up", "down", "left", "right"]:
		var step := -1 if cmd in ["up", "left"] else 1
		for i in range(exclusion_controls.size()):
			exclusion_cursor = posmod(exclusion_cursor + step, exclusion_controls.size())
			var target: Control = exclusion_controls[exclusion_cursor]
			if target is BaseButton and target.disabled:
				continue
			target.grab_focus()
			if target is CheckBox:
				exclusion_scroll.ensure_control_visible(target)
			break
	elif cmd == "accept":
		var target: Control = exclusion_controls[exclusion_cursor]
		if target is CheckBox:
			target.button_pressed = not target.button_pressed
		elif target == exclusion_apply:
			_apply_exclusions()
		elif target is Button and not target.disabled:
			target.pressed.emit()


func _show_help() -> void:
	start_t = -1
	ready_flag[1] = false
	ready_flag[2] = false
	_store_selection()
	if not Game.start_guided_tutorial():
		Game.goto("tutorial")


func _close_help() -> void:
	if help_box != null:
		help_box.queue_free()
		help_box = null


# ================================================================ entrada

## Una orden de un jugador: left, right, up, down, accept, back, menu, lb, rb.
func _command(p: int, cmd: String) -> void:
	if exclusions_box != null:
		_exclusion_command(cmd)
		return
	if help_box != null:
		if cmd == "back" or cmd == "accept":
			_close_help()
		return
	if cursor[p] >= 0 and cmd == "options":
		cursor[p] = -1
		row[p] = 0
		_step_row(p, 1)
		return
	if cursor[p] >= 0:
		var id: String = items[cursor[p]].id
		match cmd:
			"up": cursor[p] = posmod(cursor[p] - 1, items.size())
			"down": cursor[p] = posmod(cursor[p] + 1, items.size())
			"left": _change_item(id, -1)
			"right": _change_item(id, 1)
			"lb", "rb":
				if id == "rival" or id == "fighter1":
					_next_phase(2 if id == "rival" else 1, -1 if cmd == "lb" else 1)
			"accept":
				_press_item(id, p)
				return
			"back", "menu": cursor[p] = -1
		_refresh()
		return
	# Contra la CPU, el mismo mando arma también el equipo rival.
	var side := p
	if Relay.enabled() and cpu and p == 1 and touch_player == 2:
		side = 2
	if not mixer[side].is_empty():
		_mixer_command(side, cmd)
		return
	if cmd == "options":
		cursor[side] = -1
		row[side] = 0
		_step_row(side, 1)
		return
	if cmd == "menu":
		cursor[p] = 0
		_refresh()
		return
	if side == 2 and cpu and not Relay.enabled():
		return
	_card_command(side, cmd)
	if side != p and cursor[side] >= 0: # B sin nada que quitar abre el menú del jugador
		cursor[p] = cursor[side]
		cursor[side] = -1
		_refresh()


## Devuelve el jugador que usa ese mando; si el mando es nuevo, ocupa un lado libre.
## `joined` indica que esta pulsación solo sirvió para unirse.
func _player_of(dev: int) -> Dictionary:
	# Manual device assignments in the Controls screen take precedence over an
	# old automatic menu slot; otherwise the menu and the fight use different J1.
	for p in [1, 2]:
		if Controls.device[p] >= 0 and Controls.device_for(p) == dev:
			return {"p": p, "joined": false}
	for p in [1, 2]:
		if Controls.device[p] < 0 and Controls.slot[p] == dev:
			return {"p": p, "joined": false}
	var free := [1, 2] if Game.mode == "versus" else [1]
	for p in free:
		if Controls.device[p] < 0 and Controls.slot[p] < 0 and Controls.device[3 - p] != dev:
			Controls.claim_pad(p, dev)
			return {"p": p, "joined": true}
	return {"p": 0, "joined": false}


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if not event.pressed:
			_release(event.device, event.button_index)
			return
		Controls.note_ui_cancel(event)
		var cmd := ""
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: cmd = "left"
			JOY_BUTTON_DPAD_RIGHT: cmd = "right"
			JOY_BUTTON_DPAD_UP: cmd = "up"
			JOY_BUTTON_DPAD_DOWN: cmd = "down"
			JOY_BUTTON_A: cmd = "accept"
			JOY_BUTTON_B: cmd = "back"
			JOY_BUTTON_X, JOY_BUTTON_START: cmd = "menu"
			JOY_BUTTON_Y: cmd = "options"
			JOY_BUTTON_LEFT_SHOULDER: cmd = "lb"
			JOY_BUTTON_RIGHT_SHOULDER: cmd = "rb"
		var who := _player_of(event.device)
		if who.p == 0:
			return
		if cmd in DIRECTIONS:
			_direction_press(event.device, who.p, cmd, event.button_index, not who.joined)
		if who.joined:
			_refresh()
			return
		if cmd != "" and not cmd in DIRECTIONS:
			_command(who.p, cmd)
	elif event is InputEventJoypadMotion:
		if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
			return
		get_viewport().set_input_as_handled()
		var key := "%d_%d" % [event.device, event.axis]
		var was: int = _axis.get(key, 0)
		var now := was
		if absf(event.axis_value) > 0.6:
			now = int(signf(event.axis_value))
		elif absf(event.axis_value) < 0.3:
			now = 0
		if now == was:
			return
		_axis[key] = now
		if now == 0:
			_release(event.device, 100 + event.axis)
			return
		var who := _player_of(event.device)
		if who.p == 0:
			return
		var dir := ""
		if event.axis == JOY_AXIS_LEFT_X:
			dir = "left" if now < 0 else "right"
		else:
			dir = "up" if now < 0 else "down"
		_direction_press(event.device, who.p, dir, 100 + event.axis, not who.joined)
		if who.joined:
			_refresh()
	elif event is InputEventKey and event.pressed and not event.echo:
		_key_input(event)


func _direction_press(dev: int, p: int, cmd: String, source: int, execute: bool) -> void:
	var channels: Dictionary = _direction_sources.get(dev, {})
	if channels.get(source, "") == cmd:
		return
	# A stick may cross an axis directly without a neutral event.
	if channels.has(source):
		_release(dev, source, false)
		channels = _direction_sources.get(dev, {})
	# One physical direction may arrive as both D-pad and axis. The first
	# moves once; duplicates don't move or reset the repeat timer.
	var repeated := channels.values().has(cmd)
	channels[source] = cmd
	_direction_sources[dev] = channels
	if not repeated and execute:
		_command(p, cmd)
		_held[dev] = {"cmd": cmd, "source": source, "wait": REPEAT_DELAY}


func _release(dev: int, source: int, reset_axis: bool = true) -> void:
	if reset_axis and source >= 100:
		_axis.erase("%d_%d" % [dev, source - 100])
	var channels: Dictionary = _direction_sources.get(dev, {})
	channels.erase(source)
	if channels.is_empty():
		_direction_sources.erase(dev)
	else:
		_direction_sources[dev] = channels
	if _held.has(dev) and _held[dev].source == source:
		# Preserve the same direction reported through another source;
		# never resume a different previously held arrow.
		for other in channels:
			if channels[other] == _held[dev].cmd:
				_held[dev].source = other
				return
		_held.erase(dev)


func _repeat(delta: float) -> void:
	for dev in _held.keys():
		if not _held.has(dev):
			continue
		var h: Dictionary = _held[dev]
		# If GUI consumed/lost a release, poll the actual connected pad.
		# Synthetic direct menu tests have no physical device to poll.
		if Input.get_connected_joypads().has(dev):
			var source := int(h.source)
			var axis_sign := -1.0 if h.cmd in ["left", "up"] else 1.0
			var still_held := Input.is_joy_button_pressed(dev, source as JoyButton) if source < 100 else Input.get_joy_axis(dev, (source - 100) as JoyAxis) * axis_sign > 0.3
			if not still_held:
				_release(dev, source)
				continue
		h.wait -= delta
		if h.wait > 0.0:
			continue
		h.wait = REPEAT_EVERY
		for p in [1, 2]:
			if (Controls.device[p] >= 0 and Controls.device_for(p) == dev) or (Controls.device[p] < 0 and Controls.slot[p] == dev):
				_command(p, h.cmd)


func _key_input(event: InputEventKey, tv_remote: bool = OS.has_feature("android_tv") or OS.has_feature("fire_tv") or OS.get_environment("FIGHTCLASH_TV_STARTUP_TEST") == "1") -> void:
	var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var p := 0
	var cmd := ""
	if exclusions_box != null:
		match k:
			KEY_ESCAPE, KEY_BACK:
				Controls.note_ui_cancel(event)
				cmd = "back"
			KEY_UP: cmd = "up"
			KEY_DOWN: cmd = "down"
			KEY_LEFT: cmd = "left"
			KEY_RIGHT: cmd = "right"
			KEY_SPACE: cmd = "accept"
			KEY_ENTER, KEY_KP_ENTER:
				if tv_remote:
					cmd = "accept"
		if cmd != "":
			get_viewport().set_input_as_handled()
			_exclusion_command(cmd)
			return
	if k == KEY_ESCAPE or k == KEY_BACK:
		Controls.note_ui_cancel(event)
		p = 1
		cmd = "back"
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		p = 1
		cmd = "accept"
	elif k == KEY_PAGEDOWN:
		p = 1
		cmd = "options"
	elif k == KEY_TAB or (tv_remote and k == KEY_MENU):
		p = 1
		cmd = "menu"
	elif tv_remote and k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		# Algunos controles remotos Android/Fire TV envían teclas en vez de eventos de mando.
		# Solo navegación del menú; no cambia el mapa de combate ni el teclado de PC.
		p = 1
		cmd = {KEY_UP: "up", KEY_DOWN: "down", KEY_LEFT: "left", KEY_RIGHT: "right"}[k]
	else:
		var map := {"left": "left", "right": "right", "up": "up", "down": "down", "a1": "accept", "a2": "back", "ulti": "rb", "shield": "lb"}
		for player in ([1, 2] if Game.mode == "versus" else [1]):
			for act in map:
				if Controls.bindings[player][act].key == k:
					p = player
					cmd = map[act]
	if p > 0:
		get_viewport().set_input_as_handled()
		_command(p, cmd)


func _process(delta: float) -> void:
	_repeat(delta)
	if toast_t > 0:
		toast_t -= 1
		if toast_t == 0:
			_refresh()
	if exclusions_box == null and help_box == null and ready_flag[1] and ready_flag[2]:
		if start_t < 0:
			start_t = 45
			_toast("¡Preparados!", Color("#ffd166"), 60)
			_refresh()
		start_t -= 1
		if start_t == 0:
			_start_fight()


# ================================================================ navegación

## Botón atrás de Android (algunos mandos lo envían junto con B): nunca sale de golpe.
func go_back() -> void:
	if exclusions_box != null:
		_close_exclusions()
		return
	if help_box != null:
		_close_help()
		return
	if (OS.has_feature("android_tv") or OS.has_feature("fire_tv")) and Input.get_connected_joypads().is_empty():
		_command(1, "back")


func _store_selection(resolve_random: bool = false) -> void:
	var ids := _ids()
	for p in [1, 2]:
		var choose_random := _random_selected(p)
		Game.random_fighter[p] = choose_random
		var i: int = idx[p]
		if choose_random:
			var existing: String = Game.p1_id if p == 1 else Game.p2_id
			i = randi_range(0, ids.size() - 1) if resolve_random else maxi(0, ids.find(existing))
		var ch: Dictionary = CharDB.get_character(ids[i])
		var skin: String = ch.skins[0 if choose_random else clampi(skin_i[p], 0, ch.skins.size() - 1)].id
		var color: String = "" if choose_random else str(color_sel[p])
		var phase: String = "base" if choose_random else _valid_phase(ch, str(phase_sel[p]))
		if p == 1:
			Game.p1_id = ids[i]
			Game.p1_skin = skin
			Game.p1_color = color
			Game.p1_phase = phase
		else:
			Game.p2_id = ids[i]
			Game.p2_skin = skin
			Game.p2_color = color
			Game.p2_phase = phase


## Lo que ese lado tiene ahora mismo en pantalla (al azar ya resuelto).
func _current_pick(p: int) -> Dictionary:
	var ids := _ids()
	var random_pick := _random_selected(p)
	var id: String = ids[randi_range(0, ids.size() - 1) if random_pick else idx[p]]
	var ch: Dictionary = CharDB.get_character(id)
	return {"id": id, "skin": str(ch.skins[0 if random_pick else clampi(skin_i[p], 0, ch.skins.size() - 1)].id),
		"color": "" if random_pick else str(color_sel[p]),
		"phase": "base" if random_pick else _valid_phase(ch, str(phase_sel[p]))}


func _open_controls() -> void:
	_store_selection()
	Game.return_to = "select"
	Game.goto("controls")


func _start_fight() -> void:
	# Resume a saved tournament only after persisted learning is available.
	# Other screens may play immediately; Main gates actual fight and settings.
	if not AITraining.startup_ready and is_instance_valid(Game.main):
		await Game.main.ensure_ai_ready()
	var ids := _ids()
	if ids.is_empty() or (not _random_selected(1) and CharDB.get_character(ids[idx[1]]) == null) or (not _random_selected(2) and CharDB.get_character(ids[idx[2]]) == null):
		_toast("Algún personaje no es válido", Color("#ff5a5a"), 180)
		ready_flag[1] = false
		ready_flag[2] = cpu
		start_t = -1
		_refresh()
		return
	if Game.mode == "ai_tournament":
		var pair: Dictionary = AITraining.resume_tournament(ids)
		if pair.is_empty():
			_toast(AITraining.last_error, Color("#ff5a5a"), 180)
			ready_flag[1] = false
			ready_flag[2] = true
			start_t = -1
			_refresh()
			return
		Game.p1_id = str(pair.p1_id)
		Game.p2_id = str(pair.p2_id)
		Game.p1_skin = ""
		Game.p2_skin = ""
		Game.p1_color = ""
		Game.p2_color = ""
		Game.p1_phase = "base"
		Game.p2_phase = "base"
		Game.rounds_to_win = 1
		Game.unlimited_time = false
		Game.stage_id = "random"
		Game.match_seed = 0
	else:
		_store_selection(true)
		if Relay.enabled():
			for side in [1, 2]:
				var team: Array = Game.relay_picks[side].duplicate()
				if team.is_empty(): # PELEAR sin elegir: abre el señalado, el resto al azar
					team.append(_current_pick(side))
				Game.relay_teams[side] = Relay.fill(team, ids)
			Game.relay_picks = {1: [], 2: []}
	Game.goto("fight")


func _toast(text: String, col: Color, frames: int = 240) -> void:
	toast_lbl.text = text
	toast_lbl.tooltip_text = text
	toast_lbl.add_theme_color_override("font_color", col)
	toast_t = frames

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_held.clear()
		_direction_sources.clear()
		_axis.clear()
