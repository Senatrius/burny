class_name InteractionComponent extends Node

enum InteractionType {STATIC, PICKUP}
enum ObjectState {IDLE, ACTIVE, INTERACTING}

@export var object_ref: Node3D
@export var interaction_type: InteractionType = InteractionType.STATIC

var can_interact: bool = true
var is_interacting: bool = false
var current_state: ObjectState = ObjectState.IDLE

func _ready() -> void:
	pass

func pre_interact() -> void:
	is_interacting = true
	current_state = ObjectState.INTERACTING

func interact() -> void:
	pass

func post_interact() -> void:
	pass
