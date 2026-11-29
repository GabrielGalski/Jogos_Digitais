extends Node
## Dragon rewards and cooldown live independently for the current play session.

signal rewards_changed

const RESPAWN_SECONDS: int = 10 * 60
const REWARD_ID: String = "dragon"
const CATALOG: Script = preload("res://scripts/cards/card_effect_catalog.gd")
@onready var _rewards: Node = get_node("/root/BoosterRewards")
var _reward_round: int = 0


func can_spawn() -> bool:
	return Time.get_ticks_msec() >= respawn_at_msec()


func respawn_at_msec() -> int:
	return int(_rewards.call("pedestal_respawn_at_msec", REWARD_ID))


func record_defeat() -> void:
	if bool(_rewards.call("record_pedestal_victory", REWARD_ID, RESPAWN_SECONDS, CATALOG.DRAGON_PACK)):
		_reward_round += 1
		_rewards.call("award_fight", self, _reward_round, true)
		rewards_changed.emit()


func pending_reward() -> Dictionary:
	var queue: Array = _rewards.call("pending_pedestal_packs", REWARD_ID) as Array
	return queue.front() if not queue.is_empty() else {}


func claim_reward(cards: Array[CardDefinition]) -> void:
	_rewards.call("claim_pedestal_pack", REWARD_ID, cards)
	rewards_changed.emit()
