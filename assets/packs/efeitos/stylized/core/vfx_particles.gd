@tool
class_name VFXParticles
extends GPUParticles3D
## One particle layer of a VFXEffect. Starts [member delay] seconds after the effect plays.
## One-shot layers burst once; continuous layers (one_shot off) emit until the effect stops.

@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0
## Hide at once when the effect stops (a projectile core) instead of letting particles die out.
@export var hide_on_stop := false

var _run := 0
var _base_speed := NAN
var _base_amount := 0


func vfx_play(fx: VFXEffect) -> void:
	_run += 1
	if is_nan(_base_speed):
		_base_speed = speed_scale
	# not in the editor: the scaled values would be saved into the scene
	if not Engine.is_editor_hint():
		speed_scale = _base_speed * fx.speed_scale
		vfx_set_quality(fx.quality)
	visible = true
	emitting = false
	if delay > 0.0 and is_inside_tree():
		get_tree().create_timer(delay / maxf(fx.speed_scale, 0.001), false).timeout.connect(_start.bind(_run))
	else:
		_start(_run)


## Scales the particle count to [param q] (0..1) of the authored amount. Single meshes
## (amount <= 4: flashes, rings, slashes) never drop out. Changes [member amount], not
## [member amount_ratio]: a lower ratio still allocates and simulates every particle.
## A new amount clears live particles, so call it before a restart (vfx_play does).
func vfx_set_quality(q: float) -> void:
	if _base_amount == 0:
		_base_amount = amount
	var n := _base_amount
	if n > 4:
		n = maxi(1, roundi(n * clampf(q, 0.0, 1.0)))
	if amount != n:
		amount = n
	amount_ratio = 1.0


func vfx_stop() -> void:
	_run += 1
	emitting = false
	if hide_on_stop:
		visible = false


func vfx_duration() -> float:
	if not one_shot:
		return INF
	return delay + lifetime * (2.0 - explosiveness) / maxf(_speed(), 0.001)


func vfx_tail() -> float:
	return 0.0 if hide_on_stop else lifetime / maxf(_speed(), 0.001)


func _speed() -> float:
	return speed_scale if is_nan(_base_speed) else _base_speed


func _start(run: int) -> void:
	if run != _run:
		return
	restart()
