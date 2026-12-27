extends CanvasLayer
## Janela do jogador (tecla Q), com as abas PERSONAGEM e INVENTÁRIO.
##
## É o casco da interface: cabeçalho, navegação, moldura e abertura/fechamento.
## O conteúdo de cada aba fica em CharacterTab e InventoryTab, que compartilham
## o mesmo PlayerProfile (fonte única de atributos, equipamentos e itens).

const PANEL_SIZE := Vector2(1060, 644)

## Emitidos quando equipamento, atributos ou mochila mudam (para salvar e
## sincronizar o combate no WorldRoot).
signal equipment_changed
signal inventory_changed
signal panel_closed

var profile: PlayerProfile
var player: Node3D

var _root: Control
var _panel: PanelContainer
var _character_tab: CharacterTab
var _inventory_tab: InventoryTab
var _tab_buttons: Array = []
var _active_tab := 0
var _subtitle_label: Label
var _level_pill_label: Label
var _was_captured := false

func setup(p_profile: PlayerProfile, p_player: Node3D = null) -> void:
	profile = p_profile
	player = p_player
	_build_ui()
	_character_tab.setup(profile)
	_inventory_tab.setup(profile)
	_character_tab.equipment_changed.connect(_on_character_equipment_changed)
	_inventory_tab.equipment_changed.connect(_on_inventory_equipment_changed)
	_inventory_tab.inventory_changed.connect(_on_inventory_items_changed)
	_set_tab(0)
	_refresh_header()

# --- Construção --------------------------------------------------------------

func _build_ui() -> void:
	add_to_group("modal_ui")
	layer = 6

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	_panel = panel
	panel.custom_minimum_size = PANEL_SIZE
	var panel_style := AethraTheme.panel_box(AethraTheme.BG_PANEL, AethraTheme.GOLD_DIM, 14, 2)
	# Margem zerada no PanelContainer para que a textura e a moldura ornamental
	# acompanhem a borda externa real; o conteúdo recebe margem própria interna.
	panel_style.content_margin_left = 0
	panel_style.content_margin_right = 0
	panel_style.content_margin_top = 0
	panel_style.content_margin_bottom = 0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var texture := PanelTexture.new()
	texture.set_anchors_preset(Control.PRESET_FULL_RECT)
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(texture)

	var inner_margin := MarginContainer.new()
	inner_margin.add_theme_constant_override("margin_left", 24)
	inner_margin.add_theme_constant_override("margin_right", 24)
	inner_margin.add_theme_constant_override("margin_top", 20)
	inner_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(inner_margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	inner_margin.add_child(vb)

	_build_header(vb)
	_build_tabs(vb)

	var content := Control.new()
	content.custom_minimum_size = Vector2(0, 488)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(content)

	_character_tab = CharacterTab.new()
	_character_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_child(_character_tab)

	_inventory_tab = InventoryTab.new()
	_inventory_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_child(_inventory_tab)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	vb.add_child(footer)
	var footer_hint := AethraTheme.dim("Q ou Esc para fechar  ·  alterne as abas pelo topo", 11)
	footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footer_hint)
	footer.add_child(AethraTheme.label("REINO DE AETHRA", 10, Color(AethraTheme.GOLD_DIM, 0.9)))

	var ornament := OrnamentFrame.new()
	ornament.set_anchors_preset(Control.PRESET_FULL_RECT)
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(ornament)

func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	parent.add_child(header)

	var emblem := AethraTheme.label("◆", 26, AethraTheme.GOLD)
	emblem.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(emblem)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", -2)
	header.add_child(title_col)

	var title := AethraTheme.label("FICHA DO PERSONAGEM", 21, AethraTheme.GOLD_BRIGHT)
	title_col.add_child(title)

	_subtitle_label = AethraTheme.dim("Reino de Aethra · Viajante", 11)
	title_col.add_child(_subtitle_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var level_pill := PanelContainer.new()
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(AethraTheme.GOLD, 0.12)
	pill_style.border_color = Color(AethraTheme.GOLD, 0.6)
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(10)
	pill_style.content_margin_left = 12
	pill_style.content_margin_right = 12
	pill_style.content_margin_top = 4
	pill_style.content_margin_bottom = 4
	level_pill.add_theme_stylebox_override("panel", pill_style)
	_level_pill_label = AethraTheme.label("NÍVEL 1", 12, AethraTheme.GOLD_BRIGHT)
	level_pill.add_child(_level_pill_label)
	header.add_child(level_pill)

	if OS.is_debug_build():
		var debug := Button.new()
		debug.text = "+5 níveis"
		debug.tooltip_text = "Avança 5 níveis para testar classe e subclasse."
		_style_small_button(debug)
		debug.pressed.connect(_on_debug_levels)
		header.add_child(debug)

	var close := Button.new()
	close.text = "Fechar"
	close.tooltip_text = "Fecha a ficha (%s)." % Settings.key_label(&"profile")
	_style_small_button(close)
	close.pressed.connect(_close)
	header.add_child(close)

func _build_tabs(parent: VBoxContainer) -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	parent.add_child(tabs)
	_tab_buttons.append(_make_tab("PERSONAGEM", 0))
	_tab_buttons.append(_make_tab("INVENTÁRIO", 1))
	for button in _tab_buttons:
		tabs.add_child(button)
	var line := AethraTheme.divider()
	parent.add_child(line)

func _make_tab(text: String, index: int) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(_set_tab.bind(index))
	return button

func _style_small_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_stylebox_override("normal", AethraTheme.button_box())
	button.add_theme_stylebox_override("hover", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD))
	button.add_theme_stylebox_override("pressed", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD_BRIGHT))
	button.add_theme_color_override("font_color", AethraTheme.TEXT_DIM)

# --- Abas --------------------------------------------------------------------

func _set_tab(index: int) -> void:
	_active_tab = index
	if _root != null and _root.visible:
		Sfx.play("ui_tab")
	_character_tab.visible = index == 0
	_inventory_tab.visible = index == 1
	for i in _tab_buttons.size():
		var button: Button = _tab_buttons[i]
		var active := i == index
		button.add_theme_stylebox_override("normal", AethraTheme.tab_box(active))
		button.add_theme_stylebox_override("hover", AethraTheme.tab_box(active))
		button.add_theme_stylebox_override("pressed", AethraTheme.tab_box(true))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_color_override("font_color",
			AethraTheme.GOLD_BRIGHT if active else AethraTheme.TEXT_DIM)
		button.add_theme_color_override("font_hover_color", AethraTheme.GOLD_BRIGHT)
	if index == 1:
		_inventory_tab.refresh()

# --- Atualização -------------------------------------------------------------

func _refresh_header() -> void:
	if profile == null:
		return
	_subtitle_label.text = "Reino de Aethra · %s · %s" % [profile.player_name, profile.race_title()]
	_level_pill_label.text = "NÍVEL %d" % profile.level

func _refresh_all() -> void:
	_refresh_header()
	_character_tab.refresh()
	_inventory_tab.refresh()

func _on_character_equipment_changed() -> void:
	_inventory_tab.refresh()
	_refresh_header()
	equipment_changed.emit()

func _on_inventory_equipment_changed() -> void:
	_character_tab.refresh()
	_refresh_header()
	equipment_changed.emit()

func _on_inventory_items_changed() -> void:
	_character_tab.refresh()
	_refresh_header()
	inventory_changed.emit()

func _on_debug_levels() -> void:
	for i in 5:
		profile.add_xp(profile.xp_to_next())
	_refresh_all()

# --- Abrir e fechar ----------------------------------------------------------

func toggle() -> void:
	if _root.visible:
		_close()
	else:
		_open()

func is_open() -> bool:
	return _root != null and _root.visible

func _open() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root.visible = true
	Sfx.play("book_open")
	if profile != null:
		profile.player_name = Settings.player_name
	_refresh_all()
	_character_tab.build_portrait()

func _close() -> void:
	_root.visible = false
	Sfx.play("book_close")
	_character_tab.clear_portrait()
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	panel_closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.is_action_pressed("profile"):
		toggle()
		get_viewport().set_input_as_handled()
	elif key.is_action_pressed("inventory"):
		if _root.visible and _active_tab == 1:
			_close()
		else:
			if not _root.visible:
				_open()
			_set_tab(1)
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and _root.visible:
		_close()
		get_viewport().set_input_as_handled()

# --- Decoração ---------------------------------------------------------------

## Textura discreta: linhas finas e um brilho suave no topo do painel.
class PanelTexture extends Control:
	func _draw() -> void:
		var line_color := Color(AethraTheme.AZURE, 0.018)
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), line_color, 1.0)
			y += 4.0
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 2)), Color(AethraTheme.GOLD, 0.35))

## Cantos ornamentais dourados e moldura interna discreta.
class OrnamentFrame extends Control:
	func _draw() -> void:
		var color := Color(AethraTheme.GOLD, 0.55)
		var inset := 5.0
		var corner := 22.0
		var width := 1.5
		var rect := Rect2(Vector2(inset, inset), size - Vector2(inset * 2, inset * 2))
		if rect.size.x <= 0 or rect.size.y <= 0:
			return
		var top_left := rect.position
		var top_right := Vector2(rect.end.x, rect.position.y)
		var bottom_left := Vector2(rect.position.x, rect.end.y)
		var bottom_right := rect.end
		for point in [top_left, top_right, bottom_left, bottom_right]:
			_diamond(point, 3.0, color)
		draw_line(top_left, top_left + Vector2(corner, 0), color, width)
		draw_line(top_left, top_left + Vector2(0, corner), color, width)
		draw_line(top_right, top_right - Vector2(corner, 0), color, width)
		draw_line(top_right, top_right + Vector2(0, corner), color, width)
		draw_line(bottom_left, bottom_left + Vector2(corner, 0), color, width)
		draw_line(bottom_left, bottom_left - Vector2(0, corner), color, width)
		draw_line(bottom_right, bottom_right - Vector2(corner, 0), color, width)
		draw_line(bottom_right, bottom_right - Vector2(0, corner), color, width)
		var inner := Rect2(rect.position + Vector2(9, 9), rect.size - Vector2(18, 18))
		draw_rect(inner, Color(AethraTheme.AZURE_DIM, 0.18), false, 1.0)

	func _diamond(center: Vector2, radius: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -radius), center + Vector2(radius, 0),
			center + Vector2(0, radius), center + Vector2(-radius, 0),
		]), color)
