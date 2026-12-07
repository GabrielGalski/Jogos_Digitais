extends "res://scripts/combat/projectiles/flying_eye_orb.gd"

const FIRE_IMPACT: Texture2D = preload("res://assets/enemies/open_world_horde/batilisk/effects/sprFireExplosion.png")
const HALO_CACHE: StringName = &"open_world_projectile_halo"
var glow_color: Color = Color.TRANSPARENT
var sheet: Texture2D
var frames: int
var fire_impact: bool
var art: Sprite2D
var pool_species: StringName
var pool_shooter_id: int
var pooled: bool = false
static var _halo_material: CanvasItemMaterial


func _ready() -> void:
	super()
	remove_from_group(&"flying_eye_orbs")
	material = null
	art = Sprite2D.new()
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.texture = sheet
	art.hframes = frames
	add_child(art)
	if glow_color.a > 0.0:
		_add_halo()
	_update_art()


func _add_halo() -> void:
	var texture: GradientTexture2D = get_tree().get_meta(HALO_CACHE, null) as GradientTexture2D if get_tree().has_meta(HALO_CACHE) else null
	if texture == null:
		var gradient: Gradient = Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		texture = GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = 24
		texture.height = 24
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		get_tree().set_meta(HALO_CACHE, texture)
	var halo: Sprite2D = Sprite2D.new()
	halo.texture = texture
	halo.show_behind_parent = true
	halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	halo.modulate = Color(glow_color, 0.32)
	if _halo_material == null:
		_halo_material = CanvasItemMaterial.new()
		_halo_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	halo.material = _halo_material
	art.add_child(halo)
	art.self_modulate = Color(1.2, 1.2, 1.2)


func reactivate() -> void:
	faction = &"monsters"
	reflected = false
	consumed = false
	_age = 0.0
	_previous_target = target.global_position
	add_to_group(&"enemy_projectiles")
	add_to_group(&"parryable_projectiles")
	_update_art()
	show()
	set_physics_process(true)


func dismiss() -> void:
	if not pooled:
		super()
		return
	if consumed:
		return
	consumed = true
	set_physics_process(false)
	hide()
	remove_from_group(&"enemy_projectiles")
	remove_from_group(&"parryable_projectiles")
	get_parent().call_deferred("recycle_horde_projectile", self)


func _physics_process(delta: float) -> void:
	super(delta)
	if not consumed:
		_update_art()


func _update_art() -> void:
	art.frame = int(_age * 16.0) % frames
	art.position.y = -8.0 - _visual_height
	art.rotation = direction.angle()


func _impact() -> void:
	if fire_impact:
		var burst: Sprite2D = Sprite2D.new()
		burst.texture = FIRE_IMPACT
		burst.hframes = 4
		burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		burst.z_index = z_index
		get_parent().add_child(burst)
		burst.global_position = art.global_position
		var animation: Tween = burst.create_tween()
		animation.tween_method(func(index: int) -> void: burst.frame = index, 0, 3, 0.16)
		animation.tween_callback(burst.queue_free)
	super()


func _draw() -> void:
	pass
