class_name WorldProfessions
extends Node3D
## Pacote F — Profissões de Mundo Aberto de Aethra:
## 1. Pesca ([P] perto de qualquer água ou de cima do Barco à Vela):
##    boia 3D na superfície, espera com ondas, fisgada interativa e peixes regionais/raros.
## 2. Mineração: 18 veios de Ferro, Minério Bruto e Cristal Arcano em Eldros, Ragnar e Samodyr ([E]).
## 3. Forja & Ferreiro nas 6 Capitais ([E]):
##    - Aprimorar arma equipada (+1 até +5: +10% dano, +3% velocidade, +2 nível por grau)
##    - Fundir Minério em Lingotes de Ferro (ajuda na construção do Barco!)
##    - Destilar Poções de Vida e Mana.

signal status_message(text: String)
signal profile_changed
signal equipment_upgraded

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const VEIN_RESPAWN := 115.0
const FORGE_INTERACT_RADIUS := 6.8
const MAX_UPGRADE_RANK := 5

const ENCHANT_ORDER := ["fogo", "gelo", "raio", "sombrio"]
const ENCHANTS := {
	"fogo": {
		"id": "fogo", "nome": "Chama Dracônica", "tag": "🔥 Fogo",
		"desc": "+14% dano ígneo extra + explosão de brasas",
		"gold": 140, "ferro": 2, "cristal": 2, "color": Color(1.0, 0.46, 0.14),
	},
	"gelo": {
		"id": "gelo", "nome": "Geada de Eldros", "tag": "❄ Gelo",
		"desc": "+8% dano gélido + lentidão (-35% vel. por 3s)",
		"gold": 140, "ferro": 2, "cristal": 2, "color": Color(0.38, 0.88, 1.0),
	},
	"raio": {
		"id": "raio", "nome": "Tempestade Élfica", "tag": "⚡ Raio",
		"desc": "+16% choque + raio em cadeia em inimigos próximos",
		"gold": 180, "ferro": 2, "cristal": 3, "color": Color(1.0, 0.92, 0.34),
	},
	"sombrio": {
		"id": "sombrio", "nome": "Véu de Samodyr", "tag": "☠ Sombrio",
		"desc": "Roubo de Vida de 8% sobre todo dano causado",
		"gold": 180, "ferro": 2, "cristal": 3, "color": Color(0.76, 0.38, 1.0),
	},
}
const WOOD_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const ROCK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"

const FISH_BY_REGION := {
	&"lago":       {"common": "Truta de Aethra",   "rare": "Carpa Dourada"},
	&"orc":        {"common": "Bagre do Brejo",    "rare": "Enguia Esmeralda"},
	&"elfo":       {"common": "Salmão Lunar",      "rare": "Peixe-Estrela"},
	&"oceano":     {"common": "Atum Oceânico",     "rare": "Leviatã-Anão"},
	&"padrao":     {"common": "Perca Prateada",    "rare": "Truta Real"},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var sailing_system

var _rng := RandomNumberGenerator.new()
var _veins: Array[Dictionary] = []
var _forges: Array[Dictionary] = []
var _near_vein: Dictionary = {}
var _near_forge: Dictionary = {}
var _check_timer: float = 0.0
var _was_captured: bool = false

# Estado da pesca interativa
var _fishing: bool = false
var _fish_bite: bool = false
var _fish_timer: float = 0.0
var _fish_region: StringName = &"padrao"
var _bobber: Node3D
var _bobber_pos: Vector3 = Vector3.ZERO
var _fish_time: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _fish_panel: PanelContainer
var _fish_label: Label
var _modal_root: Control
var _modal_title: Label
var _modal_info: Label
var _forge_box: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_sailing = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	sailing_system = p_sailing
	_rng.randomize()
	_build_veins()
	_build_forges()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

# --- Catálogo de veios de minério e forjas das 6 capitais --------------------

func _build_veins() -> void:
	_veins.clear()
	var spots := [
		# Monte Eldros & Território dos Anões (Ferro e Cristal)
		{"tipo": "minerio", "nome": "Veio de Minério Bruto", "qtd": 2, "pos": Vector2(1820, -2380)},
		{"tipo": "ferro",   "nome": "Veio de Ferro Puro",    "qtd": 2, "pos": Vector2(2040, -2180)},
		{"tipo": "cristal", "nome": "Cristal das Montanhas", "qtd": 1, "pos": Vector2(1690, -2520)},
		{"tipo": "minerio", "nome": "Veio de Minério Bruto", "qtd": 2, "pos": Vector2(2460, -1720)},
		{"tipo": "ferro",   "nome": "Veio de Ferro Puro",    "qtd": 2, "pos": Vector2(1180, -1420)},
		# Forte de Ragnar & Vulcão (Obsidiana/Ferro/Cristal)
		{"tipo": "minerio", "nome": "Minério Vulcânico",     "qtd": 2, "pos": Vector2(3020, 1820)},
		{"tipo": "ferro",   "nome": "Veio de Ferro Negro",   "qtd": 2, "pos": Vector2(3280, 1620)},
		{"tipo": "cristal", "nome": "Cristal de Brasa",      "qtd": 1, "pos": Vector2(3320, 2080)},
		{"tipo": "minerio", "nome": "Minério Vulcânico",     "qtd": 2, "pos": Vector2(2360, 2480)},
		# Samodyr (Cristal Sombrio & Minério)
		{"tipo": "cristal", "nome": "Cristal do Véu",        "qtd": 1, "pos": Vector2(3190, -1120)},
		{"tipo": "minerio", "nome": "Veio Sombrio",          "qtd": 2, "pos": Vector2(3420, -1340)},
		{"tipo": "cristal", "nome": "Cristal do Véu",        "qtd": 1, "pos": Vector2(2760, -1820)},
		# Asmeridios, Elysiania & Oritio (veios acessíveis cedo)
		{"tipo": "minerio", "nome": "Veio de Minério Bruto", "qtd": 2, "pos": Vector2(-3090, 1490)},
		{"tipo": "ferro",   "nome": "Veio de Ferro",         "qtd": 2, "pos": Vector2(-2680, 480)},
		{"tipo": "minerio", "nome": "Veio de Minério Bruto", "qtd": 2, "pos": Vector2(-620, -2220)},
		{"tipo": "cristal", "nome": "Cristal Élfico",        "qtd": 1, "pos": Vector2(-810, -2030)},
		{"tipo": "minerio", "nome": "Veio do Pântano",       "qtd": 2, "pos": Vector2(-2890, -1290)},
		{"tipo": "ferro",   "nome": "Veio do Lago Leste",    "qtd": 2, "pos": Vector2(490, -80)},
		# --- Troncos & Bosques de Corte (Madeira para Construção e Barco!) ---
		{"tipo": "madeira", "nome": "Carvalho de Asmeridios", "qtd": 3, "pos": Vector2(-3085, 1345)},
		{"tipo": "madeira", "nome": "Carvalho de Asmeridios", "qtd": 3, "pos": Vector2(-3040, 1440)},
		{"tipo": "madeira", "nome": "Carvalho de Asmeridios", "qtd": 3, "pos": Vector2(-3285, 1520)},
		{"tipo": "madeira", "nome": "Bosque da Estrada Real", "qtd": 3, "pos": Vector2(-2890, 1080)},
		{"tipo": "madeira", "nome": "Bosque de Trigo",        "qtd": 3, "pos": Vector2(-2520, 480)},
		{"tipo": "madeira", "nome": "Tronco da Colina Sul",   "qtd": 3, "pos": Vector2(-2180, 1490)},
		{"tipo": "madeira", "nome": "Bosque do Lago Oeste",   "qtd": 3, "pos": Vector2(-540, -240)},
		{"tipo": "madeira", "nome": "Bosque do Lago Sul",     "qtd": 3, "pos": Vector2(-260, 340)},
		{"tipo": "madeira", "nome": "Bosque do Lago Norte",   "qtd": 3, "pos": Vector2(180, -610)},
		{"tipo": "madeira", "nome": "Cedro de Elysiania",     "qtd": 4, "pos": Vector2(-580, -1980)},
		{"tipo": "madeira", "nome": "Cedro de Elysiania",     "qtd": 4, "pos": Vector2(-840, -2190)},
		{"tipo": "madeira", "nome": "Cedro Sagrado",          "qtd": 4, "pos": Vector2(-410, -1580)},
		{"tipo": "madeira", "nome": "Madeira do Brejo",       "qtd": 3, "pos": Vector2(-2860, -1320)},
		{"tipo": "madeira", "nome": "Madeira do Brejo",       "qtd": 3, "pos": Vector2(-2490, -420)},
		{"tipo": "madeira", "nome": "Pinheiro de Eldros",     "qtd": 3, "pos": Vector2(1740, -2180)},
		{"tipo": "madeira", "nome": "Pinheiro da Serra",      "qtd": 3, "pos": Vector2(1240, -1090)},
		{"tipo": "madeira", "nome": "Árvore Cinzenta",        "qtd": 3, "pos": Vector2(3140, -1080)},
		{"tipo": "madeira", "nome": "Lenha das Cinzas",       "qtd": 3, "pos": Vector2(2180, 2490)},
		# --- Pedreiras & Rochas de Construção (Pedra para Fundação e Paredes!) ---
		{"tipo": "pedra",   "nome": "Pedreira de Asmeridios", "qtd": 3, "pos": Vector2(-3110, 1525)},
		{"tipo": "pedra",   "nome": "Pedreira de Asmeridios", "qtd": 3, "pos": Vector2(-3315, 1340)},
		{"tipo": "pedra",   "nome": "Rocha da Estrada Real",  "qtd": 3, "pos": Vector2(-2760, 820)},
		{"tipo": "pedra",   "nome": "Pedreira da Colina",     "qtd": 3, "pos": Vector2(-2460, 1280)},
		{"tipo": "pedra",   "nome": "Rocha do Riacho",        "qtd": 3, "pos": Vector2(-1680, 1140)},
		{"tipo": "pedra",   "nome": "Pedreira do Lago Oeste", "qtd": 3, "pos": Vector2(-590, -80)},
		{"tipo": "pedra",   "nome": "Pedreira do Lago Leste", "qtd": 3, "pos": Vector2(495, -240)},
		{"tipo": "pedra",   "nome": "Mármore de Elysiania",   "qtd": 3, "pos": Vector2(-780, -1960)},
		{"tipo": "pedra",   "nome": "Mármore do Bosque",      "qtd": 3, "pos": Vector2(-320, -1280)},
		{"tipo": "pedra",   "nome": "Pedra do Brejo",         "qtd": 3, "pos": Vector2(-2940, -1120)},
		{"tipo": "pedra",   "nome": "Granito de Eldros",      "qtd": 4, "pos": Vector2(1810, -2210)},
		{"tipo": "pedra",   "nome": "Granito de Eldros",      "qtd": 4, "pos": Vector2(1980, -2420)},
		{"tipo": "pedra",   "nome": "Granito da Serra",       "qtd": 4, "pos": Vector2(1140, -960)},
		{"tipo": "pedra",   "nome": "Ardósia do Véu",         "qtd": 3, "pos": Vector2(3210, -1350)},
		{"tipo": "pedra",   "nome": "Basalto de Ragnar",      "qtd": 4, "pos": Vector2(2980, 1690)},
		{"tipo": "pedra",   "nome": "Basalto das Cinzas",     "qtd": 4, "pos": Vector2(2240, 2680)},
	]
	for i in spots.size():
		var s: Dictionary = spots[i]
		_veins.append({
			"id": i, "tipo": s["tipo"], "nome": s["nome"], "qtd": s["qtd"],
			"pos": s["pos"], "node": null, "respawn": 0.0,
		})

func _build_forges() -> void:
	_forges.clear()
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var cpos: Vector2 = def["pos"]
		var fp2 := cpos + Vector2(-18.0, 15.0)
		var gh := world_map.get_height(fp2.x, fp2.y)
		_forges.append({
			"id": String(def["id"]),
			"nome": String(def["nome"]),
			"pos": Vector3(fp2.x, gh, fp2.y),
			"pos2": fp2,
			"node": null,
		})

# --- Interface da Forja e Pesca ----------------------------------------------

func _build_ui() -> void:
	add_to_group("modal_ui")
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -225; _prompt_panel.offset_right = 225
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.035, 0.028, 0.022, 0.90), Color(1.0, 0.58, 0.22), 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(1.0, 0.86, 0.52))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_fish_panel = PanelContainer.new()
	_fish_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fish_panel.offset_left = -230; _fish_panel.offset_right = 230
	_fish_panel.offset_top = -256; _fish_panel.offset_bottom = -222
	_fish_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.02, 0.045, 0.075, 0.92), AETHRA_THEME.AZURE, 8, 2))
	_fish_panel.visible = false
	_ui_layer.add_child(_fish_panel)

	_fish_label = AETHRA_THEME.label("", 14, Color(0.75, 0.95, 1.0))
	_fish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fish_panel.add_child(_fish_label)

	# Modal da Forja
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
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.56, 0.20), 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	_modal_title = AETHRA_THEME.label("⚒ Forja Real", 18, Color(1.0, 0.84, 0.45))
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_title)

	_modal_info = AETHRA_THEME.dim("", 11)
	_modal_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_info)

	vb.add_child(AETHRA_THEME.divider())

	_forge_box = VBoxContainer.new()
	_forge_box.add_theme_constant_override("separation", 6)
	vb.add_child(_forge_box)

	var close_btn := Button.new()
	close_btn.text = "Fechar (ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	close_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	close_btn.pressed.connect(_close_forge)
	vb.add_child(close_btn)

# --- Loop de Pesca, Streaming de Veios e Forjas ------------------------------

func _process(delta: float) -> void:
	if world_map == null or player == null:
		return

	if _fishing:
		_update_fishing(delta)

	for v in _veins:
		var cd: float = float(v["respawn"])
		if cd > 0.0:
			cd = maxf(cd - delta, 0.0)
			v["respawn"] = cd
			if cd <= 0.0 and v["node"] != null:
				(v["node"] as Node3D).visible = true

	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")):
		_near_vein = {}
		_near_forge = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var tp := player.global_position
	var tp2 := Vector2(tp.x, tp.z)

	var best_v: Dictionary = {}
	var best_vd := 5.6
	for v in _veins:
		var vp2: Vector2 = v["pos"]
		var d := tp2.distance_to(vp2)
		var node: Node3D = v["node"]
		if d < 175.0 and node == null:
			node = _spawn_vein_node(v)
			v["node"] = node
		elif d > 230.0 and node != null:
			node.queue_free()
			v["node"] = null
			node = null
		if node != null and float(v["respawn"]) <= 0.0 and d < best_vd:
			best_vd = d
			best_v = v
	_near_vein = best_v

	var best_f: Dictionary = {}
	var best_fd := FORGE_INTERACT_RADIUS
	for f in _forges:
		var fp2: Vector2 = f["pos2"]
		var d := tp2.distance_to(fp2)
		var fnode: Node3D = f["node"]
		if d < 190.0 and fnode == null:
			fnode = _spawn_forge_node(f)
			f["node"] = fnode
		elif d > 250.0 and fnode != null:
			fnode.queue_free()
			f["node"] = null
		if d < best_fd:
			best_fd = d
			best_f = f
	_near_forge = best_f

	if _prompt_panel != null:
		if is_open() or _fishing or bool(player.get("sailing")):
			_prompt_panel.visible = false
		elif not _near_forge.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] Forja & Ferreiro · %s (Aprimorar Armas e Fundir)" % String(_near_forge["nome"])
		elif not _near_vein.is_empty():
			_prompt_panel.visible = true
			var vtipo := String(_near_vein["tipo"])
			if vtipo == "madeira":
				_prompt_label.text = "[E] 🪓 Cortar %s (+%d Madeira)" % [String(_near_vein["nome"]), int(_near_vein["qtd"])]
			elif vtipo == "pedra":
				_prompt_label.text = "[E] 🪨 Extrair %s (+%d Pedra)" % [String(_near_vein["nome"]), int(_near_vein["qtd"])]
			else:
				_prompt_label.text = "[E] ⛏ Minerar %s (+%d)" % [String(_near_vein["nome"]), int(_near_vein["qtd"])]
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
			_close_forge()
			get_viewport().set_input_as_handled()
		return

	if _fishing:
		if ke.keycode == KEY_E or ke.keycode == KEY_SPACE \
				or ke.physical_keycode == Settings.key_for(&"fish"):
			_reel_in_fish()
			get_viewport().set_input_as_handled()
			return
		elif ke.keycode == KEY_ESCAPE:
			_stop_fishing("Pesca cancelada.")
			get_viewport().set_input_as_handled()
			return

	if ke.physical_keycode == Settings.key_for(&"fish"):
		_start_fishing()
		get_viewport().set_input_as_handled()
		return

	if ke.keycode == KEY_E and not bool(player.get("sailing")) and not bool(player.get("in_interior")):
		if not _near_forge.is_empty():
			_open_forge()
			get_viewport().set_input_as_handled()
		elif not _near_vein.is_empty():
			_mine_vein(_near_vein)
			get_viewport().set_input_as_handled()

# --- Sistema de Pesca Interativa (margens + barco à vela) --------------------

func _start_fishing() -> void:
	if player == null or world_map == null:
		return
	if bool(player.get("in_interior")):
		status_message.emit("Não há água para pescar dentro de construções.")
		return
	var p := player.global_position
	var fwd := Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
	var dir_any = player.get("facing_dir")
	if dir_any is Vector3 and (dir_any as Vector3).length_squared() > 0.01:
		fwd = (dir_any as Vector3).normalized()

	var found_water := Vector3.INF
	for dist_try in [5.5, 9.0, 13.0, 17.0]:
		var cx: float = p.x + fwd.x * dist_try
		var cz: float = p.z + fwd.z * dist_try
		var wl := world_map.get_water_level(cx, cz)
		if wl != -INF and world_map.get_height_fast(cx, cz) < wl - 0.35:
			found_water = Vector3(cx, wl, cz)
			break
	if found_water == Vector3.INF:
		for i in 12:
			var a := TAU * float(i) / 12.0
			var cx := p.x + cos(a) * 11.0
			var cz := p.z + sin(a) * 11.0
			var wl := world_map.get_water_level(cx, cz)
			if wl != -INF and world_map.get_height_fast(cx, cz) < wl - 0.35:
				found_water = Vector3(cx, wl, cz)
				break
	if found_water == Vector3.INF:
		status_message.emit("Aproxime-se do Lago, de um rio, da costa ou suba no Barco para pescar [P]!")
		return

	_fishing = true
	_fish_bite = false
	_fish_time = 0.0
	_fish_timer = _rng.randf_range(2.6, 5.4)
	var ice_fish := WorldSeasons.is_frozen_lake_at(found_water.x, found_water.z, world_map)
	_bobber_pos = Vector3(found_water.x, found_water.y + (0.14 if ice_fish else 0.0), found_water.z)
	_fish_region = _detect_fish_region(Vector2(found_water.x, found_water.z))
	_spawn_bobber(_bobber_pos)
	if _fish_panel != null:
		_fish_panel.visible = true
		_fish_label.text = ("❄ Pesca no Gelo lançada... aguarde fisgar! ([ESC] cancelar)" if ice_fish
			else "🎣 Linha lançada... aguarde a boia afundar! ([ESC] cancelar)")
		_fish_label.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))

func _detect_fish_region(pos2: Vector2) -> StringName:
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	if pos2.distance_to(lake_c) < 560.0:
		return &"lago"
	if world_map.get_height_fast(pos2.x, pos2.y) < -1.0:
		return &"oceano"
	var bid := world_map.get_biome_id(pos2.x, pos2.y)
	if bid == &"orc" or bid == &"elfo":
		return bid
	return &"padrao"

func _update_fishing(delta: float) -> void:
	_fish_time += delta
	_fish_timer -= delta
	if player != null and player.global_position.distance_to(_bobber_pos) > 26.0:
		_stop_fishing("Você se afastou demais da linha de pesca.")
		return
	if not _fish_bite:
		if _bobber != null:
			_bobber.position = Vector3(_bobber_pos.x, _bobber_pos.y + sin(_fish_time * 3.5) * 0.08, _bobber_pos.z)
		if _fish_timer <= 0.0:
			_fish_bite = true
			_fish_timer = 2.6
			Sfx.play("fish_bite", _bobber_pos)
			SpellVFX.sparkle_burst(self, _bobber_pos + Vector3(0.0, 0.25, 0.0), Color(0.75, 0.96, 1.0), 10, "spark")
			if _fish_label != null:
				_fish_label.text = "🎣 FISGOU!! Pressione [E] ou [P] AGORA para puxar!"
				_fish_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34))
	else:
		if _bobber != null:
			_bobber.position = Vector3(_bobber_pos.x, _bobber_pos.y - 0.22 + sin(_fish_time * 24.0) * 0.14, _bobber_pos.z)
		if _fish_timer <= 0.0:
			Sfx.play("fish_escape", _bobber_pos)
			_stop_fishing("O peixe escapou! Tente novamente com [P].")

func _reel_in_fish() -> void:
	if not _fish_bite:
		Sfx.play("fish_escape", _bobber_pos)
		_stop_fishing("Puxou cedo demais! Espere a boia afundar.")
		return
	var rare_chance := (0.34 if bool(player.get("sailing")) else 0.20)
	if WorldSeasons.global_season == WorldSeasons.Season.VERAO:
		rare_chance += 0.15
	var is_rare := _rng.randf() < rare_chance
	var reg: Dictionary = FISH_BY_REGION.get(_fish_region, FISH_BY_REGION[&"padrao"])
	var fish_name := String(reg["rare"] if is_rare else reg["common"])
	var s_fish := WorldSeasons.seasonal_fish_override(is_rare, _rng.randf())
	if s_fish != "":
		fish_name = s_fish
	var xp_gained := 65 if is_rare else 28
	var winter_extra := WorldSeasons.is_winter()
	if profile != null:
		profile.add_material("peixe_raro" if is_rare else "peixe", 1)
		if winter_extra:
			profile.add_material("peixe", 1)
		profile.add_xp(xp_gained)
		profile_changed.emit()
	SpellVFX.sparkle_burst(self, _bobber_pos + Vector3(0.0, 0.5, 0.0),
		Color(1.0, 0.88, 0.36) if is_rare else Color(0.55, 0.96, 1.0), 14, "star")
	Sfx.play("fish_catch", _bobber_pos)
	if is_rare:
		Sfx.play("level_up", _bobber_pos, -8.0)
	var tag := " ★ RARO!" if is_rare else ""
	if winter_extra:
		tag += " · ❄ +1 Peixe de Gelo"
	_stop_fishing("Pescou: %s%s (+%d XP · asse na Fogueira [K] ou venda no Mercador!)" % [fish_name, tag, xp_gained])

func _stop_fishing(msg: String) -> void:
	_fishing = false
	_fish_bite = false
	if _bobber != null and is_instance_valid(_bobber):
		_bobber.queue_free()
	_bobber = null
	if _fish_panel != null:
		_fish_panel.visible = false
	if msg != "":
		status_message.emit(msg)

func _spawn_bobber(pos: Vector3) -> void:
	if _bobber != null and is_instance_valid(_bobber):
		_bobber.queue_free()
	_bobber = Node3D.new()
	_bobber.position = pos
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.20; sm.height = 0.40
	top.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.24, 0.18)
	m.emission_enabled = true; m.emission = Color(1.0, 0.35, 0.18); m.emission_energy_multiplier = 1.4
	top.material_override = m; top.position.y = 0.12
	_bobber.add_child(top)
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.55; cm.bottom_radius = 0.55; cm.height = 0.03
	ring.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.85, 0.96, 1.0, 0.55)
	ring.material_override = rm
	_bobber.add_child(ring)
	add_child(_bobber)

# --- Mineração ---------------------------------------------------------------

func _mine_vein(v: Dictionary) -> void:
	if profile == null:
		return
	var tipo := String(v["tipo"])
	var qtd := int(v["qtd"])
	var autumn_bonus := WorldSeasons.global_season == WorldSeasons.Season.OUTONO and (tipo == "madeira" or tipo == "minerio")
	if autumn_bonus:
		qtd += 1
	profile.add_material(tipo, qtd)
	var xp_gain := 18 if (tipo == "madeira" or tipo == "pedra") else 24
	profile.add_xp(xp_gain)
	v["respawn"] = VEIN_RESPAWN
	var vein_pos := player.global_position if player != null else Vector3.INF
	if v["node"] != null:
		var node := v["node"] as Node3D
		var burst_col := Color(0.88, 0.66, 0.36) if tipo == "madeira" else (Color(0.82, 0.84, 0.88) if tipo == "pedra" else Color(1.0, 0.80, 0.35))
		SpellVFX.sparkle_burst(self, node.global_position + Vector3(0.0, 0.9, 0.0), burst_col, 14, "spark")
		node.visible = false
	Sfx.play("mine_strike", vein_pos)
	Sfx.play("coins", vein_pos, -4.0)
	_near_vein = {}
	profile_changed.emit()
	var atag := " · 🍂 +1 Outono" if autumn_bonus else ""
	if tipo == "madeira":
		status_message.emit("🪓 Cortou +%d Madeira%s! (Total: %d · +%d XP · use para construir [U]!)" % [
			qtd, atag, profile.material_count("madeira"), xp_gain])
	elif tipo == "pedra":
		status_message.emit("🪨 Extraiu +%d Pedra! (Total: %d · +%d XP · use para construir [U]!)" % [
			qtd, profile.material_count("pedra"), xp_gain])
	else:
		status_message.emit("⛏ Minerou +%d %s%s! (+%d XP · use na Forja ou Construção)" % [qtd, String(v["nome"]), atag, xp_gain])

func _spawn_vein_node(v: Dictionary) -> Node3D:
	var p2: Vector2 = v["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	var root := Node3D.new()
	root.position = Vector3(p2.x, gh, p2.y)
	var tipo := String(v["tipo"])

	if tipo == "madeira":
		# Toco de corte + pilha de toras amarradas + machado fincado!
		var bark_mat := StandardMaterial3D.new()
		bark_mat.albedo_color = Color("#b8956e") if ResourceLoader.exists(WOOD_ALBEDO) else Color("#6e4b2a")
		bark_mat.roughness = 0.88
		if ResourceLoader.exists(WOOD_ALBEDO):
			bark_mat.albedo_texture = load(WOOD_ALBEDO) as Texture2D
			bark_mat.uv1_triplanar = true
		var cut_mat := StandardMaterial3D.new()
		cut_mat.albedo_color = Color("#dfc08e"); cut_mat.roughness = 0.82
		var iron_mat := StandardMaterial3D.new()
		iron_mat.albedo_color = Color("#8692a2"); iron_mat.metallic = 0.78; iron_mat.roughness = 0.36

		var stump := MeshInstance3D.new()
		var sc := CylinderMesh.new(); sc.top_radius = 0.48; sc.bottom_radius = 0.58; sc.height = 0.85; sc.radial_segments = 10
		stump.mesh = sc; stump.material_override = bark_mat; stump.position = Vector3(-0.45, 0.40, 0.0)
		stump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(stump)
		var top_cut := MeshInstance3D.new()
		var tc := CylinderMesh.new(); tc.top_radius = 0.45; tc.bottom_radius = 0.45; tc.height = 0.04; tc.radial_segments = 10
		top_cut.mesh = tc; top_cut.material_override = cut_mat; top_cut.position = Vector3(-0.45, 0.83, 0.0)
		root.add_child(top_cut)

		# Pilha de 5 toras empilhadas em pirâmide.
		for lpos in [
			Vector3(0.42, 0.22, -0.26), Vector3(0.42, 0.22, 0.0), Vector3(0.42, 0.22, 0.26),
			Vector3(0.42, 0.46, -0.13), Vector3(0.42, 0.46, 0.13),
		]:
			var log_mi := MeshInstance3D.new()
			var lc := CylinderMesh.new(); lc.top_radius = 0.13; lc.bottom_radius = 0.14; lc.height = 1.45; lc.radial_segments = 8
			log_mi.mesh = lc; log_mi.material_override = bark_mat
			log_mi.position = lpos; log_mi.rotation.z = PI * 0.5
			log_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(log_mi)

		# Machado do lenhador fincado no toco.
		var handle := MeshInstance3D.new()
		var hm := CylinderMesh.new(); hm.top_radius = 0.03; hm.bottom_radius = 0.032; hm.height = 0.78; hm.radial_segments = 6
		handle.mesh = hm; handle.material_override = cut_mat
		handle.position = Vector3(-0.36, 1.15, 0.06); handle.rotation = Vector3(0.18, 0.0, -0.35)
		root.add_child(handle)
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.24, 0.18, 0.05)
		blade.mesh = bm; blade.material_override = iron_mat
		blade.position = Vector3(-0.46, 0.90, 0.0); blade.rotation.z = -0.35
		root.add_child(blade)

		var lbl := Label3D.new()
		lbl.text = "🪓 %s (+%d Madeira) [E]" % [String(v["nome"]), int(v["qtd"])]
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 4
		lbl.modulate = Color(1.0, 0.88, 0.58)
		lbl.position.y = 1.85; lbl.visibility_range_end = 30.0
		root.add_child(lbl)
		root.visible = float(v["respawn"]) <= 0.0
		add_child(root)
		return root

	if tipo == "pedra":
		# Afloramento de pedreira: blocos talhados de granito + lascas de pedra!
		var q_mat := StandardMaterial3D.new()
		q_mat.albedo_color = Color("#c8c6be") if ResourceLoader.exists(ROCK_ALBEDO) else Color("#7d8086")
		q_mat.roughness = 0.88
		if ResourceLoader.exists(ROCK_ALBEDO):
			q_mat.albedo_texture = load(ROCK_ALBEDO) as Texture2D
			q_mat.uv1_triplanar = true
		var slab_mat := q_mat.duplicate() as StandardMaterial3D
		slab_mat.albedo_color = Color("#dedcd2") if ResourceLoader.exists(ROCK_ALBEDO) else Color("#989ca4")

		for spec in [
			{"p": Vector3(0.0, 0.55, 0.0),    "s": Vector3(1.55, 1.15, 1.35), "r": Vector3(0.06, 0.25, -0.05)},
			{"p": Vector3(0.75, 0.35, 0.42),  "s": Vector3(0.95, 0.72, 0.85), "r": Vector3(-0.08, -0.4, 0.10)},
			{"p": Vector3(-0.72, 0.32, -0.32),"s": Vector3(0.88, 0.65, 0.82), "r": Vector3(0.10, 0.65, 0.05)},
			{"p": Vector3(0.12, 1.24, -0.08), "s": Vector3(0.85, 0.36, 0.76), "r": Vector3(0.0, 0.12, 0.0)},
		]:
			var blk := MeshInstance3D.new()
			var bbm := BoxMesh.new(); bbm.size = spec["s"] as Vector3
			blk.mesh = bbm; blk.material_override = slab_mat if (spec["p"] as Vector3).y > 1.0 else q_mat
			blk.position = spec["p"] as Vector3; blk.rotation = spec["r"] as Vector3
			blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(blk)

		var lbl := Label3D.new()
		lbl.text = "🪨 %s (+%d Pedra) [E]" % [String(v["nome"]), int(v["qtd"])]
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 4
		lbl.modulate = Color(0.86, 0.92, 0.98)
		lbl.position.y = 1.95; lbl.visibility_range_end = 30.0
		root.add_child(lbl)
		root.visible = float(v["respawn"]) <= 0.0
		add_child(root)
		return root

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color("#464a52"); rock_mat.roughness = 0.90
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 1.05; sm.height = 1.35; sm.radial_segments = 7; sm.rings = 4
	rock.mesh = sm; rock.material_override = rock_mat; rock.position.y = 0.52
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rock)

	var ore_col := Color("#8aa4c2") if tipo == "ferro" else (Color("#55d4ff") if tipo == "cristal" else Color("#d48a42"))
	var ore_mat := StandardMaterial3D.new()
	ore_mat.albedo_color = ore_col; ore_mat.metallic = 0.68; ore_mat.roughness = 0.32
	if tipo == "cristal":
		ore_mat.emission_enabled = true; ore_mat.emission = ore_col; ore_mat.emission_energy_multiplier = 1.8
	for k in 4:
		var ang := TAU * float(k) / 4.0 + 0.4
		var spike := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = 0.06; cm.bottom_radius = 0.24; cm.height = 0.95; cm.radial_segments = 5
		spike.mesh = cm; spike.material_override = ore_mat
		spike.position = Vector3(cos(ang) * 0.52, 0.85, sin(ang) * 0.52)
		spike.rotation = Vector3(sin(ang) * 0.38, 0.0, -cos(ang) * 0.38)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(spike)

	var lbl := Label3D.new()
	lbl.text = "⛏ %s [E]" % String(v["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 4
	lbl.modulate = ore_col.lightened(0.28)
	lbl.position.y = 1.85
	lbl.visibility_range_end = 28.0
	root.add_child(lbl)
	root.visible = float(v["respawn"]) <= 0.0
	add_child(root)
	return root

# --- Forja & Ferreiro nas 6 Capitais -----------------------------------------

func _spawn_forge_node(f: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Forja_" + String(f["id"])
	root.position = f["pos"] as Vector3

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#4d5058"); stone_mat.roughness = 0.90
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#2e323a"); iron_mat.metallic = 0.78; iron_mat.roughness = 0.38
	var coal_mat := StandardMaterial3D.new()
	coal_mat.albedo_color = Color("#ff5e18"); coal_mat.emission_enabled = true
	coal_mat.emission = Color("#ff4c0e"); coal_mat.emission_energy_multiplier = 3.2

	# Fornalha + brasas acesas + bigorna de ferro.
	var hearth := MeshInstance3D.new()
	var hbm := BoxMesh.new(); hbm.size = Vector3(2.2, 1.35, 1.6)
	hearth.mesh = hbm; hearth.material_override = stone_mat; hearth.position = Vector3(-1.1, 0.68, 0.0)
	root.add_child(hearth)

	var coals := MeshInstance3D.new()
	var cbm := BoxMesh.new(); cbm.size = Vector3(1.5, 0.25, 1.0)
	coals.mesh = cbm; coals.material_override = coal_mat; coals.position = Vector3(-1.1, 1.42, 0.0)
	root.add_child(coals)

	var anvil_base := MeshInstance3D.new()
	var abm := BoxMesh.new(); abm.size = Vector3(0.62, 0.55, 0.52)
	anvil_base.mesh = abm; anvil_base.material_override = stone_mat; anvil_base.position = Vector3(0.95, 0.28, 0.0)
	root.add_child(anvil_base)

	var anvil_top := MeshInstance3D.new()
	var atm := BoxMesh.new(); atm.size = Vector3(1.05, 0.36, 0.46)
	anvil_top.mesh = atm; anvil_top.material_override = iron_mat; anvil_top.position = Vector3(0.95, 0.72, 0.0)
	root.add_child(anvil_top)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.52, 0.18); lt.light_energy = 2.4; lt.omni_range = 13.0
	lt.shadow_enabled = false; lt.position = Vector3(-1.1, 2.2, 0.0)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "⚒ Forja & Ferreiro\n[E] Aprimorar Arma · Fundir"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.008; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.84, 0.46)
	lbl.position.y = 2.65
	lbl.visibility_range_end = 36.0
	root.add_child(lbl)

	add_child(root)
	return root

func _open_forge() -> void:
	if _near_forge.is_empty():
		return
	open_remote_forge("Forja Real · %s" % String(_near_forge["nome"]))

## Permite abrir a Forja & Mesa de Encantamentos remotamente (ex.: Forja Pessoal da Casa).
func open_remote_forge(custom_title: String = "Forja Pessoal") -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_modal_title.text = "⚒ %s" % custom_title
	_refresh_forge_ui()
	_modal_root.visible = true
	Sfx.play("book_open")

func _close_forge() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	Sfx.play("book_close")
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_forge_ui() -> void:
	if _forge_box == null or profile == null:
		return
	for c in _forge_box.get_children():
		c.queue_free()

	_modal_info.text = "Ouro: %d  ·  Ferro: %d  ·  Minério: %d  ·  Cristal: %d" % [
		profile.gold, profile.material_count("ferro"),
		profile.material_count("minerio"), profile.material_count("cristal")]

	# 1. Aprimoramento das armas equipadas (Arma I e Arma II)
	var found_weapon := false
	for slot_id in ["arma_1", "arma_2"]:
		var item := profile.equipped_item(slot_id)
		if item == null:
			continue
		found_weapon = true
		var rank := _weapon_rank(item)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 12)
		if rank >= MAX_UPGRADE_RANK:
			btn.text = "★ %s (%s) — Grau Máximo (+%d)!" % [item.nome, PlayerProfile.SLOT_LABELS[slot_id], MAX_UPGRADE_RANK]
			btn.disabled = true
			btn.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT)
		else:
			var next_r := rank + 1
			var gold_cost := 90 + next_r * 70
			var iron_cost := 1 + next_r
			var cry_cost := 1 if next_r >= 3 else 0
			var can := profile.gold >= gold_cost and profile.material_count("ferro") >= iron_cost and profile.material_count("cristal") >= cry_cost
			var cry_txt := (" + %d Cristal" % cry_cost) if cry_cost > 0 else ""
			btn.text = "⚒ Aprimorar %s → +%d  (+10%% Dano · +3%% Vel)\n     Custo: %d Ouro + %d Ferro%s" % [
				item.nome, next_r, gold_cost, iron_cost, cry_txt]
			btn.disabled = not can
			btn.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
			btn.pressed.connect(_upgrade_weapon.bind(slot_id, gold_cost, iron_cost, cry_cost))
		btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 8))
		btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 8))
		_forge_box.add_child(btn)

		# Encantamento Elemental para esta arma (aura 3D na lâmina + efeito real em combate!)
		var cur_ench := String(item.combat_mods.get("encantamento", ""))
		var cur_tag := String((ENCHANTS.get(cur_ench, {}) as Dictionary).get("tag", "Nenhum"))
		var elbl := AETHRA_THEME.dim("   ✦ Encantamento Elemental (%s): %s" % [PlayerProfile.SLOT_LABELS[slot_id], cur_tag], 11)
		_forge_box.add_child(elbl)
		var erow := HBoxContainer.new()
		erow.add_theme_constant_override("separation", 5)
		_forge_box.add_child(erow)
		for eid in ENCHANT_ORDER:
			var ed: Dictionary = ENCHANTS[eid]
			var active_e: bool = cur_ench == eid
			var ecol: Color = ed["color"] as Color
			var can_e: bool = not active_e and profile.gold >= int(ed["gold"]) \
				and profile.material_count("ferro") >= int(ed["ferro"]) \
				and profile.material_count("cristal") >= int(ed["cristal"])
			var eb := Button.new()
			eb.text = ("%s ✓" % String(ed["tag"])) if active_e else ("%s (%dg/%dc)" % [String(ed["tag"]), int(ed["gold"]), int(ed["cristal"])])
			eb.tooltip_text = "%s: %s\nCusto: %d Ouro + %d Ferro + %d Cristal" % [
				String(ed["nome"]), String(ed["desc"]), int(ed["gold"]), int(ed["ferro"]), int(ed["cristal"])]
			eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			eb.focus_mode = Control.FOCUS_NONE
			eb.disabled = not can_e
			eb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eb.add_theme_font_size_override("font_size", 10)
			eb.add_theme_color_override("font_color", ecol if (active_e or can_e) else Color(0.46, 0.50, 0.56))
			eb.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(ecol, 0.72 if active_e else 0.42), 6))
			eb.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, ecol, 6))
			if can_e:
				eb.pressed.connect(_enchant_weapon.bind(slot_id, eid))
			erow.add_child(eb)

	if not found_weapon:
		var none_lbl := AETHRA_THEME.dim("Equipe uma instância de arma na ficha [Q] para aprimorá-la aqui.", 12)
		none_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_forge_box.add_child(none_lbl)

	_forge_box.add_child(AETHRA_THEME.divider())

	# 2. Fundir Minério Bruto -> Lingotes de Ferro
	_add_craft_btn(
		"🔥 Fundir 2 Minério Bruto → +2 Lingotes de Ferro (grátis)",
		profile.material_count("minerio") >= 2,
		Color(0.75, 0.90, 1.0),
		func() -> void:
			if profile.consume_materials({"minerio": 2}):
				profile.add_material("ferro", 2)
				profile_changed.emit()
				Sfx.play("forge_melt", player.global_position if player != null else Vector3.INF)
				status_message.emit("Fundiu +2 Lingotes de Ferro na forja!")
				_refresh_forge_ui()
	)

	# 3. Forjar Poção de Vida e Poção de Mana
	_add_craft_btn(
		"🧪 Destilar Poção de Vida (+1) — 1 Peixe + 15 Ouro  (Você tem: %d)" % profile.potion_count("vida"),
		profile.material_count("peixe") >= 1 and profile.gold >= 15,
		Color(0.48, 0.96, 0.62),
		func() -> void:
			if profile.material_count("peixe") >= 1 and profile.spend_gold(15):
				profile.consume_materials({"peixe": 1})
				profile.add_potion("vida", 1)
				profile_changed.emit()
				Sfx.play("forge_brew", player.global_position if player != null else Vector3.INF)
				status_message.emit("Destilou +1 Poção de Vida! Use com [5].")
				_refresh_forge_ui()
	)

	_add_craft_btn(
		"🔮 Destilar Poção de Mana (+1) — 1 Cristal + 15 Ouro  (Você tem: %d)" % profile.potion_count("mana"),
		profile.material_count("cristal") >= 1 and profile.gold >= 15,
		Color(0.55, 0.80, 1.0),
		func() -> void:
			if profile.material_count("cristal") >= 1 and profile.spend_gold(15):
				profile.consume_materials({"cristal": 1})
				profile.add_potion("mana", 1)
				profile_changed.emit()
				Sfx.play("forge_brew", player.global_position if player != null else Vector3.INF, 0.0, 1.12)
				status_message.emit("Destilou +1 Poção de Mana! Use com [6].")
				_refresh_forge_ui()
	)

func _add_craft_btn(txt: String, enabled: bool, col: Color, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = txt
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.disabled = not enabled
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	btn.pressed.connect(cb)
	_forge_box.add_child(btn)

func _weapon_rank(item: ItemData) -> int:
	return int(item.combat_mods.get("forja_grau", 0))

func _upgrade_weapon(slot_id: String, gold_cost: int, iron_cost: int, cry_cost: int) -> void:
	if profile == null:
		return
	var item := profile.equipped_item(slot_id)
	if item == null:
		return
	var cur_rank := _weapon_rank(item)
	if cur_rank >= MAX_UPGRADE_RANK:
		return
	var cost := {"ferro": iron_cost}
	if cry_cost > 0:
		cost["cristal"] = cry_cost
	if profile.gold < gold_cost or not profile.has_materials(cost):
		status_message.emit("Recursos insuficientes para aprimorar!")
		return
	profile.spend_gold(gold_cost)
	profile.consume_materials(cost)
	var next_r := cur_rank + 1
	item.combat_mods["forja_grau"] = next_r
	item.combat_mods["dano_pct"] = float(item.combat_mods.get("dano_pct", 0.0)) + 0.10
	item.combat_mods["velocidade_pct"] = float(item.combat_mods.get("velocidade_pct", 0.0)) + 0.03
	item.nivel += 2
	var base_name := item.nome
	if cur_rank > 0 and base_name.ends_with(" +%d" % cur_rank):
		base_name = base_name.substr(0, base_name.length() - (" +%d" % cur_rank).length())
	item.nome = "%s +%d" % [base_name, next_r]
	profile_changed.emit()
	equipment_upgraded.emit()
	Sfx.play("forge_hammer", player.global_position if player != null else Vector3.INF)
	Sfx.play("item_equip", player.global_position if player != null else Vector3.INF, -4.0)
	status_message.emit("⚒ Forjado com sucesso! %s está ainda mais letal!" % item.nome)
	_refresh_forge_ui()

func _enchant_weapon(slot_id: String, enchant_id: String) -> void:
	if profile == null or not ENCHANTS.has(enchant_id):
		return
	var item := profile.equipped_item(slot_id)
	if item == null:
		return
	var ed: Dictionary = ENCHANTS[enchant_id]
	var gcost := int(ed["gold"])
	var fcost := int(ed["ferro"])
	var ccost := int(ed["cristal"])
	var mcost := {"ferro": fcost, "cristal": ccost}
	if profile.gold < gcost or not profile.has_materials(mcost):
		status_message.emit("Recursos insuficientes para encantar!")
		return
	profile.spend_gold(gcost)
	profile.consume_materials(mcost)
	item.combat_mods["encantamento"] = enchant_id
	profile_changed.emit()
	equipment_upgraded.emit()
	if player != null:
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.3, 0.0), ed["color"] as Color, 22, "star")
	status_message.emit("✨ %s encantada com %s! (%s)" % [item.nome, String(ed["nome"]), String(ed["desc"])])
	_refresh_forge_ui()
