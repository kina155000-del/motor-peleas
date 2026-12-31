extends Node
## A3 Frozono: opt-in visual, mechanical equivalence, real pack import.
var n:=0
var fails:=0
var arena
var a:Fighter
var b:Fighter
func check(label:String,v:bool)->void:
 n+=1;print(label,": ",v);if not v:fails+=1
func step(one:Dictionary={},two:Dictionary={})->void:
 a.record_input(one);b.record_input(two);arena._fight_tick(one,two)
func reset(dir:int,gap:float=300.0)->void:
 arena._start_round();arena.phase="fight";a.attack=null;b.attack=null;a.state=Fighter.S.IDLE;b.state=Fighter.S.IDLE;a.health=a.max_health;b.health=b.max_health;a.vel=Vector2.ZERO;b.vel=Vector2.ZERO;a.pos=Vector2(640-gap*dir*.5,Game.GROUND_Y);b.pos=Vector2(640+gap*dir*.5,Game.GROUND_Y);a.facing=dir;b.facing=-dir;a.flying=false;b.flying=false;a.cooldowns.clear();b.cooldowns.clear();a.energy=100;b.energy=100;a.guard_meter=120;b.guard_meter=120;arena.hitstop=0;arena.cinematic_t=0;arena.projectiles.clear();arena.entities.clear();arena.beam_clash.clear();arena.beam_clash_burst.clear();arena.reflected_beams.clear();arena.pending_reflected_beams.clear();a.status.clear();b.status.clear();a.sync_node();b.sync_node()
func raw()->Dictionary:
 return {"id":"test","kind":"melee","beam":true,"beam_config":{"origin_x":55,"origin_y":-123,"range":900,"thickness":24,"interval":15},"startup":16,"active":90,"recovery":24,"max_hits":6,"rehit":15,"cost":0,"gain":8,"color":"#66e2ff","damage":[{"type":"ice","amount":35}]}
func _ready()->void:
 Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.mode="versus";Game.stage_id="arena";Game.random_events=false;Game.music_volume=0;Game.voice_volume=0
 var errors:Array=[]
 var x:=raw();var normal:=CharDB._norm_attack(x,"ataque_3",errors)
 check("missing style retains exact legacy schema",errors.is_empty() and not normal.beam_config.has("visual_style"))
 x.beam_config.visual_style="energy";errors.clear();var energy:=CharDB._norm_attack(x,"ataque_3",errors)
 check("explicit energy canonical identical to absent",energy==normal and errors.is_empty())
 x.beam_config.visual_style="ice";errors.clear();var ice:=CharDB._norm_attack(x,"ataque_3",errors)
 check("ice accepted and retained",errors.is_empty() and ice.beam_config.visual_style=="ice")
 ice.beam_config.erase("visual_style");check("all normalized mechanics identical",ice==normal)
 for invalid in ["glow",true,19,{},null]:
  x.beam_config.visual_style=invalid;errors.clear();CharDB._norm_attack(x,"ataque_3",errors)
  check("invalid style rejected "+str(invalid),not errors.is_empty())
 var args:=OS.get_cmdline_user_args();var r:=CharDB.import_cha(args[0])
 check("actual CHA imports no warnings",r.ok and r.get("warnings",[]).is_empty())
 if not r.ok:print(r);get_tree().quit(1);return
 var old:=args.size()>1
 Game.p1_id="frozono";Game.p2_id="frozono";Game.p1_skin="base";Game.p2_skin="base";Game.p1_phase="base";Game.p2_phase="base"
 arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false);a=arena.f1;b=arena.f2;arena.rng.seed=1
 reset(1)
 var atk:Dictionary=a.data.slots.ataque_3
 check("one Frozono ID and exact available full art",CharDB.ids().count("frozono")==1 and a.skin.has_sprites and a.skin.warnings.is_empty() and a.skin.anims.walk.frames==32 and a.skin.anims.walk.fps==44)
 check("only expected visual mode",atk.beam_config.get("visual_style","energy")==("energy" if old else "ice"))
 check("damage semantically ice, not energy",atk.damage.size()==1 and atk.damage[0].type=="ice" and atk.damage[0].amount==35)
 check("origin thickness range unchanged",atk.beam_config.origin_x==55 and atk.beam_config.origin_y==-123 and atk.beam_config.thickness==24 and atk.beam_config.range==900)
 check("duration/pulses/energy unchanged",atk.startup==16 and atk.active==90 and atk.recovery==24 and atk.rehit==15 and atk.beam_config.interval==15 and atk.max_hits==6 and atk.gain==8 and atk.cost==0)
 check("slow and character mechanics unchanged",atk.effects[0].type=="slow" and is_equal_approx(atk.effects[0].strength,.55) and atk.effects[0].duration==100 and a.max_health==1550 and absf(a.data.speed-7.15)<.001 and a.data.h==174 and a.data.w==52)
 for dir in [1,-1]:
  reset(dir);a.start_attack("ataque_3");var hp:=b.health;var hits:=0;var traced:=false;var valid:=true
  for j in range(140):
   step({"a3_hold":true})
   hits=maxi(hits,a.atk_hits);hp=minf(hp,b.health)
   if a.uses_continuous_beam() and a.is_active():
    var p:=a.continuous_beam_points();var q:Dictionary=arena.continuous_beam_trace(a,a.attack,p.start,p.end)
    traced=traced or bool(q.contact)
    valid=valid and (p.start-a.pos).is_equal_approx(Vector2(55*dir,-123)) and (q.end-p.start).dot(p.direction)>=-0.01 and p.start.distance_to(q.end)<=901.0
  check("actual six ice hits "+str(dir),hits==6 and is_equal_approx(hp,1419.3125))
  check("actual trace contact and hand origin "+str(dir),traced and valid)
  check("actual slow "+str(dir),b.status.has("slow"));print("CONTACT ",dir," hp ",hp," hits ",hits)
  reset(dir);a.start_attack("ataque_3");hp=b.health;var gm:=b.guard_meter
  for j in range(140):step({"a3_hold":true},{"shield":true});hp=minf(hp,b.health)
  check("actual shield mitigation "+str(dir),b.guard_meter<gm and hp>1490.0)
  print("SHIELD ",dir," hp ",hp," meter ",b.guard_meter)
  reset(dir,520);a.start_attack("ataque_3");b.start_attack("ataque_3")
  var max_clash:=0;var locked:=false;var midpoint:=false;hp=a.health;var hpmin_a:=a.health;var hpmin_b:=b.health
  for j in range(320):
   step({"aim":Vector2(dir,0),"aim_stick":true,"a3_hold":true},{"aim":Vector2(-dir,0),"aim_stick":true,"a3_hold":true})
   max_clash=maxi(max_clash,int(arena.beam_clash.get("ticks",0)));hpmin_a=minf(hpmin_a,a.health);hpmin_b=minf(hpmin_b,b.health)
   if arena.beam_clash.get("ticks",0)>0:
    locked=locked or a.is_active() and b.is_active()
    midpoint=midpoint or arena.beam_clash_endpoint(a)==arena.beam_clash_endpoint(b) and arena.beam_clash_endpoint(a).is_finite()
  check("actual clash long hold and common endpoint "+str(dir),max_clash>=298 and locked and midpoint)
  check("actual 500 clash blast unaffected "+str(dir),is_equal_approx(hp-hpmin_a,500.0) and is_equal_approx(hp-hpmin_b,500.0))
  print("CLASH ",dir," held ",max_clash," HP ",a.health," ",b.health)
  reset(dir);b.data.slots.escudo.reflect_energy=true;b.data.slots.escudo.reflect_damage_mult=1.0
  for j in range(10):step({},{"shield":true})
  a.start_attack("ataque_3");var refl:=false;var style:=true;hp=a.health
  for j in range(70):
   step({"a3_hold":true},{"shield":true});hp=minf(hp,a.health)
   for beam in arena.reflected_beams:
    refl=true;style=style and beam.get("visual_style","energy")==("energy" if old else "ice")
  check("actual reflection retains ordinary collision "+str(dir),refl and hp<1550)
  check("reflected effect retains opted-in ice and default absent "+str(dir),style)
  print("REFLECT ",dir," hp ",hp," visual ",style)
  b.data.slots.escudo.erase("reflect_energy");b.data.slots.escudo.erase("reflect_damage_mult")
 print("ICE BEAM CHECKS ",n-fails,"/",n);arena.queue_free();await get_tree().process_frame;get_tree().quit(0 if fails==0 else 1)
