class_name InteractionController
extends Node

signal focus_changed(component: InteractionComponent)
signal item_picked_up(component: InteractionComponent)
signal item_released(component: InteractionComponent, thrown: bool)

@export var hold_to_carry: bool = false
## Throw speed in m/s (mass scaling is handled inside InteractionComponent)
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

var focused: InteractionComponent
var held: InteractionComponent
var _target_hold_distance: float = 1.35

func _ready() -> void:
	if player != null:
		ray_cast.add_exception(player)
	_target_hold_distance = default_hold_distance
	if hold_spot != null:
		hold_spot.position.z = -_target_hold_distance

func _physics_process(delta: float) -> void:
	if held != null and (not is_instance_valid(held) or not held.is_held()):
		var old := held
		held = null
		item_released.emit(old, false)

	if hold_spot != null:
		hold_spot.position.z = lerpf(hold_spot.position.z, -_target_hold_distance, delta * hold_lerp_speed)

	var looking_at: InteractionComponent = null
	if held == null and ray_cast.is_colliding():
		looking_at = InteractionComponent.find_on(ray_cast.get_collider() as Node)
		if looking_at != null and not looking_at.can_interact:
			looking_at = null

	if looking_at != focused:
		focused = looking_at
		focus_changed.emit(focused)

func _unhandled_input(event: InputEvent) -> void:
	if held != null and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_hold_distance = clampf(_target_hold_distance + scroll_step, min_hold_distance, max_hold_distance)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_hold_distance = clampf(_target_hold_distance - scroll_step, min_hold_distance, max_hold_distance)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("primary"):
		if held != null:
			if not hold_to_carry:
				drop()
		elif focused != null:
			focused.interact(self)
			if focused.is_held():
				held = focused
				_target_hold_distance = clampf(
					camera.global_position.distance_to(held.object_ref.global_position),
					min_hold_distance,
					max_hold_distance
				)
				item_picked_up.emit(held)
		get_viewport().set_input_as_handled()

	elif event.is_action_released("primary"):
		if hold_to_carry and held != null:
			drop()

	elif event.is_action_pressed("secondary"):
		if held != null:
			throw()
			get_viewport().set_input_as_handled()

func is_holding() -> bool:
	return held != null

func drop() -> void:
	if held != null:
		var old := held
		held = null
		old.release()
		item_released.emit(old, false)

func throw() -> void:
	if held != null:
		var old := held
		held = null
		old.release(-camera.global_basis.z * throw_speed)
		item_released.emit(old, true)

func get_hold_position() -> Vector3:
	return hold_spot.global_position

func get_hold_basis() -> Basis:
	return player.global_basis.orthonormalized() if player != null else Basis.IDENTITY
