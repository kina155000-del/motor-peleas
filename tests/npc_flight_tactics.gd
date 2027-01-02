extends Node
## Exercita los controles reales (NpcBrain.think -> Fighter.record_input ->
## FightScreen._fight_tick), sin otorgar vuelo directamente al controlador.
## Los escenarios de partida elevada son estados iniciales de regresión.
var checks := 0
var failures := 0
var arena
var brain: NpcBrain
var rival_brain: NpcBrain
var me: Fighter
var foe: Fighter

func check(label: String, passed: bool) -> void:
	checks += 1
	print("NPC FLIGHT ", label, ": ", passed)
	if not passed:
		failures += 1

func _json(zip: ZIPPacker, path: String, data: Dictionary) -> void:
	zip.start_file(path)
	zip.write_file(JSON.stringify(data).to_utf8_buffer())
	zip.close_file()

func _fixture(id: String, flight: bool, ranged: bool, phases: bool = false) -> Dictionary:
	var path := "user://" + id + ".CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return {}
	var d := {"name": "Tactics fixture", "visual_mode": "stickman", "flight": flight,
		"color": "#67d5ee", "stats": {"health": 3800, "w": 56, "width": 56, "height": 130, "speed": 7, "jump": 14, "energy_max": 100},
		"portrait": "assets/portrait.png", "slots": {"escudo": "defenses/escudo.json"}}
	if phases:
		d.phases = [{"id":"flight", "name":"Flight", "flight":true, "stats":{"speed":9}, "slots":{}},
			{"id":"grounded", "name":"Grounded", "flight":false, "slots":{}}]
	var permissions := ["movement"] if flight or phases else []
	if phases:
		permissions.append("phase")
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var file: String = "attacks/" + slot + ".json"
		d.slots[slot] = file
		var attack := {"id":slot, "kind":"melee", "startup":5, "active":5, "recovery":13,
			"cost":0, "gain":4, "cooldown":18, "damage":[{"type":"physical","amount":16}],
			"hitbox":{"x":14,"y":-107,"w":86,"h":70}, "knockback":{"x":3,"y":0},
			"hitstun":8,"hitstop":1}
		if ranged and slot == "ataque_2":
			attack.merge({"kind":"projectile","startup":7,"cooldown":38,
				"damage":[{"type":"energy","amount":21}], "projectile":{"speed":13,"lifetime":80,"w":20,"h":20,
					"spawn_x":28,"spawn_y":-72,"color":"#33eeff"}},true)
		if ranged and slot == "ataque_3":
			attack.merge({"beam":true,"cost":0,"gain":0,"startup":9,"active":24,"cooldown":100,
				"damage":[{"type":"energy","amount":22}], "beam_config":{"origin_x":26,"origin_y":-78,"range":730,"thickness":15,"interval":8,"energy_per_tick":0.65}},true)
		_json(zip,file,attack)
	_json(zip,"manifest.json",{"id":id,"name":"Tactics fixture","version":"1.0","api_version":1,
		"author":"Fight Clash QA","permissions":permissions})
	_json(zip,"character.json",d)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":110,"regen":0.4,"mitigation":0.7,"parry_window":3})
	var portrait := Image.create(32,32,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#67d5ee"))
	zip.start_file("assets/portrait.png")
	zip.write_file(portrait.save_png_to_buffer())
	zip.close_file()
	zip.close()
	return CharDB.import_cha(path)

func _start(id1: String, id2: String, stage: String = "arena", seed_value: int = 1201, p1_phase: String = "base", p2_phase: String = "base") -> void:
	if is_instance_valid(arena):
		arena.free()
	Game.stage_id = stage
	Game.p1_id = id1
	Game.p2_id = id2
	Game.p1_phase = p1_phase
	Game.p2_phase = p2_phase
	Game.mode = "versus"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	arena.phase = "fight"
	me = arena.f1
	foe = arena.f2
	brain = NpcBrain.new(seed_value)
	rival_brain = NpcBrain.new(seed_value + 31)
	arena.brain1 = brain
	arena.brain = null
	me.energy = me.energy_max * 0.42
	foe.energy = foe.energy_max * 0.42

func _step(incoming: Dictionary = {}, two_cpu: bool = false) -> Dictionary:
	var input := brain.think(me,foe)
	var opponent := rival_brain.think(foe,me) if two_cpu else incoming
	me.record_input(input)
	foe.record_input(opponent)
	arena._fight_tick(input, opponent)
	return input

func _place(a: Fighter, new_pos: Vector2, flying: bool = false) -> void:
	a.pos = new_pos
	a.vel = Vector2.ZERO
	a.flying = flying
	a.state = Fighter.S.AIR if flying else Fighter.S.IDLE
	a.sync_node()

func _observe(ticks: int, duel: bool = false, enemy_input: Dictionary = {}) -> Dictionary:
	var result := {"flight":0, "first_flight":-1, "flight_max_run":0, "launches":0,
		"air_attacks":0, "air_attack_slots":{}, "ground_after_flight":0, "legal":true,
		"guard":0,"evade":0,"ascend":0,"descend":0,"last_air":false,"both_ceiling":0,
		"min_y":me.pos.y,"max_y":me.pos.y,"max_air_step":0.0,"approach":0,"retreat":0}
	var run := 0
	var previous_state := me.state
	var previous_air := me.flying
	var previous_slot := ""
	for i in range(ticks):
		if arena.phase != "fight":
			break
		var old_pos := me.pos
		var input := _step(enemy_input,duel)
		if me.flying:
			result.flight += 1
			if foe.flying and me.pos.y <= NpcBrain.AIR_TOP+55.0 and foe.pos.y <= NpcBrain.AIR_TOP+55.0:
				result.both_ceiling += 1
			run += 1
			result.flight_max_run = maxi(result.flight_max_run,run)
			if result.first_flight < 0: result.first_flight = i
			if not previous_air: result.launches += 1
			if me.state == Fighter.S.ATTACK and (previous_state != Fighter.S.ATTACK or previous_slot != me.slot_in_use):
				result.air_attacks += 1
				result.air_attack_slots[me.slot_in_use] = true
			if input.get("shield",false): result.guard += 1
			if brain.air_plan == "evade": result.evade += 1
			if me.pos.y < old_pos.y - 0.15: result.ascend += 1
			if me.pos.y > old_pos.y + 0.15: result.descend += 1
			if previous_air and (me.state == Fighter.S.AIR or me.state == Fighter.S.WALK) and absf(foe.pos.x - me.pos.x) > (float(me.data.w) + float(foe.data.w)) * 0.5 + 15.0:
				result.max_air_step = maxf(result.max_air_step,old_pos.distance_to(me.pos))
			if float(input.move) * signf(foe.pos.x - me.pos.x) > 0.1: result.approach += 1
			if float(input.move) * signf(foe.pos.x - me.pos.x) < -0.1: result.retreat += 1
			result.legal = result.legal and me.pos.y >= 181.99 and me.pos.y <= Game.GROUND_Y - 19.99 and me.pos.x >= Game.STAGE_LEFT - 0.01 and me.pos.x <= Game.STAGE_RIGHT + 0.01
		else:
			run = 0
			if result.first_flight >= 0: result.ground_after_flight += 1
		result.min_y = minf(result.min_y,me.pos.y)
		result.max_y = maxf(result.max_y,me.pos.y)
		previous_air = me.flying
		previous_state = me.state
		previous_slot = me.slot_in_use
	result.last_air = me.flying
	return result

func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.unlimited_time = true
	Game.random_events = false
	Game.music_volume = 0
	Game.ultimates = false
	Game.tutorial_active = false
	var fixtures: Array = [_fixture("flight_ai_melee",true,false),_fixture("flight_ai_range",true,true),
		_fixture("flight_ai_ground",false,false),_fixture("flight_ai_phase",false,false,true)]
	for i in range(fixtures.size()):
		check("fixture import " + str(i), fixtures[i].get("ok",false))
	if failures > 0:
		print(fixtures)
		get_tree().quit(1)
		return
	# Iniciativa contra un enemigo quieto en suelo, ambos lados de la arena.
	for side in [-1,1]:
		_start("flight_ai_melee","flight_ai_ground")
		_place(me,Vector2(640.0 - side * 210.0,Game.GROUND_Y))
		_place(foe,Vector2(640.0 + side * 210.0,Game.GROUND_Y))
		var before := foe.health
		var m := _observe(250)
		print("MELEE ",side," ",m," damage ",before-foe.health)
		check("initiative ground target " + str(side), m.first_flight >= 0 and m.first_flight < 50 and m.flight_max_run >= 120)
		check("air melee connects " + str(side), m.air_attacks >= 1 and foe.health < before - 10.0)
		check("actual motion bounds " + str(side), m.legal and m.max_air_step <= float(me.data.speed)+0.02)
		check("no takeoff/landing vibration " + str(side), m.launches <= 1)
	# Ranged flight spaces rather than immediately landing at melee distance.
	_start("flight_ai_range","flight_ai_ground", "arena", 27)
	_place(me,Vector2(500,Game.GROUND_Y))
	_place(foe,Vector2(720,Game.GROUND_Y))
	var ranged_hp := foe.health
	var ranged := _observe(340)
	print("RANGED ",ranged," damage ",ranged_hp-foe.health)
	check("ranged uses both axes and standoff", ranged.first_flight >= 0 and ranged.ascend >= 12 and ranged.retreat >= 8)
	check("ranged attacks while flying", ranged.air_attack_slots.has("ataque_2") or ranged.air_attack_slots.has("ataque_3"))
	check("ranged connects", foe.health < ranged_hp-15.0)
	check("ranged bounds",ranged.legal)
	# Actual flight pursuit at separate heights: do not whiff at the old
	# horizontal-only threshold or land before catching the aerial target.
	_start("flight_ai_melee","flight_ai_range", "arena", 319)
	_place(me,Vector2(300,Game.GROUND_Y))
	_place(foe,Vector2(780,255),true)
	var chase_hp := foe.health
	var chase := _observe(270)
	print("CHASE ",chase," damage ",chase_hp-foe.health)
	check("pursuit changes altitude and closes",chase.first_flight>=0 and chase.min_y < 350.0 and chase.approach>28)
	check("pursuit attacks at useful height",chase.air_attacks>0 and foe.health<chase_hp-10.0)
	check("never land against flying opponent",chase.flight_max_run>=140 and chase.launches<=1 and chase.legal)
	# Two real brains fight simultaneously; both independently choose to fly.
	_start("flight_ai_range","flight_ai_range","arena",81)
	var m1 := me.health
	var m2 := foe.health
	var both := _observe(320,true)
	print("DUEL ",both," hp ",me.health," ",foe.health," rival flight ",foe.flying)
	check("two autonomous flyers", both.flight > 140 and (foe.flying or rival_brain.air_age > 0))
	check("duel actual damage", me.health < m1-10 or foe.health < m2-10)
	check("duel stage bounds", both.legal and foe.pos.x >= Game.STAGE_LEFT and foe.pos.x <= Game.STAGE_RIGHT)
	check("two ranged CPUs do not camp the flight ceiling",both.both_ceiling < 20)
	# Defensive situations use actual projectiles and attacks; across several
	# deterministic seeds both guard and vertical evasion must be observed.
	var guards := 0
	var dodges := 0
	for seed_value in range(6):
		_start("flight_ai_range","flight_ai_range","arena",seed_value+700)
		_place(me,Vector2(565,395),true)
		_place(foe,Vector2(800,395),true)
		# The opponent repeatedly fires a normal projectile using its input.
		# Silence tests evasive movement during cooldown without inventing damage.
		me.add_status("silence",160,1.0)
		var defense := _observe(145,false,{"a2":true,"face":-1})
		guards += int(defense.guard)
		dodges += int(defense.evade)
		check("defense bounds seed "+str(seed_value),defense.legal)
	print("DEFENSE guards ",guards," evade ",dodges)
	check("defense uses shield and evasive plan", guards>0 and dodges>0)
	# Safe landing after a prolonged sortie against a grounded rival and new
	# takeoff after the actual cooldown. No direct toggling in NpcBrain.
	_start("flight_ai_range","flight_ai_ground","arena",90)
	_place(me,Vector2(350,410),true)
	_place(foe,Vector2(850,Game.GROUND_Y))
	var land := _observe(750)
	print("LAND ",land)
	check("safe landing at most once per sortie",land.ground_after_flight > 45 and land.launches>=1 and land.launches<=2)
	check("landing respects bounds",land.legal and me.health>0)
	# No permission -> no flight, even with an elevated opponent.
	_start("flight_ai_ground","flight_ai_range","arena",99)
	_place(me,Vector2(340,Game.GROUND_Y))
	_place(foe,Vector2(800,255),true)
	var ground := _observe(210)
	check("no flight granted to ground roster",ground.flight==0 and not me.flying)
	# Form transition changes permission exactly when the actual kit changes.
	_start("flight_ai_phase","flight_ai_ground")
	var base := _observe(75)
	check("base form cannot fly",base.flight==0)
	check("activate phase through Fighter",me.set_phase("flight",true) and bool(me.data.flight))
	var phased := _observe(170)
	print("PHASE ",phased," state ",me.state," capable ",me.data.flight)
	check("new phase autonomously flies",phased.flight>70 and phased.first_flight<80)
	check("lose permission through Fighter",me.set_phase("grounded",true) and not bool(me.data.flight))
	check("flight ceases on phase loss",_observe(90).flight==0 and not me.flying)
	# Webbing and hitstun are actual Fighter statuses, not AI permissions.
	_start("flight_ai_melee","flight_ai_ground")
	_place(me,Vector2(400,350),true)
	check("web applies to flyer",me.add_status("webbed",65,1.0))
	var trapped := _observe(55)
	check("web cannot be bypassed by AI",trapped.flight==0 and me.is_webbed() and not me.flying)
	var recovered := _observe(115)
	check("resume normal flight after web expires",recovered.flight>45 and not me.is_webbed())
	_start("flight_ai_melee","flight_ai_ground")
	me.state = Fighter.S.HIT
	me.stun = 21
	for i in range(18):
		var stunned := _step()
		check("no movement or aerial taps in hitstun "+str(i),not stunned.jump and not stunned.down and stunned.move==0 and stunned.vertical==0)
	check("takeoff after hitstun",_observe(100).flight>50)
	# A gap in the real seismic stage should not trap a flyer. The map's
	# existing physical surface solver, not the AI, governs floor and collision.
	_start("flight_ai_melee","flight_ai_ground","falla_sismica",43)
	arena.stage.ground_segments = [{"x":90.0,"w":380.0,"y":590.0},{"x":760.0,"w":430.0,"y":590.0}]
	_place(me,Vector2(320,450),true)
	_place(foe,Vector2(900,590))
	var gap := _observe(250)
	print("GAP ",gap," pos ",me.pos)
	check("flyer crosses unsupported map gap",me.pos.x>760.0 and me.health>0 and gap.legal)
	# Optional actual user-owned catalog packs in the isolated workspace.
	var pack_dir := OS.get_environment("FLIGHT_AI_PACK_DIR")
	if not pack_dir.is_empty():
		for id in ["superman","iron_man","asta","goku","ben10"]:
			var file := pack_dir.path_join(id+".CHA")
			if not FileAccess.file_exists(file):
				continue
			var package := CharDB.import_cha(file)
			check("catalog actual import "+id,package.get("ok",false))
			if not package.get("ok",false):
				print(package)
				continue
			# Select every actually flying phase; also exercise the first
			# non-flying form to reject accidental permission inheritance.
			var forms: Array[String] = []
			if bool(package.character.get("flight",false)) or id=="superman":
				forms.append("base")
			var ground_forms: Array[String] = []
			if not bool(package.character.get("flight",false)) and id!="superman":
				ground_forms.append("base")
			for phase_id in package.character.get("phases",{}).keys():
				if bool(package.character.phases[phase_id].get("flight",false)):
					forms.append(str(phase_id))
				elif ground_forms.size()<2:
					ground_forms.append(str(phase_id))
			for ground_form in ground_forms:
				_start(id,"flight_ai_ground","arena",113,ground_form)
				check("catalog nonfly remains grounded "+id+"/"+ground_form,_observe(110).flight==0)
			for form_id in forms:
				_start(id,"flight_ai_ground","arena",113,""+form_id)
				var start_hp := foe.health
				var catalog := _observe(270)
				print("CATALOG ",id,"/",form_id," ",catalog," damage ",start_hp-foe.health)
				check("catalog autonomous flight "+id+"/"+form_id,catalog.first_flight>=0 and catalog.flight>70)
				check("catalog airborne attack and bounds "+id+"/"+form_id,catalog.air_attacks>0 and catalog.legal)
	if is_instance_valid(arena):
		arena.free()
	print("NPC FLIGHT TACTICS CHECKS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
