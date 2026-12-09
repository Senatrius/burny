class_name HeatSource
extends Node3D

@export_group("Heat")
@export var baseline_heat: float = 10.0
@export var max_heat: float = 100.0
@export var heat_per_burning_voxel: float = 0.003
@export var heat_half_life: float = 90.0

@export_group("Heating Objects")
@export var base_heat_radius: float = 1.4
@export var radius_per_heat: float = 0.01
@export var base_heat_strength: float = 0.6
@export var strength_per_heat: float = 0.004

@export_group("Light")
@export var linked_light: FireFlicker
@export var base_light_energy: float = 0.7
@export var light_energy_per_heat: float = 0.03
@export var base_light_range: float = 3.0
@export var light_range_per_heat: float = 0.06

var heat: float
var heat_radius: float
var heat_strength: float

var _bodies_in_fire: Array[BurnableBody] = []

@onready var area: Area3D = $Area3D

func _ready() -> void:
	add_to_group(BurnableVoxels.HEAT_GROUP)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	heat = baseline_heat
	_apply_heat()

func get_heat_center() -> Vector3:
	return global_position

func _process(delta: float) -> void:
	var burning_voxels := 0

	for body in _bodies_in_fire:
		if is_instance_valid(body):
			burning_voxels += body.voxels.burning_voxel_count

	var excess := (heat - baseline_heat) * pow(0.5, delta / heat_half_life)
	heat = minf(baseline_heat + excess + burning_voxels * heat_per_burning_voxel * delta, max_heat)
	_apply_heat()

func _apply_heat() -> void:
	heat_radius = base_heat_radius + heat * radius_per_heat
	heat_strength = base_heat_strength + heat * strength_per_heat

	if linked_light != null:
		linked_light.base_energy = base_light_energy + heat * light_energy_per_heat
		linked_light.omni_range = base_light_range + heat * light_range_per_heat

func _on_body_entered(body: Node3D) -> void:
	if body is BurnableBody:
		_bodies_in_fire.append(body)

func _on_body_exited(body: Node3D) -> void:
	if body is BurnableBody:
		_bodies_in_fire.erase(body)
