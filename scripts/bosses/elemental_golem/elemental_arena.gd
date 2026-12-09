extends Node2D

const JUMPER: Script = preload("res://scripts/debug/scene_jumper.gd")
## Composition root for the castle encounter, its arrival, defeat and return.

const LAYOUT: Script = preload("res://scripts/bosses/elemental_golem/arena_layout.gd")
const BOSS: Script = preload("res://scripts/bosses/elemental_golem/elemental_golem.gd")
const STATE: Script = preload("res://scripts/bosses/elemental_golem/player_state.gd")
const PLAYER: PackedScene = preload("res://scenes/player.tscn")
const KIT: Script = preload("res://scripts/combat/player_gameplay_kit.gd")
const GATE: Script = preload("res://scripts/dungeon/warp_gate.gd")
const TRANSITION: Script = preload("res://scripts/visual/warp_transition.gd")
const DEFEAT: Script = preload("res://scripts/visual/player_defeat.gd")
const PLAYER_HUD: PackedScene = preload("res://scenes/ui/player_life_hud.tscn")
const BOSS_BAR: PackedScene = preload("res://scenes/ui/asterion_boss_bar.tscn")
const CARD_CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const CUTSCENE: Script = preload("res://scripts/bosses/boss_cutscene.gd")
const ROOM_REWARD: Script = preload("res://scripts/bosses/boss_room_reward.gd")
const MUSIC: Script = preload("res://scripts/audio/scene_music.gd")
const DASH_LANDING_MARGIN: float = 8.0
@export var fall_invulnerability_duration: float = 1.0
@export var platform_dash_distance: float = 128.0
@export_file("*.ldtk") var map_path: String = "res://monster_booster.ldtk"
@export var level_name: String = "Room_4_Elemental"
var entry_player_state: Dictionary = {}
var return_controller: Node = null
var boss_already_defeated: bool = false
var boss_remains_state: Dictionary = {}
var boss_remains: Sprite2D = null
var player: Player = null
var boss: CharacterBody2D = null
var layout: Node2D = null
var projectiles: Node2D = null
var entrance: Node2D = null
var defeat: CanvasLayer = null
var transition: CanvasLayer = null
var boss_bar: Control = null
var entry_complete: bool = false
var battle_started: bool = false
var won: bool = false
var last_safe_position: Vector2 = Vector2.ZERO
var _leaving: bool = false
var _cutscene: CUTSCENE
var _reward: ROOM_REWARD
var _reward_center: Vector2
var _music: MUSIC
var _dash_moved_this_frame: bool = false


func _ready() -> void:
	process_physics_priority = 5
	add_to_group(&"scene_jump_controllers")
	if is_instance_valid(return_controller): return_controller.set("active_arena",self)
	layout = LAYOUT.new() as Node2D
	layout.name = "CastleLayout"
	if not bool(layout.call("load_map",map_path,level_name)):
		layout.free()
		return
	add_child(layout)
	var arena_bounds: Rect2 = layout.get("bounds") as Rect2
	var hall: Rect2 = layout.get("hall") as Rect2
	var entry_point: Vector2 = Vector2(hall.get_center().x, hall.position.y + 27.0)
	projectiles = Node2D.new()
	projectiles.name = "BossAttacks"
	add_child(projectiles)
	player = PLAYER.instantiate() as Player
	_music = MUSIC.attach_to(self) as MUSIC
	player.defeated.connect(_music.fade_out)
	player.name = "Nox"
	player.position = entry_point
	player.movement_speed = 94.3
	player.dash_duration = platform_dash_distance / player.dash_speed
	player.arena_bounds = arena_bounds
	player.movement_bounds = arena_bounds.grow(-10.0)
	player.intro_locked = true
	player.dash_moved.connect(func(_from: Vector2, _to: Vector2) -> void: _dash_moved_this_frame = true)
	add_child(player)
	player.body.z_index = 0
	var kit: Node2D = KIT.new() as Node2D
	kit.name = "GameplayKit"
	# Same rig/zoom as the world, with room for the entrance to stay centred.
	kit.set("world_bounds",Rect2(to_global(arena_bounds.position),arena_bounds.size*global_scale).grow(LAYOUT.CAMERA_MARGIN))
	player.add_child(kit)
	player.get_node("BoosterShooter").set("z_index",-2)
	STATE.apply(player,entry_player_state)
	entrance = GATE.new() as Node2D
	entrance.name = "EntranceWarp"
	var gate_data: Dictionary = (layout.get("entrance_data") as Dictionary).duplicate()
	gate_data["Interact"] = true
	gate_data["TargetScene"] = "res://scenes/maps/open_world.tscn"
	entrance.call("configure",gate_data)
	add_child(entrance)
	entrance.set("actor",player)
	entrance.set("travel_available", func() -> bool: return not won)
	entrance.connect("travel_requested",_on_return_requested)
	player.reset_physics_interpolation()
	last_safe_position = player.position
	player.set_respawn_position(player.position)
	boss = BOSS.new() as CharacterBody2D
	boss.name = "ElementalGolem"
	boss.call("configure",player,layout,projectiles)
	add_child(boss)
	var platforms: Array[Rect2] = layout.get("platforms")
	var center: Rect2 = platforms[4]
	_reward_center = layout.call("clamp_platform_point", center.get_center(), 4) as Vector2
	boss.position = _reward_center
	boss.set("current_platform", 4)
	_cutscene = CUTSCENE.new()
	add_child(_cutscene)
	_cutscene.bind(player)
	_reward = ROOM_REWARD.new()
	add_child(_reward)
	var exit_point: Vector2 = layout.call("clamp_platform_point", center.get_center() + Vector2(0.0, 32.0), 4) as Vector2
	_reward.configure(player, _reward_center, exit_point, &"elemental_reward_visited", leave_arena)
	boss.connect("health_changed",_on_boss_health)
	boss.connect("died",_on_boss_defeated)
	boss.connect("defeat_animation_finished",_create_boss_remains)
	if boss_already_defeated or not boss_remains_state.is_empty() or bool(get_node("/root/BoosterRewards").call("has_progress", &"elemental_defeated")):
		won = true
		boss.call("restore_defeated")
		_create_boss_remains()
		_reward.reveal()
	_build_hud()
	defeat = DEFEAT.new() as CanvasLayer
	defeat.name = "PlayerDefeat"
	defeat.set("exit_action",leave_arena)
	add_child(defeat)
	defeat.call("bind_player",player,self)
	_capture_checkpoint()
	transition = TRANSITION.new() as CanvasLayer
	transition.name = "WarpTransition"
	add_child(transition)
	transition.connect("finished",_on_transition_finished)
	transition.call("play",true,player)


func _build_hud() -> void:
	var player_hud: CanvasLayer = PLAYER_HUD.instantiate() as CanvasLayer
	add_child(player_hud)
	player_hud.call("bind_player",player)
	var hud: CanvasLayer = CanvasLayer.new()
	hud.name = "BossHUD"
	hud.layer = 55
	add_child(hud)
	var interface: Control = Control.new()
	interface.name = "Interface"
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(interface)
	boss_bar = BOSS_BAR.instantiate() as Control
	interface.add_child(boss_bar)
	boss_bar.hide()
	(boss_bar.get_node("Name") as Label).text = "Golem Elemental"
	_on_boss_health(float(boss.get("health")),float(boss.get("max_health")))


func _physics_process(_delta: float) -> void:
	var dash_moved: bool = _dash_moved_this_frame
	_dash_moved_this_frame = false
	if not entry_complete or player.dead or player.intro_locked or _leaving: return
	var feet: Vector2 = player.to_global(Vector2(0,3))
	if dash_moved and not player.is_dashing() and not bool(layout.call("supports_feet",feet)) and _land_dash_on_nearby_edge(feet):
		feet = player.to_global(Vector2(0, 3))
	if bool(layout.call("supports_feet",feet)):
		var safe_feet: Vector2 = layout.call("recovery_feet",feet) as Vector2
		last_safe_position = to_local(safe_feet-(feet-player.global_position))
	else:
		if not player.is_dashing(): _recover_from_void()
		return
	var hall: Rect2 = layout.get("hall") as Rect2
	if not battle_started and not won and player.position.y < hall.position.y-4.0:
		battle_started = true
		_music.play_track(MUSIC.HEAVY_BATTLE, 0.0, MUSIC.HEAVY_BATTLE_PEAK)
		boss.call("begin")


func _land_dash_on_nearby_edge(feet: Vector2) -> bool:
	if player.get_slide_collision_count() > 0:
		return false
	# Diagonal dashes can finish a few pixels short of the adjoining island.
	for distance: float in [2.0, 4.0, 6.0, DASH_LANDING_MARGIN]:
		var step: Vector2 = player.dash_direction * distance
		if not bool(layout.call("supports_feet", feet + step)):
			continue
		if player.test_move(player.global_transform, step):
			return false
		player.global_position += step
		player.reset_physics_interpolation()
		return true
	return false


func _recover_from_void() -> void:
	player.recover_from_floor_gap(to_global(last_safe_position), fall_invulnerability_duration)


func _on_boss_health(current: float, maximum: float) -> void:
	if boss_bar == null: return
	var bar: Range = boss_bar.get_node("HP") as Range
	bar.max_value = maximum
	bar.value = current


func _on_boss_defeated(_actor: Node2D) -> void:
	if won:
		return
	won = true
	_music.fade_out(0.65)
	get_node("/root/BoosterRewards").call("complete_boss", &"elemental_defeated", CARD_CATALOG.ELEMENTAL_PACK)
	boss_bar.hide()
	var visual: AnimatedSprite2D = boss.get("sprite") as AnimatedSprite2D
	boss_remains_state = {"element":int(boss.get("element")),
		"transform":boss.transform*visual.transform,"offset":visual.offset,
		"flip_h":visual.flip_h,"z_index":boss.z_index+visual.z_index}
	_capture_checkpoint()
	if is_instance_valid(return_controller): return_controller.set("boss_defeated",true)
	await _cutscene.play_victory(boss.global_position + Vector2(0, -28), to_global(_reward_center), _reward.reveal)


func _capture_checkpoint() -> void:
	if not is_instance_valid(defeat): return
	defeat.call("capture_checkpoint",{"return_controller":return_controller,
		"boss_already_defeated":won,"boss_remains_state":boss_remains_state})


func _create_boss_remains() -> void:
	if boss_remains_state.is_empty() or is_instance_valid(boss_remains): return
	var frames: SpriteFrames = BOSS.FRAMES[int(boss_remains_state.element)]
	boss_remains = Sprite2D.new()
	boss_remains.name = "ElementalGolemRemains"
	boss_remains.texture = frames.get_frame_texture(&"die",frames.get_frame_count(&"die")-1)
	boss_remains.transform = boss_remains_state.transform as Transform2D
	boss_remains.offset = boss_remains_state.offset as Vector2
	boss_remains.flip_h = bool(boss_remains_state.flip_h)
	boss_remains.z_index = int(boss_remains_state.z_index)
	boss_remains.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	boss_remains.add_to_group(&"room_boss_remains")
	add_child(boss_remains)
	boss.hide()


func _on_return_requested(_gate: Node2D) -> void:
	leave_arena.call_deferred()


func request_scene_jump() -> void:
	if _leaving:
		return
	var suspended_world: Node = return_controller.get("world") as Node if is_instance_valid(return_controller) else null
	var jumper: Node = get_node("/root/SceneJumper")
	if bool(jumper.call("travel_to_scene", self, JUMPER.VAMPIRE_SCENE, player)) and is_instance_valid(suspended_world):
		suspended_world.queue_free()


func leave_arena() -> void:
	if _leaving: return
	_leaving = true
	_music.fade_out(0.28)
	entry_complete = false
	boss.call("stop_combat")
	if player.dead:
		_return_to_world()
	else:
		transition.call("play",false,player)


func _on_transition_finished(arriving: bool) -> void:
	if arriving:
		if won:
			player.intro_locked = false
		else:
			await _cutscene.play_intro(boss.global_position + Vector2(0, -26))
			boss_bar.show()
		entry_complete = true
	else:
		_return_to_world()


func _return_to_world() -> void:
	var state: Dictionary = STATE.capture(player,player.dead)
	if is_instance_valid(return_controller):
		return_controller.call("return_to_world",self,state,won)
		return
	# F6 preview has no suspended overworld; use the authored main map.
	get_tree().paused = false
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/maps/open_world.tscn") as PackedScene
	var world: Node = packed.instantiate()
	world.set("entry_player_state",state)
	get_parent().add_child(world)
	get_tree().current_scene = world
	queue_free()
