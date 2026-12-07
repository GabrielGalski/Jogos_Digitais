extends Node
## Shared scene travel for authored encounters and portals.

const WORLD_SCENE: String = "res://scenes/maps/open_world.tscn"
const SPIRIT_SCENE: String = "res://scenes/dungeon/ldtk_arena.tscn"
const ASTERION_SCENE: String = "res://scenes/tutorial_arena.tscn"
const ELEMENTAL_SCENE: String = "res://scenes/bosses/elemental_golem_arena.tscn"
const VAMPIRE_SCENE: String = "res://scenes/bosses/vampire_arena.tscn"
var _swapping: bool = false


func travel_to_scene(source: Node, destination: String, subject: Player = null,
		before_arrival: Callable = Callable()) -> bool:
	if _swapping or not is_instance_valid(source) or not ResourceLoader.exists(destination, "PackedScene"):
		return false
	var packed: PackedScene = load(destination) as PackedScene
	if packed == null:
		return false
	var next_scene: Node = packed.instantiate()
	if next_scene == null:
		return false
	if is_instance_valid(subject) and not subject.dead and "entry_player_state" in next_scene:
		var shooter: Node = subject.get_node("BoosterShooter")
		next_scene.set("entry_player_state", {"health": subject.health, "max_health": subject.max_health,
			"dash_charges": subject.dash_charges, "dash_recovery": subject.dash_recovery,
			"card_runtime": shooter.get("card_runtime"), "cooldown": shooter.get("cooldown")})
	_swapping = true
	var outgoing: Node = get_tree().current_scene
	if outgoing == null or (source != outgoing and not outgoing.is_ancestor_of(source)):
		outgoing = source
	var parent: Node = outgoing.get_parent()
	if parent == null:
		next_scene.free()
		_swapping = false
		return false
	if before_arrival.is_valid():
		before_arrival.call()
	# Exit the old scene first so defeat/modal cleanup cannot pause the new scene.
	parent.remove_child(outgoing)
	get_tree().paused = false
	Engine.time_scale = 1.0
	parent.add_child(next_scene)
	get_tree().current_scene = next_scene
	outgoing.queue_free()
	_swapping = false
	return true
