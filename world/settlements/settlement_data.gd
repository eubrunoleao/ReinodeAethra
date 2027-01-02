class_name SettlementData
extends RefCounted
## Catálogo de cidades e vilarejos do continente.
## Cada assentamento referencia o kit real e a raça que o habita.
## Coordenadas em metros de mundo (x, z). O Y vem do terreno.

const CHARACTER_SCENE := "res://characters/%s/%s_%s.tscn"
const MEDIEVAL := "res://assets/packs/medieval_village/glTF/"

static func settlements() -> Array[Dictionary]:
	return [
		{
			"id": "capital_aethra", "nome": "Asmeridios", "raca": &"humano",
			"tipo": "capital", "pos": Vector2(-3200, 1400), "raio": 90.0,
			"kit": "medieval", "clima": "planicie",
			"npcs": 18, "guarda": 6,
		},
		{
			"id": "vila_trigo", "nome": "Campos de Trigo", "raca": &"humano",
			"tipo": "vila", "pos": Vector2(-2600, 400), "raio": 45.0,
			"kit": "medieval", "clima": "planicie", "npcs": 8, "guarda": 2,
		},
		{
			"id": "fortaleza_magma", "nome": "Forte de Ragnar", "raca": &"draconiano",
			"tipo": "capital", "pos": Vector2(3150, 1750), "raio": 80.0,
			"kit": "medieval", "clima": "vulcanico", "npcs": 14, "guarda": 6,
		},
		{
			"id": "vila_cinza", "nome": "Vilarejo de Cinzas", "raca": &"draconiano",
			"tipo": "vila", "pos": Vector2(2300, 2600), "raio": 40.0,
			"kit": "medieval", "clima": "vulcanico", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_palafita", "nome": "Oritio", "raca": &"orc",
			"tipo": "capital", "pos": Vector2(-3000, -1200), "raio": 70.0,
			"kit": "rustico", "clima": "pantano", "npcs": 14, "guarda": 4,
		},
		{
			"id": "acampamento_musgo", "nome": "Acampamento do Musgo", "raca": &"orc",
			"tipo": "vila", "pos": Vector2(-2400, -500), "raio": 35.0,
			"kit": "rustico", "clima": "pantano", "npcs": 6, "guarda": 2,
		},
		{
			"id": "cidade_arvore", "nome": "Elysiania", "raca": &"elfo",
			"tipo": "capital", "pos": Vector2(-700, -2100), "raio": 85.0,
			"kit": "elfico", "clima": "floresta", "npcs": 16, "guarda": 4,
		},
		{
			"id": "vila_luz", "nome": "Vila da Luz Verde", "raca": &"elfo",
			"tipo": "vila", "pos": Vector2(-1500, -2700), "raio": 40.0,
			"kit": "elfico", "clima": "floresta", "npcs": 7, "guarda": 2,
		},
		{
			"id": "fortaleza_pedra", "nome": "Eldros", "raca": &"anao",
			"tipo": "capital", "pos": Vector2(1900, -2300), "raio": 75.0,
			"kit": "medieval", "clima": "montanha", "npcs": 14, "guarda": 8,
		},
		{
			"id": "mina_profunda", "nome": "Mina Profunda", "raca": &"anao",
			"tipo": "vila", "pos": Vector2(2600, -1700), "raio": 35.0,
			"kit": "medieval", "clima": "montanha", "npcs": 6, "guarda": 3,
		},
		{
			"id": "cidade_veu", "nome": "Samodyr", "raca": &"sombrio",
			"tipo": "capital", "pos": Vector2(3300, -1200), "raio": 80.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 14, "guarda": 5,
		},
		{
			"id": "ruinas_lamento", "nome": "Ruínas do Lamento", "raca": &"sombrio",
			"tipo": "vila", "pos": Vector2(2700, -1900), "raio": 35.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 5, "guarda": 2,
		},
		# --- Vilas menores (aldeias) espalhadas pelos 6 reinos (2 por reino) ---
		{
			"id": "aldeia_riacho", "nome": "Aldeia do Riacho", "raca": &"humano",
			"tipo": "aldeia", "pos": Vector2(-1560, 1180), "raio": 28.0,
			"kit": "medieval", "clima": "planicie", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_moinho", "nome": "Vila do Moinho", "raca": &"humano",
			"tipo": "aldeia", "pos": Vector2(-2420, 1820), "raio": 28.0,
			"kit": "medieval", "clima": "planicie", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_brasa", "nome": "Vila da Brasa", "raca": &"draconiano",
			"tipo": "aldeia", "pos": Vector2(1620, 1480), "raio": 28.0,
			"kit": "medieval", "clima": "vulcanico", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_obsidiana", "nome": "Recanto de Obsidiana", "raca": &"draconiano",
			"tipo": "aldeia", "pos": Vector2(2320, 980), "raio": 28.0,
			"kit": "medieval", "clima": "vulcanico", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_juncos", "nome": "Aldeia dos Juncos", "raca": &"orc",
			"tipo": "aldeia", "pos": Vector2(-1820, -480), "raio": 26.0,
			"kit": "rustico", "clima": "pantano", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_lama", "nome": "Palafitas do Norte", "raca": &"orc",
			"tipo": "aldeia", "pos": Vector2(-2720, -1780), "raio": 26.0,
			"kit": "rustico", "clima": "pantano", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_orvalho", "nome": "Clareira do Orvalho", "raca": &"elfo",
			"tipo": "aldeia", "pos": Vector2(-180, -1720), "raio": 28.0,
			"kit": "elfico", "clima": "floresta", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_folha", "nome": "Vila Folha Prata", "raca": &"elfo",
			"tipo": "aldeia", "pos": Vector2(-1380, -1240), "raio": 28.0,
			"kit": "elfico", "clima": "floresta", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_forja", "nome": "Vila da Forja Alta", "raca": &"anao",
			"tipo": "aldeia", "pos": Vector2(1120, -1480), "raio": 28.0,
			"kit": "medieval", "clima": "montanha", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_picareta", "nome": "Pouso da Picareta", "raca": &"anao",
			"tipo": "aldeia", "pos": Vector2(1840, -1680), "raio": 28.0,
			"kit": "medieval", "clima": "montanha", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_cinerea", "nome": "Aldeia Cinérea", "raca": &"sombrio",
			"tipo": "aldeia", "pos": Vector2(2860, -240), "raio": 28.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 4, "guarda": 2,
		},
		{
			"id": "aldeia_nevoa", "nome": "Vila da Névoa", "raca": &"sombrio",
			"tipo": "aldeia", "pos": Vector2(3520, -320), "raio": 28.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 4, "guarda": 2,
		},
		# --- 6 Cidades Regionais (1 cidade murada/fortificada extra por reino) ---
		{
			"id": "cidade_valeverde", "nome": "Valedouro", "raca": &"humano",
			"tipo": "cidade", "pos": Vector2(-1450, 1780), "raio": 64.0,
			"kit": "medieval", "clima": "planicie", "npcs": 12, "guarda": 4,
		},
		{
			"id": "cidade_brasaforte", "nome": "Cidadela de Basalto", "raca": &"draconiano",
			"tipo": "cidade", "pos": Vector2(1950, 2040), "raio": 62.0,
			"kit": "draconiano", "clima": "vulcanico", "npcs": 11, "guarda": 4,
		},
		{
			"id": "cidade_presa_negra", "nome": "Fortim Presa Negra", "raca": &"orc",
			"tipo": "cidade", "pos": Vector2(-2140, -1540), "raio": 60.0,
			"kit": "rustico", "clima": "pantano", "npcs": 10, "guarda": 4,
		},
		{
			"id": "cidade_sylvana", "nome": "Sylvana das Copas", "raca": &"elfo",
			"tipo": "cidade", "pos": Vector2(-140, -1160), "raio": 62.0,
			"kit": "elfico", "clima": "floresta", "npcs": 12, "guarda": 4,
		},
		{
			"id": "cidade_khaz_dun", "nome": "Bastião de Ferro", "raca": &"anao",
			"tipo": "cidade", "pos": Vector2(1240, -2120), "raio": 62.0,
			"kit": "anao", "clima": "montanha", "npcs": 11, "guarda": 5,
		},
		{
			"id": "cidade_nocturna", "nome": "Cidadela Nocturna", "raca": &"sombrio",
			"tipo": "cidade", "pos": Vector2(2380, -640), "raio": 62.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 11, "guarda": 4,
		},
		# --- 12 Vilas Regionais extras (2 novas vilas por reino) ---
		{
			"id": "vila_sol_poente", "nome": "Vila Sol Poente", "raca": &"humano",
			"tipo": "vila", "pos": Vector2(-2120, 640), "raio": 46.0,
			"kit": "medieval", "clima": "planicie", "npcs": 8, "guarda": 2,
		},
		{
			"id": "vila_ponte_real", "nome": "Porto da Ponte", "raca": &"humano",
			"tipo": "vila", "pos": Vector2(-860, 1240), "raio": 44.0,
			"kit": "medieval", "clima": "planicie", "npcs": 8, "guarda": 2,
		},
		{
			"id": "vila_escarpa_fogo", "nome": "Vila da Escarpa", "raca": &"draconiano",
			"tipo": "vila", "pos": Vector2(1160, 1520), "raio": 44.0,
			"kit": "draconiano", "clima": "vulcanico", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_forja_sul", "nome": "Fornalha do Sul", "raca": &"draconiano",
			"tipo": "vila", "pos": Vector2(2720, 940), "raio": 44.0,
			"kit": "draconiano", "clima": "vulcanico", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_raizes_brejo", "nome": "Vila do Lodo", "raca": &"orc",
			"tipo": "vila", "pos": Vector2(-3440, -180), "raio": 44.0,
			"kit": "rustico", "clima": "pantano", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_mangue_sul", "nome": "Aldeia do Mangue", "raca": &"orc",
			"tipo": "vila", "pos": Vector2(-1620, -200), "raio": 42.0,
			"kit": "rustico", "clima": "pantano", "npcs": 6, "guarda": 2,
		},
		{
			"id": "vila_clareira_norte", "nome": "Vila da Nascente", "raca": &"elfo",
			"tipo": "vila", "pos": Vector2(120, -2420), "raio": 44.0,
			"kit": "elfico", "clima": "floresta", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_ramos_prata", "nome": "Ramos de Prata", "raca": &"elfo",
			"tipo": "vila", "pos": Vector2(-1260, -1860), "raio": 44.0,
			"kit": "elfico", "clima": "floresta", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_pico_branco", "nome": "Vila do Pico Branco", "raca": &"anao",
			"tipo": "vila", "pos": Vector2(920, -1020), "raio": 44.0,
			"kit": "anao", "clima": "montanha", "npcs": 7, "guarda": 3,
		},
		{
			"id": "vila_bigorna_leste", "nome": "Vila da Bigorna", "raca": &"anao",
			"tipo": "vila", "pos": Vector2(2060, -1340), "raio": 44.0,
			"kit": "anao", "clima": "montanha", "npcs": 7, "guarda": 3,
		},
		{
			"id": "vila_penumbra", "nome": "Vila da Penumbra", "raca": &"sombrio",
			"tipo": "vila", "pos": Vector2(3140, 180), "raio": 44.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 7, "guarda": 2,
		},
		{
			"id": "vila_crepusculo", "nome": "Aldeia Crepuscular", "raca": &"sombrio",
			"tipo": "vila", "pos": Vector2(2020, -280), "raio": 44.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 7, "guarda": 2,
		},
		# --- 12 Aldeias & Povoados de Cabanas extras (2 por reino) ---
		{
			"id": "aldeia_colina_ouro", "nome": "Colina do Trigo", "raca": &"humano",
			"tipo": "aldeia", "pos": Vector2(-3320, 580), "raio": 32.0,
			"kit": "cabana", "clima": "planicie", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_sul_campo", "nome": "Recanto do Sul", "raca": &"humano",
			"tipo": "aldeia", "pos": Vector2(-1120, 2180), "raio": 32.0,
			"kit": "cabana", "clima": "planicie", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_cinza_alta", "nome": "Pouso das Cinzas", "raca": &"draconiano",
			"tipo": "aldeia", "pos": Vector2(1460, 860), "raio": 32.0,
			"kit": "draconiano", "clima": "vulcanico", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_lava_oeste", "nome": "Aldeia do Magma", "raca": &"draconiano",
			"tipo": "aldeia", "pos": Vector2(860, 2120), "raio": 32.0,
			"kit": "draconiano", "clima": "vulcanico", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_totem_oeste", "nome": "Pouso dos Totens", "raca": &"orc",
			"tipo": "aldeia", "pos": Vector2(-3260, -1180), "raio": 32.0,
			"kit": "rustico", "clima": "pantano", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_salgueiro", "nome": "Cabanas do Brejo", "raca": &"orc",
			"tipo": "aldeia", "pos": Vector2(-2740, -260), "raio": 30.0,
			"kit": "rustico", "clima": "pantano", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_musgo_azul", "nome": "Recanto Esmeralda", "raca": &"elfo",
			"tipo": "aldeia", "pos": Vector2(420, -1760), "raio": 32.0,
			"kit": "elfico", "clima": "floresta", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_lago_norte", "nome": "Vila do Cais Norte", "raca": &"elfo",
			"tipo": "aldeia", "pos": Vector2(-480, -780), "raio": 32.0,
			"kit": "elfico", "clima": "floresta", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_nevasca", "nome": "Refúgio da Nevasca", "raca": &"anao",
			"tipo": "aldeia", "pos": Vector2(1580, -1320), "raio": 32.0,
			"kit": "anao", "clima": "montanha", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_pedreira", "nome": "Aldeia da Pedreira", "raca": &"anao",
			"tipo": "aldeia", "pos": Vector2(860, -1760), "raio": 32.0,
			"kit": "anao", "clima": "montanha", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_corvo", "nome": "Pouso do Corvo", "raca": &"sombrio",
			"tipo": "aldeia", "pos": Vector2(2940, -1280), "raio": 32.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 5, "guarda": 2,
		},
		{
			"id": "aldeia_bruma_leste", "nome": "Bruma dos Sussurros", "raca": &"sombrio",
			"tipo": "aldeia", "pos": Vector2(2660, 220), "raio": 32.0,
			"kit": "sombrio", "clima": "floresta_morta", "npcs": 5, "guarda": 2,
		},
	]

static func character_path(raca: String, genero: String) -> String:
	return CHARACTER_SCENE % [raca, raca, genero]
