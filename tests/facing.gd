extends Node
## La mirada sigue al apuntar o caminar; sin indicar nada, al rival.
var failures := 0
var arena


func check(label: String, passed: bool) -> void:
	print("FACING ", label, ": ", passed)
	if not passed:
		failures += 1


func _step(i1: Dictionary = {}, i2: Dictionary = {}) -> void:
	arena.f1.record_input(i1); arena.f2.record_input(i2)
	arena._fight_tick(i1, i2)


func _reset() -> void:
	arena._start_round(); arena.phase = "fight"
	arena.f1.pos.x = 500.0; arena.f2.pos.x = 800.0


func _ready() -> void:
	Game.show_vs_intro = false; Game.unlimited_time = true; Game.music_volume = 0
	Game.mode = "versus"; Game.stage_id = "arena"; Game.random_events = false
	Game.p1_id = "palito"; Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena); arena.set_physics_process(false)
	var f1: Fighter = arena.f1
	var f2: Fighter = arena.f2
	_reset()
	_step({"move": -1.0}, {"move": 1.0})
	check("al caminar lejos se mira hacia donde se camina", f1.facing == -1 and f2.facing == 1)
	_step()
	check("quieto vuelve a mirar al rival", f1.facing == 1 and f2.facing == -1)
	_step({"aim": Vector2(-1, 0), "move": 1.0})
	check("apuntar manda sobre caminar", f1.facing == -1)
	_reset()
	_step({"move": -1.0, "a1": true})
	check("el ataque sale hacia donde se mira", f1.state == Fighter.S.ATTACK and f1.facing == -1)
	_reset()
	_step({"shield": true})
	check("escudo sin dirección encara al rival", f1.state == Fighter.S.GUARD and f1.facing == 1)
	_step({"shield": true, "move": -1.0})
	check("con escudo se puede girar", f1.facing == -1)
	_reset()
	var brain := NpcBrain.new(5)
	var inp := {"move": -1.0, "a1": true}
	brain._face_foe(inp, f1, f2)
	check("la CPU encara al atacar retrocediendo", inp.get("face", 0) == 1)
	inp = {"move": -1.0}
	brain._face_foe(inp, f1, f2)
	check("la CPU mira hacia donde camina", not inp.has("face"))
	print("FACING FAILS ", failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
