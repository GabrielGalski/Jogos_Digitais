extends Resource
## Shared horde balance. Ghost health and contact damage use three-point units.

@export_range(1, 100, 1) var health_units: int = 1
@export var stage_speeds: PackedFloat32Array = PackedFloat32Array([48.0, 60.0, 72.0, 84.0])
@export var stage_damage_units: PackedInt32Array = PackedInt32Array([1, 2, 3, 4])
@export var stage_sway: PackedFloat32Array = PackedFloat32Array([0.0, 0.22, 0.38, 0.55])
@export var open_world_kill_limit: int = 90
@export var open_world_minimum_duration: float = 15.0
@export var open_world_time_limit: float = 60.0
@export var open_world_maximum_alive: int = 48
@export var open_world_maximum_projectiles: int = 96
@export var open_world_projectiles_per_enemy: int = 3
@export var open_world_initial_pack: int = 12
@export var open_world_spawn_interval: float = 0.6
@export var open_world_reinforcements: int = 2
enum MinibossKind { BONE_BELL, CENTIPEDE, RANDOM }
@export var miniboss_kind: MinibossKind = MinibossKind.RANDOM
@export_range(0.0, 1.0, 0.01) var miniboss_spawn_chance: float = 0.20
@export_range(0.0, 12.0, 0.1) var miniboss_entry_delay: float = 2.8

@export_range(4, 100, 1) var maximum_alive: int = 16
@export_range(1, 30, 1) var initial_pack: int = 8
@export_range(0.1, 3.0, 0.05) var spawn_interval: float = 0.4 / 0.75
@export_range(16, 128, 1) var spawn_margin: float = 32.0
@export_range(0.1, 1.0, 0.05) var contact_slow_factor: float = 0.55
@export_range(0.05, 3.0, 0.05) var contact_slow_duration: float = 0.45
@export_range(0.0, 3.0, 0.05) var post_slow_invulnerability: float = 0.6


func health() -> float:
	return float(health_units * 3)


func speed(stage: int) -> float:
	return stage_speeds[clampi(stage, 0, stage_speeds.size() - 1)]


func damage(stage: int) -> int:
	return stage_damage_units[clampi(stage, 0, stage_damage_units.size() - 1)] * 3


func sway(stage: int) -> float:
	return stage_sway[clampi(stage, 0, stage_sway.size() - 1)]
