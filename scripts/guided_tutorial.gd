extends Control
## Scripted instructor for an actual FightScreen. No simulated damage or
## decorative-only hits: all success criteria come from physical fighter
## state, HP/guard deltas, combat events, and the real clash burst objects.
const Bindings = preload("res://scripts/tutorial_bindings.gd")
const ATLAS = preload("res://assets/ui/tutorial/icons.png")
const STEPS := [
	{"title":"01 · Movimiento","text":"Camina hacia el instructor. Recorre al menos 90 píxeles sin saltar.","actions":["left","right"],"type":"move"},
	{"title":"02 · Salto","text":"Pulsa salto y despega del suelo. Puedes saltar de nuevo en el aire si el personaje lo permite.","actions":["jump"],"type":"jump"},
	{"title":"03 · Impulso / dash","text":"Pulsa dash o toca dos veces rápidamente una dirección horizontal. Desplázate con el impulso real.","actions":["dash","left","right"],"type":"dash"},
	{"title":"04 · Volar","text":"Este maniquí puede volar. Pulsa salto tres veces rápidamente (en 0,75 s) para despegar. Solo los personajes compatibles tienen vuelo.","actions":["jump"],"type":"fly"},
	{"title":"05 · Aterrizar","text":"Empiezas en vuelo. Pulsa abajo tres veces rápidamente para salir del vuelo y volver al suelo.","actions":["down"],"type":"land"},
	{"title":"06 · Ataque 1","text":"Estás a alcance del instructor. Pulsa ataque 1 para acertar un golpe real; el maniquí alterna puñetazo y patada.","actions":["a1"],"type":"melee"},
	{"title":"07 · Ataque 2 · esfera","text":"Lanza una esfera de energía hacia el instructor. Confirma el impacto a distancia.","actions":["a2"],"type":"projectile"},
	{"title":"08 · Ataque 3 · rayo","text":"Mantén ataque 3 para emitir el rayo continuo. Suelta para detenerlo; consume energía mientras está activo.","actions":["a3"],"type":"beam"},
	{"title":"09 · Super / Ulti","text":"La barra está llena para practicar. Pulsa ulti y acierta la gran esfera de energía.","actions":["ulti"],"type":"ulti"},
	{"title":"10 · Escudo","text":"El instructor te atacará. Mira hacia él y mantén escudo antes del impacto; bloquear consume la barra de defensa.","actions":["shield"],"type":"guard"},
	{"title":"11 · Choque de esferas","text":"Dispara ataque 2. El instructor disparará al mismo tiempo: cuando las dos esferas se intercepten, estallarán. El más cercano al choque recibe más daño.","actions":["a2"],"type":"balls"},
	{"title":"12 · Bloquea la explosión","text":"Repite el choque de esferas, pero tras disparar mantén escudo. La explosión real te dañará menos (o podrás hacer parry si sincronizas la guardia).","actions":["a2","shield"],"type":"balls_guard"},
	{"title":"13 · Choque de rayos · 5 segundos","text":"Mantén ataque 3, sin cambiar de dirección, hasta que los dos rayos choquen durante cinco segundos continuos. La esfera crece y estalla: a igual distancia, 500 de daño a cada uno.","actions":["a3"],"type":"rays"},
	{"title":"14 · Escudo en el choque de rayos","text":"Mantén ataque 3. Sin soltar el rayo, mantén también escudo antes de que termine la cuenta. La guardia entra al explotar y reduce el daño; más cerca del centro, mayor daño bruto.","actions":["a3","shield"],"type":"rays_guard"},
	{"title":"15 · Avenida Destructible · lanza un auto","text":"En la Avenida Destructible, acércate a un auto, mira hacia él, MANTÉN escudo y pulsa ataque 1. El carro saldrá volando y golpeará al instructor.","actions":["shield","a1"],"type":"car"}
]
var fight
var index := 0
var state := "intro" # intro / active / feedback / result / finished
var attempt_ticks := 0
var feedback_ticks := 0
var demo_mode := false
var cast_seen := false
var block_seen := false
var start_pos := Vector2.ZERO
var hp_before := Vector2.ZERO
var guard_before := 0.0
var unguarded_balls := -1.0
var unguarded_rays := -1.0
var result_ok := false
var result_text := ""
var completed: Array[int] = []
var skipped: Array[int] = []
var evidence: Array[Dictionary] = []
var atlas_map: Dictionary = {}
var panel: PanelContainer
var title_label: Label
var text_label: Label
var count_label: Label
var progress_label: Label
var icons: HBoxContainer
var intro_line: HBoxContainer
var qte_panel: PanelContainer
var qte_col: VBoxContainer
var qte_title: Label
var qte_status: Label
var qte_bar: ProgressBar
var qte_pulse := 0.0
var button_row: HBoxContainer
var primary: Button
var secondary: Button
var skip_btn: Button
var exit_btn: Button
var loading := false
var style := "keyboard"
var _style_manual := false
var style_btn: Button
var car: Dictionary = {}
var car_launched := false
var _last_joy := -1
var _demo_visual_input: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	style = Bindings.default_style()
	if style == "tv":
		style = "xbox"
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/tutorial/icons.json"))
	if d is Dictionary:
		atlas_map = d
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left=90; panel.offset_right=-90
	panel.offset_top=158; panel.offset_bottom=158
	panel.add_theme_stylebox_override("panel",UI._box(Color("#111726ed"),Color("#ecbd54"),12,2,true))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",5)
	panel.add_child(col)
	var header := HBoxContainer.new()
	col.add_child(header)
	title_label = UI.make_label("",26,UI.C_YELLOW)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	count_label = UI.make_label("",18,UI.C_MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(count_label)
	text_label = UI.make_label("",19,Color.WHITE)
	text_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	col.add_child(text_label)
	intro_line = HBoxContainer.new()
	var line := intro_line
	line.add_theme_constant_override("separation",14)
	col.add_child(line)
	icons = HBoxContainer.new()
	icons.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icons.add_theme_constant_override("separation",10)
	line.add_child(icons)
	progress_label = UI.make_label("",19,Color("#91e7f8"))
	progress_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	progress_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.add_child(progress_label)
	button_row=HBoxContainer.new()
	button_row.add_theme_constant_override("separation",8)
	col.add_child(button_row)
	primary=UI.primary(UI.make_small_button("Empezar",_primary_pressed,Vector2(164,43),18))
	secondary=UI.make_small_button("Ver demostración",_secondary_pressed,Vector2(205,43),18)
	skip_btn=UI.make_small_button("Omitir paso",skip_step,Vector2(155,43),18)
	style_btn=UI.make_small_button("",_cycle_style,Vector2(185,43),16)
	exit_btn=UI.back_button(_exit, "Salir",Vector2(120,43))
	for button in [primary,secondary,skip_btn,style_btn,exit_btn]:
		button_row.add_child(button)
	# The practice prompt occupies only the centre of the screen, above the
	# fighters and real energy collisions. It never takes combat focus/input.
	qte_panel=PanelContainer.new()
	qte_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	qte_panel.offset_left=-330; qte_panel.offset_right=330
	qte_panel.offset_top=-164; qte_panel.offset_bottom=-58
	qte_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	qte_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	add_child(qte_panel)
	qte_col=VBoxContainer.new()
	qte_col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	qte_col.add_theme_constant_override("separation",7)
	qte_panel.add_child(qte_col)
	qte_title=UI.make_label("",28,UI.C_YELLOW,HORIZONTAL_ALIGNMENT_CENTER)
	qte_col.add_child(qte_title)
	qte_status=UI.make_label("",19,Color("#e4eefb"),HORIZONTAL_ALIGNMENT_CENTER)
	qte_col.add_child(qte_status)
	for label in [qte_title,qte_status]:
		label.add_theme_color_override("font_shadow_color",Color("#101424"))
		label.add_theme_constant_override("shadow_offset_x",2)
		label.add_theme_constant_override("shadow_offset_y",2)
		label.add_theme_constant_override("outline_size",5)
		label.add_theme_color_override("font_outline_color",Color("#101424"))
	qte_bar=ProgressBar.new()
	qte_bar.custom_minimum_size=Vector2(276,8)
	qte_bar.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	qte_bar.show_percentage=false
	qte_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	qte_bar.max_value=1
	qte_bar.add_theme_stylebox_override("background",UI._box(Color("#222a3b"),Color("#69748a"),4,1))
	qte_bar.add_theme_stylebox_override("fill",UI._box(Color("#e4ba56"),Color("#ffe8a4"),4,1))
	qte_col.add_child(qte_bar)
	qte_panel.hide()
	_show_intro()

func _step() -> Dictionary:
	return STEPS[index]

func _cycle_style() -> void:
	_style_manual=true
	var styles := ["keyboard","xbox","ps"]
	style=styles[posmod(styles.find(style)+1,styles.size())]
	_refresh()

func _reset_attempt() -> void:
	var kind: String=_step().type
	var map_id := "avenida_destructible" if kind=="car" else "arena"
	if str(fight.stage.id)!=map_id:
		fight.stage=StageDB.resolve(map_id,fight.match_seed).duplicate(true)
		fight.stage_theme=str(fight.stage.preset)
		fight.stage_gravity=float(fight.stage.gravity)
		fight.stage_friction=float(fight.stage.friction)
		Game.STAGE_LEFT=float(fight.stage.left)
		Game.STAGE_RIGHT=float(fight.stage.right)
		Game.stage_id=map_id
	if kind=="car":
		# The actual Avenue collision system with one deterministic real car,
		# not a drawn demonstration or a fake damage hit.
		fight.stage.random_props=false
		fight.stage.props=[]
	fight._start_round()
	fight.phase="fight"
	fight.phase_t=0
	fight._presentation_pending=false
	fight.msg=""; fight.msg_t=0
	fight.stage_events.enabled.clear()
	fight.stage_events.medkit_next=0
	fight.stage_events.banner=""
	fight.f1.training_dummy=false
	fight.f2.training_dummy=false
	var x1:=340.0
	var x2:=940.0
	if kind in ["melee","guard"]:
		x1=535.0;x2=625.0
	elif kind in ["move","jump","dash","fly","land"]:
		x1=410.0;x2=890.0
	elif kind=="car":
		x1=500.0-(float(StageProps.KINDS.car.w)+fight.f1.data.w)*0.5-4.0
		x2=760.0
	fight.f1.reset_round(Vector2(x1,fight.stage_spawn_y(x1)),1)
	fight.f2.reset_round(Vector2(x2,fight.stage_spawn_y(x2)),-1)
	for actor in [fight.f1,fight.f2]:
		actor.energy=actor.energy_max
		actor.round_protection=0
		actor.sync_node()
	if kind=="land":
		fight.f1.flying=true
		fight.f1.state=Fighter.S.AIR
		fight.f1.pos.y-=120
		fight.f1.sync_node()
	car={}
	car_launched=false
	if kind=="car":
		fight.entities.clear()
		car=StageProps._add(fight,"car",Vector2(500.0,Game.GROUND_Y),Color("#e34938"))
	fight.queue_redraw()
	start_pos=fight.f1.pos
	hp_before=Vector2(fight.f1.health,fight.f2.health)
	guard_before=fight.f1.guard_meter
	attempt_ticks=0
	qte_pulse=0.0
	cast_seen=false
	block_seen=false
	result_text=""
	result_ok=false
	feedback_ticks=0
	Controls.rearm_after_menu()

func _cinematic() -> void:
	fight.cancel_cinematic()
	fight.start_cinematic(110,"AVENIDA DESTRUCTIBLE" if _step().type=="car" else "",fight.f1,{"legacy":false,"letterbox":true,"camera":[
		{"at":0,"target":"both","zoom":1.0},
		{"at":38,"target":"both","zoom":1.20,"ease":"smooth"},
		{"at":80,"target":"both","zoom":1.14,"ease":"smooth"},
		{"at":109,"target":"stage","zoom":1.0,"ease":"smooth"}]})

func _show_intro() -> void:
	state="intro"
	demo_mode=false
	_reset_attempt()
	_cinematic()
	_refresh()
	restore_focus()

func _begin(demo: bool) -> void:
	if state!="intro":
		return
	state="active"
	demo_mode=demo
	fight.cancel_cinematic()
	Controls.rearm_after_menu()
	var focus := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and is_ancestor_of(focus):
		focus.release_focus()
	_refresh()

func _primary_pressed() -> void:
	match state:
		"intro": _begin(false)
		"result":
			if result_ok and not demo_mode:
				if not completed.has(index):
					completed.append(index)
				_advance()
			else:
				_show_intro()
		"finished": _exit()

func _secondary_pressed() -> void:
	if state=="intro":
		_begin(true)
	elif state=="result":
		_show_intro()

func repeat_step() -> void:
	if state!="finished":
		_show_intro()

func skip_step() -> void:
	if state=="finished":
		_exit()
		return
	if not skipped.has(index) and not completed.has(index):
		skipped.append(index)
	_advance()

func _advance() -> void:
	if index+1>=STEPS.size():
		state="finished"
		fight.cancel_cinematic()
		_refresh()
		restore_focus()
		return
	index+=1
	_show_intro()

func _exit() -> void:
	if loading:
		return
	loading=true
	get_tree().paused=false
	Controls.rearm_after_menu()
	Game.goto("select")

func restore_focus() -> void:
	if state in ["intro","result","finished"]:
		primary.grab_focus()
		UI.wire_focus_navigation(self)

func _glyph(token: Dictionary) -> Control:
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",1)
	var name:=str(token.get("label",""))
	var rect=atlas_map.get(str(token.get("icon","")),[])
	var large:=state in ["active","feedback"]
	var caption:=UI.make_label(name,19 if large else 14,Color.WHITE,HORIZONTAL_ALIGNMENT_CENTER)
	var w:=maxf(76 if large else 46,caption.get_minimum_size().x+8)
	if rect is Array and rect.size()==4:
		var texture:=AtlasTexture.new()
		texture.atlas=ATLAS
		texture.region=Rect2(rect[0],rect[1],rect[2],rect[3])
		texture.filter_clip=true
		var pic:=TextureRect.new()
		pic.texture=texture
		pic.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size=Vector2(maxf(w,float(rect[2])*(3.0 if large else 2.0)),56 if large else 32)
		box.add_child(pic)
	else:
		var chip:=PanelContainer.new()
		chip.add_theme_stylebox_override("panel",StyleBoxEmpty.new() if large else UI._box(Color("#39425a"),Color("#a6b1ce"),6,1))
		chip.custom_minimum_size.y=52 if large else 24
		chip.add_child(UI.make_label(name,24 if large else 15,Color.WHITE,HORIZONTAL_ALIGNMENT_CENTER))
		box.add_child(chip)
	if large:
		caption.add_theme_color_override("font_outline_color",Color("#101424"))
		caption.add_theme_constant_override("outline_size",4)
	caption.custom_minimum_size.x=w
	box.add_child(caption)
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in box.get_children():
		child.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.set_meta("tutorial_token",token)
	return box

func _refresh() -> void:
	title_label.text="TUTORIAL COMPLETADO" if state=="finished" else str(_step().title)
	count_label.text="%02d / %02d" % [index+1,STEPS.size()]
	text_label.text=_step().text
	progress_label.text=""
	var practice:=state in ["active","feedback"]
	panel.visible=not practice
	qte_panel.visible=practice
	if practice and icons.get_parent()!=qte_col:
		icons.reparent(qte_col,false)
		qte_col.move_child(icons,1)
	elif not practice and icons.get_parent()!=intro_line:
		icons.reparent(intro_line,false)
		intro_line.move_child(icons,0)
	icons.visible=state!="feedback"
	icons.alignment=BoxContainer.ALIGNMENT_CENTER if practice else BoxContainer.ALIGNMENT_BEGIN
	for old in icons.get_children():
		icons.remove_child(old);old.queue_free()
	if state!="finished":
		for token in Bindings.action_tokens(1,_step().actions,style):
			icons.add_child(_glyph(token))
	button_row.visible=state in ["intro","result","finished"]
	panel.mouse_filter=Control.MOUSE_FILTER_STOP if button_row.visible else Control.MOUSE_FILTER_IGNORE
	primary.text="Practicar paso" if state=="result" and demo_mode else "Continuar" if state=="result" and result_ok else "Reintentar" if state=="result" else "Volver al menú" if state=="finished" else "Empezar"
	secondary.text="Repetir paso" if state=="result" else "Ver demostración"
	secondary.visible=state!="finished"
	skip_btn.visible=state!="finished"
	style_btn.visible=state=="intro"
	style_btn.text=Bindings.STYLE_NAMES[style]
	exit_btn.visible=state!="finished"
	if state=="active":
		_qte_update({})
	elif state=="result":
		text_label.text=result_text
		progress_label.text="DEMOSTRACIÓN · Ahora inténtalo tú" if demo_mode else "¡OBJETIVO LOGRADO!" if result_ok else "Reintenta el paso o puedes omitirlo."
	elif state=="finished":
		text_label.text="Completaste %d de %d ejercicios (%d omitidos). Puedes repetir el tutorial desde Cómo jugar. Recuperarás tus personajes, modo y escenario anteriores." % [completed.size(),STEPS.size(),skipped.size()]
		progress_label.text="¡LISTO PARA COMBATIR!"
		UI.wire_focus_navigation(self)

func _demo_input(kind: String) -> Dictionary:
	match kind:
		"move": return {"move":1.0}
		"jump": return {"jump":attempt_ticks==1}
		"dash": return {"dash":attempt_ticks==1,"move":1.0}
		"fly": return {"jump":attempt_ticks in [1,8,15]}
		"land": return {"down":attempt_ticks in [1,8,15],"vertical":1.0 if attempt_ticks in [1,8,15] else 0.0}
		"melee": return {"a1":attempt_ticks==1}
		"projectile","balls": return {"a2":attempt_ticks==1}
		"balls_guard": return {"a2":attempt_ticks==1,"shield":attempt_ticks>=12}
		"beam","rays": return {"a3":attempt_ticks==1,"a3_hold":true}
		"rays_guard": return {"a3":attempt_ticks==1,"a3_hold":true,"shield":int(fight.beam_clash.get("ticks",0))>=230}
		"ulti": return {"ulti":attempt_ticks==1}
		"guard": return {"shield":true}
		"car": return {"shield":true,"a1":attempt_ticks==5}
	return {}

func _filter_input(input: Dictionary,kind: String) -> Dictionary:
	var out := {}
	match kind:
		"move": out.move=input.get("move",0.0)
		"jump","fly": out.jump=input.get("jump",false)
		"dash":
			out.dash=input.get("dash",false)
			out.move=input.get("move",0.0)
		"land":
			out.down=input.get("down",false)
			out.vertical=input.get("vertical",0.0)
		"melee": out.a1=input.get("a1",false)
		"projectile","balls":
			out.a2=input.get("a2",false)
		"balls_guard":
			out.a2=input.get("a2",false)
			out.shield=input.get("shield",false)
		"beam","rays","rays_guard":
			out.a3=input.get("a3",false)
			out.a3_hold=input.get("a3_hold",false)
			if kind=="rays_guard":
				out.shield=input.get("shield",false)
		"guard": out.shield=input.get("shield",false)
		"car":
			out.shield=input.get("shield",false)
			out.a1=input.get("a1",false)
			out.move=input.get("move",0.0)
		"ulti": out.ulti=input.get("ulti",false)
	# Beam/ball lessons lock direction straight to keep the demonstration
	# deterministic; aiming freely is available in ordinary training.
	return out

func _qte_update(_input:Dictionary)->void:
	var kind:String=_step().type
	var verb:="PULSA"
	var subtitle:="DEMOSTRACIÓN" if demo_mode else str(_step().title)
	var fraction:=0.0
	var show_bar:=false
	match kind:
		"move":
			verb="MANTÉN UNA DIRECCIÓN"
			fraction=clampf(absf(fight.f1.pos.x-start_pos.x)/90.0,0,1);show_bar=true
		"dash": verb="PULSA IMPULSO O DOBLE TOQUE"
		"fly","land":
			verb="PULSA 3 VECES RÁPIDO"
			var taps:int=fight.f1._lift_taps if kind=="fly" else fight.f1._drop_taps
			if fight.f1._tap_left<=0: taps=0
			subtitle="%d / 3 · %s"%[mini(taps,3),_step().title];fraction=float(mini(taps,3))/3.0;show_bar=true
		"beam","guard":
			verb="MANTÉN"
			fraction=1.0 if (fight.f1.uses_continuous_beam() if kind=="beam" else fight.f1.state==Fighter.S.GUARD) else 0.0
			show_bar=true
		"balls_guard": verb="COMBINA · DISPARA Y MANTÉN ESCUDO"
		"car": verb="COMBINA · MANTÉN ESCUDO + PULSA"
		"rays","rays_guard":
			var n:=int(fight.beam_clash.get("ticks",0))
			verb="MANTÉN 5 SEGUNDOS" if kind=="rays" else "MANTÉN RAYO + ESCUDO"
			subtitle="%.1f / 5.0 s"%[float(n)/60.0]
			fraction=clampf(float(n)/300.0,0,1);show_bar=true
	qte_title.add_theme_font_size_override("font_size",28)
	qte_title.add_theme_color_override("font_color",UI.C_YELLOW)
	qte_title.text=verb
	qte_status.text=subtitle
	qte_bar.visible=show_bar
	qte_bar.value=fraction

func before_tick(raw: Dictionary) -> Dictionary:
	if loading:
		return {"run":false}
	if state=="feedback":
		feedback_ticks-=1
		if feedback_ticks<=0:
			state="result"
			_cinematic()
			_refresh()
			restore_focus()
			return {"run":false}
		return {"run":true,"player":{},"instructor":{}}
	if state!="active":
		return {"run":false}
	attempt_ticks+=1
	var kind: String=_step().type
	var input:=_demo_input(kind) if demo_mode else _filter_input(raw,kind)
	_demo_visual_input=input.duplicate() if demo_mode else {}
	var teacher: Dictionary={}
	if kind=="guard":
		teacher.a1=attempt_ticks%110==42
	elif kind in ["balls","balls_guard"] and input.get("a2",false) and not cast_seen:
		teacher.a2=true
	elif kind in ["rays","rays_guard"]:
		teacher.a3=input.get("a3",false) and not cast_seen
		teacher.a3_hold=cast_seen or teacher.a3
	_qte_update(input)
	return {"run":true,"player":input,"instructor":teacher}

func combat_event(actor,event:String) -> void:
	if state=="active" and actor==fight.f1 and event in ["block","parry"]:
		block_seen=true

func _complete(ok: bool,text: String,kind: String,extra: Dictionary={}) -> void:
	if state!="active":
		return
	result_ok=ok
	result_text=text
	var row:={"step":kind,"success":ok,"demo":demo_mode,"loss1":hp_before.x-fight.f1.health,"loss2":hp_before.y-fight.f2.health,"guard_loss":guard_before-fight.f1.guard_meter}
	row.merge(extra,true)
	evidence.append(row)
	state="feedback"
	feedback_ticks=40
	qte_title.add_theme_font_size_override("font_size",52)
	qte_title.add_theme_color_override("font_color",Color("#83f4c1") if ok else Color("#ff7777"))
	qte_title.text="✓" if ok else "✕"
	qte_status.text=""
	qte_bar.visible=false
	icons.hide()

func after_tick(input: Dictionary,_teacher: Dictionary) -> void:
	if state!="active":
		return
	var kind: String=_step().type
	var loss1:=maxf(0.0,hp_before.x-fight.f1.health)
	var loss2:=maxf(0.0,hp_before.y-fight.f2.health)
	var slot:=str(fight.f1.last_cast_slot)
	match kind:
		"move":
			if absf(fight.f1.pos.x-start_pos.x)>=90.0:
				_complete(true,"Te desplazaste %.0f píxeles."%absf(fight.f1.pos.x-start_pos.x),kind)
		"jump":
			if fight.f1.pos.y<start_pos.y-42.0:
				_complete(true,"¡Salto confirmado! Despegaste del suelo.",kind)
		"dash":
			if fight.f1.dash_t>0 and absf(fight.f1.pos.x-start_pos.x)>20:
				_complete(true,"¡Dash confirmado! Usaste el impulso del motor.",kind)
		"fly":
			if fight.f1.flying:
				_complete(true,"Vuelo activo. Las direcciones ahora permiten moverte también en vertical.",kind)
		"land":
			if not fight.f1.flying:
				_complete(true,"Saliste del vuelo. La gravedad vuelve a llevarte al suelo.",kind)
		"melee","projectile","beam","ulti":
			var want:=str({"melee":"ataque_1","projectile":"ataque_2","beam":"ataque_3","ulti":"ulti"}[kind])
			if slot==want and loss2>0.01:
				_complete(true,"Impacto real: el instructor perdió %.1f de vida."%loss2,kind)
		"guard":
			if block_seen:
				_complete(true,"Bloqueo real confirmado. Perdiste %.1f de vida; se consumió %.1f de escudo."%[loss1,maxf(0,guard_before-fight.f1.guard_meter)],kind)
		"balls","balls_guard":
			if slot=="ataque_2": cast_seen=true
			if not fight.projectile_clash_bursts.is_empty():
				var burst: Dictionary=fight.projectile_clash_bursts.back()
				if kind=="balls":
					unguarded_balls=loss1
					_complete(true,"Explosión real: tú −%.1f, instructor −%.1f. Tu esfera más lenta dejó el choque más cerca; el daño aumenta con la cercanía."%[loss1,loss2],kind,{"point":burst.point,"base_damage":burst.damage})
				else:
					var guarded:bool=block_seen or fight.f1.state==Fighter.S.GUARD or guard_before-fight.f1.guard_meter>0.01
					_complete(guarded,"Explosión real: tú −%.1f, instructor −%.1f. %s"%[loss1,loss2,"Escudo activo: mitigaste el choque." if guarded else "Tu escudo no estaba activo al explotar. Repite y mantenlo antes del contacto."],kind,{"point":burst.point,"base_damage":burst.damage,"guarded":guarded})
			elif cast_seen and fight.projectiles.is_empty() and fight.f1.state!=Fighter.S.ATTACK and attempt_ticks>35:
				_complete(false,"Las esferas no se interceptaron. Dispara en dirección al instructor.",kind)
		"rays","rays_guard":
			if slot=="ataque_3": cast_seen=true
			if not fight.beam_clash_burst.is_empty():
				var point:Vector2=fight.beam_clash_burst.point
				var guarded:bool=block_seen or fight.f1.state==Fighter.S.GUARD or guard_before-fight.f1.guard_meter>0.01
				if kind=="rays": unguarded_rays=loss1
				_complete(kind=="rays" or guarded,"Explosión tras 5 segundos: tú −%.1f, instructor −%.1f. %s"%[loss1,loss2,"Escudo activo al estallar: daño mitigado." if guarded else "A igual distancia, ambos reciben 500; con escudo puedes reducirlo." if kind=="rays" else "Mantén también escudo antes de los 5 segundos."],kind,{"point":point,"guarded":guarded,"clash_ticks":300})
			elif cast_seen and not fight.f1.uses_continuous_beam() and attempt_ticks>15:
				_complete(false,"Soltaste o interrumpiste el rayo antes de los 5 segundos. Mantén ataque 3 mientras los dos rayos se tocan.",kind)
		"car":
			if not car.is_empty() and car.get("thrower")==fight.f1 and not car.solid and absf(float(car.vel.x))>0.1:
				car_launched=true
			if car_launched and loss2>0.01:
				_complete(true,"¡Auto lanzado! Impacto real: el instructor perdió %.1f de vida. Escudo + ataque 1 cerca de un objeto de la Avenida."%loss2,kind,{"car_launched":true,"stage":fight.stage.id})
			elif car_launched and not car.is_empty() and car.solid:
				_complete(false,"Lanzaste el auto, pero no alcanzó al instructor. Repite para acertar el lanzamiento.",kind)
	if state=="active" and (fight.f1.health<=0 or fight.f2.health<=0 or attempt_ticks>1200 and kind in ["balls","balls_guard","rays","rays_guard","guard","car"]):
		_complete(false,"Prueba sin completar. Puedes repetirla con la vida y las barras restauradas.",kind)


func _input(event:InputEvent)->void:
	var joy := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if joy:
		_last_joy=event.device
	# During practice automatically show the controller the learner really
	# uses unless they explicitly selected a different icon style.
	if _style_manual or state!="active" or demo_mode:
		return
	var candidate_style := ""
	if event is InputEventKey and event.pressed and not event.echo:
		candidate_style="keyboard"
	elif joy:
		if event is InputEventJoypadButton and not event.pressed:
			return
		if event is InputEventJoypadMotion and absf(event.axis_value)<0.5:
			return
		candidate_style="ps" if Controls.is_playstation(event.device) else "xbox"
	if candidate_style.is_empty() or candidate_style==style:
		return
	for act in _step().actions:
		if event.is_action_pressed("p1_"+str(act)):
			style=candidate_style
			_refresh()
			return

func _process(delta:float)->void:
	if not is_instance_valid(icons):
		return
	qte_pulse+=delta
	var demo_seen:Dictionary={}
	for glyph in icons.get_children():
		if not glyph.has_meta("tutorial_token"):
			continue
		var token:Dictionary=glyph.get_meta("tutorial_token")
		var actual:=Bindings.token_pressed(token,_last_joy)
		var demonstration:=false
		if state=="active" and demo_mode:
			for act in token.get("actions",[]):
				if not demo_seen.has(act) and Bindings.demo_action_pressed(str(act),_demo_visual_input):
					demo_seen[act]=true
					demonstration=true
		Bindings.show_pressed(glyph,actual or demonstration)
		if state=="active" and not (actual or demonstration):
			glyph.pivot_offset=glyph.size*0.5
			var pulse:=1.0+0.055*(0.5+0.5*sin(qte_pulse*6.0))
			glyph.scale=Vector2(pulse,pulse)
