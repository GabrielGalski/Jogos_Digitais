extends SceneTree
## Room_1 controls, Asterion, equipment, rewards and travel into the open world.
const WARPS: Script = preload("res://scripts/dungeon/ldtk_warps.gd")
const SPEAKER: DialogueSpeaker = preload("res://resources/dialogue/speakers/asterion.tres")
const REWARDS: Script = preload("res://scripts/cards/booster_rewards.gd")
const FURY_HEART: CardDefinition = preload("res://resources/cards/fury_heart.tres")
var failures: Array[String] = []
var rendered: bool = false


func _initialize() -> void:
	rendered = "--capture" in OS.get_cmdline_user_args()
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func wait_until(condition: Callable, seconds: float = 5.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(condition.call()) and Time.get_ticks_msec() < deadline:
		await process_frame
	return bool(condition.call())


func capture(label: String) -> void:
	if not rendered:
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://output/asterion_tutorial"))
	var image: Image = root.get_texture().get_image()
	check(image.save_png("res://output/asterion_tutorial/" + label + ".png") == OK, "Capture saves")


func finish_dialogue(box: DialogueBox) -> void:
	var sequence: DialogueSequence = box.get("_sequence") as DialogueSequence
	if sequence == null:
		return
	for index: int in range(sequence.lines.size() + 2):
		if not box.is_dialogue_active() or box.get("_sequence") != sequence:
			break
		var line: DialogueLine = box.get("_line") as DialogueLine
		if line.speaker != null and line.speaker.display_name == "ASTERION":
			check(box.name_label.text == SPEAKER.display_name, "Every Asterion line shows the speaker name")
		box.reveal_current_line()
		box.advance()
		await process_frame

func press_key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)

func cut_pack(viewer: BoosterViewer) -> void:
	var seal: PackedVector2Array = viewer.call("_seal_points")
	var axis: Vector2 = (seal[1] - seal[0]).normalized()
	var transform: Transform2D = viewer.get_global_transform_with_canvas()
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = transform * (seal[0] - axis * 10)
	root.push_input(click, true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = transform * (seal[1] + axis * 10)
	root.push_input(motion, true)
	var release: InputEventMouseButton = click.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = motion.position
	root.push_input(release, true)

func _run() -> void:
	if rendered:
		root.size = Vector2i(1280, 720)
	check(str(ProjectSettings.get_setting("application/run/main_scene")) == SceneJumper.SPIRIT_SCENE, "Main scene starts in the ghost tutorial")
	var rewards: REWARDS = root.get_node("BoosterRewards")
	rewards._counts.clear()
	rewards._pending.clear()
	rewards._wallet.clear()
	rewards._ready()
	check(rewards._counts.size() == 2 and rewards.balance() == 0, "Fresh profile starts with two cards and no coins")
	check(not bool(WARPS.resolve("res://monster_booster.ldtk", {"TargetScene": "res://../outside.tscn"}).ok), "Scene destination cannot escape the project")
	check(not bool(WARPS.resolve("res://monster_booster.ldtk", {"TargetScene": "res://scenes/missing.tscn"}).ok), "Missing destinations are rejected before departure")
	change_scene_to_file("res://scenes/dungeon/ldtk_arena.tscn")
	await process_frame
	await process_frame
	var room: Node2D = current_scene as Node2D
	check(await wait_until(func() -> bool: return bool(room.get("entry_complete"))), "Room_1 arrival completes")
	var player: Player = room.get_node("Nox") as Player
	var gate: Node2D = null
	for candidate: Node2D in room.get_node("Warps").get("gates"):
		if not str((candidate.get("data") as Dictionary).get("TargetScene", "")).is_empty():
			gate = candidate
	check(gate != null, "Existing Room_1 exit targets the Asterion scene")
	if gate == null:
		quit(1)
		return
	check(not bool(gate.call("can_travel")), "Room_1 exit still requires the spirit horde clear condition")
	var ghosts: Node = room.get_node("SpiritHordes").get("encounters")[0]
	var pedestal: Node2D = room.get_node("HordePedestals").get("pedestals")[0]
	player.global_position = pedestal.global_position
	player.snap_floor_height()
	press_key(KEY_E)
	var controls: DialogueBox = ghosts.get_child(ghosts.get_child_count() - 1) as DialogueBox
	check(is_instance_valid(controls) and controls.is_dialogue_active() and paused and int(ghosts.get("phase")) == 0, "Ghost pedestal shows controls before spawning")
	if is_instance_valid(controls):
		press_key(KEY_E)
		await process_frame
		check(not paused and int(ghosts.get("phase")) == 1, "Closing controls starts the ghost encounter")
	room.get_node("Gameplay").call("set_condition", "spirit_horde_1_clear", true)
	player.position = gate.call("spawn_position") as Vector2
	player.health = 30.0
	var old_runtime: CardCombatRuntime = player.get_node("BoosterShooter").get("card_runtime") as CardCombatRuntime
	room.call("_begin_warp_travel", gate)
	check(player.intro_locked, "Departure locks the player for beam and fade")
	var departure_deadline: int = Time.get_ticks_msec() + 5000
	while is_instance_valid(room) and Time.get_ticks_msec() < departure_deadline:
		await process_frame
	check(not is_instance_valid(room), "Departure replaces Room_1")
	var arena: Node2D = current_scene as Node2D
	check(arena.scene_file_path == "res://scenes/tutorial_arena.tscn", "Exit reaches the actual two-stage Asterion tutorial")
	player = arena.get_node("Mox") as Player
	check(player.position.is_equal_approx(Vector2(0, 204)), "Arrival uses the exact former staircase endpoint")
	check(player.intro_locked and not bool(arena.get("entrance_complete")), "Arrival waits for the beam before exploration")
	await create_timer(0.22).timeout
	await capture("arrival_beam")
	check(await wait_until(func() -> bool: return bool(arena.get("entrance_complete"))), "Arrival beam finishes")
	check(player.health == 30.0, "Travel preserves current health")
	check(player.get_node("BoosterShooter").get("card_runtime") == old_runtime, "Travel preserves the equipped card runtime")
	check(old_runtime.copy_loadout().infusion != null and old_runtime.copy_loadout().mutation == null, "Nox starts Asterion with an infusion and no mutation")
	check(not arena.has_node("EntranceStair") and not arena.has_node("EntranceStart"), "Old staircase nodes are removed")
	check((arena.get_node("EntranceWarp") as Node2D).position == player.position + Vector2(0, 3), "Arrival warp is centered under Nox")
	check(player.floor_height == 0.0, "Arrival warp stays flat")
	var floor_layer: TileMapLayer = arena.get_node("Floor") as TileMapLayer
	var throne_path: TileMapLayer = arena.get_node("ThronePath") as TileMapLayer
	check(floor_layer.tile_set == throne_path.tile_set, "Floor and throne path share the tutorial atlas")
	check((floor_layer.tile_set.get_source(0) as TileSetAtlasSource).texture.resource_path == "res://assets/tiles/floor/floor_tileset2.png", "Tutorial uses floor_tileset2")
	await capture("arrival_floor")
	player.contact_invulnerability = 1000.0
	var boss: Node2D = arena.get_node("MinotaurChair") as Node2D
	var encounter: Node = boss.get_node("TutorialEncounter")
	var box: DialogueBox = boss.get_node("IntroDialogue") as DialogueBox
	var horde: Node2D = encounter.get_node("Horde") as Node2D
	# Shorten only the test's waiting periods; keep real phase transitions and combat deaths.
	boss.set("intro_pause_duration", 0.05)
	encounter.set("weapon_reveal_duration", 0.05)
	horde.set("spawn_duration", 0.4)
	player.position = Vector2(0, -100)
	player.reset_physics_interpolation()
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Approaching Asterion starts the current dialogue")
	box.reveal_current_line()
	await process_frame
	var reticle: Sprite2D = arena.get_node("ArenaUI/Crosshair")
	check(not reticle.visible, "Dialogue hides the tutorial reticle")
	check(box.name_label.get_parent() == box.body_text.get_parent() and box.name_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "Speaker name is left aligned inside the text box")
	await capture("dialogue")
	await finish_dialogue(box)
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Weapon reveal resumes the armed dialogue")
	await finish_dialogue(box)
	check(await wait_until(func() -> bool: return int(encounter.get("phase")) == 4), "First phase is the minion horde")
	check(reticle.visible, "Gameplay restores the tutorial reticle")
	var completion: Node = encounter.get("completion") as Node
	await process_frame
	horde.set("spawning", false)
	var survivors: Array = (horde.get("alive") as Array).duplicate()
	for enemy: Minotaur in survivors:
		enemy.take_damage(enemy.get_current_health())
	check(await wait_until(func() -> bool: return int(encounter.get("phase")) == 5), "Defeating minions enters the return conversation")
	check(float(boss.get("health")) > 0.0, "Asterion remains alive and seated after the minion phase")
	await finish_dialogue(box)
	player.position = boss.get("intro_destination") as Vector2
	player.reset_physics_interpolation()
	check(await wait_until(func() -> bool: return int(encounter.get("phase")) == 6 and box.is_dialogue_active()), "Returning to Asterion opens the challenge dialogue")
	await finish_dialogue(box)
	check(int(encounter.get("phase")) == 7, "Second phase is the Asterion boss fight")
	check(player.health == player.max_health, "Existing boss-phase heal remains intact")
	check(await wait_until(func() -> bool: return bool(boss.call("can_receive_damage")), 10.0), "Boss reaches a damageable combat state")
	boss.call("take_damage", 9999.0)
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Boss defeat starts surrender dialogue")
	check((box.get("_sequence") as DialogueSequence).sequence_id == &"asterion_surrender", "Victory uses the existing surrender sequence")
	box.reveal_current_line()
	await process_frame
	check(box.body_text.get_parsed_text().contains("Coração de Fúria") and box.body_text.get_content_height() <= box.body_text.size.y,
		"The entire Coração de Fúria handoff fits in the dialogue box")
	check(is_zero_approx(box.body_text.get_v_scroll_bar().self_modulate.a), "Short surrender line displays no scrollbar")
	await capture("surrender_portrait")
	await finish_dialogue(box)
	check(rewards._counts.size() == 3 and rewards.owns(FURY_HEART) and rewards._pending.is_empty(), "Surrender grants only Coração de Fúria")
	check(rewards.balance() == 0, "Asterion and his minotaurs award no coins")
	press_key(KEY_R)
	check(paused and has_group(&"card_table_modal"), "R opens the collection in the tutorial")
	press_key(KEY_R)
	await process_frame
	press_key(KEY_I)
	var menu: Node = get_first_node_in_group(&"card_table_modal")
	check(menu != null and menu.get("tutorial_card") == FURY_HEART.card_id, "I opens the inventory lesson")
	if menu == null:
		quit(1)
		return
	check(is_instance_valid(menu.get("_tutorial_panel")), "Equipment lesson is visible over the menu")
	await capture("equipment_lesson")
	press_key(KEY_E)
	check(not is_instance_valid(menu.get("_tutorial_panel")), "E dismisses the equipment lesson")
	menu.call("_equip_current")
	press_key(KEY_I)
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Closing equipment with the right mutation advances the lesson")
	var offscreen: bool = "--offscreen" in OS.get_cmdline_user_args()
	if offscreen:
		player.position = Vector2(0, 204)
		player.reset_physics_interpolation()
		var camera: Camera2D = player.get_node("Camera2D")
		camera.reset_smoothing()
		camera.force_update_scroll()
		await process_frame
	await finish_dialogue(box)
	check(arena.has_node("PedestalRevealFade") != offscreen, "Pedestal fades only when its position is visible")
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Pedestal appears before Asterion's final line")
	await capture("pedestal_cutscene")
	await finish_dialogue(box)
	check(await wait_until(func() -> bool: return not player.intro_locked), "Camera returns control to Nox")
	check(rewards._pending.size() == 3 and rewards.pending_count() == 0, "The three packs are reserved at Asterion's pedestal")
	check(rewards._pending.map(func(pack: Dictionary) -> int: return int(pack.volume)) == [1, 2, 3], "One randomly generated pack per starter volume")
	var opener: Node2D = arena.get_node("AsterionBoosterPedestal")
	player.global_position = opener.global_position + Vector2(0, 20)
	check(await wait_until(func() -> bool: return bool(opener.call("can_interact"))), "Nox can use the risen pedestal")
	check(opener.z_index > (arena.get_node("ThronePath") as TileMapLayer).z_index, "Opener is drawn above the trail while Nox is below it")
	press_key(KEY_E)
	check((box.get("_sequence") as DialogueSequence).sequence_id == &"asterion_opening_lesson", "First use presents the opening tutorial")
	await capture("opening_lesson")
	press_key(KEY_E)
	await process_frame
	check(box.current_line_index() == 1, "E advances the opening tutorial before opening the viewer")
	box.reveal_current_line()
	press_key(KEY_E)
	check(await wait_until(func() -> bool: return arena.has_node("PendingPack")), "Opening lesson leads to the real viewer")
	var pending: CanvasLayer = arena.get_node_or_null("PendingPack") as CanvasLayer
	check(pending != null, "E at the pedestal opens the actual booster viewer")
	if pending == null:
		quit(1)
		return
	press_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	check(arena.has_node("EntranceWarp") and not arena.has_node("ExitWarp") and rewards._pending.size() == 3, "Cancelling leaves the pack at the pedestal")
	check(await wait_until(func() -> bool: return bool(opener.call("can_interact"))), "Pedestal accepts a retry after cancelling")
	press_key(KEY_E)
	pending = arena.get_node_or_null("PendingPack") as CanvasLayer
	if pending == null:
		check(false, "Retry opens the same pending pack")
		quit(1)
		return
	var viewer: BoosterViewer = pending.get_child(0) as BoosterViewer
	await process_frame
	cut_pack(viewer)
	check(await wait_until(func() -> bool: return viewer.booster_state == BoosterViewer.BoosterState.CARDS), "Cutting shows the randomly drawn cards")
	check(arena.has_node("EntranceWarp") and not arena.has_node("ExitWarp"), "Warp switches after the viewer closes")
	press_key(KEY_SPACE)
	check(await wait_until(func() -> bool: return arena.has_node("ExitWarp") and not arena.has_node("EntranceWarp")), "Exit warp replaces the entrance after opening one pack")
	var counts: Dictionary = rewards._counts.duplicate()
	check(rewards._pending.size() == 2 and bool(completion.get("completed")), "Two unopened boosters remain")
	var exit_warp: Node2D = arena.get_node("ExitWarp")
	check(exit_warp.z_index > (arena.get_node("ThronePath") as TileMapLayer).z_index and exit_warp.z_index < player.z_index,
		"Warp stone renders between the trail and Nox")
	player.global_position = exit_warp.global_position - Vector2(0, 8)
	player.reset_physics_interpolation()
	await process_frame
	await capture("standing_on_warp")
	player.global_position = exit_warp.global_position - Vector2(0, 3)
	check(bool(arena.call("_can_leave")), "Exit warp recognizes Nox standing on its plate")
	press_key(KEY_E)
	var arrived: bool = await wait_until(func() -> bool: return current_scene != null and current_scene.scene_file_path == SceneJumper.WORLD_SCENE, 12.0)
	check(arrived, "Exit warp enters the open world")
	if not arrived:
		quit(1)
		return
	var world_player: Player = current_scene.get_node("Nox") as Player
	var world_runtime: CardCombatRuntime = world_player.get_node("BoosterShooter").get("card_runtime") as CardCombatRuntime
	check(world_runtime.copy_loadout().mutation.card_id == FURY_HEART.card_id, "Equipped mutation survives the warp")
	check(rewards._counts == counts and rewards.pending_count() == 2, "World grants no extra cards and keeps unopened boosters")
	var new_session: REWARDS = REWARDS.new()
	root.add_child(new_session)
	check(new_session._counts.size() == 2 and new_session.pending_count() == 0
		and new_session.balance() == 0 and not new_session.owns(FURY_HEART), "New sessions ignore prior progress")
	new_session.queue_free()
	current_scene.queue_free()
	await process_frame
	print("ASTERION_TUTORIAL_REGRESSION ", "PASS" if failures.is_empty() else "FAIL", " | failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
