class_name TravelerCamp
extends Node3D
## Acampamento Portátil de Viajante (tecla [K]):
## - Permite montar uma fogueira + saco de dormir em qualquer área aberta fora das cidades
## - Interagir com [E] restaura 100% de Vida e Mana e permite avançar o horário
##   (amanhecer 06:00 ou anoitecer 20:30) com transição suave.

signal status_message(text: String)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

var world_map: WorldMap
var player: Node3D
var fighter: Fighter
var atmosphere

var _camp_node: Node3D
var _camp_pos: Vector3 = Vector3.ZERO
var _has_camp: bool = false
var _cooldown: float = 0.0
var _near_camp: bool = false
var _was_captured: bool = false
var _resting: bool = false
var _check_timer: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _fade_rect: ColorRect

func setup(p_map: WorldMap, p_player: Node3D, p_fighter: Fighter, p_atmo) -> void:
	world_map = p_map
	player = p_player
	fighter = p_fighter
	atmosphere = p_atmo
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _build_ui() -> void:
	add_to_group("modal_ui")
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -210; _prompt_panel.offset_right = 210
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.032, 0.028, 0.022, 0.88), Color(1.0, 0.62, 0.24), 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("[E] Fogueira de Viajante · Descansar e Passar Tempo", 13, Color(1.0, 0.88, 0.56))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.018, 0.028, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.65, 0.28), 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := AETHRA_THEME.label("🔥 Acampamento de Viajante", 18, Color(1.0, 0.88, 0.52))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	vb.add_child(AETHRA_THEME.divider())

	_add_opt(vb, "[1] Descansar e Curar (100% Vida e Mana)", Color(0.45, 0.96, 0.65), _rest_heal_only)
	_add_opt(vb, "[2] Dormir até o Amanhecer (06:00)", Color(1.0, 0.88, 0.45), _rest_until.bind(0.255, "Amanhecer (06:00)"))
	_add_opt(vb, "[3] Descansar até o Anoitecer (20:30)", Color(0.62, 0.80, 1.0), _rest_until.bind(0.855, "Noite (20:30)"))
	_add_opt(vb, "[4] Recolher Fogueira", AETHRA_THEME.TEXT_DIM, _pack_camp)

	var cancel := Button.new()
	cancel.text = "Fechar (ESC)"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 12)
	cancel.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	cancel.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	cancel.pressed.connect(_close_menu)
	vb.add_child(cancel)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.01, 0.012, 0.02, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

func _add_opt(parent: VBoxContainer, txt: String, col: Color, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.50), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	parent.add_child(b)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
	if not _has_camp or player == null:
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return
	_check_timer += delta
	if _check_timer < 0.20:
		return
	_check_timer = 0.0
	_near_camp = player.global_position.distance_to(_camp_pos) <= 6.2
	if _prompt_panel != null:
		_prompt_panel.visible = _near_camp and not is_open() and not _resting

func _unhandled_input(event: InputEvent) -> void:
	if _resting or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if is_open():
		match ke.keycode:
			KEY_ESCAPE:
				_close_menu()
			KEY_1, KEY_KP_1:
				_rest_heal_only()
			KEY_2, KEY_KP_2:
				_rest_until(0.255, "Amanhecer (06:00)")
			KEY_3, KEY_KP_3:
				_rest_until(0.855, "Noite (20:30)")
			KEY_4, KEY_KP_4:
				_pack_camp()
			_:
				return
		get_viewport().set_input_as_handled()
		return

	if ke.keycode == KEY_K:
		_pitch_camp()
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E and _near_camp:
		_open_menu()
		get_viewport().set_input_as_handled()

func _pitch_camp() -> void:
	if player == null or world_map == null:
		return
	if _cooldown > 0.0:
		status_message.emit("Aguarde %.0f s para montar outro acampamento." % _cooldown)
		return
	if bool(player.get("sailing")):
		status_message.emit("Não é possível acender fogueira no barco!")
		return
	var p := player.global_position
	var fwd := Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
	var dir_any = player.get("facing_dir")
	if dir_any is Vector3 and (dir_any as Vector3).length_squared() > 0.01:
		fwd = (dir_any as Vector3).normalized()
	var spot := Vector2(p.x + fwd.x * 2.6, p.z + fwd.z * 2.6)
	if world_map.is_in_settlement(spot.x, spot.y):
		status_message.emit("Você já está dentro de um assentamento (Zona Segura).")
		return
	if world_map.get_water_level(spot.x, spot.y) != -INF or world_map.get_magma_level(spot.x, spot.y) != -INF:
		status_message.emit("Procure terra firme para montar o acampamento.")
		return

	var gh := world_map.get_height(spot.x, spot.y)
	_clear_camp_visual()
	_camp_pos = Vector3(spot.x, gh, spot.y)
	_camp_node = _build_camp_visual(_camp_pos)
	add_child(_camp_node)
	_has_camp = true
	_cooldown = 6.0
	status_message.emit("Fogueira de Viajante montada! Pressione [E] perto para descansar ou passar o tempo.")

func _pack_camp() -> void:
	_close_menu()
	_clear_camp_visual()
	_has_camp = false
	_near_camp = false
	status_message.emit("Acampamento recolhido.")

func _clear_camp_visual() -> void:
	if _camp_node != null and is_instance_valid(_camp_node):
		_camp_node.queue_free()
	_camp_node = null

func _open_menu() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	_modal_root.visible = true

func _close_menu() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _heal_player() -> void:
	if fighter != null and not fighter.dead:
		fighter.heal(fighter.max_health)
		fighter.restore_mana(fighter.max_mana)
		fighter.posture = fighter.max_posture
		fighter.posture_changed.emit(fighter.posture, fighter.max_posture)

func _rest_heal_only() -> void:
	_close_menu()
	_heal_player()
	status_message.emit("Você descansou junto à fogueira! Vida e Mana restauradas.")

func _rest_until(target_tod: float, label_txt: String) -> void:
	_resting = true
	_modal_root.visible = false
	_prompt_panel.visible = false
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.96, 0.30)
	tw.tween_callback(func() -> void:
		_heal_player()
		if atmosphere != null:
			atmosphere.time_of_day = target_tod
	)
	tw.tween_interval(0.18)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.38)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_resting = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		status_message.emit("Tempo avançado até: %s · Vida e Mana restauradas!" % label_txt)
	)

func _build_camp_visual(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "FogueiraViajante"
	root.position = pos

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#5d6066"); stone_mat.roughness = 0.92
	for i in 8:
		var a := TAU * float(i) / 8.0
		var st_mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.20; sm.height = 0.24; sm.radial_segments = 6; sm.rings = 4
		st_mi.mesh = sm; st_mi.material_override = stone_mat
		st_mi.position = Vector3(cos(a) * 0.72, 0.10, sin(a) * 0.72)
		st_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(st_mi)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#4d311a"); wood_mat.roughness = 0.92
	for k in 3:
		var lg := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = 0.08; cm.bottom_radius = 0.09; cm.height = 1.05; cm.radial_segments = 6
		lg.mesh = cm; lg.material_override = wood_mat
		lg.rotation = Vector3(0.45, float(k) * (TAU / 3.0), 0.0)
		lg.position.y = 0.18
		lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lg)

	# Chama central + brasas.
	var flame := MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.28; sp.height = 0.55; sp.radial_segments = 8; sp.rings = 5
	flame.mesh = sp
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.62, 0.16)
	fmat.emission_enabled = true; fmat.emission = Color(1.0, 0.48, 0.10); fmat.emission_energy_multiplier = 3.5
	flame.material_override = fmat
	flame.position.y = 0.32
	root.add_child(flame)

	# Saco de dormir acolhedor ao lado da fogueira.
	var bed_mat := StandardMaterial3D.new()
	bed_mat.albedo_color = Color("#34527a"); bed_mat.roughness = 0.90
	var bed := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.85, 0.16, 1.95)
	bed.mesh = bm; bed.material_override = bed_mat
	bed.position = Vector3(1.55, 0.08, 0.2)
	bed.rotation.y = 0.22
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bed)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.64, 0.24)
	lt.light_energy = 2.4; lt.omni_range = 18.0; lt.shadow_enabled = false
	lt.position.y = 1.15
	lt.set_meta("base_energy", 2.4); lt.set_meta("day_ratio", 0.40); lt.set_meta("flicker", 0.14)
	lt.add_to_group("night_light")
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "🔥 Fogueira de Viajante [E]"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 4
	lbl.modulate = Color(1.0, 0.88, 0.52)
	lbl.position.y = 1.65
	lbl.visibility_range_end = 36.0
	root.add_child(lbl)
	return root
