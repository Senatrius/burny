class_name InteractionController
extends Node

@export var throw_speed: float = 7.5

@export_group("Hold Distance")
@export var default_hold_distance: float = 1.35
@export var min_hold_distance: float = 0.85
@export var max_hold_distance: float = 2.1
@export var scroll_step: float = 0.15
@export var hold_lerp_speed: float = 14.0

@onready var player: PhysicsBody3D = get_parent() as PhysicsBody3D
@onready var camera: Camera3D = $"../Head/Eyes/Camera3D"
@onready var ray_cast: RayCast3D = $"../Head/Eyes/Camera3D/RayCast3D"
@onready var hold_spot: Marker3D = $"../Head/Eyes/Camera3D/HoldSpot"

var held: InteractionComponent
var _target_hold_distance: float

func _ready() -> void:
	ray_cast.add_exception(player)
	_target_hold_distance = default_hold_distance
	hold_spot.position.z = -_target_hold_distance

func _physics_process(delta: float) -> void:
	hold_spot.position.z = lerpf(hold_spot.position.z, -_target_hold_distance, delta * hold_lerp_speed)

func _unhandled_input(event: InputEvent) -> void:
	if is_holding() and event is InputEventMouseButton and event.pressed:
		var scroll := 0.0

		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = scroll_step
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = -scroll_step

		if scroll != 0.0:
			_set_hold_distance(_target_hold_distance + scroll)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("primary"):
		var target := InteractionComponent.find_on(ray_cast.get_collider() as Node)

		if target != null:
			target.pick_up(self)
			held = target
			_set_hold_distance(camera.global_position.distance_to(target.body.global_position))
			get_viewport().set_input_as_handled()
	elif event.is_action_released("primary"):
		_release()
	elif event.is_action_pressed("secondary") and is_holding():
		_release(-camera.global_basis.z * throw_speed)
		get_viewport().set_input_as_handled()

func is_holding() -> bool:
	return is_instance_valid(held) and held.is_held()

func get_hold_position() -> Vector3:
	return hold_spot.global_position

func get_hold_basis() -> Basis:
	return player.global_basis.orthonormalized()

func _set_hold_distance(distance: float) -> void:
	_target_hold_distance = clampf(distance, min_hold_distance, max_hold_distance)

func _release(throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if is_holding():
		held.release(throw_velocity)

	held = null
