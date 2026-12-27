class_name PlanarReflection
extends Node3D
## Reflexo Planar em tempo real para o Lago Central (Lago de Aethra):
## - Usa um SubViewport dedicado com câmera espelhada ortonormal (det = +1, sem faces invertidas)
## - Espelha terreno, Yggdrasil, Santuário Central, montanhas, árvores, barcos, nuvens e céu HDRI
## - Otimizado para GPUs intermediárias: só renderiza quando a câmera está próxima e acima do lago,
##   com resolução escalada por preset gráfico, sem MSAA nem atlas de sombras posicionais.

const WATER_EXCLUDED_LAYERS := 2 # Camada visual 2 = malhas de lago/oceano (evita auto-reflexão)
const FADE_START_DIST := 1050.0
const MAX_ACTIVE_DIST := 1420.0

var lake_center: Vector2 = Vector2(0.0, -150.0)
var plane_y: float = 2.0
var lake_material: ShaderMaterial

var _viewport: SubViewport
var _refl_cam: Camera3D
var _last_size := Vector2i.ZERO
var _enabled := true

func setup(p_center: Vector2, p_plane_y: float, p_lake_mat: ShaderMaterial) -> void:
	lake_center = p_center
	plane_y = p_plane_y
	lake_material = p_lake_mat

	_viewport = SubViewport.new()
	_viewport.name = "ReflexoPlanarLagoVP"
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.scaling_3d_scale = 1.0
	_viewport.own_world_3d = false
	_viewport.transparent_bg = false
	_viewport.size = Vector2i(640, 360)
	add_child(_viewport)

	_refl_cam = Camera3D.new()
	_refl_cam.name = "CameraReflexoLago"
	_refl_cam.current = true
	_refl_cam.cull_mask = 0xFFFFF & (~WATER_EXCLUDED_LAYERS)
	_viewport.add_child(_refl_cam)

	if lake_material != null:
		lake_material.set_shader_parameter("planar_reflection_tex", _viewport.get_texture())
		lake_material.set_shader_parameter("planar_reflection_strength", 0.0)

func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled:
		if _viewport != null:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if lake_material != null:
			lake_material.set_shader_parameter("planar_reflection_strength", 0.0)

func _process(_delta: float) -> void:
	if _viewport == null or _refl_cam == null or lake_material == null:
		return
	if not _enabled or not Settings.planar_reflections or WorldSeasons.global_ice_active:
		_disable_now()
		return
	var main_vp := get_viewport()
	if main_vp == null:
		return
	var main_cam := main_vp.get_camera_3d()
	if main_cam == null:
		_disable_now()
		return

	var cam_pos := main_cam.global_position
	var dist := Vector2(cam_pos.x, cam_pos.z).distance_to(lake_center)
	if dist > MAX_ACTIVE_DIST or cam_pos.y <= plane_y + 0.12:
		_disable_now()
		return

	# Mantém resolução proporcional ao viewport principal escalada pelo preset gráfico.
	_sync_viewport_size(main_vp)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	# Matriz de câmera espelhada ortonormal (det = +1): preserva winding e front-face culling!
	var xf := main_cam.global_transform
	var refl_o := Vector3(xf.origin.x, 2.0 * plane_y - xf.origin.y, xf.origin.z)
	var rx := Vector3(xf.basis.x.x, -xf.basis.x.y, xf.basis.x.z).normalized()
	var rz := Vector3(xf.basis.z.x, -xf.basis.z.y, xf.basis.z.z).normalized()
	var ry := rz.cross(rx).normalized()
	rx = ry.cross(rz).normalized()

	_refl_cam.global_transform = Transform3D(Basis(rx, ry, rz), refl_o)
	_refl_cam.fov = main_cam.fov
	_refl_cam.near = maxf(main_cam.near, 0.25)
	_refl_cam.far = minf(main_cam.far, 4800.0)
	_refl_cam.cull_mask = main_cam.cull_mask & (~WATER_EXCLUDED_LAYERS)

	var dist_fade := 1.0 - smoothstep(FADE_START_DIST, MAX_ACTIVE_DIST, dist)
	var height_fade := smoothstep(plane_y + 0.12, plane_y + 1.2, cam_pos.y)
	var strength := 0.86 * dist_fade * height_fade
	lake_material.set_shader_parameter("planar_reflection_strength", strength)

func _disable_now() -> void:
	if _viewport != null and _viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if lake_material != null:
		lake_material.set_shader_parameter("planar_reflection_strength", 0.0)

func _sync_viewport_size(main_vp: Viewport) -> void:
	var base_sz := Vector2(main_vp.get_visible_rect().size)
	if base_sz.x < 64.0 or base_sz.y < 64.0:
		return
	var scale := 0.48
	var max_w := 854
	if Settings.quality_preset == "ultra":
		scale = 0.72
		max_w = 1280
	elif Settings.quality_preset == "alto":
		scale = 0.58
		max_w = 1024
	var w := clampi(int(roundf(base_sz.x * scale)), 320, max_w)
	var h := clampi(int(roundf(base_sz.y * (float(w) / base_sz.x))), 180, 720)
	var want := Vector2i(w, h)
	if want != _last_size:
		_last_size = want
		_viewport.size = want
