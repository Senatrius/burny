@tool
class_name VoxelMaterialProfile
extends Resource

const PALETTE_SIZE := 256
const NO_PALETTE_INDEX := 0

## Each BurnMaterial maps to the explicit VOX palette indices that use it.
## Example: Wood -> [1, 6, 10], Stone -> [29, 46].
## These are original VOX indices, not compacted indices or slot counts.
@export var palette_groups: Dictionary[BurnMaterial, PackedInt32Array] = {}


## Builds a 256-entry lookup table for fast per-voxel material resolution.
## Unassigned palette entries remain null and are treated as non-burning.
func populate_lookup(lookup: Array[BurnMaterial]) -> void:
	lookup.resize(PALETTE_SIZE)
	lookup.fill(null)

	var claimed := PackedByteArray()
	claimed.resize(PALETTE_SIZE)
	claimed.fill(0)

	for material in palette_groups:
		if material == null:
			push_warning("VoxelMaterialProfile contains a null BurnMaterial group.")
			continue

		var indices: PackedInt32Array = palette_groups[material]
		for palette_index in indices:
			if palette_index <= NO_PALETTE_INDEX or palette_index >= PALETTE_SIZE:
				push_error(
					"VoxelMaterialProfile '%s': palette index %d is invalid; expected 1..255."
					% [resource_name, palette_index]
				)
				continue

			if claimed[palette_index] != 0:
				push_error(
					"VoxelMaterialProfile '%s': palette index %d is assigned more than once."
					% [resource_name, palette_index]
				)
				continue

			claimed[palette_index] = 1
			lookup[palette_index] = material
