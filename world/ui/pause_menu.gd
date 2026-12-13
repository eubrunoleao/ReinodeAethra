extends CanvasLayer
## Menu de pausa aberto com ESC: sobreposição escura com Continuar,
## Configurações e Sair do Jogo. Enquanto aberto, a árvore fica pausada.
##
## A configuração em si mora em settings_menu.gd; este script só cuida da
## navegação, da pausa e da captura do mouse.

signal closed

const SettingsMenu := preload("res://world/ui/settings_menu.gd")

const ACCENT := Color(0.52, 0.72, 1.0)
const GOLD := Color(0.83, 0.72, 0.45)
const TEXT_DIM := Color(0.68, 0.74, 0.84)

var _root: Control
var _panel: PanelContainer
var _main_box: VBoxContainer
var _settings
var _continue_button: Button
var _quit_dialog: ConfirmationDialog
var _was_captured := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build_ui()
	get_viewport().size_changed.connect(_layout_panel)
	Settings.graphics_changed.connect(func() -> void: _layout_panel.call_deferred())
	_layout_panel()

## O painel acompanha a resolução efetiva: com escala de interface de 150% a
## área útil diminui, e o painel nunca deve ficar maior que a tela.
func _layout_panel() -> void:
	if _panel == null:
		return
	var available := get_viewport().get_visible_rect().size
	var width := minf(820.0, maxf(available.x - 48.0, 360.0))
	var height := minf(600.0, maxf(available.y - 48.0, 280.0))
	_panel.custom_minimum_size = Vector2(width, height)

func is_open() -> bool:
	return _root != null and _root.visible

# --- Construção da interface -------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.04, 0.80)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	_panel = panel

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	margin.add_child(stack)

	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 12)
	_main_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_main_box)
	_build_main(_main_box)

	_settings = SettingsMenu.new()
	_settings.visible = false
	_settings.back_requested.connect(_show_main)
	stack.add_child(_settings)

	_quit_dialog = ConfirmationDialog.new()
	_quit_dialog.title = "Sair do Jogo"
	_quit_dialog.dialog_text = "Deseja realmente sair de Aethra?"
	_quit_dialog.ok_button_text = "Sair"
	_quit_dialog.cancel_button_text = "Cancelar"
	_quit_dialog.confirmed.connect(func() -> void: get_tree().quit())
	add_child(_quit_dialog)

func _build_main(box: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "AETHRA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", GOLD)
	box.add_child(title)

	var pause := Label.new()
	pause.text = "PAUSA"
	pause.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause.add_theme_font_size_override("font_size", 40)
	box.add_child(pause)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	box.add_child(spacer)

	_continue_button = _add_button(box, "Continuar", close)
	_add_button(box, "Configurações", _show_settings)
	_add_button(box, "Sair do Jogo", _ask_quit)

	var hint := Label.new()
	hint.text = "ESC para voltar ao jogo"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", TEXT_DIM)
	box.add_child(hint)

func _add_button(box: VBoxContainer, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _button_style(Color(0.08, 0.11, 0.18, 0.95), Color(0.25, 0.38, 0.6, 0.75)))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.12, 0.17, 0.28, 0.98), ACCENT))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.16, 0.23, 0.38, 1.0), ACCENT))
	button.add_theme_stylebox_override("focus", _button_style(Color(0.0, 0.0, 0.0, 0.0), ACCENT))
	button.add_theme_color_override("font_color", Color(0.85, 0.89, 0.96))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.pressed.connect(callback)
	box.add_child(button)
	return button

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.06, 0.11, 0.98)
	style.border_color = Color(0.28, 0.42, 0.68, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	return style

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

# --- Navegação ---------------------------------------------------------------

func open() -> void:
	if _root.visible:
		return
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root.visible = true
	Sfx.play("ui_tab")
	get_tree().paused = true
	_show_main()

func close() -> void:
	if _settings != null:
		_settings.commit()
	_root.visible = false
	Sfx.play("ui_tab")
	get_tree().paused = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func _show_main() -> void:
	_main_box.visible = true
	_settings.visible = false
	if _continue_button != null:
		_continue_button.grab_focus()

func _show_settings() -> void:
	_main_box.visible = false
	_settings.visible = true
	_settings.refresh()

func _ask_quit() -> void:
	_quit_dialog.popup_centered()

# --- Entrada -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	if _quit_dialog.visible:
		return
	if not _root.visible and _other_overlay_open():
		return
	if not _root.visible:
		open()
	elif _settings.visible:
		_show_main()
	else:
		close()
	get_viewport().set_input_as_handled()

## Outra tela (ex.: ficha do jogador) está aberta? Nesse caso ela mesma
## trata o ESC, e o menu de pausa não abre por cima.
func _other_overlay_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.is_open()):
			return true
	return false
