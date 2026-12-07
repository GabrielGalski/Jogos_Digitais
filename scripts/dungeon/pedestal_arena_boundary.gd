extends StaticBody2D
## Player-only containment clipped to connected, permitted terrain.

const PLAYER_BARRIER_LAYER: int = 16
const REGION: Script = preload("res://scripts/dungeon/pedestal_arena_region.gd")
const BLOCK_VISUAL: Script = preload("res://scripts/visual/chamber_block_visual.gd")
var active: bool = false
var radius: float = 256.0
var region: Dictionary = {}
var _player: Player = null
var _polygon: CollisionPolygon2D = null
var _polygons: Array[CollisionPolygon2D] = []
var _visual: Node2D
var _last_valid: Vector2 = Vector2.ZERO


func configure(center: Vector2, arena_radius: float, player: Player, height_query: Callable, allowed_cells: Dictionary = {}) -> void:
	position = center
	radius = maxf(arena_radius, 64.0)
	_player = player
	_player.collision_mask |= PLAYER_BARRIER_LAYER
	collision_layer = PLAYER_BARRIER_LAYER
	collision_mask = 0
	z_index = -13
	process_physics_priority = 50
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var terrain: Dictionary = allowed_cells
	if terrain.is_empty():
		# Preserve standalone callers that intentionally have no LDtk terrain.
		terrain = {}
		var first: Vector2i = Vector2i(((center - Vector2.ONE * radius) / 16.0).floor())
		var ending: Vector2i = Vector2i(((center + Vector2.ONE * radius) / 16.0).ceil())
		for y: int in range(first.y, ending.y + 1):
			for x: int in range(first.x, ending.x + 1): terrain[Vector2i(x, y)] = true
	region = REGION.build(center, radius, terrain)
	_visual = BLOCK_VISUAL.new() as Node2D
	_visual.name = "ChamberBlockVisual"
	add_child(_visual)
	_visual.connect("retracted", hide)
	for contour: PackedVector2Array in region.contours:
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in contour:
			points.append(point - center)
		var perimeter: CollisionPolygon2D = CollisionPolygon2D.new()
		perimeter.name = "PerimeterCollision" if _polygons.is_empty() else "PerimeterCollision_%d" % _polygons.size()
		perimeter.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
		perimeter.polygon = points
		perimeter.disabled = true
		add_child(perimeter)
		_polygons.append(perimeter)
	_build_ring(height_query)
	if not _polygons.is_empty(): _polygon = _polygons[0]
	set_active(false)


func _build_ring(height_query: Callable) -> void:
	# Project the authored radius on the pedestal plane. Terrain still clips player movement.
	_visual.position.y = -roundf(float(height_query.call(global_position))) if height_query.is_valid() else 0.0
	var segments: int = maxi(32, ceili(TAU * radius / 14.0))
	var inner: float = radius - 4.0
	for index: int in range(segments):
		var from: Vector2 = Vector2.from_angle(TAU * index / segments)
		var to: Vector2 = Vector2.from_angle(TAU * ((index + 1) % segments) / segments)
		_visual.call("add_quad", from * radius, to * radius, to * inner, from * inner)


func set_active(value: bool) -> void:
	active = value
	if value:
		show()
	elif not _visual.visible:
		hide()
	_visual.call("set_blocked", value)
	set_physics_process(value)
	for perimeter: CollisionPolygon2D in _polygons:
		perimeter.set_deferred("disabled", not value)
	if value and is_instance_valid(_player):
		_last_valid = REGION.closest_allowed_point(region, get_parent().to_local(_player.global_position), 9.0)


func has_point(point: Vector2, clearance: float = 0.0) -> bool:
	return REGION.point_is_inside(region, point, clearance)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_player) or _player.dead:
		set_active(false)
		return
	# A swept recovery never teleports across water to another permitted shore.
	var point: Vector2 = get_parent().to_local(_player.global_position)
	var corrected: Vector2 = REGION.clamp_motion(region, _last_valid, point, 9.0)
	_last_valid = corrected
	if not corrected.is_equal_approx(point):
		var normal: Vector2 = (point - corrected).normalized()
		_player.global_position = get_parent().to_global(corrected)
		_player.velocity -= normal * maxf(_player.velocity.dot(normal), 0.0)
		_player.knockback_velocity -= normal * maxf(_player.knockback_velocity.dot(normal), 0.0)
		_player.reset_physics_interpolation()
