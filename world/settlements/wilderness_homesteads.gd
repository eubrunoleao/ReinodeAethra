class_name WildernessHomesteads
extends Node3D
## Povoamento vivo do mundo aberto: 72 casas, cabanas, sítios, chalés alpinos,
## palafitas de caçadores, cabanas élficas, forjas vulcânicas e ermidas sombrias
## espalhados por TODAS as 6 regiões de Aethra, com streaming otimizado por distância,
## MultiMesh batching (pouquíssimas draw calls), janelas acesas à noite, chaminés
## fumegantes, cercas/carroças/caixotes e moradores NPCs animados.

const LOAD_RADIUS := 360.0
const UNLOAD_RADIUS := 470.0
const MAX_ACTIVE := 14
const NATURE := "res://assets/packs/nature_stylized/glTF/"

var world_map: WorldMap
var target: Node3D

var _entries: Array[Dictionary] = []
var _active: Dictionary = {}      # id -> Node3D
var _parts_cache: Dictionary = {} # path|biome -> Array
var _npc_queue: Array[Dictionary] = []
var _check_timer := 0.0

static var _smoke_tex: Texture2D

## Catálogo estático das 72 cabanas e sítios rurais (12 por reino, coordenadas validadas
## longe de rios, lago, oceano, vulcão, cidades e POIs).
static func homesteads() -> Array[Dictionary]:
	return [
		# --- Planícies Humanas (12 fazendas, cabanas e sítios) ---
		{"id": "cab_hum_01", "nome": "Sítio do Milho",        "raca": &"humano", "style": "cabana",   "pos": Vector2(-1060, 1740), "kind": "farm"},
		{"id": "cab_hum_02", "nome": "Cabana da Brisa",       "raca": &"humano", "style": "cabana",   "pos": Vector2(-1180, 420),  "kind": "cabin"},
		{"id": "cab_hum_03", "nome": "Fazenda Sulista",       "raca": &"humano", "style": "medieval", "pos": Vector2(-340, 2220),  "kind": "farm"},
		{"id": "cab_hum_04", "nome": "Casa do Lenhador",      "raca": &"humano", "style": "cabana",   "pos": Vector2(-2500, 1140), "kind": "cabin"},
		{"id": "cab_hum_05", "nome": "Chácara do Trigo",      "raca": &"humano", "style": "medieval", "pos": Vector2(-1900, 2100), "kind": "farm"},
		{"id": "cab_hum_06", "nome": "Cabana da Encruzilhada","raca": &"humano", "style": "cabana",   "pos": Vector2(-460, 1620),  "kind": "cabin"},
		{"id": "cab_hum_07", "nome": "Casarão da Planície",   "raca": &"humano", "style": "medieval", "pos": Vector2(-2020, 1500), "kind": "farm"},
		{"id": "cab_hum_08", "nome": "Rancho do Vale",        "raca": &"humano", "style": "cabana",   "pos": Vector2(-700, 780),   "kind": "farm"},
		{"id": "cab_hum_09", "nome": "Cabana do Pasto",       "raca": &"humano", "style": "cabana",   "pos": Vector2(-1780, 300),  "kind": "cabin"},
		{"id": "cab_hum_10", "nome": "Sítio da Estrada Real", "raca": &"humano", "style": "medieval", "pos": Vector2(-2980, 900),  "kind": "farm"},
		{"id": "cab_hum_11", "nome": "Cabana da Fronteira",   "raca": &"humano", "style": "cabana",   "pos": Vector2(-3100, 180),  "kind": "cabin"},
		{"id": "cab_hum_12", "nome": "Casa das Flores",       "raca": &"humano", "style": "medieval", "pos": Vector2(-1660, 780),  "kind": "farm"},

		# --- Terras Dracônicas (12 forjas, postos de basalto e cabanas vulcânicas) ---
		{"id": "cab_dra_01", "nome": "Abrigo das Cinzas",     "raca": &"draconiano", "style": "draconiano", "pos": Vector2(140, 1740),  "kind": "cabin"},
		{"id": "cab_dra_02", "nome": "Cabana da Colina Rubra","raca": &"draconiano", "style": "draconiano", "pos": Vector2(500, 540),   "kind": "cabin"},
		{"id": "cab_dra_03", "nome": "Posto de Basalto",      "raca": &"draconiano", "style": "draconiano", "pos": Vector2(1220, 60),   "kind": "farm"},
		{"id": "cab_dra_04", "nome": "Forja da Escarpa",      "raca": &"draconiano", "style": "draconiano", "pos": Vector2(1940, 420),  "kind": "farm"},
		{"id": "cab_dra_05", "nome": "Cabana de Obsidiana",   "raca": &"draconiano", "style": "draconiano", "pos": Vector2(3380, 780),  "kind": "cabin"},
		{"id": "cab_dra_06", "nome": "Refúgio da Brasa",      "raca": &"draconiano", "style": "draconiano", "pos": Vector2(2420, 1620), "kind": "farm"},
		{"id": "cab_dra_07", "nome": "Cabana do Rio Quente",  "raca": &"draconiano", "style": "cabana",     "pos": Vector2(20, 1020),   "kind": "cabin"},
		{"id": "cab_dra_08", "nome": "Mirante do Sul",        "raca": &"draconiano", "style": "draconiano", "pos": Vector2(380, 2460),  "kind": "cabin"},
		{"id": "cab_dra_09", "nome": "Casa do Ferreiro Rubro","raca": &"draconiano", "style": "draconiano", "pos": Vector2(740, 1140),  "kind": "farm"},
		{"id": "cab_dra_10", "nome": "Cabana das Escórias",   "raca": &"draconiano", "style": "draconiano", "pos": Vector2(1460, 2220), "kind": "cabin"},
		{"id": "cab_dra_11", "nome": "Posto do Vulcão",       "raca": &"draconiano", "style": "draconiano", "pos": Vector2(2900, 1380), "kind": "farm"},
		{"id": "cab_dra_12", "nome": "Casa das Rochas Quentes","raca": &"draconiano","style": "cabana",     "pos": Vector2(980, 660),   "kind": "cabin"},

		# --- Pântano dos Orcs (12 cabanas de palafita, choupanas de pesca e caça) ---
		{"id": "cab_orc_01", "nome": "Palafita do Caçador",   "raca": &"orc", "style": "rustico", "pos": Vector2(-2260, -660),  "kind": "stilt"},
		{"id": "cab_orc_02", "nome": "Cabana da Névoa Verde", "raca": &"orc", "style": "rustico", "pos": Vector2(-3100, -660),  "kind": "stilt"},
		{"id": "cab_orc_03", "nome": "Choupana da Divisa",    "raca": &"orc", "style": "cabana",  "pos": Vector2(-2260, 60),    "kind": "cabin"},
		{"id": "cab_orc_04", "nome": "Palafita do Brejo",     "raca": &"orc", "style": "rustico", "pos": Vector2(-2500, -1140), "kind": "stilt"},
		{"id": "cab_orc_05", "nome": "Cabana dos Juncos",     "raca": &"orc", "style": "rustico", "pos": Vector2(-1900, -1140), "kind": "stilt"},
		{"id": "cab_orc_06", "nome": "Abrigo das Presas",     "raca": &"orc", "style": "rustico", "pos": Vector2(-2140, -1980), "kind": "stilt"},
		{"id": "cab_orc_07", "nome": "Cabana do Pescador Orc","raca": &"orc", "style": "rustico", "pos": Vector2(-1660, -780),  "kind": "stilt"},
		{"id": "cab_orc_08", "nome": "Choupana do Oeste",     "raca": &"orc", "style": "rustico", "pos": Vector2(-3460, -540),  "kind": "stilt"},
		{"id": "cab_orc_09", "nome": "Cabana da Lama Seca",   "raca": &"orc", "style": "cabana",  "pos": Vector2(-2140, -300),  "kind": "cabin"},
		{"id": "cab_orc_10", "nome": "Pouso do Caçador Sul",  "raca": &"orc", "style": "rustico", "pos": Vector2(-2740, 60),    "kind": "cabin"},
		{"id": "cab_orc_11", "nome": "Palafita do Musgo",     "raca": &"orc", "style": "rustico", "pos": Vector2(-2860, -1500), "kind": "stilt"},
		{"id": "cab_orc_12", "nome": "Cabana do Rio Turvo",   "raca": &"orc", "style": "rustico", "pos": Vector2(-3100, -180),  "kind": "stilt"},

		# --- Floresta Sagrada dos Elfos (12 cabanas da mata, pavilhões e refúgios) ---
		{"id": "cab_elf_01", "nome": "Cabana da Mata Alta",   "raca": &"elfo", "style": "elfico", "pos": Vector2(20, -1020),    "kind": "cabin"},
		{"id": "cab_elf_02", "nome": "Casa da Margem Leste",  "raca": &"elfo", "style": "elfico", "pos": Vector2(500, -300),    "kind": "farm"},
		{"id": "cab_elf_03", "nome": "Cabana do Lago Oeste",  "raca": &"elfo", "style": "elfico", "pos": Vector2(-580, -60),    "kind": "cabin"},
		{"id": "cab_elf_04", "nome": "Refúgio da Samambaia",  "raca": &"elfo", "style": "elfico", "pos": Vector2(-820, -1380),  "kind": "cabin"},
		{"id": "cab_elf_05", "nome": "Casa dos Botânicos",    "raca": &"elfo", "style": "elfico", "pos": Vector2(-1060, -540),  "kind": "farm"},
		{"id": "cab_elf_06", "nome": "Cabana da Aurora",      "raca": &"elfo", "style": "elfico", "pos": Vector2(620, -2340),   "kind": "cabin"},
		{"id": "cab_elf_07", "nome": "Pavilhão do Orvalho",   "raca": &"elfo", "style": "elfico", "pos": Vector2(500, -1260),   "kind": "farm"},
		{"id": "cab_elf_08", "nome": "Cabana das Raízes Altas","raca": &"elfo","style": "elfico", "pos": Vector2(-1660, -2220), "kind": "cabin"},
		{"id": "cab_elf_09", "nome": "Casa do Arqueiro",      "raca": &"elfo", "style": "elfico", "pos": Vector2(-1660, -1620), "kind": "farm"},
		{"id": "cab_elf_10", "nome": "Cabana do Norte Verde", "raca": &"elfo", "style": "elfico", "pos": Vector2(-340, -2460),  "kind": "cabin"},
		{"id": "cab_elf_11", "nome": "Refúgio da Lua Prata",  "raca": &"elfo", "style": "elfico", "pos": Vector2(-1020, -2580), "kind": "cabin"},
		{"id": "cab_elf_12", "nome": "Cabana das Borboletas", "raca": &"elfo", "style": "elfico", "pos": Vector2(500, -780),    "kind": "cabin"},

		# --- Montanhas dos Anões (12 chalés de pedra, cabanas de mineradores e refúgios) ---
		{"id": "cab_ana_01", "nome": "Chalé da Encosta",      "raca": &"anao", "style": "anao",   "pos": Vector2(1340, -900),   "kind": "farm"},
		{"id": "cab_ana_02", "nome": "Cabana do Garimpeiro",  "raca": &"anao", "style": "cabana", "pos": Vector2(980, -540),    "kind": "cabin"},
		{"id": "cab_ana_03", "nome": "Casa de Pedra Alta",    "raca": &"anao", "style": "anao",   "pos": Vector2(1460, -420),   "kind": "farm"},
		{"id": "cab_ana_04", "nome": "Refúgio dos Pinheiros", "raca": &"anao", "style": "cabana", "pos": Vector2(1820, -780),   "kind": "cabin"},
		{"id": "cab_ana_05", "nome": "Chalé do Cume Leste",   "raca": &"anao", "style": "anao",   "pos": Vector2(2180, -1980),  "kind": "farm"},
		{"id": "cab_ana_06", "nome": "Cabana da Picareta",    "raca": &"anao", "style": "anao",   "pos": Vector2(1340, -1740),  "kind": "cabin"},
		{"id": "cab_ana_07", "nome": "Abrigo da Geada",       "raca": &"anao", "style": "anao",   "pos": Vector2(1580, -2220),  "kind": "cabin"},
		{"id": "cab_ana_08", "nome": "Chalé da Cordilheira",  "raca": &"anao", "style": "anao",   "pos": Vector2(980, -2340),   "kind": "farm"},
		{"id": "cab_ana_09", "nome": "Casa do Fundidor",      "raca": &"anao", "style": "anao",   "pos": Vector2(2300, -1620),  "kind": "farm"},
		{"id": "cab_ana_10", "nome": "Cabana da Mina Sul",    "raca": &"anao", "style": "cabana", "pos": Vector2(1820, -1140),  "kind": "cabin"},
		{"id": "cab_ana_11", "nome": "Casa da Margem Fria",   "raca": &"anao", "style": "anao",   "pos": Vector2(980, -180),    "kind": "cabin"},
		{"id": "cab_ana_12", "nome": "Posto do Vigia Anão",   "raca": &"anao", "style": "anao",   "pos": Vector2(1820, -1980),  "kind": "farm"},

		# --- Floresta Sombria (12 ermidas góticas, cabanas de alquimistas e casarões) ---
		{"id": "cab_som_01", "nome": "Cabana do Alquimista",  "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2300, -300),  "kind": "cabin"},
		{"id": "cab_som_02", "nome": "Ermida da Bruma",       "raca": &"sombrio", "style": "sombrio", "pos": Vector2(3140, -660),  "kind": "farm"},
		{"id": "cab_som_03", "nome": "Casa dos Corvos",       "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2540, -1140), "kind": "farm"},
		{"id": "cab_som_04", "nome": "Cabana da Costa Leste", "raca": &"sombrio", "style": "cabana",  "pos": Vector2(3500, 60),    "kind": "cabin"},
		{"id": "cab_som_05", "nome": "Casa da Fronteira",     "raca": &"sombrio", "style": "sombrio", "pos": Vector2(1700, -60),   "kind": "farm"},
		{"id": "cab_som_06", "nome": "Cabana do Véu Sul",     "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2300, 180),   "kind": "cabin"},
		{"id": "cab_som_07", "nome": "Casarão Crepuscular",   "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2180, -1020), "kind": "farm"},
		{"id": "cab_som_08", "nome": "Cabana das Orquídeas",  "raca": &"sombrio", "style": "cabana",  "pos": Vector2(2660, -780),  "kind": "cabin"},
		{"id": "cab_som_09", "nome": "Refúgio da Penumbra",   "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2540, -60),   "kind": "cabin"},
		{"id": "cab_som_10", "nome": "Casa das Sombras",      "raca": &"sombrio", "style": "sombrio", "pos": Vector2(3260, -180),  "kind": "farm"},
		{"id": "cab_som_11", "nome": "Cabana da Lua Roxa",    "raca": &"sombrio", "style": "sombrio", "pos": Vector2(3020, -1020), "kind": "cabin"},
		{"id": "cab_som_12", "nome": "Ermida do Sussurro",    "raca": &"sombrio", "style": "sombrio", "pos": Vector2(2660, -420),  "kind": "cabin"},
	]

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_entries = homesteads()

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_process_npc_queue()
	_check_timer += delta
	if _check_timer < 0.40:
		return
	_check_timer = 0.0
	var tp := Vector2(target.global_position.x, target.global_position.z)
	for entry in _entries:
		var id := String(entry["id"])
		var pos2: Vector2 = entry["pos"] as Vector2
		var d := tp.distance_to(pos2)
		if d < LOAD_RADIUS and not _active.has(id):
			_spawn_homestead(entry)
		elif d > UNLOAD_RADIUS and _active.has(id):
			_despawn_homestead(id)
	_trim_active(tp)

func _trim_active(tp: Vector2) -> void:
	while _active.size() > MAX_ACTIVE:
		var far_id := ""
		var far_d := -1.0
		for id in _active:
			var n: Node3D = _active[id]
			var d := Vector2(n.global_position.x, n.global_position.z).distance_to(tp)
			if d > far_d:
				far_d = d
				far_id = id
		if far_id == "":
			break
		_despawn_homestead(far_id)

func _despawn_homestead(id: String) -> void:
	var n: Node3D = _active.get(id)
	if n != null and is_instance_valid(n):
		n.queue_free()
	_active.erase(id)

func _spawn_homestead(entry: Dictionary) -> void:
	var pos2: Vector2 = entry["pos"] as Vector2
	var gh := world_map.get_height(pos2.x, pos2.y)
	if gh < 2.2:
		return
	var root := Node3D.new()
	root.name = "Cabana_" + String(entry["id"])
	root.position = Vector3(pos2.x, gh, pos2.y)
	add_child(root)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(entry["id"]))
	var yaw := rng.randf_range(0.0, TAU)
	var raca: StringName = entry["raca"] as StringName
	var style_id := String(entry.get("style", "cabana"))
	var kind := String(entry.get("kind", "cabin"))

	var placements: Array = []
	var colliders: Array = []
	var gfn := func(x: float, z: float) -> float:
		return world_map.get_height(root.position.x + x, root.position.z + z) - root.position.y

	var basis := Basis(Vector3.UP, yaw)
	var main_box: AABB
	if kind == "stilt":
		# Cabana de palafita elevada sobre postes + escada de acesso (pântano orc).
		var variant := 0 if rng.randf() < 0.5 else 2
		main_box = HouseFactory.build_house(placements, Vector3.ZERO, yaw, style_id, variant, colliders, gfn, 0.95)
		var dims := HouseFactory.house_dims(variant)
		var hx := float(dims.x) * HouseFactory.WALL_W * 0.5
		var hz := float(dims.y) * HouseFactory.WALL_W * 0.5
		var g_max := float(gfn.call(0.0, 0.0))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var cp := basis * Vector3(sx * hx, 0.0, sz * hz)
				g_max = maxf(g_max, float(gfn.call(cp.x, cp.z)))
				HouseFactory.place(placements, "Corner_ExteriorWide_Wood",
					Vector3(cp.x, g_max + 0.95 - 2.95, cp.z), yaw)
		var stair_p := basis * Vector3(0.0, g_max, hz + 1.0)
		HouseFactory.place(placements, "Stairs_Exterior_Straight", stair_p, yaw)
		colliders.append({"tipo": "box", "pos": basis * Vector3(0.0, g_max + 0.35, hz + 1.1), "size": Vector3(1.9, 0.7, 1.8), "rot": yaw})
	elif kind == "farm":
		# Sítio / casarão com casa principal + segunda cabana menor ou celeiro + cercado + carroça!
		var farm_vars: Array[int] = [1, 2, 3, 5]
		var main_var: int = farm_vars[rng.randi() % farm_vars.size()]
		main_box = HouseFactory.build_house(placements, Vector3.ZERO, yaw, style_id, main_var, colliders, gfn, 0.0)
		# Segunda cabana/anexo lateral
		var aux_pos := basis * Vector3(8.2, 0.0, -1.8)
		HouseFactory.build_cabin(placements, Vector3(aux_pos.x, float(gfn.call(aux_pos.x, aux_pos.z)), aux_pos.z),
			yaw - 0.35, "cabana" if style_id == "medieval" else style_id, 0, colliders, gfn, false)
		# Cerca do quintal e carroça agrícola
		var f1 := basis * Vector3(-6.2, 0.0, -5.0)
		var f2 := basis * Vector3(-6.2, 0.0, 4.6)
		var f3 := basis * Vector3(1.5, 0.0, 6.2)
		HouseFactory.build_fence(placements, f1, f2, colliders, gfn)
		HouseFactory.build_fence(placements, f2, f3, colliders, gfn)
		var wp := basis * Vector3(-3.8, 0.0, 3.8)
		var wgy := float(gfn.call(wp.x, wp.z))
		HouseFactory.place_grounded(placements, "Prop_Wagon", Vector3(wp.x, wgy + 0.03, wp.z), yaw + 0.55)
		colliders.append({"tipo": "box", "pos": Vector3(wp.x, wgy + 0.75, wp.z), "size": Vector3(2.0, 1.5, 3.8), "rot": yaw + 0.55})
	else:
		# Cabana acolhedora 4×4 ou 4×6 com varandinha, cerca rústica e caixotes.
		main_box = HouseFactory.build_cabin(placements, Vector3.ZERO, yaw, style_id, rng.randi() % 4, colliders, gfn, true)
		var f1 := basis * Vector3(-4.4, 0.0, -3.5)
		var f2 := basis * Vector3(-4.4, 0.0, 3.4)
		HouseFactory.build_fence(placements, f1, f2, colliders, gfn)
		var crp := basis * Vector3(3.6, 0.0, 2.4)
		var cgy := float(gfn.call(crp.x, crp.z))
		HouseFactory.place_grounded(placements, "Prop_Crate", Vector3(crp.x, cgy + 0.03, crp.z), yaw - 0.3)
		colliders.append({"tipo": "box", "pos": Vector3(crp.x, cgy + 0.55, crp.z), "size": Vector3(1.1, 1.1, 1.1), "rot": yaw - 0.3})

	# Caminho de pedras na entrada + lanterna noturna + vegetação de quintal
	var front_p := basis * Vector3(0.0, 0.0, 5.2)
	var fgy := float(gfn.call(front_p.x, front_p.z))
	HouseFactory.place_nature(placements, NATURE + "RockPath_Round_Wide.gltf",
		Vector3(front_p.x, fgy + 0.04, front_p.z), yaw, 1.25)

	var lan_p := basis * Vector3(2.8, 0.0, 4.4)
	var lgy := float(gfn.call(lan_p.x, lan_p.z))
	_add_lantern(root, placements, Vector3(lan_p.x, lgy, lan_p.z), _race_light(raca))

	# Fogueira acolhedora de quintal + tora-banco + fardos de feno nos sítios/fazendas.
	if kind != "stilt":
		var camp_p := basis * Vector3(-3.2, 0.0, 5.8)
		var cgy := float(gfn.call(camp_p.x, camp_p.z))
		_add_yard_campfire(root, Vector3(camp_p.x, cgy, camp_p.z), yaw, _race_light(raca), kind == "farm")

	_add_chimney_smoke(root, Vector3(0.0, main_box.end.y + 0.2, 0.0), raca)
	_batch(root, placements, raca)
	_build_colliders(root, colliders)
	_build_homestead_occluder(root, colliders)

	# Moradores NPC animados com papéis vivos (lavrador, lenhador, casal de fazendeiros)!
	var raca_str := String(raca)
	var genero := "feminino" if rng.randf() < 0.5 else "masculino"
	var cpath := SettlementData.character_path(raca_str, genero)
	if not ResourceLoader.exists(cpath):
		cpath = SettlementData.character_path(raca_str, "masculino")
	if ResourceLoader.exists(cpath):
		var np := basis * Vector3(-1.4, 0.0, 5.4)
		var main_role: StringName = &"farmer" if kind == "farm" else (&"lumberjack" if (rng.randi() % 2 == 0) else &"farmer")
		_npc_queue.append({
			"root": root, "path": cpath,
			"pos": Vector3(np.x, float(gfn.call(np.x, np.z)) + 0.8, np.z),
			"wander": 6.2, "raca": raca_str, "role": main_role,
		})
	if kind == "farm":
		var gen2 := "masculino" if genero == "feminino" else "feminino"
		var cpath2 := SettlementData.character_path(raca_str, gen2)
		if not ResourceLoader.exists(cpath2):
			cpath2 = SettlementData.character_path(raca_str, "masculino")
		if ResourceLoader.exists(cpath2):
			var np2 := basis * Vector3(3.4, 0.0, 5.2)
			_npc_queue.append({
				"root": root, "path": cpath2,
				"pos": Vector3(np2.x, float(gfn.call(np2.x, np2.z)) + 0.8, np2.z),
				"wander": 5.5, "raca": raca_str, "role": &"citizen",
			})

	var lbl := Label3D.new()
	lbl.text = String(entry["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 20
	lbl.pixel_size = 0.0075
	lbl.outline_size = 5
	lbl.modulate = _race_light(raca).lerp(Color.WHITE, 0.45)
	lbl.position = Vector3(0.0, main_box.end.y + 1.4, 0.0)
	lbl.visibility_range_end = 56.0
	root.add_child(lbl)

	_active[String(entry["id"])] = root

func _process_npc_queue() -> void:
	if _npc_queue.is_empty():
		return
	var task: Dictionary = _npc_queue.pop_front()
	var root_ref = task["root"]
	if not is_instance_valid(root_ref):
		return
	var root: Node3D = root_ref
	var npc: CharacterBody3D = load(task["path"]).instantiate()
	npc.position = task["pos"]
	npc.set_script(load("res://world/npc/wanderer.gd"))
	npc.wander_radius = float(task["wander"])
	npc.race_id = StringName(task["raca"])
	npc.is_guard = false
	npc.role = task.get("role", &"citizen")
	root.add_child(npc)

func _add_yard_campfire(root: Node3D, pos: Vector3, yaw: float, color: Color, with_hay: bool) -> void:
	var camp := Node3D.new()
	camp.position = pos
	camp.rotation.y = yaw
	root.add_child(camp)

	var stone_mat := WorldPBR.make("stone", Color("#6e6c68"), 0.90, 0.0, 0.45)
	var wood_mat := WorldPBR.make("wood", Color("#54381e"), 0.88, 0.0, 0.35)
	var fire_col := color.lerp(Color(1.0, 0.56, 0.16), 0.65)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.albedo_color = fire_col
	ember_mat.emission_enabled = true; ember_mat.emission = fire_col
	ember_mat.emission_energy_multiplier = 3.0

	for i in 6:
		var a := TAU * float(i) / 6.0
		var st := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.32, 0.22, 0.28)
		st.mesh = bm; st.material_override = stone_mat
		st.position = Vector3(cos(a) * 0.65, 0.10, sin(a) * 0.65)
		st.rotation.y = a
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		camp.add_child(st)

	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.26; sp.height = 0.36; sp.radial_segments = 6; sp.rings = 4
	orb.mesh = sp; orb.material_override = ember_mat; orb.position = Vector3(0.0, 0.22, 0.0)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	camp.add_child(orb)

	# Tora-banco ao lado da fogueira.
	var log_b := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.20; cm.bottom_radius = 0.22; cm.height = 1.65; cm.radial_segments = 7
	log_b.mesh = cm; log_b.material_override = wood_mat
	log_b.position = Vector3(0.0, 0.20, 1.45); log_b.rotation.z = PI * 0.5
	log_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	log_b.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	camp.add_child(log_b)

	# Fardos de feno dourado nos sítios/fazendas.
	if with_hay:
		var hay_mat := StandardMaterial3D.new()
		hay_mat.albedo_color = Color("#cfa242"); hay_mat.roughness = 0.94
		for hpos in [Vector3(-1.85, 0.42, -0.6), Vector3(-2.35, 0.42, 0.25), Vector3(-2.05, 1.18, -0.18)]:
			var hay := MeshInstance3D.new()
			var hcm := CylinderMesh.new(); hcm.top_radius = 0.42; hcm.bottom_radius = 0.44; hcm.height = 0.84; hcm.radial_segments = 8
			hay.mesh = hcm; hay.material_override = hay_mat
			hay.position = hpos; hay.rotation.z = PI * 0.5
			hay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hay.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			camp.add_child(hay)

	var lt := OmniLight3D.new()
	lt.light_color = fire_col; lt.light_energy = 1.6; lt.omni_range = 14.0
	lt.shadow_enabled = false; lt.distance_fade_enabled = true
	lt.distance_fade_begin = 68.0; lt.distance_fade_length = 22.0
	lt.position = Vector3(0.0, 1.05, 0.0)
	lt.set_meta("base_energy", 1.75); lt.set_meta("day_ratio", 0.30); lt.set_meta("flicker", 0.12)
	lt.add_to_group("night_light")
	camp.add_child(lt)

func _add_lantern(root: Node3D, out: Array, pos: Vector3, color: Color) -> void:
	HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood",
		Vector3(pos.x, pos.y - 0.18, pos.z), 0.0, Vector3(0.70, 0.78, 0.70))
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.16; sp.height = 0.32
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true; mat.emission = color; mat.emission_energy_multiplier = 2.8
	orb.material_override = mat
	orb.position = Vector3(pos.x, pos.y + 2.20, pos.z)
	orb.visibility_range_end = 220.0
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(orb)

	var lt := OmniLight3D.new()
	lt.light_color = color
	lt.light_energy = 1.4
	lt.omni_range = 15.0
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 75.0
	lt.distance_fade_length = 25.0
	lt.position = Vector3(pos.x, pos.y + 2.38, pos.z)
	lt.set_meta("base_energy", 1.55)
	lt.set_meta("day_ratio", 0.12)
	lt.set_meta("flicker", 0.08)
	lt.add_to_group("night_light")
	root.add_child(lt)

func _add_chimney_smoke(root: Node3D, pos: Vector3, raca: StringName) -> void:
	if _smoke_tex == null:
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		for y in 24:
			for x in 24:
				var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 12.0
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a * 0.85))
		_smoke_tex = ImageTexture.create_from_image(img)
	var smoke_col := Color(0.76, 0.78, 0.82, 0.22)
	if raca == &"draconiano":
		smoke_col = Color(0.45, 0.34, 0.30, 0.28)
	elif raca == &"sombrio":
		smoke_col = Color(0.56, 0.46, 0.68, 0.24)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.18, 1.0, 0.08)
	pm.spread = 14.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0.45, 0.20, 0.18)
	pm.scale_min = 0.7
	pm.scale_max = 2.1
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = _smoke_tex
	qm.albedo_color = smoke_col
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = qm
	var em := GPUParticles3D.new()
	em.position = pos
	em.amount = maxi(4, int(7.0 * Graphics.particle_scale))
	em.lifetime = 4.2
	em.preprocess = 1.8
	em.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(10, 12, 10))
	em.process_material = pm
	em.draw_pass_1 = quad
	root.add_child(em)

func _race_light(raca: StringName) -> Color:
	match raca:
		&"elfo": return Color(0.50, 0.96, 0.80)
		&"anao": return Color(1.0, 0.74, 0.36)
		&"orc": return Color(0.60, 0.88, 0.38)
		&"draconiano": return Color(1.0, 0.50, 0.20)
		&"sombrio": return Color(0.70, 0.38, 1.0)
		_: return Color(1.0, 0.88, 0.62)

func _batch(root: Node3D, placements: Array, biome_id: StringName) -> void:
	var groups: Dictionary = {}
	for p in placements:
		var path: String = p["path"]
		var xf: Transform3D = p["xf"]
		for part in _piece_parts(path, biome_id):
			var key := path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			groups[key]["xfs"].append(xf * (part["xf"] as Transform3D))
	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		if xfs.is_empty():
			continue
		var g_mesh: Mesh = g["mesh"] as Mesh
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g_mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] as Transform3D)
		var base_file := String(key).get_file()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = _compute_batch_aabb(xfs, g_mesh)
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = _piece_lod_range(base_file, 420.0)
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if base_file.begins_with("Window_") and not base_file.begins_with("WindowShutters") and (mm.mesh is ArrayMesh):
			var wmesh := (mm.mesh as ArrayMesh).duplicate() as ArrayMesh
			var win_col := _race_light(biome_id).lerp(Color(1.0, 0.84, 0.50), 0.45)
			var night_mats: Array = []
			for si in wmesh.get_surface_count():
				var sm := wmesh.surface_get_material(si)
				if sm is StandardMaterial3D:
					var dup_m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup_m.emission_enabled = true
					dup_m.emission = win_col
					dup_m.emission_energy_multiplier = 0.0
					wmesh.surface_set_material(si, dup_m)
					night_mats.append(dup_m)
			if not night_mats.is_empty():
				mm.mesh = wmesh
				mmi.set_meta("night_mats", night_mats)
				mmi.add_to_group("night_window")
		root.add_child(mmi)

func _piece_parts(path: String, biome_id: StringName) -> Array:
	var is_nature := path.contains("/nature_")
	var cache_key := (path + "|" + String(biome_id)) if is_nature else path
	if _parts_cache.has(cache_key):
		return _parts_cache[cache_key]
	var parts: Array = []
	var scene := AssetLoader.load_scene(path)
	if scene != null:
		var inst := scene.instantiate()
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		inst.free()
	if is_nature:
		for part in parts:
			part["mesh"] = AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, false, false, Color.WHITE, 0)
	_parts_cache[cache_key] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		parts.append({"mesh": (node as MeshInstance3D).mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

func _build_colliders(root: Node3D, colliders: Array) -> void:
	if colliders.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoCabana"
	root.add_child(body)
	for c_any in colliders:
		var c: Dictionary = c_any as Dictionary
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c["size"] as Vector3
		shape.shape = box
		shape.position = c["pos"] as Vector3
		shape.rotation = Vector3(float(c.get("pitch", 0.0)), float(c.get("rot", 0.0)), 0.0)
		body.add_child(shape)

static func _piece_lod_range(base_file: String, max_range: float) -> float:
	if base_file.begins_with("Prop_") or base_file.begins_with("RockPath") or base_file.begins_with("WindowShutters"):
		return minf(155.0, max_range)
	if base_file.begins_with("Window_") or base_file.begins_with("Door") or base_file.begins_with("Fence") \
			or base_file.begins_with("Stairs") or base_file.begins_with("Corner_Exterior_Wood"):
		return minf(285.0, max_range)
	return max_range

static func _compute_batch_aabb(xfs: Array, mesh: Mesh) -> AABB:
	var m_aabb := mesh.get_aabb() if mesh != null else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var rad := maxf(m_aabb.size.length() * 0.5, 1.5)
	var p0: Vector3 = (xfs[0] as Transform3D).origin
	var min_v := p0
	var max_v := p0
	for i in range(1, xfs.size()):
		var p: Vector3 = (xfs[i] as Transform3D).origin
		min_v.x = minf(min_v.x, p.x); min_v.y = minf(min_v.y, p.y); min_v.z = minf(min_v.z, p.z)
		max_v.x = maxf(max_v.x, p.x); max_v.y = maxf(max_v.y, p.y); max_v.z = maxf(max_v.z, p.z)
	return AABB(min_v - Vector3(rad, 1.0, rad), (max_v - min_v) + Vector3(rad * 2.0, rad * 2.2, rad * 2.0))

## Gera ArrayOccluder3D conservador (encolhido 14%) para cada cabana e casarão do mundo aberto!
func _build_homestead_occluder(root: Node3D, colliders: Array) -> void:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	const BOX_TRIS := [
		0, 1, 2, 0, 2, 3,   5, 4, 7, 5, 7, 6,
		4, 0, 3, 4, 3, 7,   1, 5, 6, 1, 6, 2,
		3, 2, 6, 3, 6, 7,   4, 5, 1, 4, 1, 0,
	]
	for c_any in colliders:
		var c: Dictionary = c_any as Dictionary
		var sz: Vector3 = c["size"] as Vector3
		if sz.y < 2.4 or maxf(sz.x, sz.z) < 3.0:
			continue
		var pos: Vector3 = c["pos"] as Vector3
		var rot := Basis.from_euler(Vector3(float(c.get("pitch", 0.0)), float(c.get("rot", 0.0)), 0.0))
		var h := sz * 0.43
		var base_v := verts.size()
		var corners := [
			Vector3(-h.x, -h.y,  h.z), Vector3( h.x, -h.y,  h.z),
			Vector3( h.x,  h.y,  h.z), Vector3(-h.x,  h.y,  h.z),
			Vector3(-h.x, -h.y, -h.z), Vector3( h.x, -h.y, -h.z),
			Vector3( h.x,  h.y, -h.z), Vector3(-h.x,  h.y, -h.z),
		]
		for k in 8:
			verts.append(pos + rot * (corners[k] as Vector3))
		for ti in BOX_TRIS:
			indices.append(base_v + int(ti))
	if verts.is_empty():
		return
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, indices)
	var oi := OccluderInstance3D.new()
	oi.name = "OclusorCabana"
	oi.occluder = occ
	oi.visible = Settings.occlusion_culling
	oi.add_to_group("world_occluder")
	root.add_child(oi)
