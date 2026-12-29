extends Node
## Choques globales de rayos: paquetes reales, reloj de simulación y geometría.
var failures := 0
var checks := 0
var arena
var source: Fighter
var target: Fighter

func check(label: String, passed: bool) -> void:
	checks += 1
	print(label, ": ", passed)
	if not passed:
		failures += 1

func _raw() -> Dictionary:
	return {"id":"atomic_beam","name":"Atomic Breath","kind":"melee","beam":true,
		"beam_config":{"origin_x":75,"origin_y":-235,"range":1400,"thickness":22,"interval":15},
		"startup":5,"active":90,"recovery":15,"max_hits":6,"rehit":15,"cost":0,"gain":0,
		"damage":[{"type":"energy","amount":30}],"knockback":{"x":0,"y":0},"hitstun":4,"hitstop":0,"color":"#24bcff"}

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()

func _fixture() -> String:
	var path := "user://beam_clash_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var c := {"name":"Beam Test","visual_mode":"stickman","color":"#0c7dff","stats":{"health":3000,"width":140,"height":260,"speed":3,"jump":12,"energy_max":100},
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"}}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var file := "attacks/"+str(slot)+".json"
		c.slots[slot] = file
		var attack := _raw() if slot == "ataque_2" else {"id":slot,"kind":"melee","startup":8,"active":4,"recovery":12,"cost":0,"gain":0,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":10,"y":-150,"w":80,"h":80}}
		_json(zip,file,attack)
	_json(zip,"manifest.json",{"id":"beam_clash_fixture","name":"Beam Test","version":"1.0","author":"Fight Clash","api_version":1,"permissions":[]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":100,"regen":0.4,"mitigation":0.5})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#0c7dff"))
	zip.start_file("assets/portrait.png");zip.write_file(portrait.save_png_to_buffer());zip.close_file()
	zip.close()
	return path

func _reset(dir: int = 1) -> void:
	arena._start_round();arena.phase = "fight"
	source.pos = Vector2(640 - 260 * dir,Game.GROUND_Y)
	target.pos = Vector2(640 + 260 * dir,Game.GROUND_Y)
	source.facing = dir;target.facing = -dir
	source.sync_node();target.sync_node()

func _step(i1: Dictionary = {}, i2: Dictionary = {}) -> void:
	source.record_input(i1);target.record_input(i2);arena._fight_tick(i1,i2)

func _start() -> void:
	source.start_attack("ataque_2")

func _first_active() -> void:
	while source.state == Fighter.S.ATTACK and source.atk_frame <= int(source.attack.startup):
		_step()


func _aim(dir: int = 1, angle: float = 0.0) -> Dictionary:
	return {"aim": Vector2(dir, angle).normalized(), "aim_stick": true, "a2_hold": true}

func _clash_step(dir: int = 1) -> void:
	_step(_aim(dir), _aim(-dir))

func _cast_pair(dir: int = 1) -> void:
	_reset(dir)
	source.start_attack("ataque_2")
	target.start_attack("ataque_2")
	for i in range(6):
		_clash_step(dir)

func _ready() -> void:
	Game.show_vs_intro = false; Game.announcer = false; Game.unlimited_time = true
	Game.mode = "versus"; Game.stage_id = "arena"
	var imported := CharDB.import_cha(_fixture())
	check("fixture real import", imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		get_tree().quit(1)
		return
	Game.p1_id = imported.character.id; Game.p2_id = imported.character.id
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena); arena.set_physics_process(false)
	source = arena.f1; target = arena.f2
	for dir in [-1, 1]:
		_cast_pair(dir)
		check("first simultaneous active frame " + str(dir), arena.beam_clash.get("ticks",0) == 1)
		check("intersection between mouths " + str(dir), absf(arena.beam_clash.get("point",Vector2.ZERO).x - 640.0) < 1.0)
		var hp1 := source.health
		var hp2 := target.health
		for i in range(298):
			_clash_step(dir)
		check("no damage for 299 consecutive ticks " + str(dir), source.health == hp1 and target.health == hp2 and arena.beam_clash.get("ticks",0) == 299)
		check("90 tick authored beam sustains only during clash " + str(dir), source.is_active() and target.is_active() and source.atk_frame == 95 and target.atk_frame == 95)
		check("both rays stop at sphere " + str(dir), arena.beam_clash_endpoint(source) == arena.beam_clash_endpoint(target) and arena.beam_clash_endpoint(source).is_finite())
		source.add_status("armor",500,0.8); target.add_status("armor",500,0.8)
		source.guard_meter = source.data.slots.escudo.meter; target.guard_meter = target.data.slots.escudo.meter
		_clash_step(dir)
		check("equal-distance 500 each at tick 300 ignores armor " + str(dir), is_equal_approx(hp1 - source.health,500.0) and is_equal_approx(hp2 - target.health,500.0))
		check("both attacks terminate simultaneously " + str(dir), source.state == Fighter.S.HIT and target.state == Fighter.S.HIT and arena.beam_clash.is_empty() and not arena.beam_clash_burst.is_empty())
		for i in range(70):
			_clash_step(dir)
		check("no repeated explosion " + str(dir), source.health > hp1 - 501.0 and target.health > hp2 - 501.0 and arena.beam_clash_burst.is_empty())
	# Aim the two rays to meet nearer J1, through normal input and clock.
	for dir in [-1, 1]:
		for block in [false, true]:
			_reset(dir)
			source.guard_meter = 500.0
			source.data.slots.escudo.meter = 500.0
			source.start_attack("ataque_2"); target.start_attack("ataque_2")
			var i1 := _aim(dir, 1.0)
			var i2 := _aim(-dir, 0.2)
			i1["shield"] = block
			for i in range(304):
				_step(i1, i2)
			var point: Vector2 = arena.beam_clash.get("point", Vector2.INF)
			var d1 := point.distance_to(source.hurtbox().get_center())
			var d2 := point.distance_to(target.hurtbox().get_center())
			check("tilted contact is closer to J1 " + str([dir,block]), arena.beam_clash.get("ticks",0)==299 and d1 < d2)
			var expected1 := 500.0 * (1.0 + 0.5 * (d2-d1)/(d1+d2))
			var expected2 := 1000.0 - expected1
			_step(i1,i2)
			check("closer ray damage conserved, J2 unguarded " + str([dir,block]), absf(3000.0-target.health-expected2)<0.01)
			if block:
				check("held shield protects on release without free parry " + str(dir), absf(3000.0-source.health-expected1*0.5*0.08)<0.01 and source.state==Fighter.S.GUARD and source.guard_meter<500.0 and source.guard_meter>0.0)
			else:
				check("near ray receives increased damage " + str(dir), absf(3000.0-source.health-expected1)<0.01 and source.health<target.health)
			check("angled rays consumed once " + str([dir,block]), arena.beam_clash.is_empty() and not arena.beam_clash_burst.is_empty() and not source.uses_continuous_beam() and not target.uses_continuous_beam())
	# The same explosion can be blocked by a sustained airborne shield.
	for dir in [-1, 1]:
		_reset(dir)
		for actor: Fighter in [source, target]:
			actor.data = actor.data.duplicate(true)
			actor.data["flight"] = true
			actor.flying = true
			actor.pos.y = 450.0
			actor.data.slots.escudo.meter = 500.0
			actor.guard_meter = 500.0
			actor.start_attack("ataque_2")
		var flying_guard := _aim(dir)
		flying_guard.shield = true
		for i in range(305):
			_step(flying_guard, _aim(-dir))
		check("airborne beam clash uses shield without free parry " + str(dir), source.state == Fighter.S.GUARD and source.flying and absf(source.health - 2980.0) < 0.01 and source.guard_meter < 500.0 and source.guard_meter > 0.0 and absf(target.health - 2500.0) < 0.01)
		check("airborne beam clash keeps altitude " + str(dir), is_equal_approx(source.pos.y, 450.0) and arena.beam_clash.is_empty())
	# Divergence resets buildup. A fresh meeting starts at 1, not 299.
	_cast_pair()
	for i in range(39): _clash_step()
	_step(_aim(1,-0.9),_aim(-1,0.9))
	check("separated beams cancel",arena.beam_clash.is_empty() and arena.beam_clash_burst.is_empty())
	_clash_step()
	check("renewed contact restarts",arena.beam_clash.get("ticks",0)==1)
	arena.hitstop=2
	_clash_step();_clash_step()
	check("hitstop does not charge",arena.beam_clash.get("ticks",0)==1)
	_clash_step()
	check("next simulation tick charges",arena.beam_clash.get("ticks",0)==2)
	source.start_hit(10, Vector2.ZERO)
	_clash_step()
	check("interrupted beam cancels",arena.beam_clash.is_empty())
	_cast_pair()
	arena.freeze_t=4;arena.freezer=source
	_clash_step()
	check("time stop cancels bilateral clash",arena.beam_clash.is_empty())
	_cast_pair()
	arena._start_round()
	check("round reset clears sphere and burst",arena.beam_clash.is_empty() and arena.beam_clash_burst.is_empty())
	# A physical obstacle is encountered before the other beam.
	_reset()
	arena.spawn_structure(source,50,300,100000,600)
	var wall: Dictionary = arena.entities[-1]
	wall.pos=Vector2(640,Game.GROUND_Y)
	wall["solid"]=true
	source.start_attack("ataque_2");target.start_attack("ataque_2")
	for i in range(8): _clash_step()
	check("wall blocks before rays meet",arena.beam_clash.is_empty())
	# Geometry covers angular crossing, parallel offsets, disjoint segments,
	# and rays travelling in the same direction.
	var a := {"start":Vector2(0,0),"end":Vector2(100,100),"width":10.0}
	var b := {"start":Vector2(100,0),"end":Vector2(0,100),"width":10.0}
	check("perpendicular converging rays meet",arena._beam_clash_contact(a,b).distance_to(Vector2(50,50))<0.01)
	b.end=Vector2(0,60);a.end=Vector2(100,60)
	check("angled counter-rays intersect",arena._beam_clash_contact(a,b).distance_to(Vector2(50,30))<0.01)
	check("same-direction rays cannot clash",not arena._beam_clash_contact(a,{"start":Vector2(0,10),"end":Vector2(100,70),"width":10.0}).is_finite())
	check("parallel offset cannot clash",not arena._beam_clash_contact({"start":Vector2(0,0),"end":Vector2(100,0),"width":10.0},{"start":Vector2(100,40),"end":Vector2(0,40),"width":10.0}).is_finite())
	check("finite range gap cannot clash",not arena._beam_clash_contact({"start":Vector2(0,0),"end":Vector2(40,0),"width":10.0},{"start":Vector2(100,0),"end":Vector2(70,0),"width":10.0}).is_finite())
	# Legacy heat with held input; stamina would otherwise run out before 5s.
	_reset()
	var heat: Dictionary=source.data.slots.ataque_2.duplicate(true)
	heat.erase("beam_config")
	source.data=source.data.duplicate(true);source.data.id="superman"
	source.data.slots.ataque_2=heat
	source.energy=source.energy_max
	source.start_attack("ataque_2");target.start_attack("ataque_2")
	target.attack.beam_config.origin_y=source._heat_eye_y()
	for i in range(305): _clash_step()
	check("legacy heat with low energy sustains for full 5 seconds",source.health<3000 and target.health<3000 and is_equal_approx(6000-source.health-target.health,1000.0) and arena.beam_clash.is_empty())
	_reset()
	source.data=source.data.duplicate(true);source.data.id="superman"
	source.data.slots.ataque_2=heat
	source.energy=source.energy_max
	source.start_attack("ataque_2");target.start_attack("ataque_2")
	target.attack.beam_config.origin_y=source._heat_eye_y()
	for i in range(12): _clash_step()
	check("legacy heat meets generic beam",arena.beam_clash.get("ticks",0)>0)
	_step({},_aim(-1))
	check("releasing heat cancels",arena.beam_clash.is_empty())
	print("BEAM CLASH CHECKS ", checks)
	print("BEAM CLASH FAILS ", failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
