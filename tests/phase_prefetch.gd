extends Node
## Native deterministic regression. The tiny synthetic ZIP exercises real
## import, atlas loading, render-clock prefetch, casts and scene cleanup.
var fails := 0
var checks := 0
const ID := "prefetch_fixture"
const FORMS := ["base", "one", "two", "three", "four"]
const COLORS := [Color.RED, Color.ORANGE, Color.GREEN, Color.CYAN, Color.MAGENTA]

func check(label: String, ok: bool) -> void:
	checks += 1
	print("PHASE WORKER ", label, ": ", ok)
	if not ok:
		fails += 1

func _json(zip: ZIPPacker, path: String, data: Dictionary) -> void:
	zip.start_file(path)
	zip.write_file(JSON.stringify(data).to_utf8_buffer())
	zip.close_file()

func _fixture() -> String:
	var path := "user://prefetch_fixture.CHA"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var strike := {"id":"strike","kind":"melee","startup":2,"active":1,"recovery":2,"cost":0,
		"damage":[{"type":"physical","amount":0}],"hitbox":{"x":4,"y":-12,"w":8,"h":8}}
	_json(zip,"strike.json",strike)
	_json(zip,"guard.json",{"meter":100,"regen":0.4,"mitigation":0.6})
	var skins: Array = []
	var phases: Array = []
	for i in range(FORMS.size()):
		var id: String = FORMS[i]
		var art := Image.create(80,40,false,Image.FORMAT_RGBA8)
		art.fill(COLORS[i])
		var file := id + ".png"
		zip.start_file(file)
		zip.write_file(art.save_png_to_buffer())
		zip.close_file()
		var anim := {"file":file,"frames":2,"fps":6}
		var sprites := {}
		var attacks := {}
		for key in ["idle","walk","air","hit","guard","ko"]:
			sprites[key] = anim
		for key in CharDB.ATTACK_SLOTS:
			attacks[key] = anim
		skins.append({"id":id,"name":id,"portrait":file,"sprites":sprites,"attacks":attacks})
		var transform: Dictionary = strike.duplicate(true)
		transform.id = id + "_transform"
		transform.startup = 20
		if i + 1 < FORMS.size():
			transform.phase = FORMS[i+1]
		_json(zip,id + "_ulti.json",transform)
		if id != "base":
			phases.append({"id":id,"name":id,"skin_id":id,"slots":{"ulti":id+"_ulti.json"}})
	var c := {"name":"Prefetch Fixture","visual_mode":"assets","portrait":"base.png",
		"stats":{"health":1000,"width":50,"height":150,"speed":5,"jump":12,"energy_max":100},
		"slots":{"ataque_1":"strike.json","ataque_2":"strike.json","ataque_3":"strike.json","ulti":"base_ulti.json","escudo":"guard.json"},
		"skins":skins,"phases":phases}
	_json(zip,"character.json",c)
	_json(zip,"manifest.json",{"id":ID,"name":"Prefetch Fixture","version":"1.0.0","author":"Fixture","api_version":1,"permissions":["phase","visual"]})
	zip.close()
	return path

func _fight(same: bool = false):
	CharDB.release_battle_resources()
	Game.mode="versus";Game.relay=false;Game.p1_id=ID;Game.p1_skin="base";Game.p1_phase="two"
	Game.p2_id=ID if same else "tutorial_dummy";Game.p2_skin="base" if same else "white";Game.p2_phase="four" if same else "base";Game.show_vs_intro=false;Game.random_events=false
	var arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	arena.phase="fight"
	arena.phase_t=0
	return arena

func _drain(ms: int=10000) -> bool:
	var end:=Time.get_ticks_msec()+ms
	while CharDB.phase_prefetch_pending() and Time.get_ticks_msec()<end:
		await get_tree().process_frame
	return not CharDB.phase_prefetch_pending()

func _resident(arena) -> int:
	var keys := {}
	for key in CharDB._skin_cache:
		keys[key]=true
	for actor in [arena.f1,arena.f2]:
		for sr in [actor.base_skin,actor.skin]:
			keys["%s/%s"%[actor.base_data.id,sr.id]]=true
		for sid in actor.prepared_phase_skins:
			keys["%s/%s"%[actor.base_data.id,sid]]=true
	return keys.size()

func _ready() -> void:
	if OS.has_feature("web"):
		get_tree().quit(0);return
	if Game.deferred_startup():
		CharDB.reload()
	var imported:=CharDB.import_cha(_fixture())
	check("real fixture imported",imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported);get_tree().quit(1);return
	var arena=_fight()
	check("direct select uses chosen phase",arena.f1.phase_id=="two" and arena.f1.skin.id=="two")
	check("first reachable phase warmed by existing bounded plan",arena.f1.set_phase("three") and arena.f1.skin.id=="three")
	check("next target not already cached",not CharDB.phase_skin_is_cached(ID,"four"))
	check("request next authored target",arena._prefetch_next_phase(arena.f1) and CharDB.phase_prefetch_pending())
	# Guaranteed real task starts before the owner disappears, even on very
	# fast devices. Exit must not wait on or publish this canceled target.
	CharDB._process(0.0)
	check("worker owns an in-flight ZIP task",CharDB._phase_prefetch_thread!=null)
	arena.queue_free()
	await get_tree().process_frame
	check("canceled job disposed",await _drain())
	check("canceled target not cached",not CharDB.phase_skin_is_cached(ID,"four"))
	arena=_fight()
	arena.f1.set_phase("three")
	check("prefetch retried in new scene",arena._prefetch_next_phase(arena.f1))
	check("prefetch ready without changing phase",await _drain() and CharDB.phase_skin_is_cached(ID,"four") and arena.f1.phase_id=="three")
	check("strong references stay within four",_resident(arena)<=CharDB.TV_SKIN_CACHE_LIMIT)
	arena.f1.energy=arena.f1.energy_max
	arena.f1.start_attack("ulti")
	arena.f1.atk_frame=arena.f1.attack.startup
	arena.f1._tick_attack()
	check("real release uses correct next phase",arena.f1.phase_id=="four" and arena.f1.skin.id=="four")
	var a:Dictionary=arena.f1.skin.anims.idle
	var pixel:Color=a.tex.get_image().get_pixel(0,0)
	check("uploaded texture pixels and frame metadata unchanged",pixel.is_equal_approx(COLORS[4]) and a.frames==2 and a.fw==40 and a.fh==40 and a.fps==6)
	check("selected base and current still intact",arena.f1.base_skin.id=="base" and _resident(arena)<=CharDB.TV_SKIN_CACHE_LIMIT)
	arena.queue_free()
	await get_tree().process_frame
	check("normal completed scene cleared",await _drain())
	# A cast that completes before the worker has prepared all atlases
	# consumes the same in-flight result and synchronously completes only
	# the remaining tasks, without delaying the authored simulation tick.
	arena=_fight()
	arena.f1.set_phase("three")
	check("early release opens one job",arena._prefetch_next_phase(arena.f1))
	CharDB._process(0.0)
	arena.f1.energy=arena.f1.energy_max
	arena.f1.start_attack("ulti")
	arena.f1.atk_frame=arena.f1.attack.startup
	arena.f1._tick_attack()
	check("early release consumes job atomically",arena.f1.phase_id=="four" and arena.f1.skin.id=="four" and not CharDB.phase_prefetch_pending())
	check("no cache overflow on early release",_resident(arena)<=CharDB.TV_SKIN_CACHE_LIMIT)
	arena.queue_free()
	await get_tree().process_frame
	arena=_fight(true)
	arena.f1.set_phase("three")
	# Simulate an unrelated LRU consumer evicting a skin still referenced
	# by the other participant. Never allocate a second copy for the same ID.
	arena.f1.prepared_phase_skins.erase("four")
	CharDB._skin_cache.erase(ID+"/four")
	arena._prefetch_next_phase(arena.f1)
	check("identical fighter reuses other active resource",is_same(arena.f1.prepared_phase_skins.get("four",{}),arena.f2.skin) and not CharDB.phase_prefetch_pending())
	check("shared resources remain bounded",_resident(arena)<=CharDB.TV_SKIN_CACHE_LIMIT)
	arena.queue_free()
	await get_tree().process_frame
	CharDB.release_battle_resources()
	check("heavy cache released",CharDB._skin_cache.is_empty())
	print("PHASE WORKER TOTAL ",checks," FAILS ",fails)
	get_tree().quit(0 if fails==0 else 1)
