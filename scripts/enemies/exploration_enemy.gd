extends "res://scripts/enemies/spirit_ghost.gd"
## Directional 16×16 atlas. The extracted rows are down, right, up and left.

const SHOT: Script = preload("res://scripts/combat/projectiles/open_world_horde_shot.gd")
const SFX: Script = preload("res://scripts/audio/horde_audio.gd")
const WINDUP: float = 0.34
const ATTACK_LENGTH: float = 0.54

var target: Player
var terrain_height: Callable
var encounter: Node2D
var species: StringName
var sfx: SFX
var sheet: Texture2D
var projectile: Texture2D
var tint: Color
var hit_column: int = -1
var death_column: int
var death_frames: int
var directional_death: bool = true
var has_front_pose: bool = true
var is_beholder: bool = false
var floor_height: float = 0.0
var _columns: int
var _facing: int = 0
var _attack_age: float = -1.0
var _attack_direction: Vector2
var _cooldown: float = 0.0
var _death_age: float = 0.0


func _ready() -> void:
	super()
	remove_from_group(&"spirit_ghosts")
	collision_mask = 1
	# The shared sweep filters by the enemy layer before testing the projected capsule.
	_sprite.texture = sheet
	_columns = int(sheet.get_width() / 16.0)
	_sprite.hframes = _columns
	_sprite.vframes = 4
	_sprite.scale = Vector2.ONE * 1.3
	if not has_front_pose:
		_facing = 1
		_sprite.frame_coords = Vector2i(0, _facing)
	hit_pose_hold = 0.28
	sync_floor_height()


func _physics_process(delta: float) -> void:
	if not is_alive() or target.dead or target.intro_locked or is_in_group(&"immobilized_enemies"):
		if _attack_age >= 0.0:
			cancel_attack()
		else:
			encounter.call("withdraw_attack", self)
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	var offset: Vector2 = target.global_position - global_position
	var reach: float = 104.0 if is_beholder else (118.0 if projectile != null else 25.0)
	if _attack_age >= 0.0:
		var before: float = _attack_age
		_attack_age += delta
		if before < WINDUP and _attack_age >= WINDUP:
			_release_attack()
		if _attack_age >= ATTACK_LENGTH:
			cancel_attack()
		velocity = Vector2.ZERO
		return
	var in_range: bool = offset.length_squared() <= reach * reach and _clear_attack_path()
	if not in_range:
		encounter.call("withdraw_attack", self)
	if in_range and _cooldown <= 0.0 and bool(encounter.call("reserve_attack", self)):
		_attack_direction = offset.normalized()
		_face(_attack_direction)
		_attack_age = 0.0
		velocity = Vector2.ZERO
		return
	var direction: Vector2 = Vector2.ZERO if in_range else encounter.call("chase_direction", self)
	var previous: Vector2 = position
	velocity = direction * movement_speed + hit_velocity
	hit_velocity *= exp(-13.0 * delta)
	move_and_slide()
	if not bool(encounter.call("walkable", global_position)):
		position = previous
	velocity = (position - previous) / delta
	sync_floor_height()
	_face(offset if in_range else velocity)


func _process(delta: float) -> void:
	if dying:
		_death_age += delta
		var row: int = _facing if directional_death else 0
		_sprite.frame_coords = Vector2i(death_column + mini(int(_death_age * 12.0), death_frames - 1), row)
		return
	_age += delta
	_flash = maxf(0.0, _flash - delta * 7.0)
	(_sprite.material as ShaderMaterial).set_shader_parameter(&"flash_amount", _flash)
	var column: int = int(_age * 8.0) % 4
	if _attack_age >= 0.0:
		column = 8 + mini(3, int(_attack_age * 4.0 / ATTACK_LENGTH))
	elif _flash > 0.2 and hit_column >= 0:
		column = hit_column
	elif velocity.length_squared() > 25.0:
		column += 4
	_sprite.frame_coords = Vector2i(column, _facing)


func _face(direction: Vector2) -> void:
	if direction.length_squared() < 0.01:
		return
	if absf(direction.x) >= absf(direction.y):
		_facing = 1 if direction.x > 0.0 else 3
	elif not has_front_pose and direction.y > 0.0:
		if absf(direction.x) > 0.12 or _facing == 2:
			_facing = 3 if direction.x < 0.0 else 1
	else:
		_facing = 0 if direction.y > 0.0 else 2


func _clear_attack_path() -> bool:
	if absf(target.floor_height - floor_height) > 8.0:
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, target.global_position, 1)
	query.exclude = [target.get_rid(), get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _release_attack() -> void:
	if projectile != null:
		if is_beholder and not _clear_attack_path():
			return
		var direction: Vector2 = _attack_direction
		if is_beholder:
			var lead: Vector2 = (target.velocity * 0.13).limit_length(13.0)
			direction = global_position.direction_to(target.global_position + lead)
			_face(direction)
		var shot: SHOT = SHOT.new()
		shot.target = target
		shot.shooter = self
		shot.direction = direction
		shot.sheet = projectile
		shot.frames = 4
		shot.speed = 218.0 if is_beholder else 176.0
		shot.radius = 4.6 if is_beholder else 3.0
		shot.remaining = 1.0
		shot.damage = contact_damage
		shot.glow_color = tint
		shot.height_query = terrain_height
		shot._visual_height = floor_height
		shot.position = position
		if is_instance_valid(sfx):
			shot.player_hit.connect(sfx.player_hit.bind(species))
			sfx.queue_horde(species, SFX.Event.ATTACK, get_visual_center_of_mass())
		encounter.add_child(shot)
		if is_beholder:
			shot.art.scale = Vector2.ONE * 1.22
		return
	if is_instance_valid(sfx):
		sfx.queue_horde(species, SFX.Event.ATTACK, get_visual_center_of_mass())
	var offset: Vector2 = target.global_position - global_position
	if offset.length_squared() <= 30.0 * 30.0 and offset.normalized().dot(_attack_direction) >= 0.45 and _clear_attack_path():
		if not target.is_dashing() and not target.try_parry_enemy_attack(self, target.global_position):
			var before: float = target.health
			target.receive_contact_damage(contact_damage, _attack_direction, 24.0, self)
			if is_instance_valid(sfx) and target.health < before:
				sfx.player_hit(target.surface_world_position(), before - target.health, species)


func cancel_attack() -> void:
	_attack_age = -1.0
	_cooldown = 0.62
	encounter.call("withdraw_attack", self)


func sync_floor_height() -> void:
	floor_height = float(terrain_height.call(to_global(Vector2(0, 3))))
	_sprite.position = Vector2(0, -8.0 - roundf(floor_height))


func get_visual_center_of_mass() -> Vector2:
	return _sprite.global_position


func get_projectile_hurt_capsule() -> Dictionary:
	return {"center": _sprite.position, "radius": 7.0, "height": 18.0}


func finishing_color() -> Color:
	return tint
