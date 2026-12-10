class_name VoxelDebrisPool
extends MultiMeshInstance3D

const GROUP := &"voxel_debris"
const STRIDE := BurnableVoxels.STRIDE
const COLOR_OFFSET := BurnableVoxels.COLOR_OFFSET
const CUSTOM_OFFSET := BurnableVoxels.CUSTOM_OFFSET

enum State {FALLING, RESTING, COLLECTING}

@export var capacity: int = 512
@export var voxel_size: float = 0.05
@export var gravity: float = 9.8
@export var drag: float = 0.8
@export_range(0.0, 1.0, 0.01) var bounce: float = 0.3
@export_range(0.0, 1.0, 0.01) var ground_friction: float = 0.5
@export var rest_time: float = 2.0
@export var shrink_time: float = 0.6
@export var cooling: float = 0.5
@export_flags_3d_physics var collision_mask: int = 1
@export var fallback_floor: float = 0.0

@export_group("Spreading fire")
@export var landing_min_heat: float = 0.4
@export var landing_heat_radius: float = 0.1
@export var landing_heat_scale: float = 0.6

@export_group("Collecting embers")
@export var collector: Node3D
@export var collect_height: float = 1.0
@export var pop_speed: float = 2.5
@export var collect_speed: float = 9.0
@export var collect_acceleration: float = 18.0
@export var collect_distance: float = 0.4

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _axis := PackedVector3Array()
var _angle := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _floor := PackedFloat32Array()
var _heat := PackedFloat32Array()
var _char := PackedFloat32Array()
var _rest := PackedFloat32Array()
var _state := PackedByteArray()
var _active := PackedByteArray()
var _buffer := PackedFloat32Array()
var _next := 0
var _active_count := 0
var _pending_floors := 0
var _rng := RandomNumberGenerator.new()

func _enter_tree() -> void:
	add_to_group(GROUP)

func _ready() -> void:
	_rng.randomize()
	_pos.resize(capacity)
	_vel.resize(capacity)
	_axis.resize(capacity)
	_angle.resize(capacity)
	_spin.resize(capacity)
	_floor.resize(capacity)
	_heat.resize(capacity)
	_char.resize(capacity)
	_rest.resize(capacity)
	_state.resize(capacity)
	_active.resize(capacity)
	_active.fill(0)

	multimesh = BurnableVoxels.create_multimesh(capacity, voxel_size)
	_buffer.resize(capacity * STRIDE)
	_buffer.fill(0.0)
	multimesh.buffer = _buffer
	custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(200, 200, 200))

	if material_override == null:
		material_override = BurnableVoxels.BURN_MATERIAL

func spawn(world_position: Vector3, velocity: Vector3, color: Color, heat: float, charred: float) -> void:
	var i := _next
	_next = (_next + 1) % capacity
	if _active[i] == 0:
		_active_count += 1
	_active[i] = 1
	_pos[i] = world_position
	_vel[i] = velocity
	_axis[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
	if _axis[i] == Vector3.ZERO:
		_axis[i] = Vector3.UP
	_angle[i] = _rng.randf_range(0.0, TAU)
	_spin[i] = _rng.randf_range(-10.0, 10.0)
	_floor[i] = NAN
	_pending_floors += 1
	_heat[i] = heat
	_char[i] = charred
	_rest[i] = 0.0
	_state[i] = State.FALLING
	var b := i * STRIDE + COLOR_OFFSET
	_buffer[b] = color.r
	_buffer[b + 1] = color.g
	_buffer[b + 2] = color.b
	_buffer[b + 3] = 1.0

func get_active_count() -> int:
	return _active_count

func _physics_process(_delta: float) -> void:
	if _pending_floors == 0:
		return
	var space := get_world_3d().direct_space_state
	for i in capacity:
		if _active[i] == 0 or not is_nan(_floor[i]):
			continue
		var from := _pos[i]
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 50.0, collision_mask)
		var hit := space.intersect_ray(query)
		_floor[i] = (hit["position"] as Vector3).y if not hit.is_empty() else fallback_floor
	_pending_floors = 0

func _process(delta: float) -> void:
	if _active_count == 0:
		return

	var collect_point := collector.global_position + Vector3.UP * collect_height

	for i in capacity:
		if _active[i] == 0:
			continue

		var piece_scale := 1.0

		match _state[i]:
			State.FALLING:
				_fall(i, delta)
			State.RESTING:
				_rest[i] += delta
				piece_scale = 1.0 - maxf(_rest[i] - rest_time, 0.0) / shrink_time
				if piece_scale <= 0.0:
					_deactivate(i)
					continue
			State.COLLECTING:
				var to_collector := collect_point - _pos[i]
				if to_collector.length() < collect_distance:
					_deactivate(i)
					continue
				_vel[i] = _vel[i].move_toward(to_collector.normalized() * collect_speed, collect_acceleration * delta)
				_pos[i] += _vel[i] * delta
				_angle[i] += _spin[i] * delta

		if _state[i] != State.COLLECTING:
			_heat[i] -= _heat[i] * cooling * delta

		_write(i, _pos[i], piece_scale)

	multimesh.buffer = _buffer

func _fall(i: int, delta: float) -> void:
	var half := voxel_size * 0.5
	var p := _pos[i]
	var v := _vel[i]

	v.y -= gravity * delta
	v *= maxf(0.0, 1.0 - drag * delta)
	p += v * delta
	_angle[i] += _spin[i] * delta

	if not is_nan(_floor[i]) and p.y - half <= _floor[i]:
		p.y = _floor[i] + half
		if v.y < -1.0:
			v.y = -v.y * bounce
			v.x *= ground_friction
			v.z *= ground_friction
			_spin[i] *= 0.5
		else:
			_pos[i] = p
			_vel[i] = Vector3.ZERO
			_land(i, p)
			return

	_pos[i] = p
	_vel[i] = v

func _land(i: int, p: Vector3) -> void:
	if _heat[i] < landing_min_heat:
		_state[i] = State.RESTING
		return

	for node in get_tree().get_nodes_in_group(BurnableVoxels.HEAT_GROUP):
		var target := node as BurnableVoxels
		if target != null and target.is_near(p, landing_heat_radius):
			target.add_heat_at(p, landing_heat_radius, _heat[i] * landing_heat_scale)

	_state[i] = State.COLLECTING
	_vel[i] = Vector3.UP * pop_speed


func _write(i: int, p: Vector3, piece_scale: float) -> void:
	var rot := Basis(_axis[i], _angle[i]).scaled(Vector3.ONE * piece_scale)
	var b := i * STRIDE

	_buffer[b + 0] = rot.x.x
	_buffer[b + 1] = rot.y.x
	_buffer[b + 2] = rot.z.x
	_buffer[b + 3] = p.x
	_buffer[b + 4] = rot.x.y
	_buffer[b + 5] = rot.y.y
	_buffer[b + 6] = rot.z.y
	_buffer[b + 7] = p.y
	_buffer[b + 8] = rot.x.z
	_buffer[b + 9] = rot.y.z
	_buffer[b + 10] = rot.z.z
	_buffer[b + 11] = p.z
	var c := b + CUSTOM_OFFSET
	_buffer[c] = _heat[i]
	_buffer[c + 1] = _char[i]
	_buffer[c + 2] = 1.0 if _heat[i] > 0.5 else 0.0
	_buffer[c + 3] = 0.0

func _deactivate(i: int) -> void:
	_active[i] = 0
	_active_count -= 1
	var b := i * STRIDE
	for t in 12:
		_buffer[b + t] = 0.0
