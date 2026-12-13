@tool
class_name VFXTrail
extends Node3D
## Glowing ribbon left behind by this node as it moves (projectiles, dashes, weapon swings).
## Built on the CPU with an ImmediateMesh in world space, so it works in the Compatibility
## renderer, which has no particle trails. Give it a vfx_ribbon material
## (UV.x: 0 = head, 1 = tail; vertex color = [member gradient]).

enum Mode {
	FACE_CAMERA, ## flat ribbon turned toward the camera, [member width] wide
	BLADE, ## ribbon between this node and [member tip_offset] (a sword edge)
}

@export var material: Material:
	set(v):
		material = v
		if _mi != null:
			_mi.material_override = v
@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0
## Seconds of emitting (0 = until the effect stops).
@export_range(0.0, 10.0, 0.01, "suffix:s") var duration := 0.0
## How long each point of the ribbon lives: the trail length in time.
@export_range(0.02, 5.0, 0.01, "suffix:s") var lifetime := 0.3
@export var mode := Mode.FACE_CAMERA
@export_range(0.0, 10.0, 0.01, "suffix:m") var width := 0.3
## Width multiplier from head (x = 0) to tail (x = 1).
@export var width_curve: Curve
## Vertex color from head to tail (alpha fades the ribbon).
@export var gradient: Gradient
## BLADE mode: the other edge of the ribbon, in this node's local space.
@export var tip_offset := Vector3(0.0, 1.0, 0.0)
@export_range(0.001, 2.0, 0.001, "suffix:m") var min_distance := 0.05
@export_range(2, 256) var max_points := 48

var _mi: MeshInstance3D
var _im: ImmediateMesh
var _pos := PackedVector3Array()
var _tip := PackedVector3Array()
var _birth := PackedFloat32Array()
var _time := 0.0
var _speed := 1.0
var _emitting := false
var _start_at := 0.0
var _stop_at := INF


func _ready() -> void:
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.top_level = true
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 4.0
	_mi.material_override = material
	add_child(_mi, false, Node.INTERNAL_MODE_FRONT)
	_mi.global_transform = Transform3D.IDENTITY
	set_process(false)


func vfx_play(fx: VFXEffect) -> void:
	_speed = fx.speed_scale
	_clear()
	_time = 0.0
	_start_at = delay
	_stop_at = delay + duration if duration > 0.0 else INF
	_emitting = false
	set_process(true)


func vfx_stop() -> void:
	_stop_at = minf(_stop_at, _time)


func vfx_duration() -> float:
	return INF if duration <= 0.0 else delay + duration + lifetime


func vfx_tail() -> float:
	return lifetime


func _clear() -> void:
	_pos.clear()
	_tip.clear()
	_birth.clear()
	if _im != null:
		_im.clear_surfaces()


func _process(delta: float) -> void:
	_time += delta * _speed
	_emitting = _time >= _start_at and _time < _stop_at
	if _emitting:
		var p := global_position
		var tip := global_transform * tip_offset
		# the last point is a live head that follows this node; a new point is fixed once the
		# head is min_distance away from the previous fixed point (or the blade tip swept that far)
		var n := _pos.size()
		var moved := INF
		if n >= 2:
			moved = _pos[n - 2].distance_to(p)
			if mode == Mode.BLADE:
				moved = maxf(moved, _tip[n - 2].distance_to(tip))
		if moved > min_distance:
			_pos.append(p)
			_tip.append(tip)
			_birth.append(_time)
		else:
			_pos[n - 1] = p
			_tip[n - 1] = tip
			_birth[n - 1] = _time
	var drop := 0
	while drop < _pos.size() and (_time - _birth[drop] > lifetime or _pos.size() - drop > max_points):
		drop += 1
	if drop > 0:
		_pos = _pos.slice(drop)
		_tip = _tip.slice(drop)
		_birth = _birth.slice(drop)
	_rebuild()
	if not _emitting and _time >= _stop_at and _pos.is_empty():
		set_process(false)


func _rebuild() -> void:
	_im.clear_surfaces()
	var n := _pos.size()
	if n < 2:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam != null else global_position + Vector3(0.0, 0.0, 10.0)
	var side := Vector3.RIGHT
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	# head (newest point, last in the arrays) first
	for j in n:
		var i := n - 1 - j
		var u := clampf((_time - _birth[i]) / lifetime, 0.0, 1.0)
		if j == 0 and _emitting:
			u = 0.0
		var c := gradient.sample(u) if gradient != null else Color(1, 1, 1, 1.0 - u)
		_im.surface_set_color(c)
		if mode == Mode.BLADE:
			_im.surface_set_uv(Vector2(u, 0.0))
			_im.surface_add_vertex(_pos[i])
			_im.surface_set_uv(Vector2(u, 1.0))
			_im.surface_add_vertex(_tip[i])
			continue
		var a := _pos[mini(i + 1, n - 1)]
		var b := _pos[maxi(i - 1, 0)]
		var s := (a - b).cross(eye - _pos[i])
		if s.length_squared() > 1e-10:
			side = s.normalized()
		var hw := width * 0.5 * (width_curve.sample(u) if width_curve != null else 1.0)
		_im.surface_set_uv(Vector2(u, 0.0))
		_im.surface_add_vertex(_pos[i] - side * hw)
		_im.surface_set_uv(Vector2(u, 1.0))
		_im.surface_add_vertex(_pos[i] + side * hw)
	_im.surface_end()
