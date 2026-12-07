extends "res://scripts/structures/booster_reward_pedestal.gd"
## The authored totem follows its encounter; the encounter owns all combat rules.

const OPENER: PackedScene = preload("res://scenes/structures/booster_opener_marked.tscn")
const MARKER: Script = preload("res://scripts/visual/booster_exclamation.gd")
const ACTION_PROMPT: Script = preload("res://scripts/visual/world_action_prompt.gd")
const HORDE: Script = preload("res://scripts/dungeon/spirit_horde_encounter.gd")
const COOLDOWN_SECONDS: int = 5 * 60

var encounter: Node2D
var progress: float:
	get:
		if not is_instance_valid(encounter):
			return 0.0
		return float(encounter.call("completion_progress"))
var data: Dictionary
var _idle_marker: Node2D
var _warning: Node2D
var _action: Sprite2D
var _rewards: Node
var _reward_id: String
var _respawn_at: int = 0
var _table_available: bool = false


func configure(description: Dictionary) -> void:
	data = description
	_configure_opener(OPENER, data["position"], float(data.get("TerrainHeight", 0.0)))
	_opener.call("configure_horde_footprint")
	_opener.set("show_reward_from_distance", true)
	_idle_marker = _opener.get_node("Visuals/ExclamationMarker") as Node2D
	_warning = MARKER.new() as Node2D
	_warning.name = "CombatWarning"
	_warning.set("combat_warning", true)
	_opener.get_node("Visuals").add_child(_warning)
	_warning.call("set_active", false)
	_action = ACTION_PROMPT.new() as Sprite2D
	_action.name = "ActionPrompt"
	add_child(_action)
	_action.scale = Vector2.ONE / global_scale.abs()
	_action.call("configure", to_local(_idle_marker.call("prompt_world_position")))


func bind_encounter(subject: Player, horde: Node2D) -> void:
	_bind_player(subject)
	encounter = horde
	_rewards = get_node("/root/BoosterRewards")
	_reward_id = str(encounter.get("encounter_id"))
	_respawn_at = int(_rewards.call("pedestal_respawn_at_msec", _reward_id))
	if bool(_rewards.call("pedestal_cleared", _reward_id)):
		encounter.call("restore_completion", bool(encounter.call("is_ghost_tutorial")) or Time.get_ticks_msec() < _respawn_at)
	_action.call("configure", to_local(_idle_marker.call("prompt_world_position")))
	encounter.connect("started", _on_encounter_started)
	encounter.connect("cleared", _on_encounter_cleared)
	encounter.connect("aborted", _refresh)
	_refresh()


func can_activate() -> bool:
	if not is_instance_valid(player) or not is_instance_valid(encounter):
		return false
	return int(encounter.get("phase")) == HORDE.Phase.WAITING and not player.dead \
		and not player.intro_locked and not player.is_dashing() \
		and player.global_position.distance_to(global_position) <= float(_opener.get("activation_radius")) \
		and bool(encounter.call("can_begin"))


func _refresh() -> void:
	var phase: int = int(encounter.get("phase"))
	var available: bool = can_activate()
	var active: bool = phase == HORDE.Phase.ACTIVE
	var remaining: int = _respawn_at - Time.get_ticks_msec()
	var show_timer: bool = not active and not bool(encounter.call("is_ghost_tutorial")) \
		and _respawn_at > 0 and remaining > -MARKER.COUNTDOWN_ZERO_MSEC
	var prompt: Sprite2D = _action if available else _opener.call("reward_prompt") as Sprite2D
	_warning.call("set_countdown", maxi(remaining, 0) if show_timer else -1, prompt)
	_warning.call("set_active", active or show_timer)
	_idle_marker.call("set_active", phase == HORDE.Phase.WAITING and not available and not show_timer)
	_action.call("set_available", available)
	_opener.call("set_horde_active", active)
	var reward_available: bool = not active and not bool(encounter.call("is_ghost_tutorial")) and int(_rewards.call("table_count")) > 0
	if reward_available != _table_available:
		_table_available = reward_available
		_idle_marker.call("set_lift", 10.0 if _table_available else 0.0)
		_action.call("configure", to_local(_idle_marker.call("prompt_world_position")))
	_set_reward_available(reward_available, not available)
	set_physics_process(phase == HORDE.Phase.WAITING or phase == HORDE.Phase.CLEARED)


func _physics_process(_delta: float) -> void:
	if is_instance_valid(encounter):
		if int(encounter.get("phase")) == HORDE.Phase.CLEARED and not bool(encounter.call("is_ghost_tutorial")) and Time.get_ticks_msec() >= _respawn_at:
			encounter.call("rearm")
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or (key.physical_keycode != KEY_E and key.keycode != KEY_E):
		return
	if can_activate():
		get_viewport().set_input_as_handled()
		if not bool(encounter.call("is_ghost_tutorial")) and bool(_rewards.call("open_table", player, Callable(), Callable(encounter, "begin"))):
			return
		encounter.call("begin")


func _show_reward() -> void:
	if can_activate():
		_rewards.call("open_table", player, Callable(), Callable(encounter, "begin"))
	else:
		super._show_reward()


func _on_encounter_started() -> void:
	_refresh()


func _on_encounter_cleared() -> void:
	var pack_count: int = int(encounter.call("booster_reward_count"))
	_rewards.call("record_pedestal_victory", _reward_id, COOLDOWN_SECONDS, 0, pack_count)
	_respawn_at = int(_rewards.call("pedestal_respawn_at_msec", _reward_id))
	_refresh()
