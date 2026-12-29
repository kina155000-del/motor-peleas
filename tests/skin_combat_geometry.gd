extends Node
## Geometría optativa por skin: importador real, mismo ID/frente opuesto,
## fase, copia completa, préstamo de ataque y combate real.
const CID := "skin_geometry_fixture"
const RATIO := 166.0 / 94.0
var checks := 0
var failures := 0
var arena
var classic: Fighter
var tall: Fighter

func check(label: String, ok: bool) -> void:
	checks += 1
	print("SKIN GEOMETRY ", label, ": ", ok)
	if not ok:
		failures += 1

func _json(z: ZIPPacker, path: String, data: Dictionary) -> void:
	z.start_file(path); z.write_file(JSON.stringify(data).to_utf8_buffer()); z.close_file()

func _fixture() -> String:
	var path := "user://skin_geometry_fixture.CHA"
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return ""
	var atk := {"id":"poke", "kind":"melee", "startup":2, "active":3, "recovery":8, "cooldown":12, "cost":0, "gain":0,
		"damage":[{"type":"physical","amount":60}], "hitbox":{"x":20,"y":-70,"w":80,"h":25}, "knockback":{"x":0,"y":0}, "hitstop":0}
	var cycle := atk.duplicate(true)
	cycle.cycle=[atk.duplicate(true)]
	cycle.cycle[0].id="second_poke";cycle.cycle[0].hitbox.x=30
	var projectile := atk.duplicate(true)
	projectile.id="needle";projectile.kind="projectile";projectile.projectile={"speed":12,"w":24,"h":10,"spawn_x":25,"spawn_y":-55,"lifetime":80,"homing_ticks":0,"barrel_gap":0}
	var beam := atk.duplicate(true)
	beam.id="ray";beam.beam=true;beam.beam_config={"origin_x":22,"origin_y":-50,"range":200,"thickness":10,"interval":10}
	var phase_attack := atk.duplicate(true)
	phase_attack.id="phase_poke"; phase_attack.hitbox.x=40
	_json(z,"attack.json",cycle);_json(z,"projectile.json",projectile);_json(z,"beam.json",beam);_json(z,"ulti.json",atk);_json(z,"phase_attack.json",phase_attack)
	_json(z,"guard.json",{"meter":100,"regen":0.4,"mitigation":0.6})
	# A real PNG keeps the import path faithful without depending on other assets.
	var image := Image.create(49,166,false,Image.FORMAT_RGBA8);image.fill(Color.WHITE)
	z.start_file("art.png");z.write_file(image.save_png_to_buffer());z.close_file()
	var classic_boxes := [{"part":"body","x":-15,"y":-94,"w":30,"h":94}]
	var tall_boxes := [
		{"part":"head","x":-10,"y":-166,"w":20,"h":27},
		{"part":"neck","x":-5,"y":-139,"w":10,"h":10},
		{"part":"torso","x":-14,"y":-129,"w":28,"h":60},
		{"part":"arm_l","x":-24,"y":-120,"w":10,"h":55},
		{"part":"arm_r","x":14,"y":-120,"w":10,"h":55},
		{"part":"leg_l","x":-12,"y":-69,"w":11,"h":55},
		{"part":"leg_r","x":1,"y":-69,"w":11,"h":55},
		{"part":"foot_l","x":-14,"y":-14,"w":13,"h":14},
		{"part":"foot_r","x":1,"y":-14,"w":13,"h":14},
	]
	var geom := {"width":49,"height":166,"attack_scale_x":RATIO,"attack_scale_y":RATIO}
	var skins := [
		{"id":"default","name":"Classic","portrait":"art.png","hurtboxes":classic_boxes},
		{"id":"tall","name":"Tall","portrait":"art.png","combat_geometry":geom,"hurtboxes":tall_boxes},
		{"id":"tint","base":"tall","name":"Tall Tint","tint":"#aceeff"},
		{"id":"scaled","name":"Scaled","combat_geometry":{"width":60,"height":188}},
	]
	var c := {"name":"Geometry Fixture","visual_mode":"stickman","portrait":"art.png","stats":{"health":900,"width":30,"height":94,"speed":5,"jump":14,"energy_max":100},
		"hurtboxes":classic_boxes,"skins":skins,
		"slots":{"ataque_1":"attack.json","ataque_2":"projectile.json","ataque_3":"beam.json","ulti":"ulti.json","escudo":"guard.json"},
		"phases":[{"id":"plain","name":"Plain","skin_id":"default","stats":{"height":110,"width":35},"slots":{"ataque_1":"phase_attack.json"}},
			{"id":"tall_phase","name":"Tall Phase","skin_id":"tall","stats":{"height":115,"width":40},"slots":{"ataque_1":"phase_attack.json"}}]}
	_json(z,"character.json",c)
	_json(z,"manifest.json",{"id":CID,"name":"Geometry Fixture","version":"1.0.0","author":"Fixture","api_version":1,"permissions":["phase","visual"]})
	z.close()
	return path

func _place(dir: int, attacker: Fighter, defender: Fighter, gap: float = 134.0) -> void:
	arena._start_round();arena.phase="fight"
	attacker.pos=Vector2(640.0-gap*0.5*dir,Game.GROUND_Y)
	defender.pos=Vector2(640.0+gap*0.5*dir,Game.GROUND_Y)
	attacker.facing=dir;defender.facing=-dir
	attacker.sync_node();defender.sync_node()

func _tick() -> void:
	classic.record_input({});tall.record_input({});arena._fight_tick({},{})

func _close(a: float, b: float) -> bool:
	return absf(a-b)<0.002

func _check_shape(f: Fighter, height: float, width: float, count: int) -> bool:
	return _close(f.data.h,height) and _close(f.data.w,width) and f.hurtbox_parts().size()==count and _close(f.hurtbox().size.y,height)

func _ready() -> void:
	Game.mode="versus";Game.stage_id="arena";Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.random_events=false
	var imported := CharDB.import_cha(_fixture())
	check("ZIP import with skin geometry and phases",imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported);get_tree().quit(1);return
	var original: Dictionary = CharDB.get_character(CID)
	var original_slots: Dictionary = original.slots.duplicate(true)
	var original_boxes: Array = original.hurtboxes.duplicate(true)
	var standard := CharDB.skin_spec(original,"default")
	var alternate := CharDB.skin_spec(original,"tall")
	var tinted := CharDB.skin_spec(original,"tint")
	check("legacy skin has no geometry marker",not standard.has("combat_geometry"))
	check("geometry and 9 custom parts normalized",alternate.combat_geometry.height==166 and alternate.hurtboxes.size()==9 and alternate.hurtboxes[0].y==-166)
	check("inherited tall variant retains geometry",tinted.combat_geometry==alternate.combat_geometry and tinted.hurtboxes==alternate.hurtboxes)
	var warnings: Array=[]
	check("malformed geometry rejected safely",CharDB._norm_skin_combat_geometry({"width":50,"height":"bad"},"fixture",warnings).is_empty() and not warnings.is_empty())
	warnings.clear()
	check("out-of-range attack scale ignored",CharDB._norm_skin_combat_geometry({"width":50,"height":166,"attack_scale_x":5000},"fixture",warnings).is_empty() and not warnings.is_empty())
	var scaled := CharDB.combat_data_for_skin(original,CharDB.skin_spec(original,"scaled"))
	check("height ratio default and anatomical body scaling",scaled.h==188 and scaled.w==60 and scaled.hurtboxes[0].w==60 and scaled.hurtboxes[0].h==188 and scaled.slots.ataque_1.hitbox.position==Vector2(40,-140))
	check("canonical data unaffected by pure resolver",original.h==94 and original.w==30 and original.slots==original_slots and original.hurtboxes==original_boxes)
	Game.p1_id=CID;Game.p2_id=CID;Game.p1_skin="default";Game.p2_skin="tall"
	arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight"
	classic=arena.f1;tall=arena.f2
	check("real selection loads both skins of same ID",classic.skin.id=="default" and tall.skin.id=="tall" and classic.data.id==tall.data.id)
	check("effective size and all boxes",_check_shape(classic,94,30,1) and _check_shape(tall,166,49,9))
	check("classic untouched",classic.data.slots==original_slots and classic.data.w==original.w and classic.data.h==original.h)
	check("all stats and guard identical",classic.max_health==tall.max_health and classic.data.health==tall.data.health and classic.data.speed==tall.data.speed and classic.data.jump==tall.data.jump and classic.energy_max==tall.energy_max and classic.data.slots.escudo==tall.data.slots.escudo)
	check("offensive geometry preserves damage, cost, timing, cooldown, knockback",
		tall.data.slots.ataque_1.hitbox.position.is_equal_approx(Vector2(20,-70)*RATIO) and tall.data.slots.ataque_1.hitbox.size.is_equal_approx(Vector2(80,25)*RATIO)
		and tall.data.slots.ataque_1.damage==classic.data.slots.ataque_1.damage and tall.data.slots.ataque_1.startup==classic.data.slots.ataque_1.startup
		and tall.data.slots.ataque_1.active==classic.data.slots.ataque_1.active and tall.data.slots.ataque_1.recovery==classic.data.slots.ataque_1.recovery
		and tall.data.slots.ataque_1.cooldown==classic.data.slots.ataque_1.cooldown and tall.data.slots.ataque_1.cost==classic.data.slots.ataque_1.cost and tall.data.slots.ataque_1.knockback==classic.data.slots.ataque_1.knockback)
	check("beam origin and reach scaled, interval unaltered",_close(tall.data.slots.ataque_3.beam_config.origin_y,-50*RATIO) and _close(tall.data.slots.ataque_3.beam_config.range,200*RATIO) and tall.data.slots.ataque_3.beam_config.interval==10)
	for dir in [-1,1]:
		_place(dir,tall,classic)
		var arm := tall.hurtbox_parts()[4].rect as Rect2
		check("asymmetric anatomical boxes mirror without distortion "+str(dir),_close(arm.get_center().x-tall.pos.x,19.0*dir) and _close(arm.end.y,tall.pos.y-65.0))
		tall.start_attack("ataque_1")
		for i in range(3):_tick()
		check("tall reaches actual hit in both orientations "+str(dir),classic.health<classic.max_health and tall.health==tall.max_health)
		check("next cycle variant retained scaled reach "+str(dir),_close(tall.data.slots.ataque_1.hitbox.position.x,30*RATIO))
		_place(dir,classic,tall)
		classic.start_attack("ataque_1")
		for i in range(3):_tick()
		check("classic retains shorter melee reach "+str(dir),tall.health==tall.max_health)
		_place(dir,tall,classic,350)
		tall.start_attack("ataque_2")
		tall.attack_aim=Vector2(dir,0)
		arena.spawn_projectile(tall,tall.attack)
		var p: Dictionary=arena.projectiles[-1]
		check("actual projectile origin/size and speed "+str(dir),_close(p.pos.x,tall.pos.x+dir*25*RATIO) and _close(p.pos.y,tall.pos.y-55*RATIO) and _close(p.w,24*RATIO) and _close(p.h,10*RATIO) and _close(p.vel.length(),12))
	_place(1,classic,tall,350)
	check("visual-only tall disguise has original classic combat",classic.set_visual_skin("tall",30) and _check_shape(classic,94,30,1) and classic.data.slots==original_slots)
	classic.restore_visual()
	check("temporary classic visual on tall keeps selected combat",tall.set_visual_skin("default",30) and _check_shape(tall,166,49,9))
	tall.restore_visual()
	check("phase with classic skin resets to authored attack geometry, no double scale",tall.set_phase("plain") and tall.data.h==110 and tall.data.w==35 and tall.data.slots.ataque_1.hitbox.position.x==40 and tall.data.slots.ataque_2.projectile.spawn_y==-55)
	check("phase with explicit tall skin gets one scale",tall.set_phase("tall_phase") and _check_shape(tall,166,49,9) and _close(tall.data.slots.ataque_1.hitbox.position.x,40*RATIO) and _close(tall.data.slots.ataque_2.projectile.spawn_y,-55*RATIO))
	check("return restores chosen tall skin exactly",tall.set_phase("base") and _check_shape(tall,166,49,9) and _close(tall.data.slots.ataque_1.hitbox.position.x,20*RATIO))
	check("full mirror borrows selected size once",classic.begin_mirror(tall,1.15) and _check_shape(classic,166,49,9) and _close(classic.data.slots.ataque_1.hitbox.position.x,20*RATIO) and _close(classic.data.slots.ataque_1.damage[0].amount,69))
	check("mirror phase switch reconstructs canonical geometry",classic.set_phase("plain") and classic.data.h==110 and classic.data.slots.ataque_1.hitbox.position.x==40)
	check("mirror returns to selected tall geometry without double scaling",classic.set_phase("base") and _check_shape(classic,166,49,9) and _close(classic.data.slots.ataque_1.hitbox.position.x,20*RATIO))
	classic.end_roster_mirror()
	check("mirror removal restores own classic combat",_check_shape(classic,94,30,1) and classic.data.slots==original_slots and _check_shape(tall,166,49,9))
	check("Kirby-style borrowed attack preserves body and vertical proportions",classic.copy_random_from(tall,"ulti",{"duration":30,"head":false},"ataque_1") and _check_shape(classic,94,30,1) and _close(classic.data.slots.ulti.hitbox.position.y,-70) and _close(classic.data.slots.ulti.damage[0].amount,60))
	classic.restore_copied_skill()
	var palito:=Fighter.new()
	palito.fight=arena;palito.setup(CharDB.get_character("palito"),1,CharDB.get_skin_res("palito"))
	palito.opp=tall;add_child(palito);palito.reset_round(Vector2(320,Game.GROUND_Y),1);palito.sync_palito_adaptation()
	check("Palito observes effective height, unchanged damage bonus formula",palito.data.h==166 and _close(palito.palito_damage_bonus,Fighter.adaptive_damage_addition(original.slots)))
	palito.queue_free()
	_place(1,classic,tall,350)
	check("reset and imports leave canonical record intact",_check_shape(classic,94,30,1) and _check_shape(tall,166,49,9) and original.slots==original_slots and original.hurtboxes==original_boxes and original.h==94 and original.w==30)
	arena.queue_free()
	await get_tree().process_frame
	Game.p1_skin="tall";Game.p2_skin="default"
	arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight"
	check("swapped player selection independently chooses both heights",arena.f1.skin.id=="tall" and arena.f2.skin.id=="default" and _check_shape(arena.f1,166,49,9) and _check_shape(arena.f2,94,30,1))
	check("both skin selections still retain original source identity and attacks",arena.f1.data.id==CID and arena.f2.data.id==CID and _close(arena.f1.data.slots.ataque_1.hitbox.position.x,20*RATIO) and arena.f2.data.slots==original_slots and original.slots==original_slots)
	arena.queue_free()
	await get_tree().process_frame
	print("SKIN_COMBAT_GEOMETRY: ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
