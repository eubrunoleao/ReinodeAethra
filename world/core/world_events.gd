class_name WorldEvents
extends Node3D
## Eventos Dinâmicos Mundiais de Aethra (anunciados no mapa, minimapa e bússola):
## 1. Estrela Cadente  · 2. Caravana Sob Ataque · 3. Mercador Errante Raro
## 4. Incursão de Guerra · 5. Erupção do Vulcão · 6. Emboscada em Ponte
## Tecla [J] (ou [F7]) abre o Painel de Eventos Mundiais para consultar ou disparar qualquer evento!

signal event_started(info: Dictionary)
signal event_ended(message: String)
signal status_message(text: String)
signal profile_changed
signal waypoint_requested(world_pos: Vector2, label_name: String)

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")
const WORLD_MONUMENTS := preload("res://world/core/world_monuments.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const EVENT_CYCLE: Array[StringName] = [&"meteoro", &"caravana_emboscada", &"mercador_errante", &"incursao", &"erupcao", &"emboscada", &"cerco_portao"]

const ROAD_EVENT_SPOTS := [
	{"nome": "Estrada Real (Campos de Asmeridios)", "pos": Vector2(-2820, 780),  "lv": 5},
	{"nome": "Estrada do Sul (Planícies)",          "pos": Vector2(-1520, 1545), "lv": 7},
	{"nome": "Trilha do Pântano",                   "pos": Vector2(-2460, -260), "lv": 10},
	{"nome": "Via Élfica",                          "pos": Vector2(-380, -1380), "lv": 12},
	{"nome": "Rota da Cordilheira",                 "pos": Vector2(1280, -1240), "lv": 16},
]

const METEOR_SPOTS := [
	{"nome": "Campos de Asmeridios",  "pos": Vector2(-2480, 1020)},
	{"nome": "Margem do Lago Aethra", "pos": Vector2(-580, 260)},
	{"nome": "Clareira de Elysiania", "pos": Vector2(-420, -1480)},
	{"nome": "Encosta de Eldros",     "pos": Vector2(1260, -1380)},
	{"nome": "Fronteira das Cinzas",  "pos": Vector2(1420, 1860)},
]

const RAID_SPOTS := [
	{"nome": "Estrada Real",        "pos": Vector2(-2180, 220),   "raca": &"humano",     "lv": 6},
	{"nome": "Estrada do Sul",      "pos": Vector2(-1120, 1540),  "raca": &"humano",     "lv": 8},
	{"nome": "Trilha do Pântano",   "pos": Vector2(-2620, -680),  "raca": &"orc",        "lv": 11},
	{"nome": "Via Élfica",          "pos": Vector2(-340, -1260),  "raca": &"elfo",       "lv": 13},
	{"nome": "Rota da Cordilheira", "pos": Vector2(1220, -1080),  "raca": &"anao",       "lv": 17},
]

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var landmarks
var atmosphere

var _rng := RandomNumberGenerator.new()
var _active: Dictionary = {}
var _event_node: Node3D
var _monsters: Array[Node3D] = []
var _lava_bombs: Array[Dictionary] = []
var _cycle_idx: int = 0
var _next_event_timer: float = 75.0
var _remaining_time: float = 0.0
var _bomb_timer: float = 0.0
var _bridge_dmg_timer: float = 0.0
var _near_collectible: bool = false
var _check_timer: float = 0.0

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _trader_modal: Control
var _selector_modal: Control
var _selector_status: Label
var _selector_wp_btn: Button
var _selector_stop_btn: Button
var _prefer_near_player: bool = false
var _was_captured: bool = false

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_landmarks = null, p_atmo = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	landmarks = p_landmarks
	atmosphere = p_atmo
	_rng.randomize()
	_build_hud()

func get_active_event() -> Dictionary:
	return _active

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 13
	add_child(_hud_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -230; _prompt_panel.offset_right = 230
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.03, 0.02, 0.90), AETHRA_THEME.GOLD_BRIGHT, 8, 1))
	_prompt_panel.visible = false
	_hud_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Modal do Mercador Errante Raro (evento de estrada).
	add_to_group("modal_ui")
	_trader_modal = Control.new()
	_trader_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trader_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_trader_modal.visible = false
	_hud_layer.add_child(_trader_modal)
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.018, 0.028, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_trader_modal.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trader_modal.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(430, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.42, 0.94, 0.88), 12, 2))
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var t_lbl := AETHRA_THEME.label("✦ Mercador Errante · Relíquias da Estrada", 17, Color(0.55, 0.98, 0.92))
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t_lbl)
	vb.add_child(AETHRA_THEME.divider())
	_add_trader_btn(vb, "[1] 🧪 Pacote de Alquimia (3 Vida + 3 Mana + 4 Ervas) — 90 Ouro", Color(0.58, 0.96, 0.72), _buy_trader_offer.bind(1))
	_add_trader_btn(vb, "[2] 💎 Cofre Misterioso (Equipamento Épico/Lendário!) — 180 Ouro", Color(1.0, 0.86, 0.36), _buy_trader_offer.bind(2))
	_add_trader_btn(vb, "[3] 🐟 Peixe Raro + 2 Cristais Arcanos — 110 Ouro", Color(0.62, 0.86, 1.0), _buy_trader_offer.bind(3))
	var close_btn := Button.new()
	close_btn.text = "Fechar (ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	close_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	close_btn.pressed.connect(_close_trader_modal)
	vb.add_child(close_btn)

	# Painel de Seleção de Eventos Mundiais (tecla [J]).
	_selector_modal = Control.new()
	_selector_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_selector_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_selector_modal.visible = false
	_hud_layer.add_child(_selector_modal)

	var sbg := ColorRect.new()
	sbg.color = Color(0.012, 0.016, 0.026, 0.74)
	sbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	sbg.mouse_filter = Control.MOUSE_FILTER_STOP
	_selector_modal.add_child(sbg)

	var scenter := CenterContainer.new()
	scenter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_selector_modal.add_child(scenter)

	var spanel := PanelContainer.new()
	spanel.custom_minimum_size = Vector2(460, 0)
	spanel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	scenter.add_child(spanel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 7)
	spanel.add_child(svb)

	var stitle := AETHRA_THEME.label("⚡ Painel de Eventos Mundiais  [J]", 18, AETHRA_THEME.GOLD_BRIGHT)
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(stitle)

	_selector_status = AETHRA_THEME.dim("Nenhum evento ativo no momento.", 12)
	_selector_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(_selector_status)

	var active_row := HBoxContainer.new()
	active_row.add_theme_constant_override("separation", 8)
	svb.add_child(active_row)
	_selector_wp_btn = _make_small_btn("📍 Marcar Evento no Mapa", Color(0.62, 0.90, 1.0), _mark_active_event_waypoint)
	_selector_wp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	active_row.add_child(_selector_wp_btn)
	_selector_stop_btn = _make_small_btn("✕ Encerrar Evento", Color(1.0, 0.48, 0.42), _cancel_event_from_panel)
	_selector_stop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	active_row.add_child(_selector_stop_btn)

	svb.add_child(AETHRA_THEME.divider())
	var sub := AETHRA_THEME.dim("Escolha um evento para iniciar na sua região (clique ou teclas 1–8):", 11)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(sub)

	_add_trader_btn(svb, "[1] ★ Estrela Cadente — Pilar dourado + Fragmento Estelar", Color(1.0, 0.90, 0.42), _launch_from_panel.bind(&"meteoro"))
	_add_trader_btn(svb, "[2] ⚔ Caravana Sob Ataque — Salve mercadores na estrada", Color(1.0, 0.68, 0.28), _launch_from_panel.bind(&"caravana_emboscada"))
	_add_trader_btn(svb, "[3] ✦ Mercador Errante Raro — Tenda com relíquias exclusivas", Color(0.45, 0.96, 0.90), _launch_from_panel.bind(&"mercador_errante"))
	_add_trader_btn(svb, "[4] 🔥 Incursão de Guerra — Pira de saqueadores + Campeão", Color(1.0, 0.44, 0.36), _launch_from_panel.bind(&"incursao"))
	_add_trader_btn(svb, "[5] 🌋 Erupção do Vulcão de Ragnar — Meteoros + Cristal de Magma", Color(1.0, 0.48, 0.16), _launch_from_panel.bind(&"erupcao"))
	_add_trader_btn(svb, "[6] 🌉 Emboscada em Ponte — Defenda uma ponte destrutível", Color(0.95, 0.80, 0.46), _launch_from_panel.bind(&"emboscada"))
	_add_trader_btn(svb, "[7] 🏰 Cerco ao Portão de Fronteira — Defenda a fronteira (+150 Rep)", Color(0.96, 0.56, 0.86), _launch_from_panel.bind(&"cerco_portao"))
	_add_trader_btn(svb, "[8] 🏘 Invasão de Aldeia — Defenda ou reconstrua com Madeira/Pedra", Color(1.0, 0.64, 0.32), _launch_village_raid_from_panel)
	_add_trader_btn(svb, "🏚 Simular Queda de Aldeia (Testar Reconstrução Agora)", Color(0.86, 0.64, 0.54), _simulate_village_ruin_from_panel)

	svb.add_child(AETHRA_THEME.divider())
	var sclose := Button.new()
	sclose.text = "Fechar ([J] ou ESC)"
	sclose.focus_mode = Control.FOCUS_NONE
	sclose.add_theme_font_size_override("font_size", 12)
	sclose.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	sclose.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	sclose.pressed.connect(_close_selector_modal)
	svb.add_child(sclose)

func _make_small_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 6))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 6))
	b.pressed.connect(cb)
	return b

func is_open() -> bool:
	return (_trader_modal != null and _trader_modal.visible) or (_selector_modal != null and _selector_modal.visible)

func _open_selector_modal() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_refresh_selector_status()
	if _selector_modal != null:
		_selector_modal.visible = true

func _close_selector_modal() -> void:
	if _selector_modal != null:
		_selector_modal.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_selector_status() -> void:
	if _selector_status == null:
		return
	var has_ev := not _active.is_empty()
	if has_ev:
		var title := String(_active.get("title", "Evento"))
		var d_txt := ""
		if player != null and _active.has("pos"):
			var p2 := Vector2(player.global_position.x, player.global_position.z)
			d_txt = " · %.0f m" % p2.distance_to(_active["pos"] as Vector2)
		var mins := int(maxf(_remaining_time, 0.0)) / 60
		var secs := int(maxf(_remaining_time, 0.0)) % 60
		_selector_status.text = "Ativo: %s%s (%d:%02d)" % [title, d_txt, mins, secs]
		_selector_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	else:
		_selector_status.text = "Nenhum evento ativo no momento."
		_selector_status.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	if _selector_wp_btn != null:
		_selector_wp_btn.disabled = not has_ev
	if _selector_stop_btn != null:
		_selector_stop_btn.disabled = not has_ev

func _launch_from_panel(kind: StringName) -> void:
	_close_selector_modal()
	_prefer_near_player = true
	start_event(kind)
	_prefer_near_player = false
	if not _active.is_empty() and _active.has("pos"):
		waypoint_requested.emit(_active["pos"] as Vector2, String(_active.get("title", "Evento")))

func _mark_active_event_waypoint() -> void:
	if not _active.is_empty() and _active.has("pos"):
		waypoint_requested.emit(_active["pos"] as Vector2, String(_active.get("title", "Evento")))
		status_message.emit("📍 Destino marcado no mapa: %s" % String(_active.get("title", "Evento")))
	_close_selector_modal()

func _cancel_event_from_panel() -> void:
	_clear_active_event("Evento encerrado pelo painel.")
	_refresh_selector_status()

func _launch_village_raid_from_panel() -> void:
	_close_selector_modal()
	get_tree().call_group("village_raids_sys", "start_village_raid", true)

func _simulate_village_ruin_from_panel() -> void:
	_close_selector_modal()
	get_tree().call_group("village_raids_sys", "simulate_raid_fall")

func _add_trader_btn(parent: VBoxContainer, txt: String, col: Color, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.50), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	parent.add_child(b)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if _trader_modal != null and _trader_modal.visible:
		match ke.keycode:
			KEY_ESCAPE:
				_close_trader_modal()
			KEY_1, KEY_KP_1:
				_buy_trader_offer(1)
			KEY_2, KEY_KP_2:
				_buy_trader_offer(2)
			KEY_3, KEY_KP_3:
				_buy_trader_offer(3)
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if _selector_modal != null and _selector_modal.visible:
		match ke.keycode:
			KEY_ESCAPE, KEY_J, KEY_F7:
				_close_selector_modal()
			KEY_1, KEY_KP_1:
				_launch_from_panel(&"meteoro")
			KEY_2, KEY_KP_2:
				_launch_from_panel(&"caravana_emboscada")
			KEY_3, KEY_KP_3:
				_launch_from_panel(&"mercador_errante")
			KEY_4, KEY_KP_4:
				_launch_from_panel(&"incursao")
			KEY_5, KEY_KP_5:
				_launch_from_panel(&"erupcao")
			KEY_6, KEY_KP_6:
				_launch_from_panel(&"emboscada")
			KEY_7, KEY_KP_7:
				_launch_from_panel(&"cerco_portao")
			KEY_8, KEY_KP_8:
				_launch_village_raid_from_panel()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_J or ke.keycode == KEY_F7:
		if not _any_other_modal_open():
			_open_selector_modal()
			get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E and _near_collectible and not _active.is_empty():
		if _active.get("kind", &"") == &"mercador_errante":
			_open_trader_modal()
		else:
			_collect_event_objective()
		get_viewport().set_input_as_handled()

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _pick_spot(spots: Array) -> Dictionary:
	if spots.is_empty():
		return {}
	if _prefer_near_player and player != null:
		var p2 := Vector2(player.global_position.x, player.global_position.z)
		var best: Dictionary = spots[0]
		var best_d := INF
		for s in spots:
			var d := p2.distance_to((s as Dictionary)["pos"] as Vector2)
			if d < best_d:
				best_d = d
				best = s as Dictionary
		return best
	return spots[_rng.randi() % spots.size()] as Dictionary

func trigger_next_event() -> void:
	var kind: StringName = EVENT_CYCLE[_cycle_idx % EVENT_CYCLE.size()]
	_cycle_idx += 1
	start_event(kind)

func start_event(kind: StringName) -> void:
	_clear_active_event("")
	match kind:
		&"erupcao":
			_start_volcano_eruption()
		&"incursao":
			_start_warband_raid()
		&"emboscada":
			_start_bridge_ambush()
		&"caravana_emboscada":
			_start_caravan_ambush()
		&"mercador_errante":
			_start_wandering_trader()
		&"cerco_portao":
			_start_border_gate_siege()
		_:
			_start_shooting_star()

func _start_shooting_star() -> void:
	var spot: Dictionary = _pick_spot(METEOR_SPOTS)
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"meteoro",
		"title": "Estrela Cadente · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": true,
		"prompt": "[E] Coletar Fragmento Estelar (+200 Ouro · +140 XP)",
		"color": Color(1.0, 0.88, 0.36),
	}
	_remaining_time = 210.0

	_event_node = Node3D.new()
	_event_node.name = "EventoEstrela"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)

	# Meteorito incandescente no centro + pilar de luz dourada visível a quilômetros!
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 1.15; sm.height = 1.9; sm.radial_segments = 8; sm.rings = 5
	rock.mesh = sm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.86, 0.38)
	rmat.emission_enabled = true; rmat.emission = Color(1.0, 0.78, 0.25); rmat.emission_energy_multiplier = 3.6
	rock.material_override = rmat
	rock.position.y = 0.85
	_event_node.add_child(rock)

	_add_sky_beacon(_event_node, Color(1.0, 0.88, 0.42, 0.34), 190.0, 1.8)
	_add_event_light(_event_node, Color(1.0, 0.86, 0.40), 3.4, 38.0)
	_add_event_label(_event_node, "★ Fragmento Estelar [E]", Color(1.0, 0.94, 0.62), 3.2)
	add_child(_event_node)
	_announce_event("Uma Estrela Cadente atingiu %s! Siga o pilar dourado!" % String(spot["nome"]))

func _start_volcano_eruption() -> void:
	var vc := Vector2(3400.0, 2300.0)
	var collect_pos := Vector2(3020.0, 1980.0)
	var gh := world_map.get_height(collect_pos.x, collect_pos.y)
	_active = {
		"kind": &"erupcao",
		"title": "Erupção do Vulcão de Ragnar",
		"pos": collect_pos,
		"pos3": Vector3(collect_pos.x, gh, collect_pos.y),
		"volcano_pos": vc,
		"collectible": true,
		"prompt": "[E] Recolher Cristal de Magma (+220 Ouro · +3 Ferro)",
		"color": Color(1.0, 0.38, 0.10),
	}
	_remaining_time = 120.0
	_bomb_timer = 1.0

	_event_node = Node3D.new()
	_event_node.name = "EventoErupcao"
	add_child(_event_node)

	# Cristal de Magma ejetado na encosta do vulcão.
	var crystal_grp := Node3D.new()
	crystal_grp.position = Vector3(collect_pos.x, gh, collect_pos.y)
	var cm := CylinderMesh.new(); cm.top_radius = 0.08; cm.bottom_radius = 0.85; cm.height = 3.2; cm.radial_segments = 6
	var cmi := MeshInstance3D.new(); cmi.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.42, 0.12)
	cmat.emission_enabled = true; cmat.emission = Color(1.0, 0.34, 0.06); cmat.emission_energy_multiplier = 3.4
	cmi.material_override = cmat; cmi.position.y = 1.5
	crystal_grp.add_child(cmi)
	_add_sky_beacon(crystal_grp, Color(1.0, 0.40, 0.10, 0.32), 180.0, 2.2)
	_add_event_light(crystal_grp, Color(1.0, 0.40, 0.10), 3.6, 40.0)
	_add_event_label(crystal_grp, "🌋 Cristal de Magma [E]", Color(1.0, 0.72, 0.42), 4.0)
	_event_node.add_child(crystal_grp)

	if atmosphere != null and atmosphere.has_signal("thunder_struck"):
		atmosphere.thunder_struck.emit(0.95)
	_announce_event("O Vulcão de Ragnar entrou em erupção! Meteoros de lava caem nas encostas!")

func _start_warband_raid() -> void:
	var spot: Dictionary = _pick_spot(RAID_SPOTS)
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"incursao",
		"title": "Incursão de Guerra · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": false,
		"spawned_mobs": false,
		"lv": int(spot["lv"]),
		"color": Color(1.0, 0.32, 0.28),
	}
	_remaining_time = 240.0

	_event_node = Node3D.new()
	_event_node.name = "EventoIncursao"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)
	# Pira de sinalização de guerra (fogo + coluna de fumaça laranja visível à distância).
	var pyre := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.65; pm.bottom_radius = 1.25; pm.height = 2.4; pm.radial_segments = 7
	pyre.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.28, 0.16, 0.12)
	pmat.emission_enabled = true; pmat.emission = Color(1.0, 0.36, 0.08); pmat.emission_energy_multiplier = 2.6
	pyre.material_override = pmat; pyre.position.y = 1.1
	_event_node.add_child(pyre)
	_add_sky_beacon(_event_node, Color(1.0, 0.34, 0.16, 0.28), 165.0, 2.4)
	_add_event_light(_event_node, Color(1.0, 0.42, 0.16), 3.0, 32.0)
	_add_event_label(_event_node, "⚔ Incursão de Guerra — Derrote o Bando!", Color(1.0, 0.56, 0.44), 3.6)
	add_child(_event_node)
	_announce_event("Um Bando de Guerra acendeu uma pira na %s! Elimine os saqueadores!" % String(spot["nome"]))

func _start_bridge_ambush() -> void:
	var bridges_arr := world_map.continental_bridges()
	if bridges_arr.is_empty():
		_start_warband_raid()
		return
	# Escolhe uma ponte sobre água para a emboscada.
	var candidates: Array[Dictionary] = []
	for br in bridges_arr:
		if not bool(br.get("is_magma", false)):
			candidates.append(br)
	var chosen: Dictionary = _pick_spot(candidates) if not candidates.is_empty() else bridges_arr[0]
	var pos2: Vector2 = chosen["pos"]
	var dir2: Vector2 = (chosen["dir"] as Vector2).normalized()
	var approach := pos2 + dir2 * (float(chosen["width"]) * 0.65 + 14.0)
	var gh := world_map.get_height(approach.x, approach.y)
	_active = {
		"kind": &"emboscada",
		"title": "Emboscada · %s" % String(chosen["nome"]),
		"pos": approach,
		"pos3": Vector3(approach.x, gh, approach.y),
		"bridge_id": String(chosen["id"]),
		"bridge_name": String(chosen["nome"]),
		"collectible": false,
		"spawned_mobs": false,
		"lv": 10,
		"color": Color(1.0, 0.58, 0.20),
	}
	_remaining_time = 210.0
	_bridge_dmg_timer = 5.0

	_event_node = Node3D.new()
	_event_node.name = "EventoEmboscada"
	_event_node.position = Vector3(approach.x, gh, approach.y)
	_add_sky_beacon(_event_node, Color(1.0, 0.52, 0.18, 0.28), 150.0, 2.0)
	_add_event_label(_event_node, "⚔ Defenda a %s!" % String(chosen["nome"]), Color(1.0, 0.78, 0.42), 3.8)
	add_child(_event_node)
	_announce_event("Saqueadores estão atacando a %s! Defenda a ponte antes que desabe!" % String(chosen["nome"]))

func _start_caravan_ambush() -> void:
	var spot: Dictionary = _pick_spot(ROAD_EVENT_SPOTS)
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"caravana_emboscada",
		"title": "Caravana Sob Ataque · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": false,
		"spawned_mobs": false,
		"lv": int(spot["lv"]),
		"color": Color(1.0, 0.62, 0.22),
	}
	_remaining_time = 240.0
	_event_node = Node3D.new()
	_event_node.name = "EventoCaravana"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)
	# Carruagem medieval completa cercada com cavalo articulado, cocheiro e mercador animados!
	var race_id := String(world_map.get_biome_id(pos2.x, pos2.y))
	var crig := WorldCaravans.build_caravan_assembly(_event_node, Color("#245294"), Color("#e8be4c"), Color("#6e3e22"), race_id, false, 3)
	_active["caravan_rig"] = crig
	_add_sky_beacon(_event_node, Color(1.0, 0.60, 0.18, 0.28), 160.0, 2.0)
	_add_event_light(_event_node, Color(1.0, 0.68, 0.24), 2.8, 28.0)
	_add_event_label(_event_node, "⚔ Salve a Caravana Mercante!", Color(1.0, 0.82, 0.42), 3.9)
	add_child(_event_node)
	_announce_event("Uma Caravana Mercante está sendo emboscada na %s! Salve os mercadores!" % String(spot["nome"]))

func _start_wandering_trader() -> void:
	var spot: Dictionary = _pick_spot(ROAD_EVENT_SPOTS)
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"mercador_errante",
		"title": "Mercador Errante · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": true,
		"prompt": "[E] Negociar com o Mercador Errante (Relíquias Raras!)",
		"color": Color(0.36, 0.96, 0.88),
	}
	_remaining_time = 240.0
	_event_node = Node3D.new()
	_event_node.name = "EventoMercadorErrante"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)
	var tent := MeshInstance3D.new()
	var tm := CylinderMesh.new(); tm.top_radius = 0.12; tm.bottom_radius = 2.4; tm.height = 3.2; tm.radial_segments = 6
	tent.mesh = tm; tent.position = Vector3(0.0, 1.6, 0.0)
	var tmat := StandardMaterial3D.new(); tmat.albedo_color = Color("#1e6d74"); tmat.roughness = 0.85
	tent.material_override = tmat
	_event_node.add_child(tent)
	_add_sky_beacon(_event_node, Color(0.35, 0.96, 0.88, 0.26), 165.0, 1.8)
	_add_event_light(_event_node, Color(0.38, 0.96, 0.90), 3.2, 32.0)
	_add_event_label(_event_node, "✦ Mercador Errante [E]", Color(0.58, 0.98, 0.94), 3.8)
	add_child(_event_node)
	_announce_event("Um Mercador Errante raro montou tenda na %s! Aproveite antes que parta!" % String(spot["nome"]))

func _open_trader_modal() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	if _trader_modal != null:
		_trader_modal.visible = true

func _close_trader_modal() -> void:
	if _trader_modal != null:
		_trader_modal.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _buy_trader_offer(slot: int) -> void:
	if profile == null:
		return
	if slot == 1:
		if not profile.spend_gold(90):
			status_message.emit("Ouro insuficiente (precisa de 90 Ouro).")
			return
		profile.add_potion("vida", 3)
		profile.add_potion("mana", 3)
		profile.add_material("erva", 4)
		status_message.emit("✦ Comprou Pacote de Alquimia (+3 Vida · +3 Mana · +4 Ervas)!")
	elif slot == 2:
		if not profile.spend_gold(180):
			status_message.emit("Ouro insuficiente (precisa de 180 Ouro).")
			return
		var drop := RewardService.grant("sub_chefe", profile, _rng)
		var granted: Array = drop.get("concedidos", [])
		var iname := String((granted[0] as Dictionary).get("item", "Relíquia")) if not granted.is_empty() else "Suprimentos"
		status_message.emit("💎 Cofre Misterioso aberto! Recebeu: %s" % iname)
	elif slot == 3:
		if not profile.spend_gold(110):
			status_message.emit("Ouro insuficiente (precisa de 110 Ouro).")
			return
		profile.add_material("peixe_raro", 1)
		profile.add_material("cristal", 2)
		status_message.emit("✦ Comprou 1 Peixe Raro + 2 Cristais Arcanos!")
	profile_changed.emit()

func _process(delta: float) -> void:
	if world_map == null or player == null:
		return

	if _active.is_empty():
		_next_event_timer -= delta
		if _next_event_timer <= 0.0:
			_next_event_timer = _rng.randf_range(160.0, 260.0)
			trigger_next_event()
		return

	_remaining_time -= delta
	if _remaining_time <= 0.0:
		_clear_active_event("O evento mundial '%s' terminou." % String(_active["title"]))
		return

	var kind: StringName = _active["kind"]
	var p := player.global_position
	var ev_pos3: Vector3 = _active["pos3"]
	var dist := p.distance_to(ev_pos3)

	# 1. Meteoros de lava voando durante a erupção do vulcão.
	if kind == &"erupcao":
		_update_volcano_bombs(delta, p)
	elif kind == &"caravana_emboscada" and _active.has("caravan_rig"):
		var crig: Dictionary = _active["caravan_rig"]
		var t_now := float(Time.get_ticks_msec()) * 0.001
		WorldCaravans._animate_horse(crig, 0.0, t_now, 0.0, delta)
		var da: AnimationPlayer = crig.get("driver_anim")
		if da != null:
			WorldCaravans._ensure_anim(da, "UAL1/Sitting_Idle", 1.0)
		var pa: AnimationPlayer = crig.get("passenger_anim")
		if pa != null:
			WorldCaravans._ensure_anim(pa, "UAL1/Sitting_Idle", 0.92)

	# 2. Spawna os monstros de incursão/emboscada/cerco quando o jogador chega dentro de 210 m (colisão ativa!).
	if (kind == &"incursao" or kind == &"emboscada" or kind == &"caravana_emboscada" or kind == &"cerco_portao") and not bool(_active.get("spawned_mobs", false)):
		if dist < 210.0:
			_spawn_event_monsters()

	# 3. Checa vitória em incursão/emboscada/cerco (todos os monstros derrotados) e ondas de cerco.
	if bool(_active.get("spawned_mobs", false)):
		var alive := 0
		for m in _monsters:
			if is_instance_valid(m):
				var mf = m.get("fighter")
				if mf == null or not bool(mf.get("dead")):
					alive += 1
		if alive == 0:
			if kind == &"cerco_portao" and int(_active.get("wave", 1)) < 2:
				_active["wave"] = 2
				status_message.emit("🏰 ONDA 2 DO CERCO! O Comandante de Cerco avançou sobre o %s!" % String(_active.get("gate_name", "Portão")))
				_spawn_siege_wave_2()
				return
			_grant_combat_event_victory()
			return
		if kind == &"emboscada":
			_bridge_dmg_timer -= delta
			if _bridge_dmg_timer <= 0.0:
				_bridge_dmg_timer = 4.5
				_damage_ambushed_bridge()

	# 4. Prompt [E] para eventos coletáveis (Estrela Cadente / Cristal de Magma).
	_check_timer += delta
	if _check_timer >= 0.18:
		_check_timer = 0.0
		_near_collectible = bool(_active.get("collectible", false)) and dist <= 7.0
		if _prompt_panel != null:
			_prompt_panel.visible = _near_collectible
			if _near_collectible:
				_prompt_label.text = String(_active.get("prompt", "[E] Coletar"))

func _spawn_event_monsters() -> void:
	_active["spawned_mobs"] = true
	_monsters.clear()
	var center: Vector2 = _active["pos"]
	var lv: int = int(_active.get("lv", 8))
	var count := 4
	var is_caravan_ev := StringName(_active.get("kind", &"")) == &"caravana_emboscada"
	for i in count + 1:
		var is_boss := i == count
		var a := TAU * float(i) / float(count)
		var r := (6.8 if is_boss else 7.6) if is_caravan_ev else (0.0 if is_boss else 5.8)
		var ang := (a + 0.4) if is_boss else a
		var mx := center.x + cos(ang) * r
		var mz := center.y + sin(ang) * r
		var my := world_map.get_height(mx, mz) + 1.2
		var mob := WorldMonsterScript.new()
		var sp := "Puglin" if (i % 2 == 0 or is_boss) else "Imp"
		var mname := "Campeão de Guerra" if is_boss else "Saqueador da Incursão"
		mob.setup_monster(sp, mname, 3 if is_boss else 2, lv + (3 if is_boss else 0),
			world_map, 110 if is_boss else 42, 1.48 if is_boss else 1.08)
		if is_boss:
			mob.is_boss_tier = true
			mob.boss_title = "Campeão de Incursão"
		mob.respawn_time = 9999.0
		mob.position = Vector3(mx, my, mz) - _event_node.position
		_event_node.add_child(mob)
		_monsters.append(mob)

func _damage_ambushed_bridge() -> void:
	if landmarks == null:
		return
	var bid := String(_active.get("bridge_id", ""))
	for br in landmarks.bridges:
		if is_instance_valid(br) and String(br.bridge_id) == bid:
			if bool(br.get("_broken")):
				_clear_active_event("A %s desabou na emboscada!" % String(_active.get("bridge_name", "Ponte")))
				return
			if br.has_method("take_damage"):
				br.call("take_damage", {"dano": 24.0, "elemento": "fisico"})
			if bool(br.get("_broken")):
				_clear_active_event("A %s desabou na emboscada!" % String(_active.get("bridge_name", "Ponte")))
			break

func _update_volcano_bombs(delta: float, player_pos: Vector3) -> void:
	var vc: Vector2 = _active["volcano_pos"]
	if Vector2(player_pos.x, player_pos.z).distance_to(vc) > 1500.0:
		return
	_bomb_timer -= delta
	if _bomb_timer <= 0.0 and _lava_bombs.size() < 6:
		_bomb_timer = _rng.randf_range(1.6, 3.0)
		var vh := world_map.get_height_fast(vc.x, vc.y) + 28.0
		var ang := _rng.randf() * TAU
		var spd := _rng.randf_range(38.0, 82.0)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 2.4; sm.height = 4.8; sm.radial_segments = 8; sm.rings = 5
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.56, 0.14)
		mat.emission_enabled = true; mat.emission = Color(1.0, 0.38, 0.05); mat.emission_energy_multiplier = 4.0
		mi.material_override = mat
		mi.position = Vector3(vc.x, vh, vc.y)
		_event_node.add_child(mi)
		_lava_bombs.append({
			"node": mi,
			"vel": Vector3(cos(ang) * spd, _rng.randf_range(42.0, 68.0), sin(ang) * spd),
		})
	var keep: Array[Dictionary] = []
	for b in _lava_bombs:
		var node: MeshInstance3D = b["node"]
		if not is_instance_valid(node):
			continue
		var vel: Vector3 = b["vel"]
		vel.y -= 28.0 * delta
		node.position += vel * delta
		b["vel"] = vel
		var gh := world_map.get_height_fast(node.position.x, node.position.z)
		if node.position.y <= gh:
			node.queue_free()
		else:
			keep.append(b)
	_lava_bombs = keep

func _collect_event_objective() -> void:
	var kind: StringName = _active["kind"]
	var gold_r := 220 if kind == &"erupcao" else 200
	var xp_r := 140
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(xp_r)
		if kind == &"erupcao":
			profile.add_material("ferro", 3)
		else:
			profile.add_material("tecido", 2)
			profile.add_material("ferro", 2)
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var def := ItemCatalog.definition(item_id)
			drop_txt = " · Item: " + (def.nome if def != null else item_id)
	profile_changed.emit()
	Sfx.play("coins", Vector3.INF, -2.0)
	Sfx.play("level_up", Vector3.INF, -8.0)
	var msg := "Evento concluído! +%d Ouro · +%d XP%s" % [gold_r, xp_r, drop_txt]
	_clear_active_event(msg)

func _grant_combat_event_victory() -> void:
	var kind: StringName = _active["kind"]
	var gold_r := 340 if kind == &"cerco_portao" else (260 if kind == &"incursao" else 240)
	var xp_r := 220 if kind == &"cerco_portao" else 150
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(xp_r)
		if kind == &"cerco_portao":
			profile.add_material("ferro", 3)
			profile.add_material("cristal", 2)
			var ra := String(_active.get("raca_a", "humano"))
			var rb := String(_active.get("raca_b", "elfo"))
			get_tree().call_group("reputation_sys", "grant_reputation", ra, 150, "Cerco de Fronteira")
			if rb != "" and rb != ra:
				get_tree().call_group("reputation_sys", "grant_reputation", rb, 150, "Cerco de Fronteira")
		elif kind == &"caravana_emboscada":
			profile.add_material("tecido", 3)
			profile.add_potion("vida", 2)
		else:
			profile.add_material("madeira", 3)
			profile.add_material("ferro", 2)
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var def := ItemCatalog.definition(item_id)
			drop_txt = " · Item: " + (def.nome if def != null else item_id)
	profile_changed.emit()
	var prefix := "🏰 Portão defendido (+150 Rep nos 2 reinos)!" if kind == &"cerco_portao" else ("Ponte salva!" if kind == &"emboscada" else ("Caravana salva!" if kind == &"caravana_emboscada" else "Bando de Guerra derrotado!"))
	_clear_active_event("%s +%d Ouro · +%d XP%s" % [prefix, gold_r, xp_r, drop_txt])

func _start_border_gate_siege() -> void:
	var gates := WORLD_MONUMENTS.border_gates()
	if gates.is_empty():
		_start_warband_raid()
		return
	var gate: Dictionary = _pick_spot(gates)
	var pos2: Vector2 = gate["pos"] as Vector2
	var gh := world_map.get_height(pos2.x, pos2.y)
	var gname := String(gate["nome"])
	var ra := String(gate.get("raca_a", &"humano"))
	var rb := String(gate.get("raca_b", &"elfo"))
	_active = {
		"kind": &"cerco_portao",
		"title": "Cerco ao %s" % gname,
		"gate_name": gname,
		"raca_a": ra,
		"raca_b": rb,
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": false,
		"spawned_mobs": false,
		"wave": 1,
		"lv": 12,
		"color": Color(0.96, 0.42, 0.82),
	}
	_remaining_time = 270.0

	_event_node = Node3D.new()
	_event_node.name = "EventoCercoPortao"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)
	add_child(_event_node)

	# Braseiros de cerco, barricadas de estacas e sinalizador de alerta carmesim
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#5a3b20"); wood_mat.roughness = 0.90
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.36, 0.14)
	fire_mat.emission_enabled = true; fire_mat.emission = Color(1.0, 0.32, 0.08); fire_mat.emission_energy_multiplier = 3.2
	for sx in [-5.8, 5.8]:
		var braz := MeshInstance3D.new()
		var bm := CylinderMesh.new(); bm.top_radius = 0.55; bm.bottom_radius = 0.38; bm.height = 1.6; bm.radial_segments = 8
		braz.mesh = bm; braz.material_override = wood_mat; braz.position = Vector3(sx, 0.8, 0.0)
		_event_node.add_child(braz)
		var fl := MeshInstance3D.new()
		var fm := SphereMesh.new(); fm.radius = 0.48; fm.height = 0.85; fm.radial_segments = 7; fm.rings = 5
		fl.mesh = fm; fl.material_override = fire_mat; fl.position = Vector3(sx, 1.85, 0.0)
		_event_node.add_child(fl)

	_add_sky_beacon(_event_node, Color(0.96, 0.34, 0.68, 0.34), 195.0, 2.5)
	_add_event_light(_event_node, Color(1.0, 0.42, 0.24), 3.4, 38.0)
	_add_event_label(_event_node, "🏰 CERCO AO %s — Defenda a Fronteira!" % gname.to_upper(), Color(1.0, 0.72, 0.88), 4.2)
	_announce_event("Hordas sitiaram o %s! Defenda o portão em 2 ondas para ganhar +150 Reputação nos dois reinos!" % gname)

func _spawn_siege_wave_2() -> void:
	if _event_node == null or not is_instance_valid(_event_node):
		return
	_monsters.clear()
	var center: Vector2 = _active["pos"] as Vector2
	var lv: int = int(_active.get("lv", 12)) + 2
	for i in 4:
		var is_cmd := i == 3
		var ang := TAU * float(i) / 4.0 + 0.5
		var rad := 7.5 if is_cmd else 9.2
		var mx := center.x + cos(ang) * rad
		var mz := center.y + sin(ang) * rad
		var my := world_map.get_height(mx, mz) + 1.2
		var mob := WorldMonsterScript.new()
		var sp := "Puglin" if (is_cmd or i % 2 == 0) else "Imp"
		var mname := "Comandante de Cerco" if is_cmd else "Invasor de Elite"
		mob.setup_monster(sp, mname, 3 if is_cmd else 2, lv + (4 if is_cmd else 1),
			world_map, 155 if is_cmd else 56, 1.62 if is_cmd else 1.15)
		if is_cmd:
			mob.is_boss_tier = true
			mob.boss_title = "Comandante do Cerco de Fronteira"
		mob.respawn_time = 9999.0
		mob.position = Vector3(mx, my, mz) - _event_node.position
		_event_node.add_child(mob)
		_monsters.append(mob)

func _announce_event(msg: String) -> void:
	event_started.emit(_active.duplicate())
	Sfx.play("event_bell", Vector3.INF, 0.0, 1.0)
	status_message.emit("⚡ EVENTO MUNDIAL: " + msg)

func _clear_active_event(msg: String) -> void:
	_close_trader_modal()
	_active.clear()
	_near_collectible = false
	_monsters.clear()
	_lava_bombs.clear()
	if _prompt_panel != null:
		_prompt_panel.visible = false
	if _event_node != null and is_instance_valid(_event_node):
		_event_node.queue_free()
	_event_node = null
	if msg != "":
		event_ended.emit(msg)
		status_message.emit(msg)

static func _add_sky_beacon(parent: Node3D, col: Color, height: float, rad: float) -> void:
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad * 0.35; cyl.bottom_radius = rad; cyl.height = height; cyl.radial_segments = 10
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = 2.4
	beam.material_override = mat
	beam.position.y = height * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	beam.visibility_range_end = 2600.0
	parent.add_child(beam)

static func _add_event_light(parent: Node3D, col: Color, energy: float, rng_m: float) -> void:
	var lt := OmniLight3D.new()
	lt.light_color = col; lt.light_energy = energy; lt.omni_range = rng_m
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true; lt.distance_fade_begin = 110.0; lt.distance_fade_length = 35.0
	lt.position.y = 3.2
	parent.add_child(lt)

static func _add_event_label(parent: Node3D, txt: String, col: Color, y_off: float) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26; lbl.pixel_size = 0.010; lbl.outline_size = 6
	lbl.modulate = col
	lbl.position.y = y_off
	lbl.visibility_range_end = 90.0
	parent.add_child(lbl)
