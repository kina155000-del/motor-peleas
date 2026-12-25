extends RefCounted
const Archive = preload("res://archive.gd")

static func _write(path: String, data: PackedByteArray) -> bool:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(data)
	f.close()
	return true

static func _wav() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(844)
	for i in range(4):
		b[i] = "RIFF".to_ascii_buffer()[i]
		b[i+8] = "WAVE".to_ascii_buffer()[i]
		b[i+12] = "fmt ".to_ascii_buffer()[i]
		b[i+36] = "data".to_ascii_buffer()[i]
	b.encode_u32(4,b.size()-8)
	b.encode_u32(16,16)
	b.encode_u16(20,1)
	b.encode_u16(22,1)
	b.encode_u32(24,8000)
	b.encode_u32(28,16000)
	b.encode_u16(32,2)
	b.encode_u16(34,16)
	b.encode_u32(40,800)
	for i in range(400):
		b.encode_s16(44+2*i,int(sin(float(i)*0.3)*3000))
	return b

static func _fixture() -> Dictionary:
	var files := {}
	var manifest := {"id":"audio_studio_smoke","name":"Audio smoke","version":"1.0","api_version":1,"author":"Fight Clash","permissions":["phase","heal","visual"]}
	var c := {"name":"Audio smoke","visual_mode":"code","color":"#50ffe1","stats":{"health":1000,"speed":5,"jump":15,"width":58,"height":120,"energy_max":100},"slots":{"escudo":"defenses/escudo.json"},"sounds":{"hit":"audio/a.wav","cinematic_4":"audio/a.wav"},"scripts":["camera.json"],"phases":[{"id":"test","name":"Prueba","sounds":{}}],"revive":{"chance":0.1,"fraction":0.1,"grace":10}}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var path: String = "attacks/"+slot+".json"
		c.slots[slot] = path
		files[path] = JSON.stringify({"id":slot,"name":slot,"kind":"melee","startup":8,"active":3,"recovery":12,"cooldown":0,"cost":0,"gain":7,"damage":[{"type":"physical","amount":40}],"hitbox":{"x":20,"y":-100,"w":80,"h":50},"knockback":{"x":4,"y":-3},"hitstun":16,"hitstop":6,"max_hits":1,"rehit":8}).to_utf8_buffer()
	var ulti: Dictionary = JSON.parse_string(files["attacks/ulti.json"].get_string_from_utf8())
	ulti.visual_key = "ulti_1"
	ulti.name = "Gema 1"
	ulti.cycle = []
	for i in range(2, 8):
		variant_add(ulti, i)
	files["attacks/ulti.json"] = JSON.stringify(ulti).to_utf8_buffer()
	var punch: Dictionary = JSON.parse_string(files["attacks/ataque_1.json"].get_string_from_utf8())
	punch.visual_key = "ataque_1_puno_1"
	punch.name = "Puño 1"
	punch.cycle = []
	punch.cycle_mode = "ordered_bonus"
	punch.cycle_bonus_chance = 0.10
	for i in range(2, 6):
		var fist := punch.duplicate(true)
		for key in ["cycle", "cycle_mode", "cycle_bonus_chance"]: fist.erase(key)
		fist.id = "punch_%d" % i
		fist.visual_key = "ataque_1_puno_%d" % i if i < 5 else "ataque_1_cuatro_punos"
		fist.name = "Puño %d" % i if i < 5 else "Cuatro puños"
		punch.cycle.append(fist)
	files["attacks/ataque_1.json"] = JSON.stringify(punch).to_utf8_buffer()
	files["camera.json"] = JSON.stringify({"rules":[
		{"on":"cast","slot":"ulti","do":[{"act":"cinematic","title":"Entrada especial","frames":40,"audio":"cinematic_1"}]},
		{"on":"cast","slot":"ataque_3","do":[{"act":"cinematic","title":"Toma heredada","frames":40,"art":"cinematic_2"}]},
		{"on":"cast","slot":"ataque_2","do":[{"act":"cinematic","title":"Silencio explícito","frames":40,"art":"cinematic_3","audio":""}]}
	]}).to_utf8_buffer()
	files["manifest.json"] = JSON.stringify(manifest).to_utf8_buffer()
	files["character.json"] = JSON.stringify(c).to_utf8_buffer()
	files["defenses/escudo.json"] = JSON.stringify({"id":"escudo","name":"Defensa","mitigation":0.6,"parry_window":6,"meter":100,"regen":0.4}).to_utf8_buffer()
	files["audio/a.wav"] = _wav()
	files["readme.txt"] = "unchanged".to_utf8_buffer()
	return files

static func variant_add(ulti: Dictionary, i: int) -> void:
	var variant := ulti.duplicate(true)
	variant.erase("cycle")
	variant.id = "gem_%d" % i
	variant.visual_key = "ulti_%d" % i
	variant.name = "Gema %d" % i
	ulti.cycle.append(variant)

static func _expect(ok: bool, label: String) -> bool:
	print("AUDIO STUDIO ",label,": ",ok)
	return ok

static func run() -> bool:
	var root := OS.get_user_data_dir().path_join("audio-studio-smoke")
	DirAccess.make_dir_recursive_absolute(root)
	var data := _fixture()
	var packed := {}
	for path in data: packed[path] = Marshalls.raw_to_base64(data[path])
	var json := JSON.stringify(packed)
	var edits := JSON.stringify({"p1_revive":{"ext":"wav","data":packed["audio/a.wav"],"name":"saved.wav"}})
	var doom := root.path_join("doom.html")
	var bob := root.path_join("bob.html")
	var steve := root.path_join("steve.html")
	var cha := root.path_join("fixture.CHA")
	var m := Archive.new()
	var ok := true
	ok = _expect(m._load_config(data),"fixture") and ok
	m.original_config = m.config.duplicate(true)
	ok = _expect(m.save_package(cha),"initial CHA saved") and ok
	_write(doom,('<script id="edits" type="application/json">'+edits+'</script><script id="embedded" type="application/json">'+json+'</script><script>throw Error("MUST NOT EXECUTE")</script>').to_utf8_buffer())
	_write(bob,('<script>const packed='+json+'; const enc=new TextEncoder();</script>').to_utf8_buffer())
	_write(steve,('<script>const embedded="'+Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(cha))+'";</script>').to_utf8_buffer())
	ok = _expect(m.open_document(doom) and m.refs(0,"revive").size()==1 and m.audio_for(m.refs(0,"revive")[0]) is AudioStreamWAV,"Doom JSON with saved edits") and ok
	var saved_ref := m.refs(0,"revive")[0]
	m.remove_variant(0,"revive",0)
	m.restore_event(0,"revive")
	ok = _expect(m.refs(0,"revive")==[saved_ref],"restore keeps saved HTML configuration") and ok
	ok = _expect(m.open_document(bob) and m.refs(-1,"hit").size()==1,"Bob packed JSON") and ok
	ok = _expect(m.open_document(steve) and m.refs(0,"hit").size()==1,"Steve embedded ZIP and phase inheritance") and ok
	ok = _expect(m.open_document(cha),"CHA input") and ok
	var labels := m.variant_labels(-1)
	ok = _expect(labels.size()==12 and labels.get("ulti_7")=="Gema 7" and m.refs(-1,"ulti_7").is_empty(),"seven named, empty ultimate audio slots") and ok
	var fist_slots := true
	for i in range(1, 5):
		fist_slots = fist_slots and labels.get("ataque_1_puno_%d" % i) == "Puño %d" % i and m.refs(-1,"ataque_1_puno_%d" % i).is_empty()
	ok = _expect(fist_slots and labels.get("ataque_1_cuatro_punos") == "Cuatro puños" and m.refs(-1,"ataque_1_cuatro_punos").is_empty(),"five independent fist slots") and ok

	var cinematic_slots := m.cinematic_labels(-1)
	ok = _expect(cinematic_slots.size()==3 and cinematic_slots.get("cinematic_1")=="Entrada especial" and cinematic_slots.get("cinematic_2")=="Toma heredada" and cinematic_slots.has("cinematic_4") and not cinematic_slots.has("cinematic_3") and m.refs(-1,"cinematic_1").is_empty() and m.refs(-1,"cinematic_2").is_empty(),"explicit and legacy-art cinematic slots, existing reference and silent opt-out") and ok
	var wav := root.path_join("new.wav")
	_write(wav,_wav())
	ok = _expect(m.edit_file(-1,"cinematic_1",wav,false) and m.edit_file(-1,"cinematic_2",wav,false) and m.edit_file(0,"cinematic_1",wav,false),"attach cinematic audio and independent phase override") and ok
	var base_cinema_ref := m.refs(-1,"cinematic_1")[0]
	var phase_cinema_ref := m.refs(0,"cinematic_1")[0]
	ok = _expect(base_cinema_ref!=phase_cinema_ref and m.audio_for(base_cinema_ref)!=null and m.audio_for(phase_cinema_ref)!=null,"phase-specific and base clips both decodable") and ok
	ok = _expect(m.edit_file(-1,"hit",wav,true) and m.refs(-1,"hit").size()==2,"append variant") and ok
	ok = _expect(m.edit_file(0,"revive",wav,false) and m.own_refs(0,"revive").size()==1,"phase override") and ok
	ok = _expect(m.edit_file(-1,"music",wav,false) and m.refs(-1,"music").size()==1,"music") and ok
	ok = _expect(m.remove_variant(-1,"hit",0) and m.refs(-1,"hit").size()==1,"remove variant") and ok
	var proj := root.path_join("fixture.fcaudio")
	for key in labels:
		ok = _expect(m.edit_file(-1,key,wav,false),"assign separate "+key) and ok
	ok = _expect(m.save_package(proj) and m.open_document(proj),"reopen FCAUDIO") and ok
	var roundtrip := true
	for key in labels:
		roundtrip = roundtrip and m.refs(-1,key).size()==1 and m.audio_for(m.refs(-1,key)[0])!=null
	ok = _expect(roundtrip,"roundtrip all twelve variant audios") and ok
	ok = _expect(m.refs(-1,"cinematic_1")==[base_cinema_ref] and m.refs(0,"cinematic_1")==[phase_cinema_ref] and m.refs(-1,"cinematic_2").size()==1 and m.refs(-1,"cinematic_4")==["audio/a.wav"] and m.files["camera.json"]==data["camera.json"],"cinematic audio roundtrip preserves phase, rules and prior reference") and ok

	var preserved := true
	for path in data:
		if path != "character.json": preserved = preserved and m.files.get(path)==data[path]
	ok = _expect(preserved,"preserved non-audio entries") and ok
	var out := OS.get_environment("AUDIO_STUDIO_SMOKE_OUTPUT")
	if out.is_empty(): out = root.path_join("audio_studio_smoke.CHA")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	ok = _expect(m.save_package(out),"validated final export") and ok
	var before := m.files.duplicate()
	var invalid := root.path_join("invalid.html")
	_write(invalid,'<script>alert("not executable")</script>'.to_utf8_buffer())
	ok = _expect(not m.open_document(invalid) and m.files==before,"invalid HTML rejected without losing document") and ok
	# Hostile ZIP central-directory regression fixtures; no extraction or disk paths derived from names.
	var normal := FileAccess.get_file_as_bytes(cha)
	var directory := normal.decode_u32(normal.size()-22+16)
	var oversized := normal.duplicate()
	oversized.encode_u32(directory+24,Archive.MAX_MUSIC+1)
	var oversized_path := root.path_join("oversized.CHA")
	_write(oversized_path,oversized)
	ok = _expect(not m.open_document(oversized_path) and m.files==before,"oversize rejected before decompression") and ok
	var traversal := normal.duplicate()
	var local := traversal.decode_u32(directory+42)
	for i in range(3):
		traversal[directory+46+i] = "../".to_ascii_buffer()[i]
		traversal[local+30+i] = "../".to_ascii_buffer()[i]
	var traversal_path := root.path_join("traversal.CHA")
	_write(traversal_path,traversal)
	ok = _expect(not m.open_document(traversal_path) and m.files==before,"path traversal rejected") and ok
	var dup := normal.duplicate()
	var first_name_length := dup.decode_u16(directory+28)
	var second := directory+46+first_name_length+dup.decode_u16(directory+30)+dup.decode_u16(directory+32)
	var second_name_length := dup.decode_u16(second+28)
	if first_name_length==second_name_length:
		var local_second := dup.decode_u32(second+42)
		for i in range(first_name_length):
			dup[second+46+i] = dup[directory+46+i]
			dup[local_second+30+i] = dup[directory+46+i]
		var dup_path := root.path_join("duplicate.CHA")
		_write(dup_path,dup)
		ok = _expect(not m.open_document(dup_path) and m.files==before,"duplicate ZIP entries rejected") and ok
	else:
		ok = _expect(false,"duplicate fixture generated") and ok
	var corrupt_edits := root.path_join("corrupt_edits.html")
	_write(corrupt_edits,('<script type="application/json" id="edits">{invalid</script><script type="application/json" id="embedded">'+json+'</script>').to_utf8_buffer())
	ok = _expect(not m.open_document(corrupt_edits) and m.files==before and m.error.contains("guardada"),"malformed saved edits rejected") and ok
	var explicit := OS.get_environment("AUDIO_STUDIO_REAL_INPUTS")
	for path in explicit.split("|",false):
		var passed: bool = m.open_document(path)
		if passed:
			print("AUDIO STUDIO REAL ",path.get_file()," — ",m.manifest.get("id")," ",m.files.size()," files, ",m.phase_count()," phases")
			var decoded := false
			for ev in Archive.EVENTS:
				for ref in m.refs(-1,ev):
					decoded = decoded or m.audio_for(ref)!=null
			passed = decoded and m.save_package(root.path_join(path.get_file().get_basename()+".CHA"))
		else: print("ERROR ",m.error)
		ok = _expect(passed,"actual "+path.get_file()) and ok
	print("AUDIO STUDIO SMOKE OK" if ok else "AUDIO STUDIO SMOKE FAIL")
	return ok
