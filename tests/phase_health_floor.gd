extends Node
var checks:=0
var failures:=0
func check(label:String,v:bool)->void:
 checks+=1; print(label,": ",v); if not v:failures+=1
func _json(zip:ZIPPacker,path:String,d:Dictionary)->void:
 zip.start_file(path);zip.write_file(JSON.stringify(d).to_utf8_buffer());zip.close_file()
func fixture(id:String, value, perm:bool, declare:bool=true)->String:
 var path:="user://"+id+".CHA"; var zip:=ZIPPacker.new();if zip.open(path)!=OK:return ""
 var form:={"id":"higher","name":"Higher","stats":{"health":2000},"slots":{}}
 if declare:form.health_floor_on_transform=value
 var c:={"name":"Floor Fixture","visual_mode":"stickman","color":"#aaf5ab","stats":{"health":1000,"width":56,"height":166,"speed":5,"jump":12,"energy_max":100},"portrait":"assets/portrait.png","slots":{"escudo":"defenses/escudo.json"},"phases":[form,{"id":"legacy","name":"Legacy","stats":{"health":2500},"slots":{}}]}
 for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
  var f:="attacks/"+str(slot)+".json";c.slots[slot]=f;_json(zip,f,{"id":slot,"kind":"melee","startup":2,"active":3,"recovery":2,"cost":0,"gain":0,"damage":[{"type":"physical","amount":1}],"hitbox":{"x":12,"y":-100,"w":40,"h":40}})
 _json(zip,"manifest.json",{"id":id,"name":"Floor Fixture","version":"1.0","author":"Fight Clash","api_version":1,"permissions":["phase","heal"] if perm else ["phase"]})
 _json(zip,"character.json",c);_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","meter":100,"regen":.4,"mitigation":.8,"parry_window":2})
 var im:=Image.create(48,48,false,Image.FORMAT_RGBA8);im.fill(Color("#aaf5ab"));zip.start_file("assets/portrait.png");zip.write_file(im.save_png_to_buffer());zip.close_file();zip.close();return path
func _ready()->void:
 Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true;Game.mode="versus";Game.stage_id="arena"
 for i in range(6):
  var vals=[-0.1,1.1,"0.5",null,true,0.5];var v=vals[i];var r=CharDB.import_cha(fixture("floor_invalid_"+str(i),v,i!=5));check("reject invalid floor or missing heal perm "+str(v),not r.ok)
 var r=CharDB.import_cha(fixture("phase_floor_fixture",.5,true));check("valid package",r.ok and r.warnings.is_empty());if not r.ok:get_tree().quit(1);return
 Game.p1_id=r.character.id;Game.p2_id=r.character.id;var arena=load("res://scripts/fight_screen.gd").new();add_child(arena);arena.set_physics_process(false);var a:Fighter=arena.f1
 for frac in [.01,.15,.499,.5,.501,.8,1.0]:
  arena._start_round();a.set_phase("base");a.health=1000*frac;var old=a.health;check("valid phase change "+str(frac),a.set_phase("higher"));check("exact floor ratio "+str(frac),is_equal_approx(a.health,maxf(.5,frac)*2000) and a.health>=old);a.health=222;check("same no heal "+str(frac),not a.set_phase("higher") and a.health==222)
  check("legacy phase preserves ratio "+str(frac),a.set_phase("legacy") and is_equal_approx(a.health,277.5));check("base no floor "+str(frac),a.set_phase("base") and is_equal_approx(a.health,111.0))
 arena._start_round();a.set_phase("base");a.health=100;check("initial selection no heal",a.set_phase("higher",true) and is_equal_approx(a.health,200.0));a.set_phase("base");a.state=Fighter.S.KO;a.health=0;check("KO no change or heal",not a.set_phase("higher") and a.health==0)
 a.state=Fighter.S.IDLE;check("zero health not resurrected",a.set_phase("higher") and a.health==0)
 print("PHASE HEALTH FLOOR CHECKS ",checks-failures,"/",checks);print("PHASE HEALTH FLOOR FAILS ",failures);get_tree().quit(0 if failures==0 else 1)
