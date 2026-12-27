extends Node
## Gestor de pantallas. Cada pantalla se construye por código.

const SCREENS := {
	"select": preload("res://scripts/select_screen.gd"),
	"controls": preload("res://scripts/controls_screen.gd"),
	"mods": preload("res://scripts/mods_screen.gd"),
	"updates": preload("res://scripts/repo_updates_screen.gd"),
	"settings": preload("res://scripts/settings_screen.gd"),
	"fight": preload("res://scripts/fight_screen.gd"),
}

var current = null
var current_name := ""
var _transition_layer: CanvasLayer
var _transition_rect: ColorRect
var _transitioning := false
var _boot_overlay: Control
var _boot_label: Label
var _boot_bar: ProgressBar
var startup_complete := false
var _ui_back_serial := 0


func _ready() -> void:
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
		# Return from _ready so the renderer can replace the Godot splash before
		# any archive or IA operation. Keep all game input behind the boot UI.
		_show_boot_screen()
		call_deferred("_boot_mobile")
	else:
		show_screen("select")
		startup_complete = true
		RepoUpdates.schedule_auto_check()


func _show_boot_screen() -> void:
	_boot_overlay = Control.new()
	_boot_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_overlay.theme = Game.ui_theme
	add_child(_boot_overlay)
	_boot_overlay.add_child(UI.make_bg(Color("#080d19")))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_overlay.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 20)
	center.add_child(box)
	box.add_child(UI.make_label("FIGHT CLASH", 56, UI.C_RED, HORIZONTAL_ALIGNMENT_CENTER))
	_boot_label = UI.make_label("Preparando el juego…", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_boot_label)
	_boot_bar = ProgressBar.new()
	_boot_bar.custom_minimum_size.y = 24
	_boot_bar.show_percentage = false
	box.add_child(_boot_bar)


func _boot_progress(message: String, done: int, total: int) -> void:
	_boot_label.text = message + (" · %d/%d" % [done, total] if total > 0 else "…")
	_boot_bar.max_value = maxi(1, total)
	_boot_bar.value = done


func _boot_mobile() -> void:
	# Two frames give the device a chance to display the loading UI.
	await get_tree().process_frame
	await get_tree().process_frame
	await CharDB.reload_for_startup(_boot_progress)
	await AITraining.initialize_for_startup(_boot_progress)
	_boot_progress("Abriendo el menú", 1, 1)
	await get_tree().process_frame
	_boot_overlay.queue_free()
	_boot_overlay = null
	show_screen("select")
	startup_complete = true
	RepoUpdates.schedule_auto_check()


func show_screen(screen: String) -> void:
	if is_instance_valid(_boot_overlay):
		return
	if screen == "menu":
		screen = "select"      # la selección es la pantalla principal
	if not SCREENS.has(screen) or _transitioning:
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
	current = SCREENS[screen].new()
	add_child(current)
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
