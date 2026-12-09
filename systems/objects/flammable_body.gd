class_name BurnableBody
extends RigidBody3D

@export_range(1, 32) var brick_size: int = 4
@export var density: float = 500.0
@export_range(0.0, 2.0, 0.01) var collision_refresh_interval: float = 0.3

var voxels: BurnableVoxels
var bricks: Dictionary = {}  # Vector3i brick -> CollisionShape3D
var dirty := false
var refresh_timer := 0.0

func _ready() -> void:
	for child in get_children():
		if child is BurnableVoxels:
			voxels = child as BurnableVoxels
			break

	if voxels == null:
		push_error("BurnableBody needs a BurnableVoxels child.")
		return

	voxels.shape_changed.connect(_on_shape_changed)
	voxels.island_split_off.connect(_on_island_split_off)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	continuous_cd = true

	_rebuild_collision()

func _physics_process(delta: float) -> void:
	if not dirty:
		return

	refresh_timer -= delta

	if refresh_timer <= 0.0:
		refresh_timer = collision_refresh_interval
		dirty = false

		_rebuild_collision()

func _on_shape_changed() -> void:
	dirty = true

func _rebuild_collision() -> void:
	var half := Vector3.ONE * voxels.voxel_size * 0.5
	var boxes := {}
	var com_sum := Vector3.ZERO
	var alive := 0

	for i in voxels.get_voxel_count():
		if not voxels.is_alive(i):
			continue

		var cell := voxels.model.get_voxel_position(i)
		var key := Vector3i(cell.x / brick_size, cell.y / brick_size, cell.z / brick_size)
		var p := voxels.get_local_position(i)
		var box := AABB(p - half, half * 2.0)

		if boxes.has(key):
			var existing: AABB = boxes[key]
			boxes[key] = existing.merge(box)
		else:
			boxes[key] = box
		com_sum += p
		alive += 1

	if alive == 0:
		queue_free()
		return

	for key in bricks.keys():
		if not boxes.has(key):
			var old: CollisionShape3D = bricks[key]
			old.disabled = true
			old.queue_free()
			bricks.erase(key)

	var to_body := voxels.transform

	for key in boxes:
		var aabb: AABB = boxes[key]
		var shape_node: CollisionShape3D = bricks.get(key)

		if shape_node == null:
			shape_node = CollisionShape3D.new()
			shape_node.shape = BoxShape3D.new()
			add_child(shape_node)
			bricks[key] = shape_node

		var box_shape := shape_node.shape as BoxShape3D

		if not box_shape.size.is_equal_approx(aabb.size):
			box_shape.size = aabb.size
		var center := to_body * aabb.get_center()

		if not shape_node.position.is_equal_approx(center):
			shape_node.position = center

	var volume := alive * pow(voxels.voxel_size, 3.0)

	mass = maxf(volume * density, 0.01)
	center_of_mass = to_body * (com_sum / alive)
	sleeping = false

func _on_island_split_off(indices: PackedInt32Array) -> void:
	var piece := voxels.extract(indices)

	var body := BurnableBody.new()
	body.brick_size = brick_size
	body.density = density
	body.collision_refresh_interval = collision_refresh_interval
	body.collision_layer = collision_layer
	body.collision_mask = collision_mask
	body.physics_material_override = physics_material_override

	var src_interact := InteractionComponent.find_on(self)
	if src_interact != null:
		var new_interact := InteractionComponent.new()
		new_interact.copy_settings_from(src_interact)
		body.add_child(new_interact)

	var piece_voxels := BurnableVoxels.new()
	piece_voxels.copy_settings_from(voxels)
	piece_voxels.model = piece["model"]
	piece_voxels.transform = voxels.transform
	body.add_child(piece_voxels)

	body.transform = transform
	get_parent().add_child(body)

	body.linear_velocity = linear_velocity
	body.angular_velocity = angular_velocity
	piece_voxels.apply_state(piece["heat"], piece["fuel"], piece["burning"], piece["char"])

	dirty = false

	_rebuild_collision()
