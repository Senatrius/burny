class_name FireFlicker
extends OmniLight3D

var base_energy: float

func _ready() -> void:
	base_energy = light_energy

func _process(_delta: float) -> void:
	light_energy = base_energy + sin(Time.get_ticks_msec() * 0.02) * 0.05 + randf_range(-0.1, 0.1)
	position.x = randf_range(-0.02, 0.02)
