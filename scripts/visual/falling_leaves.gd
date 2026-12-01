extends Node2D
## Small camera-local pool of leaves crossing above the open-world scenery.

const WATER_AREAS: Script = preload("res://scripts/dungeon/ldtk_water_areas.gd")
const HORDE: Script = preload("res://scripts/dungeon/spirit_horde_encounter.gd")
const FRAMES: Array[Texture2D] = [
	preload("res://assets/visual/leafs/leaf1.png"),
	preload("res://assets/visual/leafs/leaf2.png"),
	preload("res://assets/visual/leafs/leaf3.png"),
	preload("res://assets/visual/leafs/leaf4.png"),
	preload("res://assets/visual/leafs/leaf5.png"),
]
const MAX_LEAVES: int = 7
const ENTRY_MARGIN: float = 24.0
const RETIRE_TIME: float = 0.45

class Leaf:
	var origin: Vector2
	var velocity: Vector2
	var lifetime: float
	var age: float
	var phase: float
	var frame_offset: int
	var opacity: float

var _player: Player
var _hordes: Array[Node2D]
var _ground_query: Callable
var _exclusions: Array[Rect2] = []
var _river_east: float = INF
var _south_start: float
var _leaves: Array[Leaf] = []
var _extra_leaves: int = 0
var _spawn_in: float = 0.2
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func configure(player: Player, hordes: Array[Node2D], ground_query: Callable,
		map_bounds: Rect2, layers: Array, exclusions: Array[Rect2]) -> void:
	_player = player
	_hordes = hordes
	_ground_query = ground_query
	_exclusions = exclusions
	_south_start = map_bounds.position.y + 0.65 * map_bounds.size.y
	var water: RefCounted = WATER_AREAS.new()
	for area: Dictionary in water.call("descriptions_from_layers", layers):
		if area.preset == "River":
			_river_east = (area.rect as Rect2).end.x
			break
	for index: int in range(MAX_LEAVES):
		_leaves.append(Leaf.new())
	_random.randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX


func add_cinematic_leaves(amount: int) -> void:
	_extra_leaves += amount
	for index: int in range(amount):
		_leaves.append(Leaf.new())


func _process(delta: float) -> void:
	var subject: Vector2 = _player.global_position
	var local_subject: Vector2 = to_local(subject)
	if _player.dead or _excluded(local_subject):
		if visible:
			hide()
			for leaf: Leaf in _leaves:
				leaf.lifetime = 0.0
			_spawn_in = 0.2
		return
	show()

	var horde_active: bool = _hordes.any(func(encounter: Node2D) -> bool:
		return encounter.get("phase") == HORDE.Phase.ACTIVE
	)
	var east: float = smoothstep(_river_east - 8.0, _river_east + 230.0, local_subject.x) if is_finite(_river_east) else 0.0
	var south: float = smoothstep(_south_start, _south_start + 450.0, local_subject.y)
	var density: float = clampf(0.65 * east + 0.85 * south, 0.0, 1.0)
	var limit: int = 1 if horde_active else 3 + roundi(density * 4.0) + _extra_leaves
	var active: int = 0
	var available: Leaf
	var canvas_inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var viewport: Rect2 = get_viewport_rect()
	var view: Rect2 = Rect2(canvas_inverse * viewport.position, (canvas_inverse * viewport.end) - (canvas_inverse * viewport.position)).abs()
	var padded_view: Rect2 = view.grow(ENTRY_MARGIN * 2.0)
	for leaf: Leaf in _leaves:
		leaf.age += delta
		var point: Vector2 = _leaf_position(leaf)
		if leaf.age >= leaf.lifetime or not padded_view.has_point(point) or _excluded(point):
			leaf.lifetime = 0.0
			available = leaf
			continue
		active += 1
		if active > limit:
			leaf.lifetime = minf(leaf.lifetime, leaf.age + RETIRE_TIME)
	_spawn_in = maxf(0.0, _spawn_in - delta)
	if active < limit and _spawn_in == 0.0 and available != null:
		var interval: float = lerpf(1.75, 0.65, density) / (1.0 + _extra_leaves * 0.32)
		_spawn_in = _random.randf_range(4.0, 6.5) if horde_active else interval * _random.randf_range(0.8, 1.25)
		_spawn(available, view, subject)
	queue_redraw()


func _spawn(leaf: Leaf, view: Rect2, subject: Vector2) -> void:
	for attempt: int in range(4):
		var velocity: Vector2 = Vector2(_random.randf_range(43.0, 65.0), _random.randf_range(38.0, 54.0))
		var from_top: bool = _random.randf() < 0.65
		var fraction: float = _random.randf_range(0.08, 0.87)
		var edge_point: Vector2 = view.position + (Vector2(view.size.x * fraction, 0.0) if from_top
			else Vector2(0.0, view.size.y * fraction))
		var entry_point: Vector2 = edge_point + velocity.normalized() * 8.0
		var world: Vector2 = to_global(entry_point)
		if _excluded(entry_point) or world.distance_squared_to(subject) < 42.0 * 42.0 or not bool(_ground_query.call(world)):
			continue
		var approach_time: float = ENTRY_MARGIN / (velocity.y if from_top else velocity.x)
		leaf.origin = edge_point - velocity * approach_time
		leaf.velocity = velocity
		leaf.lifetime = maxf(view.size.x / velocity.x, view.size.y / velocity.y) + 2.0
		leaf.age = 0.0
		leaf.phase = _random.randf_range(0.0, TAU)
		leaf.frame_offset = _random.randi_range(0, FRAMES.size() - 1)
		leaf.opacity = _random.randf_range(0.48, 0.74)
		return


func _excluded(point: Vector2) -> bool:
	return _exclusions.any(func(area: Rect2) -> bool: return area.has_point(point))


func _leaf_position(leaf: Leaf) -> Vector2:
	var sway: float = sin(leaf.age * 2.0 + leaf.phase) - sin(leaf.phase)
	return leaf.origin + leaf.velocity * leaf.age + Vector2(sway * 7.0, 0.0)


func _draw() -> void:
	for leaf: Leaf in _leaves:
		if leaf.age >= leaf.lifetime:
			continue
		var point: Vector2 = _leaf_position(leaf)
		var texture: Texture2D = FRAMES[(leaf.frame_offset + floori(leaf.age * 3.0)) % FRAMES.size()]
		var fade: float = smoothstep(0.0, 0.2, leaf.age)
		fade *= smoothstep(0.0, RETIRE_TIME, leaf.lifetime - leaf.age)
		draw_texture(texture, point.round() - texture.get_size() * 0.5, Color(1.0, 1.0, 1.0, leaf.opacity * fade))
