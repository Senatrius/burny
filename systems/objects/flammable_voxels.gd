class_name BurnableVoxels
extends MultiMeshInstance3D

signal ignited
signal voxel_burnt_out(world_position: Vector3, material: BurnMaterial)
signal voxel_detached(world_position: Vector3, heat: float)
signal burnt_out
signal shape_changed
signal island_split_off(indices: PackedInt32Array)

const HEAT_GROUP := &"heat_emitters"
const MAX_HEAT := 1.5
const STRIDE := 20
const COLOR_OFFSET := 12
const CUSTOM_OFFSET := 16
const DIRECTIONS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const DEFAULT_SHADER := preload("res://scripts/shaders/voxel_burn.gdshader")
const SETTINGS := [
	&"palette_profile", &"materials", &"voxel_size", &"tick_rate",
	&"emitted_heat_per_voxel", &"max_emitted_heat", &"emitted_heat_reach",
	&"detach_char", &"detach_chance", &"ash_chance", &"ash_color", &"max_island_size",
	&"material_override",
]

@export var model: VoxelModelData
@export var palette_profile: BurnPaletteProfile = preload("res://scripts/resources/materials/palette.tres")
@export var materials: Array[BurnMaterial] = []

@export var voxel_size: float = 0.05
@export_range(5.0, 60.0) var tick_rate: float = 20.0

@export_group("As a heat source")
@export var emitted_heat_per_voxel: float = 0.05
@export var max_emitted_heat: float = 4.0
@export var emitted_heat_reach: float = 0.8

@export_group("Breaking apart")
@export_range(0.0, 1.0, 0.01) var detach_char: float = 0.5
@export_range(0.0, 5.0, 0.01) var detach_chance: float = 0.4
@export_range(0.0, 1.0, 0.01) var ash_chance: float = 0.25
@export var ash_color: Color = Color(0.36, 0.35, 0.34)
@export var max_island_size: int = 48

var heat_strength := 0.0
var heat_radius := 0.0
var burning_voxel_count := 0

var _count := 0
var _pos := PackedVector3Array()
var _neighbors := PackedInt32Array()
var _alive := PackedByteArray()
var _burning := PackedByteArray()
var _heat := PackedFloat32Array()
var _next_heat := PackedFloat32Array()
var _fuel := PackedFloat32Array()
var _max_fuel := PackedFloat32Array()
var _ignition := PackedFloat32Array()
var _burn_heat := PackedFloat32Array()
var _char := PackedFloat32Array()
var _conductivity := PackedFloat32Array()
var _cooling := PackedFloat32Array()
var _absorption := PackedFloat32Array()
var _buffer := PackedFloat32Array()

var _src_pos := PackedVector3Array()
var _src_radius := PackedFloat32Array()
var _src_strength := PackedFloat32Array()

var _bounds_center := Vector3.ZERO
var _bounds_radius := 0.0
var _burning_center := Vector3.ZERO
var _peak_heat := 0.0
var _accumulator := 0.0
var _has_ignited := false
var _flammable_left := 0
var _alive_count := 0
var _debris: VoxelDebrisPool
var _shape_dirty := false
var _islands_dirty := false
var _island_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _voxel_materials: Array[BurnMaterial] = []


func _ready() -> void:
	add_to_group(HEAT_GROUP)
	_rng.randomize()
	if model != null:
		build()


func build() -> void:
	_count = model.get_voxel_count()
	var size := model.size
	var slot_to_material: Array[BurnMaterial] = []
	slot_to_material.resize(256)
	var color_to_material := {}
	var active_materials: Array[BurnMaterial] = []
	var jitter := _rng.randf_range(0.75, 1.25)

	if palette_profile != null:
		active_materials.append_array(palette_profile.materials)
	active_materials.append_array(materials)

	for mat in active_materials:
		if mat == null:
			continue
		if mat.palette_start >= 0 and mat.palette_end >= mat.palette_start:
			for slot in range(mat.palette_start, mini(mat.palette_end + 1, 256)):
				slot_to_material[slot] = mat
		for color in mat.colors:
			color_to_material[color.to_html()] = mat

	_alive.resize(_count)
	_burning.resize(_count)
	_pos.resize(_count)
	_neighbors.resize(_count * 6)
	_heat.resize(_count)
	_next_heat.resize(_count)
	_fuel.resize(_count)
	_max_fuel.resize(_count)
	_ignition.resize(_count)
	_burn_heat.resize(_count)
	_char.resize(_count)
	_conductivity.resize(_count)
	_cooling.resize(_count)
	_absorption.resize(_count)
	_voxel_materials.resize(_count)

	_heat.fill(0.0)
	_next_heat.fill(0.0)
	_burning.fill(0)
	_char.fill(0.0)
	_flammable_left = 0
	_alive_count = _count
	_has_ignited = false

	var grid := PackedInt32Array()
	grid.resize(size.x * size.y * size.z)
	grid.fill(-1)

	var pivot := Vector3(size.x * 0.5, 0.0, size.z * 0.5)

	for i in _count:
		var voxel_position := model.get_voxel_position(i)
		grid[_cell(voxel_position, size)] = i
		_pos[i] = (Vector3(voxel_position) + Vector3(0.5, 0.5, 0.5) - pivot) * voxel_size
		_alive[i] = 1

		var palette_index := model.get_palette_index(i)
		var mat: BurnMaterial = slot_to_material[palette_index]
		if mat == null:
			mat = color_to_material.get(model.palette[palette_index].to_html())

		if mat != null:
			var is_flammable: bool = mat.can_burn and mat.fuel_seconds > 0.0
			_fuel[i] = mat.fuel_seconds
			_max_fuel[i] = mat.fuel_seconds * jitter
			_ignition[i] = mat.ignition_heat * jitter
			_burn_heat[i] = mat.burn_heat
			_conductivity[i] = mat.conductivity * jitter
			_cooling[i] = mat.cooling
			_absorption[i] = mat.absorption
			_voxel_materials[i] = mat

			if is_flammable:
				_flammable_left += 1
		else:
			_fuel[i] = 0.0
			_max_fuel[i] = 0.0
			_ignition[i] = INF
			_burn_heat[i] = 0.0
			_conductivity[i] = 0.3
			_cooling[i] = 0.3
			_absorption[i] = 0.5

	for i in _count:
		var voxel_position := model.get_voxel_position(i)
		for direction in 6:
			var neighbor_position: Vector3i = voxel_position + DIRECTIONS[direction]
			_neighbors[i * 6 + direction] = (
				grid[_cell(neighbor_position, size)]
				if _inside(neighbor_position, size)
				else -1
			)

	_bounds_center = Vector3(0.0, size.y * 0.5 * voxel_size, 0.0)
	_bounds_radius = Vector3(size).length() * 0.5 * voxel_size
	_build_multimesh()


func add_heat_at(world_position: Vector3, radius: float, amount: float) -> void:
	var local_position := to_local(world_position)
	for i in _count:
		if _alive[i] == 1 and _pos[i].distance_to(local_position) <= radius:
			_heat[i] = minf(_heat[i] + amount, MAX_HEAT)
	_peak_heat = maxf(_peak_heat, amount)


func get_heat_center() -> Vector3:
	return to_global(_burning_center)


func get_voxel_count() -> int:
	return _count


func get_alive_count() -> int:
	return _alive_count


func is_alive(index: int) -> bool:
	return _alive[index] == 1


func get_local_position(index: int) -> Vector3:
	return _pos[index]


func copy_settings_from(other: BurnableVoxels) -> void:
	for property in SETTINGS:
		set(property, other.get(property))


func extract(indices: PackedInt32Array) -> Dictionary:
	var source := model.voxels
	var voxel_bytes := PackedByteArray()
	voxel_bytes.resize(indices.size() * 4)

	var heat := PackedFloat32Array()
	heat.resize(indices.size())
	var fuel := PackedFloat32Array()
	fuel.resize(indices.size())
	var burning := PackedByteArray()
	burning.resize(indices.size())
	var char := PackedFloat32Array()
	char.resize(indices.size())

	for k in indices.size():
		var index := indices[k]
		for byte_index in 4:
			voxel_bytes[k * 4 + byte_index] = source[index * 4 + byte_index]
		heat[k] = _heat[index]
		fuel[k] = _fuel[index]
		burning[k] = _burning[index]
		char[k] = _char[index]
		_remove(index)

	var piece := VoxelModelData.new()
	piece.size = model.size
	piece.palette = model.palette
	piece.palette_emission = model.palette_emission
	piece.voxels = voxel_bytes

	return {
		"model": piece,
		"heat": heat,
		"fuel": fuel,
		"burning": burning,
		"char": char,
	}


func apply_state(
	heat: PackedFloat32Array,
	fuel: PackedFloat32Array,
	burning: PackedByteArray,
	char := PackedFloat32Array()
) -> void:
	for i in mini(_count, heat.size()):
		_heat[i] = heat[i]
		_fuel[i] = fuel[i]
		_burning[i] = burning[i]
		if i < char.size():
			_char[i] = char[i]
		_peak_heat = maxf(_peak_heat, heat[i])
	_upload()


func is_near(world_position: Vector3, margin: float) -> bool:
	return to_local(world_position).distance_to(_bounds_center) <= _bounds_radius + margin


func _process(delta: float) -> void:
	if _count == 0:
		return

	var step := 1.0 / tick_rate
	_accumulator = minf(_accumulator + delta, step * 4.0)
	var changed := false

	while _accumulator >= step:
		_accumulator -= step
		if _simulate(step):
			changed = true

	if changed:
		_upload()


func _simulate(delta: float) -> bool:
	if _debris == null:
		_debris = get_tree().get_first_node_in_group(VoxelDebrisPool.GROUP) as VoxelDebrisPool

	var source_count := _gather_sources()
	if source_count == 0 and _peak_heat < 0.005:
		return false

	var burning_count := 0
	var peak_heat := 0.0
	var burning_min := Vector3(INF, INF, INF)
	var burning_max := -burning_min

	for i in _count:
		if _alive[i] == 0:
			continue

		var heat := _heat[i]
		var conductivity := _conductivity[i]
		var heat_flow := 0.0
		var exposed := false
		var open_direction := -1
		var neighbor_offset := i * 6

		for direction in 6:
			var neighbor := _neighbors[neighbor_offset + direction]
			if neighbor < 0 or _alive[neighbor] == 0:
				exposed = true
				if open_direction == -1 or direction == 3:
					open_direction = direction
			else:
				heat_flow += (_heat[neighbor] - heat) * (conductivity + _conductivity[neighbor]) * 0.5

		heat += heat_flow * delta

		if exposed:
			var position := _pos[i]
			var absorption := _absorption[i]
			for source in source_count:
				var distance := position.distance_to(_src_pos[source])
				if distance < _src_radius[source]:
					var falloff := 1.0 - distance / _src_radius[source]
					heat += _src_strength[source] * falloff * falloff * absorption * delta
			heat -= heat * _cooling[i] * delta

		if _burning[i] == 0 and _fuel[i] > 0.0 and heat >= _ignition[i]:
			_burning[i] = 1
		elif _burning[i] == 1 and heat < _ignition[i] * 0.6:
			_burning[i] = 0

		if _burning[i] == 1:
			heat += _burn_heat[i] * delta
			_fuel[i] -= delta
			burning_count += 1
			burning_min = burning_min.min(_pos[i])
			burning_max = burning_max.max(_pos[i])

			if _fuel[i] <= 0.0:
				_burn_out(i)
				_next_heat[i] = 0.0
				continue

			if exposed and _debris != null and _char_of(i) >= detach_char \
					and _rng.randf() < detach_chance * delta:
				_detach(i, heat, open_direction)
				_next_heat[i] = 0.0
				continue

		heat = clampf(heat, 0.0, MAX_HEAT)
		_next_heat[i] = heat

		if _max_fuel[i] > 0.0 and _ignition[i] < INF:
			var heat_scorch := clampf(
				(heat - _ignition[i] * 0.35) / maxf(_ignition[i] * 0.65, 0.01),
				0.0,
				1.0
			)
			if heat_scorch > _char[i]:
				_char[i] = heat_scorch

		peak_heat = maxf(peak_heat, heat)

	var previous_heat := _heat
	_heat = _next_heat
	_next_heat = previous_heat
	_peak_heat = peak_heat
	burning_voxel_count = burning_count

	if burning_count > 0:
		_burning_center = (burning_min + burning_max) * 0.5
		heat_radius = (burning_max - burning_min).length() * 0.5 + emitted_heat_reach
		heat_strength = minf(burning_count * emitted_heat_per_voxel, max_emitted_heat)
		if not _has_ignited:
			_has_ignited = true
			ignited.emit()
	else:
		heat_strength = 0.0
		heat_radius = 0.0

	if _islands_dirty:
		_island_timer -= delta
		if _island_timer <= 0.0:
			_island_timer = 0.25
			_islands_dirty = false
			_drop_islands()

	if _shape_dirty:
		_shape_dirty = false
		shape_changed.emit()

	return true


func _gather_sources() -> int:
	_src_pos.clear()
	_src_radius.clear()
	_src_strength.clear()
	var inverse_transform := global_transform.affine_inverse()

	for node in get_tree().get_nodes_in_group(HEAT_GROUP):
		if node == self:
			continue

		var strength: float = node.get(&"heat_strength")
		var radius: float = node.get(&"heat_radius")
		if strength <= 0.0 or radius <= 0.0:
			continue

		var position: Vector3 = inverse_transform * (node.call(&"get_heat_center") as Vector3)
		if position.distance_to(_bounds_center) > radius + _bounds_radius:
			continue

		_src_pos.append(position)
		_src_radius.append(radius)
		_src_strength.append(strength)

	return _src_pos.size()

func _burn_out(index: int) -> void:
	if _debris != null and _rng.randf() < ash_chance:
		_debris.spawn(
			to_global(_pos[index]),
			_random_kick(0.15),
			ash_color.srgb_to_linear(),
			0.0,
			0.0
		)

	voxel_burnt_out.emit(to_global(_pos[index]), _voxel_materials[index])
	_remove(index)

func _detach(index: int, heat: float, open_direction: int) -> void:
	var push_direction := Vector3.UP
	if open_direction >= 0:
		push_direction = Vector3(DIRECTIONS[open_direction])

	var velocity := global_transform.basis * (push_direction * 0.4) + _random_kick(0.3)
	var color_offset := index * STRIDE + COLOR_OFFSET
	var color := Color(
		_buffer[color_offset],
		_buffer[color_offset + 1],
		_buffer[color_offset + 2]
	)
	var world_position := to_global(_pos[index])

	_debris.spawn(world_position, velocity, color, heat, _char_of(index))
	voxel_detached.emit(world_position, heat)
	_remove(index)


func _remove(index: int) -> void:
	_alive[index] = 0
	_burning[index] = 0

	var buffer_offset := index * STRIDE
	for component in 12:
		_buffer[buffer_offset + component] = 0.0

	_alive_count -= 1
	_islands_dirty = true
	_shape_dirty = true

	if _max_fuel[index] > 0.0:
		_flammable_left -= 1
		if _flammable_left == 0:
			burnt_out.emit()

func _drop_islands() -> void:
	var can_spawn_debris := _debris != null and max_island_size > 0
	var can_emit_split := not island_split_off.get_connections().is_empty()
	if not can_spawn_debris and not can_emit_split:
		return

	var labels := PackedInt32Array()
	labels.resize(_count)
	labels.fill(-1)
	var island_sizes := PackedInt32Array()
	var stack := PackedInt32Array()

	for start in _count:
		if _alive[start] == 0 or labels[start] != -1:
			continue

		var island_id := island_sizes.size()
		var island_size := 0
		labels[start] = island_id
		stack.append(start)

		while not stack.is_empty():
			var index := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			island_size += 1

			for direction in 6:
				var neighbor := _neighbors[index * 6 + direction]
				if neighbor >= 0 and _alive[neighbor] == 1 and labels[neighbor] == -1:
					labels[neighbor] = island_id
					stack.append(neighbor)

		island_sizes.append(island_size)

	if island_sizes.size() < 2:
		return

	var largest_island := 0
	for island_id in island_sizes.size():
		if island_sizes[island_id] > island_sizes[largest_island]:
			largest_island = island_id

	if can_spawn_debris:
		for i in _count:
			if (
				_alive[i] == 1
				and labels[i] != largest_island
				and island_sizes[labels[i]] <= max_island_size
			):
				_detach(i, _heat[i], 3)

	if can_emit_split:
		for island_id in island_sizes.size():
			if island_id == largest_island or island_sizes[island_id] <= max_island_size:
				continue

			var indices := PackedInt32Array()
			for i in _count:
				if _alive[i] == 1 and labels[i] == island_id:
					indices.append(i)
			island_split_off.emit(indices)

func _char_of(index: int) -> float:
	if _max_fuel[index] <= 0.0:
		return 0.0

	var fuel_char := 1.0 - _fuel[index] / _max_fuel[index]
	return maxf(_char[index], fuel_char)

func _random_kick(strength: float) -> Vector3:
	return Vector3(
		_rng.randf_range(-strength, strength),
		_rng.randf_range(0.0, strength * 1.5),
		_rng.randf_range(-strength, strength)
	)

func _upload() -> void:
	for i in _count:
		if _alive[i] == 0:
			continue

		var buffer_offset := i * STRIDE + CUSTOM_OFFSET
		_buffer[buffer_offset] = _heat[i]
		_buffer[buffer_offset + 1] = _char_of(i)
		_buffer[buffer_offset + 2] = float(_burning[i])

	multimesh.buffer = _buffer


func _build_multimesh() -> void:
	var multimesh_resource := MultiMesh.new()
	multimesh_resource.transform_format = MultiMesh.TRANSFORM_3D
	multimesh_resource.use_colors = true
	multimesh_resource.use_custom_data = true

	var box := BoxMesh.new()
	box.size = Vector3.ONE * voxel_size
	multimesh_resource.mesh = box
	multimesh_resource.instance_count = _count

	_buffer = PackedFloat32Array()
	_buffer.resize(_count * STRIDE)
	_buffer.fill(0.0)
	var has_emission := model.palette_emission.size() == 256

	for i in _count:
		var buffer_offset := i * STRIDE
		var position := _pos[i]
		_buffer[buffer_offset] = 1.0
		_buffer[buffer_offset + 3] = position.x
		_buffer[buffer_offset + 5] = 1.0
		_buffer[buffer_offset + 7] = position.y
		_buffer[buffer_offset + 10] = 1.0
		_buffer[buffer_offset + 11] = position.z

		var palette_index := model.get_palette_index(i)
		var color := model.palette[palette_index].srgb_to_linear()
		var color_offset := buffer_offset + COLOR_OFFSET
		_buffer[color_offset] = color.r
		_buffer[color_offset + 1] = color.g
		_buffer[color_offset + 2] = color.b
		_buffer[color_offset + 3] = 1.0
		_buffer[buffer_offset + CUSTOM_OFFSET + 3] = (
			model.palette_emission[palette_index]
			if has_emission
			else 0.0
		)

	multimesh_resource.buffer = _buffer
	multimesh = multimesh_resource

	if material_override == null:
		var shader_material := ShaderMaterial.new()
		shader_material.shader = DEFAULT_SHADER
		material_override = shader_material

static func _cell(position: Vector3i, size: Vector3i) -> int:
	return position.x + size.x * (position.y + size.y * position.z)

static func _inside(position: Vector3i, size: Vector3i) -> bool:
	return (
		position.x >= 0
		and position.y >= 0
		and position.z >= 0
		and position.x < size.x
		and position.y < size.y
		and position.z < size.z
	)
