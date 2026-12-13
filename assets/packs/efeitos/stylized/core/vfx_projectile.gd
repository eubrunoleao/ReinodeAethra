@tool
class_name VFXProjectile
extends VFXEffect
## A flying effect (fireball, ice shard, missile, meteor). Its layers fly with it; particles that
## use world coordinates leave a trail. On arrival (or a physics hit, or explode()) it spawns
## [member impact_scene], stops its layers, lets the trail die out and frees itself.
## [codeblock]
## var p := VFXEffect.spawn_at(FIREBALL, self, hand.global_position) as VFXProjectile
## p.launch(enemy.global_position + Vector3.UP)
## [/codeblock]
## Played on its own (autoplay, the demo), it flies from [member start_offset] to
## [member target_offset] (local space).

signal hit(position: Vector3)

@export_range(0.1, 200.0, 0.1, "suffix:m/s") var speed := 14.0
@export var impact_scene: PackedScene
## Height of a lobbed arc at the middle of the flight (0 = straight).
@export_range(0.0, 50.0, 0.01, "suffix:m") var arc_height := 0.0
## Fly at most this far when launched toward a direction.
@export_range(0.1, 500.0, 0.1, "suffix:m") var max_distance := 30.0
## Physics layers that stop the projectile early (0 = no collision checks).
@export_flags_3d_physics var collision_mask := 0
@export var start_offset := Vector3.ZERO
@export var target_offset := Vector3(0.0, 0.0, -10.0)

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _dist := 0.0
var _done := 0.0
var _flying := false
var _home := Transform3D.IDENTITY
var _has_home := false
var _custom := false  # launch() was called from outside: replays fly the same way
var _c_from := Vector3.ZERO
var _c_to := Vector3.ZERO


func _init() -> void:
	looping = true


func play() -> void:
	if not _has_home:
		_home = transform
		_has_home = true
	else:
		transform = _home
	_flying = false
	looping = true
	if not is_inside_tree():
		super.play()
		return
	var from := _c_from if _custom else to_global(start_offset)
	var to := _c_to if _custom else to_global(target_offset)
	global_position = from
	_face(to - from)
	super.play()
	_launch(to, from)


## Fly toward [param target] (world). [param from] defaults to where the projectile is now.
## Starts the effect too if it is not playing yet (autoplay off).
func launch(target: Vector3, from := Vector3.INF) -> void:
	var f := global_position if not from.is_finite() else from
	_custom = true
	_c_from = f
	_c_to = target
	if not _playing:
		global_position = f
		_face(target - f)
		super.play()
	_launch(target, f)


## Stop flying and stop emitting; no impact.
func stop() -> void:
	_flying = false
	super.stop()


func _launch(target: Vector3, from: Vector3) -> void:
	_from = from
	_to = target
	_dist = maxf(_from.distance_to(_to), 0.001)
	_done = 0.0
	_flying = true
	global_position = _from
	_face(_to - _from)


## Fly along [param direction] for [member max_distance] meters.
func launch_toward(direction: Vector3) -> void:
	launch(global_position + direction.normalized() * max_distance)


## Blow up here and now.
func explode() -> void:
	if not _flying:
		return
	_flying = false
	_impact(global_position, -global_transform.basis.z)


func _physics_process(delta: float) -> void:
	if not _flying:
		return
	var prev := global_position
	_done = minf(_done + speed * speed_scale * delta, _dist)
	var t := _done / _dist
	var p := _from.lerp(_to, t) + Vector3.UP * arc_height * 4.0 * t * (1.0 - t)
	if collision_mask != 0 and not Engine.is_editor_hint():
		var q := PhysicsRayQueryParameters3D.create(prev, p, collision_mask)
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty():
			global_position = r.position
			_flying = false
			_impact(r.position, p - prev)
			return
	global_position = p
	_face(p - prev)
	if t >= 1.0:
		_flying = false
		_impact(p, p - prev)


func _face(dir: Vector3) -> void:
	if dir.length_squared() < 1e-8:
		return
	var up := Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.FORWARD
	global_basis = Basis.looking_at(dir.normalized(), up).scaled(global_basis.get_scale())


func _impact(at: Vector3, dir: Vector3) -> void:
	hit.emit(at)
	if impact_scene != null:
		var flat := Vector3(dir.x, 0.0, dir.z)
		var basis := Basis.looking_at(flat.normalized(), Vector3.UP) if flat.length_squared() > 1e-6 else Basis()
		var parent := get_parent() if get_parent() != null else get_tree().root
		VFXEffect.spawn(impact_scene, parent, Transform3D(basis, at))
	stop()


func _on_done(run: int) -> void:
	if run == _run and Engine.is_editor_hint() and _has_home:
		transform = _home
	super._on_done(run)
