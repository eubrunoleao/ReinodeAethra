class_name Wanderer
extends CharacterBody3D
## NPC de mundo: perambula perto de casa usando as animações universais,
## desvia de paredes/obstáculos e suporta modo guarda (vigia nos portões).

@export var home: Vector3 = Vector3.ZERO
@export var wander_radius: float = 12.0
@export var walk_speed: float = 1.8
@export var race_id: StringName = &"humano"
@export var is_guard: bool = false
@export var guard_facing: float = 0.0
## Correção de orientação do modelo (glTF exporta olhando +Z; Godot usa -Z).
@export var model_yaw_offset := PI

const IDLES := [
	"UAL1/Idle", "UAL2/Idle_FoldArms", "UAL1/Idle_Talking",
	"UAL2/Idle_Lantern", "UAL1/Sitting_Idle",
]
const GUARD_IDLES := [
	"UAL1/Idle", "UAL2/Idle_FoldArms", "UAL2/Idle_Lantern",
]

var _target: Vector3
var _anim: AnimationPlayer
var _idle_time := 0.0
var _idle_anim := "UAL1/Idle"
var _stuck_time := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	home = global_position
	_target = home
	walk_speed = _rng.randf_range(1.4, 2.2)
	_anim = _find_anim(self)
	if _anim and _anim.has_animation("UAL1/Idle"):
		_anim.play("UAL1/Idle")
	add_to_group("npc")
	if is_guard:
		rotation.y = guard_facing
		_pick_guard_idle()
	else:
		_pick_target()

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null

func _pick_guard_idle() -> void:
	_idle_time = _rng.randf_range(4.0, 9.0)
	_idle_anim = GUARD_IDLES[_rng.randi() % GUARD_IDLES.size()]

func _pick_target() -> void:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * wander_radius
	_target = home + Vector3(cos(a) * r, 0.0, sin(a) * r)
	_idle_time = _rng.randf_range(1.5, 5.0)
	_idle_anim = IDLES[_rng.randi() % IDLES.size()]
	if _idle_time > 3.5:
		_idle_anim = "UAL1/Sitting_Idle"
	_stuck_time = 0.0

func _physics_process(delta: float) -> void:
	# Rede de segurança: se cair fora do terreno carregado, volta para casa.
	if global_position.y < -10.0 or global_position.y < home.y - 6.0:
		global_position = home + Vector3(0, 1.5, 0)
		velocity = Vector3.ZERO
		return
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	if is_guard:
		velocity.x = 0.0
		velocity.z = 0.0
		_idle_time -= delta
		if _idle_time <= 0.0:
			_pick_guard_idle()
		if _anim and _anim.current_animation != _idle_anim and _anim.has_animation(_idle_anim):
			_anim.play(_idle_anim)
		move_and_slide()
		return

	var to := _target - global_position
	to.y = 0.0
	if _idle_time > 0.0:
		_idle_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		if _anim and _anim.current_animation != _idle_anim and _anim.has_animation(_idle_anim):
			_anim.play(_idle_anim)
	else:
		if to.length() < 0.8:
			_pick_target()
		else:
			var dir := to.normalized()
			velocity.x = dir.x * walk_speed
			velocity.z = dir.z * walk_speed
			var look := global_position + dir
			look.y = global_position.y
			if look.distance_squared_to(global_position) > 0.001:
				look_at(look, Vector3.UP)
				rotation.y += model_yaw_offset
			if _anim and _anim.current_animation != "UAL1/Walk" and _anim.has_animation("UAL1/Walk"):
				_anim.play("UAL1/Walk")
	move_and_slide()
	if _idle_time <= 0.0 and is_on_wall():
		_stuck_time += delta
		if _stuck_time > 0.45:
			_pick_target()
	else:
		_stuck_time = 0.0
