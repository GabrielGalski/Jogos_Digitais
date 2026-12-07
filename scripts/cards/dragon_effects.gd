extends Node2D
const GAME_SFX: Script = preload("res://scripts/audio/game_sfx.gd")
## Secondary attacks and per-target heat for the Dragon cards.

const METEOR: Script = preload("res://scripts/bosses/dragon/dragon_meteor.gd")
const CONTACTS: Script = preload("res://scripts/combat/projectile_enemy_contacts.gd")
const WIND_EFFECT: Texture2D = preload("res://assets/cards/sets/dragon/mutacao/bater_de_asas_carmesim U12/efeito.png")
const HEAT_LIMIT: int = 3
const GREED_KILLS: int = 100
const METEOR_RANGE: float = 220.0
const METEOR_COUNT: int = 3
const METEOR_DAMAGE: float = 16.0
const WIND_REACH: float = 36.0
const WIND_RADIUS: float = 31.0
const WIND_FRAME_TIME: float = 0.043
const WIND_IMPACT_FRAME: int = 3
const WIND_FRAME_SIZE: int = 64
const WIND_PIVOT: Vector2 = Vector2(35, 38)
const WIND_SCALE: float = 2.0

var player: Player
var service: Node2D
var rewards: Node
var _heated_id: int = 0
var _heat_hits: int = 0
var _heat_generation: int = -1
var _winds: Array[Dictionary] = []


func primary_hit(runtime: CardCombatRuntime, attack: CardAttack, enemy: Node2D) -> void:
	if attack.infusion_effect != InfusionCard.EMBER_HEAT or attack.infusion_generation != runtime.infusion_generation:
		return
	if not service.call("valid_enemy", enemy):
		_heat_hits = 0
		_heated_id = 0
		return
	var id: int = enemy.get_instance_id()
	if _heated_id != id or _heat_generation != runtime.infusion_generation:
		_heated_id = id
		_heat_generation = runtime.infusion_generation
		_heat_hits = 0
	_heat_hits += 1
	if _heat_hits < HEAT_LIMIT:
		return
	_heat_hits = 0
	var at: Vector2 = CONTACTS.damage_center(enemy)
	service.call("visual", &"ember_burst", at, 0.22)
	attack.apply_secondary_hit(enemy, maxf(2.0, attack.damage * 0.65), Vector2.ZERO, service.call("effects"))


func enemy_kill(runtime: CardCombatRuntime, attack: CardAttack = null) -> void:
	if player.dead:
		return
	if runtime.mutation_effect() == MutationCard.DRAGON_GREED and (attack == null or attack.mutation_generation == runtime.mutation_generation):
		runtime.dragon_kills += 1
		if runtime.dragon_kills >= GREED_KILLS:
			runtime.dragon_kills -= GREED_KILLS
			rewards.call("queue_random_pack")
	if runtime.infusion_effect() != InfusionCard.DRAGON_METEOR or float(runtime.cooldowns.get(&"I12", 0.0)) > 0.0:
		return
	if attack != null and (attack.infusion_effect != InfusionCard.DRAGON_METEOR or attack.infusion_generation != runtime.infusion_generation):
		return
	var candidates: Array[Node2D] = []
	for enemy: Node2D in service.call("enemies"):
		if player.global_position.distance_squared_to(enemy.global_position) <= METEOR_RANGE * METEOR_RANGE:
			candidates.append(enemy)
	if candidates.is_empty():
		return
	var combat: CombatEffects = service.call("effects")
	runtime.cooldowns[&"I12"] = runtime.infusion_cooldown()
	var available: Array[Node2D] = candidates.duplicate()
	for index: int in range(METEOR_COUNT):
		if available.is_empty():
			available = candidates.duplicate()
		var target: Node2D = available.pop_at(combat.random.randi_range(0, available.size() - 1))
		var meteor: METEOR = METEOR.new()
		meteor.name = "AlliedDragonMeteor"
		meteor.position = target.global_position
		meteor.ground_height = float(service.call("height_at", meteor.position))
		meteor.aimed = true
		meteor.fall_time = 0.36 + 0.15 * index
		meteor.allied_impact = _meteor_impact.bind(attack, meteor.ground_height)
		add_child(meteor)


func _meteor_impact(at: Vector2, radius: float, attack: CardAttack, height: float) -> void:
	if player.dead:
		return
	GAME_SFX.play(self, GAME_SFX.METEOR, -19.0, &"WeaponSFX", 110)
	var combat: CombatEffects = service.call("effects")
	for enemy: Node2D in service.call("enemies"):
		var ground: Vector2 = enemy.global_position
		if ground.distance_squared_to(at) > radius * radius or not bool(service.call("can_reach_ground_target", at, height, enemy)):
			continue
		if attack != null:
			attack.apply_secondary_hit(enemy, METEOR_DAMAGE, at.direction_to(ground), combat)
		else:
			combat.apply_hit(enemy, METEOR_DAMAGE, at.direction_to(ground), 0.0)


func dash_started() -> void:
	# Resolve the wall query on the physics step, after the dash input.
	_winds.append({"origin": player.global_position, "direction": player.dash_direction, "age": 0.0})


func advance(delta: float, can_fight: bool) -> void:
	if _winds.is_empty():
		return
	if not can_fight:
		_winds.clear()
	else:
		for index: int in range(_winds.size() - 1, -1, -1):
			if not _advance_wind(_winds[index], delta):
				_winds.remove_at(index)
	queue_redraw()


func _advance_wind(wind: Dictionary, delta: float) -> bool:
	if not wind.has("at"):
		var origin: Vector2 = wind.origin
		var direction: Vector2 = wind.direction
		var center: Vector2 = origin + direction * WIND_REACH
		var wall: Dictionary = _ray(origin, center)
		if not wall.is_empty():
			center = (wall.position as Vector2) - direction * 2.0
		if not bool(service.call("has_floor", center)):
			center = origin
		wind.at = center
		wind.height = service.call("height_at", center)
	var before: float = wind.age
	wind.age = before + delta
	if before < WIND_FRAME_TIME * WIND_IMPACT_FRAME and float(wind.age) >= WIND_FRAME_TIME * WIND_IMPACT_FRAME:
		_explode_wind(wind.at, wind.direction, float(wind.height))
	return float(wind.age) < WIND_FRAME_TIME * 6.0


func _explode_wind(center: Vector2, direction: Vector2, height: float) -> void:
	GAME_SFX.play(self, GAME_SFX.WIND, -24.0, &"WeaponSFX", 180)
	var combat: CombatEffects = service.call("effects")
	for enemy: Node2D in service.call("enemies"):
		if not bool(service.call("valid_enemy", enemy)) or enemy.global_position.distance_squared_to(center) > WIND_RADIUS * WIND_RADIUS \
				or not bool(service.call("can_reach_ground_target", center, height, enemy)):
			continue
		var can_push: bool = enemy is CharacterBody2D and not bool(service.call("is_boss", enemy))
		var away: Vector2 = center.direction_to(enemy.global_position)
		if away.is_zero_approx():
			away = direction
		if combat.apply_hit(enemy, 5.0, away, 0.0) and can_push and bool(service.call("valid_enemy", enemy)):
			service.call("shove_enemy", enemy, away, 22.0)


func _ray(from: Vector2, to: Vector2) -> Dictionary:
	return get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, 1, [player.get_rid()]))


func _draw() -> void:
	for wind: Dictionary in _winds:
		if not wind.has("at"):
			continue
		var ground: Vector2 = wind.at
		var at: Vector2 = to_local(ground - Vector2(0, float(wind.height))).round()
		var frame: int = mini(int(float(wind.age) / WIND_FRAME_TIME), 5)
		var source: Vector2 = Vector2(frame % 3, floori(frame / 3.0)) * WIND_FRAME_SIZE
		var size: Vector2 = Vector2.ONE * WIND_FRAME_SIZE
		draw_texture_rect_region(WIND_EFFECT, Rect2(at - WIND_PIVOT * WIND_SCALE, size * WIND_SCALE), Rect2(source, size))
