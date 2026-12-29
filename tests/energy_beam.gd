extends Node
## Rayo continuo genérico: .CHA real, simulación a 60 Hz, colisiones y reflexión.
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
		"beam_config":{"origin_x":75,"origin_y":-235,"range":1400,"thickness":22,"interval":4,"energy_per_tick":0.5},
		"startup":5,"active":6,"recovery":15,"max_hits":2,"rehit":4,"cost":30,"gain":0,
		"damage":[{"type":"energy","amount":3}],"knockback":{"x":0,"y":0},"hitstun":4,"hitstop":0,"color":"#24bcff"}

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()

func _fixture() -> String:
	var path := "user://energy_beam_fixture.CHA"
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
	_json(zip,"manifest.json",{"id":"energy_beam_fixture","name":"Beam Test","version":"1.0","author":"Fight Clash","api_version":1,"permissions":[]})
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

func _fire(held: bool = true, guard: bool = false) -> void:
	_step({"a2_hold": held}, {"shield": guard})

func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.unlimited_time = true
	Game.mode = "versus"
	Game.stage_id = "arena"
	var e: Array = []
	var b := CharDB._norm_attack(_raw(),"ataque_2",e)
	check("normalized fallback cost and no gain", e.is_empty() and b.cost == 0 and b.gain == 0 and b.beam_config.energy_per_tick == 0.5)
	for rate in [0, -1, 301, "bad"]:
		var invalid := _raw()
		invalid.beam_config.energy_per_tick = rate
		e.clear()
		CharDB._norm_attack(invalid,"ataque_2",e)
		check("invalid rate "+str(rate),not e.is_empty())
	var invalid_gain := _raw()
	invalid_gain.gain = 5
	e.clear()
	CharDB._norm_attack(invalid_gain,"ataque_2",e)
	check("reject gain",not e.is_empty())
	var imported := CharDB.import_cha(_fixture())
	check("CHA imports", imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error)
		get_tree().quit(1)
		return
	Game.p1_id = imported.character.id
	Game.p2_id = imported.character.id
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	source = arena.f1
	target = arena.f2
	for dir in [1,-1]:
		_reset(dir)
		source.energy = 0
		check("zero denies "+str(dir),not source.can_use("ataque_2"))
		for bank in [2.4,25.0,100.0]:
			_reset(dir)
			source.energy = bank
			check("allows bank "+str(bank),source.can_use("ataque_2"))
			_start()
			for i in range(5):
				_fire()
			check("startup no debit",is_equal_approx(source.energy,bank))
			var expected := int(floor(bank/0.5))
			var clock := 0
			var pulse_hits := 0
			for i in range(260):
				_fire()
				clock = maxi(clock,source._energy_beam_ticks)
				pulse_hits = maxi(pulse_hits,source.atk_hits)
				if not source.is_active():
					break
			check("paid frames "+str(bank)+" "+str(dir),clock == expected)
			check("paid pulses "+str(bank)+" "+str(dir),pulse_hits == int(ceil(expected/4.0)))
			check("depleted "+str(bank),source.energy < 0.00001 and not source.is_active())
		_reset(dir)
		source.energy = 100
		_start()
		for i in range(5):
			_fire()
		_fire()
		check("first debit",source._energy_beam_ticks == 1 and is_equal_approx(source.energy,99.5))
		_fire(false)
		check("release enters recover",not source.is_active() and source.energy == 99.5)
		_reset(dir)
		source.energy = 100
		_start()
		_fire(false)
		check("release before emission",not source.uses_continuous_beam() and source.energy == 100)
		_reset(dir)
		source.energy = 100
		_start()
		for i in range(450):
			source.energy = 100
			_fire()
		check("external energy no fixed cap",source._energy_beam_ticks == 445 and source.is_active() and source.atk_hits > 100)
		_reset(dir)
		source.energy = 100
		target.energy = 100
		_start()
		target.start_attack("ataque_2")
		var largest := 0
		for i in range(208):
			_step({"a2_hold":true},{"a2_hold":true})
			largest = maxi(largest,int(arena.beam_clash.get("ticks",0)))
		check("clash paid exactly 200 ticks",largest == 200 and arena.beam_clash.is_empty() and not source.is_active() and not target.is_active())
		_reset(dir)
		source.energy=100
		_start()
		var hp := target.health
		for i in range(30):
			_fire(true,true)
		check("normal guard mitigation",target.health > hp - 24 and target.guard_meter < 100)
	print("ENERGY BEAM CHECKS ", checks)
	print("ENERGY BEAM FAILS ", failures)
	arena.queue_free()
	await get_tree().create_timer(0.2).timeout
	get_tree().quit(failures)
