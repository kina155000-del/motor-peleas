extends Node
const Bindings = preload("res://scripts/tutorial_bindings.gd")
var checks := 0
var fails := 0
var main

func check(name: String, ok: bool) -> void:
	checks += 1
	print("TUTORIAL ",name,": ",ok)
	if not ok:
		fails += 1

func wait_screen(name: String, ms: int = 15000) -> bool:
	var end := Time.get_ticks_msec()+ms
	while (main.current_name != name or main._transitioning) and Time.get_ticks_msec()<end:
		await get_tree().process_frame
	return main.current_name==name and not main._transitioning

func find_button(root: Node, caption: String) -> Button:
	if root is Button and root.text==caption:
		return root
	for child in root.get_children():
		var button := find_button(child,caption)
		if button != null:
			return button
	return null

func frames(n:int=3) -> void:
	for i in range(n):
		await get_tree().process_frame

func press_key(code:int) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code as Key
		event.physical_keycode=code as Key
		event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().physics_frame
		await frames(2)

func pad_button(code: JoyButton) -> void:
	for pressed in [true,false]:
		var event := InputEventJoypadButton.new()
		event.device=3
		event.button_index=code
		event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().physics_frame
		await frames(2)

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	# Headless DisplayServer reports a 64x64 fake physical window. CanvasItems
	# then quantizes font metrics threefold, unlike a real desktop window.
	# Normalize just the test's raster dimensions to the actual 720p design.
	if DisplayServer.get_name()=="headless" and get_window().size.x<320:
		get_window().content_scale_size=Vector2i(1280,720)
		get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	Game.mode="versus"
	Game.show_vs_intro=false
	Game.music_volume=0
	Game.sfx_volume=0
	Game.voice_volume=0
	Controls.reset_player(1)
	Controls.reset_player(2)
	Controls.rebuild()
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if Game.deferred_startup():
		main._begin_catalog()
	check("main selector starts",await wait_screen("select",25000))
	if main.current_name!="select":
		get_tree().quit(1)
		return
	var actual = main.current
	check("existing Cómo jugar entry",actual._menu_ids().has("help"))
	Game.goto("tutorial")
	check("reference guide opens",await wait_screen("tutorial"))
	if main.current_name!="tutorial":
		get_tree().quit(1)
		return
	var tutorial = main.current
	await frames(3)
	check("five pages and actual atlas",tutorial.PAGE_NAMES.size()==5 and tutorial.metadata.size()>=50)
	check("focus inside tutorial",tutorial.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	var atlas = tutorial.ATLAS
	var good_rects := true
	for v in tutorial.metadata.values():
		if not v is Array or v.size()!=4 or v[0]<0 or v[1]<0 or v[0]+v[2]>atlas.get_width() or v[1]+v[3]>atlas.get_height():
			good_rects=false
	check("all atlas regions inside texture",good_rects)
	var fit := true
	for style in Bindings.STYLES:
		tutorial.style=style
		for p in [1,2]:
			tutorial.player=p
			for page in range(5):
				tutorial._set_page(page)
				await frames(2)
				if tutorial.content.get_child_count()!=4 or tutorial.content.get_global_rect().end.x>get_viewport().get_visible_rect().size.x+1 or tutorial.content.get_global_rect().end.y>get_viewport().get_visible_rect().size.y+1:
					fit=false
					print("LAYOUT ",style," ",p," ",page," ",tutorial.content.get_global_rect())
				for token in tutorial.shown_tokens:
					if token.get("label","").is_empty() or (not str(token.get("icon","")).is_empty() and not tutorial.metadata.has(token.icon)):
						fit=false
	check("40 style/player/page layouts and labels",fit)
	tutorial.style="keyboard"; tutorial.player=1; tutorial._set_page(2)
	await frames()
	check("actual J default attack1",Bindings.action_tokens(1,["a1"],"keyboard").any(func(t):return t.label=="J"))
	Controls.assign_binding(1,"a1","key",KEY_F)
	Controls.assign_binding(1,"a1","joy",JOY_BUTTON_RIGHT_STICK)
	Controls.rebuild()
	tutorial._refresh()
	check("remap shows F rather than J",Bindings.action_tokens(1,["a1"],"keyboard").any(func(t):return t.label=="F") and not Bindings.action_tokens(1,["a1"],"keyboard").any(func(t):return t.label=="J"))
	check("remapped pad shows R3",Bindings.action_tokens(1,["a1"],"ps").any(func(t):return t.label=="R3 (clic)"))
	check("P2 numpad fallback included",Bindings.action_tokens(2,["a1"],"keyboard").size()>=2)
	check("guard analog trigger included",Bindings.action_tokens(1,["shield"],"xbox").any(func(t):return t.label=="LT"))
	check("glyph nearest filter",tutorial.content.find_children("*","TextureRect",true,false).any(func(n):return n.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST and n.texture is AtlasTexture))
	tutorial.style="tv"; tutorial._refresh()
	# Physical pad events, including signed axes: each glyph should respond
	# only to its exact input, not every alias of the same action.
	var right:=Bindings.axis_token(JOY_AXIS_LEFT_X,"xbox",1.0,3)
	var left:=Bindings.axis_token(JOY_AXIS_LEFT_X,"xbox",-1.0,3)
	var e:=InputEventJoypadMotion.new()
	e.device=3;e.axis=JOY_AXIS_LEFT_X;e.axis_value=-0.9
	Input.parse_input_event(e);Input.flush_buffered_events();await frames()
	check("signed axis highlights left only",Bindings.token_pressed(left,3) and not Bindings.token_pressed(right,3))
	e=InputEventJoypadMotion.new();e.device=3;e.axis=JOY_AXIS_LEFT_X;e.axis_value=0
	Input.parse_input_event(e);Input.flush_buffered_events();await frames()
	check("axis neutral releases both icons",not Bindings.token_pressed(left,3) and not Bindings.token_pressed(right,3))
	check("TV remote distinction",tutorial.note.text.contains("control remoto sirve para navegar") and tutorial.note.text.contains("conecta un mando"))
	tutorial.next_btn.grab_focus()
	await frames(3)
	await press_key(KEY_ENTER)
	check("keyboard focus accepts next",tutorial.page==3)
	tutorial.prev_btn.grab_focus()
	await frames()
	await pad_button(JOY_BUTTON_A)
	check("gamepad A activates previous",tutorial.page==2)
	tutorial.next_btn.grab_focus()
	await frames()
	await pad_button(JOY_BUTTON_A)
	check("gamepad A activates next",tutorial.page==3)
	tutorial.remap_btn.pressed.emit()
	check("direct existing control tester",await wait_screen("controls"))
	main.current.go_back()
	check("returns to same tutorial page after remap",await wait_screen("tutorial") and main.current.page==3)
	tutorial=main.current
	tutorial.back_btn.pressed.emit()
	check("back returns real selector",await wait_screen("select"))
	Game.goto("tutorial")
	check("can reopen optional tutorial",await wait_screen("tutorial"))
	main.current.practice_btn.pressed.emit()
	check("practice uses existing training selector",await wait_screen("select") and Game.mode=="training")
	main.current._press_item("fight")
	check("practice uses real training battle",await wait_screen("fight",90000))
	if main.current_name=="fight":
		var fight = main.current
		fight.phase="fight"
		fight._toggle_pause()
		check("pause menu remains available",get_tree().paused and is_instance_valid(fight.overlay))
		var button := find_button(fight.overlay,"Cómo jugar")
		check("in battle tutorial entry",button!=null)
		if button!=null:
			var health:float=fight.f1.health
			var position:Vector2=fight.f1.pos
			button.pressed.emit()
			await frames()
			check("embedded tutorial keeps match paused",get_tree().paused and fight.overlay.is_embedded_tutorial() and not fight.overlay.practice_btn.visible and not fight.overlay.remap_btn.visible)
			await pad_button(JOY_BUTTON_B)
			await frames()
			check("Back returns pause without losing match",get_tree().paused and find_button(fight.overlay,"Continuar")!=null and fight.f1.health==health and fight.f1.pos==position)
			fight._resume()
			check("resume unpauses same fight",not get_tree().paused and fight.overlay==null)
	print("TUTORIAL TOTAL %d FAILS %d"%[checks,fails])
	get_tree().quit(0 if fails==0 else 1)
