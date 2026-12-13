class_name WeaponData
extends RefCounted
## Catálogo das nove famílias de armas de Aethra.
##
## Regra fundamental (não negociável): todas as seis raças podem utilizar
## todas as nove famílias. A afinidade racial é apenas eficiência extra na
## família correspondente; nunca bloqueia equipamento.
##
## A afinidade canônica de cada raça fica em
## ProgressionData.RACES[raça]["arma_afinidade"].
##
## Identidade visual: Aethra_9_Armas_Conceito_Visual.pdf (concept art,
## não modelo final de produção).

## Bônus provisório de eficiência quando a raça é afim à arma.
## PENDENTE DE APROVAÇÃO: nenhum documento define o valor final.
const RACIAL_AFFINITY_BONUS := 0.10

const WEAPONS := {
	"espada": {
		"nome": "Espada",
		"familia": "Espadas",
		"visual": "Lâmina azul-cristal com guarda dourada, gema luminosa no punho e runas na lâmina.",
		"descricao": "Arma equilibrada de uma mão: lâmina reta, leve e versátil.",
		"estilo": "Cortes encadeados, estocadas e aparo; combo fluido de três a quatro golpes.",
		"alcance": "curto",
		"velocidade": "média",
		"caracteristicas": ["Equilíbrio entre dano e defesa", "Combo rápido com aparo", "Compatível com escudo"],
		"vantagens": ["Fácil de aprender", "Boa em duelos e em grupos", "Sinergia com habilidades de guarda"],
		"limitacoes": ["Sem alcance para inimigos distantes", "Dano por golpe menor que o de armas pesadas"],
		"classes_sugeridas": ["guerreiro", "clerigo", "assassino"],
		"progressao": "Mestria em combos e posturas: guarda, investida e contra-ataque.",
	},
	"arco": {
		"nome": "Arco",
		"familia": "Arcos",
		"visual": "Arco longo de madeira viva com folhas e veios verdes luminosos; corda de luz.",
		"descricao": "Arma à distância de duas mãos, feita para precisão e mobilidade.",
		"estilo": "Tiro carregado, reposicionamento constante e controle de distância.",
		"alcance": "longo",
		"velocidade": "média",
		"caracteristicas": ["Carga de flecha", "Mira precisa", "Mobilidade durante o tiro"],
		"vantagens": ["Alcance seguro", "Excelente para kiting", "Escala com Agilidade"],
		"limitacoes": ["Dano por tiro menor contra alvos blindados", "Intervalo entre disparos"],
		"classes_sugeridas": ["arqueiro", "assassino"],
		"progressao": "Tipos de flecha (perfurante, elemental, atordoante) e mira carregada.",
	},
	"manoplas": {
		"nome": "Manoplas",
		"familia": "Manoplas",
		"visual": "Manoplas de placas escuras com núcleo de magma vermelho-alaranjado e runas dracônicas.",
		"descricao": "Luvas de combate pesadas, forjadas para socos, agarres e impacto.",
		"estilo": "Corpo a corpo agressivo: jabs, ganchos e golpes carregados.",
		"alcance": "curto",
		"velocidade": "média",
		"caracteristicas": ["Golpes múltiplos", "Resistência a impacto", "Carga elemental no punho"],
		"vantagens": ["Dano alto em curta distância", "Ótima contra guarda", "Não depende de munição"],
		"limitacoes": ["Precisa chegar perto", "Sem defesa à distância"],
		"classes_sugeridas": ["guerreiro", "assassino"],
		"progressao": "Combos de socos, carga elemental e agarres.",
	},
	"foice": {
		"nome": "Foice",
		"familia": "Foices",
		"visual": "Foice curva de lâmina violeta-escura, crânio ornamentado na base e névoa sombria.",
		"descricao": "Arma de haste com lâmina em meia-lua, feita para golpes ceifadores.",
		"estilo": "Golpes amplos em arco, corte de grupos e drenagem de vida.",
		"alcance": "médio",
		"velocidade": "lenta",
		"caracteristicas": ["Ataque em área", "Dreno de vida", "Marcas de colheita"],
		"vantagens": ["Acerta vários inimigos", "Sustenta o usuário ao drenar", "Controle de área"],
		"limitacoes": ["Lenta", "Janelas longas de recuperação"],
		"classes_sugeridas": ["bruxo", "assassino"],
		"progressao": "Giros, ceifas amplas e marcas que amplificam a drenagem.",
	},
	"martelo": {
		"nome": "Martelo Gigante",
		"familia": "Martelos Gigantes",
		"visual": "Cabeça maciça de metal dourado com runas, cabo de couro trançado e energia âmbar.",
		"descricao": "Arma pesada de duas mãos, feita para esmagar e quebrar guarda.",
		"estilo": "Golpes lentos e devastadores, com impacto em área.",
		"alcance": "curto",
		"velocidade": "lenta",
		"caracteristicas": ["Dano massivo", "Quebra de guarda", "Onda de choque no impacto"],
		"vantagens": ["Maior dano por golpe", "Rompe escudos e posturas", "Impacto em área"],
		"limitacoes": ["Muito lento", "Errar custa caro", "Alto consumo de stamina"],
		"classes_sugeridas": ["guerreiro"],
		"progressao": "Cargas, golpes sísmicos e martelos de guerra.",
	},
	"clava": {
		"nome": "Clava",
		"familia": "Clavas",
		"visual": "Clava de madeira escura com espinhos de metal e brilho azul-violeta nas pontas.",
		"descricao": "Arma bruta de uma mão, simples e pesada.",
		"estilo": "Golpes violentos e pressão constante, sem floreio.",
		"alcance": "curto",
		"velocidade": "média",
		"caracteristicas": ["Dano bruto", "Espinhos", "Boa em multidões"],
		"vantagens": ["Dano alto sem depender de precisão", "Simples de usar", "Boa em multidões"],
		"limitacoes": ["Sem precisão fina", "Sem defesa própria"],
		"classes_sugeridas": ["guerreiro"],
		"progressao": "Espinhos, infusões elementais e arremesso.",
	},
	"adagas": {
		"nome": "Duas Adagas",
		"familia": "Adagas",
		"visual": "Par de adagas curvas de lâmina azul-prateada, guarda em forma de asa e gema azul.",
		"descricao": "Duas lâminas curtas, leves e independentes.",
		"estilo": "Rápido e furtivo: golpes duplos, esquiva e mobilidade.",
		"alcance": "curto",
		"velocidade": "rápida",
		"caracteristicas": ["Golpes duplos", "Alta velocidade", "Furtividade"],
		"vantagens": ["Velocidade alta", "Forte com crítico e furtividade", "Duas mãos independentes"],
		"limitacoes": ["Dano baixo por golpe", "Alcance mínimo", "Exige proximidade"],
		"classes_sugeridas": ["assassino", "guerreiro"],
		"progressao": "Toxinas, combos duplos e golpes furtivos.",
	},
	"varinha": {
		"nome": "Varinha Mágica",
		"familia": "Varinhas",
		"visual": "Varinha espiral de madeira retorcida com cristal violeta no topo e aura de energia.",
		"descricao": "Canalizador arcano de uma mão para conjuração.",
		"estilo": "Magia à distância: projéteis, buffs, controle e elementos.",
		"alcance": "médio",
		"velocidade": "média",
		"caracteristicas": ["Conjuração", "Escala com Magia e Mana", "Encantamentos"],
		"vantagens": ["Poder mágico alto", "Grande variedade de feitiços", "Funciona com grimório"],
		"limitacoes": ["Frágil no corpo a corpo", "Depende de mana"],
		"classes_sugeridas": ["mago", "bruxo", "clerigo"],
		"progressao": "Grimório, encantamentos e especialização elemental.",
	},
	"tridente": {
		"nome": "Tridente",
		"familia": "Tridentes",
		"visual": "Tridente de metal dourado-azulado com três pontas luminosas e gema central.",
		"descricao": "Arma de haste de duas mãos com três pontas.",
		"estilo": "Estocadas de alcance médio, controle de espaço e combate aquático.",
		"alcance": "médio",
		"velocidade": "média",
		"caracteristicas": ["Alcance maior que a espada", "Golpes em cone", "Bônus na água"],
		"vantagens": ["Mantém o inimigo a distância", "Ótimo contra grupos", "Bônus em terreno aquático"],
		"limitacoes": ["Menos defensivo que escudo", "Exige bom espaçamento"],
		"classes_sugeridas": ["guerreiro", "clerigo"],
		"progressao": "Arremesso, redemoinho e marés elementais.",
	},
	"cajado": {
		"nome": "Cajado",
		"familia": "Cajados",
		"visual": "Cajado alto de madeira retorcida com cristal flutuante, runas entalhadas e aura elemental.",
		"descricao": "Arma mágica de duas mãos para canalizar feitiços poderosos.",
		"estilo": "Conjuração à distância, áreas de efeito e controle elemental.",
		"alcance": "longo",
		"velocidade": "média",
		"caracteristicas": ["Escala com Magia e Mana", "Feitiços em área", "Conjurador de duas mãos"],
		"vantagens": ["Maior poder mágico", "Controle de área", "Sinergia com grimório"],
		"limitacoes": ["Frágil no corpo a corpo", "Depende de mana"],
		"classes_sugeridas": ["mago", "clerigo", "bruxo"],
		"progressao": "Elementos, áreas ampliadas e invocações.",
	},
}

## Todos os ids de famílias de arma.
## As nove famílias OFICIAIS da prancha Aethra_9_Armas_Conceito_Visual.pdf.
## O "cajado" existe em WEAPONS como arma extra herdada do sistema de combate,
## mas não faz parte do catálogo oficial de itens.
const OFFICIAL_FAMILIES := [
	"espada", "arco", "manoplas", "foice", "martelo",
	"clava", "adagas", "varinha", "tridente",
]

static func ids() -> Array:
	return OFFICIAL_FAMILIES.duplicate()

## Todos os ids, incluindo armas extras que não estão na prancha oficial.
static func all_ids() -> Array:
	return WEAPONS.keys()

## Ficha completa de uma família (vazio se o id não existe).
static func get_weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, {})

## Nome de exibição ("Duas Adagas", "Martelo Gigante"...).
static func name_of(id: String) -> String:
	var def: Dictionary = WEAPONS.get(id, {})
	return str(def.get("nome", id.capitalize()))

## Arma de afinidade da raça, lida do catálogo de progressão.
static func race_affinity(race_id: String) -> String:
	return ProgressionData.race_affinity(race_id)

## Raça afim a uma arma (vazio se nenhuma).
static func affinity_race(weapon_id: String) -> String:
	for race_id in ProgressionData.RACES:
		if race_affinity(race_id) == weapon_id:
			return race_id
	return ""

## Toda raça pode usar toda arma: só valida se os dois ids existem.
static func can_use(race_id: String, weapon_id: String) -> bool:
	return ProgressionData.RACES.has(race_id) and WEAPONS.has(weapon_id)

## A raça tem afinidade racial com a família?
static func has_racial_affinity(race_id: String, weapon_id: String) -> bool:
	return race_affinity(race_id) == weapon_id

## Multiplicador de eficiência. Afinidade = melhoria; nunca bloqueio.
static func efficiency_multiplier(race_id: String, weapon_id: String) -> float:
	if has_racial_affinity(race_id, weapon_id):
		return 1.0 + RACIAL_AFFINITY_BONUS
	return 1.0

## Arma inicial sugerida na criação do personagem.
static func starter_weapon(race_id: String) -> String:
	return race_affinity(race_id)
