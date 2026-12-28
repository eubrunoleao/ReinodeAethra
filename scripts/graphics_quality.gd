extends Node
## Aplicador gráfico global: traduz as opções de Settings em parâmetros reais
## de renderização (ambiente, sol, sombras, streaming, vegetação, partículas).
##
## O mundo 3D se registra aqui em tempo de execução (register_world), então o
## autoload não conhece a cena nem cria dependência circular com WorldRoot.
## Também cuida do DESEMPENHO INTELIGENTE e da resolução dinâmica, sempre
## avisando a interface quando reduz a qualidade sozinho.

signal auto_quality_changed(message: String)

## Multiplicador global de partículas lido pelos efeitos (VFX/SpellVFX).
var particle_scale := 1.0

var _env: Environment
var _sun: DirectionalLight3D
var _chunks: ChunkManager
var _settlements: SettlementStreamer
var _base: Dictionary = {}

var _auto_step := 0
var _sample_time := 0.0
var _low_samples := 0
var _high_samples := 0
var _last_auto_message := ""

const AUTO_PARTICLE := [1.0, 0.6, 0.5, 0.4]
const AUTO_VEGETATION := [1.0, 1.0, 0.75, 0.6]
const AUTO_VIEW := [1.0, 1.0, 1.0, 0.85]
const AUTO_SHADOW := [1.0, 1.0, 0.85, 0.7]

func _ready() -> void:
	Settings.graphics_changed.connect(_on_graphics_changed)
	particle_scale = Settings.particles

# --- Registro do mundo -------------------------------------------------------

## Chamado pelo WorldRoot depois de montar ambiente, sol, streaming e cidades.
func register_world(env: Environment, sun: DirectionalLight3D,
		chunks: ChunkManager, settlements: SettlementStreamer) -> void:
	_env = env
	_sun = sun
	_chunks = chunks
	_settlements = settlements
	# Guarda os valores originais do projeto: o preset MÍNIMO reaplica
	# exatamente isto, sem hardcode de qualidade.
	_base = {
		"ssao_intensity": env.ssao_intensity,
		"glow_intensity": env.glow_intensity,
		"glow_bloom": env.glow_bloom,
		"contrast": env.adjustment_contrast,
		"saturation": env.adjustment_saturation,
		"lut": env.adjustment_color_correction,
	}
	_auto_step = 0
	_apply_world()

func unregister_world() -> void:
	_env = null
	_sun = null
	_chunks = null
	_settlements = null
	_base.clear()

func has_world() -> bool:
	return _env != null

# --- Aplicação ---------------------------------------------------------------

func _on_graphics_changed() -> void:
	particle_scale = Settings.particles * _auto_factor(AUTO_PARTICLE)
	_apply_world()

func _apply_world() -> void:
	_apply_sun()
	_apply_environment()
	if _chunks != null:
		_chunks.apply_graphics_quality(
			Settings.view_distance * _auto_factor(AUTO_VIEW),
			Settings.vegetation * _auto_factor(AUTO_VEGETATION),
			Settings.vegetation_shadows,
			Settings.mesh_lod_bias)
		_chunks.set_occluders_enabled(Settings.occlusion_culling)
	if is_inside_tree():
		for occ in get_tree().get_nodes_in_group("world_occluder"):
			if is_instance_valid(occ) and occ is Node3D:
				(occ as Node3D).visible = Settings.occlusion_culling
	if _settlements != null:
		_settlements.apply_shadow_quality(Settings.shadow_quality)

func _apply_sun() -> void:
	if _sun == null:
		return
	var quality := Settings.shadow_quality
	_sun.shadow_enabled = quality > 0
	if quality <= 0:
		return
	# 4 splits a partir do Médio com blend suave + penumbra física (light_angular_distance) para sombras suaves!
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS \
		if quality >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_blend_splits = quality >= 2
	_sun.directional_shadow_split_1 = 0.08
	_sun.directional_shadow_split_2 = 0.22
	_sun.directional_shadow_split_3 = 0.52
	_sun.directional_shadow_pancake_size = 24.0
	_sun.directional_shadow_max_distance = Settings.shadow_distance * _auto_factor(AUTO_SHADOW)
	match quality:
		1:
			_sun.shadow_blur = 1.25
			_sun.light_angular_distance = 0.45
		2:
			_sun.shadow_blur = 1.85
			_sun.light_angular_distance = 0.85
		3:
			_sun.shadow_blur = 2.35
			_sun.light_angular_distance = 1.10
		_:
			_sun.shadow_blur = 2.85
			_sun.light_angular_distance = 1.35

func _apply_environment() -> void:
	if _env == null:
		return
	_env.ssao_enabled = Settings.ssao
	_env.ssil_enabled = (Settings.quality_preset == "alto" or Settings.quality_preset == "ultra") and Settings.ssao
	_env.glow_enabled = Settings.glow
	_env.fog_enabled = Settings.fog
	_env.volumetric_fog_enabled = Settings.volumetric_fog and Settings.fog
	var want_grade := Settings.color_grading
	_env.adjustment_enabled = want_grade or (not is_equal_approx(Settings.brightness, 1.0))
	_env.adjustment_brightness = Settings.brightness
	if not _base.is_empty():
		_env.adjustment_color_correction = _base["lut"] if want_grade else null
		_env.adjustment_contrast = float(_base["contrast"]) if want_grade else 1.0
		_env.adjustment_saturation = float(_base["saturation"]) if want_grade else 1.0
	if _base.is_empty():
		return
	var boost := 1.0
	if Settings.quality_preset == "alto":
		boost = 1.08
	elif Settings.quality_preset == "ultra":
		boost = 1.18
	_env.ssao_intensity = float(_base["ssao_intensity"]) * boost
	_env.glow_intensity = float(_base["glow_intensity"]) * boost
	_env.glow_bloom = float(_base["glow_bloom"]) * boost

func _auto_factor(table: Array) -> float:
	return float(table[clampi(_auto_step, 0, table.size() - 1)])

# --- Desempenho inteligente e resolução dinâmica -----------------------------

func _process(delta: float) -> void:
	_sample_time += delta
	if _sample_time < 2.0:
		return
	_sample_time = 0.0
	var fps := int(Engine.get_frames_per_second())
	_update_smart(fps)
	_update_dynamic(fps)

func _update_smart(fps: int) -> void:
	if not Settings.smart_performance:
		_low_samples = 0
		_high_samples = 0
		return
	var target := float(Settings.target_fps)
	if fps < int(target * 0.85):
		_low_samples += 1
		_high_samples = 0
	else:
		_low_samples = maxi(_low_samples - 1, 0)
		if fps >= int(target * 0.98):
			_high_samples += 1
		else:
			_high_samples = 0
	if _low_samples >= 3 and _auto_step < 3:
		_auto_step += 1
		_low_samples = 0
		_apply_world()
		_notify_auto()
	elif _high_samples >= 8 and _auto_step > 0:
		_auto_step -= 1
		_high_samples = 0
		_apply_world()
		_notify_auto()

func _update_dynamic(fps: int) -> void:
	if not Settings.dynamic_resolution:
		return
	var vp := get_viewport()
	var max_scale := Settings.render_scale
	var min_scale := minf(0.6, max_scale)
	var scale := clampf(vp.scaling_3d_scale, min_scale, max_scale)
	if fps < int(Settings.target_fps * 0.9):
		scale = maxf(min_scale, scale - 0.05)
	elif fps > int(Settings.target_fps * 1.05):
		scale = minf(max_scale, scale + 0.05)
	vp.scaling_3d_scale = scale

func _notify_auto() -> void:
	match _auto_step:
		0: _last_auto_message = "Desempenho inteligente: qualidade restaurada."
		1: _last_auto_message = "Desempenho inteligente: densidade de partículas reduzida."
		2: _last_auto_message = "Desempenho inteligente: vegetação reduzida."
		_: _last_auto_message = "Desempenho inteligente: sombras e distância de visão reduzidas."
	auto_quality_changed.emit(_last_auto_message)

func auto_status() -> String:
	if not Settings.smart_performance:
		return "Desempenho inteligente desativado."
	if _last_auto_message == "":
		return "Desempenho inteligente ativo (meta %d FPS)." % Settings.target_fps
	return _last_auto_message

func reset_auto() -> void:
	if _auto_step == 0:
		return
	_auto_step = 0
	_apply_world()

# --- Diagnóstico -------------------------------------------------------------

func stats() -> Dictionary:
	var fps := Engine.get_frames_per_second()
	var cull: Dictionary = _chunks.culling_stats() if _chunks != null else {
		"total": 0, "frustum_visible": 0, "frustum_culled": 0, "occluders": 0, "lods": [0, 0, 0, 0],
	}
	var world_occ := 0
	if is_inside_tree() and Settings.occlusion_culling:
		world_occ = get_tree().get_nodes_in_group("world_occluder").size()
	var vp := get_viewport()
	return {
		"fps": fps,
		"frame_ms": 1000.0 / maxf(float(fps), 1.0),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"render_scale": vp.scaling_3d_scale if vp != null else 1.0,
		"mesh_lod_threshold": vp.mesh_lod_threshold if vp != null else 1.0,
		"occlusion_on": Settings.occlusion_culling,
		"culling": cull,
		"total_occluders": int(cull.get("occluders", 0)) + world_occ,
		"auto_step": _auto_step,
	}
