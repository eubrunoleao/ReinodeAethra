@tool
class_name VFXLightning
extends Node3D
## Jagged electric bolts from [member start] through every point of [member chain] (local space),
## re-shaped [member refresh_hz] times per second so they crackle. Built on the CPU as camera-facing
## ribbons; give it a vfx_ribbon material. VFXEffect.set_targets() replaces the chain with world
## points (chain lightning between enemies).

@export var material: Material:
	set(v):
		material = v
		if _mi != null:
			_mi.material_override = v
@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0
## How long each hop of the bolt stays lit.
@export_range(0.02, 10.0, 0.01, "suffix:s") var duration := 0.35
@export var start := Vector3(0.0, 8.0, 0.0)
## Bolt points after [member start], in local space.
@export var chain := PackedVector3Array([Vector3.ZERO])
## Delay between one hop of the chain and the next.
@export_range(0.0, 1.0, 0.01, "suffix:s") var hop_delay := 0.0
## Spawned (and freed when done) at the end of each hop when it lights up.
@export var hop_scene: PackedScene
@export_range(1, 4) var bolts := 1
## Midpoint subdivisions: 2^segments pieces per hop.
@export_range(1, 7) var segments := 5
## Sideways kink, as a fraction of the hop length.
@export_range(0.0, 1.0, 0.01) var jaggedness := 0.22
@export_range(0, 12) var branches := 2
@export_range(0.05, 1.0, 0.01) var branch_length := 0.35
@export_range(0.0, 2.0, 0.001, "suffix:m") var width := 0.14
@export_range(0.0, 60.0, 0.1) var refresh_hz := 18.0
## Brightness over each hop's life (x 0..1). Empty = flash, flicker, fade.
@export var brightness: Curve
## 0 = a new random shape every play.
@export var random_seed := 0

var _mi: MeshInstance3D
var _im: ImmediateMesh
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _speed := 1.0
var _fx: VFXEffect
var _world_chain := PackedVector3Array()
var _use_world := false
var _lines: Array = []  # per hop: Array of [PackedVector3Array, width scale, brightness scale]
var _next_shape := 0.0
var _flick := PackedFloat32Array()
var _spawned := PackedByteArray()
var _cut := INF  # effect time of stop(): hops that would light up after it never do


func _ready() -> void:
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.top_level = true
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 8.0
	_mi.material_override = material
	add_child(_mi, false, Node.INTERNAL_MODE_FRONT)
	_mi.global_transform = Transform3D.IDENTITY
	set_process(false)


func vfx_play(fx: VFXEffect) -> void:
	_fx = fx
	_speed = fx.speed_scale
	_time = -delay
	_next_shape = 0.0
	_rng.seed = random_seed if random_seed != 0 else randi()
	_cut = INF
	_spawned.clear()
	_fit_hops()
	set_process(true)


func vfx_stop() -> void:
	if _time < 0.0:
		_im.clear_surfaces()
		set_process(false)
		return
	_cut = minf(_cut, _time)  # lit hops finish their short flash, the rest are dropped


func vfx_duration() -> float:
	return delay + maxf(_points().size() - 2, 0) * hop_delay + duration


func vfx_tail() -> float:
	return duration


func vfx_set_targets(points: PackedVector3Array) -> void:
	_world_chain = points
	_use_world = not points.is_empty()
	_fit_hops()
	_next_shape = -INF


# one slot per hop of the current chain
func _fit_hops() -> void:
	var hops := maxi(_points().size() - 1, 0)
	var old := _spawned.size()
	_lines.resize(hops)
	_flick.resize(hops)
	_spawned.resize(hops)
	for i in range(old, hops):
		_lines[i] = []
		_spawned[i] = 0


func _points() -> PackedVector3Array:
	var out := PackedVector3Array([global_transform * start if is_inside_tree() else start])
	if _use_world:
		out.append_array(_world_chain)
	else:
		for p in chain:
			out.append(global_transform * p if is_inside_tree() else p)
	return out


func _process(delta: float) -> void:
	_time += delta * _speed
	var pts := _points()
	var hops := mini(pts.size() - 1, _lines.size())
	if _time >= _next_shape:
		_next_shape = _time + 1.0 / maxf(refresh_hz, 0.1)
		for h in hops:
			_lines[h] = _shape(pts[h], pts[h + 1])
			_flick[h] = _rng.randf()
	_im.clear_surfaces()
	var alive := false
	var eye := _eye()
	for h in hops:
		if h * hop_delay > _cut:
			continue
		var k := (_time - h * hop_delay) / duration
		if k < 0.0:
			alive = true
			continue
		if k >= 1.0:
			continue
		alive = true
		if _spawned[h] == 0:
			_spawned[h] = 1
			_spawn_hop(pts[h + 1])
		var e := brightness.sample(k) if brightness != null else _default_brightness(k, _flick[h])
		for line in _lines[h]:
			_strip(line[0], width * line[1], e * line[2], eye)
	if not alive and _time > 0.0:
		_im.clear_surfaces()
		set_process(false)


func _default_brightness(k: float, flick: float) -> float:
	if k < 0.08:
		return 1.0
	return pow(1.0 - k, 1.4) * (0.45 + 0.55 * flick)


func _eye() -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else global_position + Vector3(0.0, 2.0, 10.0)


func _shape(a: Vector3, b: Vector3) -> Array:
	var out: Array = []
	var length := a.distance_to(b)
	for i in bolts:
		var main := _jag(a, b, segments, jaggedness * (1.0 if i == 0 else 1.4))
		out.append([main, 1.0 if i == 0 else 0.55, 1.0 if i == 0 else 0.6])
		if i > 0:
			continue
		for j in branches:
			var at := _rng.randi_range(int(main.size() * 0.2), int(main.size() * 0.8))
			var dir := (b - a).normalized()
			var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.3), _rng.randf_range(-1, 1))
			var end := main[at] + (dir * 0.6 + off.normalized()).normalized() * length * branch_length * _rng.randf_range(0.5, 1.0)
			out.append([_jag(main[at], end, maxi(segments - 2, 1), jaggedness), 0.5, 0.7])
	return out


# midpoint displacement between a and b
func _jag(a: Vector3, b: Vector3, gens: int, amount: float) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	var off := a.distance_to(b) * amount * 0.5
	for g in gens:
		var next := PackedVector3Array()
		for i in pts.size() - 1:
			next.append(pts[i])
			var m := (pts[i] + pts[i + 1]) * 0.5
			var r := _rng.randf() * TAU
			next.append(m + (u * cos(r) + v * sin(r)) * off * _rng.randf_range(0.3, 1.0))
		next.append(pts[pts.size() - 1])
		pts = next
		off *= 0.55
	return pts


func _strip(line: PackedVector3Array, w: float, e: float, eye: Vector3) -> void:
	var n := line.size()
	if n < 2 or e <= 0.001:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := Vector3.RIGHT
	for i in n:
		var u := float(i) / float(n - 1)
		var s := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).cross(eye - line[i])
		if s.length_squared() > 1e-10:
			side = s.normalized()
		var hw := w * 0.5 * (1.0 - 0.6 * u)
		_im.surface_set_color(Color(1.0, 1.0, 1.0, e))
		_im.surface_set_uv(Vector2(u, 0.0))
		_im.surface_add_vertex(line[i] - side * hw)
		_im.surface_set_uv(Vector2(u, 1.0))
		_im.surface_add_vertex(line[i] + side * hw)
	_im.surface_end()


func _spawn_hop(at: Vector3) -> void:
	if hop_scene == null or not is_inside_tree():
		return
	var parent: Node = _fx.get_parent() if _fx != null and _fx.get_parent() != null else get_tree().current_scene
	if parent == null:
		parent = get_tree().root
	VFXEffect.spawn(hop_scene, parent, Transform3D(Basis(), at))
