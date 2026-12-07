class_name InteractionComponent extends Node

enum InteractionType {STATIC, PICKUP}

@export var object_ref: Node3D
@export var interaction_type: InteractionType = InteractionType.STATIC

var can_interact: bool = true
var is_interacting: bool = false

func _ready() -> void:
	pass

func pre_interact() -> void:
	pass

func peract() -> void:
	pass

func post_interact() -> void:
	pass
