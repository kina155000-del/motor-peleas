extends Node
## Puntería: ayuda vertical, corrección antes de disparar y guía.
var failures := 0
var arena


func check(label: String, passed: bool) -> void:
	print("AIMING ", label, ": ", passed)
	if not passed:
		failures += 1


func _reset() -> void:
	arena._start_round(); arena.phase = "fight"
	arena.f1.pos.x = 300.0; arena.f2.pos.x = 800.0


func _ready() -> void:
	Game.show_vs_intro = false; Game.unlimited_time = true; Game.music_volume = 0
	Game.mode = "versus"; Game.stage_id = "arena"; Game.random_events = false
	Game.p1_id = "palito"; Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena); arena.set_physics_process(false)
	var f1: Fighter = arena.f1
	var f2: Fighter = arena.f2
	var spec := {"speed": 12.0, "vy": 0.0, "spawn_x": 45.0, "spawn_y": -95.0}
	_reset()
	check("rival a la misma altura: tiro recto", arena._projectile_velocity(f1, spec) == Vector2(12, 0))
	f2.pos.y -= 200.0
	var up: Vector2 = arena._projectile_velocity(f1, spec)
	check("rival en el aire: el tiro sube hacia él", up.y < -1.0 and up.x > 0.0 and is_equal_approx(up.length(), 12.0))
	f1.facing = -1
	check("mirando al otro lado no corrige", arena._projectile_velocity(f1, spec) == Vector2(-12, 0))
	f1.facing = 1
	Game.aim_assist = false
	check("con el interruptor apagado sale recto", arena._projectile_velocity(f1, spec) == Vector2(12, 0))
	Game.aim_assist = true
	f1.attack_aim = Vector2(1, 0)
	check("apuntar a mano manda", arena._projectile_velocity(f1, spec) == Vector2(12, 0))
	f1.attack_aim = Vector2.ZERO
	f2.pos = Vector2(400.0, f2.pos.y - 200.0)
	check("demasiado arriba no corrige", arena._projectile_velocity(f1, spec) == Vector2(12, 0))
	_reset()
	var shot: Dictionary = f1.data.slots.ataque_1.duplicate(true)
	shot.merge({"kind": "projectile", "startup": 8, "active": 2, "recovery": 8, "cost": 0,
		"projectile": {"speed": 12.0, "vy": 0.0, "spawn_x": 45.0, "spawn_y": -95.0, "w": 10.0, "h": 10.0, "lifetime": 60, "color": Color.WHITE, "pierce": false}}, true)
	f1.data = f1.data.duplicate(true)
	f1.data.slots.ataque_1 = shot
	f1.start_attack("ataque_1")
	var aim := {"aim": Vector2(1, -1).normalized(), "aim_stick": true}
	f1.record_input(aim); f1.tick(aim)
	check("se corrige la puntería antes de soltar", f1.attack_aim.y < -0.5)
	var keys := {"aim": Vector2(0, -1)}
	f1.record_input(keys)
	var guide := AimGuide.new()
	guide.fight = arena
	check("guía también con teclado o cruceta", guide._can_guide(f1))
	guide.free()
	print("AIMING FAILS ", failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
