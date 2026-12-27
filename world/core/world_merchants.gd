class_name WorldMerchants
extends Node3D
## Pacote G — Lojas Reais, Customização Visual (Barco/Cavalo) e Quadro de Caçadas:
## - 6 Mercadores Reais nas capitais ([E]):
##   * Poções de Vida/Mana, Armas e Livros reais do ItemCatalog
##   * Venda de Peixes e Minérios por Ouro
##   * Customização permanente de Velas do Barco e Armadura/Manta do Cavalo
## - 6 Quadros de Caçadas nas capitais ([E]):
##   * Contratos regionais de caça (monstros comuns) + Caçada aos 4 Monstros Antigos!
##   * Rastreia abates automaticamente via grupo "bounty_listener".

signal status_message(text: String)
signal profile_changed
signal waypoint_requested(world_pos: Vector2, label_name: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WORLD_POIS := preload("res://world/core/world_pois.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const INTERACT_RADIUS := 6.8

const SAIL_SHOP := [
	{"id": "classico",  "nome": "Vela Clássica de Aethra",  "price": 0},
	{"id": "real",      "nome": "Vela Azul Real",           "price": 120},
	{"id": "elfico",    "nome": "Vela Esmeralda Élfica",    "price": 140},
	{"id": "draconico", "nome": "Vela Chama Dracônica",     "price": 160},
	{"id": "sombrio",   "nome": "Vela do Véu Sombrio",      "price": 160},
	{"id": "dourado",   "nome": "Vela Ouro Imperial",       "price": 220},
]

const HORSE_SHOP := [
	{"id": "real",      "nome": "Manta Azul Real",          "price": 0},
	{"id": "esmeralda", "nome": "Manta Esmeralda Élfica",   "price": 110},
	{"id": "obsidiana", "nome": "Barda Obsidiana de Ragnar","price": 130},
	{"id": "prata",     "nome": "Barda de Prata de Eldros", "price": 130},
	{"id": "sombrio",   "nome": "Manta do Véu Sombrio",     "price": 140},
	{"id": "dourado",   "nome": "Armadura Ouro Real",       "price": 200},
]

const REGIONAL_ITEMS := {
	&"humano":     [{"id": "espada_epica", "price": 240}, {"id": "livro_comum_01", "price": 160}],
	&"elfo":       [{"id": "arco_epica", "price": 250}, {"id": "livro_epica_10", "price": 320}],
	&"anao":       [{"id": "martelo_epica", "price": 260}, {"id": "clava_epica", "price": 240}],
	&"orc":        [{"id": "foice_epica", "price": 250}, {"id": "manoplas_epica", "price": 230}],
	&"sombrio":    [{"id": "adagas_epica", "price": 270}, {"id": "varinha_epica", "price": 280}],
	&"draconiano": [{"id": "espada_lendaria", "price": 560}, {"id": "livro_lendaria_04", "price": 620}],
}

const FACTION_CHAMPION_ITEMS := {
	&"humano":     {"id": "espada_lendaria",   "nome": "Lâmina Real de Asmeridios", "price": 460},
	&"elfo":       {"id": "arco_lendaria",     "nome": "Arco de Yggdrasil",         "price": 470},
	&"anao":       {"id": "martelo_lendaria",  "nome": "Martelo Forja-Runa",        "price": 480},
	&"orc":        {"id": "foice_lendaria",    "nome": "Foice do Clã do Brejo",     "price": 460},
	&"sombrio":    {"id": "adagas_lendaria",   "nome": "Adagas do Véu Eterno",      "price": 490},
	&"draconiano": {"id": "tridente_lendaria", "nome": "Lança-Chama de Ragnar",     "price": 520},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var sailing_system

var _merchants: Array[Dictionary] = []
var _boards: Array[Dictionary] = []
var _near_merchant: Dictionary = {}
var _near_board: Dictionary = {}
var _active_bounty: Dictionary = {}
var _modal_mode: String = "" # "shop_items", "shop_style", "bounty"
var _was_captured: bool = false
var _check_timer: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _tracker_panel: PanelContainer
var _tracker_label: Label
var _modal_root: Control
var _modal_title: Label
var _modal_sub: Label
var _tab_row: HBoxContainer
var _content_box: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_sailing = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	sailing_system = p_sailing
	add_to_group("bounty_listener")
	add_to_group("modal_ui")
	_build_stations()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

## Chamado automaticamente quando qualquer WorldMonster é derrotado!
func on_monster_defeated(monster_name: String, biome_id: StringName, ancient_id: String) -> void:
	if profile != null and biome_id != &"":
		var rep_gain := 65 if ancient_id != "" else 10
		get_tree().call_group("reputation_sys", "grant_reputation", String(biome_id), rep_gain, "")
	if _active_bounty.is_empty():
		return
	var kind := String(_active_bounty.get("kind", ""))
	var matched := false
	if kind == "boss":
		if ancient_id != "" and ancient_id == String(_active_bounty.get("target_ancient", "")):
			matched = true
	else:
		var target_biome: StringName = _active_bounty.get("biome", &"")
		if target_biome == &"" or target_biome == biome_id:
			matched = true
	if not matched:
		return

	_active_bounty["progress"] = int(_active_bounty.get("progress", 0)) + 1
	var prog := int(_active_bounty["progress"])
	var goal := int(_active_bounty["goal"])
	if prog >= goal:
		_complete_bounty()
	else:
		status_message.emit("Caçada (%s): %d/%d — %s abatido!" % [
			String(_active_bounty["title"]), prog, goal, monster_name])

func _complete_bounty() -> void:
	var b := _active_bounty.duplicate()
	_active_bounty.clear()
	var gold_r := int(b["gold"])
	var xp_r := int(b["xp"])
	var mat_id := String(b.get("mat", "ferro"))
	var mat_q := int(b.get("mat_qtd", 2))
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(xp_r)
		profile.add_material(mat_id, mat_q)
		var b_biome := String(b.get("biome", "humano"))
		if b_biome == "":
			b_biome = "humano"
		get_tree().call_group("reputation_sys", "grant_reputation", b_biome, 80, "Caçada Concluída")
		if String(b.get("kind", "")) == "boss":
			var reward := RewardService.grant("evento", profile)
			var granted: Array = reward.get("concedidos", [])
			if not granted.is_empty():
				var item_id := String(granted[0].get("item", ""))
				var def := ItemCatalog.definition(item_id)
				drop_txt = " · Item: " + (def.nome if def != null else item_id)
		profile_changed.emit()
	Sfx.play("coins")
	Sfx.play("level_up", Vector3.INF, -8.0)
	status_message.emit("🏆 Caçada Concluída (%s)! +%d Ouro · +%d XP · +%d %s%s" % [
		String(b["title"]), gold_r, xp_r, mat_q, mat_id.capitalize(), drop_txt])

# --- Construção dos 6 Mercadores + 6 Quadros de Caçadas ----------------------

func _build_stations() -> void:
	_merchants.clear()
	_boards.clear()
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var cpos: Vector2 = def["pos"]
		var mpos2 := cpos + Vector2(14.0, -12.0)
		var bpos2 := cpos + Vector2(-14.0, -12.0)
		_merchants.append({
			"id": String(def["id"]), "nome": String(def["nome"]), "raca": def["raca"],
			"pos2": mpos2, "pos": Vector3(mpos2.x, world_map.get_height(mpos2.x, mpos2.y), mpos2.y),
			"node": null,
		})
		_boards.append({
			"id": String(def["id"]), "nome": String(def["nome"]), "raca": def["raca"],
			"pos2": bpos2, "pos": Vector3(bpos2.x, world_map.get_height(bpos2.x, bpos2.y), bpos2.y),
			"node": null,
		})

func _spawn_merchant_stall(m: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Mercador_" + String(m["id"])
	root.position = m["pos"] as Vector3

	var wood := WorldPBR.make("wood", Color("#6e4826"), 0.88, 0.0, 0.34)
	var cloth := StandardMaterial3D.new(); cloth.albedo_color = Color("#8f2432"); cloth.roughness = 0.80
	var gold := WorldPBR.make("metal", Color("#e0b244"), 0.38, 0.62, 0.38)

	# Barraca com telhado de madeira, caixotes, carroça de carga e Mercador NPC real animado!
	var mp: Array = []
	HouseFactory.place_scaled(mp, "Roof_Wooden_2x1_L", Vector3(-1.1, 2.75, -0.15), 0.0, 0.86)
	HouseFactory.place_scaled(mp, "Roof_Wooden_2x1_R", Vector3(1.1, 2.75, -0.15), 0.0, 0.86)
	HouseFactory.place_scaled(mp, "Prop_Crate", Vector3(-2.15, 0.0, -0.45), 0.35, 0.85)
	HouseFactory.place_scaled(mp, "Prop_Crate", Vector3(2.25, 0.0, -0.25), -0.4, 0.80)
	HouseFactory.place_scaled(mp, "Prop_Wagon", Vector3(0.0, 0.0, -3.4), 0.18, 0.88)
	WorldPresets.spawn_kit_batch(root, mp, null, false, 220.0)

	_box(root, Vector3(0.0, 0.55, 0.25), Vector3(3.2, 1.1, 1.0), wood)
	_box(root, Vector3(-1.5, 1.48, -0.4), Vector3(0.16, 2.95, 0.16), wood)
	_box(root, Vector3(1.5, 1.48, -0.4), Vector3(0.16, 2.95, 0.16), wood)
	_box(root, Vector3(0.0, 2.86, 0.0), Vector3(3.4, 0.14, 1.8), cloth)
	_box(root, Vector3(0.0, 2.98, 0.0), Vector3(3.45, 0.08, 0.22), gold)
	_box(root, Vector3(-0.7, 1.25, 0.25), Vector3(0.45, 0.36, 0.35), gold)
	_box(root, Vector3(0.6, 1.28, 0.25), Vector3(0.32, 0.42, 0.32), cloth)

	var raca_s := String(m.get("raca", "humano"))
	var mgender := "feminino" if (raca_s == "elfo" or raca_s == "sombrio") else "masculino"
	WorldPresets.spawn_npc(root, raca_s, mgender, Vector3(0.0, 0.0, -0.78), 0.0, "UAL1/Idle_Talking", "", 1.0, 0.5)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.84, 0.45); lt.light_energy = 1.8; lt.omni_range = 14.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 2.6, 0.6)
	lt.set_meta("base_energy", 1.8); lt.set_meta("day_ratio", 0.15)
	lt.add_to_group("night_light")
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "💰 Mercador Real · %s\n[E] Loja · Poções · Customização" % String(m["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.008; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.90, 0.46)
	lbl.position.y = 4.1
	lbl.visibility_range_end = 38.0
	root.add_child(lbl)

	add_child(root)
	return root

func _spawn_bounty_board(b: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "QuadroCacadas_" + String(b["id"])
	root.position = b["pos"] as Vector3

	var wood := WorldPBR.make("wood", Color("#5e3e22"), 0.90, 0.0, 0.38)
	var paper := StandardMaterial3D.new(); paper.albedo_color = Color("#efe2be"); paper.roughness = 0.95
	var seal := StandardMaterial3D.new(); seal.albedo_color = Color("#b82424")

	WorldPresets.spawn_kit(root, "Prop_Crate", Vector3(1.65, 0.0, -0.2), 0.4, Vector3(0.75, 0.75, 0.75), false)
	WorldPresets.spawn_nature(root, "RockPath_Round_Small_1", Vector3(0.0, 0.02, 0.45), 0.3, 1.15)
	_box(root, Vector3(-1.05, 1.35, 0.0), Vector3(0.18, 2.7, 0.18), wood)
	_box(root, Vector3(1.05, 1.35, 0.0), Vector3(0.18, 2.7, 0.18), wood)
	_box(root, Vector3(0.0, 1.85, 0.0), Vector3(2.3, 1.45, 0.12), wood)
	_box(root, Vector3(0.0, 2.68, 0.0), Vector3(2.6, 0.22, 0.45), wood)
	for px in [-0.62, 0.0, 0.62]:
		_box(root, Vector3(px, 1.85, 0.08), Vector3(0.45, 0.62, 0.02), paper)
		_box(root, Vector3(px, 2.10, 0.10), Vector3(0.09, 0.09, 0.02), seal)

	var lbl := Label3D.new()
	lbl.text = "📜 Quadro de Caçadas\n[E] Contratos e Monstros Antigos"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.008; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.78, 0.42)
	lbl.position.y = 3.35
	lbl.visibility_range_end = 36.0
	root.add_child(lbl)

	add_child(root)
	return root

static func _box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)

# --- Interface ---------------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -230; _prompt_panel.offset_right = 230
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.032, 0.026, 0.022, 0.90), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Tracker de Caçada ativa (canto superior direito, abaixo da rota/buff)
	_tracker_panel = PanelContainer.new()
	_tracker_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_tracker_panel.offset_left = -295; _tracker_panel.offset_right = -14
	_tracker_panel.offset_top = 128; _tracker_panel.offset_bottom = 178
	_tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.025, 0.025, 0.84), Color(1.0, 0.45, 0.32), 8, 1))
	_tracker_panel.visible = false
	_ui_layer.add_child(_tracker_panel)

	_tracker_label = AETHRA_THEME.label("", 11, Color(1.0, 0.85, 0.72))
	_tracker_panel.add_child(_tracker_label)

	# Modal unificado (Mercador / Customização / Quadro de Caçadas)
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.018, 0.028, 0.76)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(510, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	_modal_title = AETHRA_THEME.label("", 18, AETHRA_THEME.GOLD_BRIGHT)
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_title)

	_modal_sub = AETHRA_THEME.dim("", 11)
	_modal_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_sub)

	_tab_row = HBoxContainer.new()
	_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_row.add_theme_constant_override("separation", 8)
	vb.add_child(_tab_row)

	var tab_items := _make_tab_btn("⚔ Loja & Vendas", func(): _modal_mode = "shop_items"; _refresh_modal())
	var tab_style := _make_tab_btn("🎨 Customizar Barco & Cavalo", func(): _modal_mode = "shop_style"; _refresh_modal())
	_tab_row.add_child(tab_items)
	_tab_row.add_child(tab_style)

	vb.add_child(AETHRA_THEME.divider())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(480, 320)
	vb.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_content_box)

	var close_btn := Button.new()
	close_btn.text = "Fechar (ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	close_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	close_btn.pressed.connect(_close_modal)
	vb.add_child(close_btn)

func _make_tab_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 6))
	b.pressed.connect(cb)
	return b

# --- Loop & Entrada ----------------------------------------------------------

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return
	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0

	if _tracker_panel != null:
		if not _active_bounty.is_empty():
			_tracker_panel.visible = true
			_tracker_label.text = "📜 %s\nProgresso: %d/%d · +%d Ouro" % [
				String(_active_bounty["title"]),
				int(_active_bounty["progress"]), int(_active_bounty["goal"]),
				int(_active_bounty["gold"])]
		else:
			_tracker_panel.visible = false

	if bool(player.get("in_interior")) or bool(player.get("sailing")):
		_near_merchant = {}
		_near_board = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var tp := player.global_position
	var tp2 := Vector2(tp.x, tp.z)

	var bm: Dictionary = {}
	var bmd := INTERACT_RADIUS
	for m in _merchants:
		var d := tp2.distance_to(m["pos2"] as Vector2)
		var mn: Node3D = m["node"]
		if d < 190.0 and mn == null:
			m["node"] = _spawn_merchant_stall(m)
		elif d > 250.0 and mn != null:
			mn.queue_free(); m["node"] = null
		if d < bmd:
			bmd = d; bm = m
	_near_merchant = bm

	var bb: Dictionary = {}
	var bbd := INTERACT_RADIUS
	for b in _boards:
		var d := tp2.distance_to(b["pos2"] as Vector2)
		var bn: Node3D = b["node"]
		if d < 190.0 and bn == null:
			b["node"] = _spawn_bounty_board(b)
		elif d > 250.0 and bn != null:
			bn.queue_free(); b["node"] = null
		if d < bbd:
			bbd = d; bb = b
	_near_board = bb

	if _prompt_panel != null:
		if is_open():
			_prompt_panel.visible = false
		elif not _near_merchant.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] Mercador Real · %s (Loja e Customização)" % String(_near_merchant["nome"])
		elif not _near_board.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] Quadro de Caçadas · %s" % String(_near_board["nome"])
		else:
			_prompt_panel.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_E and not bool(player.get("sailing")) and not bool(player.get("in_interior")):
		if not _near_merchant.is_empty():
			_open_modal("shop_items")
			get_viewport().set_input_as_handled()
		elif not _near_board.is_empty():
			_open_modal("bounty")
			get_viewport().set_input_as_handled()

# --- Abertura e Conteúdo dos Modais ------------------------------------------

func _open_modal(mode: String) -> void:
	_modal_mode = mode
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	_refresh_modal()
	_modal_root.visible = true
	Sfx.play("coins", Vector3.INF, -8.0)
	Sfx.play("page_place", Vector3.INF, -4.0)

func _close_modal() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	Sfx.play("pouch")
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_modal() -> void:
	if _content_box == null or profile == null:
		return
	for c in _content_box.get_children():
		c.queue_free()

	var is_bounty := _modal_mode == "bounty"
	_tab_row.visible = not is_bounty

	if is_bounty:
		var cap_name := String(_near_board.get("nome", "Capital"))
		_modal_title.text = "📜 Quadro de Caçadas · %s" % cap_name
		_modal_sub.text = "Aceite contratos de caça para ganhar Ouro, XP, Materiais e Itens!"
		_populate_bounties()
		return

	var m_name := String(_near_merchant.get("nome", "Capital"))
	var m_raca := String(_near_merchant.get("raca", &"humano"))
	var rinfo := profile.reputation_rank_info(m_raca)
	var disc_pct := int(round(float(rinfo["discount"]) * 100.0))
	_modal_title.text = "💰 Mercador Real · %s" % m_name
	_modal_sub.text = "Ouro: %d  ·  Reputação: %s (-%d%%)  ·  Poções: %d/%d  ·  [Y] Facções" % [
		profile.gold, String(rinfo["rank"]), disc_pct, profile.potion_count("vida"), profile.potion_count("mana")]

	if _modal_mode == "shop_style":
		_populate_cosmetics()
	else:
		_populate_shop_items()

func _disc_price(base_price: int, realm_id: String) -> int:
	if profile == null:
		return base_price
	var rebuild_bonus := minf(float(profile.rebuilt_villages.size()) * 0.03, 0.15)
	var d := clampf(profile.reputation_discount(realm_id) + rebuild_bonus, 0.0, 0.40)
	return maxi(int(round(float(base_price) * (1.0 - d))), 1)

func _populate_shop_items() -> void:
	var raca: StringName = _near_merchant.get("raca", &"humano")
	var rstr := String(raca)
	var p_hp := _disc_price(40, rstr)
	var p_mp := _disc_price(35, rstr)
	var p_wd := _disc_price(55, rstr)
	var p_st := _disc_price(55, rstr)
	var p_cl := _disc_price(60, rstr)
	var p_fe := _disc_price(75, rstr)

	_add_row_btn("🧪 Comprar Poção de Vida (%d Ouro)  [atalho 5]" % p_hp, profile.gold >= p_hp, Color(0.45, 0.96, 0.62), func():
		if profile.spend_gold(p_hp):
			profile.add_potion("vida", 1)
			profile_changed.emit()
			Sfx.play("coins")
			status_message.emit("Comprou Poção de Vida! Use com a tecla [5].")
			_refresh_modal()
	)
	_add_row_btn("🔮 Comprar Poção de Mana (%d Ouro)  [atalho 6]" % p_mp, profile.gold >= p_mp, Color(0.50, 0.80, 1.0), func():
		if profile.spend_gold(p_mp):
			profile.add_potion("mana", 1)
			profile_changed.emit()
			Sfx.play("coins")
			status_message.emit("Comprou Poção de Mana! Use com a tecla [6].")
			_refresh_modal()
	)

	# Pacotes de materiais de construção (Madeira, Pedra, Tecido e Ferro) com desconto de reputação!
	_add_row_btn("🪵 Comprar +5 Madeira (%d Ouro) — Você tem: %d" % [p_wd, profile.material_count("madeira")], profile.gold >= p_wd, Color(0.92, 0.76, 0.48), func():
		if profile.spend_gold(p_wd):
			profile.add_material("madeira", 5)
			get_tree().call_group("reputation_sys", "grant_reputation", rstr, 8, "")
			profile_changed.emit()
			status_message.emit("Comprou +5 Madeira para sua construção!")
			_refresh_modal()
	)
	_add_row_btn("🪨 Comprar +5 Pedra (%d Ouro) — Você tem: %d" % [p_st, profile.material_count("pedra")], profile.gold >= p_st, Color(0.82, 0.88, 0.96), func():
		if profile.spend_gold(p_st):
			profile.add_material("pedra", 5)
			get_tree().call_group("reputation_sys", "grant_reputation", rstr, 8, "")
			profile_changed.emit()
			status_message.emit("Comprou +5 Pedra para sua construção!")
			_refresh_modal()
	)
	_add_row_btn("🧵 Comprar +3 Tecido (%d Ouro) — Você tem: %d" % [p_cl, profile.material_count("tecido")], profile.gold >= p_cl, Color(0.88, 0.72, 1.0), func():
		if profile.spend_gold(p_cl):
			profile.add_material("tecido", 3)
			get_tree().call_group("reputation_sys", "grant_reputation", rstr, 8, "")
			profile_changed.emit()
			status_message.emit("Comprou +3 Tecido!")
			_refresh_modal()
	)
	_add_row_btn("🔩 Comprar +3 Ferro (%d Ouro) — Você tem: %d" % [p_fe, profile.material_count("ferro")], profile.gold >= p_fe, Color(0.74, 0.86, 0.98), func():
		if profile.spend_gold(p_fe):
			profile.add_material("ferro", 3)
			get_tree().call_group("reputation_sys", "grant_reputation", rstr, 8, "")
			profile_changed.emit()
			status_message.emit("Comprou +3 Ferro!")
			_refresh_modal()
	)

	var stock: Array = REGIONAL_ITEMS.get(raca, REGIONAL_ITEMS[&"humano"])
	for entry in stock:
		var item_id := String(entry["id"])
		var price := _disc_price(int(entry["price"]), rstr)
		var def := ItemCatalog.definition(item_id)
		if def == null:
			continue
		_add_row_btn("⚔ %s — %d Ouro" % [def.nome, price], profile.gold >= price, AETHRA_THEME.GOLD_BRIGHT, func():
			if profile.gold < price:
				return
			var inst := ItemCatalog.create_instance(item_id, 1)
			if inst == null or profile.inventory == null or profile.inventory.add_item(inst) < 0:
				status_message.emit("Mochila cheia! Abra o Inventário [I] para liberar espaço.")
				return
			profile.spend_gold(price)
			get_tree().call_group("reputation_sys", "grant_reputation", rstr, 15, "")
			profile_changed.emit()
			Sfx.play("coins")
			Sfx.play("item_pickup", Vector3.INF, -4.0)
			status_message.emit("Comprou %s! Veja na mochila [I]." % def.nome)
			_refresh_modal()
		)

	# Relíquia exclusiva da facção (desbloqueada em Reputação Campeão = 500 pts!)
	if FACTION_CHAMPION_ITEMS.has(raca):
		var fdef: Dictionary = FACTION_CHAMPION_ITEMS[raca]
		var fid := String(fdef["id"])
		var fprice := _disc_price(int(fdef["price"]), rstr)
		var ftitle := String(fdef["nome"])
		var rtier := int(profile.reputation_rank_info(rstr)["tier"])
		if rtier >= 3:
			_add_row_btn("👑 [Campeão] %s — %d Ouro" % [ftitle, fprice], profile.gold >= fprice, Color(0.92, 0.62, 1.0), func():
				if profile.gold < fprice:
					return
				var finst := ItemCatalog.create_instance(fid, 1)
				if finst == null:
					finst = ItemCatalog.create_instance("espada_lendaria", 1)
				if finst == null or profile.inventory == null or profile.inventory.add_item(finst) < 0:
					status_message.emit("Mochila cheia! Abra o Inventário [I] para liberar espaço.")
					return
				finst.nome = ftitle
				profile.spend_gold(fprice)
				profile_changed.emit()
				status_message.emit("👑 Relíquia de Facção adquirida: %s!" % ftitle)
				_refresh_modal()
			)
		else:
			var need_pts := maxi(500 - profile.reputation_of(rstr), 0)
			_add_row_btn("🔒 [Requer Campeão: +%d pts] %s (%d Ouro)" % [need_pts, ftitle, fprice], false, Color(0.56, 0.60, 0.68), Callable())

	_content_box.add_child(AETHRA_THEME.divider())

	# Venda de peixes e minérios pescados/minerados
	var fc := profile.material_count("peixe")
	_add_row_btn("🐟 Vender 1 Peixe (+35 Ouro) — Você tem: %d" % fc, fc >= 1, Color(0.65, 0.92, 1.0), func():
		if profile.consume_materials({"peixe": 1}):
			profile.add_gold(35)
			profile_changed.emit()
			Sfx.play("coins")
			status_message.emit("Vendeu 1 Peixe por +35 Ouro!")
			_refresh_modal()
	)
	var frc := profile.material_count("peixe_raro")
	_add_row_btn("✨ Vender 1 Peixe Raro (+110 Ouro) — Você tem: %d" % frc, frc >= 1, Color(1.0, 0.88, 0.38), func():
		if profile.consume_materials({"peixe_raro": 1}):
			profile.add_gold(110)
			profile_changed.emit()
			Sfx.play("coins")
			status_message.emit("Vendeu 1 Peixe Raro por +110 Ouro!")
			_refresh_modal()
	)
	var oc := profile.material_count("minerio")
	_add_row_btn("⛏ Vender 1 Minério Bruto (+25 Ouro) — Você tem: %d" % oc, oc >= 1, Color(0.86, 0.76, 0.62), func():
		if profile.consume_materials({"minerio": 1}):
			profile.add_gold(25)
			profile_changed.emit()
			Sfx.play("coins")
			status_message.emit("Vendeu 1 Minério por +25 Ouro!")
			_refresh_modal()
	)

func _populate_cosmetics() -> void:
	var h1 := AETHRA_THEME.label("⛵ Cores e Brasões da Vela do Barco", 13, AETHRA_THEME.AZURE)
	_content_box.add_child(h1)
	for entry in SAIL_SHOP:
		var tid := String(entry["id"])
		var tname := String(entry["nome"])
		var price := int(entry["price"])
		var key := "sail:" + tid
		var owned := profile.has_theme(key)
		var equipped := profile.sail_theme == tid
		var txt := ("✓ %s (Equipada)" % tname) if equipped else (("⛵ Equipar %s (Já possui)" % tname) if owned else ("⛵ Comprar %s — %d Ouro" % [tname, price]))
		_add_row_btn(txt, owned or profile.gold >= price, Color(0.72, 0.94, 1.0), func():
			if not owned:
				if not profile.spend_gold(price):
					return
				profile.unlock_theme(key)
			profile.sail_theme = tid
			if sailing_system != null and sailing_system.has_method("apply_sail_theme"):
				sailing_system.apply_sail_theme(tid)
			profile_changed.emit()
			status_message.emit("Vela do barco atualizada: %s!" % tname)
			_refresh_modal()
		)

	_content_box.add_child(AETHRA_THEME.divider())
	var h2 := AETHRA_THEME.label("♞ Mantas e Armaduras do Cavalo", 13, AETHRA_THEME.GOLD_BRIGHT)
	_content_box.add_child(h2)
	for entry in HORSE_SHOP:
		var tid := String(entry["id"])
		var tname := String(entry["nome"])
		var price := int(entry["price"])
		var key := "horse:" + tid
		var owned := profile.has_theme(key)
		var equipped := profile.horse_theme == tid
		var txt := ("✓ %s (Equipada)" % tname) if equipped else (("♞ Equipar %s (Já possui)" % tname) if owned else ("♞ Comprar %s — %d Ouro" % [tname, price]))
		_add_row_btn(txt, owned or profile.gold >= price, Color(1.0, 0.88, 0.48), func():
			if not owned:
				if not profile.spend_gold(price):
					return
				profile.unlock_theme(key)
			profile.horse_theme = tid
			if player != null and player.has_method("apply_horse_theme"):
				player.apply_horse_theme(tid)
			profile_changed.emit()
			status_message.emit("Aparência do cavalo atualizada: %s!" % tname)
			_refresh_modal()
		)

func _populate_bounties() -> void:
	var raca: StringName = _near_board.get("raca", &"humano")
	var cap_name := String(_near_board.get("nome", "Aethra"))

	var c1 := {
		"kind": "hunt", "title": "Patrulha de %s" % cap_name, "biome": raca,
		"goal": 4, "progress": 0, "gold": 180, "xp": 110, "mat": "ferro", "mat_qtd": 2,
	}
	var c2 := {
		"kind": "hunt", "title": "Limpeza de Fronteira (%s)" % cap_name, "biome": &"",
		"goal": 6, "progress": 0, "gold": 280, "xp": 180, "mat": "cristal", "mat_qtd": 2,
	}
	_add_row_btn("⚔ %s — Abata 4 inimigos no território\n     Recompensa: +180 Ouro · +110 XP · +2 Ferro" % c1["title"],
		true, Color(1.0, 0.86, 0.48), _accept_bounty.bind(c1, Vector2.INF))
	_add_row_btn("⚔ %s — Abata 6 inimigos em qualquer reino\n     Recompensa: +280 Ouro · +180 XP · +2 Cristal" % c2["title"],
		true, Color(1.0, 0.72, 0.42), _accept_bounty.bind(c2, Vector2.INF))

	_content_box.add_child(AETHRA_THEME.divider())
	var bosses := WORLD_POIS.ancient_bosses()
	for boss in bosses:
		var bname := String(boss["nome"])
		var aid := String(boss["ancient_id"])
		var bpos: Vector2 = boss["pos"]
		var lv := int(boss.get("level", 25))
		var cb := {
			"kind": "boss", "title": "Caçada: %s" % bname, "target_ancient": aid,
			"goal": 1, "progress": 0, "gold": 550, "xp": 400, "mat": "cristal", "mat_qtd": 3,
		}
		_add_row_btn("☠ Monstro Antigo: %s (Nv.%d)\n     +550 Ouro · +400 XP · +3 Cristal · Item Épico/Lendário!" % [bname, lv],
			true, Color(1.0, 0.42, 0.48), _accept_bounty.bind(cb, bpos))

	if not _active_bounty.is_empty():
		_content_box.add_child(AETHRA_THEME.divider())
		_add_row_btn("✕ Abandonar caçada atual (%s)" % String(_active_bounty["title"]), true, AETHRA_THEME.DANGER, func():
			_active_bounty.clear()
			_close_modal()
			status_message.emit("Contrato de caçada cancelado.")
		)

func _accept_bounty(b: Dictionary, wp_pos: Vector2) -> void:
	_active_bounty = b.duplicate()
	_close_modal()
	Sfx.play("page_place", Vector3.INF, -2.0)
	if wp_pos != Vector2.INF:
		waypoint_requested.emit(wp_pos, String(b["title"]))
	status_message.emit("Caçada aceita: %s! (%d/%d)" % [String(b["title"]), 0, int(b["goal"])])

func _add_row_btn(txt: String, enabled: bool, col: Color, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = txt
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.disabled = not enabled
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	if cb.is_valid():
		btn.pressed.connect(cb)
	_content_box.add_child(btn)
