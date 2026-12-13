class_name VFXCameraShake
extends Node
## Add as a child of your Camera3D. Every VFXEffect with shake_strength > 0 (and any code calling
## add_shake) shakes it through the camera's h_offset / v_offset, so your own camera rotation
## and movement code is never touched.

## Offset at full trauma, in meters on the camera plane.
@export_range(0.0, 2.0, 0.01, "suffix:m") var max_offset := 0.22
## Trauma lost per second (higher = shorter shakes).
@export_range(0.1, 10.0, 0.01) var decay := 1.6
@export_range(1.0, 60.0, 0.1) var frequency := 22.0
## Shakes from farther than this barely register (0 = no falloff).
@export_range(0.0, 500.0, 0.1, "suffix:m") var falloff_distance := 40.0

var trauma := 0.0
var _time := 0.0
var _cam: Camera3D
var _base := Vector2.ZERO


func _enter_tree() -> void:
	add_to_group(&"vfx_shake_receivers")
	_cam = get_parent() as Camera3D
	if _cam != null:
		_base = Vector2(_cam.h_offset, _cam.v_offset)


## strength 0..1 (trauma). [param at] is the world position of the source, for distance falloff.
func add_shake(strength: float, at := Vector3.INF) -> void:
	var s := strength
	if falloff_distance > 0.0 and at.is_finite() and _cam != null and _cam.is_inside_tree():
		s *= clampf(1.0 - _cam.global_position.distance_to(at) / falloff_distance, 0.0, 1.0)
	trauma = minf(trauma + s, 1.0)


func _process(delta: float) -> void:
	if _cam == null:
		return
	_time += delta
	trauma = maxf(trauma - decay * delta, 0.0)
	var k := trauma * trauma * max_offset
	var w := _time * frequency
	_cam.h_offset = _base.x + k * (sin(w * 1.13 + 0.4) * 0.6 + sin(w * 2.41 + 2.1) * 0.4)
	_cam.v_offset = _base.y + k * (sin(w * 0.97 + 1.7) * 0.6 + sin(w * 2.17 + 0.3) * 0.4)
