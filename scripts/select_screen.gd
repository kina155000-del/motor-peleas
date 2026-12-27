extends Control
## Pantalla principal estilo consola: J1 a la izquierda, menú al centro, J2 a la derecha.
## Todo cabe en 1280x720 sin desplazamiento. Cada mando maneja su propio lado:
##   ↑ ↓ elegir fila (luchador, skin, color, listo) · ← → cambiar · A aceptar · B volver
##   B en la fila del luchador (o Start) abre el menú central.

const REPEAT_DELAY := 0.4             # al mantener una dirección se repite
const REPEAT_EVERY := 0.13
const SWATCHES := ["", "#f4f4f4", "#ffe83a", "#ff4a55", "#ff8a3d", "#7bd957", "#55e0ff", "#5a7bff", "#b36bff", "#ff6bd6", "#2a2a35"]
const COLOR_NAMES := ["ORIGINAL", "BLANCO", "AMARILLO", "ROJO", "NARANJA", "VERDE", "CELESTE", "AZUL", "MORADO", "ROSA", "NEGRO"]
const MODES := ["versus", "npc", "ai_vs_ai", "training", "ai_tournament"]
const MODE_NAMES := ["2 JUGADORES", "CONTRA LA CPU", "CPU VS CPU", "ENTRENAMIENTO", "TORNEO IA"]
const CYCLE_ITEMS := ["mode", "stage", "rounds", "time", "fighter1", "rival"]
const DIRECTIONS := ["left", "right", "up", "down"]
const STRIP := 5                      # retratos visibles en la tira de cada jugador

var idx := {1: 0, 2: 0}
var skin_i := {1: 0, 2: 0}            # índice de la skin elegida por jugador
var phase_sel := {1: "base", 2: "base"} # fase inicial elegida por jugador
var ready_flag := {1: false, 2: false}
var cpu := false
var views := {}
var color_sel := {1: "", 2: ""}       # color personalizado "#rrggbb" ("" = el de la skin)
var cursor := {1: -1, 2: -1}          # fila del menú central por jugador (-1 = en su panel)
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
	Controls.clear_menu_suppression()
	theme = Game.ui_theme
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

	add_child(UI.make_bg(Color("#080d19")))
	var margin := UI.make_screen_margin(14)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	margin.add_child(page)

	page.add_child(UI.make_label("FIGHT CLASH", 36, UI.C_RED, HORIZONTAL_ALIGNMENT_CENTER))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	page.add_child(row)
	row.add_child(_build_player(1))
	items_box = VBoxContainer.new()
	items_box.custom_minimum_size.x = 300
	items_box.alignment = BoxContainer.ALIGNMENT_CENTER
	items_box.add_theme_constant_override("separation", 4)
	row.add_child(items_box)
	row.add_child(_build_player(2))

	toast_lbl = UI.make_label("", 16, Color("#a7b4d4"), HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.clip_text = true
	page.add_child(toast_lbl)
	page.add_child(UI.make_label("↑ ↓ elegir  ·  ← → cambiar  ·  A aceptar  ·  B volver / menú", 16, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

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
		if item.id == "mods":
			item.button.text = _item_text("mods")
	if not RepoUpdates.available.is_empty() and not RepoUpdates.notified:
		RepoUpdates.notified = true
		_toast("¡Hay %d novedades! Entra en PERSONAJES .CHA para revisar." % RepoUpdates.available.size(), UI.C_YELLOW, 600)


func _engine_changed() -> void:
	if not is_inside_tree() or not is_instance_valid(toast_lbl):
		return
	for item in items:
		if item.id == "engine_updates":
			item.button.text = _item_text("engine_updates")
	if EngineUpdates.state == "available" and not EngineUpdates.notified:
		EngineUpdates.notified = true
		_toast("¡Nueva actualización del motor! Abre ACTUALIZAR MOTOR.", UI.C_YELLOW, 600)


func _exit_tree() -> void:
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
	Controls.rebuild()
	ready_flag[1] = false
	ready_flag[2] = cpu
	row = {1: 0, 2: 0}
	mixer = {1: {}, 2: {}}
	start_t = -1


# ================================================================ construcción

func _build_player(p: int) -> Control:
	var accent: Color = Color.WHITE if p == 1 else UI.C_YELLOW
	var panel := UI.card(accent)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var head := UI.make_label("", 28, accent, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(head)
	var pad := UI.make_label("", 14, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	pad.clip_text = true
	box.add_child(pad)

	var stage := HBoxContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_theme_constant_override("separation", 6)
	box.add_child(stage)
	stage.add_child(_arrow("◀", func(): _move(p, -1)))
	var frame := AspectRatioContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.add_child(frame)
	var portrait := PortraitView.new()
	portrait.custom_minimum_size = Vector2(100, 100)
	frame.add_child(portrait)
	stage.add_child(_arrow("▶", func(): _move(p, 1)))

	var name_l := _value_button(func(): _tap_row(p, 0))
	name_l.add_theme_font_size_override("font_size", 26)
	box.add_child(name_l)
	var meta := UI.make_label("", 14, Color("#a9b6d5"), HORIZONTAL_ALIGNMENT_CENTER)
	meta.clip_text = true
	box.add_child(meta)

	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 6)
	box.add_child(strip)
	var minis: Array = []
	for i in range(STRIP):
		var m := PortraitView.new()
		m.custom_minimum_size = Vector2(52, 52)
		strip.add_child(m)
		minis.append(m)

	var skin_b := _value_button(func(): _tap_row(p, 1))
	var skin_cycle := _cycle_row(skin_b, _tap_delta.bind(p, 1, -1), _tap_delta.bind(p, 1, 1))
	box.add_child(skin_cycle.row)
	var color_b := _value_button(func(): _tap_row(p, 2))
	var color_cycle := _cycle_row(color_b, _tap_delta.bind(p, 2, -1), _tap_delta.bind(p, 2, 1))
	box.add_child(color_cycle.row)
	var phase_b := _value_button(func(): _tap_row(p, 3))
	var phase_cycle := _cycle_row(phase_b, _tap_delta.bind(p, 3, -1), _tap_delta.bind(p, 3, 1))
	box.add_child(phase_cycle.row)
	var ready_b := _value_button(func(): _tap_row(p, 4))
	ready_b.custom_minimum_size.y = 50
	box.add_child(ready_b)

	views[p] = {"portrait": portrait, "name": name_l, "meta": meta, "head": head, "pad": pad, "minis": minis,
		"skin": skin_b, "color": color_b, "phase": phase_b, "ready_btn": ready_b, "cycles": [skin_cycle, color_cycle, phase_cycle]}
	return panel


func _arrow(text: String, cb: Callable) -> Button:
	var b := UI.make_small_button(text, cb, Vector2(40, 90), 20)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## Separate real arrow buttons: previously both drawn arrows were part
## of the same "next" button. Preserve the central button for A/Enter.
func _cycle_row(value: Button, previous: Callable, following: Callable, height: int = 36) -> Dictionary:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	var prev := UI.make_small_button("◀", previous, Vector2(34, height), 16)
	var next := UI.make_small_button("▶", following, Vector2(34, height), 16)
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
		return ["fight", "mode", "exclusions", "settings", "controls", "mods", "engine_updates", "help", "exit"]
	var out := ["fight", "mode", "stage", "rounds", "time"]
	if Game.mode == "ai_vs_ai":
		out.append("fighter1")
	if cpu:
		out.append("rival")
	out.append_array(["settings", "controls", "mods", "engine_updates"])
	if not cpu:
		out.append("swap")
	out.append_array(["help", "exit"])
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
		if id == "fight":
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
	stage_preview.custom_minimum_size = Vector2(240, 135)
	stage_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	items_box.add_child(stage_preview)


# ================================================================ refresco

func _ids() -> Array:
	return CharDB.ids()


func _skins_of(p: int) -> Array:
	return CharDB.get_character(_ids()[idx[p]]).skins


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
		"mode": return "%s" % MODE_NAMES[maxi(0, MODES.find(Game.mode))]
		"stage": return "MAPA: %s" % _stage_name()
		"rounds": return "%s" % ("UNA RONDA" if Game.rounds_to_win <= 1 else "MEJOR DE %d" % (Game.rounds_to_win * 2 - 1))
		"time": return "%s" % ("SIN TIEMPO" if Game.unlimited_time else "99 SEGUNDOS")
		"fighter1": return "CPU 1: %s" % CharDB.get_character(_ids()[idx[1]]).name
		"rival": return "RIVAL: %s" % CharDB.get_character(_ids()[idx[2]]).name
		"settings": return "AJUSTES Y ENTRENAMIENTO IA"
		"controls": return "CONTROLES"
		"engine_updates": return "ACTUALIZAR MOTOR · NUEVO" if EngineUpdates.state == "available" or EngineUpdates.state == "ready" else "ACTUALIZAR MOTOR"
		"mods": return "PERSONAJES .CHA · %d NUEVOS" % RepoUpdates.available.size() if not RepoUpdates.available.is_empty() else "PERSONAJES .CHA"
		"swap": return "CAMBIAR J1 / J2"
		"help": return "CÓMO JUGAR"
		"exit": return "SALIR"
	return id


func _refresh() -> void:
	if views.is_empty():
		return
	var ids := _ids()
	for p in [1, 2]:
		idx[p] = clampi(idx[p], 0, ids.size() - 1)
		var ch = CharDB.get_character(ids[idx[p]])
		var v: Dictionary = views[p]
		skin_i[p] = clampi(skin_i[p], 0, ch.skins.size() - 1)
		var skin: Dictionary = ch.skins[skin_i[p]]
		phase_sel[p] = _valid_phase(ch, str(phase_sel[p]))
		var phase_options := _phase_ids(ch)
		var is_cpu: bool = Game.mode in ["ai_vs_ai", "ai_tournament"] or (p == 2 and cpu)
		var phase_id: String = "base" if Game.mode == "ai_tournament" else str(phase_sel[p])
		var preview_skin: String = CharDB.phase_skin_id(ch, phase_id, skin.id)
		v.portrait.set_character(ch, preview_skin, str(color_sel[p]))
		if Game.mode == "ai_tournament":
			v.name.text = "SELECCIÓN ALEATORIA"
			v.meta.text = "%d PERSONAJES HABILITADOS · 1 RONDA" % AITraining.tournament_eligible(ids).size()
		else:
			v.name.text = "%s" % ch.name
			v.meta.text = "%d / %d  ·  VIDA %d  ·  %s" % [idx[p] + 1, ids.size(), int(ch.get("phases", {}).get(phase_id, {}).get("health", ch.health)), "INTEGRADO" if ch.source == "builtin" else ("INCLUIDO" if ch.source == "bundled" else "MOD")]
		if Game.mode in ["ai_vs_ai", "ai_tournament"]:
			v.head.text = "CPU %d" % p
		else:
			v.head.text = "CPU" if is_cpu else "JUGADOR %d" % p
		if is_cpu:
			v.pad.text = "Rival aleatorio en cada ronda" if Game.mode == "ai_tournament" else ("RIVAL en menú · L1/R1 fase" if p == 2 else "Se elige en el menú central")
		elif cursor[p] >= 0:
			v.pad.text = "En el menú central · B para volver"
		elif _has_pad(p):
			v.pad.text = Input.get_joy_name(Controls.device_for(p))
		else:
			v.pad.text = "Pulsa un botón de tu mando"
		for i in range(STRIP):
			var j := posmod(idx[p] + i - STRIP / 2, ids.size())
			var mini_view: PortraitView = v.minis[i]
			mini_view.set_character(CharDB.get_character(ids[j]), "", "")
			mini_view.modulate = Color.WHITE if i == STRIP / 2 else Color(1, 1, 1, 0.35)
		v.skin.text = "%s" % skin.name if phase_id == "base" else "SKIN BASE: %s" % skin.name
		v.skin.disabled = ch.skins.size() <= 1
		var ci := maxi(0, SWATCHES.find(str(color_sel[p])))
		var custom: bool = SWATCHES.find(str(color_sel[p])) < 0
		var color_name: String = "A TU GUSTO " + str(color_sel[p]).to_upper() if custom else COLOR_NAMES[ci]
		v.color.text = "COLOR: %s" % color_name if ch.customizable_color else "COLOR FIJO"
		v.color.disabled = not ch.customizable_color
		v.phase.text = "FASE INICIAL: %s" % _phase_label(ch, phase_id) if Game.mode != "ai_tournament" else "FASE INICIAL: BASE (TORNEO)"
		v.phase.disabled = Game.mode == "ai_tournament" or phase_options.size() <= 1
		v.ready_btn.text = "AUTOMÁTICO" if is_cpu else ("✔ LISTO" if ready_flag[p] else "A  ·  ¡LISTO!")
		v.ready_btn.disabled = is_cpu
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
		for i in range(v.cycles.size()):
			var blocked: bool = _locked(p) or (p == 2 and cpu and i != 2) or [v.skin.disabled, v.color.disabled, v.phase.disabled][i]
			if mixing and i in [0, 1]:
				blocked = false
			v.cycles[i].prev.disabled = blocked
			v.cycles[i].next.disabled = blocked
		var buttons: Array = [v.name, v.skin, v.color, v.phase, v.ready_btn]
		var marked: int = ([1, 2, 4][mixer[p].row] if mixing else row[p])
		for i in range(buttons.size()):
			var b: Button = buttons[i]
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				b.remove_theme_stylebox_override(st)
			if i == marked and not is_cpu and cursor[p] < 0:
				var sb: StyleBoxFlat = Game.ui_theme.get_stylebox("normal", b.theme_type_variation if b.theme_type_variation != &"" else &"Button").duplicate()
				sb.content_margin_top = 2
				sb.content_margin_bottom = 2
				sb.set_border_width_all(4)
				sb.border_color = Color.WHITE if p == 1 else UI.C_YELLOW
				sb.bg_color = sb.bg_color.lightened(0.14)
				for st in ["normal", "hover", "pressed", "focus"]:
					b.add_theme_stylebox_override(st, sb)
	for i in range(items.size()):
		var b: Button = items[i].button
		b.text = _item_text(items[i].id)
		b.disabled = items[i].id == "fight" and Game.mode == "ai_tournament" and AITraining.tournament_eligible(ids).size() < 2
		_style_item(b, items[i].id, cursor[1] == i, cursor[2] == i)
	if stage_preview != null:
		# An empty preview denotes only the actual Aleatorio selection.
		stage_preview.show_stage({} if Game.stage_id == "random" else StageDB.get_stage(Game.stage_id))

	if toast_t <= 0:
		var missing := _pads_missing()
		toast_lbl.text = "Conecta %d mando(s) por Bluetooth" % missing if missing > 0 else "Cada jugador con su mando"
		toast_lbl.add_theme_color_override("font_color", Color("#a7b4d4"))


func _style_item(b: Button, id: String, by1: bool, by2: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#d9283a") if id == "fight" else UI.C_BTN
	sb.set_corner_radius_all(12)
	if by1 or by2:
		sb.set_border_width_all(4)
		sb.border_color = Color.WHITE if by1 else UI.C_YELLOW
		sb.bg_color = sb.bg_color.lightened(0.16)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)


func _has_pad(p: int) -> bool:
	return Input.get_connected_joypads().has(Controls.device_for(p))


# ================================================================ acciones

func _locked(p: int) -> bool:
	return ready_flag[p] and not (p == 2 and cpu)


func _move(p: int, d: int) -> void:
	mixer[p] = {}
	if _locked(p):
		return
	idx[p] = posmod(idx[p] + d, _ids().size())
	skin_i[p] = 0
	phase_sel[p] = "base"
	_refresh()


func _next_skin(p: int, d: int) -> void:
	if _locked(p):
		return
	var n := _skins_of(p).size()
	if n <= 1:
		return
	skin_i[p] = posmod(skin_i[p] + d, n)
	_refresh()


func _next_color(p: int, d: int) -> void:
	if _locked(p) or not CharDB.get_character(_ids()[idx[p]]).customizable_color:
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
	if _locked(p) or Game.mode == "ai_tournament":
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
	if p == 2 and cpu:
		return
	ready_flag[p] = not ready_flag[p]
	start_t = -1
	_refresh()


# ---------------------------------------------------------------- tarjeta del jugador

func _row_enabled(p: int, i: int) -> bool:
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
			if ready_flag[p]:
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
	if (p == 2 and cpu and i != 3) or _locked(p):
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
	if p == 2 and cpu and i != 3:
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
		"up": _step_row(p, -1)
		"down": _step_row(p, 1)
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
			if ready_flag[p]:
				_toggle_ready(p)
			elif row[p] > 0:
				row[p] = 0
				_refresh()
			else:
				cursor[p] = 0
				_refresh()


## Cambia el valor de una fila del menú central (← →).
func _change_item(id: String, d: int) -> void:
	match id:
		"mode":
			Game.mode = MODES[posmod(maxi(0, MODES.find(Game.mode)) + d, MODES.size())]
			_apply_mode()
			_build_menu()
			for p in [1, 2]:
				if cursor[p] >= 0:
					cursor[p] = _menu_ids().find("mode")
		"stage":
			var list := _stage_options()
			var current := list.find(Game.stage_id)
			if current < 0:
				current = maxi(0, list.find(StageDB.DEFAULT_ID))
			Game.stage_id = str(list[posmod(current + d, list.size())])
		"rounds":
			Game.rounds_to_win = posmod(Game.rounds_to_win - 1 + d, 4) + 1
		"time":
			Game.unlimited_time = not Game.unlimited_time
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
		"settings":
			_store_selection()
			Game.goto("settings")
		"controls":
			_open_controls()
		"mods":
			_store_selection()
			Game.goto("mods")
		"engine_updates":
			_store_selection()
			Game.goto("engine_updates")
		"swap":
			Controls.swap_pads()
			cursor = {1: cursor[2], 2: cursor[1]}
			_refresh()
		"help":
			_show_help()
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
	bg.color = Color("#0a1020")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	exclusions_box = bg
	add_child(bg)
	var margin := UI.make_screen_margin(26)
	bg.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)
	var title := UI.make_label("TORNEO IA · EXCLUIR PERSONAJES", 32, UI.C_RED, HORIZONTAL_ALIGNMENT_CENTER)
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
	if help_box != null:
		return
	start_t = -1
	help_box = ColorRect.new()
	help_box.color = Color(0.02, 0.03, 0.06, 0.97)
	help_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := UI.make_label("CÓMO JUGAR\n\n1. Empareja los mandos en Ajustes de Android > Bluetooth.\n2. Pulsa un botón en cada mando: el primero es J1 y el segundo J2.\n3. ↑ ↓ elige la fila, ← → la cambia y A te pone listo. B vuelve o abre el menú. El combate empieza cuando ambos están listos.\n\nEN COMBATE\nStick o cruceta: moverse  ·  Dos toques: ↑ salta, ← → dash, ↓ (mantener) escudo\nA: saltar (doble salto)  ·  X / Y / B: ataques  ·  R1/R2: ulti  ·  L1/L2: escudo\nStick derecho: apuntar  ·  L3: dash  ·  Start: pausa\n\nPulsa B para volver", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	help_box.add_child(l)
	help_box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close_help())
	add_child(help_box)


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
	if not mixer[p].is_empty():
		_mixer_command(p, cmd)
		return
	if cmd == "menu":
		cursor[p] = 0
		_refresh()
		return
	if p == 2 and cpu:
		return
	_card_command(p, cmd)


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
			JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START: cmd = "menu"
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


func _store_selection() -> void:
	var ids := _ids()
	Game.p1_id = ids[idx[1]]
	Game.p2_id = ids[idx[2]]
	Game.p1_skin = _skins_of(1)[skin_i[1]].id
	Game.p2_skin = _skins_of(2)[skin_i[2]].id
	Game.p1_color = str(color_sel[1])
	Game.p2_color = str(color_sel[2])
	Game.p1_phase = _valid_phase(CharDB.get_character(Game.p1_id), str(phase_sel[1]))
	Game.p2_phase = _valid_phase(CharDB.get_character(Game.p2_id), str(phase_sel[2]))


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
	if CharDB.get_character(ids[idx[1]]) == null or CharDB.get_character(ids[idx[2]]) == null:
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
		_store_selection()
	Game.goto("fight")


func _toast(text: String, col: Color, frames: int = 240) -> void:
	toast_lbl.text = text
	toast_lbl.add_theme_color_override("font_color", col)
	toast_t = frames

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_held.clear()
		_direction_sources.clear()
		_axis.clear()
