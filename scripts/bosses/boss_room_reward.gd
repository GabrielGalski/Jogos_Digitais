extends Node2D

const PEDESTAL: Script = preload("res://scripts/bosses/boss_reward_pedestal.gd")
const GATE: Script = preload("res://scripts/dungeon/warp_gate.gd")
const WORLD: String = "res://scenes/maps/open_world.tscn"

var _actor: Player
var _center: Vector2
var _exit_point: Vector2
var _visit_flag: StringName
var _leave: Callable
var _pedestal: PEDESTAL
var _warp: GATE


func configure(subject: Player, center: Vector2, exit_point: Vector2, visit_flag: StringName, leave: Callable) -> void:
	_actor = subject
	_center = center
	_exit_point = exit_point
	_visit_flag = visit_flag
	_leave = leave


func reveal() -> void:
	var rewards: Node = get_node("/root/BoosterRewards")
	var visited: bool = bool(rewards.call("has_progress", _visit_flag))
	_pedestal = PEDESTAL.new()
	_pedestal.name = "BossRewardPedestal"
	_pedestal.allow_empty_table = not visited
	add_child(_pedestal)
	_pedestal.place(_actor, _center)
	_pedestal.table_closed.connect(_unlock_exit)
	rewards.connect("progress_changed", _pedestal.refresh_reward)
	if visited:
		_place_exit()


func _unlock_exit() -> void:
	if is_instance_valid(_warp):
		return
	var rewards: Node = get_node("/root/BoosterRewards")
	rewards.call("mark_progress", _visit_flag)
	_pedestal.allow_empty_table = false
	_place_exit()


func _place_exit() -> void:
	_warp = GATE.new()
	_warp.name = "BossExitWarp"
	_warp.configure({"position": _exit_point, "Interact": true, "ShowActivation": true, "TargetScene": WORLD})
	add_child(_warp)
	_warp.actor = _actor
	_warp.travel_requested.connect(func(_gate: Node2D) -> void: _leave.call_deferred())
