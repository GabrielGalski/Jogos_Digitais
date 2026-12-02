extends SceneTree
## Real arena smoke test for the two jump speeds, grounded impact and horde fallback.

const ARENA: PackedScene = preload("res://scenes/tutorial_arena.tscn")
const HORDE_ENEMY: Script = preload("res://scripts/enemies/open_world_horde_enemy.gd")
const CARDS: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const PROFILE: Script = preload("res://scripts/enemies/spirit_horde_profile.gd")
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	var arena: Node2D = ARENA.instantiate() as Node2D
	var boss: Node2D = arena.get_node("MinotaurChair") as Node2D
	boss.set("auto_start_encounter", false)
	root.add_child(arena)
	current_scene = arena
	await arena.entrance_finished
	var player: Player = arena.get_node("Mox") as Player
	_check(is_equal_approx(float(boss.get("health")), 195.0), "Asterion starts with 195 HP")
	player.position = Vector2(0, -95)
	player.reset_physics_interpolation()
	boss.target_locked.connect(func(_spot: Vector2) -> void:
		if bool(boss.get("_opening_jump")):
			player.position = Vector2(0, 65)
			player.reset_physics_interpolation()
	)
	var started: int = Time.get_ticks_msec()
	boss.call("_start_from_throne")
	await boss.impact_started
	var lesson_time: int = Time.get_ticks_msec() - started
	await boss.skybreaker_started
	_check(bool(boss.get("_follow_up_used")), "A distant landing relaunches immediately")
	started = Time.get_ticks_msec()
	await boss.impact_started
	var follow_up_time: int = Time.get_ticks_msec() - started
	_check(lesson_time > 3000 and follow_up_time < 1700, "The throne jump teaches the warning and repeat jumps are fast")
	_check(follow_up_time < lesson_time / 2.0, "The follow-up is less than half as long as the opening")
	boss.set_physics_process(false)
	await process_frame
	player.heal_full()
	player.position = Vector2(0, 50)
	var origin: Vector2 = player.global_position - Vector2(18, 0)
	await physics_frame
	boss.call("_hit_player", origin, 12.0, 252.0, Vector2.RIGHT)
	_check(player.health == player.max_health - 12.0 and player.knockback_velocity.x > 240.0,
		"A close impact deals damage and strongly repels Nox (health=%s, max=%s, impulse=%s, pos=%s, locked=%s)" %
		[player.health, player.max_health, player.knockback_velocity, player.position, player.intro_locked])
	player.heal_full()
	var wall: StaticBody2D = StaticBody2D.new()
	var collider: CollisionShape2D = CollisionShape2D.new()
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(4, 70)
	collider.shape = shape
	wall.add_child(collider)
	arena.add_child(wall)
	wall.global_position = origin + Vector2(9, 0)
	await physics_frame
	boss.call("_hit_player", origin, 12.0, 252.0, Vector2.RIGHT)
	_check(player.health == player.max_health and player.knockback_velocity.is_zero_approx(),
		"A wall blocks both the hit and its knockback")
	var landing: Vector2 = boss.call("_find_landing", wall.global_position)
	_check(landing.is_finite() and landing.distance_to(wall.global_position) >= 13.0,
		"Landing searches for floor beyond the wall footprint")
	wall.position.x = player.position.x + 24.0
	await physics_frame
	boss.call("_hit_player", origin, 12.0, 252.0, Vector2.RIGHT)
	for frame: int in range(25):
		await physics_frame
	_check(player.position.x < wall.position.x - 2.0, "Strong knockback cannot push Nox through a wall")
	var horde: Node2D = boss.get_node("TutorialEncounter/Horde") as Node2D
	var camera: Camera2D = player.get_node("Camera2D") as Camera2D
	camera.zoom = Vector2(0.15, 0.15)
	camera.force_update_scroll()
	await physics_frame
	horde.call("_spawn_offscreen", false)
	horde.call("_spawn_offscreen", true)
	var units: Array = horde.get("alive")
	_check(units.size() == 2, "Both waves can spawn when almost the whole arena is onscreen")
	if units.size() == 2:
		_check(units[0].max_resistance == 6.0 and units[0].melee_damage == 9
			and units[1].max_resistance == 9.0 and units[1].melee_damage == 12,
			"Tutorial minions are fragile and deal meaningful damage")
	_check_world_balance(arena, player)
	print("ASTERION COMBAT REGRESSION | first=", lesson_time, "ms follow-up=", follow_up_time, "ms failures=", _failures)
	arena.queue_free()
	await process_frame
	await process_frame
	quit(0 if _failures == 0 else 1)


func _check_world_balance(arena: Node2D, player: Player) -> void:
	var profile: Resource = PROFILE.new() as Resource
	_check(profile.get("open_world_kill_limit") == 90 and profile.get("open_world_minimum_duration") == 15.0
		and profile.get("open_world_time_limit") == 60.0, "Ordinary world hordes have a 15-second minimum and a 60-second cap")
	var enemy: Node2D = HORDE_ENEMY.new() as Node2D
	enemy.call("configure", "orc_archer", player, Callable())
	enemy.call("apply_profile", profile, 0, true)
	arena.add_child(enemy)
	_check(enemy.call("get_current_health") == 6.0 and enemy.get("contact_damage") == 6, "Light horde enemy opens at 6 HP and damage")
	enemy.set("aim", Vector2.RIGHT)
	enemy.call("_fire")
	var shot: Node2D = arena.get_child(arena.get_child_count() - 1) as Node2D
	_check(float(shot.get("speed")) == 245.0 and is_equal_approx(float(shot.get("remaining")) * 245.0, 235.0),
		"The real arrow uses the new speed and travel distance")
	_check((shot.get("art") as Sprite2D).get_child_count() == 1, "The ranged projectile has a halo")
	var dps: Dictionary[StringName, float] = {}
	for model: ProceduralManifestationModel in CARDS.MANIFESTATIONS:
		dps[model.code()] = model.card.damage / model.card.fire_interval
	_check(dps[&"M02"] < dps[&"M01"] and dps[&"M06"] < dps[&"M01"] and dps[&"M04"] < dps[&"M01"],
		"Rare base single-target rates trade raw damage over time for their existing handling")
	_check(is_equal_approx(dps[&"M08"], 24.0), "The legendary stream delivers 24 base DPS per target within its cone")
