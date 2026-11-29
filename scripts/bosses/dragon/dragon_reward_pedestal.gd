extends "res://scripts/structures/booster_reward_pedestal.gd"
## Offers the dragon's pending booster at the same landmark on each visit.

const OPENER: PackedScene = preload("res://scenes/structures/booster_opener.tscn")
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
const MARKER: Script = preload("res://scripts/visual/booster_exclamation.gd")

var _progress: Node
var _dragon: Node
var _warning: Node2D


func configure(subject: Player, dragon: Node, anchor: Vector2, terrain_height: float) -> void:
	_dragon = dragon
	_configure_opener(OPENER, anchor, terrain_height)
	_opener.set("show_reward_from_distance", true)
	_warning = MARKER.new() as Node2D
	_warning.name = "RespawnWarning"
	_warning.set("combat_warning", true)
	_opener.get_node("Visuals").add_child(_warning)
	_bind_player(subject)
	_progress = get_node("/root/DragonProgress")
	_progress.connect("rewards_changed", _sync_reward)
	_dragon.connect("combat_changed", _sync_reward)
	_sync_reward()


func _sync_reward() -> void:
	var reward: Dictionary = _progress.call("pending_reward")
	_reward_volume = int(reward.get("volume", 0))
	_reward_cards = CATALOG.restore_pack(_reward_volume, reward.get("codes", []))
	_set_reward_available(_reward_volume > 0 and not _reward_cards.is_empty() and not bool(_dragon.call("is_fighting")))
	_update_countdown()


func _physics_process(_delta: float) -> void:
	_update_countdown()


func _update_countdown() -> void:
	var deadline: int = int(_progress.call("respawn_at_msec"))
	var remaining: int = deadline - Time.get_ticks_msec()
	var showing: bool = deadline > 0 and not bool(_dragon.call("is_fighting")) and remaining > -MARKER.COUNTDOWN_ZERO_MSEC
	_warning.call("set_countdown", maxi(remaining, 0) if showing else -1, _opener.call("reward_prompt"))
	_warning.call("set_active", showing)
	set_physics_process(showing)


func _grant_reward(cards: Array[CardDefinition]) -> void:
	_progress.call("claim_reward", cards)
