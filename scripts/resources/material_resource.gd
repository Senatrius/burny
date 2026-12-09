class_name BurnMaterial extends Resource

@export var display_name: String
@export var colors: Array[Color] = []
@export_range(-1, 255) var palette_start: int = -1
@export_range(-1, 255) var palette_end: int = -1
@export_range(0.0, 1.5, 0.01) var ignition_heat: float = 0.45
@export_range(0.0, 60.0, 0.1) var fuel_seconds: float = 4.0
@export_range(0.0, 5.0, 0.01) var burn_heat: float = 0.9
@export_range(0.0, 2.5, 0.01) var conductivity: float = 0.6
@export_range(0.0, 1.0, 0.01) var absorption: float = 1.0
@export_range(0.0, 3.0, 0.01) var cooling: float = 0.35
@export var can_burn: bool = true
