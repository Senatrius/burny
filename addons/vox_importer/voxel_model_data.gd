@tool
class_name VoxelModelData extends Resource
@warning_ignore_start("integer_division")

@export var size: Vector3i = Vector3i.ZERO
@export var voxels: PackedByteArray = PackedByteArray()
@export var palette: PackedColorArray = PackedColorArray()
@export var palette_emission: PackedFloat32Array = PackedFloat32Array()
@export var static_mesh: ArrayMesh

func get_voxel_count() -> int:
	return voxels.size() / 4

func get_voxel_position(i: int) -> Vector3i:
	var b := i * 4
	return Vector3i(voxels[b], voxels[b + 1], voxels[b + 2])

func get_palette_index(i: int) -> int:
	return voxels[i * 4 + 3]

static func make_box(box_size: Vector3i, palette_indices: PackedInt32Array, colors: Dictionary, seed_value: int = 1) -> VoxelModelData:
	var data := VoxelModelData.new()

	data.size = box_size
	data.palette = PackedColorArray()
	data.palette.resize(256)
	data.palette.fill(Color(0.5, 0.5, 0.5))
	data.palette_emission = PackedFloat32Array()
	data.palette_emission.resize(256)

	for key in colors:
		data.palette[int(key)] = colors[key]

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var bytes := PackedByteArray()
	bytes.resize(box_size.x * box_size.y * box_size.z * 4)

	var b := 0

	for x in box_size.x:
		for y in box_size.y:
			for z in box_size.z:
				bytes[b] = x
				bytes[b + 1] = y
				bytes[b + 2] = z
				bytes[b + 3] = palette_indices[rng.randi_range(0, palette_indices.size() - 1)]
				b += 4

	data.voxels = bytes

	return data
