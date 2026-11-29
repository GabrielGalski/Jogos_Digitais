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
var _height_query: Callable = Callable()
var _visual: Node2D
var _last_valid: Vector2 = Vector2.ZERO


func configure(center: Vector2, arena_radius: float, player: Player, height_query: Callable, allowed_cells: Dictionary = {}, clear_point: Callable = Callable()) -> void:
	position = center
	radius = maxf(arena_radius, 64.0)
	_player = player
	_height_query = height_query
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
		for index: int in range(contour.size()):
			_add_edge_art(contour[index], contour[(index + 1) % contour.size()], terrain, clear_point)
	if not _polygons.is_empty(): _polygon = _polygons[0]
	set_active(false)


func _add_edge_art(start: Vector2, end: Vector2, terrain: Dictionary, clear_point: Callable) -> void:
	var direction: Vector2 = (end - start).normalized()
	var inward: Vector2 = Vector2(-direction.y, direction.x)
	var grid: int = int(region.raster_size)
	var terrain_grid: float = float(region.cell_size)
	var run: int = -1
	var run_height: float = 0.0
	var length: int = roundi(start.distance_to(end))
	for offset: int in range(0, length + 1, grid):
		var clear: bool = offset < length
		var height: float = 0.0
		if clear:
			var midpoint: Vector2 = start + direction * (offset + grid * 0.5)
			var outside: Vector2 = midpoint - inward * 0.5
			# Natural borders already close the chamber here. Keep the new
			# shutter on playable terrain, inside the collision contour.
			clear = terrain.has(Vector2i((outside / terrain_grid).floor()))
			if clear and clear_point.is_valid():
				clear = bool(clear_point.call(get_parent().to_global(outside))) \
					and bool(clear_point.call(get_parent().to_global(midpoint + inward * 2.0)))
			if clear and _height_query.is_valid():
				height = roundf(float(_height_query.call(get_parent().to_global(midpoint))))
		if run >= 0 and (not clear or height != run_height):
			var origin: Vector2 = start - position - Vector2(0, run_height)
			_visual.call("add_strip", origin + direction * run, origin + direction * offset, inward * minf(grid, 4))
			run = -1
		if clear and run < 0:
			run = offset
			run_height = height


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
