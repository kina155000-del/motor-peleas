extends Node
## Regresión del escudo anclado: entrada real, paquete .CHA, colisiones y daño.
var failures := 0
var checks := 0
var arena
var planted: Fighter
var rival: Fighter

func check(label: String, passed: bool) -> void:
	checks += 1
	print(label, ": ", passed)
	if not passed:
		failures += 1

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path)
	zip.write_file(JSON.stringify(d).to_utf8_buffer())
	zip.close_file()

func _fixture(id: String, anchor) -> String:
	var path := "user://" + id + ".CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var c := {"name": "Guard Test", "visual_mode": "stickman", "color": "#ee98aa",
		"stats": {"health": 1000, "width": 58, "height": 120, "speed": 5, "jump": 15, "energy_max": 100},
		"portrait": "assets/portrait.png", "slots": {"escudo": "defenses/escudo.json"}}
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		var move := "attacks/" + str(slot) + ".json"
		c.slots[slot] = move
		_json(zip, move, {"id": slot, "name": slot, "kind": "melee", "startup": 8, "active": 4, "recovery": 18, "cost": 0, "gain": 0, "damage": [{"type":"blunt","amount":40}], "hitbox": {"x": 10, "y": -96, "w": 80, "h": 80}})
	_json(zip, "manifest.json", {"id":id, "name":"Guard Test", "version":"1.0", "api_version":1, "author":"Fight Clash", "permissions":[]})
	_json(zip, "character.json", c)
	_json(zip, "defenses/escudo.json", {"id":"escudo","name":"Guard","mitigation":0.5,"meter":150,"regen":0.4,"parry_window":3,"anchor":anchor})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#ee98aa"))
	zip.start_file("assets/portrait.png")
	zip.write_file(portrait.save_png_to_buffer())
	zip.close_file()
	zip.close()
	return path

func _reset() -> void:
	arena._start_round()
	arena.phase = "fight"
	planted.pos = Vector2(430, Game.GROUND_Y)
	rival.pos = Vector2(850, Game.GROUND_Y)
	planted.facing = 1
	rival.facing = -1
	planted.sync_node()
	rival.sync_node()

func _step(in1: Dictionary = {}, in2: Dictionary = {}) -> void:
	arena.hitstop = 0
	planted.record_input(in1)
	rival.record_input(in2)
	arena._fight_tick(in1, in2)

func _plant() -> void:
	_step({"shield": true})

func _hold(n: int = 1) -> void:
	for i in n:
		_step({"shield": true})

func _begin_contact_attack(special: Dictionary) -> void:
	rival.data = rival.data.duplicate(true)
	rival.data.slots.ulti = special
	rival.energy = rival.energy_max
	rival.start_attack("ulti")

func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.unlimited_time = true
	Game.mode = "versus"
	Game.stage_id = "arena"
	var errors: Array = []
	var old_guard := CharDB._norm_guard({}, "escudo", errors)
	check("field absent defaults false", errors.is_empty() and not old_guard.anchor)
	var bad := CharDB.inspect_cha(_fixture("guard_anchor_invalid", "true"))
	check("malformed Boolean rejected", not bad.ok and "anchor" in str(bad.error))
	var imported := CharDB.import_cha(_fixture("guard_anchor_fixture", true))
	print("IMPORT WARNINGS ", imported.warnings)
	check("actual anchored CHA import", imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error)
		get_tree().quit(1)
		return
	check("normalized anchor survives import", imported.character.slots.escudo.anchor)
	Game.p1_id = imported.character.id
	Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	planted = arena.f1
	rival = arena.f2
	var h: Dictionary = rival.data.slots.ataque_1.duplicate(true)
	h.knockback = Vector2(25, -25)
	h.damage = [{"type":"blunt","amount":80}]
	# 1. Real input, exact position and no latent impulse.
	_reset()
	_plant()
	var origin := planted.pos
	check("enters anchored guard through fight tick", planted.guard_anchored())
	planted.pos += Vector2(24, -100)
	planted.pos.x += 50
	planted.pos.y -= 100
	planted.vel = Vector2(100, -100)
	planted.vel.x += 20
	planted.vel.y -= 30
	check("direct position and velocity writes blocked", planted.pos == origin and planted.vel == Vector2.ZERO)
	for i in 25:
		_step({"shield":true,"move":1.0,"jump":true,"dash":true})
	check("held shield resists movement and gravity", planted.pos == origin and planted.vel == Vector2.ZERO and planted.state == Fighter.S.GUARD)
	_step()
	check("release ends anchor and discards pending force", planted.pos == origin and planted.vel == Vector2.ZERO and not planted.guard_anchored())
	planted.buffer.clear()
	planted.jump_buf = 0
	_step({"move": 1.0})
	check("ordinary movement works after release", planted.pos.x > origin.x)
	# 2. Physical collision, both orientations and both anchored.
	for side in [-1.0, 1.0]:
		_reset()
		_plant()
		origin = planted.pos
		rival.pos = origin + Vector2(side * 5, 0)
		arena._separate()
		var spacing: float = (planted.data.w + rival.data.w) * 0.45
		check("anchored actor unmoved, separation goes to rival %s" % side, planted.pos == origin and is_equal_approx(absf(rival.pos.x - origin.x), spacing))
	_reset()
	rival.data = rival.data.duplicate(true)
	rival.data.slots.escudo.anchor = true
	planted.pos = Vector2(600, Game.GROUND_Y)
	rival.pos = Vector2(605, Game.GROUND_Y)
	var other := rival.pos
	origin = planted.pos
	_step({"shield":true}, {"shield":true})
	check("simultaneously anchored fighters do not move", planted.guard_anchored() and rival.guard_anchored() and planted.pos == origin and rival.pos == other)
	_step({}, {"shield":true})
	check("player two remains fixed when player one releases", rival.guard_anchored() and rival.pos == other and planted.pos.x < origin.x)
	# 3. Parry, actual block, chip and damage; bypass and rear contacts
	# still injure but must not displace the planted actor.
	_reset()
	_plant()
	origin = planted.pos
	var hp := planted.health
	var meter := planted.guard_meter
	check("normal parry still works", arena._apply_hit(rival, planted, h, -1, false) == "parry" and planted.pos == origin and planted.health == hp and planted.guard_meter == meter)
	_hold(5)
	hp = planted.health
	meter = planted.guard_meter
	check("block still consumes meter and deals chip", arena._apply_hit(rival, planted, h, -1, false) == "block" and planted.health < hp and planted.guard_meter < meter)
	_hold(8)
	check("blocked hit has zero displacement", planted.pos == origin and planted.vel == Vector2.ZERO and planted.guard_anchored())
	var bypass: Dictionary = h.duplicate(true)
	bypass.ignore_guard = true
	hp = planted.health
	check("bypass hits still hurt", arena._apply_hit(rival, planted, bypass, -1, false) == "hit" and planted.health < hp)
	_hold()
	check("bypass knockback has zero displacement", planted.pos == origin and planted.guard_anchored())
	hp = planted.health
	check("rear hit is not blocked", arena._apply_hit(rival, planted, h, 1, false) == "hit" and planted.health < hp)
	_hold()
	check("rear knockback zero displacement", planted.pos == origin and planted.guard_anchored())
	# 4. All externally applied movement paths.
	hp = planted.health
	check("direct damage remains damage", arena.damage_direct(rival, planted, [{"type":"blunt","amount":60}], [], false) > 0 and planted.health < hp)
	planted.start_hit(30, Vector2(-80, -80))
	check("direct hit impulse blocked without leaving guard", planted.guard_anchored() and planted.pos == origin and planted.vel == Vector2.ZERO)
	var enemy_script := ScriptRunner.new(arena, rival, [], "fixture")
	enemy_script._do({"act":"knockback","target":"enemy","x":60.0,"y":-50.0})
	enemy_script._do({"act":"portal","target":"enemy","mode":"offset","x":200.0})
	var own_script := ScriptRunner.new(arena, planted, [], "fixture")
	own_script._do({"act":"knockback","target":"self","x":40.0,"y":-20.0})
	own_script._do({"act":"teleport","target":"self","mode":"offset","x":200.0})
	check("script knockback and teleports blocked", planted.pos == origin and planted.vel == Vector2.ZERO and planted.guard_anchored())
	var barrier := {"kind":"barrier","pos":origin,"w":100.0,"h":100.0}
	arena._tick_barrier(barrier, planted)
	check("barrier overlap does not push shield", planted.pos == origin)
	arena.entities.append({"kind":"barrier","pos":origin,"w":100.0,"h":100.0,"solid":true,"hp":100.0,"life":100})
	arena.resolve_solid_motion(planted, origin)
	arena.entities.pop_back()
	check("solid correction cannot reposition shield", planted.pos == origin)
	# 5. Grabs and telekinesis which normally bypass a guard.
	_reset()
	_plant()
	origin = planted.pos
	var previous_perms := CharDB._perms
	CharDB._perms = ["movement","damage"]
	var raw := {"id":"guard_grab","kind":"melee","startup":5,"active":16,"recovery":28,
		"damage":[{"type":"blunt","amount":90}],"hitbox":{"x":0,"y":-130,"w":90,"h":120},
		"ignore_guard":true,"arc_slam":{"frames":28,"height":200,"distance":180,"speed":20}}
	var grabbed := CharDB._norm_attack(raw, "ulti", errors)
	check("validated bypass grab", errors.is_empty() and grabbed.has("arc_slam") and grabbed.ignore_guard)
	CharDB._perms = previous_perms
	_begin_contact_attack(grabbed)
	hp = planted.health
	check("bypass grab hurts rather than carries", arena._apply_hit(rival, planted, rival.attack, -1, true) == "hit" and planted.health < hp and not rival.carrying_arc())
	_hold(10)
	check("grab cannot lift planted fighter", planted.pos == origin and planted.guard_anchored())
	var telekinesis: Dictionary = h.duplicate(true)
	telekinesis.ignore_guard = true
	telekinesis.telekinesis = true
	hp = planted.health
	check("telekinesis still deals damage", arena._apply_hit(rival, planted, telekinesis, -1, false) == "hit" and planted.health < hp)
	_hold(3)
	check("telekinesis cannot lift shield", planted.lift_ticks == 0 and planted.pos == origin and planted.guard_anchored())
	# 6. Ground loss exits the stance, then normal falling resumes.
	_reset()
	var saved_stage: Dictionary = arena.stage
	arena.stage = saved_stage.duplicate(true)
	arena.stage.platforms = [{"x":350.0,"y":300.0,"w":200.0}]
	planted.pos = Vector2(430, 300)
	_plant()
	origin = planted.pos
	check("planted on real platform", planted.guard_anchored() and planted.pos == Vector2(430,300))
	arena.stage.platforms.clear()
	_hold()
	check("lost support releases guard and gravity resumes", not planted.guard_anchored() and planted.pos.y > origin.y)
	arena.stage = saved_stage
	# 7. Guard break, seal, KO, round reset never retain an anchor.
	_reset()
	_plant()
	_hold(4)
	planted.guard_meter = 1.0
	origin = planted.pos
	check("guard can break with hit", arena._apply_hit(rival, planted, h, -1, false) == "block" and not planted.guard_anchored() and planted.guard_meter == 0.0 and planted.state == Fighter.S.HIT)
	_step()
	check("normal guard break impulse allowed", planted.pos != origin)
	_reset()
	_plant()
	check("seal takes away guard", planted.add_status("seal", 20, 1.0) and not planted.guard_anchored())
	_hold()
	check("guard exits under seal", planted.state != Fighter.S.GUARD)
	_reset()
	_plant()
	planted.health = 1.0
	arena.damage_direct(rival, planted, [{"type":"blunt","amount":100}], [], false)
	check("KO not suppressed", planted.state == Fighter.S.KO and not planted.guard_anchored() and planted.health == 0.0)
	_reset()
	_plant()
	planted.reset_round(Vector2(260, Game.GROUND_Y), 1)
	check("round reset clears anchor before setting spawn", planted.pos == Vector2(260,Game.GROUND_Y) and not planted.guard_anchored())
	# 8. Existing fighters retain legacy block push and body separation.
	_reset()
	_step({}, {"shield":true})
	for i in 8:
		_step({}, {"shield":true})
	other = rival.pos
	check("legacy guard non-anchored", rival.state == Fighter.S.GUARD and not rival.guard_anchored())
	arena._apply_hit(planted, rival, h, 1, false)
	check("legacy block retains push velocity", rival.vel.x > 0.0)
	_step({}, {"shield":true})
	check("legacy block still moves", rival.pos.x > other.x)
	_reset()
	planted.pos = Vector2(640, Game.GROUND_Y)
	rival.pos = Vector2(645, Game.GROUND_Y)
	arena._separate()
	check("legacy collision separates both while not guarding", planted.pos.x < 640.0 and rival.pos.x > 645.0)
	print("GUARD ANCHOR CHECKS ", checks)
	print("GUARD ANCHOR FAILS ", failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
