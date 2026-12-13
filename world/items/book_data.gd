class_name BookData
extends RefCounted
## Os 40 Livros de Adição de Aethra.
##
## Fonte visual: Aethra_40_Livros_Conceito_Visual.pdf.
## A prancha define a quantidade e a divisão oficial:
##   20 comuns · 16 épicos · 4 lendários.
##
## Nomes, descrições e efeitos foram derivados do emblema de cada capa
## (gema, sol, folha, pata, espada, escudo, vórtice, elixir, crânio...).
## Os VALORES dos bônus são uma proposta de balanceamento e continuam
## sujeitos a aprovação: a prancha não define números.
##
## Cada livro é um consumível permanente e só pode ser aplicado uma vez.

const ORIGEM := "Aethra_40_Livros_Conceito_Visual.pdf"
const TOTAL := 40
const COUNTS := {"comum": 20, "epica": 16, "lendaria": 4}

## Índice em ItemData.Rarity.
const RARITY_INDEX := {"comum": 0, "epica": 3, "lendaria": 4}
const RARITY_LABEL := {"comum": "Comum", "epica": "Épico", "lendaria": "Lendário"}
const RARITY_ORDER := ["comum", "epica", "lendaria"]

## Aparência geral descrita na prancha (não são nomes de item).
const VISUAL := {
	"comum": "Capa castanha, ferragens douradas, emblema distinto e brilho azul discreto.",
	"epica": "Tema roxo/violeta, gemas e runas luminosas, um símbolo diferente por capa.",
	"lendaria": "Acabamento dourado, ornamentos elaborados e aura própria de raridade.",
}

## Catálogo na ordem de leitura da prancha (esquerda->direita, cima->baixo).
## "emblema" documenta o desenho oficial que originou a identidade.
const ENTRIES := [
	# --- 20 comuns ---------------------------------------------------------
	{"id": "livro_comum_01", "nome": "Grimório da Gema Serena", "emblema": "gema azul",
		"raridade": "comum", "efeito": {"magia": 2, "mana": 10},
		"descricao": "Uma gema azul pulsa na capa como um olho d'água. Ensina a ouvir a magia antes de pronunciá-la, afinando a mente de quem o estuda."},
	{"id": "livro_comum_02", "nome": "Tomo do Sol Nascente", "emblema": "sol raiado",
		"raridade": "comum", "efeito": {"magia": 2, "mana": 20},
		"descricao": "O primeiro raio de luz do dia, preso em tinta dourada. Desperta a mana adormecida ao amanhecer de cada conjuração."},
	{"id": "livro_comum_03", "nome": "Herbário de Elysiania", "emblema": "folha verde",
		"raridade": "comum", "efeito": {"defesa": 3},
		"descricao": "Folhas prensadas entre páginas que cheiram a chuva. Ensina a endurecer a pele com a paciência das árvores antigas."},
	{"id": "livro_comum_04", "nome": "Pegada do Predador", "emblema": "pata de animal",
		"raridade": "comum", "efeito": {"agilidade": 3},
		"descricao": "A marca de uma fera que nunca foi vista, apenas seguida. Quem lê aprende a pisar sem deixar rastro."},
	{"id": "livro_comum_05", "nome": "Manual da Lâmina Iniciática", "emblema": "espada",
		"raridade": "comum", "efeito": {"forca": 3},
		"descricao": "Diagramas de guarda, passo e corte para o primeiro ano de treino. A força nasce do gesto repetido até virar instinto."},
	{"id": "livro_comum_06", "nome": "Códice do Baluarte", "emblema": "escudo",
		"raridade": "comum", "efeito": {"defesa": 2, "mana": 10},
		"descricao": "Relatos de sentinelas que seguraram portões contra o impossível. Ensina a transformar mana em resistência."},
	{"id": "livro_comum_07", "nome": "Livro do Vento Espiral",
		"emblema": "espiral", "raridade": "comum", "efeito": {"agilidade": 2, "magia": 1},
		"descricao": "A espiral da capa gira quando o livro é aberto. Suas páginas descrevem correntes de ar que desviam golpes."},
	{"id": "livro_comum_08", "nome": "Almanaque do Elixir Rubro", "emblema": "poção vermelha",
		"raridade": "comum", "efeito": {"mana": 30},
		"descricao": "Receitas de um alquimista que media mana em gotas. O frasco na capa nunca esvazia."},
	{"id": "livro_comum_09", "nome": "Tomo do Crânio Ritual", "emblema": "crânio",
		"raridade": "comum", "efeito": {"roubo_de_vida": 2},
		"descricao": "Um crânio rubro sussurra nomes esquecidos. Ensina a colher um fio de vida de cada ferida causada."},
	{"id": "livro_comum_10", "nome": "Códice do Sol Menor", "emblema": "sol",
		"raridade": "comum", "efeito": {"magia": 2, "defesa": 1},
		"descricao": "Um sol pequeno, quase um selo. Concentra calor suficiente para firmar a voz e a postura do conjurador."},
	{"id": "livro_comum_11", "nome": "Fragmento do Relâmpago", "emblema": "raio",
		"raridade": "comum", "efeito": {"agilidade": 2, "forca": 1},
		"descricao": "Páginas que estalam ao virar. Quem as lê aprende a decidir no intervalo entre o clarão e o trovão."},
	{"id": "livro_comum_12", "nome": "Livro do Inverno Brando", "emblema": "floco de neve",
		"raridade": "comum", "efeito": {"defesa": 2, "magia": 1},
		"descricao": "Um floco que não derrete. Ensina a respirar devagar e a deixar o frio endurecer a guarda sem congelar a mente."},
	{"id": "livro_comum_13", "nome": "Tratado da Chama Viva", "emblema": "chama",
		"raridade": "comum", "efeito": {"magia": 2, "forca": 1},
		"descricao": "A chama na capa se inclina para quem lê. Descreve o fogo como vontade, não como fúria."},
	{"id": "livro_comum_14", "nome": "Compêndio da Árvore Anciã", "emblema": "árvore",
		"raridade": "comum", "efeito": {"defesa": 2, "mana": 10},
		"descricao": "Raízes desenhadas em todas as páginas. A árvore não corre, e ainda assim atravessa séculos."},
	{"id": "livro_comum_15", "nome": "Diário da Lua Crescente", "emblema": "lua crescente",
		"raridade": "comum", "efeito": {"magia": 2, "mana": 10},
		"descricao": "Anotações feitas apenas à noite, quando a mana da maré sobe. A lua incompleta pede paciência, não pressa."},
	{"id": "livro_comum_16", "nome": "Registro da Ampulheta", "emblema": "ampulheta",
		"raridade": "comum", "efeito": {"agilidade": 2, "magia": 1},
		"descricao": "Cada areia é um instante contado. Ensina a agir dentro da janela certa, antes que ela feche."},
	{"id": "livro_comum_17", "nome": "Bússola do Viajante", "emblema": "bússola",
		"raridade": "comum", "efeito": {"agilidade": 2, "defesa": 1},
		"descricao": "A rosa dos ventos aponta para o que ainda não se perdeu. Instrui sobre terreno, distância e recuo."},
	{"id": "livro_comum_18", "nome": "Nó do Destino", "emblema": "nó entrelaçado",
		"raridade": "comum", "efeito": {"magia": 2, "defesa": 1},
		"descricao": "Um nó que não tem começo nem fim. Quem o desata entende que proteção também é uma forma de magia."},
	{"id": "livro_comum_19", "nome": "Conto do Coração Valente", "emblema": "coração",
		"raridade": "comum", "efeito": {"roubo_de_vida": 1, "defesa": 1},
		"descricao": "A história de alguém que continuou de pé depois de perder tudo. O coração da capa bate uma vez por capítulo."},
	{"id": "livro_comum_20", "nome": "Crônica da Coroa Dourada", "emblema": "coroa",
		"raridade": "comum", "efeito": {"forca": 2, "defesa": 1},
		"descricao": "Registros de um reino que caiu por dentro antes de cair por fora. Ensina o peso de quem lidera na linha de frente."},

	# --- 16 épicos ---------------------------------------------------------
	{"id": "livro_epica_01", "nome": "Grimório da Lasca Prismática", "emblema": "lasca de cristal",
		"raridade": "epica", "efeito": {"magia": 4, "defesa": 2},
		"descricao": "Uma lasca de cristal refrata a luz em seis cores. Cada faceta é um caminho de magia, e o leitor aprende a escolher qual seguir."},
	{"id": "livro_epica_02", "nome": "Códice do Dragão Dourado", "emblema": "dragão dourado",
		"raridade": "epica", "efeito": {"forca": 6, "defesa": 2},
		"descricao": "O dragão da capa parece observar quem vira a página. Conta a linhagem dos primeiros draconianos e o pacto de fogo e carne."},
	{"id": "livro_epica_03", "nome": "Tomo do Orbe Arcano", "emblema": "orbe violeta",
		"raridade": "epica", "efeito": {"magia": 5, "mana": 60},
		"descricao": "Um orbe flutua sobre o fecho, girando devagar. É a chave para reservas profundas de mana e para feitiços que exigem precisão."},
	{"id": "livro_epica_04", "nome": "Livro da Estrela Flamejante", "emblema": "estrela de fogo",
		"raridade": "epica", "efeito": {"magia": 4, "agilidade": 4},
		"descricao": "A estrela da capa queima sem consumir o pergaminho. Ensina a lançar e a sair do lugar no mesmo movimento."},
	{"id": "livro_epica_05", "nome": "Compêndio do Vórtice", "emblema": "vórtice",
		"raridade": "epica", "efeito": {"magia": 4, "mana": 50},
		"descricao": "Páginas em espiral sugam a atenção para o centro. Descreve como dobrar a mana em redemoinho em vez de gastá-la em linha reta."},
	{"id": "livro_epica_06", "nome": "Pena de Cristal Azul", "emblema": "pena de cristal",
		"raridade": "epica", "efeito": {"agilidade": 6},
		"descricao": "Uma pena azul que corta o ar sem peso. Foi escrita para mensageiros que atravessavam campos de batalha sem serem vistos."},
	{"id": "livro_epica_07", "nome": "Códice da Estrela Sombria", "emblema": "estrela escura",
		"raridade": "epica", "efeito": {"roubo_de_vida": 4, "magia": 2},
		"descricao": "A estrela negra não emite luz: recolhe. Ensina a drenar o que sobra de um inimigo derrotado sem se perder no processo."},
	{"id": "livro_epica_08", "nome": "Tomo do Gelo Eterno", "emblema": "floco eterno",
		"raridade": "epica", "efeito": {"defesa": 6, "mana": 30},
		"descricao": "O floco da capa nunca derrete, mesmo perto do fogo. Suas páginas ensinam a erguer uma muralha de frio consciente."},
	{"id": "livro_epica_09", "nome": "Grimório do Crânio Coral", "emblema": "crânio coral",
		"raridade": "epica", "efeito": {"roubo_de_vida": 3, "forca": 2},
		"descricao": "Um crânio coberto de coral, como se tivesse descansado no fundo do mar. Fala da vida que persiste onde deveria acabar."},
	{"id": "livro_epica_10", "nome": "Gema Verde da Vida", "emblema": "gema verde",
		"raridade": "epica", "efeito": {"defesa": 4, "roubo_de_vida": 2},
		"descricao": "A gema verde pulsa no ritmo de um coração lento. É um tratado sobre regenerar o corpo sem esquecer as feridas."},
	{"id": "livro_epica_11", "nome": "Livro da Fênix Rubra", "emblema": "fênix",
		"raridade": "epica", "efeito": {"defesa": 4, "roubo_de_vida": 2},
		"descricao": "A fênix renasce a cada página virada. Ensina que resistir não é suportar o golpe, é escolher levantar depois dele."},
	{"id": "livro_epica_12", "nome": "Olho do Vidente", "emblema": "olho",
		"raridade": "epica", "efeito": {"agilidade": 6, "forca": 1},
		"descricao": "O olho da capa acompanha o leitor pela sala. Descreve a leitura do campo de batalha antes do primeiro movimento."},
	{"id": "livro_epica_13", "nome": "Ametista do Véu", "emblema": "ametista",
		"raridade": "epica", "efeito": {"magia": 5, "agilidade": 2},
		"descricao": "Um aglomerado de ametistas guarda o que foi dito em segredo. É o manual mais direto de magia bruta do acervo épico."},
	{"id": "livro_epica_14", "nome": "Códice do Selo Dourado", "emblema": "cadeado dourado",
		"raridade": "epica", "efeito": {"defesa": 6, "mana": 40},
		"descricao": "O cadeado não protege o livro: protege o leitor do que está escrito. Trata de barreiras, contrafeitiços e paciência."},
	{"id": "livro_epica_15", "nome": "Crescente de Prata", "emblema": "lua de prata",
		"raridade": "epica", "efeito": {"agilidade": 5, "defesa": 2},
		"descricao": "Uma lua prateada ilumina apenas o texto escolhido. Foi escrito por andarilhos que conjuravam enquanto fugiam."},
	{"id": "livro_epica_16", "nome": "Tomo da Chama Alada", "emblema": "ave de fogo",
		"raridade": "epica", "efeito": {"forca": 5, "magia": 2},
		"descricao": "Uma ave de fogo atravessa a capa de ponta a ponta. Une o impulso do guerreiro à precisão do conjurador."},

	# --- 4 lendários -------------------------------------------------------
	{"id": "livro_lendaria_01", "nome": "Códice da Coroa Solar", "emblema": "sol dourado",
		"raridade": "lendaria", "efeito": {"magia": 8, "defesa": 10, "mana": 120},
		"descricao": "O sol da capa gira como uma coroa. Dizem que foi escrito por um rei que trocou o trono pela estrada e nunca se arrependeu. Reúne magia, proteção e mana em um único juramento."},
	{"id": "livro_lendaria_02", "nome": "Orbe das Marés Eternas", "emblema": "orbe azul",
		"raridade": "lendaria", "efeito": {"magia": 8, "mana": 150},
		"descricao": "Um orbe azul flutua sobre a capa, cheio de marés que não obedecem à lua. É a maior reserva de mana já registrada e exige disciplina para não afogar o leitor."},
	{"id": "livro_lendaria_03", "nome": "Gema do Vazio", "emblema": "gema violeta",
		"raridade": "lendaria", "efeito": {"magia": 6, "roubo_de_vida": 5, "mana": 60},
		"descricao": "A gema violeta engole a luz ao redor. Ensina a tocar o vazio sem ser tocado de volta e a colher vida onde só deveria haver fim."},
	{"id": "livro_lendaria_04", "nome": "Tomo do Dragão Primordial", "emblema": "dragão rubro",
		"raridade": "lendaria", "efeito": {"forca": 14, "defesa": 6},
		"descricao": "O dragão vermelho da capa tem escamas que parecem mover-se. É o relato do primeiro draconiano e do corpo que ele escolheu endurecer contra o próprio fogo."},
]

static var _books: Dictionary = {}

static func _ensure_built() -> void:
	if not _books.is_empty():
		return
	var order := 0
	for entry in ENTRIES:
		order += 1
		var rarity_key := str(entry["raridade"])
		var book: Dictionary = (entry as Dictionary).duplicate(true)
		book["ordem"] = order
		book["numero"] = order
		book["raridade_index"] = int(RARITY_INDEX[rarity_key])
		book["raridade_nome"] = RARITY_LABEL[rarity_key]
		book["visual"] = VISUAL[rarity_key]
		book["icone"] = "res://assets/icons/items/livros/%s.png" % str(entry["id"])
		book["efeito_provisorio"] = true
		book["pendente_aprovacao"] = true
		book["origem"] = ORIGEM
		_books[book["id"]] = book

static func all() -> Dictionary:
	_ensure_built()
	return _books

static func ids() -> Array:
	_ensure_built()
	return _books.keys()

static func total() -> int:
	_ensure_built()
	return _books.size()

static func get_book(id: String) -> Dictionary:
	_ensure_built()
	return _books.get(id, {})

static func has(id: String) -> bool:
	_ensure_built()
	return _books.has(id)

static func of_rarity(rarity_key: String) -> Array:
	_ensure_built()
	var result: Array = []
	for id in _books:
		if str(_books[id].get("raridade", "")) == rarity_key:
			result.append(id)
	return result

static func effect_of(id: String) -> Dictionary:
	return get_book(id).get("efeito", {})

## Soma de todos os bônus do catálogo, por atributo (relatório de balanceamento).
static func total_effect() -> Dictionary:
	_ensure_built()
	var total := {}
	for id in _books:
		var effect: Dictionary = _books[id].get("efeito", {})
		for key in effect:
			total[key] = int(total.get(key, 0)) + int(effect[key])
	return total

static func is_provisional(id: String) -> bool:
	var book := get_book(id)
	return bool(book.get("pendente_aprovacao", false))

## Consistência do catálogo: 40 livros, 20/16/4, ids únicos.
static func validate() -> Array:
	_ensure_built()
	var errors: Array = []
	if _books.size() != TOTAL:
		errors.append("Esperava %d livros, encontrou %d." % [TOTAL, _books.size()])
	for rarity_key in COUNTS:
		var found := of_rarity(rarity_key).size()
		if found != int(COUNTS[rarity_key]):
			errors.append("Raridade '%s': esperava %d, encontrou %d." % [
				rarity_key, int(COUNTS[rarity_key]), found])
	var seen := {}
	for id in _books:
		if seen.has(id):
			errors.append("Id repetido: %s" % id)
		seen[id] = true
		var book: Dictionary = _books[id]
		if str(book.get("nome", "")) == "":
			errors.append("Livro sem nome: %s" % id)
		if (book.get("efeito", {}) as Dictionary).is_empty():
			errors.append("Livro sem efeito: %s" % id)
	return errors
