extends Node2D
## Shared stone opener and pack viewer for encounter rewards.

const WORLD_BODY_WIDTH: float = 39.375

var player: Player
var _opener: Node2D


func _configure_opener(model: PackedScene, anchor: Vector2, terrain_height: float) -> void:
	position = anchor
	_opener = model.instantiate() as Node2D
	_opener.name = "BoosterOpener"
	_set_reward_available(false)
	_opener.set("click_interaction_enabled", true)
	add_child(_opener)
	_opener.connect("interacted", _show_reward)
	_opener.call("fit_on_platform", WORLD_BODY_WIDTH / absf(global_scale.x), Vector2.ZERO, terrain_height)


func _bind_player(subject: Player) -> void:
	player = subject
	_opener.call("bind_player", player)


func _set_reward_available(available: bool, keyboard: bool = true) -> void:
	_opener.set("interaction_enabled", available)
	_opener.set("action_prompt_enabled", available and keyboard)


func _show_reward() -> void:
	if is_instance_valid(player):
		get_node("/root/BoosterRewards").call("open_table", player)
