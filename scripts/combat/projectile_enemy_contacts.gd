extends RefCounted
## Sweeps the bullet's width through damage-only capsules; movement shapes stay intact.

const WALL_RICOCHET_SPEED: float = 1.75
const SCENERY_LAYER: int = 1 << 6
const SCENERY_GROUP: StringName = &"projectile_scenery"
const MOVEMENT_ONLY: StringName = &"projectile_movement_only"
const CONTACT_GRID: StringName = &"projectile_contact_grid"
const CELL: float = 48.0


class ContactGrid:
	var frame: int = -1
	var count: int = -1
	var broad_extent: float = 0.0
	var radius_scale: float = 1.0
	var buckets: Dictionary[Vector2i, Array] = {}
	var other_capsules: Array[Node2D] = []
	var non_capsule_bodies: Array[CollisionObject2D] = []
	var capsule_rids: Array[RID] = []
	var order: Dictionary[int, int] = {}
	var capsules: Array[Node2D] = []

	func refresh(tree: SceneTree) -> void:
		var tick: int = Engine.get_physics_frames()
		var population: int = tree.get_node_count_in_group(&"enemy_bodies")
		if frame == tick and count == population:
			return
		frame = tick
		count = population
		broad_extent = 0.0
		radius_scale = 1.0
		buckets.clear()
		other_capsules.clear()
		non_capsule_bodies.clear()
		capsule_rids.clear()
		order.clear()
		capsules.clear()
		for node: Node in tree.get_nodes_in_group(&"enemy_bodies"):
			var body: CollisionObject2D = node as CollisionObject2D
			if not node.has_method("get_projectile_hurt_capsule"):
				if body != null:
					non_capsule_bodies.append(body)
				continue
			if body != null:
				capsule_rids.append(body.get_rid())
			var enemy: Node2D = node as Node2D
			if enemy == null:
				continue
			order[enemy.get_instance_id()] = capsules.size()
			capsules.append(enemy)
			if not enemy.is_in_group(&"open_world_horde_enemies"):
				other_capsules.append(enemy)
				continue
			var capsule: Dictionary = enemy.call("get_projectile_hurt_capsule") as Dictionary
			var center: Vector2 = enemy.to_global(capsule.get("center", Vector2.ZERO) as Vector2)
			var radius: float = maxf(float(capsule.get("radius", 0.0)), 0.0)
			var half_height: float = maxf(float(capsule.get("height", radius * 2.0)) * 0.5, radius)
			var scale: Vector2 = enemy.global_scale.abs()
			var maximum_scale: float = maxf(scale.x, scale.y)
			broad_extent = maxf(broad_extent, half_height * maximum_scale)
			radius_scale = maxf(radius_scale, maximum_scale / maxf(minf(scale.x, scale.y), 0.001))
			var cell: Vector2i = Vector2i((center / CELL).floor())
			if not buckets.has(cell):
				buckets[cell] = []
			buckets[cell].append(enemy)

	func query(origin: Vector2, endpoint: Vector2, projectile_radius: float) -> Array[Node2D]:
		if buckets.is_empty():
			return capsules
		var bounds: Rect2 = Rect2(origin, Vector2.ZERO).expand(endpoint).grow(broad_extent + projectile_radius * radius_scale)
		var first: Vector2i = Vector2i((bounds.position / CELL).floor())
		var last: Vector2i = Vector2i((bounds.end / CELL).floor())
		if (last.x - first.x + 1) * (last.y - first.y + 1) >= buckets.size() + 8:
			return capsules
		var result: Array[Node2D] = other_capsules.duplicate()
		for y: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				var cell: Vector2i = Vector2i(x, y)
				if buckets.has(cell):
					result.append_array(buckets[cell])
		result.sort_custom(func(a: Node2D, b: Node2D) -> bool: return int(order[a.get_instance_id()]) < int(order[b.get_instance_id()]))
		return result


static func invalidate_horde_positions(tree: SceneTree) -> void:
	if tree.has_meta(CONTACT_GRID):
		(tree.get_meta(CONTACT_GRID) as ContactGrid).frame = -1


static func wall_reflection(contact: Dictionary, incoming: Vector2) -> Vector2:
	if not contact.has("rid") or bool(contact.get("sound_block", false)):
		return Vector2.ZERO
	if (PhysicsServer2D.body_get_collision_layer(contact.rid) & (1 | SCENERY_LAYER)) == 0:
		return Vector2.ZERO
	return contact_reflection(contact, incoming)


static func contact_reflection(contact: Dictionary, incoming: Vector2) -> Vector2:
	var normal: Vector2 = contact.get("normal", Vector2.ZERO) as Vector2
	if normal.is_zero_approx() or incoming.dot(normal) >= -0.001:
		return Vector2.ZERO
	return incoming.bounce(normal).normalized()


static func terrain_ray(tree: SceneTree, space: PhysicsDirectSpaceState2D, origin: Vector2,
		endpoint: Vector2, mask: int, exclusions: Array[RID] = [], visual_offset: Vector2 = Vector2.ZERO,
		ground_offset: Vector2 = Vector2.ZERO) -> Dictionary:
	var excluded: Array[RID] = exclusions
	if (mask & 1) != 0 and tree.has_group(MOVEMENT_ONLY):
		excluded = exclusions.duplicate()
		for body: StaticBody2D in tree.get_nodes_in_group(MOVEMENT_ONLY):
			excluded.append(body.get_rid())
	# Manifestations fly at their drawn height. Only terrain on layer 1 uses the ground plane.
	var projected: bool = (mask & 1) != 0 and not ground_offset.is_zero_approx()
	var visual_mask: int = mask & ~1 if projected else mask
	var nearest: Dictionary = {}
	if visual_mask != 0:
		nearest = space.intersect_ray(PhysicsRayQueryParameters2D.create(origin, endpoint, visual_mask, excluded))
	if projected:
		var terrain: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(
			origin + ground_offset, endpoint + ground_offset, 1, excluded))
		if not terrain.is_empty():
			var point: Vector2 = (terrain.position as Vector2) - ground_offset
			if nearest.is_empty() or origin.distance_squared_to(point) < origin.distance_squared_to(nearest.position as Vector2):
				terrain.position = point
				nearest = terrain
	if (mask & 1) == 0 or not tree.has_group(SCENERY_GROUP):
		return nearest
	var visual_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		origin + visual_offset, endpoint + visual_offset, SCENERY_LAYER, exclusions)
	visual_query.hit_from_inside = true
	var cover: Dictionary = space.intersect_ray(visual_query)
	if cover.is_empty():
		return nearest
	var point: Vector2 = (cover.position as Vector2) - visual_offset
	if nearest.is_empty() or origin.distance_squared_to(point) < origin.distance_squared_to(nearest.position as Vector2):
		cover.position = point
		return cover
	return nearest


static func damage_center(enemy: Node2D) -> Vector2:
	if enemy.has_method("get_projectile_hurt_capsule"):
		var capsule: Dictionary = enemy.call("get_projectile_hurt_capsule") as Dictionary
		return enemy.to_global(capsule.get("center", Vector2.ZERO) as Vector2)
	return enemy.global_position


static func sweep(tree: SceneTree, space: PhysicsDirectSpaceState2D, origin: Vector2,
		endpoint: Vector2, mask: int, projectile_radius: float, exclusions: Array[RID] = [],
		passed_enemies: Dictionary[int, bool] = {}, ground_offset: Vector2 = Vector2.ZERO) -> Dictionary:
	var grid: ContactGrid
	var physical_exclusions: Array[RID] = exclusions
	if (mask & 4) != 0:
		if not tree.has_meta(CONTACT_GRID):
			tree.set_meta(CONTACT_GRID, ContactGrid.new())
		grid = tree.get_meta(CONTACT_GRID) as ContactGrid
		grid.refresh(tree)
		physical_exclusions = exclusions.duplicate()
		physical_exclusions.append_array(grid.capsule_rids)
		# A movement body at ground level must not replace a projected damage capsule.
		for candidate: CollisionObject2D in grid.non_capsule_bodies:
			if is_instance_valid(candidate) and (candidate.is_in_group(&"controlled_monsters") or passed_enemies.has(candidate.get_instance_id())):
				physical_exclusions.append(candidate.get_rid())
	var nearest: Dictionary = terrain_ray(tree, space, origin, endpoint, mask, physical_exclusions, Vector2.ZERO, ground_offset)
	var travel: float = origin.distance_to(endpoint)
	var fraction: float = origin.distance_to(nearest.get("position", endpoint) as Vector2) / maxf(travel, 0.001) if not nearest.is_empty() else 1.0001
	var barrier: Dictionary = sound_field_hit(tree, origin, endpoint, projectile_radius)
	if not barrier.is_empty() and float(barrier.fraction) <= fraction:
		fraction = float(barrier.fraction)
		nearest = barrier
	if grid == null:
		return nearest
	for enemy: Node2D in grid.query(origin, endpoint, projectile_radius):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		if passed_enemies.has(enemy.get_instance_id()) or enemy.is_in_group(&"controlled_monsters"):
			continue
		if not enemy.has_method("is_alive") or not bool(enemy.call("is_alive")):
			continue
		var body: CollisionObject2D = enemy as CollisionObject2D
		if body != null and (exclusions.has(body.get_rid()) or (body.collision_layer & mask) == 0):
			continue
		var capsule: Dictionary = enemy.call("get_projectile_hurt_capsule") as Dictionary
		var center: Vector2 = capsule.get("center", Vector2.ZERO) as Vector2
		var radius: float = maxf(float(capsule.get("radius", 0.0)), 0.0)
		var stem: float = maxf(float(capsule.get("height", radius * 2.0)) * 0.5 - radius, 0.0)
		var actor_scale: float = maxf(minf(absf(enemy.global_scale.x), absf(enemy.global_scale.y)), 0.001)
		var hit: Dictionary = _capsule_hit(enemy.to_local(origin), enemy.to_local(endpoint), center,
			radius + projectile_radius / actor_scale, stem)
		if hit.is_empty() or float(hit.get("fraction")) >= fraction:
			continue
		# A generous capsule must not protrude through a wall and take damage through it.
		if (mask & 1) != 0 and not terrain_ray(tree, space, origin, enemy.to_global(center), 1, exclusions, Vector2.ZERO, ground_offset).is_empty():
			continue
		fraction = float(hit.get("fraction"))
		nearest = {
			"collider": enemy, "position": origin.lerp(endpoint, fraction),
			"normal": enemy.global_transform.basis_xform(hit.get("normal") as Vector2).normalized(),
		}
	return nearest


static func sound_field_hit(tree: SceneTree, origin: Vector2, endpoint: Vector2, projectile_radius: float) -> Dictionary:
	var nearest: Dictionary = {}
	if not tree.has_group(&"sound_fields"):
		return nearest
	var fraction: float = 1.0001
	for field: Node2D in tree.get_nodes_in_group(&"sound_fields"):
		var radius: float = float(field.call("sound_field_radius")) + projectile_radius
		var hit: Dictionary = _capsule_hit(origin, endpoint, field.global_position, radius, 0.0)
		if hit.is_empty() or float(hit.fraction) >= fraction:
			continue
		fraction = float(hit.fraction)
		nearest = {
			"sound_block": true, "fraction": fraction, "position": origin.lerp(endpoint, fraction),
			"normal": hit.normal, "collider": field,
		}
	return nearest


static func _capsule_hit(origin: Vector2, endpoint: Vector2, center: Vector2,
		radius: float, stem: float) -> Dictionary:
	var motion: Vector2 = endpoint - origin
	var closest: Vector2 = Vector2(center.x, clampf(origin.y, center.y - stem, center.y + stem))
	var offset: Vector2 = origin - closest
	if offset.length_squared() <= radius * radius:
		return {"fraction": 0.0, "normal": offset.normalized() if not offset.is_zero_approx() else -motion.normalized()}
	var best: Dictionary = {}
	var fraction: float = 1.0001
	var square_length: float = motion.length_squared()
	if square_length < 0.000001:
		return best
	for cap: Vector2 in [center + Vector2(0, -stem), center + Vector2(0, stem)]:
		var relative: Vector2 = origin - cap
		var along: float = relative.dot(motion)
		var discriminant: float = along * along - square_length * (relative.length_squared() - radius * radius)
		if discriminant < 0.0:
			continue
		var entry: float = (-along - sqrt(discriminant)) / square_length
		if entry >= 0.0 and entry <= 1.0 and entry < fraction:
			fraction = entry
			best = {"fraction": entry, "normal": (origin + motion * entry - cap).normalized()}
	if absf(motion.x) > 0.000001:
		for side: float in [-1.0, 1.0]:
			var entry: float = (center.x + side * radius - origin.x) / motion.x
			var contact_y: float = origin.y + motion.y * entry
			if entry >= 0.0 and entry <= 1.0 and entry < fraction and absf(contact_y - center.y) <= stem:
				fraction = entry
				best = {"fraction": entry, "normal": Vector2(side, 0.0)}
	return best


static func capsule_hit(origin: Vector2, endpoint: Vector2, center: Vector2, radius: float, stem: float) -> Dictionary:
	return _capsule_hit(origin, endpoint, center, radius, maxf(stem, 0.0))
