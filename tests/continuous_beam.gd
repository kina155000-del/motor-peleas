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
		"beam_config":{"origin_x":75,"origin_y":-235,"range":1400,"thickness":22,"interval":15},
		"startup":5,"active":90,"recovery":15,"max_hits":6,"rehit":15,"cost":0,"gain":0,
		"damage":[{"type":"energy","amount":30}],"knockback":{"x":0,"y":0},"hitstun":4,"hitstop":0,"color":"#24bcff"}

func _json(zip: ZIPPacker, path: String, d: Dictionary) -> void:
	zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()

func _fixture() -> String:
	var path := "user://continuous_beam_fixture.CHA"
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
	_json(zip,"manifest.json",{"id":"continuous_beam_fixture","name":"Beam Test","version":"1.0","author":"Fight Clash","api_version":1,"permissions":[]})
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

func _ready() -> void:
	Game.show_vs_intro = false;Game.announcer = false;Game.unlimited_time = true
	Game.mode = "versus";Game.stage_id = "arena"
	var e: Array = []
	var b := CharDB._norm_attack(_raw(),"ataque_2",e)
	check("valid object, 90 active frames and optional hitbox",e.is_empty() and b.beam_config.origin_y == -235.0 and b.active == 90)
	var old := _raw()
	old.erase("beam_config")
	old.hitbox = {"x":0,"y":-100,"w":80,"h":80}
	check("legacy beam keeps old schema",not CharDB._norm_attack(old,"ataque_2",e).has("beam_config") and e.is_empty())
	for field in ["range","thickness","interval","origin_x","origin_y"]:
		var invalid := _raw()
		invalid.beam_config[field] = 1000000
		e.clear()
		CharDB._norm_attack(invalid,"ataque_2",e)
		check("bounded numeric field " + field,not e.is_empty())
	for invalid in [{"beam":false},{"beam_config":[]},{"active":181},{"max_hits":13},{"kind":"projectile"},{"arc_slam":{}}]:
		var raw := _raw()
		raw.merge(invalid,true)
		e.clear()
		CharDB._norm_attack(raw,"ataque_2",e)
		check("rejects invalid config " + str(invalid),not e.is_empty())
	var imported := CharDB.import_cha(_fixture())
	print("IMPORT ", imported.ok, " WARNINGS ", imported.warnings)
	check("real CHA loaded without warnings",imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error)
		get_tree().quit(1)
		return
	Game.p1_id = imported.character.id;Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false)
	source = arena.f1;target = arena.f2
	# Real 90-tick attack in both directions against Palito, now matched to the giant.
	for dir in [-1,1]:
		_reset(dir)
		var hp := target.health
		_start()
		var active := 0
		var ticks := 0
		var pulses: Array = []
		var previous_hits := 0
		for i in range(150):
			_step()
			ticks += 1
			if source.uses_continuous_beam() and source.is_active():
				active += 1
				var p := source.continuous_beam_points()
				var trace: Dictionary = arena.continuous_beam_trace(source,source.attack,p.start,p.end)
				if active == 1:
					check("mouth origin and auto aim adapted enemy "+str(dir), p.start == source.pos+Vector2(75*dir,-235) and p.direction.x*dir>0 and p.direction.y>0 and trace.fighter)
					check("preserves authored attack color "+str(dir),source.attack.color==Color("#24bcff"))
			if source.atk_hits > previous_hits:
				pulses.append(active)
				previous_hits = source.atk_hits
			if source.state != Fighter.S.ATTACK:
				break
		check("continuous 90 active frames "+str(dir),active==90)
		check("six pulses at exact cadence "+str(dir),pulses==[1,16,31,46,61,76])
		# Palito now copies the giant's 3000 HP, so passive regeneration
		# scales from 0.05 to 0.15 per tick. Bound the exact six 30-damage
		# pulses by that regeneration rather than a fixed 1000-HP threshold.
		var net_damage: float = hp - target.health
		var regen_bound: float = float(ticks) * target.max_health * 0.00005
		check("damage delivered without spawning projectile "+str(dir), target.max_health == source.max_health and net_damage >= 180.0 - regen_bound - 0.05 and net_damage <= 180.05 and arena.projectiles.is_empty())
		hp = target.health
		for i in range(45):
			_step()
		check("no residual beam damage after recovery "+str(dir),target.health>=hp and not source.uses_continuous_beam())
	# A joystick can aim away, and the beam follows input with mirrored mouth.
	_reset()
	_start()
	for i in range(12):
		_step({"aim":Vector2(-1,0),"aim_stick":true})
	var p := source.continuous_beam_points()
	check("stick overrides auto targeting and mirrors mouth",p.start.x==source.pos.x-75 and p.end.x<p.start.x and source.atk_hits==0)
	# Freeze the frame and check that resolving a beam twice has no effect.
	_reset()
	_start();_first_active()
	var hp := target.health
	check("first pulse did land",source.atk_hits==1)
	source.resolve_continuous_beam()
	check("same simulation frame cannot damage again",target.health==hp and source.atk_hits==1)
	var frozen_frame := source.atk_frame
	arena.hitstop = 2
	_step();_step()
	check("hitstop pauses beam simulation",source.atk_frame==frozen_frame and target.health==hp)
	arena.freeze_t=6;arena.freezer=target
	for i in range(5):
		_step()
	check("other fighter timestop pauses beam",source.atk_frame==frozen_frame and source.atk_hits==1)
	arena.freeze_t=0;arena.freezer=null
	source.start_hit(10,Vector2.ZERO)
	hp=target.health
	for i in range(30):
		_step()
	check("interruption immediately stops ray",not source.uses_continuous_beam() and target.health>=hp)
	# Ordinary guard, including actual chip and meter drain.
	_reset()
	_step({},{"shield":true})
	for i in range(8):
		_step({},{"shield":true})
	var meter := target.guard_meter
	hp=target.health
	_start()
	for i in range(6):
		_step({},{"shield":true})
	check("ray respects normal shield",target.state==Fighter.S.GUARD and target.guard_meter<meter and hp-target.health<8 and source.atk_hits==1)
	# Reflect with the same helper used by Thanos/energy guard.
	_reset()
	target.data=target.data.duplicate(true)
	target.data.slots.escudo.reflect_energy=true
	target.data.slots.escudo.reflect_damage_mult=0.25
	target.data.slots.escudo.reflect_delay_ticks=0
	target.data.slots.escudo.reflect_angle_degrees=0
	_step({},{"shield":true})
	for i in range(8):
		_step({},{"shield":true})
	meter=target.guard_meter
	hp=target.health
	var source_hp:=source.health
	_start()
	for i in range(6):
		_step({},{"shield":true})
	check("reflector guard intercepts and returns energy",target.health==hp and target.guard_meter<meter and source.health<source_hp and arena.reflected_beams.size()==1)
	check("reflected hit interrupts original ray",source.state==Fighter.S.HIT and not source.uses_continuous_beam())
	hp=target.health
	for i in range(35):
		_step()
	check("reflection leaves no residual original damage",target.health>=hp)
	# Delayed capture uses existing reflection snapshot.
	_reset()
	target.data=target.data.duplicate(true)
	target.data.slots.escudo.reflect_energy=true
	target.data.slots.escudo.reflect_damage_mult=0.25
	target.data.slots.escudo.reflect_delay_ticks=6
	_step({},{"shield":true})
	for i in range(8):
		_step({},{"shield":true})
	source_hp=source.health
	_start()
	for i in range(6):
		_step({},{"shield":true})
	check("delayed reflection queued, no immediate source damage",arena.pending_reflected_beams.size()==1 and source.health==source_hp)
	for i in range(6):
		_step({},{"shield":true})
	check("delayed reflection returns once",arena.pending_reflected_beams.is_empty() and source.health<source_hp)
	# A hostile companion intercepts ray ticks before the fighter, as do
	# solid blocks. Use actual trace and damage entry point, isolate entities.
	_reset()
	_start()
	var npc := {"seq":1001,"kind":"summon","owner":target,"life":180,"hp":500.0,"pos":Vector2(630,Game.GROUND_Y),"w":100.0,"h":160.0,"spec":{},"dir":-1,"melee_cd":0}
	arena.entities.append(npc)
	source.npc_focus=npc
	source.atk_frame=int(source.attack.startup)+1
	p=source.continuous_beam_points()
	var trace:Dictionary=arena.continuous_beam_trace(source,source.attack,p.start,p.end)
	check("NPC aim endpoint is actual nearest hit",trace.entity==npc and not trace.fighter and trace.end.distance_to(p.start)<p.end.distance_to(p.start))
	hp=target.health
	source.resolve_continuous_beam();source.resolve_continuous_beam()
	check("NPC gets one ray tick; fighter behind unharmed",is_equal_approx(npc.hp,470.0) and target.health==hp and source.atk_hits==1)
	arena.entities.clear();source.npc_focus={}
	var block:Dictionary={"seq":1002,"kind":"barrier","owner":target,"life":180,"hp":100.0,"pos":Vector2(630,Game.GROUND_Y),"w":60.0,"h":260.0,"spec":{},"dir":-1,"solid":true}
	arena.entities.append(block)
	source.atk_frame+=15
	source.resolve_continuous_beam()
	check("solid blocks stop pulse before fighter",is_equal_approx(block.hp,70.0) and target.health==hp)
	arena.entities.clear()
	# KO and reset never retain active beam.
	source.ko(-1)
	source.resolve_continuous_beam()
	check("KO ends beam",not source.uses_continuous_beam() and target.health==hp)
	_reset()
	check("new round has no stale beam",not source.uses_continuous_beam() and source._beam_last_frame==-1)
	print("CONTINUOUS BEAM CHECKS ",checks)
	print("CONTINUOUS BEAM FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
