extends Node

const FONT: Font = preload("res://assets/font/determination.ttf")
const RULES: Script = preload("res://scripts/dungeon/ldtk_gameplay.gd")
const MOVE: StringName = &"ghost_movement_seen"
const DASH: StringName = &"ghost_dash_seen"
const FEET: Vector2 = Vector2(0, 3)
const FIRST_GAP_APPROACH: float = 44.0

var world: Node2D
var player: Player
var gameplay: RULES
var _rewards: Node
var _safe_position: Vector2
var _first_gap: Rect2
var _hint: Label
var _hint_fade: Tween


func configure(room: Node2D, subject: Player, rules: RULES) -> void:
	world = room
	player = subject
	gameplay = rules
	gameplay.external_gap_recovery = true
	_rewards = get_node("/root/BoosterRewards")
	_safe_position = player.global_position
	var spawn: Vector2 = gameplay.to_local(_safe_position)
	var nearest: float = INF
	for gap: Rect2 in gameplay.gap_rects:
		var distance: float = spawn.distance_squared_to(gap.get_center())
		if distance < nearest:
			nearest = distance
			_first_gap = gap
	world.connect(&"entry_finished", _on_entry_finished)
	_build_hint()
	process_physics_priority = 5


func _on_entry_finished() -> void:
	_safe_position = player.global_position
	if not _rewards.call("has_progress", MOVE):
		_show_lesson(MOVE, "Use WASD para mover Nox.")


func _physics_process(_delta: float) -> void:
	if not bool(world.get("entry_complete")) or player.dead or player.intro_locked:
		return
	var feet: Vector2 = player.to_global(FEET)
	var local_feet: Vector2 = gameplay.to_local(feet)
	if gameplay.is_gap_point(local_feet):
		if not player.is_dashing():
			player.recover_from_floor_gap(_safe_position, 1.0)
		return
	if _has_safe_margin(feet):
		_safe_position = player.global_position
	if _first_gap.has_area() and _first_gap.grow(FIRST_GAP_APPROACH).has_point(local_feet) \
			and not _rewards.call("has_progress", DASH):
		_show_lesson(DASH, "Segure a direção e aperte Shift\npara atravessar a lacuna.")


func _has_safe_margin(feet: Vector2) -> bool:
	for offset: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		if not bool(world.call("is_ground_surface_point", feet + offset)):
			return false
	return true


func _build_hint() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = 56
	add_child(canvas)
	_hint = Label.new()
	_hint.name = "TraversalHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.add_theme_font_override("font", FONT)
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_constant_override("outline_size", 3)
	_hint.add_theme_color_override("font_outline_color", Color("#211623"))
	canvas.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -49.0
	_hint.offset_bottom = -14.0
	_hint.hide()


func _show_lesson(id: StringName, text: String) -> void:
	_rewards.call("mark_progress", id)
	if _hint_fade != null and _hint_fade.is_valid():
		_hint_fade.kill()
	_hint.text = text
	_hint.modulate.a = 0.0
	_hint.show()
	_hint_fade = create_tween()
	_hint_fade.tween_property(_hint, "modulate:a", 1.0, 0.18)
	_hint_fade.tween_interval(5.0)
	_hint_fade.tween_property(_hint, "modulate:a", 0.0, 0.45)
	_hint_fade.tween_callback(_hint.hide)
