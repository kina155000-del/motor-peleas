extends Control
## Five pages, deliberately optional. The same view can be opened safely inside
## a paused match; only the standalone view can go to training or remapping.
const Bindings = preload("res://scripts/tutorial_bindings.gd")
const PAGE_NAMES := ["ELIGE Y EMPIEZA","MOVIMIENTO Y PUNTERÍA","ATAQUES Y SUPER","DEFENSA Y VUELO","PRACTICA A TU RITMO"]
const ATLAS := preload("res://assets/ui/tutorial/icons.png")
const GOLD := Color("#ffd166")
const TEXT := Color("#e6e9f4")
const MUTED := Color("#aab3c9")
static var resume_page := -1
static var resume_style := ""
static var resume_player := 1
var page := 0
var style := "keyboard"
var player := 1
var embedded := false
var close_callback: Callable
var leaving := false
var metadata: Dictionary = {}
var content: GridContainer
var heading: Label
var note: Label
var count: Label
var device_btn: Button
var player_btn: Button
var back_btn: Button
var prev_btn: Button
var next_btn: Button
var practice_btn: Button
var remap_btn: Button
var shown_tokens: Array = []
var _last_joy := -1
var _glyph_nodes: Array[Control] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Game.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	style = Bindings.default_style()
	if not embedded and resume_page >= 0:
		page = resume_page
		style = resume_style
		player = resume_player
		resume_page = -1
	if not embedded:
		Controls.rebuild()
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/tutorial/icons.json"))
	if data is Dictionary:
		metadata = data
	add_child(UI.make_bg(Color("#090c15")))
	var margin := UI.make_screen_margin(24)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",10)
	margin.add_child(outer)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation",14)
	outer.add_child(top)
	top.add_child(UI.brand_mark(49))
	var title := UI.make_label("GUÍA DE COMBATE",34,GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	count = UI.make_label("",22,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	top.add_child(count)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation",10)
	outer.add_child(filters)
	device_btn = UI.make_button("",_cycle_device,Vector2(295,46))
	player_btn = UI.make_button("",_cycle_player,Vector2(150,46))
	filters.add_child(device_btn)
	filters.add_child(player_btn)
	var hint := UI.make_label("Pulsa el selector de dispositivo o jugador para cambiar la vista.",17,MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	filters.add_child(hint)
	heading = UI.make_label("",26,Color.WHITE)
	outer.add_child(heading)
	note = UI.make_label("",16,MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(note)
	content = GridContainer.new()
	content.columns = 2
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("h_separation",12)
	content.add_theme_constant_override("v_separation",12)
	outer.add_child(content)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",8)
	outer.add_child(footer)
	back_btn = UI.back_button(go_back,"Volver",Vector2(132,48))
	prev_btn = UI.make_button("◀ Anterior",func(): _set_page(page-1),Vector2(152,48))
	next_btn = UI.primary(UI.make_button("Siguiente ▶",func(): _set_page(page+1),Vector2(158,48)))
	practice_btn = UI.make_button("Practicar",_practice,Vector2(165,48))
	remap_btn = UI.make_button("Configurar / probar",_remap,Vector2(240,48))
	for b in [back_btn,prev_btn,next_btn,practice_btn,remap_btn]:
		footer.add_child(b)
	practice_btn.visible = not embedded
	remap_btn.visible = not embedded
	_refresh()
	device_btn.grab_focus()

func is_embedded_tutorial() -> bool:
	return embedded

func _cycle_device() -> void:
	style = Bindings.STYLES[posmod(Bindings.STYLES.find(style)+1,Bindings.STYLES.size())]
	_refresh()

func _cycle_player() -> void:
	player = 3-player
	_refresh()

func _set_page(value: int) -> void:
	page = clampi(value,0,PAGE_NAMES.size()-1)
	_refresh()

func _a(actions: Array) -> Array:
	return Bindings.action_tokens(player,actions,style)

func _s(use: String) -> Array:
	return Bindings.selector_tokens(player,use,style)

func _card(title: String, desc: String, tokens: Array, badge: String = "") -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",UI._box(Color("#171d2b"),Color("#455069"),12,1,false))
	content.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",4)
	panel.add_child(box)
	var heading_row := HBoxContainer.new()
	box.add_child(heading_row)
	var name := UI.make_label(title,23,GOLD)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_row.add_child(name)
	if not badge.is_empty():
		heading_row.add_child(UI.make_label(badge,14,MUTED,HORIZONTAL_ALIGNMENT_RIGHT))
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation",6)
	box.add_child(icons)
	# At most six in a row. Every fallback is text-labelled; the real
	# bindings still appear if the remap produces extra aliases.
	for token in tokens:
		icons.add_child(_glyph(token))
		shown_tokens.append(token)
	if tokens.is_empty():
		icons.hide()
	var details := UI.make_label(desc,17,TEXT)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(details)

func _glyph(token: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",1)
	var id := str(token.get("icon",""))
	var txt := str(token.get("label",""))
	var entry = metadata.get(id,[])
	var width := 64.0
	if entry is Array and entry.size()==4:
		var tex := AtlasTexture.new()
		tex.atlas = ATLAS
		tex.region = Rect2(entry[0],entry[1],entry[2],entry[3])
		tex.filter_clip = true
		var pic := TextureRect.new()
		pic.texture = tex
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		width = clampf(float(entry[2])*2.1,48.0,105.0)
		pic.custom_minimum_size = Vector2(width,42)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pic)
	else:
		var keycap := PanelContainer.new()
		keycap.add_theme_stylebox_override("panel",UI._box(Color("#30394c"),Color("#72819d"),6,1,false))
		var text := UI.make_label(txt,15,Color.WHITE,HORIZONTAL_ALIGNMENT_CENTER)
		# Text fallbacks stand in for keys absent from the atlas: never truncate
		# Av Pág, the numpad, Options or a custom remapped key.
		width = maxf(64.0,text.get_minimum_size().x+34.0)
		keycap.custom_minimum_size = Vector2(width,42)
		keycap.add_child(text)
		box.add_child(keycap)
	var label := UI.make_label(txt,14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	# A glyph's original pixel dimensions must never dictate caption width.
	# Keep names such as Triángulo/Cuadrado on one line at TV distance.
	label.custom_minimum_size.x = maxf(width,label.get_minimum_size().x+8.0)
	box.add_child(label)
	box.set_meta("tutorial_token",token)
	_glyph_nodes.append(box)
	return box

func _accept_description() -> String:
	match style:
		"keyboard": return "ENTER o la tecla del ataque 1 te dejan listo. ESC o la tecla del ataque 2 vuelven o cancelan."
		"ps": return "Cruz te deja listo. Círculo vuelve o cancela la selección."
		"tv": return "OK / centro te deja listo. Atrás vuelve o cancela la selección."
	return "A te deja listo. B vuelve o cancela la selección."

func _refresh() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	shown_tokens.clear()
	_glyph_nodes.clear()
	device_btn.text = "◀  "+str(Bindings.STYLE_NAMES[style])+"  ▶"
	player_btn.text = "JUGADOR %d" % player
	count.text = "%02d / %02d" % [page+1,PAGE_NAMES.size()]
	heading.text = PAGE_NAMES[page]
	note.text = "Las teclas y botones de combate se leen de tu configuración. Los menús tienen sus propios atajos."
	if style=="tv":
		note.text = "El control remoto sirve para navegar y confirmar. Para combatir conecta un mando; los ejemplos de combate muestran un mando Xbox."
	match page:
		0:
			_card("Elige a tu luchador","Usa las direcciones para recorrer el plantel. En versus, pulsa un botón en cada mando para asignar J1 y J2.",_s("move"),"SELECTOR")
			_card("Personaliza","Abre los ajustes de skin, color y fase. También puedes bajar desde la última fila del plantel.",_s("options"))
			_card("Confirma o vuelve",_accept_description(),_s("accept"))
			_card("Abre el menú central","Desde aquí cambia modo o mapa y elige PELEAR. En pantalla táctil selecciona directamente el botón.",_s("menu"))
		1:
			_card("Camina y cambia de dirección","Mantén izquierda o derecha. El stick izquierdo y la cruceta comparten las direcciones disponibles.",_a(["left","right"]))
			_card("Salto","Pulsa salto; puedes dar un segundo salto si el luchador lo permite. Dos toques rápidos arriba también saltan.",_a(["jump","up"]))
			_card("Impulso (dash)","Pulsa dash o da dos toques rápidos hacia un lado. Sirve para acercarte o esquivar.",_a(["dash","left","right"]))
			_card("Apunta técnicas","Stick derecho apunta sin mover al personaje. Con teclado, combina arriba/abajo con izquierda/derecha.",_a(["up","down"]) if style=="keyboard" else _a(["aim_left","aim_right","aim_up","aim_down"]))
		2:
			_card("Ataque 1","Prueba la técnica principal de tu personaje. El alcance, coste y efectos dependen de su repertorio.",_a(["a1"]),"01")
			_card("Ataque 2","Segunda habilidad. Algunas, como ciertos rayos, permiten mantener la pulsación para continuar.",_a(["a2"]),"02")
			_card("Ataque 3","Tercera habilidad. Usa el movimiento y el apuntado cuando la técnica lo permita.",_a(["a3"]),"03")
			_card("SUPER / Ulti","Cuando el indicador de ulti esté listo, pulsa su botón. Algunos personajes cambian de fase o hacen una cinemática.",_a(["ulti"]),"★")
		3:
			_card("Escudo","Mantén el botón de defensa; vigila la barra de escudo. También puedes tocar abajo dos veces y mantener la segunda pulsación.",_a(["shield","down"]))
			_card("Vuela si tu personaje puede","Pulsa salto tres veces rápidamente (en menos de 0,75 s) para iniciar el vuelo de personajes compatibles.",_a(["jump"]))
			_card("Muévete en vuelo","Mantén las direcciones para desplazarte en el aire. Los luchadores voladores pueden mantener su escudo en vuelo activo.",_a(["up","down","left","right"]))
			_card("Regresa al suelo","Pulsa abajo tres veces rápidamente para salir del vuelo. Los personajes sin vuelo conservan el salto y la caída normales.",_a(["down"]))
		4:
			_card("Lee el HUD","La barra de vida indica cuánto resistes; la barra de escudo se consume al defender y el indicador de ulti avisa cuando puedes usarla.",[])
			_card("Pausa y vuelve al combate","Usa la acción de pausa asignada. En el menú puedes continuar, reiniciar o cambiar de personaje.",_a(["pause"]))
			_card("Practica sin presión","El modo Entrenamiento usa un rival de práctica. Elige tus personajes en el selector y prueba ataques, defensa y movimiento.",[])
			_card("Cambia y prueba controles","En Configuración → Controles puedes reasignar teclas y botones para ambos jugadores. El probador muestra qué entrada detecta el motor.",[])
	prev_btn.disabled = page==0
	next_btn.disabled = page==PAGE_NAMES.size()-1
	UI.wire_focus_navigation(self)
	var focus := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focus) or not is_ancestor_of(focus) or (focus is BaseButton and focus.disabled):
		(prev_btn if page>0 else device_btn).grab_focus()

func _practice() -> void:
	if embedded or leaving:
		return
	leaving = true
	Game.mode = "training"
	Game.goto("select")

func _remap() -> void:
	if embedded or leaving:
		return
	leaving = true
	resume_page = page
	resume_style = style
	resume_player = player
	Game.return_to = "tutorial"
	Game.goto("controls")

func go_back() -> void:
	if leaving:
		return
	leaving = true
	if embedded and close_callback.is_valid():
		close_callback.call()
	else:
		Game.goto("select")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		Controls.note_ui_cancel(event)
		get_viewport().set_input_as_handled()
		go_back()


func _input(event:InputEvent)->void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_last_joy=event.device

func _process(_delta:float)->void:
	if not is_instance_valid(content):
		return
	for glyph in _glyph_nodes:
		if is_instance_valid(glyph):
			Bindings.show_pressed(glyph,Bindings.token_pressed(glyph.get_meta("tutorial_token"),_last_joy))
