extends Node
## Regresión de velocidad de marcha opcional: datos reales de paquete y combate.
var checks := 0
var failures := 0
var arena
var source: Fighter
var target: Fighter

func check(label: String, passed: bool) -> void:
	checks += 1
	print("GROUND SPEED ", label, ": ", passed)
	if not passed:
		failures += 1

func _near(a: float, b: float) -> bool:
	# Vector2 usa float32 en el mundo; una centésima de píxel es despreciable.
	return absf(a - b) < 0.003

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path); zip.write_file(JSON.stringify(d).to_utf8_buffer()); zip.close_file()

func _fixture(id: String, base_stats: Dictionary, phases: Array) -> String:
	var path := "user://" + id + ".CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var stats := {"health":2000,"width":58,"height":166,"speed":6.0,"jump":15.0,"energy_max":100.0}
	stats.merge(base_stats, true)
	var c := {"name":"Ground Speed Fixture","visual_mode":"stickman","flight":true,"color":"#aaf5ab","stats":stats,
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"},"phases":phases}
	for slot in CharDB.ATTACK_SLOTS:
		var f := "attacks/" + str(slot) + ".json"
		c.slots[slot] = f
		_json(zip,f,{"id":slot,"name":slot,"kind":"melee","startup":10,"active":4,"recovery":12,"cost":0,"gain":0,
			"damage":[{"type":"physical","amount":40}],"hitbox":{"x":10,"y":-140,"w":75,"h":80},"knockback":{"x":8,"y":-4}})
	_json(zip,"manifest.json",{"id":id,"name":"Ground Speed Fixture","version":"1.0","author":"Fight Clash","api_version":1,"permissions":["phase","movement"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":150,"regen":0.4,"mitigation":0.5})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#aaf5ab"))
	zip.start_file("assets/portrait.png"); zip.write_file(portrait.save_png_to_buffer()); zip.close_file(); zip.close()
	return path

func _phase(id: String, stats: Dictionary) -> Dictionary:
	return {"id":id,"name":id,"stats":stats}

func _spawn(id: String) -> void:
	Game.p1_id = id
	Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	source = arena.f1
	target = arena.f2

func _reset(phase: String, direction: int, airborne: bool = false, flying: bool = false) -> void:
	arena._start_round(); arena.phase = "fight"
	if source.phase_id != phase:
		source.set_phase(phase, true)
	source.pos = Vector2(640.0 - direction * 270.0, 390.0 if airborne else Game.GROUND_Y)
	target.pos = Vector2(640.0 + direction * 270.0, Game.GROUND_Y)
	source.vel = Vector2.ZERO
	source.facing = direction
	source.dash_cd = 0
	source.dash_t = 0
	source.flying = flying
	source.state = Fighter.S.AIR if airborne else Fighter.S.IDLE
	source.sync_node(); target.sync_node()

func _step(i: Dictionary = {}) -> void:
	source.record_input(i); target.record_input({})
	arena._fight_tick(i, {})

func _movement(form: String, speed: float, walk: float, label: String) -> void:
	for direction in [-1, 1]:
		var suffix := label + "/" + form + "/" + str(direction)
		_reset(form,direction)
		var start := source.pos
		for tick in 10: _step({"move":float(direction)})
		check(suffix + " grounded displacement", _near((source.pos.x-start.x)*direction,walk*10) and source.state == Fighter.S.WALK)
		_reset(form,direction)
		start = source.pos
		_step({"move":0.5*direction})
		check(suffix + " analog displacement", _near((source.pos.x-start.x)*direction,walk*0.5))
		_reset(form,direction)
		source.add_status("slow",120,0.25)
		start = source.pos
		_step({"move":float(direction)})
		check(suffix + " normal slow multiplier",_near((source.pos.x-start.x)*direction,walk*0.75))
		_reset(form,direction)
		start = source.pos
		_step({"move":float(direction),"dash":true})
		check(suffix + " dash unaffected",_near((source.pos.x-start.x)*direction,speed*2.8) and source.dash_t>0)
		_reset(form,direction)
		start = source.pos
		_step({"move":float(direction),"jump":true})
		check(suffix + " jump uses air speed",source.pos.y<start.y and _near((source.pos.x-start.x)*direction,speed*0.2))
		_reset(form,direction,true,false)
		start = source.pos
		_step({"move":float(direction)})
		check(suffix + " aerial steering unchanged",_near((source.pos.x-start.x)*direction,speed*0.2))
		_reset(form,direction,true,true)
		start = source.pos
		_step({"move":float(direction)})
		check(suffix + " horizontal flight unchanged",_near((source.pos.x-start.x)*direction,speed) and source.flying)
		_reset(form,direction,true,true)
		start = source.pos
		_step({"vertical":-1.0})
		check(suffix + " vertical flight unchanged",_near(start.y-source.pos.y,speed) and _near(start.x,source.pos.x))
		_reset(form,direction)
		start = source.pos
		_step({"move":float(direction),"shield":true})
		check(suffix + " guard still holds ground",source.pos.x==start.x and source.state==Fighter.S.GUARD)

func _ready() -> void:
	Game.show_vs_intro=false; Game.announcer=false; Game.unlimited_time=true; Game.mode="versus"; Game.stage_id="arena"; Game.music_volume=0; Game.random_events=false
	var idx := 0
	for v in [-1,0.09,12.01,1000000,true,"3",{},null]:
		var invalid := CharDB.inspect_cha(_fixture("gs_bad_base_"+str(idx),{"ground_speed":v},[]))
		check("reject invalid base "+str(v),not invalid.ok and "ground_speed" in str(invalid.error))
		invalid = CharDB.inspect_cha(_fixture("gs_bad_phase_"+str(idx),{},[_phase("form",{"ground_speed":v})]))
		check("reject invalid phase "+str(v),not invalid.ok and "ground_speed" in str(invalid.error))
		idx += 1
	var boundary := CharDB.inspect_cha(_fixture("gs_limits",{"ground_speed":0.1},[_phase("limit",{"ground_speed":12.0})]))
	check("valid inclusive bounds",boundary.ok)
	var legacy := CharDB.import_cha(_fixture("gs_legacy",{},[_phase("form",{"speed":7.5})]))
	check("legacy real package imports",legacy.ok and legacy.warnings.is_empty())
	if not legacy.ok: get_tree().quit(1); return
	check("legacy base and phase have no added ground key",not legacy.character.has("ground_speed") and not legacy.character.phases.form.has("ground_speed"))
	var phase_list := [_phase("ssj1",{"speed":7.0,"ground_speed":2.6}),_phase("ultimate",{"speed":8.8,"ground_speed":2.9}),_phase("beast",{"speed":10.8,"ground_speed":3.3}),_phase("fallback",{"speed":4.2}),_phase("inherit_speed",{})]
	var c := CharDB.import_cha(_fixture("gs_explicit",{"ground_speed":2.4},phase_list))
	check("opt-in real package imports",c.ok and c.warnings.is_empty())
	if not c.ok: print(c.error); get_tree().quit(1); return
	check("explicit base value normalized",is_equal_approx(c.character.ground_speed,2.4) and c.character.speed==6)
	check("explicit phase values normalized",is_equal_approx(c.character.phases.ssj1.ground_speed,2.6) and is_equal_approx(c.character.phases.ultimate.ground_speed,2.9) and is_equal_approx(c.character.phases.beast.ground_speed,3.3))
	check("unspecified phase keys absent",not c.character.phases.fallback.has("ground_speed") and not c.character.phases.inherit_speed.has("ground_speed"))
	_spawn(c.character.id)
	for values in [["base",6.0,2.4],["ssj1",7.0,2.6],["ultimate",8.8,2.9],["beast",10.8,3.3],["fallback",4.2,4.2],["inherit_speed",6.0,6.0],["base",6.0,2.4]]:
		_movement(values[0],values[1],values[2],"opt-in")
	_reset("beast",1)
	check("beast explicit key active",source.data.has("ground_speed") and is_equal_approx(source.data.ground_speed,3.3))
	check("phase without key removes base override",source.set_phase("fallback") and not source.data.has("ground_speed") and is_equal_approx(source.data.speed,4.2))
	check("base restores override",source.set_phase("base") and is_equal_approx(source.data.ground_speed,2.4))
	source.mirror_source = c.character
	check("whole-form mirror base keeps authored pace",source._mirror_form_data("base").ground_speed==c.character.ground_speed)
	check("whole-form mirror respects phase override",source._mirror_form_data("beast").ground_speed==c.character.phases.beast.ground_speed)
	check("whole-form mirror does not leak override into fallback",not source._mirror_form_data("fallback").has("ground_speed"))
	arena.queue_free(); await get_tree().process_frame
	_spawn(legacy.character.id)
	_movement("base",6.0,6.0,"legacy")
	_movement("form",7.5,7.5,"legacy")
	_movement("base",6.0,6.0,"legacy")
	arena.queue_free(); await get_tree().process_frame
	# Optional exact final candidate: a real pack supplied as user argument.
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var actual := CharDB.import_cha(args[0])
		check("exact supplied pack imports",actual.ok and actual.warnings.is_empty())
		if actual.ok:
			var ch: Dictionary = actual.character
			_spawn(ch.id)
			check("exact supplied pack base opts in",ch.has("ground_speed"))
			_movement("base",ch.speed,ch.get("ground_speed",ch.speed),"actual")
			for pid in ch.phases:
				var form: Dictionary = ch.phases[pid]
				check("exact supplied phase "+pid+" opts in",form.has("ground_speed"))
				_movement(pid,form.speed,form.get("ground_speed",form.speed),"actual")
			arena.queue_free(); await get_tree().process_frame
	print("GROUND SPEED CHECKS ",checks)
	print("GROUND SPEED FAILS ",failures)
	get_tree().quit(failures)
