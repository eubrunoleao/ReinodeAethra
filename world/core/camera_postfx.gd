class_name CameraPostFX
extends Node
## Pós-processamento de Desfoque de Movimento (Motion Blur) em CanvasLayer 0:
## - Roda após toda a cena 3D (inclusive água transparente, reflexo planar, partículas e luz volumétrica)
## - Roda estritamente abaixo do HUD/UI (CanvasLayers >= 1), sem borrar texto ou menus
## - Normaliza a força por FPS e desliga automaticamente em menus, teletransportes ou Reduzir Movimento.

const MOTION_BLUR_SHADER := preload("res://world/shaders/motion_blur.gdshader")

var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _has_prev := false
var _prev_basis := Basis.IDENTITY
var _prev_pos := Vector3.ZERO
var _prev_cam_id := 0

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = MOTION_BLUR_SHADER
	_mat.set_shader_parameter("cur_to_prev_rot", Basis.IDENTITY)
	_mat.set_shader_parameter("blur_strength", 0.0)
	_mat.set_shader_parameter("max_blur_uv", 0.022)
	_mat.set_shader_parameter("sample_count", 8)

	_layer = CanvasLayer.new()
	_layer.name = "MotionBlurLayer"
	_layer.layer = 0
	add_child(_layer)

	_rect = ColorRect.new()
	_rect.name = "MotionBlurRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color.WHITE
	_rect.material = _mat
	_rect.visible = false
	_layer.add_child(_rect)

func _any_modal_open() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != null and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _process(delta: float) -> void:
	if _rect == null or _mat == null:
		return
	var active := Settings.motion_blur and (not Settings.reduce_motion) and (not _any_modal_open())
	if not active:
		_rect.visible = false
		_has_prev = false
		return

	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		_rect.visible = false
		_has_prev = false
		return

	var cur_basis := cam.global_transform.basis.orthonormalized()
	var cur_pos := cam.global_position
	var cam_id := cam.get_instance_id()

	# Zera no primeiro frame, ao trocar de câmera ou em teletransporte/viagem rápida.
	if (not _has_prev) or cam_id != _prev_cam_id or cur_pos.distance_to(_prev_pos) > 8.0:
		_prev_basis = cur_basis
		_prev_pos = cur_pos
		_prev_cam_id = cam_id
		_has_prev = true
		_rect.visible = false
		return

	var disp := cur_pos - _prev_pos
	var cur_to_prev: Basis = _prev_basis.transposed() * cur_basis
	var local_disp := cur_basis.transposed() * disp
	var fwd_speed := -local_disp.z / maxf(delta, 0.004)
	var lat_x := local_disp.x / maxf(delta, 0.004)
	var lat_y := local_disp.y / maxf(delta, 0.004)

	# Só ativa o blur radial quando em corrida/galope/voo (> 8,5 m/s) para manter caminhada nítida.
	var fwd_blur := clampf((fwd_speed - 8.5) * 0.0014, 0.0, 0.022) if fwd_speed > 8.5 else 0.0
	var strafe := Vector2(
		clampf(lat_x * 0.00055, -0.012, 0.012),
		clampf(-lat_y * 0.00055, -0.012, 0.012)
	)

	# Checa se há rotação ou velocidade relevante; se parado, desliga o retângulo (0 custo GPU!).
	var rot_trace := cur_to_prev.x.x + cur_to_prev.y.y + cur_to_prev.z.z
	var has_motion := (rot_trace < 2.99992) or (fwd_blur > 0.0005) or (strafe.length_squared() > 0.000001)
	if not has_motion:
		_rect.visible = false
		_prev_basis = cur_basis
		_prev_pos = cur_pos
		_prev_cam_id = cam_id
		return

	var base_str := 0.42
	var samples := 6
	if Settings.quality_preset == "ultra":
		base_str = 0.56
		samples = 10
	elif Settings.quality_preset == "alto":
		base_str = 0.50
		samples = 8

	var vp_sz := Vector2(vp.get_visible_rect().size)
	var aspect := vp_sz.x / maxf(vp_sz.y, 1.0)
	var tan_half := tan(deg_to_rad(cam.fov * 0.5))
	var fps_norm := clampf(0.01667 / maxf(delta, 0.004), 0.35, 1.45)

	_rect.visible = true
	_mat.set_shader_parameter("cur_to_prev_rot", cur_to_prev)
	_mat.set_shader_parameter("tan_half_fov", tan_half)
	_mat.set_shader_parameter("aspect", aspect)
	_mat.set_shader_parameter("forward_blur", fwd_blur)
	_mat.set_shader_parameter("strafe_blur", strafe)
	_mat.set_shader_parameter("blur_strength", base_str * fps_norm)
	_mat.set_shader_parameter("sample_count", samples)

	_prev_basis = cur_basis
	_prev_pos = cur_pos
	_prev_cam_id = cam_id
