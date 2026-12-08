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
@export var follow_strength: float = 15.0
@export var max_carry_speed: float = 10.0
@export var turn_strength: float = 10.0
@export var break_distance: float = 1.5

var _holder: InteractionController
var _body: RigidBody3D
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
	set_physics_process(false)

func is_held() -> bool:
	return _holder != null

func interact(controller: InteractionController) -> void:
	if not can_interact:
		return

	match interaction_type:
		InteractionType.STATIC:
			interacted.emit(controller)
		InteractionType.PICKUP:
			_start_carry(controller)

func release(impulse: Vector3 = Vector3.ZERO) -> void:
	if _holder == null:
		return

	var holder := _holder
	_holder = null
	set_physics_process(false)

	if is_instance_valid(_body):
		_body.gravity_scale = _saved_gravity_scale
		_set_ignore_player(holder.player, false)
		if impulse != Vector3.ZERO:
			_body.apply_central_impulse(impulse)

	released.emit(holder, impulse != Vector3.ZERO)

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

	var state := PhysicsServer3D.body_get_direct_state(_body.get_rid())
	var centre := _body.global_position + state.center_of_mass
	var offset := _holder.get_hold_position() - centre

	if offset.length() > break_distance:
		release()
		return

	_body.linear_velocity = (offset * follow_strength).limit_length(max_carry_speed)

	var target_basis := _holder.get_hold_basis() * _relative_basis
	var turn := (target_basis * _body.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn  # take the short way round
	var angle := turn.get_angle()
	if angle > 0.001:
		_body.angular_velocity = turn.get_axis() * angle * turn_strength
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
