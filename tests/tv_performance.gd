extends Node
## Real TV performance branch, exact texture pixels/geometry and responsive load.
var checks := 0
var fails := 0
var last_progress := 0
var actual_ids: Array[String] = []

func check(label: String, passed: bool) -> void:
	checks += 1
	print("TV PERF ", label, ": ", passed)
	if not passed:
		fails += 1


func _fixture() -> Image:
	var fw := 400
	var fh := 320
	var img := Image.create_empty(fw * 20, fh, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for index in range(20):
		if index == 7:
			continue
		var x := 100 + (index * 13) % 40
		var y := 40 + (index * 7) % 45
		img.fill_rect(Rect2i(index * fw + x, y, 116 + index % 6, 208), Color(0.8, 0.2 + index * 0.02, 0.1, 1))
		img.fill_rect(Rect2i(index * fw + x + 8, y + 12, 42, 114), Color(0.2, 0.6, 0.9, 0.45))
	return img


func _compact_pixels() -> void:
	var img := _fixture()
	var start := Time.get_ticks_usec()
	var data := CharDB._compact_tv_sheet(img, 400, 20, true)
	var us := Time.get_ticks_usec() - start
	check("compact atlas exists", not data.is_empty())
	if data.is_empty():
		return
	var raw := img.get_width() * img.get_height() * 4
	check("compact allocation saves at least 50%", int(data.texture_bytes) <= raw / 2)
	check("all pages fit in TV 2048x2048", data.compact_pages.all(func(p): return p.get_width() <= CharDB.TV_ATLAS_PAGE and p.get_height() <= CharDB.TV_ATLAS_PAGE))
	check("exactly 20 logical frames", data.frame_regions.size() == 20 and data.bounds_frames == 20)
	check("blank frame is still blank, not removed", data.frame_regions[7].page == -1)
	check("idle first-frame crop preserves original full coordinates", data.frame_regions[0].offset == Vector2i.ZERO and data.frame_regions[0].source.size == Vector2i(400,320))
	check("first/last alpha bounds unchanged", data.first_bounds == img.get_region(Rect2i(0,0,400,320)).get_used_rect() and data.last_bounds == img.get_region(Rect2i(7600,0,400,320)).get_used_rect())
	data.merge({"fw":400,"fh":320,"frames":20,"fps":18.0,"loop":true})
	var region := Rect2(115, 45, 50, 65)
	var mapped := CharDB.first_frame_region(data, region)
	check("copy-head logical region translated without resize", not mapped.is_empty() and mapped.region.size == region.size and mapped.tex == data.compact_pages[data.frame_regions[0].page])
	check("empty and tiny images stay on original path", CharDB._compact_tv_sheet(Image.create_empty(64,64,false,Image.FORMAT_RGBA8),32,2).is_empty())
	if DisplayServer.get_name() != "headless":
		var pixels_equal := true
		var page_images: Array[Image] = []
		for tex in data.compact_pages:
			page_images.append(tex.get_image())
		for i in range(20):
			var original := img.get_region(Rect2i(i*400,0,400,320))
			var rebuilt := Image.create_empty(400,320,false,Image.FORMAT_RGBA8)
			rebuilt.fill(Color(0,0,0,0))
			var entry: Dictionary = data.frame_regions[i]
			if int(entry.page) >= 0:
				rebuilt.blit_rect(page_images[entry.page], entry.source, entry.offset)
			pixels_equal = pixels_equal and rebuilt.get_data() == original.get_data()
		check("pixel-for-pixel reconstruction of 20 frames, including alpha", pixels_equal)
	print("TV PERF BENCH fixture bytes original=", raw, " compact=", data.texture_bytes, " savings=", 100.0 * (1.0 - float(data.texture_bytes) / raw), "% pack time_us=",us)
	var opaque := Image.create_empty(400 * 12,300,false,Image.FORMAT_RGBA8)
	opaque.fill(Color.WHITE)
	check("opaque sheet not repacked", CharDB._compact_tv_sheet(opaque,400,12).is_empty())


func _profile_hud() -> void:
	check("TV forced profile enabled", Game.tv_performance_enabled())
	check("render cap 60 and physics 60", Engine.max_fps == 60 and Engine.physics_ticks_per_second == 60)
	var window: Window = get_window()
	check("TV retains 1280x720 logical viewport", window.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and window.content_scale_size == Vector2i(1280,720))
	var hud := FightHud.new()
	var count := 0
	for i in range(120):
		if hud._tv_hud_due(1.0/60.0, false):
			count += 1
	check("60 Hz HUD generates 30 Hz draw requests", count == 60)
	check("urgent damage/round changes always draw immediately", hud._tv_hud_due(0, true))
	count = 0
	for i in range(30):
		if hud._tv_hud_due(1.0/25.0, false):
			count += 1
	check("slow TVs still update HUD every rendered frame", count == 30)
	hud.free()
	print("TV PERF BENCH HUD 120/60 requests; game logic unchanged")


func _package(path: String) -> void:
	var result = CharDB.import_cha(path)
	check("package import " + path.get_file(), result.ok and result.warnings.is_empty())
	if not result.ok:
		return
	var ch = CharDB.get_character(result.character.id)
	actual_ids.append(ch.id)
	var total_original := 0
	var total_compact := 0
	var sheets := 0
	var compact_sheets := 0
	var parity := true
	var warnings: Array = []
	for skin in ch.skins:
		var pack = CharDB._open_pack(ch)
		var loaded := {}
		var budget := [CharDB.MAX_TEXTURE_BYTES]
		for group in ["anims", "attacks", "air_attacks", "projectiles", "entities", "effects", "props"]:
			for key in skin[group]:
				var spec: Dictionary = skin[group][key]
				var a = CharDB._load_anim(pack, spec, loaded, budget, "%s %s.%s" % [ch.id, group, key], warnings, true)
				if a == null:
					parity = false
					continue
				parity = parity and a.fw * a.frames == a.width and a.frames == spec.frames and a.fps == spec.fps and a.loop == spec.loop
		for part in skin.get("body_parts", []):
			for k in part.anims:
				var a = CharDB._load_anim(pack, part.anims[k], loaded, budget, "%s body_parts.%s.%s" % [ch.id, part.id, k], warnings, true)
				parity = parity and a != null and a.frames == part.anims[k].frames
		for a in loaded.values():
			sheets += 1
			total_original += int(a.width) * int(a.fh) * 4
			total_compact += int(a.texture_bytes)
			if a.has("compact_pages"):
				compact_sheets += 1
				parity = parity and a.compact_pages.all(func(p): return p.get_width() <= CharDB.TV_ATLAS_PAGE and p.get_height() <= CharDB.TV_ATLAS_PAGE)
		pack.close()
	check("all animations and Android bounds preserved " + ch.id, parity and warnings.is_empty())
	check("real texture memory never increases " + ch.id, total_compact <= total_original)
	if total_original > 0:
		print("TV PERF BENCH real ", ch.id, " sheets=", sheets, " compact=", compact_sheets, " original_MiB=", float(total_original) / 1048576, " compact_MiB=", float(total_compact) / 1048576, " savings=", 100.0 * (1.0-float(total_compact)/total_original), "%")
	var spec := CharDB.skin_spec(ch, "")
	last_progress = 0
	var before := Engine.get_process_frames()
	var incremental := await CharDB.get_skin_res_incremental(ch.id, spec.id, func(done: int, total: int): last_progress = done)
	check("incremental skin complete and yields frames "+ch.id, not incremental.is_empty() and Engine.get_process_frames() > before and last_progress > 0 and incremental.warnings.is_empty())
	check("sync preflight reuses exact skin, not decoding twice "+ch.id, is_same(incremental, CharDB.get_skin_res(ch.id, spec.id)))
	var audio := await CharDB.get_sounds_incremental(ch.id, func(_done: int,_total: int): pass)
	check("all audio reused by synchronous path "+ch.id, audio == CharDB.get_sounds(ch.id))
	var actor := Fighter.new()
	actor.setup(ch, 1, incremental, audio)
	actor.round_protection = 0
	actor.state = Fighter.S.IDLE
	if incremental.anims.has("idle") and incremental.body_parts.is_empty() and str(ch.visual_mode) == "assets":
		var idle: Dictionary = incremental.anims.idle
		var requests := 0
		for i in range(120):
			actor.state_t = i
			if actor._tv_sprite_needs_redraw():
				requests += 1
		check("idle redraws only on changed sprite frames "+ch.id, requests <= ceili(2.0 * idle.fps) + 1 and requests > 0)
		actor.flash = 3
		check("hit flash never throttled "+ch.id, actor._tv_sprite_needs_redraw() and actor._tv_sprite_needs_redraw())
		print("TV PERF BENCH fighter ",ch.id," redraw requests=",requests,"/120")
	actor.free()
	CharDB.release_battle_resources()
	check("leaving battle releases heavy data", CharDB._skin_cache.is_empty() and CharDB._sound_cache.is_empty())


## Real heavy-character regression: Esmeralda has a separate large dragon
## skin. Import it without decoding every atlas twice; the menu is responsible
## for warming the alternate form before the first combat tick.
func _add_phase_regression_package() -> void:
	var path := OS.get_environment("FC_PHASE_WARM_PACK")
	if path.is_empty() and FileAccess.file_exists("res://character-packs/Esmeralda.CHA"):
		path = "res://character-packs/Esmeralda.CHA"
	if path.is_empty():
		return
	var imported := CharDB.import_cha(path)
	check("heavy phase package imported", imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		return
	actual_ids.erase(str(imported.character.id))
	actual_ids.push_front(str(imported.character.id))
	CharDB.release_battle_resources()
	var plan := CharDB.match_skin_plan([[actual_ids[0], "", "base"], ["palito", "", "base"]])
	check("dragon included in bounded match plan", plan.any(func(e): return e.id == actual_ids[0] and e.skin == "dragon" and not e.required))
	check("planning never decodes roster textures", CharDB._skin_cache.is_empty() and plan.size() <= CharDB.TV_SKIN_CACHE_LIMIT)
	# Even with a many-form opponent, reserve the single-form fighter's one
	# alternative. Build metadata only; do not open any fake package.
	var source: Dictionary = CharDB.get_character(actual_ids[0])
	var fake: Dictionary = source.duplicate(true)
	fake.id = "fixture_many_forms"
	fake.skins = []
	fake.phases = {}
	for sid in ["default", "f1", "f2", "f3", "f4", "f5"]:
		var spec: Dictionary = source.skins[0].duplicate(true)
		spec.id = sid
		fake.skins.append(spec)
		if sid != "default":
			fake.phases[sid] = {"skin_id": sid}
	CharDB.characters[fake.id] = fake
	var prioritized := CharDB.match_skin_plan([[fake.id, "default", "base"], [actual_ids[0], "", "base"]])
	check("single alternate wins priority against many phases", prioritized.size() == CharDB.TV_SKIN_CACHE_LIMIT and prioritized.any(func(e): return e.id == actual_ids[0] and e.skin == "dragon"))
	CharDB.characters.erase(fake.id)


func _real_menu_entry() -> void:
	if actual_ids.is_empty():
		return
	Game.mode = "versus"
	Game.p1_id = actual_ids[0]
	Game.p2_id = "palito"
	Game.p1_skin = ""
	Game.p2_skin = ""
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	Game.show_vs_intro = false
	Game.announcer = false
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	check("selection menu alive before loading fight", main.current_name == "select")
	Game.goto("fight")
	check("TV loading overlay appears immediately", is_instance_valid(main._boot_overlay))
	var frames := 0
	var progress_seen := false
	while main.current_name != "fight" and frames < 3600:
		await get_tree().process_frame
		frames += 1
		if is_instance_valid(main._boot_overlay) and main._boot_bar.value > 0:
			progress_seen = true
	check("progress displayed between real decode batches", progress_seen and frames > 2)
	check("real fight scene created with both intended IDs", main.current_name == "fight" and main.current.f1.data.id == actual_ids[0] and main.current.f2.data.id == "palito")
	if main.current_name == "fight":
		check("fight retains selected skin and all four attacks", main.current.f1.skin.has_sprites and main.current.f1.data.slots.has_all(["ataque_1","ataque_2","ataque_3","ulti"]))
		main.current.set_physics_process(false)
		if actual_ids[0] == "monster_waifu":
			var fighter: Fighter = main.current.f1
			var ready: Dictionary = fighter.prepared_phase_skins.get("dragon", {})
			check("real fight holds dragon before transformation", not ready.is_empty() and ready.has_sprites and not ready.attacks.is_empty())
			# Simulate a later LRU eviction by copying an unrelated skin. A
			# battle-held reference must still avoid synchronous ZIP decoding.
			CharDB._skin_cache.erase("monster_waifu/dragon")
			main.current.phase = "fight"
			fighter.energy = fighter.energy_max
			var started := Time.get_ticks_usec()
			fighter.start_attack("ulti")
			var elapsed := Time.get_ticks_usec() - started
			check("actual ultimate transforms with retained art", fighter.phase_id == "dragon" and fighter.skin == ready and fighter.phase_remaining == 3600)
			check("phase transition does not reopen evicted skin", not CharDB._skin_cache.has("monster_waifu/dragon"))
			check("phase transition under one frame", elapsed < 16667)
			print("PHASE PRELOAD BENCH ",float(elapsed)/1000.0," ms")
			# The exact published dragon also uses the new shared aerial guard.
			for i in range(200):
				main.current._fight_tick({}, {})
			for i in range(6):
				var input := {"jump": i % 2 == 0}
				fighter.record_input(input)
				main.current._fight_tick(input, {})
			check("Esmeralda dragon takes flight from real inputs", fighter.flying and fighter.phase_id == "dragon")
			var flight_origin := fighter.pos
			for i in range(20):
				var input := {"shield":true}
				fighter.record_input(input)
				main.current._fight_tick(input, {})
			check("Esmeralda dragon holds air guard with own art", fighter.flying and fighter.state == Fighter.S.GUARD and fighter.pos.is_equal_approx(flight_origin) and fighter._current_anim() == ready.anims.guard)
			for i in range(10):
				var input := {"shield":true,"move":1.0,"vertical":-0.5}
				fighter.record_input(input)
				main.current._fight_tick(input, {})
			check("Esmeralda dragon moves in guard", fighter.state == Fighter.S.GUARD and fighter.flying and fighter.pos.x > flight_origin.x and fighter.pos.y < flight_origin.y)
			fighter.set_phase("base")
			main.current._fight_tick({"shield":true}, {})
			check("Esmeralda base loses flight guard after reversion", not fighter.flying and fighter.state != Fighter.S.GUARD)

	main.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	_profile_hud()
	_compact_pixels()
	var paths := OS.get_environment("FC_TV_TEST_PACKS").split(";", false)
	# Normal CI includes the user's modular package; synthetic suite still runs
	# if it was intentionally removed or the test is used with a sparse checkout.
	if paths.is_empty():
		for path in ["res://character-packs/Bumblebee.CHA", "res://character-packs/Megatron.CHA"]:
			if FileAccess.file_exists(path):
				paths.append(path)
	for path in paths:
		await _package(path)
	_add_phase_regression_package()
	await _real_menu_entry()
	print("TV PERF TOTAL ", checks, " FAILS ", fails)
	get_tree().quit(0 if fails == 0 else 1)
