extends Node
## Carga independiente por bloqueo de energía.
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
	var path := "user://guard_charge_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var c := {"name":"Guard charge","visual_mode":"stickman","color":"#0c7dff","stats":{"health":3000,"width":140,"height":220,"speed":3,"jump":12,"energy_max":100},
		"script_meter":{"variable":"charge","label":"AXE","maximum":100,"energy_guard_slot":"ataque_1"}, "portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"}}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var file := "attacks/"+str(slot)+".json"
		c.slots[slot] = file
		var attack := _raw() if slot == "ataque_2" else {"id":slot,"kind":"melee","startup":8,"active":4,"recovery":12,"cost":0,"gain":0,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":10,"y":-150,"w":80,"h":80}}
		_json(zip,file,attack)
	_json(zip,"manifest.json",{"id":"guard_charge_fixture","name":"Guard charge","version":"1.0","author":"Fight Clash","api_version":1,"permissions":[]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":100,"regen":0.4,"mitigation":0.5})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#0c7dff"))
	zip.start_file("assets/portrait.png");zip.write_file(portrait.save_png_to_buffer());zip.close_file()
	zip.close()
	return path

func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.mode = "versus"
	Game.stage_id = "arena"
	var r := CharDB.import_cha(_fixture())
	if not r.ok:
		print(r.error)
		get_tree().quit(1)
		return
	Game.p1_id = r.character.id
	Game.p2_id = r.character.id
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	for direction in [1, -1]:
		source = arena.f1 if direction == 1 else arena.f2
		target = source.opp
		arena._start_round()
		arena.phase = "fight"
		source.facing = direction
		target.facing = -direction
		var hit: Dictionary = source.data.slots.ataque_1
		var beam: Dictionary = source.data.slots.ataque_2
		target.state = Fighter.S.GUARD
		target.guard_frames = 25
		arena._apply_hit(source,target,hit,direction,false)
		check("physical ignored", target.runner.vars.get("charge",0) == 0)
		target.guard_frames = 1
		check("parry", arena._apply_hit(source,target,beam,direction,false) == "parry")
		check("15 stored", target.runner.vars.charge == 15.0)
		target.guard_frames = 25
		target.guard_meter = 100
		for i in 6:
			arena._apply_hit(source,target,beam,direction,false)
		check("capped",target.runner.vars.charge == 100.0)
		target.state = Fighter.S.IDLE
		source.state = Fighter.S.GUARD
		source.guard_frames = 25
		arena._apply_hit(target,source,hit,-direction,true)
		check("blocked swing preserved",target.runner.vars.charge == 100.0)
		for charge in [0, 50, 100]:
			arena._start_round()
			arena.phase = "fight"
			check("reset",target.runner.vars.get("charge",0) == 0)
			target.runner.vars.charge = charge
			var hp := source.health
			var waves: int = arena.shockwaves.size()
			arena._apply_hit(target,source,hit,-direction,true)
			check("scaled " + str(charge),is_equal_approx(hp-source.health,40.0*(1.0+charge/100.0)))
			check("spent",target.runner.vars.charge == 0.0)
			check("burst only at max", (arena.shockwaves.size() > waves) == (charge == 100))
			if charge == 100:
				check("outward",source.vel.x * -direction >= 28)
	print("GUARD CHARGE CHECKS ",checks," FAILS ",failures)
	arena.queue_free()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(failures)
