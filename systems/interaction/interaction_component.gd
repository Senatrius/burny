class_name InteractionComponent
extends Node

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

var body: RigidBody3D
var _holder: InteractionController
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
	body = get_parent() as RigidBody3D
	set_physics_process(false)

func is_held() -> bool:
	return _holder != null

func pick_up(controller: InteractionController) -> void:
	_holder = controller
	_saved_gravity_scale = body.gravity_scale
	body.gravity_scale = 0.0
	body.sleeping = false
	_relative_basis = controller.get_hold_basis().inverse() * body.global_basis.orthonormalized()
	_set_ignore_player(controller.player, true)
	set_physics_process(true)

func release(throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if _holder == null:
		return

	body.gravity_scale = _saved_gravity_scale
	_set_ignore_player(_holder.player, false)
	_holder = null
	set_physics_process(false)

	if throw_velocity == Vector3.ZERO:
		return

	var effective_mass := clampf(body.mass, 0.5, 14.0)
	var spin_axis := Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.4), randf_range(-1.0, 1.0))

	body.linear_velocity = Vector3.ZERO
	body.apply_central_impulse((throw_velocity + Vector3.UP * throw_upward_bias) * effective_mass)
	body.apply_torque_impulse(spin_axis * throw_spin * effective_mass * 0.25)

func _physics_process(_delta: float) -> void:
	if drop_when_ignited and body is BurnableBody and (body as BurnableBody).voxels.burning_voxel_count > 0:
		release()
		return

	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	var offset := _holder.get_hold_position() - (body.global_position + state.center_of_mass)

	if offset.length() > break_distance:
		release()
		return

	var mass_factor := 1.0 / (1.0 + maxf(body.mass - 1.0, 0.0) * weight_lag * 0.15)
	var target_basis := _holder.get_hold_basis() * _relative_basis
	var turn := (target_basis * body.global_basis.orthonormalized().inverse()).get_rotation_quaternion()

	body.linear_velocity = (offset * follow_strength * mass_factor).limit_length(max_carry_speed)

	if turn.w < 0.0:
		turn = -turn

	var angle := turn.get_angle()
	body.angular_velocity = turn.get_axis() * angle * turn_strength * mass_factor if angle > 0.001 else Vector3.ZERO

func _set_ignore_player(player: PhysicsBody3D, ignore: bool) -> void:
	if ignore:
		body.add_collision_exception_with(player)
		player.add_collision_exception_with(body)
	else:
		body.remove_collision_exception_with(player)
		player.remove_collision_exception_with(body)
