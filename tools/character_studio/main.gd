extends Control
## Editor standalone de personajes Fight Clash. Genera paquetes .CHA compatibles
## con CharDB; no ejecuta GDScript arbitrario ni modifica el juego.

const SLOTS := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
const STATES := ["idle", "walk", "air", "attack", "hit", "guard", "ko"]
const VARIANT_KEYS := ["ataque_1_puno", "ataque_1_patada", "ataque_1_puno_1", "ataque_1_puno_2", "ataque_1_puno_3", "ataque_1_puno_4", "ataque_1_cuatro_punos", "ulti_1", "ulti_2", "ulti_3", "ulti_4", "ulti_5", "ulti_6", "ulti_7", "ulti_8"]
const CINEMATIC_ART_KEYS := ["cinematic_1", "cinematic_2", "cinematic_3", "cinematic_4"]
## intro es una hoja cinematográfica, no un estado de código visual de combate.
const ENTRANCE_SPRITE_KEYS := ["intro"]
const SPRITE_KEYS := STATES + ENTRANCE_SPRITE_KEYS + SLOTS + VARIANT_KEYS + CINEMATIC_ART_KEYS
const CYCLE_KEYS := ["visual_key", "cycle", "cycle_mode", "cycle_weights", "cycle_bonus_chance"]
const BASE_AUDIO_EVENTS := ["jump", "dash", "hurt", "hit", "block", "parry", "guard_break", "ko", "intro", "win", "escudo", "ataque_1", "ataque_2", "ataque_3", "ulti", "ataque_1_hit", "ataque_2_hit", "ataque_3_hit", "ulti_hit", "phase_change", "attack_charge", "attack_release", "ultimate_charge", "ultimate_release", "projectile_spawn", "entity_spawn", "land", "taunt", "cancel"]
const AUDIO_EVENTS := BASE_AUDIO_EVENTS + VARIANT_KEYS + CINEMATIC_ART_KEYS
const PERMISSIONS := ["spawn", "heal", "damage", "status", "movement", "environment", "visual", "phase", "time"]
const WORK_DIR := "user://FightClashCharacterStudio"
const API_VERSION := 1

var profile := {}
var attacks := {}
var guard_data := {}
var sprites := {}
var audio := {}
var extra_docs := {}
var assets := {} # package-relative path -> source path on disk
var selected_slot := "ataque_1"
var selected_audio := "hit"
var fields := {}
var attack_fields := {}
var sprite_fields := {}
var audio_path_label: Label
var docs_label: Label
var status_label: Label
var code_editor: TextEdit
var rig_editor: TextEdit
var parts_editor: TextEdit
var advanced_attack_editor: TextEdit
var advanced_character_editor: TextEdit
var permission_checks := {}
var modular_parts_box: VBoxContainer
var modular_rows: Array[Dictionary] = []
var file_dialog: FileDialog
var pending_import := ""
var pending_target := ""
var project_root := ""
var project_path := ""
var last_report := ""

func _ready() -> void:
	get_window().title = "Fight Clash Character Studio"
	get_window().min_size = Vector2i(1080, 700)
	profile = _default_profile()
	attacks = _default_attacks()
	guard_data = {"id":"escudo","name":"Defensa","anchor":false,"mitigation":0.6,"parry_window":6,"meter":100,"regen":0.4,"color":"#75bfff"}
	_build_ui()
	_load_attack_fields()
	_refresh_status()
	if OS.get_cmdline_user_args().has("--studio-smoke"):
		call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
	profile.id = "studio_smoke"
	profile.name = "Studio Smoke"
	profile.visual_mode = "code"
	# Build a real ordered-bonus package through the advanced editor and
	# exercise its save/load path before sending it to the game importer.
	var fist: Dictionary = attacks.ataque_1.duplicate(true)
	fist.visual_key = "ataque_1_puno_1"
	fist.cycle_mode = "ordered_bonus"
	fist.cycle_bonus_chance = 0.10
	fist.cycle = []
	for i in range(2, 6):
		var variant: Dictionary = _default_attacks().ataque_1
		variant.id = "fist_%d" % i
		variant.name = "Puño %d" % i
		variant.visual_key = "ataque_1_puno_%d" % i if i < 5 else "ataque_1_cuatro_punos"
		fist.cycle.append(variant)
	attacks.ataque_1 = fist
	selected_slot = "ataque_1"
	_load_attack_fields()
	_save_attack_fields()
	if attacks.ataque_1.get("cycle_mode") != "ordered_bonus" or attacks.ataque_1.get("cycle_bonus_chance") != 0.10 or attacks.ataque_1.get("cycle", []).size() != 4 or not SPRITE_KEYS.has("ataque_1_cuatro_punos") or not AUDIO_EVENTS.has("ataque_1_cuatro_punos"):
		push_error("STUDIO SMOKE FAIL: variantes de puño")
		get_tree().quit(1)
		return
	for key in CINEMATIC_ART_KEYS:
		if not AUDIO_EVENTS.has(key) or not SPRITE_KEYS.has(key):
			push_error("STUDIO SMOKE FAIL: recursos de cinemática")
			get_tree().quit(1)
			return
	advanced_character_editor.text = JSON.stringify({"presentation":{"preset":"portal","duration":150,"title":"Entrada propia"}})
	var entry_char := _collect_character()
	if not SPRITE_KEYS.has("intro") or STATES.has("intro") or entry_char.get("code_visual", {}).has("intro") or entry_char.get("presentation", {}).get("preset", "") != "portal":
		push_error("STUDIO SMOKE FAIL: entrada cinematográfica personalizada")
		get_tree().quit(1)
		return
	var configured_ray: Dictionary = attacks.ataque_2.duplicate(true)
	configured_ray.beam = true
	configured_ray.beam_config = {"origin_x":75,"origin_y":-235,"range":1400,"thickness":22,"interval":15}
	configured_ray.active = 90
	configured_ray.max_hits = 6
	configured_ray.rehit = 15
	attacks.ataque_2 = configured_ray
	selected_slot = "ataque_2"
	_load_attack_fields()
	_save_attack_fields()
	if int(attacks.ataque_2.active) != 90 or not attacks.ataque_2.has("beam_config"):
		push_error("STUDIO SMOKE FAIL: rayo continuo")
		get_tree().quit(1)
		return
	(fields["body_mass"] as SpinBox).value = 4.0
	(fields["knockback_resist"] as SpinBox).value = 0.55
	(fields["guard_anchor"] as CheckBox).button_pressed = true
	var destination := OS.get_environment("STUDIO_SMOKE_OUTPUT")
	if destination.is_empty(): destination = OS.get_user_data_dir().path_join("character-studio-smoke/studio_smoke.CHA")
	DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
	# Exportar una hoja real de dos cuadros incluso en modo code; debe viajar
	# como sprite de entrada, nunca como estado del renderer declarativo.
	var intro_image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	intro_image.fill(Color.TRANSPARENT)
	intro_image.fill_rect(Rect2i(4, 4, 8, 24), Color("#58a6ff"))
	intro_image.fill_rect(Rect2i(20, 2, 8, 28), Color("#7dcaff"))
	var intro_source := destination.get_base_dir().path_join("studio_intro_fixture.png")
	if intro_image.save_png(intro_source) != OK:
		push_error("STUDIO SMOKE FAIL: no se pudo preparar la hoja de entrada")
		get_tree().quit(1)
		return
	var intro_rel := "assets/sprites/studio_intro_fixture.png"
	assets[intro_rel] = intro_source
	sprite_fields["intro"]["path"] = intro_rel
	sprite_fields["intro"].frames.value = 2
	sprite_fields["intro"].fps.value = 8
	if not _validate_package():
		push_error("STUDIO SMOKE FAIL: "+last_report)
		get_tree().quit(1)
		return
	_export_cha(destination)
	if not FileAccess.file_exists(destination) or FileAccess.get_file_as_bytes(destination).size() < 100:
		push_error("STUDIO SMOKE FAIL: no se creó el paquete CHA")
		get_tree().quit(1)
		return
	var reader := ZIPReader.new()
	if reader.open(destination) != OK or not reader.get_files().has("manifest.json") or not reader.get_files().has("character.json"):
		push_error("STUDIO SMOKE FAIL: paquete ZIP incompleto")
		get_tree().quit(1)
		return
	var written = JSON.parse_string(reader.read_file("attacks/ataque_1.json").get_string_from_utf8())
	var written_guard = JSON.parse_string(reader.read_file("defenses/escudo.json").get_string_from_utf8())
	var written_ray = JSON.parse_string(reader.read_file("attacks/ataque_2.json").get_string_from_utf8())
	reader.close()
	if not written_ray is Dictionary or not written_ray.has("beam_config") or int(written_ray.get("active",0)) != 90:
		push_error("STUDIO SMOKE FAIL: el paquete perdió el rayo continuo")
		get_tree().quit(1)
		return
	if not written_guard is Dictionary or not bool(written_guard.get("anchor", false)):
		push_error("STUDIO SMOKE FAIL: guardia anclada no exportada")
		get_tree().quit(1)
		return
	if not written is Dictionary or written.get("cycle_mode") != "ordered_bonus" or written.get("cycle", []).size() != 4:
		push_error("STUDIO SMOKE FAIL: el paquete perdió el ciclo")
		get_tree().quit(1)
		return
	print("STUDIO SMOKE OK")
	get_tree().quit(0)

func _default_profile() -> Dictionary:
	return {"id":"nuevo_personaje","name":"Nuevo personaje","author":"Creador","version":"1.0.0","description":"","color":"#58a6ff","health":1000,"speed":5.0,"jump":15.0,"energy_max":100,"width":58,"height":120,"body_mass":1.0,"knockback_resist":0.0,"visual_mode":"code","flight":false,"customizable_color":false,"permissions":[]}

func _default_attacks() -> Dictionary:
	var out := {}
	for slot in SLOTS:
		out[slot] = {"id":slot,"name":slot.capitalize(),"kind":"melee","startup":8,"active":3,"recovery":12,"cooldown":0,"cost":0,"gain":7,"damage":[{"type":"physical","amount":40 if slot != "ulti" else 180}],"hitbox":{"x":20,"y":-100,"w":80,"h":50},"knockback":{"x":4,"y":-3},"hitstun":16,"hitstop":6,"max_hits":1,"rehit":8,"color":"#ffffff"}
	return out

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "FIGHT CLASH  /  CHARACTER STUDIO"
	title.add_theme_font_size_override("font_size", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var save_btn := Button.new()
	save_btn.text = "Guardar proyecto"
	save_btn.pressed.connect(_choose_project_folder)
	header.add_child(save_btn)
	var open_btn := Button.new()
	open_btn.text = "Abrir proyecto"
	open_btn.pressed.connect(_choose_project_file)
	header.add_child(open_btn)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	_build_profile_tab(tabs)
	_build_visual_tab(tabs)
	_build_modular_tab(tabs)
	_build_attack_tab(tabs)
	_build_audio_tab(tabs)
	_build_docs_tab(tabs)
	_build_export_tab(tabs)
	status_label = Label.new()
	status_label.text = "Listo · proyecto local · exportación .CHA"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status_label)
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.use_native_dialog = true
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.dir_selected.connect(_on_directory_selected)
	file_dialog.files_selected.connect(_on_files_selected)
	add_child(file_dialog)

func _tab(tabs: TabContainer, label: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = label
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9)
	box.add_theme_constant_override("margin_left", 14)
	box.add_theme_constant_override("margin_right", 14)
	scroll.add_child(box)
	return box

func _section(parent: Control, title_text: String) -> void:
	var l := Label.new()
	l.text = title_text
	l.add_theme_font_size_override("font_size", 20)
	parent.add_child(l)

func _text_field(parent: Control, label: String, key: String, value: String, width: int = 0) -> LineEdit:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 190
	row.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if width > 0: e.custom_minimum_size.x = width
	row.add_child(e)
	fields[key] = e
	return e

func _number_field(parent: Control, label: String, key: String, value: float, min_v: float, max_v: float, step_v: float = 1.0) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 190
	row.add_child(l)
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	fields[key] = s
	return s

func _check_field(parent: Control, label: String, key: String, value: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = value
	parent.add_child(c)
	fields[key] = c
	return c

func _build_profile_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs, "Perfil y estadísticas")
	_section(box, "Identidad")
	_text_field(box,"ID interno (a-z, 0-9, _)","id",profile.id)
	_text_field(box,"Nombre visible","name",profile.name)
	_text_field(box,"Autor","author",profile.author)
	_text_field(box,"Versión","version",profile.version)
	_text_field(box,"Descripción","description",profile.description)
	_text_field(box,"Color principal (#hex)","color",profile.color)
	_section(box,"Estadísticas de combate")
	_number_field(box,"Salud","health",1000,1,5000)
	_number_field(box,"Velocidad","speed",5,0.1,12,0.1)
	_number_field(box,"Salto","jump",15,0,22,0.1)
	_number_field(box,"Energía máxima","energy_max",100,1,300)
	_number_field(box,"Ancho de hurtbox","width",58,4,140)
	_number_field(box,"Altura de hurtbox","height",120,4,220)
	_number_field(box,"Masa corporal","body_mass",1.0,1.0,8.0,0.1)
	_number_field(box,"Resistencia a empuje horizontal","knockback_resist",0.0,0.0,0.65,0.01)
	_check_field(box,"Puede volar (requiere permiso movement)","flight",false)
	_check_field(box,"Permite personalizar el color","customizable_color",false)
	_section(box,"Permisos declarados en manifest.json")
	for perm in PERMISSIONS:
		var c := CheckBox.new()
		c.text = perm
		c.button_pressed = false
		box.add_child(c)
		permission_checks[perm] = c
	_section(box,"Capacidades avanzadas del personaje · JSON")
	var advanced_help := Label.new()
	advanced_help.text = "Campos opcionales del formato CHA: resistances, immunities, hurtboxes, phases, presentation (entrada cinematográfica) y scripts declarativos (eventos y acciones permitidas). No admite GDScript ejecutable."
	advanced_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(advanced_help)
	advanced_character_editor = TextEdit.new()
	advanced_character_editor.custom_minimum_size = Vector2(0,220)
	advanced_character_editor.text = JSON.stringify({"resistances":{},"immunities":[],"hurtboxes":[],"phases":[],"scripts":[]}, "\t")
	box.add_child(advanced_character_editor)

func _build_visual_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Visual y animaciones")
	_section(box,"Modo visual")
	var mode := OptionButton.new()
	for v in ["code","assets","hybrid","rig","stickman"]: mode.add_item(v)
	mode.select(0)
	mode.name = "visual_mode"
	box.add_child(mode)
	fields["visual_mode_option"] = mode
	_section(box,"Sprites completos · hojas horizontales")
	for state in SPRITE_KEYS:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.text = state
		l.custom_minimum_size.x = 90
		row.add_child(l)
		var path_l := Label.new()
		path_l.text = "Sin sprite"
		path_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(path_l)
		var preview := TextureRect.new()
		preview.custom_minimum_size = Vector2(64,64)
		preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(preview)
		var frames := SpinBox.new()
		frames.min_value = 1; frames.max_value = 1024; frames.value = 1; frames.custom_minimum_size.x = 90
		row.add_child(frames)
		var fps := SpinBox.new()
		fps.min_value = 1; fps.max_value = 60; fps.value = 8; fps.custom_minimum_size.x = 90
		row.add_child(fps)
		var btn := Button.new()
		btn.text = "Cargar PNG/WebP"
		btn.pressed.connect(_choose_asset.bind("sprite:" + state))
		row.add_child(btn)
		sprite_fields[state] = {"label":path_l,"preview":preview,"frames":frames,"fps":fps}
	_section(box,"Código visual declarativo · JSON")
	var help := Label.new()
	help.text = "Edita las formas por frame. Tipos permitidos: rect, circle, line y polygon. No se ejecuta código GDScript."
	box.add_child(help)
	code_editor = TextEdit.new()
	code_editor.custom_minimum_size = Vector2(0,260)
	code_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_editor.text = JSON.stringify(_default_code_visual(), "\t")
	box.add_child(code_editor)

func _default_code_visual() -> Dictionary:
	var out := {}
	for state in STATES:
		var parts := [{"type":"rect","x":-18,"y":-82,"w":36,"h":48,"color":"#58a6ff"},{"type":"circle","x":0,"y":-98,"r":13,"color":"#f0c9a0"},{"type":"line","x":-10,"y":-35,"x2":-18,"y2":0,"color":"#e7eaf4"},{"type":"line","x":10,"y":-35,"x2":18,"y2":0,"color":"#e7eaf4"}]
		out[state] = {"fps":8,"loop":state in ["idle","walk","air","guard"],"frames":[{"parts":parts}]}
	return out

func _build_modular_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Personaje modular")
	_section(box,"Rig esquelético · JSON (máximo 24 huesos)")
	var help := Label.new()
	help.text = "Cada hueso usa name, parent, attach, length, width y angle. Los padres deben aparecer antes que sus hijos."
	box.add_child(help)
	rig_editor = TextEdit.new()
	rig_editor.custom_minimum_size = Vector2(0,220)
	rig_editor.text = JSON.stringify({"bones":[{"name":"torso","parent":-1,"length":42,"width":12},{"name":"brazo_izq","parent":0,"attach":0.2,"length":28,"width":7,"angle":-25},{"name":"brazo_der","parent":0,"attach":0.2,"length":28,"width":7,"angle":25},{"name":"pierna_izq","parent":0,"attach":1,"length":32,"width":9},{"name":"pierna_der","parent":0,"attach":1,"length":32,"width":9}],"poses":{"idle":[0,0,0,0,0],"walk":[0,-25,25,18,-18],"air":[-8,-35,35,-20,20],"attack":[8,-75,15,-12,12],"hit":[-18,22,-15,35,-35],"guard":[-5,-45,45,8,-8],"ko":[75,30,-30,45,-45]}}, "\t")
	box.add_child(rig_editor)
	_section(box,"Piezas corporales · JSON (máximo 16 piezas)")
	var part_help := Label.new()
	part_help.text = "Cada pieza puede tener bone, attach, x/y, w/h, pivote, rotación, escala, z_index y sprites por estado. Importa imágenes en la pestaña de documentos o en Recursos."
	part_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(part_help)
	parts_editor = TextEdit.new()
	parts_editor.custom_minimum_size = Vector2(0,180)
	parts_editor.text = JSON.stringify([], "\t")
	box.add_child(parts_editor)
	var add_part := Button.new()
	add_part.text = "Añadir pieza corporal"
	add_part.pressed.connect(_add_modular_part)
	box.add_child(add_part)
	modular_parts_box = VBoxContainer.new()
	modular_parts_box.add_theme_constant_override("separation",8)
	box.add_child(modular_parts_box)
	_check_field(box,"Ocultar el cuerpo base y usar solo las piezas","body_parts_hide_base",true)

func _add_modular_part() -> void:
	var index := modular_rows.size()
	var panel := PanelContainer.new()
	modular_parts_box.add_child(panel)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var top := HBoxContainer.new()
	outer.add_child(top)
	var id_edit := LineEdit.new()
	id_edit.text = "pieza_%d" % (index+1)
	id_edit.placeholder_text = "id_pieza"
	id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(id_edit)
	var bone := SpinBox.new()
	bone.min_value = -1; bone.max_value = 23; bone.value = -1
	top.add_child(bone)
	var sprite_label := Label.new()
	sprite_label.text = "Sin sprite"
	sprite_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sprite_label)
	var load := Button.new()
	load.text = "Cargar sprite"
	load.pressed.connect(_choose_asset.bind("part:"+str(panel.get_instance_id())))
	top.add_child(load)
	var dims := HBoxContainer.new()
	outer.add_child(dims)
	var row: Dictionary = {"id":id_edit,"bone":bone,"sprite":sprite_label,"sprite_path":"","controls":{},"uid":panel.get_instance_id()}
	for item in [["X",0,-300,300],["Y",-60,-300,80],["Ancho",32,2,300],["Alto",32,2,300]]:
		var wrap := VBoxContainer.new()
		dims.add_child(wrap)
		var label := Label.new(); label.text=item[0]; wrap.add_child(label)
		var spin := SpinBox.new(); spin.min_value=item[2]; spin.max_value=item[3]; spin.value=item[1]; spin.custom_minimum_size.x=110; wrap.add_child(spin)
		row.controls[item[0]]=spin
	var remove := Button.new()
	remove.text = "Quitar pieza"
	remove.pressed.connect(func(): panel.queue_free(); modular_rows.erase(row))
	outer.add_child(remove)
	modular_rows.append(row)


func _modular_parts_from_ui() -> Array:
	var out: Array = []
	for row in modular_rows:
		var item := {"id":(row.id as LineEdit).text.strip_edges(),"bone":int((row.bone as SpinBox).value),"x":row.controls["X"].value,"y":row.controls["Y"].value,"w":row.controls["Ancho"].value,"h":row.controls["Alto"].value,"pivot_x":row.controls["Ancho"].value/2.0,"pivot_y":row.controls["Alto"].value/2.0,"z_index":0}
		if str(row.sprite_path)!="":
			item["sprites"]={"idle":{"file":row.sprite_path,"frames":1,"fps":8}}
		out.append(item)
	return out


func _build_attack_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Ataques y defensa")
	_section(box,"Ranuras de ataque obligatorias")
	var pick := OptionButton.new()
	for slot in SLOTS: pick.add_item(slot)
	pick.item_selected.connect(_on_slot_selected)
	box.add_child(pick)
	fields["attack_slot"] = pick
	for item in [["Nombre","name"],["ID","id"],["Tipo (melee/projectile/spawn)","kind"],["Color (#hex)","color"]]:
		attack_fields[item[1]] = _text_field(box,item[0],"atk_"+item[1],"melee" if item[1]=="kind" else ("#ffffff" if item[1]=="color" else item[1].capitalize()))
	attack_fields["damage_type"] = _text_field(box,"Tipo de daño","atk_damage_type","physical")
	for item in [["Preparación (frames)","startup",1,120,8],["Activo (frames)","active",1,180,3],["Recuperación (frames)","recovery",1,180,12],["Enfriamiento","cooldown",0,1800,0],["Coste de energía","cost",0,300,0],["Ganancia de energía","gain",0,100,7],["Daño","damage_amount",0,900,40],["Aturdimiento","hitstun",4,120,16],["Hitstop","hitstop",0,30,6],["Golpes máximos","max_hits",1,12,1]]:
		var s := _number_field(box,item[0],"atk_"+item[1],float(item[4]),float(item[2]),float(item[3]),0.1 if item[1]=="cost" or item[1]=="gain" else 1)
		attack_fields[item[1]] = s
	_section(box,"Hitbox cuerpo a cuerpo")
	for item in [["X","x",20],["Y","y",-100],["Ancho","w",80],["Alto","h",50]]:
		attack_fields["hb_"+item[1]] = _number_field(box,item[0],"atk_hb_"+item[1],float(item[2]),-400 if item[1] in ["x","y"] else 4,400,1)
	_section(box,"Opciones avanzadas de ataque · JSON")
	var adv_help := Label.new()
	adv_help.text = "Permite configurar proyectiles, invocaciones, efectos, autoefectos, timestop, fases, beam, beam_config (rayos continuos), lunge y rehit. Para tipo projectile incluye el objeto projectile; para spawn incluye spawn."
	adv_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(adv_help)
	advanced_attack_editor = TextEdit.new()
	advanced_attack_editor.custom_minimum_size = Vector2(0,220)
	advanced_attack_editor.text = JSON.stringify({"projectile":{"speed":10,"lifetime":80,"w":30,"h":30,"spawn_x":50,"spawn_y":-80,"vy":0,"color":"#ffffff"},"spawn":{"entity":"zone","duration":300,"x":120,"w":60,"h":80,"hp":150,"interval":40,"arm":20,"range":500,"speed":3,"max_alive":1,"count":1,"spread":80,"color":"#ffffff"},"effects":[],"self_effects":[],"beam":false,"timestop":0,"phase":"","lunge":0,"rehit":8}, "\t")
	box.add_child(advanced_attack_editor)
	_section(box,"Defensa / escudo")
	for item in [["Nombre","name","Defensa"],["ID","id","escudo"],["Color","color","#75bfff"]]:
		fields["guard_"+item[1]] = _text_field(box,item[0], "guard_"+item[1],item[2])
	for item in [["Mitigación","mitigation",0,1,0.6],["Ventana de parry","parry_window",0,20,6],["Medidor","meter",20,300,100],["Regeneración","regen",0,2,0.4]]:
		fields["guard_"+item[1]] = _number_field(box,item[0],"guard_"+item[1],float(item[4]),float(item[2]),float(item[3]),0.1)
	_check_field(box,"Guardia anclada (sin desplazamiento)","guard_anchor",false)

func _build_audio_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Audio")
	_section(box,"Asignación de sonidos por evento")
	var pick := OptionButton.new()
	for event_name in AUDIO_EVENTS: pick.add_item(event_name)
	pick.item_selected.connect(func(index:int): selected_audio=AUDIO_EVENTS[index]; _update_audio_label())
	box.add_child(pick)
	fields["audio_event"] = pick
	audio_path_label = Label.new()
	audio_path_label.text = "Sin archivo asignado"
	box.add_child(audio_path_label)
	var btn := Button.new()
	btn.text = "Cargar audio (OGG / WAV / MP3)"
	btn.pressed.connect(_choose_asset.bind("audio"))
	box.add_child(btn)
	var note := Label.new()
	note.text = "Puedes asignar un archivo distinto a cada evento. También se admiten varios sonidos para hit mediante el formato de lista en character.json."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var music := Button.new()
	music.text = "Cargar música propia del personaje"
	music.pressed.connect(_choose_asset.bind("music"))
	box.add_child(music)
	var music_lbl := Label.new()
	music_lbl.name = "music_label"
	music_lbl.text = "Sin música propia"
	box.add_child(music_lbl)

func _build_docs_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Recursos y documentos")
	_section(box,"Importar recursos")
	var b := Button.new()
	b.text = "Añadir imágenes, sprites, audios, JSON o documentos"
	b.pressed.connect(_choose_asset.bind("extra"))
	box.add_child(b)
	docs_label = Label.new()
	docs_label.text = "Todavía no hay recursos adicionales."
	docs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(docs_label)
	var help := Label.new()
	help.text = "Los archivos se copian dentro del .CHA y quedan disponibles en assets/ o docs/. No se guardan rutas externas del ordenador."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(help)

func _build_export_tab(tabs: TabContainer) -> void:
	var box := _tab(tabs,"Validación y exportación")
	_section(box,"Antes de exportar")
	var b := Button.new()
	b.text = "VALIDAR PERSONAJE Y RECURSOS"
	b.pressed.connect(_validate_package)
	box.add_child(b)
	var exp := Button.new()
	exp.text = "EXPORTAR PAQUETE .CHA"
	exp.pressed.connect(_choose_cha_export)
	box.add_child(exp)
	var report := Button.new()
	report.text = "Ver manifiesto / JSON generado"
	report.pressed.connect(_show_preview)
	box.add_child(report)
	var info := Label.new()
	info.text = "El .CHA es un ZIP con manifest.json, character.json, cuatro ataques, defensa, sprites, audio, rig, piezas y documentos. El motor validará permisos al instalarlo."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)

func _on_slot_selected(index: int) -> void:
	_save_attack_fields()
	selected_slot = SLOTS[index]
	_load_attack_fields()

func _save_attack_fields() -> void:
	if attack_fields.is_empty(): return
	var a: Dictionary = attacks.get(selected_slot,{})
	for key in ["name","id","kind","color"]:
		if attack_fields.has(key): a[key] = (attack_fields[key] as LineEdit).text
	for key in ["startup","active","recovery","cooldown","cost","gain","hitstun","hitstop","max_hits"]:
		if attack_fields.has(key): a[key] = (attack_fields[key] as SpinBox).value
	a["damage"] = [{"type":(attack_fields["damage_type"] as LineEdit).text.strip_edges(),"amount":float((attack_fields["damage_amount"] as SpinBox).value)}]
	a["hitbox"] = {"x":attack_fields["hb_x"].value,"y":attack_fields["hb_y"].value,"w":attack_fields["hb_w"].value,"h":attack_fields["hb_h"].value}
	a["knockback"] = a.get("knockback",{"x":4,"y":-3})
	var advanced = JSON.parse_string(advanced_attack_editor.text)
	if typeof(advanced) == TYPE_DICTIONARY:
		for key in ["projectile","spawn","effects","self_effects","beam","timestop","phase","lunge","rehit"]:
			if advanced.has(key): a[key] = advanced[key]
		if advanced.has("beam_config"): a["beam_config"] = advanced.beam_config
		else: a.erase("beam_config")
		for key in CYCLE_KEYS:
			if advanced.has(key): a[key] = advanced[key]
			else: a.erase(key)
	attacks[selected_slot] = a

func _load_attack_fields() -> void:
	if not attack_fields.has("name"): return
	var a: Dictionary = attacks.get(selected_slot,{})
	for key in ["name","id","kind","color"]:
		(attack_fields[key] as LineEdit).text = str(a.get(key,""))
	for key in ["startup","active","recovery","cooldown","cost","gain","hitstun","hitstop","max_hits"]:
		(attack_fields[key] as SpinBox).value = float(a.get(key,8))
	var damage_rows: Array = a.get("damage",[])
	(attack_fields["damage_type"] as LineEdit).text = str(damage_rows[0].get("type","physical")) if not damage_rows.is_empty() else "physical"
	(attack_fields["damage_amount"] as SpinBox).value = float(damage_rows[0].get("amount",0)) if not damage_rows.is_empty() else 0.0
	var hb: Dictionary = a.get("hitbox",{})
	for key in ["x","y","w","h"]: (attack_fields["hb_"+key] as SpinBox).value = float(hb.get(key,0))
	var advanced := {}
	for key in ["projectile","spawn","effects","self_effects","beam","beam_config","timestop","phase","lunge","rehit"] + CYCLE_KEYS:
		if a.has(key): advanced[key] = a[key]
	advanced_attack_editor.text = JSON.stringify(advanced,"\t")
	if fields.has("attack_slot"): (fields["attack_slot"] as OptionButton).select(SLOTS.find(selected_slot))

func _collect_profile() -> void:
	for key in ["id","name","author","version","description","color"]:
		profile[key] = (fields[key] as LineEdit).text.strip_edges()
	for key in ["health","speed","jump","energy_max","width","height","body_mass","knockback_resist"]:
		profile[key] = (fields[key] as SpinBox).value
	for key in ["flight","customizable_color"]: profile[key] = (fields[key] as CheckBox).button_pressed
	profile["visual_mode"] = ["code","assets","hybrid","rig","stickman"][(fields["visual_mode_option"] as OptionButton).selected]
	profile["permissions"] = []
	for p in PERMISSIONS:
		if permission_checks[p].button_pressed: profile.permissions.append(p)
	if profile.flight and not profile.permissions.has("movement"): profile.permissions.append("movement")

func _collect_character() -> Dictionary:
	_collect_profile()
	_save_attack_fields()
	var mode := str(profile.visual_mode)
	var skin := {"id":"default","name":"Clásica","color":profile.color,"tint":"#ffffff","scale":1.0}
	if mode in ["assets","hybrid"]:
		skin["sprites"] = {}
		skin["attacks"] = {}
		skin["effects"] = {}
		for state in SPRITE_KEYS:
			var data: Dictionary = sprite_fields[state]
			var path := str(data.get("path",""))
			if path != "":
				var anim := {"file":path,"frames":int(data.frames.value),"fps":int(data.fps.value)}
				if state in SLOTS or state in VARIANT_KEYS: skin.attacks[state] = anim
				elif state in CINEMATIC_ART_KEYS: skin.effects[state] = anim
				else: skin.sprites[state] = anim
	if mode not in ["assets", "hybrid"] and str(sprite_fields["intro"].get("path", "")) != "":
		var intro: Dictionary = sprite_fields["intro"]
		skin["sprites"] = {"intro": {"file": intro.path, "frames": int(intro.frames.value), "fps": int(intro.fps.value), "loop": false}}
	if mode == "rig":
		var rig_json: Variant = _parse_json(rig_editor.text,"Rig")
		var parts_json = _parse_json(parts_editor.text,"Piezas")
		if rig_json == null or typeof(rig_json) != TYPE_DICTIONARY or parts_json == null or typeof(parts_json) != TYPE_ARRAY: return {}
		if not modular_rows.is_empty(): parts_json.append_array(_modular_parts_from_ui())
		skin["rig"] = rig_json
		skin["body_parts"] = parts_json
		skin["body_parts_hide_base"] = (fields["body_parts_hide_base"] as CheckBox).button_pressed
	var sound_data := audio.duplicate(true)
	sound_data.erase("music")
	var character := {"name":profile.name,"description":profile.description,"color":profile.color,"stats":{"health":profile.health,"speed":profile.speed,"jump":profile.jump,"energy_max":profile.energy_max,"width":profile.width,"height":profile.height,"body_mass":profile.body_mass,"knockback_resist":profile.knockback_resist},"slots":{"ataque_1":"attacks/ataque_1.json","ataque_2":"attacks/ataque_2.json","ataque_3":"attacks/ataque_3.json","ulti":"attacks/ulti.json","escudo":"defenses/escudo.json"},"visual_mode":mode,"flight":profile.flight,"customizable_color":profile.customizable_color,"skins":[skin],"sounds":sound_data}
	if mode in ["code","hybrid"]:
		var cv: Variant = _parse_json(code_editor.text,"Código visual")
		if cv == null: return {}
		character["code_visual"] = cv
	var advanced_character = _parse_json(advanced_character_editor.text,"Capacidades avanzadas")
	if typeof(advanced_character) != TYPE_DICTIONARY: return {}
	for key in ["resistances","immunities","hurtboxes","phases","scripts","skins","stage_defs","portrait","presentation"]:
		if advanced_character.has(key): character[key] = advanced_character[key]
	if audio.has("music"): character["music"] = audio.music
	return character

func _manifest() -> Dictionary:
	return {"id":profile.id,"name":profile.name,"version":profile.version,"api_version":API_VERSION,"author":profile.author,"permissions":profile.permissions}

func _parse_json(source: String, label: String):
	var parsed = JSON.parse_string(source)
	if parsed == null:
		_set_status("%s: JSON inválido." % label,true)
		return null
	return parsed

func _validate_package() -> bool:
	_collect_profile()
	_save_attack_fields()
	var errors: Array[String] = []
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{2,32}$")
	if rx.search(profile.id) == null: errors.append("ID: usa 2–32 caracteres a-z, 0-9 o _.")
	if profile.name.is_empty() or profile.name.length()>32: errors.append("El nombre debe tener entre 1 y 32 caracteres.")
	if profile.author.length()>40: errors.append("El autor admite hasta 40 caracteres.")
	for slot in SLOTS:
		var a: Dictionary = attacks.get(slot,{})
		if str(a.get("kind","")) not in ["melee","projectile","spawn"]: errors.append(slot+": tipo inválido.")
		if a.get("damage",[]).is_empty() and str(a.get("kind",""))!="spawn": errors.append(slot+": falta daño.")
		if str(a.get("kind",""))=="melee":
			var hitbox: Dictionary = a.get("hitbox",{})
			if float(hitbox.get("w",0))<4 or float(hitbox.get("h",0))<4: errors.append(slot+": hitbox demasiado pequeña.")
		if str(a.get("kind",""))=="projectile" and typeof(a.get("projectile",null))!=TYPE_DICTIONARY: errors.append(slot+": falta configurar projectile en opciones avanzadas.")
		if str(a.get("kind",""))=="spawn" and typeof(a.get("spawn",null))!=TYPE_DICTIONARY: errors.append(slot+": falta configurar spawn en opciones avanzadas.")
		if float(a.get("cost",0))>float(profile.energy_max): errors.append(slot+": el coste supera la energía máxima.")
	if profile.flight and not profile.permissions.has("movement"): errors.append("El vuelo requiere permiso movement.")
	for slot in SLOTS:
		var attack_data: Dictionary = attacks.get(slot,{})
		if str(attack_data.get("kind",""))=="spawn" and not profile.permissions.has("spawn"): errors.append(slot+": las invocaciones requieren permiso spawn.")
		if int(attack_data.get("timestop",0))>0 and not profile.permissions.has("time"): errors.append(slot+": timestop requiere permiso time.")
		if str(attack_data.get("phase",""))!="" and not profile.permissions.has("phase"): errors.append(slot+": cambio de fase requiere permiso phase.")
	var advanced_check = JSON.parse_string(advanced_attack_editor.text)
	if typeof(advanced_check)!=TYPE_DICTIONARY: errors.append("Opciones avanzadas del ataque: JSON inválido.")
	var character_advanced_check = JSON.parse_string(advanced_character_editor.text)
	if typeof(character_advanced_check)!=TYPE_DICTIONARY: errors.append("Capacidades avanzadas del personaje: JSON inválido.")
	var character := _collect_character()
	if character.is_empty(): errors.append("Hay JSON visual/modular inválido.")
	var mode := str(profile.visual_mode)
	if mode=="assets" or mode=="hybrid":
		var count:=0
		for state in SPRITE_KEYS:
			if str(sprite_fields[state].get("path",""))!="": count+=1
		if count==0: errors.append("Modo assets/hybrid: importa al menos una hoja de sprites.")
	if mode=="rig":
		var rig_value = character.skins[0].get("rig",{})
		var parts_value = character.skins[0].get("body_parts",[])
		if typeof(rig_value) != TYPE_DICTIONARY:
			errors.append("Rig: la configuración debe ser un objeto JSON.")
		else:
			var bones_value = rig_value.get("bones",[])
			if typeof(bones_value) != TYPE_ARRAY:
				errors.append("Rig: bones debe ser una lista.")
			else:
				if bones_value.size()>24: errors.append("El rig admite máximo 24 huesos.")
				for i in range(bones_value.size()):
					if typeof(bones_value[i]) != TYPE_DICTIONARY:
						errors.append("Rig: hueso inválido en índice %d." % i)
						continue
					var parent := int(bones_value[i].get("parent",-1))
					if parent >= i or parent < -1: errors.append("Rig: el padre de cada hueso debe ser anterior.")
		if typeof(parts_value) != TYPE_ARRAY:
			errors.append("Rig: body_parts debe ser una lista.")
		else:
			if parts_value.size()>16: errors.append("El rig admite máximo 16 piezas.")
			if parts_value.is_empty(): errors.append("Añade al menos una pieza corporal.")
	for rel in assets.keys():
		if not FileAccess.file_exists(str(assets[rel])): errors.append("No se encuentra el recurso "+str(rel))
	last_report = "VALIDACIÓN\n"+("Sin errores detectados." if errors.is_empty() else "\n".join(errors))
	_set_status(last_report,not errors.is_empty())
	return errors.is_empty()

func _write_json(path: String, data: Variant) -> bool:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(data,"\t"))
	f.close()
	return true

func _build_package_tree(root_path: String) -> bool:
	_collect_profile()
	_save_attack_fields()
	var character := _collect_character()
	if character.is_empty(): return false
	var root := root_path.path_join(profile.id)
	if DirAccess.make_dir_recursive_absolute(root) != OK and not DirAccess.dir_exists_absolute(root): return false
	for folder in ["attacks","defenses","assets","docs"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
	if not _write_json(root.path_join("manifest.json"),_manifest()): return false
	if not _write_json(root.path_join("character.json"),character): return false
	for slot in SLOTS:
		if not _write_json(root.path_join("attacks").path_join(slot+".json"),attacks[slot]): return false
	if not _write_json(root.path_join("defenses/escudo.json"),_collect_guard()): return false
	for rel in assets.keys():
		var dest := root.path_join(str(rel))
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var bytes := FileAccess.get_file_as_bytes(str(assets[rel]))
		var f := FileAccess.open(dest,FileAccess.WRITE)
		if f == null: return false
		f.store_buffer(bytes); f.close()
	var project_assets := {}
	for rel in assets.keys(): project_assets[rel] = root.path_join(str(rel))
	var project := {"profile":profile,"attacks":attacks,"guard":_collect_guard(),"audio":audio,"assets":project_assets,"sprites":_collect_sprite_data(),"visual_code":code_editor.text,"rig":rig_editor.text,"parts":parts_editor.text,"advanced_character":advanced_character_editor.text}
	if not _write_json(root.path_join("studio_project.json"),project): return false
	project_root = root
	return true

func _collect_guard() -> Dictionary:
	var g := guard_data.duplicate(true)
	for key in ["name","id","color"]: g[key]=(fields["guard_"+key] as LineEdit).text
	for key in ["mitigation","parry_window","meter","regen"]: g[key]=(fields["guard_"+key] as SpinBox).value
	g["anchor"] = (fields["guard_anchor"] as CheckBox).button_pressed
	return g

func _collect_sprite_data() -> Dictionary:
	var out := {}
	for state in SPRITE_KEYS:
		var d: Dictionary = sprite_fields[state]
		if str(d.get("path",""))!="": out[state]={"path":d.path,"frames":int(d.frames.value),"fps":int(d.fps.value)}
	return out

func _choose_project_folder() -> void:
	pending_target = "save_project"
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	file_dialog.title = "Elige la carpeta donde guardar el proyecto"
	file_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	file_dialog.popup_centered_ratio(0.8)

func _choose_project_file() -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Abrir studio_project.json"
	file_dialog.clear_filters()
	file_dialog.add_filter("*.json","Proyecto del diseñador")
	file_dialog.popup_centered_ratio(0.8)
	pending_target = "open_project"

func _choose_cha_export() -> void:
	if not _validate_package(): return
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.title = "Exportar paquete .CHA"
	file_dialog.clear_filters()
	file_dialog.add_filter("*.CHA","Fight Clash Character Package")
	file_dialog.current_file = profile.id+".CHA"
	pending_target = "export_cha"
	file_dialog.popup_centered_ratio(0.8)

func _choose_asset(target: String) -> void:
	pending_target = target
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES if target=="extra" else FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Selecciona recursos" if target=="extra" else "Selecciona un recurso"
	file_dialog.clear_filters()
	if target.begins_with("sprite:") or target.begins_with("part:"): file_dialog.add_filter("*.png, *.webp, *.jpg, *.jpeg, *.svg","Sprites e imágenes")
	elif target=="audio" or target=="music": file_dialog.add_filter("*.ogg, *.wav, *.mp3","Audio")
	else: file_dialog.add_filter("*.png, *.webp, *.jpg, *.jpeg, *.svg, *.ogg, *.wav, *.mp3, *.json, *.md, *.txt, *.pdf","Recursos y documentos")
	file_dialog.popup_centered_ratio(0.8)

func _on_file_selected(path: String) -> void:
	match pending_target:
		"open_project": _load_project(path)
		"export_cha": _export_cha(path)
		"save_project": _save_project_to(path)
		"audio","music": _register_asset(path,pending_target)
		"extra": _register_asset(path,"extra")
		_: 
			if pending_target.begins_with("sprite:") or pending_target.begins_with("part:"): _register_asset(path,pending_target)
			else: _set_status("Acción de archivo desconocida.",true)

func _on_directory_selected(path: String) -> void:
	if pending_target == "save_project":
		_save_project_to(path)


func _on_files_selected(paths: PackedStringArray) -> void:
	for path in paths:
		_register_asset(path,"extra")


func _save_project_to(folder: String) -> void:
	_collect_profile()
	_save_attack_fields()
	if not _validate_package(): return
	if _build_package_tree(folder):
		_set_status("Proyecto guardado en: "+project_root)
	else:
		_set_status("No se pudo guardar el proyecto.",true)


func _register_asset(source: String, target: String) -> void:
	var ext := source.get_extension().to_lower()
	var allowed := ["png","webp","jpg","jpeg","svg"] if target.begins_with("sprite:") else (["ogg","wav","mp3"] if target in ["audio","music"] else ["png","webp","jpg","jpeg","svg","ogg","wav","mp3","json","md","txt","pdf"])
	if not allowed.has(ext):
		_set_status("Formato no admitido: "+ext,true); return
	var base := source.get_file().get_basename().to_snake_case()
	var folder := "assets/resources"
	if target.begins_with("sprite:"): folder = "assets/sprites"
	elif target.begins_with("part:"): folder = "assets/parts"
	elif target in ["audio","music"]: folder = "audio"
	elif ext in ["md","txt","pdf"]: folder = "docs"
	var rel := folder.path_join(base+"."+ext)
	var suffix := 2
	while assets.has(rel):
		rel = folder.path_join(base+"_"+str(suffix)+"."+ext); suffix+=1
	assets[rel]=source
	if target.begins_with("sprite:"):
		var state := target.trim_prefix("sprite:")
		sprite_fields[state]["path"]=rel
		sprite_fields[state].label.text=rel
		var preview_image := Image.new()
		if preview_image.load(source) == OK: sprite_fields[state].preview.texture = ImageTexture.create_from_image(preview_image)
	elif target.begins_with("part:"):
		var part_uid := int(target.trim_prefix("part:"))
		for part_row in modular_rows:
			if int(part_row.uid) == part_uid:
				part_row.sprite_path=rel
				part_row.sprite.text=rel
	elif target=="audio":
		audio[selected_audio]=rel
		_update_audio_label()
	elif target=="music":
		audio["music"]=rel
		var ml := find_child("music_label",true,false) as Label
		if ml: ml.text=rel
	else:
		extra_docs[rel]=source
		_refresh_docs()
	_set_status("Recurso añadido: "+rel)

func _update_audio_label() -> void:
	if audio_path_label: audio_path_label.text = str(audio.get(selected_audio,"Sin archivo asignado"))

func _refresh_docs() -> void:
	if docs_label: docs_label.text = "\n".join(assets.keys()) if not assets.is_empty() else "Todavía no hay recursos."

func _choose_asset_unused() -> void:
	pass

func _export_cha(destination: String) -> void:
	var parent := destination.get_base_dir()
	if not _build_package_tree(parent):
		_set_status("No se pudo preparar el proyecto para exportar.",true); return
	var root := project_root
	var packer := ZIPPacker.new()
	var err := packer.open(destination)
	if err != OK:
		_set_status("No se pudo crear el ZIP .CHA (código %d)." % err,true); return
	_zip_directory(packer,root,"")
	packer.close()
	if FileAccess.file_exists(destination) and FileAccess.get_file_as_bytes(destination).size()>0:
		_set_status("Paquete .CHA creado: "+destination)
	else:
		_set_status("Falló la escritura del paquete .CHA.",true)

func _zip_directory(packer: ZIPPacker, directory: String, prefix: String) -> void:
	var dirs := DirAccess.get_directories_at(directory)
	dirs.sort()
	for d in dirs: _zip_directory(packer,directory.path_join(d),prefix.path_join(d))
	var files_list := DirAccess.get_files_at(directory)
	files_list.sort()
	for file_name in files_list:
		var full := directory.path_join(file_name)
		if prefix.is_empty() and file_name == "studio_project.json": continue
		var rel := prefix.path_join(file_name)
		packer.start_file(rel)
		packer.write_file(FileAccess.get_file_as_bytes(full))
		packer.close_file()

func _load_project(path: String) -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed)!=TYPE_DICTIONARY:
		_set_status("Proyecto inválido.",true); return
	profile=parsed.get("profile",_default_profile())
	attacks=parsed.get("attacks",_default_attacks())
	guard_data=parsed.get("guard",guard_data)
	audio=parsed.get("audio",{})
	assets=parsed.get("assets",{})
	for rel in assets.keys():
		if str(assets[rel]).begins_with("res://") or str(assets[rel]).begins_with("user://"): continue
		if not FileAccess.file_exists(str(assets[rel])):
			var local_candidate = path.get_base_dir().path_join(str(rel))
			if FileAccess.file_exists(local_candidate): assets[rel]=local_candidate
	for key in ["id","name","author","version","description","color"]: (fields[key] as LineEdit).text=str(profile.get(key,""))
	for key in ["health","speed","jump","energy_max","width","height"]: (fields[key] as SpinBox).value=float(profile.get(key,100))
	(fields["body_mass"] as SpinBox).value = float(profile.get("body_mass", 1.0))
	(fields["knockback_resist"] as SpinBox).value = float(profile.get("knockback_resist", 0.0))
	for key in ["flight","customizable_color"]: (fields[key] as CheckBox).button_pressed=bool(profile.get(key,false))
	for p in PERMISSIONS: permission_checks[p].button_pressed=profile.get("permissions",[]).has(p)
	code_editor.text=str(parsed.get("visual_code",code_editor.text))
	rig_editor.text=str(parsed.get("rig",rig_editor.text))
	parts_editor.text=str(parsed.get("parts",parts_editor.text))
	advanced_character_editor.text=str(parsed.get("advanced_character",advanced_character_editor.text))
	var sprite_data: Dictionary = parsed.get("sprites",{})
	for state in SPRITE_KEYS:
		if sprite_data.has(state):
			sprite_fields[state].path=sprite_data[state].path
			sprite_fields[state].frames.value=float(sprite_data[state].frames)
			sprite_fields[state].fps.value=float(sprite_data[state].fps)
			sprite_fields[state].label.text=str(sprite_data[state].path)
			var preview_source := str(assets.get(str(sprite_data[state].path),""))
			if preview_source != "" and FileAccess.file_exists(preview_source):
				var preview_image := Image.new()
				if preview_image.load(preview_source) == OK: sprite_fields[state].preview.texture = ImageTexture.create_from_image(preview_image)
	var mode_index := ["code","assets","hybrid","rig","stickman"].find(str(profile.get("visual_mode","code")))
	(fields["visual_mode_option"] as OptionButton).select(maxi(0,mode_index))
	_update_audio_label()
	var music_label := find_child("music_label",true,false) as Label
	if music_label: music_label.text=str(audio.get("music","Sin música propia"))
	for key in ["name","id","color"]: (fields["guard_"+key] as LineEdit).text=str(guard_data.get(key,""))
	for key in ["mitigation","parry_window","meter","regen"]: (fields["guard_"+key] as SpinBox).value=float(guard_data.get(key,0))
	(fields["guard_anchor"] as CheckBox).button_pressed = bool(guard_data.get("anchor",false))
	_load_attack_fields()
	_refresh_docs()
	_set_status("Proyecto cargado: "+path)

func _show_preview() -> void:
	_collect_profile()
	_save_attack_fields()
	var data := {"manifest":_manifest(),"character":_collect_character(),"attacks":attacks,"defense":_collect_guard()}
	var win := Window.new()
	win.title="Vista previa JSON"
	win.size=Vector2i(900,700)
	var edit:=TextEdit.new()
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.editable=false
	edit.text=JSON.stringify(data,"\t")
	win.add_child(edit)
	add_child(win)
	win.popup_centered()

func _refresh_status() -> void:
	_set_status("Listo · %d ranuras de ataque · %d eventos de audio" % [SLOTS.size(),AUDIO_EVENTS.size()])

func _set_status(message: String, failed: bool=false) -> void:
	if status_label:
		status_label.text=message
		status_label.add_theme_color_override("font_color",Color("#ff6b78") if failed else Color("#8fe0aa"))
