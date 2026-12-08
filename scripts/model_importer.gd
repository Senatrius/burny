@tool
class_name VoxelModel extends Node3D

@export var data: VoxelModelData:
	set(value):
		data = value
		_update_mesh()

@export_range(0.001, 10.0, 0.001, "or_greater") var voxel_size: float = 0.1:
	set(value):
		voxel_size = value
		_update_mesh()

@export var pivot_bottom_center: bool = true:
	set(value):
		pivot_bottom_center = value
		_update_mesh()

@export var fit_collision_shape: CollisionShape3D:
	set(value):
		fit_collision_shape = value
		_update_mesh()

var _mesh_instance: MeshInstance3D

func _ready() -> void:
	_mesh_instance = MeshInstance3D.new()
	add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	_update_mesh()

func _update_mesh() -> void:
	if _mesh_instance == null:
		return

	if data == null or data.static_mesh == null:
		_mesh_instance.mesh = null
		return

	_mesh_instance.mesh = data.static_mesh
	_mesh_instance.scale = Vector3.ONE * voxel_size
	_mesh_instance.position = get_local_aabb().position
	_fit_collision()


func get_local_aabb() -> AABB:
	if data == null:
		return AABB()

	var model_size := Vector3(data.size) * voxel_size
	var corner := Vector3.ZERO

	if pivot_bottom_center:
		corner = Vector3(-model_size.x * 0.5, 0.0, -model_size.z * 0.5)

	return AABB(corner, model_size)

func _fit_collision() -> void:
	if fit_collision_shape == null or data == null:
		return

	var aabb := get_local_aabb()
	var box := fit_collision_shape.shape as BoxShape3D

	if box == null or not box.size.is_equal_approx(aabb.size):
		box = BoxShape3D.new()
		box.size = aabb.size
		fit_collision_shape.shape = box

	fit_collision_shape.transform = transform.translated_local(aabb.get_center())
