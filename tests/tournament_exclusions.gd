extends Node
## Run with TOURNAMENT_EXCLUSIONS_TEST=1 and isolated XDG_DATA_HOME.
## Repeat with TOURNAMENT_EXCLUSIONS_RESTART=1 against the same isolated data
## to verify that a new process reads the stored exclusion and active tournament.

var fails := 0

func expect(label: String, result: bool) -> void:
	print("TOURNAMENT EXCLUSIONS ", label, ": ", result)
	if not result:
		fails += 1


func _ready() -> void:
	if OS.get_environment("TOURNAMENT_EXCLUSIONS_TEST") != "1":
		push_error("Use an isolated test profile for the tournament regression.")
		get_tree().quit(1)
		return
	if OS.get_environment("TOURNAMENT_EXCLUSIONS_RESTART") == "1":
		call_deferred("_verify_restart")
	else:
		call_deferred("_run")


func _verify_restart() -> void:
	expect("real process restart loads persisted excluded CHA", Game.tournament_excluded_ids.has("sombra") and CharDB.ids().has("sombra"))
	expect("real process restart preserves excluded manikin by ID", Game.tournament_excluded_ids.has("tutorial_dummy") and CharDB.ids().has("tutorial_dummy") and not AITraining.tournament_eligible(CharDB.ids()).has("tutorial_dummy"))
	expect("real process restart retains active tournament rounds", AITraining.tournament.get("active", false) and int(AITraining.tournament.get("rounds", 0)) >= 2)
	var pair := AITraining.resume_tournament(CharDB.ids())
	expect("real process restart resumes eligible pair", not pair.is_empty() and AITraining.tournament_eligible(CharDB.ids()).has(pair.p1_id) and AITraining.tournament_eligible(CharDB.ids()).has(pair.p2_id) and pair.p1_id != pair.p2_id)
	print("TOURNAMENT RESTART FAILS ", fails)
	get_tree().quit(0 if fails == 0 else 1)


func _button(screen: Control, id: String) -> Button:
	for item in screen.items:
		if item.id == id:
			return item.button
	return null


func _checkbox(screen: Control, id: String) -> CheckBox:
	for check in screen.exclusion_checks:
		if str(check.get_meta("character_id", "")) == id:
			return check
	return null


func _remaining_ids(screen: Control) -> Array:
	var out := []
	for check in screen.exclusion_checks:
		if not check.button_pressed:
			out.append(str(check.get_meta("character_id", "")))
	return out


func _run() -> void:
	var ids := CharDB.ids()
	expect("at least 4 loaded", ids.size() >= 4)
	expect("manikin uniquely installed", ids.count("tutorial_dummy") == 1 and CharDB.menu_ids().count("tutorial_dummy") == 1)
	var other_ids: Array = ids.filter(func(id): return id != "tutorial_dummy")
	if other_ids.size() < 3 or not ids.has("tutorial_dummy"):
		get_tree().quit(1)
		return
	# Preserve the original pre-manikin tournament pair and champion replacement.
	var eligible: Array = other_ids.slice(other_ids.size() - 2)
	var replacement: String = str(other_ids[0])
	var memory_before: Dictionary = AITraining._payload().duplicate(true)
	Game.show_vs_intro = false
	Game.mode = "ai_tournament"
	var manager = load("res://scripts/main.gd").new()
	add_child(manager)
	await get_tree().process_frame
	var screen = manager.current
	screen.set_process(false)
	expect("actual select menu: exclusion button", _button(screen, "exclusions") != null)
	_button(screen, "exclusions").pressed.emit()
	await get_tree().process_frame
	expect("all loaded characters shown", screen.exclusion_checks.size() == ids.size())
	var shown: Array = []
	var rows_match := true
	for check in screen.exclusion_checks:
		var id := str(check.get_meta("character_id", ""))
		rows_match = rows_match and ids.has(id) and not shown.has(id) and check.text == str(CharDB.get_character(id).get("name", id))
		shown.append(id)
	expect("all checkboxes map one-to-one to actual stable IDs", rows_match and shown.size() == ids.size())
	expect("manikin appears by actual name despite different roster order", _checkbox(screen, "tutorial_dummy") != null and shown == CharDB.menu_ids())
	if not rows_match or shown.size() != ids.size() or _checkbox(screen, "tutorial_dummy") == null:
		get_tree().quit(1)
		return
	# Check narrow layout in actual dialog controls. Project scales canvas to
	# 1280x720 normally; forcing 640 here also covers non-scaled layouts.
	var prior_size: Vector2 = screen.size
	screen.size = Vector2(640, 640)
	for i in range(5):
		await get_tree().process_frame
	var modal_rect: Rect2 = screen.exclusions_box.get_global_rect()
	var within := true
	for control in screen.exclusion_controls.slice(-3):
		within = within and modal_rect.encloses(control.get_global_rect())
	expect("640px dialog controls in bounds", within and modal_rect.size.x <= 640.1)
	screen.size = prior_size
	for i in range(5):
		await get_tree().process_frame
	# Choose real characters by stable identity, never by visual row index.
	# Explicitly exercise exclusion of the newly added normal manikin.
	for id in ids:
		_checkbox(screen, id).button_pressed = id != eligible[0]
	expect("blocks fewer than two", screen.exclusion_apply.disabled and screen.exclusion_count.text.begins_with("1 habilitados"))
	_checkbox(screen, eligible[1]).button_pressed = false
	expect("allows exactly two", not screen.exclusion_apply.disabled and screen.exclusion_count.text.begins_with("2 habilitados"))
	var expected_excluded: Array = ids.filter(func(id): return not eligible.has(id))
	var remaining: Array = _remaining_ids(screen)
	expect("actual checkbox identities match two allowed IDs", remaining.size() == 2 and remaining.has(eligible[0]) and remaining.has(eligible[1]))
	expect("manikin checkbox explicitly excluded", _checkbox(screen, "tutorial_dummy").button_pressed)
	screen.exclusion_apply.pressed.emit()
	await get_tree().process_frame
	expect("apply and persist by ID", Game.tournament_excluded_ids == expected_excluded and FileAccess.file_exists("user://settings.cfg"))
	expect("no history or roster changes when saving exclusion", ids == CharDB.ids() and memory_before == AITraining._payload())
	Game.tournament_excluded_ids.clear()
	Game._load_settings()
	expect("preferences survive reload", Game.tournament_excluded_ids == expected_excluded)
	expect("manikin excluded after settings reload", not AITraining.tournament_eligible(ids).has("tutorial_dummy"))
	_button(screen, "fight").pressed.emit()
	screen._start_fight()
	await get_tree().create_timer(0.5).timeout
	expect("actual fight menu entry starts only eligible fighters", manager.current_name == "fight")
	var fight = manager.current
	fight.set_physics_process(false)
	expect("first match has both unique allowed IDs", eligible.has(fight.f1.data.id) and eligible.has(fight.f2.data.id) and fight.f1.data.id != fight.f2.data.id)
	# Exercise real round-end/advance path twice. No AI training data is erased.
	for i in range(2):
		fight.f1.sounds = {}
		fight.f2.sounds = {}
		fight.f2.revive_used = true
		fight.f2.health = 0.0
		fight.phase = "fight"
		fight._end_round()
		var next: Dictionary = fight.tournament_next
		expect("rotation %d eligible and distinct" % i, eligible.has(next.get("p1_id")) and eligible.has(next.get("p2_id")) and next.get("p1_id") != next.get("p2_id"))
		fight._advance_tournament()
		await get_tree().create_timer(0.5).timeout
		fight = manager.current
		fight.set_physics_process(false)
		expect("actual next fight %d only eligible" % i, eligible.has(fight.f1.data.id) and eligible.has(fight.f2.data.id))
	# Simulate menu return and exclude the current champion; keep the other and add one.
	var former_champ: String = AITraining.tournament.champion_id
	var old_rounds: int = AITraining.tournament.rounds
	var before_resume: Dictionary = AITraining._payload().duplicate(true)
	fight._to_select()
	await get_tree().create_timer(0.5).timeout
	screen = manager.current
	screen.set_process(false)
	_button(screen, "exclusions").pressed.emit()
	await get_tree().process_frame
	_checkbox(screen, former_champ).button_pressed = true
	_checkbox(screen, replacement).button_pressed = false
	screen.exclusion_apply.pressed.emit()
	await get_tree().process_frame
	expect("saved champion still in historical learning, all loaded", before_resume == AITraining._payload() and CharDB.ids() == ids)
	var changed_eligible := AITraining.tournament_eligible(ids)
	# Reload the saved tournament (simulates next session) before resuming via UI.
	AITraining.load_local()
	expect("saved rounds persisted", int(AITraining.tournament.rounds) == old_rounds)
	expect("menu displays resume", _button(screen, "fight").text == "REANUDAR TORNEO")
	_button(screen, "fight").pressed.emit()
	screen._start_fight()
	await get_tree().create_timer(0.5).timeout
	fight = manager.current
	fight.set_physics_process(false)
	expect("resume replaces disallowed champion", changed_eligible.has(fight.f1.data.id) and changed_eligible.has(fight.f2.data.id) and fight.f1.data.id != former_champ and fight.f2.data.id != former_champ)
	expect("resume preserves progress", int(AITraining.tournament.rounds) == old_rounds and int(AITraining.tournament.streak) == 0)
	expect("fewer than two on removed roster rejected", AITraining.resume_tournament([changed_eligible[0]]).is_empty())
	# Excluded fighters remain available outside tournament mode.
	Game.mode = "ai_vs_ai"
	Game.p1_id = former_champ
	Game.p2_id = str(changed_eligible[0])
	fight._rematch()
	await get_tree().create_timer(0.5).timeout
	fight = manager.current
	fight.set_physics_process(false)
	expect("other modes unaffected", fight.f1.data.id == former_champ)
	# An actual .CHA import is eligible by default. Removing it updates the
	# roster, and reimporting it preserves any previous exclusion by stable ID.
	var imported := CharDB.import_cha("res://samples/sombra.cha")
	expect("real CHA imported", imported.get("ok", false) and CharDB.ids().has("sombra"))
	expect("new import eligible by default", AITraining.tournament_eligible(CharDB.ids()).has("sombra"))
	var with_sombra: Array[String] = Game.tournament_excluded_ids.duplicate()
	with_sombra.append("sombra")
	expect("exclude imported character", Game.save_tournament_exclusions(with_sombra))
	var history_after_import := AITraining._payload().duplicate(true)
	expect("remove imported character from roster", CharDB.remove_user("sombra") and not CharDB.ids().has("sombra"))
	expect("removed character not eligible", not AITraining.tournament_eligible(CharDB.ids()).has("sombra"))
	var reimported := CharDB.import_cha("res://samples/sombra.cha")
	expect("reimported ID remains excluded", reimported.get("ok", false) and CharDB.ids().has("sombra") and not AITraining.tournament_eligible(CharDB.ids()).has("sombra"))
	expect("no learning erased on removal/reimport", history_after_import == AITraining._payload())
	print("TOURNAMENT EXCLUSION FAILS ", fails)
	get_tree().quit(0 if fails == 0 else 1)
