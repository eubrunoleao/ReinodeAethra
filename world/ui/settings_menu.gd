extends Control
## Painel de configurações do Reino de Aethra: Gráficos, Controles, Áudio e Conta.
##
## Vive dentro do menu de pausa. Toda alteração é aplicada na hora pelos
## autoloads Settings (dados + exibição/áudio) e Graphics (mundo 3D) e
## persistida em user://settings.cfg. As opções que exigem reinício avisam.

signal back_requested

const RESOLUTIONS := [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const FPS_OPTIONS := [30, 60, 90, 120, 144, 165, 240, 0]
const TARGET_FPS_OPTIONS := [30, 45, 60, 90, 120, 144]
const RENDER_SCALES := [0.5, 0.75, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
const MSAA_OPTIONS := [0, 2, 4, 8]
const SHADOW_LABELS := ["Desativadas", "Baixa", "Média (atual)", "Alta", "Ultra"]
const UI_SCALES := [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]

const GOLD := Color(0.83, 0.72, 0.45)
const ACCENT := Color(0.52, 0.72, 1.0)
const TEXT := Color(0.85, 0.89, 0.96)
const DIM := Color(0.62, 0.68, 0.78)

const PRESET_DESCRIPTIONS := {
	"minimo": "Máximo FPS: sombras simples, sem SSAO/volumétrica/reflexo planar.",
	"baixo": "Leve para GPUs de entrada: brilho suave, correção de cor e bom desempenho.",
	"medio": "Recomendado: MSAA 2×, SSAO, luz volumétrica, reflexo planar no lago, LUT, sombras suaves e ótimo FPS.",
	"alto": "Sombras suaves em 4 divisões, SSIL, luz volumétrica, reflexo planar nítido e alcance estendido.",
	"ultra": "Qualidade cinematográfica máxima com alta resolução interna, SSIL, MSAA 4× e sombras longas.",
	"personalizado": "Ajustes individuais fora dos presets.",
}

var _tabs: TabContainer
var _back_button: Button

# Gráficos
var _preset_option: OptionButton
var _preset_desc: Label
var _window_option: OptionButton
var _resolution_option: OptionButton
var _vsync_check: CheckButton
var _fps_option: OptionButton
var _scale_option: OptionButton
var _msaa_option: OptionButton
var _shadow_option: OptionButton
var _shadow_distance: HSlider
var _view_distance: HSlider
var _vegetation: HSlider
var _vegetation_shadows: CheckButton
var _particles: HSlider
var _ssao_check: CheckButton
var _glow_check: CheckButton
var _fog_check: CheckButton
var _volumetric_check: CheckButton
var _planar_check: CheckButton
var _motion_blur_check: CheckButton
var _color_grading_check: CheckButton
var _occlusion_check: CheckButton
var _lod_bias_slider: HSlider
var _dynamic_resolution: CheckButton
var _smart_performance: CheckButton
var _target_fps_option: OptionButton
var _perf_status: Label
var _diagnostics_check: CheckButton
var _ui_scale_option: OptionButton
var _fov_slider: HSlider
var _brightness_slider: HSlider
var _taa_check: CheckButton
var _reduce_motion_check: CheckButton

# Áudio
var _music_slider: HSlider
var _music_value: Label
var _music_mute: CheckButton
var _sfx_slider: HSlider
var _sfx_value: Label
var _sfx_mute: CheckButton

# Controles
var _bind_hint: Label
var _bind_buttons: Dictionary = {}
var _modifier_buttons: Dictionary = {}
var _listening: StringName = &""
var _sensitivity: HSlider

# Conta
var _account_status: Label
var _account_details: Label
var _account_connect: Button
var _account_disconnect: Button
var _account_sync: Button
var _account_note: Label
var _name_edit: LineEdit
var _conflict_dialog: ConfirmationDialog

# Confirmação de resolução
var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_time := 0.0
var _pending_old_resolution := Vector2i.ZERO
var _pending_old_mode := 0

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 280)
	_build_ui()

func _build_ui() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)

	_back_button = Button.new()
	_back_button.text = "‹ Voltar"
	_back_button.custom_minimum_size = Vector2(96, 34)
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	header.add_child(_back_button)

	var title := Label.new()
	title.text = "CONFIGURAÇÕES DO REINO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var balance := Control.new()
	balance.custom_minimum_size = Vector2(96, 0)
	header.add_child(balance)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.custom_minimum_size = Vector2(0, 240)
	_style_tabs(_tabs)
	box.add_child(_tabs)

	_build_graphics_tab()
	_build_controls_tab()
	_build_audio_tab()
	_build_account_tab()
	for i in _tabs.get_tab_count():
		_tabs.set_tab_title(i, _tab_title(i))

	_build_confirm_bar(box)

func _tab_title(index: int) -> String:
	match index:
		0: return "Gráficos"
		1: return "Controles"
		2: return "Áudio"
		3: return "Conta"
	return ""

# --- Estilos -----------------------------------------------------------------

func _style_tabs(tabs: TabContainer) -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.035, 0.05, 0.09, 0.95)
	panel.border_color = Color(0.25, 0.34, 0.52, 0.9)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	panel.content_margin_left = 6
	panel.content_margin_right = 6
	panel.content_margin_top = 6
	panel.content_margin_bottom = 6
	tabs.add_theme_stylebox_override("panel", panel)

	var selected := StyleBoxFlat.new()
	selected.bg_color = Color(0.10, 0.14, 0.24, 1.0)
	selected.border_color = GOLD
	selected.border_width_bottom = 2
	selected.set_corner_radius_all(5)
	selected.content_margin_left = 14
	selected.content_margin_right = 14
	selected.content_margin_top = 7
	selected.content_margin_bottom = 6
	tabs.add_theme_stylebox_override("tab_selected", selected)

	var unselected := StyleBoxFlat.new()
	unselected.bg_color = Color(0.05, 0.07, 0.12, 0.9)
	unselected.set_corner_radius_all(5)
	unselected.content_margin_left = 14
	unselected.content_margin_right = 14
	unselected.content_margin_top = 7
	unselected.content_margin_bottom = 6
	tabs.add_theme_stylebox_override("tab_unselected", unselected)

	var hovered: StyleBoxFlat = unselected.duplicate()
	hovered.bg_color = Color(0.09, 0.12, 0.20, 0.95)
	hovered.border_color = Color(0.45, 0.55, 0.75, 0.8)
	hovered.set_border_width_all(1)
	tabs.add_theme_stylebox_override("tab_hovered", hovered)

	tabs.add_theme_color_override("font_selected_color", GOLD)
	tabs.add_theme_color_override("font_unselected_color", DIM)
	tabs.add_theme_color_override("font_hovered_color", TEXT)

func _section(box: VBoxContainer, text: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	box.add_child(spacer)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", GOLD)
	box.add_child(label)
	box.add_child(HSeparator.new())

# --- Abas --------------------------------------------------------------------

func _add_tab(tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	_tabs.add_child(scroll)
	return box

# --- Gráficos ----------------------------------------------------------------

func _build_graphics_tab() -> void:
	var box := _add_tab("Graficos")

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 12)
	box.add_child(preset_row)
	var preset_label := Label.new()
	preset_label.text = "Preset de qualidade"
	preset_label.add_theme_font_size_override("font_size", 15)
	preset_row.add_child(preset_label)
	_preset_option = OptionButton.new()
	_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_option.item_selected.connect(_on_preset_selected)
	preset_row.add_child(_preset_option)
	_preset_desc = Label.new()
	_preset_desc.add_theme_font_size_override("font_size", 12)
	_preset_desc.add_theme_color_override("font_color", DIM)
	_preset_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_preset_desc)

	_section(box, "EXIBIÇÃO")
	_window_option = _add_option(box, "Modo de janela",
		["Janela", "Tela cheia", "Tela cheia exclusiva"], 0, _on_window_mode_selected)
	var resolutions := _resolution_options()
	var labels: Array = []
	for res in resolutions:
		labels.append("%d × %d" % [res.x, res.y])
	_resolution_option = _add_option(box, "Resolução", labels,
		maxi(resolutions.find(Settings.resolution), 0), _on_resolution_selected)
	_vsync_check = _add_check(box, "V-Sync (sincronização vertical)", false, _on_vsync_toggled)
	var fps_labels: Array = []
	for fps in FPS_OPTIONS:
		fps_labels.append("Ilimitado" if fps == 0 else str(fps))
	_fps_option = _add_option(box, "Limite de FPS", fps_labels, 0, _on_fps_selected)

	_section(box, "QUALIDADE VISUAL")
	var scale_labels: Array = []
	for s in RENDER_SCALES:
		scale_labels.append("%d%%" % int(s * 100.0))
	_scale_option = _add_option(box, "Escala de resolução interna (3D)", scale_labels, 2, _on_scale_selected)
	_msaa_option = _add_option(box, "Anti-aliasing (MSAA)", ["Desligado", "2×", "4×", "8×"], 0, _on_msaa_selected)
	_shadow_option = _add_option(box, "Qualidade das sombras", SHADOW_LABELS, 2, _on_shadow_selected)
	_shadow_distance = _add_slider(box, "Distância das sombras (m)", 180.0, 120.0, 1500.0, 20.0, _on_shadow_distance)
	_view_distance = _add_slider(box, "Distância de visão do mundo (m)", 1024.0, 768.0, 3072.0, 64.0, _on_view_distance)
	_vegetation = _add_slider(box, "Densidade da vegetação", 1.0, 0.2, 2.0, 0.05, _on_vegetation)
	_vegetation_shadows = _add_check(box, "Sombras da vegetação", true, _on_vegetation_shadows)
	_particles = _add_slider(box, "Densidade de partículas e efeitos", 1.0, 0.2, 2.0, 0.05, _on_particles)
	_ssao_check = _add_check(box, "Oclusão ambiental (SSAO)", true, _on_ssao)
	_glow_check = _add_check(box, "Brilho e bloom (Glow)", true, _on_glow)
	_fog_check = _add_check(box, "Neblina atmosférica", true, _on_fog)
	_volumetric_check = _add_check(box, "Luz volumétrica e raios de sol", true, _on_volumetric_fog)
	_planar_check = _add_check(box, "Reflexo planar nos lagos", true, _on_planar_reflections)
	_motion_blur_check = _add_check(box, "Desfoque de movimento (Motion Blur)", true, _on_motion_blur)
	_color_grading_check = _add_check(box, "Correção de cor cinematográfica (LUT)", true, _on_color_grading)
	_occlusion_check = _add_check(box, "Occlusion Culling (ocultar atrás de montanhas/casas)", true, _on_occlusion_culling)
	_lod_bias_slider = _add_slider(box, "Nível de detalhe à distância (LOD)", 1.0, 0.5, 1.6, 0.05, _on_mesh_lod_bias)

	_section(box, "ACESSIBILIDADE")
	var scale_labels_ui: Array = []
	for s in UI_SCALES:
		scale_labels_ui.append("%d%%%s" % [int(s * 100.0), " (padrão)" if is_equal_approx(s, 1.0) else ""])
	_ui_scale_option = _add_option(box, "Escala da interface", scale_labels_ui, 2, _on_ui_scale_selected)
	_ui_scale_option.tooltip_text = "Aumenta textos e menus sem alterar o tamanho do mundo 3D."
	_fov_slider = _add_slider(box, "Campo de visão (FOV)", 70.0, 60.0, 100.0, 1.0, _on_fov)
	_fov_slider.tooltip_text = "Valores maiores mostram mais do mundo ao redor."
	_brightness_slider = _add_slider(box, "Brilho da imagem (%)", 100.0, 60.0, 140.0, 5.0, _on_brightness)
	_brightness_slider.tooltip_text = "Ajusta apenas o brilho do mundo 3D; a interface não muda."
	_taa_check = _add_check(box, "Anti-aliasing temporal (TAA)", false, _on_taa)
	_taa_check.tooltip_text = "Suaviza serrilhados usando frames anteriores (Forward+)."
	_reduce_motion_check = _add_check(box, "Reduzir movimento", false, _on_reduce_motion)
	_reduce_motion_check.tooltip_text = "Enfraquece tremores de câmera e oscilações visuais."

	_section(box, "DESEMPENHO")
	_dynamic_resolution = _add_check(box, "Resolução dinâmica (mantém o FPS estável)", false, _on_dynamic_resolution)
	_smart_performance = _add_check(box, "Desempenho inteligente", false, _on_smart_performance)
	var targets: Array = []
	for t in TARGET_FPS_OPTIONS:
		targets.append(str(t))
	_target_fps_option = _add_option(box, "Meta de FPS", targets, 2, _on_target_fps)
	_perf_status = Label.new()
	_perf_status.add_theme_font_size_override("font_size", 12)
	_perf_status.add_theme_color_override("font_color", DIM)
	_perf_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_perf_status)
	_diagnostics_check = _add_check(box, "Mostrar diagnóstico de FPS (painel opcional)", false, _on_diagnostics)

	var restore := Button.new()
	restore.text = "Restaurar padrões gráficos (preset Médio)"
	restore.custom_minimum_size = Vector2(0, 34)
	restore.pressed.connect(func() -> void:
		Settings.restore_graphics_defaults()
		_refresh_graphics())
	box.add_child(restore)

	Settings.graphics_changed.connect(_refresh_graphics)
	if Graphics != null:
		Graphics.auto_quality_changed.connect(func(message: String) -> void:
			if _perf_status != null:
				_perf_status.text = message)
	_refresh_graphics()

func _on_preset_selected(index: int) -> void:
	if index >= Settings.PRESET_ORDER.size():
		_refresh_graphics()
		return
	Settings.apply_preset(Settings.PRESET_ORDER[index])
	_refresh_graphics()

func _on_window_mode_selected(index: int) -> void:
	var old_mode := Settings.window_mode
	var old_resolution := Settings.resolution
	var modes := [
		DisplayServer.WINDOW_MODE_WINDOWED,
		DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	]
	Settings.set_window_mode(modes[clampi(index, 0, 2)])
	_ask_confirm(old_resolution, old_mode)

func _on_resolution_selected(index: int) -> void:
	var resolutions := _resolution_options()
	if index < 0 or index >= resolutions.size():
		return
	var old_resolution := Settings.resolution
	var old_mode := Settings.window_mode
	Settings.set_resolution(resolutions[index])
	_ask_confirm(old_resolution, old_mode)

func _on_vsync_toggled(enabled: bool) -> void:
	Settings.set_vsync(enabled)

func _on_fps_selected(index: int) -> void:
	Settings.set_fps_limit(FPS_OPTIONS[clampi(index, 0, FPS_OPTIONS.size() - 1)])

func _on_scale_selected(index: int) -> void:
	Settings.set_render_scale(RENDER_SCALES[clampi(index, 0, RENDER_SCALES.size() - 1)])
	_refresh_graphics()

func _on_msaa_selected(index: int) -> void:
	Settings.set_msaa(MSAA_OPTIONS[clampi(index, 0, MSAA_OPTIONS.size() - 1)])
	_refresh_graphics()

func _on_shadow_selected(index: int) -> void:
	Settings.set_shadow_quality(index)
	_refresh_graphics()

func _on_shadow_distance(value: float) -> void:
	Settings.set_shadow_distance(value)

func _on_view_distance(value: float) -> void:
	Settings.set_view_distance(value)

func _on_vegetation(value: float) -> void:
	Settings.set_vegetation(value)

func _on_vegetation_shadows(enabled: bool) -> void:
	Settings.set_vegetation_shadows(enabled)

func _on_particles(value: float) -> void:
	Settings.set_particles(value)

func _on_ssao(enabled: bool) -> void:
	Settings.set_ssao(enabled)

func _on_glow(enabled: bool) -> void:
	Settings.set_glow(enabled)

func _on_fog(enabled: bool) -> void:
	Settings.set_fog(enabled)

func _on_volumetric_fog(enabled: bool) -> void:
	Settings.set_volumetric_fog(enabled)

func _on_planar_reflections(enabled: bool) -> void:
	Settings.set_planar_reflections(enabled)

func _on_motion_blur(enabled: bool) -> void:
	Settings.set_motion_blur(enabled)

func _on_color_grading(enabled: bool) -> void:
	Settings.set_color_grading(enabled)

func _on_occlusion_culling(enabled: bool) -> void:
	Settings.set_occlusion_culling(enabled)

func _on_mesh_lod_bias(value: float) -> void:
	Settings.set_mesh_lod_bias(value)

func _on_dynamic_resolution(enabled: bool) -> void:
	Settings.set_dynamic_resolution(enabled)

func _on_smart_performance(enabled: bool) -> void:
	Settings.set_smart_performance(enabled)
	_refresh_graphics()

func _on_target_fps(index: int) -> void:
	Settings.set_target_fps(TARGET_FPS_OPTIONS[clampi(index, 0, TARGET_FPS_OPTIONS.size() - 1)])

func _on_diagnostics(enabled: bool) -> void:
	Settings.set_show_performance(enabled)

func _on_ui_scale_selected(index: int) -> void:
	Settings.set_ui_scale(UI_SCALES[clampi(index, 0, UI_SCALES.size() - 1)])
	_refresh_graphics()

func _on_fov(value: float) -> void:
	Settings.set_camera_fov(value)

func _on_brightness(value: float) -> void:
	Settings.set_brightness(value / 100.0)

func _on_taa(enabled: bool) -> void:
	Settings.set_taa(enabled)

func _on_reduce_motion(enabled: bool) -> void:
	Settings.set_reduce_motion(enabled)

## Sincroniza todos os widgets da aba Gráficos com o Settings.
func _refresh_graphics() -> void:
	if _preset_option == null:
		return
	_preset_option.clear()
	for preset in Settings.PRESET_ORDER:
		_preset_option.add_item(Settings.PRESET_LABELS[preset])
	_preset_option.add_item(Settings.PRESET_LABELS["personalizado"])
	var preset_index := Settings.PRESET_ORDER.find(Settings.quality_preset)
	if preset_index < 0:
		preset_index = Settings.PRESET_ORDER.size()
	_preset_option.select(preset_index)
	_preset_desc.text = PRESET_DESCRIPTIONS.get(Settings.quality_preset, "")

	_window_option.select(clampi(_window_mode_index(), 0, 2))
	var resolutions := _resolution_options()
	_resolution_option.clear()
	for res in resolutions:
		_resolution_option.add_item("%d × %d" % [res.x, res.y])
	_resolution_option.select(maxi(resolutions.find(Settings.resolution), 0))
	_vsync_check.set_pressed_no_signal(Settings.vsync)
	_fps_option.select(maxi(FPS_OPTIONS.find(Settings.fps_limit), 0))
	_scale_option.select(maxi(_closest_index(RENDER_SCALES, Settings.render_scale), 0))
	_msaa_option.select(maxi(MSAA_OPTIONS.find(Settings.msaa), 0))
	_shadow_option.select(clampi(Settings.shadow_quality, 0, 4))
	_shadow_distance.set_value_no_signal(Settings.shadow_distance)
	_shadow_distance.editable = Settings.shadow_quality > 0
	_view_distance.set_value_no_signal(Settings.view_distance)
	_vegetation.set_value_no_signal(Settings.vegetation)
	_vegetation_shadows.set_pressed_no_signal(Settings.vegetation_shadows)
	_particles.set_value_no_signal(Settings.particles)
	_ssao_check.set_pressed_no_signal(Settings.ssao)
	_glow_check.set_pressed_no_signal(Settings.glow)
	_fog_check.set_pressed_no_signal(Settings.fog)
	_volumetric_check.set_pressed_no_signal(Settings.volumetric_fog)
	_planar_check.set_pressed_no_signal(Settings.planar_reflections)
	_motion_blur_check.set_pressed_no_signal(Settings.motion_blur)
	_color_grading_check.set_pressed_no_signal(Settings.color_grading)
	_occlusion_check.set_pressed_no_signal(Settings.occlusion_culling)
	_lod_bias_slider.set_value_no_signal(Settings.mesh_lod_bias)
	_dynamic_resolution.set_pressed_no_signal(Settings.dynamic_resolution)
	_smart_performance.set_pressed_no_signal(Settings.smart_performance)
	_target_fps_option.select(maxi(TARGET_FPS_OPTIONS.find(Settings.target_fps), 0))
	_diagnostics_check.set_pressed_no_signal(Settings.show_performance)
	_ui_scale_option.select(maxi(_closest_index(UI_SCALES, Settings.ui_scale), 0))
	_fov_slider.set_value_no_signal(Settings.camera_fov)
	_brightness_slider.set_value_no_signal(Settings.brightness * 100.0)
	_taa_check.set_pressed_no_signal(Settings.taa)
	_reduce_motion_check.set_pressed_no_signal(Settings.reduce_motion)
	if Graphics != null:
		_perf_status.text = Graphics.auto_status()

func _window_mode_index() -> int:
	match Settings.window_mode:
		DisplayServer.WINDOW_MODE_FULLSCREEN: return 1
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN: return 2
	return 0

func _closest_index(values: Array, value: float) -> int:
	var best := 0
	var best_diff := INF
	for i in values.size():
		var diff := absf(float(values[i]) - value)
		if diff < best_diff:
			best_diff = diff
			best = i
	return best

func _resolution_options() -> Array:
	var screen := DisplayServer.screen_get_size()
	var list: Array = []
	for res in RESOLUTIONS:
		if res.x <= screen.x and res.y <= screen.y:
			list.append(res)
	if not list.has(Settings.resolution):
		list.append(Settings.resolution)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	return list

# --- Confirmação de resolução ------------------------------------------------

func _build_confirm_bar(parent: VBoxContainer) -> void:
	_confirm_panel = PanelContainer.new()
	_confirm_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.12, 0.05, 0.98)
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_confirm_panel.add_theme_stylebox_override("panel", style)
	parent.add_child(_confirm_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_confirm_panel.add_child(row)

	_confirm_label = Label.new()
	_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_label.add_theme_font_size_override("font_size", 13)
	row.add_child(_confirm_label)

	var keep := Button.new()
	keep.text = "Manter"
	keep.pressed.connect(_dismiss_confirm)
	row.add_child(keep)

	var revert := Button.new()
	revert.text = "Reverter"
	revert.pressed.connect(_revert_resolution)
	row.add_child(revert)

func _ask_confirm(old_resolution: Vector2i, old_mode: int) -> void:
	_pending_old_resolution = old_resolution
	_pending_old_mode = old_mode
	_confirm_time = 10.0
	_confirm_panel.visible = true

func _dismiss_confirm() -> void:
	_confirm_panel.visible = false
	_confirm_time = 0.0

func _revert_resolution() -> void:
	Settings.set_resolution(_pending_old_resolution)
	Settings.set_window_mode(_pending_old_mode)
	_dismiss_confirm()
	_refresh_graphics()

func _process(delta: float) -> void:
	if _confirm_panel == null or not _confirm_panel.visible:
		return
	_confirm_time -= delta
	if _confirm_time <= 0.0:
		_revert_resolution()
		return
	_confirm_label.text = "Manter estas alterações de tela? Revertendo em %d s…" % int(ceil(_confirm_time))

# --- Controles ---------------------------------------------------------------

func _build_controls_tab() -> void:
	var box := _add_tab("Controles")

	_bind_hint = Label.new()
	_bind_hint.text = "Clique em uma tecla para trocá-la."
	_bind_hint.add_theme_font_size_override("font_size", 13)
	_bind_hint.add_theme_color_override("font_color", DIM)
	box.add_child(_bind_hint)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)

	for action in Settings.ACTIONS:
		var label := Label.new()
		label.text = Settings.ACTIONS[action]
		label.add_theme_font_size_override("font_size", 15)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(label)

		var button := Button.new()
		button.custom_minimum_size = Vector2(170, 32)
		button.pressed.connect(_on_bind_pressed.bind(action))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(button)
		_bind_buttons[action] = button
		if Settings.DEFAULT_MODIFIERS.has(action):
			var modifier := Button.new()
			modifier.custom_minimum_size = Vector2(84, 32)
			modifier.pressed.connect(_on_modifier_pressed.bind(action))
			row.add_child(modifier)
			_modifier_buttons[action] = modifier
		grid.add_child(row)

	_section(box, "MOUSE")
	_sensitivity = _add_slider(box, "Sensibilidade do mouse (×0.001)", 3.0, 0.5, 6.0, 0.25,
		func(value: float) -> void: Settings.set_mouse_sensitivity(value / 1000.0))

	var reset := Button.new()
	reset.text = "Restaurar teclas padrão"
	reset.custom_minimum_size = Vector2(0, 34)
	reset.pressed.connect(func() -> void:
		Settings.reset_bindings()
		_listening = &""
		_refresh_bindings()
		_bind_hint.text = "Teclas restauradas ao padrão.")
	box.add_child(reset)
	_refresh_bindings()

func _on_bind_pressed(action: StringName) -> void:
	_listening = action
	_refresh_bindings()
	_bind_hint.text = "Pressione a nova tecla para «%s». ESC cancela." % Settings.ACTIONS[action]

func _refresh_bindings() -> void:
	for action in _bind_buttons:
		var button: Button = _bind_buttons[action]
		button.text = "Pressione…" if action == _listening else Settings.key_label(action)
	for action in _modifier_buttons:
		var label := Settings.modifier_label(action)
		(_modifier_buttons[action] as Button).text = label if label != "" else "Sem mod."
	if _sensitivity != null:
		_sensitivity.set_value_no_signal(Settings.mouse_sensitivity * 1000.0)

func _on_modifier_pressed(action: StringName) -> void:
	var order: Array = Settings.MODIFIER_ORDER
	var index := order.find(Settings.modifier_for(action))
	var next := int(order[(index + 1) % order.size()]) if index >= 0 else int(order[0])
	Settings.set_modifier(action, next)
	_refresh_bindings()
	_bind_hint.text = "«%s» agora usa %s." % [Settings.ACTIONS[action], Settings.key_label(action)]

func _input(event: InputEvent) -> void:
	if _listening == &"" or not visible:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var key := key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
	if key_event.keycode == KEY_ESCAPE:
		_bind_hint.text = "Troca cancelada."
	elif key != 0:
		var conflict := Settings.action_for_binding(key, Settings.modifier_for(_listening), _listening)
		Settings.set_binding(_listening, key)
		if conflict != &"":
			_bind_hint.text = "«%s» agora usa %s (trocou com «%s»)." % [
				Settings.ACTIONS[_listening], Settings.key_label(_listening), Settings.ACTIONS.get(conflict, conflict)]
		else:
			_bind_hint.text = "«%s» agora usa %s." % [Settings.ACTIONS[_listening], Settings.key_label(_listening)]
	_listening = &""
	_refresh_bindings()
	get_viewport().set_input_as_handled()

# --- Áudio -------------------------------------------------------------------

func _build_audio_tab() -> void:
	var box := _add_tab("Audio")

	_section(box, "MÚSICA DO JOGO")
	_music_slider = _add_slider(box, "Volume da música", Settings.music_volume * 100.0, 0.0, 100.0, 1.0,
		func(value: float) -> void:
			Settings.set_music_volume(value / 100.0)
			_music_value.text = "%d%%" % int(value))
	_music_value = _value_label(box)
	_music_mute = _add_check(box, "Silenciar música", Settings.music_muted,
		func(muted: bool) -> void:
			Settings.set_music_muted(muted)
			_music_slider.editable = not muted)
	_add_button(box, "Ouvir música de exemplo", func() -> void: _preview_audio("Music"))

	_section(box, "ÁUDIO DO JOGO")
	_sfx_slider = _add_slider(box, "Volume dos efeitos sonoros", Settings.sfx_volume * 100.0, 0.0, 100.0, 1.0,
		func(value: float) -> void:
			Settings.set_sfx_volume(value / 100.0)
			_sfx_value.text = "%d%%" % int(value))
	_sfx_value = _value_label(box)
	_sfx_mute = _add_check(box, "Silenciar efeitos", Settings.sfx_muted,
		func(muted: bool) -> void:
			Settings.set_sfx_muted(muted)
			_sfx_slider.editable = not muted)
	_add_button(box, "Ouvir efeito de exemplo", func() -> void: _preview_audio("SFX"))

	var note := Label.new()
	note.text = "Música e efeitos usam barramentos separados (Music e SFX): um slider nunca altera o outro."
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)

	var restore := Button.new()
	restore.text = "Restaurar padrões de áudio"
	restore.custom_minimum_size = Vector2(0, 34)
	restore.pressed.connect(func() -> void:
		Settings.restore_audio_defaults()
		_refresh_audio())
	box.add_child(restore)

	Settings.audio_changed.connect(_refresh_audio)
	_refresh_audio()

func _value_label(box: VBoxContainer) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", ACCENT)
	box.add_child(label)
	return label

func _refresh_audio() -> void:
	if _music_slider == null:
		return
	_music_slider.set_value_no_signal(Settings.music_volume * 100.0)
	_music_slider.editable = not Settings.music_muted
	_music_mute.set_pressed_no_signal(Settings.music_muted)
	_music_value.text = "%d%%" % int(Settings.music_volume * 100.0)
	_sfx_slider.set_value_no_signal(Settings.sfx_volume * 100.0)
	_sfx_slider.editable = not Settings.sfx_muted
	_sfx_mute.set_pressed_no_signal(Settings.sfx_muted)
	_sfx_value.text = "%d%%" % int(Settings.sfx_volume * 100.0)

## Tom curto gerado em memória: pré-visualização real no barramento escolhido.
func _preview_audio(bus: String) -> void:
	var freqs: Array = [523.25, 659.25, 783.99] if bus == "Music" else [880.0, 1174.66]
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.stream = _make_chime(freqs)
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _make_chime(freqs: Array) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.6)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var envelope := exp(-t * 5.5)
		var sample := 0.0
		for freq in freqs:
			sample += sin(TAU * float(freq) * t)
		sample = sample / maxf(float(freqs.size()), 1.0) * 0.4 * envelope
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

# --- Conta -------------------------------------------------------------------

func _build_account_tab() -> void:
	var box := _add_tab("Conta")

	_section(box, "ESTADO DA CONTA")
	_account_status = Label.new()
	_account_status.add_theme_font_size_override("font_size", 17)
	_account_status.add_theme_color_override("font_color", ACCENT)
	_account_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_account_status)

	_account_details = Label.new()
	_account_details.add_theme_font_size_override("font_size", 13)
	_account_details.add_theme_color_override("font_color", DIM)
	_account_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_account_details)

	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 8)
	buttons.add_theme_constant_override("v_separation", 8)
	box.add_child(buttons)

	_account_connect = Button.new()
	_account_connect.text = "Conectar com Google"
	_account_connect.custom_minimum_size = Vector2(190, 36)
	_account_connect.pressed.connect(func() -> void: Account.connect_google())
	buttons.add_child(_account_connect)

	_account_sync = Button.new()
	_account_sync.text = "Sincronizar progresso"
	_account_sync.custom_minimum_size = Vector2(170, 36)
	_account_sync.pressed.connect(func() -> void: Account.sync_now())
	buttons.add_child(_account_sync)

	_account_disconnect = Button.new()
	_account_disconnect.text = "Desconectar Google"
	_account_disconnect.custom_minimum_size = Vector2(170, 36)
	_account_disconnect.pressed.connect(func() -> void: Account.disconnect_google())
	buttons.add_child(_account_disconnect)

	_account_note = Label.new()
	_account_note.add_theme_font_size_override("font_size", 12)
	_account_note.add_theme_color_override("font_color", DIM)
	_account_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_account_note)

	_section(box, "PERFIL LOCAL")
	var name_label := Label.new()
	name_label.text = "Nome do jogador"
	name_label.add_theme_font_size_override("font_size", 14)
	box.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = Settings.player_name
	_name_edit.max_length = 24
	_name_edit.placeholder_text = "Viajante"
	_name_edit.text_submitted.connect(func(_text: String) -> void: Settings.set_player_name(_name_edit.text))
	_name_edit.focus_exited.connect(func() -> void: Settings.set_player_name(_name_edit.text))
	box.add_child(_name_edit)

	_conflict_dialog = ConfirmationDialog.new()
	_conflict_dialog.title = "Conflito de progresso"
	_conflict_dialog.dialog_text = "Existe um progresso mais novo na nuvem do que neste computador."
	_conflict_dialog.ok_button_text = "Usar nuvem"
	_conflict_dialog.cancel_button_text = "Manter local"
	_conflict_dialog.confirmed.connect(func() -> void: Account.resolve_sync_conflict(true))
	_conflict_dialog.canceled.connect(func() -> void: Account.resolve_sync_conflict(false))
	add_child(_conflict_dialog)

	Account.state_changed.connect(_refresh_account)
	Account.profile_changed.connect(_refresh_account)
	Account.sync_state_changed.connect(func(_message: String) -> void: _refresh_account())
	Account.sync_conflict.connect(func(_info: String) -> void:
		_conflict_dialog.dialog_text = _info
		_conflict_dialog.popup_centered())
	_refresh_account()

func _refresh_account() -> void:
	if _account_status == null:
		return
	var signed := Account.is_signed_in()
	_account_status.text = Account.status_text()
	if signed:
		var profile: Dictionary = Account.profile
		_account_details.text = "Nome: %s\nE-mail: %s\nID da conta: %s\nÚltima sincronização: %s" % [
			str(profile.get("name", "—")),
			str(profile.get("email", "não autorizado")),
			str(profile.get("sub", "—")),
			Account.last_sync_text()]
	else:
		_account_details.text = "Nenhuma conta Google conectada.\nSincronização: %s" % Account.sync_summary()
	_account_connect.visible = not signed
	_account_disconnect.visible = signed
	_account_sync.visible = signed and Account.backend_configured()
	_account_note.text = "O Google é usado apenas para autenticar (OpenID Connect). O jogo não acessa arquivos, contatos ou mensagens da sua conta. " \
		+ ("Servidor de nuvem: configurado." if Account.backend_configured() else "Servidor de nuvem: não configurado (salvamento local apenas).")

# --- Widgets auxiliares ------------------------------------------------------

func _add_option(box: VBoxContainer, text: String, items: Array, selected: int,
		callback: Callable) -> OptionButton:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	box.add_child(label)
	var option := OptionButton.new()
	for item in items:
		option.add_item(String(item))
	if items.size() > 0:
		option.select(clampi(selected, 0, items.size() - 1))
	option.item_selected.connect(callback)
	box.add_child(option)
	return option

func _add_check(box: VBoxContainer, text: String, value: bool, callback: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = value
	check.toggled.connect(callback)
	box.add_child(check)
	return check

func _add_slider(box: VBoxContainer, text: String, value: float, min_value: float,
		max_value: float, step: float, callback: Callable) -> HSlider:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	box.add_child(label)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = clampf(value, min_value, max_value)
	slider.custom_minimum_size = Vector2(0, 24)
	slider.value_changed.connect(func(new_value: float) -> void: callback.call(new_value))
	box.add_child(slider)
	return slider

func _add_button(box: VBoxContainer, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 32)
	button.pressed.connect(callback)
	box.add_child(button)
	return button

# --- Abrir/atualizar ---------------------------------------------------------

## Sincroniza o painel com os autoloads (chamado ao abrir).
func refresh() -> void:
	if _tabs == null:
		return
	_listening = &""
	_refresh_bindings()
	if _bind_hint != null:
		_bind_hint.text = "Clique em uma tecla para trocá-la."
	if _name_edit != null:
		_name_edit.text = Settings.player_name
	_refresh_graphics()
	_refresh_audio()
	_refresh_account()
	if _back_button != null:
		_back_button.grab_focus()

## Salva o nome digitado caso o campo ainda esteja com foco ao fechar.
func commit() -> void:
	if _name_edit != null:
		Settings.set_player_name(_name_edit.text)
