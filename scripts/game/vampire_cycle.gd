extends RefCounted

const ALTARS: Array[String] = [
	"room_2_forest_east", "room_2_forest_west", "room_2_river_south",
	"room_2_river_north", "room_2_castle_east", "room_2_castle_west",
]
const DEFEATED: StringName = &"vampire_defeated"
const REWARD_VISITED: StringName = &"vampire_reward_visited"
const RETURN_NOTICE: StringName = &"vampire_return_notice"
const FINAL_OPEN_SEEN: StringName = &"world_guide_final_open_seen"
const GUIDE_FINISHED: StringName = &"world_guide_finished"
