extends "res://scripts/structures/booster_reward_pedestal.gd"

signal table_closed
const OPENER: PackedScene = preload("res://scenes/structures/booster_opener.tscn")

var allow_empty_table: bool = false


func place(subject: Player, anchor: Vector2, terrain_height: float = 0.0) -> void:
	if is_instance_valid(_opener):
		return
	_configure_opener(OPENER, anchor, terrain_height)
	_opener.set("show_reward_from_distance", true)
	_opener.set("show_reward_while_locked", true)
	_bind_player(subject)
	_opener.call("defer_platform_collision")
	refresh_reward()


func refresh_reward() -> void:
	if is_instance_valid(_opener):
		_set_reward_available(allow_empty_table or int(get_node("/root/BoosterRewards").call("table_count")) > 0)


func _show_reward() -> void:
	if is_instance_valid(player):
		get_node("/root/BoosterRewards").call("open_table", player, _on_table_closed, Callable(), allow_empty_table)


func _on_table_closed() -> void:
	table_closed.emit()
	refresh_reward()
