class_name CombatData
extends RefCounted
## Catálogo de combate de Aethra: elementos, status, armas, combos básicos,
## ataques e magias.
##
## Regras do sistema:
## - toda arma usa os atributos já existentes em ProgressionData
##   (força, magia, mana, defesa, agilidade, roubo de vida);
## - cada arma tem um combo básico (sem custo) e quatro habilidades;
## - habilidades recebem um id único e são resolvidas por AbilityCast;
## - os valores de "dano" são multiplicadores sobre o poder da arma,
##   calculado em CombatCalculator.
##
## Famílias de arma: espada, foice, manoplas, arco, cajado, varinha, tridente,
## adagas, clava e martelo. Os apelidos "manopla", "duas_adagas" e "clavas"
## são aceitos por resolve_weapon_id() e apontam para os ids canônicos.

## Elementos e suas cores de VFX. "molhado" e afinidades são tratados em
## CombatCalculator.element_interaction().
const ELEMENTS := {
	"fisico": {"nome": "Físico", "cor": Color(0.87, 0.87, 0.84),
		"descricao": "Dano bruto de lâminas, impactos e flechas."},
	"fogo": {"nome": "Fogo", "cor": Color(1.0, 0.45, 0.15),
		"descricao": "Calor que queima e se espalha."},
	"gelo": {"nome": "Gelo", "cor": Color(0.45, 0.80, 1.0),
		"descricao": "Frio que trava o movimento."},
	"raio": {"nome": "Raio", "cor": Color(1.0, 0.90, 0.30),
		"descricao": "Descarga elétrica veloz."},
	"veneno": {"nome": "Veneno", "cor": Color(0.45, 0.85, 0.30),
		"descricao": "Toxinas que corroem aos poucos."},
	"sombra": {"nome": "Sombra", "cor": Color(0.58, 0.28, 0.78),
		"descricao": "Essência roubada da própria morte."},
	"sagrado": {"nome": "Sagrado", "cor": Color(1.0, 0.92, 0.55),
		"descricao": "Luz que purifica e protege."},
	"arcano": {"nome": "Arcano", "cor": Color(0.60, 0.45, 1.0),
		"descricao": "Energia pura da trama mágica."},
	"terra": {"nome": "Terra", "cor": Color(0.62, 0.45, 0.25),
		"descricao": "Peso, impacto e pedra."},
	"vento": {"nome": "Vento", "cor": Color(0.60, 0.90, 0.82),
		"descricao": "Corte rápido e mobilidade."},
	"agua": {"nome": "Água", "cor": Color(0.30, 0.62, 0.95),
		"descricao": "Pressão, marés e condutividade."},
}

## Efeitos de status aplicáveis a jogadores, NPCs e monstros.
## "modificadores" são multiplicadores aplicados por StatusManager.
const STATUS := {
	"queimadura": {
		"nome": "Queimadura", "tipo": "dano", "duracao": 4.0, "tick": 1.0,
		"cor": Color(1.0, 0.45, 0.15), "max_stacks": 3, "dano_fracao": 0.10,
		"descricao": "Causa dano de fogo a cada segundo.",
		"modificadores": {},
	},
	"sangramento": {
		"nome": "Sangramento", "tipo": "dano", "duracao": 5.0, "tick": 1.0,
		"cor": Color(0.82, 0.16, 0.20), "max_stacks": 5, "dano_fracao": 0.07,
		"descricao": "Perde vida a cada segundo enquanto sangra.",
		"modificadores": {},
	},
	"envenenado": {
		"nome": "Envenenado", "tipo": "dano", "duracao": 6.0, "tick": 1.0,
		"cor": Color(0.45, 0.85, 0.30), "max_stacks": 4, "dano_fracao": 0.08,
		"descricao": "Toxina que corrói a vida aos poucos.",
		"modificadores": {"dano_causado": 0.9},
	},
	"congelado": {
		"nome": "Congelado", "tipo": "controle", "duracao": 2.0, "tick": 0.0,
		"cor": Color(0.45, 0.80, 1.0), "max_stacks": 1,
		"descricao": "Movimento drasticamente reduzido.",
		"modificadores": {"velocidade": 0.35},
	},
	"choque": {
		"nome": "Chocado", "tipo": "controle", "duracao": 2.5, "tick": 0.0,
		"cor": Color(1.0, 0.90, 0.30), "max_stacks": 2,
		"descricao": "Corpo trêmulo e mais vulnerável.",
		"modificadores": {"velocidade": 0.7, "dano_recebido": 1.1},
	},
	"atordoado": {
		"nome": "Atordoado", "tipo": "controle", "duracao": 1.3, "tick": 0.0,
		"cor": Color(1.0, 0.82, 0.30), "max_stacks": 1,
		"descricao": "Não consegue agir.",
		"modificadores": {"velocidade": 0.0},
	},
	"lento": {
		"nome": "Lento", "tipo": "controle", "duracao": 3.0, "tick": 0.0,
		"cor": Color(0.55, 0.65, 0.80), "max_stacks": 1,
		"descricao": "Movimento reduzido pela metade.",
		"modificadores": {"velocidade": 0.5},
	},
	"vulneravel": {
		"nome": "Vulnerável", "tipo": "debuff", "duracao": 4.0, "tick": 0.0,
		"cor": Color(0.95, 0.35, 0.45), "max_stacks": 1,
		"descricao": "Recebe mais dano.",
		"modificadores": {"dano_recebido": 1.2},
	},
	"molhado": {
		"nome": "Molhado", "tipo": "debuff", "duracao": 5.0, "tick": 0.0,
		"cor": Color(0.30, 0.62, 0.95), "max_stacks": 1,
		"descricao": "Condutor: raio causa dano extra.",
		"modificadores": {"dano_recebido": 1.05},
	},
	"escudo": {
		"nome": "Escudo", "tipo": "buff", "duracao": 6.0, "tick": 0.0,
		"cor": Color(0.55, 0.80, 1.0), "max_stacks": 1,
		"descricao": "Absorve parte do próximo dano.",
		"modificadores": {"absorcao": 0.25},
	},
	"regeneracao": {
		"nome": "Regeneração", "tipo": "buff", "duracao": 5.0, "tick": 1.0,
		"cor": Color(0.45, 0.95, 0.55), "max_stacks": 1, "cura_fracao": 0.06,
		"descricao": "Recupera vida a cada segundo.",
		"modificadores": {},
	},
	"furia": {
		"nome": "Fúria", "tipo": "buff", "duracao": 8.0, "tick": 0.0,
		"cor": Color(0.95, 0.30, 0.22), "max_stacks": 1,
		"descricao": "Aumenta o dano causado.",
		"modificadores": {"dano_causado": 1.25},
	},
	"fantasma": {
		"nome": "Fantasma", "tipo": "buff", "duracao": 3.0, "tick": 0.0,
		"cor": Color(0.72, 0.55, 0.95), "max_stacks": 1,
		"descricao": "Esquiva aumentada e silêncio nos passos.",
		"modificadores": {"esquiva": 0.3},
	},
}

## Armas: identidade, escalas, passiva, combo básico e habilidades.
const WEAPONS := {
	"espada": {
		"nome": "Espada",
		"familia": "lamina",
		"empunhadura": "uma_mao",
		"dano_base": 14.0,
		"velocidade": 1.0,
		"alcance": 3.0,
		"angulo": 110.0,
		"escala": "forca",
		"escala_secundaria": "defesa",
		"critico": 0.08,
		"cor": Color(0.86, 0.88, 0.92),
		"passiva": "Guarda do Cavaleiro: +10% de defesa enquanto empunhada.",
		"passiva_efeito": {"defesa_pct": 0.10},
		"combo": [
			{"dano": 1.00, "golpes": 1, "tempo": 0.42},
			{"dano": 1.05, "golpes": 1, "tempo": 0.46},
			{"dano": 1.35, "golpes": 1, "tempo": 0.62,
				"status": [{"id": "sangramento", "chance": 0.25, "duracao": 4.0}]},
		],
		"habilidades": ["espada_corte_cruzado", "espada_investida", "espada_lamina_solar", "espada_guarda"],
	},
	"foice": {
		"nome": "Foice",
		"familia": "lamina_pesada",
		"empunhadura": "duas_maos",
		"dano_base": 18.0,
		"velocidade": 0.78,
		"alcance": 3.6,
		"angulo": 150.0,
		"escala": "forca",
		"escala_secundaria": "magia",
		"critico": 0.06,
		"cor": Color(0.62, 0.42, 0.78),
		"passiva": "Ceifadora: converte 8% do dano causado em vida.",
		"passiva_efeito": {"roubo_de_vida": 8},
		"combo": [
			{"dano": 0.95, "golpes": 1, "tempo": 0.52},
			{"dano": 1.00, "golpes": 1, "tempo": 0.55},
			{"dano": 1.30, "golpes": 1, "tempo": 0.72,
				"status": [{"id": "sangramento", "chance": 0.35, "duracao": 5.0}]},
		],
		"habilidades": ["foice_ceifa_almas", "foice_vortice", "foice_colheita", "foice_veu"],
	},
	"manoplas": {
		"nome": "Manoplas",
		"familia": "punho",
		"empunhadura": "uma_mao",
		"dano_base": 11.0,
		"velocidade": 1.35,
		"alcance": 2.2,
		"angulo": 90.0,
		"escala": "forca",
		"escala_secundaria": "defesa",
		"critico": 0.10,
		"cor": Color(0.78, 0.55, 0.32),
		"passiva": "Punho de Ferro: o 4º golpe do combo atordoa.",
		"passiva_efeito": {"atordoa_combo": 4},
		"combo": [
			{"dano": 0.75, "golpes": 1, "tempo": 0.30},
			{"dano": 0.75, "golpes": 1, "tempo": 0.30},
			{"dano": 0.80, "golpes": 1, "tempo": 0.32},
			{"dano": 1.40, "golpes": 1, "tempo": 0.55,
				"status": [{"id": "atordoado", "chance": 1.0, "duracao": 0.8}]},
		],
		"habilidades": ["manopla_combo_meteoro", "manopla_soco_sismico", "manopla_guarda_ferro", "manopla_contra_golpe"],
	},
	"arco": {
		"nome": "Arco",
		"familia": "distancia",
		"empunhadura": "duas_maos",
		"dano_base": 13.0,
		"velocidade": 1.1,
		"alcance": 22.0,
		"angulo": 12.0,
		"escala": "agilidade",
		"escala_secundaria": "forca",
		"critico": 0.14,
		"cor": Color(0.55, 0.78, 0.42),
		"passiva": "Olho de Águia: +15% de crítico contra alvos a mais de 8 m.",
		"passiva_efeito": {"critico_longe": 0.15, "distancia_longe": 8.0},
		"combo": [
			{"dano": 1.00, "golpes": 1, "tempo": 0.40, "projetil": true},
			{"dano": 1.15, "golpes": 1, "tempo": 0.48, "projetil": true},
		],
		"habilidades": ["arco_tiro_certeiro", "arco_chuva_flechas", "arco_flecha_venenosa", "arco_tiro_duplo"],
	},
	"cajado": {
		"nome": "Cajado",
		"familia": "magia_pesada",
		"empunhadura": "duas_maos",
		"dano_base": 15.0,
		"velocidade": 0.85,
		"alcance": 18.0,
		"angulo": 20.0,
		"escala": "magia",
		"escala_secundaria": "mana",
		"critico": 0.07,
		"cor": Color(0.60, 0.45, 1.0),
		"passiva": "Condutor Arcano: +20% de magia enquanto empunhado.",
		"passiva_efeito": {"magia_pct": 0.20},
		"combo": [
			{"dano": 1.00, "golpes": 1, "tempo": 0.50, "projetil": true, "elemento": "arcano"},
			{"dano": 1.20, "golpes": 1, "tempo": 0.58, "projetil": true, "elemento": "arcano"},
		],
		"habilidades": ["cajado_bola_fogo", "cajado_tempestade", "cajado_raio_cadeia", "cajado_escudo_arcano"],
	},
	"varinha": {
		"nome": "Varinha",
		"familia": "magia_leve",
		"empunhadura": "uma_mao",
		"dano_base": 10.0,
		"velocidade": 1.25,
		"alcance": 16.0,
		"angulo": 20.0,
		"escala": "magia",
		"escala_secundaria": "agilidade",
		"critico": 0.10,
		"cor": Color(0.75, 0.55, 0.95),
		"passiva": "Toque Rápido: -20% de recarga nas habilidades.",
		"passiva_efeito": {"recarga_pct": -0.20},
		"combo": [
			{"dano": 0.80, "golpes": 1, "tempo": 0.32, "projetil": true, "elemento": "arcano"},
			{"dano": 0.85, "golpes": 1, "tempo": 0.34, "projetil": true, "elemento": "arcano"},
			{"dano": 1.10, "golpes": 1, "tempo": 0.44, "projetil": true, "elemento": "arcano"},
		],
		"habilidades": ["varinha_dardo_magico", "varinha_prisao_gelo", "varinha_cura_menor", "varinha_teleporte"],
	},
	"tridente": {
		"nome": "Tridente",
		"familia": "haste",
		"empunhadura": "duas_maos",
		"dano_base": 16.0,
		"velocidade": 0.9,
		"alcance": 4.2,
		"angulo": 55.0,
		"escala": "forca",
		"escala_secundaria": "magia",
		"critico": 0.09,
		"cor": Color(0.30, 0.62, 0.95),
		"passiva": "Maré: acertos aplicam Molhado, aumentando dano de raio.",
		"passiva_efeito": {"aplica_status": "molhado"},
		"combo": [
			{"dano": 1.00, "golpes": 1, "tempo": 0.44},
			{"dano": 1.00, "golpes": 1, "tempo": 0.44},
			{"dano": 1.35, "golpes": 1, "tempo": 0.66,
				"status": [{"id": "molhado", "chance": 1.0, "duracao": 5.0}]},
		],
		"habilidades": ["tridente_perfurar", "tridente_mare", "tridente_trovao", "tridente_guarda_mare"],
	},
	"adagas": {
		"nome": "Duas Adagas",
		"familia": "lamina_dupla",
		"empunhadura": "dupla",
		"dano_base": 9.0,
		"velocidade": 1.6,
		"alcance": 2.1,
		"angulo": 80.0,
		"escala": "agilidade",
		"escala_secundaria": "forca",
		"critico": 0.16,
		"cor": Color(0.70, 0.35, 0.55),
		"passiva": "Dança Dupla: +15% de velocidade de movimento e golpe da mão secundária.",
		"passiva_efeito": {"velocidade_pct": 0.15},
		"combo": [
			{"dano": 0.65, "golpes": 1, "tempo": 0.24},
			{"dano": 0.65, "golpes": 1, "tempo": 0.24},
			{"dano": 0.70, "golpes": 1, "tempo": 0.26},
			{"dano": 1.10, "golpes": 1, "tempo": 0.44,
				"status": [{"id": "sangramento", "chance": 0.5, "duracao": 4.0}]},
		],
		"habilidades": ["adagas_danca", "adagas_sombras", "adagas_toxina", "adagas_passo_fantasma"],
	},
	"clava": {
		"nome": "Clavas",
		"familia": "impacto",
		"empunhadura": "duas_maos",
		"dano_base": 19.0,
		"velocidade": 0.62,
		"alcance": 3.0,
		"angulo": 130.0,
		"escala": "forca",
		"escala_secundaria": "defesa",
		"critico": 0.05,
		"cor": Color(0.62, 0.45, 0.25),
		"passiva": "Impacto Bruto: 30% do dano respinga em área ao redor do alvo.",
		"passiva_efeito": {"splash": 0.30, "splash_raio": 2.0},
		"combo": [
			{"dano": 1.20, "golpes": 1, "tempo": 0.62},
			{"dano": 1.60, "golpes": 1, "tempo": 0.86,
				"status": [{"id": "atordoado", "chance": 0.20, "duracao": 0.7}]},
		],
		"habilidades": ["clavas_golpe_demolidor", "clavas_terremoto", "clavas_furia", "clavas_esmagar"],
	},
	"martelo": {
		"nome": "Martelo Gigante",
		"familia": "impacto_pesado",
		"empunhadura": "duas_maos",
		"dano_base": 21.0,
		"velocidade": 0.55,
		"alcance": 3.2,
		"angulo": 140.0,
		"escala": "forca",
		"escala_secundaria": "defesa",
		"critico": 0.04,
		"cor": Color(0.85, 0.66, 0.30),
		"passiva": "Quebra-Guarda: 20% do dano ignora defesa.",
		"passiva_efeito": {"ignora_defesa": 0.20},
		"combo": [
			{"dano": 1.20, "golpes": 1, "tempo": 0.68},
			{"dano": 1.70, "golpes": 1, "tempo": 0.94,
				"status": [{"id": "atordoado", "chance": 0.25, "duracao": 0.8}]},
		],
		"habilidades": ["martelo_onda_choque", "martelo_pilar_terra", "martelo_quebra_guarda", "martelo_forja"],
	},
}

## Ataques e magias. Campos opcionais têm valores padrão em AbilityCast.
const ABILITIES := {
	# --- Espada -------------------------------------------------------------
	"espada_corte_cruzado": {
		"nome": "Corte Cruzado", "arma": "espada", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Dois cortes em X que abrem feridas no alvo.",
		"custo": 12, "recarga": 4.0, "preparo": 0.10,
		"dano": 1.35, "golpes": 2, "alcance": 3.2, "angulo": 120.0,
		"critico_bonus": 0.05,
		"status": [{"id": "sangramento", "chance": 0.35, "duracao": 5.0}],
		"vfx": {"runa": "ring", "cor": Color(0.90, 0.90, 0.85), "brilho": "spark", "tamanho": 1.4},
	},
	"espada_investida": {
		"nome": "Investida do Cavaleiro", "arma": "espada", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Avança quatro metros e atropela o inimigo com o ombro e a lâmina.",
		"custo": 18, "recarga": 8.0, "preparo": 0.08,
		"dano": 1.8, "golpes": 1, "alcance": 3.6, "angulo": 100.0,
		"movimento": 4.0,
		"status": [{"id": "atordoado", "chance": 0.30, "duracao": 0.9}],
		"vfx": {"runa": "chevron", "cor": Color(0.80, 0.85, 1.0), "brilho": "spark", "tamanho": 1.6},
	},
	"espada_lamina_solar": {
		"nome": "Lâmina Solar", "arma": "espada", "tipo": "magia",
		"elemento": "sagrado", "forma": "cone",
		"descricao": "Canaliza luz sagrada na lâmina e varre a frente com um arco dourado.",
		"custo": 26, "recarga": 10.0, "preparo": 0.22,
		"dano": 1.5, "golpes": 1, "alcance": 4.2, "angulo": 160.0,
		"escala_magia": 0.5,
		"status": [{"id": "queimadura", "chance": 0.5, "duracao": 4.0}],
		"vfx": {"runa": "magic_circle", "cor": Color(1.0, 0.92, 0.55), "brilho": "star", "tamanho": 1.8},
	},
	"espada_guarda": {
		"nome": "Guarda do Cavaleiro", "arma": "espada", "tipo": "defesa",
		"elemento": "sagrado", "forma": "buff",
		"descricao": "Ergue a lâmina e recebe um escudo que absorve dano por seis segundos.",
		"custo": 16, "recarga": 12.0, "preparo": 0.15,
		"status_self": [{"id": "escudo", "duracao": 6.0}, {"id": "regeneracao", "duracao": 5.0}],
		"vfx": {"runa": "hex", "cor": Color(0.75, 0.90, 1.0), "brilho": "glow", "tamanho": 1.5},
	},

	# --- Foice --------------------------------------------------------------
	"foice_ceifa_almas": {
		"nome": "Ceifa das Almas", "arma": "foice", "tipo": "ataque",
		"elemento": "sombra", "forma": "cone",
		"descricao": "Um arco largo que rasga o espírito e devolve vida a quem golpeia.",
		"custo": 15, "recarga": 5.0, "preparo": 0.16,
		"dano": 1.45, "golpes": 1, "alcance": 3.8, "angulo": 170.0,
		"roubo_de_vida_bonus": 0.08,
		"status": [{"id": "vulneravel", "chance": 0.40, "duracao": 4.0}],
		"vfx": {"runa": "rune_ring", "cor": Color(0.58, 0.28, 0.78), "brilho": "noise_streak", "tamanho": 1.7},
	},
	"foice_vortice": {
		"nome": "Vórtice Sombrio", "arma": "foice", "tipo": "magia",
		"elemento": "sombra", "forma": "circulo",
		"descricao": "Gira a foice abrindo um redemoinho de sombra que puxa e retarda inimigos.",
		"custo": 24, "recarga": 9.0, "preparo": 0.28,
		"dano": 1.2, "golpes": 2, "raio": 3.4,
		"status": [{"id": "lento", "chance": 0.8, "duracao": 3.0}],
		"vfx": {"runa": "magic_circle", "cor": Color(0.45, 0.20, 0.65), "brilho": "orb_sheet", "tamanho": 2.2},
	},
	"foice_colheita": {
		"nome": "Colheita Sangrenta", "arma": "foice", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Três ceifadas encadeadas; a vida drenada alimenta a próxima.",
		"custo": 28, "recarga": 11.0, "preparo": 0.12,
		"dano": 1.15, "golpes": 3, "alcance": 3.4, "angulo": 150.0,
		"roubo_de_vida_bonus": 0.15,
		"status": [{"id": "sangramento", "chance": 0.6, "duracao": 5.0}],
		"vfx": {"runa": "ring", "cor": Color(0.85, 0.20, 0.30), "brilho": "spark", "tamanho": 1.5},
	},
	"foice_veu": {
		"nome": "Véu da Ceifadora", "arma": "foice", "tipo": "defesa",
		"elemento": "sombra", "forma": "buff",
		"descricao": "Dissolve-se em fumaça por três segundos, ficando mais difícil de acertar.",
		"custo": 20, "recarga": 14.0, "preparo": 0.10,
		"status_self": [{"id": "fantasma", "duracao": 3.0}, {"id": "furia", "duracao": 6.0}],
		"vfx": {"runa": "hex", "cor": Color(0.50, 0.25, 0.70), "brilho": "noise_streak", "tamanho": 1.6},
	},

	# --- Manopla ------------------------------------------------------------
	"manopla_combo_meteoro": {
		"nome": "Combo Meteoro", "arma": "manoplas", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Três socos rápidos e um gancho ascendente que tira o alvo do chão.",
		"custo": 10, "recarga": 3.5, "preparo": 0.06,
		"dano": 0.85, "golpes": 3, "alcance": 2.4, "angulo": 100.0,
		"status": [{"id": "atordoado", "chance": 0.25, "duracao": 0.8}],
		"vfx": {"runa": "ring", "cor": Color(0.95, 0.65, 0.30), "brilho": "spark", "tamanho": 1.1},
	},
	"manopla_soco_sismico": {
		"nome": "Soco Sísmico", "arma": "manoplas", "tipo": "ataque",
		"elemento": "terra", "forma": "circulo",
		"descricao": "Golpeia o chão e abre uma cratera que atordoa quem estiver perto.",
		"custo": 22, "recarga": 8.5, "preparo": 0.20,
		"dano": 1.5, "golpes": 1, "raio": 3.2,
		"status": [{"id": "atordoado", "chance": 0.5, "duracao": 1.0}],
		"vfx": {"runa": "ring", "cor": Color(0.62, 0.45, 0.25), "brilho": "noise_streak", "tamanho": 2.0},
	},
	"manopla_guarda_ferro": {
		"nome": "Guarda de Ferro", "arma": "manoplas", "tipo": "defesa",
		"elemento": "terra", "forma": "buff",
		"descricao": "Cruza os braços: escudo e resistência por seis segundos.",
		"custo": 15, "recarga": 11.0, "preparo": 0.08,
		"status_self": [{"id": "escudo", "duracao": 6.0}],
		"vfx": {"runa": "hex", "cor": Color(0.70, 0.55, 0.35), "brilho": "glow", "tamanho": 1.4},
	},
	"manopla_contra_golpe": {
		"nome": "Contra-Golpe", "arma": "manoplas", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Apara e responde com um direto que alimenta a própria fúria.",
		"custo": 18, "recarga": 7.0, "preparo": 0.05,
		"dano": 1.2, "golpes": 1, "alcance": 2.6, "angulo": 90.0,
		"critico_bonus": 0.15,
		"status_self": [{"id": "furia", "duracao": 6.0}],
		"vfx": {"runa": "chevron", "cor": Color(1.0, 0.40, 0.25), "brilho": "spark", "tamanho": 1.2},
	},

	# --- Arco ---------------------------------------------------------------
	"arco_tiro_certeiro": {
		"nome": "Tiro Certeiro", "arma": "arco", "tipo": "ataque",
		"elemento": "fisico", "forma": "projetil",
		"descricao": "Uma flecha precisa que busca o ponto fraco do alvo.",
		"custo": 10, "recarga": 3.0, "preparo": 0.18,
		"dano": 2.0, "golpes": 1, "critico_bonus": 0.25,
		"projetil": {"velocidade": 34.0, "vida": 1.4, "raio": 0.30},
		"vfx": {"runa": "ring", "cor": Color(0.65, 0.90, 0.50), "brilho": "spark", "tamanho": 1.0},
	},
	"arco_chuva_flechas": {
		"nome": "Chuva de Flechas", "arma": "arco", "tipo": "ataque",
		"elemento": "fisico", "forma": "circulo",
		"descricao": "Dispara para o céu; flechas caem numa área marcada.",
		"custo": 24, "recarga": 9.0, "preparo": 0.32,
		"dano": 0.9, "golpes": 4, "raio": 3.8, "alcance": 12.0, "no_alvo": true,
		"status": [{"id": "sangramento", "chance": 0.5, "duracao": 4.0}],
		"vfx": {"runa": "rune_ring", "cor": Color(0.70, 0.85, 0.45), "brilho": "spark", "tamanho": 2.0},
	},
	"arco_flecha_venenosa": {
		"nome": "Flecha Venenosa", "arma": "arco", "tipo": "ataque",
		"elemento": "veneno", "forma": "projetil",
		"descricao": "Flecha embebida em toxina que corrói a vida do alvo.",
		"custo": 14, "recarga": 5.0, "preparo": 0.16,
		"dano": 1.3, "golpes": 1,
		"status": [{"id": "envenenado", "chance": 0.9, "duracao": 6.0}],
		"projetil": {"velocidade": 30.0, "vida": 1.4, "raio": 0.30},
		"vfx": {"runa": "ring", "cor": Color(0.45, 0.85, 0.30), "brilho": "spark", "tamanho": 1.0},
	},
	"arco_tiro_duplo": {
		"nome": "Tiro Duplo", "arma": "arco", "tipo": "ataque",
		"elemento": "fisico", "forma": "projetil",
		"descricao": "Duas flechas em sequência rápida, uma logo atrás da outra.",
		"custo": 16, "recarga": 6.0, "preparo": 0.12,
		"dano": 1.25, "golpes": 2,
		"projetil": {"velocidade": 32.0, "vida": 1.4, "raio": 0.28},
		"vfx": {"runa": "chevron", "cor": Color(0.75, 0.90, 0.60), "brilho": "spark", "tamanho": 1.1},
	},

	# --- Cajado -------------------------------------------------------------
	"cajado_bola_fogo": {
		"nome": "Bola de Fogo", "arma": "cajado", "tipo": "magia",
		"elemento": "fogo", "forma": "projetil",
		"descricao": "Uma esfera incandescente que explode ao tocar o alvo.",
		"custo": 18, "recarga": 4.0, "preparo": 0.24,
		"dano": 1.9, "golpes": 1,
		"status": [{"id": "queimadura", "chance": 0.8, "duracao": 4.0}],
		"projetil": {"velocidade": 26.0, "vida": 1.6, "raio": 0.55},
		"vfx": {"runa": "magic_circle", "cor": Color(1.0, 0.45, 0.15), "brilho": "orb_sheet", "tamanho": 1.8},
	},
	"cajado_tempestade": {
		"nome": "Tempestade Arcana", "arma": "cajado", "tipo": "magia",
		"elemento": "arcano", "forma": "circulo",
		"descricao": "Invoca uma explosão de energia bruta ao redor do conjurador.",
		"custo": 32, "recarga": 12.0, "preparo": 0.40,
		"dano": 1.4, "golpes": 3, "raio": 4.2,
		"status": [{"id": "vulneravel", "chance": 0.6, "duracao": 4.0}],
		"vfx": {"runa": "magic_circle", "cor": Color(0.60, 0.45, 1.0), "brilho": "orb_sheet", "tamanho": 2.6},
	},
	"cajado_raio_cadeia": {
		"nome": "Raio em Cadeia", "arma": "cajado", "tipo": "magia",
		"elemento": "raio", "forma": "projetil",
		"descricao": "Um relâmpago salta entre inimigos próximos.",
		"custo": 26, "recarga": 9.0, "preparo": 0.20,
		"dano": 1.5, "golpes": 2, "cadeia": 2,
		"status": [{"id": "choque", "chance": 0.7, "duracao": 2.5}],
		"projetil": {"velocidade": 40.0, "vida": 1.0, "raio": 0.5},
		"vfx": {"runa": "ring", "cor": Color(1.0, 0.90, 0.30), "brilho": "noise_streak", "tamanho": 1.6},
	},
	"cajado_escudo_arcano": {
		"nome": "Escudo Arcano", "arma": "cajado", "tipo": "defesa",
		"elemento": "arcano", "forma": "buff",
		"descricao": "Umbralha o corpo com uma barreira de mana que absorve dano.",
		"custo": 22, "recarga": 13.0, "preparo": 0.18,
		"status_self": [{"id": "escudo", "duracao": 6.0}, {"id": "regeneracao", "duracao": 5.0}],
		"vfx": {"runa": "hex", "cor": Color(0.60, 0.45, 1.0), "brilho": "glow", "tamanho": 1.6},
	},

	# --- Varinha ------------------------------------------------------------
	"varinha_dardo_magico": {
		"nome": "Dardo Mágico", "arma": "varinha", "tipo": "magia",
		"elemento": "arcano", "forma": "projetil",
		"descricao": "Um dardo rápido de mana pura, difícil de desviar.",
		"custo": 6, "recarga": 1.5, "preparo": 0.10,
		"dano": 1.1, "golpes": 1, "critico_bonus": 0.10,
		"projetil": {"velocidade": 38.0, "vida": 1.1, "raio": 0.25},
		"vfx": {"runa": "ring", "cor": Color(0.60, 0.45, 1.0), "brilho": "star", "tamanho": 0.9},
	},
	"varinha_prisao_gelo": {
		"nome": "Prisão de Gelo", "arma": "varinha", "tipo": "magia",
		"elemento": "gelo", "forma": "projetil",
		"descricao": "Um cristal que se rompe em gelo ao redor dos pés do alvo.",
		"custo": 14, "recarga": 6.0, "preparo": 0.18,
		"dano": 1.0, "golpes": 1,
		"status": [{"id": "congelado", "chance": 0.85, "duracao": 2.0}],
		"projetil": {"velocidade": 28.0, "vida": 1.4, "raio": 0.35},
		"vfx": {"runa": "rune_ring", "cor": Color(0.45, 0.80, 1.0), "brilho": "spark", "tamanho": 1.2},
	},
	"varinha_cura_menor": {
		"nome": "Cura Menor", "arma": "varinha", "tipo": "suporte",
		"elemento": "sagrado", "forma": "cura",
		"descricao": "Uma centelha de luz que fecha ferimentos leves.",
		"custo": 16, "recarga": 6.0, "preparo": 0.15,
		"cura": 28.0, "cura_escala": "magia",
		"status_self": [{"id": "regeneracao", "duracao": 4.0}],
		"vfx": {"runa": "heal_ring", "cor": Color(0.45, 0.95, 0.55), "brilho": "heal_glow", "tamanho": 1.3},
	},
	"varinha_teleporte": {
		"nome": "Teleporte Arcano", "arma": "varinha", "tipo": "defesa",
		"elemento": "arcano", "forma": "movimento",
		"descricao": "Some numa fumaça violeta e reaparece quatro metros à frente.",
		"custo": 12, "recarga": 5.0, "preparo": 0.05,
		"distancia": 4.5,
		"vfx": {"runa": "magic_circle", "cor": Color(0.70, 0.50, 1.0), "brilho": "star", "tamanho": 1.4},
	},

	# --- Tridente -----------------------------------------------------------
	"tridente_perfurar": {
		"nome": "Perfurar", "arma": "tridente", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Duas estocadas fundas que ignoram parte da defesa.",
		"custo": 12, "recarga": 4.0, "preparo": 0.12,
		"dano": 1.5, "golpes": 2, "alcance": 4.4, "angulo": 45.0,
		"ignora_defesa": 0.25,
		"vfx": {"runa": "chevron", "cor": Color(0.65, 0.80, 0.95), "brilho": "spark", "tamanho": 1.2},
	},
	"tridente_mare": {
		"nome": "Maré Violenta", "arma": "tridente", "tipo": "ataque",
		"elemento": "agua", "forma": "cone",
		"descricao": "Um giro baixo que varre e encharca quem estiver perto.",
		"custo": 20, "recarga": 7.0, "preparo": 0.20,
		"dano": 1.25, "golpes": 2, "alcance": 4.0, "angulo": 180.0,
		"status": [{"id": "molhado", "chance": 1.0, "duracao": 5.0},
			{"id": "lento", "chance": 0.4, "duracao": 2.0}],
		"vfx": {"runa": "ring", "cor": Color(0.30, 0.62, 0.95), "brilho": "noise_streak", "tamanho": 1.8},
	},
	"tridente_trovao": {
		"nome": "Chamado do Trovão", "arma": "tridente", "tipo": "magia",
		"elemento": "raio", "forma": "circulo",
		"descricao": "Ergue o tridente e chama um relâmpago sobre a área marcada.",
		"custo": 28, "recarga": 11.0, "preparo": 0.30,
		"dano": 1.7, "golpes": 1, "raio": 3.6, "alcance": 8.0, "no_alvo": true,
		"status": [{"id": "choque", "chance": 0.8, "duracao": 2.5}],
		"vfx": {"runa": "magic_circle", "cor": Color(1.0, 0.90, 0.30), "brilho": "noise_streak", "tamanho": 2.0},
	},
	"tridente_guarda_mare": {
		"nome": "Guarda da Maré", "arma": "tridente", "tipo": "defesa",
		"elemento": "agua", "forma": "buff",
		"descricao": "Uma cortina de água circula o corpo, amortecendo golpes.",
		"custo": 18, "recarga": 12.0, "preparo": 0.15,
		"status_self": [{"id": "escudo", "duracao": 6.0}],
		"vfx": {"runa": "hex", "cor": Color(0.30, 0.62, 0.95), "brilho": "glow", "tamanho": 1.5},
	},

	# --- Duas Adagas --------------------------------------------------------
	"adagas_danca": {
		"nome": "Dança das Lâminas", "arma": "adagas", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Quatro cortes alternando as mãos, cada um mais rápido que o anterior.",
		"custo": 10, "recarga": 3.0, "preparo": 0.05,
		"dano": 0.75, "golpes": 4, "alcance": 2.3, "angulo": 100.0,
		"critico_bonus": 0.10,
		"vfx": {"runa": "ring", "cor": Color(0.80, 0.40, 0.55), "brilho": "spark", "tamanho": 1.0},
	},
	"adagas_sombras": {
		"nome": "Golpe nas Sombras", "arma": "adagas", "tipo": "ataque",
		"elemento": "sombra", "forma": "cone",
		"descricao": "Desliza pelas costas do alvo e crava as duas lâminas no ponto vital.",
		"custo": 16, "recarga": 6.5, "preparo": 0.08,
		"dano": 2.2, "golpes": 1, "alcance": 2.8, "angulo": 60.0,
		"critico_bonus": 0.35, "movimento": 2.5,
		"status": [{"id": "vulneravel", "chance": 0.5, "duracao": 4.0}],
		"vfx": {"runa": "hex", "cor": Color(0.50, 0.20, 0.60), "brilho": "noise_streak", "tamanho": 1.3},
	},
	"adagas_toxina": {
		"nome": "Toxina Letal", "arma": "adagas", "tipo": "ataque",
		"elemento": "veneno", "forma": "cone",
		"descricao": "Um corte leve que injeta veneno concentrado.",
		"custo": 14, "recarga": 5.0, "preparo": 0.08,
		"dano": 1.0, "golpes": 1, "alcance": 2.2, "angulo": 80.0,
		"status": [{"id": "envenenado", "chance": 1.0, "duracao": 6.0}],
		"vfx": {"runa": "ring", "cor": Color(0.45, 0.85, 0.30), "brilho": "spark", "tamanho": 1.0},
	},
	"adagas_passo_fantasma": {
		"nome": "Passo Fantasma", "arma": "adagas", "tipo": "defesa",
		"elemento": "sombra", "forma": "movimento",
		"descricao": "Um passo curto entre as sombras, ficando esquivo por instantes.",
		"custo": 12, "recarga": 5.5, "preparo": 0.04,
		"distancia": 4.0,
		"status_self": [{"id": "fantasma", "duracao": 3.0}],
		"vfx": {"runa": "magic_circle", "cor": Color(0.60, 0.30, 0.70), "brilho": "noise_streak", "tamanho": 1.2},
	},

	# --- Clavas -------------------------------------------------------------
	"clavas_golpe_demolidor": {
		"nome": "Golpe Demolidor", "arma": "clava", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Um golpe descendente pesado que quebra a guarda do alvo.",
		"custo": 14, "recarga": 4.5, "preparo": 0.26,
		"dano": 2.0, "golpes": 1, "alcance": 3.2, "angulo": 120.0,
		"status": [{"id": "atordoado", "chance": 0.5, "duracao": 1.1}],
		"vfx": {"runa": "ring", "cor": Color(0.72, 0.52, 0.30), "brilho": "noise_streak", "tamanho": 1.5},
	},
	"clavas_terremoto": {
		"nome": "Terremoto", "arma": "clava", "tipo": "ataque",
		"elemento": "terra", "forma": "circulo",
		"descricao": "Bate as duas clavas no chão e derruba todos ao redor.",
		"custo": 26, "recarga": 10.0, "preparo": 0.34,
		"dano": 1.6, "golpes": 1, "raio": 4.0,
		"status": [{"id": "atordoado", "chance": 0.6, "duracao": 1.2}],
		"vfx": {"runa": "ring", "cor": Color(0.62, 0.45, 0.25), "brilho": "noise_streak", "tamanho": 2.4},
	},
	"clavas_furia": {
		"nome": "Fúria Selvagem", "arma": "clava", "tipo": "defesa",
		"elemento": "fisico", "forma": "buff",
		"descricao": "Ruge e entra em fúria, aumentando dano e velocidade por oito segundos.",
		"custo": 20, "recarga": 14.0, "preparo": 0.15,
		"status_self": [{"id": "furia", "duracao": 8.0}],
		"vfx": {"runa": "hex", "cor": Color(0.95, 0.30, 0.22), "brilho": "glow", "tamanho": 1.6},
	},
	"clavas_esmagar": {
		"nome": "Esmagar", "arma": "clava", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Um único golpe brutal com chance alta de crítico.",
		"custo": 18, "recarga": 7.0, "preparo": 0.30,
		"dano": 2.6, "golpes": 1, "alcance": 3.0, "angulo": 100.0,
		"critico_bonus": 0.20,
		"status": [{"id": "vulneravel", "chance": 0.7, "duracao": 4.0}],
		"vfx": {"runa": "chevron", "cor": Color(0.95, 0.70, 0.35), "brilho": "spark", "tamanho": 1.4},
	},

	# --- Martelo ------------------------------------------------------------
	"martelo_onda_choque": {
		"nome": "Onda de Choque", "arma": "martelo", "tipo": "ataque",
		"elemento": "terra", "forma": "circulo",
		"descricao": "Bate o martelo no chão e propaga uma onda que derruba quem estiver perto.",
		"custo": 18, "recarga": 6.0, "preparo": 0.30,
		"dano": 1.6, "golpes": 1, "raio": 3.6,
		"status": [{"id": "atordoado", "chance": 0.45, "duracao": 1.0}],
		"vfx": {"runa": "ring", "cor": Color(0.85, 0.66, 0.30), "brilho": "noise_streak", "tamanho": 2.2},
	},
	"martelo_pilar_terra": {
		"nome": "Pilar de Terra", "arma": "martelo", "tipo": "magia",
		"elemento": "terra", "forma": "circulo",
		"descricao": "Ergue uma coluna de pedra sob o alvo marcado.",
		"custo": 24, "recarga": 9.0, "preparo": 0.36,
		"dano": 1.9, "golpes": 1, "raio": 2.6, "alcance": 8.0, "no_alvo": true,
		"status": [{"id": "lento", "chance": 0.6, "duracao": 3.0}],
		"vfx": {"runa": "rune_ring", "cor": Color(0.62, 0.45, 0.25), "brilho": "spark", "tamanho": 1.8},
	},
	"martelo_quebra_guarda": {
		"nome": "Quebra-Guarda", "arma": "martelo", "tipo": "ataque",
		"elemento": "fisico", "forma": "cone",
		"descricao": "Um golpe ascendente que ignora parte da defesa e deixa o alvo exposto.",
		"custo": 20, "recarga": 8.0, "preparo": 0.24,
		"dano": 2.2, "golpes": 1, "alcance": 3.2, "angulo": 110.0,
		"ignora_defesa": 0.40,
		"status": [{"id": "vulneravel", "chance": 0.8, "duracao": 4.0}],
		"vfx": {"runa": "chevron", "cor": Color(0.90, 0.75, 0.45), "brilho": "spark", "tamanho": 1.5},
	},
	"martelo_forja": {
		"nome": "Forja de Guerra", "arma": "martelo", "tipo": "defesa",
		"elemento": "terra", "forma": "buff",
		"descricao": "Finca os pés e aquece o corpo: escudo e fúria ao mesmo tempo.",
		"custo": 22, "recarga": 15.0, "preparo": 0.18,
		"status_self": [{"id": "escudo", "duracao": 6.0}, {"id": "furia", "duracao": 8.0}],
		"vfx": {"runa": "hex", "cor": Color(0.90, 0.55, 0.25), "brilho": "glow", "tamanho": 1.6},
	},
}

## Apelidos aceitos para os nomes citados no design e na conversa.
## "manopla", "duas_adagas" e "clavas" caem nos ids canônicos de WeaponData.
const WEAPON_ALIASES := {
	"manopla": "manoplas",
	"duas_adagas": "adagas",
	"clavas": "clava",
}

## As nove famílias oficiais do design (o cajado é uma extensão opcional).
const OFFICIAL_WEAPONS := [
	"espada", "arco", "manoplas", "martelo", "foice",
	"tridente", "adagas", "varinha", "clava",
]

static func weapon_ids() -> Array:
	return WEAPONS.keys()

static func official_weapon_ids() -> Array:
	return OFFICIAL_WEAPONS.duplicate()

## Total de habilidades das nove famílias oficiais (esperado: 36).
static func official_ability_count() -> int:
	var total := 0
	for id in OFFICIAL_WEAPONS:
		total += abilities_of(id).size()
	return total

## Converte um apelido no id canônico (retorna o próprio id se já for válido).
static func resolve_weapon_id(id: String) -> String:
	if WEAPONS.has(id):
		return id
	return str(WEAPON_ALIASES.get(id, id))

static func abilities_of(weapon_id: String) -> Array:
	var weapon: Dictionary = WEAPONS.get(resolve_weapon_id(weapon_id), {})
	return weapon.get("habilidades", [])

static func ability(id: String) -> Dictionary:
	return ABILITIES.get(id, {})

static func element_color(id: String) -> Color:
	var element: Dictionary = ELEMENTS.get(id, {})
	return element.get("cor", Color.WHITE)

static func status_name(id: String) -> String:
	var status: Dictionary = STATUS.get(id, {})
	return status.get("nome", id.capitalize())

## Valida o catálogo: ids de habilidade, armas e status devem existir.
## Retorna uma lista de erros (vazia quando tudo está consistente).
static func validate() -> Array:
	var errors: Array = []
	for alias in WEAPON_ALIASES:
		if not WEAPONS.has(WEAPON_ALIASES[alias]):
			errors.append("Apelido '%s' aponta para arma ausente '%s'." % [alias, WEAPON_ALIASES[alias]])
	for weapon_id in WEAPONS:
		var weapon: Dictionary = WEAPONS[weapon_id]
		var combo: Array = weapon.get("combo", [])
		if combo.is_empty():
			errors.append("Arma '%s' sem combo básico." % weapon_id)
		for ability_id in weapon.get("habilidades", []):
			if not ABILITIES.has(ability_id):
				errors.append("Arma '%s' aponta para habilidade ausente '%s'." % [weapon_id, ability_id])
				continue
			var ability: Dictionary = ABILITIES[ability_id]
			if ability.get("arma", "") != weapon_id:
				errors.append("Habilidade '%s' tem arma '%s' diferente de '%s'." % [ability_id, ability.get("arma", ""), weapon_id])
			for status_entry in ability.get("status", []):
				if not STATUS.has(status_entry.get("id", "")):
					errors.append("Habilidade '%s' usa status desconhecido '%s'." % [ability_id, status_entry.get("id", "")])
			for status_entry in ability.get("status_self", []):
				if not STATUS.has(status_entry.get("id", "")):
					errors.append("Habilidade '%s' usa status próprio desconhecido '%s'." % [ability_id, status_entry.get("id", "")])
			if not ELEMENTS.has(ability.get("elemento", "")):
				errors.append("Habilidade '%s' usa elemento desconhecido '%s'." % [ability_id, ability.get("elemento", "")])
	for ability_id in ABILITIES:
		var ability: Dictionary = ABILITIES[ability_id]
		if not WEAPONS.has(ability.get("arma", "")):
			errors.append("Habilidade '%s' aponta para arma ausente '%s'." % [ability_id, ability.get("arma", "")])
	return errors
