extends Node
var failures := 0
func check(label: String, value: bool) -> void:
	print(label, ": ", value)
	if not value: failures += 1
func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.unlimited_time = true
	var raw := {"id":"test_serious","kind":"melee","startup":5,"active":7,"recovery":14,"damage":[{"type":"blunt","amount":500}],"hitbox":{"x":0,"y":-150,"w":150,"h":150},"ultimate_special":"serious_punch","attack_backdrop":"impact"}
	var before := CharDB._perms
	var errors: Array = []
	CharDB._perms = []
	CharDB._norm_attack(raw, "ulti", errors)
	check("requires permissions", not errors.is_empty())
	errors.clear()
	CharDB._perms = ["damage","visual"]
	var attack := CharDB._norm_attack(raw, "ulti", errors)
	check("valid single-contact ultimate", errors.is_empty() and attack.ultimate_special=="serious_punch" and attack.attack_backdrop=="impact")
	var invalid := raw.duplicate(true)
	invalid.max_hits = 2
	CharDB._norm_attack(invalid, "ulti", errors)
	check("rejects multiple percentage hits", not errors.is_empty())
	errors.clear()
	CharDB._norm_attack(raw, "ataque_1", errors)
	check("rejects non-ulti slot", not errors.is_empty())
	CharDB._perms = before
	Game.mode="versus";Game.p1_id="palito";Game.p2_id="palito"
	var arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight"
	var x: Fighter = arena.f1
	var y: Fighter = arena.f2
	for dir in [-1, 1]:
		for blocked in [false,true]:
			arena._start_round();arena.phase="fight";arena.hitstop=0
			x.data=x.data.duplicate(true);x.data.slots.ulti=attack
			x.pos=Vector2(640-55*dir,Game.GROUND_Y);y.pos=Vector2(640+35*dir,Game.GROUND_Y)
			x.facing=dir;y.facing=-dir
			y.health=642.0
			x.start_attack("ulti")
			check("backdrop present during attack",arena._active_attack_backdrop().get("style","")=="impact")
			var current:=0.0
			for tick in range(30):
				arena.hitstop=0
				current=y.health+y.max_health*0.00005
				arena._fight_tick({},{"shield":blocked})
				if x.atk_hits>0:break
			check("contact in both directions",x.atk_hits==1)
			if blocked:
				check("even immediate parry guard broken, no chip",y.guard_meter==0.0 and is_equal_approx(current,y.health) and y.guard_break_t>0)
			else:
				check("half current life exactly",is_equal_approx(current*.5,y.health))
			x.start_hit(12,Vector2.ZERO)
			check("backdrop removed on interruption",arena._active_attack_backdrop().is_empty())
	arena._start_round();arena.phase="fight"
	y.round_protection=8
	var hp:=y.health
	check("invulnerability respected",arena._apply_hit(x,y,attack,1,false)=="immune" and y.health==hp)
	arena._start_round();arena.phase="fight"
	x.data=x.data.duplicate(true);x.data.slots.ulti=attack
	x.pos=Vector2(250,Game.GROUND_Y);y.pos=Vector2(900,Game.GROUND_Y)
	x.start_attack("ulti")
	for tick in range(45):
		arena.hitstop=0;arena._fight_tick({},{})
	check("whiff deals no damage and restores background",y.health==y.max_health and arena._active_attack_backdrop().is_empty())
	print("SERIOUS PUNCH FAILS ",failures)
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
