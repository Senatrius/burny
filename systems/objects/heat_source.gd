class_name HeatSource
extends Node3D

@export_group("Base Heat")
@export var base_heat_radius: float = 1.5
@export var base_heat_strength: float = 1.0

@export_group("Dynamic Heat")
@export var max_extra_radius: float = 5.0
@export var max_extra_strength: float = 2.0
@export var reaction_speed: float = 2.0

@export_group("Visual Feedback")
@export var linked_light: OmniLight3D
@export var max_light_energy: float = 4.0

var heat_radius: float = 1.5
var heat_strength: float = 1.0

@onready var area: Area3D = get_node_or_null("Area3D")
var _bodies_in_fire: Array[BurnableBody] = []

func _ready() -> void:
	add_to_group(BurnableVoxels.HEAT_GROUP)
	if area:
		area.body_entered.connect(_on_body_entered)
		area.body_exited.connect(_on_body_exited)

func get_heat_center() -> Vector3:
	return global_position

func _on_body_entered(body: Node3D) -> void:
	if body is BurnableBody:
		_bodies_in_fire.append(body)

func _on_body_exited(body: Node3D) -> void:
	if body is BurnableBody:
		_bodies_in_fire.erase(body)

func _process(delta: float) -> void:
	var total_burning_voxels := 0
	for body in _bodies_in_fire:
		if is_instance_valid(body) and is_instance_valid(body.voxels):
			total_burning_voxels += body.voxels.burning_voxel_count

	var target_intensity := clampf(float(total_burning_voxels) / 200.0, 0.0, 1.0)

	var target_radius := base_heat_radius + (target_intensity * max_extra_radius)
	heat_radius = lerpf(heat_radius, target_radius, delta * reaction_speed)

	var target_strength := base_heat_strength + (target_intensity * max_extra_strength)
	heat_strength = lerpf(heat_strength, target_strength, delta * reaction_speed)

	if linked_light:
		var target_light := (0.5 + target_intensity) * max_light_energy
		linked_light.light_energy = lerpf(linked_light.light_energy, target_light, delta * reaction_speed)
		linked_light.omni_range = lerpf(linked_light.omni_range, target_radius + 2.0, delta * reaction_speed)
