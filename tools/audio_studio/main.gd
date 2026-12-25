extends Control

const Archive = preload("res://archive.gd")
const Smoke = preload("res://smoke.gd")
const LABELS := {
	"jump":"Salto","dash":"Desplazamiento rápido","hurt":"Recibir daño","hit":"Impacto general",
	"block":"Bloqueo","parry":"Bloqueo perfecto","guard_break":"Guardia rota","ko":"Derrota","intro":"Entrada",
	"win":"Victoria","escudo":"Defensa","ataque_1":"Ataque 1","ataque_2":"Ataque 2","ataque_3":"Ataque 3",
	"ulti":"Definitiva","ataque_1_hit":"Impacto de ataque 1","ataque_2_hit":"Impacto de ataque 2",
	"ataque_3_hit":"Impacto de ataque 3","ulti_hit":"Impacto de definitiva","phase_change":"Cambio de fase",
	"attack_charge":"Carga de ataque","attack_release":"Liberación de ataque","ultimate_charge":"Carga de definitiva",
	"ultimate_release":"Liberación de definitiva","projectile_spawn":"Salida de proyectil","entity_spawn":"Invocar entidad",
	"land":"Aterrizaje","taunt":"Provocación","cancel":"Cancelación","revive":"Resurrección","music":"Música de combate"}
var doc = Archive.new()
var title: Label
var info: Label
var status: Label
var portrait: TextureRect
var mode: OptionButton
var filters: OptionButton
var events: ItemList
var variants: ItemList
var detail: Label
var reference: Label
var play_button: Button
var replace_button: Button
var add_button: Button
var remove_button: Button
var restore_button: Button
var save_button: Button
var export_button: Button
var player: AudioStreamPlayer
var chooser: FileDialog
var confirm_open: ConfirmationDialog
var confirm_close: ConfirmationDialog
var pending := ""
var pending_path := ""
var selected_event := ""
var selected_phase := -1
var filename := ""
var dirty := false
var loading := false
var loaded := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().min_size = Vector2i(900,600)
	get_window().title = "Fight Clash · Audio Studio"
	get_window().files_dropped.connect(_files_dropped)
	_build()
	if "--audio-studio-smoke" in OS.get_cmdline_user_args():
		call_deferred("_run_smoke")
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and FileAccess.file_exists(args[0]):
		_open(args[0])

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		if dirty: confirm_close.popup_centered()
		else: get_tree().quit()

func _run_smoke() -> void:
	var ok := Smoke.run()
	_open(OS.get_user_data_dir().path_join("audio-studio-smoke/fixture.CHA"))
	var found := {}
	var cinema_found := {}
	for i in range(events.item_count):
		var key := str(events.get_item_metadata(i))
		if key in Archive.VARIANT_EVENTS:
			found[key] = events.get_item_text(i)
		elif key in Archive.CINEMATIC_EVENTS:
			cinema_found[key] = events.get_item_text(i)
	var variants_ok := found.size() == 12 and str(found.get("ulti_7", "")).contains("Gema 7") and str(found.get("ulti_7", "")).contains("sin audio")
	for i in range(1, 5):
		var text := str(found.get("ataque_1_puno_%d" % i, ""))
		variants_ok = variants_ok and text.contains("Puño %d" % i) and text.contains("sin audio")
	var bonus_text := str(found.get("ataque_1_cuatro_punos", ""))
	variants_ok = variants_ok and bonus_text.contains("Cuatro puños") and bonus_text.contains("sin audio")
	print("AUDIO STUDIO UI twelve named empty slots: ", variants_ok)
	var cin_ok := cinema_found.size()==3 and str(cinema_found.get("cinematic_1","")).contains("Entrada especial") and str(cinema_found.get("cinematic_1","")).contains("sin audio") and str(cinema_found.get("cinematic_2","")).contains("Toma heredada") and str(cinema_found.get("cinematic_2","")).contains("sin audio") and cinema_found.has("cinematic_4") and not cinema_found.has("cinematic_3")
	print("AUDIO STUDIO UI named cinematic audio slots: ", cin_ok)
	get_tree().quit(0 if ok and variants_ok and cin_ok else 1)

func _button(text: String, callable: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 38
	b.pressed.connect(callable)
	return b

func _label(text: String, size: int = 15, color: Color = Color("#e3f5f4")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	return l

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#142b32")
	style.border_color = Color("#31525c")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	style.content_margin_left = 14
	style.content_margin_right = 14
	p.add_theme_stylebox_override("panel",style)
	return p

func _build() -> void:
	var wrap := MarginContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		wrap.add_theme_constant_override("margin_"+side,20)
	add_child(wrap)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation",12)
	wrap.add_child(root)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation",10)
	root.add_child(h)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(heading)
	heading.add_child(_label("FIGHT CLASH  /  AUDIO STUDIO",23,Color("#72ecd3")))
	heading.add_child(_label("Editor local · sin navegador, conexiones ni ejecución de HTML",13,Color("#a7c5cd")))
	h.add_child(_button("Abrir archivo…",_choose_open))
	save_button = _button("Guardar proyecto",_choose_save)
	h.add_child(save_button)
	export_button = _button("Exportar .CHA",_choose_export)
	export_button.modulate = Color("#88ffe1")
	h.add_child(export_button)
	var head_panel := _panel()
	root.add_child(head_panel)
	var person := HBoxContainer.new()
	person.add_theme_constant_override("separation",16)
	head_panel.add_child(person)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(80,80)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	person.add_child(portrait)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	person.add_child(names)
	title = _label("Abre un personaje",26)
	names.add_child(title)
	info = _label("Selecciona un editor HTML guardado, .CHA, .ZIP o .FCAUDIO.",14,Color("#aec7d1"))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(info)
	var cols := HSplitContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.split_offset = 460
	root.add_child(cols)
	var left_panel := _panel()
	left_panel.custom_minimum_size.x = 395
	cols.add_child(left_panel)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation",10)
	left_panel.add_child(left)
	left.add_child(_label("1  ·  Elige una fase y un evento",18,Color("#8bf6dc")))
	var phase_row := HBoxContainer.new()
	left.add_child(phase_row)
	mode = OptionButton.new()
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode.item_selected.connect(_phase_selected)
	phase_row.add_child(mode)
	filters = OptionButton.new()
	for name in ["Todos","Con sonido","Sin sonido","Heredados"]:
		filters.add_item(name)
	filters.item_selected.connect(func(_i): _refresh_events())
	phase_row.add_child(filters)
	events = ItemList.new()
	events.size_flags_vertical = Control.SIZE_EXPAND_FILL
	events.item_selected.connect(_event_selected)
	left.add_child(events)
	var right_panel := _panel()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right_panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation",11)
	right_panel.add_child(right)
	right.add_child(_label("2  ·  Escucha y personaliza",18,Color("#8bf6dc")))
	detail = _label("Selecciona un evento",22)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(detail)
	reference = _label("Puedes añadir hasta 8 variantes por evento. El motor utiliza una al azar.",14,Color("#a7c5cd"))
	reference.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(reference)
	variants = ItemList.new()
	variants.size_flags_vertical = Control.SIZE_EXPAND_FILL
	variants.custom_minimum_size.y = 130
	variants.item_selected.connect(func(_i): _refresh_controls())
	variants.item_activated.connect(func(_i): _play())
	right.add_child(variants)
	var controls := HBoxContainer.new()
	right.add_child(controls)
	play_button = _button("▶ Escuchar",_play)
	controls.add_child(play_button)
	controls.add_child(_button("■ Detener",func(): player.stop()))
	remove_button = _button("Quitar variante",_remove)
	controls.add_child(remove_button)
	var edits := HBoxContainer.new()
	right.add_child(edits)
	replace_button = _button("Reemplazar evento…",func(): _choose_audio(false))
	edits.add_child(replace_button)
	add_button = _button("Añadir variante…",func(): _choose_audio(true))
	edits.add_child(add_button)
	restore_button = _button("Restaurar evento",_restore)
	right.add_child(restore_button)
	var help := _label("WAV PCM 16 bits (8–48 kHz, mono/estéreo), OGG Vorbis y MP3. Los audios nuevos se comprueban con el decodificador del motor. Las otras partes del personaje no se editan.",13,Color("#a7c5cd"))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(help)
	status = _label("3  ·  Guarda .FCAUDIO para seguir después o exporta .CHA para jugar.",14,Color("#8ef4cb"))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	player = AudioStreamPlayer.new()
	add_child(player)
	chooser = FileDialog.new()
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.use_native_dialog = true
	chooser.file_selected.connect(_file_selected)
	add_child(chooser)
	confirm_open = ConfirmationDialog.new()
	confirm_open.title = "Cambios sin guardar"
	confirm_open.dialog_text = "¿Abrir otro personaje y descartar los cambios no guardados?"
	confirm_open.confirmed.connect(func(): _open(pending_path))
	add_child(confirm_open)
	confirm_close = ConfirmationDialog.new()
	confirm_close.title = "Cambios sin guardar"
	confirm_close.dialog_text = "¿Cerrar sin guardar el proyecto? Tus cambios actuales no se conservarán."
	confirm_close.ok_button_text = "Cerrar sin guardar"
	confirm_close.confirmed.connect(func(): get_tree().quit())
	add_child(confirm_close)
	_refresh_controls()

func _report(text: String, is_error: bool = false) -> void:
	status.text = text
	status.add_theme_color_override("font_color",Color("#ffb6aa") if is_error else Color("#8ef4cb"))

func _dialog(action: String, filters_list: PackedStringArray, save: bool = false, name: String = "") -> void:
	pending = action
	chooser.clear_filters()
	for f in filters_list:
		chooser.add_filter(f)
	chooser.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	if name != "": chooser.current_file = name
	chooser.popup_centered_ratio(0.75)

func _choose_open() -> void:
	_dialog("open",PackedStringArray(["*.html, *.HTML, *.htm; Editores HTML guardados","*.cha, *.CHA, *.zip, *.ZIP; Personajes","*.fcaudio, *.FCAUDIO; Proyecto de audio"]))

func _choose_save() -> void:
	if loaded: _dialog("save",PackedStringArray(["*.fcaudio; Proyecto de audio"] ),true,_stem()+".fcaudio")

func _choose_export() -> void:
	if loaded: _dialog("export",PackedStringArray(["*.CHA; Personaje Fight Clash"]),true,_stem()+".CHA")

func _choose_audio(add: bool) -> void:
	if loaded and selected_event != "":
		_dialog("add" if add else "replace",PackedStringArray(["*.wav, *.WAV, *.ogg, *.OGG, *.mp3, *.MP3; Audio"]))

func _stem() -> String:
	var s := str(doc.manifest.get("id","personaje"))
	var rx := RegEx.new()
	rx.compile("[^A-Za-z0-9_-]")
	s = rx.sub(s,"_",true)
	return (s if not s.is_empty() else "personaje")+"_audio"

func _file_selected(path: String) -> void:
	match pending:
		"open":
			_request_open(path)
		"save","export":
			var ext := ".fcaudio" if pending == "save" else ".CHA"
			if path.get_extension().to_lower() != ext.substr(1).to_lower(): path += ext
			_report("Guardando y verificando…")
			if doc.save_package(path):
				if pending == "save": dirty = false
				_report("Guardado: "+path)
				_refresh_controls()
			else: _report(doc.error,true)
		"add","replace":
			if doc.edit_file(selected_phase,selected_event,path,pending=="add"):
				dirty = true
				_refresh_events()
				_report("Audio actualizado. Guarda el proyecto o exporta el personaje.")
			else: _report(doc.error,true)

func _files_dropped(paths: PackedStringArray) -> void:
	if paths.size() == 1: _request_open(paths[0])

func _request_open(path: String) -> void:
	if dirty:
		pending_path = path
		confirm_open.popup_centered()
	else: _open(path)

func _open(path: String) -> void:
	player.stop()
	_report("Leyendo el archivo de forma segura…")
	if not doc.open_document(path):
		_report(doc.error,true)
		return
	loaded = true
	dirty = doc.changed
	filename = path
	title.text = str(doc.config.get("name",doc.manifest.get("name",doc.manifest.id)))+"   ·   "+str(doc.manifest.get("version",""))
	info.text = path.get_file()+"  |  "+str(doc.phase_count()+1)+" modos · "+str(doc.files.size())+" recursos"
	_load_portrait()
	mode.clear()
	mode.add_item("Base / general")
	for phase in doc.config.get("phases",[]):
		mode.add_item(str(phase.get("name",phase.get("id","Fase"))))
	mode.add_item("Música")
	mode.select(0)
	filters.select(0)
	selected_event = ""
	selected_phase = -1
	_refresh_events()
	_report("Personaje abierto correctamente. El HTML no se ejecutó.")

func _load_portrait() -> void:
	portrait.texture = null
	var path := str(doc.config.get("portrait",""))
	if not doc.safe_path(path) or not doc.files.has(doc.prefix+path):
		return
	var image := Image.new()
	var bytes: PackedByteArray = doc.files[doc.prefix+path]
	if bytes.size() > 8*1024*1024: return
	# Optional untrusted portrait: inspect PNG dimensions before decoding.
	if path.get_extension().to_lower() != "png" or bytes.size() < 24 or bytes.slice(0,8) != PackedByteArray([137,80,78,71,13,10,26,10]): return
	var width := (int(bytes[16])<<24)|(int(bytes[17])<<16)|(int(bytes[18])<<8)|int(bytes[19])
	var height := (int(bytes[20])<<24)|(int(bytes[21])<<16)|(int(bytes[22])<<8)|int(bytes[23])
	if width<1 or height<1 or width>2048 or height>2048: return
	var result := image.load_png_from_buffer(bytes)
	if result == OK:
		if image.get_width()>512 or image.get_height()>512:
			var factor := 512.0/float(maxi(image.get_width(),image.get_height()))
			image.resize(maxi(1,int(image.get_width()*factor)),maxi(1,int(image.get_height()*factor)))
		portrait.texture = ImageTexture.create_from_image(image)

func _phase_selected(index: int) -> void:
	selected_phase = index-1 if index <= doc.phase_count() else -1
	selected_event = ""
	_refresh_events()

func _event_label(event: String) -> String:
	if event in Archive.VARIANT_EVENTS:
		return "Ataque específico · " + str(doc.variant_labels(selected_phase).get(event, event))
	if event in Archive.CINEMATIC_EVENTS:
		return "Cinemática · " + str(doc.cinematic_labels(selected_phase).get(event, event))
	var label: String = LABELS.get(event,event)
	var move := event.trim_suffix("_hit")
	if move in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var slots: Dictionary = doc.config.get("slots",{})
		var phase: Dictionary = doc.config.phases[selected_phase] if selected_phase>=0 else {}
		var path := str(phase.get("slots",{}).get(move,slots.get(move,"")))
		if doc.files.has(doc.prefix+path):
			var data = JSON.parse_string(doc.files[doc.prefix+path].get_string_from_utf8())
			if data is Dictionary:
				label += " · "+str(data.get("name",""))
	return label

func _refresh_events() -> void:
	if not loaded: return
	player.stop()
	events.clear()
	var music := mode.selected == doc.phase_count()+1
	var keys: Array = ["music"] if music else Archive.EVENTS + doc.variant_labels(selected_phase).keys() + doc.cinematic_labels(selected_phase).keys()
	for key in keys:
		var own: Array = doc.own_refs(selected_phase,key)
		var effective: Array = doc.refs(selected_phase,key)
		if filters.selected==1 and effective.is_empty(): continue
		if filters.selected==2 and not effective.is_empty(): continue
		if filters.selected==3 and (not own.is_empty() or effective.is_empty()): continue
		var suffix := " · sin audio" if effective.is_empty() else (" · heredado" if own.is_empty() else " · %d" % own.size())
		var i := events.add_item(_event_label(key)+suffix)
		events.set_item_metadata(i,key)
		if key == selected_event: events.select(i)
	if events.item_count>0 and events.get_selected_items().is_empty(): events.select(0)
	if not events.get_selected_items().is_empty():
		_event_selected(events.get_selected_items()[0])
	else:
		selected_event=""
		variants.clear()
		detail.text="Sin eventos para este filtro."
		reference.text=""
		_refresh_controls()

func _event_selected(index: int) -> void:
	selected_event = str(events.get_item_metadata(index))
	player.stop()
	variants.clear()
	var own: Array = doc.own_refs(selected_phase,selected_event)
	var effective: Array = doc.refs(selected_phase,selected_event)
	detail.text = _event_label(selected_event)
	reference.text = "Evento: "+selected_event+" · "+("heredado de la forma base" if own.is_empty() and not effective.is_empty() else ("sin audio" if effective.is_empty() else "%d variante(s) propia(s)" % own.size()))
	for path in effective:
		var i := variants.add_item(path)
		variants.set_item_metadata(i,path)
	if variants.item_count>0: variants.select(0)
	_refresh_controls()

func _refresh_controls() -> void:
	save_button.disabled = not loaded
	export_button.disabled = not loaded
	mode.disabled = not loaded
	filters.disabled = not loaded
	var has_event := loaded and selected_event!=""
	var has_variant := has_event and not variants.get_selected_items().is_empty()
	play_button.disabled = not has_variant
	replace_button.disabled = not has_event
	add_button.disabled = not has_event or selected_event == "music" or (has_event and doc.refs(selected_phase,selected_event).size() >= 8)
	remove_button.disabled = not has_variant or (has_event and doc.own_refs(selected_phase,selected_event).is_empty())
	restore_button.disabled = not has_event
	if has_event and selected_phase>=0 and not doc.own_refs(selected_phase,selected_event).is_empty():
		remove_button.text="Quitar variante / heredar"
	else: remove_button.text="Quitar variante"

func _play() -> void:
	if variants.get_selected_items().is_empty(): return
	var path := str(variants.get_item_metadata(variants.get_selected_items()[0]))
	var stream: AudioStream = doc.audio_for(path)
	if stream == null:
		_report("No se pudo decodificar: "+path,true)
		return
	player.stop()
	player.stream = stream
	player.play()
	_report("Reproduciendo: "+path.get_file())

func _remove() -> void:
	if variants.get_selected_items().is_empty(): return
	if doc.remove_variant(selected_phase,selected_event,variants.get_selected_items()[0]):
		dirty=true
		_refresh_events()
		_report("Variante quitada. Si una fase queda vacía, hereda el sonido base.")
	else: _report(doc.error,true)

func _restore() -> void:
	doc.restore_event(selected_phase,selected_event)
	dirty=true
	_refresh_events()
	_report("Evento restaurado a como estaba al abrir el archivo.")
