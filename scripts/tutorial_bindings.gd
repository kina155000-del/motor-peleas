extends RefCounted
## Visual descriptions of actual InputMap bindings. The selector has its own
## navigation mapping; do not imply that every remapped attack key is a menu key.
const STYLES := ["keyboard","xbox","ps","tv"]
const STYLE_NAMES := {"keyboard":"TECLADO","xbox":"XBOX / MANDO","ps":"PLAYSTATION","tv":"CONTROL REMOTO TV"}
const KEY_ICONS := {
	KEY_ESCAPE:"escape",KEY_TAB:"tab",KEY_SHIFT:"shift",KEY_CTRL:"ctrl",KEY_ALT:"alt",
	KEY_SPACE:"space",KEY_ENTER:"enter",KEY_BACKSPACE:"back",KEY_BACK:"back",
	KEY_UP:"up",KEY_DOWN:"down",KEY_LEFT:"left",KEY_RIGHT:"right"}
const KEY_NAMES := {
	KEY_ESCAPE:"ESC",KEY_TAB:"TAB",KEY_SHIFT:"SHIFT",KEY_CTRL:"CTRL",KEY_ALT:"ALT",
	KEY_SPACE:"ESPACIO",KEY_ENTER:"ENTER",KEY_KP_ENTER:"ENTER NUM",KEY_BACK:"ATRÁS",
	KEY_BACKSPACE:"RETROCESO",KEY_UP:"↑",KEY_DOWN:"↓",KEY_LEFT:"←",KEY_RIGHT:"→",
	KEY_PAGEDOWN:"AV PÁG",KEY_MENU:"MENÚ"}

static func key_token(code: int) -> Dictionary:
	if code == 0:
		return {}
	var icon := str(KEY_ICONS.get(code,""))
	if code >= KEY_A and code <= KEY_Z:
		icon = char(code).to_lower()
	var label := str(KEY_NAMES.get(code,Controls.key_name(code)))
	return {"icon":"key_"+icon if not icon.is_empty() else "", "label":label,
		"inputs":[{"kind":"key","code":code}]}

static func joy_token(button: int, style: String, dev: int = -1) -> Dictionary:
	var row := _joy_visual(button,style,dev)
	if not row.is_empty():
		row.inputs = [{"kind":"button","code":button,"device":dev}]
	return row

static func _joy_visual(button: int, style: String, dev: int) -> Dictionary:
	if button < 0:
		return {}
	var ps := style == "ps"
	match button:
		JOY_BUTTON_A: return {"icon":"ps_cross" if ps else "xb_a","label":"Cruz" if ps else "A"}
		JOY_BUTTON_B: return {"icon":"ps_circle" if ps else "xb_b","label":"Círculo" if ps else "B"}
		JOY_BUTTON_X: return {"icon":"ps_square" if ps else "xb_x","label":"Cuadrado" if ps else "X"}
		JOY_BUTTON_Y: return {"icon":"ps_triangle" if ps else "xb_y","label":"Triángulo" if ps else "Y"}
		JOY_BUTTON_LEFT_SHOULDER: return {"icon":"ps_l1" if ps else "xb_lb","label":"L1" if ps else "LB"}
		JOY_BUTTON_RIGHT_SHOULDER: return {"icon":"ps_r1" if ps else "xb_rb","label":"R1" if ps else "RB"}
		JOY_BUTTON_LEFT_STICK: return {"icon":"stick_l","label":"L3 (clic)"}
		JOY_BUTTON_RIGHT_STICK: return {"icon":"stick_r","label":"R3 (clic)"}
		JOY_BUTTON_START: return {"icon":"","label":"OPTIONS" if ps else "START"}
		JOY_BUTTON_BACK: return {"icon":"","label":"SHARE" if ps else "BACK"}
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var arrows := {JOY_BUTTON_DPAD_UP:"↑",JOY_BUTTON_DPAD_DOWN:"↓",JOY_BUTTON_DPAD_LEFT:"←",JOY_BUTTON_DPAD_RIGHT:"→"}
			return {"icon":"ps_dpad" if ps else "dpad","label":"Cruceta "+str(arrows[button])}
		JOY_BUTTON_MISC1, JOY_BUTTON_PADDLE1:
			if Controls._generic_android_devices.has(dev):
				var left := button == JOY_BUTTON_MISC1
				return trigger_token(left,style)
	return {"icon":"","label":"Botón %d" % button}

static func trigger_token(left: bool, style: String) -> Dictionary:
	if style == "ps":
		return {"icon":"ps_l2" if left else "ps_r2","label":"L2" if left else "R2"}
	return {"icon":"xb_lt" if left else "xb_rt","label":"LT" if left else "RT"}

static func axis_token(axis: int, style: String, direction: float = 0.0, dev: int = -1) -> Dictionary:
	var row := _axis_visual(axis,style)
	row.inputs = [{"kind":"axis","code":axis,"direction":direction,"device":dev}]
	return row

static func _axis_visual(axis: int, style: String) -> Dictionary:
	match axis:
		JOY_AXIS_TRIGGER_LEFT: return trigger_token(true,style)
		JOY_AXIS_TRIGGER_RIGHT: return trigger_token(false,style)
		JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y: return {"icon":"stick_l","label":"Stick izq."}
		JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y: return {"icon":"stick_r","label":"Stick der."}
	return {"icon":"","label":"Eje %d" % axis}

static func unique(rows: Array) -> Array:
	var out := []
	var seen := {}
	for row in rows:
		if row.is_empty():
			continue
		var key := str(row.icon)+":"+str(row.label)
		if not seen.has(key):
			seen[key]=out.size()
			out.append(row.duplicate(true))
		else:
			var previous: Dictionary=out[int(seen[key])]
			for field in ["inputs","actions"]:
				if not previous.has(field):
					previous[field]=[]
				for entry in row.get(field,[]):
					if not previous[field].has(entry):
						previous[field].append(entry)
	return out

## InputMap includes actual fallback and analog remapping, not guessed defaults.
## TV's combat examples deliberately use a connected Xbox-style gamepad.
static func action_tokens(p: int, actions: Array, style: String) -> Array:
	var rows := []
	var pad_style := "xbox" if style == "tv" else style
	for act in actions:
		var action := "p%d_%s" % [p,str(act)]
		if not InputMap.has_action(action):
			continue
		for e in InputMap.action_get_events(action):
			var token := {}
			if style == "keyboard" and e is InputEventKey:
				token=key_token(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
			elif style != "keyboard" and e is InputEventJoypadButton:
				token=joy_token(e.button_index,pad_style,e.device)
			elif style != "keyboard" and e is InputEventJoypadMotion:
				token=axis_token(e.axis,pad_style,e.axis_value,e.device)
			if not token.is_empty():
				token.actions=[str(act)]
				rows.append(token)
	var out := unique(rows)
	return out if not out.is_empty() else [{"icon":"","label":"Sin asignar","inputs":[],"actions":[]}]

static func selector_tokens(p: int, use: String, style: String) -> Array:
	if style == "tv":
		match use:
			"move": return [key_token(KEY_UP),key_token(KEY_LEFT),key_token(KEY_DOWN),key_token(KEY_RIGHT)]
			"options": return [key_token(KEY_DOWN)]
			"accept": return [_rename(key_token(KEY_ENTER),"OK / CENTRO"),_rename(key_token(KEY_BACK),"ATRÁS")]
			"menu": return [key_token(KEY_MENU),_rename(key_token(KEY_ENTER),"OK")]
	if style == "keyboard":
		match use:
			"move":
				return _keys(p,["up","left","down","right"])
			"options": return [key_token(KEY_PAGEDOWN),key_token(Controls.bindings[p].down.key)]
			"accept":
				return unique([key_token(KEY_ENTER),key_token(Controls.bindings[p].a1.key),key_token(KEY_ESCAPE),key_token(Controls.bindings[p].a2.key)])
			"menu": return [key_token(KEY_TAB),key_token(KEY_ENTER)]
	var ps := style == "ps"
	match use:
		"move":
			var stick:=axis_token(JOY_AXIS_LEFT_X,style)
			stick.inputs.append({"kind":"axis","code":JOY_AXIS_LEFT_Y,"direction":0.0,"device":-1})
			var dpad:={"icon":"ps_dpad" if ps else "dpad","label":"Cruceta","inputs":[]}
			for button in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
				dpad.inputs.append({"kind":"button","code":button,"device":-1})
			return [stick,dpad]
		"options": return [joy_token(JOY_BUTTON_Y,style),joy_token(JOY_BUTTON_DPAD_DOWN,style)]
		"accept": return [joy_token(JOY_BUTTON_A,style),joy_token(JOY_BUTTON_B,style)]
		"menu": return [joy_token(JOY_BUTTON_START,style),joy_token(JOY_BUTTON_X,style),joy_token(JOY_BUTTON_A,style)]
	return []

static func _keys(p: int, actions: Array) -> Array:
	var tokens := []
	for act in actions:
		tokens.append(key_token(Controls.bindings[p][act].key))
	return unique(tokens)

static func default_style() -> String:
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		return "ps" if Controls.is_playstation(pads[0]) else "xbox"
	if OS.has_feature("android_tv") or OS.has_feature("fire_tv") or OS.get_environment("FIGHTCLASH_TV_STARTUP_TEST")=="1":
		return "tv"
	return "keyboard"


static func _rename(row:Dictionary,text:String)->Dictionary:
	row.label=text
	return row

## A glyph responds to its own physical bind(s), not merely any action on
## the same page. Axis sign matters: moving right must not light left.
static func token_pressed(token:Dictionary, last_joy:int=-1)->bool:
	for bind in token.get("inputs",[]):
		var code:=int(bind.get("code",0))
		var kind:=str(bind.get("kind",""))
		if kind=="key":
			if Input.is_physical_key_pressed(code as Key) or Input.is_key_pressed(code as Key):
				return true
			continue
		var dev:=int(bind.get("device",-1))
		var pads:Array=Array(Input.get_connected_joypads()) if dev<0 else [dev]
		if dev<0 and last_joy>=0 and not pads.has(last_joy):
			pads.append(last_joy)
		for pad in pads:
			if kind=="button" and Input.is_joy_button_pressed(int(pad),code as JoyButton):
				return true
			if kind=="axis":
				var value:=Input.get_joy_axis(int(pad),code as JoyAxis)
				var sign_value:=float(bind.get("direction",0.0))
				var strength:=absf(value) if is_zero_approx(sign_value) else value*signf(sign_value)
				if strength>0.5:
					return true
	return false

static func demo_action_pressed(act:String,input:Dictionary)->bool:
	match act:
		"left": return float(input.get("move",0.0)) < -0.5
		"right": return float(input.get("move",0.0)) > 0.5
		"up": return float(input.get("vertical",0.0)) < -0.5
		"down": return bool(input.get("down",false)) or float(input.get("vertical",0.0)) > 0.5
	return bool(input.get(act,false)) or bool(input.get(act+"_hold",false))

static func show_pressed(glyph:Control, pressed:bool)->void:
	# Container layout remains at the unpressed size; the sprite/caption
	# visually compress around the center without moving other controls.
	if bool(glyph.get_meta("tutorial_pressed",false))!=pressed:
		glyph.set_meta("tutorial_pressed",pressed)
		glyph.pivot_offset=glyph.size*0.5
		glyph.modulate=Color(1.0,0.82,0.42) if pressed else Color.WHITE
	# Containers may re-layout when a longer caption appears. Restore the
	# compressed scale if needed without affecting sibling geometry.
	var wanted:=Vector2(0.84,0.84) if pressed else Vector2.ONE
	if glyph.scale!=wanted:
		glyph.pivot_offset=glyph.size*0.5
		glyph.scale=wanted
