class_name PlayerHouse
extends Node3D
## Sistema Completo de Construção de Casa do Jogador em Aethra:
## - Tecla [U] abre o Catálogo de Plantas (4 modelos arquitetônicos) ou o Painel da Casa
## - Modo Fantasma de Posicionamento Livre (verde = válido / vermelho = bloqueado com motivo)
##   com rotação livre ([Z]/[X] ou roda do mouse) e 4 lotes cênicos sugeridos no Mapa [M]
## - Construção Progressiva em 5 Etapas 3D reais usando peças modulares do HouseFactory:
##   0: Terreno Demarcado -> 1: Fundação e Piso -> 2: Estrutura e Andaimes ->
##   3: Paredes, Janelas e Porta -> 4: Telhado, Chaminé com Fumaça e Lanterna Noturna
## - Bancada de Obra [E] com depósito parcial de recursos (Madeira, Pedra, Ferro, Tecido, Cristal)
##   e opção de Demolir / Realocar com 70% de reembolso (itens do Baú permanecem seguros)
## - Interior Entrável ([E] na porta a partir da Etapa 4) em bolsa isolada:
##   • Baú Pessoal (20 a 40 espaços conforme modelo) com transferência bidirecional da Mochila
##   • Cama (cura 100% Vida/Mana/Postura + escolha do horário do dia na atmosfera)
##   • Parede de Troféus 3D dos 6 Sub-Chefes de Aethra
##   • Lareira acesa aconchegante

signal status_message(text: String)
signal profile_changed
signal inventory_changed
signal house_updated(placed: bool, pos: Vector2, stage: int, label_name: String)
signal forge_requested(title: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const HOUSE_FACTORY := preload("res://world/settlements/house_factory.gd")
const WORLD_INTERIORS := preload("res://world/core/world_interiors.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const POCKET_ORIGIN := Vector3(120.0, -320.0, 0.0)
const LOAD_RADIUS := 250.0
const UNLOAD_RADIUS := 320.0
const PLACE_DISTANCE := 9.8
const MAX_SLOPE_DELTA := 2.35
const REFUND_RATE := 0.70

const BRICK_TEX := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_BaseColor.png"
const CHIMNEY_GLTF := "res://assets/packs/medieval_village/glTF/Prop_Chimney.gltf"
const CRATE_GLTF := "res://assets/packs/medieval_village/glTF/Prop_Crate.gltf"

const MODEL_ORDER := ["cabana", "medieval", "elfico", "mansao"]

const STAGE_TITLES := [
	"Terreno Demarcado",
	"Fundação e Piso",
	"Estrutura e Vigas",
	"Paredes, Janelas e Porta",
	"Telhado e Acabamento",
]

const MAT_ORDER := ["madeira", "pedra", "ferro", "tecido", "cristal"]

const MAT_LABELS := {
	"madeira": "Madeira",
	"pedra": "Pedra",
	"ferro": "Ferro",
	"tecido": "Tecido",
	"cristal": "Cristal",
	"minerio": "Minério",
	"erva": "Erva",
}

const MAT_COLORS := {
	"madeira": Color(0.86, 0.62, 0.34),
	"pedra": Color(0.76, 0.80, 0.86),
	"ferro": Color(0.68, 0.76, 0.88),
	"tecido": Color(0.94, 0.82, 0.56),
	"cristal": Color(0.46, 0.90, 1.0),
	"minerio": Color(0.80, 0.72, 0.64),
	"erva": Color(0.48, 0.96, 0.52),
}

const HOUSE_MODELS := {
	"cabana": {
		"id": "cabana",
		"nome": "Cabana Rústica",
		"subtitulo": "1 andar · Pedra e madeira · Rápida de erguer",
		"style": "rustico",
		"variant": 1,
		"scale": 1.0,
		"half": 3.0,
		"floors": 1,
		"height": 6.2,
		"stash_slots": 20,
		"accent": Color(0.96, 0.74, 0.38),
		"wall_col": Color("#7c6248"),
		"floor_col": Color("#543b24"),
		"rug_col": Color("#8c3228"),
		"stages": [
			{"pedra": 8, "madeira": 6},
			{"madeira": 10, "ferro": 2},
			{"pedra": 8, "madeira": 8, "ferro": 2},
			{"madeira": 8, "tecido": 3, "ferro": 2},
		],
	},
	"medieval": {
		"id": "medieval",
		"nome": "Casa Medieval",
		"subtitulo": "2 andares · Reboco nobre, telhas e ótimo baú",
		"style": "medieval",
		"variant": 3,
		"scale": 1.0,
		"half": 3.0,
		"floors": 2,
		"height": 9.2,
		"stash_slots": 28,
		"accent": Color(0.56, 0.84, 1.0),
		"wall_col": Color("#9c8f78"),
		"floor_col": Color("#4d3826"),
		"rug_col": Color("#2a4d82"),
		"stages": [
			{"pedra": 12, "madeira": 8},
			{"madeira": 14, "ferro": 4},
			{"pedra": 12, "madeira": 10, "ferro": 4},
			{"madeira": 10, "tecido": 4, "ferro": 3},
		],
	},
	"elfico": {
		"id": "elfico",
		"nome": "Refúgio Élfico",
		"subtitulo": "2 andares · Arcos de cedro, vinhas e cristal",
		"style": "elfico",
		"variant": 3,
		"scale": 1.0,
		"half": 3.0,
		"floors": 2,
		"height": 9.2,
		"stash_slots": 32,
		"accent": Color(0.42, 0.98, 0.72),
		"wall_col": Color("#869c84"),
		"floor_col": Color("#6e573a"),
		"rug_col": Color("#246850"),
		"stages": [
			{"pedra": 10, "madeira": 10},
			{"madeira": 14, "ferro": 3, "cristal": 1},
			{"pedra": 10, "madeira": 12, "cristal": 2},
			{"madeira": 10, "tecido": 6, "cristal": 3},
		],
	},
	"mansao": {
		"id": "mansao",
		"nome": "Mansão Nobre",
		"subtitulo": "2 andares amplos · Pedra imponente e 40 espaços",
		"style": "sombrio",
		"variant": 3,
		"scale": 1.22,
		"half": 3.66,
		"floors": 2,
		"height": 11.2,
		"stash_slots": 40,
		"accent": Color(0.84, 0.62, 1.0),
		"wall_col": Color("#5c5266"),
		"floor_col": Color("#3a3440"),
		"rug_col": Color("#6b264e"),
		"stages": [
			{"pedra": 18, "madeira": 8},
			{"madeira": 16, "ferro": 6},
			{"pedra": 18, "madeira": 10, "ferro": 6},
			{"madeira": 12, "tecido": 6, "cristal": 4, "ferro": 4},
		],
	},
}

const RECOMMENDED_LOTS := [
	{
		"id": "lote_asmeridios",
		"nome": "Colina de Asmeridios",
		"desc": "Planície suave perto de carvalhos e pedreiras iniciais",
		"pos": Vector2(-2990.0, 1465.0),
		"raca": &"humano",
	},
	{
		"id": "lote_lago",
		"nome": "Margem do Lago Aethra",
		"desc": "Vista panorâmica para o Lago Central e Ilha do Dragão",
		"pos": Vector2(-580.0, 290.0),
		"raca": &"humano",
	},
	{
		"id": "lote_elysiania",
		"nome": "Clareira de Elysiania",
		"desc": "Bosque tranquilo cercado por cedros e névoa élfica",
		"pos": Vector2(-490.0, -1920.0),
		"raca": &"elfo",
	},
	{
		"id": "lote_eldros",
		"nome": "Mirante de Eldros",
		"desc": "Platô serrano próximo às minas de ferro e pedreiras",
		"pos": Vector2(1660.0, -2060.0),
		"raca": &"anao",
	},
]

const TROPHY_DEFS := [
	{"id": "golem", "nome": "Golem de Pedra Antigo", "reino": "Planícies Humanas", "color": Color(0.86, 0.68, 0.34), "shape": "golem"},
	{"id": "hydra", "nome": "Hidra do Lodo", "reino": "Pântano Orc", "color": Color(0.42, 0.96, 0.34), "shape": "hydra"},
	{"id": "ent", "nome": "Ent Ancestral", "reino": "Floresta Élfica", "color": Color(0.32, 1.0, 0.68), "shape": "ent"},
	{"id": "automaton", "nome": "Autômato de Ferro", "reino": "Montanhas Anãs", "color": Color(1.0, 0.68, 0.24), "shape": "automaton"},
	{"id": "eclipse", "nome": "Cavaleiro do Eclipse", "reino": "Terras Sombrias", "color": Color(0.78, 0.36, 1.0), "shape": "eclipse"},
	{"id": "wyvern", "nome": "Wyvern de Magma", "reino": "Vulcão Draconiano", "color": Color(1.0, 0.38, 0.14), "shape": "wyvern"},
	{"id": "ancient_dragon", "nome": "Dragão Ancestral", "reino": "Ilha Central", "color": Color(1.0, 0.90, 0.32), "shape": "dragon"},
	{"id": "sea_serpent", "nome": "Leviatã dos Mares", "reino": "Oceano Oeste", "color": Color(0.32, 0.96, 1.0), "shape": "serpent"},
]

const ANNEX_ORDER := ["forja", "alquimia", "estabulo", "horta", "curral"]
const ANNEX_DEFS := {
	"forja": {
		"id": "forja", "nome": "Forja Pessoal", "icon": "⚒",
		"desc": "Aprimore armas até +5, funda minérios e aplique Encantamentos Elementais em casa!",
		"cost": {"pedra": 12, "ferro": 6, "minerio": 4},
		"color": Color(1.0, 0.66, 0.28),
		"offset": Vector3(-2.8, 0.0, 1.1),
	},
	"alquimia": {
		"id": "alquimia", "nome": "Caldeirão de Alquimia", "icon": "⚗",
		"desc": "Prepare Poções de Vida, Mana e Elixires raros usando ervas da sua horta!",
		"cost": {"madeira": 8, "ferro": 4, "erva": 4, "cristal": 1},
		"color": Color(0.44, 0.96, 0.68),
		"offset": Vector3(2.8, 0.0, -1.1),
	},
	"estabulo": {
		"id": "estabulo", "nome": "Estábulo Privado", "icon": "🐎",
		"desc": "Abrigo para seu cavalo e carroça com bênção de vigor total ao interagir.",
		"cost": {"madeira": 14, "pedra": 6, "tecido": 2},
		"color": Color(0.92, 0.76, 0.44),
		"offset": Vector3(-3.1, 0.0, -2.5),
	},
	"horta": {
		"id": "horta", "nome": "Horta de Ervas", "icon": "🌿",
		"desc": "Cultiva ervas frescas e fibra a cada 3 min (amadurece na hora ao dormir na Cama!).",
		"cost": {"madeira": 10, "pedra": 4, "erva": 3},
		"color": Color(0.54, 0.98, 0.44),
		"offset": Vector3(2.6, 0.0, -3.5),
	},
	"curral": {
		"id": "curral", "nome": "Fazenda & Curral Vivo", "icon": "🐄",
		"desc": "Galinhas, vacas e ovelhas animadas que produzem +3 Ovos, +2 Leite e +2 Tecido para Culinária [O]!",
		"cost": {"madeira": 12, "pedra": 6, "tecido": 3},
		"color": Color(1.0, 0.86, 0.44),
		"offset": Vector3(-4.2, 0.0, 4.4),
	},
}

const DECOR_ORDER := ["padrao", "real", "bosque", "nordico", "imperial"]
const DECOR_THEMES := {
	"padrao":   {"nome": "Clássico do Modelo", "wall": Color(0, 0, 0, 0), "floor": Color(0, 0, 0, 0), "rug": Color(0, 0, 0, 0), "accent": Color(0.96, 0.84, 0.48)},
	"real":     {"nome": "Salão Real Dourado", "wall": Color("#a89878"), "floor": Color("#5c3f26"), "rug": Color("#244c88"), "accent": Color(1.0, 0.86, 0.36)},
	"bosque":   {"nome": "Bosque Esmeralda",   "wall": Color("#7e9a82"), "floor": Color("#644e34"), "rug": Color("#1e6e4c"), "accent": Color(0.42, 0.98, 0.72)},
	"nordico":  {"nome": "Salão de Eldros",    "wall": Color("#768292"), "floor": Color("#4a423b"), "rug": Color("#68322c"), "accent": Color(0.64, 0.86, 1.0)},
	"imperial": {"nome": "Obsidiana Imperial", "wall": Color("#4a4058"), "floor": Color("#2f2a38"), "rug": Color("#7a1f48"), "accent": Color(0.86, 0.54, 1.0)},
}

const GARDEN_GROW_SECONDS := 180.0
const FARM_PRODUCE_SECONDS := 90.0
const MAX_RACK_WEAPONS := 3

static func recommended_lots() -> Array:
	return RECOMMENDED_LOTS

static var _piece_cache: Dictionary = {}
static var _smoke_tex: Texture2D

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter
var atmosphere
var chunk_manager: ChunkManager

# Estado externo da casa no mundo
var _world_house_root: Node3D
var _world_house_loaded: bool = false
var _door_world_pos: Vector3 = Vector3.ZERO
var _bench_world_pos: Vector3 = Vector3.ZERO
var _annex_world_pos: Dictionary = {}
var _near_door: bool = false
var _near_bench: bool = false
var _near_annex: String = ""
var _garden_timer: float = 0.0
var _garden_stage_visual: int = -1
var _farm_animals: Array[Dictionary] = []
var _farm_anim_t: float = 0.0
var _check_timer: float = 0.0

# Modo Fantasma de posicionamento livre
var _placing: bool = false
var _placing_model: String = "cabana"
var _ghost_root: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_arrow_mat: StandardMaterial3D
var _ghost_rot: float = 0.0
var _ghost_pos2: Vector2 = Vector2.ZERO
var _ghost_valid: bool = false
var _ghost_reason: String = ""
var _ghost_g_max: float = 0.0

# Estado interno (casa entrável)
var _inside: bool = false
var _transitioning: bool = false
var _return_pos: Vector3 = Vector3.ZERO
var _interior_root: Node3D
var _exit_pos: Vector3 = Vector3.ZERO
var _stash_pos: Vector3 = Vector3.ZERO
var _bed_pos: Vector3 = Vector3.ZERO
var _trophy_pos: Vector3 = Vector3.ZERO
var _rack_pos: Vector3 = Vector3.ZERO
var _decor_pos: Vector3 = Vector3.ZERO
var _hearth_light: OmniLight3D
var _hearth_time: float = 0.0
var _near_inner: String = "" # "exit" | "stash" | "bed" | "trophy" | "rack" | "decor"

# Interface
var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _place_banner: PanelContainer
var _place_title: Label
var _place_status: Label
var _fade_rect: ColorRect
var _modal_root: Control
var _modal_panel: PanelContainer
var _modal_body: VBoxContainer
var _modal_kind: String = "" # "catalog" | "status" | "workbench" | "stash" | "bed" | "trophies"
var _demolish_armed: bool = false
var _was_captured: bool = false

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_fighter: Fighter,
		p_atmo = null, p_chunks: ChunkManager = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	atmosphere = p_atmo
	chunk_manager = p_chunks
	add_to_group("modal_ui")
	add_to_group("player_house_sys")
	_build_ui()
	refresh_from_profile()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func is_placing() -> bool:
	return _placing

func is_inside_house() -> bool:
	return _inside

func has_house() -> bool:
	return profile != null and bool(profile.house_data.get("placed", false))

func is_completed() -> bool:
	return has_house() and int(profile.house_data.get("stage", 0)) >= 4

func get_house_pos2() -> Vector2:
	if not has_house():
		return Vector2.ZERO
	return Vector2(float(profile.house_data.get("x", 0.0)), float(profile.house_data.get("z", 0.0)))

func get_front_door_pos2() -> Vector2:
	if not has_house():
		return Vector2.ZERO
	_recompute_world_anchors()
	return Vector2(_door_world_pos.x, _door_world_pos.z)

func get_house_stage() -> int:
	if not has_house():
		return -1
	return int(profile.house_data.get("stage", 0))

func get_house_label() -> String:
	if not has_house():
		return ""
	var mid := String(profile.house_data.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var stage := get_house_stage()
	if stage >= 4:
		return "Minha Casa (" + String(mdef["nome"]) + ")"
	return "Minha Obra (" + String(mdef["nome"]) + " · %d/4)" % stage

func get_exclusion_radius() -> float:
	if not has_house():
		return 0.0
	var mid := String(profile.house_data.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var annexes: Dictionary = profile.house_data.get("annexes", {})
	var extra := 7.6 if not annexes.is_empty() else 4.8
	return float(mdef.get("half", 3.0)) + extra

func _has_annex(annex_id: String) -> bool:
	if not has_house():
		return false
	var annexes: Dictionary = profile.house_data.get("annexes", {})
	return bool(annexes.get(annex_id, false))

func _garden_stage() -> int:
	if not _has_annex("horta"):
		return 0
	var prog := float(profile.house_data.get("garden_progress", GARDEN_GROW_SECONDS))
	if prog >= GARDEN_GROW_SECONDS:
		return 2
	if prog >= GARDEN_GROW_SECONDS * 0.45:
		return 1
	return 0

func refresh_from_profile() -> void:
	_cancel_placement(false)
	_close_modal()
	if _inside:
		force_exit_house()
	_unload_world_house()
	if has_house():
		_recompute_world_anchors()
		if player != null:
			var p2 := Vector2(player.global_position.x, player.global_position.z)
			if p2.distance_to(get_house_pos2()) <= LOAD_RADIUS:
				_load_world_house()
	_emit_house_state()

func _emit_house_state() -> void:
	house_updated.emit(has_house(), get_house_pos2(), get_house_stage(), get_house_label())

func force_exit_house() -> void:
	_close_modal()
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
		_interior_root = null
	_hearth_light = null
	_inside = false
	_near_inner = ""
	if player != null:
		player.set("in_interior", false)
	if _prompt_panel != null:
		_prompt_panel.visible = false

# --- Loop Principal ----------------------------------------------------------

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	# Crescimento contínuo da Horta de Ervas e produção da Fazenda/Curral (mesmo explorando!)
	if _has_annex("horta"):
		var gprog := float(profile.house_data.get("garden_progress", GARDEN_GROW_SECONDS))
		if gprog < GARDEN_GROW_SECONDS:
			gprog = minf(gprog + delta, GARDEN_GROW_SECONDS)
			profile.house_data["garden_progress"] = gprog
			var new_gst := _garden_stage()
			if _world_house_loaded and new_gst != _garden_stage_visual:
				_load_world_house()

	if _has_annex("curral"):
		var fprog := float(profile.house_data.get("farm_progress", FARM_PRODUCE_SECONDS))
		if fprog < FARM_PRODUCE_SECONDS:
			profile.house_data["farm_progress"] = minf(fprog + delta, FARM_PRODUCE_SECONDS)
		if _world_house_loaded and not _farm_animals.is_empty():
			_farm_anim_t += delta
			for fa in _farm_animals:
				var nd = fa["node"]
				if nd == null or not is_instance_valid(nd):
					continue
				var an := nd as Node3D
				var base_p: Vector3 = fa["base"] as Vector3
				var ph := float(fa["phase"])
				var rad := float(fa["rad"])
				var spd := float(fa["spd"])
				var ang := _farm_anim_t * spd + ph
				var nx := base_p.x + cos(ang) * rad
				var nz := base_p.z + sin(ang) * rad
				var hop := absf(sin(ang * 3.0)) * (0.10 if bool(fa["chicken"]) else 0.04)
				an.position = Vector3(nx, base_p.y + hop, nz)
				an.rotation.y = atan2(-sin(ang), cos(ang))

	# Modo Fantasma: atualiza posição, validação e cor em tempo real
	if _placing:
		_update_placement()
		return

	# Dentro da Casa: cintilação da lareira + detecção de mobília interativa
	if _inside:
		_hearth_time += delta
		if _hearth_light != null and is_instance_valid(_hearth_light):
			_hearth_light.light_energy = 2.6 + sin(_hearth_time * 7.2) * 0.25 + sin(_hearth_time * 13.7) * 0.14
		_check_timer += delta
		if _check_timer < 0.14:
			return
		_check_timer = 0.0
		_update_interior_prompts()
		return

	# Fora da Casa: streaming da construção + detecção da Porta / Bancada
	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0

	if not has_house() or bool(player.get("in_interior")) or bool(player.get("sailing")):
		_near_door = false
		_near_bench = false
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var ppos := player.global_position
	var p2 := Vector2(ppos.x, ppos.z)
	var h2 := get_house_pos2()
	var dist := p2.distance_to(h2)
	if not _world_house_loaded and dist <= LOAD_RADIUS:
		_load_world_house()
	elif _world_house_loaded and dist >= UNLOAD_RADIUS:
		_unload_world_house()

	_near_door = is_completed() and ppos.distance_to(_door_world_pos) <= 3.6
	_near_bench = ppos.distance_to(_bench_world_pos) <= 3.8
	_near_annex = ""
	if is_completed():
		var best_ad := 3.8
		for aid in ANNEX_ORDER:
			if not _has_annex(aid) or not _annex_world_pos.has(aid):
				continue
			var ad := ppos.distance_to(_annex_world_pos[aid] as Vector3)
			if ad <= best_ad:
				best_ad = ad
				_near_annex = aid

	if _prompt_panel != null:
		if is_open():
			_prompt_panel.visible = false
		elif _near_door:
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🏡 Entrar na Minha Casa"
		elif _near_annex != "":
			_prompt_panel.visible = true
			match _near_annex:
				"forja":
					_prompt_label.text = "[E] ⚒ Forja Pessoal (Aprimorar +5 & Encantar)"
				"alquimia":
					_prompt_label.text = "[E] ⚗ Caldeirão de Alquimia (Destilar Poções)"
				"estabulo":
					_prompt_label.text = "[E] 🐎 Estábulo Privado (Descansar & Chamar Montaria)"
				"horta":
					var gst := _garden_stage()
					if gst >= 2:
						_prompt_label.text = "[E] 🌿 Colher Horta de Ervas (Pronta!)"
					else:
						var left := maxi(int(ceil(GARDEN_GROW_SECONDS - float(profile.house_data.get("garden_progress", 0.0)))), 1)
						_prompt_label.text = "🌿 Horta crescendo... (%ds restantes — dormir na Cama acelera!)" % left
				"curral":
					var fprog := float(profile.house_data.get("farm_progress", FARM_PRODUCE_SECONDS))
					if fprog >= FARM_PRODUCE_SECONDS:
						_prompt_label.text = "[E] 🐄 Coletar da Fazenda (+3 Ovos · +2 Leite · +2 Tecido!)"
					else:
						var fleft := maxi(int(ceil(FARM_PRODUCE_SECONDS - fprog)), 1)
						_prompt_label.text = "🐄 Animais produzindo... (%ds restantes — dormir na Cama acelera!)" % fleft
		elif _near_bench:
			_prompt_panel.visible = true
			if is_completed():
				_prompt_label.text = "[E] ⚙ Bancada da Casa (Anexos, Decoração & Gestão)"
			else:
				var st := get_house_stage()
				var next_name: String = STAGE_TITLES[clampi(st + 1, 0, STAGE_TITLES.size() - 1)]
				_prompt_label.text = "[E] 🔨 Bancada de Obra — Etapa %d/4: %s" % [st + 1, next_name]
		else:
			_prompt_panel.visible = false

func _update_interior_prompts() -> void:
	if _prompt_panel == null or player == null:
		return
	if is_open() or _transitioning:
		_prompt_panel.visible = false
		return
	var p := player.global_position
	var best_kind := ""
	var best_d := 3.1
	var checks := [
		{"k": "exit", "p": _exit_pos, "r": 2.9},
		{"k": "stash", "p": _stash_pos, "r": 2.9},
		{"k": "bed", "p": _bed_pos, "r": 3.1},
		{"k": "trophy", "p": _trophy_pos, "r": 3.3},
		{"k": "rack", "p": _rack_pos, "r": 3.0},
		{"k": "decor", "p": _decor_pos, "r": 2.9},
	]
	for item in checks:
		var c: Dictionary = item
		var d := p.distance_to(c["p"] as Vector3)
		if d <= float(c["r"]) and d < best_d:
			best_d = d
			best_kind = String(c["k"])
	_near_inner = best_kind
	match _near_inner:
		"exit":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🚪 Sair para Aethra"
		"stash":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 📦 Abrir Baú Pessoal (%d/%d)" % [_stash_used_count(), _current_stash_capacity()]
		"bed":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🛏 Descansar na Cama (Cura + Horário)"
		"trophy":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🏆 Parede de Troféus (%d/%d Chefes)" % [_unlocked_trophy_count(), TROPHY_DEFS.size()]
		"rack":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] ⚔ Suporte de Armas (%d/%d exibidas)" % [profile.house_weapon_rack.size() if profile != null else 0, MAX_RACK_WEAPONS]
		"decor":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🎨 Mesa de Decoração (Trocar Tema Interior)"
		_:
			_prompt_panel.visible = false

# --- Entrada de Teclado e Mouse ----------------------------------------------

func _input(event: InputEvent) -> void:
	if not _placing:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		match ke.keycode:
			KEY_Z, KEY_LEFT:
				_ghost_rot = wrapf(_ghost_rot - deg_to_rad(15.0), -PI, PI)
				get_viewport().set_input_as_handled()
			KEY_X, KEY_RIGHT:
				_ghost_rot = wrapf(_ghost_rot + deg_to_rad(15.0), -PI, PI)
				get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER, KEY_E:
				_confirm_placement()
				get_viewport().set_input_as_handled()
			KEY_ESCAPE, KEY_U, KEY_BACKSPACE:
				_cancel_placement(true)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_ghost_rot = wrapf(_ghost_rot - deg_to_rad(15.0), -PI, PI)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				_ghost_rot = wrapf(_ghost_rot + deg_to_rad(15.0), -PI, PI)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_confirm_placement()
				get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if _transitioning or _placing or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_U:
			_close_modal()
			get_viewport().set_input_as_handled()
		return

	if _other_modal_open():
		return

	if ke.keycode == KEY_U:
		if bool(player.get("sailing")):
			status_message.emit("Desembarque do barco antes de planejar sua casa!")
			get_viewport().set_input_as_handled()
			return
		if bool(player.get("in_interior")) and not _inside:
			status_message.emit("Saia da taverna ou masmorra para abrir o painel de construção.")
			get_viewport().set_input_as_handled()
			return
		if has_house():
			_open_status_modal()
		else:
			_open_catalog_modal()
		get_viewport().set_input_as_handled()
		return

	if ke.keycode == KEY_E:
		if _inside:
			match _near_inner:
				"exit":
					_exit_house()
					get_viewport().set_input_as_handled()
				"stash":
					_open_stash_modal()
					get_viewport().set_input_as_handled()
				"bed":
					_open_bed_modal()
					get_viewport().set_input_as_handled()
				"trophy":
					_open_trophy_modal()
					get_viewport().set_input_as_handled()
				"rack":
					_open_weapon_rack_modal()
					get_viewport().set_input_as_handled()
				"decor":
					_open_decor_modal()
					get_viewport().set_input_as_handled()
			return
		if bool(player.get("sailing")) or bool(player.get("in_interior")):
			return
		if _near_door and is_completed():
			_enter_house()
			get_viewport().set_input_as_handled()
		elif _near_annex != "" and is_completed():
			_interact_annex(_near_annex)
			get_viewport().set_input_as_handled()
		elif _near_bench and has_house():
			_open_workbench_modal()
			get_viewport().set_input_as_handled()

func _other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

# --- Modo Fantasma de Posicionamento Livre -----------------------------------

func _start_placement(model_id: String) -> void:
	if not HOUSE_MODELS.has(model_id):
		model_id = "cabana"
	_close_modal()
	_cancel_placement(false)
	_placing = true
	_placing_model = model_id
	_ghost_rot = 0.0
	if player != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var f := -cam.global_transform.basis.z
			_ghost_rot = atan2(-f.x, -f.z)
	_build_ghost_mesh(HOUSE_MODELS[model_id] as Dictionary)
	if _place_banner != null:
		_place_banner.visible = true
		_place_title.text = "📐 POSICIONANDO: %s" % String((HOUSE_MODELS[model_id] as Dictionary)["nome"]).to_upper()
	_update_placement()
	status_message.emit("Caminhe para escolher o terreno! [Z]/[X] ou Roda giram · [Enter]/[E]/Botão Dir. confirmam · [ESC] cancela.")

func _cancel_placement(notify: bool) -> void:
	_placing = false
	if _ghost_root != null and is_instance_valid(_ghost_root):
		_ghost_root.queue_free()
		_ghost_root = null
	if _place_banner != null:
		_place_banner.visible = false
	if notify:
		status_message.emit("Posicionamento de casa cancelado.")

func _build_ghost_mesh(mdef: Dictionary) -> void:
	if _ghost_root != null and is_instance_valid(_ghost_root):
		_ghost_root.queue_free()
	_ghost_root = Node3D.new()
	_ghost_root.name = "HouseGhost"
	add_child(_ghost_root)

	var half := float(mdef["half"])
	var wall_h := 3.0 * float(mdef["floors"]) * float(mdef["scale"])
	var w := half * 2.0

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_mat.albedo_color = Color(0.24, 0.96, 0.50, 0.30)

	_ghost_arrow_mat = StandardMaterial3D.new()
	_ghost_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_arrow_mat.albedo_color = Color(1.0, 0.90, 0.32, 0.85)

	# Corpo translúcido da casa
	var body_mi := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = Vector3(w, wall_h, w)
	body_mi.mesh = body_box
	body_mi.material_override = _ghost_mat
	body_mi.position = Vector3(0.0, wall_h * 0.5, 0.0)
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(body_mi)

	# Telhado prismático translúcido
	var roof_mi := MeshInstance3D.new()
	var roof_prism := PrismMesh.new()
	roof_prism.size = Vector3(w + 0.6, 2.4 * float(mdef["scale"]), w + 0.6)
	roof_mi.mesh = roof_prism
	roof_mi.material_override = _ghost_mat
	roof_mi.position = Vector3(0.0, wall_h + 1.2 * float(mdef["scale"]), 0.0)
	roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(roof_mi)

	# Moldura luminosa de contorno no chão
	var rim_h := 0.16
	var rim_t := 0.16
	for side in [
		[Vector3(0.0, rim_h * 0.5, half + 0.15), Vector3(w + 0.4, rim_h, rim_t)],
		[Vector3(0.0, rim_h * 0.5, -half - 0.15), Vector3(w + 0.4, rim_h, rim_t)],
		[Vector3(half + 0.15, rim_h * 0.5, 0.0), Vector3(rim_t, rim_h, w + 0.4)],
		[Vector3(-half - 0.15, rim_h * 0.5, 0.0), Vector3(rim_t, rim_h, w + 0.4)],
	]:
		var rm := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = side[1] as Vector3
		rm.mesh = rb
		rm.material_override = _ghost_arrow_mat
		rm.position = side[0] as Vector3
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghost_root.add_child(rm)

	# Indicador frontal da porta (+Z local)
	var door_mi := MeshInstance3D.new()
	var door_box := BoxMesh.new()
	door_box.size = Vector3(1.5, 2.4, 0.22)
	door_mi.mesh = door_box
	door_mi.material_override = _ghost_arrow_mat
	door_mi.position = Vector3(0.0, 1.2, half + 0.12)
	door_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(door_mi)

	var arrow_mi := MeshInstance3D.new()
	var arrow_prism := PrismMesh.new()
	arrow_prism.size = Vector3(1.5, 1.5, 0.25)
	arrow_mi.mesh = arrow_prism
	arrow_mi.material_override = _ghost_arrow_mat
	arrow_mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	arrow_mi.position = Vector3(0.0, 0.28, half + 1.55)
	arrow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(arrow_mi)

	var lbl := Label3D.new()
	lbl.text = "PORTA DA FRENTE"
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.94, 0.58)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 3.0, half + 0.7)
	_ghost_root.add_child(lbl)

	# Contorno da Bancada de Obra ao lado direito frontal
	var bench_mi := MeshInstance3D.new()
	var bench_box := BoxMesh.new()
	bench_box.size = Vector3(1.8, 0.95, 1.0)
	bench_mi.mesh = bench_box
	bench_mi.material_override = _ghost_mat
	bench_mi.position = Vector3(half + 2.1, 0.48, half + 0.55)
	bench_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_root.add_child(bench_mi)

func _update_placement() -> void:
	if _ghost_root == null or player == null or world_map == null:
		return
	var mdef: Dictionary = HOUSE_MODELS.get(_placing_model, HOUSE_MODELS["cabana"])
	var half := float(mdef["half"])
	var fwd := Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var cf := -cam.global_transform.basis.z
		cf.y = 0.0
		if cf.length_squared() > 0.001:
			fwd = cf.normalized()
	var p := player.global_position
	var pos2 := Vector2(p.x + fwd.x * PLACE_DISTANCE, p.z + fwd.z * PLACE_DISTANCE)
	var check := _validate_placement(pos2, _ghost_rot, half)
	_ghost_pos2 = pos2
	_ghost_valid = bool(check["ok"])
	_ghost_reason = String(check["reason"])
	_ghost_g_max = float(check["g_max"])

	_ghost_root.global_position = Vector3(pos2.x, _ghost_g_max + 0.06, pos2.y)
	_ghost_root.rotation = Vector3(0.0, _ghost_rot, 0.0)

	if _ghost_valid:
		_ghost_mat.albedo_color = Color(0.22, 0.96, 0.48, 0.30)
		_ghost_arrow_mat.albedo_color = Color(0.98, 0.92, 0.36, 0.88)
		if _place_status != null:
			_place_status.text = "✓ Terreno válido! Pressione [Enter], [E] ou Botão Direito para demarcar o lote."
			_place_status.add_theme_color_override("font_color", Color(0.45, 1.0, 0.62))
	else:
		_ghost_mat.albedo_color = Color(0.98, 0.24, 0.22, 0.36)
		_ghost_arrow_mat.albedo_color = Color(1.0, 0.42, 0.36, 0.88)
		if _place_status != null:
			_place_status.text = "✖ Bloqueado: %s" % _ghost_reason
			_place_status.add_theme_color_override("font_color", Color(1.0, 0.48, 0.44))

func _validate_placement(pos2: Vector2, rot_y: float, half: float) -> Dictionary:
	var h_center := world_map.get_height(pos2.x, pos2.y)
	var g_min := h_center
	var g_max := h_center
	var basis := Basis(Vector3.UP, rot_y)

	# Verifica centro, 4 cantos e 4 meios de aresta (incluindo área da bancada)
	var sample_offsets := [
		Vector2(0.0, 0.0),
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half),
		Vector2(0.0, half + 1.6), Vector2(half + 2.1, half + 0.6),
		Vector2(-half, 0.0), Vector2(half, 0.0), Vector2(0.0, -half),
	]
	for off_any in sample_offsets:
		var off: Vector2 = off_any
		var wp := basis * Vector3(off.x, 0.0, off.y)
		var sx := pos2.x + wp.x
		var sz := pos2.y + wp.z
		if world_map.get_water_level(sx, sz) != -INF:
			return {"ok": false, "reason": "Terreno sobre água ou margem alagada", "g_min": g_min, "g_max": g_max}
		if world_map.get_magma_level(sx, sz) != -INF:
			return {"ok": false, "reason": "Terreno sobre lava / rio de magma", "g_min": g_min, "g_max": g_max}
		if world_map.is_in_toxic_bog(sx, sz):
			return {"ok": false, "reason": "Pântano tóxico instável", "g_min": g_min, "g_max": g_max}
		var sh := world_map.get_height(sx, sz)
		if sh < 2.2:
			return {"ok": false, "reason": "Muito próximo ao nível do mar", "g_min": g_min, "g_max": g_max}
		g_min = minf(g_min, sh)
		g_max = maxf(g_max, sh)

	var slope := g_max - g_min
	if slope > MAX_SLOPE_DELTA:
		return {"ok": false, "reason": "Terreno muito íngreme (desnível %.1f m)" % slope, "g_min": g_min, "g_max": g_max}

	if world_map.is_on_road(pos2.x, pos2.y, half + 4.5):
		return {"ok": false, "reason": "Muito próximo de uma estrada real", "g_min": g_min, "g_max": g_max}

	if world_map.flat_zone_factor(pos2.x, pos2.y) >= 0.05:
		return {"ok": false, "reason": "Área reservada de assentamento ou monumento", "g_min": g_min, "g_max": g_max}

	for s_any in SETTLEMENTS.settlements():
		var s: Dictionary = s_any
		var sp: Vector2 = s["pos"] as Vector2
		var sr := float(s["raio"]) + half + 16.0
		if pos2.distance_to(sp) < sr:
			return {"ok": false, "reason": "Muito perto de %s" % String(s["nome"]), "g_min": g_min, "g_max": g_max}

	for b_any in world_map.continental_bridges():
		var br: Dictionary = b_any
		var bp: Vector2 = br["pos"] as Vector2
		if pos2.distance_to(bp) < 28.0:
			return {"ok": false, "reason": "Muito perto de uma ponte continental", "g_min": g_min, "g_max": g_max}

	for d_any in WORLD_INTERIORS.dungeons():
		var dg: Dictionary = d_any
		var dp: Vector2 = dg["pos"] as Vector2
		if pos2.distance_to(dp) < 24.0:
			return {"ok": false, "reason": "Muito perto da entrada de %s" % String(dg["nome"]), "g_min": g_min, "g_max": g_max}

	return {"ok": true, "reason": "", "g_min": g_min, "g_max": g_max}

func _confirm_placement() -> void:
	if not _placing or profile == null:
		return
	if not _ghost_valid:
		status_message.emit("Não é possível construir aqui: %s" % _ghost_reason)
		return
	profile.house_data = {
		"placed": true,
		"model": _placing_model,
		"x": _ghost_pos2.x,
		"z": _ghost_pos2.y,
		"rot": _ghost_rot,
		"stage": 0,
		"deposited": {},
		"total_spent": {},
	}
	_cancel_placement(false)
	_recompute_world_anchors()
	_load_world_house()
	profile_changed.emit()
	_emit_house_state()
	SpellVFX.sparkle_burst(self, Vector3(_ghost_pos2.x, _ghost_g_max + 1.2, _ghost_pos2.y), Color(1.0, 0.88, 0.38), 24, "star")
	var mdef: Dictionary = HOUSE_MODELS.get(_placing_model, HOUSE_MODELS["cabana"])
	status_message.emit("📐 Lote da %s demarcado! Interaja com a Bancada de Obra [E] para depositar recursos!" % String(mdef["nome"]))

# --- Construção 3D Progressiva no Mundo (Etapas 0..4) ------------------------

func _recompute_world_anchors() -> void:
	if not has_house() or world_map == null:
		return
	var mid := String(profile.house_data.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var half := float(mdef["half"])
	var x := float(profile.house_data.get("x", 0.0))
	var z := float(profile.house_data.get("z", 0.0))
	var rot_y := float(profile.house_data.get("rot", 0.0))
	var basis := Basis(Vector3.UP, rot_y)

	var door_off := basis * Vector3(0.0, 0.0, half + 1.35)
	var dx := x + door_off.x
	var dz := z + door_off.z
	_door_world_pos = Vector3(dx, world_map.get_height(dx, dz) + 0.8, dz)

	var bench_off := basis * Vector3(half + 2.1, 0.0, half + 0.55)
	var bx := x + bench_off.x
	var bz := z + bench_off.z
	_bench_world_pos = Vector3(bx, world_map.get_height(bx, bz) + 0.5, bz)

	_annex_world_pos.clear()
	for aid in ANNEX_ORDER:
		var adef: Dictionary = ANNEX_DEFS[aid]
		var base_off: Vector3 = adef["offset"] as Vector3
		var sx_sign := -1.0 if base_off.x < 0.0 else 1.0
		var local_v := Vector3(sx_sign * (half + absf(base_off.x)), 0.0, base_off.z)
		var woff := basis * local_v
		var ax := x + woff.x
		var az := z + woff.z
		_annex_world_pos[aid] = Vector3(ax, world_map.get_height(ax, az) + 0.6, az)

func _unload_world_house() -> void:
	_world_house_loaded = false
	_farm_animals.clear()
	if _world_house_root != null and is_instance_valid(_world_house_root):
		_world_house_root.queue_free()
		_world_house_root = null

func _load_world_house() -> void:
	_unload_world_house()
	if not has_house() or world_map == null:
		return
	_world_house_loaded = true
	_recompute_world_anchors()

	var hd: Dictionary = profile.house_data
	var mid := String(hd.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var stage := clampi(int(hd.get("stage", 0)), 0, 4)
	var x := float(hd.get("x", 0.0))
	var z := float(hd.get("z", 0.0))
	var rot_y := float(hd.get("rot", 0.0))
	var half := float(mdef["half"])
	var sc := float(mdef["scale"])
	var floors := int(mdef["floors"])
	var basis := Basis(Vector3.UP, rot_y)

	var g_min := world_map.get_height(x, z)
	var g_max := g_min
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cp := basis * Vector3(sx * half, 0.0, sz * half)
			var gy := world_map.get_height(x + cp.x, z + cp.z)
			g_min = minf(g_min, gy)
			g_max = maxf(g_max, gy)
	var house_y := g_max + 0.04
	var skirt_h := maxf((house_y - g_min) + 1.25, 1.4)

	_world_house_root = Node3D.new()
	_world_house_root.name = "PlayerHouseWorld"
	_world_house_root.position = Vector3(x, house_y, z)
	add_child(_world_house_root)

	var mat_wood := _make_mat(Color("#6b4a2b"), 0.88)
	var mat_wood_light := _make_mat(Color("#9e7446"), 0.86)
	var mat_stone := _make_mat(Color("#6c6f75"), 0.92)
	var mat_rope := _make_mat(Color("#c4a872"), 0.90)
	var mat_iron := _make_mat(Color("#2a2d34"), 0.50, 0.55)

	# 1) Sempre cria a Bancada de Obra no pátio frontal-direito
	_build_workbench_prop(_world_house_root, basis, half, x, house_y, z, stage, mat_wood, mat_wood_light, mat_iron)

	# 2) Visual específico por etapa (0..4)
	match stage:
		0:
			_build_stage0_plot(_world_house_root, basis, half, x, house_y, z, mat_wood, mat_rope, mdef)
		1:
			_build_stage1_foundation(_world_house_root, basis, rot_y, half, sc, skirt_h, mdef, mat_stone, mat_wood)
		2:
			_build_stage1_foundation(_world_house_root, basis, rot_y, half, sc, skirt_h, mdef, mat_stone, mat_wood)
			_build_stage2_frame_and_scaffold(_world_house_root, basis, half, sc, floors, mat_wood, mat_wood_light, mat_rope)
		3:
			_build_stage_housefactory(_world_house_root, basis, rot_y, half, sc, skirt_h, mdef, false, mat_stone, mat_wood, mat_wood_light)
		4:
			_build_stage_housefactory(_world_house_root, basis, rot_y, half, sc, skirt_h, mdef, true, mat_stone, mat_wood, mat_wood_light)
			_build_annexes_3d(_world_house_root, basis, rot_y, half, x, house_y, z, mat_stone, mat_wood, mat_wood_light, mat_iron)

func _build_workbench_prop(root: Node3D, basis: Basis, half: float, wx: float, wy: float, wz: float,
		stage: int, mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D, mat_iron: StandardMaterial3D) -> void:
	var local_off := basis * Vector3(half + 2.1, 0.0, half + 0.55)
	var gy := world_map.get_height(wx + local_off.x, wz + local_off.z) - wy
	var wb := Node3D.new()
	wb.name = "BancadaDeObra"
	wb.position = Vector3(local_off.x, gy, local_off.z)
	wb.rotation.y = basis.get_euler().y - 0.35
	root.add_child(wb)

	# Tampo + 4 pernas + prateleira
	_add_box(wb, Vector3(0.0, 0.86, 0.0), Vector3(1.75, 0.12, 0.92), mat_wood_light, true)
	for lx in [-0.72, 0.72]:
		for lz in [-0.34, 0.34]:
			_add_box(wb, Vector3(lx, 0.42, lz), Vector3(0.11, 0.84, 0.11), mat_wood, false)
	_add_box(wb, Vector3(0.0, 0.25, 0.0), Vector3(1.48, 0.06, 0.68), mat_wood, false)

	# Planta azul/dourada estendida sobre a mesa
	var bp_mat := StandardMaterial3D.new()
	bp_mat.albedo_color = Color("#1e4e8c")
	bp_mat.roughness = 0.75
	_add_box(wb, Vector3(-0.22, 0.93, 0.02), Vector3(0.76, 0.02, 0.54), bp_mat, false)

	# Martelo de carpinteiro sobre a mesa
	_add_box(wb, Vector3(0.46, 0.95, 0.08), Vector3(0.34, 0.05, 0.05), mat_wood, false)
	_add_box(wb, Vector3(0.60, 0.96, 0.08), Vector3(0.09, 0.10, 0.18), mat_iron, false)

	# Pilha de tábuas ao lado durante a obra
	if stage < 4:
		for i in 4:
			_add_box(wb, Vector3(0.0, 0.34 + float(i) * 0.08, -0.05), Vector3(1.25, 0.06, 0.16), mat_wood_light, false)

	var lbl := Label3D.new()
	lbl.text = "⚙ Bancada da Casa [E]" if stage >= 4 else ("🔨 Bancada de Obra [E]\nEtapa %d/4" % stage)
	lbl.pixel_size = 0.0085
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.66, 0.96, 0.78) if stage >= 4 else Color(1.0, 0.88, 0.44)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 1.85, 0.0)
	wb.add_child(lbl)

func _build_stage0_plot(root: Node3D, basis: Basis, half: float, wx: float, wy: float, wz: float,
		mat_wood: StandardMaterial3D, mat_rope: StandardMaterial3D, mdef: Dictionary) -> void:
	# 4 estacas de canto fincadas no terreno real + cordas demarcadoras
	var corners: Array[Vector3] = []
	for c2 in [Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]:
		var v: Vector2 = c2
		var off := basis * Vector3(v.x, 0.0, v.y)
		var gy := world_map.get_height(wx + off.x, wz + off.z) - wy
		corners.append(Vector3(off.x, gy + 0.65, off.z))
		_add_cyl(root, Vector3(off.x, gy + 0.35, off.z), 0.08, 1.25, mat_wood, false)

	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		_add_beam(root, a, b, 0.045, mat_rope)

	# Contorno translúcido no solo mostrando a futura casa
	var sil_mat := StandardMaterial3D.new()
	sil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sil_mat.albedo_color = Color(1.0, 0.86, 0.38, 0.12)
	var sil := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(half * 2.0, 0.12, half * 2.0)
	sil.mesh = sb
	sil.material_override = sil_mat
	sil.transform = Transform3D(basis, Vector3(0.0, 0.08, 0.0))
	sil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sil)

	# Placa de obra na frente
	var sign_off := basis * Vector3(-half * 0.55, 0.0, half + 0.75)
	var sgy := world_map.get_height(wx + sign_off.x, wz + sign_off.z) - wy
	_add_cyl(root, Vector3(sign_off.x, sgy + 0.65, sign_off.z), 0.06, 1.35, mat_wood, false)
	var lbl := Label3D.new()
	lbl.text = "📐 Obra: %s\nUse a Bancada [E] para erguer a Fundação" % String(mdef["nome"])
	lbl.pixel_size = 0.009
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.92, 0.58)
	lbl.outline_size = 6
	lbl.position = Vector3(sign_off.x, sgy + 1.65, sign_off.z)
	root.add_child(lbl)

func _build_stage1_foundation(root: Node3D, basis: Basis, rot_y: float, half: float, sc: float,
		skirt_h: float, mdef: Dictionary, mat_stone: StandardMaterial3D, mat_wood: StandardMaterial3D) -> void:
	# Plinto sólido de pedra selando todo o terreno inclinado (nunca flutua!)
	var w := half * 2.0
	var plinth := Node3D.new()
	plinth.transform = Transform3D(basis, Vector3.ZERO)
	root.add_child(plinth)

	_add_box(plinth, Vector3(0.0, -skirt_h * 0.5 + 0.02, 0.0), Vector3(w + 0.16, skirt_h, w + 0.16), mat_stone, true)
	# Moldura de cantaria superior
	_add_box(plinth, Vector3(0.0, 0.07, 0.0), Vector3(w + 0.28, 0.14, w + 0.28), mat_stone, false)

	# Peças reais de piso do HouseFactory
	var placements: Array = []
	var style: Dictionary = HOUSE_FACTORY.STYLES.get(String(mdef["style"]), HOUSE_FACTORY.STYLES["medieval"])
	var floor_piece := String(style["floor"])
	var step := 2.0 * sc
	for ix in 3:
		for iz in 3:
			var fx := -half + step * (float(ix) + 0.5)
			var fz := -half + step * (float(iz) + 0.5)
			HOUSE_FACTORY.place_scaled(placements, floor_piece, basis * Vector3(fx, 0.12, fz), rot_y, sc)
	_batch_house_pieces(root, placements, false)

	# Degraus frontais de pedra ligando o piso ao solo
	_build_front_stairs(plinth, half, mat_stone, mat_wood)

func _build_front_stairs(plinth: Node3D, half: float, mat_stone: StandardMaterial3D, mat_wood: StandardMaterial3D) -> void:
	for i in 4:
		var sy := 0.02 - float(i) * 0.24
		var sz := half + 0.34 + float(i) * 0.42
		_add_box(plinth, Vector3(0.0, sy, sz), Vector3(2.2, 0.24, 0.44), mat_stone, true)
	# Pequenos corrimãos laterais nos degraus
	for sx in [-1.12, 1.12]:
		_add_box(plinth, Vector3(sx, 0.45, half + 0.38), Vector3(0.12, 0.92, 0.12), mat_wood, false)
		_add_box(plinth, Vector3(sx, -0.25, half + 1.52), Vector3(0.12, 0.92, 0.12), mat_wood, false)

func _build_stage2_frame_and_scaffold(root: Node3D, basis: Basis, half: float, sc: float, floors: int,
		mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D, mat_rope: StandardMaterial3D) -> void:
	var frame := Node3D.new()
	frame.transform = Transform3D(basis, Vector3.ZERO)
	root.add_child(frame)

	var wall_h := 3.0 * float(floors) * sc
	var w := half * 2.0

	# Pilares verticais de madeira nos 4 cantos + pontos médios das laterais
	var posts := [
		Vector2(-half + 0.14, -half + 0.14),
		Vector2(half - 0.14, -half + 0.14),
		Vector2(half - 0.14, half - 0.14),
		Vector2(-half + 0.14, half - 0.14),
		Vector2(0.0, -half + 0.14),
		Vector2(-half + 0.14, 0.0),
		Vector2(half - 0.14, 0.0),
		Vector2(-1.05 * sc, half - 0.14),
		Vector2(1.05 * sc, half - 0.14),
	]
	for p_any in posts:
		var p2: Vector2 = p_any
		_add_box(frame, Vector3(p2.x, wall_h * 0.5 + 0.12, p2.y), Vector3(0.24, wall_h, 0.24), mat_wood, true)

	# Vigas horizontais por pavimento + verga da porta
	for f in floors:
		var vy := float(f + 1) * 3.0 * sc + 0.12
		_add_box(frame, Vector3(0.0, vy, half - 0.14), Vector3(w, 0.24, 0.24), mat_wood, false)
		_add_box(frame, Vector3(0.0, vy, -half + 0.14), Vector3(w, 0.24, 0.24), mat_wood, false)
		_add_box(frame, Vector3(half - 0.14, vy, 0.0), Vector3(0.24, 0.24, w), mat_wood, false)
		_add_box(frame, Vector3(-half + 0.14, vy, 0.0), Vector3(0.24, 0.24, w), mat_wood, false)
		if f == 0:
			# Verga do vão da porta
			_add_box(frame, Vector3(0.0, 2.35 * sc, half - 0.14), Vector3(2.2 * sc, 0.22, 0.24), mat_wood_light, false)
		if floors >= 2 and f == 0:
			# Vigamento de apoio do 2º pavimento
			for bx in [-half * 0.5, 0.0, half * 0.5]:
				_add_box(frame, Vector3(bx, vy - 0.08, 0.0), Vector3(0.18, 0.20, w - 0.3), mat_wood_light, false)

	# Contraventamentos diagonais de carpintaria
	_add_beam(frame, Vector3(-half + 0.16, 0.2, -half + 0.16), Vector3(-half + 1.5, 2.6, -half + 0.16), 0.11, mat_wood_light)
	_add_beam(frame, Vector3(half - 0.16, 0.2, -half + 0.16), Vector3(half - 1.5, 2.6, -half + 0.16), 0.11, mat_wood_light)

	# Andaimes de obra externos no lado esquerdo (-X) + escada apoiada
	_add_scaffolding(frame, -half - 0.95, 0.0, wall_h * 0.72, w * 0.86, mat_wood_light, mat_rope)

func _add_scaffolding(parent: Node3D, sx: float, sz: float, h: float, length: float,
		mat_wood_light: StandardMaterial3D, mat_rope: StandardMaterial3D) -> void:
	var half_l := length * 0.5
	for pz in [-half_l, 0.0, half_l]:
		_add_cyl(parent, Vector3(sx - 0.35, h * 0.5, sz + pz), 0.06, h + 0.8, mat_wood_light, false)
		_add_cyl(parent, Vector3(sx + 0.35, h * 0.5, sz + pz), 0.06, h + 0.8, mat_wood_light, false)
		_add_box(parent, Vector3(sx, h * 0.52, sz + pz), Vector3(0.85, 0.08, 0.08), mat_rope, false)
		_add_box(parent, Vector3(sx, h, sz + pz), Vector3(0.85, 0.08, 0.08), mat_rope, false)
	# Pranchas de caminhada nos dois níveis do andaime
	_add_box(parent, Vector3(sx, h * 0.55, sz), Vector3(0.72, 0.07, length + 0.3), mat_wood_light, false)
	_add_box(parent, Vector3(sx, h + 0.05, sz), Vector3(0.72, 0.07, length + 0.3), mat_wood_light, false)
	# Escada inclinada apoiada no andaime
	var lad := Node3D.new()
	lad.position = Vector3(sx - 0.65, 0.0, sz + half_l * 0.55)
	lad.rotation.z = -0.26
	parent.add_child(lad)
	_add_box(lad, Vector3(0.0, h * 0.55, -0.22), Vector3(0.07, h * 1.12, 0.07), mat_wood_light, false)
	_add_box(lad, Vector3(0.0, h * 0.55, 0.22), Vector3(0.07, h * 1.12, 0.07), mat_wood_light, false)
	var rungs := maxi(int(h / 0.42), 4)
	for r in rungs:
		_add_box(lad, Vector3(0.0, 0.35 + float(r) * 0.42, 0.0), Vector3(0.05, 0.05, 0.46), mat_wood_light, false)

func _build_stage_housefactory(root: Node3D, basis: Basis, rot_y: float, half: float, sc: float,
		skirt_h: float, mdef: Dictionary, include_roof: bool,
		mat_stone: StandardMaterial3D, mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D) -> void:
	# Plinto sólido de pedra garantindo 0 brechas mesmo em terreno inclinado
	var w := half * 2.0
	var plinth := Node3D.new()
	plinth.transform = Transform3D(basis, Vector3.ZERO)
	root.add_child(plinth)
	_add_box(plinth, Vector3(0.0, -skirt_h * 0.5 + 0.02, 0.0), Vector3(w + 0.12, skirt_h, w + 0.12), mat_stone, true)
	_build_front_stairs(plinth, half, mat_stone, mat_wood)

	# Gera a casa completa pelo HouseFactory em coordenadas locais (base = Vector3.ZERO)
	var raw_placements: Array = []
	var colliders: Array = []
	HOUSE_FACTORY.build_house(raw_placements, Vector3.ZERO, rot_y, String(mdef["style"]), int(mdef["variant"]), colliders)

	# Filtra peças de telhado se ainda estiver na Etapa 3 (sem telhado) e aplica escala do modelo
	var final_placements: Array = []
	var scale_xf := Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), Vector3.ZERO)
	for p_any in raw_placements:
		var p: Dictionary = p_any
		var path := String(p["path"])
		var fname := path.get_file()
		if not include_roof and fname.begins_with("Roof_"):
			continue
		var xf: Transform3D = p["xf"]
		if absf(sc - 1.0) > 0.001:
			xf = scale_xf * xf
		final_placements.append({"path": path, "xf": xf})

	_batch_house_pieces(root, final_placements, include_roof)

	# Colisões das paredes (com vão real na porta frontal)
	for c_any in colliders:
		var c: Dictionary = c_any
		var cpos: Vector3 = (c["pos"] as Vector3) * sc
		var csize: Vector3 = (c["size"] as Vector3) * sc
		var crot := float(c.get("rot", 0.0))
		_add_static_box_collider(root, cpos, csize, crot)

	if not include_roof:
		# Etapa 3: caibros expostos no topo + andaime leve aguardando o telhado
		var wall_h := 3.0 * float(mdef["floors"]) * sc
		var rafter_holder := Node3D.new()
		rafter_holder.transform = Transform3D(basis, Vector3.ZERO)
		root.add_child(rafter_holder)
		for rx in [-half * 0.72, -half * 0.24, half * 0.24, half * 0.72]:
			_add_beam(rafter_holder, Vector3(rx, wall_h, -half), Vector3(rx, wall_h + 1.85 * sc, 0.0), 0.13, mat_wood_light)
			_add_beam(rafter_holder, Vector3(rx, wall_h, half), Vector3(rx, wall_h + 1.85 * sc, 0.0), 0.13, mat_wood_light)
		_add_box(rafter_holder, Vector3(0.0, wall_h + 1.85 * sc, 0.0), Vector3(w, 0.18, 0.18), mat_wood, false)
		var mat_rope := _make_mat(Color("#c4a872"), 0.90)
		_add_scaffolding(rafter_holder, -half - 0.95, 0.0, wall_h * 0.85, w * 0.76, mat_wood_light, mat_rope)
		return

	# Etapa 4: Casa 100% Concluída — Chaminé com fumaça, Lanterna Noturna, Porta Acolhedora e Placa!
	var finish := Node3D.new()
	finish.transform = Transform3D(basis, Vector3.ZERO)
	root.add_child(finish)

	var top_y := 3.0 * float(mdef["floors"]) * sc
	# Chaminé + fumaça animada subindo ao céu
	var chim_pos := Vector3(half * 0.42, top_y + 0.65 * sc, -half * 0.35)
	if AssetLoader.exists(CHIMNEY_GLTF):
		var cparts := _piece_parts(CHIMNEY_GLTF)
		var c_placements: Array = []
		if not cparts.is_empty():
			c_placements.append({
				"path": CHIMNEY_GLTF,
				"xf": Transform3D(basis.scaled_local(Vector3(sc * 1.15, sc * 1.15, sc * 1.15)), basis * chim_pos),
			})
			_batch_house_pieces(root, c_placements, false)
	else:
		_add_box(finish, chim_pos + Vector3(0.0, 1.1, 0.0), Vector3(0.75, 2.2, 0.75), mat_stone, false)
	_spawn_chimney_smoke(finish, chim_pos + Vector3(0.0, 2.2 * sc, 0.0))

	# Lanterna de ferro forjado ao lado da porta (acende automaticamente à noite!)
	var mat_iron := _make_mat(Color("#252830"), 0.45, 0.6)
	var lx := 1.25 * sc
	var ly := 2.45 * sc
	var lz := half + 0.28
	_add_box(finish, Vector3(lx, ly, lz - 0.14), Vector3(0.07, 0.07, 0.36), mat_iron, false)
	_add_box(finish, Vector3(lx, ly - 0.16, lz + 0.02), Vector3(0.20, 0.28, 0.20), mat_iron, false)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(1.0, 0.86, 0.50)
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.78, 0.36)
	glass_mat.emission_energy_multiplier = 2.6
	_add_box(finish, Vector3(lx, ly - 0.16, lz + 0.02), Vector3(0.14, 0.20, 0.14), glass_mat, false)

	var porch_lt := OmniLight3D.new()
	porch_lt.light_color = Color(1.0, 0.80, 0.42)
	porch_lt.light_energy = 2.4
	porch_lt.omni_range = 13.0
	porch_lt.shadow_enabled = false
	porch_lt.position = Vector3(lx, ly - 0.22, lz + 0.24)
	porch_lt.set_meta("base_energy", 2.4)
	porch_lt.add_to_group("night_light")
	finish.add_child(porch_lt)

	# Portal suave dourado no vão da porta indicando entrada
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.albedo_color = Color(1.0, 0.86, 0.48, 0.24)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.82, 0.42)
	glow_mat.emission_energy_multiplier = 1.6
	_add_box(finish, Vector3(0.0, 1.2 * sc, half - 0.02), Vector3(1.15 * sc, 2.25 * sc, 0.08), glow_mat, false)

	# Placa de boas-vindas acima da porta
	var owner_name := profile.player_name if profile != null and profile.player_name != "" else "Aventureiro"
	var lbl := Label3D.new()
	lbl.text = "🏡 Casa de %s\n[E] Entrar" % owner_name
	lbl.pixel_size = 0.009
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.94, 0.68)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 3.05 * sc, half + 0.35)
	finish.add_child(lbl)

func _spawn_chimney_smoke(parent: Node3D, pos: Vector3) -> void:
	if _smoke_tex == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for iy in 32:
			for ix in 32:
				var dx := (float(ix) - 15.5) / 15.5
				var dy := (float(iy) - 15.5) / 15.5
				var d := sqrt(dx * dx + dy * dy)
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(ix, iy, Color(0.88, 0.90, 0.94, a * a * 0.55))
		_smoke_tex = ImageTexture.create_from_image(img)

	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.22, 1.0, 0.10)
	pmat.spread = 16.0
	pmat.initial_velocity_min = 0.85
	pmat.initial_velocity_max = 1.45
	pmat.gravity = Vector3(0.25, 0.15, 0.08)
	pmat.scale_min = 0.55
	pmat.scale_max = 1.75
	pmat.color = Color(0.86, 0.88, 0.92, 0.42)

	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.vertex_color_use_as_albedo = true
	qmat.albedo_texture = _smoke_tex
	qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var qmesh := QuadMesh.new()
	qmesh.size = Vector2(0.85, 0.85)
	qmesh.material = qmat

	var gp := GPUParticles3D.new()
	gp.amount = 14
	gp.lifetime = 4.2
	gp.process_material = pmat
	gp.draw_pass_1 = qmesh
	gp.position = pos
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(gp)

# --- Batching de Peças glTF do HouseFactory ----------------------------------

func _piece_parts(path: String) -> Array:
	if _piece_cache.has(path):
		return _piece_cache[path] as Array
	var parts: Array = []
	if AssetLoader.exists(path):
		var scene: PackedScene = AssetLoader.load_scene(path)
		if scene != null:
			var inst := scene.instantiate()
			_collect_meshes(inst, Transform3D.IDENTITY, parts)
			inst.free()
	_piece_cache[path] = parts
	return parts

func _collect_meshes(node: Node, xf: Transform3D, out: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append({"id": out.size(), "mesh": mi.mesh, "xf": cur})
	for child in node.get_children():
		_collect_meshes(child, cur, out)

func _batch_house_pieces(root: Node3D, placements: Array, night_windows: bool) -> void:
	var groups: Dictionary = {}
	for p_any in placements:
		var p: Dictionary = p_any
		var path := String(p["path"])
		var xf: Transform3D = p["xf"]
		var parts := _piece_parts(path)
		for part_any in parts:
			var part: Dictionary = part_any
			var key := path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			(groups[key]["xfs"] as Array).append(xf * (part["xf"] as Transform3D))

	for key_any in groups:
		var key := String(key_any)
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"] as Mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = 360.0
		var base_file := key.get_file()
		if night_windows and base_file.begins_with("Window_") and not base_file.begins_with("WindowShutters") and (mm.mesh is ArrayMesh):
			var wmesh := (mm.mesh as ArrayMesh).duplicate() as ArrayMesh
			var night_mats: Array = []
			for si in wmesh.get_surface_count():
				var sm := wmesh.surface_get_material(si)
				if sm is StandardMaterial3D:
					var dup_m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup_m.emission_enabled = true
					dup_m.emission = Color(1.0, 0.84, 0.48)
					dup_m.emission_energy_multiplier = 0.0
					wmesh.surface_set_material(si, dup_m)
					night_mats.append(dup_m)
			if not night_mats.is_empty():
				mm.mesh = wmesh
				mmi.set_meta("night_mats", night_mats)
				mmi.add_to_group("night_window")
		root.add_child(mmi)

# --- Interior Entrável (Bolsa em POCKET_ORIGIN) ------------------------------

func _enter_house() -> void:
	if _transitioning or not is_completed() or player == null:
		return
	_transitioning = true
	if bool(player.get("mounted")) and player.has_method("toggle_mount"):
		player.call("toggle_mount")
	_return_pos = _door_world_pos + Vector3(0.0, 0.25, 0.0)
	if _prompt_panel != null:
		_prompt_panel.visible = false

	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.24)
	tw.tween_callback(func() -> void:
		_build_interior_scene()
		_inside = true
		player.set("in_interior", true)
		player.global_position = _exit_pos + Vector3(0.0, 0.55, -2.0)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.10)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.28)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		status_message.emit("🏡 Bem-vindo ao seu lar! Use [E] no Baú Pessoal, na Cama ou na Parede de Troféus.")
	)

func _exit_house() -> void:
	if _transitioning or not _inside or player == null:
		return
	_transitioning = true
	_close_modal()
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.22)
	tw.tween_callback(func() -> void:
		if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
			chunk_manager.ensure_chunk_loaded(_return_pos.x, _return_pos.z)
		force_exit_house()
		var gh := world_map.get_height(_return_pos.x, _return_pos.z) if world_map != null else _return_pos.y
		player.global_position = Vector3(_return_pos.x, maxf(_return_pos.y, gh + 0.7), _return_pos.z)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.08)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.26)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		status_message.emit("Você saiu de sua casa para o continente de Aethra.")
	)

func _build_interior_scene() -> void:
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
	_interior_root = Node3D.new()
	_interior_root.name = "PlayerHouseInterior"
	_interior_root.position = POCKET_ORIGIN
	add_child(_interior_root)

	var mid := String(profile.house_data.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var decor_id := String(profile.house_data.get("decor", "padrao"))
	var ddef: Dictionary = DECOR_THEMES.get(decor_id, DECOR_THEMES["padrao"])
	var use_custom_decor := decor_id != "padrao" and DECOR_THEMES.has(decor_id)
	var is_large := (mid == "mansao")
	var room_w := 14.0 if is_large else 11.6
	var room_d := 13.0 if is_large else 11.0
	var room_h := 5.2 if is_large else 4.6
	var hw := room_w * 0.5
	var hd := room_d * 0.5
	var acc: Color = (ddef["accent"] as Color) if use_custom_decor else (mdef["accent"] as Color)

	var floor_c: Color = (ddef["floor"] as Color) if use_custom_decor else (mdef["floor_col"] as Color)
	var wall_c: Color = (ddef["wall"] as Color) if use_custom_decor else (mdef["wall_col"] as Color)
	var rug_c: Color = (ddef["rug"] as Color) if use_custom_decor else (mdef["rug_col"] as Color)
	var mat_floor := _make_mat(floor_c, 0.84)
	var mat_wall := _make_mat(wall_c, 0.90)
	var mat_ceil := _make_mat(floor_c.darkened(0.18), 0.90)
	var mat_beam := _make_mat(Color("#3e2918"), 0.86)
	var mat_rug := _make_mat(rug_c, 0.94)
	var mat_stone := _make_mat(Color("#54575e"), 0.92)
	var mat_gold := _make_mat(Color("#d4a442"), 0.35, 0.72)

	if ResourceLoader.exists(BRICK_TEX):
		var tex := ResourceLoader.load(BRICK_TEX) as Texture2D
		if tex != null:
			mat_wall.albedo_texture = tex
			mat_wall.uv1_triplanar = true
			mat_wall.uv1_scale = Vector3(0.28, 0.28, 0.28)

	# Chão, teto e 4 paredes com colisão
	_add_box(_interior_root, Vector3(0.0, -0.25, 0.0), Vector3(room_w + 0.8, 0.5, room_d + 0.8), mat_floor, true)
	_add_box(_interior_root, Vector3(0.0, room_h + 0.25, 0.0), Vector3(room_w + 0.8, 0.5, room_d + 0.8), mat_ceil, true)
	_add_box(_interior_root, Vector3(0.0, room_h * 0.5, -hd), Vector3(room_w + 0.6, room_h, 0.5), mat_wall, true)
	_add_box(_interior_root, Vector3(0.0, room_h * 0.5, hd), Vector3(room_w + 0.6, room_h, 0.5), mat_wall, true)
	_add_box(_interior_root, Vector3(-hw, room_h * 0.5, 0.0), Vector3(0.5, room_h, room_d + 0.6), mat_wall, true)
	_add_box(_interior_root, Vector3(hw, room_h * 0.5, 0.0), Vector3(0.5, room_h, room_d + 0.6), mat_wall, true)

	# Vigas estruturais no teto e rodapés
	for bz in [-hd * 0.55, 0.0, hd * 0.55]:
		_add_box(_interior_root, Vector3(0.0, room_h - 0.18, bz), Vector3(room_w - 0.4, 0.30, 0.26), mat_beam, false)
	for px in [-hw + 0.28, hw - 0.28]:
		for pz in [-hd + 0.28, hd - 0.28]:
			_add_box(_interior_root, Vector3(px, room_h * 0.5, pz), Vector3(0.32, room_h, 0.32), mat_beam, false)

	# Tapete central aconchegante com borda dourada
	_add_box(_interior_root, Vector3(0.0, 0.025, 0.1), Vector3(room_w * 0.48 + 0.32, 0.03, room_d * 0.48 + 0.32), mat_gold, false)
	_add_box(_interior_root, Vector3(0.0, 0.035, 0.1), Vector3(room_w * 0.48, 0.03, room_d * 0.48), mat_rug, false)

	# Janelas luminosas decorativas na parede dos fundos e direita
	var win_mat := StandardMaterial3D.new()
	win_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win_mat.albedo_color = Color(0.95, 0.90, 0.72)
	win_mat.emission_enabled = true
	win_mat.emission = Color(0.92, 0.86, 0.64)
	win_mat.emission_energy_multiplier = 1.15
	for wx in [-hw * 0.42, hw * 0.42]:
		_add_box(_interior_root, Vector3(wx, 2.35, -hd + 0.27), Vector3(1.55, 1.45, 0.10), mat_beam, false)
		_add_box(_interior_root, Vector3(wx, 2.35, -hd + 0.30), Vector3(1.30, 1.20, 0.06), win_mat, false)

	# Lustre central cálido
	_add_cyl(_interior_root, Vector3(0.0, room_h - 0.55, 0.0), 0.04, 0.9, mat_beam, false)
	_add_cyl(_interior_root, Vector3(0.0, room_h - 0.95, 0.0), 0.65, 0.10, mat_gold, false)
	var main_lt := OmniLight3D.new()
	main_lt.light_color = Color(1.0, 0.88, 0.66)
	main_lt.light_energy = 2.6
	main_lt.omni_range = 18.0
	main_lt.shadow_enabled = false
	main_lt.position = Vector3(0.0, room_h - 1.15, 0.0)
	_interior_root.add_child(main_lt)

	# 1) Porta de Saída (+Z)
	_exit_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, hd - 0.65)
	_add_box(_interior_root, Vector3(0.0, 1.45, hd - 0.28), Vector3(1.9, 2.9, 0.18), mat_beam, false)
	var exit_lbl := Label3D.new()
	exit_lbl.text = "🚪 Porta de Saída [E]"
	exit_lbl.pixel_size = 0.0085
	exit_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	exit_lbl.modulate = Color(0.84, 0.94, 1.0)
	exit_lbl.outline_size = 6
	exit_lbl.position = Vector3(0.0, 3.15, hd - 0.55)
	_interior_root.add_child(exit_lbl)

	# 2) Lareira acesa no fundo central (-Z)
	_build_interior_hearth(_interior_root, Vector3(0.0, 0.0, -hd + 0.72), mat_stone, mat_beam)

	# 3) Baú Pessoal (canto direito frontal)
	var stash_local := Vector3(hw - 1.55, 0.0, 1.45)
	_stash_pos = POCKET_ORIGIN + stash_local
	_build_interior_stash(_interior_root, stash_local, mat_beam, mat_gold)

	# 4) Cama aconchegante (canto direito fundo)
	var bed_local := Vector3(hw - 1.95, 0.0, -hd + 2.35)
	_bed_pos = POCKET_ORIGIN + bed_local
	_build_interior_bed(_interior_root, bed_local, mat_beam, acc)

	# 5) Parede de Troféus dos Chefes (ao longo da parede esquerda -X)
	var trophy_center := Vector3(-hw + 0.95, 0.0, 0.0)
	_trophy_pos = POCKET_ORIGIN + trophy_center
	_build_interior_trophy_wall(_interior_root, -hw + 0.52, mat_beam, mat_gold, mat_stone)

	# 6) Suporte de Armas na Parede (parede direita frontal +X/+Z)
	var rack_local := Vector3(hw - 0.55, 0.0, hd - 2.35)
	_rack_pos = POCKET_ORIGIN + Vector3(hw - 1.25, 0.0, hd - 2.35)
	_build_interior_weapon_rack(_interior_root, rack_local, mat_beam, mat_gold)

	# 7) Mesa de Decoração no canto esquerdo-frente
	var tbl := Vector3(-hw + 2.5, 0.0, hd - 2.2)
	_decor_pos = POCKET_ORIGIN + tbl
	_add_box(_interior_root, tbl + Vector3(0.0, 0.78, 0.0), Vector3(1.6, 0.10, 1.0), mat_beam, true)
	for lx in [-0.65, 0.65]:
		for lz in [-0.38, 0.38]:
			_add_box(_interior_root, tbl + Vector3(lx, 0.38, lz), Vector3(0.10, 0.76, 0.10), mat_beam, false)
	var swatch_mat := _make_mat(acc, 0.55)
	_add_box(_interior_root, tbl + Vector3(-0.25, 0.85, 0.0), Vector3(0.55, 0.04, 0.42), swatch_mat, false)
	_add_box(_interior_root, tbl + Vector3(0.35, 0.86, 0.05), Vector3(0.32, 0.06, 0.24), mat_gold, false)
	var dec_lbl := Label3D.new()
	dec_lbl.text = "🎨 Mesa de Decoração [E]"
	dec_lbl.pixel_size = 0.0076
	dec_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	dec_lbl.modulate = acc.lightened(0.20)
	dec_lbl.outline_size = 6
	dec_lbl.position = tbl + Vector3(0.0, 1.55, 0.0)
	_interior_root.add_child(dec_lbl)

func _build_interior_hearth(root: Node3D, pos: Vector3, mat_stone: StandardMaterial3D, mat_beam: StandardMaterial3D) -> void:
	_add_box(root, pos + Vector3(0.0, 1.7, -0.1), Vector3(2.8, 3.4, 0.9), mat_stone, true)
	_add_box(root, pos + Vector3(0.0, 1.75, 0.42), Vector3(3.0, 0.22, 0.35), mat_beam, false)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.52, 0.14)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.46, 0.10)
	fire_mat.emission_energy_multiplier = 3.2
	_add_box(root, pos + Vector3(0.0, 0.42, 0.32), Vector3(1.25, 0.55, 0.34), fire_mat, false)
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.albedo_color = Color(1.0, 0.82, 0.26)
	_add_box(root, pos + Vector3(0.0, 0.76, 0.34), Vector3(0.62, 0.38, 0.22), ember, false)

	_hearth_light = OmniLight3D.new()
	_hearth_light.light_color = Color(1.0, 0.58, 0.20)
	_hearth_light.light_energy = 2.6
	_hearth_light.omni_range = 10.5
	_hearth_light.shadow_enabled = false
	_hearth_light.position = pos + Vector3(0.0, 0.95, 1.05)
	root.add_child(_hearth_light)

func _build_interior_stash(root: Node3D, pos: Vector3, mat_wood: StandardMaterial3D, mat_gold: StandardMaterial3D) -> void:
	var c := Node3D.new()
	c.position = pos
	c.rotation.y = -PI * 0.5
	root.add_child(c)
	_add_box(c, Vector3(0.0, 0.42, 0.0), Vector3(1.45, 0.78, 0.85), mat_wood, true)
	_add_box(c, Vector3(0.0, 0.86, 0.0), Vector3(1.50, 0.18, 0.88), mat_wood, false)
	for sx in [-0.52, 0.52]:
		_add_box(c, Vector3(sx, 0.52, 0.0), Vector3(0.11, 0.90, 0.91), mat_gold, false)
	_add_box(c, Vector3(0.0, 0.62, 0.45), Vector3(0.22, 0.26, 0.08), mat_gold, false)

	var lbl := Label3D.new()
	lbl.text = "📦 Baú Pessoal [E]"
	lbl.pixel_size = 0.0082
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.90, 0.48)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 1.55, 0.0)
	c.add_child(lbl)

func _build_interior_bed(root: Node3D, pos: Vector3, mat_wood: StandardMaterial3D, accent: Color) -> void:
	var b := Node3D.new()
	b.position = pos
	root.add_child(b)
	var mat_sheet := _make_mat(Color("#e8e2d4"), 0.92)
	var mat_blanket := _make_mat(accent.darkened(0.25), 0.90)
	# Estrado + cabeceira + peseira
	_add_box(b, Vector3(0.0, 0.28, 0.0), Vector3(1.75, 0.34, 2.55), mat_wood, true)
	_add_box(b, Vector3(0.0, 0.82, -1.22), Vector3(1.80, 1.10, 0.14), mat_wood, false)
	_add_box(b, Vector3(0.0, 0.52, 1.22), Vector3(1.80, 0.54, 0.14), mat_wood, false)
	# Colchão, travesseiro e cobertor
	_add_box(b, Vector3(0.0, 0.52, 0.0), Vector3(1.56, 0.24, 2.34), mat_sheet, false)
	_add_box(b, Vector3(0.0, 0.68, -0.82), Vector3(1.22, 0.16, 0.46), mat_sheet, false)
	_add_box(b, Vector3(0.0, 0.61, 0.36), Vector3(1.62, 0.18, 1.56), mat_blanket, false)

	var lbl := Label3D.new()
	lbl.text = "🛏 Cama [E]\nDescansar & Mudar Horário"
	lbl.pixel_size = 0.0080
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.76, 0.94, 1.0)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 1.65, 0.0)
	b.add_child(lbl)

func _build_interior_trophy_wall(root: Node3D, wall_x: float, mat_wood: StandardMaterial3D,
		mat_gold: StandardMaterial3D, mat_stone: StandardMaterial3D) -> void:
	# Prateleira longa ao longo da parede esquerda
	_add_box(root, Vector3(wall_x, 1.32, 0.0), Vector3(0.65, 0.14, 9.6), mat_wood, true)
	var header := Label3D.new()
	header.text = "🏆 PAREDE DE TROFÉUS DE AETHRA (%d/%d)" % [_unlocked_trophy_count(), TROPHY_DEFS.size()]
	header.pixel_size = 0.0082
	header.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	header.modulate = Color(1.0, 0.88, 0.42)
	header.outline_size = 6
	header.position = Vector3(wall_x + 0.25, 3.05, 0.0)
	root.add_child(header)

	var locked_mat := _make_mat(Color(0.16, 0.18, 0.22), 0.92)
	for i in TROPHY_DEFS.size():
		var td: Dictionary = TROPHY_DEFS[i]
		var tid := String(td["id"])
		var unlocked := _has_trophy(tid)
		var pz := -4.35 + float(i) * 1.24
		var base_pos := Vector3(wall_x + 0.02, 1.44, pz)

		# Pedestal individual
		_add_box(root, base_pos, Vector3(0.42, 0.14, 0.42), mat_gold if unlocked else mat_stone, false)

		var tmat := StandardMaterial3D.new()
		if unlocked:
			var col: Color = td["color"] as Color
			tmat.albedo_color = col
			tmat.roughness = 0.35
			tmat.metallic = 0.45
			tmat.emission_enabled = true
			tmat.emission = col
			tmat.emission_energy_multiplier = 1.45
		else:
			tmat = locked_mat

		var sp := base_pos + Vector3(0.0, 0.38, 0.0)
		var shape := String(td["shape"])
		match shape:
			"golem":
				_add_box(root, sp, Vector3(0.38, 0.42, 0.36), tmat, false)
				_add_box(root, sp + Vector3(0.0, 0.28, 0.0), Vector3(0.24, 0.14, 0.24), tmat, false)
			"hydra":
				for dz in [-0.12, 0.0, 0.12]:
					_add_cyl(root, sp + Vector3(0.0, 0.06, dz), 0.06, 0.48, tmat, false)
			"ent":
				_add_cyl(root, sp, 0.12, 0.50, tmat, false)
				_add_sphere(root, sp + Vector3(0.0, 0.30, 0.0), 0.20, tmat)
			"automaton":
				_add_cyl(root, sp, 0.20, 0.22, tmat, false)
				_add_box(root, sp + Vector3(0.0, 0.22, 0.0), Vector3(0.28, 0.24, 0.28), tmat, false)
			"eclipse":
				_add_sphere(root, sp + Vector3(0.0, 0.10, 0.0), 0.22, tmat)
				_add_cyl(root, sp + Vector3(0.0, 0.10, 0.0), 0.30, 0.05, mat_gold if unlocked else locked_mat, false)
			"dragon":
				# Grande Crânio Coroado do Dragão Ancestral de Aethra
				_add_box(root, sp + Vector3(0.0, 0.08, 0.0), Vector3(0.38, 0.34, 0.46), tmat, false)
				_add_box(root, sp + Vector3(0.16, 0.02, 0.0), Vector3(0.24, 0.18, 0.26), tmat, false)
				_add_beam(root, sp + Vector3(-0.08, 0.22, -0.14), sp + Vector3(-0.22, 0.56, -0.28), 0.075, mat_gold if unlocked else locked_mat)
				_add_beam(root, sp + Vector3(-0.08, 0.22, 0.14), sp + Vector3(-0.22, 0.56, 0.28), 0.075, mat_gold if unlocked else locked_mat)
			"serpent":
				# Presa & Crista do Leviatã Marinho
				_add_cyl(root, sp + Vector3(0.0, 0.06, 0.0), 0.12, 0.56, tmat, false)
				_add_box(root, sp + Vector3(0.0, 0.24, 0.0), Vector3(0.10, 0.34, 0.42), mat_gold if unlocked else locked_mat, false)
			_:
				# Wyvern de Magma
				_add_box(root, sp, Vector3(0.26, 0.36, 0.30), tmat, false)
				_add_beam(root, sp + Vector3(0.0, 0.12, -0.10), sp + Vector3(0.0, 0.44, -0.24), 0.07, tmat)
				_add_beam(root, sp + Vector3(0.0, 0.12, 0.10), sp + Vector3(0.0, 0.44, 0.24), 0.07, tmat)

		var pl := Label3D.new()
		pl.text = ("✦ " + String(td["nome"])) if unlocked else ("🔒 " + String(td["reino"]))
		pl.pixel_size = 0.0052
		pl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pl.modulate = (td["color"] as Color).lightened(0.22) if unlocked else Color(0.55, 0.58, 0.65)
		pl.outline_size = 5
		pl.position = base_pos + Vector3(0.18, 0.96, 0.0)
		root.add_child(pl)

func _has_trophy(boss_id: String) -> bool:
	return profile != null and profile.defeated_bosses.has(boss_id)

func _unlocked_trophy_count() -> int:
	var n := 0
	for td_any in TROPHY_DEFS:
		var td: Dictionary = td_any
		if _has_trophy(String(td["id"])):
			n += 1
	return n

# --- Interface (HUD, Banner de Posicionamento e Modais) ----------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	# Prompt inferior [E]
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -250
	_prompt_panel.offset_right = 250
	_prompt_panel.offset_top = -214
	_prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.96, 0.80, 0.36), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 14, Color(1.0, 0.95, 0.80))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Banner superior de posicionamento fantasma
	_place_banner = PanelContainer.new()
	_place_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_place_banner.offset_left = -330
	_place_banner.offset_right = 330
	_place_banner.offset_top = 18
	_place_banner.offset_bottom = 104
	_place_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_banner.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.03, 0.05, 0.09, 0.92), Color(0.95, 0.78, 0.38), 12, 2))
	_place_banner.visible = false
	_ui_layer.add_child(_place_banner)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 3)
	_place_banner.add_child(pvb)

	_place_title = AETHRA_THEME.label("📐 POSICIONANDO CASA", 15, Color(1.0, 0.88, 0.48))
	_place_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvb.add_child(_place_title)

	_place_status = AETHRA_THEME.label("", 13, Color(0.45, 1.0, 0.62))
	_place_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvb.add_child(_place_status)

	var phint := AETHRA_THEME.dim("[Z]/[X] ou Roda: Girar 15°  ·  [Enter]/[E]/Botão Dir.: Confirmar  ·  [ESC]: Cancelar", 11)
	phint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvb.add_child(phint)

	# Fade preto suave para entrada/saída e descanso
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

	# Modal principal reutilizável
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.04, 0.68)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(680, 0)
	_modal_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.95, 0.78, 0.36), 14, 2))
	center.add_child(_modal_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_modal_panel.add_child(margin)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 10)
	margin.add_child(_modal_body)

func _show_modal(kind: String, min_width: float = 680.0) -> void:
	if not _modal_root.visible:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_modal_kind = kind
	_demolish_armed = false
	_modal_panel.custom_minimum_size = Vector2(min_width, 0.0)
	_modal_root.visible = true
	if _prompt_panel != null:
		_prompt_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_modal() -> void:
	if _modal_root == null or not _modal_root.visible:
		return
	_modal_root.visible = false
	_modal_kind = ""
	_demolish_armed = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _clear_modal_body() -> void:
	if _modal_body == null:
		return
	for c in _modal_body.get_children():
		c.queue_free()

func _add_modal_header(title: String, subtitle: String, accent: Color) -> void:
	var hb := HBoxContainer.new()
	_modal_body.add_child(hb)

	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(tvb)

	tvb.add_child(AETHRA_THEME.label(title, 20, accent))
	if subtitle != "":
		tvb.add_child(AETHRA_THEME.dim(subtitle, 12))

	var close_btn := _make_btn("✕ Fechar", Color(0.92, 0.62, 0.58), _close_modal)
	close_btn.custom_minimum_size = Vector2(96, 34)
	hb.add_child(close_btn)
	_modal_body.add_child(AETHRA_THEME.divider())

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.52, 0.58))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.55 if not disabled else 0.22), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.add_theme_stylebox_override("disabled", AETHRA_THEME.button_box(Color(0.05, 0.06, 0.09, 0.72), Color(0.25, 0.28, 0.34, 0.3), 8))
	b.pressed.connect(cb)
	return b

# --- Modal 1: Catálogo de Plantas de Casa ([U] quando ainda não construiu) ---

func _open_catalog_modal() -> void:
	_show_modal("catalog", 720.0)
	_clear_modal_body()
	_add_modal_header(
		"🏡 CONSTRUÇÃO DE CASA — ESCOLHA O MODELO",
		"Escolha uma planta para posicionar no mundo e construa etapa por etapa com recursos coletados!",
		Color(1.0, 0.86, 0.42))

	# Resumo rápido dos recursos do jogador
	var res_txt := "Seus recursos atuais:  "
	var parts: Array[String] = []
	for mid in MAT_ORDER:
		var q := profile.material_count(mid) if profile != null else 0
		parts.append("%s: %d" % [String(MAT_LABELS[mid]), q])
	res_txt += "  ·  ".join(parts)
	_modal_body.add_child(AETHRA_THEME.label(res_txt, 12, Color(0.84, 0.92, 1.0)))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_modal_body.add_child(grid)

	for model_id in MODEL_ORDER:
		var mdef: Dictionary = HOUSE_MODELS[model_id]
		var acc: Color = mdef["accent"] as Color
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel",
			AETHRA_THEME.panel_box(Color(0.045, 0.062, 0.10, 0.94), Color(acc, 0.55), 10, 1))
		grid.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 6)
		card.add_child(cvb)

		cvb.add_child(AETHRA_THEME.label(String(mdef["nome"]), 16, acc))
		cvb.add_child(AETHRA_THEME.dim(String(mdef["subtitulo"]), 11))
		cvb.add_child(AETHRA_THEME.label("📦 Baú Pessoal: %d espaços  ·  4 Etapas" % int(mdef["stash_slots"]), 12, Color(0.92, 0.94, 0.98)))

		# Soma total de materiais das 4 etapas
		var totals := _model_total_costs(model_id)
		var cost_parts: Array[String] = []
		for mat_k in MAT_ORDER:
			if totals.has(mat_k):
				cost_parts.append("%d %s" % [int(totals[mat_k]), String(MAT_LABELS[mat_k])])
		var cost_lbl := AETHRA_THEME.dim("Total (4 etapas): " + ", ".join(cost_parts), 11)
		cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(cost_lbl)

		var pick_btn := _make_btn("📐 Escolher e Posicionar", acc, _start_placement.bind(model_id))
		pick_btn.custom_minimum_size = Vector2(0, 34)
		cvb.add_child(pick_btn)

	var tip := AETHRA_THEME.dim("Dica: Colete Madeira nos troncos de árvores [E] e Pedra nas pedreiras [E] ao redor de Asmeridios, ou veja os 4 Lotes Sugeridos no Mapa [M].", 11)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(tip)

func _model_total_costs(model_id: String) -> Dictionary:
	var totals: Dictionary = {}
	var mdef: Dictionary = HOUSE_MODELS.get(model_id, HOUSE_MODELS["cabana"])
	var stages: Array = mdef["stages"] as Array
	for st_any in stages:
		var st: Dictionary = st_any
		for k_any in st:
			var k := String(k_any)
			totals[k] = int(totals.get(k, 0)) + int(st[k])
	return totals

# --- Modal 2: Status Geral da Casa ([U] quando já existe) --------------------

func _open_status_modal() -> void:
	_show_modal("status", 620.0)
	_render_status_modal()

func _render_status_modal() -> void:
	_clear_modal_body()
	if not has_house():
		_open_catalog_modal()
		return
	var hd: Dictionary = profile.house_data
	var mid := String(hd.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var acc: Color = mdef["accent"] as Color
	var stage := get_house_stage()
	var hpos := get_house_pos2()
	var dist := 0.0
	if player != null:
		dist = Vector2(player.global_position.x, player.global_position.z).distance_to(hpos)

	_add_modal_header(
		("🏡 " if stage >= 4 else "🔨 ") + String(mdef["nome"]),
		"Coordenadas (%.0f, %.0f)  ·  Distância atual: %.0f m" % [hpos.x, hpos.y, dist],
		acc)

	var st_lbl := "Concluída! Viagem Rápida grátis disponível no Mapa [M]." if stage >= 4 else (
		"Em construção — Etapa %d de 4 (%s). Vá até a Bancada de Obra [E] para depositar recursos!" % [stage, STAGE_TITLES[stage]])
	var info := AETHRA_THEME.label(st_lbl, 13, Color(0.55, 1.0, 0.72) if stage >= 4 else Color(1.0, 0.88, 0.48))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(info)

	# Resumo da próxima etapa se ainda em obra
	if stage < 4:
		var req := _stage_requirements(mid, stage)
		var dep: Dictionary = hd.get("deposited", {})
		var lines: Array[String] = []
		for k in MAT_ORDER:
			if req.has(k):
				lines.append("%s: %d/%d (você tem %d)" % [
					String(MAT_LABELS[k]), int(dep.get(k, 0)), int(req[k]), profile.material_count(k)])
		var next_lbl := AETHRA_THEME.dim("Próxima etapa (%s): %s" % [STAGE_TITLES[stage + 1], "  ·  ".join(lines)], 12)
		next_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_modal_body.add_child(next_lbl)
	else:
		_modal_body.add_child(AETHRA_THEME.label(
			"📦 Baú Pessoal: %d/%d itens  ·  🏆 Troféus: %d/%d Sub-Chefes" % [
				_stash_used_count(), int(mdef["stash_slots"]), _unlocked_trophy_count(), TROPHY_DEFS.size()],
			13, Color(0.88, 0.92, 0.98)))

	_modal_body.add_child(AETHRA_THEME.divider())

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	_modal_body.add_child(btns)

	if _near_bench:
		var open_wb := _make_btn("🔨 Abrir Bancada de Obra", acc, _open_workbench_modal)
		open_wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(open_wb)

	if not _demolish_armed:
		var dem_btn := _make_btn("♻ Demolir / Realocar (70% reembolso)", Color(1.0, 0.56, 0.48), _arm_demolish.bind("status"))
		dem_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(dem_btn)
	else:
		var conf_btn := _make_btn("⚠ Confirmar Demolição (Reembolsa 70% · Baú permanece salvo)", Color(1.0, 0.36, 0.32), _confirm_demolish)
		conf_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(conf_btn)

# --- Modal 3: Bancada de Obra (Depósito Parcial & Avanço de Etapa) -----------

func _open_workbench_modal() -> void:
	_show_modal("workbench", 660.0)
	_render_workbench_modal()

func _render_workbench_modal() -> void:
	_clear_modal_body()
	if not has_house():
		_close_modal()
		return
	var hd: Dictionary = profile.house_data
	var mid := String(hd.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	var acc: Color = mdef["accent"] as Color
	var stage := get_house_stage()

	_add_modal_header(
		"🔨 BANCADA DE OBRA — " + String(mdef["nome"]).to_upper(),
		"Etapa Atual: %d/4 (%s)" % [stage, STAGE_TITLES[stage]],
		acc)

	# Barra visual de progresso das 4 etapas
	var step_bar := HBoxContainer.new()
	step_bar.add_theme_constant_override("separation", 6)
	_modal_body.add_child(step_bar)
	for s in range(1, 5):
		var done := stage >= s
		var active := stage == s - 1
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pcol := Color(0.32, 0.92, 0.54) if done else (acc if active else Color(0.35, 0.40, 0.48))
		pill.add_theme_stylebox_override("panel",
			AETHRA_THEME.panel_box(Color(pcol.r, pcol.g, pcol.b, 0.14), Color(pcol, 0.65), 6, 1))
		step_bar.add_child(pill)
		var pl := AETHRA_THEME.label(("%s %d. %s" % ["✓" if done else "◦", s, STAGE_TITLES[s]]), 11, pcol)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.add_child(pl)

	if stage >= 4:
		_modal_body.add_child(AETHRA_THEME.label(
			"✨ Sua casa está 100% concluída! Construa anexos no quintal ou personalize o interior:",
			13, Color(0.58, 1.0, 0.72)))
		_render_annex_shop_section()
		var dec_btn := _make_btn("🎨 Personalizar Tema de Decoração Interior", acc, _open_decor_modal)
		dec_btn.custom_minimum_size = Vector2(0, 34)
		_modal_body.add_child(dec_btn)
	else:
		var next_stage := stage + 1
		_modal_body.add_child(AETHRA_THEME.label(
			"Materiais necessários para Etapa %d/4 — %s:" % [next_stage, STAGE_TITLES[next_stage]],
			14, Color(1.0, 0.92, 0.64)))

		var req := _stage_requirements(mid, stage)
		var dep: Dictionary = hd.get("deposited", {})
		var any_depositable := false

		for mat_id in MAT_ORDER:
			if not req.has(mat_id):
				continue
			var need := int(req[mat_id])
			var put := int(dep.get(mat_id, 0))
			var missing := maxi(need - put, 0)
			var have := profile.material_count(mat_id)
			var can_put := mini(missing, have)
			if can_put > 0:
				any_depositable = true

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_modal_body.add_child(row)

			var mcol: Color = MAT_COLORS.get(mat_id, Color.WHITE) as Color
			var name_lbl := AETHRA_THEME.label(String(MAT_LABELS[mat_id]), 14, mcol)
			name_lbl.custom_minimum_size = Vector2(110, 0)
			row.add_child(name_lbl)

			var prog_lbl := AETHRA_THEME.label(
				"%d / %d %s" % [put, need, "✓" if missing == 0 else ""],
				14, Color(0.45, 1.0, 0.60) if missing == 0 else Color(0.95, 0.96, 0.98))
			prog_lbl.custom_minimum_size = Vector2(96, 0)
			row.add_child(prog_lbl)

			var bag_lbl := AETHRA_THEME.dim("Na mochila: %d" % have, 12)
			bag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(bag_lbl)

			var btn_txt := "Concluído" if missing == 0 else ("+ Depositar (%d)" % can_put if can_put > 0 else "Sem recurso")
			var d_btn := _make_btn(btn_txt, mcol, _deposit_material.bind(mat_id), can_put <= 0)
			d_btn.custom_minimum_size = Vector2(150, 32)
			row.add_child(d_btn)

		var all_btn := _make_btn(
			"🔨 Depositar Tudo Disponível", Color(1.0, 0.88, 0.36), _deposit_all_available, not any_depositable)
		all_btn.custom_minimum_size = Vector2(0, 38)
		_modal_body.add_child(all_btn)

		var hint := AETHRA_THEME.dim("Você pode depositar aos poucos! Madeira vem de árvores de corte [E], Pedra das pedreiras [E], Ferro de minas/ferreiros e Tecido de mercadores.", 11)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_modal_body.add_child(hint)

	_modal_body.add_child(AETHRA_THEME.divider())
	if not _demolish_armed:
		_modal_body.add_child(_make_btn("♻ Demolir / Realocar Obra (Reembolsa 70% dos materiais)", Color(1.0, 0.56, 0.48), _arm_demolish.bind("workbench")))
	else:
		_modal_body.add_child(_make_btn("⚠ Clique novamente para CONFIRMAR Demolição (70% reembolso)", Color(1.0, 0.34, 0.30), _confirm_demolish))

func _stage_requirements(model_id: String, current_stage: int) -> Dictionary:
	var mdef: Dictionary = HOUSE_MODELS.get(model_id, HOUSE_MODELS["cabana"])
	var stages: Array = mdef["stages"] as Array
	if current_stage < 0 or current_stage >= stages.size():
		return {}
	return stages[current_stage] as Dictionary

func _deposit_material(mat_id: String) -> void:
	if not has_house() or profile == null:
		return
	var hd: Dictionary = profile.house_data
	var stage := get_house_stage()
	if stage >= 4:
		return
	var mid := String(hd.get("model", "cabana"))
	var req := _stage_requirements(mid, stage)
	if not req.has(mat_id):
		return
	var dep: Dictionary = hd.get("deposited", {})
	var spent: Dictionary = hd.get("total_spent", {})
	var need := int(req[mat_id])
	var put := int(dep.get(mat_id, 0))
	var take := mini(need - put, profile.material_count(mat_id))
	if take <= 0:
		return
	if not profile.consume_materials({mat_id: take}):
		return
	dep[mat_id] = put + take
	spent[mat_id] = int(spent.get(mat_id, 0)) + take
	hd["deposited"] = dep
	hd["total_spent"] = spent
	_check_stage_completion()
	profile_changed.emit()
	_render_workbench_modal()

func _deposit_all_available() -> void:
	if not has_house() or profile == null:
		return
	var hd: Dictionary = profile.house_data
	var stage := get_house_stage()
	if stage >= 4:
		return
	var mid := String(hd.get("model", "cabana"))
	var req := _stage_requirements(mid, stage)
	var dep: Dictionary = hd.get("deposited", {})
	var spent: Dictionary = hd.get("total_spent", {})
	var moved_any := false
	for mat_id in MAT_ORDER:
		if not req.has(mat_id):
			continue
		var need := int(req[mat_id])
		var put := int(dep.get(mat_id, 0))
		var take := mini(need - put, profile.material_count(mat_id))
		if take > 0 and profile.consume_materials({mat_id: take}):
			dep[mat_id] = put + take
			spent[mat_id] = int(spent.get(mat_id, 0)) + take
			moved_any = true
	if not moved_any:
		return
	hd["deposited"] = dep
	hd["total_spent"] = spent
	_check_stage_completion()
	profile_changed.emit()
	_render_workbench_modal()

func _check_stage_completion() -> void:
	var hd: Dictionary = profile.house_data
	var stage := get_house_stage()
	var mid := String(hd.get("model", "cabana"))
	var req := _stage_requirements(mid, stage)
	var dep: Dictionary = hd.get("deposited", {})
	for k_any in req:
		var k := String(k_any)
		if int(dep.get(k, 0)) < int(req[k]):
			status_message.emit("🔨 Materiais depositados na Bancada de Obra!")
			return
	# Etapa completa! Avança construção 3D imediatamente!
	stage += 1
	hd["stage"] = stage
	hd["deposited"] = {}
	var xp_gain := 120 + stage * 80
	var lv_up := profile.add_xp(xp_gain)
	_load_world_house()
	_emit_house_state()
	var h2 := get_house_pos2()
	var hy := world_map.get_height(h2.x, h2.y) if world_map != null else 0.0
	SpellVFX.sparkle_burst(self, Vector3(h2.x, hy + 2.2, h2.y), Color(1.0, 0.88, 0.36), 30, "star")
	var lv_txt := (" · SUBIU PARA NV %d!" % profile.level) if lv_up > 0 else ""
	if stage >= 4:
		status_message.emit("🏡 CASA CONCLUÍDA! (+%d XP%s) Entre pela porta [E] e use Viagem Rápida grátis no Mapa [M]!" % [xp_gain, lv_txt])
		_close_modal()
	else:
		status_message.emit("🔨 Etapa %d/4 concluída: %s! (+%d XP%s)" % [stage, STAGE_TITLES[stage], xp_gain, lv_txt])

func _arm_demolish(origin_kind: String) -> void:
	_demolish_armed = true
	if origin_kind == "workbench":
		_render_workbench_modal()
	else:
		_render_status_modal()

func _confirm_demolish() -> void:
	if not has_house() or profile == null:
		return
	var spent: Dictionary = profile.house_data.get("total_spent", {})
	var refunded: Array[String] = []
	for k_any in spent:
		var k := String(k_any)
		var amt := int(floor(float(int(spent[k])) * REFUND_RATE))
		if amt > 0:
			profile.add_material(k, amt)
			refunded.append("+%d %s" % [amt, String(MAT_LABELS.get(k, k.capitalize()))])
	profile.house_data = {}
	_close_modal()
	if _inside:
		_exit_house()
	_unload_world_house()
	profile_changed.emit()
	_emit_house_state()
	var rtxt := (" Reembolso (70%%): " + ", ".join(refunded) + ".") if not refunded.is_empty() else ""
	status_message.emit("♻ Casa demolida!%s Seus itens no Baú Pessoal seguem salvos. Pressione [U] para escolher novo local!" % rtxt)

# --- Modal 4: Baú Pessoal (Transferência Mochila <-> Baú) --------------------

func _current_stash_capacity() -> int:
	if not has_house():
		return 20
	var mid := String(profile.house_data.get("model", "cabana"))
	var mdef: Dictionary = HOUSE_MODELS.get(mid, HOUSE_MODELS["cabana"])
	return int(mdef.get("stash_slots", 20))

func _stash_used_count() -> int:
	if profile == null:
		return 0
	var n := 0
	for it in profile.house_stash:
		if it is ItemData:
			n += 1
	return n

func _open_stash_modal() -> void:
	_show_modal("stash", 760.0)
	_render_stash_modal()

func _render_stash_modal() -> void:
	_clear_modal_body()
	if profile == null or profile.inventory == null:
		_close_modal()
		return
	var cap := _current_stash_capacity()
	_add_modal_header(
		"📦 BAÚ PESSOAL DA CASA",
		"Clique em um item para transferir entre sua Mochila e o Baú Pessoal (%d/%d espaços)." % [_stash_used_count(), cap],
		Color(1.0, 0.88, 0.44))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	cols.custom_minimum_size = Vector2(0, 340)
	_modal_body.add_child(cols)

	# Coluna Esquerda: Mochila
	var bag_col := _make_item_column("🎒 Mochila (%d/%d)" % [profile.inventory.used_count(), profile.inventory.capacity], Color(0.60, 0.86, 1.0))
	cols.add_child(bag_col["panel"] as Control)
	var bag_list: VBoxContainer = bag_col["list"] as VBoxContainer
	var bag_empty := true
	for i in profile.inventory.slots.size():
		var item := profile.inventory.item_at(i)
		if item == null:
			continue
		bag_empty = false
		bag_list.add_child(_make_stash_row(item, "Guardar →", _move_bag_to_stash.bind(i)))
	if bag_empty:
		bag_list.add_child(AETHRA_THEME.dim("Sua mochila está vazia.", 12))

	# Coluna Direita: Baú Pessoal
	var stash_col := _make_item_column("📦 Baú Pessoal (%d/%d)" % [_stash_used_count(), cap], Color(1.0, 0.86, 0.44))
	cols.add_child(stash_col["panel"] as Control)
	var stash_list: VBoxContainer = stash_col["list"] as VBoxContainer
	var stash_empty := true
	for i in profile.house_stash.size():
		var item := profile.house_stash[i] as ItemData
		if item == null:
			continue
		stash_empty = false
		stash_list.add_child(_make_stash_row(item, "← Retirar", _move_stash_to_bag.bind(i)))
	if stash_empty:
		stash_list.add_child(AETHRA_THEME.dim("Nenhum item guardado no baú ainda.", 12))

func _make_item_column(title: String, col: Color) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.038, 0.052, 0.086, 0.94), Color(col, 0.45), 10, 1))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	vb.add_child(AETHRA_THEME.label(title, 14, col))
	vb.add_child(AETHRA_THEME.divider())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	return {"panel": panel, "list": list}

func _make_stash_row(item: ItemData, action_label: String, cb: Callable) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var qty_txt := (" x%d" % item.quantidade) if item.quantidade > 1 else ""
	var lbl := AETHRA_THEME.label("%s%s" % [item.nome, qty_txt], 12, item.rarity_color())
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(lbl)
	var cat := AETHRA_THEME.dim(item.category_name(), 11)
	hb.add_child(cat)
	var btn := _make_btn(action_label, Color(0.86, 0.92, 1.0), cb)
	btn.custom_minimum_size = Vector2(92, 26)
	hb.add_child(btn)
	return hb

func _move_bag_to_stash(bag_idx: int) -> void:
	if profile == null or profile.inventory == null:
		return
	var item := profile.inventory.item_at(bag_idx)
	if item == null:
		return
	# Tenta empilhar primeiro
	if item.stackable:
		for s_any in profile.house_stash:
			var existing := s_any as ItemData
			if existing != null and existing.can_stack_with(item):
				existing.quantidade += item.quantidade
				profile.inventory.clear_slot(bag_idx)
				profile_changed.emit()
				inventory_changed.emit()
				_render_stash_modal()
				return
	if _stash_used_count() >= _current_stash_capacity():
		status_message.emit("O Baú Pessoal está cheio (%d/%d)!" % [_stash_used_count(), _current_stash_capacity()])
		return
	var taken := profile.inventory.take_item(bag_idx)
	if taken != null:
		profile.house_stash.append(taken)
		profile_changed.emit()
		inventory_changed.emit()
		_render_stash_modal()

func _move_stash_to_bag(stash_idx: int) -> void:
	if profile == null or profile.inventory == null:
		return
	if stash_idx < 0 or stash_idx >= profile.house_stash.size():
		return
	var item := profile.house_stash[stash_idx] as ItemData
	if item == null:
		return
	var added := profile.inventory.add_item(item)
	if added < 0:
		status_message.emit("Sua mochila está cheia! Libere um espaço antes de retirar.")
		return
	profile.house_stash.remove_at(stash_idx)
	profile_changed.emit()
	inventory_changed.emit()
	_render_stash_modal()

# --- Modal 5: Cama (Descanso 100% + Escolha de Horário) ----------------------

func _open_bed_modal() -> void:
	_show_modal("bed", 520.0)
	_clear_modal_body()
	_add_modal_header(
		"🛏 DESCANSAR NA CAMA",
		"Restaura 100% de Vida, Mana e Postura. Você também pode avançar o horário do dia em Aethra!",
		Color(0.68, 0.92, 1.0))

	_modal_body.add_child(_make_btn("✦ Descansar Agora (100% Vida, Mana e Postura)", Color(0.55, 1.0, 0.72), _rest_in_bed.bind(-1.0, "Descanso revigorante")))
	_modal_body.add_child(_make_btn("🌅 Dormir até o Amanhecer (06:30)", Color(1.0, 0.84, 0.46), _rest_in_bed.bind(0.27, "Amanhecer (06:30)")))
	_modal_body.add_child(_make_btn("☀ Descansar até o Meio-Dia (12:00)", Color(0.96, 0.94, 0.62), _rest_in_bed.bind(0.50, "Meio-Dia (12:00)")))
	_modal_body.add_child(_make_btn("🌇 Descansar até o Entardecer (18:00)", Color(1.0, 0.64, 0.38), _rest_in_bed.bind(0.75, "Entardecer (18:00)")))
	_modal_body.add_child(_make_btn("🌙 Dormir até a Noite (22:00)", Color(0.70, 0.74, 1.0), _rest_in_bed.bind(0.92, "Noite (22:00)")))

func _rest_in_bed(target_time: float, label_txt: String) -> void:
	_close_modal()
	if _transitioning:
		return
	_transitioning = true
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.96, 0.25)
	tw.tween_callback(func() -> void:
		if fighter != null and not fighter.dead:
			fighter.heal(fighter.max_health)
			fighter.restore_mana(fighter.max_mana)
			fighter.posture = fighter.max_posture
			fighter.posture_changed.emit(fighter.posture, fighter.max_posture)
		if target_time >= 0.0 and atmosphere != null:
			atmosphere.set("time_of_day", target_time)
		# Dormir na Cama também amadurece instantaneamente sua Horta e a Fazenda!
		var matured := false
		if _has_annex("horta"):
			profile.house_data["garden_progress"] = GARDEN_GROW_SECONDS
			matured = true
		if _has_annex("curral"):
			profile.house_data["farm_progress"] = FARM_PRODUCE_SECONDS
			matured = true
		if matured:
			profile_changed.emit()
			if _world_house_loaded:
				_load_world_house()
	)
	tw.tween_interval(0.18)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.30)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		if player != null:
			SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.1, 0.0), Color(0.62, 0.96, 1.0), 18, "heal_ring")
		status_message.emit("🛏 %s! Vida, Mana e Postura restauradas em 100%%." % label_txt)
	)

# --- Modal 6: Parede de Troféus dos Sub-Chefes -------------------------------

func _open_trophy_modal() -> void:
	_show_modal("trophies", 580.0)
	_clear_modal_body()
	_add_modal_header(
		"🏆 PAREDE DE TROFÉUS (%d/%d)" % [_unlocked_trophy_count(), TROPHY_DEFS.size()],
		"Derrote os 6 Sub-Chefes dos reinos de Aethra para exibir suas relíquias em sua casa!",
		Color(1.0, 0.86, 0.38))

	for td_any in TROPHY_DEFS:
		var td: Dictionary = td_any
		var unlocked := _has_trophy(String(td["id"]))
		var col: Color = (td["color"] as Color) if unlocked else Color(0.55, 0.60, 0.68)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_modal_body.add_child(row)
		var nl := AETHRA_THEME.label(("✦ " if unlocked else "🔒 ") + String(td["nome"]), 14, col)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nl)
		row.add_child(AETHRA_THEME.dim(String(td["reino"]), 12))
		row.add_child(AETHRA_THEME.label("Exibido" if unlocked else "Pendente", 12,
			Color(0.45, 1.0, 0.62) if unlocked else Color(0.55, 0.58, 0.65)))

# --- Primitivas 3D Auxiliares ------------------------------------------------

func _make_mat(col: Color, rough: float = 0.88, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		parent.add_child(sb)
	return mi

func _add_static_box_collider(parent: Node3D, pos: Vector3, size: Vector3, rot_y: float) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)

func _add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		sb.add_child(cs)
		parent.add_child(sb)
	return mi

func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _add_beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, mat: Material) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.02:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, thickness, length)
	mi.mesh = bm
	mi.material_override = mat
	var dir := diff / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.97 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	mi.transform = Transform3D(basis, (a + b) * 0.5)
	parent.add_child(mi)

# --- Item 1: Anexos da Propriedade (Forja, Alquimia, Estábulo, Horta) --------

func _build_annexes_3d(root: Node3D, basis: Basis, rot_y: float, half: float,
		wx: float, wy: float, wz: float,
		mat_stone: StandardMaterial3D, mat_wood: StandardMaterial3D,
		mat_wood_light: StandardMaterial3D, mat_iron: StandardMaterial3D) -> void:
	_garden_stage_visual = _garden_stage()
	for aid in ANNEX_ORDER:
		if not _has_annex(aid):
			continue
		var adef: Dictionary = ANNEX_DEFS[aid]
		var base_off: Vector3 = adef["offset"] as Vector3
		var sx_sign := -1.0 if base_off.x < 0.0 else 1.0
		var local_v := Vector3(sx_sign * (half + absf(base_off.x)), 0.0, base_off.z)
		var off := basis * local_v
		var gy := world_map.get_height(wx + off.x, wz + off.z) - wy
		var an := Node3D.new()
		an.name = "Annex_" + aid
		an.position = Vector3(off.x, gy, off.z)
		an.rotation.y = rot_y
		root.add_child(an)
		match aid:
			"forja":
				_build_annex_forge(an, mat_stone, mat_iron)
			"alquimia":
				_build_annex_alchemy(an, mat_wood, mat_iron)
			"estabulo":
				_build_annex_stable(an, mat_wood, mat_wood_light)
			"horta":
				_build_annex_garden(an, mat_wood, mat_wood_light, _garden_stage_visual)
			"curral":
				_build_annex_farm(an, mat_wood, mat_wood_light)

func _build_annex_forge(an: Node3D, mat_stone: StandardMaterial3D, mat_iron: StandardMaterial3D) -> void:
	var coal_mat := _make_mat(Color("#ff5a14"), 0.5)
	coal_mat.emission_enabled = true
	coal_mat.emission = Color("#ff460c")
	coal_mat.emission_energy_multiplier = 3.0
	_add_box(an, Vector3(-0.75, 0.58, 0.0), Vector3(1.5, 1.16, 1.25), mat_stone, true)
	_add_box(an, Vector3(-0.75, 1.20, 0.0), Vector3(1.05, 0.16, 0.85), coal_mat, false)
	_add_box(an, Vector3(-1.25, 1.85, 0.0), Vector3(0.42, 1.55, 0.42), mat_stone, false)
	_add_box(an, Vector3(0.75, 0.30, 0.0), Vector3(0.55, 0.60, 0.48), mat_stone, true)
	_add_box(an, Vector3(0.75, 0.72, 0.0), Vector3(0.95, 0.28, 0.42), mat_iron, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.52, 0.16); lt.light_energy = 2.0; lt.omni_range = 10.0
	lt.shadow_enabled = false; lt.position = Vector3(-0.75, 1.85, 0.0)
	an.add_child(lt)
	var lbl := Label3D.new()
	lbl.text = "⚒ Forja Pessoal [E]"
	lbl.pixel_size = 0.008; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.80, 0.42); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 2.35, 0.0)
	an.add_child(lbl)

func _build_annex_alchemy(an: Node3D, mat_wood: StandardMaterial3D, mat_iron: StandardMaterial3D) -> void:
	var brew_mat := _make_mat(Color(0.24, 0.96, 0.56), 0.25)
	brew_mat.emission_enabled = true
	brew_mat.emission = Color(0.22, 0.96, 0.52)
	brew_mat.emission_energy_multiplier = 2.4
	_add_cyl(an, Vector3(0.0, 0.48, 0.0), 0.52, 0.65, mat_iron, true)
	_add_cyl(an, Vector3(0.0, 0.80, 0.0), 0.44, 0.06, brew_mat, false)
	for i in 3:
		var a := float(i) * TAU / 3.0
		_add_beam(an, Vector3(cos(a) * 0.78, 0.0, sin(a) * 0.78), Vector3(0.0, 1.65, 0.0), 0.07, mat_iron)
	# Mesa auxiliar com frascos
	_add_box(an, Vector3(1.05, 0.44, 0.0), Vector3(0.75, 0.88, 0.62), mat_wood, false)
	_add_cyl(an, Vector3(0.95, 1.00, 0.0), 0.08, 0.22, brew_mat, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.32, 0.98, 0.60); lt.light_energy = 1.6; lt.omni_range = 8.5
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 1.35, 0.0)
	an.add_child(lt)
	var lbl := Label3D.new()
	lbl.text = "⚗ Caldeirão de Alquimia [E]"
	lbl.pixel_size = 0.008; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.48, 1.0, 0.72); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 2.25, 0.0)
	an.add_child(lbl)

func _build_annex_stable(an: Node3D, mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D) -> void:
	var hay_mat := _make_mat(Color("#cca244"), 0.94)
	var water_mat := _make_mat(Color(0.24, 0.64, 0.88), 0.15)
	# 4 postes + cobertura inclinada aberta
	for px in [-1.45, 1.45]:
		for pz in [-1.15, 1.15]:
			_add_box(an, Vector3(px, 1.35, pz), Vector3(0.18, 2.7, 0.18), mat_wood, true)
	var roof := _add_box(an, Vector3(0.0, 2.78, 0.0), Vector3(3.4, 0.16, 2.75), mat_wood_light, false)
	roof.rotation.x = 0.14
	# Fardos de feno e cocho d'água
	_add_box(an, Vector3(-0.75, 0.34, -0.55), Vector3(0.95, 0.68, 0.62), hay_mat, false)
	_add_box(an, Vector3(-0.45, 0.94, -0.55), Vector3(0.80, 0.56, 0.54), hay_mat, false)
	_add_box(an, Vector3(0.85, 0.30, 0.55), Vector3(0.95, 0.45, 0.48), mat_wood, false)
	_add_box(an, Vector3(0.85, 0.50, 0.55), Vector3(0.80, 0.08, 0.36), water_mat, false)
	var lbl := Label3D.new()
	lbl.text = "🐎 Estábulo Privado [E]"
	lbl.pixel_size = 0.008; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.90, 0.58); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 3.35, 0.0)
	an.add_child(lbl)

func _build_annex_garden(an: Node3D, mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D, gst: int) -> void:
	var soil_mat := _make_mat(Color("#3a281a"), 0.96)
	var bloom_mat := _make_mat(Color("#ffe24a"), 0.45)
	if gst >= 2:
		bloom_mat.emission_enabled = true
		bloom_mat.emission = Color(0.82, 1.0, 0.44)
		bloom_mat.emission_energy_multiplier = 2.0
	var wood_pbr := WorldPBR.make("wood", Color("#7c5634"), 0.88, 0.0, 0.36)
	# Cercas de madeira e caixotes reais do kit + 2 canteiros com plantas e flores 3D reais!
	var gp: Array = []
	HouseFactory.place_scaled(gp, "Prop_WoodenFence_Single", Vector3(0.0, 0.0, -1.55), 0.0, 0.92)
	HouseFactory.place_scaled(gp, "Prop_Crate", Vector3(-1.95, 0.0, -1.1), 0.35, 0.65)
	WorldPresets.spawn_kit_batch(an, gp, null, false, 180.0)
	WorldPresets.spawn_nature(an, "RockPath_Round_Small_1", Vector3(0.0, 0.02, 1.45), 0.2, 1.1)

	var flowers := ["Flower_1_Clump", "Flower_2_Clump", "Flower_3_Clump", "Flower_4_Clump", "Flower_5_Clump"]
	for row_z in [-0.65, 0.65]:
		_add_box(an, Vector3(0.0, 0.22, row_z), Vector3(2.8, 0.44, 0.92), wood_pbr, true)
		_add_box(an, Vector3(0.0, 0.42, row_z), Vector3(2.58, 0.08, 0.72), soil_mat, false)
		for ix in range(-2, 3):
			var hx := float(ix) * 0.52
			if gst == 0:
				WorldPresets.spawn_nature(an, "Fern_1", Vector3(hx, 0.44, row_z), float(ix) * 0.9, 0.32)
			elif gst == 1:
				WorldPresets.spawn_nature(an, "Plant_1", Vector3(hx, 0.44, row_z), float(ix) * 1.1, 0.48)
			else:
				WorldPresets.spawn_nature(an, String(flowers[(ix + 2) % flowers.size()]),
					Vector3(hx, 0.44, row_z), float(ix) * 0.8, 0.68, true)
				_add_sphere(an, Vector3(hx, 0.86, row_z), 0.07, bloom_mat)
	for cx in [-1.5, 1.5]:
		for cz in [-1.2, 1.2]:
			_add_cyl(an, Vector3(cx, 0.45, cz), 0.05, 0.90, mat_wood_light if mat_wood_light != null else mat_wood, false)
	var lbl := Label3D.new()
	lbl.text = "🌿 Horta Pronta! [E] Colher" if gst >= 2 else "🌿 Horta de Ervas (Crescendo)"
	lbl.pixel_size = 0.008; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.55, 1.0, 0.52) if gst >= 2 else Color(0.76, 0.90, 0.72)
	lbl.outline_size = 6
	lbl.position = Vector3(0.0, 1.85, 0.0)
	an.add_child(lbl)

func _build_annex_farm(an: Node3D, mat_wood: StandardMaterial3D, mat_wood_light: StandardMaterial3D) -> void:
	var wood_pbr := WorldPBR.make("wood", Color("#7c5634"), 0.88, 0.0, 0.36)
	var hay_m := _make_mat(Color("#d4aa48"), 0.94)
	var white_m := _make_mat(Color("#ece8de"), 0.86)
	var spot_m := _make_mat(Color("#2b231e"), 0.90)
	var horn_m := _make_mat(Color("#d6ccb4"), 0.76)
	var pink_m := _make_mat(Color("#dfb0a4"), 0.80)
	var beak_m := _make_mat(Color("#f2a424"), 0.65)
	var comb_m := _make_mat(Color("#cc2824"), 0.70)
	var wool_m := _make_mat(Color("#f5f2ea"), 0.94)

	# Cerca real do kit medieval (Prop_WoodenFence) + galinheiro com telhado de madeira + carroça & caixotes!
	var fp: Array = []
	for sx in [-1.6, 1.6]:
		HouseFactory.place_scaled(fp, "Prop_WoodenFence_Extension1", Vector3(sx, 0.0, -2.35), 0.0, 0.92)
		HouseFactory.place_scaled(fp, "Prop_WoodenFence_Extension1", Vector3(sx, 0.0, 2.35), PI, 0.92)
	for sz in [-1.2, 1.2]:
		HouseFactory.place_scaled(fp, "Prop_WoodenFence_Single", Vector3(-3.05, 0.0, sz), -PI * 0.5, 0.92)
		HouseFactory.place_scaled(fp, "Prop_WoodenFence_Single", Vector3(3.05, 0.0, sz), PI * 0.5, 0.92)
	HouseFactory.place_scaled(fp, "Roof_Wooden_2x1", Vector3(-1.85, 1.18, -1.35), 0.0, 0.78)
	HouseFactory.place_scaled(fp, "Prop_Crate", Vector3(2.15, 0.0, -1.45), 0.25, 0.72)
	HouseFactory.place_scaled(fp, "Prop_Wagon", Vector3(4.35, 0.0, -0.6), -0.35, 0.78)
	WorldPresets.spawn_kit_batch(an, fp, null, false, 200.0)
	WorldPresets.spawn_nature(an, "Grass_Common_Tall", Vector3(-2.3, 0.0, 1.5), 0.4, 0.85)
	WorldPresets.spawn_nature(an, "Grass_Common_Tall", Vector3(2.2, 0.0, 1.6), 1.8, 0.82)
	WorldPresets.spawn_nature(an, "RockPath_Round_Small_1", Vector3(0.0, 0.02, 2.6), 0.1, 1.15)

	# Galinheiro PBR + fardo de feno dourado
	_add_box(an, Vector3(-1.85, 0.62, -1.35), Vector3(1.45, 1.12, 1.15), wood_pbr if wood_pbr != null else mat_wood, true)
	_add_box(an, Vector3(-1.85, 0.34, -0.76), Vector3(0.46, 0.52, 0.08), mat_wood_light, false)
	_add_cyl(an, Vector3(1.35, 0.36, -1.55), 0.44, 0.72, hay_m, false)

	# 3 Galinhas arredondadas com asas, cauda, bico e crista
	for ci in 3:
		var ch := Node3D.new()
		var bp := Vector3(-1.1 + float(ci) * 0.75, 0.0, 0.55 + float(ci % 2) * 0.55)
		ch.position = bp
		an.add_child(ch)
		_add_sphere(ch, Vector3(0.0, 0.28, 0.0), 0.19, white_m)
		_add_sphere(ch, Vector3(0.0, 0.44, 0.16), 0.11, white_m)
		_add_box(ch, Vector3(0.0, 0.42, 0.28), Vector3(0.06, 0.06, 0.12), beak_m, false)
		_add_box(ch, Vector3(0.0, 0.56, 0.16), Vector3(0.05, 0.09, 0.12), comb_m, false)
		for wx in [-0.17, 0.17]:
			_add_box(ch, Vector3(wx, 0.30, -0.02), Vector3(0.05, 0.16, 0.24), white_m, false)
		_add_box(ch, Vector3(0.0, 0.36, -0.20), Vector3(0.08, 0.14, 0.12), white_m, false)
		_farm_animals.append({"node": ch, "base": bp, "phase": float(ci) * 2.1, "rad": 0.45, "spd": 1.35, "chicken": true})

	# 2 Vacas malhadas esculpidas (tronco arredondado, focinho rosado, orelhas, chifres e cauda)
	for vi in 2:
		var cow := Node3D.new()
		var bp := Vector3(0.95 + float(vi) * 0.85, 0.0, -0.25 + float(vi) * 1.15)
		cow.position = bp
		an.add_child(cow)
		_add_box(cow, Vector3(0.0, 0.92, 0.0), Vector3(0.72, 0.66, 1.32), white_m, false)
		_add_sphere(cow, Vector3(0.0, 0.92, 0.54), 0.35, white_m)
		_add_sphere(cow, Vector3(0.0, 0.92, -0.54), 0.34, white_m)
		_add_box(cow, Vector3(0.36, 0.96, 0.15), Vector3(0.05, 0.36, 0.50), spot_m, false)
		_add_box(cow, Vector3(-0.36, 0.92, -0.25), Vector3(0.05, 0.34, 0.42), spot_m, false)
		_add_box(cow, Vector3(0.0, 1.12, 0.84), Vector3(0.42, 0.40, 0.46), white_m, false)
		_add_box(cow, Vector3(0.0, 1.02, 1.10), Vector3(0.34, 0.22, 0.16), pink_m, false)
		for hx in [-0.22, 0.22]:
			_add_box(cow, Vector3(hx, 1.34, 0.78), Vector3(0.08, 0.16, 0.08), horn_m, false)
			_add_box(cow, Vector3(hx * 1.25, 1.20, 0.74), Vector3(0.16, 0.08, 0.08), spot_m, false)
		_add_cyl(cow, Vector3(0.0, 0.72, -0.82), 0.04, 0.48, spot_m, false)
		for lx in [-0.24, 0.24]:
			for lz in [-0.46, 0.46]:
				_add_cyl(cow, Vector3(lx, 0.30, lz), 0.08, 0.62, spot_m, false)
		_farm_animals.append({"node": cow, "base": bp, "phase": float(vi) * 3.0, "rad": 0.55, "spd": 0.48, "chicken": false})

	# 2 Ovelhas lanudas fofas (lã em esferas agrupadas, orelhas e patas finas)
	for oi in 2:
		var sh := Node3D.new()
		var bp := Vector3(-0.45 - float(oi) * 0.85, 0.0, -0.20 + float(oi) * 1.10)
		sh.position = bp
		an.add_child(sh)
		_add_sphere(sh, Vector3(0.0, 0.66, 0.0), 0.36, wool_m)
		_add_sphere(sh, Vector3(0.0, 0.64, 0.26), 0.30, wool_m)
		_add_sphere(sh, Vector3(0.0, 0.64, -0.26), 0.30, wool_m)
		_add_sphere(sh, Vector3(0.0, 0.76, 0.56), 0.18, spot_m)
		for ex in [-0.18, 0.18]:
			_add_box(sh, Vector3(ex, 0.78, 0.52), Vector3(0.14, 0.07, 0.08), spot_m, false)
		for lx in [-0.18, 0.18]:
			for lz in [-0.28, 0.28]:
				_add_cyl(sh, Vector3(lx, 0.22, lz), 0.055, 0.46, spot_m, false)
		_farm_animals.append({"node": sh, "base": bp, "phase": float(oi) * 2.5 + 1.0, "rad": 0.52, "spd": 0.68, "chicken": false})

	var lbl := Label3D.new()
	lbl.text = "🐄 Fazenda & Curral Vivo [E]\nOvos · Leite · Tecido"
	lbl.pixel_size = 0.0085; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.90, 0.52); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 2.45, 0.0)
	an.add_child(lbl)

func _render_annex_shop_section() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_modal_body.add_child(grid)
	for aid in ANNEX_ORDER:
		var adef: Dictionary = ANNEX_DEFS[aid]
		var built := _has_annex(aid)
		var col: Color = adef["color"] as Color
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel",
			AETHRA_THEME.panel_box(Color(0.04, 0.055, 0.09, 0.92), Color(col, 0.60 if built else 0.35), 8, 1))
		grid.add_child(card)
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)
		cvb.add_child(AETHRA_THEME.label("%s %s%s" % [String(adef["icon"]), String(adef["nome"]), " ✓" if built else ""], 13, col))
		var dl := AETHRA_THEME.dim(String(adef["desc"]), 10)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(dl)
		if not built:
			var cost: Dictionary = adef["cost"] as Dictionary
			var cparts: Array[String] = []
			for k_any in cost:
				var k := String(k_any)
				cparts.append("%d %s (%d)" % [int(cost[k]), String(MAT_LABELS.get(k, k.capitalize())), profile.material_count(k)])
			var cl := AETHRA_THEME.dim("Custo: " + ", ".join(cparts), 10)
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cvb.add_child(cl)
			var can := profile.has_materials(cost)
			cvb.add_child(_make_btn("🔨 Construir Anexo", col, _build_annex.bind(aid), not can))

func _build_annex(annex_id: String) -> void:
	if not is_completed() or _has_annex(annex_id) or not ANNEX_DEFS.has(annex_id):
		return
	var adef: Dictionary = ANNEX_DEFS[annex_id]
	var cost: Dictionary = adef["cost"] as Dictionary
	if not profile.consume_materials(cost):
		status_message.emit("Recursos insuficientes para construir %s!" % String(adef["nome"]))
		return
	var annexes: Dictionary = profile.house_data.get("annexes", {})
	annexes[annex_id] = true
	profile.house_data["annexes"] = annexes
	var spent: Dictionary = profile.house_data.get("total_spent", {})
	for k_any in cost:
		var k := String(k_any)
		spent[k] = int(spent.get(k, 0)) + int(cost[k])
	profile.house_data["total_spent"] = spent
	if annex_id == "horta":
		profile.house_data["garden_progress"] = GARDEN_GROW_SECONDS
	elif annex_id == "curral":
		profile.house_data["farm_progress"] = FARM_PRODUCE_SECONDS
	profile.add_xp(140)
	_load_world_house()
	profile_changed.emit()
	_emit_house_state()
	var ap: Vector3 = _annex_world_pos.get(annex_id, _bench_world_pos) as Vector3
	SpellVFX.sparkle_burst(self, ap + Vector3(0.0, 1.0, 0.0), adef["color"] as Color, 22, "star")
	status_message.emit("%s %s construído no quintal! (+140 XP) Interaja com [E]." % [String(adef["icon"]), String(adef["nome"])])
	_render_workbench_modal()

func _interact_annex(annex_id: String) -> void:
	match annex_id:
		"forja":
			forge_requested.emit("Forja Pessoal da Casa")
		"alquimia":
			_open_alchemy_modal()
		"estabulo":
			if fighter != null and not fighter.dead:
				fighter.heal(fighter.max_health)
				fighter.restore_mana(fighter.max_mana)
			if player != null and player.has_method("toggle_mount") and not bool(player.get("mounted")):
				player.call("toggle_mount")
			var sp: Vector3 = _annex_world_pos.get("estabulo", player.global_position) as Vector3
			SpellVFX.sparkle_burst(self, sp + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.88, 0.44), 16, "heal_ring")
			status_message.emit("🐎 Montaria descansada no Estábulo Privado! Energia 100% restaurada.")
		"horta":
			if _garden_stage() < 2:
				var left := maxi(int(ceil(GARDEN_GROW_SECONDS - float(profile.house_data.get("garden_progress", 0.0)))), 1)
				status_message.emit("🌿 A horta ainda está crescendo (%ds restantes). Dormir na Cama amadurece na hora!" % left)
				return
			profile.house_data["garden_progress"] = 0.0
			profile.add_material("erva", 3)
			profile.add_material("madeira", 2)
			var bonus_txt := ""
			if randf() < 0.35:
				profile.add_material("cristal", 1)
				bonus_txt = " · +1 Cristal Raro!"
			profile.add_xp(45)
			profile_changed.emit()
			_load_world_house()
			var gp: Vector3 = _annex_world_pos.get("horta", player.global_position) as Vector3
			SpellVFX.sparkle_burst(self, gp + Vector3(0.0, 0.9, 0.0), Color(0.54, 1.0, 0.48), 18, "star")
			status_message.emit("🌿 Colheita da Horta! +3 Erva · +2 Madeira%s (+45 XP)" % bonus_txt)
		"curral":
			var fprog := float(profile.house_data.get("farm_progress", FARM_PRODUCE_SECONDS))
			if fprog < FARM_PRODUCE_SECONDS:
				var fleft := maxi(int(ceil(FARM_PRODUCE_SECONDS - fprog)), 1)
				status_message.emit("🐄 Os animais ainda estão produzindo (%ds restantes). Dormir na Cama acelera!" % fleft)
				return
			profile.house_data["farm_progress"] = 0.0
			profile.add_material("ovo", 3)
			profile.add_material("leite", 2)
			profile.add_material("tecido", 2)
			profile.add_xp(50)
			profile_changed.emit()
			var fp: Vector3 = _annex_world_pos.get("curral", player.global_position) as Vector3
			SpellVFX.sparkle_burst(self, fp + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.88, 0.42), 20, "star")
			status_message.emit("🐄 Coleta da Fazenda! +3 Ovos · +2 Leite · +2 Tecido (+50 XP · Cozinhe pratos em [O]!)")

# --- Modal de Alquimia da Casa -----------------------------------------------

func _open_alchemy_modal() -> void:
	_show_modal("alchemy", 580.0)
	_render_alchemy_modal()

func _render_alchemy_modal() -> void:
	_clear_modal_body()
	_add_modal_header(
		"⚗ CALDEIRÃO DE ALQUIMIA DA CASA",
		"Ervas: %d  ·  Cristal: %d  ·  Poção Vida: %d  ·  Poção Mana: %d" % [
			profile.material_count("erva"), profile.material_count("cristal"),
			profile.potion_count("vida"), profile.potion_count("mana")],
		Color(0.46, 1.0, 0.68))

	_modal_body.add_child(_make_btn(
		"🧪 Destilar +2 Poções de Vida — Custo: 2 Ervas",
		Color(0.48, 0.98, 0.62), _brew_recipe.bind("vida"), profile.material_count("erva") < 2))
	_modal_body.add_child(_make_btn(
		"🔮 Destilar +2 Poções de Mana — Custo: 1 Erva + 1 Cristal",
		Color(0.55, 0.84, 1.0), _brew_recipe.bind("mana"),
		profile.material_count("erva") < 1 or profile.material_count("cristal") < 1))
	_modal_body.add_child(_make_btn(
		"✨ Destilar Elixir Dourado (+1 Vida +1 Mana +80 Ouro) — Custo: 3 Ervas",
		Color(1.0, 0.88, 0.42), _brew_recipe.bind("elixir"), profile.material_count("erva") < 3))

func _brew_recipe(kind: String) -> void:
	match kind:
		"vida":
			if profile.consume_materials({"erva": 2}):
				profile.add_potion("vida", 2)
				profile.add_xp(30)
				status_message.emit("⚗ Destilou +2 Poções de Vida! Use com [5].")
		"mana":
			if profile.consume_materials({"erva": 1, "cristal": 1}):
				profile.add_potion("mana", 2)
				profile.add_xp(35)
				status_message.emit("⚗ Destilou +2 Poções de Mana! Use com [6].")
		"elixir":
			if profile.consume_materials({"erva": 3}):
				profile.add_potion("vida", 1)
				profile.add_potion("mana", 1)
				profile.add_gold(80)
				profile.add_xp(50)
				status_message.emit("✨ Elixir Dourado destilado! +1 Vida · +1 Mana · +80 Ouro!")
	profile_changed.emit()
	_render_alchemy_modal()

# --- Suporte de Armas na Parede (Interior) -----------------------------------

func _build_interior_weapon_rack(root: Node3D, pos: Vector3, mat_wood: StandardMaterial3D, mat_gold: StandardMaterial3D) -> void:
	# Painel de madeira montado na parede direita
	_add_box(root, pos + Vector3(0.18, 1.75, 0.0), Vector3(0.16, 1.75, 2.35), mat_wood, false)
	_add_box(root, pos + Vector3(0.10, 2.58, 0.0), Vector3(0.18, 0.12, 2.45), mat_gold, false)
	_add_box(root, pos + Vector3(0.10, 0.92, 0.0), Vector3(0.18, 0.12, 2.45), mat_gold, false)

	for i in MAX_RACK_WEAPONS:
		var wy := 1.25 + float(i) * 0.48
		# Ganchos de ferro
		_add_box(root, pos + Vector3(0.06, wy, -0.58), Vector3(0.18, 0.06, 0.06), mat_gold, false)
		_add_box(root, pos + Vector3(0.06, wy, 0.58), Vector3(0.18, 0.06, 0.06), mat_gold, false)
		if profile != null and i < profile.house_weapon_rack.size() and profile.house_weapon_rack[i] is ItemData:
			var witem := profile.house_weapon_rack[i] as ItemData
			var wcol := witem.rarity_color()
			var ench := String(witem.combat_mods.get("encantamento", ""))
			if ench == "fogo":
				wcol = Color(1.0, 0.44, 0.14)
			elif ench == "gelo":
				wcol = Color(0.42, 0.90, 1.0)
			elif ench == "raio":
				wcol = Color(1.0, 0.92, 0.34)
			elif ench == "sombrio":
				wcol = Color(0.76, 0.36, 1.0)
			var bmat := _make_mat(wcol, 0.28, 0.72)
			bmat.emission_enabled = true
			bmat.emission = wcol
			bmat.emission_energy_multiplier = 1.35 if ench != "" else 0.55
			# Lâmina + guarda + empunhadura montadas horizontalmente
			_add_box(root, pos + Vector3(-0.02, wy + 0.04, 0.12), Vector3(0.05, 0.11, 1.18), bmat, false)
			_add_box(root, pos + Vector3(-0.02, wy + 0.04, -0.46), Vector3(0.08, 0.30, 0.09), mat_gold, false)
			_add_box(root, pos + Vector3(-0.02, wy + 0.04, -0.68), Vector3(0.06, 0.08, 0.36), mat_wood, false)

	var lbl := Label3D.new()
	lbl.text = "⚔ Suporte de Armas [E] (%d/%d)" % [profile.house_weapon_rack.size() if profile != null else 0, MAX_RACK_WEAPONS]
	lbl.pixel_size = 0.0076
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.88, 0.50)
	lbl.outline_size = 6
	lbl.position = pos + Vector3(-0.18, 2.95, 0.0)
	root.add_child(lbl)

func _open_weapon_rack_modal() -> void:
	_show_modal("rack", 680.0)
	_render_weapon_rack_modal()

func _render_weapon_rack_modal() -> void:
	_clear_modal_body()
	if profile == null or profile.inventory == null:
		_close_modal()
		return
	_add_modal_header(
		"⚔ SUPORTE DE ARMAS NA PAREDE (%d/%d)" % [profile.house_weapon_rack.size(), MAX_RACK_WEAPONS],
		"Pendure suas armas raras ou encantadas na parede de sua casa e retire quando quiser!",
		Color(1.0, 0.86, 0.42))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.custom_minimum_size = Vector2(0, 260)
	_modal_body.add_child(cols)

	var left := _make_item_column("🎒 Armas na Mochila", Color(0.60, 0.86, 1.0))
	cols.add_child(left["panel"] as Control)
	var llist: VBoxContainer = left["list"] as VBoxContainer
	var any_w := false
	for i in profile.inventory.slots.size():
		var it := profile.inventory.item_at(i)
		if it == null or it.categoria != ItemData.Category.ARMA:
			continue
		any_w = true
		llist.add_child(_make_stash_row(it, "Exibir →", _hang_weapon.bind(i)))
	if not any_w:
		llist.add_child(AETHRA_THEME.dim("Nenhuma arma na mochila para exibir.", 12))

	var right := _make_item_column("⚔ Em Exibição (%d/%d)" % [profile.house_weapon_rack.size(), MAX_RACK_WEAPONS], Color(1.0, 0.88, 0.42))
	cols.add_child(right["panel"] as Control)
	var rlist: VBoxContainer = right["list"] as VBoxContainer
	if profile.house_weapon_rack.is_empty():
		rlist.add_child(AETHRA_THEME.dim("Suporte vazio.", 12))
	else:
		for i in profile.house_weapon_rack.size():
			var it := profile.house_weapon_rack[i] as ItemData
			if it != null:
				rlist.add_child(_make_stash_row(it, "← Retirar", _take_rack_weapon.bind(i)))

func _hang_weapon(bag_idx: int) -> void:
	if profile.house_weapon_rack.size() >= MAX_RACK_WEAPONS:
		status_message.emit("O Suporte de Armas já está cheio (%d/%d)!" % [MAX_RACK_WEAPONS, MAX_RACK_WEAPONS])
		return
	var taken := profile.inventory.take_item(bag_idx)
	if taken != null:
		profile.house_weapon_rack.append(taken)
		profile_changed.emit()
		inventory_changed.emit()
		if _inside:
			_build_interior_scene()
		_render_weapon_rack_modal()

func _take_rack_weapon(rack_idx: int) -> void:
	if rack_idx < 0 or rack_idx >= profile.house_weapon_rack.size():
		return
	var item := profile.house_weapon_rack[rack_idx] as ItemData
	if item == null:
		return
	if profile.inventory.add_item(item) < 0:
		status_message.emit("Sua mochila está cheia!")
		return
	profile.house_weapon_rack.remove_at(rack_idx)
	profile_changed.emit()
	inventory_changed.emit()
	if _inside:
		_build_interior_scene()
	_render_weapon_rack_modal()

# --- Personalização de Decoração Interior ------------------------------------

func _open_decor_modal() -> void:
	_show_modal("decor", 540.0)
	_render_decor_modal()

func _render_decor_modal() -> void:
	_clear_modal_body()
	var cur := String(profile.house_data.get("decor", "padrao"))
	_add_modal_header(
		"🎨 DECORAÇÃO INTERIOR DA CASA",
		"Troque instantaneamente as cores das paredes, piso e tapete central do seu lar!",
		Color(0.96, 0.84, 0.48))
	for did in DECOR_ORDER:
		var dd: Dictionary = DECOR_THEMES[did]
		var active: bool = did == cur
		var acc: Color = dd["accent"] as Color
		_modal_body.add_child(_make_btn(
			("%s %s%s" % ["✓" if active else "◦", String(dd["nome"]), " (Ativo)" if active else ""]),
			acc, _apply_decor_theme.bind(did), active))

func _apply_decor_theme(decor_id: String) -> void:
	if not has_house() or not DECOR_THEMES.has(decor_id):
		return
	profile.house_data["decor"] = decor_id
	profile_changed.emit()
	if _inside:
		_build_interior_scene()
	status_message.emit("🎨 Decoração alterada para: %s!" % String((DECOR_THEMES[decor_id] as Dictionary)["nome"]))
	_render_decor_modal()
