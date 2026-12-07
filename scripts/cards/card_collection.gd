extends CanvasLayer

const BOOK: Texture2D = preload("res://assets/UI/collection.png")
const CLOSE_ICON: Texture2D = preload("res://assets/UI/x.png")
const FONT: Font = preload("res://assets/font/PixelifySans-Regular.ttf")
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const SHOWCASE: Script = preload("res://scripts/cards/card_showcase.gd")
const WRITING: Script = preload("res://scripts/cards/card_collection_text.gd")
const ART_SCALE: float = 4.0
const BOOK_BOUNDS: Rect2 = Rect2(19, 13, 266, 152)
const BOOK_SCALE: float = 0.95
const CARD_OPENING: Rect2 = Rect2(66, 48, 44, 80)
const CARD_RENDER_SCALE: int = 2
const CLOSE_MARGIN: float = 8.0

var _cards: Array[CardDefinition] = []
var _index: int = 0
var _stage: Control
var _card: CardFace
var _card_view: SubViewport
var _card_finish: ShaderMaterial
var _title: Label
var _copies: Label
var _aspect: Label
var _writing: Label
var _counter: Label
var _previous: Button
var _next: Button
var _close_button: TextureButton
var _showcase: SHOWCASE
var _was_paused: bool
var _mouse_mode: Input.MouseMode
var _cursor: CanvasLayer
var _cursor_was_visible: bool
var _float_time: float


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	add_to_group(&"card_table_modal")
	_was_paused = get_tree().paused
	get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cursor = get_node_or_null("/root/GameCursor") as CanvasLayer
	if _cursor != null:
		_cursor_was_visible = _cursor.visible
		_cursor.hide()
	_cards = CATALOG.implemented_cards()
	_cards.sort_custom(func(a: CardDefinition, b: CardDefinition) -> bool:
		if a.get_kind() != b.get_kind():
			return a.get_kind() < b.get_kind()
		return String(CATALOG.alias(a)) < String(CATALOG.alias(b)))
	_build()
	_showcase = SHOWCASE.new()
	add_child(_showcase)
	_show_page()
	get_node("/root/BoosterRewards").connect("progress_changed", _refresh_ownership)
	_fit()
	get_viewport().size_changed.connect(_fit)


func _exit_tree() -> void:
	get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_cursor):
		_cursor.visible = _cursor_was_visible


func _process(delta: float) -> void:
	_float_time += delta
	_position_close_button()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode if key.physical_keycode != 0 else key.keycode:
		KEY_TAB:
			queue_free()
		KEY_BACKSPACE, KEY_ESCAPE:
			if _showcase.is_open():
				_stop_video()
			elif key.physical_keycode == KEY_BACKSPACE or key.keycode == KEY_BACKSPACE:
				queue_free()
			else:
				return
		KEY_LEFT:
			if not _showcase.is_open():
				_turn(-1)
		KEY_RIGHT:
			if not _showcase.is_open():
				_turn(1)
		_:
			return
	get_viewport().set_input_as_handled()


func _unhandled_input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _build() -> void:
	var copy: BackBufferCopy = BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var blur: ColorRect = ColorRect.new()
	blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_STOP
	var blur_material: ShaderMaterial = ShaderMaterial.new()
	blur_material.shader = preload("res://shaders/collection_backdrop.gdshader")
	blur.material = blur_material
	add_child(blur)

	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_stage)
	var book: TextureRect = TextureRect.new()
	book.texture = BOOK
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book.size = BOOK.get_size() * ART_SCALE
	_stage.add_child(book)

	_card_view = SubViewport.new()
	_card_view.size = Vector2i(CardFace.ART_BOUNDS.size) * CARD_RENDER_SCALE
	_card_view.size_2d_override = Vector2i(CardFace.ART_BOUNDS.size)
	_card_view.size_2d_override_stretch = true
	_card_view.transparent_bg = true
	_card_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_card_view)
	_card = CardFace.new()
	_card.position = CardFace.ART_BOUNDS.size * 0.5
	_card_view.add_child(_card)
	var card_display: TextureRect = TextureRect.new()
	card_display.texture = _card_view.get_texture()
	card_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_place(card_display, CARD_OPENING)
	_card_finish = ShaderMaterial.new()
	_card_finish.shader = preload("res://shaders/collection_card.gdshader")
	card_display.material = _card_finish
	_stage.add_child(card_display)

	_title = _label(Rect2(59, 23, 59, 12), HORIZONTAL_ALIGNMENT_CENTER)
	_copies = _label(Rect2(59, 35, 59, 7), HORIZONTAL_ALIGNMENT_CENTER)
	_copies.name = "CollectionCopies"
	_copies.add_theme_font_size_override("font_size", 22)
	_aspect = _label(Rect2(192, 27, 49, 11), HORIZONTAL_ALIGNMENT_CENTER)
	_writing = _label(Rect2(177, 47, 82, 69), HORIZONTAL_ALIGNMENT_LEFT)
	_writing.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_counter = _label(Rect2(200, 126, 35, 13), HORIZONTAL_ALIGNMENT_CENTER)
	_counter.add_theme_font_size_override("font_size", 26)
	_previous = _hit_button(Rect2(174, 124, 27, 20), _turn.bind(-1))
	_next = _hit_button(Rect2(232, 124, 27, 20), _turn.bind(1))
	_hit_button(Rect2(76, 130, 24, 18), _play_showcase)

	_close_button = TextureButton.new()
	_close_button.texture_normal = CLOSE_ICON
	_close_button.ignore_texture_size = true
	_close_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_close_button.size = Vector2(23, 26)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_close_button.z_index = 1
	_close_button.pressed.connect(queue_free)
	add_child(_close_button)


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position * ART_SCALE
	control.size = rect.size * ART_SCALE


func _label(rect: Rect2, alignment: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	label.add_theme_font_override("font", FONT)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.add_theme_constant_override("line_spacing", 0)
	_place(label, rect)
	_stage.add_child(label)
	return label


func _hit_button(rect: Rect2, action: Callable) -> Button:
	var button: Button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	_place(button, rect)
	_stage.add_child(button)
	button.pressed.connect(action)
	return button


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var size: Vector2 = BOOK_BOUNDS.size * ART_SCALE
	var factor: float = minf(view.x * 0.96 / size.x, view.y * 0.95 / size.y) * BOOK_SCALE
	_stage.scale = Vector2.ONE * factor
	_stage.position = (view - size * factor) * 0.5 - BOOK_BOUNDS.position * ART_SCALE * factor
	_position_close_button()


func _position_close_button() -> void:
	var right: float = get_viewport().get_visible_rect().end.x
	_close_button.position = Vector2(
		right - _close_button.size.x - CLOSE_MARGIN,
		CLOSE_MARGIN + sin(_float_time * 2.7) * 1.5
	)


func _show_page() -> void:
	var card: CardDefinition = _cards[_index]
	var code: StringName = CATALOG.alias(card)
	_card.configure(card)
	_card_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if card.rarity >= CardDefinition.Rarity.RARE else SubViewport.UPDATE_ONCE
	_refresh_ownership()
	_title.text = card.display_name
	var title_size: int = 31
	while FONT.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > _title.size.x - 4.0:
		title_size -= 1
	_title.add_theme_font_size_override("font_size", title_size)
	_aspect.text = CardFace.ASPECT_NAMES[card.get_kind()]
	_aspect.add_theme_font_size_override("font_size", 23)
	_writing.text = WRITING.PAGES[code]
	_writing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var text_size: int = 24
	while FONT.get_multiline_string_size(_writing.text, HORIZONTAL_ALIGNMENT_LEFT, _writing.size.x, text_size).y > _writing.size.y - 4.0 and text_size > 12:
		text_size -= 1
	_writing.add_theme_font_size_override("font_size", text_size)
	_counter.text = "%d/%d" % [_index + 1, _cards.size()]
	_previous.disabled = _index == 0
	_next.disabled = _index == _cards.size() - 1


func _refresh_ownership() -> void:
	var rewards: Node = get_node("/root/BoosterRewards")
	var count: int = rewards.call("card_count", _cards[_index])
	_card_finish.set_shader_parameter("owned", count > 0)
	_copies.text = "×%d na coleção" % count
	_copies.add_theme_color_override("font_color", Color("#696070") if count == 0 else Color("#33243e"))


func _turn(step: int) -> void:
	var target_index: int = clampi(_index + step, 0, _cards.size() - 1)
	if target_index == _index:
		return
	_stop_video()
	_index = target_index
	const SFX: Script = preload("res://scripts/audio/game_sfx.gd")
	SFX.play(self, SFX.CARD, -24.0, &"Master", 120)
	_show_page()


func _play_showcase() -> void:
	_showcase.open_center(_cards[_index])


func _stop_video() -> void:
	_showcase.clear()
