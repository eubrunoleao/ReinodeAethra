class_name ProgressionData
extends RefCounted
## Catálogo de progressão do jogador: raças, classes e subclasses,
## com os modificadores de atributos de cada escolha.
##
## Regras do sistema:
## - a raça é escolhida na criação do personagem;
## - a classe é escolhida no nível 5;
## - a subclasse é escolhida no nível 35.
##
## Os atributos finais são somados em PlayerProfile.stats().

const CLASS_LEVEL := 5
const SUBCLASS_LEVEL := 35

## Ordem de exibição na ficha do jogador.
const STAT_KEYS := ["forca", "magia", "mana", "defesa", "agilidade", "roubo_de_vida"]

const STAT_NAMES := {
	"forca": "Força",
	"magia": "Magia",
	"mana": "Mana",
	"defesa": "Defesa",
	"agilidade": "Agilidade",
	"roubo_de_vida": "Roubo de Vida",
}

## Valores iniciais de qualquer personagem, antes de raça/classe/nível.
const BASE_STATS := {
	"forca": 5,
	"magia": 5,
	"mana": 100,
	"defesa": 5,
	"agilidade": 5,
	"roubo_de_vida": 0,
}

## Peso de cada atributo na medição de poder de uma escolha.
## 1 ponto = +1 em Força/Magia/Defesa/Agilidade, +10 de Mana ou +0,5% de
## Roubo de Vida. Com isso, toda raça vale 7 pontos, toda classe 11 e toda
## subclasse 13: qualquer combinação termina com o mesmo poder total.
const POWER_WEIGHTS := {
	"forca": 1.0,
	"magia": 1.0,
	"mana": 0.1,
	"defesa": 1.0,
	"agilidade": 1.0,
	"roubo_de_vida": 2.0,
}

const RACE_POWER := 7.0
const CLASS_POWER := 11.0
const SUBCLASS_POWER := 13.0

## As seis raças jogáveis (ids iguais às pastas em res://characters).
const RACES := {
	"humano": {
		"nome": "Humano",
		"descricao": "Versáteis e ambiciosos: um pouco de tudo, sem fraqueza marcante.",
		"arma_afinidade": "espada",
		"bonus": {"forca": 1, "magia": 1, "defesa": 1, "agilidade": 1, "mana": 30},
	},
	"elfo": {
		"nome": "Elfo",
		"descricao": "Longevo e sintonizado com a magia, ágil como o vento da floresta.",
		"arma_afinidade": "arco",
		"bonus": {"magia": 3, "agilidade": 2, "mana": 20},
	},
	"anao": {
		"nome": "Anão",
		"descricao": "Pequeno no corpo, gigante na resistência e na força bruta.",
		"arma_afinidade": "martelo",
		"bonus": {"forca": 2, "defesa": 5, "agilidade": -1, "mana": 10},
	},
	"orc": {
		"nome": "Orc",
		"descricao": "Nascido para a guerra: força e vigor que intimidam qualquer inimigo.",
		"arma_afinidade": "clava",
		"bonus": {"forca": 5, "defesa": 2, "magia": -1, "agilidade": 1},
	},
	"draconiano": {
		"nome": "Draconiano",
		"descricao": "Herdeiro do fogo ancestral: magia poderosa correndo no sangue.",
		"arma_afinidade": "manoplas",
		"bonus": {"forca": 2, "magia": 3, "mana": 20},
	},
	"sombrio": {
		"nome": "Sombrio",
		"descricao": "Nascido entre o véu e a sombra, alimenta-se da energia dos outros.",
		"arma_afinidade": "foice",
		"bonus": {"magia": 2, "agilidade": 1, "roubo_de_vida": 2},
	},
}

## Classes escolhidas no nível 5.
const CLASSES := {
	"guerreiro": {
		"nome": "Guerreiro",
		"descricao": "Combatente de linha de frente que troca dano e protege os aliados.",
		"bonus": {"forca": 6, "defesa": 4, "mana": 10},
	},
	"mago": {
		"nome": "Mago",
		"descricao": "Conjurador arcano de grande poder, mas de defesa frágil.",
		"bonus": {"magia": 6, "mana": 50},
	},
	"arqueiro": {
		"nome": "Arqueiro",
		"descricao": "Especialista em golpes à distância, rápido e preciso.",
		"bonus": {"agilidade": 5, "forca": 2, "mana": 40},
	},
	"clerigo": {
		"nome": "Clérigo",
		"descricao": "Guia sagrado que equilibra cura, proteção e fé.",
		"bonus": {"magia": 4, "defesa": 2, "mana": 50},
	},
	"assassino": {
		"nome": "Assassino",
		"descricao": "Golpeia de onde não se espera e recupera vida com cada acerto.",
		"bonus": {"agilidade": 4, "forca": 3, "roubo_de_vida": 2},
	},
	"bruxo": {
		"nome": "Bruxo",
		"descricao": "Drena a essência dos inimigos com magia proibida.",
		"bonus": {"magia": 5, "roubo_de_vida": 2, "mana": 20},
	},
}

## Subclasses escolhidas no nível 35, cada uma pertencente a uma classe.
const SUBCLASSES := {
	"campeao": {
		"nome": "Campeão", "classe": "guerreiro",
		"descricao": "A muralha do grupo: mais força e defesa para aguentar o front.",
		"bonus": {"forca": 6, "defesa": 3, "mana": 40},
	},
	"berserker": {
		"nome": "Berserker", "classe": "guerreiro",
		"descricao": "Troca a guarda pela fúria: dano alto e vida roubada a cada golpe.",
		"bonus": {"forca": 8, "agilidade": 2, "roubo_de_vida": 1, "mana": 10},
	},
	"arquimago": {
		"nome": "Arquimago", "classe": "mago",
		"descricao": "Mestre absoluto do arcano, com mana quase inesgotável.",
		"bonus": {"magia": 8, "mana": 50},
	},
	"piromante": {
		"nome": "Piromante", "classe": "mago",
		"descricao": "Canaliza o fogo bruto: magia intensa com um toque de força.",
		"bonus": {"magia": 6, "forca": 2, "mana": 50},
	},
	"atirador": {
		"nome": "Atirador de Elite", "classe": "arqueiro",
		"descricao": "Cada flecha encontra um ponto fraco, de longe.",
		"bonus": {"agilidade": 6, "forca": 3, "mana": 40},
	},
	"rastreador": {
		"nome": "Rastreador", "classe": "arqueiro",
		"descricao": "Sobrevive de emboscada e perseguição, recuperando vida no caminho.",
		"bonus": {"agilidade": 4, "magia": 2, "roubo_de_vida": 1, "mana": 50},
	},
	"sacerdote": {
		"nome": "Sacerdote", "classe": "clerigo",
		"descricao": "Canal da divindade: cura poderosa e mana generosa.",
		"bonus": {"magia": 6, "defesa": 2, "mana": 50},
	},
	"paladino": {
		"nome": "Paladino", "classe": "clerigo",
		"descricao": "Fé armada: protege com o escudo e pune com a espada.",
		"bonus": {"defesa": 6, "forca": 5, "magia": 2},
	},
	"sombra": {
		"nome": "Sombra", "classe": "assassino",
		"descricao": "Ninguém o vê chegar, e poucos sobrevivem ao golpe.",
		"bonus": {"agilidade": 6, "roubo_de_vida": 2, "mana": 30},
	},
	"veneno": {
		"nome": "Mestre dos Venenos", "classe": "assassino",
		"descricao": "Cada lâmina carrega toxinas que drenam a vida do alvo.",
		"bonus": {"agilidade": 3, "magia": 3, "roubo_de_vida": 2, "mana": 30},
	},
	"necromante": {
		"nome": "Necromante", "classe": "bruxo",
		"descricao": "Comanda a morte e se alimenta dela.",
		"bonus": {"magia": 6, "mana": 30, "roubo_de_vida": 2},
	},
	"feiticeiro": {
		"nome": "Feiticeiro", "classe": "bruxo",
		"descricao": "Magia bruta e imprevisível, alimentada por mana abundante.",
		"bonus": {"magia": 8, "mana": 50},
	},
}

static func class_ids() -> Array:
	return CLASSES.keys()

static func subclasses_of(class_id: String) -> Array:
	var result: Array = []
	for id in SUBCLASSES:
		var def: Dictionary = SUBCLASSES[id]
		if def.get("classe", "") == class_id:
			result.append(id)
	return result

static func race_name(id: String) -> String:
	var def: Dictionary = RACES.get(id, {})
	return def.get("nome", id.capitalize())

## Família de arma com afinidade racial (ex.: "humano" -> "espada").
static func race_affinity(id: String) -> String:
	var def: Dictionary = RACES.get(id, {})
	return str(def.get("arma_afinidade", ""))

static func class_name_of(id: String) -> String:
	var def: Dictionary = CLASSES.get(id, {})
	return def.get("nome", "")

static func subclass_name_of(id: String) -> String:
	var def: Dictionary = SUBCLASSES.get(id, {})
	return def.get("nome", "")

## Texto curto dos bônus, ex.: "Força +6, Defesa +4, Mana +20".
static func bonus_text(bonus: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key in STAT_KEYS:
		if not bonus.has(key):
			continue
		var value := int(bonus[key])
		if value == 0:
			continue
		parts.append(_format_bonus(key, value))
	return ", ".join(parts)

static func _format_bonus(key: String, value: int) -> String:
	var prefix := "+" if value > 0 else ""
	var suffix := "%" if key == "roubo_de_vida" else ""
	return "%s %s%d%s" % [STAT_NAMES.get(key, key), prefix, value, suffix]

## Poder total de uma escolha: soma dos atributos multiplicados pelo peso.
## Raças, classes e subclasses de uma mesma camada devem ter o mesmo valor.
static func power_score(bonus: Dictionary) -> float:
	var total := 0.0
	for key in bonus:
		total += float(bonus[key]) * float(POWER_WEIGHTS.get(key, 1.0))
	return total
