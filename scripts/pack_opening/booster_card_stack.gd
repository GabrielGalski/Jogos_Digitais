extends Node2D
class_name BoosterCardStack

signal card_presented(index: int)
signal card_dropped()

const MAX_CARD_ZOOM: float = 1.06
const STACK_POSITIONS: Array[Vector2] = [
	Vector2.ZERO,
	Vector2(-2.0, 2.0),
	Vector2(-4.0, 4.0)
]
const SPREAD_DISTANCE: float = 94.0
# Final columns in reveal order: right, left, center.
const FINAL_COLUMNS: Array[int] = [2, 0, 1]

enum CardMode {
	HIDDEN,
	REVEALING,
	STACKED,
	SPREAD
}

@onready var _slots: Array[CardFace] = [$Card1, $Card2, $Card3]

var cards: Array[CardFace] = []
var _card_scale: float = 1.0
var _half_size: Vector2
var _read_count: Callable
var _reveal_counts: Array[int] = []
var mode := CardMode.HIDDEN
var reveal_step := 0
var stack_hover_amount := 0.0
var target_positions: Array[Vector2] = STACK_POSITIONS.duplicate()
var dragged_card: Sprite2D
var drag_offset := Vector2.ZERO
var next_front_z := 10


func _ready() -> void:
	reset_cards()


func set_reward(reward: Array[CardDefinition], pack_size: Vector2) -> void:
	var fit: Vector2 = pack_size / CardFace.ART_BOUNDS.size
	_card_scale = minf(fit.x, fit.y) / MAX_CARD_ZOOM
	_half_size = CardFace.ART_BOUNDS.size * _card_scale * 0.5
	cards.clear()
	_reveal_counts.clear()
	_read_count = Callable()
	for index: int in range(_slots.size()):
		var slot: CardFace = _slots[index]
		slot.visible = index < reward.size()
		if not slot.visible:
			continue
		slot.configure(reward[index])
		cards.append(slot)


func snapshot_ownership(read_count: Callable) -> void:
	_read_count = read_count
	_reveal_counts.clear()
	if not read_count.is_valid():
		return
	var totals: Dictionary[StringName, int] = {}
	for card: CardFace in cards:
		var id: StringName = card.definition.card_id
		if not totals.has(id):
			totals[id] = read_count.call(card.definition)
		totals[id] += 1
		_reveal_counts.append(totals[id])


func is_repeated(index: int) -> bool:
	return index >= 0 and index < _reveal_counts.size() and _reveal_counts[index] > 1


func begin_reveal() -> void:
	mode = CardMode.REVEALING
	target_positions = STACK_POSITIONS.duplicate()
	if is_repeated(0):
		cards[0].set_copy_count(_reveal_counts[0], true)
	show()


func finish_reveal() -> void:
	reveal_step = mini(1, cards.size())
	mode = CardMode.STACKED if cards.size() > 1 else CardMode.SPREAD
	if mode == CardMode.SPREAD:
		_show_copy_totals()
	set_process(true)


func reset_cards() -> void:
	mode = CardMode.HIDDEN
	visible = false
	dragged_card = null
	reveal_step = 0
	stack_hover_amount = 0.0
	next_front_z = 10
	set_process(false)

	for index in cards.size():
		var card := cards[index]
		card.position = STACK_POSITIONS[index]
		card.scale = Vector2.ONE * _card_scale
		card.modulate.a = 1.0
		card.z_index = 3 - index
		card.set_copy_count(0)
		card.set_face_down(index > 0)


func _process(delta: float) -> void:
	if mode == CardMode.STACKED:
		_update_stack(delta)
	elif mode == CardMode.SPREAD:
		_update_spread_cards(delta)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var pointer: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			if mode == CardMode.STACKED and not cards.is_empty() and _contains_point(cards[_top_index()], pointer):
				_advance_stack()
				get_viewport().set_input_as_handled()
			elif mode == CardMode.SPREAD:
				var selected_card := _find_top_card(pointer)
				if selected_card:
					_begin_drag(selected_card, pointer)
					get_viewport().set_input_as_handled()
		elif dragged_card:
			_end_drag()
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and dragged_card:
		var pointer: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		var desired_position := pointer - drag_offset
		dragged_card.position = _clamp_card_position(desired_position)
		var index := cards.find(dragged_card)
		target_positions[index] = dragged_card.position
		get_viewport().set_input_as_handled()


func _update_stack(delta: float) -> void:
	if cards.is_empty():
		return
	var pointer := _pointer_position()
	var top_index: int = _top_index()
	var visible_card := cards[top_index]
	var pile_hovered := _contains_point(visible_card, pointer)
	stack_hover_amount = _damp(stack_hover_amount, 1.0 if pile_hovered else 0.0, 14.0, delta)

	var shared_lift := Vector2(0.0, -6.0 * stack_hover_amount)
	var shared_scale: float = _card_scale * (1.0 + 0.045 * stack_hover_amount)

	for index in cards.size():
		var card := cards[index]
		if index != top_index:
			card.position = _damp_vector(card.position, target_positions[index], 12.0, delta)
			card.scale = Vector2.ONE * _damp(card.scale.x, _card_scale, 14.0, delta)
			continue

		card.position = _damp_vector(card.position, target_positions[index] + shared_lift, 14.0, delta)
		card.scale = Vector2.ONE * _damp(card.scale.x, shared_scale, 14.0, delta)


func _advance_stack() -> void:
	stack_hover_amount = 0.0
	var previous_index: int = _top_index()
	var offset: float = SPREAD_DISTANCE * (FINAL_COLUMNS[previous_index] - 1)
	if cards.size() == 2:
		offset *= 0.52
	target_positions[previous_index] = Vector2(offset, 0.0)

	var card: CardFace = cards[reveal_step]
	target_positions[reveal_step] = Vector2.ZERO
	card.set_face_down(false)
	if is_repeated(reveal_step):
		card.set_copy_count(_reveal_counts[reveal_step], true)
	reveal_step += 1
	if reveal_step == cards.size():
		mode = CardMode.SPREAD
		_show_copy_totals()
	card_presented.emit(reveal_step)


func _show_copy_totals() -> void:
	if not _read_count.is_valid():
		return
	for index: int in range(cards.size()):
		if is_repeated(index):
			var card: CardFace = cards[index]
			card.set_copy_count(_read_count.call(card.definition), true)


func _top_index() -> int:
	return reveal_step - 1


func _update_spread_cards(delta: float) -> void:
	var hovered_card := _find_top_card(_pointer_position())
	for index in cards.size():
		var card := cards[index]
		if card == dragged_card:
			card.scale = Vector2.ONE * _damp(card.scale.x, _card_scale * MAX_CARD_ZOOM, 16.0, delta)
			continue

		card.position = _damp_vector(card.position, target_positions[index], 12.0, delta)
		var desired_scale: float = _card_scale * (1.035 if card == hovered_card else 1.0)
		card.scale = Vector2.ONE * _damp(card.scale.x, desired_scale, 14.0, delta)


func _begin_drag(card: Sprite2D, pointer: Vector2) -> void:
	dragged_card = card
	drag_offset = pointer - card.position
	card.z_index = next_front_z
	next_front_z += 1


func _end_drag() -> void:
	var index := cards.find(dragged_card)
	target_positions[index] = dragged_card.position
	dragged_card = null
	card_dropped.emit()


func _find_top_card(pointer: Vector2) -> Sprite2D:
	var result: Sprite2D
	var highest_z := -100000
	for card in cards:
		if card.z_index > highest_z and _contains_point(card, pointer):
			result = card
			highest_z = card.z_index
	return result


func hovered_face(viewport_point: Vector2) -> CardFace:
	if mode not in [CardMode.STACKED, CardMode.SPREAD] or is_instance_valid(dragged_card):
		return null
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * viewport_point
	var card: CardFace = _find_top_card(point) as CardFace
	return card if card != null and not card.is_face_down() else null


func _contains_point(card: Sprite2D, pointer: Vector2) -> bool:
	return Rect2(-CardFace.ART_BOUNDS.size * 0.5, CardFace.ART_BOUNDS.size).has_point(
		card.to_local(to_global(pointer)))


func _pointer_position() -> Vector2:
	return get_local_mouse_position()


func _clamp_card_position(desired_position: Vector2) -> Vector2:
	var viewport_size: Vector2 = get_viewport_rect().size
	var half_size: Vector2 = (_half_size * scale).min(viewport_size * 0.5)
	var viewport_transform: Transform2D = get_global_transform_with_canvas()
	var desired_viewport: Vector2 = (viewport_transform * desired_position).clamp(half_size, viewport_size - half_size)
	return viewport_transform.affine_inverse() * desired_viewport


func _damp(current: float, target: float, speed: float, delta: float) -> float:
	return target + (current - target) * exp(-speed * delta)


func _damp_vector(current: Vector2, target: Vector2, speed: float, delta: float) -> Vector2:
	return target + (current - target) * exp(-speed * delta)
