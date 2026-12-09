class_name BurnPaletteProfile
extends Resource

const PALETTE_SIZE := 256

@export var materials: Array[BurnMaterial] = []

var _by_slot: Array[BurnMaterial] = []
var _by_color: Dictionary[String, BurnMaterial] = {}

func material_for(palette_index: int, color: Color) -> BurnMaterial:
	if _by_slot.is_empty():
		_build_lookup()

	if _by_slot[palette_index] != null:
		return _by_slot[palette_index]

	return _by_color.get(color.to_html())

func _build_lookup() -> void:
	_by_slot.resize(PALETTE_SIZE)

	for material in materials:
		for slot in range(maxi(material.palette_start, 0), mini(material.palette_end + 1, PALETTE_SIZE)):
			_by_slot[slot] = material

		for color in material.colors:
			_by_color[color.to_html()] = material
