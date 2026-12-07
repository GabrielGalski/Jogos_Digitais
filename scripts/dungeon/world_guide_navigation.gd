extends RefCounted

const TILE: int = 16
const ROAD_LAYERS: Array[String] = [
	"Floor_Paths", "Floor_WarpPlaza", "Floor_CastleDirt", "Floor_CastleStone",
	"Floor_Bridges", "CastleRampTransitions", "TerrainStairs",
]
const NEIGHBORS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
const BUILD_BUDGET_USEC: int = 1800
const SAMPLE_DISTANCE: float = 7.0
const ROUTE_MARGIN: float = 64.0
const PROGRESS_MARGIN: float = 24.0
const APPROACH_RADIUS: float = 25.0
const MARK_SPACING: float = 18.0
const MARK_LOOKAHEAD: int = 48
const ROAD_EDGES: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var ready: bool = false
var destination_in_marks: bool = false
var _world: Node2D
var _graph: AStar2D = AStar2D.new()
var _cells: Array = []
var _road_depth: Dictionary[Vector2i, int] = {}
var _ids: Dictionary[Vector2i, int] = {}
var _point: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
var _ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.new()
var _cursor: int = 0
var _connecting: bool = false
var _route: PackedVector2Array
var _route_distances: PackedFloat32Array
var _route_cursor: int = 1
var _progress: float = 0.0
var _goal: Vector2 = Vector2.INF
var _sample_origin: Vector2 = Vector2.INF
var _route_marks: PackedVector2Array
var _mark_distances: PackedFloat32Array
var _first_mark: int = 0
var _marks: PackedVector2Array


func configure(world: Node2D, allowed: Dictionary, layers: Array) -> void:
	_world = world
	_cells = allowed.keys()
	_graph.reserve_space(_cells.size())
	_point.collision_mask = 1
	_ray.collision_mask = 1
	for layer: Dictionary in layers:
		if String(layer.get("__identifier", "")) not in ROAD_LAYERS or not bool(layer.get("visible", true)):
			continue
		var offset: Vector2 = Vector2(float(layer.get("__pxTotalOffsetX", 0)), float(layer.get("__pxTotalOffsetY", 0)))
		var tiles: Array = layer.get("gridTiles", []) + layer.get("autoLayerTiles", [])
		for tile: Dictionary in tiles:
			var pixel: Array = tile.px
			var cell: Vector2i = Vector2i(((Vector2(float(pixel[0]), float(pixel[1])) + offset) / TILE).floor())
			if allowed.has(cell):
				_road_depth[cell] = 0
	_measure_road_depth()


func _measure_road_depth() -> void:
	var queue: Array[Vector2i] = []
	for cell: Vector2i in _road_depth:
		for step: Vector2i in ROAD_EDGES:
			if not _road_depth.has(cell + step):
				_road_depth[cell] = 1
				queue.append(cell)
				break
	var index: int = 0
	while index < queue.size():
		var cell: Vector2i = queue[index]
		index += 1
		for step: Vector2i in ROAD_EDGES:
			var next: Vector2i = cell + step
			if _road_depth.get(next, -1) == 0:
				_road_depth[next] = _road_depth[cell] + 1
				queue.append(next)


func advance_build() -> void:
	if ready:
		return
	var space: PhysicsDirectSpaceState2D = _world.get_world_2d().direct_space_state
	var deadline: int = Time.get_ticks_usec() + BUILD_BUDGET_USEC
	while Time.get_ticks_usec() < deadline:
		if _cursor == _cells.size():
			if _connecting:
				ready = true
				_cells.clear()
				_road_depth.clear()
				return
			_cursor = 0
			_connecting = true
			continue
		var cell: Vector2i = _cells[_cursor]
		if _connecting:
			_connect_cell(cell, space)
		else:
			var center: Vector2 = Vector2(cell * TILE) + Vector2.ONE * (TILE * 0.5)
			_point.position = _world.to_global(center)
			if space.intersect_point(_point, 1).is_empty():
				_ids[cell] = _cursor
				# Prefer the centre of a painted road or bridge over its edge.
				var depth: int = _road_depth.get(cell, 0)
				var cost: float = 1.0 + 3.0 / (depth * depth) if depth > 0 else 8.0
				_graph.add_point(_cursor, center, cost)
		_cursor += 1


func _connect_cell(cell: Vector2i, space: PhysicsDirectSpaceState2D) -> void:
	var source: int = _ids.get(cell, -1)
	if source < 0:
		return
	_ray.from = _world.to_global(_graph.get_point_position(source))
	for step: Vector2i in NEIGHBORS:
		var next: int = _ids.get(cell + step, -1)
		if next < 0:
			continue
		_ray.to = _world.to_global(_graph.get_point_position(next))
		if space.intersect_ray(_ray).is_empty():
			_graph.connect_points(source, next)


func path(origin: Vector2, goal: Vector2) -> PackedVector2Array:
	if not ready or _graph.get_point_count() == 0:
		return PackedVector2Array()
	var start: int = _point_near(origin)
	var destination: int = _point_near(goal)
	return _graph.get_point_path(start, destination)


func trail_marks(origin: Vector2, goal: Vector2) -> PackedVector2Array:
	var changed: bool = goal != _goal
	if not changed and origin.distance_squared_to(_sample_origin) < SAMPLE_DISTANCE * SAMPLE_DISTANCE:
		return _marks
	_sample_origin = origin
	if changed or _route.is_empty() or not _advance_route(origin):
		_plan_route(origin, goal)

	# The samples belong to the route. Progress only removes the prefix.
	while _first_mark < _mark_distances.size() and _mark_distances[_first_mark] <= _progress + 6.0:
		_first_mark += 1
	var end: int = mini(_route_marks.size(), _first_mark + MARK_LOOKAHEAD)
	destination_in_marks = end > _first_mark and end == _route_marks.size()
	_marks = _route_marks.slice(_first_mark, end)
	return _marks


func _plan_route(origin: Vector2, goal: Vector2) -> void:
	_goal = goal
	_route = PackedVector2Array([origin])
	_route_cursor = 1
	_progress = 0.0
	_first_mark = 0

	var space: PhysicsDirectSpaceState2D = _world.get_world_2d().direct_space_state
	var distance: float = origin.distance_to(goal)
	if distance > APPROACH_RADIUS:
		var approach: Vector2 = goal + goal.direction_to(origin) * APPROACH_RADIUS
		if distance <= 54.0 and _clear_link(origin, approach, space):
			_route.append(approach)
		else:
			_append_walking_path(path(origin, goal), space)
	_sample_route()


func _append_walking_path(points: PackedVector2Array, space: PhysicsDirectSpaceState2D) -> void:
	var origin: Vector2 = _route[0]
	var first: int = -1
	for index: int in range(mini(2, points.size() - 1), -1, -1):
		if _clear_link(origin, points[index], space):
			first = index
			break
	if first < 0:
		return
	for index: int in range(first, points.size()):
		var previous: Vector2 = _route[_route.size() - 1]
		var point: Vector2 = points[index]
		if point.is_equal_approx(previous):
			continue
		var fraction: float = Geometry2D.segment_intersects_circle(previous, point, _goal, APPROACH_RADIUS)
		if fraction >= 0.0:
			_route.append(previous.lerp(point, fraction))
			break
		_route.append(point)


func _advance_route(origin: Vector2) -> bool:
	if _route.size() <= 1:
		# A one-point route is only a successful arrival if its origin is
		# already within reach. Otherwise try again when the player moves.
		return origin.distance_to(_goal) <= APPROACH_RADIUS
	var nearest: float = INF
	var distance_along: float = _progress
	var segment: int = _route_cursor
	for index: int in range(maxi(1, _route_cursor - 4), mini(_route.size(), _route_cursor + 12)):
		var start: Vector2 = _route[index - 1]
		var point: Vector2 = Geometry2D.get_closest_point_to_segment(origin, start, _route[index])
		var distance: float = origin.distance_squared_to(point)
		if distance < nearest:
			nearest = distance
			distance_along = _route_distances[index - 1] + start.distance_to(point)
			segment = index
	if nearest > ROUTE_MARGIN * ROUTE_MARGIN:
		return false
	if nearest <= PROGRESS_MARGIN * PROGRESS_MARGIN and distance_along > _progress:
		_route_cursor = maxi(_route_cursor, segment)
		_progress = distance_along
	return true


func _sample_route() -> void:
	_route_distances = PackedFloat32Array([0.0])
	_route_marks.clear()
	_mark_distances.clear()
	var total: float = 0.0
	for index: int in range(1, _route.size()):
		total += _route[index - 1].distance_to(_route[index])
		_route_distances.append(total)
	if total < 7.0:
		return

	var spacing: float = clampf(total / 4.0, 7.0, MARK_SPACING)
	var next: float = spacing
	for index: int in range(1, _route.size()):
		var start_distance: float = _route_distances[index - 1]
		var end_distance: float = _route_distances[index]
		while next <= end_distance and next < total - spacing * 0.5:
			var weight: float = (next - start_distance) / (end_distance - start_distance)
			_route_marks.append(_route[index - 1].lerp(_route[index], weight))
			_mark_distances.append(next)
			next += spacing
	_route_marks.append(_route[_route.size() - 1])
	_mark_distances.append(total)


func _clear_link(origin: Vector2, destination: Vector2, space: PhysicsDirectSpaceState2D) -> bool:
	var start: Vector2 = _world.to_global(origin)
	var finish: Vector2 = _world.to_global(destination)
	var side: Vector2 = start.direction_to(finish).orthogonal() * 4.0
	for offset: Vector2 in [Vector2.ZERO, side, -side]:
		_ray.from = start + offset
		_ray.to = finish + offset
		if not space.intersect_ray(_ray).is_empty():
			return false
	return true


func _point_near(position: Vector2) -> int:
	var cell: Vector2i = Vector2i((position / TILE).floor())
	var nearest: int = -1
	var distance: float = INF
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var candidate: int = _ids.get(cell + Vector2i(x, y), -1)
			if candidate < 0:
				continue
			var separation: float = _graph.get_point_position(candidate).distance_squared_to(position)
			if separation < distance:
				nearest = candidate
				distance = separation
	return nearest if nearest >= 0 else _graph.get_closest_point(position)
