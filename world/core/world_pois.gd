class_name WorldPOIStreamer
extends Node3D
## Dá vida ao mundo aberto fora das cidades com streaming otimizado por distância:
## - 12 Acampamentos de Guardas (2 por reino) com torre de vigia, abrigo, tochas e patrulha
## - 18 Acampamentos de Monstros (3 por reino) com paliçada, abrigo, fogueira e Chefe + saqueadores
## - Acampamentos de viajantes com fogueiras animadas e carroças
## - Torres de vigia em ruínas em colinas estratégicas
## - Santuários antigos com efeitos arcanos 3D
## - 4 Covis de Monstros Antigos (chefes mundiais com drop lendário 60%)
## - Postes de lanterna ao longo das 6 estradas continentais
## - Bando leve de pássaros planando no céu (1 único MultiMesh = 1 draw call)

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")
const StoneGolemBossScript := preload("res://world/npc/stone_golem_boss.gd")
const RealmSubBossScript := preload("res://world/npc/realm_subboss.gd")
const AncientDragonBossScript := preload("res://world/npc/ancient_dragon_boss.gd")

var world_map: WorldMap
var target: Node3D
## Mantido abaixo do raio de colisão do terreno (420 m) para guardas/monstros nunca caírem no vazio.
var load_radius := 360.0
var unload_radius := 460.0
var max_active := 10

var _pois: Array[Dictionary] = []
var _active: Dictionary = {}   # id -> Node3D
var _parts_cache: Dictionary = {}
var _npc_queue: Array[Dictionary] = []
var _windmill_blades: Array[Node3D] = []
var _check_t := 0.0

## Catálogo estático dos 12 Acampamentos de Guardas (2 por reino).
static func guard_camps() -> Array[Dictionary]:
	return [
		{"id": "guarda_real_1",    "nome": "Posto da Guarda Real",   "raca": &"humano",     "pos": Vector2(-2340, 260)},
		{"id": "guarda_sul_1",     "nome": "Guarnição da Ponte Sul", "raca": &"humano",     "pos": Vector2(-760, 1500)},
		{"id": "guarda_orc_1",     "nome": "Vigília do Pântano",     "raca": &"orc",        "pos": Vector2(-2540, -120)},
		{"id": "guarda_orc_2",     "nome": "Guarda das Palafitas",   "raca": &"orc",        "pos": Vector2(-3340, -760)},
		{"id": "guarda_elfo_1",    "nome": "Posto dos Arqueiros",    "raca": &"elfo",       "pos": Vector2(-540, -1760)},
		{"id": "guarda_elfo_2",    "nome": "Vigília das Folhas",     "raca": &"elfo",       "pos": Vector2(-1180, -2420)},
		{"id": "guarda_anao_1",    "nome": "Posto da Serra",         "raca": &"anao",       "pos": Vector2(1580, -1820)},
		{"id": "guarda_anao_2",    "nome": "Guarnição de Ferro",     "raca": &"anao",       "pos": Vector2(820, -640)},
		{"id": "guarda_sombrio_1", "nome": "Sentinela do Véu",       "raca": &"sombrio",    "pos": Vector2(3060, -1580)},
		{"id": "guarda_sombrio_2", "nome": "Posto do Crepúsculo",    "raca": &"sombrio",    "pos": Vector2(2520, -760)},
		{"id": "guarda_draco_1",   "nome": "Guarnição das Cinzas",   "raca": &"draconiano", "pos": Vector2(1920, 2240)},
		{"id": "guarda_draco_2",   "nome": "Posto da Chama",         "raca": &"draconiano", "pos": Vector2(2820, 1520)},
	]

## Catálogo estático dos 18 Acampamentos de Monstros (3 por reino).
static func monster_camps() -> Array[Dictionary]:
	return [
		{"id": "mcamp_hum_1",   "nome": "Covil dos Saqueadores",     "raca": &"humano",     "pos": Vector2(-2840, 1880)},
		{"id": "mcamp_hum_2",   "nome": "Acampamento Puglin Norte",  "raca": &"humano",     "pos": Vector2(-1940, 560)},
		{"id": "mcamp_hum_3",   "nome": "Toca da Colina Verde",      "raca": &"humano",     "pos": Vector2(-1120, 880)},
		{"id": "mcamp_orc_1",   "nome": "Acampamento Brejo Negro",   "raca": &"orc",        "pos": Vector2(-1880, -1480)},
		{"id": "mcamp_orc_2",   "nome": "Covil dos Brutos",          "raca": &"orc",        "pos": Vector2(-3480, -340)},
		{"id": "mcamp_orc_3",   "nome": "Clã do Lodo",               "raca": &"orc",        "pos": Vector2(-2280, -1980)},
		{"id": "mcamp_elfo_1",  "nome": "Covil dos Diabretes",       "raca": &"elfo",       "pos": Vector2(-1620, -1980)},
		{"id": "mcamp_elfo_2",  "nome": "Acampamento Corrompido",    "raca": &"elfo",       "pos": Vector2(240, -2180)},
		{"id": "mcamp_elfo_3",  "nome": "Bosque Sombreado",          "raca": &"elfo",       "pos": Vector2(-860, -1040)},
		{"id": "mcamp_anao_1",  "nome": "Covil da Pedreira",         "raca": &"anao",       "pos": Vector2(780, -2160)},
		{"id": "mcamp_anao_2",  "nome": "Acampamento da Serra",      "raca": &"anao",       "pos": Vector2(1660, -1120)},
		{"id": "mcamp_anao_3",  "nome": "Fenda dos Brutos",          "raca": &"anao",       "pos": Vector2(2220, -2140)},
		{"id": "mcamp_somb_1",  "nome": "Acampamento do Eclipse",    "raca": &"sombrio",    "pos": Vector2(3320, -780)},
		{"id": "mcamp_somb_2",  "nome": "Altar dos Espectros",       "raca": &"sombrio",    "pos": Vector2(2420, -240)},
		{"id": "mcamp_somb_3",  "nome": "Covil da Sombra",           "raca": &"sombrio",    "pos": Vector2(3280, 120)},
		{"id": "mcamp_draco_1", "nome": "Acampamento de Brasas",     "raca": &"draconiano", "pos": Vector2(1340, 2320)},
		{"id": "mcamp_draco_2", "nome": "Covil Vulcânico",           "raca": &"draconiano", "pos": Vector2(2040, 1340)},
		{"id": "mcamp_draco_3", "nome": "Fornalha dos Diabretes",    "raca": &"draconiano", "pos": Vector2(3460, 1180)},
	]

## Catálogo estático dos 6 Acampamentos de Viajantes ao longo das estradas.
static func traveler_camps() -> Array[Dictionary]:
	return [
		{"id": "camp_real_1",  "nome": "Acampamento da Estrada Real", "raca": &"humano",     "pos": Vector2(-2850, 820)},
		{"id": "camp_real_2",  "nome": "Pouso dos Mercadores",        "raca": &"humano",     "pos": Vector2(-1480, 20)},
		{"id": "camp_sul_1",   "nome": "Parada da Fronteira Sul",     "raca": &"humano",     "pos": Vector2(-1250, 1590)},
		{"id": "camp_elfo_1",  "nome": "Acampamento dos Batedores",   "raca": &"elfo",       "pos": Vector2(-340, -1350)},
		{"id": "camp_anao_1",  "nome": "Posto da Caravana Anã",       "raca": &"anao",       "pos": Vector2(1180, -1120)},
		{"id": "camp_cinza_1", "nome": "Refúgio das Cinzas",          "raca": &"draconiano", "pos": Vector2(1380, 1460)},
	]

## Catálogo estático das 6 Torres de Vigia / Ruínas estratégicas.
static func ruin_towers() -> Array[Dictionary]:
	return [
		{"id": "ruin_humano_1",  "nome": "Torre do Mirante",     "raca": &"humano",  "pos": Vector2(-2150, 950)},
		{"id": "ruin_humano_2",  "nome": "Atalaia do Sul",       "raca": &"humano",  "pos": Vector2(-2050, 1780)},
		{"id": "ruin_orc_1",     "nome": "Ruína do Brejo",       "raca": &"orc",     "pos": Vector2(-2250, -920)},
		{"id": "ruin_elfo_1",    "nome": "Torre Musgosa",        "raca": &"elfo",    "pos": Vector2(-1180, -1720)},
		{"id": "ruin_anao_1",    "nome": "Bastião da Serra",     "raca": &"anao",    "pos": Vector2(2180, -1480)},
		{"id": "ruin_sombrio_1", "nome": "Torre do Crepúsculo",  "raca": &"sombrio", "pos": Vector2(2980, -760)},
	]

## Catálogo estático dos 6 Santuários Antigos.
static func shrines() -> Array[Dictionary]:
	return [
		{"id": "shrine_lago_n",  "nome": "Santuário das Águas",    "raca": &"elfo",       "pos": Vector2(30, -640)},
		{"id": "shrine_humano",  "nome": "Altar da Alvorada",      "raca": &"humano",     "pos": Vector2(-3580, 820)},
		{"id": "shrine_elfo",    "nome": "Círculo da Árvore-Mãe",  "raca": &"elfo",       "pos": Vector2(-220, -2520)},
		{"id": "shrine_anao",    "nome": "Pedra Rúnica Antiga",    "raca": &"anao",       "pos": Vector2(1280, -2420)},
		{"id": "shrine_sombrio", "nome": "Obelisco do Véu",        "raca": &"sombrio",    "pos": Vector2(3620, -680)},
		{"id": "shrine_draco",   "nome": "Altar da Chama",         "raca": &"draconiano", "pos": Vector2(2520, 1380)},
	]

## Catálogo estático dos 4 Covis de Monstros Antigos (World Bosses).
## Desativados a pedido: os Monstros Antigos não são mais colocados no mapa.
## O catálogo abaixo fica preservado para reativação futura.
const ANCIENT_BOSSES_ENABLED := false

static func ancient_bosses() -> Array[Dictionary]:
	if not ANCIENT_BOSSES_ENABLED:
		return []
	return [
		{
			"id": "boss_1", "tipo": "boss_antigo", "pos": Vector2(2850, 2080), "raca": &"draconiano",
			"nome": "Guardião das Cinzas", "ancient_id": "monstro_antigo_1",
			"species": "Imp", "variant": 3, "level": 30, "scale": 1.85, "xp": 350,
		},
		{
			"id": "boss_2", "tipo": "boss_antigo", "pos": Vector2(3620, -1720), "raca": &"sombrio",
			"nome": "Senhor do Véu", "ancient_id": "monstro_antigo_2",
			"species": "Imp", "variant": 1, "level": 28, "scale": 1.85, "xp": 320,
		},
		{
			"id": "boss_3", "tipo": "boss_antigo", "pos": Vector2(1420, -2520), "raca": &"anao",
			"nome": "Titã da Serra", "ancient_id": "monstro_antigo_3",
			"species": "Puglin", "variant": 3, "level": 26, "scale": 1.95, "xp": 290,
		},
		{
			"id": "boss_4", "tipo": "boss_antigo", "pos": Vector2(-3520, -1480), "raca": &"orc",
			"nome": "Devastador do Pântano", "ancient_id": "monstro_antigo_4",
			"species": "Puglin", "variant": 2, "level": 24, "scale": 1.95, "xp": 260,
		},
	]

## Catálogo estático dos 6 Sub-Chefes Regionais (1 por reino, todos com 2 fases únicas).
static func sub_bosses() -> Array[Dictionary]:
	return [
		{
			"id": "subboss_golem_planicies", "tipo": "sub_chefe_golem", "arch": "golem",
			"pos": Vector2(-2650, 1120), "raca": &"humano",
			"nome": "Colosso de Pedra", "arena_nome": "Cratera do Colosso",
			"level": 14, "xp": 280, "gold": 180,
		},
		{
			"id": "subboss_hidra_orc", "tipo": "sub_chefe_reino", "arch": "hydra",
			"pos": Vector2(-2580, -1420), "raca": &"orc",
			"nome": "Hidra do Brejo", "arena_nome": "Poço da Hidra",
			"level": 16, "xp": 320, "gold": 210,
		},
		{
			"id": "subboss_ent_elfo", "tipo": "sub_chefe_reino", "arch": "ent",
			"pos": Vector2(-1080, -2060), "raca": &"elfo",
			"nome": "Ent Ancião", "arena_nome": "Bosque das Raízes",
			"level": 18, "xp": 360, "gold": 240,
		},
		{
			"id": "subboss_automato_anao", "tipo": "sub_chefe_reino", "arch": "automaton",
			"pos": Vector2(1740, -1580), "raca": &"anao",
			"nome": "Autômato de Forja", "arena_nome": "Forja Esquecida",
			"level": 20, "xp": 410, "gold": 280,
		},
		{
			"id": "subboss_eclipse_sombrio", "tipo": "sub_chefe_reino", "arch": "eclipse",
			"pos": Vector2(2760, -1080), "raca": &"sombrio",
			"nome": "Cavaleiro do Eclipse", "arena_nome": "Altar do Eclipse",
			"level": 22, "xp": 460, "gold": 320,
		},
		{
			"id": "subboss_wyvern_draco", "tipo": "sub_chefe_reino", "arch": "wyvern",
			"pos": Vector2(2480, 1780), "raca": &"draconiano",
			"nome": "Wyvern Ancião", "arena_nome": "Ninho de Cinzas",
			"level": 25, "xp": 540, "gold": 380,
		},
	]

## Chefe Final Épico de 3 Fases no platô da Ilha Central do Lago Aethra.
static func final_boss() -> Dictionary:
	return {
		"id": "chefe_final_dragao", "tipo": "dragao_ancestral",
		"pos": Vector2(-16.0, -172.0), "raca": &"humano",
		"nome": "Dragão Ancestral de Aethra", "arena_nome": "Altar do Dragão Ancestral",
		"level": 32, "xp": 900, "gold": 750,
	}

## Catálogo estático dos 3 Moinhos de Vento + Campos de Trigo nas planícies humanas.
static func windmills() -> Array[Dictionary]:
	return [
		{"id": "moinho_asmeridios", "nome": "Moinho das Planícies", "raca": &"humano", "pos": Vector2(-3020, 1290)},
		{"id": "moinho_trigo",      "nome": "Moinho do Trigo",      "raca": &"humano", "pos": Vector2(-2520, 440)},
		{"id": "moinho_sul",        "nome": "Grande Moinho do Sul", "raca": &"humano", "pos": Vector2(-2350, 1790)},
	]

## Catálogo estático das 8 Placas de Sinalização nos cruzamentos das estradas continentais.
static func road_signposts() -> Array[Dictionary]:
	return [
		{"id": "sign_asmeridios", "pos": Vector2(-3060, 1340), "yaw": 0.4,  "text": "← Asmeridios  ·  ↑ Campos de Trigo\n→ Cratera do Colosso"},
		{"id": "sign_trigo",      "pos": Vector2(-2580, 360),  "yaw": 0.0,  "text": "↑ Pântano de Oritio  ·  → Lago Aethra\n↓ Asmeridios"},
		{"id": "sign_sul",        "pos": Vector2(-1820, 1540), "yaw": 0.2,  "text": "← Asmeridios  ·  ↑ Aldeia do Riacho\n→ Ponte Real do Sul"},
		{"id": "sign_lago_w",     "pos": Vector2(-480, -140),  "yaw": 0.0,  "text": "← Estrada Real (Asmeridios)\n✦ Cais Oeste · Lago Central"},
		{"id": "sign_elfo",       "pos": Vector2(-520, -1620), "yaw": -0.2, "text": "↑ Elysiania (Yggdrasil)\n↓ Lago Central · ← Bosque das Raízes"},
		{"id": "sign_norte",      "pos": Vector2(-710, -2060), "yaw": 0.1,  "text": "← Pântano Orc  ·  ✦ Elysiania\n→ Monte Eldros"},
		{"id": "sign_eldros",     "pos": Vector2(1520, -1620), "yaw": 0.3,  "text": "↑ Eldros  ·  → Forja Esquecida\n↓ Lago Leste"},
		{"id": "sign_cinzas",     "pos": Vector2(1620, 1780),  "yaw": -0.3, "text": "← Lago Sul  ·  → Forte de Ragnar\n→ Ninho de Cinzas"},
	]

## Bando de pássaros em 1 único MultiMeshInstance3D.
var _birds_mmi: MultiMeshInstance3D
var _birds_data: Array[Dictionary] = []
var _bird_time := 0.0

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_build_poi_catalog()
	_build_road_lantern_pois()
	_build_sky_birds()

func _build_poi_catalog() -> void:
	# 12 Acampamentos de Guardas (2 por reino, guardando estradas e fronteiras).
	for gc in guard_camps():
		_add_poi(String(gc["id"]), "acampamento_guardas", gc["pos"], gc["raca"], String(gc["nome"]))

	# 18 Acampamentos de Monstros (3 por reino, com paliçada, saqueadores e Chefe).
	for mc in monster_camps():
		_add_poi(String(mc["id"]), "acampamento_monstros", mc["pos"], mc["raca"], String(mc["nome"]))

	# 6 Acampamentos de viajantes ao longo das estradas continentais.
	for tc in traveler_camps():
		_add_poi(String(tc["id"]), "acampamento", tc["pos"], tc["raca"], String(tc["nome"]))

	# 6 Torres de vigia / ruínas em colinas estratégicas com patrulhas.
	for rt in ruin_towers():
		_add_poi(String(rt["id"]), "torre_ruina", rt["pos"], rt["raca"], String(rt["nome"]))

	# 6 Santuários antigos com efeitos arcanos 3D.
	for sh in shrines():
		_add_poi(String(sh["id"]), "santuario", sh["pos"], sh["raca"], String(sh["nome"]))

	# 4 Covis de Monstros Antigos (World Bosses ligados a RewardService.ANCIENT_MONSTERS).
	for boss in ancient_bosses():
		_pois.append(boss.duplicate())

	# Sub-Chefes Regionais (1 por reino, todos com 2 fases).
	for sb in sub_bosses():
		_pois.append(sb.duplicate())

	# Chefe Final Épico (Dragão Ancestral de 3 Fases na Ilha Central).
	_pois.append(final_boss().duplicate())

	# Moinhos de Vento giratórios + Campos de Trigo nas planícies humanas.
	for wm in windmills():
		_add_poi(String(wm["id"]), "moinho", wm["pos"], wm["raca"], String(wm["nome"]))

	# Placas de sinalização nos cruzamentos das estradas.
	for sg in road_signposts():
		var d := sg.duplicate()
		d["tipo"] = "placa"
		d["raca"] = &"humano"
		d["nome"] = "Placa"
		_pois.append(d)

func _add_poi(id: String, tipo: String, pos: Vector2, raca: StringName, nome: String) -> void:
	_pois.append({"id": id, "tipo": tipo, "pos": pos, "raca": raca, "nome": nome})

## Agrupa postes de lanterna ao longo das 6 estradas em lotes regionais para streaming leve.
func _build_road_lantern_pois() -> void:
	var idx := 0
	for road in world_map.roads:
		var pts: PackedVector2Array = road["pontos"]
		var batch_pts: Array[Dictionary] = []
		var accum := 0.0
		var next_lamp := 180.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var seg_len := a.distance_to(b)
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			var d := 0.0
			while accum + d < next_lamp and d < seg_len:
				d = minf(next_lamp - accum, seg_len)
				if accum + d >= next_lamp - 0.1:
					var p := a + dir * d + side * 4.8
					if not world_map.is_in_settlement(p.x, p.y) and world_map.get_height(p.x, p.y) > 2.5:
						batch_pts.append({"pos": p})
					next_lamp += 230.0
			accum += seg_len
		# Quebra cada estrada em blocos de 4 lanternas para streaming local.
		var chunk_i := 0
		while chunk_i < batch_pts.size():
			var slice: Array = []
			var avg := Vector2.ZERO
			var end_i := mini(chunk_i + 4, batch_pts.size())
			for k in range(chunk_i, end_i):
				var bp: Vector2 = batch_pts[k]["pos"]
				slice.append(bp)
				avg += bp
			avg /= float(maxi(slice.size(), 1))
			_pois.append({
				"id": "lamps_%d" % idx, "tipo": "lanternas", "pos": avg,
				"raca": &"humano", "nome": "Estrada", "lamps": slice,
			})
			idx += 1
			chunk_i = end_i

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_update_birds(delta)
	_update_windmills(delta)
	_process_npc_queue()
	_check_t += delta
	if _check_t < 0.45:
		return
	_check_t = 0.0
	var tp := Vector2(target.global_position.x, target.global_position.z)
	for poi in _pois:
		var id: String = String(poi["id"])
		var p: Vector2 = poi["pos"]
		var d := tp.distance_to(p)
		if d < load_radius and not _active.has(id):
			_spawn_poi(poi)
		elif d > unload_radius and _active.has(id):
			_despawn_poi(id)
	_trim_active(tp)

func _trim_active(tp: Vector2) -> void:
	while _active.size() > max_active:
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
		_despawn_poi(far_id)

func _despawn_poi(id: String) -> void:
	var n: Node3D = _active.get(id)
	if n != null and is_instance_valid(n):
		n.queue_free()
	_active.erase(id)

func _spawn_poi(poi: Dictionary) -> void:
	var p2: Vector2 = poi["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	if gh < 2.2 and String(poi["tipo"]) != "lanternas":
		return
	var root := Node3D.new()
	root.name = "POI_" + String(poi["id"])
	root.position = Vector3(p2.x, gh, p2.y)
	add_child(root)

	var placements: Array = []
	var colliders: Array = []
	var gfn := func(x: float, z: float) -> float:
		return world_map.get_height(root.position.x + x, root.position.z + z) - root.position.y

	var tipo: String = String(poi["tipo"])
	match tipo:
		"acampamento":
			_build_camp(root, placements, colliders, gfn, poi)
		"acampamento_guardas":
			_build_guard_camp(root, placements, colliders, gfn, poi)
		"acampamento_monstros":
			_build_monster_camp(root, placements, colliders, gfn, poi)
		"torre_ruina":
			_build_ruin_tower(root, placements, colliders, gfn, poi)
		"santuario":
			_build_shrine(root, placements, colliders, gfn, poi)
		"boss_antigo":
			_build_ancient_lair(root, placements, colliders, gfn, poi)
		"sub_chefe_golem":
			_build_golem_arena(root, placements, colliders, gfn, poi)
		"sub_chefe_reino":
			_build_realm_subboss_arena(root, placements, colliders, gfn, poi)
		"dragao_ancestral":
			_build_dragon_arena(root, placements, colliders, gfn, poi)
		"moinho":
			_build_windmill(root, placements, colliders, gfn, poi)
		"placa":
			_build_signpost(root, gfn, poi)
		"lanternas":
			_build_lantern_group(root, placements, poi["lamps"])

	_batch(root, placements)
	_add_colliders(root, colliders)
	_active[String(poi["id"])] = root

# --- Construtores de cada tipo de POI -----------------------------------------

func _build_camp(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Carroça, caixas, cerca e fogueira quente ao lado da estrada.
	var g0: float = float(gfn.call(0.0, 0.0))
	_campfire(root, Vector3(0.0, g0, 0.0), Color(1.0, 0.55, 0.18))
	HouseFactory.place_grounded(out, "Prop_Wagon", Vector3(4.2, float(gfn.call(4.2, -2.5)), -2.5), 0.7)
	cols.append({"pos": Vector3(4.2, float(gfn.call(4.2, -2.5)) + 0.75, -2.5), "size": Vector3(2.0, 1.5, 3.8), "rot": 0.7})
	for off in [Vector2(-3.0, 2.2), Vector2(-4.1, 1.6), Vector2(2.6, 3.2)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x * 0.4)
		cols.append({"pos": Vector3(off.x, gy + 0.55, off.y), "size": Vector3(1.1, 1.1, 1.1), "rot": off.x * 0.4})
	HouseFactory.build_fence(out, Vector3(-5.5, 0.0, -4.5), Vector3(1.5, 0.0, -5.5), cols, gfn)
	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 3.2, 0.0), Color(1.0, 0.92, 0.72))

## Abrigo de madeira 4×2 m com teto apoiado nos 4 postes (usado em acampamentos).
func _build_shelter(out: Array, cols: Array, gfn: Callable, center: Vector2, rot: float) -> void:
	var basis := Basis(Vector3.UP, rot)
	var gy := float(gfn.call(center.x, center.y))
	for sx in [-1.0, 1.0]:
		var fp := Vector3(center.x, gy + 0.05, center.y) + basis * Vector3(sx, 0.0, 0.0)
		HouseFactory.place(out, "Floor_WoodDark", fp, rot)
		# Roof_Wooden_2x1_Middle tem y nativo +0,92..+1,06 -> colocado em gy + 1,55 apoia exatamente nos postes (gy + 2,55).
		var rp := Vector3(center.x, gy + 1.55, center.y) + basis * Vector3(sx, 0.0, 0.0)
		HouseFactory.place(out, "Roof_Wooden_2x1_Middle", rp, rot)
	for px in [-1.85, 1.85]:
		for pz in [-0.85, 0.85]:
			var pp := Vector3(center.x, gy - 0.15, center.y) + basis * Vector3(px, 0.0, pz)
			HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood", pp, rot, Vector3(0.9, 0.90, 0.9))
	# Parede traseira de apoio ao abrigo.
	var bp1 := Vector3(center.x, gy, center.y) + basis * Vector3(-1.8, 0.0, -0.95)
	var bp2 := Vector3(center.x, gy, center.y) + basis * Vector3(1.8, 0.0, -0.95)
	HouseFactory.build_fence(out, bp1, bp2, cols, gfn)
	cols.append({"pos": Vector3(center.x, gy + 1.3, center.y), "size": Vector3(4.0, 2.6, 2.0), "rot": rot})

func _camp_torch(root: Node3D, out: Array, x: float, z: float, gy: float, color: Color) -> void:
	HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood",
		Vector3(x, gy - 0.20, z), 0.0, Vector3(0.75, 0.80, 0.75))
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.16
	sp.height = 0.32
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.6
	orb.material_override = mat
	orb.position = Vector3(x, gy + 2.26, z)
	orb.visibility_range_end = 180.0
	root.add_child(orb)
	_make_light(root, Vector3(x, gy + 2.4, z), color, 1.2, 14.0)

## Acampamento de Guardas: guarita de vigia, abrigo, carroça de suprimentos, tochas e esquadrão vivo.
func _build_guard_camp(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var raca: StringName = poi["raca"]
	var style := "sombrio" if raca == &"sombrio" else ("rustico" if raca == &"orc" else "medieval")
	var g0: float = float(gfn.call(0.0, 0.0))
	var torch_col := Color(0.55, 0.92, 0.82) if raca == &"elfo" else (
		Color(0.72, 0.45, 1.0) if raca == &"sombrio" else Color(1.0, 0.78, 0.38))

	# Fogueira central + 2 tochas flanqueando a entrada do posto.
	_campfire(root, Vector3(0.0, g0, 0.0), Color(1.0, 0.60, 0.22))
	_camp_torch(root, out, -4.2, 5.2, float(gfn.call(-4.2, 5.2)), torch_col)
	_camp_torch(root, out, 4.2, 5.2, float(gfn.call(4.2, 5.2)), torch_col)

	# Torre de vigia compacta (1 andar) + abrigo de madeira da guarnição.
	HouseFactory._tower(out, Vector3(-5.2, 0.0, -4.8), style, gfn, 1, cols, 0.0)
	_build_shelter(out, cols, gfn, Vector2(4.4, -4.6), -0.25)

	# Carroça de suprimentos e caixas empilhadas.
	var wy: float = float(gfn.call(5.6, 1.8))
	HouseFactory.place_grounded(out, "Prop_Wagon", Vector3(5.6, wy, 1.8), 1.15)
	cols.append({"pos": Vector3(5.6, wy + 0.75, 1.8), "size": Vector3(2.0, 1.5, 3.8), "rot": 1.15})
	for off in [Vector2(-4.4, 1.4), Vector2(-5.4, 0.6), Vector2(2.8, -1.6)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x * 0.35)
		cols.append({"pos": Vector3(off.x, gy + 0.55, off.y), "size": Vector3(1.1, 1.1, 1.1), "rot": off.x * 0.35})

	# Barricadas laterais de madeira deixando a entrada aberta à frente (+Z).
	HouseFactory.build_fence(out, Vector3(-7.5, 0.0, -1.5), Vector3(-5.2, 0.0, 4.8), cols, gfn)
	HouseFactory.build_fence(out, Vector3(7.5, 0.0, -1.5), Vector3(5.2, 0.0, 4.8), cols, gfn)
	HouseFactory.build_fence(out, Vector3(-2.6, 0.0, -7.2), Vector3(2.6, 0.0, -7.2), cols, gfn)

	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 4.4, 0.0), Color(0.68, 0.88, 1.0))

	# Esquadrão de 3 guardas da raça do reino (2 sentinelas na entrada + 1 oficial em ronda).
	var raca_str := String(raca)
	var guard_specs := [
		{"pos": Vector2(-3.0, 5.2), "guard": true,  "wander": 0.0, "facing": 0.0,  "genero": "masculino"},
		{"pos": Vector2(3.0, 5.2),  "guard": true,  "wander": 0.0, "facing": 0.0,  "genero": "feminino"},
		{"pos": Vector2(0.4, 2.2),  "guard": false, "wander": 5.5, "facing": 0.4,  "genero": "masculino"},
	]
	for gs in guard_specs:
		var path := SettlementData.character_path(raca_str, String(gs["genero"]))
		if not ResourceLoader.exists(path):
			path = SettlementData.character_path(raca_str, "masculino")
		if not ResourceLoader.exists(path):
			continue
		var gp: Vector2 = gs["pos"]
		_npc_queue.append({
			"root": root, "path": path,
			"pos": Vector3(gp.x, float(gfn.call(gp.x, gp.y)) + 1.0, gp.y),
			"wander": float(gs["wander"]), "raca": raca_str,
			"guard": bool(gs["guard"]), "facing": float(gs["facing"]),
		})

## Arquétipos dos acampamentos de monstros por reino.
const MONSTER_CAMP_ARCHETYPES := {
	&"humano":     {"species": "Puglin", "raider": "Puglin Saqueador",   "boss": "Chefe Saqueador",    "variant": 1, "lv": 4,  "xp": 45,  "fire": Color(1.0, 0.45, 0.14)},
	&"orc":        {"species": "Puglin", "raider": "Bruto do Brejo",     "boss": "Chefe do Pântano",   "variant": 2, "lv": 8,  "xp": 65,  "fire": Color(0.55, 0.95, 0.25)},
	&"elfo":       {"species": "Imp",    "raider": "Diabrete Silvestre", "boss": "Ancião Corrompido",  "variant": 2, "lv": 12, "xp": 85,  "fire": Color(0.35, 0.95, 0.65)},
	&"anao":       {"species": "Puglin", "raider": "Saqueador da Serra", "boss": "Titã das Pedras",    "variant": 3, "lv": 16, "xp": 105, "fire": Color(1.0, 0.52, 0.16)},
	&"sombrio":    {"species": "Imp",    "raider": "Espectro do Véu",    "boss": "Arauto do Eclipse",  "variant": 1, "lv": 20, "xp": 130, "fire": Color(0.75, 0.35, 1.0)},
	&"draconiano": {"species": "Imp",    "raider": "Diabrete de Magma",  "boss": "Senhor das Brasas",  "variant": 3, "lv": 24, "xp": 155, "fire": Color(1.0, 0.32, 0.10)},
}

## Acampamento de Monstros: fogueira ritual, paliçada rústica, abrigo improvisado, saque e Chefe + bando.
func _build_monster_camp(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var raca: StringName = poi["raca"]
	var arch: Dictionary = MONSTER_CAMP_ARCHETYPES.get(raca, MONSTER_CAMP_ARCHETYPES[&"humano"])
	var fire_col: Color = arch["fire"]
	var g0: float = float(gfn.call(0.0, 0.0))

	# Fogueira central cercada por pedras + totem de chaminé rústica atrás.
	_campfire(root, Vector3(0.0, g0, 0.0), fire_col)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var rx := cos(a) * 1.15
		var rz := sin(a) * 1.15
		HouseFactory.place_grounded(out, "Prop_Brick1" if i % 2 == 0 else "Prop_Brick2",
			Vector3(rx, float(gfn.call(rx, rz)), rz), a)
	var ty := float(gfn.call(0.0, -3.6))
	HouseFactory.place_grounded(out, "Prop_Chimney", Vector3(0.0, ty, -3.6), 0.2)
	cols.append({"pos": Vector3(0.0, ty + 1.2, -3.6), "size": Vector3(1.1, 2.4, 1.1), "rot": 0.2})

	# Abrigo improvisado + carroça saqueada e caixotes espalhados.
	_build_shelter(out, cols, gfn, Vector2(-4.8, -3.4), 0.45)
	var wy := float(gfn.call(5.2, -2.0))
	HouseFactory.place_grounded(out, "Prop_Wagon", Vector3(5.2, wy, -2.0), -0.85)
	cols.append({"pos": Vector3(5.2, wy + 0.75, -2.0), "size": Vector3(2.0, 1.5, 3.8), "rot": -0.85})
	for off in [Vector2(-3.2, 2.8), Vector2(3.4, 2.6), Vector2(4.4, 1.8), Vector2(-1.8, -4.6)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x * 0.7)
		cols.append({"pos": Vector3(off.x, gy + 0.55, off.y), "size": Vector3(1.1, 1.1, 1.1), "rot": off.x * 0.7})

	# Paliçada semicircular e estacas rústicas fechando a retaguarda do acampamento.
	HouseFactory.build_fence(out, Vector3(-7.6, 0.0, 1.5), Vector3(-6.2, 0.0, -5.8), cols, gfn)
	HouseFactory.build_fence(out, Vector3(-6.2, 0.0, -5.8), Vector3(0.0, 0.0, -7.8), cols, gfn)
	HouseFactory.build_fence(out, Vector3(0.0, 0.0, -7.8), Vector3(6.4, 0.0, -5.6), cols, gfn)
	HouseFactory.build_fence(out, Vector3(6.4, 0.0, -5.6), Vector3(7.6, 0.0, 1.5), cols, gfn)
	for i in 7:
		var a := lerpf(-PI * 0.88, -PI * 0.12, float(i) / 6.0)
		var sx := cos(a) * 8.4
		var sz := sin(a) * 8.4
		HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood",
			Vector3(sx, float(gfn.call(sx, sz)) - 0.35, sz), a, Vector3(0.85, 0.95, 0.85))

	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 3.8, 0.0), Color(1.0, 0.56, 0.42))

	# Guarnição de monstros: 1 Chefe maior ao lado da fogueira + 3 saqueadores ao redor.
	var species := String(arch["species"])
	var variant := int(arch["variant"])
	var base_lv := int(arch["lv"])
	var base_xp := int(arch["xp"])
	var boss := WorldMonsterScript.new()
	boss.position = Vector3(0.0, float(gfn.call(0.0, 2.2)) + 0.3, 2.2)
	boss.setup_monster(species, String(arch["boss"]), variant, base_lv + 3, world_map, base_xp + 45, 1.32)
	root.add_child(boss)

	var raider_offs := [Vector2(-4.2, 4.2), Vector2(4.2, 4.2), Vector2(-3.4, -0.6)]
	var alt_species := "Imp" if species == "Puglin" else "Puglin"
	for i in raider_offs.size():
		var ro: Vector2 = raider_offs[i]
		var m := WorldMonsterScript.new()
		m.position = Vector3(ro.x, float(gfn.call(ro.x, ro.y)) + 0.3, ro.y)
		var sp_i := alt_species if i == 2 else species
		m.setup_monster(sp_i, String(arch["raider"]), variant, base_lv + (i % 2), world_map, base_xp, 1.0 + 0.06 * float(i))
		root.add_child(m)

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
	npc.race_id = String(task["raca"])
	npc.is_guard = bool(task.get("guard", false))
	npc.guard_facing = float(task.get("facing", 0.0))
	root.add_child(npc)

func _build_ruin_tower(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var raca: StringName = poi["raca"]
	var style := "sombrio" if raca == &"sombrio" else ("rustico" if raca == &"orc" else "medieval")
	HouseFactory._tower(out, Vector3.ZERO, style, gfn, 2, cols, 0.35)
	for off in [Vector2(4.2, 2.0), Vector2(-3.8, 3.1)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x)
	_campfire(root, Vector3(0.0, float(gfn.call(0.0, 4.8)), 4.8), Color(1.0, 0.62, 0.25))
	# Patrulha de 2 monstros guardando a torre em ruínas.
	var species := "Imp" if (raca == &"elfo" or raca == &"sombrio" or raca == &"draconiano") else "Puglin"
	var variant := 3 if raca == &"anao" else (2 if (raca == &"orc" or raca == &"elfo") else 1)
	var lv := 6 if raca == &"humano" else (10 if raca == &"orc" else (14 if raca == &"elfo" else 18))
	for i in 2:
		var a := float(i) * PI + 0.5
		var mx := cos(a) * 8.5
		var mz := sin(a) * 8.5
		var m := WorldMonsterScript.new()
		m.position = Vector3(mx, float(gfn.call(mx, mz)) + 0.3, mz)
		m.setup_monster(species, "Guarda da Ruína", variant, lv, world_map, 45 + lv * 3)
		root.add_child(m)

func _build_shrine(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Círculo de 6 monólitos de pedra + efeito arcano no centro.
	for i in 6:
		var a := TAU * float(i) / 6.0
		var sx := cos(a) * 6.0
		var sz := sin(a) * 6.0
		var gy: float = float(gfn.call(sx, sz))
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.3, sz), a, Vector3(1.15, 1.25, 1.15))
		cols.append({"pos": Vector3(sx, gy + 1.8, sz), "size": Vector3(0.95, 3.6, 0.95), "rot": a})
	var g0: float = float(gfn.call(0.0, 0.0))
	var raca: StringName = poi["raca"]
	var vfx_path := "res://assets/packs/efeitos/healing/effects/Shield_Verdant.tscn" if raca == &"elfo" \
		else ("res://assets/packs/efeitos/buff_shield/effects/AttackUp_Ember.tscn" if raca == &"draconiano" \
		else "res://addons/pd_arcane_vfx/effects/Arcane_Sparkles.tscn")
	if ResourceLoader.exists(vfx_path):
		var fx: Node3D = load(vfx_path).instantiate()
		fx.position = Vector3(0.0, g0 + 0.4, 0.0)
		root.add_child(fx)
	var col := Color(0.45, 0.95, 0.80) if raca == &"elfo" else (Color(0.75, 0.42, 1.0) if raca == &"sombrio" else Color(1.0, 0.78, 0.42))
	_make_light(root, Vector3(0.0, g0 + 2.5, 0.0), col, 1.8, 18.0)
	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 4.0, 0.0), col.lightened(0.25))

func _build_ancient_lair(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Arena circular de 8 monólitos + selo arcano + Monstro Antigo gigante.
	for i in 8:
		var a := TAU * float(i) / 8.0
		var sx := cos(a) * 11.0
		var sz := sin(a) * 11.0
		var gy: float = float(gfn.call(sx, sz))
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.4, sz), a, Vector3(1.35, 1.65, 1.35))
		cols.append({"pos": Vector3(sx, gy + 2.4, sz), "size": Vector3(1.1, 4.8, 1.1), "rot": a})
	var g0: float = float(gfn.call(0.0, 0.0))
	var circle_path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if ResourceLoader.exists(circle_path):
		var mc: Node3D = load(circle_path).instantiate()
		mc.position = Vector3(0.0, g0 + 0.18, 0.0)
		mc.scale = Vector3(3.2, 1.0, 3.2)
		root.add_child(mc)
	_make_light(root, Vector3(0.0, g0 + 3.5, 0.0), Color(1.0, 0.42, 0.18), 2.2, 24.0)
	var boss := WorldMonsterScript.new()
	boss.position = Vector3(0.0, g0 + 0.4, 0.0)
	boss.setup_monster(
		String(poi["species"]), String(poi["nome"]), int(poi["variant"]),
		int(poi["level"]), world_map, int(poi["xp"]), float(poi["scale"]), String(poi["ancient_id"])
	)
	root.add_child(boss)

func _build_golem_arena(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Cratera do Colosso nas planícies humanas: anel amplo (R = 19 m) de 10 monólitos antigos,
	# piso central de pedra rachada, braseiros âmbar e o sub-chefe Colosso de Pedra (2 fases).
	for i in 10:
		var a := TAU * float(i) / 10.0
		var sx := cos(a) * 19.0
		var sz := sin(a) * 19.0
		var gy: float = float(gfn.call(sx, sz))
		var h_sc := 2.15 if i % 2 == 0 else 1.55
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.5, sz), a + 0.15, Vector3(1.55, h_sc, 1.55))
		cols.append({"pos": Vector3(sx, gy + h_sc * 1.4, sz), "size": Vector3(1.4, h_sc * 2.8, 1.4), "rot": a + 0.15})
		if i % 2 == 0:
			_campfire(root, Vector3(cos(a) * 15.8, float(gfn.call(cos(a) * 15.8, sin(a) * 15.8)), sin(a) * 15.8), Color(1.0, 0.64, 0.18))
	# Lajes de pedra rachada no centro da clareira.
	var g0: float = float(gfn.call(0.0, 0.0))
	for rx in [-2.0, 0.0, 2.0]:
		for rz in [-2.0, 0.0, 2.0]:
			var fy: float = float(gfn.call(rx, rz))
			HouseFactory.place(out, "Floor_UnevenBrick", Vector3(rx, fy + 0.04, rz), 0.0)
	var circle_path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if ResourceLoader.exists(circle_path):
		var mc: Node3D = load(circle_path).instantiate()
		mc.position = Vector3(0.0, g0 + 0.16, 0.0)
		mc.scale = Vector3(4.2, 1.0, 4.2)
		root.add_child(mc)
	_make_light(root, Vector3(0.0, g0 + 4.0, 0.0), Color(1.0, 0.68, 0.24), 2.4, 28.0)
	_poi_label(root, String(poi.get("arena_nome", "Cratera do Colosso")), Vector3(0.0, g0 + 7.2, 0.0), Color(1.0, 0.86, 0.42))

	var golem := StoneGolemBossScript.new()
	golem.position = Vector3(0.0, g0 + 0.35, 0.0)
	golem.setup_golem(
		world_map, String(poi["nome"]), int(poi.get("level", 14)),
		int(poi.get("xp", 280)), int(poi.get("gold", 180))
	)
	root.add_child(golem)

func _build_realm_subboss_arena(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var arch := String(poi.get("arch", "hydra"))
	var pillar_piece := "Corner_ExteriorWide_Wood" if (arch == "ent" or arch == "hydra") else "Corner_ExteriorWide_Brick"
	var floor_piece := "Floor_WoodDark" if arch == "ent" else "Floor_UnevenBrick"
	var flame_col := Color(0.32, 0.92, 0.36) if arch == "hydra" else (
		Color(0.34, 0.95, 0.72) if arch == "ent" else (
		Color(0.72, 0.36, 1.0) if arch == "eclipse" else Color(1.0, 0.44, 0.12)))
	for i in 10:
		var a := TAU * float(i) / 10.0
		var sx := cos(a) * 19.0
		var sz := sin(a) * 19.0
		var gy: float = float(gfn.call(sx, sz))
		var h_sc := 2.05 if i % 2 == 0 else 1.45
		HouseFactory.place_scaled_xyz(out, pillar_piece,
			Vector3(sx, gy - 0.5, sz), a, Vector3(1.45, h_sc, 1.45))
		cols.append({"pos": Vector3(sx, gy + h_sc * 1.3, sz), "size": Vector3(1.3, h_sc * 2.6, 1.3), "rot": a})
		if i % 2 == 0:
			var bx := cos(a) * 15.6
			var bz := sin(a) * 15.6
			_campfire(root, Vector3(bx, float(gfn.call(bx, bz)), bz), flame_col)
	var g0: float = float(gfn.call(0.0, 0.0))
	for rx in [-2.0, 0.0, 2.0]:
		for rz in [-2.0, 0.0, 2.0]:
			HouseFactory.place(out, floor_piece, Vector3(rx, float(gfn.call(rx, rz)) + 0.04, rz), 0.0)
	_make_light(root, Vector3(0.0, g0 + 4.2, 0.0), flame_col, 2.6, 28.0)
	_poi_label(root, String(poi.get("arena_nome", "Arena de Sub-Chefe")), Vector3(0.0, g0 + 7.2, 0.0), flame_col.lightened(0.28))

	var sb := RealmSubBossScript.new()
	sb.position = Vector3(0.0, g0 + 0.35, 0.0)
	sb.setup_subboss(
		world_map, arch, String(poi["nome"]), int(poi.get("level", 16)),
		int(poi.get("xp", 320)), int(poi.get("gold", 210))
	)
	root.add_child(sb)

func _build_dragon_arena(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var g0: float = float(gfn.call(0.0, 0.0))
	var aura_col := Color(0.45, 0.94, 1.0)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var sx := cos(a) * 14.5
		var sz := sin(a) * 14.5
		var gy: float = float(gfn.call(sx, sz))
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.5, sz), a, Vector3(1.5, 2.2, 1.5))
		cols.append({"pos": Vector3(sx, gy + 2.8, sz), "size": Vector3(1.4, 5.6, 1.4), "rot": a})
		if i % 2 == 0:
			_campfire(root, Vector3(cos(a) * 12.2, float(gfn.call(cos(a) * 12.2, sin(a) * 12.2)), sin(a) * 12.2), aura_col)
	_make_light(root, Vector3(0.0, g0 + 5.5, 0.0), aura_col, 3.4, 34.0)
	_poi_label(root, String(poi.get("arena_nome", "Altar do Dragão Ancestral")), Vector3(0.0, g0 + 9.2, 0.0), Color(1.0, 0.90, 0.44))

	var dragon := AncientDragonBossScript.new()
	dragon.position = Vector3(0.0, g0 + 0.4, 0.0)
	dragon.setup_dragon(world_map, int(poi.get("level", 32)))
	root.add_child(dragon)

func _build_windmill(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var g0: float = float(gfn.call(0.0, 0.0))
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#b8ad9a"); stone_mat.roughness = 0.88
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#634124"); wood_mat.roughness = 0.86
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color("#8c3824"); roof_mat.roughness = 0.84
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color("#efe5cc"); sail_mat.roughness = 0.90; sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Torre cônica medieval do moinho (8,5 m) + telhado cônico + colisão sólida.
	var tower := MeshInstance3D.new()
	var tm := CylinderMesh.new(); tm.top_radius = 1.95; tm.bottom_radius = 2.85; tm.height = 8.4; tm.radial_segments = 10
	tower.mesh = tm; tower.material_override = stone_mat; tower.position = Vector3(0.0, g0 + 4.1, 0.0)
	tower.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(tower)
	cols.append({"pos": Vector3(0.0, g0 + 4.1, 0.0), "size": Vector3(4.8, 8.4, 4.8), "rot": 0.0})

	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new(); rm.top_radius = 0.12; rm.bottom_radius = 2.45; rm.height = 2.6; rm.radial_segments = 10
	roof.mesh = rm; roof.material_override = roof_mat; roof.position = Vector3(0.0, g0 + 9.5, 0.0)
	roof.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(roof)

	# Rotor giratório com 4 pás grandes de madeira e lona (5,4 m de raio!).
	var rotor := Node3D.new()
	rotor.position = Vector3(0.0, g0 + 7.25, 2.28)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new(); hm.top_radius = 0.36; hm.bottom_radius = 0.36; hm.height = 0.95; hm.radial_segments = 8
	hub.mesh = hm; hub.material_override = wood_mat; hub.rotation.x = PI * 0.5
	rotor.add_child(hub)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = float(i) * (PI * 0.5)
		var spar := MeshInstance3D.new()
		var sm := BoxMesh.new(); sm.size = Vector3(0.18, 5.2, 0.14)
		spar.mesh = sm; spar.material_override = wood_mat; spar.position = Vector3(0.0, 2.6, 0.0)
		spar.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		arm.add_child(spar)
		var sail := MeshInstance3D.new()
		var slm := BoxMesh.new(); slm.size = Vector3(1.12, 4.1, 0.05)
		sail.mesh = slm; sail.material_override = sail_mat; sail.position = Vector3(0.58, 3.05, 0.04); sail.rotation.y = 0.14
		sail.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		arm.add_child(sail)
		rotor.add_child(arm)
	root.add_child(rotor)
	_windmill_blades.append(rotor)

	# Fardos de feno + caixotes de grãos + campo de trigo dourado (1 MultiMesh!).
	for off in [Vector2(-4.2, 2.6), Vector2(-3.2, 3.8), Vector2(4.4, 2.2)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x * 0.5)
	var wheat_mm := MultiMesh.new()
	wheat_mm.transform_format = MultiMesh.TRANSFORM_3D
	var stalk := BoxMesh.new(); stalk.size = Vector3(0.16, 1.05, 0.16)
	var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color("#dbb248"); wmat.roughness = 0.88
	stalk.material = wmat
	wheat_mm.mesh = stalk
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(poi["id"]))
	var count := 96
	wheat_mm.instance_count = count
	for i in count:
		var wx := rng.randf_range(-13.5, 13.5)
		var wz := rng.randf_range(-13.5, 13.5)
		if wx * wx + wz * wz < 26.0:
			wx += 6.0 if wx >= 0.0 else -6.0
		var wy: float = float(gfn.call(wx, wz))
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, rng.randf_range(0.75, 1.25), 1.0))
		wheat_mm.set_instance_transform(i, Transform3D(b, Vector3(wx, wy + 0.48, wz)))
	var wmmi := MultiMeshInstance3D.new()
	wmmi.multimesh = wheat_mm
	wmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wmmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wmmi.visibility_range_end = 190.0
	root.add_child(wmmi)
	_make_light(root, Vector3(0.0, g0 + 3.2, 3.2), Color(1.0, 0.84, 0.45), 1.5, 16.0)
	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 11.4, 0.0), Color(1.0, 0.92, 0.62))

func _build_signpost(root: Node3D, gfn: Callable, poi: Dictionary) -> void:
	var g0: float = float(gfn.call(0.0, 0.0))
	var yaw := float(poi.get("yaw", 0.0))
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#5d3c20"); wood_mat.roughness = 0.88
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color("#8f653c"); board_mat.roughness = 0.84
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.09; pm.bottom_radius = 0.11; pm.height = 2.9; pm.radial_segments = 6
	post.mesh = pm; post.material_override = wood_mat; post.position = Vector3(0.0, g0 + 1.4, 0.0)
	root.add_child(post)
	for bspec in [{"y": 2.48, "ry": yaw}, {"y": 2.12, "ry": yaw + 0.55}]:
		var brd := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(1.45, 0.24, 0.07)
		brd.mesh = bm; brd.material_override = board_mat
		brd.position = Vector3(0.0, g0 + float(bspec["y"]), 0.0)
		brd.rotation.y = float(bspec["ry"])
		root.add_child(brd)
	var lbl := Label3D.new()
	lbl.text = String(poi.get("text", "Estrada"))
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 20; lbl.pixel_size = 0.0075; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.95, 0.76)
	lbl.position = Vector3(0.0, g0 + 3.25, 0.0)
	lbl.visibility_range_end = 42.0
	root.add_child(lbl)

func _update_windmills(delta: float) -> void:
	var i := _windmill_blades.size() - 1
	while i >= 0:
		var r := _windmill_blades[i]
		if not is_instance_valid(r):
			_windmill_blades.remove_at(i)
		else:
			r.rotation.z -= delta * 0.85
		i -= 1

func _build_lantern_group(root: Node3D, out: Array, lamps: Array) -> void:
	for lp in lamps:
		var p2: Vector2 = lp
		var lx := p2.x - root.position.x
		var lz := p2.y - root.position.z
		var ly := world_map.get_height(p2.x, p2.y) - root.position.y
		HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood",
			Vector3(lx, ly - 0.25, lz), 0.0, Vector3(0.7, 0.95, 0.7))
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.32
		orb.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.88, 0.58)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.82, 0.45)
		mat.emission_energy_multiplier = 2.8
		orb.material_override = mat
		orb.position = Vector3(lx, ly + 2.68, lz)
		orb.visibility_range_end = 220.0
		root.add_child(orb)
		_make_light(root, Vector3(lx, ly + 2.8, lz), Color(1.0, 0.82, 0.48), 1.35, 14.0, 0.0, 0.05)

func _campfire(root: Node3D, pos: Vector3, color: Color) -> void:
	var core := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.32
	sp.height = 0.42
	core.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	core.material_override = mat
	core.position = pos + Vector3(0.0, 0.22, 0.0)
	root.add_child(core)
	_make_light(root, pos + Vector3(0.0, 1.1, 0.0), color, 1.9, 17.0, 0.35, 0.12)

func _make_light(root: Node3D, pos: Vector3, col: Color, energy: float, rng_m: float,
		day_ratio: float = 0.22, flicker: float = 0.08) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.shadow_enabled = false
	# Otimização Forward+: desliga luzes distantes suavemente antes de gastar shader.
	l.distance_fade_enabled = true
	l.distance_fade_begin = 75.0
	l.distance_fade_length = 25.0
	l.position = pos
	l.set_meta("base_energy", energy)
	l.set_meta("day_ratio", day_ratio)
	l.set_meta("flicker", flicker)
	l.add_to_group("night_light")
	root.add_child(l)

func _poi_label(root: Node3D, text: String, pos: Vector3, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 24
	l.pixel_size = 0.008
	l.outline_size = 5
	l.modulate = col
	l.position = pos
	l.visibility_range_end = 55.0
	root.add_child(l)

# --- Bando de pássaros planando no céu (1 draw call) --------------------------

func _build_sky_birds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Silhueta estilizada em V de 2 asas (4 triângulos dupla-face).
	var verts := [
		Vector3(0.0, 0.0, 0.35), Vector3(-1.1, 0.22, -0.15), Vector3(0.0, 0.0, -0.30),
		Vector3(0.0, 0.0, 0.35), Vector3(0.0, 0.0, -0.30), Vector3(1.1, 0.22, -0.15),
	]
	for v in verts:
		st.add_vertex(v)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.15, 0.19)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)

	var count := 30
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	_birds_mmi = MultiMeshInstance3D.new()
	_birds_mmi.name = "PassarosCeu"
	_birds_mmi.multimesh = mm
	_birds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_birds_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_birds_mmi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in count:
		_birds_data.append({
			"radius": rng.randf_range(35.0, 115.0),
			"height": rng.randf_range(28.0, 62.0),
			"speed": rng.randf_range(0.14, 0.28) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf() * TAU,
			"scale": rng.randf_range(0.75, 1.35),
		})

func _update_birds(delta: float) -> void:
	if _birds_mmi == null or target == null:
		return
	_bird_time += delta
	var center := target.global_position
	var mm := _birds_mmi.multimesh
	for i in _birds_data.size():
		var b: Dictionary = _birds_data[i]
		var r: float = float(b["radius"])
		var spd: float = float(b["speed"])
		var a: float = float(b["phase"]) + _bird_time * spd
		var bx := center.x + cos(a) * r
		var bz := center.z + sin(a) * r
		var by := center.y + float(b["height"]) + sin(_bird_time * 1.4 + float(i)) * 2.2
		var dir_x := -sin(a) * signf(spd)
		var dir_z := cos(a) * signf(spd)
		var yaw := atan2(dir_x, dir_z)
		var flap := 0.8 + 0.35 * sin(_bird_time * 6.5 + float(i) * 1.7)
		var s: float = float(b["scale"])
		var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s * flap, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(bx, by, bz)))

# --- MultiMesh e colisão locais -----------------------------------------------

func _batch(root: Node3D, placements: Array) -> void:
	var groups: Dictionary = {}
	for p in placements:
		var path: String = p["path"]
		var xf: Transform3D = p["xf"]
		var parts := _piece_parts(path)
		for part in parts:
			var key: String = path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			groups[key]["xfs"].append(xf * (part["xf"] as Transform3D))
	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = 420.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mmi)

func _piece_parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var parts: Array = []
	var scene := AssetLoader.load_scene(path)
	if scene != null:
		var inst := scene.instantiate()
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		inst.free()
	if path.contains("/nature_"):
		var is_grass := path.get_file().begins_with("Grass")
		for part in parts:
			part["mesh"] = AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, is_grass)
	_parts_cache[path] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		parts.append({"mesh": (node as MeshInstance3D).mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

func _add_colliders(root: Node3D, colliders: Array) -> void:
	if colliders.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoPOI"
	root.add_child(body)
	for c in colliders:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c["size"]
		shape.shape = box
		shape.position = c["pos"]
		shape.rotation.y = float(c.get("rot", 0.0))
		body.add_child(shape)
