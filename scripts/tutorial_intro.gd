extends Node2D
## Warp arrival only; geometry and the two encounter phases remain scene-owned.

signal entrance_finished
const GAMEPLAY_KIT: Script = preload("res://scripts/combat/player_gameplay_kit.gd")
const SOIL_SURFACE: Script = preload("res://scripts/visual/tutorial_soil_surface.gd")
const WARP_TRANSITION: Script = preload("res://scripts/visual/warp_transition.gd")
const PLAYER_DEFEAT: Script = preload("res://scripts/visual/player_defeat.gd")
const JUMPER: Script = preload("res://scripts/debug/scene_jumper.gd")
const WARP_VISUAL: Script = preload("res://scripts/visual/warp_visual.gd")
const ACTION_PROMPT: Script = preload("res://scripts/visual/world_action_prompt.gd")
const COLLECTION: Script = preload("res://scripts/cards/card_collection.gd")
const EXIT_WARP_POSITION: Vector2 = Vector2(0, -99)

var entry_player_state: Dictionary = {}
@export var test_enemy_health: float = 0.0
var entrance_complete: bool = false
var _elemental_jump_requested: bool = false
var _departing: bool = false
var _exit_warp: Node2D
var _exit_prompt: Sprite2D
var _exit_warp_active: bool = false
@onready var player: Player = $Mox


func _ready() -> void:
	add_to_group(&"scene_jump_controllers")
	var soil: Node = SOIL_SURFACE.new()
	soil.name = "TutorialSoilSurface"
	add_child(soil)
	var kit: Node2D = GAMEPLAY_KIT.new() as Node2D
	kit.name = "GameplayKit"
	kit.set("world_bounds", Rect2(to_global(player.arena_bounds.position), player.arena_bounds.size * global_scale))
	kit.set("combat_enabled", false)
	player.add_child(kit)
	_restore_player_state()
	# Both the standalone arena and LDtk gates put the feet at the platform centre.
	var entrance: Node2D = get_node("EntranceWarp") as Node2D
	entrance.z_index = $ThronePath.z_index + 1
	player.position = entrance.position - Vector2(0, 3)
	var defeat: CanvasLayer = PLAYER_DEFEAT.new() as CanvasLayer
	defeat.name = "PlayerDefeat"
	add_child(defeat)
	defeat.call("bind_player", player, self)
	defeat.call("capture_checkpoint")
	player.set_respawn_position(player.position)
	player.reset_physics_interpolation()
	var camera: Camera2D = player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()
	camera.force_update_scroll()
	var arrival: CanvasLayer = WARP_TRANSITION.new() as CanvasLayer
	arrival.name = "WarpTransition"
	add_child(arrival)
	if test_enemy_health > 0.0:
		var boss: Node = get_node("MinotaurChair")
		boss.set("max_resistance", test_enemy_health)
		boss.set("health", test_enemy_health)
		boss.get_node("TutorialEncounter/Horde").set("spawn_health_override", test_enemy_health)
	arrival.call("play", true, player)
	await arrival.finished
	player.intro_locked = false
	entrance_complete = true
	var completion: Node = get_node("MinotaurChair/TutorialEncounter").get("completion") as Node
	completion.call("restore_progress")
	entrance_finished.emit()


func request_scene_jump() -> void:
	if _departing:
		return
	if player.dead:
		get_node("/root/SceneJumper").call("travel_to_scene", self, JUMPER.ELEMENTAL_SCENE)
		return
	get_tree().paused = false
	_elemental_jump_requested = true


func _process(_delta: float) -> void:
	if is_instance_valid(_exit_prompt):
		_exit_prompt.call("set_available", _can_leave())
	if _elemental_jump_requested and entrance_complete and not _departing:
		_elemental_jump_requested = false
		_depart.call_deferred(JUMPER.ELEMENTAL_SCENE)

func prepare_exit_warp() -> void:
	if is_instance_valid(_exit_warp):
		return
	_exit_warp = WARP_VISUAL.new() as Node2D
	_exit_warp.name = "ExitWarp"
	_exit_warp.position = EXIT_WARP_POSITION
	_exit_warp.z_index = $ThronePath.z_index + 1
	add_child(_exit_warp)


func enable_exit_warp() -> void:
	if _exit_warp_active:
		return
	prepare_exit_warp()
	get_node("EntranceWarp").queue_free()
	_exit_warp_active = true
	_exit_warp.call("set_active", true)
	_exit_prompt = ACTION_PROMPT.new() as Sprite2D
	add_child(_exit_prompt)
	_exit_prompt.call("configure", _exit_warp.position + Vector2(0, -21))

func _can_leave() -> bool:
	return _exit_warp_active and is_instance_valid(_exit_warp) and not _departing and not player.dead and not player.intro_locked \
		and not player.is_dashing() and bool(_exit_warp.call("supports_feet", _exit_warp.to_local(player.to_global(Vector2(0, 3)))))

func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or (key.physical_keycode != KEY_E and key.keycode != KEY_E):
		return
	if _can_leave() and not get_tree().has_group(&"card_table_modal") and not get_tree().has_group(DialogueBox.ACTIVE_GROUP):
		get_viewport().set_input_as_handled()
		_depart.call_deferred(JUMPER.WORLD_SCENE)

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_TAB and open_card_collection():
		get_viewport().set_input_as_handled()

func open_card_collection() -> bool:
	if _departing or not entrance_complete or get_tree().paused or player.dead or player.intro_locked:
		return false
	if get_tree().has_group(&"card_table_modal") or get_tree().has_group(DialogueBox.ACTIVE_GROUP):
		return false
	player.get_node("GameplayKit/Manifestations").call("suspend_trigger")
	add_child(COLLECTION.new() as CanvasLayer)
	return true

func _depart(destination: String) -> void:
	if _departing:
		return
	_departing = true
	var boss: Node2D = get_node("MinotaurChair") as Node2D
	var encounter: Node = boss.get_node("TutorialEncounter")
	encounter.call("prepare_scene_jump")
	boss.set_physics_process(false)
	(boss.get("actor") as CharacterBody2D).velocity = Vector2.ZERO
	boss.call("_restore_camera")
	var transition: CanvasLayer = get_node("WarpTransition") as CanvasLayer
	transition.call("play", false, player)
	await transition.finished
	if destination == JUMPER.WORLD_SCENE:
		player.heal_full()
	get_node("/root/SceneJumper").call("travel_to_scene", self, destination, player)


func _restore_player_state() -> void:
	if entry_player_state.is_empty():
		return
	player.max_health = float(entry_player_state.get("max_health", player.max_health))
	player.health = clampf(float(entry_player_state.get("health", player.health)), 0.0, player.max_health)
	player.dash_charges = int(entry_player_state.get("dash_charges", player.dash_charges))
	player.dash_recovery = float(entry_player_state.get("dash_recovery", 0.0))
	var shooter: Node = player.get_node("BoosterShooter")
	if entry_player_state.has("card_runtime"):
		shooter.set("card_runtime", entry_player_state.card_runtime)
	shooter.set("cooldown", float(entry_player_state.get("cooldown", 0.0)))
	player.health_changed.emit(player.health, player.max_health)


func is_sword_ground_point(world_point: Vector2) -> bool:
	if not player.arena_bounds.has_point(to_local(world_point)):
		return false
	for boundary_name: String in ["LargeHoleBoundary", "SmallHoleBoundary"]:
		var boundary: CollisionPolygon2D = get_node("ArenaCollision/" + boundary_name) as CollisionPolygon2D
		if Geometry2D.is_point_in_polygon(boundary.to_local(world_point), boundary.polygon):
			return false
	return true
