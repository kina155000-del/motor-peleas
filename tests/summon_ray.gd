extends Node
var failures:=0
func ok(label:String,v:bool):
	print(label,": ",v)
	if not v:failures+=1
func _ready():
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true
	var prior:=CharDB._perms;CharDB._perms=["spawn"]
	var raw:Dictionary={"kind":"spawn","id":"ray_summon","damage":[{"type":"energy","amount":32}],"gain":0,"hitstun":10,"hitstop":0,"spawn":{"entity":"summon","persistent":true,"hp":500,"w":100,"h":110,"x":120,"range":850,"interval":15,"arm":20,"max_alive":1,"count":1,"ray":{"charge":24,"duration":120,"cooldown":65,"width":14,"origin_x":48,"origin_y":-64}}}
	var err:Array=[]
	var attack:=CharDB._norm_attack(raw,"ulti",err)
	ok("valid beam summon",err.is_empty() and attack.spawn.ray.duration==120)
	var bad:=raw.duplicate(true)
	bad.spawn.fighter_ai=true
	CharDB._norm_attack(bad,"ulti",err)
	ok("beam cannot coexist with melee pilot",not err.is_empty())
	CharDB._perms=prior
	Game.mode="versus";Game.p1_id="palito";Game.p2_id="palito"
	var a=load("res://scripts/fight_screen.gd").new()
	add_child(a);a.set_physics_process(false);a.phase="fight"
	var x:Fighter=a.f1;var y:Fighter=a.f2
	for dir in [-1,1]:
		a._start_round();a.phase="fight"
		x.pos=Vector2(640-230*dir,Game.GROUND_Y);y.pos=Vector2(640+230*dir,Game.GROUND_Y)
		x.facing=dir;y.facing=-dir
		a.spawn_entity(x,attack)
		var e:Dictionary=a.entities.back()
		a.spawn_entity(x,attack)
		ok("one persistent 500 HP ally",a.entities.size()==1 and e.hp==500)
		var visible:=0
		var hits:=0
		for i in range(220):
			var hp:=y.health
			a.tick_count+=1;a._tick_entities()
			if e.get("ray_visible",false):
				visible+=1
				if y.health<hp:hits+=1
			elif visible>0:break
		ok("continuous 120 ticks, eight damage pulses "+str(dir),visible==120 and hits==8)
		ok("ray goes toward opponent",signf(e.ray_end.x-e.ray_start.x)==dir)
		a._damage_entity(e,500);a._tick_entities()
		ok("summon can be destroyed",a.entities.is_empty())
	# A solid block intercepts damage before the enemy.
	a._start_round();a.phase="fight"
	x.pos=Vector2(300,Game.GROUND_Y);y.pos=Vector2(850,Game.GROUND_Y);x.facing=1;y.facing=-1
	a.spawn_entity(x,attack);var god:Dictionary=a.entities.back()
	CharDB._perms=["spawn"];err.clear()
	var block:=CharDB._norm_attack({"id":"block","kind":"spawn","damage":[{"type":"blunt","amount":0}],"spawn":{"entity":"barrier","persistent":true,"solid":true,"hp":500,"x":300,"w":40,"h":140,"duration":900}},"ataque_3",err)
	CharDB._perms=prior
	a.spawn_entity(y,block)
	var wall:Dictionary=a.entities.back();wall.pos=Vector2(630,Game.GROUND_Y)
	var hp:=y.health
	for i in range(75):a.tick_count+=1;a._tick_entities()
	ok("solid block intercepts beam",wall.hp<500 and y.health==hp)
	# Reflection captures immediately and returns to the summon's body, not owner.
	a._start_round();a.phase="fight"
	x.pos=Vector2(300,Game.GROUND_Y);y.pos=Vector2(830,Game.GROUND_Y);x.facing=1;y.facing=-1
	a.spawn_entity(x,attack);god=a.entities.back()
	y.data=y.data.duplicate(true)
	y.data.slots.escudo=CharDB._norm_guard({"reflect_energy":true,"reflect_damage_mult":0.25,"reflect_delay_ticks":6,"reflect_angle_degrees":0,"meter":150},"escudo",[])
	y.guard_meter=150;y.state=Fighter.S.GUARD;y.guard_frames=20
	hp=y.health;var owner_hp:=x.health
	for i in range(100):
		a.tick_count+=1;a._tick_entities()
		if a.pending_reflected_beams.size()>0:break
	ok("reflect captures energy, no damage yet",a.pending_reflected_beams.size()==1 and god.hp==500 and y.health==hp)
	for i in range(5):a.tick_count+=1;a._tick_pending_reflected_beams()
	ok("delay first five ticks",god.hp==500)
	a.tick_count+=1;a._tick_pending_reflected_beams()
	ok("sixth tick reflects quarter damage into Godzilla only",is_equal_approx(god.hp,492.0) and x.health==owner_hp)
	a._start_round()
	ok("round reset clears ray and pending reflection",a.entities.is_empty() and a.pending_reflected_beams.is_empty())
	# Hybrid behavior: seek real hurtbox parts, prioritize the ray, and perform
	# weak physical attacks only in its existing cooldown. No extra ray delay.
	CharDB._perms=["spawn"];err.clear()
	var hybrid_raw:=raw.duplicate(true)
	hybrid_raw.spawn.ray.min_distance=80
	hybrid_raw.spawn.ray.melee={"damage":12,"reach":18,"frames":18,"interval":40}
	var hybrid:=CharDB._norm_attack(hybrid_raw,"ulti",err)
	ok("valid hybrid ray and melee",err.is_empty() and hybrid.spawn.ray.melee.damage==12)
	var malformed:=hybrid_raw.duplicate(true)
	malformed.spawn.ray.melee.damage=10000
	CharDB._norm_attack(malformed,"ulti",err)
	ok("melee damage constrained",not err.is_empty())
	CharDB._perms=prior
	for dir in [-1,1]:
		a._start_round();a.phase="fight";a.hitstop=0
		x.pos=Vector2(640-240*dir,Game.GROUND_Y);y.pos=Vector2(640+240*dir,Game.GROUND_Y)
		x.facing=dir;y.facing=-dir
		a.spawn_entity(x,hybrid)
		var h:Dictionary=a.entities.back()
		var visible:=0
		var first_hit:=false
		for i in range(260):
			var before:=y.health
			a.tick_count+=1;a._tick_entities()
			if h.get("ray_visible",false):
				visible+=1
				first_hit=first_hit or y.health<before
				if visible==120:break
		ok("hybrid fires first, continuously "+str(dir),visible==120 and first_hit and not h.has("ray_melee_remaining"))
		# Put opponent in melee range during existing cooldown.
		y.pos=h.pos+Vector2(50*dir,0)
		y.combo_taken=0;y.state=Fighter.S.IDLE
		var melee_hits:=0
		var damage:=0.0
		var elapsed:=0
		var second_ray:=false
		for i in range(100):
			var before:=y.health
			var cooldown:bool=h.ray_mode=="cooldown"
			a.tick_count+=1;a._tick_entities();elapsed+=1
			if h.get("ray_visible",false):
				second_ray=true;break
			if cooldown and y.health<before:
				melee_hits+=1;damage+=before-y.health
		ok("two distinct weak melee swings "+str(dir),melee_hits==2 and damage>0 and damage<=24.01 and h.get("ray_melee_alt",false))
		ok("melee never delays next ray "+str(dir),second_ray and elapsed==88)
		ok("muzzle never fires backward "+str(dir),(h.ray_end.x-h.ray_start.x)*dir>=0)
		# Jump and cross to the other side while the ray is still active.
		y.pos=h.pos+Vector2(-220*dir,-180);y.state=Fighter.S.IDLE
		a.tick_count+=1;a._tick_entities()
		ok("tracks airborne target on opposite side "+str(dir),h.dir==-dir and (h.ray_end.x-h.ray_start.x)*dir<0 and h.ray_end.y<h.ray_start.y and h.ray_contact)
		# Modular target has separated parts; never aim into the union's empty center.
		y.data=y.data.duplicate(true)
		y.data.hurtboxes=[{"x":-18,"y":-132,"w":36,"h":24},{"x":-18,"y":-24,"w":36,"h":24}]
		y.pos=h.pos+Vector2(-210*dir,0)
		a.tick_count+=1;a._tick_entities()
		ok("ray hits real modular hurtbox "+str(dir),h.ray_contact)
		y.data.hurtboxes=[]
	a._start_round()
	# All lightweight companions share NpcBrain even if older packages omit ai.
	CharDB._perms=["spawn"];err.clear()
	var vanilla_raw:=raw.duplicate(true)
	vanilla_raw.id="default_companion"
	vanilla_raw.spawn.erase("ray")
	vanilla_raw.spawn.arm=0
	var vanilla:=CharDB._norm_attack(vanilla_raw,"ulti",err)
	ok("old package gets default engine AI",err.is_empty() and vanilla.spawn.ai.mode=="engine" and vanilla.spawn.ai.rules.is_empty())
	var custom_raw:=vanilla_raw.duplicate(true)
	custom_raw.id="custom_companion"
	custom_raw.spawn.ai={"mode":"custom","target":"fighter","rules":[{"when":"near","distance":100,"action":"retreat"},{"when":"always","action":"wait"}]}
	var custom:=CharDB._norm_attack(custom_raw,"ulti",err)
	ok("valid custom package profile",err.is_empty() and custom.spawn.ai.rules.size()==2 and custom.spawn.ai.target=="fighter")
	var invalid:=custom_raw.duplicate(true)
	invalid.spawn.ai.rules=[{"when":"always","action":"execute_code"}]
	CharDB._norm_attack(invalid,"ulti",err)
	ok("custom AI rejects arbitrary actions",not err.is_empty())
	CharDB._perms=prior
	a._start_round();a.phase="fight"
	x.pos=Vector2(250,Game.GROUND_Y);y.pos=Vector2(1000,Game.GROUND_Y);x.facing=1;y.facing=-1
	a.spawn_entity(x,vanilla);a.spawn_entity(x,custom)
	var engine_ally:Dictionary=a.entities[0]
	var custom_ally:Dictionary=a.entities[1]
	var engine_start:Vector2=engine_ally.pos
	var custom_start:Vector2=custom_ally.pos
	for i in range(12):a.tick_count+=1;a._tick_entities()
	ok("default shared brain approaches automatically",engine_ally.brain is NpcBrain and engine_ally.pos.x>engine_start.x)
	ok("custom wait overrides shared approach",custom_ally.brain is NpcBrain and custom_ally.pos==custom_start)
	y.pos=custom_ally.pos+Vector2(65,0)
	a.tick_count+=1;a._tick_entities()
	ok("custom near rule takes priority and retreats",custom_ally.pos.x<custom_start.x)
	# Target only fighter even when hostile summon is closer.
	a.spawn_entity(y,vanilla)
	var enemy_ally:Dictionary=a.entities.back()
	enemy_ally.pos=custom_ally.pos+Vector2(20,0)
	a.tick_count+=1;a._tick_entities()
	ok("custom target policy excludes hostile summons",custom_ally.target_seq==-1)
	# No profile summons still select and fight enemy companions.
	engine_ally.pos=enemy_ally.pos+Vector2(-40,0)
	engine_ally.cd=0
	a.tick_count+=1;a._tick_entities()
	ok("default AI attacks hostile companions",engine_ally.target_seq==enemy_ally.seq and enemy_ally.hp<500)
	a._start_round()
	# Custom declared rules also work with a full Fighter-backed companion.
	CharDB._perms=["spawn"];err.clear()
	var pilot_raw:=custom_raw.duplicate(true)
	pilot_raw.id="custom_pilot"
	pilot_raw.spawn.fighter_ai=true
	var pilot_attack:=CharDB._norm_attack(pilot_raw,"ulti",err)
	CharDB._perms=prior
	x.pos=Vector2(300,Game.GROUND_Y);y.pos=Vector2(1000,Game.GROUND_Y);x.facing=1;y.facing=-1
	a.spawn_entity(x,pilot_attack)
	var controlled:Dictionary=a.entities[0]
	var initial:Vector2=controlled.pos
	for i in range(12):a.tick_count+=1;a._tick_entities()
	ok("custom rule controls full pilot",err.is_empty() and controlled.has("pilot") and controlled.pos.distance_to(initial)<1.0)
	a._start_round()
	a.phase="fight"
	# Unmatched full-pilot rules preserve the actual tactical inputs,
	# including jump, not a lightweight substitute.
	CharDB._perms=["spawn"];err.clear()
	var conditional_raw:=pilot_raw.duplicate(true)
	conditional_raw.id="conditional_pilot"
	conditional_raw.spawn.ai.rules=[{"when":"low_hp","hp_ratio":0.25,"action":"retreat"}]
	var conditional:=CharDB._norm_attack(conditional_raw,"ulti",err)
	CharDB._perms=prior
	x.pos=Vector2(300,Game.GROUND_Y);y.pos=Vector2(1000,Game.GROUND_Y);x.facing=1;y.facing=-1
	a.spawn_entity(x,conditional)
	var conditional_ally:Dictionary=a.entities[0]
	conditional_ally.brain.plan="jump";conditional_ally.brain.plan_t=99
	var floor_y:float=conditional_ally.pos.y
	a.tick_count+=1;a._tick_entities()
	ok("unmatched full pilot preserves game jump",conditional_ally.pos.y<floor_y and conditional_ally.pilot.vel.y<0.0)
	conditional_ally.pilot.pos.y=floor_y;conditional_ally.pilot.vel=Vector2.ZERO
	conditional_ally.pos=conditional_ally.pilot.pos
	conditional_ally.hp=100
	conditional_ally.brain.plan="jump";conditional_ally.brain.plan_t=99
	var before_x:float=conditional_ally.pos.x
	a.tick_count+=1;a._tick_entities()
	ok("matched low-health pilot retreats instead of jumping",conditional_ally.pos.x<before_x and conditional_ally.pos.y==floor_y)
	a._start_round()
	# Finite full pilots are opt-in; no previous lightweight summon changes.
	CharDB._perms = ["spawn", "movement"]
	err.clear()
	var temp_raw := {"id":"temp_pilot", "kind":"spawn", "damage":[{"type":"slash","amount":35}],
		"spawn":{"entity":"summon","fighter_ai":true,"temporary_pilot":true,"persistent":false,
			"flight":true,"duration":120,"arm":12,"hp":300,"w":68,"h":150,"speed":6.0,"max_alive":8,"count":1}}
	var temp_fly := CharDB._norm_attack(temp_raw, "ulti", err)
	ok("temporary full flying pilot valid",err.is_empty() and temp_fly.spawn.fighter_ai and temp_fly.spawn.flight and not temp_fly.spawn.persistent)
	var invalid_temp := temp_raw.duplicate(true);invalid_temp.spawn.invulnerable = true
	err.clear();CharDB._norm_attack(invalid_temp, "ulti", err)
	ok("temporary full pilot cannot be invulnerable",not err.is_empty())
	CharDB._perms = ["spawn"];err.clear();CharDB._norm_attack(temp_raw, "ulti", err)
	ok("flying pilot requires movement permission",not err.is_empty())
	CharDB._perms = prior
	x.pos=Vector2(240,Game.GROUND_Y);y.pos=Vector2(1000,Game.GROUND_Y);x.facing=1;y.facing=-1
	for i in range(8):a.spawn_entity(x, temp_fly)
	ok("same-id max_alive cannot bypass three finite-pilot cap",a.entities.size()==3 and a.entities.all(func(e):return e.has("pilot")))
	for i in range(8):a.tick_count+=1;a._tick_entities()
	ok("emergence waits at actual floor before arming",a.entities.all(func(e):return not e.pilot.flying and e.pos.y==Game.GROUND_Y and not e.get("armed",false)))
	for i in range(12):a.tick_count+=1;a._tick_entities()
	ok("all flying pilots take off",a.entities.all(func(e):return e.pilot.flying and e.pos.y < Game.GROUND_Y-20))
	for i in range(125):a.tick_count+=1;a._tick_entities()
	ok("temporary flying pilots expire normally",a.entities.is_empty())
	a._start_round()
	x.pos=Vector2(240,Game.GROUND_Y);y.pos=Vector2(1000,Game.GROUND_Y);x.facing=1;y.facing=-1
	var variants: Array = []
	for i in range(3):
		var variant := temp_fly.duplicate(true);variant.id = "temp_" + str(i);variant.spawn.max_alive = 1;variants.append(variant)
		a.spawn_entity(x,variant)
	var first_seq: int = a.entities[0].seq
	a.spawn_entity(x,variants[0])
	ok("recast temporary ID at cap replaces only its own pilot",a.entities.size()==3 and not a.entities.any(func(e):return e.seq==first_seq))
	a._start_round()
	print("SUMMON RAY FAILS ",failures)
	a.queue_free();await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
