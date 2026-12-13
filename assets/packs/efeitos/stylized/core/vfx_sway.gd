@tool
class_name VFXSway
extends Node3D
## Bends a column over time (tornado, swaying beam). Every vfx_mesh material below this node gets
## the curve through its "sway" uniforms, and every direct child that is a plain Node3D (a
## "follower") is moved sideways onto the curve at its own height, so the particle emitters
## inside it ride along with the column. Heights are measured from this node's origin; keep the
## swaying meshes unrotated and at the origin (their scale is fine). Scaling the effect scales the
## bend with it. Runs while its VFXEffect plays; in the editor the column stays straight.

## Sideways reach at full height.
@export_range(0.0, 4.0, 0.01, "suffix:m") var reach := 0.6
## Height where the bend reaches its full reach (the base never moves).
@export_range(0.1, 20.0, 0.01, "suffix:m") var height := 4.0
## Waves along the column per meter; the bend travels upward.
@export_range(0.0, 2.0, 0.01) var waves := 0.18
@export_range(0.0, 8.0, 0.01) var speed := 1.2

var _followers: Array[Node3D] = []
var _rest: Array[Vector3] = []
var _geoms: Array[MeshInstance3D] = []
var _time := 0.0
var _speed := 1.0


## Sideways offset (x, z) of the column at height [param h] for [param s] = (reach, height,
## waves, speed) at time [param t]. Same math as vfx_sway() in vfx_common.gdshaderinc.
static func offset(h: float, s: Vector4, t: float) -> Vector2:
	var k := smoothstep(0.0, maxf(s.y, 0.001), h)
	var ph := h * s.z * TAU
	var o := Vector2(sin(t * s.w - ph) + 0.45 * sin(t * s.w * 1.73 - ph * 1.9 + 1.3),
		cos(t * s.w * 0.87 - ph * 1.1 + 0.6) + 0.45 * cos(t * s.w * 1.41 - ph * 2.3 + 2.1))
	return o * (s.x / 1.45) * k


func _ready() -> void:
	set_process(false)
	for c in get_children():
		if c.get_class() == "Node3D":
			_followers.append(c as Node3D)
			_rest.append((c as Node3D).position)
	_collect(self)


func _collect(n: Node) -> void:
	for c in n.get_children():
		# a follower already rides the curve as a whole: bending its meshes too would move them twice
		if n == self and _followers.has(c):
			continue
		# meshes only: particle meshes bend around their own origin, which is not the column's
		if c is MeshInstance3D:
			_geoms.append(c as MeshInstance3D)
		_collect(c)


func vfx_play(fx: VFXEffect) -> void:
	# never in the editor: the materials there are the scene's own and would be saved bent
	if Engine.is_editor_hint():
		return
	_time = 0.0
	_speed = fx.speed_scale
	for g in _geoms:
		# VFXMesh layers make their own private copy when they play; anything else gets one here
		if not g.has_method("vfx_play") and g.material_override is ShaderMaterial and not g.has_meta(&"_sway_own"):
			g.material_override = (g.material_override as ShaderMaterial).duplicate()
			g.set_meta(&"_sway_own", true)
	if not fx.finished.is_connected(_on_finished):
		fx.finished.connect(_on_finished)
	set_process(true)


func vfx_stop() -> void:
	pass  # keeps bending while the meshes fade; stops with the effect's finished signal


func vfx_duration() -> float:
	return 0.0


func vfx_tail() -> float:
	return 0.0


func _on_finished() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_time += delta * _speed
	# the shader works in world units, the followers in this node's: scale the curve to match
	var k := global_basis.get_scale()
	var ky := maxf(k.y, 0.001)
	var sw := Vector4(reach * k.x, height * ky, waves / ky, speed)
	# VFXMesh swaps in a private copy of its material when it plays, so look it up every frame
	for g in _geoms:
		var m := g.material_override as ShaderMaterial
		if m != null:
			m.set_shader_parameter(&"sway", sw)
			m.set_shader_parameter(&"sway_time", _time)
	var s := Vector4(reach, height, waves, speed)
	for i in _followers.size():
		var r := _rest[i]
		var o := offset(r.y, s, _time)
		_followers[i].position = Vector3(r.x + o.x, r.y, r.z + o.y)
