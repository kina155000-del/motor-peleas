extends Node
var failures := 0
var fight
var x: Fighter
var y: Fighter

func ok(label:String, passed:bool) -> void:
	print(label,": ",passed)
	if not passed: failures+=1

func _action(pause:int=0) -> Dictionary:
	return {"act":"cinematic","frames":90,"title":"PRUEBA","letterbox":true,
		"pause_frames":pause,"art":"cinematic_1","art_opacity":0.8,
		"camera":[{"at":0,"target":"stage","zoom":1.0},
		{"at":20,"target":"self","zoom":2.0,"offset_y":-20,"rotation":-10,"ease":"linear"},
		{"at":40,"target":"enemy","zoom":1.8,"rotation":10,"ease":"smooth"},
		{"at":60,"target":"both","zoom":1.4,"rotation":0,"ease":"in"},
		{"at":90,"target":"stage","zoom":1.0,"rotation":0,"ease":"out"}]}

func _write(pack:ZIPPacker,path:String,data:PackedByteArray) -> void:
	pack.start_file(path);pack.write_file(data);pack.close_file()

func _json(pack:ZIPPacker,path:String,value:Dictionary) -> void:
	_write(pack,path,JSON.stringify(value).to_utf8_buffer())

func _fixture() -> String:
	var path:="user://cinematic_fixture.CHA"
	var zip:=ZIPPacker.new()
	if zip.open(path)!=OK:return ""
	var c:={"name":"Camera Fixture","visual_mode":"stickman","color":"#a890ff","portrait":"assets/portrait.png",
		"stats":{"health":1000,"width":58,"height":120,"speed":5,"jump":15,"energy_max":100},
		"slots":{"escudo":"defenses/escudo.json"},"scripts":["camera.json"],
		"skins":[{"id":"default","name":"Base","effects":{"cinematic_1":{"file":"assets/scene.png","frames":2,"fps":30,"loop":true}}}]}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var move:String="attacks/"+str(slot)+".json"
		c.slots[slot]=move
		_json(zip,move,{"id":slot,"name":slot,"kind":"melee","startup":36 if slot=="ulti" else 8,"active":1,"recovery":16,"cost":0,"gain":0,"hitstop":0,"damage":[{"type":"blunt","amount":20}],"hitbox":{"x":10,"y":-96,"w":80,"h":80}})
	_json(zip,"manifest.json",{"id":"cinematic_fixture","name":"Camera Fixture","version":"1.0","api_version":1,"author":"Fight Clash","permissions":["visual","time"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","mitigation":0.6,"parry_window":6,"meter":100,"regen":0.4})
	_json(zip,"camera.json",{"rules":[{"on":"cast","slot":"ulti","do":[_action()]}]})
	var img:=Image.create(128,36,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	img.fill_rect(Rect2i(0,0,64,3),Color(1,0,0,0.5))
	img.fill_rect(Rect2i(64,0,64,3),Color(0,0,1,0.5))
	_write(zip,"assets/scene.png",img.save_png_to_buffer())
	var portrait:=Image.create(48,48,false,Image.FORMAT_RGBA8)
	portrait.fill(Color("#a890ff"))
	_write(zip,"assets/portrait.png",portrait.save_png_to_buffer())
	zip.close()
	return path

func _reset() -> void:
	fight._start_round()
	fight.phase="fight"
	x.pos=Vector2(435,Game.GROUND_Y)
	y.pos=Vector2(845,Game.GROUND_Y)
	x.facing=1;y.facing=-1
	x.energy=100;y.energy=100
	x.sync_node();y.sync_node()

func _step(in1:Dictionary={},in2:Dictionary={}) -> void:
	x.record_input(in1);y.record_input(in2)
	fight._fight_tick(in1,in2)

func _steps(n:int) -> void:
	for i in range(n):_step()

func _start(raw:Dictionary,owner:Fighter=null,bound:bool=false) -> bool:
	if owner==null:owner=x
	var errors:Array=[]
	var norm:=CharDB._norm_action(raw,["visual","time"],errors)
	return errors.is_empty() and fight.start_cinematic(norm.frames,norm.title,owner,norm,bound)

func _bad(raw:Dictionary,perms:Array=["visual","time"]) -> bool:
	var errors:Array=[]
	CharDB._norm_action(raw,perms,errors)
	return not errors.is_empty()

func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=false
	Game.mode="versus"
	var path:=_fixture()
	var imported:=CharDB.import_cha(path)
	print("FIXTURE WARNINGS ",imported.warnings)
	ok("fixture imported from actual CHA",imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error);get_tree().quit(1);return
	Game.p1_id=imported.character.id;Game.p2_id="palito"
	fight=load("res://scripts/fight_screen.gd").new()
	add_child(fight);fight.set_physics_process(false);fight.phase="fight"
	x=fight.f1;y=fight.f2
	ok("art sheet actually loaded",x.skin.effects.has("cinematic_1") and x.skin.effects.cinematic_1.frames==2)
	var raw:=_action()
	var errors:Array=[]
	var norm:=CharDB._norm_action(raw,["visual","time"],errors)
	ok("normalized bounded ordered timeline",errors.is_empty() and norm.camera.size()==5 and norm.art=="cinematic_1")
	var bad:=raw.duplicate(true);bad.camera[1].zoom=4
	ok("zoom limit",_bad(bad))
	bad=raw.duplicate(true);bad.camera[0].at=2
	ok("first keyframe must be zero",_bad(bad))
	bad=raw.duplicate(true);bad.camera[1].at=0
	ok("strictly increasing keyframes",_bad(bad))
	bad=raw.duplicate(true);bad.camera[1].rotation=25
	ok("bounded 2D angle",_bad(bad))
	bad=raw.duplicate(true);bad.camera[1].target="external"
	ok("only declared targets",_bad(bad))
	bad=raw.duplicate(true);bad.camera[1].ease="arbitrary"
	ok("only declared easing",_bad(bad))
	bad=raw.duplicate(true);bad.camera[1].offset_x=401
	ok("bounded camera offset",_bad(bad))
	bad=raw.duplicate(true);bad.art="../../danger.png"
	ok("art cannot be path/code",_bad(bad))
	bad=raw.duplicate(true);bad.pause_frames=30
	ok("pause requires time permission",_bad(bad,["visual"]))
	ok("all cinematics require visual permission",_bad(raw,["time"]))
	_reset()
	var hud_before:Transform2D=fight.hud.get_global_transform_with_canvas()
	var control_before:Transform2D=fight.pause_btn.get_global_transform_with_canvas()
	var tick_before:int=fight.tick_count
	var timer_before:int=fight.timer_frames
	_step({"ulti":true},{})
	ok("registered cast starts action immediately",fight.cinematic_t==90 and fight.cinematic_view_state().age==0 and fight.transform==Transform2D.IDENTITY)
	_steps(10)
	var info:Dictionary=fight.cinematic_view_state()
	ok("linear interpolation at ten ticks",info.age==10 and is_equal_approx(info.zoom,1.5) and is_equal_approx(info.rotation,-5.0))
	_steps(10)
	info=fight.cinematic_view_state()
	ok("exact close-up and rotation at keyframe",info.age==20 and is_equal_approx(info.zoom,2.0) and is_equal_approx(info.rotation,-10.0) and fight.transform!=Transform2D.IDENTITY)
	var center:=Vector2(info.center[0],info.center[1])
	ok("world matrix projects camera center to screen center",(fight.transform*center).distance_to(Vector2(640,360))<0.001)
	ok("fighter transforms but fixed HUD/menu do not",x.get_global_transform_with_canvas()!=x.transform and fight.hud.get_global_transform_with_canvas()==hud_before and fight.pause_btn.get_global_transform_with_canvas()==control_before and fight.cinematic_overlay.get_parent()==fight.layer)
	ok("animated overlay frame and rect follow art sheet",info.art=="cinematic_1" and info.art_frame==0 and info.art_rect==[0.0,0.0,1280.0,720.0] and absf(info.art_alpha-0.8)<0.001)
	_step()
	info=fight.cinematic_view_state()
	ok("animation advances by imported FPS",info.art_frame==0)
	_step()
	ok("art frame wraps independently",fight.cinematic_view_state().art_frame==1)
	ok("no implicit pause or timesteal",fight.tick_count-tick_before==23 and timer_before-fight.timer_frames==23 and fight.cinematic_pause_remaining==0)
	_steps(18)
	info=fight.cinematic_view_state()
	ok("camera enemy keyframe",info.age==40 and is_equal_approx(info.zoom,1.8) and is_equal_approx(info.rotation,10))
	_steps(20)
	ok("two fighters framing",is_equal_approx(fight.cinematic_view_state().zoom,1.4))
	_steps(30)
	ok("expiry completely restores world/UI transform",fight.cinematic_t==0 and fight.transform==Transform2D.IDENTITY and fight.cinematic_art_data.is_empty() and not fight.cinematic_view_state().active)
	_reset()
	ok("explicit pause starts",_start(_action(30)))
	tick_before=fight.tick_count;timer_before=fight.timer_frames
	var p1_before:=x.pos;var p2_before:=y.pos
	for i in range(30):_step({"move":1.0,"a1":true},{"move":-1.0,"a1":true})
	ok("symmetric pause advances camera only",fight.cinematic_view_state().age==30 and fight.tick_count==tick_before and fight.timer_frames==timer_before and x.pos==p1_before and y.pos==p2_before and x.buffer.is_empty() and y.buffer.is_empty())
	_step()
	ok("simulation resumes automatically after exact pause",fight.tick_count==tick_before+1 and fight.timer_frames==timer_before-1 and fight.cinematic_pause_budget==150)
	ok("no camera stacking/refresh while active",not _start(_action(30),y))
	fight.cancel_cinematic(y)
	ok("other character cannot cancel current shot",fight.cinematic_t>0)
	fight.cancel_cinematic(x)
	ok("explicit owner cancellation restores immediately",fight.transform==Transform2D.IDENTITY and fight.cinematic_pause_remaining==0)
	_reset()
	_step({"ulti":true})
	_steps(20)
	x.start_hit(10,Vector2.ZERO)
	ok("cast interruption cancels camera/overlay",fight.cinematic_t==0 and fight.transform==Transform2D.IDENTITY)
	_reset()
	_step({"ulti":true})
	_steps(20)
	x.start_attack("ataque_1")
	ok("next attack cancels cast-bound shot",fight.cinematic_t==0 and fight.transform==Transform2D.IDENTITY)
	_reset()
	_start(raw,x,false);_steps(20)
	y.health=0;y.ko(-1)
	ok("fighter KO clears camera even if other owns it",fight.cinematic_t==0 and fight.transform==Transform2D.IDENTITY)
	_reset()
	_start(raw);_steps(20);_reset()
	ok("round reset clears all camera state and pause budget",fight.transform==Transform2D.IDENTITY and fight.cinematic_t==0 and fight.cinematic_pause_budget==180)
	var pause_raw:=_action(120)
	pause_raw.frames=180
	ok("first explicit pause within round budget",_start(pause_raw))
	_steps(120)
	fight.cancel_cinematic(x)
	ok("round-wide pause cap constrains second action",_start(pause_raw) and fight.cinematic_pause_remaining==60)
	_steps(60)
	tick_before=fight.tick_count;_step()
	ok("round-wide budget exhausted, game still runs",fight.cinematic_pause_budget==0 and fight.tick_count==tick_before+1)
	fight.cancel_cinematic(x)
	ok("no further pause when budget exhausted",_start(pause_raw) and fight.cinematic_pause_remaining==0)
	fight.cancel_cinematic(x)
	_reset()
	y.base_data=y.base_data.duplicate(false);y.base_data.permissions=[]
	ok("borrowed/transferred pause requires owner's actual permission",_start(_action(30),y) and fight.cinematic_pause_remaining==0)
	fight.cancel_cinematic(y)
	_reset()
	ok("legacy cinematic remains available",fight.start_cinematic(60,"LEGACY") and fight.cinematic_view_state().title_y==360 and fight.transform==Transform2D.IDENTITY)
	_steps(60)
	ok("legacy expires normally",fight.cinematic_t==0)
	print("CINEMATIC FAILS ",failures)
	fight.queue_free();await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
