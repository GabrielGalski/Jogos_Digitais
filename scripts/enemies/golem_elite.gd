extends CharacterBody2D
## Ground support elite. The three spike positions are fixed when telegraphed.

signal defeated

const RUN_DIFFICULTY: Script = preload("res://scripts/game/run_difficulty.gd")
const IDLE: Texture2D = preload("res://assets/enemies/golem_elite/Golem_Armor_Idle.png")
const RUN: Texture2D = preload("res://assets/enemies/golem_elite/Golem_Armor_Run.png")
const ATTACK: Texture2D = preload("res://assets/enemies/golem_elite/Golem_Armor_AttackA.png")
const HIT: Texture2D = preload("res://assets/enemies/golem_elite/Golem_Armor_Hit.png")
const STAKES: Texture2D = preload("res://assets/enemies/golem_elite/Golem_Armor_AttackA_FX.png")
const WARNING: Script = preload("res://scripts/visual/booster_exclamation.gd")
const FLASH: Shader = preload("res://shaders/white_damage_flash.gdshader")
const NAVIGATION: Script = preload("res://scripts/enemies/ground_horde_navigation.gd")
const MAX_HEALTH: float = 39.0
const SPEED: float = 36.0
const CAST_RANGE: float = 172.0
const CAST_COOLDOWN: float = 4.1
const WARNING_TIME: float = 0.78
const STAKE_FRAME_TIME: float = 0.045
const STAKE_SCALE: float = 2.0
const STAKE_SPACING: float = 13.0 * STAKE_SCALE
const STAKE_RADIUS: float = 8.0 * STAKE_SCALE
const FLOOR_TOLERANCE: float = 8.0

var player: Player
var navigation: NAVIGATION
var horde_members: Array[Node2D] = []
var height_query: Callable
var floor_query: Callable
var health: float = MAX_HEALTH
var _max_health: float = MAX_HEALTH
var _sprite: Sprite2D
var _impact: Sprite2D
var _impact_ground: Vector2
var _impact_height: float
var _warnings: Array[AnimatedSprite2D] = []
var _cast_age: float = -1.0
var _cooldown: float = 2.05
var _hit_age: float = 1.0
var _walk_age: float = 0.0
var _cover: Vector2
var _cover_refresh: float = 0.0
var _last_stake_frame: int = -1


func _ready() -> void:
	_max_health = RUN_DIFFICULTY.enemy_health(MAX_HEALTH)
	health = _max_health
	add_to_group(&"enemy_bodies")
	add_to_group(&"golem_elites")
	set_meta(&"is_boss", true)
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var collider: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 7.0
	collider.shape = circle
	add_child(collider)
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset.y = -12.0
	_sprite.material = ShaderMaterial.new()
	(_sprite.material as ShaderMaterial).shader = FLASH
	add_child(_sprite)
	_impact = Sprite2D.new()
	_impact.name = "StoneStakes"
	_impact.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_impact.texture = STAKES
	_impact.hframes = 3
	_impact.vframes = 3
	_impact.offset.y = -15.0
	_impact.scale = Vector2.ONE * STAKE_SCALE
	_impact.z_index = 3
	_impact.top_level = true
	_impact.hide()
	add_child(_impact)
	_cover = position
	_set_pose(IDLE, 0)
	_sync_height()


func is_alive() -> bool:
	return health > 0.0 and not is_queued_for_deletion()


func get_current_health() -> float:
	return health


func get_maximum_health() -> float:
	return _max_health


func get_projectile_hurt_capsule() -> Dictionary:
	return {"center": _sprite.position + Vector2(0, -10), "radius": 10.0, "height": 24.0}


func take_damage(amount: float) -> void:
	if not is_alive() or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_hit_age = 0.0
	if health > 0.0:
		return
	_clear_attack()
	remove_from_group(&"enemy_bodies")
	remove_from_group(&"golem_elites")
	set_physics_process(false)
	_set_pose(HIT, 4)
	preload("res://scripts/combat/effects/enemy_finishing_ray.gd").play(self, _sprite, Color("#cbdbfc"))
	var fade: Tween = create_tween()
	fade.tween_property(_sprite, "modulate:a", 0.0, 0.22)
	fade.tween_callback(queue_free)
	defeated.emit()


func dismiss() -> void:
	_clear_attack()
	health = 0.0
	queue_free()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.dead or player.intro_locked:
		_clear_attack()
		return
	_hit_age += delta
	(_sprite.material as ShaderMaterial).set_shader_parameter(&"flash_amount", clampf(1.0 - _hit_age / 0.12, 0.0, 1.0))
	if is_in_group(&"immobilized_enemies"):
		if _cast_age >= 0.0:
			_clear_attack()
			_cooldown = 0.55
		return
	if _cast_age >= 0.0:
		_advance_cast(delta)
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	var encounter: Node2D = get_parent() as Node2D
	var subject: Vector2 = encounter.to_local(player.global_position)
	if _cooldown <= 0.0 and position.distance_squared_to(subject) <= CAST_RANGE * CAST_RANGE and _has_floor(player.global_position):
		_begin_cast()
		return
	_move_to_cover(subject, delta)


func needs_reinforcement_lull() -> bool:
	return _cast_age >= 0.0 or _cooldown > CAST_COOLDOWN - 1.5


func _move_to_cover(subject: Vector2, delta: float) -> void:
	_cover_refresh -= delta
	if _cover_refresh <= 0.0:
		_cover_refresh = 0.26
		var outward: Vector2 = subject.direction_to(position)
		_cover = subject + (Vector2.RIGHT if outward.is_zero_approx() else outward) * 112.0
		var best_score: float = INF
		for member: Node2D in horde_members:
			if not is_instance_valid(member) or not bool(member.call(&"is_alive")) or member.is_in_group(&"controlled_monsters"):
				continue
			var offset: Vector2 = member.position - subject
			var distance: float = offset.length()
			if distance < 21.0 or distance > 134.0:
				continue
			var goal: Vector2 = member.position + offset.normalized() * 29.0
			var score: float = position.distance_to(goal) + absf(distance - 78.0) * 0.45
			if score < best_score and _has_floor((get_parent() as Node2D).to_global(goal)):
				best_score = score
				_cover = goal
	var direction: Vector2 = position.direction_to(_cover) if position.distance_squared_to(_cover) > 64.0 else Vector2.ZERO
	if navigation != null:
		direction = navigation.steer(position, direction)
	velocity = direction * SPEED
	move_and_slide()
	_sync_height()
	_walk_age += delta
	if absf(subject.x - position.x) > 2.0:
		_sprite.flip_h = subject.x < position.x
	if _hit_age < 0.26:
		_set_pose(HIT, mini(4, int(_hit_age * 20.0)))
	elif direction.is_zero_approx():
		_set_pose(IDLE, int(_walk_age * 6.0) % 4)
	else:
		_set_pose(RUN, int(_walk_age * 9.0) % 4)


func _begin_cast() -> void:
	_cast_age = 0.0
	_last_stake_frame = -1
	_cooldown = CAST_COOLDOWN
	_impact_ground = player.global_position.round()
	_impact_height = _height_at(_impact_ground)
	_impact.global_position = _impact_ground - Vector2(0, _impact_height)
	for lane: int in range(-1, 2):
		var marker: AnimatedSprite2D = WARNING.warning_sprite(get_tree())
		marker.top_level = true
		marker.z_index = 31
		marker.scale = Vector2.ONE * 0.55
		add_child(marker)
		marker.global_position = _impact.global_position + Vector2(lane * STAKE_SPACING, -4.0)
		marker.play(&"idle")
		_warnings.append(marker)


func _advance_cast(delta: float) -> void:
	_cast_age += delta
	_set_pose(ATTACK, mini(10, int(_cast_age * 12.0)))
	if _cast_age < WARNING_TIME:
		var beat: float = fposmod(_cast_age * 3.0 / WARNING_TIME, 1.0)
		for marker: AnimatedSprite2D in _warnings:
			marker.modulate.a = lerpf(1.0, 0.37, beat)
		return
	var frame: int = int((_cast_age - WARNING_TIME) / STAKE_FRAME_TIME)
	if frame >= 9:
		_clear_attack()
		return
	if _last_stake_frame == -1:
		_clear_warnings()
		_impact.show()
	_impact.frame = frame
	if _last_stake_frame < 3 and frame >= 3:
		_damage_stakes()
	_last_stake_frame = frame


func _damage_stakes() -> void:
	if absf(_height_at(player.global_position) - _impact_height) > FLOOR_TOLERANCE:
		return
	for lane: int in range(-1, 2):
		var point: Vector2 = _impact_ground + Vector2(lane * STAKE_SPACING, 0)
		if player.global_position.distance_squared_to(point) <= STAKE_RADIUS * STAKE_RADIUS:
			player.receive_projectile_damage(6, self)
			return


func _clear_warnings() -> void:
	for marker: AnimatedSprite2D in _warnings:
		marker.hide()
		marker.queue_free()
	_warnings.clear()


func _clear_attack() -> void:
	_cast_age = -1.0
	_clear_warnings()
	_impact.hide()


func _set_pose(sheet: Texture2D, frame: int) -> void:
	if _sprite.texture != sheet:
		_sprite.texture = sheet
		_sprite.hframes = 4
		_sprite.vframes = floori(sheet.get_height() / 64.0)
	_sprite.frame = frame


func _sync_height() -> void:
	_sprite.position.y = -roundf(_height_at(global_position))


func _height_at(point: Vector2) -> float:
	return float(height_query.call(point)) if height_query.is_valid() else 0.0


func _has_floor(point: Vector2) -> bool:
	return not floor_query.is_valid() or bool(floor_query.call(point))
