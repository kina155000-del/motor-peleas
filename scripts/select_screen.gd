extends Control
## Selección de personajes: dos zonas independientes (J1 / J2 o NPC).

var idx := {1: 0, 2: 0}
var skin_i := {1: 0, 2: 0}      # índice de la skin elegida por jugador
var ready_flag := {1: false, 2: false}
var cpu := false
var views := {}
var toast_lbl: Label
var toast_t := 0
var start_t := -1
var pending_player := 1
var hint_lbl: Label


func _ready() -> void:
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cpu = Game.mode == "npc"
	Controls.two_players = not cpu
	Controls.rebuild()

	var ids := CharDB.ids()
	idx[1] = maxi(0, ids.find(Game.p1_id))
	idx[2] = maxi(0, ids.find(Game.p2_id))
	if cpu:
		idx[2] = randi() % ids.size()
		ready_flag[2] = true
	# Conserva la skin si se vuelve desde Controles
	for p in [1, 2]:
		var c = CharDB.get_character(ids[idx[p]])
		skin_i[p] = CharDB.skin_index(c, Game.p1_skin if p == 1 else Game.p2_skin)
	if cpu:
		_random_skin(2)

	add_child(UI.make_bg(Color("#0b0e17")))
	var margin := UI.make_screen_margin(12)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	# Los paneles van en un área desplazable: si no caben en pantallas bajas, "Volver" sigue visible.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	scroll.add_child(row)
	row.add_child(_build_panel(1))
	row.add_child(_build_panel(2))

	hint_lbl = UI.make_label("", 18, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER)
	outer.add_child(hint_lbl)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(bar)
	bar.add_child(UI.back_button(func(): go_back(), "◄ Volver al menú", Vector2(300, 56)))

	toast_lbl = UI.make_label("", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast_lbl.position.y -= 70
	toast_lbl.custom_minimum_size = Vector2(900, 0)
	toast_lbl.position.x -= 450
	add_child(toast_lbl)
	_refresh()


func _build_panel(p: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	mc.add_child(vb)

	var title := "JUGADOR %d" % p
	if p == 2 and cpu:
		title = "NPC (rival)"
	var tcol := Color("#46d17a") if p == 1 else Color("#ff7a59")
	vb.add_child(UI.make_label(title, 26, tcol, HORIZONTAL_ALIGNMENT_CENTER))

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)
	var bl := UI.make_button("◄", func(): _move(p, -1), Vector2(64, 100))
	bl.focus_mode = Control.FOCUS_NONE
	hb.add_child(bl)
	var pv := PortraitView.new()
	pv.custom_minimum_size = Vector2(150, 150)
	hb.add_child(pv)
	var br := UI.make_button("►", func(): _move(p, 1), Vector2(64, 100))
	br.focus_mode = Control.FOCUS_NONE
	hb.add_child(br)

	var skin_row := HBoxContainer.new()
	skin_row.alignment = BoxContainer.ALIGNMENT_CENTER
	skin_row.add_theme_constant_override("separation", 10)
	vb.add_child(skin_row)
	var skin_prev := UI.make_small_button("◄", func(): _next_skin(p, -1), Vector2(48, 32))
	skin_prev.focus_mode = Control.FOCUS_NONE
	skin_row.add_child(skin_prev)
	var skin_l := UI.make_label("", 18, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	skin_l.custom_minimum_size = Vector2(260, 0)
	skin_row.add_child(skin_l)
	var skin_next := UI.make_small_button("►", func(): _next_skin(p, 1), Vector2(48, 32))
	skin_next.focus_mode = Control.FOCUS_NONE
	skin_row.add_child(skin_next)

	var name_l := UI.make_label("", 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(name_l)
	var meta_l := UI.make_label("", 15, Color("#8a93b8"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(meta_l)
	var desc_l := UI.make_label("", 16, Color("#c9d0ea"), HORIZONTAL_ALIGNMENT_CENTER)
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.custom_minimum_size = Vector2(380, 0)
	vb.add_child(desc_l)
	var slots_l := UI.make_label("", 15, Color("#aab3d6"))
	vb.add_child(slots_l)

	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(filler)

	var status_l := UI.make_label("", 26, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(status_l)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)
	var ready_btn: Button = null
	if p == 2 and cpu:
		var cb := UI.make_button("Cambiar rival", func(): _move(2, 1), Vector2(200, 60))
		cb.focus_mode = Control.FOCUS_NONE
		btns.add_child(cb)
	else:
		var load_b := UI.make_button("Cargar .CHA", func(): _pick_file(p), Vector2(190, 60))
		load_b.focus_mode = Control.FOCUS_NONE
		btns.add_child(load_b)
		var ctl_b := UI.make_button("Controles", func(): _open_controls(), Vector2(170, 60))
		ctl_b.focus_mode = Control.FOCUS_NONE
		btns.add_child(ctl_b)
		ready_btn = UI.primary(UI.make_button("LISTO", func(): _toggle_ready(p), Vector2(150, 60)))
		ready_btn.focus_mode = Control.FOCUS_NONE
		btns.add_child(ready_btn)

	views[p] = {"portrait": pv, "skin": skin_l, "skin_row": skin_row, "name": name_l, "meta": meta_l, "desc": desc_l, "slots": slots_l, "status": status_l, "ready_btn": ready_btn}
	return panel


# ================================================================ lógica

func _ids() -> Array:
	return CharDB.ids()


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
		v.portrait.set_character(ch, skin.id)
		v.name.text = ch.name
		v.skin_row.visible = ch.skins.size() > 1
		v.skin.text = "Skin: %s  (%d/%d)" % [skin.name, skin_i[p] + 1, ch.skins.size()]
		var extras := ""
		if not ch.sounds.is_empty() or ch.music != "":
			extras = " · ♪"
		v.meta.text = "%s · v%s · %s · HP %d%s" % [ch.author, ch.version, "integrado" if ch.source == "builtin" else "mod", int(ch.health), extras]
		v.desc.text = ch.description
		var lines := []
		for s in CharDB.SLOTS:
			var a: Dictionary = ch.slots[s]
			var extra := ""
			if a.cost > 0:
				extra = "  (energía %d)" % int(a.cost)
			lines.append("%s: %s%s" % [s, a.name, extra])
		v.slots.text = "\n".join(lines)
		if p == 2 and cpu:
			v.status.text = "Aleatorio"
		elif ready_flag[p]:
			v.status.text = "✔ ¡LISTO!"
		else:
			v.status.text = "Eligiendo…"
		if v.ready_btn != null:
			v.ready_btn.text = "CANCELAR" if ready_flag[p] else "LISTO"
	var k1 := "%s / %s" % [Controls.key_name(Controls.bindings[1].a1.key), Controls.joy_label(Controls.bindings[1].a1.joy, Controls.device_for(1))]
	if Controls.touch_enabled():
		hint_lbl.text = "Toca ◄ ► para elegir personaje · LISTO para confirmar"
		return
	hint_lbl.text = "◄ ► elegir (izq/der) · ataque_1 (%s) = LISTO · ataque_2 = cancelar/volver · ataque_3 = cargar .CHA · ulti = controles · escudo = cambiar skin%s" % [k1, " · saltar = cambiar rival" if cpu else ""]


func _process(_delta: float) -> void:
	if toast_t > 0:
		toast_t -= 1
		if toast_t == 0:
			toast_lbl.text = ""
	for p in [1, 2]:
		if p == 2 and cpu:
			continue
		if Controls.just(p, "left"):
			_move(p, -1)
		if Controls.just(p, "right"):
			_move(p, 1)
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
