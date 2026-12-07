extends Node2D
## Local flow field around Nox, fed by the same floor and obstacle queries as the altar hordes.

const RUN_DIFFICULTY: Script = preload("res://scripts/game/run_difficulty.gd")
const NAV: Script = preload("res://scripts/enemies/ground_horde_navigation.gd")
const ENEMY: Script = preload("res://scripts/enemies/exploration_enemy.gd")
const SFX: Script = preload("res://scripts/audio/horde_audio.gd")
const MELEE: Array[String] = ["creature", "shadow", "spider", "toad"]
const RANGED: Array[String] = ["beholder", "imp"]
const SHEETS: Dictionary[String, Texture2D] = {
	"beholder": preload("res://assets/enemies/exploration/beholder.png"),
	"creature": preload("res://assets/enemies/exploration/creature.png"),
	"imp": preload("res://assets/enemies/exploration/imp.png"),
	"shadow": preload("res://assets/enemies/exploration/shadow.png"),
	"spider": preload("res://assets/enemies/exploration/spider.png"),
	"toad": preload("res://assets/enemies/exploration/toad.png"),
}
const PROJECTILES: Dictionary[String, Texture2D] = {
	"beholder": preload("res://assets/enemies/exploration/beholder_shot.png"),
	"imp": preload("res://assets/enemies/exploration/imp_shot.png"),
}
# Tint, HP, speed, hit column, death column and death frame count.
const SPECIES: Dictionary = {
	"beholder": [Color("#9799bb"), 6.0, 58.0, 16, 20, 4],
	"imp": [Color("#ef604d"), 4.0, 69.0, 16, 17, 3],
	"creature": [Color("#939bc4"), 6.0, 66.0, 12, 13, 3],
	"shadow": [Color("#7772a1"), 4.0, 79.0, 12, 13, 3],
	"spider": [Color("#ed8b51"), 4.0, 72.0, -1, 12, 4],
	"toad": [Color("#48bce7"), 5.0, 66.0, 12, 13, 1],
}
const MAX_ALIVE: int = 8
const NAV_RADIUS: float = 270.0
const PLAZA_RADIUS: float = 155.0
const FINAL_WARP_RADIUS: float = 112.0
const PEDESTAL_RADIUS: float = 124.0
const MERCHANT_RADIUS: float = 88.0
const PIT_MARGIN: float = 20.0
const SAFE_APPROACH_WIDTH: float = 120.0
const CENTRAL_HALF_SIZE: Vector2 = Vector2(550.0, 520.0)
const ENTRY_DELAY: float = 2.25
const NAV_BUDGET: int = 1600

var subject: Player
var ground_query: Callable
var height_query: Callable
var allowed: Dictionary
var plaza: Vector2
var remains: Node2D
var habitats: RefCounted
var gameplay: Node2D
var dragon: Node2D
var safe_circles: Dictionary[Node2D, float] = {}
var actors: Array[ENEMY] = []
var _sfx: SFX
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _nav: NAV
var _pending_nav: NAV
var _nav_center: Vector2 = Vector2.INF
var _refresh: float = 0.0
var _wave_delay: float = ENTRY_DELAY
var _spawn_delay: float = 0.0
var _wave_left: int = 0
var _next_ranged: bool = false
var _attack_delay: float = 0.0
var _attack_queue: Array[ENEMY] = []


func _ready() -> void:
	y_sort_enabled = true
	_random.randomize()
	_sfx = SFX.new()
	_sfx.name = "ExplorationAudio"
	_sfx.listener = subject
	add_child(_sfx)


func _physics_process(delta: float) -> void:
	if subject.dead or subject.intro_locked:
		return
	if gameplay.has_meta(&"active_pedestal_encounter") or (is_instance_valid(dragon) and bool(dragon.call("is_fighting"))):
		_sfx.cancel()
		for actor: ENEMY in actors.duplicate():
			actor.dismiss()
		for child: Node in get_children():
			if child.is_in_group(&"enemy_projectiles"):
				child.call("dismiss")
		_reset_waves()
		return

	for actor: ENEMY in actors.duplicate():
		if actor.global_position.distance_squared_to(subject.global_position) > 360.0 * 360.0:
			actor.dismiss()
	_attack_delay = maxf(0.0, _attack_delay - delta)
	var clearance: float = distance_to_safe_area(subject.global_position)
	if clearance > 0.0 or not actors.is_empty():
		_update_navigation(delta)
	if clearance <= 0.0:
		_reset_waves()
		return

	# Approach strips slow the cadence and reduce the number of concurrent enemies.
	var pressure: float = smoothstep(0.0, SAFE_APPROACH_WIDTH, clearance)
	var spawn_delta: float = delta * lerpf(0.25, 1.0, pressure)
	var local_limit: int = 1 + floori(pressure * (MAX_ALIVE - 1))
	_wave_delay -= spawn_delta
	if _wave_left == 0 and _wave_delay <= 0.0:
		_wave_left = mini(_random.randi_range(3, 5), local_limit)
		_next_ranged = _random.randf() < 0.5
		_wave_delay = _random.randf_range(7.0, 10.0)
	_spawn_delay -= spawn_delta
	if _wave_left > 0 and actors.size() < local_limit and _spawn_delay <= 0.0 and _nav != null:
		_spawn_delay = 0.60
		if _try_spawn():
			_wave_left -= 1
			_next_ranged = not _next_ranged
		if _wave_delay <= 0.0:
			_wave_left = 0


func _reset_waves() -> void:
	_wave_left = 0
	_wave_delay = ENTRY_DELAY
	_spawn_delay = 0.0


func distance_to_safe_area(point: Vector2) -> float:
	var closest: float = INF
	for landmark: Node2D in safe_circles:
		if is_instance_valid(landmark):
			closest = minf(closest, point.distance_to(landmark.global_position) - safe_circles[landmark])
	if is_instance_valid(dragon):
		var pit: Rect2 = (dragon.get("arena_bounds") as Rect2).grow(PIT_MARGIN)
		closest = minf(closest, point.distance_to(point.clamp(pit.position, pit.end)))
	return maxf(closest, 0.0)


func _update_navigation(delta: float) -> void:
	var target: Vector2 = to_local(subject.global_position)
	var deadline: int = Time.get_ticks_usec() + NAV_BUDGET
	if _pending_nav == null and (not _nav_center.is_finite() or target.distance_to(_nav_center) > 84.0):
		_nav_center = target
		_pending_nav = NAV.new()
		var margin: Vector2 = Vector2.ONE * NAV_RADIUS
		_pending_nav.configure(Rect2(target - margin, margin * 2.0), self, walkable)
	if _pending_nav != null:
		_pending_nav.sample_cells(deadline)
		if _pending_nav.sampling_done:
			_pending_nav.update_target(target, deadline)
			if not _pending_nav.flow_building:
				if not _pending_nav.distances.is_empty():
					_nav = _pending_nav
				_pending_nav = null
	_refresh -= delta
	if _nav != null and (_refresh <= 0.0 or _nav.flow_building) and Time.get_ticks_usec() < deadline:
		_refresh = 0.20
		_nav.update_target(target, deadline)


func walkable(point: Vector2) -> bool:
	var world_local: Vector2 = (get_parent() as Node2D).to_local(point)
	return allowed.has(Vector2i((world_local / 16.0).floor())) and bool(ground_query.call(point))


func chase_direction(actor: ENEMY) -> Vector2:
	if _nav == null:
		return Vector2.ZERO
	var target: Vector2 = to_local(subject.global_position)
	var forward: Vector2 = actor.position.direction_to(_nav.waypoint(actor.position, target))
	if actor.position.distance_squared_to(target) < 48.0 * 48.0 and _nav.can_move(actor.position, actor.position.direction_to(target) * 12.0):
		forward = actor.position.direction_to(target)
	var separation: Vector2 = Vector2.ZERO
	for other: ENEMY in actors:
		var away: Vector2 = actor.position - other.position
		var distance: float = away.length()
		if other != actor and distance < 26.0:
			var normal: Vector2 = away.normalized() if distance > 0.01 else Vector2.RIGHT * (1.0 if actor.get_instance_id() > other.get_instance_id() else -1.0)
			separation += normal * (1.0 - distance / 26.0)
	return _nav.steer(actor.position, (forward + separation * 0.8).limit_length())


func reserve_attack(actor: ENEMY) -> bool:
	if not _attack_queue.has(actor):
		_attack_queue.append(actor)
	if _attack_delay > 0.0 or _attack_queue.front() != actor:
		return false
	_attack_queue.pop_front()
	_attack_delay = 0.66
	return true


func withdraw_attack(actor: ENEMY) -> void:
	_attack_queue.erase(actor)


func _try_spawn() -> bool:
	var view: Rect2 = get_viewport_rect().grow(10.0)
	var canvas_transform: Transform2D = get_global_transform_with_canvas()
	var from_screen: Transform2D = canvas_transform.affine_inverse()
	var origin: Vector2 = to_local(subject.global_position)
	var travel: Vector2 = subject.velocity.normalized()
	for attempt: int in range(30):
		var sample: Vector2 = Vector2(_random.randf_range(view.position.x, view.end.x), _random.randf_range(view.position.y, view.end.y))
		match _random.randi_range(0, 3):
			0: sample.x = view.position.x
			1: sample.x = view.end.x
			2: sample.y = view.position.y
			3: sample.y = view.end.y
		var guess: Vector2 = from_screen * sample
		var outward: Vector2 = origin.direction_to(guess)
		guess += outward * _random.randf_range(8.0, 24.0)
		if attempt < 22 and outward.dot(travel) < -0.25:
			continue
		var point: Vector2 = _nav.center(_nav.cell(guess))
		var world_point: Vector2 = to_global(point)
		if view.has_point(canvas_transform * point) or not _nav.can_enter(point, origin):
			continue
		if distance_to_safe_area(world_point) <= 0.0 or not walkable(world_point):
			continue
		if actors.any(func(actor: ENEMY) -> bool: return actor.position.distance_squared_to(point) < 30.0 * 30.0):
			continue
		var choices: Array[String] = RANGED if _next_ranged else MELEE
		var eligible: Array[String] = []
		for key: String in choices:
			if _species_allowed_at(key, world_point):
				eligible.append(key)
		_spawn(eligible[_random.randi_range(0, eligible.size() - 1)], point)
		return true
	return false


func _species_allowed_at(key: String, point: Vector2) -> bool:
	if key == "beholder":
		return bool(habitats.call("is_castle", point))
	if key == "spider":
		return Rect2(plaza - CENTRAL_HALF_SIZE, CENTRAL_HALF_SIZE * 2.0).has_point(point)
	if key == "toad":
		var local: Vector2 = (get_parent() as Node2D).to_local(point)
		var river: RefCounted = habitats.get("river") as RefCounted
		if river != null:
			var banks: Vector4 = river.call("banks_at", local.y) as Vector4
			if banks.w > 0.5:
				return local.x >= banks.y
			var river_bounds: Rect2 = habitats.get("river_bounds") as Rect2
			return local.x >= river_bounds.get_center().x
		return point.x > plaza.x + CENTRAL_HALF_SIZE.x
	return true


func _spawn(key: String, point: Vector2) -> void:
	var data: Array = SPECIES[key]
	var actor: ENEMY = ENEMY.new()
	actor.name = key.capitalize()
	actor.position = point
	actor.target = subject
	actor.encounter = self
	actor.sfx = _sfx
	actor.species = StringName(key)
	actor.terrain_height = height_query
	actor.remains_system = remains
	actor.sheet = SHEETS[key]
	actor.projectile = PROJECTILES.get(key)
	actor.tint = data[0]
	actor.max_resistance = RUN_DIFFICULTY.enemy_health(float(data[1]))
	actor.resistance = actor.max_resistance
	actor.movement_speed = data[2]
	actor.hit_column = data[3]
	actor.death_column = data[4]
	actor.death_frames = data[5]
	actor.directional_death = key != "spider"
	actor.has_front_pose = key != "spider"
	actor.is_beholder = key == "beholder"
	actor.died.connect(_on_died)
	actor.consumed.connect(_forget)
	add_child(actor)
	actor.reset_physics_interpolation()
	actors.append(actor)


func _forget(actor: Node2D) -> void:
	actors.erase(actor)
	_attack_queue.erase(actor)


func _on_died(actor: ENEMY) -> void:
	_sfx.queue_horde(actor.species, SFX.Event.DEATH, actor.get_visual_center_of_mass())
	_forget(actor)
