extends Node
var passes:=0
var failures:=0
const KEYS:=["ataque_2_1","ataque_2_2","ataque_2_3"]
func check(label:String,ok:bool)->void:
	print("STEVE ",label,": ",ok)
	if ok:passes+=1
	else:failures+=1
func near(a:float,b:float)->bool:return absf(a-b)<0.001
func arena_new(side:int=1)->Node:
	Game.mode="versus"
	Game.p1_id="steve" if side==1 else "filo";Game.p2_id="filo" if side==1 else "steve"
	Game.p1_phase="creative" if side==1 else "base";Game.p2_phase="creative" if side==2 else "base"
	Game.p1_skin="";Game.p2_skin=""
	var a=load("res://scripts/fight_screen.gd").new()
	add_child(a);a.set_physics_process(false);a.phase="fight";a.msg_t=0
	return a
func run_tick(a:Node,side:int,inp:Dictionary)->void:
	a.hitstop=0
	a._fight_tick({} if side==1 else inp,inp if side==1 else {})
func reset_case(a:Node,side:int,gap:float,air:bool=false)->Array:
	a._start_round();a.phase="fight";a.msg_t=0
	var s:Fighter=a.f1 if side==1 else a.f2
	var f:Fighter=s.opp
	var dir=1 if side==1 else -1
	s.pos=Vector2(640-gap/2*dir,Game.GROUND_Y);f.pos=Vector2(640+gap/2*dir,340 if air else Game.GROUND_Y)
	s.facing=dir;f.facing=-dir;f.state=Fighter.S.AIR if air else Fighter.S.IDLE
	f.vel=Vector2.ZERO;f.round_protection=0;f.phase_protection=0;f.invuln=0;f.combo_taken=0
	s.sync_node();f.sync_node()
	return [s,f]
func _ready()->void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.random_events=false
	Game.medkits=false;Game.music_volume=0;Game.sfx_volume=0;Game.voice_volume=0
	var root:=OS.get_environment("STEVE_QA_DIR")
	var r:=CharDB.import_cha(root.path_join("Steve_original.CHA"),true)
	check("original pack imported",r.ok)
	if not r.ok:print(r);get_tree().quit(1);return
	var orig:Dictionary=r.character.duplicate(true)
	r=CharDB.import_cha(root.path_join("Steve_1_3_0_Mobs.CHA"),true)
	check("candidate CHA imported",r.ok)
	if not r.ok:print(r);get_tree().quit(1);return
	var ch:Dictionary=r.character
	check("version 1.3.0 and stats untouched",ch.version=="1.3.0" and ch.health==orig.health and ch.speed==orig.speed and ch.jump==orig.jump and ch.energy_max==orig.energy_max)
	check("base attacks unchanged",ch.slots==orig.slots and near(ch.slots.ataque_3.damage[0].amount,115))
	check("totem and scripts unchanged",ch.revive==orig.revive and ch.scripts==orig.scripts and ch.sounds==orig.sounds)
	var p:Dictionary=ch.phases.creative;var old:Dictionary=orig.phases.creative
	check("phase duration flight speed unchanged",p.duration==old.duration and p.flight==old.flight and p.speed==old.speed)
	check("obsidian apple shield unchanged",p.slots.ataque_1==old.slots.ataque_1 and p.slots.ulti==old.slots.ulti and p.slots.escudo==old.slots.escudo)
	var storm:Dictionary=p.slots.ataque_3
	check("lightning authored exactly one 200 electric",storm.spawn.targeted_strike and storm.spawn.count==1 and storm.spawn.max_alive==1 and storm.max_hits==1 and near(storm.damage[0].amount,200) and storm.damage[0].type=="electric")
	check("growth evaluator budget exactly 200",near(SaitamaGrowth.move_potential(storm,"ataque_3",{}),200))
	check("rare ordered mob trio shared cap",p.slots.ataque_2.cycle.size()==3 and p.slots.ataque_2.cycle_mode=="ordered_bonus" and near(p.slots.ataque_2.cycle_bonus_chance,0.05) and p.slots.ataque_2.cycle.all(func(v):return v.id=="steve_mob" and v.spawn.count==1 and v.spawn.max_alive==1 and not v.spawn.persistent))
	var prior:=CharDB._perms
	CharDB._perms=["spawn"]
	var raw:Dictionary={"kind":"spawn","damage":[{"type":"electric","amount":200}],"spawn":{"entity":"zone","targeted_strike":true,"count":1,"max_alive":1,"duration":24,"arm":8}}
	for bad in ["count","max_alive","arm","duration","targeted_strike","entity","max_hits"]:
		var invalid:=raw.duplicate(true)
		match bad:
			"count","max_alive":invalid.spawn[bad]=2
			"arm":invalid.spawn.arm=0
			"duration":invalid.spawn.duration=100
			"targeted_strike":invalid.spawn.targeted_strike="true"
			"entity":invalid.spawn.entity="trap"
			"max_hits":invalid.max_hits=2
		var errors:Array=[];CharDB._norm_attack(invalid,"ataque_3",errors)
		check("reject malformed "+bad,not errors.is_empty())
	CharDB._perms=prior
	for side in [1,2]:
		var a:=arena_new(side)
		for gap in [120.0,920.0]:
			for air in [false,true]:
				var pair:=reset_case(a,side,gap,air);var s:Fighter=pair[0];var f:Fighter=pair[1]
				var label:="side %d gap %.0f air %s"%[side,gap,str(air)]
				s.start_attack("ataque_3")
				var e:Dictionary={};var hits:=0;var dealt:=0.0;var tracked:=true;var contact:=false;var visual_once:=true;var target_at_spawn:=Vector2.ZERO
				for tick in range(100):
					var before:=f.health
					run_tick(a,side,{"move":-0.7 if side==1 else 0.7} if tick<30 else {})
					var delta:=maxf(0,before-f.health)
					if delta>0.001:hits+=1;dealt+=delta
					if a.entities.size()>1:visual_once=false
					if not a.entities.is_empty():
						var live:Dictionary=a.entities[0]
						if e.is_empty():e=live;target_at_spawn=f.hurtbox().get_center()
						if not live.get("strike_done",false):
							tracked=tracked and live.pos.distance_to(f.hurtbox().get_center())<0.01
						elif not contact:
							contact=live.pos.distance_to(f.hurtbox().get_center())<0.01
							check("strike triggered at correct age "+label,live.t==live.spec.arm)
							check("lightning visual asset "+label,live.anim!=null)
				check("one strike only "+label,hits==1 and visual_once and near(dealt,200))
				check("tracks through warning then hits current body center "+label,tracked and contact)
				check("single strike expires "+label,a.entities.is_empty())
		for parry in [false,true]:
			var pair:=reset_case(a,side,650,false);var s:Fighter=pair[0];var f:Fighter=pair[1]
			s.start_attack("ataque_3")
			var before_hp:=f.health;var before_guard:=f.guard_meter;var result:=""
			for tick in range(90):
				var hold: bool=not parry or (not a.entities.is_empty() and int(a.entities[0].t)>=int(a.entities[0].spec.arm)-2)
				var hp:=f.health;var guard:=f.guard_meter
				run_tick(a,side,{"shield":hold})
				if not a.entities.is_empty() and a.entities[0].get("strike_done",false):
					result=a.entities[0].strike_result;before_hp=hp;before_guard=guard;break
			if parry:check("parry once side "+str(side),result=="parry" and near(f.health,before_hp) and near(f.guard_meter,before_guard))
			else:
				var dmg:=Combat.compute_damage(storm.damage,f.data.resist,f.data.immune,f.data.slots.escudo,true)
				check("guard normal chip and shield side "+str(side),result=="block" and near(before_hp-f.health,dmg*.08) and near(before_guard-f.guard_meter,dmg*.6+4))
		var pair:=reset_case(a,side,600,false);var s:Fighter=pair[0];var f:Fighter=pair[1]
		s.start_attack("ataque_3")
		for tick in range(40):
			if not a.entities.is_empty():f.invuln=20
			run_tick(a,side,{})
		check("invulnerable consumes strike without retry side "+str(side),near(f.health,f.max_health) and (a.entities.is_empty() or a.entities[0].get("strike_done",false)))
		a._start_round()
		check("round clears entities side "+str(side),a.entities.is_empty())
		a.free()
	var a:=arena_new();var s:Fighter=a.f1;var f:Fighter=a.f2
	# Real cast selection on seeded RNG; no calls to the sampler directly.
	a.rng.seed=8792;s.set_phase("base",true);s.set_phase("creative",true)
	var previous:="";var normal_ok:=true;var rare:=0
	for i in range(2000):
		s.state=Fighter.S.IDLE;s.attack=null;s.start_attack("ataque_2")
		var key:=str(s.attack.visual_key)
		if key==KEYS[2]:rare+=1
		else:
			normal_ok=normal_ok and key in KEYS.slice(0,2) and (previous=="" or key!=previous)
			previous=key
	print("STEVE WARDEN empirical ",rare,"/2000")
	check("normal zombie/skeleton alternation across Warden",normal_ok)
	check("seeded probability close 5%",rare>=60 and rare<=140)
	# Find a real seed that offers all three in the first 20 casts.
	var chosen_seed:=0
	for seed_value in range(1,200):
		a.rng.seed=seed_value;s.set_phase("base",true);s.set_phase("creative",true)
		var seen:={}
		for j in range(12):
			s.state=Fighter.S.IDLE;s.attack=null;s.start_attack("ataque_2");seen[s.attack.visual_key]=true
		if seen.size()==3:chosen_seed=seed_value;break
	check("selected deterministic fixture seed",chosen_seed>0)
	a._start_round();a.phase="fight";a.rng.seed=chosen_seed;s.set_phase("base",true);s.set_phase("creative",true)
	s.pos=Vector2(250,Game.GROUND_Y);f.pos=Vector2(920,Game.GROUND_Y);s.facing=1;f.facing=-1
	var seen:={};var max_mobs:=0;var all_art:=true
	for i in range(12):
		s.state=Fighter.S.IDLE;s.attack=null;s.start_attack("ataque_2")
		var key:=str(s.attack.visual_key)
		for j in range(17):run_tick(a,1,{})
		max_mobs=maxi(max_mobs,a.entities.size())
		check("cast produces correct single family mob "+str(i),a.entities.size()==1 and a.entities[0].atk.visual_key==key and a.entities[0].atk_id=="steve_mob")
		if a.entities.size()==1:
			var e:Dictionary=a.entities[0]
			all_art=all_art and e.anim!=null
			seen[key]=e.kind
	check("real all mobs and ranged skeleton",seen.get(KEYS[0])=="summon" and seen.get(KEYS[1])=="turret" and seen.get(KEYS[2])=="summon")
	check("one active family cap and art all",max_mobs==1 and all_art)
	a._start_round();a.phase="fight"
	check("summon lifecycle reset",a.entities.is_empty())
	# Use authored skeleton from phase to prove actual turret emits custom arrow and hits.
	s.pos=Vector2(340,Game.GROUND_Y);f.pos=Vector2(580,Game.GROUND_Y);s.facing=1;f.facing=-1
	var skeleton:Dictionary=p.slots.ataque_2.cycle[1]
	a.spawn_entity(s,skeleton)
	var arrow_seen:=false;var h:=f.health
	for i in range(120):
		run_tick(a,1,{})
		for projectile in a.projectiles:
			arrow_seen=arrow_seen or (projectile.anim!=null and projectile.atk.visual_key==KEYS[1])
	check("skeleton visible arrow and real damage",arrow_seen and f.health<h)
	a._start_round();a.phase="fight"
	# AI can use long-range targeted strike in aerial and ground decision paths.
	s.pos=Vector2(130,320);f.pos=Vector2(1100,Game.GROUND_Y)
	var brain:=NpcBrain.new(21)
	check("AI recognises strike at full arena reach",brain._air_attack_fits(s,f,f.hurtbox(),s.data.slots.ataque_3,1.0))
	a.free()
	print("STEVE_LIGHTNING_MOBS_RESULT ",passes,"/",passes+failures)
	get_tree().quit(0 if failures==0 else 1)
