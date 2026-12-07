extends CanvasLayer
## Shared opening surface. Cards revealed here are already in the collection.

signal closed

const VIEWER: PackedScene = preload("res://scenes/cards/booster_viewer.tscn")
const BACKGROUND: Shader = preload("res://shaders/pack_opening_background.gdshader")
const POINTER: Script = preload("res://scripts/pack_opening/pack_opening_pointer.gd")
const THEME: Theme = preload("res://resources/visual/pack_opening_theme.tres")
const SHOWCASE: Script = preload("res://scripts/cards/card_showcase.gd")
const BOARD_SIZE: Vector2 = Vector2(480, 270)
const CARD_WIDTH: float = 66.0 * 0.95
const CARD_HEIGHT: float = CARD_WIDTH * 364.0 / 208.0
const PACK_HEIGHT: float = CARD_HEIGHT * 1.10
const CENTER_ROW: float = 129.0
const SLOTS: Array[Vector2] = [
	Vector2(240, CENTER_ROW), Vector2(161, CENTER_ROW), Vector2(319, CENTER_ROW),
	Vector2(82, CENTER_ROW), Vector2(398, CENTER_ROW),
	Vector2(240, 80), Vector2(161, 80), Vector2(319, 80), Vector2(82, 80), Vector2(398, 80),
	Vector2(240, 194), Vector2(161, 194), Vector2(319, 194), Vector2(82, 194), Vector2(398, 194),
]
const PREVIOUS_CENTER_SLOTS: Array[Vector2] = [
	Vector2(161, 111), Vector2(319, 145), Vector2(82, 135), Vector2(398, 115),
]
const CLOSE_POS: Vector2 = Vector2(BOARD_SIZE.x, 0) + Vector2(-BoosterViewer.CLOSE_INSET.x, BoosterViewer.CLOSE_INSET.y)

var _rewards: Node
var _start_horde: Callable
var _surface: Control
var _board: Node2D
var _pieces: Node2D
var _hover_outline: Line2D
var _page_label: Label
var _pointer: Node2D
var _choice: HBoxContainer
var _show_opening_lesson: bool
var _opening_lesson: ColorRect
var _page: int = 0
var _items: Array[Dictionary] = []
var _pack_art: Dictionary[int, AtlasTexture] = {}
var _pressed: Dictionary = {}
var _origin: Vector2
var _press_at: Vector2
var _dragging: bool = false
var _viewer: BoosterViewer
var _inspection: CardFace
var _pending_reveal: Array[CardDefinition] = []
var _previous_pause: bool
var _previous_mouse: Input.MouseMode
var _game_cursor: CanvasLayer
var _cursor_was_visible: bool
var _closing: bool = false
var _showcase: SHOWCASE


func configure(rewards: Node, start_horde: Callable, opening_lesson: bool = false) -> void:
	_rewards = rewards
	_start_horde = start_horde
	_show_opening_lesson = opening_lesson


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"card_table_modal")
	_previous_pause = get_tree().paused
	get_tree().paused = true
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_game_cursor = get_node_or_null("/root/GameCursor") as CanvasLayer
	if _game_cursor != null:
		_cursor_was_visible = _game_cursor.visible
		_game_cursor.hide()
	_surface = Control.new()
	_surface.theme = THEME
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_surface)
	var background: ColorRect = ColorRect.new()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = BACKGROUND
	background.material = material
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(background)
	_board = Node2D.new()
	_surface.add_child(_board)
	_showcase = SHOWCASE.new()
	_surface.add_child(_showcase)
	_pieces = Node2D.new()
	_board.add_child(_pieces)
	_hover_outline = Line2D.new()
	_hover_outline.closed = true
	_hover_outline.width = 1.25
	_hover_outline.default_color = Color("#e9bc80")
	_hover_outline.z_index = 1
	_hover_outline.hide()
	_pieces.add_child(_hover_outline)
	_page_label = _label(Vector2(201, 248))
	_board.add_child(BoosterViewer.make_close_label(CLOSE_POS))
	_pointer = POINTER.new() as Node2D
	_pointer.z_index = 4096
	_board.add_child(_pointer)
	_load_packs()
	_rewards.connect("progress_changed", _refresh_copy_totals)
	if _start_horde.is_valid():
		_show_choice()
	if _show_opening_lesson:
		_build_opening_lesson()
	_surface.resized.connect(_layout)
	_layout()
	_pointer.position = _point(get_viewport().get_mouse_position())
	_refresh()


func _process(delta: float) -> void:
	if _closing or _choice != null or is_instance_valid(_opening_lesson) or is_instance_valid(_viewer) or not _pressed.is_empty():
		_showcase.clear()
		return
	var pointer: Vector2 = _showcase.pointer_position()
	if is_instance_valid(_inspection):
		var bounds: Rect2 = _inspection.get_global_transform_with_canvas() * _inspection.get_rect()
		if bounds.has_point(pointer):
			_showcase.track(_inspection.definition, bounds, delta)
			return
	else:
		var item: Dictionary = _pick(_point(pointer))
		var face: CardFace = item.get("sprite") as CardFace
		if face != null:
			var bounds: Rect2 = face.get_global_transform_with_canvas() * face.get_rect()
			_showcase.track(face.definition, bounds, delta)
			return
	_showcase.clear()


func _build_opening_lesson() -> void:
	_opening_lesson = ColorRect.new()
	_opening_lesson.name = "OpeningTutorial"
	_opening_lesson.color = Color(0.055, 0.03, 0.07, 0.76)
	_opening_lesson.z_index = 20
	_surface.add_child(_opening_lesson)
	_opening_lesson.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	_opening_lesson.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = 280.0
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color("#25182e")
	frame.border_color = Color("#b28cc2")
	frame.set_border_width_all(1)
	frame.content_margin_left = 12.0
	frame.content_margin_right = 12.0
	frame.content_margin_top = 10.0
	frame.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var title: Label = Label.new()
	title.text = "Abrir um booster"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", CardFace.MEDIUM)
	title.add_theme_font_size_override("font_size", 18)
	content.add_child(title)
	var directions: Label = Label.new()
	directions.text = "Clique no pacote para destacá-lo. Arraste o mouse de uma ponta à outra do lacre.\n\nAbra o booster de Asterion para liberar a saída."
	directions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	directions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	directions.add_theme_font_override("font", CardFace.MEDIUM)
	directions.add_theme_font_size_override("font_size", 13)
	content.add_child(directions)
	var done: Button = Button.new()
	done.name = "Dismiss"
	done.text = "Entendi [E]"
	done.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	done.add_theme_font_override("font", CardFace.MEDIUM)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done.add_theme_font_size_override("font_size", 13)
	done.pressed.connect(_dismiss_opening_lesson)
	content.add_child(done)
	done.grab_focus()


func _dismiss_opening_lesson() -> void:
	_opening_lesson.hide()
	_opening_lesson.queue_free()
	_opening_lesson = null
	_update_hover(_point(get_viewport().get_mouse_position()))


func _label(at: Vector2) -> Label:
	var label: Label = Label.new()
	label.position = at
	label.theme = THEME
	label.add_theme_font_override("font", CardFace.MEDIUM)
	label.add_theme_font_size_override("font_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 2
	_board.add_child(label)
	return label


func _show_choice() -> void:
	_choice = HBoxContainer.new()
	_choice.position = Vector2(117, 121)
	_choice.z_index = 3
	_choice.add_theme_constant_override("separation", 8)
	_board.add_child(_choice)
	_choice_button("Iniciar horda", _begin_horde)
	_choice_button("Abrir boosters", _dismiss_choice)


func _choice_button(title: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.text = title
	button.theme = THEME
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size = Vector2(118, 30)
	button.pressed.connect(action)
	_choice.add_child(button)


func _dismiss_choice() -> void:
	_choice.queue_free()
	_choice = null
	_refresh()


func _begin_horde() -> void:
	closed.connect(_start_horde, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	close_table()


func _layout() -> void:
	var fit: float = minf(_surface.size.x / BOARD_SIZE.x, _surface.size.y / BOARD_SIZE.y)
	_board.scale = Vector2.ONE * maxf(fit, 0.01)
	_board.position = (_surface.size - BOARD_SIZE * fit) * 0.5
	_update_hover(_point(get_viewport().get_mouse_position()))


func _load_packs() -> void:
	var packs: Array[Dictionary] = _rewards.call("table_packs")
	packs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("order", 0)) < int(b.get("order", 0)))
	for pack: Dictionary in packs:
		if pack.has("position"):
			var point: Vector2 = pack.position
			if point in PREVIOUS_CENTER_SLOTS:
				point.y = CENTER_ROW
			_add_pack(pack, point, int(pack.page))
	for pack: Dictionary in packs:
		if not pack.has("position"):
			var slot: Dictionary = _free_slot(0)
			_add_pack(pack, slot.point, int(slot.page))
			_rewards.call("place_table_pack", pack.id, slot.point, slot.page)


func _add_pack(pack: Dictionary, point: Vector2, page: int) -> void:
	var volume: int = int(pack.volume)
	if not _pack_art.has(volume):
		var source: Texture2D = BoosterViewer.PACKS[volume - 1]
		var art: AtlasTexture = AtlasTexture.new()
		art.atlas = source
		var image: Image = source.get_image()
		if image.is_compressed():
			image.decompress()
		art.region = Rect2(image.get_used_rect())
		_pack_art[volume] = art
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = _pack_art[volume]
	sprite.scale = Vector2(CARD_WIDTH, PACK_HEIGHT) / sprite.texture.get_size()
	_add_item(sprite, point, page, str(pack.id), volume)


func _add_item(sprite: Sprite2D, point: Vector2, page: int, id: String = "", volume: int = 0, card: CardDefinition = null) -> void:
	sprite.position = point
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pieces.add_child(sprite)
	_items.append({"sprite": sprite, "page": page, "id": id, "volume": volume, "card": card})


func _free_slot(first_page: int, reserved: Array[Dictionary] = []) -> Dictionary:
	var page: int = first_page
	while true:
		for point: Vector2 in SLOTS:
			var available: bool = true
			for item: Dictionary in _items:
				var sprite: Sprite2D = item.sprite
				if int(item.page) == page and sprite.position.distance_to(point) < CARD_WIDTH:
					available = false
					break
			if available and not reserved.any(func(slot: Dictionary) -> bool:
				return int(slot.page) == page and (slot.point as Vector2).distance_to(point) < CARD_WIDTH
			):
				return {"point": point, "page": page}
		page += 1
	return {}


func _last_page() -> int:
	var last: int = 0
	for item: Dictionary in _items:
		last = maxi(last, int(item.page))
	return last


func _refresh() -> void:
	_page = clampi(_page, 0, _last_page())
	_page_label.text = "‹   %d/%d   ›" % [_page + 1, _last_page() + 1] if _last_page() > 0 else ""
	_pieces.visible = _choice == null
	for item: Dictionary in _items:
		(item.sprite as Sprite2D).visible = int(item.page) == _page
	_update_hover(_point(get_viewport().get_mouse_position()))


func _input(event: InputEvent) -> void:
	if _closing or _board == null or is_instance_valid(_viewer):
		return
	if is_instance_valid(_opening_lesson):
		var lesson_key: InputEventKey = event as InputEventKey
		if lesson_key != null and lesson_key.pressed and not lesson_key.echo and (
			lesson_key.physical_keycode == KEY_E or lesson_key.keycode == KEY_E
		):
			_dismiss_opening_lesson()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var point: Vector2 = _point(event.position)
		if _handle_motion(point):
			get_viewport().set_input_as_handled()
		_update_hover(point)
	elif event is InputEventMouseButton:
		if _handle_mouse(event):
			get_viewport().set_input_as_handled()
		_update_hover(_point(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key == KEY_BACKSPACE:
			if is_instance_valid(_inspection):
				_end_inspection()
			else:
				close_table()
			get_viewport().set_input_as_handled()
		elif _choice == null and _inspection == null and key in [KEY_LEFT, KEY_RIGHT]:
			_change_page(-1 if key == KEY_LEFT else 1)
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_instance_valid(_hover_outline):
		if _dragging:
			_finish_drag(_pressed)
		_dragging = false
		_pressed = {}
		_hover_outline.hide()


func _point(viewport_point: Vector2) -> Vector2:
	return _board.get_global_transform_with_canvas().affine_inverse() * viewport_point


func _handle_mouse(event: InputEventMouseButton) -> bool:
	var point: Vector2 = _point(event.position)
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed and _choice == null and _inspection == null:
		_change_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if event.pressed and point.distance_to(CLOSE_POS) < BoosterViewer.CLOSE_RADIUS:
		close_table()
		return true
	if _choice != null:
		return false
	if is_instance_valid(_inspection):
		if not event.pressed:
			_end_inspection()
		return true
	if event.pressed:
		if _last_page() > 0 and Rect2(196, 242, 90, 28).has_point(point):
			_change_page(-1 if point.x < BOARD_SIZE.x * 0.5 else 1)
			return true
		_pressed = _pick(point)
		if not _pressed.is_empty():
			var sprite: Sprite2D = _pressed.sprite
			_origin = sprite.position
			_press_at = point
		return true
	if _pressed.is_empty():
		return true
	var picked: Dictionary = _pressed
	_pressed = {}
	if _dragging:
		_dragging = false
		_finish_drag(picked)
	elif str(picked.id).is_empty():
		_inspect(picked.sprite as CardFace)
	else:
		_focus_pack(picked)
	return true


func _handle_motion(point: Vector2) -> bool:
	if _pressed.is_empty():
		return false
	var delta: Vector2 = point - _press_at
	if not _dragging and delta.length() < 4.0:
		return true
	var sprite: Sprite2D = _pressed.sprite
	if not _dragging:
		_dragging = true
		_items.erase(_pressed)
		_items.append(_pressed)
		_pieces.move_child(sprite, -1)
	sprite.position = (_origin + delta).clamp(Vector2(34, 80), BOARD_SIZE - Vector2(34, 76))
	return true


func _pick(point: Vector2) -> Dictionary:
	for index: int in range(_items.size() - 1, -1, -1):
		var item: Dictionary = _items[index]
		var sprite: Sprite2D = item.sprite
		if sprite.visible and sprite.modulate.a > 0.1 and sprite.get_rect().has_point(sprite.get_transform().affine_inverse() * point):
			return item
	return {}


func _update_hover(point: Vector2) -> void:
	_hover_outline.hide()
	if _closing or _choice != null or is_instance_valid(_opening_lesson) or is_instance_valid(_viewer) or is_instance_valid(_inspection):
		return
	var item: Dictionary = _pressed if not _pressed.is_empty() else _pick(point)
	if item.is_empty():
		return
	var sprite: Sprite2D = item.sprite
	var bounds: Rect2 = sprite.transform * sprite.get_rect()
	bounds = bounds.grow(1.5)
	_hover_outline.points = PackedVector2Array([
		bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y),
	])
	_hover_outline.show()


func _finish_drag(item: Dictionary) -> void:
	var sprite: Sprite2D = item.sprite
	for other: Dictionary in _items:
		if other != item and int(other.page) == _page:
			var distance: Vector2 = ((other.sprite as Sprite2D).position - sprite.position).abs()
			if distance.x < 12.0 and distance.y < 14.0:
				sprite.position = _origin
				break
	if not str(item.id).is_empty():
		_rewards.call("place_table_pack", item.id, sprite.position, item.page)


func _change_page(delta: int) -> void:
	if _pressed.is_empty():
		_page += delta
		_refresh()


func _inspect(source: CardFace) -> void:
	_inspection = CardFace.new()
	_inspection.configure(source.definition, true)
	if source.is_repeat_marked():
		_inspection.set_copy_count(_rewards.call("card_count", source.definition), true)
	_inspection.position = BOARD_SIZE * 0.5
	_inspection.scale = Vector2.ONE * 0.58
	_inspection.z_index = 3
	_inspection.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_board.add_child(_inspection)
	_pieces.modulate = Color(0.55, 0.55, 0.55)


func _refresh_copy_totals() -> void:
	for item: Dictionary in _items:
		var face: CardFace = item.sprite as CardFace
		if face != null and face.is_repeat_marked():
			face.set_copy_count(_rewards.call("card_count", face.definition), true)
	if is_instance_valid(_inspection) and _inspection.is_repeat_marked():
		_inspection.set_copy_count(_rewards.call("card_count", _inspection.definition), true)


func _end_inspection() -> void:
	_inspection.queue_free()
	_inspection = null
	_pieces.modulate = Color.WHITE
	_update_hover(_point(get_viewport().get_mouse_position()))


func _focus_pack(item: Dictionary) -> void:
	var cards: Array[CardDefinition] = _rewards.call("table_pack_cards", item.id)
	if cards.size() != 3:
		return
	(item.sprite as Sprite2D).hide()
	_pieces.modulate = Color(0.55, 0.55, 0.55)
	_pointer.hide()
	_viewer = VIEWER.instantiate() as BoosterViewer
	_viewer.table_mode = true
	_viewer.z_index = 10
	_surface.add_child(_viewer)
	_viewer.booster_opened.connect(_commit_cut.bind(item), CONNECT_ONE_SHOT)
	_viewer.viewer_closed.connect(_return_from_pack.bind(item), CONNECT_ONE_SHOT)
	_viewer.open_pack(int(item.volume), cards, Callable(_rewards, "card_count"))


func _commit_cut(_preview: Array[CardDefinition], item: Dictionary) -> void:
	_pending_reveal = _rewards.call("claim_table_pack", item.id)
	if not _pending_reveal.is_empty():
		_items.erase(item)
		(item.sprite as Sprite2D).queue_free()


func _return_from_pack(item: Dictionary) -> void:
	var stack: BoosterCardStack = _viewer.card_stack
	_viewer.queue_free()
	_viewer = null
	_pieces.modulate = Color.WHITE
	_pointer.show()
	var spots: Array[Dictionary] = []
	for card: CardDefinition in _pending_reveal:
		spots.append(_free_slot(_page, spots))
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.page) < int(b.page) if a.page != b.page else a.point.x < b.point.x
	)
	for index: int in range(_pending_reveal.size()):
		var card: CardDefinition = _pending_reveal[index]
		var slot: Dictionary = spots[BoosterCardStack.FINAL_COLUMNS[index]]
		var face: CardFace = CardFace.new()
		face.configure(card)
		if stack.is_repeated(index):
			face.set_copy_count(_rewards.call("card_count", card), true)
		face.scale = Vector2.ONE * CARD_WIDTH / 208.0
		_add_item(face, slot.point, int(slot.page), "", 0, card)
	if _pending_reveal.is_empty() and _items.has(item):
		(item.sprite as Sprite2D).show()
	_pending_reveal.clear()
	_refresh()


func close_table() -> void:
	if _closing:
		return
	_closing = true
	if _dragging and not _pressed.is_empty():
		_finish_drag(_pressed)
	queue_free()


func _exit_tree() -> void:
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse
	if is_instance_valid(_game_cursor):
		_game_cursor.visible = _cursor_was_visible
	if _closing:
		closed.emit()
