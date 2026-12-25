extends Node
var checks := 0
var fails := 0
const FORMS := ["heatblast","wildmutt","diamondhead","xlr8","grey_matter","four_arms","stinkfly","ripjaws","upgrade","ghostfreak"]
func check(label: String, ok: bool) -> void:
	checks += 1
	print(label, ": ", ok)
	if not ok:
		fails += 1

func json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path)
	zip.write_file(JSON.stringify(d).to_utf8_buffer())
	zip.close_file()

func make_fixture(id: String, choices: Array) -> String:
	var path := "user://" + id + ".CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var character := {"name":"Random Phase Fixture","visual_mode":"stickman","color":"#79ff67","stats":{"health":1000,"width":50,"height":150,"speed":5,"jump":12,"energy_max":100},"portrait":"portrait.png","slots":{},"phases":[]}
	var atk := {"id":"base_attack","kind":"melee","startup":2,"active":1,"recovery":2,"damage":[{"type":"physical","amount":10}],"hitbox":{"x":0,"y":-20,"w":20,"h":20},"cost":0}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var attack: Dictionary = atk.duplicate(true)
		if slot == "ulti":
			attack["random_phase"] = choices
			attack["cost"] = 100
		var loc: String = "skills/" + slot + ".json"
		character.slots[slot] = loc
		json(zip, loc, attack)
	character.slots["escudo"] = "guard.json"
	json(zip, "guard.json", {"meter":100,"regen":0.3,"mitigation":0.5})
	for i in range(FORMS.size()):
		var form: String = FORMS[i]
		var a: Dictionary = atk.duplicate(true)
		a.id = form + "_attack"
		a.damage[0].amount = 30 + i
		var f := "skills/" + form + ".json"
		json(zip, f, a)
		character.phases.append({"id":form,"name":form,"duration":1800,"stats":{"health":1100+i*20,"height":150+i,"speed":5+i*0.2},"slots":{"ataque_1":f,"ulti":f}})
	json(zip,"manifest.json",{"id":id,"name":"Random Phase Fixture","author":"Fixture","version":"1.0","permissions":["phase","visual"],"api_version":1})
	json(zip,"character.json",character)
	var pic := Image.create(48,48,false,Image.FORMAT_RGBA8)
	pic.fill(Color("#79ff67"))
	zip.start_file("portrait.png")
	zip.write_file(pic.save_png_to_buffer())
	zip.close_file()
	zip.close()
	return path

func cast(f: Fighter) -> void:
	f.energy = f.energy_max
	f.start_attack("ulti")
	f.atk_frame = f.attack.startup
	f._tick_attack()

func _ready() -> void:
	var invalid := CharDB.inspect_cha(make_fixture("phase_bad_target", ["filo"]))
	check("Rejects global roster ID", not invalid.ok and "random_phase" in str(invalid.error))
	invalid = CharDB.inspect_cha(make_fixture("phase_duplicate", ["heatblast","heatblast"]))
	check("Rejects duplicate phase", not invalid.ok and "random_phase" in str(invalid.error))
	invalid = CharDB.inspect_cha(make_fixture("phase_bad_base", ["base"]))
	check("Rejects base as target", not invalid.ok and "random_phase" in str(invalid.error))
	var result := CharDB.import_cha(make_fixture("phase_fixture", FORMS))
	check("10-phase actual CHA imported", result.ok)
	if not result.ok:
		print(result)
		get_tree().quit(1)
		return
	Game.mode = "versus"
	Game.stage_id = "arena"
	Game.show_vs_intro = false
	Game.unlimited_time = true
	Game.p1_id = "phase_fixture"
	Game.p2_id = "palito"
	Game.match_seed = 700
	var arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	arena.phase = "fight"
	var f: Fighter = arena.f1
	var order: Array = CharDB.order.duplicate()
	CharDB.order = ["phase_fixture"]
	f.energy = f.energy_max
	check("AI chooses with no other roster entries", NpcBrain.new(21)._best_phase_transition(f, 500, 0) == "ulti")
	check("no external roster dependency", f.can_use("ulti"))
	var seen := {}
	var deterministic: Array = []
	for seed_val in range(180):
		arena.rng.seed = seed_val
		f.health = f.max_health * 0.5
		cast(f)
		if f.phase_id not in FORMS:
			check("valid choice every time", false)
			break
		var id: String = f.phase_id
		seen[id] = true
		var form: Dictionary = f.base_data.phases[id]
		if not (f.random_phase_active and f.form_character_id() == "phase_fixture" and f.phase_remaining == 1800 and f.max_health == form.health and is_equal_approx(f.health/f.max_health,0.5) and f.data.slots.ataque_1.id == id + "_attack" and f.data.slots.ulti.id == id + "_attack"):
			check("stats, abilities, HP and timer", false)
			break
		deterministic.append(id)
		f.finish_random_phase()
	check("all forms reachable, 180 real casts", seen.size() == 10 and deterministic.size() == 180)
	CharDB.order = order
	arena.rng.seed = 7
	cast(f)
	check("deterministic independent of roster", f.phase_id == deterministic[7])
	f.health = f.max_health * 0.25
	f.energy = 0
	# Timer exactly 1800 simulation ticks.
	for _i in 1799:
		f.tick({})
	check("still transformed at 1799 ticks", f.random_phase_active and f.phase_remaining == 1)
	f.tick({})
	check("exact expiry and base slot restore", not f.random_phase_active and f.phase_id == "base" and f.max_health == 1000 and f.data.slots.ulti.has("random_phase") and f.skin == f.base_skin)
	check("no free heal besides existing passive regen", absf(f.health/f.max_health - 0.34) < 0.002)
	cast(f)
	f.health = 0
	f.ko(-1)
	check("KO base identity and zero life", f.phase_id == "base" and f.health == 0 and f.state == Fighter.S.KO)
	f.reset_round(Vector2(400,Game.GROUND_Y),1)
	cast(f)
	f.reset_round(Vector2(400,Game.GROUND_Y),1)
	check("reset base", not f.random_phase_active and f.phase_id == "base" and f.health == 1000)
	print("RANDOM_PHASE: ",checks-fails,"/",checks)
	arena.queue_free()
	get_tree().quit(1 if fails else 0)
