extends Node2D
## The six cleared altars unlock the route to the Vampire arena.

signal progress_changed(completed: int, active_runes: int, charged: bool)

const GATE: Script = preload("res://scripts/dungeon/warp_gate.gd")
const SCENES: Script = preload("res://scripts/debug/scene_jumper.gd")
const STONE_TEXTURE: Texture2D = preload("res://assets/tiles/structures/final portal/portal1.png")
const MASK: Texture2D = preload("res://assets/visual/structures/final_portal_map.png")
const STONE: Shader = preload("res://shaders/castle_structure_palette.gdshader")
const RUNES: Shader = preload("res://shaders/final_portal_runes.gdshader")
const STATIC: Shader = preload("res://shaders/final_portal_static.gdshader")
const ENTITIES: Script = preload("res://scripts/dungeon/ldtk_door_blocks.gd")
const REQUIRED_ALTARS: int = 6
const RUNES_PER_ALTAR: int = 4
const SOURCE_PIVOT: Vector2 = Vector2(96, 104)
const INTERACTION_BOUNDS: Rect2 = Rect2(-38, 6, 76, 22)
const FOOTPRINT_WIDTH: float = 142.0
const FOOTPRINT_HEIGHT: float = 24.0

var completed_altars: int = 0
var active_runes: int = 0
var ready_for_final_battle: bool = false
var ground_height: float = 0.0
var _world: Node2D
var _gate: Node2D
var _tracked: Dictionary[String, Node2D] = {}
var _completed: Dictionary[String, bool] = {}
var _rune_material: ShaderMaterial
var _static_material: ShaderMaterial
var _elapsed: float = 0.0
var _frame: int = -1


func configure(world: Node2D, layers: Array, encounters: Array) -> void:
	_world = world
	position = castle_position(layers)
	ground_height = float(world.call("_terrain_and_warp_height", world.to_global(position)))
	add_to_group(&"final_portals")
	_build_presentation()
	_build_footprint()

	_gate = GATE.new()
	_gate.name = "FinalWarp"
	_gate.call("configure", {
		"position": Vector2.ZERO, "WarpId": "final", "Interact": true,
		"InteractionBounds": INTERACTION_BOUNDS, "PromptOffset": Vector2(0, -29), "GroundHeight": ground_height,
		"RequiredCondition": "all_six_altars_clear", "TargetScene": SCENES.VAMPIRE_SCENE,
	})
	_gate.z_index = 1
	_gate.set("actor", world.get_node("Nox"))
	_gate.set("gameplay", world.get_node("Gameplay"))
	_gate.set("travel_available", _route_available)
	_gate.connect("travel_requested", _on_travel_requested)
	add_child(_gate)

	for encounter: Node2D in encounters:
		var id: String = str(encounter.get("encounter_id"))
		if id.is_empty() or _tracked.has(id):
			continue
		_tracked[id] = encounter
		encounter.connect("cleared", _on_altar_cleared.bind(id))
		if bool(encounter.get("has_cleared_once")):
			_completed[id] = true
	_refresh_progress()


func _build_presentation() -> void:
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var presentation: Node2D = Node2D.new()
	presentation.name = "Presentation"
	presentation.position.y = -ground_height
	add_child(presentation)
	_add_layer(presentation, "Stone", STONE_TEXTURE, STONE)
	var animated_surface: Sprite2D = _add_layer(presentation, "WhiteStatic", MASK, STATIC)
	_static_material = animated_surface.material as ShaderMaterial
	var inscriptions: Sprite2D = _add_layer(presentation, "Runes", MASK, RUNES)
	_rune_material = inscriptions.material as ShaderMaterial
	_rune_material.set_shader_parameter(&"rune_map", MASK)
	_rune_material.set_shader_parameter(&"idle_color", Color("#3e3546"))


func _build_footprint() -> void:
	var solid: StaticBody2D = StaticBody2D.new()
	solid.name = "Solid"
	solid.collision_layer = 1
	solid.collision_mask = 0
	var capsule: CapsuleShape2D = CapsuleShape2D.new()
	capsule.radius = FOOTPRINT_HEIGHT * 0.5
	capsule.height = FOOTPRINT_WIDTH
	var collider: CollisionShape2D = CollisionShape2D.new()
	collider.position = Vector2(0, -7)
	collider.rotation = PI * 0.5
	collider.shape = capsule
	solid.add_child(collider)
	add_child(solid)


func _add_layer(parent: Node2D, layer_name: String, texture: Texture2D, shader: Shader) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = layer_name
	sprite.texture = texture
	sprite.centered = false
	sprite.position = -SOURCE_PIVOT
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	sprite.material = material
	parent.add_child(sprite)
	return sprite


static func castle_position(layers: Array) -> Vector2:
	var castle: Rect2 = Rect2()
	for layer: Dictionary in layers:
		if not bool(layer.get("visible", true)):
			continue
		var offset: Vector2 = Vector2(float(layer.get("__pxTotalOffsetX", 0)), float(layer.get("__pxTotalOffsetY", 0)))
		for entity: Dictionary in layer.get("entityInstances", []):
			if str(entity.get("__identifier", "")) != "ElevationArea" or not bool(ENTITIES.fields(entity).get("Enabled", true)):
				continue
			var area: Rect2 = ENTITIES.entity_rect(entity, offset)
			if area.get_area() > castle.get_area():
				castle = area
	return Vector2(castle.get_center().x, castle.position.y + 288.0)


func _route_available() -> bool:
	return ready_for_final_battle and bool(_world.get("entry_complete"))


func _on_travel_requested(gate: Node2D) -> void:
	_world.call_deferred("_begin_warp_travel", gate)


func _on_altar_cleared(id: String) -> void:
	if not _tracked.has(id) or _completed.has(id):
		return
	_completed[id] = true
	_refresh_progress()


func _refresh_progress() -> void:
	completed_altars = mini(_completed.size(), REQUIRED_ALTARS)
	active_runes = completed_altars * RUNES_PER_ALTAR
	ready_for_final_battle = _tracked.size() == REQUIRED_ALTARS and completed_altars == REQUIRED_ALTARS
	_rune_material.set_shader_parameter(&"active_runes", active_runes)
	_world.get_node("Gameplay").call("set_condition", "all_six_altars_clear", ready_for_final_battle)
	progress_changed.emit(completed_altars, active_runes, ready_for_final_battle)


func _physics_process(delta: float) -> void:
	if _static_material == null:
		return
	_elapsed += delta
	var frame: int = floori(_elapsed * 12.0)
	if frame != _frame:
		_frame = frame
		_static_material.set_shader_parameter(&"elapsed", _elapsed)
