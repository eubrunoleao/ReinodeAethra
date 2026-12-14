class_name SpectatorCamera
extends Camera3D
## Câmera livre para explorar o continente: WASD + mouse (botão direito),
## Shift para acelerar, Q/E para descer/subir.

@export var base_speed := 55.0
@export var boost_multiplier := 5.0
@export var mouse_sensitivity := 0.0025

var _yaw := 0.0
var _pitch := -0.15
var _captured := false

func _ready() -> void:
	top_level = false
	far = 9500.0
	rotation = Vector3(_pitch, _yaw, 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_captured = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _captured else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _captured:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -1.5, 1.5)
		rotation = Vector3(_pitch, _yaw, 0.0)

func _process(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= basis.z
	if Input.is_key_pressed(KEY_S): dir += basis.z
	if Input.is_key_pressed(KEY_A): dir -= basis.x
	if Input.is_key_pressed(KEY_D): dir += basis.x
	if Input.is_key_pressed(KEY_E): dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q): dir -= Vector3.UP
	if dir.length_squared() > 0.0:
		var speed := base_speed
		if Input.is_key_pressed(KEY_SHIFT):
			speed *= boost_multiplier
		if Input.is_key_pressed(KEY_CTRL):
			speed *= 0.25
		global_position += dir.normalized() * speed * delta
