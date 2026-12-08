class_name InteractionController
extends Node


signal focus_changed(component: InteractionComponent)


@export var hold_to_carry: bool = false
@export var throw_impulse: float = 6.0

@onready var player: PhysicsBody3D = get_parent() as PhysicsBody3D
@onready var camera: Camera3D = $"../Head/Eyes/Camera3D"
@onready var ray_cast: RayCast3D = $"../Head/Eyes/Camera3D/RayCast3D"
@onready var hold_spot: Marker3D = $"../Head/Eyes/Camera3D/HoldSpot"

var focused: InteractionComponent
var held: InteractionComponent

func _ready() -> void:
	if player != null:
		ray_cast.add_exception(player)

func _physics_process(_delta: float) -> void:
	if held != null and (not is_instance_valid(held) or not held.is_held()):
		held = null

	var looking_at: InteractionComponent = null
	if held == null and ray_cast.is_colliding():
		looking_at = InteractionComponent.find_on(ray_cast.get_collider() as Node)
		if looking_at != null and not looking_at.can_interact:
			looking_at = null

	if looking_at != focused:
		focused = looking_at
		focus_changed.emit(focused)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		if held != null:
			if not hold_to_carry:
				drop()
		elif focused != null:
			focused.interact(self)
			if focused.is_held():
				held = focused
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
		held.release()
		held = null


func throw() -> void:
	if held != null:
		held.release(-camera.global_basis.z * throw_impulse)
		held = null

func get_hold_position() -> Vector3:
	return hold_spot.global_position

func get_hold_basis() -> Basis:
	return player.global_basis.orthonormalized() if player != null else Basis.IDENTITY
