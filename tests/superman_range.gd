extends Node
var arena
var f:Fighter
var g:Fighter
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	print("SUPERMAN ",label,": ",ok)
	if not ok: failures+=1
func place(gap:float,dir:int=1,dy:float=0.0)->void:
	arena._start_round();arena.phase="fight";arena.hitstop=0;arena.msg="";arena.msg_t=0
	f.pos=Vector2(640.0-gap*.5*dir,Game.GROUND_Y);g.pos=Vector2(640.0+gap*.5*dir,Game.GROUND_Y+dy)
	f.facing=dir;g.facing=-dir;f.vel=Vector2.ZERO;g.vel=Vector2.ZERO
	f.sync_node();g.sync_node()
func step(a:Dictionary={},b:Dictionary={})->void:
	f.record_input(a);g.record_input(b);arena._fight_tick(a,b)
func begin(aim:Vector2)->void:
	f.energy=f.energy_max;f.start_attack("ataque_2")
	for i in 7:step({"a2_hold":true,"aim":aim,"aim_stick":true})
func _ready()->void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.stage_id="arena";Game.mode="versus";Game.music_volume=0;Game.random_events=false
	var pack=OS.get_environment("SUPER_PACK")
	var r=CharDB.import_cha(pack,true,true,"superman",["visual"],"1.0.0",FileAccess.get_sha256(pack))
	print("IMPORT ",r)
	check("original package imported",r.ok)
	if not r.ok: get_tree().quit(1);return
	Game.p1_id="superman";Game.p2_id="tutorial_dummy";Game.p1_skin="base";Game.p2_skin="yellow";Game.p1_color="";Game.p2_color=""
	arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false)
	f=arena.f1;g=arena.f2
	check("loaded original gameplay",f.data.id=="superman" and f.max_health==2000.0 and f.data.slots.ataque_2.damage[0].amount==36.0)
	for dir in [1,-1]:
		for gap:float in [300.0,650.0]:
			place(gap,dir)
			var aim:Vector2=(g.hurtbox().get_center()-f.pos-Vector2(dir*6.0,-148.0)).normalized()
			begin(aim)
			check("active sustained "+str(dir)+" gap "+str(gap),f._using_heat() and f._heat_frame>=0)
			var p=f.clash_beam_points()
			var v=f._heat_render_segment()
			check("range max world exact",absf(p.start.distance_to(p.end)-470.0)<0.002)
			check("visual/damage same start and endpoint",v.start.distance_to(Vector2((p.start.x-f.pos.x)*dir,p.start.y-f.pos.y))<.002 and v.end.distance_to(Vector2((p.end.x-f.pos.x)*dir,p.end.y-f.pos.y))<.002)
			for i in 31:step({"a2_hold":true,"aim":aim,"aim_stick":true})
			check("inside damage / outside none gap "+str(gap),(g.health<g.max_health)==(gap<470))
			check("energy consumption unchanged",f.energy<f.energy_max-8.0)
			step()
			check("release stops continuous ray",not f._using_heat())
		place(890.0,dir)
		begin(Vector2(float(dir),-.6).normalized())
		var p=f._heat_points()
		check("diagonal finite range",absf(p.start.distance_to(p.end)-470.0)<.002)
		check("diagonal visual length",absf(f._heat_render_segment().start.distance_to(f._heat_render_segment().end)-470.0)<.002)
		check("diagonal out of range no damage",g.health==g.max_health)
	place(650)
	var brain=load("res://scripts/npc_brain.gd").new()
	check("AI range rejects heat outside",not brain._air_attack_fits(f,g,g.hurtbox(),f.data.slots.ataque_2,1.0))
	check("other actor legacy range unchanged",g.heat_max_range()==1500.0)
	place(300)
	check("AI range permits heat inside",brain._air_attack_fits(f,g,g.hurtbox(),f.data.slots.ataque_2,1.0))
	# Real guard and angled reflection fixture, identical attack stats.
	place(300.0)
	g.data.slots.escudo.reflect_energy=true
	g.data.slots.escudo.reflect_damage_mult=1.0
	g.data.slots.escudo.reflect_angle_degrees=18.0
	g.data.slots.escudo.reflect_delay_ticks=0
	var aim:Vector2=(g.hurtbox().get_center()-f.pos-Vector2(6.0,-148.0)).normalized()
	f.energy=f.energy_max;f.start_attack("ataque_2")
	for i in 12:step({"a2_hold":true,"aim":aim,"aim_stick":true},{"shield":true})
	var refl=arena.reflected_beams
	check("real guard reflected heat",not refl.is_empty())
	if not refl.is_empty():
		for q in refl:check("angled reflected beam capped",q.start.distance_to(q.finish)<=470.001)
	# Two identical beams, real sustained combat and actual collision.
	arena.queue_free()
	await get_tree().process_frame
	Game.p1_id="superman";Game.p2_id="superman";Game.p1_skin="base";Game.p2_skin="base"
	arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false)
	f=arena.f1;g=arena.f2
	for gap in [1000.0,680.0]:
		place(gap)
		f.energy=f.energy_max;g.energy=g.energy_max
		f.start_attack("ataque_2");g.start_attack("ataque_2")
		for i in 12:step({"a2_hold":true,"aim":Vector2.RIGHT,"aim_stick":true},{"a2_hold":true,"aim":Vector2.LEFT,"aim_stick":true})
		check("opposing heat beams only clash when finite segments meet "+str(gap),(not arena.beam_clash.is_empty())==(gap<940.0))
		if not arena.beam_clash.is_empty():
			var p:Vector2=arena.beam_clash.point
			check("clash point inside both 470px caps",f._heat_points().start.distance_to(p)<=470.001 and g._heat_points().start.distance_to(p)<=470.001)
			check("drawn endpoints at genuine clash",absf(f._heat_render_segment().start.distance_to(f._heat_render_segment().end)-f._heat_points().start.distance_to(p))<.002)
	print("SUPERMAN RESULT ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
