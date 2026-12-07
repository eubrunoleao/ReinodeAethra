extends CharacterBody3D
class_name Player

## Player Controller - Movimento, câmera, interação

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var run_speed: float = 8.0
@export var jump_velocity: float = 12.0
@export var gravity: float = 30.0
@export var acceleration: float = 20.0
@export var deceleration: float = 25.0
@export var air_acceleration: float = 5.0
@export var air_deceleration: float = 2.0

@export_group("Camera")
@export var mouse_sensitivity: float = 0.002
@export var camera_min_angle: float = -1.3
@export var camera_max_angle: float = 1.3

@export_group("Combat")
@export var attack_range: float = 2.5
@export var attack_cooldown: float = 0.5

var camera_pivot: SpringArm3D
var camera: Camera3D
var velocity: Vector3 = Vector3.ZERO
var target_velocity: Vector3 = Vector3.ZERO
var is_running: bool = false
var last_attack_time: float = 0.0

# Input actions
@export var input_move_forward: String = "move_up"
@export var input_move_backward: String = "move_down"
@export var input_move_left: String = "move_left"
@export var input_move_right: String = "move_right"
@export var input_jump: String = "jump"
@export var input_run: String = "dodge"
@export var input_attack: String = "attack"
@export var input_interact: String = "interact"

func _ready() -> void:
	camera_pivot = get_node("SpringArm3D")
	camera = camera_pivot.get_node("Camera3D")
	
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	# Conectar sinais
	if WorldManager.has_instance():
		WorldManager.instance.player_spawned.connect(_on_player_spawned)

func _on_player_spawned(player: Node) -> void:
	if player == self:
		print("Player controller pronto")

func _physics_process(delta: float) -> void:
	_handle_movement(delta)
	_handle_gravity(delta)
	move_and_slide()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_handle_mouse_look(event.relative)
	
	if event.is_action_pressed("escape"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	if event.is_action_pressed(input_attack):
		_try_attack()

func _handle_mouse_look(relative: Vector2) -> void:
	rotate_y(-relative.x * mouse_sensitivity)
	camera_pivot.rotate_x(-relative.y * mouse_sensitivity)
	
	# Clamp camera rotation
	var rot_x = camera_pivot.rotation.x
	rot_x = clamp(rot_x, camera_min_angle, camera_max_angle)
	camera_pivot.rotation = Vector3(rot_x, camera_pivot.rotation.y, camera_pivot.rotation.z)

func _handle_movement(delta: float) -> void:
	var input_dir = Vector3.ZERO
	
	if Input.is_action_pressed(input_move_forward):
		input_dir.z -= 1
	if Input.is_action_pressed(input_move_backward):
		input_dir.z += 1
	if Input.is_action_pressed(input_move_left):
		input_dir.x -= 1
	if Input.is_action_pressed(input_move_right):
		input_dir.x += 1
	
	input_dir = input_dir.normalized()
	is_running = Input.is_action_pressed(input_run)
	
	var current_speed = run_speed if is_running else walk_speed
	
	if input_dir != Vector3.ZERO:
		# Rotacionar input para direção da câmera
		var forward = -global_transform.basis.z
		forward.y = 0
		forward = forward.normalized()
		var right = global_transform.basis.x
		right.y = 0
		right = right.normalized()
		
		target_velocity = (forward * input_dir.z + right * input_dir.x) * current_speed
	else:
		target_velocity = Vector3.ZERO
	
	# Aceleração/desaceleração
	var accel = is_on_floor() ? (target_velocity == Vector3.ZERO ? deceleration : acceleration) : air_acceleration
	var decel = is_on_floor() ? deceleration : air_deceleration
	
	velocity.x = lerp(velocity.x, target_velocity.x, accel * delta)
	velocity.z = lerp(velocity.z, target_velocity.z, accel * delta)
	
	# Parar completamente se target é zero
	if target_velocity == Vector3.ZERO:
		velocity.x = lerp(velocity.x, 0, decel * delta)
		velocity.z = lerp(velocity.z, 0, decel * delta)

func _handle_gravity(delta: float) -> void:
	if is_on_floor():
		if velocity.y < 0:
			velocity.y = 0
		if Input.is_action_just_pressed(input_jump):
			velocity.y = jump_velocity
	else:
		velocity.y -= gravity * delta

func _try_attack() -> void:
	var now = Time.get_ticks_msec() / 1000.0
	if now - last_attack_time < attack_cooldown:
		return
	
	last_attack_time = now
	
	# Raycast para ataque
	var space_state = get_world_3d().direct_space_state
	var from = global_position + Vector3(0, 1.5, 0)
	var to = from + -global_transform.basis.z * attack_range
	
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1 << 1 | 1 << 2  # enemies, npcs
	query.exclude = [get_rid()]
	
	var result = space_state.intersect_ray(query)
	if result:
		var target = result.collider
		if target and target.has_method("take_damage"):
			target.take_damage(10, self)
			EventBus.instance.emit_show_notification("Acertou " + target.name, "success")

func get_camera() -> Camera3D:
	return camera

func get_camera_pivot() -> SpringArm3D:
	return camera_pivot