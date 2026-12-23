extends Node
## Ejecutar con Godot --headless --path . res://tests/arc_slam.tscn
## Prueba sin paquetes externos usando luchadores integrados en ambos lados.

func _ready() -> void:
	Game.mode = "versus"
	Game.show_vs_intro = false
	Game.announcer = false
	Game.p1_id = "filo"
	Game.p2_id = "arcano"
	var raw := {
		"kind": "melee", "startup": 5, "active": 16, "recovery": 45,
		"damage": [{"type": "impact", "amount": 100}],
		"hitbox": {"x": 0, "y": -130, "w": 90, "h": 120},
		"arc_slam": {"frames": 28, "height": 210, "distance": 180, "speed": 33},
	}
	var previous := CharDB._perms
	var errors := []
	CharDB._perms = []
	CharDB._norm_attack(raw, "ataque_2", errors)
	assert(not errors.is_empty())
	errors.clear()
	CharDB._perms = ["movement"]
	var skill := CharDB._norm_attack(raw, "ataque_2", errors)
	assert(errors.is_empty())
	raw.arc_slam.frames = 200
	CharDB._norm_attack(raw, "ataque_2", errors)
	assert(not errors.is_empty())
	CharDB._perms = previous
	var scene = load("res://scripts/fight_screen.gd").new()
	add_child(scene)
	scene.set_physics_process(false)
	for dir in [1, -1]:
		scene._start_round()
		scene.phase = "fight"
		var actor: Fighter = scene.f1 if dir == 1 else scene.f2
		var victim: Fighter = actor.opp
		actor.pos = Vector2(640 - 200 * dir, Game.GROUND_Y)
		victim.pos = Vector2(640 + 100 * dir, Game.GROUND_Y)
		var original: Dictionary = actor.data
		actor.data = original.duplicate(false)
		actor.data.slots = original.slots.duplicate(false)
		actor.data.slots.ataque_2 = skill
		actor.start_attack("ataque_2")
		var carried := 0
		var hits := 0
		var min_y := victim.pos.y
		for i in 105:
			var hp := victim.health
			actor.record_input({})
			victim.record_input({})
			scene._fight_tick({}, {})
			if actor.carrying_arc():
				carried += 1
				min_y = minf(min_y, victim.pos.y)
				assert(victim.health == hp)
			if victim.health < hp:
				hits += 1
				assert(is_equal_approx(victim.pos.y, Game.GROUND_Y))
				assert(is_equal_approx(hp - victim.health, 100.0))
		assert(carried == 28 and hits == 1 and min_y < Game.GROUND_Y - 200)
		actor.data = original
	print("arc_slam PASS")
	scene.queue_free()
	await get_tree().create_timer(1.5).timeout
	get_tree().quit()
