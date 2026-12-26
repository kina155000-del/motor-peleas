extends Node
## Importa una trampa .CHA real y verifica el control a 60 Hz.
var failures := 0
var checks := 0
var arena
var source: Fighter
var target: Fighter
var web: Dictionary

func check(label:String,passed:bool) -> void:
	checks += 1
	print(label,": ",passed)
	if not passed: failures += 1

func _raw() -> Dictionary:
	return {"id":"webtrap","name":"Web trap","kind":"spawn","startup":4,"active":2,"recovery":12,"cooldown":0,
		"damage":[{"type":"physical","amount":45}],"hitstop":0,"hitstun":12,"knockback":{"x":12,"y":-6},
		"effects":[{"type":"webbed","duration":180,"strength":1}],
		"spawn":{"entity":"trap","duration":300,"x":200,"w":100,"h":140,"hp":100,"arm":1,"max_alive":1}}

func _json(zip:ZIPPacker,path:String,d:Dictionary) -> void:
	zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()

func _fixture() -> String:
	var path := "user://webbed_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path)!=OK:return ""
	var c := {"name":"Web Test","visual_mode":"stickman","color":"#f34646","stats":{"health":1000,"width":58,"height":120,"speed":5,"jump":15,"energy_max":100},
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"}}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var file := "attacks/"+str(slot)+".json"
		c.slots[slot]=file
		var attack := _raw() if slot=="ataque_3" else {"id":slot,"kind":"melee","startup":8,"active":4,"recovery":12,"cost":0,"gain":0,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":10,"y":-110,"w":80,"h":80}}
		_json(zip,file,attack)
	_json(zip,"manifest.json",{"id":"webbed_fixture","name":"Web Test","version":"1.0","author":"Fight Clash","api_version":1,"permissions":["spawn"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":150,"regen":0.4,"mitigation":0.5})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#f34646"))
	zip.start_file("assets/portrait.png");zip.write_file(portrait.save_png_to_buffer());zip.close_file()
	zip.close()
	return path

func _reset(dir:int=1) -> void:
	arena._start_round();arena.phase="fight"
	source.pos=Vector2(640-100*dir,Game.GROUND_Y);target.pos=Vector2(640+100*dir,Game.GROUND_Y)
	source.facing=dir;target.facing=-dir
	source.sync_node();target.sync_node()

func _step(a:Dictionary={},b:Dictionary={}) -> void:
	source.record_input(a);target.record_input(b);arena._fight_tick(a,b)

func _trap() -> void:
	source.start_attack("ataque_3")
	for i in range(20):
		_step()
		if target.is_webbed():return

func _contact(dir:int=1) -> String:
	return arena._apply_hit(source,target,web,dir,false)

func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.stage_id="arena";Game.mode="versus"
	var prev:=CharDB._perms
	CharDB._perms=["spawn"]
	var errors:Array=[]
	var invalid:=_raw()
	invalid.effects[0].duration=901
	CharDB._norm_attack(invalid,"ataque_3",errors)
	check("webbed duration bounded",not errors.is_empty())
	CharDB._perms=prev
	var c:=CharDB.import_cha(_fixture())
	check("actual trap CHA imports without warnings",c.ok and c.warnings.is_empty())
	if not c.ok: print(c.error);get_tree().quit(1);return
	Game.p1_id=c.character.id;Game.p2_id="palito"
	arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false)
	source=arena.f1;target=arena.f2
	web=source.data.slots.ataque_3
	check("normalized effect 180 ticks",web.effects[0].type=="webbed" and web.effects[0].duration==180)
	for dir in [-1,1]:
		_reset(dir)
		var at:=target.pos
		_trap()
		check("real trap activates in both directions "+str(dir),target.is_webbed() and target.status.webbed.t==180 and source.is_webbed()==false and target.pos==at and arena.entities.is_empty())
		check("target cannot use any attack or guard "+str(dir),not target.can_use("ataque_1") and not target.can_use("ulti") and not target.can_use("escudo"))
		var origin_tick:int=arena.tick_count
		var denied:=true
		for i in range(179):
			_step({},{"move":float(dir),"jump":true,"dash":true,"a1":true,"ulti":true,"shield":true})
			denied=denied and target.is_webbed() and target.pos==at and target.vel==Vector2.ZERO and target.attack==null and target.state!=Fighter.S.GUARD
		check("179 further combat frames exactly immobilized "+str(dir),denied and target.status.webbed.t==1 and arena.tick_count-origin_tick==179)
		_step({},{"move":float(dir)})
		check("frame180 clears status and movement resumes "+str(dir),not target.is_webbed() and arena.tick_count-origin_tick==180 and target.pos.x!=at.x)
		_step({},{"a1":true})
		check("attack usable again "+str(dir),target.state==Fighter.S.ATTACK)
	# attempts to escape through other engine APIs; only target is pinned.
	_reset();_contact()
	var anchor:=target.pos
	target.start_attack("ataque_2")
	check("direct start attack denied",target.attack==null)
	target.pos+=Vector2(30,-100);target.pos.x-=10;target.pos.y+=20
	target.vel=Vector2(40,-70);target.vel.x=40
	target.start_hit(35,Vector2(50,-50))
	var enemy_script:=ScriptRunner.new(arena,source,[],"webbed_test")
	enemy_script._do({"act":"knockback","target":"enemy","x":70.0,"y":-40.0})
	enemy_script._do({"act":"portal","target":"enemy","mode":"offset","x":200.0})
	check("external movement/knockback/portal blocked immediately",target.pos==anchor and target.vel==Vector2.ZERO and target.is_webbed())
	await get_tree().process_frame # exercise persistent net draw while status active
	source.pos=anchor+Vector2(-5,0)
	arena._separate()
	check("body collision pushes only free fighter",target.pos==anchor and absf(source.pos.x-target.pos.x)>20.0)
	var npc_barrier:Dictionary={"kind":"barrier","pos":anchor,"w":100.0,"h":100.0}
	arena._tick_barrier(npc_barrier,target)
	check("barrier cannot push trapped fighter",target.pos==anchor)
	var hp:=target.health
	var ordinary:Dictionary=source.data.slots.ataque_1.duplicate(true)
	arena._apply_hit(source,target,ordinary,1,false)
	check("ordinary damage still applies during web",target.health<hp and target.pos==anchor and target.is_webbed())
	var src_at:=source.pos
	arena.hitstop=0
	_step({"move":-1.0})
	check("attacker remains mobile",source.pos.x<src_at.x and target.pos==anchor)
	# Refresh not additive, protection checks, cleanse/dispel interactions.
	_reset();_contact()
	for i in range(120):_step()
	check("timer advanced before refresh",target.status.webbed.t==60)
	arena._apply_hit(source,target,web,1,false)
	check("successful second contact refreshes 180, not additive",target.status.webbed.t==180)
	target.add_status("slow",70,0.30)
	for i in range(60):_step()
	check("other status timer continues",target.is_webbed() and target.status.slow.t==10 and target.status.webbed.t==120)
	target.add_status("cleanse",1,1)
	check("cleanse releases net and slow",not target.is_webbed() and not target.status.has("slow"))
	_reset()
	target.add_status("ward",200,1)
	hp=target.health
	_contact()
	check("ward prevents immobilization but not ordinary damage",not target.is_webbed() and target.health<hp)
	_reset()
	target.add_status("immune",200,1)
	_contact()
	check("immune status prevents immobilization",not target.is_webbed())
	_reset()
	target.round_protection=20
	hp=target.health
	check("round protection blocks entire contact",_contact()=="immune" and not target.is_webbed() and hp==target.health)
	_reset()
	target.add_status("webbed",180,1)
	target.add_status("dispel",1,1)
	check("dispel negative status releases web",not target.is_webbed())
	_reset()
	_step({},{"shield":true})
	for i in range(10):_step({},{"shield":true})
	check("ordinary guard blocks trap effect",_contact()=="block" and not target.is_webbed())
	_reset()
	_step({},{"shield":true})
	check("parry blocks effect",_contact()=="parry" and not target.is_webbed())
	# A character in flight/air falls without lateral escape or flying input.
	_reset()
	target.data=target.data.duplicate(true);target.data.flight=true
	target.pos=Vector2(target.pos.x,Game.GROUND_Y-180)
	target.flying=true;target.state=Fighter.S.AIR;target.vel=Vector2(4,-8)
	var initial:=target.pos
	_contact()
	check("flying and upwards impulse cancelled",target.is_webbed() and not target.flying and target.vel==Vector2.ZERO)
	var no_side:=true
	for i in range(45):
		_step({},{"move":-1.0,"jump":true,"down":true,"dash":true})
		no_side=no_side and is_equal_approx(target.pos.x,initial.x) and not target.flying
	check("webbed airborne falls safely to floor",no_side and is_equal_approx(target.pos.y,Game.GROUND_Y) and target.is_webbed())
	# Status interrupts even direct active carry, and cannot be grabbed while webbed.
	_reset()
	target.start_attack("ataque_2");target._carry=1
	_contact()
	check("active attack and carry cancelled",target.is_webbed() and target.attack==null and target._carry==0)
	var grab:Dictionary=ordinary.duplicate(true)
	grab.arc_slam={"frames":28}
	source.data=source.data.duplicate(true);source.data.slots.ataque_2=grab
	source.start_attack("ataque_2")
	anchor=target.pos
	arena._apply_hit(source,target,source.attack,1,true)
	check("grab does not carry immobilized target",source._carry==0 and target.pos==anchor)
	_reset();_contact()
	var before:int=target.status.webbed.t
	arena.hitstop=2
	_step();_step()
	check("hitstop suspends combat countdown",target.status.webbed.t==before)
	target.ko(1)
	check("KO clears webbed status and unlocks position",not target.is_webbed() and not target.status.has("webbed"))
	_reset();_contact()
	target.reset_round(Vector2(1000,Game.GROUND_Y),-1)
	check("round reset clears web before reposition",not target.status.has("webbed") and target.pos.x==1000)
	_reset();_contact()
	target.begin_defeat_pose()
	check("defeat by timeout clears web",not target.status.has("webbed"))
	print("WEBBED CHECKS ",checks)
	print("WEBBED FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
