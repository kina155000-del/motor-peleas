extends Node
var main
var arena
var tutor
var failures:=0
var checks:=0

func check(label:String,success:bool)->void:
	checks+=1
	print("GUIDED TUTORIAL ",label,": ",success)
	if not success: failures+=1

func await_screen(name:String,ms:int=30000)->bool:
	var until:=Time.get_ticks_msec()+ms
	while (main.current_name!=name or main._transitioning) and Time.get_ticks_msec()<until:
		await get_tree().process_frame
	return main.current_name==name and not main._transitioning

func step(raw: Dictionary={}) -> void:
	var data: Dictionary=tutor.before_tick(raw)
	if not data.run:
		arena._tick_cinematic()
		return
	arena.f1.record_input(data.player)
	arena.f2.record_input(data.instructor)
	arena._fight_tick(data.player,data.instructor)
	tutor.after_tick(data.player,data.instructor)

func run_demo() -> Dictionary:
	tutor._begin(true)
	for i in range(1250):
		step()
		if tutor.state=="result":
			break
	if tutor.evidence.is_empty():
		return {}
	return tutor.evidence.back()

func physical_key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	Game.mode="versus"
	Game.stage_id="luna"
	Game.show_vs_intro=false
	Game.music_volume=0;Game.sfx_volume=0;Game.voice_volume=0
	Controls.reset_player(1);Controls.reset_player(2);Controls.rebuild()
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if Game.deferred_startup():
		main._begin_catalog()
	check("real selection",await await_screen("select",35000))
	if main.current_name!="select":
		get_tree().quit(1);return
	var base_data:Dictionary=CharDB.get_character("arcano").duplicate(true)
	var roster_before:=CharDB.ids()
	var normal:Dictionary=CharDB.get_character(Game.TUTORIAL_DUMMY_ID).duplicate(true)
	check("one normal selectable manikin",roster_before.count(Game.TUTORIAL_DUMMY_ID)==1 and CharDB.menu_ids().count(Game.TUTORIAL_DUMMY_ID)==1 and normal.source=="builtin")
	check("balanced normal HP and guard",float(normal.health)==1600.0 and float(normal.slots.escudo.meter)==120.0 and float(normal.slots.ataque_2.damage[0].amount)==145.0 and float(normal.slots.ataque_3.beam_config.energy_per_tick)==0.45)
	var observations:int=AITraining.observations
	var matches:int=AITraining.matches
	var previous_modes:=Game.mode
	var previous_stage:=Game.stage_id
	var previous_ult:=Game.ultimates
	Game.ultimates=false
	var original_select=main.current
	var normal_index:int=CharDB.menu_ids().find(Game.TUTORIAL_DUMMY_ID)
	original_select._select_index(1,normal_index)
	original_select._select_index(2,normal_index)
	original_select._next_skin(1,2)
	original_select._next_skin(2,1)
	original_select._store_selection()
	var previous_skin1:String=Game.p1_skin
	var previous_skin2:String=Game.p2_skin
	check("normal separate color choice before tutorial",previous_skin1!=previous_skin2)
	main.current._press_item("help")
	check("Cómo jugar opens actual combat",await await_screen("fight",90000))
	if main.current_name!="fight":
		get_tree().quit(1);return
	arena=main.current
	arena.set_physics_process(false)
	tutor=arena.tutorial_director
	check("guided mode and real base fighters",Game.tutorial_active and tutor!=null and arena.f1.data.name=="APRENDIZ" and arena.f2.data.name=="INSTRUCTOR" and not arena.f2.training_dummy)
	if tutor==null:
		get_tree().quit(1);return
	check("training copies do not modify normal roster",CharDB.ids()==roster_before and CharDB.get_character("arcano").health==base_data.health and CharDB.get_character("arcano").slots.ataque_3.id==base_data.slots.ataque_3.id and CharDB.get_character(Game.TUTORIAL_DUMMY_ID).health==normal.health and CharDB.get_character(Game.TUTORIAL_DUMMY_ID).slots.escudo.meter==normal.slots.escudo.meter)
	check("tutorial-specific HP, guard, energy and damage",arena.f1.max_health==3000.0 and arena.f1.data.slots.escudo.meter==500.0 and arena.f1.data.slots.ataque_2.damage[0].amount==180.0 and arena.f1.data.slots.ataque_3.beam_config.energy_per_tick==0.12)
	# Lesson rebound/timing adjustments must never shift the artist-authored chest/hand emitters.
	for unit in [arena.f1,arena.f2]:
		check("chest-height sphere, beam, ultimate preserved "+unit.data.name,
			unit.data.slots.ataque_2.projectile.spawn_x==normal.slots.ataque_2.projectile.spawn_x and unit.data.slots.ataque_2.projectile.spawn_y==normal.slots.ataque_2.projectile.spawn_y
			and unit.data.slots.ataque_3.beam_config.origin_x==normal.slots.ataque_3.beam_config.origin_x and unit.data.slots.ataque_3.beam_config.origin_y==normal.slots.ataque_3.beam_config.origin_y
			and unit.data.slots.ulti.projectile.spawn_x==normal.slots.ulti.projectile.spawn_x and unit.data.slots.ulti.projectile.spawn_y==normal.slots.ulti.projectile.spawn_y
			and float(normal.slots.ataque_2.projectile.spawn_y)==-120.0 and float(normal.slots.ataque_3.beam_config.origin_y)==-120.0 and float(normal.slots.ulti.projectile.spawn_y)==-120.0)
	Game.save_settings()
	var config:=ConfigFile.new()
	check("saving settings in tutorial preserves user's disabled ultimates",config.load("user://settings.cfg")==OK and config.get_value("match","ultimates",true)==false and not Game.ultimates)
	check("two dedicated dummy skins",arena.f1.data.id==Game.TUTORIAL_DUMMY_ID and arena.f2.data.id==Game.TUTORIAL_DUMMY_ID and str(arena.f1.skin.id)=="yellow" and str(arena.f2.skin.id)=="orange")
	check("physical attack alternates",arena.f1.data.slots.ataque_1.get("cycle",[]).size()>=2)
	var clock:int=arena.tick_count
	var old_pos:Vector2=arena.f1.pos
	for i in range(25):
		step({"move":1.0,"a1":true,"jump":true})
	check("cinematic instructions freeze actual sim",arena.tick_count==clock and arena.f1.pos==old_pos and arena.cinematic_t>0)
	# Real keyboard through Controls, not tutor demo. Complete the first step.
	tutor._begin(false)
	await get_tree().process_frame
	check("practice QTE centered and not stealing focus",tutor.qte_panel.visible and not tutor.panel.visible and tutor.icons.get_parent()==tutor.qte_col and tutor.qte_panel.mouse_filter==Control.MOUSE_FILTER_IGNORE and absf(tutor.qte_panel.get_rect().get_center().x-tutor.size.x*0.5)<10.0 and tutor.qte_title.text.begins_with("MANTÉN"))
	physical_key(KEY_D,true)
	await get_tree().process_frame
	await get_tree().process_frame
	check("matching key sprite visibly pressed",tutor.icons.get_children().any(func(g): return g.get_meta("tutorial_pressed",false) and g.scale.x<0.9))
	for i in range(60):
		arena._physics_process(1.0/60.0)
		await get_tree().process_frame
		if tutor.state!="active":
			break
	physical_key(KEY_D,false)
	await get_tree().process_frame
	await get_tree().process_frame
	check("key sprite releases after key up",not tutor.icons.get_children().any(func(g): return g.get_meta("tutorial_pressed",false)))
	for i in range(55):
		step()
	check("actual physical movement advances only after displacement",tutor.state=="result" and tutor.result_ok and tutor.evidence.back().step=="move" and not tutor.evidence.back().demo)
	tutor._primary_pressed()
	check("next step unlocked",tutor.index==1 and tutor.completed.has(0))
	check("cinematic controls reparent back to instructions",tutor.panel.visible and not tutor.qte_panel.visible and tutor.icons.get_parent()==tutor.intro_line)
	# Scripted demonstrations exercise the identical combat path, never mock damage.
	for wanted in ["jump","dash","fly","land","melee","projectile","beam","ulti","guard","balls","balls_guard","rays","rays_guard","car"]:
		check("expected lesson "+wanted,tutor._step().type==wanted)
		var ev:=run_demo()
		check("actual action succeeds "+wanted,not ev.is_empty() and ev.get("step")==wanted and ev.get("success",false) and ev.get("demo",false))
		if wanted=="melee" or wanted=="projectile" or wanted=="beam" or wanted=="ulti":
			check("real HP lower "+wanted,float(ev.get("loss2",0.0))>0.0)
		if wanted=="guard":
			check("real guard event",tutor.block_seen and float(ev.get("guard_loss",0.0))>=0)
		if wanted=="balls":
			check("projectile proximity and total",float(ev.get("loss1",0.0))>float(ev.get("loss2",0.0)) and absf(float(ev.get("loss1",0.0))+float(ev.get("loss2",0.0))-360.0)<1.0 and ev.has("point"))
		if wanted=="balls_guard":
			check("projectile explosion protected by actual guard",ev.get("guarded",false) and float(ev.get("loss1",999.0))<tutor.unguarded_balls)
		if wanted=="rays":
			check("five second beam collision actual damage",ev.get("clash_ticks",0)==300 and absf(float(ev.get("loss1",0.0))-500.0)<3 and absf(float(ev.get("loss2",0.0))-500.0)<3)
		if wanted=="rays_guard":
			check("beam explosion guard real",ev.get("guarded",false) and float(ev.get("loss1",999.0))<tutor.unguarded_rays and ev.get("clash_ticks",0)==300)
		if wanted=="car":
			check("actual car throw on correct stage with damage",ev.get("car_launched",false) and ev.get("stage","")=="avenida_destructible" and float(ev.get("loss2",0))>=100)
		# Demonstration never awards completion. Only deliberate omit moves on.
		check("demo cannot advance automatically",tutor.state=="result" and not tutor.completed.has(tutor.index))
		tutor.skip_step()
	check("summary after exercises",tutor.state=="finished" and tutor.completed.size()==1 and tutor.skipped.size()==14)
	check("no AI learning or results",AITraining.observations==observations and AITraining.matches==matches)
	tutor._exit()
	check("return to previous selector",await await_screen("select") and not Game.tutorial_active and Game.mode==previous_modes and Game.stage_id==previous_stage and CharDB.ids()==roster_before and CharDB.get_character(Game.TUTORIAL_DUMMY_ID).health==normal.health and Game.p1_skin==previous_skin1 and Game.p2_skin==previous_skin2)
	Game.ultimates=previous_ult
	if main.current_name=="select":
		var select=main.current
		var dummy_index:int=CharDB.menu_ids().find(Game.TUTORIAL_DUMMY_ID)
		select._select_index(1,dummy_index)
		select._select_index(2,dummy_index)
		select._next_skin(2,1)
		await get_tree().process_frame
		select._store_selection()
		var s1:String=Game.p1_skin
		var s2:String=Game.p2_skin
		check("independent colors in actual selector",s1!=s2 and select.views[1].skin.text.begins_with("COLOR:") and select.views[2].skin.text.begins_with("COLOR:") and not select.views[2].skin.disabled)
		select._press_item("fight")
		check("normal duel with both colored manikins",await await_screen("fight",90000))
		if main.current_name=="fight":
			var duel=main.current
			check("normal match not tutorial and selected skins applied",not Game.tutorial_active and duel.tutorial_director==null and str(duel.f1.skin.id)==s1 and str(duel.f2.skin.id)==s2)
			check("normal HP guard and ray rate restored",duel.f1.max_health==normal.health and duel.f2.max_health==normal.health and duel.f1.data.slots.escudo.meter==normal.slots.escudo.meter and duel.f1.data.slots.ataque_3.beam_config.energy_per_tick==normal.slots.ataque_3.beam_config.energy_per_tick)
			duel.set_physics_process(false)
			duel.phase="fight"
			duel.f1.pos=Vector2(540,Game.GROUND_Y)
			duel.f2.pos=Vector2(630,Game.GROUND_Y)
			duel.f1.facing=1
			duel.f2.facing=-1
			duel.f1.sync_node()
			duel.f2.sync_node()
			var hp:float=duel.f2.health
			for i in range(30):
				var inp:Dictionary={"a1":i==0}
				duel.f1.record_input(inp)
				duel.f2.record_input({})
				duel._fight_tick(inp,{})
			check("actual normal duel hit with regular damage",duel.f2.health<hp and hp-duel.f2.health<=90.1)
			duel._to_select()
			check("normal palette selection survives return",await await_screen("select") and Game.p1_skin==s1 and Game.p2_skin==s2)
	print("GUIDED TUTORIAL TOTAL %d FAILS %d"%[checks,failures])
	get_tree().quit(0 if failures==0 else 1)
