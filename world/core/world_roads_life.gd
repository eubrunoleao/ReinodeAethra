class_name WorldRoadsLife
extends Node3D
## Item 3 — Sinalização e Vida nas Estradas Reais de Aethra:
## - 8 Placas de Madeira nos principais cruzamentos apontando direções e distâncias reais
##   para capitais/pontos próximos, com lanternas noturnas automáticas.
## - 4 Estalagens de Beira de Estrada entre os reinos com estalajadeiro interativo [E]:
##   descansar no quarto (cura + muda horário), ensopado quente, poções de viagem e rumores!
## - 4 Acampamentos de Lenhadores (pilhas de toras coletáveis [E] -> +3 Madeira)
##   e 3 Ruínas de Pedágio Real (cofres antigos resgatáveis [E] salvos no perfil).

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const ROCK_TEX := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"

const LOAD_DIST := 280.0
const UNLOAD_DIST := 360.0
const WOOD_RESPAWN := 140.0

const SIGNPOST_DEFS := [
	{
		"id": "sign_asmeridios", "pos": Vector2(-3040.0, 1340.0),
		"dest_a": {"nome": "Asmeridios", "pos": Vector2(-3200.0, 1400.0)},
		"dest_b": {"nome": "Campos de Trigo", "pos": Vector2(-2600.0, 400.0)},
	},
	{
		"id": "sign_trigo", "pos": Vector2(-2540.0, 355.0),
		"dest_a": {"nome": "Oritio", "pos": Vector2(-3000.0, -1200.0)},
		"dest_b": {"nome": "Lago de Aethra", "pos": Vector2(-460.0, -150.0)},
	},
	{
		"id": "sign_lago_w", "pos": Vector2(-1150.0, -56.0),
		"dest_a": {"nome": "Cais de Aethra", "pos": Vector2(-460.0, -150.0)},
		"dest_b": {"nome": "Asmeridios", "pos": Vector2(-3200.0, 1400.0)},
	},
	{
		"id": "sign_elfica", "pos": Vector2(-505.0, -1615.0),
		"dest_a": {"nome": "Elysiania", "pos": Vector2(-700.0, -2100.0)},
		"dest_b": {"nome": "Lago Central", "pos": Vector2(0.0, -590.0)},
	},
	{
		"id": "sign_cordilheira", "pos": Vector2(1062.0, -845.0),
		"dest_a": {"nome": "Eldros", "pos": Vector2(1900.0, -2300.0)},
		"dest_b": {"nome": "Lago Central", "pos": Vector2(450.0, -150.0)},
	},
	{
		"id": "sign_samodyr", "pos": Vector2(2615.0, -1690.0),
		"dest_a": {"nome": "Samodyr", "pos": Vector2(3300.0, -1200.0)},
		"dest_b": {"nome": "Eldros", "pos": Vector2(1900.0, -2300.0)},
	},
	{
		"id": "sign_cinzas", "pos": Vector2(972.0, 875.0),
		"dest_a": {"nome": "Forte de Ragnar", "pos": Vector2(3150.0, 1750.0)},
		"dest_b": {"nome": "Vale Central", "pos": Vector2(-219.0, 696.0)},
	},
	{
		"id": "sign_sul", "pos": Vector2(-1795.0, 1538.0),
		"dest_a": {"nome": "Asmeridios", "pos": Vector2(-3200.0, 1400.0)},
		"dest_b": {"nome": "Terras Dracônicas", "pos": Vector2(2300.0, 2600.0)},
	},
]

const INN_DEFS := [
	{
		"id": "inn_viajante", "nome": "Estalagem do Viajante",
		"pos": Vector2(-1890.0, 142.0), "rot": 0.35, "style": "medieval",
		"race": "humano", "gender": "masculino",
		"keeper": "Taverneiro Breno", "accent": Color(1.0, 0.78, 0.36),
		"rumor": "Dizem que atrás da Cachoeira do Vale existe uma gruta secreta cheia de cristais!",
	},
	{
		"id": "inn_folha", "nome": "Estalagem da Folha Dourada",
		"pos": Vector2(-285.0, -1105.0), "rot": -0.45, "style": "elfico",
		"race": "elfo", "gender": "feminino",
		"keeper": "Estalajadeira Lyra", "accent": Color(0.46, 0.96, 0.72),
		"rumor": "Nas noites claras, a Feira das Lanternas aparece nas clareiras perto das estradas!",
	},
	{
		"id": "inn_pico", "nome": "Estalagem do Pico Nevado",
		"pos": Vector2(1505.0, -1595.0), "rot": 0.80, "style": "rustico",
		"race": "anao", "gender": "masculino",
		"keeper": "Anão Torvald", "accent": Color(0.62, 0.88, 1.0),
		"rumor": "No Inverno o Lago Central congela inteiro — dá até para atravessar a pé até a Ilha!",
	},
	{
		"id": "inn_brasas", "nome": "Estalagem das Brasas",
		"pos": Vector2(1605.0, 1795.0), "rot": -0.95, "style": "draconiano",
		"race": "draconiano", "gender": "masculino",
		"keeper": "Veterano Kael", "accent": Color(1.0, 0.56, 0.24),
		"rumor": "Os cemitérios antigos ficam calmos de dia, mas despertam espectros assim que a lua sobe!",
	},
	{
		"id": "inn_pantano", "nome": "Estalagem do Musgo",
		"pos": Vector2(-2720.0, -760.0), "rot": 0.60, "style": "rustico",
		"race": "orc", "gender": "masculino",
		"keeper": "Hospedeiro Krag", "accent": Color(0.56, 0.94, 0.34),
		"rumor": "Os caçadores de Oritio constroem palafitas altas longe dos poços tóxicos — siga as passarelas!",
	},
	{
		"id": "inn_veu", "nome": "Estalagem do Véu",
		"pos": Vector2(2860.0, -1520.0), "rot": -0.75, "style": "sombrio",
		"race": "sombrio", "gender": "feminino",
		"keeper": "Estalajadeira Nyx", "accent": Color(0.76, 0.44, 1.0),
		"rumor": "Na Cidadela Nocturna e em Samodyr, os cristais violetas guiam viajantes durante as brumas densas.",
	},
	{
		"id": "inn_ponte_sul", "nome": "Estalagem da Ponte Sul",
		"pos": Vector2(-1020.0, 1560.0), "rot": 0.18, "style": "medieval",
		"race": "humano", "gender": "feminino",
		"keeper": "Dona Helena", "accent": Color(1.0, 0.84, 0.42),
		"rumor": "Valedouro cresceu muito ao sul — dizem que há fazendas e cabanas por toda a planície agora!",
	},
	{
		"id": "inn_passo_norte", "nome": "Estalagem do Passo Norte",
		"pos": Vector2(220.0, -2060.0), "rot": -0.15, "style": "elfico",
		"race": "elfo", "gender": "masculino",
		"keeper": "Estalajadeiro Faenor", "accent": Color(0.45, 0.96, 0.80),
		"rumor": "Do Passo Norte você chega tanto à copa de Elysiania quanto ao Bastião de Ferro dos anões!",
	},
]

const ROAD_SITE_DEFS := [
	# 4 Acampamentos de Lenhadores (+3 Madeira coletável)
	{"id": "camp_lumber_1", "kind": "lumber", "nome": "Acampamento dos Lenhadores do Oeste", "pos": Vector2(-2840.0, 880.0)},
	{"id": "camp_lumber_2", "kind": "lumber", "nome": "Corte de Madeira do Vale",            "pos": Vector2(-890.0, 945.0)},
	{"id": "camp_lumber_3", "kind": "lumber", "nome": "Serraria da Via Élfica",              "pos": Vector2(-1065.0, -1555.0)},
	{"id": "camp_lumber_4", "kind": "lumber", "nome": "Madeireiros da Encosta",              "pos": Vector2(440.0, -2035.0)},
	# 3 Ruínas de Pedágio Real (cofre resgatável 1x por save)
	{"id": "toll_real",     "kind": "toll",   "nome": "Ruínas do Pedágio Real",              "pos": Vector2(-2250.0, 260.0),  "gold": 140},
	{"id": "toll_sul",      "kind": "toll",   "nome": "Antigo Pedágio da Estrada do Sul",    "pos": Vector2(-360.0, 1572.0),  "gold": 165},
	{"id": "toll_norte",    "kind": "toll",   "nome": "Posto de Pedágio da Cordilheira",     "pos": Vector2(1290.0, -1240.0), "gold": 185},
]

static func inns() -> Array:
	return INN_DEFS

static func road_sites() -> Array:
	return ROAD_SITE_DEFS

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter
var atmosphere

var _sign_entries: Array[Dictionary] = []
var _inn_entries: Array[Dictionary] = []
var _site_entries: Array[Dictionary] = []

var _near_inn: Dictionary = {}
var _near_site: Dictionary = {}
var _active_inn: Dictionary = {}
var _check_timer: float = 0.0
var _was_captured: bool = false

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_fighter: Fighter, p_atmo = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	atmosphere = p_atmo
	add_to_group("modal_ui")

	_sign_entries.clear()
	for s_any in SIGNPOST_DEFS:
		var s: Dictionary = (s_any as Dictionary).duplicate(true)
		s["node"] = null
		_sign_entries.append(s)

	_inn_entries.clear()
	for i_any in INN_DEFS:
		var inn: Dictionary = (i_any as Dictionary).duplicate()
		inn["node"] = null
		_inn_entries.append(inn)

	_site_entries.clear()
	for r_any in ROAD_SITE_DEFS:
		var rs: Dictionary = (r_any as Dictionary).duplicate()
		rs["node"] = null
		rs["respawn"] = 0.0
		_site_entries.append(rs)

	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _is_toll_looted(tid: String) -> bool:
	return profile != null and profile.opened_secrets.has("toll:" + tid)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode != KEY_E:
		return
	if bool(player.get("in_interior")) or bool(player.get("sailing")) or _any_other_modal_open():
		return
	if not _near_inn.is_empty():
		_open_inn_modal(_near_inn)
		get_viewport().set_input_as_handled()
	elif not _near_site.is_empty():
		_interact_road_site(_near_site)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	for rs in _site_entries:
		if float(rs["respawn"]) > 0.0:
			rs["respawn"] = maxf(float(rs["respawn"]) - delta, 0.0)

	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")) or is_open():
		_near_inn = {}
		_near_site = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Streaming de Placas de Cruzamento
	for s in _sign_entries:
		var sp: Vector2 = s["pos"] as Vector2
		var d2 := p2.distance_to(sp)
		var nd = s["node"]
		if nd == null and d2 <= LOAD_DIST:
			s["node"] = _spawn_signpost(s)
		elif nd != null and d2 >= UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			s["node"] = null

	# Streaming de Estalagens de Beira de Estrada
	var best_inn: Dictionary = {}
	var best_inn_d := 9.5
	for inn in _inn_entries:
		var ip: Vector2 = inn["pos"] as Vector2
		var d2 := p2.distance_to(ip)
		var nd = inn["node"]
		if nd == null and d2 <= LOAD_DIST:
			inn["node"] = _spawn_inn(inn)
		elif nd != null and d2 >= UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			inn["node"] = null
		if d2 < best_inn_d:
			best_inn_d = d2
			best_inn = inn
	_near_inn = best_inn

	# Streaming de Acampamentos de Lenhadores e Ruínas de Pedágio
	var best_site: Dictionary = {}
	var best_site_d := 6.8
	for rs in _site_entries:
		var rp: Vector2 = rs["pos"] as Vector2
		var d2 := p2.distance_to(rp)
		var nd = rs["node"]
		if nd == null and d2 <= LOAD_DIST:
			rs["node"] = _spawn_road_site(rs)
		elif nd != null and d2 >= UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			rs["node"] = null
		var kind := String(rs["kind"])
		var ready := (float(rs["respawn"]) <= 0.0) if kind == "lumber" else (not _is_toll_looted(String(rs["id"])))
		if ready and d2 < best_site_d:
			best_site_d = d2
			best_site = rs
	_near_site = best_site

	if _prompt_panel != null:
		if not _near_inn.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🍺 Entrar na %s (%s)" % [String(_near_inn["nome"]), String(_near_inn["keeper"])]
		elif not _near_site.is_empty():
			_prompt_panel.visible = true
			if String(_near_site["kind"]) == "lumber":
				_prompt_label.text = "[E] 🪵 Recolher Pilha de Toras (+3 Madeira)"
			else:
				_prompt_label.text = "[E] 💰 Vasculhar Cofre do Pedágio Antigo"
		else:
			_prompt_panel.visible = false

# --- Interações (Estalagem, Lenhadores & Pedágio) ----------------------------

func _interact_road_site(rs: Dictionary) -> void:
	if profile == null:
		return
	var rp: Vector2 = rs["pos"] as Vector2
	var gh := world_map.get_height(rp.x, rp.y)
	if String(rs["kind"]) == "lumber":
		if float(rs["respawn"]) > 0.0:
			return
		rs["respawn"] = WOOD_RESPAWN
		var qty := 4 if WorldSeasons.global_season == WorldSeasons.Season.OUTONO else 3
		profile.add_material("madeira", qty)
		profile.add_xp(25)
		profile_changed.emit()
		SpellVFX.sparkle_burst(self, Vector3(rp.x, gh + 1.1, rp.y), Color(0.88, 0.66, 0.34), 16, "spark")
		status_message.emit("🪵 Recolheu +%d Madeira no %s! (+25 XP)" % [qty, String(rs["nome"])])
	else:
		var tid := String(rs["id"])
		if _is_toll_looted(tid):
			return
		profile.opened_secrets.append("toll:" + tid)
		var g := int(rs.get("gold", 150))
		profile.add_gold(g)
		profile.add_material("ferro", 2)
		profile.add_xp(65)
		profile_changed.emit()
		SpellVFX.sparkle_burst(self, Vector3(rp.x, gh + 1.2, rp.y), Color(1.0, 0.86, 0.36), 22, "star")
		status_message.emit("💰 Cofre das %s aberto! +%d Ouro · +2 Ferro · +65 XP" % [String(rs["nome"]), g])
	_near_site = {}

func _open_inn_modal(inn: Dictionary) -> void:
	_active_inn = inn
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_refresh_inn_modal()
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_inn_modal() -> void:
	if _modal_body == null or profile == null or _active_inn.is_empty():
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	var acc: Color = _active_inn["accent"] as Color
	_modal_body.add_child(AETHRA_THEME.label("🍺 %s" % String(_active_inn["nome"]).to_upper(), 18, acc))
	_modal_body.add_child(AETHRA_THEME.dim("%s · Seu Ouro: %d" % [String(_active_inn["keeper"]), profile.gold], 12))
	_modal_body.add_child(AETHRA_THEME.divider())

	_modal_body.add_child(_make_btn("🛏 Dormir até o Amanhecer — Recupera 100% Vida/Mana (35 Ouro)",
		Color(0.55, 0.94, 1.0), _inn_rest.bind(0.28), profile.gold < 35))
	_modal_body.add_child(_make_btn("🌙 Descansar até a Noite — Recupera 100% Vida/Mana (35 Ouro)",
		Color(0.78, 0.64, 1.0), _inn_rest.bind(0.92), profile.gold < 35))
	_modal_body.add_child(_make_btn("🍲 Ensopado Quente da Estrada — Recupera 100% Vida/Mana (25 Ouro)",
		Color(1.0, 0.84, 0.42), _inn_meal, profile.gold < 25))
	_modal_body.add_child(_make_btn("🧪 Comprar +1 Poção de Vida (30 Ouro)",
		Color(0.45, 0.96, 0.62), _inn_buy_potion.bind("vida"), profile.gold < 30))
	_modal_body.add_child(_make_btn("🔮 Comprar +1 Poção de Mana (30 Ouro)",
		Color(0.48, 0.80, 1.0), _inn_buy_potion.bind("mana"), profile.gold < 30))
	_modal_body.add_child(_make_btn("🗣 Ouvir Rumor da Estrada (Grátis)",
		Color(0.92, 0.88, 0.72), _inn_rumor, false))
	_modal_body.add_child(_make_btn("🍳 Cozinhar Pratos Avançados na Cozinha da Estalagem [O]",
		Color(1.0, 0.86, 0.38), _inn_open_cooking, false))
	_modal_body.add_child(AETHRA_THEME.divider())
	_modal_body.add_child(_make_btn("Sair da Estalagem (ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _restore_vitals() -> void:
	if fighter == null:
		return
	fighter.health = fighter.max_health
	fighter.mana = fighter.max_mana
	fighter.posture = fighter.max_posture
	fighter.health_changed.emit(fighter.health, fighter.max_health)
	fighter.mana_changed.emit(fighter.mana, fighter.max_mana)
	fighter.posture_changed.emit(fighter.posture, fighter.max_posture)

func _inn_rest(target_tod: float) -> void:
	if profile == null or not profile.spend_gold(35):
		return
	_restore_vitals()
	if atmosphere != null:
		atmosphere.time_of_day = target_tod
	profile_changed.emit()
	var period := "o amanhecer" if target_tod < 0.5 else "a noite"
	status_message.emit("🛏 Você descansou na %s até %s — energia 100%% restaurada!" % [String(_active_inn["nome"]), period])
	_close_modal()

func _inn_meal() -> void:
	if profile == null or not profile.spend_gold(25):
		return
	_restore_vitals()
	profile_changed.emit()
	status_message.emit("🍲 Ensopado delicioso! Vida e Mana completamente restauradas.")
	_refresh_inn_modal()

func _inn_buy_potion(kind: String) -> void:
	if profile == null or not profile.spend_gold(30):
		return
	profile.add_potion(kind, 1)
	profile_changed.emit()
	status_message.emit("🧪 Comprou +1 Poção de %s na estalagem!" % ("Vida" if kind == "vida" else "Mana"))
	_refresh_inn_modal()

func _inn_rumor() -> void:
	status_message.emit("🗣 %s: \"%s\"" % [String(_active_inn["keeper"]), String(_active_inn["rumor"])])
	_close_modal()

func _inn_open_cooking() -> void:
	_close_modal()
	get_tree().call_group("cooking_sys", "open_cooking_book")

# --- Construtores 3D (Placas, Estalagens, Acampamentos & Pedágios) -----------

func _spawn_signpost(s: Dictionary) -> Node3D:
	var sp: Vector2 = s["pos"] as Vector2
	var gh := world_map.get_height(sp.x, sp.y)
	var root := Node3D.new()
	root.name = "Placa_" + String(s["id"])
	root.position = Vector3(sp.x, gh, sp.y)
	add_child(root)

	var wood := WorldPBR.make("wood", Color("#7c5838"), 0.88, 0.0, 0.36)
	var plank := WorldPBR.make("wood", Color("#a27a4d"), 0.84, 0.0, 0.42)
	var stone := WorldPBR.make("stone", Color("#8a909a"), 0.92, 0.0, 0.36)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.86, 0.44)
	glow.emission_enabled = true; glow.emission = Color(1.0, 0.72, 0.24); glow.emission_energy_multiplier = 2.8

	_add_cyl(root, Vector3(0.0, 0.22, 0.0), 0.36, 0.46, 0.45, stone, false)
	WorldPresets.spawn_nature(root, "RockPath_Round_Small_1", Vector3(0.0, 0.02, 0.0), 0.4, 1.2)
	WorldPresets.spawn_nature(root, "Pebble_Round_2", Vector3(0.55, 0.0, 0.42), 1.1, 0.9)
	WorldPresets.spawn_nature(root, "Flower_3_Group", Vector3(-0.55, 0.0, -0.35), 0.2, 0.95)
	_add_box(root, Vector3(0.0, 1.85, 0.0), Vector3(0.20, 3.5, 0.20), wood, true)

	var da: Dictionary = s["dest_a"] as Dictionary
	var db: Dictionary = s["dest_b"] as Dictionary
	var lines_txt: PackedStringArray = []
	var y_slot := 2.75
	for dinfo in [da, db]:
		var dp: Vector2 = dinfo["pos"] as Vector2
		var dir2 := dp - sp
		var dist := dir2.length()
		var yaw := atan2(dir2.x, dir2.y)
		var arm := Node3D.new()
		arm.position = Vector3(0.0, y_slot, 0.0)
		arm.rotation.y = yaw
		root.add_child(arm)
		_add_box(arm, Vector3(0.0, 0.0, 0.62), Vector3(0.09, 0.28, 1.35), plank, false)
		var dstr := ("%.1f km" % (dist / 1000.0)) if dist >= 1000.0 else ("%.0f m" % dist)
		lines_txt.append("➜ %s (%s)" % [String(dinfo["nome"]), dstr])
		y_slot -= 0.44

	# Lanterna pendurada no topo da placa (acende à noite!)
	_add_box(root, Vector3(0.28, 3.45, 0.0), Vector3(0.56, 0.09, 0.09), wood, false)
	_add_box(root, Vector3(0.50, 3.22, 0.0), Vector3(0.22, 0.30, 0.22), glow, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.78, 0.38); lt.light_energy = 1.9; lt.omni_range = 14.0
	lt.shadow_enabled = false; lt.position = Vector3(0.50, 3.10, 0.0)
	lt.add_to_group("night_light")
	lt.set_meta("base_energy", 1.9); lt.set_meta("day_ratio", 0.08)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "\n".join(lines_txt)
	lbl.pixel_size = 0.0085; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.94, 0.78); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 4.05, 0.0); lbl.visibility_range_end = 52.0
	root.add_child(lbl)
	return root

func _spawn_inn(inn: Dictionary) -> Node3D:
	var ip: Vector2 = inn["pos"] as Vector2
	var gh := world_map.get_height(ip.x, ip.y)
	var rot := float(inn.get("rot", 0.0))
	var root := Node3D.new()
	root.name = "Estalagem_" + String(inn["id"])
	root.position = Vector3(ip.x, gh, ip.y)
	root.rotation.y = rot
	add_child(root)

	var acc: Color = inn["accent"] as Color
	var style_id := String(inn.get("style", "medieval"))
	var stone := WorldPBR.make("brick", Color("#868c94"), 0.92, 0.0, 0.26)
	var wood := WorldPBR.make("wood", Color("#7a5434"), 0.88, 0.0, 0.32)

	# 1. Estalagem real de 2 andares construída com o kit modular Medieval Village (HouseFactory)!
	var b := Basis(Vector3.UP, rot)
	var g_fn := func(lx: float, lz: float) -> float:
		var wp := b * Vector3(lx, 0.0, lz)
		return world_map.get_height(ip.x + wp.x, ip.y + wp.z) - gh
	WorldPresets.spawn_house(root, style_id, 3, Vector3.ZERO, 0.0, g_fn, 1.0, true)

	# Chaminé + escadaria de entrada + cercas + carroça + caixotes + jardim reais do projeto
	var props: Array = []
	HouseFactory.place(props, "Prop_Chimney", Vector3(2.2, 6.2, -1.6), 0.0)
	HouseFactory.place(props, "Stairs_Exterior_Straight", Vector3(0.0, -0.35, 3.65), 0.0)
	HouseFactory.place(props, "Prop_Wagon", Vector3(-5.2, 0.0, 1.8), 0.45)
	HouseFactory.place(props, "Prop_Crate", Vector3(3.8, 0.0, 2.2), 0.22)
	HouseFactory.place(props, "Prop_Crate", Vector3(4.5, 0.0, 1.4), -0.35)
	HouseFactory.place(props, "Prop_WoodenFence_Extension1", Vector3(-4.6, 0.0, -2.8), 0.0)
	HouseFactory.place(props, "Prop_WoodenFence_Single", Vector3(4.8, 0.0, -2.5), PI * 0.5)
	WorldPresets.spawn_kit_batch(root, props, null, false, 280.0)

	WorldPresets.spawn_nature(root, "RockPath_Round_Wide", Vector3(0.0, 0.03, 5.1), 0.0, 1.45)
	WorldPresets.spawn_nature(root, "Bush_Common_Flowers", Vector3(-3.6, 0.0, 3.8), 0.6, 0.95)
	WorldPresets.spawn_nature(root, "Flower_3_Group", Vector3(3.4, 0.0, 3.6), 1.4, 1.1)

	# Fogueira acolhedora no pátio da estalagem
	var fire_y := g_fn.call(4.6, 4.2) as float
	_add_cyl(root, Vector3(4.6, fire_y + 0.22, 4.2), 0.72, 0.88, 0.42, stone, false)
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.albedo_color = Color(1.0, 0.58, 0.16)
	fire.emission_enabled = true; fire.emission = Color(1.0, 0.48, 0.10); fire.emission_energy_multiplier = 3.2
	_add_cyl(root, Vector3(4.6, fire_y + 0.62, 4.2), 0.08, 0.36, 0.72, fire, false)

	# Mesa rústica de taverna ao ar livre
	var tbl_y := g_fn.call(-4.2, 4.4) as float
	_add_box(root, Vector3(-4.2, tbl_y + 0.82, 4.4), Vector3(2.2, 0.14, 1.1), wood, true)
	_add_box(root, Vector3(-4.2, tbl_y + 0.42, 5.2), Vector3(2.0, 0.14, 0.42), wood, false)

	# Estalajadeiro NPC real animado recebendo viajantes na entrada!
	var keep_y := g_fn.call(1.9, 4.6) as float
	var keep_res := WorldPresets.spawn_npc(
		root, String(inn.get("race", "humano")), String(inn.get("gender", "masculino")),
		Vector3(1.9, keep_y, 4.6), -0.25, "UAL1/Idle_Talking", "", 1.0, 0.4
	)
	if keep_res.is_empty():
		var cloak := _make_mat(acc.darkened(0.38), 0.84)
		var skin := _make_mat(Color("#e8c39e"), 0.75)
		_add_cyl(root, Vector3(1.9, keep_y + 0.95, 4.6), 0.24, 0.34, 1.25, cloak, false)
		_add_cyl(root, Vector3(1.9, keep_y + 1.78, 4.6), 0.21, 0.21, 0.40, skin, false)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.78, 0.40); lt.light_energy = 3.4; lt.omni_range = 26.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 3.6, 5.0)
	lt.add_to_group("night_light")
	lt.set_meta("base_energy", 3.4); lt.set_meta("day_ratio", 0.22)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "🍺 %s\n[E] Descansar & Provisões" % String(inn["nome"])
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = acc.lightened(0.15); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 9.6, 0.0); lbl.visibility_range_end = 82.0
	root.add_child(lbl)
	return root

func _spawn_road_site(rs: Dictionary) -> Node3D:
	var rp: Vector2 = rs["pos"] as Vector2
	var gh := world_map.get_height(rp.x, rp.y)
	var root := Node3D.new()
	root.name = "MarcoEstrada_" + String(rs["id"])
	root.position = Vector3(rp.x, gh, rp.y)
	add_child(root)

	var wood := WorldPBR.make("wood", Color("#7e5836"), 0.90, 0.0, 0.35)
	var bark := WorldPBR.make("wood", Color("#604026"), 0.92, 0.0, 0.40)
	if String(rs["kind"]) == "lumber":
		# Acampamento Madeireiro real: carroça, caixotes, pilhas de toras, troncos, pedras + lenhador animado!
		var lp: Array = []
		HouseFactory.place(lp, "Prop_Wagon", Vector3(-3.0, 0.0, -1.6), 0.55)
		HouseFactory.place(lp, "Prop_Crate", Vector3(-1.4, 0.0, 1.5), 0.3)
		HouseFactory.place(lp, "Prop_Crate", Vector3(-2.3, 0.0, 1.8), -0.4)
		HouseFactory.place(lp, "Prop_WoodenFence_Single", Vector3(3.4, 0.0, -2.0), 0.2)
		HouseFactory.place(lp, "Roof_Log", Vector3(1.6, 0.25, -0.4), 0.12)
		HouseFactory.place(lp, "Roof_Log", Vector3(1.6, 0.72, -0.4), 0.12)
		WorldPresets.spawn_kit_batch(root, lp, null, false, 240.0)
		for i in 4:
			var row_y := 0.24 + floor(float(i) * 0.5) * 0.38
			var lg := _add_cyl(root, Vector3(1.8, row_y, 1.2 + float(i % 2) * 0.44), 0.22, 0.24, 2.6, bark, false)
			lg.rotation.z = PI * 0.5
		_add_cyl(root, Vector3(0.0, 0.38, 1.2), 0.46, 0.54, 0.76, wood, true)
		WorldPresets.spawn_nature(root, "DeadTree_2", Vector3(-4.5, 0.0, 1.4), 1.1, 0.85)
		WorldPresets.spawn_nature(root, "Rock_Medium_2", Vector3(3.8, 0.0, 1.8), 0.7, 0.55)
		WorldPresets.spawn_nature(root, "Bush_Common", Vector3(-3.2, 0.0, 2.8), 0.2, 0.9)
		WorldPresets.spawn_npc(root, "humano", "masculino", Vector3(-0.9, 0.0, 0.7), 0.9, "UAL2/Farm_Harvest", "clava", 1.0, 0.3)

		var lbl := Label3D.new()
		lbl.text = "🪵 %s\n[E] Recolher Madeira" % String(rs["nome"])
		lbl.pixel_size = 0.0085; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(0.95, 0.80, 0.48); lbl.outline_size = 6
		lbl.position = Vector3(0.0, 3.3, 0.0); lbl.visibility_range_end = 56.0
		root.add_child(lbl)
	else:
		# Ruínas de Pedágio Real com arco de pedra Wall_Arch, muros de tijolo, heras e escombros reais!
		var gold := WorldPBR.make("metal", Color("#cfa03c"), 0.36, 0.72, 0.38)
		var tp: Array = []
		HouseFactory.place_scaled(tp, "Wall_Arch", Vector3(0.0, 0.0, 0.0), 0.0, 1.55)
		HouseFactory.place(tp, "Wall_UnevenBrick_Straight", Vector3(-3.2, 0.0, 0.0), 0.0)
		HouseFactory.place(tp, "Wall_UnevenBrick_Straight", Vector3(3.2, 0.0, 0.0), 0.0)
		HouseFactory.place(tp, "Corner_Exterior_Brick", Vector3(-4.2, 0.0, 0.0), 0.0)
		HouseFactory.place(tp, "Corner_Exterior_Brick", Vector3(4.2, 0.0, 0.0), PI * 0.5)
		HouseFactory.place(tp, "Prop_Vine1", Vector3(-2.8, 2.3, 0.25), 0.0)
		HouseFactory.place(tp, "Prop_Vine2", Vector3(2.9, 2.2, 0.25), 0.0)
		HouseFactory.place(tp, "Prop_Brick1", Vector3(-1.6, 0.0, 1.8), 0.4)
		HouseFactory.place(tp, "Prop_Brick3", Vector3(2.2, 0.0, -1.4), 1.2)
		HouseFactory.place(tp, "Prop_Crate", Vector3(-2.6, 0.0, 1.3), 0.5)
		WorldPresets.spawn_kit_batch(root, tp, null, false, 260.0)
		WorldPresets.spawn_nature(root, "Rock_Medium_1", Vector3(3.8, 0.0, 1.5), 0.5, 0.65)
		WorldPresets.spawn_nature(root, "RockPath_Square_Wide", Vector3(0.0, 0.03, 0.0), 0.0, 1.5)
		var beam := _add_box(root, Vector3(-0.4, 1.25, 0.25), Vector3(3.8, 0.16, 0.16), wood, false)
		beam.rotation.z = -0.32
		_add_box(root, Vector3(-1.6, 0.42, 1.15), Vector3(1.0, 0.65, 0.70), gold, false)
		var lbl := Label3D.new()
		lbl.text = "🏛 %s\n[E] Vasculhar Cofre" % String(rs["nome"])
		lbl.pixel_size = 0.0085; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 0.90, 0.52); lbl.outline_size = 6
		lbl.position = Vector3(0.0, 5.2, 0.0); lbl.visibility_range_end = 60.0
		root.add_child(lbl)
	return root

# --- UI & Primitivas ---------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -255; _prompt_panel.offset_right = 255
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.80, 0.36), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(1.0, 0.94, 0.78))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.78, 0.36), 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 8)
	margin.add_child(_modal_body)

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.52, 0.58))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	return b

func _make_mat(col: Color, rough: float = 0.88, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = metal
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new(); sh.size = size
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 8
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new(); sh.radius = maxf(rt, rb); sh.height = h
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi
