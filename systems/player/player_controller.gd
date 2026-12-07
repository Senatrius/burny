extends CharacterBody3D

@onready var head: Node3D = $Head
@onready var eyes: Node3D = $Head/Eyes
@onready var camera: Camera3D = $Head/Eyes/Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var raycast: RayCast3D = $Head/Eyes/Camera3D/RayCast3D
@onready var hold_spot: Marker3D = $Head/Eyes/Camera3D/HoldSpot

enum PlayerState {IDLE, WALKING, RUNNING, AIR, CARRYING}

const WALK_SPEED: float = 3.0
const RUN_SPEED: float = 5.0
const JUMP_VELOCITY: float = 5.5
const CAM_SENSITIVITY: float = 0.2
const FOV: int = 75
const LERP_SPEED: float = 10.0
const HEAD_BOB_RUN_SPEED: float = 22.0
const HEAD_BOB_WALK_SPEED: float = 14.0
const HEAD_BOB_RUN_INTENSITY: float = 0.15
const HEAD_BOB_WALK_INTENSITY: float = 0.05

var mouse_input: Vector2 = Vector2.ZERO
var current_speed: float = 3.0
var is_moving: bool = false
var is_in_air: bool = false
var input_direction: Vector2 = Vector2.ZERO
var direction: Vector3 = Vector3.ZERO
var player_state: PlayerState = PlayerState.IDLE
var head_bobbing_current_intensity: float = 0.0
var head_bobbing_vector: Vector2 = Vector2.ZERO
var head_bobbing_index: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if Input.is_action_just_pressed("exit"):
		get_tree().quit()

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_input = event.relative
		rotate_y(deg_to_rad(-mouse_input.x * CAM_SENSITIVITY))
		head.rotate_x(deg_to_rad(-mouse_input.y * CAM_SENSITIVITY))
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85), deg_to_rad(85))

func _physics_process(delta: float) -> void:
	update_player_state()
	update_camera(delta)

	if not is_on_floor():
		is_in_air = true
		velocity += get_gravity() * delta

		if velocity.y < 0:
			velocity += get_gravity() * delta * 2.0
		else:
			velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	input_direction = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	direction = lerp(direction, (transform.basis * Vector3(input_direction.x, 0, input_direction.y)).normalized(), delta*10.0)

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed * delta * 10.0)
		velocity.z = move_toward(velocity.z, 0, current_speed * delta * 10.0)

	move_and_slide()

func update_player_state() -> void:
	is_moving = (input_direction != Vector2.ZERO)

	if not is_on_floor():
		player_state = PlayerState.AIR
	else:
		if not is_moving:
			player_state = PlayerState.IDLE
		elif Input.is_action_pressed("run"):
			player_state = PlayerState.RUNNING
		else:
			player_state = PlayerState.WALKING

	update_player_speed(player_state)

func update_player_speed(_player_state: PlayerState) -> void:
	match _player_state:
		PlayerState.WALKING, PlayerState.IDLE, PlayerState.AIR:
			current_speed = WALK_SPEED
		PlayerState.RUNNING:
			current_speed = RUN_SPEED
		PlayerState.CARRYING:
			current_speed = WALK_SPEED * 0.7

func update_camera(delta: float) -> void:
	var lerp_weight := 1.0 - exp(-LERP_SPEED * delta)

	if player_state == PlayerState.AIR:
		pass
	elif player_state == PlayerState.WALKING or player_state == PlayerState.IDLE:
		head.position.y = lerp(head.position.y, 1.8, delta * lerp_weight)
		camera.fov = lerp(camera.fov, FOV * 1.05, delta * lerp_weight)
		head_bobbing_current_intensity = HEAD_BOB_WALK_INTENSITY
		head_bobbing_index +=HEAD_BOB_WALK_SPEED * delta
	elif player_state == PlayerState.RUNNING:
		head.position.y = lerp(head.position.y, 1.75, delta * lerp_weight)
		camera.fov = lerp(camera.fov, FOV * 1.05, delta * lerp_weight)
		head_bobbing_current_intensity = HEAD_BOB_RUN_INTENSITY
		head_bobbing_index += HEAD_BOB_RUN_SPEED * delta

	head_bobbing_vector.y = sin(head_bobbing_index)
	head_bobbing_vector.x = (sin(head_bobbing_index / 2.0))

	if is_moving:
		eyes.position.y = lerp(eyes.position.y, head_bobbing_vector.y * (head_bobbing_current_intensity / 2.0), delta * LERP_SPEED)
		eyes.position.x = lerp(eyes.position.x, head_bobbing_vector.x * (head_bobbing_current_intensity), delta * LERP_SPEED)
	else:
		eyes.position.y = lerp(eyes.position.y, 0.0, delta * lerp_weight)
		eyes.position.x = lerp(eyes.position.x, 0.0, delta * lerp_weight)

	play_footsteps()

func play_footsteps() -> void:
	pass
