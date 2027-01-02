extends Node
var fails := 0
var total := 0
func check(label: String, ok: bool) -> void:
	total += 1
	print("COMEBACK ", label, ": ", ok)
	if not ok: fails += 1
func near(a: float,b: float) -> bool:
	return absf(a-b)<0.0002
func match_new(a: String,b: String,skin_a: String="",skin_b: String="",mode: String="versus") -> Node:
	Game.mode=mode;Game.p1_id=a;Game.p2_id=b;Game.p1_skin=skin_a;Game.p2_skin=skin_b
	Game.p1_phase="base";Game.p2_phase="base"
	var arena=load("res://scripts/fight_screen.gd").new()
	add_child(arena);arena.set_physics_process(false);arena.phase="fight";arena.msg_t=0
	return arena
# Complete the genuine _end_round + round_end/intro state machine, not manual round flags.
func resolve_round(arena: Node, loser: Fighter, draw: bool=false, timeout: bool=false) -> void:
	arena.phase="fight"
	loser.health=loser.max_health*0.1 if timeout else 0.0
	if draw:loser.opp.health=0.0
	arena._end_round()
	check("real result phase",arena.phase=="round_end")
	for i in range(600):
		arena._physics_process(1.0/60.0)
		if arena.phase=="fight" or arena.phase=="match_end":break
	check("real next fight starts",arena.phase=="fight")
	arena.msg_t=0
func reset_victim(who: Fighter) -> void:
	who.health=who.max_health
	who.state=Fighter.S.IDLE
	who.combo_taken=0;who.invuln=0;who.round_protection=0;who.phase_protection=0;who.revive_grace=0
	who.guard_break_t=0;who.guard_frames=0
	who.status.clear();who.vel=Vector2.ZERO
	who.guard_meter=float(who.data.slots.escudo.meter)
func basic_damage(arb: Node,att: Fighter,def: Fighter,guard: bool=false)->Vector2:
	reset_victim(def)
	att.state=Fighter.S.IDLE;att.attack=null;att.facing=1 if att.index==1 else -1
	def.facing=-att.facing
	if guard:
		def.state=Fighter.S.GUARD;def.guard_frames=int(def.data.slots.escudo.parry_window)+1
	var h:=def.health;var m:=def.guard_meter
	var atk: Dictionary=att.data.slots.ataque_2.duplicate(true)
	arb._apply_hit(att,def,atk,att.facing,false)
	return Vector2(h-def.health,m-def.guard_meter)
func _ready()->void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.random_events=false
	Game.medkits=false;Game.music_volume=0;Game.sfx_volume=0;Game.voice_volume=0;Game.rounds_to_win=4;Game.victory_cinematic=false
	var directory:=OS.get_environment("SAITAMA_QA_PACK_DIR")
	for pack in ["Saitama_2_2_0","Thragg","Homelander","Goku","Thanos","Garou_1_0_1"]:
		var res:=CharDB.import_cha(directory.path_join(pack+".CHA"),true)
		check("genuine CHA import "+pack,bool(res.get("ok",false)))
		if not res.get("ok",false):print(res)
	var arena:=match_new("saitama","thragg","default")
	var s: Fighter=arena.f1;var r: Fighter=arena.f2
	check("round 1 no power-up",not s.has_saitama_comeback() and near(s.saitama_growth.bonus("ataque_1"),0))
	var raw:=basic_damage(arena,r,s)
	var blocked:=basic_damage(arena,r,s,true)
	check("normal incoming 170",near(raw.x,170))
	check("normal chip and guard loss",blocked.x>0 and blocked.y>0)
	resolve_round(arena,s)
	check("round 2 loss gives buff",arena.round_no==2 and arena.wins[1]==1 and s.has_saitama_comeback())
	check("fixed D=1155 start",near(s.saitama_growth.comeback_budget,1155))
	for slot in SaitamaGrowth.BASICS:check("D/6 immediate "+slot,near(s.saitama_growth.bonus(slot),192.5))
	check("no ulti bonus",near(s.saitama_growth.bonus("ulti"),0))
	s.saitama_growth.ticks=1800
	check("D/6 + existing quadratic",near(s.saitama_growth.bonus("ataque_1"),288.75))
	s.saitama_growth.ticks=0
	for slot in SaitamaGrowth.BASICS:
		s.state=Fighter.S.IDLE;s.attack=null;s.energy=s.energy_max;s.start_attack(slot)
		var contacts:=int(SaitamaGrowth.attack_window(s.attack,slot).contacts)
		check("real attack bonus "+slot,near(float(s.attack.get("_saitama_growth_bonus",-1)),192.5))
		check("total per use not per hit "+slot,near(float(s.attack.get("_saitama_growth_per_hit",-1))*contacts,192.5))
		if slot=="ataque_2":check("combo total nominal 608.5",near(SaitamaGrowth.raw_amount(s.attack.damage)*contacts,608.5))
		if slot=="ataque_3":check("slam nominal 422.5",near(SaitamaGrowth.raw_amount(s.attack.damage),422.5))
	var reduced:=basic_damage(arena,r,s)
	var reduced_block:=basic_damage(arena,r,s,true)
	check("HP 45% incoming reduced",near(reduced.x,raw.x*0.55))
	check("guard entire deduction 45% reduced",near(reduced_block.y,blocked.y*0.55))
	check("chip 45% reduced exactly once",near(reduced_block.x,blocked.x*0.55))
	reset_victim(s);var before:=s.health
	check("script rival 55 damage",near(arena.damage_direct(r,s,[{"type":"blunt","amount":100.0}],[],false),55.0) and near(before-s.health,55))
	reset_victim(s);before=s.health
	check("self cost not reduced",near(arena.damage_direct(s,s,[{"type":"blunt","amount":100.0}],[],false),100.0) and near(before-s.health,100))
	reset_victim(s);before=s.health
	check("hazard not reduced",near(arena.damage_direct(null,s,[{"type":"blunt","amount":100.0}],[],false),100.0) and near(before-s.health,100))
	reset_victim(s);before=s.health
	s.add_status("burn",60,100.0,r)
	for i in range(30):s._tick_status()
	check("enemy DOT 55",near(before-s.health,55))
	reset_victim(s);before=s.health;s.add_status("burn",60,100.0)
	for i in range(30):s._tick_status()
	check("environment DOT remains100",near(before-s.health,100))
	reset_victim(s);before=s.guard_meter
	arena._on_reflect(r,s,r.data.slots.ataque_2,s.pos)
	check("reflect guard deduction once",near(before-s.guard_meter,arena._reflect_cost(r.data.slots.ataque_2)*0.55))
	reset_victim(s);reset_victim(r);s.pos=Vector2(500,Game.GROUND_Y);r.pos=Vector2(780,Game.GROUND_Y)
	var center: Vector2=(s.hurtbox().get_center()+r.hurtbox().get_center())*0.5
	var h1:=s.health;var h2:=r.health
	arena._resolve_clash_damage([{"point":center,"damage":100.0}],12,Vector2.ZERO,1.0)
	check("clash damage reduction only Saitama",near(h1-s.health,55) and near(h2-r.health,100))
	reset_victim(s);reset_victim(r)
	s.state=Fighter.S.GUARD;s.facing=1;s.guard_frames=int(s.data.slots.escudo.parry_window)+1
	var guard: Dictionary=s.data.slots.escudo
	var mitigated:=100.0*(1.0-Combat.lookup(guard.get("by",{}),"energy",float(guard.mitigation)))
	h1=s.health;var g1:=s.guard_meter
	arena._resolve_clash_damage([{"point":center,"damage":100.0}],12,Vector2.ZERO,1.0)
	check("guarded clash HP factor once",near(h1-s.health,mitigated*0.08*0.55))
	check("guarded clash meter factor once",near(g1-s.guard_meter,(mitigated*0.6+4.0)*0.55))
	reset_victim(s);s.state=Fighter.S.GUARD;s.facing=-r.facing;s.guard_frames=0
	h1=s.health;g1=s.guard_meter
	arena._apply_hit(r,s,r.data.slots.ataque_2,r.facing,false)
	check("parry remains no HP or guard deduction",near(s.health,h1) and near(s.guard_meter,g1))
	reset_victim(s);reset_victim(r)
	s.state=Fighter.S.IDLE;s.attack=null;s.start_attack("ulti")
	r.health=1000
	arena._apply_hit(s,r,s.attack,1,false)
	check("Saitama outgoing serious unchanged",near(r.health,500))
	resolve_round(arena,s)
	check("consecutive loss no stacking",arena.round_no==3 and s.has_saitama_comeback() and near(s.saitama_growth.bonus("ataque_1"),192.5))
	resolve_round(arena,r)
	check("win next round no buff",arena.round_no==4 and not s.has_saitama_comeback() and near(s.saitama_growth.bonus("ataque_1"),0))
	resolve_round(arena,s,true)
	check("draw no buff",arena.round_no==5 and not s.has_saitama_comeback())
	resolve_round(arena,s,false,true)
	check("timeout loss grants buff",arena.round_no==6 and s.has_saitama_comeback())
	resolve_round(arena,s,true)
	check("draw after empowered round removes buff",arena.round_no==7 and not s.has_saitama_comeback())
	arena.free()
	arena=match_new("thragg","saitama","","classic","npc");s=arena.f2;r=arena.f1
	check("new match classic NPC reset",arena.brain!=null and not s.has_saitama_comeback() and near(s.health,2500))
	resolve_round(arena,s)
	check("P2 NPC own loss triggers",s.has_saitama_comeback() and near(s.saitama_growth.comeback_budget,1155) and not r.has_saitama_comeback())
	s.energy=0;s.gain_energy(20)
	check("Saitama energy 75% even empowered",near(s.energy,15))
	arena.free()
	arena=match_new("saitama","thragg","","","ai_vs_ai");s=arena.f1;r=arena.f2
	resolve_round(arena,s)
	check("P1 AI power-up active",arena.brain1!=null and arena.brain!=null and s.has_saitama_comeback() and near(s.saitama_growth.bonus("ataque_1"),192.5))
	arena.free()
	arena=match_new("saitama","goku");s=arena.f1;r=arena.f2
	resolve_round(arena,s)
	var fixed:=s.saitama_growth.comeback_budget
	check("Goku base start potential 501",near(fixed,501))
	check("rival transforms",r.set_phase("ultra",true))
	arena._sync_saitama_growth(false);s.saitama_growth.ticks=1800
	check("immediate fixed, quadratic sees stronger phase",near(s.saitama_growth.comeback_budget,fixed) and near(s.saitama_growth.budget,2050) and near(s.saitama_growth.bonus("ataque_1"),fixed/6.0+2050.0/12.0))
	arena.free()
	arena=match_new("saitama","homelander");s=arena.f1;r=arena.f2
	resolve_round(arena,s);reset_victim(s);r.energy=r.energy_max
	s.pos=Vector2(450,Game.GROUND_Y);r.pos=Vector2(700,Game.GROUND_Y);r.facing=-1;s.facing=1
	# Use the live beam resolver, with actual stamina, emission and collision.
	r.start_attack("ataque_2")
	var beam_damage:=0.0
	for i in range(100):
		arena.hitstop=0
		var hp_before:=s.health
		arena._fight_tick({},{"a2_hold":true,"aim":Vector2.LEFT,"aim_stick":true})
		if r.atk_hits>0:
			beam_damage=hp_before+minf(s.max_health-hp_before,s.max_health*0.00005)-s.health
			break
	check("continuous real beam pulse reduced",r.atk_hits>0 and near(beam_damage,28*0.55))
	arena.free()
	arena=match_new("saitama","thanos");s=arena.f1;r=arena.f2
	resolve_round(arena,s);reset_victim(s);s.health=1000
	arena.release_ultimate_special(r,{"ultimate_special":"snap"})
	check("snap cannot bypass empowered resistance",near(s.health,450) and arena.snap_defeated==0 and s.state!=Fighter.S.KO)
	reset_victim(s);s.guard_meter=100;s.health=1000
	var mental: Dictionary = {"ultimate_special":"mental_betrayal","damage":[{"type":"energy","amount":225.0}]}
	arena.release_ultimate_special(r,mental)
	check("forced shield depletion reduced",near(s.guard_meter,45) and near(s.health,1000-225*0.55))
	arena.free()
	arena=match_new("saitama","saitama");s=arena.f1;r=arena.f2
	resolve_round(arena,s);check("mirror nominal budget no recursion",near(s.saitama_growth.comeback_budget,2006) and near(r.saitama_growth.budget,2006))
	reset_victim(s);s.health=1000;r.state=Fighter.S.IDLE;r.attack=null;r.start_attack("ulti")
	arena._apply_hit(r,s,r.attack,-1,false)
	check("incoming mirror serious 275 of 1000",near(s.health,725))
	reset_victim(s);s.guard_meter=100;s.health=1000;s.state=Fighter.S.GUARD;s.facing=1
	arena._apply_hit(r,s,r.attack,-1,false)
	check("incoming mirror serious shield 55% only",near(s.guard_meter,45) and near(s.health,1000) and s.guard_break_t==0)
	arena.free()
	arena=match_new("garou","thragg");s=arena.f1;r=arena.f2
	resolve_round(arena,s);s.set_phase("cosmic",true);arena._sync_saitama_growth(false)
	check("Garou loses without comeback change",not s.has_saitama_comeback() and near(s.saitama_growth.bonus("ataque_1"),0) and near(s.rival_damage_factor(r),1))
	arena.free()
	print("SAITAMA_COMEBACK_RESULT ",total-fails,"/",total)
	get_tree().quit(0 if fails==0 else 1)
