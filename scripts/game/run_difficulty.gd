extends RefCounted

const NORMAL: String = "normal"
const EASY: String = "easy"
const EASY_HEALTH_MULTIPLIER: float = 0.75


static func normalize(value: Variant) -> String:
	return EASY if value == EASY else NORMAL


static func enemy_health(base_health: float) -> float:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var saves: Node = tree.root.get_node_or_null("RunSaves") if tree != null else null
	if saves != null and saves.call("active_difficulty") == EASY:
		return base_health * EASY_HEALTH_MULTIPLIER
	return base_health
