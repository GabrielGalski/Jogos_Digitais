extends Node
## Each numbered file holds one run. A checkpoint describes an entrance, never a live fight.

const MAX_SLOTS: int = 10
const FIRST_SCENE: String = "res://scenes/dungeon/ghost_tutorial_start.tscn"
const WORLD: String = "res://scenes/maps/open_world.tscn"
const ASTERION: String = "res://scenes/tutorial_arena.tscn"
const ELEMENTAL: String = "res://scenes/bosses/elemental_golem_arena.tscn"
const VAMPIRE: String = "res://scenes/bosses/vampire_arena.tscn"
const DIRECTORY: String = "user://saves"
const VERSION: int = 1
const RUN_DIFFICULTY: Script = preload("res://scripts/game/run_difficulty.gd")
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")

var _slot: int = 0
var _run: Dictionary = {}
var _dirty: bool = false
var _checkpoint_poll: float = 0.0
var _scene_id: int = 0
@onready var _rewards: Node = get_node("/root/BoosterRewards")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	_rewards.connect("progress_changed", _queue_write)


func _slot_path(slot: int) -> String:
	return "%s/slot_%02d.save" % [DIRECTORY, slot]


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var content: Variant = file.get_var(false)
	if not content is Dictionary:
		return {}
	var data: Dictionary = content
	if (int(data.get("version", 0)) != VERSION or str(data.get("name", "")).is_empty()
			or data.get("scene", "") not in [FIRST_SCENE, WORLD, ASTERION, ELEMENTAL, VAMPIRE]
			or not data.get("rewards") is Dictionary):
		return {}
	data["difficulty"] = RUN_DIFFICULTY.normalize(data.get("difficulty"))
	return data


func read_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > MAX_SLOTS:
		return {}
	var path: String = _slot_path(slot)
	var data: Dictionary = _read(path)
	return data if not data.is_empty() else _read(path + ".bak")


func list_slots() -> Dictionary:
	var slots: Dictionary = {}
	for slot: int in range(1, MAX_SLOTS + 1):
		var data: Dictionary = read_slot(slot)
		if not data.is_empty():
			slots[slot] = str(data.name)
	return slots


func validate_slot_name(slot: int, title: String) -> String:
	if _slot != 0:
		return "Volte à tela inicial para criar outro save."
	var name_in_menu: String = title.strip_edges()
	if name_in_menu.is_empty():
		return "Digite um nome para o save."
	if slot < 1 or slot > MAX_SLOTS or not read_slot(slot).is_empty():
		return "Esse espaço já está ocupado."
	for existing: String in list_slots().values():
		if existing.nocasecmp_to(name_in_menu) == 0:
			return "Já existe um save com esse nome."
	return ""


func create_slot(slot: int, title: String, difficulty: String = RUN_DIFFICULTY.NORMAL) -> String:
	var problem: String = validate_slot_name(slot, title)
	if not problem.is_empty():
		return problem
	_rewards.call("start_new_run")
	var data: Dictionary = {"version": VERSION, "name": title.strip_edges(), "scene": FIRST_SCENE,
		"difficulty": RUN_DIFFICULTY.normalize(difficulty),
		"warp": "", "rewards": _rewards.call("export_run")}
	return "" if _write(slot, data) == OK else "Não foi possível criar o save."


func delete_slot(slot: int) -> Error:
	if slot == _slot or read_slot(slot).is_empty():
		return ERR_INVALID_PARAMETER
	var path: String = _slot_path(slot)
	for suffix: String in [".tmp", ".bak", ""]:
		if FileAccess.file_exists(path + suffix):
			var error: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
			if error != OK:
				return error
	return OK


func enter_slot(slot: int, data: Dictionary, scene: Node) -> Error:
	if data.is_empty() or scene == null:
		return ERR_INVALID_PARAMETER
	_rewards.call("restore_run", data.rewards)
	if "arrival_warp_id" in scene and not str(data.get("warp", "")).is_empty():
		scene.set("arrival_warp_id", str(data.warp))
	if "entry_player_state" in scene:
		scene.set("entry_player_state", _entry_state(data.get("player", {})))
	_slot = slot
	_run = data.duplicate(true)
	_run["difficulty"] = RUN_DIFFICULTY.normalize(data.get("difficulty"))
	_scene_id = 0
	var tree: SceneTree = get_tree()
	var error: Error = tree.change_scene_to_node(scene)
	if error != OK:
		scene.free()
		_slot = 0
		return error
	_reveal_entrance()
	return OK


func _reveal_entrance() -> void:
	var overlay: CanvasLayer = CanvasLayer.new()
	overlay.layer = 120
	add_child(overlay)
	var veil: ColorRect = ColorRect.new()
	veil.color = Color.BLACK
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().scene_changed
	var fade: Tween = create_tween()
	fade.tween_property(veil, "color:a", 0.0, 0.32)
	fade.tween_callback(overlay.queue_free)


func _entry_state(saved: Dictionary) -> Dictionary:
	if saved.is_empty():
		return {}
	var loadout: CardLoadout = CardLoadout.new()
	var cards: Array = saved.get("equipment", [])
	if cards.size() == 3:
		for card: CardDefinition in CATALOG.implemented_cards():
			var code: StringName = CATALOG.alias(card)
			if card is ManifestationCard and code == cards[0]:
				loadout.manifestation = card as ManifestationCard
			elif card is InfusionCard and code == cards[1]:
				loadout.infusion = card as InfusionCard
			elif card is MutationCard and code == cards[2]:
				loadout.mutation = card as MutationCard
	var runtime: CardCombatRuntime = CardCombatRuntime.new()
	runtime.equip(loadout)
	runtime.dragon_kills = int(saved.get("dragon_kills", 0))
	return {"max_health": float(saved.get("max_health", 100.0)), "health": float(saved.get("health", 100.0)),
		"card_runtime": runtime}


func leave_run() -> void:
	flush()
	_slot = 0
	_run.clear()
	_dirty = false
	_scene_id = 0


func is_active() -> bool:
	return _slot > 0


func active_save_name() -> String:
	return str(_run.get("name", "")) if is_active() else ""


func active_difficulty() -> String:
	return RUN_DIFFICULTY.normalize(_run.get("difficulty")) if is_active() else RUN_DIFFICULTY.NORMAL


func _queue_write() -> void:
	if _slot == 0 or _dirty:
		return
	_dirty = true
	flush.call_deferred()


func _process(delta: float) -> void:
	if _slot == 0:
		return
	_checkpoint_poll -= delta
	var scene: Node = get_tree().current_scene
	if _checkpoint_poll <= 0.0 or (scene != null and scene.get_instance_id() != _scene_id):
		_checkpoint_poll = 1.0
		_scene_id = scene.get_instance_id() if scene != null else 0
		flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		quit_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		flush()


func quit_game() -> void:
	flush()
	get_tree().quit()


func flush() -> void:
	_dirty = false
	if _slot == 0:
		return
	var data: Dictionary = _run.duplicate(true)
	var scene: Node = get_tree().current_scene
	if scene != null:
		_capture_checkpoint(data, scene)
	data["rewards"] = _rewards.call("export_run")
	if data == _run:
		return
	var error: Error = _write(_slot, data)
	if error == OK:
		_run = data
	else:
		push_warning("Save %d: %s" % [_slot, error_string(error)])


func _capture_checkpoint(data: Dictionary, scene: Node) -> void:
	var path: String = scene.scene_file_path
	if path == "res://scenes/dungeon/ldtk_arena.tscn":
		path = WORLD if scene.get("level_name") == "Room_2" else FIRST_SCENE
	if path not in [FIRST_SCENE, WORLD, ASTERION, ELEMENTAL, VAMPIRE]:
		return
	var player: Player = scene.get_node_or_null("Nox") as Player
	if player == null:
		player = scene.get_node_or_null("Mox") as Player
	if player == null:
		return
	data["scene"] = path
	data["warp"] = str(scene.get("arrival_warp_id")) if "arrival_warp_id" in scene else ""
	var runtime: CardCombatRuntime = player.get_node("BoosterShooter").get("card_runtime") as CardCombatRuntime
	var loadout: CardLoadout = runtime.copy_loadout()
	var health: float = player.max_health if player.dead or player.health <= 0.0 else player.health
	data["player"] = {"health": health, "max_health": player.max_health,
		"equipment": [CATALOG.alias(loadout.manifestation), CATALOG.alias(loadout.infusion), CATALOG.alias(loadout.mutation)],
		"dragon_kills": runtime.dragon_kills}


func _write(slot: int, data: Dictionary) -> Error:
	var directory: String = ProjectSettings.globalize_path(DIRECTORY)
	var error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return error
	var path: String = ProjectSettings.globalize_path(_slot_path(slot))
	var file: FileAccess = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var(data, false)
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return error
	if FileAccess.file_exists(path):
		error = DirAccess.rename_absolute(path, path + ".bak")
		if error != OK:
			return error
	error = DirAccess.rename_absolute(path + ".tmp", path)
	if error == OK and FileAccess.file_exists(path + ".bak"):
		DirAccess.remove_absolute(path + ".bak")
	return error
