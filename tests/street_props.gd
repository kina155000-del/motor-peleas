extends Node
## Mapa en cinta: empujar, lanzar, destruir y avanzar.
var failures := 0
var arena


func check(label: String, passed: bool) -> void:
	print("STREET ", label, ": ", passed)
	if not passed:
		failures += 1


func _prop(kind: String) -> Dictionary:
	for e in arena.entities:
		if e.get("prop", "") == kind:
			return e
	return {}


## Deja solo ese objeto para que los demás no estorben la medición.
func _only(e: Dictionary) -> void:
	arena.entities = [e]


func _steps(n: int, i1: Dictionary = {}, i2: Dictionary = {}) -> void:
	for i in range(n):
		arena.f1.record_input(i1); arena.f2.record_input(i2)
		arena._fight_tick(i1, i2)


func _reset() -> void:
	arena._start_round(); arena.phase = "fight"
	# Calle fija para medir: un objeto de cada clase en posiciones conocidas.
	arena.entities.clear()
	for item in [["car", -600.0], ["wall", -300.0], ["building", 1700.0]]:
		StageProps._add(arena, item[0], Vector2(item[1], Game.GROUND_Y), Color.RED)


func _layout() -> Array:
	return arena.entities.map(func(e): return [e.prop, e.pos.x])


func _ready() -> void:
	Game.show_vs_intro = false; Game.unlimited_time = true; Game.music_volume = 0
	Game.mode = "versus"; Game.stage_id = "avenida_destructible"
	Game.p1_id = "palito"; Game.p2_id = "palito"
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena); arena.set_physics_process(false)
	var f1: Fighter = arena.f1
	var f2: Fighter = arena.f2
	_reset()
	arena._start_round()
	var first := _layout()
	check("obstáculos al azar", first.size() >= 6 and arena.scroll_x == 1460.0)
	check("salidas libres", arena.entities.all(func(e): return absf(e.pos.x - 430.0) > e.w * 0.5 + 60.0 and absf(e.pos.x - 850.0) > e.w * 0.5 + 60.0))
	arena._start_round()
	check("misma semilla, misma calle", _layout() == first)
	arena.round_no = 2
	arena._start_round()
	check("otra ronda, otra calle", _layout() != first)
	arena.round_no = 1
	arena._start_round(); arena.phase = "fight"
	arena.entities.clear()
	arena.props_next = 1
	_steps(1)
	var fell: bool = arena.entities.size() == 1 and arena.entities[0].pos.y < 200.0
	_steps(90)
	check("caen obstáculos nuevos", fell and is_equal_approx(arena.entities[0].pos.y, Game.GROUND_Y) and arena.entities[0].solid)
	_reset()
	check("sin eventos al azar", arena.stage_events.enabled.is_empty())
	var car := _prop("car")
	_only(car)
	car.pos.x = 640.0
	f1.pos.x = car.pos.x - (car.w + f1.data.w) * 0.5 - 1.0
	f2.pos.x = 1100.0
	var x0: float = car.pos.x
	var s0: float = arena.scroll_x
	_steps(20, {"move": 1.0})
	check("caminar empuja el carro", car.pos.x + (arena.scroll_x - s0) > x0 + 15.0)
	_reset()
	car = _prop("car")
	_only(car)
	car.pos.x = 500.0
	f1.pos.x = car.pos.x - (car.w + f1.data.w) * 0.5 - 4.0
	f2.pos.x = 760.0
	var hp: float = f2.health
	_steps(1, {"shield": true, "a1": true})
	check("escudo + ataque lanza", car.vel.x > 0.0 and not car.solid)
	_steps(90)
	check("el carro lanzado golpea al rival", f2.health < hp - 100.0)
	check("y vuelve a apoyarse en el suelo", is_equal_approx(car.pos.y, Game.GROUND_Y) and car.solid)
	check("cuatro fases de daño", [1.0, 0.6, 0.4, 0.1].map(func(h): return StageProps.damage_stage(h)) == [0, 1, 2, 3])
	_reset()
	car = _prop("car")
	_only(car)
	arena.particles.clear()
	arena._damage_entity(car, car.spec.hp * 0.3)
	_steps(1)
	check("al cambiar de fase saltan pedazos", not arena.particles.is_empty())
	_reset()
	var wall := _prop("wall")
	var count: int = arena.entities.size()
	arena._damage_entity(wall, 9999.0)
	_steps(2)
	check("la pared se destruye", not arena.entities.has(wall))
	check("sus restos quedan en el suelo", arena.stage.rubble.size() == 1 and is_equal_approx(arena.stage.rubble[0].x, wall.pos.x + arena.scroll_x))
	_steps(300)
	check("los restos no desaparecen", arena.stage.rubble.size() == 1)
	_reset()
	check("la calle empieza limpia en cada ronda", arena.stage.rubble.is_empty())
	_reset()
	wall = _prop("wall")
	_only(wall)
	wall.pos.x = 600.0
	f1.pos.x = wall.pos.x - (wall.w + f1.data.w) * 0.5 - 1.0
	f2.pos.x = 1100.0
	_steps(30, {"move": 1.0})
	check("la pared no se empuja", is_equal_approx(wall.pos.x + arena.scroll_x, 600.0 + 1460.0) or wall.pos.x == 600.0)
	_steps(1, {"shield": true, "a1": true})
	check("la pared no se lanza", wall.vel == Vector2.ZERO and wall.solid)
	_steps(30)
	arena._damage_entity(wall, wall.spec.hp * 0.3)
	_steps(30)
	check("un golpe fuerte no la mueve", wall.vel == Vector2.ZERO and wall.pos.y == Game.GROUND_Y)
	arena._damage_entity(wall, 9999.0)
	_steps(60)
	var chunks: Array = arena.entities.filter(func(e): return e.prop == "rubble")
	check("al romperse deja escombros en el suelo", chunks.size() == 3 and chunks.all(func(e): return is_equal_approx(e.pos.y, Game.GROUND_Y) and not e.solid))
	var chunk: Dictionary = chunks[0]
	arena.entities = [chunk]
	f1.pos.x = 500.0; f2.pos.x = 800.0
	chunk.pos.x = 505.0
	var before: float = f2.health
	_steps(1, {"shield": true, "a1": true})
	check("los escombros se lanzan", chunk.vel.x > 0.0)
	_steps(60)
	check("golpean al rival y se deshacen", f2.health < before and arena.entities.is_empty())
	_reset()
	wall = _prop("wall")
	_only(wall)
	wall.pos.x = 600.0
	f1.pos.x = wall.pos.x - (wall.w + f1.data.w) * 0.5 - 4.0
	f2.pos.x = 900.0
	var brain := NpcBrain.new(3)
	var cpu_input := {"move": 0.0}
	brain._break_wall(cpu_input, f1, f2)
	check("la CPU golpea la pared que le corta el paso", cpu_input.get("a1", false) and cpu_input.move == 1.0)
	_reset()
	car = _prop("car")
	car.pos = Vector2(2000.0, Game.GROUND_Y)
	f1.pos.x = 800.0; f2.pos.x = 1100.0
	var other: float = _prop("building").pos.x
	_steps(30)
	check("la cinta avanza con los personajes", arena.scroll_x > 1500.0 and f1.pos.x < 800.0)
	check("los objetos se mueven con el fondo", is_equal_approx(other - _prop("building").pos.x, arena.scroll_x - 1460.0))
	for i in range(900):
		f1.pos.x = minf(1150.0, f1.pos.x + 6.0); f2.pos.x = minf(1200.0, f2.pos.x + 6.0)
		for e in arena.entities:
			e.solid = false
			e.thrower = null
		StageProps.scroll(arena)
	check("la cinta termina en su extremo", is_equal_approx(arena.scroll_x, 4200.0 - 1280.0))
	Game.stage_id = "arena"
	arena.queue_free()
	await get_tree().process_frame
	arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena); arena.set_physics_process(false)
	arena._start_round()
	check("los mapas normales no cambian", arena.entities.is_empty() and arena.scroll_x == 0.0)
	print("STREET FAILS ", failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
