extends StaticBody2D
## Visual encounter controller: throne intro, Skybreaker, chase and melee loop.

signal encounter_started
signal skybreaker_started
signal launch_left_camera
signal target_locked(position: Vector2)
signal impact_started(position: Vector2)
signal area_damage_requested(position: Vector2, radius: float, damage: float)
signal melee_started
signal melee_damage_requested(position: Vector2, radius: float, damage: float)
signal skybreaker_finished
signal health_changed(current: float, maximum: float)
signal defeated
signal defeat_animation_finished
const RUN_DIFFICULTY: Script = preload("res://scripts/game/run_difficulty.gd")
const FINISHING_RAY: Script = preload("res://scripts/combat/effects/enemy_finishing_ray.gd")

@export_category("Combat balance")
@export var max_resistance: float = 156.0
var health: float = 156.0
var damage_flash: Tween
enum State {
	SITTING,
	PLAYER_APPROACH,
	THRONE_PAUSE,
	THRONE_STANDING,
	THRONE_PROPULSION,
	SKYBREAKER_PREPARE,
	LAUNCHING,
	OFFSCREEN,
	DESCENDING,
	HIT_1,
	HIT_2,
	RECOVERY,
	CHASE,
	MELEE_PREPARE,
	MELEE_ATTACK,
	MELEE_RECOVERY,
	INTRO_DIALOGUE,
	WEAPON_REVEAL,
	HORDE,
	WAIT_RETURN,
	DEFEATED,
}

const DEFEATED_FRAMES: Array[Texture2D] = [
	preload("res://assets/enemies/minotaur/elite/defeated/defeated1.png"),
	preload("res://assets/enemies/minotaur/elite/defeated/defeated2.png"),
	preload("res://assets/enemies/minotaur/elite/defeated/defeated3.png"),
	preload("res://assets/enemies/minotaur/elite/defeated/defeated4.png"),
	preload("res://assets/enemies/minotaur/elite/defeated/defeated5.png"),
]

const STANDING = preload("res://assets/enemies/minotaur/elite/animation/propulsion/standing.png")
const PROPULSION = preload("res://assets/enemies/minotaur/elite/animation/propulsion/propulsion.png")
const LAUNCH = preload("res://assets/enemies/minotaur/elite/animation/propulsion/propulsion_fly.png")
const FLYING = preload("res://assets/enemies/minotaur/elite/animation/skybreaker/flying_redimensioned.png")
const HIT_1_TEXTURE = preload("res://assets/enemies/minotaur/elite/animation/skybreaker/hit1_redimensioned.png")
const HIT_2_TEXTURE = preload("res://assets/enemies/minotaur/elite/animation/skybreaker/hit2_redimensioned.png")
const SKYBREAKER_PREPARE_FRAMES = [
	preload("res://assets/enemies/minotaur/elite/skybreaker_jump/prepare1.png"),
	preload("res://assets/enemies/minotaur/elite/skybreaker_jump/prepare2.png"),
	preload("res://assets/enemies/minotaur/elite/skybreaker_jump/prepare3.png"),
]
const WALK_FRAMES = [
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk1.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk2.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk3.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk4.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk5.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk6.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk7.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk8.png"),
	preload("res://assets/enemies/minotaur/elite/walk/minotaur_elite_walk9.png"),
]
const MELEE_PREPARE_FRAMES = [
	preload("res://assets/enemies/minotaur/elite/attack/prepare/prepare1.png"),
	preload("res://assets/enemies/minotaur/elite/attack/prepare/prepare2.png"),
	preload("res://assets/enemies/minotaur/elite/attack/prepare/prepare3.png"),
]
const MELEE_ATTACK_FRAMES = [
	preload("res://assets/enemies/minotaur/elite/attack/attack/attack1.png"),
	preload("res://assets/enemies/minotaur/elite/attack/attack/attack2.png"),
	preload("res://assets/enemies/minotaur/elite/attack/attack/attack3.png"),
	preload("res://assets/enemies/minotaur/elite/attack/attack/attack4.png"),
	preload("res://assets/enemies/minotaur/elite/attack/attack/attack5.png"),
]

const THRONE_STANDING_DURATION := 0.50
const THRONE_PROPULSION_DURATION := 0.18
const LAUNCH_DURATION := 0.45
const OFFSCREEN_DURATION := 2.25
const TARGET_LOCK_TIME := 2.05
const WARNING: Script = preload("res://scripts/visual/booster_exclamation.gd")
const DESCENT_DURATION := 0.65
const LANDING_WARNING_LEAD: float = 0.38
const HIT_1_DURATION := 0.12
const HIT_2_DURATION := 0.18
const RECOVERY_DURATION: float = 0.34
const QUICK_PREPARE_FRAME: float = 0.065
const QUICK_LAUNCH: float = 0.28
const QUICK_TRACK: float = 0.34
const QUICK_OFFSCREEN: float = 0.50
const QUICK_DESCENT: float = 0.32
const QUICK_HIT_1: float = 0.06
const QUICK_HIT_2: float = 0.11
const MELEE_PREPARE_FRAME: float = 0.065
const WALK_FRAME_DURATION := 0.09
const ATTACK_FRAME_DURATION: float = 0.065
const MELEE_RECOVERY_DURATION: float = 0.26
const MELEE_KNOCKBACK: float = 205.0
const LANDING_KNOCKBACK: float = 252.0
const LARGE_FRAME_FOOT := Vector2(64, 93)
const FLYING_FRAME_FOOT := Vector2(64, 96)
const HIT_1_FRAME_FOOT := Vector2(63, 96)
const HIT_2_FRAME_FOOT := Vector2(57, 96)
# Anchors follow the body, not the axe, impact effect or transparent canvas.
const WALK_FOOT_X := [25.0, 28.0, 28.0, 25.0, 24.0, 23.0, 26.0, 26.0, 25.0]
const ATTACK_FOOT_X := [37.0, 40.0, 24.0, 24.0, 24.0]
const GROUND_FOOT_Y := 48.0
const ACTOR_DRAW_LAYER := 2
const AIR_SHADOW_START_SCALE := Vector2(1.8, 0.75)
const AIR_SHADOW_END_SCALE := Vector2(4.0, 1.8)

@export var intro_dialogue: DialogueSequence = preload("res://resources/dialogue/asterion_intro.tres")

@export var intro_destination := Vector2(0, -192)
@export var intro_pause_duration := 0.50
@export var intro_walk_speed := 82.0
@export var auto_start_encounter := true
@export var chase_speed := 76.0
@export var melee_range := 32.0
@export var melee_hit_range := 38.0
@export var melee_damage := 9.0
@export var impact_radius := 40.0
@export var preview_damage := 12.0
@export var melee_decision_cooldown := 0.48
@export var skybreaker_decision_cooldown := 1.65
@export_range(0.0, 1.0) var shake_intensity := 1.0

var state: State = State.SITTING
var state_time := 0.0
var elapsed := 0.0
var impact_position := Vector2.ZERO
var target_is_locked := false
var air_chase_velocity: Vector2 = Vector2.ZERO
var damage_emitted := false
var melee_damage_emitted := false
var launch_position := Vector2.ZERO
var descent_position := Vector2.ZERO
var intro_started := false
var facing_left := false
var shake_time := 0.0
var shake_duration := 0.0
var shake_pixels := 0.0
var shake_screen_pixels: float = 0.0
var shake_angle := 0.0
var camera_offset := Vector2.ZERO
var camera_rotation := 0.0
var camera_ignore_rotation := true
var _sense_left: float = 0.0
var _observation: EnemyAIObservation
var _decision: EnemyAIDecision
var _opening_jump: bool = false
var _follow_up_used: bool = false
var _landing_fallback: Vector2 = Vector2.INF
var _melee_direction: Vector2 = Vector2.RIGHT

@onready var tutorial_encounter: Node = $TutorialEncounter
@onready var dialogue_box: DialogueBox = $IntroDialogue
@onready var arena: Node2D = get_parent()
@onready var actor: CharacterBody2D = $Actor
@onready var visual: Sprite2D = $Actor/Visual
@onready var field_skybreaker_visual: Sprite2D = $Actor/FieldSkybreakerVisual
@onready var body_shape: CollisionShape2D = $Actor/BodyCollision
var _landing_warning: AnimatedSprite2D

@onready var shadow: Node2D = $Actor/GroundShadow
@onready var effect: Node2D = $ImpactEffect
@onready var ai: AsterionAI = $AI
@onready var ai_world_sensor: EnemyAIWorldSensor2D = $AIWorldSensor
@onready var player: Player = arena.get_node("Mox") as Player
@onready var camera: Camera2D = player.get_node("Camera2D")


func _ready() -> void:
	_landing_warning = WARNING.warning_sprite(get_tree())
	_landing_warning.z_index = ACTOR_DRAW_LAYER + 1
	_landing_warning.hide()
	add_child(_landing_warning)
	max_resistance = RUN_DIFFICULTY.enemy_health(max_resistance)
	health = max_resistance
	dialogue_box.dialogue_finished.connect(_on_intro_dialogue_finished)
	# Arena composition installs the shared melee/sword kit in its parent's _ready.
	tutorial_encounter.call_deferred(&"setup", self, arena, player, dialogue_box)
	ai_world_sensor.configure(arena, Rect2(arena.to_global(player.arena_bounds.position), player.arena_bounds.size * arena.global_scale))
	actor.add_to_group(&"enemy_ai_actor")
	actor.set_meta(&"enemy_ai_is_elite", true)
	ai.elite_profile.attack_range = maxf(melee_range - ai_world_sensor.attack_slot_radius, 1.0)
	ai.elite_profile.preferred_distance = melee_range
	ai.elite_profile.attack_cooldown = melee_decision_cooldown
	ai.elite_profile.special_cooldown = skybreaker_decision_cooldown
	ai.skybreaker_min_distance = melee_range * 2.6
	ai.elite_profile.special_min_distance = ai.skybreaker_min_distance


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F8 or event.keycode == KEY_F8):
		if start_skybreaker():
			get_viewport().set_input_as_handled()


func start_skybreaker() -> bool:
	if state not in [State.CHASE, State.MELEE_PREPARE, State.MELEE_ATTACK, State.MELEE_RECOVERY]:
		return false
	_opening_jump = false
	_follow_up_used = false
	_prepare_skybreaker()
	return true


func _prepare_skybreaker() -> void:
	_capture_camera()
	elapsed = 0.0
	target_is_locked = false
	damage_emitted = false
	impact_position = Vector2.ZERO
	actor.velocity = Vector2.ZERO
	_set_ground_pose(SKYBREAKER_PREPARE_FRAMES[0])
	_enter(State.SKYBREAKER_PREPARE)
	skybreaker_started.emit()


func _physics_process(delta: float) -> void:
	if actor.visible:
		actor.z_index = 1 if actor.global_position.y < global_position.y else ACTOR_DRAW_LAYER
	_update_shake(delta)
	if can_receive_damage() and actor.is_in_group(&"immobilized_enemies"):
		actor.velocity = Vector2.ZERO
		return
	match state:
		State.SITTING:
			if auto_start_encounter and not intro_started and arena.entrance_complete and _throne_is_visible():
				_begin_player_approach()
		State.PLAYER_APPROACH:
			_update_player_approach(delta)
		State.THRONE_PAUSE:
			_tick_timed_state(delta, intro_pause_duration, _begin_intro_dialogue)
		State.THRONE_STANDING:
			_tick_timed_state(delta, THRONE_STANDING_DURATION, _finish_throne_standing)
		State.THRONE_PROPULSION:
			_tick_timed_state(delta, THRONE_PROPULSION_DURATION, _finish_throne_propulsion)
		State.SKYBREAKER_PREPARE:
			_update_skybreaker_prepare(delta)
		State.LAUNCHING:
			_update_launch(delta)
		State.OFFSCREEN:
			_update_offscreen(delta)
		State.DESCENDING:
			_update_descent(delta)
		State.HIT_1:
			_tick_timed_state(delta, HIT_1_DURATION if _opening_jump else QUICK_HIT_1, _finish_hit_1)
		State.HIT_2:
			_tick_timed_state(delta, HIT_2_DURATION if _opening_jump else QUICK_HIT_2, _finish_hit_2)
		State.RECOVERY:
			_tick_timed_state(delta, RECOVERY_DURATION, _finish_skybreaker)
		State.CHASE:
			_update_chase(delta)
		State.MELEE_PREPARE:
			_update_melee_prepare(delta)
		State.MELEE_ATTACK:
			_update_melee_attack(delta)
		State.MELEE_RECOVERY:
			_tick_timed_state(delta, MELEE_RECOVERY_DURATION, _finish_melee_recovery)
		State.DEFEATED:
			_update_defeated(delta)

func can_receive_damage() -> bool:
	return health > 0.0 and state in [State.CHASE, State.MELEE_PREPARE, State.MELEE_ATTACK, State.MELEE_RECOVERY, State.SKYBREAKER_PREPARE, State.HIT_1, State.HIT_2, State.RECOVERY]

func take_damage(amount: float) -> void:
	if not can_receive_damage() or player.dead or amount <= 0.0:
		return
	health = maxf(0.0, health - ceilf(amount / 3.0) * 3.0)
	health_changed.emit(health, max_resistance)
	if health <= 0.0:
		_enter_defeated()
		return
	if damage_flash and damage_flash.is_valid():
		damage_flash.kill()
	visual.modulate = Color(2.0, 1.4, 1.4)
	damage_flash = create_tween()
	damage_flash.tween_property(visual, "modulate", Color.WHITE, 0.12)

func _enter_defeated() -> void:
	_enter(State.DEFEATED)
	ai.enabled = false
	actor.velocity = Vector2.ZERO
	actor.remove_from_group(&"enemy_ai_actor")
	body_shape.set_deferred("disabled", true)
	damage_emitted = true
	melee_damage_emitted = true
	shake_time = 0.0
	_restore_camera()
	_restore_ground_shadow()
	shadow.hide()
	if damage_flash and damage_flash.is_valid():
		damage_flash.kill()
	visual.modulate = Color.WHITE
	_set_pose(DEFEATED_FRAMES[0], Vector2(32, 48))
	FINISHING_RAY.play(self, visual)
	defeated.emit()

func _update_defeated(delta: float) -> void:
	var previous: float = state_time
	state_time += delta
	var frame: int = mini(int(state_time / 0.16), DEFEATED_FRAMES.size() - 1)
	_set_pose(DEFEATED_FRAMES[frame], Vector2(32, 48))
	if previous < 0.8 and state_time >= 0.8:
		defeat_animation_finished.emit()


func restore_defeated() -> void:
	health = 0.0
	_enter(State.DEFEATED)
	set_physics_process(false)
	ai.enabled = false
	actor.velocity = Vector2.ZERO
	actor.remove_from_group(&"enemy_ai_actor")
	body_shape.set_deferred("disabled", true)
	shadow.hide()
	_set_pose(DEFEATED_FRAMES.back(), Vector2(32, 48))


func _begin_player_approach() -> void:
	intro_started = true
	player.intro_locked = true
	player.velocity = Vector2.ZERO
	player.body.set_motion(arena.to_global(intro_destination) - player.global_position)
	_enter(State.PLAYER_APPROACH)
	encounter_started.emit()


func _update_player_approach(delta: float) -> void:
	var destination := arena.to_global(intro_destination)
	var distance := player.global_position.distance_to(destination)
	if distance <= intro_walk_speed * delta:
		player.global_position = destination
		player.velocity = Vector2.ZERO
		player.body.set_motion(Vector2.ZERO)
		_enter(State.THRONE_PAUSE)
		return
	player.global_position = player.global_position.move_toward(destination, intro_walk_speed * delta)


func _begin_intro_dialogue() -> void:
	# Keep the seated idle and the existing player lock until the first takeoff.
	_enter(State.INTRO_DIALOGUE)
	player.velocity = Vector2.ZERO
	player.body.set_motion(Vector2.ZERO)
	tutorial_encounter.begin_dialogue()


func _on_intro_dialogue_finished(sequence_id: StringName) -> void:
	if state != State.INTRO_DIALOGUE:
		return
	tutorial_encounter.on_dialogue_finished(sequence_id)


func _start_from_throne() -> void:
	_opening_jump = true
	_follow_up_used = false
	_capture_camera()
	elapsed = 0.0
	target_is_locked = false
	damage_emitted = false
	impact_position = Vector2.ZERO
	# Keep the same canvas, transform and throne ordering through both anticipation poses.
	$Asterion.play(&"standing")
	actor.hide()
	shadow.hide()
	_enter(State.THRONE_STANDING)
	skybreaker_started.emit()


func _finish_throne_standing() -> void:
	$Asterion.play(&"propulsion")
	_enter(State.THRONE_PROPULSION)


func _finish_throne_propulsion() -> void:
	$Asterion.hide()
	actor.global_position = $LaunchOrigin.global_position
	_set_pose(LAUNCH, LARGE_FRAME_FOOT)
	actor.reset_physics_interpolation()
	actor.show()
	_begin_launch()


func _update_skybreaker_prepare(delta: float) -> void:
	state_time += delta
	elapsed += delta
	var frame: int = mini(int(state_time / QUICK_PREPARE_FRAME), SKYBREAKER_PREPARE_FRAMES.size() - 1)
	_set_ground_pose(SKYBREAKER_PREPARE_FRAMES[frame])
	if state_time >= QUICK_PREPARE_FRAME * SKYBREAKER_PREPARE_FRAMES.size():
		_show_field_skybreaker_launch()
		_begin_launch()


func _begin_launch() -> void:
	air_chase_velocity = Vector2.ZERO
	ai.notify_special_attack_committed(skybreaker_decision_cooldown)
	ai.notify_attack_committed(RECOVERY_DURATION)
	launch_position = actor.global_position
	var target_landing: Vector2 = _find_landing(player.global_position + Vector2(0, 7))
	_landing_fallback = target_landing if target_landing.is_finite() else _find_landing(launch_position)
	if not _landing_fallback.is_finite():
		player.intro_locked = false
		_finish_skybreaker()
		return
	impact_position = _landing_fallback
	actor.velocity = Vector2.ZERO
	# Chains hang in front of the arena and must also occlude the airborne boss.
	actor.z_index = ACTOR_DRAW_LAYER
	body_shape.set_deferred("disabled", true)
	_prepare_air_shadow()
	_update_air_shadow(0.0)
	_shake(6.0, 2.5, 0.45)
	_enter(State.LAUNCHING)


func _update_launch(delta: float) -> void:
	state_time += delta
	elapsed += delta
	var duration: float = LAUNCH_DURATION if _opening_jump else QUICK_LAUNCH
	var t := clampf(state_time / duration, 0.0, 1.0)
	var end_y := minf(launch_position.y - 180.0, _camera_top() - 80.0)
	actor.global_position = launch_position.lerp(Vector2(launch_position.x, end_y), 1.0 - pow(1.0 - t, 2.0))
	if not target_is_locked:
		_track_air_target(delta)
	_update_air_shadow(t * 0.15)
	if state_time >= duration:
		actor.hide()
		_set_pose(FLYING, FLYING_FRAME_FOOT)
		if player.intro_locked:
			player.intro_locked = false
			player.body.set_motion(Vector2.ZERO)
		_enter(State.OFFSCREEN)
		launch_left_camera.emit()


func _update_offscreen(delta: float) -> void:
	state_time += delta
	elapsed += delta
	if not target_is_locked:
		_track_air_target(delta)
	var lock_time: float = TARGET_LOCK_TIME if _opening_jump else QUICK_TRACK
	var flight_time: float = OFFSCREEN_DURATION if _opening_jump else QUICK_OFFSCREEN
	var tracking_progress: float = clampf(state_time / lock_time, 0.0, 1.0)
	_update_air_shadow(0.15 + tracking_progress * 0.55)
	if not target_is_locked and state_time >= lock_time:
		var landing: Vector2 = _find_landing(impact_position)
		impact_position = landing if landing.is_finite() else _landing_fallback
		_update_air_shadow(0.70)
		target_is_locked = true
		target_locked.emit(impact_position)
	if not _opening_jump and target_is_locked and state_time >= flight_time - (LANDING_WARNING_LEAD - QUICK_DESCENT):
		_show_landing_warning()
	if state_time >= flight_time:
		descent_position = Vector2(impact_position.x, minf(_camera_top() - 48.0, impact_position.y - 180.0))
		actor.global_position = descent_position
		actor.reset_physics_interpolation()
		actor.show()
		_enter(State.DESCENDING)


func _update_descent(delta: float) -> void:
	state_time += delta
	elapsed += delta
	var duration: float = DESCENT_DURATION if _opening_jump else QUICK_DESCENT
	var t := clampf(state_time / duration, 0.0, 1.0)
	actor.global_position = descent_position.lerp(impact_position, t * t)
	_update_air_shadow(0.70 + t * 0.30)
	if state_time >= duration - LANDING_WARNING_LEAD:
		_show_landing_warning()
	if state_time >= duration:
		actor.global_position = impact_position
		shadow.hide()
		_set_pose(HIT_1_TEXTURE, HIT_1_FRAME_FOOT)
		_enter(State.HIT_1)


func _show_landing_warning() -> void:
	if _landing_warning.visible:
		return
	_landing_warning.global_position = impact_position - Vector2(0.0, 8.0)
	_landing_warning.show()
	_landing_warning.play(&"idle")


func _finish_hit_1() -> void:
	_set_pose(HIT_2_TEXTURE, HIT_2_FRAME_FOOT)
	_enter(State.HIT_2)
	_impact()


func _finish_hit_2() -> void:
	var distance: float = impact_position.distance_to(player.global_position + Vector2(0, 3))
	if not _follow_up_used and not player.dead and distance > impact_radius + 22.0 \
			and _find_landing(player.global_position + Vector2(0, 7)).is_finite():
		_follow_up_used = true
		_opening_jump = false
		_restore_ground_shadow()
		shadow.show()
		_restore_camera()
		_prepare_skybreaker()
		return
	_set_ground_pose(WALK_FRAMES[0])
	_enter(State.RECOVERY)


func _finish_skybreaker() -> void:
	_enter_chase()
	skybreaker_finished.emit()


func _finish_melee_recovery() -> void:
	_enter_chase()


func _enter_chase() -> void:
	ai.reset_decision_timer()
	ai_world_sensor.reset_route()
	_sense_left = 0.0
	actor.z_index = ACTOR_DRAW_LAYER
	actor.show()
	_restore_ground_shadow()
	shadow.show()
	_set_ground_pose(WALK_FRAMES[0])
	_enter(State.CHASE)
	_enable_body_when_clear()
	_restore_camera()


func _update_chase(delta: float) -> void:
	_enable_body_when_clear()
	_sense_left -= delta
	if _sense_left <= 0.0 or _observation == null:
		var sense_delta: float = 0.12
		var can_plan_special: bool = ai.special_cooldown_remaining <= 0.12 and actor.global_position.distance_to(player.global_position) >= ai.skybreaker_min_distance
		var landing_valid: bool = can_plan_special and _find_landing(player.global_position + Vector2(0.0, 7.0)).is_finite()
		_observation = ai_world_sensor.build_observation(actor, player,
			EnemyAIEnums.Objective.PRESSURE_TARGET, melee_range, landing_valid, sense_delta)
		_sense_left = sense_delta
		ai.reset_decision_timer()
	_decision = ai.evaluate(_observation, delta)
	var decision: EnemyAIDecision = _decision
	actor.set_meta(&"enemy_ai_intent", decision.intent)
	if _execute_ai_attack(decision, _observation):
		return
	var movement_speed: float = chase_speed
	if decision.intent == EnemyAIEnums.Intent.RECOVER:
		movement_speed *= 0.55
	if decision.lock_movement or decision.intent in [EnemyAIEnums.Intent.HOLD, EnemyAIEnums.Intent.DISABLED]:
		actor.velocity = Vector2.ZERO
	else:
		actor.velocity = ai_world_sensor.safe_velocity(actor, decision.movement_direction * movement_speed, delta)
	if actor.velocity.length_squared() > 0.0001:
		_update_facing(actor.velocity.x)
		actor.move_and_slide()
	state_time += delta
	var frame: int = int(state_time / WALK_FRAME_DURATION) % WALK_FRAMES.size() if actor.velocity.length_squared() > 0.01 else 0
	_set_ground_pose(WALK_FRAMES[frame])


func _execute_ai_attack(decision: EnemyAIDecision, observation: EnemyAIObservation) -> bool:
	if decision.intent != EnemyAIEnums.Intent.PREPARE:
		return false
	actor.velocity = Vector2.ZERO
	if decision.attack_id == ai.skybreaker_attack_id:
		return start_skybreaker()
	if decision.attack_id == ai.melee_attack_id:
		if actor.global_position.distance_to(player.global_position + Vector2(0, 3)) > melee_range or not ai_world_sensor._has_line_of_sight(actor, player, player.global_position):
			ai.reset_decision_timer()
			_sense_left = 0.0
			return false
		ai.notify_attack_committed(melee_decision_cooldown)
		_begin_melee_prepare(observation.target_position - observation.self_position)
		return true
	return false


func _begin_melee_prepare(to_player: Vector2) -> void:
	melee_damage_emitted = false
	_melee_direction = to_player.normalized() if not to_player.is_zero_approx() else Vector2.RIGHT
	_update_facing(to_player.x)
	_set_ground_pose(MELEE_PREPARE_FRAMES[0])
	_enter(State.MELEE_PREPARE)
	melee_started.emit()


func _update_melee_prepare(delta: float) -> void:
	state_time += delta
	var frame: int = mini(int(state_time / MELEE_PREPARE_FRAME), MELEE_PREPARE_FRAMES.size() - 1)
	_set_ground_pose(MELEE_PREPARE_FRAMES[frame])
	if state_time >= MELEE_PREPARE_FRAME * MELEE_PREPARE_FRAMES.size():
		_set_attack_pose(MELEE_ATTACK_FRAMES[0])
		_enter(State.MELEE_ATTACK)


func _update_melee_attack(delta: float) -> void:
	state_time += delta
	var frame := mini(int(state_time / ATTACK_FRAME_DURATION), MELEE_ATTACK_FRAMES.size() - 1)
	_set_attack_pose(MELEE_ATTACK_FRAMES[frame])
	if frame >= 2 and not melee_damage_emitted:
		_melee_impact()
	if state_time >= ATTACK_FRAME_DURATION * MELEE_ATTACK_FRAMES.size():
		_set_ground_pose(WALK_FRAMES[0])
		_enter(State.MELEE_RECOVERY)


func _melee_impact() -> void:
	melee_damage_emitted = true
	melee_damage_requested.emit(actor.global_position, melee_hit_range, melee_damage)
	var offset: Vector2 = player.global_position - actor.global_position
	if offset.length() <= melee_hit_range and (offset.is_zero_approx() or offset.normalized().dot(_melee_direction) >= 0.25):
		_hit_player(actor.global_position, melee_damage, MELEE_KNOCKBACK, _melee_direction)


func _tick_timed_state(delta: float, duration: float, completion: Callable) -> void:
	state_time += delta
	elapsed += delta
	if state_time >= duration:
		completion.call()


func _enter(next_state: State) -> void:
	if state == State.DESCENDING and next_state != State.DESCENDING:
		_landing_warning.hide()
		_landing_warning.stop()
	actor.set_meta(&"enemy_ai_is_attacking", next_state in [State.MELEE_PREPARE, State.MELEE_ATTACK])
	state = next_state
	state_time = 0.0


func _set_pose(texture: Texture2D, foot: Vector2) -> void:
	field_skybreaker_visual.hide()
	visual.show()
	visual.texture = texture
	visual.flip_h = facing_left
	_apply_foot_anchor(texture, foot)


func _show_field_skybreaker_launch() -> void:
	visual.hide()
	field_skybreaker_visual.show()
	field_skybreaker_visual.flip_h = not facing_left
	var anchor_x := 37.0
	if field_skybreaker_visual.flip_h:
		anchor_x = field_skybreaker_visual.texture.get_width() - anchor_x
	field_skybreaker_visual.offset = -Vector2(anchor_x, GROUND_FOOT_Y)


func _apply_foot_anchor(texture: Texture2D, foot: Vector2) -> void:
	var anchor := foot
	if visual.flip_h:
		anchor.x = texture.get_width() - anchor.x
	visual.offset = -anchor


func _set_ground_pose(texture: Texture2D) -> void:
	field_skybreaker_visual.hide()
	visual.show()
	var walk_frame := WALK_FRAMES.find(texture)
	var foot_x := 23.0
	if walk_frame >= 0:
		foot_x = WALK_FOOT_X[walk_frame]
	var jump_frame := SKYBREAKER_PREPARE_FRAMES.find(texture)
	if jump_frame >= 0:
		foot_x = 37.0
	visual.texture = texture
	# Ground jump preparation faces left in the source; walk/melee face right.
	visual.flip_h = not facing_left if jump_frame >= 0 else facing_left
	_apply_foot_anchor(texture, Vector2(foot_x, GROUND_FOOT_Y))


func _set_attack_pose(texture: Texture2D) -> void:
	var frame := MELEE_ATTACK_FRAMES.find(texture)
	_set_pose(texture, Vector2(ATTACK_FOOT_X[maxi(frame, 0)], GROUND_FOOT_Y))


func _update_facing(horizontal_delta: float) -> void:
	if not is_zero_approx(horizontal_delta):
		facing_left = horizontal_delta < 0.0


func _throne_is_visible() -> bool:
	var half_view := get_viewport_rect().size * 0.5 / camera.zoom
	var view_rect := Rect2(camera.get_screen_center_position() - half_view, half_view * 2.0).grow(-6.0)
	var throne_rect := Rect2(global_position + Vector2(-36, -82), Vector2(72, 92))
	return view_rect.intersects(throne_rect)


func _camera_top() -> float:
	var inverse := get_viewport().get_canvas_transform().affine_inverse()
	var size := get_viewport_rect().size
	return minf((inverse * Vector2.ZERO).y, (inverse * Vector2(size.x, 0)).y)


func _find_landing(wanted: Vector2) -> Vector2:
	# Test the full footprint against the arena, including the throne and holes.
	var bounds: Rect2 = player.movement_bounds.grow(-14.0)
	var center: Vector2 = arena.to_global(arena.to_local(wanted).clamp(bounds.position, bounds.end))
	var query: PhysicsShapeQueryParameters2D = _footprint_query(1)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var footprint: Transform2D = query.transform
	var offset: Vector2 = footprint.origin - actor.global_position
	for ring in range(9):
		for step in range(1 if ring == 0 else 16):
			var candidate: Vector2 = center + Vector2.from_angle(TAU * float(step) / 16.0) * float(ring) * 8.0
			if not bounds.has_point(arena.to_local(candidate)) or not bool(arena.call("is_sword_ground_point", candidate)):
				continue
			footprint.origin = candidate + offset
			query.transform = footprint
			if space.intersect_shape(query, 1).is_empty():
				return candidate
	return Vector2.INF


func _footprint_query(mask: int) -> PhysicsShapeQueryParameters2D:
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform
	query.exclude = [actor.get_rid()]
	query.collision_mask = mask
	return query


func _impact() -> void:
	if damage_emitted:
		return
	damage_emitted = true
	for enemy: Node in get_tree().get_nodes_in_group(&"minotaurs"):
		if enemy is Minotaur and enemy.is_alive() and enemy.global_position.distance_to(impact_position) <= impact_radius:
			enemy.take_damage(preview_damage)
			if enemy.is_alive():
				enemy.receive_impact(impact_position.direction_to(enemy.global_position), 100.0, 0.15)
	impact_started.emit(impact_position)
	area_damage_requested.emit(impact_position, impact_radius, preview_damage)
	effect.global_position = impact_position
	effect.start(impact_radius)
	_shake(12.0, 4.0, 0.38)
	var shape := CircleShape2D.new()
	shape.radius = impact_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0, impact_position)
	query.collision_mask = player.collision_layer
	query.exclude = [actor.get_rid(), get_rid()]
	for result in get_world_2d().direct_space_state.intersect_shape(query, 64):
		if result.collider == player:
			var fallback_direction: Vector2 = launch_position.direction_to(impact_position)
			_hit_player(impact_position, preview_damage, LANDING_KNOCKBACK, fallback_direction)
			break


func _hit_player(origin: Vector2, damage: float, knockback: float, fallback_direction: Vector2) -> void:
	if player.dead or player.is_dashing():
		return
	var target: Vector2 = player.global_position
	var direction: Vector2 = origin.direction_to(target)
	if not direction.is_zero_approx():
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin, target, 1)
		ray.exclude = [actor.get_rid(), player.get_rid()]
		if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			return
	else:
		direction = fallback_direction if not fallback_direction.is_zero_approx() else Vector2.DOWN
	if not player.try_parry_enemy_attack(actor, target):
		player.receive_contact_damage(roundi(damage), direction, knockback, self)


func _track_air_target(delta: float) -> void:
	# Critically damped pursuit: continuous position and velocity through direction changes.
	# Flight crosses holes; only the committed landing needs a terrain correction.
	var wanted: Vector2 = player.global_position + Vector2(0, 7)
	var offset: Vector2 = impact_position - wanted
	var response: float = 10.0
	var decay: float = exp(-response * delta)
	var impulse: Vector2 = (air_chase_velocity + offset * response) * delta
	impact_position = wanted + (offset + impulse) * decay
	air_chase_velocity = (air_chase_velocity - impulse * response) * decay


func _prepare_air_shadow() -> void:
	if shadow.get_parent() != self:
		shadow.reparent(self, true)
	shadow.show_behind_parent = false
	shadow.z_index = ACTOR_DRAW_LAYER - 1
	shadow.show()


func _update_air_shadow(progress: float) -> void:
	var growth: float = clampf(progress, 0.0, 1.0)
	shadow.global_position = impact_position
	shadow.scale = AIR_SHADOW_START_SCALE.lerp(AIR_SHADOW_END_SCALE, growth)
	shadow.modulate.a = lerpf(0.75, 1.0, growth)


func _restore_ground_shadow() -> void:
	if shadow.get_parent() != actor:
		shadow.reparent(actor, false)
	shadow.position = Vector2.ZERO
	shadow.scale = Vector2(1.0, 0.38)
	shadow.modulate.a = 1.0
	shadow.show_behind_parent = true
	shadow.z_index = -1


func _enable_body_when_clear() -> void:
	if not body_shape.disabled:
		return
	var query: PhysicsShapeQueryParameters2D = _footprint_query(player.collision_layer | 1)
	if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		body_shape.set_deferred("disabled", false)


func _capture_camera() -> void:
	var rig: Node = _gameplay_camera_rig()
	camera_offset = rig.call("get_encounter_offset") as Vector2 if rig != null else camera.offset
	camera_rotation = camera.rotation
	camera_ignore_rotation = camera.ignore_rotation


func _shake(pixels: float, degrees: float, duration: float) -> void:
	shake_time = duration
	shake_duration = duration
	shake_screen_pixels = pixels
	# Keep the authored shake in screen pixels at every selected distance.
	shake_pixels = pixels / maxf(camera.zoom.x, 0.01)
	shake_angle = deg_to_rad(degrees)
	camera.ignore_rotation = false


func _update_shake(delta: float) -> void:
	if shake_time <= 0.0:
		return
	shake_time = maxf(0.0, shake_time - delta)
	var t := shake_duration - shake_time
	var strength := pow(shake_time / shake_duration, 2.0) * shake_intensity
	# Backspace and dash can change zoom while an impact is still shaking.
	shake_pixels = shake_screen_pixels / maxf(camera.zoom.x, 0.01)
	_write_camera_offset(camera_offset + Vector2(sin(t * 95), cos(t * 77)) * shake_pixels * strength)
	camera.rotation = camera_rotation + sin(t * 51) * shake_angle * strength
	if shake_time <= 0.0:
		_restore_camera()


func _restore_camera() -> void:
	if is_instance_valid(camera):
		_write_camera_offset(camera_offset)
		camera.rotation = camera_rotation
		camera.ignore_rotation = camera_ignore_rotation


func _gameplay_camera_rig() -> Node:
	return player.get_node_or_null("GameplayKit/GameplayCameraRig") if is_instance_valid(player) else null


func _write_camera_offset(value: Vector2) -> void:
	var rig: Node = _gameplay_camera_rig()
	if rig != null:
		rig.call("set_encounter_offset", value)
	else:
		camera.offset = value


func _exit_tree() -> void:
	if state != State.SITTING:
		_restore_camera()


func enter_weapon_reveal() -> void:
	_enter(State.WEAPON_REVEAL)


func enter_intro_dialogue_state() -> void:
	_enter(State.INTRO_DIALOGUE)


func enter_horde_phase() -> void:
	_enter(State.HORDE)


func enter_return_phase() -> void:
	_enter(State.WAIT_RETURN)
