@tool
class_name VFXLight
extends OmniLight3D
## Flash of light for a VFXEffect: rises to [member peak_energy] in [member attack], holds, then
## fades over [member decay]. With [member sustain] it stays lit until the effect stops.
## Off (invisible) while dark, so idle effects cost no light slot.

@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0
@export_range(0.0, 64.0, 0.01) var peak_energy := 6.0
@export_range(0.0, 2.0, 0.001, "suffix:s") var attack := 0.02
@export_range(0.0, 10.0, 0.01, "suffix:s") var hold := 0.0
@export_range(0.01, 10.0, 0.01, "suffix:s") var decay := 0.35
@export var sustain := false
@export_range(0.0, 1.0, 0.01) var flicker := 0.0
@export_range(0.0, 60.0, 0.1) var flicker_speed := 18.0

var _t := 0.0
var _stop_t := -1.0
var _speed := 1.0
var _gain := 1.0


func _ready() -> void:
	light_energy = 0.0
	visible = false
	set_process(false)


func vfx_play(fx: VFXEffect) -> void:
	_t = -delay
	_stop_t = -1.0
	_speed = fx.speed_scale
	_gain = fx.intensity
	set_process(true)


func vfx_stop() -> void:
	if _t <= 0.0:  # still waiting for its delay: stays dark
		light_energy = 0.0
		visible = false
		set_process(false)
		return
	if sustain and _stop_t < 0.0:
		_stop_t = maxf(_t, attack)


func vfx_duration() -> float:
	return INF if sustain else delay + attack + hold + decay


func vfx_tail() -> float:
	return decay


func _process(delta: float) -> void:
	_t += delta * _speed
	var e := _envelope(_t)
	if e < 0.0:
		light_energy = 0.0
		visible = false
		set_process(false)
		return
	var f := 1.0
	if flicker > 0.0:
		var w := _t * flicker_speed * TAU
		f = 1.0 - flicker * (0.5 + 0.25 * sin(w) + 0.25 * sin(w * 2.37 + 1.3))
	light_energy = peak_energy * _gain * e * f
	visible = light_energy > 0.001


# 0..1 brightness, -1 when finished
func _envelope(t: float) -> float:
	if t < 0.0:
		return 0.0
	if t < attack:
		var k := t / attack
		return 1.0 - (1.0 - k) * (1.0 - k)
	var k := 0.0
	if sustain:
		if _stop_t < 0.0:
			return 1.0
		k = (t - _stop_t) / maxf(decay, 0.001)
	else:
		var td := t - attack - hold
		if td < 0.0:
			return 1.0
		k = td / maxf(decay, 0.001)
	if k >= 1.0:
		return -1.0
	return (1.0 - k) * (1.0 - k)
