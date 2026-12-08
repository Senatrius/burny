class_name HeatSource extends Node3D

@export_range(0.0, 10.0, 0.01) var heat_radius: float = 0.6
@export_range(0.0, 10.0, 0.01) var heat_strength: float = 1.2

func _ready() -> void:
	add_to_group(BurnableVoxels.HEAT_GROUP)

func get_heat_center() -> Vector3:
	return global_position
