extends Node
## Configurações globais de Aethra: fonte única de verdade para gráficos,
## áudio, teclas e conta local.
##
## Este autoload só guarda e persiste os valores, e aplica o que é global
## (janela, V-Sync, FPS, MSAA, escala 3D, volumes). Quem aplica o restante
## no mundo é o autoload Graphics (graphics_quality.gd), que escuta
## graphics_changed. Tudo é persistido em user://settings.cfg.

signal bindings_changed
signal graphics_changed
signal audio_changed

const CONFIG_PATH := "user://settings.cfg"

## Ação -> nome exibido na aba Controles (a ordem aqui é a ordem da lista).
const ACTIONS := {
	&"move_forward": "Frente",
	&"move_back": "Trás",
	&"move_left": "Esquerda",
	&"move_right": "Direita",
	&"jump": "Pular",
	&"sprint": "Correr",
	&"jog": "Trotar",
	&"blink": "Teletransporte",
	&"toggle_mount": "Montaria (Cavalo)",
	&"toggle_wagon": "Engatar / Tirar Carroça",
	&"attack": "Ataque",
	&"block": "Bloquear",
	&"dodge": "Esquivar",
	&"ability_1": "Habilidade 1",
	&"ability_2": "Habilidade 2",
	&"ability_3": "Habilidade 3",
	&"ability_4": "Habilidade 4",
	&"weapon_slot_1": "Arma I (1)",
	&"weapon_slot_2": "Arma II (2)",
	&"target_lock": "Travar alvo",
	&"swap_weapon": "Trocar arma",
	&"map": "Mapa",
	&"profile": "Ficha do jogador",
	&"inventory": "Inventário",
	&"performance": "Diagnóstico (FPS)",
}

const DEFAULT_BINDINGS := {
	&"move_forward": KEY_W,
	&"move_back": KEY_S,
	&"move_left": KEY_A,
	&"move_right": KEY_D,
	&"jump": KEY_SPACE,
	&"sprint": KEY_SHIFT,
	&"jog": KEY_ALT,
	&"blink": KEY_CTRL,
	&"toggle_mount": KEY_H,
	&"toggle_wagon": KEY_G,
	&"attack": KEY_F,
	&"block": KEY_V,
	&"dodge": KEY_C,
	&"ability_1": KEY_1,
	&"ability_2": KEY_2,
	&"ability_3": KEY_3,
	&"ability_4": KEY_4,
	&"weapon_slot_1": KEY_1,
	&"weapon_slot_2": KEY_2,
	&"target_lock": KEY_T,
	&"swap_weapon": KEY_R,
	&"map": KEY_M,
	&"profile": KEY_Q,
	&"inventory": KEY_I,
	&"performance": KEY_F3,
}

## Modificadores aceitos pelas teclas de combate.
const MODIFIER_NONE := 0
const MODIFIER_ALT := 1
const MODIFIER_CTRL := 2
const MODIFIER_SHIFT := 4
const MODIFIER_ORDER := [MODIFIER_NONE, MODIFIER_ALT, MODIFIER_CTRL, MODIFIER_SHIFT]
const MODIFIER_NAMES := {
	MODIFIER_NONE: "",
	MODIFIER_ALT: "Alt",
	MODIFIER_CTRL: "Ctrl",
	MODIFIER_SHIFT: "Shift",
}

## Modificador inicial: habilidades em Alt+1..4 para não conflitar com a
## seleção de armas em 1 e 2.
const DEFAULT_MODIFIERS := {
	&"ability_1": MODIFIER_ALT,
	&"ability_2": MODIFIER_ALT,
	&"ability_3": MODIFIER_ALT,
	&"ability_4": MODIFIER_ALT,
}

var bindings: Dictionary = {}
var binding_modifiers: Dictionary = {}

## Ordem crescente de qualidade. Presets calibrados para visual rico e ótimo FPS.
const GRAPHICS_CONFIG_VERSION := 5
const PRESET_ORDER := ["minimo", "baixo", "medio", "alto", "ultra"]
const PRESET_LABELS := {
	"minimo": "Mínimo (máximo FPS)",
	"baixo": "Baixo (leve)",
	"medio": "Médio (recomendado)",
	"alto": "Alto",
	"ultra": "Ultra",
	"personalizado": "Personalizado",
}
const PRESETS := {
	"minimo": {
		"render_scale": 1.0, "msaa": 0, "shadow_quality": 1, "shadow_distance": 140.0,
		"view_distance": 896.0, "vegetation": 0.75, "particles": 0.75,
		"ssao": false, "glow": false, "fog": true, "vegetation_shadows": false,
		"volumetric_fog": false, "planar_reflections": false, "motion_blur": false, "color_grading": false,
		"occlusion_culling": true, "mesh_lod_bias": 0.60,
	},
	"baixo": {
		"render_scale": 1.0, "msaa": 0, "shadow_quality": 2, "shadow_distance": 190.0,
		"view_distance": 1024.0, "vegetation": 1.0, "particles": 1.0,
		"ssao": false, "glow": true, "fog": true, "vegetation_shadows": true,
		"volumetric_fog": false, "planar_reflections": false, "motion_blur": false, "color_grading": true,
		"occlusion_culling": true, "mesh_lod_bias": 0.80,
	},
	"medio": {
		"render_scale": 1.0, "msaa": 2, "shadow_quality": 2, "shadow_distance": 260.0,
		"view_distance": 1152.0, "vegetation": 1.15, "particles": 1.15,
		"ssao": true, "glow": true, "fog": true, "vegetation_shadows": true,
		"volumetric_fog": true, "planar_reflections": true, "motion_blur": true, "color_grading": true,
		"occlusion_culling": true, "mesh_lod_bias": 1.0,
	},
	"alto": {
		"render_scale": 1.0, "msaa": 2, "shadow_quality": 3, "shadow_distance": 340.0,
		"view_distance": 1408.0, "vegetation": 1.35, "particles": 1.35,
		"ssao": true, "glow": true, "fog": true, "vegetation_shadows": true,
		"volumetric_fog": true, "planar_reflections": true, "motion_blur": true, "color_grading": true,
		"occlusion_culling": true, "mesh_lod_bias": 1.25,
	},
	"ultra": {
		"render_scale": 1.15, "msaa": 4, "shadow_quality": 4, "shadow_distance": 460.0,
		"view_distance": 1664.0, "vegetation": 1.6, "particles": 1.6,
		"ssao": true, "glow": true, "fog": true, "vegetation_shadows": true,
		"volumetric_fog": true, "planar_reflections": true, "motion_blur": true, "color_grading": true,
		"occlusion_culling": true, "mesh_lod_bias": 1.60,
	},
}

# --- Gráficos ---------------------------------------------------------------
var quality_preset := "medio"
var window_mode: int = DisplayServer.WINDOW_MODE_WINDOWED
var resolution := Vector2i(1280, 720)
var vsync := true
var fps_limit := 0
var render_scale := 1.0
var msaa := 2
var shadow_quality := 2
var shadow_distance := 260.0
var view_distance := 1152.0
var vegetation := 1.15
var vegetation_shadows := true
var particles := 1.15
var ssao := true
var glow := true
var fog := true
var volumetric_fog := true
var planar_reflections := true
var motion_blur := true
var color_grading := true
var occlusion_culling := true
var mesh_lod_bias := 1.0
var dynamic_resolution := false
var smart_performance := false
var target_fps := 60
var show_performance := false
## Acessibilidade e apresentação.
var ui_scale := 1.0
var camera_fov := 70.0
var brightness := 1.0
var taa := false
var reduce_motion := false

# --- Áudio ------------------------------------------------------------------
var master_volume := 1.0
var master_muted := false
var music_volume := 0.7
var music_muted := false
var sfx_volume := 0.8
var sfx_muted := false

# --- Controles e conta local ------------------------------------------------
var mouse_sensitivity := 0.003
var player_name := "Viajante"

func _ready() -> void:
	_ensure_audio_buses()
	load_settings()
	_apply_all_bindings()
	apply_display()
	apply_audio()

# --- Persistência ------------------------------------------------------------

func load_settings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate()
	binding_modifiers = DEFAULT_MODIFIERS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	for action in DEFAULT_BINDINGS:
		bindings[action] = int(cfg.get_value("bindings", String(action), DEFAULT_BINDINGS[action]))
	for action in DEFAULT_MODIFIERS:
		binding_modifiers[action] = int(cfg.get_value("bindings", "%s_mod" % String(action), DEFAULT_MODIFIERS[action]))

	var cfg_ver := int(cfg.get_value("graphics", "config_version", 1))
	quality_preset = String(cfg.get_value("graphics", "quality_preset", quality_preset))
	window_mode = int(cfg.get_value("graphics", "window_mode", window_mode))
	var saved_resolution: Variant = cfg.get_value("graphics", "resolution", resolution)
	if saved_resolution is Vector2i:
		resolution = saved_resolution
	vsync = bool(cfg.get_value("graphics", "vsync", vsync))
	fps_limit = int(cfg.get_value("graphics", "fps_limit", fps_limit))
	if cfg_ver < GRAPHICS_CONFIG_VERSION and PRESETS.has(quality_preset):
		# Migra presets antigos para o novo perfil gráfico aprimorado (Médio padrão com MSAA 2×, SSAO e Glow).
		var migrated_preset := "medio" if (quality_preset == "minimo" or quality_preset == "baixo") else quality_preset
		var mv: Dictionary = PRESETS[migrated_preset]
		quality_preset = migrated_preset
		render_scale = float(mv["render_scale"])
		msaa = int(mv["msaa"])
		shadow_quality = int(mv["shadow_quality"])
		shadow_distance = float(mv["shadow_distance"])
		view_distance = float(mv["view_distance"])
		vegetation = float(mv["vegetation"])
		vegetation_shadows = bool(mv["vegetation_shadows"])
		particles = float(mv["particles"])
		ssao = bool(mv["ssao"])
		glow = bool(mv["glow"])
		fog = bool(mv["fog"])
		volumetric_fog = bool(mv["volumetric_fog"])
		planar_reflections = bool(mv["planar_reflections"])
		motion_blur = bool(mv["motion_blur"])
		color_grading = bool(mv["color_grading"])
		occlusion_culling = bool(mv["occlusion_culling"])
		mesh_lod_bias = float(mv["mesh_lod_bias"])
	else:
		render_scale = float(cfg.get_value("graphics", "render_scale", render_scale))
		msaa = int(cfg.get_value("graphics", "msaa", msaa))
		shadow_quality = int(cfg.get_value("graphics", "shadow_quality", shadow_quality))
		shadow_distance = float(cfg.get_value("graphics", "shadow_distance", shadow_distance))
		view_distance = float(cfg.get_value("graphics", "view_distance", view_distance))
		vegetation = float(cfg.get_value("graphics", "vegetation", vegetation))
		vegetation_shadows = bool(cfg.get_value("graphics", "vegetation_shadows", vegetation_shadows))
		particles = float(cfg.get_value("graphics", "particles", particles))
		ssao = bool(cfg.get_value("graphics", "ssao", ssao))
		glow = bool(cfg.get_value("graphics", "glow", glow))
		fog = bool(cfg.get_value("graphics", "fog", fog))
		volumetric_fog = bool(cfg.get_value("graphics", "volumetric_fog", volumetric_fog))
		planar_reflections = bool(cfg.get_value("graphics", "planar_reflections", planar_reflections))
		motion_blur = bool(cfg.get_value("graphics", "motion_blur", motion_blur))
		color_grading = bool(cfg.get_value("graphics", "color_grading", color_grading))
		occlusion_culling = bool(cfg.get_value("graphics", "occlusion_culling", occlusion_culling))
		mesh_lod_bias = float(cfg.get_value("graphics", "mesh_lod_bias", mesh_lod_bias))
	dynamic_resolution = bool(cfg.get_value("graphics", "dynamic_resolution", dynamic_resolution))
	smart_performance = bool(cfg.get_value("graphics", "smart_performance", smart_performance))
	target_fps = int(cfg.get_value("graphics", "target_fps", target_fps))
	show_performance = bool(cfg.get_value("graphics", "show_performance", show_performance))
	ui_scale = float(cfg.get_value("graphics", "ui_scale", ui_scale))
	camera_fov = float(cfg.get_value("graphics", "camera_fov", camera_fov))
	brightness = float(cfg.get_value("graphics", "brightness", brightness))
	taa = bool(cfg.get_value("graphics", "taa", taa))
	reduce_motion = bool(cfg.get_value("accessibility", "reduce_motion", reduce_motion))

	music_volume = float(cfg.get_value("audio", "music", music_volume))
	music_muted = bool(cfg.get_value("audio", "music_muted", music_muted))
	sfx_volume = float(cfg.get_value("audio", "sfx", sfx_volume))
	sfx_muted = bool(cfg.get_value("audio", "sfx_muted", sfx_muted))

	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity))
	player_name = String(cfg.get_value("account", "player_name", player_name))
	if cfg_ver < GRAPHICS_CONFIG_VERSION:
		save_settings()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for action in bindings:
		cfg.set_value("bindings", String(action), int(bindings[action]))
	for action in binding_modifiers:
		cfg.set_value("bindings", "%s_mod" % String(action), int(binding_modifiers[action]))

	cfg.set_value("graphics", "config_version", GRAPHICS_CONFIG_VERSION)
	cfg.set_value("graphics", "quality_preset", quality_preset)
	cfg.set_value("graphics", "window_mode", window_mode)
	cfg.set_value("graphics", "resolution", resolution)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("graphics", "fps_limit", fps_limit)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "msaa", msaa)
	cfg.set_value("graphics", "shadow_quality", shadow_quality)
	cfg.set_value("graphics", "shadow_distance", shadow_distance)
	cfg.set_value("graphics", "view_distance", view_distance)
	cfg.set_value("graphics", "vegetation", vegetation)
	cfg.set_value("graphics", "vegetation_shadows", vegetation_shadows)
	cfg.set_value("graphics", "particles", particles)
	cfg.set_value("graphics", "ssao", ssao)
	cfg.set_value("graphics", "glow", glow)
	cfg.set_value("graphics", "fog", fog)
	cfg.set_value("graphics", "volumetric_fog", volumetric_fog)
	cfg.set_value("graphics", "planar_reflections", planar_reflections)
	cfg.set_value("graphics", "motion_blur", motion_blur)
	cfg.set_value("graphics", "color_grading", color_grading)
	cfg.set_value("graphics", "occlusion_culling", occlusion_culling)
	cfg.set_value("graphics", "mesh_lod_bias", mesh_lod_bias)
	cfg.set_value("graphics", "dynamic_resolution", dynamic_resolution)
	cfg.set_value("graphics", "smart_performance", smart_performance)
	cfg.set_value("graphics", "target_fps", target_fps)
	cfg.set_value("graphics", "show_performance", show_performance)
	cfg.set_value("graphics", "ui_scale", ui_scale)
	cfg.set_value("graphics", "camera_fov", camera_fov)
	cfg.set_value("graphics", "brightness", brightness)
	cfg.set_value("graphics", "taa", taa)
	cfg.set_value("accessibility", "reduce_motion", reduce_motion)

	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "sfx_muted", sfx_muted)

	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("account", "player_name", player_name)

	if cfg.save(CONFIG_PATH) != OK:
		push_warning("AETHRA: não foi possível salvar %s" % CONFIG_PATH)

# --- Teclas ------------------------------------------------------------------

func key_for(action: StringName) -> int:
	return int(bindings.get(action, 0))

func modifier_for(action: StringName) -> int:
	return int(binding_modifiers.get(action, MODIFIER_NONE))

func modifier_label(action: StringName) -> String:
	return str(MODIFIER_NAMES.get(modifier_for(action), ""))

func key_label(action: StringName) -> String:
	var key := key_for(action)
	if key == 0:
		return "—"
	var modifier := modifier_label(action)
	var key_text := OS.get_keycode_string(key)
	return "%s+%s" % [modifier, key_text] if modifier != "" else key_text

## Qual outra ação já usa esta tecla (vazio se nenhuma).
func action_for_key(key: int, ignore: StringName = &"") -> StringName:
	return action_for_binding(key, MODIFIER_NONE, ignore)

## Qual outra ação usa a mesma tecla E o mesmo modificador.
func action_for_binding(key: int, modifier: int, ignore: StringName = &"") -> StringName:
	for action in bindings:
		if action != ignore and int(bindings[action]) == key and modifier_for(action) == modifier:
			return action
	return &""

## Troca a tecla da ação. Se a combinação já pertencia a outra ação, as duas
## trocam de tecla para nunca ficar duplicada.
func set_binding(action: StringName, key: int) -> void:
	if not bindings.has(action) or key == 0:
		return
	var previous := int(bindings[action])
	var conflict := action_for_binding(key, modifier_for(action), action)
	if conflict != &"":
		bindings[conflict] = previous
	bindings[action] = key
	_apply_all_bindings()
	save_settings()
	bindings_changed.emit()

## Troca apenas o modificador (Alt/Ctrl/Shift) de uma ação.
func set_modifier(action: StringName, modifier: int) -> void:
	if not bindings.has(action):
		return
	var previous := modifier_for(action)
	if previous == modifier:
		return
	var conflict := action_for_binding(int(bindings[action]), modifier, action)
	if conflict != &"":
		binding_modifiers[conflict] = previous
	binding_modifiers[action] = modifier
	_apply_all_bindings()
	save_settings()
	bindings_changed.emit()

func reset_bindings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate()
	binding_modifiers = DEFAULT_MODIFIERS.duplicate()
	_apply_all_bindings()
	save_settings()
	bindings_changed.emit()

func _apply_all_bindings() -> void:
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event := InputEventKey.new()
		event.physical_keycode = int(bindings[action]) as Key
		var modifier := modifier_for(action)
		event.alt_pressed = (modifier & MODIFIER_ALT) != 0
		event.ctrl_pressed = (modifier & MODIFIER_CTRL) != 0
		event.shift_pressed = (modifier & MODIFIER_SHIFT) != 0
		InputMap.action_add_event(action, event)

# --- Áudio -------------------------------------------------------------------

func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)

func apply_audio() -> void:
	_apply_bus("Master", master_volume, master_muted)
	_apply_bus("Music", music_volume, music_muted)
	_apply_bus("SFX", sfx_volume, sfx_muted)

func _apply_bus(bus: String, linear: float, muted: bool) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, muted or linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))

func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	apply_audio()
	save_settings()
	audio_changed.emit()

func set_master_muted(muted: bool) -> void:
	master_muted = muted
	apply_audio()
	save_settings()
	audio_changed.emit()

func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	apply_audio()
	save_settings()
	audio_changed.emit()

func set_music_muted(muted: bool) -> void:
	music_muted = muted
	apply_audio()
	save_settings()
	audio_changed.emit()

func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	apply_audio()
	save_settings()
	audio_changed.emit()

func set_sfx_muted(muted: bool) -> void:
	sfx_muted = muted
	apply_audio()
	save_settings()
	audio_changed.emit()

func restore_audio_defaults() -> void:
	master_volume = 1.0
	master_muted = false
	music_volume = 0.7
	music_muted = false
	sfx_volume = 0.8
	sfx_muted = false
	apply_audio()
	save_settings()
	audio_changed.emit()

# --- Gráficos ----------------------------------------------------------------

## Aplica o que é global: janela, V-Sync, FPS, MSAA e escala 3D.
func apply_display() -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_limit
	var vp := get_viewport()
	# Escala da interface: 1.0 é a referência (nenhuma mudança).
	get_window().content_scale_factor = ui_scale
	vp.use_taa = taa
	vp.use_occlusion_culling = occlusion_culling
	vp.mesh_lod_threshold = clampf(1.6 / maxf(mesh_lod_bias, 0.35), 0.5, 4.5)
	match msaa:
		2: vp.msaa_3d = Viewport.MSAA_2X
		4: vp.msaa_3d = Viewport.MSAA_4X
		8: vp.msaa_3d = Viewport.MSAA_8X
		_: vp.msaa_3d = Viewport.MSAA_DISABLED
	if not dynamic_resolution:
		vp.scaling_3d_scale = render_scale
	DisplayServer.window_set_mode(window_mode as DisplayServer.WindowMode)
	if window_mode == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_size(resolution)

func apply_preset(preset: String) -> void:
	if not PRESETS.has(preset):
		return
	var values: Dictionary = PRESETS[preset]
	render_scale = float(values["render_scale"])
	msaa = int(values["msaa"])
	shadow_quality = int(values["shadow_quality"])
	shadow_distance = float(values["shadow_distance"])
	view_distance = float(values["view_distance"])
	vegetation = float(values["vegetation"])
	particles = float(values["particles"])
	ssao = bool(values["ssao"])
	glow = bool(values["glow"])
	fog = bool(values["fog"])
	vegetation_shadows = bool(values["vegetation_shadows"])
	volumetric_fog = bool(values["volumetric_fog"])
	planar_reflections = bool(values["planar_reflections"])
	motion_blur = bool(values["motion_blur"])
	color_grading = bool(values["color_grading"])
	occlusion_culling = bool(values["occlusion_culling"])
	mesh_lod_bias = float(values["mesh_lod_bias"])
	quality_preset = preset
	apply_display()
	save_settings()
	graphics_changed.emit()

func set_quality_preset(preset: String) -> void:
	apply_preset(preset)

## Restaura o preset recomendado (Médio).
func restore_graphics_defaults() -> void:
	quality_preset = "medio"
	apply_preset("medio")

func _mark_custom() -> void:
	quality_preset = "personalizado"

func _commit_graphics() -> void:
	apply_display()
	save_settings()
	graphics_changed.emit()

func set_window_mode(mode: int) -> void:
	window_mode = mode
	_commit_graphics()

func set_resolution(value: Vector2i) -> void:
	resolution = value
	if window_mode != DisplayServer.WINDOW_MODE_WINDOWED:
		window_mode = DisplayServer.WINDOW_MODE_WINDOWED
	_commit_graphics()

func set_vsync(enabled: bool) -> void:
	vsync = enabled
	_commit_graphics()

func set_fps_limit(limit: int) -> void:
	fps_limit = limit
	_commit_graphics()

func set_render_scale(value: float) -> void:
	render_scale = clampf(value, 0.5, 2.0)
	_mark_custom()
	_commit_graphics()

func set_msaa(value: int) -> void:
	msaa = value
	_mark_custom()
	_commit_graphics()

func set_shadow_quality(value: int) -> void:
	shadow_quality = clampi(value, 0, 4)
	_mark_custom()
	_commit_graphics()

func set_shadow_distance(value: float) -> void:
	shadow_distance = clampf(value, 120.0, 1500.0)
	_mark_custom()
	_commit_graphics()

func set_view_distance(value: float) -> void:
	view_distance = clampf(value, 768.0, 3072.0)
	_mark_custom()
	_commit_graphics()

func set_vegetation(value: float) -> void:
	vegetation = clampf(value, 0.2, 2.0)
	_mark_custom()
	_commit_graphics()

func set_vegetation_shadows(enabled: bool) -> void:
	vegetation_shadows = enabled
	_mark_custom()
	_commit_graphics()

func set_particles(value: float) -> void:
	particles = clampf(value, 0.2, 2.0)
	_mark_custom()
	_commit_graphics()

func set_ssao(enabled: bool) -> void:
	ssao = enabled
	_mark_custom()
	_commit_graphics()

func set_glow(enabled: bool) -> void:
	glow = enabled
	_mark_custom()
	_commit_graphics()

func set_fog(enabled: bool) -> void:
	fog = enabled
	_mark_custom()
	_commit_graphics()

func set_volumetric_fog(enabled: bool) -> void:
	volumetric_fog = enabled
	_mark_custom()
	_commit_graphics()

func set_planar_reflections(enabled: bool) -> void:
	planar_reflections = enabled
	_mark_custom()
	_commit_graphics()

func set_motion_blur(enabled: bool) -> void:
	motion_blur = enabled
	_mark_custom()
	_commit_graphics()

func set_color_grading(enabled: bool) -> void:
	color_grading = enabled
	_mark_custom()
	_commit_graphics()

func set_occlusion_culling(enabled: bool) -> void:
	occlusion_culling = enabled
	_mark_custom()
	_commit_graphics()

func set_mesh_lod_bias(value: float) -> void:
	mesh_lod_bias = clampf(value, 0.5, 1.6)
	_mark_custom()
	_commit_graphics()

func set_dynamic_resolution(enabled: bool) -> void:
	dynamic_resolution = enabled
	_commit_graphics()

func set_smart_performance(enabled: bool) -> void:
	smart_performance = enabled
	_commit_graphics()

func set_target_fps(value: int) -> void:
	target_fps = clampi(value, 30, 240)
	_commit_graphics()

func set_show_performance(enabled: bool) -> void:
	show_performance = enabled
	_commit_graphics()

# --- Acessibilidade ----------------------------------------------------------

func set_ui_scale(value: float) -> void:
	ui_scale = clampf(value, 0.75, 1.5)
	_commit_graphics()

func set_camera_fov(value: float) -> void:
	camera_fov = clampf(value, 60.0, 100.0)
	_commit_graphics()

func set_brightness(value: float) -> void:
	brightness = clampf(value, 0.6, 1.4)
	_commit_graphics()

func set_taa(enabled: bool) -> void:
	taa = enabled
	_commit_graphics()

func set_reduce_motion(enabled: bool) -> void:
	reduce_motion = enabled
	_commit_graphics()

# --- Controles e conta local -------------------------------------------------

func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, 0.0005, 0.02)
	save_settings()

func set_player_name(value: String) -> void:
	var clean := value.strip_edges()
	if clean == "":
		clean = "Viajante"
	if clean == player_name:
		return
	player_name = clean
	save_settings()
