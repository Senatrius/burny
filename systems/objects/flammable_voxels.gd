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
const NO_MATERIAL := 255
const DIRECTIONS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const DEFAULT_SHADER := preload("res://scripts/shaders/voxel_burn.gdshader")
const SETTINGS := [
	&"palette_profile", &"materials", &"slots_per_material", &"voxel_size", &"tick_rate",
	&"emitted_heat_per_voxel", &"max_emitted_heat", &"emitted_heat_reach",
	&"detach_char", &"detach_chance", &"ash_chance", &"ash_color", &"max_island_size",
	&"material_override",
]

@export var model: VoxelModelData
@export var palette_profile: BurnPaletteProfile = preload("res://scripts/resources/materials/palette.tres")
@export var materials: Array[BurnMaterial] = []

@export_range(1, 255) var slots_per_material: int = 8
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
var _material_index := PackedByteArray()
var _heat := PackedFloat32Array()
var _next_heat := PackedFloat32Array()
var _fuel := PackedFloat32Array()
var _max_fuel := PackedFloat32Array()
var _ignition := PackedFloat32Array()
var _burn_heat := PackedFloat32Array()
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
	if palette_profile != null:
		active_materials.append_array(palette_profile.materials)
	active_materials.append_array(materials)

	for mat in active_materials:
		if mat == null:
			continue
		if mat.palette_start >= 0 and mat.palette_end >= mat.palette_start:
			for slot in range(mat.palette_start, mini(mat.palette_end + 1, 256)):
				slot_to_material[slot] = mat
		for c in mat.colors:
			color_to_material[c.to_html()] = mat

	_alive.resize(_count)
	_burning.resize(_count)
	_material_index.resize(_count)
	_pos.resize(_count)
	_neighbors.resize(_count * 6)
	_heat.resize(_count)
	_next_heat.resize(_count)
	_fuel.resize(_count)
	_max_fuel.resize(_count)
	_ignition.resize(_count)
	_burn_heat.resize(_count)
	_conductivity.resize(_count)
	_cooling.resize(_count)
	_absorption.resize(_count)
	_heat.fill(0.0)
	_next_heat.fill(0.0)
	_burning.fill(0)
	_voxel_materials.resize(_count)
	_flammable_left = 0
	_alive_count = _count
	_has_ignited = false

	var grid := PackedInt32Array()
	grid.resize(size.x * size.y * size.z)
	grid.fill(-1)

	var pivot := Vector3(size.x * 0.5, 0.0, size.z * 0.5)

	for i in _count:
		var p := model.get_voxel_position(i)
		grid[_cell(p, size)] = i
		_pos[i] = (Vector3(p) + Vector3(0.5, 0.5, 0.5) - pivot) * voxel_size
		_alive[i] = 1

		var palette_idx := model.get_palette_index(i)
		var mat: BurnMaterial = slot_to_material[palette_idx]


		if mat == null:
			var voxel_color := model.palette[palette_idx]
			mat = color_to_material.get(voxel_color.to_html())

		if mat != null:
			print(mat)
			_material_index[i] = palette_idx
			_fuel[i] = mat.fuel_seconds
			_max_fuel[i] = mat.fuel_seconds
			_ignition[i] = mat.ignition_heat
			_burn_heat[i] = mat.burn_heat
			_conductivity[i] = mat.conductivity
			_cooling[i] = mat.cooling
			_absorption[i] = mat.absorption
			_voxel_materials[i] = mat

			if mat.fuel_seconds > 0.0:
				_flammable_left += 1
		else:
			_material_index[i] = NO_MATERIAL
			_fuel[i] = 0.0
			_max_fuel[i] = 0.0
			_ignition[i] = INF
			_burn_heat[i] = 0.0
			_conductivity[i] = 0.3
			_cooling[i] = 0.3
			_absorption[i] = 0.5

	for i in _count:
		var p := model.get_voxel_position(i)
		for d in 6:
			var q: Vector3i = p + DIRECTIONS[d]
			_neighbors[i * 6 + d] = grid[_cell(q, size)] if _inside(q, size) else -1

	_bounds_center = Vector3(0.0, size.y * 0.5 * voxel_size, 0.0)
	_bounds_radius = Vector3(size).length() * 0.5 * voxel_size
	_build_multimesh()

func add_heat_at(world_position: Vector3, radius: float, amount: float) -> void:
	var p := to_local(world_position)
	for i in _count:
		if _alive[i] == 1 and _pos[i].distance_to(p) <= radius:
			_heat[i] = minf(_heat[i] + amount, MAX_HEAT)
	_peak_heat = maxf(_peak_heat, amount)  # wakes the simulation up


func get_heat_center() -> Vector3:
	return to_global(_burning_center)


func get_voxel_count() -> int:
	return _count


func get_alive_count() -> int:
	return _alive_count


func is_alive(i: int) -> bool:
	return _alive[i] == 1

func get_local_position(i: int) -> Vector3:
	return _pos[i]

func copy_settings_from(other: BurnableVoxels) -> void:
	for prop in SETTINGS:
		set(prop, other.get(prop))

func extract(indices: PackedInt32Array) -> Dictionary:
	var src := model.voxels
	var bytes := PackedByteArray()
	bytes.resize(indices.size() * 4)
	var heat := PackedFloat32Array()
	heat.resize(indices.size())
	var fuel := PackedFloat32Array()
	fuel.resize(indices.size())
	var burning := PackedByteArray()
	burning.resize(indices.size())
	for k in indices.size():
		var i := indices[k]
		for t in 4:
			bytes[k * 4 + t] = src[i * 4 + t]
		heat[k] = _heat[i]
		fuel[k] = _fuel[i]
		burning[k] = _burning[i]
		_remove(i)

	var piece := VoxelModelData.new()
	piece.size = model.size
	piece.palette = model.palette
	piece.palette_emission = model.palette_emission
	piece.voxels = bytes
	return {"model": piece, "heat": heat, "fuel": fuel, "burning": burning}

func apply_state(heat: PackedFloat32Array, fuel: PackedFloat32Array, burning: PackedByteArray) -> void:
	for i in mini(_count, heat.size()):
		_heat[i] = heat[i]
		_fuel[i] = fuel[i]
		_burning[i] = burning[i]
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

func _simulate(dt: float) -> bool:
	if _debris == null:
		_debris = get_tree().get_first_node_in_group(VoxelDebrisPool.GROUP) as VoxelDebrisPool
	var source_count := _gather_sources()

	if source_count == 0 and _peak_heat < 0.005:
		return false

	var burning := 0
	var peak := 0.0
	var bmin := Vector3(INF, INF, INF)
	var bmax := -bmin

	for i in _count:
		if _alive[i] == 0:
			continue

		var h := _heat[i]
		var k := _conductivity[i]
		var flow := 0.0
		var exposed := false
		var open_dir := -1
		var nb := i * 6
		for d in 6:
			var j := _neighbors[nb + d]
			if j < 0 or _alive[j] == 0:
				exposed = true
				if open_dir == -1 or d == 3:
					open_dir = d
			else:
				flow += (_heat[j] - h) * (k + _conductivity[j]) * 0.5
		h += flow * dt

		if exposed:
			var p := _pos[i]
			var absorb := _absorption[i]
			for s in source_count:
				var dist := p.distance_to(_src_pos[s])
				if dist < _src_radius[s]:
					var f := 1.0 - dist / _src_radius[s]
					h += _src_strength[s] * f * f * absorb * dt
			h -= h * _cooling[i] * dt

		if _burning[i] == 0 and _fuel[i] > 0.0 and h >= _ignition[i]:
			_burning[i] = 1
		elif _burning[i] == 1 and h < _ignition[i] * 0.6:
			_burning[i] = 0  # smothered: cooled down too far to keep burning

		if _burning[i] == 1:
			h += _burn_heat[i] * dt
			_fuel[i] -= dt
			burning += 1
			bmin = bmin.min(_pos[i])
			bmax = bmax.max(_pos[i])
			if _fuel[i] <= 0.0:
				_burn_out(i)
				_next_heat[i] = 0.0
				continue
			# Charred surface voxels crack off as glowing chunks.
			if exposed and _debris != null and _char_of(i) >= detach_char \
					and _rng.randf() < detach_chance * dt:
				_detach(i, h, open_dir)
				_next_heat[i] = 0.0
				continue

		h = clampf(h, 0.0, MAX_HEAT)
		_next_heat[i] = h
		peak = maxf(peak, h)

	var swap := _heat
	_heat = _next_heat
	_next_heat = swap
	_peak_heat = peak

	burning_voxel_count = burning
	if burning > 0:
		_burning_center = (bmin + bmax) * 0.5
		heat_radius = (bmax - bmin).length() * 0.5 + emitted_heat_reach
		heat_strength = minf(burning * emitted_heat_per_voxel, max_emitted_heat)
		if not _has_ignited:
			_has_ignited = true
			ignited.emit()
	else:
		heat_strength = 0.0
		heat_radius = 0.0

	if _islands_dirty:
		_island_timer -= dt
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
	var to_local_xform := global_transform.affine_inverse()
	for node in get_tree().get_nodes_in_group(HEAT_GROUP):
		if node == self:
			continue

		var strength: float = node.get(&"heat_strength")
		var radius: float = node.get(&"heat_radius")
		if strength <= 0.0 or radius <= 0.0:
			continue
		var p: Vector3 = to_local_xform * (node.call(&"get_heat_center") as Vector3)
		if p.distance_to(_bounds_center) > radius + _bounds_radius:
			continue
		_src_pos.append(p)
		_src_radius.append(radius)
		_src_strength.append(strength)
	return _src_pos.size()


func _burn_out(i: int) -> void:
	if _debris != null and _rng.randf() < ash_chance:
		_debris.spawn(to_global(_pos[i]), _random_kick(0.15), ash_color.srgb_to_linear(), 0.0, 0.0)

	voxel_burnt_out.emit(to_global(_pos[i]), _voxel_materials[i])
	_remove(i)


func _detach(i: int, heat: float, open_dir: int) -> void:
	var push := Vector3.UP
	if open_dir >= 0:
		var d: Vector3i = DIRECTIONS[open_dir]
		push = Vector3(d)
	var velocity := global_transform.basis * (push * 0.4) + _random_kick(0.3)
	var c := i * STRIDE + COLOR_OFFSET
	var color := Color(_buffer[c], _buffer[c + 1], _buffer[c + 2])
	var world_position := to_global(_pos[i])
	_debris.spawn(world_position, velocity, color, heat, _char_of(i))
	voxel_detached.emit(world_position, heat)
	_remove(i)


func _remove(i: int) -> void:
	_alive[i] = 0
	_burning[i] = 0
	var b := i * STRIDE
	for t in 12:
		_buffer[b + t] = 0.0
	_alive_count -= 1
	_islands_dirty = true
	_shape_dirty = true
	if _max_fuel[i] > 0.0:
		_flammable_left -= 1
		if _flammable_left == 0:
			burnt_out.emit()

func _drop_islands() -> void:
	var can_debris := _debris != null and max_island_size > 0
	var can_split := not island_split_off.get_connections().is_empty()
	if not can_debris and not can_split:
		return

	var label := PackedInt32Array()
	label.resize(_count)
	label.fill(-1)
	var sizes := PackedInt32Array()
	var stack := PackedInt32Array()
	for start in _count:
		if _alive[start] == 0 or label[start] != -1:
			continue
		var id := sizes.size()
		var members := 0
		label[start] = id
		stack.append(start)
		while not stack.is_empty():
			var i := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			members += 1
			for d in 6:
				var j := _neighbors[i * 6 + d]
				if j >= 0 and _alive[j] == 1 and label[j] == -1:
					label[j] = id
					stack.append(j)
		sizes.append(members)

	if sizes.size() < 2:
		return
	var biggest := 0
	for c in sizes.size():
		if sizes[c] > sizes[biggest]:
			biggest = c
	if can_debris:
		for i in _count:
			if _alive[i] == 1 and label[i] != biggest and sizes[label[i]] <= max_island_size:
				_detach(i, _heat[i], 3)
	if can_split:
		for l in sizes.size():
			if l == biggest or sizes[l] <= max_island_size:
				continue
			var indices := PackedInt32Array()
			for i in _count:
				if _alive[i] == 1 and label[i] == l:
					indices.append(i)
			island_split_off.emit(indices)


func _char_of(i: int) -> float:
	return 1.0 - _fuel[i] / _max_fuel[i] if _max_fuel[i] > 0.0 else 0.0


func _random_kick(strength: float) -> Vector3:
	return Vector3(
		_rng.randf_range(-strength, strength),
		_rng.randf_range(0.0, strength * 1.5),
		_rng.randf_range(-strength, strength))


func _upload() -> void:
	for i in _count:
		if _alive[i] == 0:
			continue
		var b := i * STRIDE + CUSTOM_OFFSET
		_buffer[b] = _heat[i]
		_buffer[b + 1] = _char_of(i)
		_buffer[b + 2] = float(_burning[i])
	multimesh.buffer = _buffer


func _build_multimesh() -> void:
	var mm := MultiMesh.new()
	# These must be set before instance_count.
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE * voxel_size
	mm.mesh = box
	mm.instance_count = _count

	_buffer = PackedFloat32Array()
	_buffer.resize(_count * STRIDE)
	_buffer.fill(0.0)
	var has_emission := model.palette_emission.size() == 256
	for i in _count:
		var b := i * STRIDE
		var p := _pos[i]
		_buffer[b + 0] = 1.0
		_buffer[b + 3] = p.x
		_buffer[b + 5] = 1.0
		_buffer[b + 7] = p.y
		_buffer[b + 10] = 1.0
		_buffer[b + 11] = p.z
		var slot := model.get_palette_index(i)
		var c := model.palette[slot].srgb_to_linear()
		_buffer[b + COLOR_OFFSET] = c.r
		_buffer[b + COLOR_OFFSET + 1] = c.g
		_buffer[b + COLOR_OFFSET + 2] = c.b
		_buffer[b + COLOR_OFFSET + 3] = 1.0
		_buffer[b + CUSTOM_OFFSET + 3] = model.palette_emission[slot] if has_emission else 0.0
	mm.buffer = _buffer
	multimesh = mm

	if material_override == null:
		var mat := ShaderMaterial.new()
		mat.shader = DEFAULT_SHADER
		material_override = mat

static func _cell(p: Vector3i, size: Vector3i) -> int:
	return p.x + size.x * (p.y + size.y * p.z)

static func _inside(p: Vector3i, size: Vector3i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.z >= 0 and p.x < size.x and p.y < size.y and p.z < size.z
