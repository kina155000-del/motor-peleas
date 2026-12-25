extends Node
## Gestor de pantallas. Cada pantalla se construye por código.

const SCREENS := {
	"select": preload("res://scripts/select_screen.gd"),
	"controls": preload("res://scripts/controls_screen.gd"),
	"mods": preload("res://scripts/mods_screen.gd"),
	"settings": preload("res://scripts/settings_screen.gd"),
	"fight": preload("res://scripts/fight_screen.gd"),
}

var current = null
var current_name := ""
var _transition_layer: CanvasLayer
var _transition_rect: ColorRect
var _transitioning := false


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
	show_screen("select")


func show_screen(screen: String) -> void:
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
	if not is_instance_valid(screen) or screen != current:
		return
	UI.wire_focus_navigation(screen)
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
		if current != null and current.has_method("go_back"):
			current.go_back()
		else:
			get_tree().paused = false
			show_screen("select")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
