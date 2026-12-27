extends Node
## Regression of physical button/axis state, alias overlaps and release isolation.
var checks := 0
var failures := 0
const P1 := 3
const P2 := 7

func check(label: String, ok: bool) -> void:
	checks += 1
	print("INPUT RELEASE ", label, " ", ok)
	if not ok:
		failures += 1

func button(dev: int, index: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = index as JoyButton
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func axis(dev: int, index: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = dev
	e.axis = index as JoyAxis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	e.keycode = code as Key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func frames(n: int = 3) -> void:
	for i in range(n):
		await get_tree().physics_frame
		await get_tree().process_frame

func _ready() -> void:
	Controls.two_players = true
	Controls.slot = {1:-1, 2:-1}
	Controls.claim_pad(1, P1)
	Controls.claim_pad(2, P2)
	await frames()
	# Simulate a stale action even when the physical input has released.
	Input.action_press("p1_shield")
	Input.action_press("p1_right")
	Input.action_press("p1_a2")
	var stale := Controls.read(1)
	check("stale virtual action cannot freeze guard, beam, move or launch attack", not stale.shield and not stale.a2_hold and not stale.a2 and is_zero_approx(stale.move))
	for a in ["shield","right","a2"]:
		Input.action_release("p1_"+a)

	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 1.0)
	check("bumper and trigger together guard", Controls.read(1).shield)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	check("releasing bumper keeps trigger guard", Controls.read(1).shield)
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 0.0)
	check("guard clears when both released", not Controls.read(1).shield)

	button(P1, JOY_BUTTON_RIGHT_SHOULDER, true)
	var first := Controls.read(1)
	check("ultimate has one rising edge", first.ulti and first.ulti_hold)
	axis(P1, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var duplicate := Controls.read(1)
	check("same action second physical alias is not second ultimate", not duplicate.ulti and duplicate.ulti_hold)
	button(P1, JOY_BUTTON_RIGHT_SHOULDER, false)
	check("second alias still held", Controls.read(1).ulti_hold)
	axis(P1, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	check("ultimate hold is released", not Controls.read(1).ulti_hold)
	button(P1, JOY_BUTTON_RIGHT_SHOULDER, true)
	check("fresh ultimate after neutral", Controls.read(1).ulti)
	button(P1, JOY_BUTTON_RIGHT_SHOULDER, false)
	Controls.read(1)

	axis(P1, JOY_AXIS_LEFT_X, 1.0)
	button(P1, JOY_BUTTON_DPAD_LEFT, true)
	check("opposed dpad and stick cancel", is_zero_approx(Controls.read(1).move))
	button(P1, JOY_BUTTON_DPAD_LEFT, false)
	check("releasing dpad doesn't lose other physical direction", Controls.read(1).move > 0.9)
	axis(P1, JOY_AXIS_LEFT_X, 0.0)
	check("movement releases to zero", is_zero_approx(Controls.read(1).move))

	button(P1, JOY_BUTTON_Y, true)
	button(P1, JOY_BUTTON_Y, false)
	var quick := Controls.read(1)
	check("sub-tick tap preserved without a stuck hold", quick.a2 and not quick.a2_hold)
	check("quick tap consumed once", not Controls.read(1).a2)
	key(KEY_K, true)
	key(KEY_K, false)
	check("keyboard tap remains a single physical edge", Controls.read(1).a2 and not Controls.read(1).a2)
	key(KEY_I, true)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	key(KEY_I, false)
	check("keyboard and pad guard aliases release independently", Controls.read(1).shield)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	check("both keyboard and pad released", not Controls.read(1).shield)
	button(P1, JOY_BUTTON_X, true)
	button(P2, JOY_BUTTON_Y, true)
	check("two players isolated", Controls.read(1).a1 and not Controls.read(1).a2_hold and Controls.read(2).a2 and not Controls.read(2).a1_hold)
	button(P1, JOY_BUTTON_X, false)
	button(P2, JOY_BUTTON_Y, false)
	Controls.read(1)
	Controls.read(2)

	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	button(P1, JOY_BUTTON_Y, true)
	axis(P1, JOY_AXIS_LEFT_X, 1.0)
	Controls.rearm_after_menu()
	var paused := Controls.read(1)
	check("resume quarantines every held gameplay control", not paused.shield and not paused.a2_hold and not paused.a2 and is_zero_approx(paused.move))
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	button(P1, JOY_BUTTON_Y, false)
	axis(P1, JOY_AXIS_LEFT_X, 0.0)
	Controls.read(1)
	await frames()
	button(P1, JOY_BUTTON_Y, true)
	check("fresh input works after resume", Controls.read(1).a2)
	button(P1, JOY_BUTTON_Y, false)
	Controls.read(1)

	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	Controls._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("focus loss immediately neutralizes both inputs", not Controls.read(1).shield)
	Controls._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check("stale held guard quarantined after focus returns", not Controls.read(1).shield)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	Controls.read(1)
	await frames()
	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	check("new physical press after focus return works", Controls.read(1).shield)
	button(P2, JOY_BUTTON_X, true)
	Controls._on_pad_changed(P1, false)
	check("disconnected side is neutral, other continues", not Controls.read(1).shield and Controls.read(2).a1_hold)
	Controls._on_pad_changed(P1, true)
	check("reconnect same ID cannot inherit stale guard", not Controls.read(1).shield and Controls.device_for(1) == P1)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	button(P2, JOY_BUTTON_X, false)
	Controls.read(1)
	Controls.read(2)
	await frames()
	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	check("fresh guard after reconnect", Controls.read(1).shield)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	Controls.read(1)

	Controls._generic_android_devices[P1] = true
	Controls.rebuild()
	button(P1, JOY_BUTTON_MISC1, true)
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 1.0)
	check("generic digital L2 and analog L2 guard independently", Controls.read(1).shield)
	button(P1, JOY_BUTTON_MISC1, false)
	check("generic digital release does not cancel held analog guard", Controls.read(1).shield)
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 0.0)
	button(P2, JOY_BUTTON_MISC1, true)
	check("known controller Share is not mistakenly mapped to guard", not Controls.read(2).shield and not Controls.read(1).shield)
	button(P2, JOY_BUTTON_MISC1, false)
	Controls.assign_binding(1, "a1", "joy", JOY_BUTTON_MISC1)
	Controls.rebuild()
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 1.0)
	var remapped_trigger := Controls.read(1)
	check("remapping physical L2 also routes its analog channel", remapped_trigger.a1 and not remapped_trigger.shield)
	button(P1, JOY_BUTTON_MISC1, true)
	check("digital and analog L2 remap does not double fire", not Controls.read(1).a1 and Controls.read(1).a1_hold)
	button(P1, JOY_BUTTON_MISC1, false)
	axis(P1, JOY_AXIS_TRIGGER_LEFT, 0.0)
	Controls.read(1)
	Controls.reset_player(1)
	Controls._generic_android_devices.clear()
	Controls.rebuild()

	Controls.assign_binding(1, "a1", "joy", JOY_BUTTON_B)
	Controls.rebuild()
	check("conflicting button reassignment exchanges prior bindings", Controls.bindings[1].a1.joy == JOY_BUTTON_B and Controls.bindings[1].a3.joy == JOY_BUTTON_X)
	button(P1, JOY_BUTTON_B, true)
	var swapped := Controls.read(1)
	check("new B maps only to a1, not a3", swapped.a1 and not swapped.a3)
	button(P1, JOY_BUTTON_B, false)
	Controls.read(1)
	Controls.assign_binding(1,"a2","joy",JOY_BUTTON_DPAD_LEFT)
	Controls.rebuild()
	button(P1, JOY_BUTTON_DPAD_LEFT, true)
	var remap := Controls.read(1)
	check("no hidden conflicting D-pad fallback", remap.a2 and is_zero_approx(remap.move))
	button(P1, JOY_BUTTON_DPAD_LEFT, false)
	Controls.reset_player(1)
	Controls.rebuild()

	# Run the real fighter guard state against a stuck legacy logical action.
	Game.mode = "versus"
	Game.p1_id = "filo"
	Game.p2_id = "palito"
	Game.show_vs_intro = false
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.set_physics_process(false)
	fight.phase = "fight"
	button(P1, JOY_BUTTON_LEFT_SHOULDER, true)
	for i in range(3):
		fight._fight_tick(Controls.read(1), {})
	check("fighter really enters guard", fight.f1.state == Fighter.S.GUARD)
	button(P1, JOY_BUTTON_LEFT_SHOULDER, false)
	Input.action_press("p1_shield")
	for i in range(3):
		fight._fight_tick(Controls.read(1), {})
	check("fighter exits guard even if logical state stuck", fight.f1.state != Fighter.S.GUARD)
	Input.action_release("p1_shield")
	fight.queue_free()
	await frames()

	var listener := PauseInput.new()
	var back_count := [0]
	listener.back_cb = func(): back_count[0] += 1
	add_child(listener)
	listener.schedule_android_back()
	await get_tree().create_timer(0.035, true).timeout
	button(P1, JOY_BUTTON_B, true)
	button(P1, JOY_BUTTON_B, false)
	await get_tree().create_timer(0.20, true).timeout
	check("system Back before B does not pause combat", back_count[0] == 0)
	await get_tree().create_timer(0.20, true).timeout
	listener.schedule_android_back()
	await get_tree().create_timer(0.20, true).timeout
	check("independent remote Back still works", back_count[0] == 1)
	button(P1, JOY_BUTTON_B, true)
	await get_tree().create_timer(0.22, true).timeout
	listener.schedule_android_back()
	await get_tree().create_timer(0.21, true).timeout
	check("system Back suppressed while B remains physically held", back_count[0] == 1)
	button(P1, JOY_BUTTON_B, false)
	print("INPUT RELEASE TOTAL %d FAILS %d" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
