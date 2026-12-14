class_name LakeFerry
extends CanvasLayer
## Sistema de travessia de balsa entre os 4 Cais do Lago Central e a Ilha de Aethra:
## - Mostra prompt discreto [E] ao se aproximar de qualquer píer (<= 15 m)
## - Abre seletor estilizado (clique ou teclas 1–4) com distância até cada destino
## - Faz transição suave com fade e garante carregamento do chunk antes do desembarque.

signal ferry_traveled(destination_name: String)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const INTERACT_RADIUS := 15.0

var player: Node3D
var chunk_manager: ChunkManager
var stops: Array[Dictionary] = []

var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _modal_title: Label
var _dest_box: VBoxContainer
var _fade_rect: ColorRect

var _near_stop: Dictionary = {}
var _current_destinations: Array[Dictionary] = []
var _was_captured: bool = false
var _traveling: bool = false
var _check_timer: float = 0.0

func setup(p_player: Node3D, p_chunks: ChunkManager, p_stops: Array[Dictionary]) -> void:
	player = p_player
	chunk_manager = p_chunks
	stops = p_stops
	add_to_group("modal_ui")
	layer = 12
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _build_ui() -> void:
	# Prompt discreto na parte inferior central ao se aproximar de um cais.
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -220
	_prompt_panel.offset_right = 220
	_prompt_panel.offset_top = -176
	_prompt_panel.offset_bottom = -142
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.036, 0.060, 0.88), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_child(_prompt_label)

	# Modal de seleção de destino da balsa.
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.022, 0.038, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	_modal_title = AETHRA_THEME.label("⚓ Balsa do Lago de Aethra", 18, AETHRA_THEME.GOLD_BRIGHT)
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_title)

	var sub := AETHRA_THEME.dim("Escolha o cais de destino (clique ou teclas 1–4):", 12)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	vb.add_child(AETHRA_THEME.divider())

	_dest_box = VBoxContainer.new()
	_dest_box.add_theme_constant_override("separation", 6)
	vb.add_child(_dest_box)

	var btn_cancel := Button.new()
	btn_cancel.text = "Cancelar (ESC)"
	btn_cancel.focus_mode = Control.FOCUS_NONE
	btn_cancel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_cancel.add_theme_font_size_override("font_size", 12)
	btn_cancel.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	btn_cancel.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	btn_cancel.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 6))
	btn_cancel.pressed.connect(_close_menu)
	vb.add_child(btn_cancel)

	# Cortina suave de fade para a travessia.
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.015, 0.028, 0.052, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	add_child(_fade_rect)

func _process(delta: float) -> void:
	if player == null or stops.is_empty() or _traveling:
		return
	_check_timer += delta
	if _check_timer < 0.18:
		return
	_check_timer = 0.0

	var p := player.global_position
	var best: Dictionary = {}
	var best_d := INTERACT_RADIUS
	for st in stops:
		var spos: Vector3 = st["pos"]
		var d := Vector2(p.x - spos.x, p.z - spos.z).length()
		if d < best_d and absf(p.y - spos.y) < 8.0:
			best_d = d
			best = st

	_near_stop = best
	if _prompt_panel != null:
		var show_p := (not _near_stop.is_empty()) and (not is_open())
		_prompt_panel.visible = show_p
		if show_p:
			_prompt_label.text = "[E] Balsa de Aethra  ·  Embarcar em %s" % String(_near_stop["nome"])

func _unhandled_input(event: InputEvent) -> void:
	if _traveling or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_menu()
			get_viewport().set_input_as_handled()
			return
		var num_idx := -1
		match ke.keycode:
			KEY_1, KEY_KP_1: num_idx = 0
			KEY_2, KEY_KP_2: num_idx = 1
			KEY_3, KEY_KP_3: num_idx = 2
			KEY_4, KEY_KP_4: num_idx = 3
		if num_idx >= 0 and num_idx < _current_destinations.size():
			_sail_to(_current_destinations[num_idx])
			get_viewport().set_input_as_handled()
			return
	elif ke.keycode == KEY_E and not _near_stop.is_empty():
		_open_menu()
		get_viewport().set_input_as_handled()

func _open_menu() -> void:
	if _near_stop.is_empty():
		return
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	_modal_title.text = "⚓ Balsa · %s" % String(_near_stop["nome"])

	for child in _dest_box.get_children():
		child.queue_free()
	_current_destinations.clear()

	var cur_id := String(_near_stop["id"])
	var cur_pos: Vector3 = _near_stop["pos"]
	var idx := 1
	for st in stops:
		if String(st["id"]) == cur_id:
			continue
		_current_destinations.append(st)
		var spos: Vector3 = st["pos"]
		var dist := Vector2(cur_pos.x - spos.x, cur_pos.z - spos.z).length()
		var col: Color = st.get("color", AETHRA_THEME.GOLD) as Color
		var btn := Button.new()
		btn.text = "[%d]  %s  —  %s  (%.0f m)" % [idx, String(st["nome"]), String(st["regiao"]), dist]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", col.lightened(0.22))
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.55), 8))
		btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
		btn.pressed.connect(_sail_to.bind(st))
		_dest_box.add_child(btn)
		idx += 1

	_modal_root.visible = true

func _close_menu() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _sail_to(dest: Dictionary) -> void:
	if _traveling or player == null:
		return
	_traveling = true
	_modal_root.visible = false
	_prompt_panel.visible = false

	var dest_pos: Vector3 = dest["pos"]
	var dest_name: String = String(dest["nome"])

	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.92, 0.24)
	tw.tween_callback(func() -> void:
		if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
			chunk_manager.ensure_chunk_loaded(dest_pos.x, dest_pos.z)
		if player != null and is_instance_valid(player):
			player.global_position = dest_pos + Vector3(0.0, 1.15, 0.0)
			if player is CharacterBody3D:
				(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.10)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.30)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_traveling = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		ferry_traveled.emit(dest_name)
	)
