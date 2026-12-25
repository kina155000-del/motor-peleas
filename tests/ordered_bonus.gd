extends Node
var failures:=0
var arena
var x: Fighter
var y: Fighter
const KEYS := ["ataque_1_puno_1","ataque_1_puno_2","ataque_1_puno_3","ataque_1_puno_4","ataque_1_cuatro_punos"]

func ok(label:String,v:bool) -> void:
	print(label,": ",v)
	if not v: failures+=1

func fixture(chance:float) -> Dictionary:
	var base := {"id":"fist_0","name":"Puño 1","kind":"melee","damage":[{"type":"physical","amount":30}],
		"hitbox":{"x":0,"y":-90,"w":60,"h":45},"cost":0,"startup":8,"active":3,"recovery":10,
		"visual_key":KEYS[0],"cycle_mode":"ordered_bonus","cycle_bonus_chance":chance,"cycle":[]}
	for i in range(1,5):
		var f := base.duplicate(true)
		for key in ["cycle", "cycle_mode", "cycle_bonus_chance"]: f.erase(key)
		f.id = "fist_%d" % i
		f.name = "Puño %d" % (i+1) if i<4 else "Cuatro puños"
		f.visual_key=KEYS[i]
		f.damage[0].amount=30+10*i
		f.hitbox.w=60+10*i
		f.cost=i*3
		base.cycle.append(f)
	return base

func _reset(chance:float,seed_value:int) -> void:
	var errs:Array=[]
	x.base_data.slots.ataque_1=CharDB._norm_attack(fixture(chance),"ataque_1",errs)
	arena.rng.seed=seed_value
	x.reset_round(Vector2(500,Game.GROUND_Y),1)
	y.reset_round(Vector2(700,Game.GROUND_Y),-1)

func _cast() -> void:
	x.state=Fighter.S.IDLE
	x.energy=100.0
	x.start_attack("ataque_1")

func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true
	Game.mode="versus";Game.p1_id="palito";Game.p2_id="palito"
	arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight"
	x=arena.f1;y=arena.f2
	x.base_data=x.base_data.duplicate(true)
	y.base_data=y.base_data.duplicate(true)
	y.base_data.permissions=["phase","visual","spawn","movement","time","heal"]
	var err:Array=[]
	var raw:=fixture(0.10)
	var normalized:=CharDB._norm_attack(raw,"ataque_1",err)
	ok("five valid variants, with bonus rate",err.is_empty() and normalized.cycle.size()==5 and normalized.cycle_bonus_chance==0.10)
	var invalid:=raw.duplicate(true)
	invalid.erase("cycle_bonus_chance")
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("missing probability rejected",not err.is_empty())
	invalid=raw.duplicate(true);invalid.cycle_bonus_chance=1.2;err.clear()
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("out-of-range probability rejected",not err.is_empty())
	invalid=raw.duplicate(true);invalid.cycle_bonus_chance="0.1";err.clear()
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("nonnumeric probability rejected",not err.is_empty())
	invalid=raw.duplicate(true);invalid.cycle=invalid.cycle.slice(0,1);err.clear()
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("requires two normals plus bonus",not err.is_empty())
	invalid=raw.duplicate(true);invalid.cycle_weights=[1,1,1,1,1];err.clear()
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("ordered bonus cannot have weights",not err.is_empty())
	invalid=raw.duplicate(true);invalid.cycle_mode="ordered";err.clear()
	CharDB._norm_attack(invalid,"ataque_1",err)
	ok("probability rejected on normal ordered mode",not err.is_empty())
	_reset(0.0,777)
	var pure:=true
	for i in range(12):
		_cast()
		pure=pure and x.attack.visual_key==KEYS[i%4]
	ok("zero probability cycles only normal 1-2-3-4",pure)
	_reset(1.0,777)
	pure=true
	for i in range(8):
		_cast()
		pure=pure and x.attack.visual_key==KEYS[4] and x.data.slots.ataque_1._cycle_normal_index==0
	ok("100% bonus never advances normal cursor",pure)
	_reset(0.10,1854)
	var reference:=RandomNumberGenerator.new()
	reference.seed=1854
	var target:=0
	var bonuses:=0
	var normals:=0
	var matches:=true
	var stable:=true
	var repeated:=false
	var prev:=-1
	for i in range(1500):
		var roll:=reference.randf()
		var expected:=4 if roll<0.10 else target
		var offered:Dictionary=x.data.slots.ataque_1
		var rng_state:int=arena.rng.state
		x.energy=0
		var allowed:=x.can_use("ataque_1")
		var reach:=x.reach("ataque_1")
		stable=stable and arena.rng.state==rng_state and x.data.slots.ataque_1.id==offered.id and allowed==(float(offered.cost)==0) and reach==offered.hitbox.position.x+offered.hitbox.size.x
		_cast()
		matches=matches and x.attack.visual_key==KEYS[expected] and x.last_cycle_attack.visual_key==KEYS[expected] and x.attack.id==offered.id and not x.attack.has("cycle_bonus_chance") and not x.attack.has("_cycle_normal_index")
		if expected==4:
			bonuses+=1;repeated=repeated or prev==4
		else:
			normals+=1;target=(target+1)%4
		prev=expected
	ok("exact seeded independent 10% draws and ordered normal cursor",matches and normals+bonuses==1500 and bonuses>100 and bonuses<200 and repeated)
	ok("can_use/AI reach do not roll or advance the offer",stable)
	ok("base definitions stay immutable",x.base_data.slots.ataque_1.visual_key==KEYS[0] and x.base_data.slots.ataque_1.cycle[4].damage[0].amount==70)
	_reset(0.10,1854)
	reference.seed=1854
	_cast()
	ok("round reset returns to initial normal/bonus offer",x.attack.visual_key==(KEYS[4] if reference.randf()<0.1 else KEYS[0]))
	var last_key:=str(x.attack.visual_key)
	ok("copy last attack variant",y.copy_skill_from(x,"ataque_2",60) and y.data.slots.ataque_2.visual_key==last_key and not y.data.slots.ataque_2.has("cycle") and not y.data.slots.ataque_2.has("cycle_bonus_chance"))
	y.restore_copied_skill()
	var next_key:=str(x.data.slots.ataque_1.visual_key)
	ok("random copy captures offered attack only",y.copy_random_from(x,"ataque_2",{"duration":1800,"head":false},"ataque_1") and y.data.slots.ataque_2.visual_key==next_key and not y.data.slots.ataque_2.has("_cycle_normal_index"))
	y.restore_copied_skill()
	ok("full mirror preserves cycle and independent normal cursor",y.begin_mirror(x,1.15) and y.data.slots.ataque_1.cycle_mode=="ordered_bonus" and y.data.slots.ataque_1.cycle_bonus_chance==0.10 and y.data.slots.ataque_1._cycle_normal_index==0 and is_equal_approx(y.data.slots.ataque_1.cycle[4].damage[0].amount,80.5))
	y._clear_mirror()
	# Verify variant-specific runtime event routing, including phase override/fallback.
	x.sounds={}
	var clip:=AudioStreamWAV.new()
	var alt:=AudioStreamWAV.new()
	x.sounds["ataque_1"]=[alt]
	var routed:=true
	for key in KEYS:
		x.sounds[key]=[clip]
		routed=routed and arena._event_sounds(x,"ataque_1",key).ataque_1[0]==clip
		x.sounds.erase(key)
		routed=routed and arena._event_sounds(x,"ataque_1",key).ataque_1[0]==alt
	ok("five audio events use exact attack clip and generic fallback",routed)
	print("ORDERED BONUS FAILS ",failures)
	x.sounds.clear()
	clip=null;alt=null
	x.attack=null;y.attack=null
	arena.queue_free();await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
