extends Node
var fails := 0
var total := 0
func check(label: String, ok: bool) -> void:
	total += 1
	print("GROWTH ", label, ": ", ok)
	if not ok: fails += 1
func near(a: float,b: float) -> bool:
	return absf(a-b)<0.0001
func new_match(a: String,b: String, skin: String="") -> Node:
	Game.p1_id=a; Game.p2_id=b; Game.p1_skin=skin;Game.p2_skin=""
	Game.p1_phase="base";Game.p2_phase="base"
	var arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight"
	arena._sync_saitama_growth(false)
	return arena
func _ready() -> void:
	Game.mode="versus";Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true
	var directory := OS.get_environment("SAITAMA_QA_PACK_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://character-packs")
	for filename in ["Saitama_2_2_0","Thragg","Superman","Homelander","Goku","Thanos","Garou_1_0_1"]:
		var result:=CharDB.import_cha(directory.path_join(filename+".CHA"),true)
		check("real CHA import "+filename,bool(result.get("ok",false)))
		if not result.get("ok",false):print(result)
	var arena=new_match("saitama","thragg","default")
	var s: Fighter=arena.f1;var rival:Fighter=arena.f2
	check("HP anime 2500",near(s.health,2500) and near(s.max_health,2500))
	print("THRAGG ",s.saitama_growth.last_slots)
	check("Thragg D exact",near(s.saitama_growth.budget,1155))
	check("no initial bonus",near(s.saitama_growth.bonus("ataque_1"),0))
	for i in range(1800):
		arena._fight_tick({},{})
		if i==899:check("real active 15s bonus 24.0625",near(s.saitama_growth.bonus("ataque_1"),24.0625))
	check("real active 30s ticks",s.saitama_growth.ticks==1800)
	for slot in SaitamaGrowth.BASICS:check("30s "+slot,near(s.saitama_growth.bonus(slot),96.25))
	arena.hitstop=3;arena._fight_tick({},{})
	check("hitstop excluded",s.saitama_growth.ticks==1800)
	s.energy=0; rival.energy=0
	s.gain_energy(22);rival.gain_energy(22)
	check("25 pct positive energy only",near(s.energy,16.5) and near(rival.energy,22))
	s.gain_energy(-5); check("cost unaffected",near(s.energy,11.5))
	s.energy=0;rival.energy=0
	s.tick({});rival.tick({})
	check("passive energy 75 pct",near(s.energy,0.01875) and near(rival.energy,0.025))
	# Real attack startup uses an independent move and distributes a combo's bonus.
	var original: Dictionary=s.data.slots.duplicate(true)
	var kick_seen:=false;var punch_seen:=false
	for i in range(2):
		s.state=Fighter.S.IDLE;s.attack=null;s.energy=s.energy_max;s.start_attack("ataque_1")
		if s.attack.id=="saitama_punch":punch_seen=near(SaitamaGrowth.raw_amount(s.attack.damage),191.25)
		if s.attack.id=="saitama_kick":kick_seen=near(SaitamaGrowth.raw_amount(s.attack.damage),206.25)
	check("both actual deterministic A1 variants",punch_seen and kick_seen)
	for slot in SaitamaGrowth.BASICS:
		s.state=Fighter.S.IDLE;s.attack=null;s.energy=s.energy_max
		s.start_attack(slot)
		check("actual start "+slot,s.attack!=null and near(float(s.attack.get("_saitama_growth_bonus",-1)),96.25))
		if s.attack!=null:
			var hits:=int(SaitamaGrowth.attack_window(s.attack,slot).contacts)
			print("ATTACK ",slot," ",s.attack.id," dmg ",s.attack.damage," hits ",hits)
			if slot=="ataque_2":check("eight-contact A2 total 512.25",hits==8 and near(SaitamaGrowth.raw_amount(s.attack.damage)*hits,512.25))
			if slot=="ataque_3":check("A3 total 326.25",near(SaitamaGrowth.raw_amount(s.attack.damage),326.25))
	check("nominal kit stays immutable except legal cycle selection",s.data.slots.ataque_1.cycle==original.ataque_1.cycle and s.data.slots.ataque_2==original.ataque_2 and s.data.slots.ataque_3==original.ataque_3 and s.data.slots.ulti==original.ulti)
	s.state=Fighter.S.IDLE;s.attack=null;s.energy=s.energy_max
	s.start_attack("ulti")
	check("no extra to ult",s.attack!=null and not s.attack.has("_saitama_growth_bonus"))
	check("serious ult existing rule",s.attack.get("ultimate_special","")=="serious_punch")
	rival.health=642;rival.round_protection=0;rival.state=Fighter.S.IDLE
	arena._apply_hit(s,rival,s.attack,1,false)
	check("serious ultimate halves current hp",near(rival.health,321))
	arena._start_round();arena.phase="fight";arena._sync_saitama_growth(false)
	s.saitama_growth.ticks=1800
	s.pos=Vector2(250,Game.GROUND_Y);rival.pos=Vector2(1000,Game.GROUND_Y)
	s.start_attack("ataque_1")
	for i in range(45):arena.hitstop=0;arena._fight_tick({},{})
	check("whiff cannot damage distant foe",near(rival.health,rival.max_health))
	arena._start_round();arena.phase="fight";arena._sync_saitama_growth(false)
	s.saitama_growth.ticks=1800;s.energy=s.energy_max
	s.pos=Vector2(585,Game.GROUND_Y);rival.pos=Vector2(675,Game.GROUND_Y)
	s.facing=1;rival.facing=-1;rival.health=642
	s.start_attack("ulti")
	var before_hp:=rival.health
	for i in range(35):
		arena.hitstop=0
		before_hp=minf(rival.max_health,rival.health+rival.max_health*0.00005)
		arena._fight_tick({},{"shield":true})
		if s.atk_hits>0:break
	check("serious guard still breaks with no HP damage",s.atk_hits>0 and rival.guard_meter==0.0 and near(rival.health,before_hp))
	arena._start_round();arena.phase="fight";arena._sync_saitama_growth(false)
	check("reset no accumulated bonus",s.saitama_growth.ticks==0 and near(s.saitama_growth.bonus("ataque_2"),0))
	check("60s quadratic reference",near(SaitamaGrowth.extra(1155,3600,"ataque_3"),385))
	arena.free()
	for id in ["superman","homelander","goku","thanos","saitama","palito"]:
		arena=new_match("saitama",id,"classic")
		s=arena.f1;rival=arena.f2
		var g:=s.saitama_growth
		print("BUDGET ",id," ",g.last_slots," total ",g.budget)
		check("classic health vs "+id,near(s.max_health,2500))
		check("finite positive budget "+id,is_finite(g.budget) and g.budget>0)
		if id=="superman":check("heat includes full stamina pulses",near(g.last_slots.ataque_2,504))
		if id=="homelander":check("continuous and fixed beam",near(g.last_slots.ataque_2,336) and near(g.last_slots.ulti,510))
		if id=="thanos":check("ulti strongest legal snap",near(g.last_slots.ulti,2500))
		if id=="goku":
			var base:=g.budget
			check("base Kamehameha full resource",near(g.last_slots.ataque_3,276))
			for phase_id in rival.data.get("phases",{}):
				if str(phase_id)=="base":continue
				if rival.set_phase(str(phase_id),true):
					arena._sync_saitama_growth(false)
					print("PHASE ",phase_id," ",g.last_slots," max ",g.budget)
					check("max budget never declines",g.budget>=base)
					base=g.budget
		if id=="saitama":
			var before:=g.budget
			g.ticks=3600;rival.saitama_growth.ticks=3600
			arena._sync_saitama_growth(false)
			check("mirror nominal non-recursive both",near(before,g.budget) and near(before,rival.saitama_growth.budget))
		arena.free()
	arena=new_match("garou","thragg")
	s=arena.f1;rival=arena.f2
	for stage in ["base","half","monster"]:
		if stage!="base":check("enter Garou "+stage,s.set_phase(stage,true))
		for i in range(10):arena._fight_tick({},{})
		check("no growth outside Cosmic "+stage,not s.has_active_combat_growth() and s.saitama_growth.ticks==0)
		s.state=Fighter.S.IDLE;s.attack=null;s.start_attack("ataque_1")
		check("actual no bonus "+stage,not s.attack.has("_saitama_growth_bonus"))
	arena._start_round();arena.phase="fight"
	check("enter Cosmic",s.set_phase("cosmic",true))
	arena._sync_saitama_growth(false)
	check("Cosmic starts at zero",s.has_active_combat_growth() and s.saitama_growth.ticks==0 and near(s.saitama_growth.budget,1155))
	for i in range(1800):
		arena._fight_tick({},{})
		if i==899:check("Cosmic active 15s +19.25",near(s.saitama_growth.bonus("ataque_1"),19.25))
	check("Cosmic 30s +77 on each basic",near(s.saitama_growth.bonus("ataque_1"),77) and near(s.saitama_growth.bonus("ataque_2"),77) and near(s.saitama_growth.bonus("ataque_3"),77))
	s.energy=0;s.gain_energy(20);check("Garou charge unmodified",near(s.energy,20))
	for slot in SaitamaGrowth.ALL_SLOTS:
		s.state=Fighter.S.IDLE;s.attack=null;s.energy=s.energy_max;s.start_attack(slot)
		if slot=="ulti":check("Cosmic ult unchanged",not s.attack.has("_saitama_growth_bonus"))
		else:
			check("Cosmic actual "+slot,near(float(s.attack.get("_saitama_growth_bonus",-1)),77))
			var hits:=int(SaitamaGrowth.attack_window(s.attack,slot).contacts)
			check("Cosmic bonus divided over contacts "+slot,near(float(s.attack.get("_saitama_growth_per_hit",-1))*hits,77))
	s.saitama_growth.ticks=3600
	check("Cosmic 60s +308",near(s.saitama_growth.bonus("ataque_1"),308))
	s.state=Fighter.S.IDLE;s.attack=null
	check("leave Cosmic",s.set_phase("base",true))
	check("leave Cosmic resets clock",not s.has_active_combat_growth() and s.saitama_growth.ticks==0)
	s.set_phase("cosmic",true)
	check("reentry starts at zero",near(s.saitama_growth.bonus("ataque_1"),0) and s.saitama_growth.ticks==0)
	arena.free()
	arena=new_match("garou","saitama")
	s=arena.f1;rival=arena.f2
	s.set_phase("cosmic",true);arena._sync_saitama_growth(false)
	var garou_d:=s.saitama_growth.budget
	var saitama_d:=rival.saitama_growth.budget
	s.saitama_growth.ticks=3600;rival.saitama_growth.ticks=3600
	arena._sync_saitama_growth(false)
	check("Garou-Saitama budgets non-recursive",near(garou_d,s.saitama_growth.budget) and near(saitama_d,rival.saitama_growth.budget))
	arena.free()
	arena=new_match("thragg","palito")
	check("no growth on other fighters",arena.f1.saitama_growth==null and arena.f2.saitama_growth==null)
	arena.f1.energy=0;arena.f1.gain_energy(20)
	check("normal energy unaffected",near(arena.f1.energy,20))
	arena.free()
	print("SAITAMA_GROWTH_RESULT ",total-fails,"/",total)
	get_tree().quit(0 if fails==0 else 1)
