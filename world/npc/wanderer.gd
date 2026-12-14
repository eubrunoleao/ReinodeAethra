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
var _night_mode := false
var _night_check := 0.0
var _lantern_node: Node3D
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
	if _night_mode:
		_idle_anim = "UAL2/Idle_Lantern"
	else:
		_idle_anim = GUARD_IDLES[_rng.randi() % GUARD_IDLES.size()]

func _pick_target() -> void:
	var a := _rng.randf() * TAU
	var eff_rad := wander_radius * (0.55 if _night_mode else 1.0)
	var r := sqrt(_rng.randf()) * eff_rad
	_target = home + Vector3(cos(a) * r, 0.0, sin(a) * r)
	_idle_time = _rng.randf_range(2.2 if _night_mode else 1.5, 6.5 if _night_mode else 5.0)
	if _night_mode:
		_idle_anim = "UAL2/Idle_Lantern" if _rng.randf() < 0.72 else "UAL1/Sitting_Idle"
	else:
		_idle_anim = IDLES[_rng.randi() % IDLES.size()]
		if _idle_time > 3.5:
			_idle_anim = "UAL1/Sitting_Idle"
	_stuck_time = 0.0

func _sync_night_routine(delta: float) -> void:
	_night_check -= delta
	if _night_check > 0.0:
		return
	_night_check = 1.2
	var want_night := WorldAtmosphere.global_night_factor > 0.35
	if want_night == _night_mode:
		return
	_night_mode = want_night
	if _night_mode:
		_ensure_hand_lantern()
		if _lantern_node != null:
			_lantern_node.visible = true
		if is_guard:
			_idle_anim = "UAL2/Idle_Lantern"
	else:
		if _lantern_node != null:
			_lantern_node.visible = false

func _ensure_hand_lantern() -> void:
	if _lantern_node != null:
		return
	_lantern_node = Node3D.new()
	_lantern_node.name = "LanternaMao"
	_lantern_node.position = Vector3(0.36, 1.12, -0.32)
	var col := Color(1.0, 0.84, 0.44)
	if race_id == &"elfo":
		col = Color(0.45, 0.96, 0.80)
	elif race_id == &"sombrio":
		col = Color(0.74, 0.42, 1.0)
	elif race_id == &"draconiano":
		col = Color(1.0, 0.48, 0.16)
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.09; sp.height = 0.18; sp.radial_segments = 6; sp.rings = 4
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_node.add_child(orb)
	if is_guard:
		var lt := OmniLight3D.new()
		lt.light_color = col
		lt.light_energy = 1.15
		lt.omni_range = 9.0
		lt.shadow_enabled = false
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 48.0
		lt.distance_fade_length = 16.0
		_lantern_node.add_child(lt)
	add_child(_lantern_node)

func _physics_process(delta: float) -> void:
	_sync_night_routine(delta)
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
