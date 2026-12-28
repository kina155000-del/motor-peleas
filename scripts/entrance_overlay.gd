extends Control
## Reusable in-arena presentation prefab. No portrait panels cover the stage.
var cards: Array[ColorRect] = []
var badge: Label
var subtitle: Label
var names: Array[Label] = []
var captions: Array[Label] = []
var accents: Array[ColorRect] = []
var top: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for y in [0.0, 628.0]:
		var matte := ColorRect.new()
		matte.mouse_filter = Control.MOUSE_FILTER_IGNORE
		matte.position = Vector2(0, y)
		matte.size = Vector2(1280, 50 if y == 0.0 else 92)
		matte.color = Color(0.018, 0.025, 0.045, 0.97)
		add_child(matte)
	top = UI.make_label("F I G H T   C L A S H     /     P R E S E N T A C I Ó N", 17, Color("#dce8fa"), HORIZONTAL_ALIGNMENT_CENTER)
	top.position = Vector2(0, 9)
	top.size = Vector2(1280, 40)
	add_child(top)
	for i in range(2):
		var card := ColorRect.new()
		card.color = Color(0.055, 0.075, 0.115, 0.96)
		card.position = Vector2(370, 632)
		card.size = Vector2(540, 66)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(card)
		var line := ColorRect.new()
		line.position = Vector2(0, 0)
		line.size = Vector2(540, 3)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(line)
		accents.append(line)
		var nm := UI.make_label("", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		nm.position = Vector2(10, 3)
		nm.size = Vector2(520, 36)
		nm.clip_text = true
		card.add_child(nm)
		names.append(nm)
		var cap := UI.make_label("", 13, Color("#c4d3e8"), HORIZONTAL_ALIGNMENT_CENTER)
		cap.position = Vector2(10, 38)
		cap.size = Vector2(520, 22)
		cap.clip_text = true
		card.add_child(cap)
		captions.append(cap)
		cards.append(card)
		card.hide()
	badge = UI.make_label("VS", 48, Color("#ffd166"), HORIZONTAL_ALIGNMENT_CENTER)
	badge.position = Vector2(596, 632)
	badge.size = Vector2(88, 52)
	add_child(badge)
	badge.hide()
	subtitle = UI.make_label("", 13, Color("#8aa4c5"), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.position = Vector2(0, 699)
	subtitle.size = Vector2(1280, 18)
	add_child(subtitle)

func show_entry(index: int, nm: String, title: String, color: Color) -> void:
	var i := index - 1
	for c in cards:
		c.hide()
	cards[i].position = Vector2(370, 632)
	cards[i].show()
	names[i].text = nm.to_upper()
	var title_text := title if not title.is_empty() else "ENTRADA AL COMBATE"
	captions[i].text = title_text.to_upper()
	accents[i].color = color
	captions[i].add_theme_color_override("font_color", color.lightened(0.35))
	subtitle.text = "PRESENTACIÓN   /   %02d" % index
	badge.hide()

func show_faceoff() -> void:
	for i in range(2):
		cards[i].position = Vector2(36 if i == 0 else 704, 632)
		cards[i].show()
		cards[i].modulate = Color.WHITE
	badge.show()
	subtitle.text = "P R E P Á R A T E   P A R A   L U C H A R"
