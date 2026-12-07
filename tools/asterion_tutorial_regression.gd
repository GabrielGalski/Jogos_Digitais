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


func click_at(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)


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
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main_scene == "res://scenes/ui/title_menu.tscn", "The project starts at the title menu")
	var rewards: REWARDS = root.get_node("BoosterRewards")
	rewards.queue_pack(1)
	check(not bool(WARPS.resolve("res://monster_booster.ldtk", {"TargetScene": "res://../outside.tscn"}).ok), "Scene destination cannot escape the project")
	check(not bool(WARPS.resolve("res://monster_booster.ldtk", {"TargetScene": "res://scenes/missing.tscn"}).ok), "Missing destinations are rejected before departure")
	change_scene_to_file(main_scene)
	await process_frame
	await process_frame
	var title: Node = current_scene
	var resume: Button = title.find_child("Continue", true, false) as Button
	var start: Button = title.find_child("NewGame", true, false) as Button
	var video: VideoStreamPlayer = title.find_child("PlazaCapture", true, false) as VideoStreamPlayer
	check(resume.disabled and start.has_focus(), "The menu focuses New Game and reserves Continue for future saves")
	check(video.loop and video.is_playing(), "The menu uses a looping game capture")
	if rendered:
		check(await wait_until(func() -> bool: return video.stream_position > 0.2), "The plaza video advances while the menu is displayed")
	await capture("title_menu")
	for pressed: bool in [true, false]:
		var accept: InputEventKey = InputEventKey.new()
		accept.keycode = KEY_ENTER
		accept.physical_keycode = KEY_ENTER
		accept.pressed = pressed
		root.push_input(accept, true)
	await process_frame
	await process_frame
	var slot: Button = title.find_child("Slot1", true, false) as Button
	check(slot != null and title.find_child("Slot3", true, false) != null, "New Game lists three save slots")
	await capture("save_slots")
	slot.pressed.emit()
	var name_input: LineEdit
	for field: Node in title.find_children("*", "LineEdit", true, false):
		name_input = field as LineEdit
		break
	check(name_input != null, "A new save requires a name")
	name_input.text = "Regressão Asterion"
	await capture("save_name")
	(title.find_child("CreateSave", true, false) as Button).pressed.emit()
	check(await wait_until(func() -> bool:
		return current_scene != null and current_scene.scene_file_path == "res://scenes/dungeon/ghost_tutorial_start.tscn"
	), "Creating a named slot reaches the ghost room")
	var room: Node2D = current_scene as Node2D
	if room == null or room.scene_file_path != "res://scenes/dungeon/ghost_tutorial_start.tscn":
		check(false, "New Game navigates to the ghost tutorial")
		quit(1)
		return
	check(rewards._counts.size() == 2 and rewards.pending_count() == 0 and rewards.balance() == 0, "New Game starts a clean run with two cards")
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
	var spirit_profile: Resource = ghosts.get("profile") as Resource
	check(int(ghosts.get("kill_target")) == 26 and spirit_profile.get("initial_pack") == 8
		and spirit_profile.get("maximum_alive") == 16 and spirit_profile.call("health") == 3.0,
		"The ghost tutorial preserves fragile spirits in a smaller horde")
	var pedestal: Node2D = room.get_node("HordePedestals").get("pedestals")[0]
	var arrival_gate: Node2D = room.get("_arrival_gate") as Node2D
	check(arrival_gate != null and player.position.is_equal_approx(arrival_gate.call("spawn_position")), "New Game enters through the ghost warp")
	player.global_position = pedestal.global_position
	player.snap_floor_height()
	press_key(KEY_E)
	var controls: DialogueBox = ghosts.get_child(ghosts.get_child_count() - 1) as DialogueBox
	check(is_instance_valid(controls) and controls.is_dialogue_active() and paused and int(ghosts.get("phase")) == 0, "Ghost pedestal shows controls before spawning")
	if is_instance_valid(controls):
		await process_frame
		await process_frame
		var viewport_center: Vector2 = root.get_visible_rect().get_center()
		check(absf(controls.dialogue_row.get_global_rect().get_center().y - viewport_center.y) <= 2.0
			and controls.body_text.get_theme_font_size("normal_font_size") == 18
			and controls.body_text.get_content_height() <= controls.body_text.size.y,
			"Ghost combat instructions use the centered, enlarged lesson")
		press_key(KEY_E)
		await process_frame
		check(not paused and int(ghosts.get("phase")) == 1, "Closing controls starts the ghost encounter")
	ghosts.call("skip_to_completion")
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
	check(box.name_label.get_parent().get_parent() == box.body_text.get_parent() and box.name_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "Speaker name is left aligned inside the text box")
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
	press_key(KEY_TAB)
	check(paused and has_group(&"card_table_modal"), "Tab opens the collection in the tutorial")
	press_key(KEY_TAB)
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
	check(rewards._pending.size() == 1 and rewards.has_asterion_pack() and rewards.pending_count() == 0, "One pack is reserved at Asterion's pedestal")
	check(int(rewards._pending[0].volume) in [1, 2, 3], "Asterion's pack is drawn from the starter volumes")
	var opener: Node2D = arena.get_node("AsterionBoosterPedestal")
	player.global_position = opener.global_position + Vector2(0, 20)
	check(await wait_until(func() -> bool: return bool(opener.call("can_interact"))), "Nox can use the risen pedestal")
	check(opener.z_index > (arena.get_node("ThronePath") as TileMapLayer).z_index, "Opener is drawn above the trail while Nox is below it")
	press_key(KEY_E)
	check(await wait_until(func() -> bool: return arena.has_node("BoosterTable")), "The first interaction opens the shared table")
	var pending: CanvasLayer = arena.get_node_or_null("BoosterTable") as CanvasLayer
	if pending == null:
		quit(1)
		return
	check(is_instance_valid(pending.get("_opening_lesson")) and paused and not box.is_dialogue_active(),
		"The opening tutorial is displayed over the table")
	await capture("opening_lesson")
	press_key(KEY_E)
	await process_frame
	check(not is_instance_valid(pending.get("_opening_lesson")) and paused,
		"E dismisses only the lesson and leaves the table open")
	press_key(KEY_BACKSPACE)
	await process_frame
	await process_frame
	check(arena.has_node("EntranceWarp") and not arena.has_node("ExitWarp") and rewards.has_asterion_pack() and not box.is_dialogue_active(), "Cancelling preserves the pack and keeps the farewell locked")
	check(await wait_until(func() -> bool: return bool(opener.call("can_interact"))), "Pedestal accepts a retry after cancelling")
	press_key(KEY_E)
	pending = arena.get_node_or_null("BoosterTable") as CanvasLayer
	if pending == null:
		check(false, "Retry opens the same pending pack")
		quit(1)
		return
	var pieces: Array = pending.get("_items") as Array
	var pack_id: String = pieces[0].id
	var expected: Array[CardDefinition] = rewards.table_pack_cards(pack_id)
	var before_open: Dictionary = rewards._counts.duplicate()
	pending.call("_focus_pack", pieces[0])
	var viewer: BoosterViewer = pending.get("_viewer") as BoosterViewer
	await process_frame
	cut_pack(viewer)
	var viewer_ref: WeakRef = weakref(viewer)
	check(await wait_until(func() -> bool: return viewer.booster_state == BoosterViewer.BoosterState.CARDS),
		"Cutting leaves the three cards stacked")
	var stack: BoosterCardStack = viewer.card_stack
	check(stack.reveal_step == 1 and stack.cards.size() == 3 and not stack.cards[0].is_face_down()
		and stack.cards[1].is_face_down() and stack.cards[2].is_face_down(),
		"The first card is already face up and the remaining pair is concealed")
	await capture("booster_first_card")
	press_key(KEY_ESCAPE)
	var pause_menu: CanvasLayer = root.get_node("PauseMenu") as CanvasLayer
	check(pause_menu.visible and viewer.visible and stack.reveal_step == 1, "Escape pauses even during a booster reveal")
	check(viewer.process_mode == Node.PROCESS_MODE_DISABLED, "The booster cannot accept input under the pause menu")
	await capture("pause_menu")
	press_key(KEY_ESCAPE)
	check(not pause_menu.visible and paused and viewer.visible, "Resuming preserves the booster table's previous pause")
	press_key(KEY_BACKSPACE)
	check(viewer.visible and stack.reveal_step == 1, "Backspace cannot skip the reveal")
	for index: int in range(1, 3):
		var top: CardFace = stack.cards[index - 1]
		click_at(top.get_global_transform_with_canvas().origin)
		check(stack.reveal_step == index + 1, "One click reveals exactly one card")
		for card_index: int in range(3):
			check(stack.cards[card_index].is_face_down() == (card_index > index), "Only cards reached in the draw order show their face")
		check(stack.target_positions[index] == Vector2.ZERO, "The newly revealed card stays in the center")
		check(stack.target_positions[0].x > 0.0, "The first card slides to the right on the first click")
		if index == 2:
			check(stack.target_positions[1].x < 0.0, "The second card slides to the left on the second click")
		await create_timer(0.16).timeout
	await capture("booster_revealed")
	check(await wait_until(func() -> bool: return viewer_ref.get_ref() == null), "The final card is revealed without a third click")
	check(rewards._pending.is_empty() and not box.is_dialogue_active(), "The farewell waits for the player to leave the table")
	await create_timer(0.45).timeout
	await capture("booster_ordered")
	pieces = pending.get("_items") as Array
	check(pieces.size() == expected.size() and expected.size() == 3, "The table displays all three rewards")
	if pieces.size() == 3 and expected.size() == 3:
		for index: int in range(3):
			check(pieces[index].card == expected[index], "The table retains the drawn cards")
		check(pieces[1].sprite.position.x < pieces[2].sprite.position.x and pieces[2].sprite.position.x < pieces[0].sprite.position.x,
			"The table preserves the final positions of the reveal")
		var selected: Sprite2D = pieces[2].sprite
		click_at(selected.get_global_transform_with_canvas().origin)
		var inspected: CardFace = pending.get("_inspection") as CardFace
		check(inspected != null and inspected.get("_title").text == expected[2].display_name, "Click enlarges only the chosen card")
		if inspected != null:
			check(pieces.all(func(piece: Dictionary) -> bool: return piece.sprite.scale.x < inspected.scale.x), "Cards on the table keep their size")
		press_key(KEY_BACKSPACE)
	player.global_position = arena.to_global(Vector2(0, 204))
	player.reset_physics_interpolation()
	var player_camera: Camera2D = player.get_node("Camera2D") as Camera2D
	player_camera.reset_smoothing()
	player_camera.force_update_scroll()
	var defeated_actor: Node2D = boss.get("actor") as Node2D
	var viewport: Rect2 = root.get_visible_rect()
	defeated_actor.global_position = root.get_canvas_transform().affine_inverse() * Vector2(viewport.size.x * 0.5, -96.0)
	press_key(KEY_BACKSPACE)
	check(await wait_until(func() -> bool: return box.is_dialogue_active()), "Asterion calls out automatically after the table closes")
	check((box.get("_sequence") as DialogueSequence).sequence_id == &"asterion_farewell", "The final dialogue has its own sequence")
	check(root.get_camera_2d() != player_camera and not arena.has_node("ExitWarp"), "The camera goes to offscreen Asterion before showing the exit")
	await finish_dialogue(box)
	check(await wait_until(func() -> bool: return arena.has_node("ExitWarp")), "The inactive exit pedestal appears for the cutscene")
	check(not bool(arena.get("_exit_warp_active")), "The pedestal begins inactive")
	check(await wait_until(func() -> bool: return bool(completion.get("completed"))), "The warp activates and the camera returns")
	check(not arena.has_node("EntranceWarp") and bool(arena.get("_exit_warp_active")) and root.get_camera_2d() == player_camera, "The departure warp stays active after the cutscene")
	var counts: Dictionary = rewards._counts.duplicate()
	check(rewards._pending.is_empty(), "Asterion's booster has been opened")
	var exit_warp: Node2D = arena.get_node("ExitWarp")
	check(exit_warp.z_index > (arena.get_node("ThronePath") as TileMapLayer).z_index and exit_warp.z_index < player.z_index,
		"Warp stone renders between the trail and Nox")
	player.global_position = exit_warp.global_position - Vector2(0, 8)
	player.reset_physics_interpolation()
	await process_frame
	await capture("standing_on_warp")
	player.global_position = exit_warp.global_position - Vector2(0, 3)
	player.health = 21.0
	check(bool(arena.call("_can_leave")), "Exit warp recognizes Nox standing on its plate")
	press_key(KEY_E)
	var arrived: bool = await wait_until(func() -> bool: return current_scene != null and current_scene.scene_file_path == SceneJumper.WORLD_SCENE, 12.0)
	check(arrived, "Exit warp enters the open world")
	if not arrived:
		quit(1)
		return
	var world_player: Player = current_scene.get_node("Nox") as Player
	check(world_player.health == world_player.max_health, "The tutorial exit starts the open world at full health")
	var world_runtime: CardCombatRuntime = world_player.get_node("BoosterShooter").get("card_runtime") as CardCombatRuntime
	check(world_runtime.copy_loadout().mutation.card_id == FURY_HEART.card_id, "Equipped mutation survives the warp")
	check(rewards._counts == counts and rewards.pending_count() == 0, "World retains the revealed cards without granting extras")
	for card: CardDefinition in expected:
		check(rewards.owns(card) and rewards.count(card.card_id) == int(before_open.get(card.card_id, 0)) + 1, "A copy of each reward survived the warp")
	check(await wait_until(func() -> bool: return not world_player.intro_locked), "World entry finishes before testing the collection")
	check(bool(current_scene.call("open_card_collection")), "The world can open the real collection")
	var book: Node = get_first_node_in_group(&"card_table_modal")
	if book != null:
		var catalog: Array = book.get("_cards") as Array
		for card: CardDefinition in expected:
			var index: int = catalog.find(card)
			check(index >= 0, "Each obtained card has a collection page")
			if index >= 0:
				book.set("_index", index)
				book.call("_show_page")
				var finish: ShaderMaterial = book.get("_card_finish") as ShaderMaterial
				check(bool(finish.get_shader_parameter("owned")), "Each obtained card is unlocked in the world collection")
		book.queue_free()
		await process_frame
	var world_manifestations: Node = world_player.get_node("GameplayKit/Manifestations")
	check(bool(world_manifestations.call("open_equipment_menu")), "The world can open the equipment menu")
	var equipment: Node = get_first_node_in_group(&"card_table_modal")
	if equipment != null:
		var equipped: Array = equipment.get("_equipped") as Array
		for card: CardDefinition in expected:
			equipment.call("_select_aspect", card.get_kind())
			var available: Array = equipment.get("_available") as Array
			var in_slot: bool = equipped.any(func(active: CardDefinition) -> bool: return active != null and active.card_id == card.card_id)
			check(in_slot or card in available, "The obtained card is equipped or appears under its aspect")
		equipment.queue_free()
		await process_frame
	var new_session: REWARDS = REWARDS.new()
	root.add_child(new_session)
	check(new_session._counts.size() == 2 and new_session.pending_count() == 0
		and new_session.balance() == 0 and not new_session.owns(FURY_HEART), "New sessions ignore prior progress")
	new_session.queue_free()
	current_scene.queue_free()
	await process_frame
	print("ASTERION_TUTORIAL_REGRESSION ", "PASS" if failures.is_empty() else "FAIL", " | failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
