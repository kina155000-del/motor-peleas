extends Node
## Eventos normales de Godot, no llamados directos a los botones/pantallas.
## Los dispositivos 3 y 7 son ids sintéticos; no afirma probar hardware físico.
var checks:=0
var failures:=0
var main
const PAD1:=3
const PAD2:=7
func check(label:String,passed:bool)->bool:
	checks+=1
	print("CONTROLLER ",label,": ",passed)
	if not passed:failures+=1
	return passed

# A headless runner may render hundreds of frames per second while gameplay
# stays at 60 Hz. Wait for a real physics tick AND its ensuing process frame;
# this guarantees Input.parse_input_event has been sampled by the fighter.
func frames(n:int=2)->void:
	for i in range(n):
		await get_tree().physics_frame
		await get_tree().process_frame

func finish()->void:
	print("CONTROLLER TOTAL ",checks," FAILS ",failures)
	get_tree().quit(1 if failures else 0)
func btn(device:int,id:int,pressed:bool)->void:
	var ev:=InputEventJoypadButton.new()
	ev.device=device
	ev.button_index=id as JoyButton
	ev.pressed=pressed
	ev.pressure=1.0 if pressed else 0.0
	Input.parse_input_event(ev)
func tap(device:int,id:int)->void:
	btn(device,id,true)
	await frames(3)
	btn(device,id,false)
	await frames(3)
func axis(device:int,id:int,value:float)->void:
	var ev:=InputEventJoypadMotion.new()
	ev.device=device;ev.axis=id as JoyAxis;ev.axis_value=value
	Input.parse_input_event(ev)
func key(id:int,pressed:bool)->void:
	var ev:=InputEventKey.new()
	ev.keycode=id as Key;ev.physical_keycode=id as Key;ev.pressed=pressed
	Input.parse_input_event(ev)
func await_screen(name:String)->bool:
	for i in range(420):
		if main.current_name==name and not main._transitioning and is_instance_valid(main.current):return true
		await frames(1)
	return false
# Explicit readiness, rather than assuming a number of render frames is
# sufficient for an intro or the result menu's 1.1-second focus timer.
func await_fight(fight:Node)->bool:
	for i in range(720):
		if not is_instance_valid(fight) or main.current!=fight:return false
		if fight.phase=="fight":return true
		await frames(1)
	return false

func await_result_focus(fight:Node)->bool:
	for i in range(300):
		if not is_instance_valid(fight) or main.current!=fight:return false
		if is_instance_valid(fight.overlay) and focus()!=null and fight.overlay.is_ancestor_of(focus()):return true
		await frames(1)
	return false

func focus()->Control:
	return get_viewport().gui_get_focus_owner()
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")
func _run()->void:
	Game.mode="versus"
	Game.music_volume=0;Game.sfx_volume=0;Game.voice_volume=0;Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.rounds_to_win=1
	# Input-only regression: random tornadoes/geysers can lift the actor
	# independently of the jump button. The flat arena and disabled random
	# events isolate the controller's held-button behavior from stage physics.
	Game.stage_id="arena";Game.random_events=false;Game.medkits=false;Game.match_seed=604144
	AudioManager.stop_music()
	for p in [1,2]:Controls.reset_player(p)
	Controls.slot={1:-1,2:-1};Controls.lost.clear();Controls.rebuild()
	main=load("res://scripts/main.gd").new()
	main.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	await frames(4)
	if not check("main select loaded",await await_screen("select")):
		finish();return
	var select=main.current
	await tap(PAD1,JOY_BUTTON_A)
	await tap(PAD2,JOY_BUTTON_A)
	check("different pads claim own sides",Controls.slot[1]==PAD1 and Controls.slot[2]==PAD2 and not select.ready_flag[1] and not select.ready_flag[2])
	var i1:int=select.idx[1];var i2:int=select.idx[2]
	await tap(PAD1,JOY_BUTTON_DPAD_RIGHT)
	check("Dpad selection J1 only",select.idx[1]!=i1 and select.idx[2]==i2)
	i1=select.idx[1]
	axis(PAD2,JOY_AXIS_LEFT_X,-0.9);await frames(4);axis(PAD2,JOY_AXIS_LEFT_X,0);await frames(4)
	check("analog selection J2 only",select.idx[2]!=i2 and select.idx[1]==i1)
	await tap(PAD1,JOY_BUTTON_Y)
	check("Y reaches compact skin menu",select.row[1]==1)
	await tap(PAD1,JOY_BUTTON_DPAD_UP)
	check("Dpad up returns fighter",select.row[1]==0)
	await tap(PAD1,JOY_BUTTON_A)
	check("A ready",select.ready_flag[1])
	await tap(PAD1,JOY_BUTTON_B)
	check("B unready",not select.ready_flag[1])
	btn(PAD1,JOY_BUTTON_DPAD_RIGHT,true);await frames(2)
	check("held tracks current pad",select._held.has(PAD1))
	# Only this connection-state callback is synthetic; exact disconnect/slot event behavior.
	select._on_pads_changed(PAD1,false)
	check("disconnect clears repeat",not select._held.has(PAD1))
	btn(PAD1,JOY_BUTTON_DPAD_RIGHT,false);await frames(3)
	await tap(PAD1,JOY_BUTTON_START)
	check("Start enters central menu",select.cursor[1]==0)
	var target_idx:int=select._menu_ids().find("config")
	for i in range(target_idx):await tap(PAD1,JOY_BUTTON_DPAD_DOWN)
	check("Dpad reaches Configuration menu",select.cursor[1]>=0 and select.cursor[1]<select.items.size() and select.items[select.cursor[1]].id=="config")
	await tap(PAD1,JOY_BUTTON_A)
	if not check("Configuration via A",await await_screen("config")):
		finish();return
	var config=main.current
	await frames(4)
	check("Configuration initial focus usable",focus()!=null and config.is_ancestor_of(focus()))
	config.music_value.grab_focus()
	var old:float=config.music_value.value
	await tap(PAD1,JOY_BUTTON_DPAD_RIGHT)
	check("Dpad edits focused slider",config.music_value.value>old)
	await tap(PAD1,JOY_BUTTON_DPAD_DOWN)
	check("Dpad moves between sliders",focus()==config.voice_value)
	config.controls_btn.grab_focus()
	await tap(PAD1,JOY_BUTTON_A)
	if not check("Controls menu via pad",await await_screen("controls")):
		finish();return
	await frames(4);check("Controls focus valid",focus()!=null and main.current.is_ancestor_of(focus()))
	await tap(PAD1,JOY_BUTTON_B)
	if not check("Controls B returns configuration",await await_screen("config")):
		finish();return
	await frames(4)
	main.current.mods_btn.grab_focus()
	await tap(PAD1,JOY_BUTTON_A)
	if not check("Mods menu via pad",await await_screen("mods")):
		finish();return
	await frames(4);check("Mods initial focus valid",focus()!=null and main.current.is_ancestor_of(focus()))
	await tap(PAD1,JOY_BUTTON_B)
	if not check("Mods B returns configuration",await await_screen("config")):
		finish();return
	await frames(4)
	await tap(PAD1,JOY_BUTTON_B)
	if not check("Configuration B returns selection",await await_screen("select")):
		finish();return
	select=main.current
	await tap(PAD1,JOY_BUTTON_START)
	await tap(PAD1,JOY_BUTTON_A)
	check("Central A starts both players",select.ready_flag[1] and select.ready_flag[2])
	if not check("Fight reached through controller",await await_screen("fight")):
		finish();return
	var fight=main.current
	if not check("fight active after intro",await await_fight(fight)):
		finish();return
	# Real InputMap gameplay mapping; physical movement and guard/skills on actual fighter.
	var x:float=fight.f1.pos.x
	btn(PAD1,JOY_BUTTON_DPAD_RIGHT,true);await frames(12);btn(PAD1,JOY_BUTTON_DPAD_RIGHT,false);await frames(3)
	check("Dpad fighter motion",fight.f1.pos.x>x+2)
	x=fight.f1.pos.x
	axis(PAD1,JOY_AXIS_LEFT_X,-.95);await frames(12);axis(PAD1,JOY_AXIS_LEFT_X,0);await frames(4)
	check("Analog fighter motion",fight.f1.pos.x<x-2)
	btn(PAD1,JOY_BUTTON_LEFT_SHOULDER,true);await frames(5)
	check("shoulder guard active",fight.f1.state==Fighter.S.GUARD)
	btn(PAD1,JOY_BUTTON_LEFT_SHOULDER,false);await frames(5)
	axis(PAD1,JOY_AXIS_TRIGGER_LEFT,.95);await frames(5)
	check("L2 analog trigger guard",fight.f1.state==Fighter.S.GUARD)
	axis(PAD1,JOY_AXIS_TRIGGER_LEFT,0.0);await frames(5)
	axis(PAD1,JOY_AXIS_RIGHT_X,.9);axis(PAD1,JOY_AXIS_RIGHT_Y,-.65);await frames(3)
	var aiming:Dictionary=Controls.read(1)
	check("right stick analog aim independent from movement",aiming.aim_stick and aiming.aim.x>0.2 and aiming.aim.y<0.0)
	axis(PAD1,JOY_AXIS_RIGHT_X,0.0);axis(PAD1,JOY_AXIS_RIGHT_Y,0.0);await frames(3)
	var x2:float=fight.f2.pos.x
	btn(PAD2,JOY_BUTTON_DPAD_LEFT,true);await frames(9);btn(PAD2,JOY_BUTTON_DPAD_LEFT,false);await frames(3)
	check("J2 pad movement during fight",fight.f2.pos.x<x2-2.0)
	var y:float=fight.f1.pos.y
	await tap(PAD1,JOY_BUTTON_A)
	check("A jumps during gameplay",fight.f1.pos.y<y)
	await frames(100)
	for pair in [[JOY_BUTTON_X,"ataque_1"],[JOY_BUTTON_Y,"ataque_2"],[JOY_BUTTON_B,"ataque_3"]]:
		btn(PAD1,pair[0],true);await frames(4);btn(PAD1,pair[0],false);await frames(3)
		check("gameplay "+pair[1]+" from pad",fight.f1.attack!=null and fight.f1.slot_in_use==pair[1] and not get_tree().paused)
		await frames(130)
	fight.f1.energy=fight.f1.energy_max
	btn(PAD1,JOY_BUTTON_RIGHT_SHOULDER,true);await frames(4);btn(PAD1,JOY_BUTTON_RIGHT_SHOULDER,false);await frames(3)
	check("R1 ultimate",fight.f1.attack!=null and fight.f1.slot_in_use=="ulti")
	await frames(290)
	# Trigger input is recognized in the real InputMap even while the previous ulti cools down.
	axis(PAD1,JOY_AXIS_TRIGGER_RIGHT,.95);await frames(2)
	check("R2 analog trigger maps to ultimate",Input.is_action_pressed("p1_ulti"))
	axis(PAD1,JOY_AXIS_TRIGGER_RIGHT,0.0);await frames(3)
	check("R2 trigger releases ultimate",not Input.is_action_pressed("p1_ulti"))
	await tap(PAD1,JOY_BUTTON_START)
	check("Start pauses",get_tree().paused and is_instance_valid(fight.overlay))
	if not check("pause initial focus",focus()!=null and is_instance_valid(fight.overlay) and fight.overlay.is_ancestor_of(focus())):
		finish();return
	await tap(PAD1,JOY_BUTTON_DPAD_DOWN)
	check("pause Dpad next",focus() is Button and focus().text=="Reiniciar combate")
	await tap(PAD1,JOY_BUTTON_DPAD_UP)
	check("pause Dpad up",focus() is Button and focus().text=="Continuar")
	await tap(PAD1,JOY_BUTTON_DPAD_UP)
	check("pause wrap stays in menu",focus() is Button and focus().text=="Salir al menú principal")
	btn(PAD1,JOY_BUTTON_B,true);await frames(12)
	check("B resumes from pause",not get_tree().paused and fight.overlay==null)
	check("held B resume does not leak attack 3",fight.f1.attack==null or fight.f1.slot_in_use!="ataque_3")
	btn(PAD1,JOY_BUTTON_B,false);await frames(4)
	await tap(PAD1,JOY_BUTTON_B)
	check("fresh B after release attacks normally",fight.f1.attack!=null and fight.f1.slot_in_use=="ataque_3")
	await frames(130)
	await tap(PAD1,JOY_BUTTON_START)
	btn(PAD1,JOY_BUTTON_A,true);await frames(12);btn(PAD1,JOY_BUTTON_A,false);await frames(6)
	check("pause menu A confirms Continuar",not get_tree().paused and fight.overlay==null)
	check("held A resume does not leak jump",fight.f1.pos.y>=Game.GROUND_Y-1.0)
	await tap(PAD1,JOY_BUTTON_A)
	check("fresh A after release jumps",fight.f1.pos.y<Game.GROUND_Y)
	await frames(100)
	await tap(PAD1,JOY_BUTTON_START)
	await tap(PAD1,JOY_BUTTON_START)
	check("Start also resumes",not get_tree().paused)
	# Actual result screen via normal match-end callback; KO delayed voices tested separately by existing smoke.
	fight._match_end()
	if not check("result focus available after delay",await await_result_focus(fight)):
		finish();return
	await tap(PAD1,JOY_BUTTON_DPAD_DOWN)
	check("results Dpad choose characters",focus() is Button and focus().text=="Elegir personajes")
	await tap(PAD1,JOY_BUTTON_B)
	if not check("result B returns select",await await_screen("select")):
		finish();return
	select=main.current
	await tap(PAD1,JOY_BUTTON_START);await tap(PAD1,JOY_BUTTON_A)
	if not check("second fight via A",await await_screen("fight")):
		finish();return
	fight=main.current
	if not check("second fight active after intro",await await_fight(fight)):
		finish();return
	fight._match_end()
	if not check("second result focus ready",await await_result_focus(fight)):
		finish();return
	axis(PAD1,JOY_AXIS_LEFT_Y,.9);await frames(3);axis(PAD1,JOY_AXIS_LEFT_Y,0);await frames(3)
	check("results analog focus",focus() is Button and focus().text=="Elegir personajes")
	await tap(PAD1,JOY_BUTTON_A)
	if not check("result A confirms choose characters",await await_screen("select")):
		finish();return
	# Existing PC arrows and TV remote branch are covered by tv_remote; verify keyboard Escape reaches menu.
	select=main.current
	key(KEY_ESCAPE,true);await frames(3);key(KEY_ESCAPE,false);await frames(3)
	check("keyboard Escape enters normal menu",select.cursor[1]>=0)
	finish()
