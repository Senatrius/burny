class_name InteractionController extends Node

@onready var camera: Camera3D = $"../Head/Eyes/Camera3D"
@onready var ray_cast: RayCast3D = $"../Head/Eyes/Camera3D/RayCast3D"

var current_object: Object
var interaction_component: Node
