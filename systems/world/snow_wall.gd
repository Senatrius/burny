class_name SnowWall
extends Node3D

const WALL_SEGMENTS := 48

@export var heat_source: HeatSource
@export var base_radius: float = 1.5
@export var radius_per_heat: float = 0.15
@export var melt_speed: float = 0.3

@export_group("Snow")
@export var cell_size: float = 0.5
@export var field_radius: float = 30.0
@export var max_snow_height: float = 15.0

@export_group("Wall")
@export var wall_offset: float = 0.3
@export var wall_thickness: float = 1.0
@export var wall_height: float = 15.0

var melt_radius: float

var _segment_shape := BoxShape3D.new()
var _segments: Array[CollisionShape3D] = []

@onready var _snow: MultiMeshInstance3D = $Snow
@onready var _wall: StaticBody3D = $Wall
@onready var _steam: GPUParticles3D = $Steam
@onready var _steam_emission := _steam.process_material as ParticleProcessMaterial

func _ready() -> void:
	melt_radius = _target_radius()
	_build_snow()
	_build_wall()
	_apply_radius()

func _process(delta: float) -> void:
	var target := _target_radius()
	var melting := target > melt_radius

	_steam.emitting = melting

	if melting:
		melt_radius = move_toward(melt_radius, target, melt_speed * delta)
		_apply_radius()

func _target_radius() -> float:
	return base_radius + heat_source.heat * radius_per_heat

func _build_snow() -> void:
	var cells := PackedVector3Array()
	var extent := ceili(field_radius / cell_size)
	var box := BoxMesh.new()

	for x in range(-extent, extent + 1):
		for z in range(-extent, extent + 1):
			var cell := Vector3(x, 0.0, z) * cell_size
			var distance := Vector2(cell.x, cell.z).length()

			if distance <= field_radius and distance >= melt_radius - cell_size:
				cells.append(cell)

	box.size = Vector3(cell_size, 1.0, cell_size)
	_snow.multimesh = MultiMesh.new()
	_snow.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_snow.multimesh.use_custom_data = true
	_snow.multimesh.mesh = box
	_snow.multimesh.instance_count = cells.size()

	for i in cells.size():
		_snow.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, cells[i]))
		_snow.multimesh.set_instance_custom_data(i, Color(cells[i].x, cells[i].z, 0.0, 0.0))

	_snow.custom_aabb = AABB(Vector3(-field_radius, -1.0, -field_radius), Vector3(field_radius * 2.0, max_snow_height + 1.0, field_radius * 2.0))

func _build_wall() -> void:
	for i in WALL_SEGMENTS:
		var segment := CollisionShape3D.new()

		segment.shape = _segment_shape
		segment.rotation.y = TAU * i / WALL_SEGMENTS
		_wall.add_child(segment)
		_segments.append(segment)

func _apply_radius() -> void:
	var center_radius := melt_radius + wall_offset + wall_thickness * 0.5
	var outer_radius := center_radius + wall_thickness * 0.5

	_segment_shape.size = Vector3(2.0 * outer_radius * tan(PI / WALL_SEGMENTS), wall_height, wall_thickness)

	for segment in _segments:
		segment.position = segment.basis.z * center_radius + Vector3.UP * wall_height * 0.5

	(_snow.material_override as ShaderMaterial).set_shader_parameter(&"melt_radius", melt_radius)
	_steam_emission.emission_ring_radius = melt_radius + cell_size
	_steam_emission.emission_ring_inner_radius = melt_radius
