extends SceneTree
## Run rendered with --fixed-fps 24 --script res://tools/capture_title_plaza.gd.
## Output is a PNG sequence for encoding into the menu's Theora video.

const WORLD: PackedScene = preload("res://scenes/maps/open_world.tscn")
const SKELETON: Texture2D = preload("res://assets/enemies/open_world_horde/skeleton/sprSkeleton3.png")
const SPIRIT: Texture2D = preload("res://assets/enemies/spirit/normal/spirit_ghost_move_02.png")
const OUTPUT: String = "res://tmp/title_plaza_frames"
const FRAME_COUNT: int = 288


func _initialize() -> void:
	_record.call_deferred()


func _record() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	root.content_scale_size = Vector2i(480, 270)
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var world: Node2D = WORLD.instantiate() as Node2D
	world.set("warp_entry_cutscene_enabled", false)
	root.add_child(world)
	current_scene = world
	var nox: Player = world.get_node("Nox") as Player
	var plaza: Vector2 = nox.global_position
	nox.hide()
	nox.process_mode = Node.PROCESS_MODE_DISABLED
	for overlay_path: String in ["PlayerHUD", "ArenaUI", "RoomLighting"]:
		(world.get_node(overlay_path) as CanvasLayer).hide()
	(root.get_node("GameCursor") as CanvasLayer).hide()
	for system_path: String in ["ExplorationEncounters", "DragonEncounter", "SpiritHordes"]:
		var system: Node = world.get_node_or_null(system_path)
		if system != null:
			system.process_mode = Node.PROCESS_MODE_DISABLED
	var leaves: Node = world.get_node("FallingLeaves")
	leaves.call("add_cinematic_leaves", 11)
	(leaves.get("_random") as RandomNumberGenerator).seed = 2026
	_place_enemy(world, plaza + Vector2(-202, 45), SKELETON, 4)
	_place_enemy(world, plaza + Vector2(86, -70), SPIRIT, 1)

	var camera: Camera2D = Camera2D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(camera)
	camera.zoom = Vector2(0.76, 0.76)
	camera.make_current()
	var start: Vector2 = plaza - Vector2(165, 50)
	var end: Vector2 = plaza - Vector2(104, 13)
	camera.global_position = start
	camera.force_update_scroll()
	await create_timer(2.6).timeout
	for frame: int in range(FRAME_COUNT):
		camera.global_position = start.lerp(end, float(frame) / float(FRAME_COUNT - 1))
		camera.force_update_scroll()
		await process_frame
		await RenderingServer.frame_post_draw
		var path: String = "%s/plaza_%04d.png" % [OUTPUT, frame]
		var error: Error = root.get_texture().get_image().save_png(path)
		if error != OK:
			push_error("Could not save %s (%s)" % [path, error])
			quit(1)
			return
	print("Captured %d frames in %s" % [FRAME_COUNT, OUTPUT])
	quit()


func _place_enemy(world: Node2D, position: Vector2, texture: Texture2D, frame_count: int) -> void:
	var enemy: Sprite2D = Sprite2D.new()
	enemy.texture = texture
	enemy.hframes = frame_count
	enemy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	enemy.modulate = Color(0.72, 0.62, 0.75, 0.8)
	world.add_child(enemy)
	enemy.global_position = position
