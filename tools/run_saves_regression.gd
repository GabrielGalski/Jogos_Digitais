extends SceneTree
## Run twice with the same isolated user directory, first -- --write, then -- --read.

const SAVES: Script = preload("res://scripts/game/run_saves.gd")
const HORDE: Script = preload("res://scripts/dungeon/spirit_horde_encounter.gd")
const MENU: String = "res://scenes/ui/title_menu.tscn"
const FURY: MutationCard = preload("res://resources/cards/fury_heart.tres")
var _failures: int = 0
var _saves: Node
var _rewards: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _wait_for_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _run() -> void:
	_saves = root.get_node("RunSaves")
	_rewards = root.get_node("BoosterRewards")
	if "--write" in OS.get_cmdline_user_args():
		await _write_run()
	else:
		await _verify_reload()
	print("RUN SAVES REGRESSION | failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _write_run() -> void:
	_check((_saves.call("list_slots") as Dictionary).is_empty(), "The test starts with an empty save directory")
	_check(_saves.call("create_slot", 1, "Exemplo") == "", "Create first named slot")
	var record: Dictionary = _saves.call("read_slot", 1)
	var initial_cards: Dictionary = record.rewards.cards
	_check(initial_cards.size() == 2 and initial_cards.has(&"M01") and initial_cards.has(&"CARD_INF_001"),
		"The new collection contains Slime and Golem")
	_check(_saves.call("create_slot", 2, " exemplo ") != "", "Names are unique with case and outer whitespace ignored")
	_check(_saves.call("create_slot", 2, "Outro") == "", "An independent slot can be created")
	_check(_saves.call("create_slot", 3, "Terceiro") == "", "A third slot is available")
	change_scene_to_file(MENU)
	await scene_changed
	var menu: Node = current_scene
	var new_game: Button = menu.find_child("NewGame", true, false) as Button
	new_game.pressed.emit()
	_check(menu.find_child("Slot4", true, false) != null and menu.find_child("Slot5", true, false) == null,
		"A fourth slot appears once all three initial positions are occupied")
	for slot: int in range(4, 11):
		_check(_saves.call("create_slot", slot, "Save %d" % slot) == "", "Create an extra slot")
	_check(_saves.call("create_slot", 11, "Excesso") != "", "Cap saves at ten")

	# Transfer into the real open world with slot 1 active.
	var scene: Node = load(SAVES.WORLD).instantiate()
	_check(_saves.call("enter_slot", 1, record, scene) == OK, "Activate the primary slot")
	if not await _wait_for_scene(SAVES.WORLD):
		_check(false, "The world scene opened")
		return
	var world: Node2D = current_scene as Node2D
	var player: Player = world.get_node("Nox") as Player
	var encounters: Array = world.get_node("SpiritHordes").get("encounters")
	var encounter: Node = encounters[0]
	var survivors: Array[Node2D] = []
	for index: int in range(8):
		var survivor: Node2D = encounter.call("_create_spirit", player.position + Vector2(90 + index * 20, 32), Rect2(), 0)
		survivors.append(survivor)
	encounter.set("phase", HORDE.Phase.ACTIVE)
	encounter.set("_elapsed", float(encounter.get("profile").get("open_world_minimum_duration")))
	encounter.set("defeated_count", encounter.get("kill_target") - 1)
	var last_target: Node2D = encounter.call("_create_spirit", player.position + Vector2(64, 32), Rect2(), 0)
	last_target.call("take_damage", last_target.call("get_current_health"))
	_check(survivors.all(func(enemy: Node2D) -> bool:
		return not enemy.call("is_alive") and enemy.has_meta(&"enemy_finishing_ray_played")
	), "Remaining enemies run the lethal animation on completion")
	_check(get_node_count_in_group(&"enemy_finishing_rays") == survivors.size() + 1 and get_node_count_in_group(&"enemy_finishing_lights") == 6,
		"Every survivor gets a cut with a bounded local light count")
	for ray: Node in get_nodes_in_group(&"enemy_finishing_rays"):
		var source: Node2D = ray.get("source") as Node2D
		_check(ray.get("cut_color") == source.get_parent().call("finishing_color"), "The cut uses each horde variant's palette")
	_check(encounter.get("defeated_count") == encounter.get("kill_target"), "Cleanup does not add player kills")
	var id: String = str(encounter.get("encounter_id"))
	var pending: Array = _rewards.call("pending_pedestal_packs", id)
	if pending.size() != 1:
		_check(false, "World altar supplies a booster")
		return
	var cards: Array[CardDefinition] = _rewards.call("claim_table_pack", str(pending[0].id))
	_check(cards.size() == 3, "Three cards go into the slot's collection")
	_rewards.call("complete_merchant_intro", &"tin")
	_rewards.call("complete_boss", &"elemental_defeated", 5)
	_rewards.call("grant_asterion_card", FURY)
	_rewards.call("mark_progress", &"asterion_defeated")
	_rewards.call("mark_progress", &"asterion_complete")
	var shooter: Node = player.get_node("BoosterShooter")
	var runtime: CardCombatRuntime = shooter.get("card_runtime")
	var loadout: CardLoadout = runtime.copy_loadout()
	loadout.mutation = FURY
	shooter.call("equip_cards", loadout)
	player.health = 43.0
	player.position += Vector2(120.0, 47.0)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var saved: Dictionary = _saves.call("read_slot", 1)
	var other: Dictionary = _saves.call("read_slot", 2)
	_check(saved.scene == SAVES.WORLD and not saved.player.has("position"), "The checkpoint is an entrance, not the current position")
	_check(other.rewards.cards == initial_cards and other.scene == SAVES.FIRST_SCENE and other.rewards.packs.is_empty(),
		"The other save still has only the two starter cards and its own scene")


func _verify_reload() -> void:
	_check((_saves.call("list_slots") as Dictionary).size() == 10, "The next process sees all saved slots")
	var record: Dictionary = _saves.call("read_slot", 1)
	change_scene_to_file(MENU)
	await scene_changed
	var menu: Node = current_scene
	var continued: Button = menu.find_child("Continue", true, false) as Button
	continued.pressed.emit()
	_check(menu.find_child("Slot10", true, false) != null, "Continue shows the ten saves")
	var erase: Button = menu.find_child("Delete10", true, false) as Button
	erase.pressed.emit()
	var confirmation: Button = menu.find_child("ConfirmDelete", true, false) as Button
	var cancel: Button = menu.find_child("CancelDelete", true, false) as Button
	_check(confirmation != null and cancel != null and cancel.has_focus()
		and not (_saves.call("read_slot", 10) as Dictionary).is_empty(), "The X opens an inline confirmation focused on Cancel")
	if confirmation == null:
		return
	confirmation.pressed.emit()
	_check((_saves.call("read_slot", 10) as Dictionary).is_empty(), "Confirming removes the save and opens a slot")
	var selected: Button = menu.find_child("Slot1", true, false) as Button
	selected.pressed.emit()
	if not await _wait_for_scene(SAVES.WORLD):
		_check(false, "Continue restores the open world from disk")
		return
	var world: Node2D = current_scene as Node2D
	var player: Player = world.get_node("Nox") as Player
	var gate: Node = world.get("_arrival_gate")
	_check(gate != null and player.position.is_equal_approx(gate.call("spawn_position")), "Loading starts at the arrival portal")
	_check(float(record.player.health) == 43.0, "The save records the player's last health")
	_check(player.health == 100.0 and player.max_health == 100.0, "Loading the world entrance restores full health")
	var saved_balance: int = int(record.rewards.wallet.balance)
	_check(saved_balance >= 4 and saved_balance <= 7 and _rewards.call("balance") == saved_balance
		and _rewards.call("merchant_introduced", &"tin"), "Coins and merchant state survive, including a possible horde reward")
	_check((_rewards.call("export_run") as Dictionary)["cards"] == record.rewards.cards, "Card quantities survive")
	var runtime: CardCombatRuntime = player.get_node("BoosterShooter").get("card_runtime")
	_check(runtime.copy_loadout().mutation.card_id == FURY.card_id, "Equipment survives")
	_check(_rewards.call("table_count") == 2 and _rewards.call("has_progress", &"elemental_defeated"),
		"Unopened boosters and permanent boss completion survive")
	var encounter: Node = world.get_node("SpiritHordes").get("encounters")[0]
	var id: String = str(encounter.get("encounter_id"))
	var remaining: int = int(_rewards.call("pedestal_respawn_at_msec", id)) - Time.get_ticks_msec()
	_check(encounter.get("has_cleared_once") and remaining > 0 and remaining < 300000, "Altar completion and remaining cooldown survive")
	if encounter.get("has_cleared_once"):
		_check(world.get_node("FinalPortal").get("completed_altars") >= 1, "Restored altar advances the final portal")
	var tab: InputEventKey = InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	await process_frame
	_check(current_scene == world, "Tab does not skip gameplay")
	var arena: Node = load(SAVES.ASTERION).instantiate()
	var asterion_record: Dictionary = record.duplicate(true)
	asterion_record.scene = SAVES.ASTERION
	_saves.call("enter_slot", 1, asterion_record, arena)
	if not await _wait_for_scene(SAVES.ASTERION):
		_check(false, "A completed Asterion checkpoint reloads")
		return
	await arena.entrance_finished
	_check(arena.has_node("ExitWarp") and bool(arena.get("_exit_warp_active")),
		"Asterion's exit remains unlocked after returning at the entrance")
	var pause_menu: CanvasLayer = root.get_node("PauseMenu") as CanvasLayer
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(paused and pause_menu.visible, "Escape opens the pause menu in a saved run")
	pause_menu.call("_leave", false)
	_check(await _wait_for_scene(MENU), "Returning to the title works from the pause menu")
	_check(not paused and not pause_menu.visible and (_saves.call("read_slot", 1) as Dictionary).scene == SAVES.ASTERION,
		"Returning to the title flushes the active area's checkpoint")
	root.push_input(escape, true)
	_check(not pause_menu.visible, "The title does not open the pause menu")
