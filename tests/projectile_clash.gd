extends Node
## Choques discretos de poderes: fixture .CHA real, lógica a 60 ticks y geometría.
var failures := 0
var checks := 0
var arena
var source: Fighter
var target: Fighter


func check(label: String, passed: bool) -> void:
	checks += 1
	print("PROJECTILE CLASH ", label, ": ", passed)
	if not passed:
		failures += 1


func _json(zip: ZIPPacker, path: String, data: Dictionary) -> void:
	zip.start_file(path)
	zip.write_file(JSON.stringify(data).to_utf8_buffer())
	zip.close_file()


func _raw(slot: String, damage: Array, color: String, clashable = null) -> Dictionary:
	var attack := {"id":slot,"kind":"projectile","startup":2,"active":3,"recovery":8,"cost":0,"gain":0,
		"damage":damage,"projectile":{"speed":30,"w":4,"h":4,"spawn_x":45,"spawn_y":-95,"lifetime":100,"color":color},
		"knockback":{"x":0,"y":0},"hitstun":8,"hitstop":0}
	if clashable != null:
		attack.projectile.clashable = clashable
	return attack


func _fixture() -> String:
	var path := "user://projectile_clash_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var c := {"name":"Fixture Powers","visual_mode":"stickman","color":"#0c7dff","stats":{"health":3000,"width":62,"height":170,"speed":5,"jump":15,"energy_max":100},
		"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"}}
	var attacks := [
		_raw("ataque_1",[{"type":"energy","amount":80},{"type":"magic","amount":20}],"#44cfff"),
		_raw("ataque_2",[{"type":"fire","amount":201}],"#ff7650"),
		_raw("ataque_3",[{"type":"physical","amount":90}],"#42bf99",true),
		_raw("ulti",[{"type":"energy","amount":400}],"#f3a1ff",false)]
	for i in range(attacks.size()):
		var slot: String = attacks[i].id
		var file := "attacks/" + slot + ".json"
		c.slots[slot] = file
		_json(zip,file,attacks[i])
	_json(zip,"manifest.json",{"id":"projectile_clash_fixture","name":"Fixture Powers","version":"1.0","author":"Fight Clash","api_version":1,"permissions":[]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":100,"regen":0.4,"mitigation":0.9})
	var portrait := Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#0c7dff"))
	zip.start_file("assets/portrait.png")
	zip.write_file(portrait.save_png_to_buffer())
	zip.close_file()
	zip.close()
	return path


func _reset(dir: int = 1) -> void:
	arena._start_round(); arena.phase = "fight"
	source.pos=Vector2(640-260*dir,Game.GROUND_Y)
	target.pos=Vector2(640+260*dir,Game.GROUND_Y)
	source.facing=dir;target.facing=-dir
	source.sync_node();target.sync_node()


func _step() -> void:
	source.record_input({});target.record_input({})
	arena._fight_tick({},{})


func _p(owner: Fighter, pos: Vector2, vel: Vector2, damage: float, type: String = "energy", color: Color = Color.CYAN, extra: Dictionary = {}) -> Dictionary:
	var attack: Dictionary = owner.data.slots.ataque_1.duplicate(true)
	attack.damage=[{"type":type,"amount":damage}]
	var p := {"owner":owner,"atk":attack,"pos":pos,"vel":vel,"speed":vel.length(),"life":100,"max_life":100,"anim_t":0,
		"w":4.0,"h":4.0,"dir":1 if vel.x>=0 else -1,"color":color,"pierce":false,"hit":false,"ents":{},"anim":null}
	p.merge(extra,true)
	return p


func _pair(da: float=100.0, db: float=201.0, y: float=300.0, extra_a: Dictionary={}, extra_b: Dictionary={}) -> void:
	arena.projectiles.append(_p(source,Vector2(620,y),Vector2(30,0),da,"energy",Color.CYAN,extra_a))
	arena.projectiles.append(_p(target,Vector2(660,y),Vector2(-30,0),db,"energy",Color.ORANGE,extra_b))


func _equal_damage(value: float) -> bool:
	return is_equal_approx(source.max_health-source.health,value) and is_equal_approx(target.max_health-target.health,value)


func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.music_volume=0
	Game.mode="versus";Game.stage_id="arena";Game.random_events=false
	var imported := CharDB.import_cha(_fixture())
	check("real fixture import", imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error)
		get_tree().quit(1)
		return
	Game.p1_id=imported.character.id;Game.p2_id=imported.character.id
	arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false)
	source=arena.f1;target=arena.f2
	check("explicit boolean normalized and absent means automatic", source.data.slots.ataque_3.projectile.clashable == true and source.data.slots.ulti.projectile.clashable == false and not source.data.slots.ataque_1.projectile.has("clashable"))
	# The two real authored projectiles fire from both sides through ordinary
	# attack timing and hit the contact before either reaches a fighter.
	for dir in [-1,1]:
		_reset(dir)
		source.start_attack("ataque_1");target.start_attack("ataque_2")
		for i in range(30):
			_step()
			if not arena.projectile_clash_bursts.is_empty(): break
		check("real attacks collide and consume both " + str(dir), arena.projectiles.is_empty() and arena.projectile_clash_bursts.size()==1)
		check("exact raw damage (80+20+201)/2 " + str(dir), _equal_damage(150.5))
		if not arena.projectile_clash_bursts.is_empty():
			var burst: Dictionary=arena.projectile_clash_bursts[0]
			check("both original colors and meeting point " + str(dir), burst.color1==Color("#44cfff") and burst.color2==Color("#ff7650") and absf(burst.point.x-640.0)<3.0)
		var before1:=source.health;var before2:=target.health
		for i in range(60):_step()
		check("no repeated damage and fade expires " + str(dir), source.health>=before1 and target.health>=before2 and arena.projectile_clash_bursts.is_empty())
	_reset()
	_pair()
	source.state=Fighter.S.GUARD;target.state=Fighter.S.GUARD
	source.guard_frames=10;target.guard_frames=10
	source.guard_meter=100;target.guard_meter=100
	source.add_status("armor",500,0.9);target.add_status("armor",500,0.9)
	source.data.resist["energy"]=0.9;target.data.resist["energy"]=0.9
	arena._tick_projectiles()
	check("swept contact between ticks mitigated by guard with normal chip and meter",_equal_damage(150.5*0.1*0.08) and is_equal_approx(source.guard_meter,100-150.5*0.1*0.6-4) and is_equal_approx(target.guard_meter,source.guard_meter) and arena.projectiles.is_empty() and source.state==Fighter.S.GUARD and target.state==Fighter.S.GUARD)
	# A real off-centre clash, with either player closer and both directions.
	for dir in [-1,1]:
		for shield in [false,true]:
			_reset(dir)
			var point := Vector2(640-180*dir,300)
			arena.projectiles.append(_p(source,point-Vector2(20*dir,0),Vector2(30*dir,0),100))
			arena.projectiles.append(_p(target,point+Vector2(20*dir,0),Vector2(-30*dir,0),201))
			if shield:
				source.state=Fighter.S.GUARD; source.guard_frames=10
			arena._tick_projectiles()
			var contact: Vector2=arena.projectile_clash_bursts[0].point
			var d1:=source.hurtbox().get_center().distance_to(contact)
			var d2:=target.hurtbox().get_center().distance_to(contact)
			var near:=150.5*(1+0.5*(d2-d1)/(d1+d2))
			check("near ball takes more, distant takes less " + str([dir,shield]), d1<d2 and absf(3000-target.health-(301-near))<0.01 and absf(3000-source.health-(near*0.1*0.08 if shield else near))<0.01)
			check("resolves and consumes once " + str([dir,shield]), arena.projectiles.is_empty() and arena.projectile_clash_bursts.size()==1)
	# A parry is a normal shield interaction; broken, sealed and wrong-way
	# guards do not absorb the blast. Very large shots break a weak shield.
	_reset(); _pair()
	source.state=Fighter.S.GUARD; source.guard_frames=0
	arena._tick_projectiles()
	check("ball explosion can be parried", source.health==3000 and target.health==2849.5 and source.guard_meter==100 and source.state==Fighter.S.GUARD)
	_reset(); _pair()
	source.state=Fighter.S.GUARD; source.guard_frames=10; source.facing=-1
	arena._tick_projectiles()
	check("back-facing shield doesn't block",_equal_damage(150.5))
	_reset(); _pair()
	source.state=Fighter.S.GUARD; source.guard_frames=10; source.guard_meter=0
	arena._tick_projectiles()
	check("empty shield doesn't block",_equal_damage(150.5))
	_reset(); _pair(1500,1500)
	source.state=Fighter.S.GUARD; source.guard_frames=10; source.guard_meter=5
	arena._tick_projectiles()
	check("shield breaks, but chip is mitigated", source.health==2988 and target.health==1500 and source.guard_meter==0 and source.guard_break_t==42 and source.state==Fighter.S.HIT)
	# Real simultaneous explosions at different centres and different powers:
	# sum each distance-scaled effect, not an average of the centres.
	_reset()
	for event in [[Vector2(480,280),100.0],[Vector2(780,360),300.0]]:
		var c: Vector2=event[0]
		arena.projectiles.append(_p(source,c-Vector2(20,0),Vector2(30,0),event[1]))
		arena.projectiles.append(_p(target,c+Vector2(20,0),Vector2(-30,0),event[1]))
	arena._tick_projectiles()
	var expected:=0.0
	for burst in arena.projectile_clash_bursts:
		var d1:=source.hurtbox().get_center().distance_to(burst.point)
		var d2:=target.hurtbox().get_center().distance_to(burst.point)
		expected+=float(burst.damage)*(1+0.5*(d2-d1)/(d1+d2))
	check("two off-centre unequal blasts use separate contact points",arena.projectile_clash_bursts.size()==2 and absf(3000-source.health-expected)<0.01 and absf(3000-target.health-(800-expected))<0.01)
	_reset()
	_pair()
	arena.projectiles[1].owner=source
	arena._tick_projectiles()
	check("same owner cannot clash",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	arena.projectiles.append(_p(source,Vector2(600,300),Vector2(30,0),100))
	arena.projectiles.append(_p(target,Vector2(620,270),Vector2(0,30),201))
	arena._tick_projectiles()
	check("crossing same place at different times does not collide",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100,201,300,{},{"atk":_p(target,Vector2.ZERO,Vector2.RIGHT,201,"physical").atk})
	arena._tick_projectiles()
	check("unrelated physical-only shot remains ordinary",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100,90,300,{},{"atk":_p(target,Vector2.ZERO,Vector2.RIGHT,90,"physical").atk,"clashable":true})
	arena._tick_projectiles()
	check("fictional physical ball explicit opt-in",arena.projectiles.is_empty() and _equal_damage(95))
	_reset()
	_pair(100,201,300,{},{"clashable":false})
	arena._tick_projectiles()
	check("explicit opt-out for special shot",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100,201,300,{},{"meteor":true,"uninterceptable":true})
	arena._tick_projectiles()
	check("special meteor remains independent",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100,201,300,{"reflect_hold":3},{})
	arena._tick_projectiles()
	check("captured shot does not collide until released",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair()
	arena._tick_projectiles(false)
	check("frozen simulation path never creates bilateral clash",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100,201,280);_pair(90,111,360)
	arena._tick_projectiles()
	check("two simultaneous independent pairs, each exactly once",arena.projectiles.is_empty() and arena.projectile_clash_bursts.size()==2 and _equal_damage(251))
	_reset()
	arena.projectiles.append(_p(source,Vector2(600,300),Vector2(30,0),10))
	arena.projectiles.append(_p(source,Vector2(625,300),Vector2(30,0),100))
	arena.projectiles.append(_p(target,Vector2(655,300),Vector2(-30,0),200))
	arena._tick_projectiles()
	check("earliest real contact wins one-to-one",arena.projectiles.size()==1 and arena.projectiles[0].atk.damage[0].amount==10 and _equal_damage(150))
	_reset()
	arena.spawn_structure(source,50,300,100000,600)
	arena.entities[-1].pos=Vector2(640,Game.GROUND_Y)
	arena.entities[-1]["solid"]=true
	_pair()
	arena._tick_projectiles()
	check("solid wall is encountered before bilateral clash",arena.projectile_clash_bursts.is_empty() and _equal_damage(0))
	_reset()
	var center:=target.hurtbox().get_center()
	arena.projectiles.append(_p(source,center-Vector2(30,0),Vector2(30,0),120))
	arena._tick_projectiles()
	check("ordinary uncontested hit remains ordinary",arena.projectiles.is_empty() and target.health<target.max_health and source.health==source.max_health and arena.projectile_clash_bursts.is_empty())
	_reset()
	_pair()
	source.health=50;target.health=50
	_step()
	check("both lethal hits resolved before round result",source.state==Fighter.S.KO and target.state==Fighter.S.KO and source.health==0 and target.health==0 and arena.phase=="round_end")
	check("lethal explosion remains visible at round end",not arena.projectile_clash_bursts.is_empty())
	_reset()
	check("new round clears explosion and canceled balls",arena.projectiles.is_empty() and arena.projectile_clash_bursts.is_empty() and arena.shockwaves.is_empty())
	_pair(100.0,200.0,300.0,{"homing":true,"turn_rate":0.08},{"homing":true,"turn_rate":0.08})
	arena._tick_projectiles()
	check("homing fantasy powers use actual curved motion",arena.projectiles.is_empty() and _equal_damage(150))
	_reset()
	_pair(100.0,200.0,300.0,{"hit":true,"pierce":true},{})
	arena._tick_projectiles()
	check("already-hit piercing projectile cannot deal a second clash",arena.projectiles.size()==2 and _equal_damage(0))
	_reset()
	_pair(100.0,200.0,300.0,{"life":1},{})
	arena._tick_projectiles()
	check("expired projectile cannot form a phantom collision",arena.projectiles.size()==1 and _equal_damage(0))
	_reset()
	# Large separated sets should use cell broadphase rather than compare every pair.
	for i in range(750):
		arena.projectiles.append(_p(source,Vector2(200 + i%10,-500-i%20),Vector2(1,0),10))
		arena.projectiles.append(_p(target,Vector2(900 + i%10,500+i%20),Vector2(-1,0),10))
	var begin:=Time.get_ticks_usec()
	arena._resolve_projectile_clashes()
	print("PROJECTILE CLASH broadphase 1500 separated, usec=",Time.get_ticks_usec()-begin)
	check("1500 separated projectiles produce no candidate damage",arena.projectiles.size()==1500 and _equal_damage(0))
	_reset()
	print("PROJECTILE CLASH CHECKS ",checks)
	print("PROJECTILE CLASH FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
