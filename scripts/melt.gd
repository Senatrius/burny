extends MeshInstance3D

@export var fire_node: Node3D # Drag your Campfire's HeatSource node here

func _process(_delta: float) -> void:
	if fire_node and material_override is ShaderMaterial:
		# Update the fire's position in the shader
		material_override.set_shader_parameter("fire_position", fire_node.global_position)

		# Read the dynamic radius we built in the HeatSource script!
		# We multiply it by 1.5 just to make the visual melt a bit larger than the actual physics heat
		var current_radius = fire_node.heat_radius * 1.5
		material_override.set_shader_parameter("fire_radius", current_radius)
