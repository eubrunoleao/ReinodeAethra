@tool
class_name VFXMesh
extends MeshInstance3D
## A mesh that stays for the whole effect: magic circles, aura shells, tornado funnels, light
## columns. Dissolves in over [member fade_in] after [member delay], stays until the effect stops
## (or for [member hold] seconds), then dissolves out over [member fade_out]. Movement (spin,
## scroll) comes from the shader (spin_speed, mask_scroll ...), so it also previews in the editor.
## Drives the "presence" uniform of the vfx_sprite / vfx_mesh / vfx_ground shaders through a
## private copy of [member material_override], made at run time.

@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0
@export_range(0.01, 10.0, 0.01, "suffix:s") var fade_in := 0.35
@export_range(0.01, 10.0, 0.01, "suffix:s") var fade_out := 0.4
## 0 = stay until the effect stops; > 0 = play once: fade in, hold this long, fade out.
@export_range(0.0, 60.0, 0.01, "suffix:s") var hold := 0.0
## Slow breathing of the presence (0 = steady).
@export_range(0.0, 1.0, 0.01) var pulse := 0.0
@export_range(0.0, 20.0, 0.01, "suffix:Hz") var pulse_speed := 1.5

var _t := 0.0
var _stop_t := -1.0
var _speed := 1.0
var _mat: ShaderMaterial


func _ready() -> void:
	visible = false
	set_process(false)


func vfx_play(fx: VFXEffect) -> void:
	_t = -delay
	_stop_t = -1.0
	_speed = fx.speed_scale
	# a private copy, so instances fade on their own; not in the editor, where it would be saved
	if _mat == null and not Engine.is_editor_hint() and material_override is ShaderMaterial:
		_mat = (material_override as ShaderMaterial).duplicate() as ShaderMaterial
		material_override = _mat
	_apply(0.0)
	set_process(true)


func vfx_stop() -> void:
	if _t <= 0.0:  # still waiting for its delay: never shows up
		_apply(0.0)
		set_process(false)
		return
	if _stop_t < 0.0:
		_stop_t = _t


func vfx_duration() -> float:
	return INF if hold <= 0.0 else delay + fade_in + hold + fade_out


func vfx_tail() -> float:
	return fade_out


func _process(delta: float) -> void:
	_t += delta * _speed
	var p := _presence(_t)
	if p < 0.0:
		_apply(0.0)
		visible = false
		set_process(false)
		return
	if pulse > 0.0:
		p *= 1.0 - pulse * (0.5 + 0.5 * sin(_t * pulse_speed * TAU))
	_apply(p)


func _apply(p: float) -> void:
	visible = p > 0.001
	if _mat != null:
		_mat.set_shader_parameter(&"presence", p)


# 0..1, -1 once fully gone
func _presence(t: float) -> float:
	if t < 0.0:
		return 0.0
	var end := _stop_t
	if hold > 0.0:
		end = fade_in + hold if end < 0.0 else minf(end, fade_in + hold)
	var p := smoothstep(0.0, maxf(fade_in, 0.001), t)
	if end >= 0.0 and t >= end:
		var k := (t - end) / maxf(fade_out, 0.001)
		if k >= 1.0:
			return -1.0
		p = minf(p, 1.0 - smoothstep(0.0, 1.0, k))
	return p
