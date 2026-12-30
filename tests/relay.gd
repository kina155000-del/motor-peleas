extends Node
var failures := 0

func check(label: String, ok: bool) -> void:
	print("  %s: %s" % [label, ok])
	if not ok:
		failures += 1

func _ready() -> void:
	var ids := CharDB.ids()
	Game.mode = "versus"
	Game.stage_id = "arena"
	Game.match_seed = 7
	Game.random_events = false
	Game.show_vs_intro = false
	Game.victory_cinematic = false
	Game.rounds_to_win = 2
	Game.relay = false
	Controls.relay = false
	Controls.reset_player(1)
	Controls.rebuild()
	var dleft := InputEventJoypadButton.new()
	dleft.button_index = JOY_BUTTON_DPAD_LEFT
	dleft.device = Controls.device_for(1)
	check("sin relevos la cruceta mueve", InputMap.event_is_action(dleft, "p1_left") and not InputMap.event_is_action(dleft, "p1_swap1"))
	Game.relay = true
	Game.relay_teams = {1: [], 2: []}
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.set_physics_process(false)
	await get_tree().process_frame
	dleft.device = Controls.device_for(1)
	check("en 3 vs 3 la cruceta releva", InputMap.event_is_action(dleft, "p1_swap1") and not InputMap.event_is_action(dleft, "p1_left"))
	var r: Relay = fight.relay
	check("tres por lado y una sola ronda", r.teams[0].size() == 3 and r.teams[1].size() == 3 and Game.rounds_needed() == 1)
	for i in 200:
		fight._physics_process(1.0 / 60.0)
		if fight.phase == "fight":
			break
	for i in 30:
		fight._physics_process(1.0 / 60.0)
	var first: Fighter = fight.f1
	var mate: Fighter = r.bench(0)[0]
	first.energy = 33.0
	fight._fight_tick({}, {})
	first.health = first.max_health * 0.5
	fight._fight_tick({}, {})
	fight.hitstop = 0
	fight._fight_tick({"swap1": true}, {})
	check("relevo por orden", fight.f1 == mate and mate.visible and not first.visible and fight.f2.opp == mate and mate.opp == fight.f2)
	var before := first.health
	var meter := first.energy
	for i in 120:
		fight._fight_tick({}, {})
	check("en espera recupera vida sin pasar de lo recuperable", first.health > before and first.health <= first.max_health * 0.76)
	check("conserva la ulti", is_equal_approx(first.energy, meter))
	fight._fight_tick({"swap%d" % (r.bench(0).find(first) + 1): true}, {})
	check("vuelve el mismo con su estado", fight.f1 == first and absf(first.energy - meter) < 1.0 and first.health < first.max_health)
	# K.O.: entra otro solo; el equipo cae cuando caen los tres.
	for n in 2:
		var down: Fighter = fight.f2
		down.revive_used = true
		down.health = 0.0
		down.ko(-down.facing)
		for i in Relay.KO_DELAY + 40:
			fight.hitstop = 0
			fight._fight_tick({}, {})
		check("K.O. %d da paso al siguiente" % (n + 1), fight.phase == "fight" and fight.f2 != down and fight.f2.health > 0.0)
	fight.f2.revive_used = true
	fight.f2.health = 0.0
	fight.f2.ko(1)
	fight.hitstop = 0
	fight._fight_tick({}, {})
	check("sin compañeros termina el combate", fight.phase == "round_end" and fight.wins == [1, 0])
	for i in 600:
		fight._physics_process(1.0 / 60.0)
		if fight.phase == "match_end":
			break
	check("una ronda decide la partida", fight.phase == "match_end" and fight.round_no == 1)
	get_tree().paused = false
	fight.queue_free()
	await get_tree().process_frame
	# Un combate completo CPU contra CPU debe terminar sin errores.
	Game.mode = "ai_vs_ai"
	Game.relay_teams = {1: [], 2: []}
	var cpu = load("res://scripts/fight_screen.gd").new()
	add_child(cpu)
	cpu.set_physics_process(false)
	var relieved := {}
	for i in 60000:
		cpu._physics_process(1.0 / 60.0)
		if cpu.relay != null:
			relieved[cpu.f1.get_instance_id()] = true
		if cpu.phase == "match_end":
			break
	check("CPU contra CPU termina usando los relevos", cpu.phase == "match_end" and relieved.size() >= 2)
	get_tree().paused = false
	cpu.queue_free()
	await get_tree().process_frame
	Game.relay = false
	print("RELAY %s" % ("OK" if failures == 0 else "FALLOS %d" % failures))
	get_tree().quit(1 if failures > 0 else 0)
