class_name TravelerCamp
extends Node3D
## Acampamento Portátil de Viajante (tecla [K]):
## - Permite montar uma fogueira + saco de dormir em qualquer área aberta fora das cidades
## - Interagir com [E] restaura 100% de Vida e Mana e permite avançar o horário
##   (amanhecer 06:00 ou anoitecer 20:30) com transição suave.

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

var world_map: WorldMap
var player: Node3D
var fighter: Fighter
var atmosphere
var profile: PlayerProfile
var combat_controller: CombatController

var _camp_node: Node3D
var _camp_pos: Vector3 = Vector3.ZERO
var _has_camp: bool = false
var _cooldown: float = 0.0
var _near_camp: bool = false
var _was_captured: bool = false
var _resting: bool = false
var _check_timer: float = 0.0

# Buff culinário ativo (peixe assado / banquete real / caldo de ervas / elixir dourado).
var _buff_time: float = 0.0
var _buff_label_txt: String = ""
var _buff_regen: float = 0.0
var _buff_mana_regen: float = 0.0
var _buff_panel: PanelContainer
var _buff_hud_label: Label
var _cook_fish_btn: Button
var _cook_feast_btn: Button
var _cook_broth_btn: Button
var _cook_elixir_btn: Button

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _fade_rect: ColorRect

func setup(p_map: WorldMap, p_player: Node3D, p_fighter: Fighter, p_atmo,
		p_profile: PlayerProfile = null, p_combat: CombatController = null) -> void:
	world_map = p_map
	player = p_player
	fighter = p_fighter
	atmosphere = p_atmo
	profile = p_profile
	combat_controller = p_combat
	_build_ui()

func has_active_camp() -> bool:
	return _has_camp

func get_camp_pos() -> Vector3:
	return _camp_pos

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
	vb.add_child(AETHRA_THEME.divider())
	_cook_fish_btn = _add_opt(vb, "[5] 🍖 Assar Peixe (+15% Ataque e Vel · 3 min)", Color(1.0, 0.78, 0.38), _cook_fish)
	_cook_feast_btn = _add_opt(vb, "[6] 🍲 Banquete Real (+25% Ataque/Vel + Regen · 5 min)", Color(1.0, 0.90, 0.42), _cook_feast)
	_cook_broth_btn = _add_opt(vb, "[7] 🍵 Caldo de Ervas & Rocha (+30% Def · +35% Postura · 6 min)", Color(0.55, 0.96, 0.64), _cook_herb_broth)
	_cook_elixir_btn = _add_opt(vb, "[8] ✨ Elixir Dourado (+30% HP Máx · Regen Mana · +20% Atq · 6 min)", Color(0.66, 0.88, 1.0), _cook_golden_elixir)
	_add_opt(vb, "🍳 Abrir Livro de Culinária Avançada [O] (6 Pratos & Buffs)", Color(1.0, 0.86, 0.36), _open_advanced_cooking)
	vb.add_child(AETHRA_THEME.divider())
	_add_opt(vb, "[4] Recolher Fogueira", AETHRA_THEME.TEXT_DIM, _pack_camp)

	var cancel := Button.new()
	cancel.text = "Fechar (ESC)"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 12)
	cancel.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	cancel.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	cancel.pressed.connect(_close_menu)
	vb.add_child(cancel)

	# Pill discreto no canto superior direito mostrando o buff culinário ativo.
	_buff_panel = PanelContainer.new()
	_buff_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_buff_panel.offset_left = -280; _buff_panel.offset_right = -14
	_buff_panel.offset_top = 14; _buff_panel.offset_bottom = 44
	_buff_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.03, 0.02, 0.82), Color(1.0, 0.72, 0.28), 8, 1))
	_buff_panel.visible = false
	_ui_layer.add_child(_buff_panel)

	_buff_hud_label = AETHRA_THEME.label("", 11, Color(1.0, 0.90, 0.56))
	_buff_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buff_panel.add_child(_buff_hud_label)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.01, 0.012, 0.02, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

func _add_opt(parent: VBoxContainer, txt: String, col: Color, cb: Callable) -> Button:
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
	return b

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
	if _buff_time > 0.0:
		_buff_time = maxf(_buff_time - delta, 0.0)
		if fighter != null and not fighter.dead:
			if _buff_regen > 0.0 and fighter.health < fighter.max_health:
				fighter.heal(_buff_regen * delta)
			if _buff_mana_regen > 0.0 and fighter.mana < fighter.max_mana:
				fighter.restore_mana(_buff_mana_regen * delta)
		if _buff_panel != null:
			_buff_panel.visible = true
			var mins := int(_buff_time) / 60
			var secs := int(_buff_time) % 60
			_buff_hud_label.text = "%s (%d:%02d)" % [_buff_label_txt, mins, secs]
		if _buff_time <= 0.0:
			_clear_food_buff()
	if not _has_camp or player == null or bool(player.get("in_interior")):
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
			KEY_5, KEY_KP_5:
				_cook_fish()
			KEY_6, KEY_KP_6:
				_cook_feast()
			KEY_7, KEY_KP_7:
				_cook_herb_broth()
			KEY_8, KEY_KP_8:
				_cook_golden_elixir()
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
	if bool(player.get("sailing")) or bool(player.get("in_interior")):
		status_message.emit("Não é possível acender fogueira aqui!")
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
	Sfx.play("camp_pitch", _camp_pos)
	Sfx.play("campfire", _camp_pos)
	status_message.emit("Fogueira de Viajante montada! Pressione [E] perto para descansar ou passar o tempo.")

func _pack_camp() -> void:
	_close_menu()
	_clear_camp_visual()
	_has_camp = false
	_near_camp = false
	Sfx.play("camp_pack", player.global_position if player != null else Vector3.INF)
	status_message.emit("Acampamento recolhido.")

func _clear_camp_visual() -> void:
	if _camp_node != null and is_instance_valid(_camp_node):
		_camp_node.queue_free()
	_camp_node = null

func _open_menu() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	if profile != null:
		var fc := profile.material_count("peixe")
		var frc := profile.material_count("peixe_raro")
		var hc := profile.material_count("erva")
		if _cook_fish_btn != null:
			_cook_fish_btn.text = "[5] 🍖 Assar Peixe (%d Peixe) · +15%% Atq/Vel (3m)" % fc
			_cook_fish_btn.disabled = fc < 1
		if _cook_feast_btn != null:
			_cook_feast_btn.text = "[6] 🍲 Banquete Real (%d Raro) · +25%% Atq/Vel + Regen (5m)" % frc
			_cook_feast_btn.disabled = frc < 1
		if _cook_broth_btn != null:
			_cook_broth_btn.text = "[7] 🍵 Caldo de Ervas (%d Peixe · %d/2 Ervas) · +30%% Def/Postura (6m)" % [fc, hc]
			_cook_broth_btn.disabled = fc < 1 or hc < 2
		if _cook_elixir_btn != null:
			_cook_elixir_btn.text = "[8] ✨ Elixir Dourado (%d Raro · %d/2 Ervas) · +30%% HP/Mana (6m)" % [frc, hc]
			_cook_elixir_btn.disabled = frc < 1 or hc < 2
	_modal_root.visible = true
	Sfx.play("campfire", _camp_pos)

func _cook_fish() -> void:
	if profile == null or not profile.consume_materials({"peixe": 1}):
		status_message.emit("Pesque um peixe perto da água com [P] para assar na fogueira!")
		return
	_close_menu()
	Sfx.play("cook", _camp_pos)
	_heal_player()
	_apply_food_buff("🍖 Peixe Assado (+15%)", 1.15, 1.15, 0.0, 0.0, 1.0, 1.0, 0.0, 180.0)
	profile_changed.emit()

func _cook_feast() -> void:
	if profile == null or not profile.consume_materials({"peixe_raro": 1}):
		status_message.emit("Você precisa de 1 Peixe Raro (pesque com [P] no Lago ou Barco)!")
		return
	_close_menu()
	Sfx.play("cook", _camp_pos, -2.0, 0.9)
	_heal_player()
	_apply_food_buff("🍲 Banquete Real (+25%)", 1.25, 1.25, 5.0, 0.0, 1.0, 1.0, 0.0, 300.0)
	profile_changed.emit()

func _cook_herb_broth() -> void:
	if profile == null or not profile.consume_materials({"peixe": 1, "erva": 2}):
		status_message.emit("Precisa de 1 Peixe ([P] na água) + 2 Ervas Silvestres (colha [E] nas planícies/florestas)!")
		return
	_close_menu()
	_heal_player()
	_apply_food_buff("🍵 Caldo de Ervas (+30% Def)", 1.10, 1.08, 2.5, 0.0, 1.15, 1.35, 0.30, 360.0)
	profile_changed.emit()

func _cook_golden_elixir() -> void:
	if profile == null or not profile.consume_materials({"peixe_raro": 1, "erva": 2}):
		status_message.emit("Precisa de 1 Peixe Raro + 2 Ervas Silvestres para destilar o Elixir Dourado!")
		return
	_close_menu()
	_heal_player()
	_apply_food_buff("✨ Elixir Dourado (+30% HP)", 1.20, 1.15, 4.0, 8.0, 1.30, 1.20, 0.15, 360.0)
	profile_changed.emit()

func _apply_food_buff(lbl: String, atk_m: float, spd_m: float, hp_reg: float, mp_reg: float,
		hp_mult: float, post_mult: float, dmg_red: float, dur: float) -> void:
	_buff_label_txt = lbl
	_buff_time = dur
	_buff_regen = hp_reg
	_buff_mana_regen = mp_reg
	if player != null:
		player.set("speed_buff_mult", spd_m)
	if combat_controller != null:
		combat_controller.attack_buff_mult = atk_m
	if fighter != null and not fighter.dead:
		fighter.buff_max_health_mult = hp_mult
		fighter.buff_max_posture_mult = post_mult
		fighter.buff_damage_reduction = dmg_red
		fighter.refresh_resources()
		fighter.heal(fighter.max_health)
	status_message.emit("Buff culinário ativo: %s por %.0f minutos!" % [lbl, dur / 60.0])

func _clear_food_buff() -> void:
	_buff_time = 0.0
	_buff_regen = 0.0
	_buff_mana_regen = 0.0
	if player != null:
		player.set("speed_buff_mult", 1.0)
	if combat_controller != null:
		combat_controller.attack_buff_mult = 1.0
	if fighter != null:
		fighter.buff_max_health_mult = 1.0
		fighter.buff_max_posture_mult = 1.0
		fighter.buff_damage_reduction = 0.0
		fighter.refresh_resources()
	if _buff_panel != null:
		_buff_panel.visible = false

func _close_menu() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open_advanced_cooking() -> void:
	_close_menu()
	get_tree().call_group("cooking_sys", "open_cooking_book")

func _heal_player() -> void:
	if fighter != null and not fighter.dead:
		fighter.heal(fighter.max_health)
		fighter.restore_mana(fighter.max_mana)
		fighter.posture = fighter.max_posture
		fighter.posture_changed.emit(fighter.posture, fighter.max_posture)

func _rest_heal_only() -> void:
	_close_menu()
	_heal_player()
	Sfx.play("heal", _camp_pos)
	status_message.emit("Você descansou junto à fogueira! Vida e Mana restauradas.")

func _rest_until(target_tod: float, label_txt: String) -> void:
	_resting = true
	Sfx.play("camp_pack", _camp_pos, -4.0)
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
		Sfx.play("heal", _camp_pos)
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
