extends Node
var checks := 0
var failures := 0
var arena
var source: Fighter
var target: Fighter

func check(label: String, success: bool) -> void:
	checks += 1
	print(label, ": ", success)
	if not success: failures += 1

func _move(slot: String) -> Dictionary:
	var a := {"id":slot,"kind":"melee","startup":4,"active":27,"recovery":9,"cost":0,"gain":0,"cooldown":30,
		"damage":[{"type":"physical","amount":120}],"hitbox":{"x":15,"y":-135,"w":75,"h":75},
		"hitstop":0,"hitstun":12,"knockback":{"x":0,"y":0},"lunge":16.5,"max_hits":1}
	if slot != "ataque_1": a.air_lunge = true
	if slot in ["ataque_3","ulti"]: a.lunge_stop_on_hit = true
	return a

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path); zip.write_file(JSON.stringify(d).to_utf8_buffer()); zip.close_file()

func _fixture() -> String:
	var path := "user://air_lunge_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK: return ""
	var c := {"name":"Lunge Fixture","visual_mode":"stickman","flight":true,"color":"#aaf5ab",
		"stats":{"health":3000,"width":56,"height":166,"speed":5,"jump":12,"energy_max":100},
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"}}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var f := "attacks/"+str(slot)+".json"
		c.slots[slot]=f
		_json(zip,f,_move(slot))
	_json(zip,"manifest.json",{"id":"air_lunge_fixture","name":"Lunge Fixture","version":"1.0","author":"Fight Clash","api_version":1,"permissions":["movement"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":250,"regen":0.4,"mitigation":0.8,"parry_window":2})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#aaf5ab"))
	zip.start_file("assets/portrait.png");zip.write_file(portrait.save_png_to_buffer());zip.close_file();zip.close()
	return path

func _reset(direction: int, airborne: bool, distance: float = 320.0) -> void:
	arena._start_round();arena.phase = "fight"
	source = arena.f1
	target = arena.f2
	var y := 390.0 if airborne else Game.GROUND_Y
	source.pos = Vector2(640 - distance * direction * 0.5,y)
	target.pos = Vector2(640 + distance * direction * 0.5,y)
	source.facing = direction
	target.facing = -direction
	source.flying = airborne
	target.flying = airborne
	if airborne:
		source.state=Fighter.S.AIR
		target.state=Fighter.S.AIR
	source.sync_node();target.sync_node()

func _step(a: Dictionary={},b: Dictionary={}) -> void:
	source.record_input(a);target.record_input(b);arena._fight_tick(a,b)

func _ready() -> void:
	Game.show_vs_intro=false; Game.announcer=false;Game.unlimited_time=true;Game.mode="versus";Game.stage_id="arena"
	var errors: Array = []
	var old := CharDB._norm_attack(_move("ataque_1"),"ataque_1",errors)
	check("legacy no keys",errors.is_empty() and not old.has("air_lunge") and not old.has("lunge_stop_on_hit"))
	var move := CharDB._norm_attack(_move("ulti"),"ulti",errors)
	check("normalized both flags",errors.is_empty() and move.air_lunge and move.lunge_stop_on_hit)
	for key in ["air_lunge","lunge_stop_on_hit"]:
		for value in [2,"yes",null]:
			var raw:=_move("ulti");raw[key]=value
			errors.clear();CharDB._norm_attack(raw,"ulti",errors)
			check("strict bool "+key+str(value),not errors.is_empty())
	for invalid in [{"lunge":0},{"kind":"spawn"},{"beam":true},{"arc_slam":{}}]:
		var raw:=_move("ulti");raw.merge(invalid,true)
		errors.clear();CharDB._norm_attack(raw,"ulti",errors)
		check("reject incompatible flags "+str(invalid),not errors.is_empty())
	var c := CharDB.import_cha(_fixture())
	check("real package imports", c.ok and c.warnings.is_empty())
	if not c.ok:
		print(c.error);get_tree().quit(1);return
	Game.p1_id=c.character.id;Game.p2_id=c.character.id
	arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false)
	for direction in [-1,1]:
		for airborne in [false,true]:
			var suffix:=str(direction)+"/"+str(airborne)
			for guarded in [false,true]:
				_reset(direction,airborne)
				if guarded:
					for i in range(8): _step({},{"shield":true})
				var hp:=target.health
				var start:=source.pos
				source.start_attack("ulti")
				for i in range(4): _step({},{"shield":guarded})
				check("no lunge in preparation "+suffix,is_equal_approx(source.pos.x,start.x))
				_step({},{"shield":guarded})
				check("first advance 16.5 "+suffix,is_equal_approx((source.pos.x-start.x)*direction,16.5))
				if airborne: check("no altitude jump",source.pos.y==start.y)
				var reached:=false
				var contact:=source.pos.x
				for i in range(30):
					_step({},{"shield":guarded})
					if source.atk_connected:
						reached=true;contact=source.pos.x;break
				check("normal contact "+suffix+str(guarded),reached and source.atk_hits==1)
				check("does not pass opponent "+suffix, (target.pos.x-source.pos.x)*direction > 0.0)
				check("normal guard or damage", target.health > hp-20 if guarded else target.health<hp-80)
				for i in range(5): _step({},{"shield":guarded})
				check("stops at contact "+suffix+str(guarded),absf(source.pos.x-contact)<0.1)
				check("same attack, not grab "+suffix, source._carry==0 and source.atk_hits==1)
			_reset(direction,airborne,740.0)
			var start:=source.pos
			source.start_attack("ulti")
			for i in range(4): _step()
			for i in range(27): _step()
			check("miss moves through all active frames "+suffix,not source.atk_connected and is_equal_approx((source.pos.x-start.x)*direction,27*16.5))
			check("miss no damage "+suffix,target.health==target.max_health)
		_reset(direction,true,740.0)
		var start:=source.pos
		source.start_attack("ataque_1")
		for i in range(4): _step()
		_step()
		check("legacy flight stays manual "+str(direction),source.pos==start)
		_step({"move":float(direction),"vertical":-1.0})
		check("legacy controls remain "+str(direction),(source.pos.x-start.x)*direction>0 and source.pos.y<start.y)
		_reset(direction,true,740.0)
		source.start_attack("ataque_3")
		for i in range(5): _step()
		var prior:=source.pos
		_step({"move":-float(direction),"vertical":-1.0})
		check("active lunge beats contrary manual input "+str(direction),is_equal_approx((source.pos.x-prior.x)*direction,16.5) and source.pos.y==prior.y)
		for i in range(26): _step()
		prior=source.pos
		_step({"move":-float(direction),"vertical":-1.0})
		check("recover manual flight "+str(direction),(source.pos.x-prior.x)*direction<0 and source.pos.y<prior.y)
		_reset(direction,true)
		source.start_attack("ulti")
		for i in range(5): _step()
		source.start_hit(20,Vector2(-direction*3,-2))
		prior=source.pos
		_step()
		check("hit interruption clears lunge "+str(direction),source.attack==null and source.state==Fighter.S.HIT and (source.pos.x-prior.x)*direction<=0)
		_reset(direction,true)
		source.start_attack("ulti")
		for i in range(5): _step()
		source.health=0;source.ko(-direction)
		_step()
		check("KO no active lunge "+str(direction),source.state==Fighter.S.KO and not source.is_active())
		_reset(direction,false,740.0)
		start=source.pos
		source.start_attack("ataque_1")
		for i in range(5): _step()
		check("legacy ground lunge preserved "+str(direction),is_equal_approx((source.pos.x-start.x)*direction,16.5))
	print("AIR LUNGE CHECKS ",checks)
	print("AIR LUNGE FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(failures)
