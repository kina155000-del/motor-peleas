extends Node
## Gestor de pantallas. Cada pantalla se construye por código.

const SCREENS := {
	"select": "res://scripts/select_screen.gd",
	"controls": "res://scripts/controls_screen.gd",
	"tutorial": "res://scripts/tutorial_screen.gd",
	"mods": "res://scripts/mods_screen.gd",
	"updates": "res://scripts/repo_updates_screen.gd",
	"engine_updates": "res://scripts/engine_updates_screen.gd",
	"settings": "res://scripts/settings_screen.gd",
	"config": "res://scripts/config_screen.gd",
	"fight": "res://scripts/fight_screen.gd",
}

var current = null
var current_name := ""
var _transition_layer: CanvasLayer
var _transition_rect: ColorRect
var _transitioning := false
var _boot_overlay: Control
var _boot_label: Label
var _boot_bar: ProgressBar
var _boot_start_btn: Button
var _boot_exit_btn: Button
var _boot_started := false
var _ai_gate := false
signal ai_gate_finished
var _boot_open_msec := 0
var startup_complete := false
var _ui_back_serial := 0


func _ready() -> void:
	if await EngineUpdates.finish_desktop_update():
		return
	Game.main = self
	get_tree().set_auto_accept_quit(false)
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = 100
	add_child(_transition_layer)
	_transition_rect = ColorRect.new()
	_transition_rect.color = Color(0.025, 0.035, 0.07, 0.0)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_layer.add_child(_transition_rect)
	if Game.deferred_startup():
		# The engine's first frame shows an actual operable menu (A/Enter or
		# touch). No catalog archive, index, portrait or IA memory is opened
		# until the player chooses Jugar. Loading screens never use a fake %-timer.
		_show_boot_screen(true)
	else:
		show_screen("select")
		startup_complete = true
		RepoUpdates.schedule_auto_check()
		EngineUpdates.schedule_auto_check()


func _show_boot_screen(landing: bool = false) -> void:
	_boot_overlay = Control.new()
	_boot_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_overlay.theme = Game.ui_theme
	_boot_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_boot_overlay)
	_boot_overlay.add_child(UI.make_bg(Color("#080d19")))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_overlay.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 20)
	center.add_child(box)
	var brand := HBoxContainer.new()
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	brand.add_theme_constant_override("separation", 14)
	box.add_child(brand)
	brand.add_child(UI.brand_mark(82))
	var brand_name := UI.make_label("FIGHT CLASH", 56, Color("#fff4d8"), HORIZONTAL_ALIGNMENT_CENTER)
	brand_name.add_theme_color_override("font_outline_color", Color("#0d0d0d"))
	brand_name.add_theme_constant_override("outline_size", 4)
	brand.add_child(brand_name)
	_boot_label = UI.make_label("El motor está listo." if landing else "Preparando inteligencia artificial…", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_boot_label)
	_boot_bar = ProgressBar.new()
	_boot_bar.custom_minimum_size.y = 24
	_boot_bar.show_percentage = true
	_boot_bar.visible = not landing
	box.add_child(_boot_bar)
	_boot_start_btn = null
	_boot_exit_btn = null
	if landing:
		box.add_child(UI.make_label("Abre el repertorio para jugar. No se necesita Internet.", 18, UI.C_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
		_boot_start_btn = UI.primary(UI.make_button("JUGAR", _begin_catalog, Vector2(320, 70)))
		box.add_child(_boot_start_btn)
		_boot_exit_btn = UI.back_button(func(): get_tree().quit(), "SALIR", Vector2(320, 54))
		box.add_child(_boot_exit_btn)
		_boot_start_btn.grab_focus()
		UI.wire_focus_navigation(_boot_overlay)
		_boot_open_msec = Time.get_ticks_msec()


func _begin_catalog() -> void:
	if _boot_started or not is_instance_valid(_boot_overlay):
		return
	_boot_started = true
	_boot_start_btn.disabled = true
	_boot_start_btn.hide()
	_boot_label.text = "Preparando personajes…"
	_boot_bar.show()
	# Allow quit even if a malformed personal archive takes too long.
	_boot_exit_btn.grab_focus()
	UI.wire_focus_navigation(_boot_overlay)
	call_deferred("_boot_mobile")


func _finish_boot_overlay() -> void:
	if is_instance_valid(_boot_overlay):
		_boot_overlay.hide()
		_boot_overlay.queue_free()
	_boot_overlay = null
	_boot_start_btn = null
	_boot_exit_btn = null


func _boot_progress(message: String, done: int, total: int) -> void:
	_boot_label.text = message + (" · %d/%d" % [done, total] if total > 0 else "…")
	_boot_bar.max_value = maxi(1, total)
	_boot_bar.value = done


func _boot_mobile() -> void:
	# Two frames give the GPU a chance to show feedback after the button.
	await get_tree().process_frame
	await get_tree().process_frame
	await CharDB.reload_for_startup(_boot_progress)
	if CharDB.ids().is_empty():
		_boot_label.text = "No se pudo abrir el catálogo. Reintenta o sal."
		_boot_started = false
		_boot_start_btn.disabled = false
		_boot_start_btn.text = "REINTENTAR"
		_boot_start_btn.show()
		_boot_start_btn.grab_focus()
		UI.wire_focus_navigation(_boot_overlay)
		return
	_boot_progress("Abriendo el menú", 1, 1)
	await get_tree().process_frame
	_finish_boot_overlay()
	show_screen("select")
	startup_complete = true
	RepoUpdates.schedule_auto_check()
	EngineUpdates.schedule_auto_check()


## IA data is only required by the fight/tournament/settings screens.
## Never allow a match or write to local memory while old memories are being
## read: the gate is modal and restores the prior screen's input exactly.
func ensure_ai_ready() -> void:
	if _ai_gate:
		await ai_gate_finished
		return
	if AITraining.startup_ready:
		return
	_ai_gate = true
	var previous = current
	var previous_mode := Node.PROCESS_MODE_INHERIT
	if is_instance_valid(previous):
		previous_mode = previous.process_mode
		previous.process_mode = Node.PROCESS_MODE_DISABLED
	_show_boot_screen(false)
	await get_tree().process_frame
	await get_tree().process_frame
	await AITraining.initialize_for_startup(_boot_progress)
	_finish_boot_overlay()
	if is_instance_valid(previous) and previous == current:
		previous.process_mode = previous_mode
	_ai_gate = false
	ai_gate_finished.emit()


func _open_after_ai(screen: String) -> void:
	await ensure_ai_ready()
	show_screen(screen)


func show_screen(screen: String, tv_prepared: bool = false) -> void:
	if is_instance_valid(_boot_overlay):
		return
	if screen == "menu":
		screen = "select"      # la selección es la pantalla principal
	if not SCREENS.has(screen) or _transitioning:
		return
	if screen in ["fight", "settings"] and not AITraining.startup_ready and not (screen == "fight" and Game.tutorial_active):
		_open_after_ai(screen)
		return
	if screen == "fight" and not tv_prepared and current_name != "fight":
		var plan := CharDB.match_skin_plan([[Game.p1_id, Game.p1_skin, Game.p1_phase], [Game.p2_id, Game.p2_skin, Game.p2_phase]])
		# Show progress on mobile/TV, and on every platform when a future
		# transformation needs preparing. No roster-wide preload at startup.
		if Game.tv_performance_enabled() or plan.any(func(entry): return not entry.required):
			_prepare_tv_fight()
			return
	if current == null:
		_swap_screen(screen)
		return
	_transitioning = true
	var fade := create_tween()
	fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(_transition_rect, "color:a", 0.48, 0.16)
	fade.tween_callback(func(): _swap_screen(screen))
	fade.tween_property(_transition_rect, "color:a", 0.0, 0.24)
	fade.tween_callback(func(): _transitioning = false)


## Before a match, show real progress and prepare the selected fighters,
## their initial forms and bounded upcoming transformation skins. The fight
## retains those resources; no unrelated roster textures are loaded.
func _prepare_tv_fight() -> void:
	var previous = current
	var previous_mode := Node.PROCESS_MODE_INHERIT
	if is_instance_valid(previous):
		previous_mode = previous.process_mode
		previous.process_mode = Node.PROCESS_MODE_DISABLED
	_show_boot_screen(false)
	_boot_progress("Preparando combate", 0, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	var choices := [[Game.p1_id, Game.p1_skin, Game.p1_phase], [Game.p2_id, Game.p2_skin, Game.p2_phase]]
	CharDB.trim_cache([Game.p1_id, Game.p2_id])
	for entry in CharDB.match_skin_plan(choices):
		var label := ("Animaciones · " if entry.required else "Transformación · ") + str(entry.name)
		await CharDB.get_skin_res_incremental(entry.id, entry.skin, func(done: int, total: int): _boot_progress(label, done, total))
	var seen_audio := {}
	for choice in choices:
		var ch = CharDB.get_character(str(choice[0]))
		if ch == null or seen_audio.has(ch.id):
			continue
		seen_audio[ch.id] = true
		var audio_label := "Sonidos · %s" % ch.name
		await CharDB.get_sounds_incremental(ch.id, func(done: int, total: int): _boot_progress(audio_label, done, total))
	_boot_progress("Listo para combatir", 1, 1)
	await get_tree().process_frame
	_finish_boot_overlay()
	if is_instance_valid(previous) and previous == current:
		previous.process_mode = previous_mode
	show_screen("fight", true)


func _swap_screen(screen: String) -> void:
	if current != null:
		if current_name == "fight":
			# Revancha/torneo conserva el tema y su posición; el menú lo libera.
			current.keep_music_on_exit = screen == "fight"
		var leaving_fight := current_name == "fight" and screen != "fight"
		remove_child(current)
		current.queue_free()
		current = null
		if leaving_fight:
			CharDB.release_battle_resources()
	current_name = screen
	var script = load(SCREENS[screen])
	current = script.new()
	add_child(current)
	if screen == "select":
		Patch.confirm() # el juego abrió bien con el parche actual
	if screen not in ["select", "fight"]:
		call_deferred("_focus_screen_entry", current)


## Cada pantalla abre con un control alcanzable. El recorrido direccional lo resuelve
## el sistema de foco de Godot usando las acciones ui_* alimentadas por el mando.
func _focus_screen_entry(screen: Node) -> void:
	await get_tree().process_frame
	if not is_instance_valid(screen) or screen != current:
		return
	UI.wire_focus_navigation(screen)
	var prior := get_viewport().gui_get_focus_owner()
	if is_instance_valid(prior) and screen.is_ancestor_of(prior) and prior.is_visible_in_tree():
		return
	var first := _first_focusable(screen)
	if first != null:
		first.grab_focus()


func _first_focusable(node: Node) -> Control:
	if node is Control:
		var control := node as Control
		if control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
			if not (control is BaseButton and (control as BaseButton).disabled):
				return control
	for child in node.get_children():
		var found := _first_focusable(child)
		if found != null:
			return found
	return null


func _notification(what: int) -> void:
	# Botón "atrás" de Android y cierre de ventana. Con quit_on_go_back=false el motor ya no
	# cierra la app por su cuenta: cada pantalla decide qué hace "atrás" (go_back).
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_instance_valid(_boot_overlay):
			return
		if current != null and current.has_method("go_back"):
			if OS.get_name() == "Android" and current_name != "fight":
				_schedule_ui_back(current)
			else:
				current.go_back()
		else:
			get_tree().paused = false
			show_screen("select")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

## Let a B event reach its own screen before acting on a duplicated Android
## system Back request; don't close a second screen during a transition.
func _schedule_ui_back(screen: Node) -> void:
	if Controls.recent_ui_cancel():
		return
	_ui_back_serial += 1
	var serial := _ui_back_serial
	await get_tree().create_timer(0.17, true).timeout
	if serial == _ui_back_serial and is_instance_valid(screen) and screen == current and not _transitioning and not Controls.recent_ui_cancel():
		screen.go_back()
