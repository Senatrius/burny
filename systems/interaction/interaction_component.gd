class_name InteractionComponent
extends Node

signal interacted(controller: InteractionController)
signal picked_up(controller: InteractionController)
signal released(controller: InteractionController, thrown: bool)

enum InteractionType {STATIC, PICKUP}

@export var object_ref: Node3D
@export var interaction_type: InteractionType = InteractionType.STATIC
@export var can_interact: bool = true

@export_group("Carrying")
@export var follow_strength: float = 16.0
@export var max_carry_speed: float = 10.0
@export var turn_strength: float = 10.0
@export var break_distance: float = 1.6
@export_range(0.0, 2.0, 0.05) var weight_lag: float = 0.25
@export var drop_when_ignited: bool = false

@export_group("Throwing")
@export var throw_upward_bias: float = 1.6
@export var throw_spin: float = 2.5

var _holder: InteractionController
var _body: RigidBody3D
var _burnable: BurnableVoxels
var _saved_gravity_scale: float = 1.0
var _relative_basis: Basis = Basis.IDENTITY

static func find_on(node: Node) -> InteractionComponent:
	if node == null:
		return null
	for child in node.get_children():
		if child is InteractionComponent:
			return child
	return null

func _ready() -> void:
	if object_ref == null:
		object_ref = get_parent() as Node3D
	if object_ref != null:
		for child in object_ref.get_children():
			if child is BurnableVoxels:
				_burnable = child as BurnableVoxels
				break
	set_physics_process(false)

func is_held() -> bool:
	return _holder != null

func copy_settings_from(other: InteractionComponent) -> void:
	interaction_type = other.interaction_type
	can_interact = other.can_interact
	follow_strength = other.follow_strength
	max_carry_speed = other.max_carry_speed
	turn_strength = other.turn_strength
	break_distance = other.break_distance
	weight_lag = other.weight_lag
	drop_when_ignited = other.drop_when_ignited
	throw_upward_bias = other.throw_upward_bias
	throw_spin = other.throw_spin

func interact(controller: InteractionController) -> void:
	if not can_interact:
		return

	match interaction_type:
		InteractionType.STATIC:
			interacted.emit(controller)
		InteractionType.PICKUP:
			_start_carry(controller)

func release(throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if _holder == null:
		return

	var holder := _holder
	var was_thrown := throw_velocity != Vector3.ZERO
	_holder = null
	set_physics_process(false)

	if is_instance_valid(_body):
		_body.gravity_scale = _saved_gravity_scale
		_set_ignore_player(holder.player, false)

		if was_thrown:
			# Scale impulse by mass (clamped so huge objects still feel heavy) + add upward lob & spin
			var effective_mass := clampf(_body.mass, 0.5, 14.0)
			var launch := throw_velocity + Vector3.UP * throw_upward_bias
			_body.linear_velocity = Vector3.ZERO
			_body.apply_central_impulse(launch * effective_mass)

			var rand_axis := Vector3(
				randf_range(-1.0, 1.0),
				randf_range(-0.4, 0.4),
				randf_range(-1.0, 1.0)
			)
			_body.apply_torque_impulse(rand_axis * throw_spin * effective_mass * 0.25)

	released.emit(holder, was_thrown)

func _start_carry(controller: InteractionController) -> void:
	_body = object_ref as RigidBody3D
	if _body == null:
		push_warning("%s: PICKUP needs object_ref to be a RigidBody3D." % get_path())
		return

	_holder = controller
	_saved_gravity_scale = _body.gravity_scale
	_body.gravity_scale = 0.0
	_body.sleeping = false
	_relative_basis = controller.get_hold_basis().inverse() * _body.global_basis.orthonormalized()
	_set_ignore_player(controller.player, true)
	set_physics_process(true)
	picked_up.emit(controller)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_body) or not is_instance_valid(_holder):
		release()
		return

	# Auto-drop if the carried log catches fire in your hands
	if drop_when_ignited and is_instance_valid(_burnable) and _burnable.burning_voxel_count > 0:
		release()
		return

	var state := PhysicsServer3D.body_get_direct_state(_body.get_rid())
	var centre := _body.global_position + state.center_of_mass
	var offset := _holder.get_hold_position() - centre

	if offset.length() > break_distance:
		release()
		return

	# Heavier objects lag slightly behind quick turns for tactile weight
	var mass_factor := 1.0 / (1.0 + maxf(_body.mass - 1.0, 0.0) * weight_lag * 0.15)
	var effective_follow := follow_strength * mass_factor
	var effective_turn := turn_strength * mass_factor

	_body.linear_velocity = (offset * effective_follow).limit_length(max_carry_speed)

	var target_basis := _holder.get_hold_basis() * _relative_basis
	var turn := (target_basis * _body.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	if angle > 0.001:
		_body.angular_velocity = turn.get_axis() * angle * effective_turn
	else:
		_body.angular_velocity = Vector3.ZERO

func _set_ignore_player(player: PhysicsBody3D, ignore: bool) -> void:
	if player == null or not is_instance_valid(_body):
		return
	if ignore:
		_body.add_collision_exception_with(player)
		player.add_collision_exception_with(_body)
	else:
		_body.remove_collision_exception_with(player)
		player.remove_collision_exception_with(_body)
