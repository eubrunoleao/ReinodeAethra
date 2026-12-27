extends CharacterBody3D
## Cavalo estilizado de Asmeridios (montaria). Não existe modelo de cavalo nos
## packs, então o corpo é montado com primitivas no estilo low-poly do projeto.
## Aproxime-se e pressione E para montar: a velocidade do jogador aumenta e o
## cavalo o acompanha. E novamente para desmontar.

@export var walk_speed := 2.4
@export var wander_radius := 18.0
@export var ride_multiplier := 1.8
@export var coat_color := Color("#8a5a35")
@export var mane_color := Color("#3b2a1c")

var _home := Vector3.ZERO
var _target := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _mounted := false
var _player: Node3D
var _saved_speeds: Array = []
var _legs: Array[Node3D] = []
var _phase := 0.0
var _key_cd := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	_home = global_position
	add_to_group("mount")
	_rng.randomize()
	_build_body()
	_pick_target()

func _build_body() -> void:
	# Corpo e pescoço olhando para +Z.
	_part(Vector3(0.95, 0.9, 2.1), Vector3(0, 1.25, 0), coat_color)
	_part(Vector3(0.55, 0.85, 0.6), Vector3(0, 1.75, 0.95), coat_color, Vector3(deg_to_rad(-25), 0, 0))
	_part(Vector3(0.42, 0.5, 0.85), Vector3(0, 2.12, 1.32), coat_color, Vector3(deg_to_rad(-8), 0, 0))
	_part(Vector3(0.12, 0.22, 0.1), Vector3(0.14, 2.42, 1.2), mane_color)
	_part(Vector3(0.12, 0.22, 0.1), Vector3(-0.14, 2.42, 1.2), mane_color)
	_part(Vector3(0.5, 0.7, 0.18), Vector3(0, 1.7, 0.62), mane_color, Vector3(deg_to_rad(-25), 0, 0))
	_part(Vector3(0.16, 0.9, 0.16), Vector3(0, 1.55, -1.1), mane_color, Vector3(deg_to_rad(20), 0, 0))
	# Pernas com pivô no quadril (animação de caminhada).
	var offsets := [Vector3(0.32, 0, 0.72), Vector3(-0.32, 0, 0.72),
		Vector3(0.32, 0, -0.72), Vector3(-0.32, 0, -0.72)]
	for o in offsets:
		var pivot := Node3D.new()
		pivot.position = Vector3(o.x, 1.0, o.z)
		add_child(pivot)
		_part(Vector3(0.22, 1.0, 0.22), Vector3(0, -0.5, 0), coat_color.darkened(0.12), Vector3.ZERO, pivot)
		_legs.append(pivot)
	# Colisão.
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.8, 2.3)
	cs.shape = box
	cs.position.y = 1.0
	add_child(cs)

func _part(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO, parent: Node3D = null) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	(parent if parent != null else self).add_child(mi)

func _pick_target() -> void:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * wander_radius
	_target = _home + Vector3(cos(a) * r, 0, sin(a) * r)

func _physics_process(delta: float) -> void:
	_key_cd = maxf(_key_cd - delta, 0.0)
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	if _key_cd <= 0.0 and Input.is_key_pressed(KEY_E):
		_key_cd = 0.4
		_toggle_mount()
	if _mounted and _player != null:
		# Acompanha o jogador logo à frente, virado para onde ele olha.
		var yaw: float = _player.get("rotation").y
		var forward := Vector3(sin(yaw), 0, cos(yaw))
		var desired := _player.global_position + forward * 0.9
		global_position = global_position.lerp(Vector3(desired.x, _player.global_position.y, desired.z), clampf(delta * 12.0, 0.0, 1.0))
		rotation.y = yaw
		velocity = Vector3.ZERO
		_walk_cycle(delta, 1.6)
		return
	# Caminhada livre.
	var to := _target - global_position
	to.y = 0.0
	if to.length() < 1.0:
		_pick_target()
	else:
		var dir := to.normalized()
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), delta * 4.0)
	move_and_slide()
	_walk_cycle(delta, Vector2(velocity.x, velocity.z).length() / maxf(walk_speed, 0.1))

func _walk_cycle(delta: float, intensity: float) -> void:
	_phase += delta * 8.0 * clampf(intensity, 0.2, 1.6)
	for i in _legs.size():
		var swing := sin(_phase + (PI if i % 2 == 0 else 0.0) + (PI * 0.5 if i >= 2 else 0.0))
		_legs[i].rotation.x = swing * 0.35 * clampf(intensity, 0.2, 1.2)

func _toggle_mount() -> void:
	if _mounted:
		_mounted = false
		_apply_ride(_player, false)
	elif _player == null:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		if p != null and p.global_position.distance_to(global_position) < 4.5:
			_player = p
			_mounted = true
			_apply_ride(p, true)

## Ajusta as velocidades exportadas do jogador (sem depender do controlador).
func _apply_ride(p: Node3D, on: bool) -> void:
	if p == null:
		return
	if p.has_method("set_mount"):
		p.call("set_mount", on)
		return
	if on:
		_saved_speeds = [p.get("walk_speed"), p.get("jog_speed"), p.get("run_speed")]
		p.set("walk_speed", float(_saved_speeds[0]) * ride_multiplier)
		p.set("jog_speed", float(_saved_speeds[1]) * ride_multiplier)
		p.set("run_speed", float(_saved_speeds[2]) * ride_multiplier)
	elif _saved_speeds.size() == 3:
		p.set("walk_speed", _saved_speeds[0])
		p.set("jog_speed", _saved_speeds[1])
		p.set("run_speed", _saved_speeds[2])
		_saved_speeds = []

func is_mounted() -> bool:
	return _mounted
