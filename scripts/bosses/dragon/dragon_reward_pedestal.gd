extends "res://scripts/bosses/boss_reward_pedestal.gd"
## The opening pedestal exists only during the dragon's cooldown.

const MARKER: Script = preload("res://scripts/visual/booster_exclamation.gd")

var _progress: Node
var _warning: Node2D
var _terrain_height: float


func configure(subject: Player, anchor: Vector2, terrain_height: float) -> void:
	player = subject
	position = anchor
	_terrain_height = terrain_height
	_progress = get_node("/root/DragonProgress")
	if not bool(_progress.call("can_spawn")):
		reveal()


func reveal() -> void:
	place(player, position, _terrain_height)
	_warning = MARKER.new() as Node2D
	_warning.name = "RespawnWarning"
	_warning.set("combat_warning", true)
	_opener.get_node("Visuals").add_child(_warning)
	_update_countdown()


func _physics_process(_delta: float) -> void:
	_update_countdown()


func _update_countdown() -> void:
	if not is_instance_valid(_opener):
		return
	var remaining: int = int(_progress.call("respawn_at_msec")) - Time.get_ticks_msec()
	if remaining <= 0:
		_set_reward_available(false)
		_opener.hide()
		_opener.queue_free()
		_opener = null
		_warning = null
		return
	refresh_reward()
	_warning.call("set_countdown", remaining, _opener.call("reward_prompt"))
	_warning.call("set_active", true)
