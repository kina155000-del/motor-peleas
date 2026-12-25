extends Node
var failures := 0
var checks := 0
var arena
var heavy: Fighter
var light: Fighter

func check(label: String, passed: bool) -> void:
	checks += 1
	print(label,": ",passed)
	if not passed: failures += 1

func _json(zip:ZIPPacker,path:String,d:Dictionary) -> void:
	zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()

func _fixture(id:String, mass, resist) -> String:
	var path:="user://"+id+".CHA"
	var zip:=ZIPPacker.new()
	if zip.open(path)!=OK:return ""
	var c:={"name":"Mass Fixture","visual_mode":"stickman","color":"#aaf5ab",
		"stats":{"health":3000,"width":140,"height":260,"speed":3,"jump":12,"energy_max":100,"body_mass":mass,"knockback_resist":resist},
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"},
		"phases":[{"id":"bigger","name":"Bigger","stats":{"height":270}},{"id":"light","name":"Light","stats":{"body_mass":2,"knockback_resist":0.1}}]}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var f:="attacks/"+str(slot)+".json"
		c.slots[slot]=f
		_json(zip,f,{"id":slot,"name":slot,"kind":"melee","startup":8,"active":4,"recovery":12,"cost":0,"gain":0,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":12,"y":-150,"w":80,"h":80},"knockback":{"x":20,"y":-6}})
	_json(zip,"manifest.json",{"id":id,"name":"Mass Fixture","version":"1.0","author":"Fight Clash","api_version":1,"permissions":["phase"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":150,"regen":0.4,"mitigation":0.5})
	var portrait:=Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#aaf5ab"))
	zip.start_file("assets/portrait.png");zip.write_file(portrait.save_png_to_buffer());zip.close_file();zip.close()
	return path

func _reset() -> void:
	arena._start_round();arena.phase="fight"

func _step(a:Dictionary={},b:Dictionary={}) -> void:
	arena.f1.record_input(a);arena.f2.record_input(b);arena._fight_tick(a,b)

func _assign_mass(actor:Fighter,mass:float,resist:float) -> void:
	actor.data=actor.data.duplicate(true)
	actor.data.body_mass=mass
	actor.data.knockback_resist=resist

func _spacing() -> float:
	return (arena.f1.data.w+arena.f2.data.w)*0.45

func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.stage_id="arena";Game.mode="versus"
	var invalid:=CharDB.inspect_cha(_fixture("body_mass_invalid_a",9.0,0.55))
	check("mass out of bounds rejected",not invalid.ok and "body_mass" in str(invalid.error))
	invalid=CharDB.inspect_cha(_fixture("body_mass_invalid_b",4.0,0.7))
	check("resistance out of bounds rejected",not invalid.ok and "knockback_resist" in str(invalid.error))
	var c:=CharDB.import_cha(_fixture("body_mass_fixture",4.0,0.55))
	check("actual CHA imports without warnings",c.ok and c.warnings.is_empty())
	if not c.ok:
		print(c.error);get_tree().quit(1);return
	check("stats normalized",is_equal_approx(c.character.body_mass,4.0) and is_equal_approx(c.character.knockback_resist,0.55))
	Game.p1_id=c.character.id;Game.p2_id="palito"
	arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false)
	heavy=arena.f1;light=arena.f2
	check("legacy character keeps 1.0/0.0",is_equal_approx(light.data.body_mass,1.0) and is_zero_approx(light.data.knockback_resist))
	_reset()
	check("phase inherits mass and resistance",heavy.set_phase("bigger") and heavy.data.body_mass==4.0 and is_equal_approx(heavy.data.knockback_resist,0.55))
	check("phase can override mass/resistance",heavy.set_phase("light") and heavy.data.body_mass==2.0 and is_equal_approx(heavy.data.knockback_resist,0.1))
	check("return to base restores physical stats",heavy.set_phase("base") and heavy.data.body_mass==4.0 and is_equal_approx(heavy.data.knockback_resist,0.55))
	# Off-centre overlap without walls: displacement is inverse to mass.
	for dir in [-1,1]:
		_reset()
		heavy.pos=Vector2(600,Game.GROUND_Y);light.pos=Vector2(600+40*dir,Game.GROUND_Y)
		var overlap:=_spacing()-40
		arena._separate()
		check("weighted overlap splits 1:4 dir "+str(dir),is_equal_approx(absf(heavy.pos.x-600),overlap*0.2) and is_equal_approx(absf(light.pos.x-(600+40*dir)),overlap*0.8))
	# Simulate both sides and both player slots when walking out of the wall.
	for heavy_index in [1,2]:
		for direction in [-1,1]:
			_reset()
			var big: Fighter=arena.f1 if heavy_index==1 else arena.f2
			var small: Fighter=arena.f2 if heavy_index==1 else arena.f1
			_assign_mass(big,4.0,0.55);_assign_mass(small,1.0,0.0)
			var wall:=Game.STAGE_LEFT if direction==1 else Game.STAGE_RIGHT
			big.pos=Vector2(wall,Game.GROUND_Y)
			small.pos=Vector2(wall+direction*_spacing(),Game.GROUND_Y)
			var before:=big.pos.x
			var pressing:Dictionary={"move":float(direction)}
			var opposing:Dictionary={"move":-float(direction)}
			for i in 12:
				_step(pressing if heavy_index==1 else opposing, opposing if heavy_index==1 else pressing)
			check("heavy escapes pressured wall J%d dir %d"%[heavy_index,direction],(big.pos.x-before)*direction>25.0 and is_equal_approx(absf(small.pos.x-big.pos.x),_spacing()))
	# Equal masses continue to split evenly, original mass=1 and custom=4.
	for mass in [1.0,4.0]:
		_reset();_assign_mass(heavy,mass,0.0);_assign_mass(light,mass,0.0)
		heavy.pos=Vector2(600,Game.GROUND_Y);light.pos=Vector2(640,Game.GROUND_Y)
		var half:=(_spacing()-40)*0.5
		arena._separate()
		check("equal mass retains half separation "+str(mass),is_equal_approx(heavy.pos.x,600-half) and is_equal_approx(light.pos.x,640+half))
	# Clamp at stage edge; residual is assigned to the fighter with room.
	_reset()
	heavy.pos=Vector2(Game.STAGE_LEFT,Game.GROUND_Y);light.pos=heavy.pos+Vector2(5,0)
	arena._separate()
	check("wall clamp reallocates overlap",heavy.pos.x==Game.STAGE_LEFT and is_equal_approx(light.pos.x-heavy.pos.x,_spacing()))
	# Anchored defense outweighs body mass, including when lighter blocks a heavy.
	_reset();light.data=light.data.duplicate(true);light.data.slots.escudo.anchor=true
	heavy.pos=Vector2(600,Game.GROUND_Y);light.pos=Vector2(620,Game.GROUND_Y)
	light.state=Fighter.S.GUARD
	var anchor:=light.pos
	arena._separate()
	check("light anchored guard remains immovable despite mass difference",light.pos==anchor and is_equal_approx(light.pos.x-heavy.pos.x,_spacing()))
	# Solid blocks remain solid: when light cannot move into a wall, the
	# other body may have to yield; nobody tunnels or teleports.
	_reset()
	heavy.pos=Vector2(600,Game.GROUND_Y);light.pos=Vector2(660,Game.GROUND_Y)
	var obstacle:Dictionary={"seq":111,"kind":"barrier","owner":heavy,"hp":100.0,"life":120,"solid":true,"pos":Vector2(708,Game.GROUND_Y),"w":30.0,"h":260.0}
	arena.entities.append(obstacle)
	arena._separate()
	check("weighted separation respects solid",not arena.entity_rect(obstacle).intersects(light.hurtbox()) and not arena.entity_rect(obstacle).intersects(heavy.hurtbox()))
	arena.entities.clear()
	# Ordinary contact reduces horizontal impulse only; actual damage and
	# vertical launch, hitstun and all explicit scripted impulses survive.
	_reset()
	var a:Dictionary=heavy.data.slots.ataque_1.duplicate(true)
	a.knockback=Vector2(20,-6);a.damage=[{"type":"physical","amount":40}]
	var hp:=heavy.health
	var hp2:=light.health
	check("normal contact heavy",arena._apply_hit(light,heavy,a,-1,false)=="hit")
	var stunned:=heavy.stun
	check("heavy horizontal impulse reduced 55%, vertical unchanged",is_equal_approx(heavy.vel.x,-9.0) and is_equal_approx(heavy.vel.y,-6.0) and is_equal_approx(hp-heavy.health,40.0))
	check("normal contact light",arena._apply_hit(heavy,light,a,1,false)=="hit")
	check("legacy impulse/damage/stun unchanged",is_equal_approx(light.vel.x,20.0) and is_equal_approx(light.vel.y,-6.0) and is_equal_approx(hp2-light.health,40.0) and light.stun==stunned)
	heavy.start_hit(14,Vector2(20,-6))
	check("scripted explicit impulse not modified",heavy.vel==Vector2(20,-6))
	_reset()
	var grab:Dictionary=a.duplicate(true)
	grab.arc_slam={"frames":28}
	arena._apply_hit(light,heavy,grab,-1,false)
	check("grab finish preserves authored trajectory",heavy.vel==Vector2(-20,-6))
	print("BODY MASS CHECKS ",checks)
	print("BODY MASS FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
