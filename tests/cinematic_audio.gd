extends Node
var failures := 0
var fight
var x: Fighter
var y: Fighter

func ok(label:String, passed:bool) -> void:
	print(label,": ",passed)
	if not passed: failures+=1

# A short isolated PCM test tone; no recorded or musical material.
func _wav(seconds: float, frequency: float=440.0) -> PackedByteArray:
	var samples := int(seconds * 8000)
	var b := PackedByteArray()
	b.resize(44 + samples * 2)
	for i in range(4):
		b[i]="RIFF".to_ascii_buffer()[i]
		b[i+8]="WAVE".to_ascii_buffer()[i]
		b[i+12]="fmt ".to_ascii_buffer()[i]
		b[i+36]="data".to_ascii_buffer()[i]
	b.encode_u32(4,b.size()-8);b.encode_u32(16,16);b.encode_u16(20,1)
	b.encode_u16(22,1);b.encode_u32(24,8000);b.encode_u32(28,16000)
	b.encode_u16(32,2);b.encode_u16(34,16);b.encode_u32(40,samples*2)
	for i in range(samples):
		b.encode_s16(44+2*i,int(sin(TAU*frequency*float(i)/8000.0)*200))
	return b

func _write(pack:ZIPPacker,path:String,data:PackedByteArray) -> void:
	pack.start_file(path);pack.write_file(data);pack.close_file()

func _json(pack:ZIPPacker,path:String,value:Dictionary) -> void:
	_write(pack,path,JSON.stringify(value).to_utf8_buffer())

func _fixture() -> String:
	var path:="user://cinematic_audio_fixture.CHA"
	var zip:=ZIPPacker.new()
	if zip.open(path)!=OK:return ""
	var c:={"name":"Camera Audio Fixture","visual_mode":"stickman","color":"#a890ff","portrait":"assets/portrait.png",
		"stats":{"health":1000,"width":58,"height":120,"speed":5,"jump":15,"energy_max":100},
		"slots":{"escudo":"defenses/escudo.json"},"scripts":["camera.json"],
		"sounds":{"cinematic_1":"audio/long.wav","cinematic_2":"audio/short.wav","cinematic_3":"audio/other.wav"},
		"phases":[{"id":"alt","name":"Alternate","sounds":{"cinematic_1":"audio/other.wav"}}]}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var move:String="attacks/"+str(slot)+".json"
		c.slots[slot]=move
		_json(zip,move,{"id":slot,"name":slot,"kind":"melee","startup":36 if slot=="ulti" else 8,"active":1,"recovery":16,"cost":0,"gain":0,"hitstop":0,"damage":[{"type":"blunt","amount":20}],"hitbox":{"x":10,"y":-96,"w":80,"h":80}})
	_json(zip,"manifest.json",{"id":"cinematic_audio_fixture","name":"Camera Audio Fixture","version":"1.0","api_version":1,"author":"Fight Clash","permissions":["visual","phase","time"]})
	_json(zip,"character.json",c)
	_json(zip,"defenses/escudo.json",{"id":"escudo","name":"Guard","mitigation":0.6,"parry_window":6,"meter":100,"regen":0.4})
	_json(zip,"camera.json",{"rules":[{"on":"cast","slot":"ulti","do":[{"act":"cinematic","frames":40,"title":"VOICE","audio":"cinematic_1","camera":[{"at":0,"target":"self","zoom":1.2}]}]}]})
	var portrait:=Image.create(48,48,false,Image.FORMAT_RGBA8);portrait.fill(Color("#a890ff"))
	_write(zip,"assets/portrait.png",portrait.save_png_to_buffer())
	_write(zip,"audio/long.wav",_wav(3.0))
	_write(zip,"audio/short.wav",_wav(0.05,520))
	_write(zip,"audio/other.wav",_wav(5.0,680))
	zip.close()
	return path

func _reset() -> void:
	fight._start_round();fight.phase="fight"
	x.pos=Vector2(435,Game.GROUND_Y);y.pos=Vector2(845,Game.GROUND_Y)
	x.facing=1;y.facing=-1;x.energy=100;y.energy=100
	x.sync_node();y.sync_node()

func _step(in1:Dictionary={},in2:Dictionary={}) -> void:
	x.record_input(in1);y.record_input(in2);fight._fight_tick(in1,in2)

func _steps(n:int) -> void:
	for i in range(n):_step()

func _normalize(raw:Dictionary,errors:Array) -> Dictionary:
	return CharDB._norm_action(raw,["visual","time"],errors)

func _start(raw:Dictionary,owner:Fighter=null) -> bool:
	if owner==null:owner=x
	var errors:Array=[]
	var norm:=_normalize(raw,errors)
	return errors.is_empty() and fight.start_cinematic(norm.frames,norm.title,owner,norm,false)

func _raw(key:String,duration:int=40) -> Dictionary:
	return {"act":"cinematic","frames":duration,"title":"Voice","audio":key}

func _silent(player: AudioStreamPlayer) -> bool:
	return not player.playing and player.stream==null

func _ready() -> void:
	Game.show_vs_intro=false;Game.announcer=false;Game.unlimited_time=true
	Game.mode="versus";Game.voice_volume=0.65;Game.sfx_volume=0.65
	var imported:=CharDB.import_cha(_fixture())
	print("IMPORT ",imported.ok," warnings ",imported.warnings)
	ok("actual CHA audio import with recognized keys",imported.ok and imported.warnings.is_empty())
	if not imported.ok:
		print(imported.error);get_tree().quit(1);return
	Game.p1_id=imported.character.id;Game.p2_id="palito"
	fight=load("res://scripts/fight_screen.gd").new()
	add_child(fight);fight.set_physics_process(false);fight.phase="fight"
	x=fight.f1;y=fight.f2
	ok("actual scene loaded all audio and phase override",x.sounds.has("cinematic_1") and x.sounds.has("cinematic_2") and x.sounds.has("cinematic_3") and x.sounds.has("alt/cinematic_1"))
	var err:Array=[]
	var norm:=_normalize({"act":"cinematic","frames":90,"art":"cinematic_1"},err)
	ok("existing art-based scene inherits matching audio key",err.is_empty() and norm.audio=="cinematic_1")
	norm=_normalize({"act":"cinematic","frames":90,"art":"cinematic_1","audio":""},err)
	ok("explicit silence overrides art key",err.is_empty() and norm.audio=="")
	for invalid in ["../../voice.wav","win","music","cinematic_5",{"path":"x"}, true]:
		err.clear()
		_normalize({"act":"cinematic","frames":90,"audio":invalid},err)
		ok("invalid audio key rejected "+str(invalid),not err.is_empty())

	_reset()
	# Existing voices and music use separate players. Do not stop them on a
	# cinematic start, natural expiry, or explicit cancel.
	var long_clip: AudioStream=x.sounds.cinematic_3[0]
	var own_voice:AudioStreamPlayer=fight.sfx._create_custom_voice(long_clip,0.0,1.0,x.get_instance_id(),0.6,true)
	var rival_voice:AudioStreamPlayer=fight.sfx._create_custom_voice(long_clip,0.0,1.0,y.get_instance_id(),0.6,true)
	fight.sfx.play_music(long_clip)
	var music:AudioStreamPlayer=fight.sfx._music
	var music_stream:AudioStream=music.stream
	var voices_before:int=fight.sfx.active_custom_voice_count()
	# Direct cinematic start must not replace the party's attack voice.
	ok("start dedicated player",_start(_raw("cinematic_1")))
	var player:AudioStreamPlayer=fight.cinematic_audio_player
	ok("starts same tick, no mixing with other voices",fight.cinematic_age==0 and player.playing and player.get_parent()==fight and player.stream==x.sounds.cinematic_1[0] and is_equal_approx(player.volume_db,linear_to_db(Game.voice_volume)) and fight.sfx.active_custom_voice_count()==voices_before and own_voice.playing and rival_voice.playing and music.playing)
	_steps(39)
	ok("long audio remains active until final frame",fight.cinematic_t==1 and player.playing)
	_step()
	ok("expires exactly and releases clip",fight.cinematic_t==0 and _silent(player))
	ok("expiry doesn't stop unrelated voices or music",own_voice.playing and rival_voice.playing and music.playing and music.stream==music_stream and fight.sfx.active_custom_voice_count()==voices_before)
	# Actual registered attack rule triggers the clip in the cast tick.
	_reset();_step({"ulti":true})
	ok("real cast rule starts voice and camera together",fight.cinematic_t==40 and fight.cinematic_age==0 and player.playing and fight.cinematic_view_state().audio_playing)
	_steps(39);_step()
	ok("registered cast exact cutoff",fight.cinematic_t==0 and _silent(player))
	# Early clip natural finish leaves the cinematic itself running.
	_reset()
	ok("short clip starts",_start(_raw("cinematic_2",120)) and player.playing)
	await get_tree().create_timer(0.3).timeout
	ok("short clip naturally ends before scene",not player.playing and fight.cinematic_t==120)
	fight.cancel_cinematic(x)
	# Same physical player reused. No previous finished callback can stop it.
	ok("new scene after short clip uses same player",_start(_raw("cinematic_3",120)) and fight.cinematic_audio_player==player and player.playing)
	await get_tree().create_timer(0.15).timeout
	ok("new clip is not cut by old completion",player.playing and player.stream==x.sounds.cinematic_3[0])
	fight.cancel_cinematic(y)
	ok("other owner cannot cancel active cinematic audio",player.playing and fight.cinematic_t>0)
	fight.cancel_cinematic(x)
	ok("owner cancellation immediate",_silent(player))
	ok("phase change supported",x.set_phase("alt"))
	ok("phase-specific audio selected",_start(_raw("cinematic_1")) and player.playing and player.stream==x.sounds["alt/cinematic_1"][0])
	fight.cancel_cinematic(x)
	_reset()
	# Fallback for old packages with matching art even if visual art is absent.
	ok("art fallback starts named clip",_start({"act":"cinematic","frames":40,"art":"cinematic_1"}) and player.playing)
	fight.cancel_cinematic(x)
	ok("explicit disable and missing audio are silent",_start({"act":"cinematic","frames":40,"art":"cinematic_1","audio":""}) and _silent(player))
	fight.cancel_cinematic(x)
	ok("unassigned valid slot stays silent",_start(_raw("cinematic_4")) and _silent(player))
	fight.cancel_cinematic(x)
	Game.voice_volume=0.0
	ok("voice mute respected",_start(_raw("cinematic_1")) and _silent(player))
	fight.cancel_cinematic(x);Game.voice_volume=0.65
	# KO by either primary fighter, cancellation, round reset and scene teardown.
	_reset();_step({"ulti":true});_steps(8)
	x.start_hit(10,Vector2.ZERO)
	ok("attack interruption cuts only current shot",_silent(player) and fight.cinematic_t==0)
	_reset();_start(_raw("cinematic_3"));y.health=0.0;y.ko(-1)
	ok("opponent KO cuts exact clip",_silent(player) and fight.cinematic_t==0)
	_reset();_start(_raw("cinematic_3"));_reset()
	ok("round reset cuts clip",_silent(player) and fight.cinematic_t==0)
	_start(_raw("cinematic_3"));fight.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	ok("scene exit frees dedicated player",not is_instance_valid(player))
	print("CINEMATIC AUDIO FAILS ",failures)
	get_tree().quit(0 if failures==0 else 1)
