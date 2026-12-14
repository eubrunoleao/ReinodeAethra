class_name TradeRoutes
extends Node3D
## Rotas Comerciais entre as 6 capitais integradas à Carroça do jogador:
## - Posto do Mestre das Caravanas em cada capital ([E] para abrir contratos)
## - Entregar com a Carroça engatada ([G]) dá +40% de bônus em Ouro
## - Concede Ouro, XP, materiais náuticos (Madeira/Tecido/Ferro) e item via RewardService.

signal status_message(text: String)
signal route_waypoint_requested(world_pos: Vector2, label_name: String)
signal profile_changed

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const CARGO_BY_ORIGIN := {
	"capital_aethra":  {"cargo": "Sacas de Trigo Real",     "bonus_mat": "tecido"},
	"cidade_arvore":   {"cargo": "Essência da Yggdrasil",   "bonus_mat": "madeira"},
	"fortaleza_pedra": {"cargo": "Lingotes de Aço Anão",    "bonus_mat": "ferro"},
	"vila_palafita":   {"cargo": "Ervas Raras do Pântano",  "bonus_mat": "madeira"},
	"fortaleza_magma": {"cargo": "Obsidiana Forjada",       "bonus_mat": "ferro"},
	"cidade_veu":      {"cargo": "Tecidos do Crepúsculo",   "bonus_mat": "tecido"},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _posts: Array[Dictionary] = []
var _near_post: Dictionary = {}
var _active_contract: Dictionary = {}
var _offered_contracts: Array[Dictionary] = []
var _was_captured: bool = false
var _check_timer: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _tracker_panel: PanelContainer
var _tracker_label: Label
var _modal_root: Control
var _modal_title: Label
var _contracts_box: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	_build_posts()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _build_posts() -> void:
	_posts.clear()
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var pos2: Vector2 = def["pos"]
		var stall_pos2 := pos2 + Vector2(-11.0, 9.5)
		var gy := world_map.get_height(stall_pos2.x, stall_pos2.y)
		var root := Node3D.new()
		root.name = "PostoComercial_" + String(def["id"])
		root.position = Vector3(stall_pos2.x, gy, stall_pos2.y)

		var wood_mat := StandardMaterial3D.new()
		wood_mat.albedo_color = Color("#6b4624")
		wood_mat.roughness = 0.88
		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = Color("#c89a38")
		gold_mat.roughness = 0.72

		# Bancada comercial + caixas + toldo dourado + lanterna.
		_box(root, Vector3(0.0, 0.55, 0.0), Vector3(2.8, 1.1, 1.3), wood_mat)
		_box(root, Vector3(-1.3, 1.5, -0.55), Vector3(0.16, 3.0, 0.16), wood_mat)
		_box(root, Vector3(1.3, 1.5, -0.55), Vector3(0.16, 3.0, 0.16), wood_mat)
		_box(root, Vector3(-1.3, 1.5, 0.55), Vector3(0.16, 3.0, 0.16), wood_mat)
		_box(root, Vector3(1.3, 1.5, 0.55), Vector3(0.16, 3.0, 0.16), wood_mat)
		_box(root, Vector3(0.0, 3.05, 0.0), Vector3(3.1, 0.18, 1.8), gold_mat)
		_box(root, Vector3(-1.9, 0.45, 0.2), Vector3(0.85, 0.85, 0.85), wood_mat)
		_box(root, Vector3(1.9, 0.45, -0.1), Vector3(0.85, 0.85, 0.85), wood_mat)

		var lbl := Label3D.new()
		lbl.text = "📦 Mestre das Caravanas · %s [E]" % String(def["nome"])
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 22; lbl.pixel_size = 0.008; lbl.outline_size = 5
		lbl.modulate = Color(1.0, 0.90, 0.52)
		lbl.position.y = 3.75
		lbl.visibility_range_end = 52.0
		root.add_child(lbl)

		add_child(root)
		_posts.append({
			"id": String(def["id"]),
			"nome": String(def["nome"]),
			"pos2": stall_pos2,
			"pos3": Vector3(stall_pos2.x, gy, stall_pos2.y),
		})

static func _box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)

func _build_ui() -> void:
	add_to_group("modal_ui")
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 11
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -240; _prompt_panel.offset_right = 240
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -180
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.028, 0.036, 0.056, 0.88), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Rastreador discreto da rota comercial ativa abaixo do minimapa.
	_tracker_panel = PanelContainer.new()
	_tracker_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_tracker_panel.offset_left = 14; _tracker_panel.offset_top = 236
	_tracker_panel.offset_right = 248; _tracker_panel.offset_bottom = 278
	_tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.028, 0.036, 0.058, 0.82), AETHRA_THEME.GOLD_DIM, 8, 1))
	_tracker_panel.visible = false
	_ui_layer.add_child(_tracker_panel)

	_tracker_label = AETHRA_THEME.label("", 11, AETHRA_THEME.GOLD_BRIGHT)
	_tracker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tracker_panel.add_child(_tracker_label)

	# Modal de contratos comerciais.
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.020, 0.034, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	_modal_title = AETHRA_THEME.label("📦 Rotas Comerciais", 18, AETHRA_THEME.GOLD_BRIGHT)
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_title)

	var hint := AETHRA_THEME.dim("Entregue com a Carroça engatada ([G]) para ganhar +40% de Ouro extra!", 12)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)

	vb.add_child(AETHRA_THEME.divider())

	_contracts_box = VBoxContainer.new()
	_contracts_box.add_theme_constant_override("separation", 6)
	vb.add_child(_contracts_box)

	var btn_close := Button.new()
	btn_close.text = "Fechar (ESC)"
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_close.add_theme_font_size_override("font_size", 12)
	btn_close.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	btn_close.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	btn_close.pressed.connect(_close_menu)
	vb.add_child(btn_close)

func _process(delta: float) -> void:
	if player == null or _posts.is_empty():
		return
	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var best: Dictionary = {}
	var best_d := 9.0
	for post in _posts:
		var d := p2.distance_to(post["pos2"] as Vector2)
		if d < best_d:
			best_d = d
			best = post
	_near_post = best

	if _prompt_panel != null:
		var show_p := (not _near_post.is_empty()) and (not is_open())
		_prompt_panel.visible = show_p
		if show_p:
			if not _active_contract.is_empty() and String(_active_contract["dest_id"]) == String(_near_post["id"]):
				_prompt_label.text = "[E] Entregar Carga: %s (+%d Ouro)" % [
					String(_active_contract["cargo"]), int(_active_contract["gold"])]
			else:
				_prompt_label.text = "[E] Mestre das Caravanas · Rotas Comerciais (%s)" % String(_near_post["nome"])

	if _tracker_panel != null:
		if not _active_contract.is_empty():
			var d_dest := p2.distance_to(_active_contract["dest_pos"] as Vector2)
			var d_txt := ("%.1f km" % (d_dest / 1000.0)) if d_dest >= 1000.0 else ("%.0f m" % d_dest)
			var wagon_on := bool(player.get("wagon_attached")) if player.get("wagon_attached") != null else false
			var bonus_txt := " · Carroça +40% ✓" if wagon_on else " · [G] Carroça +40%"
			_tracker_label.text = "📦 %s → %s (%s)\nRecompensa: %d Ouro%s" % [
				String(_active_contract["cargo"]), String(_active_contract["dest_name"]),
				d_txt, int(_active_contract["gold"]), bonus_txt]
			_tracker_panel.visible = true
		else:
			_tracker_panel.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_menu()
			get_viewport().set_input_as_handled()
			return
		var idx := -1
		match ke.keycode:
			KEY_1, KEY_KP_1: idx = 0
			KEY_2, KEY_KP_2: idx = 1
			KEY_3, KEY_KP_3: idx = 2
		if idx >= 0 and idx < _offered_contracts.size():
			_accept_contract(_offered_contracts[idx])
			get_viewport().set_input_as_handled()
			return
	elif ke.keycode == KEY_E and not _near_post.is_empty():
		if not _active_contract.is_empty() and String(_active_contract["dest_id"]) == String(_near_post["id"]):
			_complete_contract()
		else:
			_open_menu()
		get_viewport().set_input_as_handled()

func _open_menu() -> void:
	if _near_post.is_empty():
		return
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	var origin_id := String(_near_post["id"])
	var origin_pos: Vector2 = _near_post["pos2"]
	var gold_cur := profile.gold if profile != null else 0
	_modal_title.text = "📦 Rotas · %s  (Seu Ouro: %d)" % [String(_near_post["nome"]), gold_cur]

	for c in _contracts_box.get_children():
		c.queue_free()
	_offered_contracts.clear()

	var cargo_info: Dictionary = CARGO_BY_ORIGIN.get(origin_id, {"cargo": "Mercadorias", "bonus_mat": "madeira"})
	var candidates: Array[Dictionary] = []
	for post in _posts:
		if String(post["id"]) == origin_id:
			continue
		var d := origin_pos.distance_to(post["pos2"] as Vector2)
		candidates.append({"post": post, "dist": d})
	candidates.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))

	var picks := mini(3, candidates.size())
	var pick_indices := [0, mini(2, candidates.size() - 1), candidates.size() - 1]
	var used := {}
	var num := 1
	for pi in pick_indices:
		if used.has(pi) or pi < 0 or pi >= candidates.size():
			continue
		used[pi] = true
		var dest: Dictionary = candidates[pi]["post"]
		var dist: float = float(candidates[pi]["dist"])
		var base_gold := maxi(140, int(roundf(dist * 0.055)))
		var xp_reward := maxi(55, int(roundf(dist * 0.022)))
		var contract := {
			"origin_id": origin_id,
			"dest_id": String(dest["id"]),
			"dest_name": String(dest["nome"]),
			"dest_pos": dest["pos2"],
			"cargo": String(cargo_info["cargo"]),
			"bonus_mat": String(cargo_info["bonus_mat"]),
			"gold": base_gold,
			"xp": xp_reward,
			"dist": dist,
		}
		_offered_contracts.append(contract)
		var btn := Button.new()
		btn.text = "[%d] %s → %s (%.1f km)\n     +%d Ouro · +%d XP · +2 %s" % [
			num, contract["cargo"], contract["dest_name"], dist / 1000.0,
			base_gold, xp_reward, String(contract["bonus_mat"]).capitalize()]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 8))
		btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 8))
		btn.pressed.connect(_accept_contract.bind(contract))
		_contracts_box.add_child(btn)
		num += 1
		if num > picks:
			break

	if not _active_contract.is_empty():
		var abandon := Button.new()
		abandon.text = "✕ Abandonar rota atual (%s)" % String(_active_contract["dest_name"])
		abandon.focus_mode = Control.FOCUS_NONE
		abandon.add_theme_font_size_override("font_size", 11)
		abandon.add_theme_color_override("font_color", AETHRA_THEME.DANGER)
		abandon.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.DANGER, 6))
		abandon.pressed.connect(func() -> void:
			_active_contract.clear()
			_close_menu()
			status_message.emit("Rota comercial cancelada.")
		)
		_contracts_box.add_child(abandon)

	_modal_root.visible = true
	Sfx.play("page_place", Vector3.INF, -4.0)

func _close_menu() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	Sfx.play("pouch")
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _accept_contract(contract: Dictionary) -> void:
	_active_contract = contract.duplicate()
	_close_menu()
	Sfx.play("page_place", Vector3.INF, -2.0)
	# Engata a carroça automaticamente se o jogador estiver fora da água e desmontado.
	if player != null and not bool(player.get("wagon_attached")) and not bool(player.get("sailing")):
		if player.has_method("toggle_wagon"):
			player.call("toggle_wagon")
	route_waypoint_requested.emit(contract["dest_pos"] as Vector2, "Entrega: " + String(contract["dest_name"]))
	status_message.emit("Rota iniciada! Leve %s até %s (+%d Ouro)" % [
		String(contract["cargo"]), String(contract["dest_name"]), int(contract["gold"])])

func _complete_contract() -> void:
	var c := _active_contract.duplicate()
	_active_contract.clear()
	var wagon_bonus := bool(player.get("wagon_attached")) if (player != null and player.get("wagon_attached") != null) else false
	var gold_paid := int(roundf(float(c["gold"]) * (1.40 if wagon_bonus else 1.0)))
	var xp_paid: int = int(c["xp"])
	var mat_id: String = String(c["bonus_mat"])
	var drop_name := ""
	if profile != null:
		profile.add_gold(gold_paid)
		profile.add_xp(xp_paid)
		profile.add_material(mat_id, 2)
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var def := ItemCatalog.definition(item_id)
			drop_name = " · Item: " + (def.nome if def != null else item_id)
	profile_changed.emit()
	Sfx.play("coins")
	Sfx.play("level_up", Vector3.INF, -8.0)
	var btxt := " (Bônus Carroça +40%!)" if wagon_bonus else ""
	status_message.emit("Entrega concluída! +%d Ouro%s · +%d XP · +2 %s%s" % [
		gold_paid, btxt, xp_paid, mat_id.capitalize(), drop_name])
