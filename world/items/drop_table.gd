class_name DropTable
extends RefCounted
## Tabelas de obtenção de itens e as probabilidades OFICIAIS de Aethra.
##
## Valores oficiais (não alterar):
##   Monstros comuns .. 30% comum · 10% épico · 0,001% lendário
##   PvP .............. 0,001% lendário
##   Monstros antigos . 60% recompensa lendária
##
## 0,001% = 0,00001 em probabilidade.
##
## PREMISSA DE ROLAGEM (PENDENTE DE APROVAÇÃO): o documento de design não diz
## se as chances são rolagens independentes ou uma tabela exclusiva. A
## implementação padrão usa ROLAGENS INDEPENDENTES, porque os números são
## apresentados como chances separadas de "obter um item" de cada raridade.
## Para mudar sem reescrever o código, passe Policy.EXCLUSIVA (rola da
## raridade mais rara para a mais comum e para no primeiro sucesso).
## Nenhuma das duas interpretações foi declarada oficial ainda.

enum Policy { INDEPENDENTE, EXCLUSIVA }

const DEFAULT_POLICY := Policy.INDEPENDENTE

const CHANCE := {
	"monstro_comum": {"comum": 0.30, "epico": 0.10, "lendario": 0.00001},
	"pvp": {"lendario": 0.00001},
	"sub_chefe": {"epico": 0.85, "lendario": 0.25},
	"monstro_antigo": {"lendario": 0.60},
}

## Ordem da raridade mais rara para a mais comum (usada na política exclusiva).
const RARITY_ORDER := ["lendario", "epico", "comum"]

## Fonte -> raridades que a tabela pode entregar.
static func rarities_of(source_kind: String) -> Array:
	return (CHANCE.get(source_kind, {}) as Dictionary).keys()

static func chance_of(source_kind: String, rarity_key: String) -> float:
	var table: Dictionary = CHANCE.get(source_kind, {})
	return float(table.get(rarity_key, 0.0))

## Rola a tabela e devolve as raridades obtidas (lista vazia é o normal).
## `rng` permite resultados determinísticos nos testes.
static func roll(source_kind: String, rng: RandomNumberGenerator = null,
		policy: int = DEFAULT_POLICY) -> Array:
	var table: Dictionary = CHANCE.get(source_kind, {})
	if table.is_empty():
		return []
	var roller := rng
	if roller == null:
		roller = RandomNumberGenerator.new()
		roller.randomize()
	var result: Array = []
	if policy == Policy.EXCLUSIVA:
		for rarity_key in RARITY_ORDER:
			if not table.has(rarity_key):
				continue
			if roller.randf() < float(table[rarity_key]):
				result.append(rarity_key)
				break
		return result
	# Independente: cada raridade tem a própria rolagem.
	for rarity_key in table:
		if roller.randf() < float(table[rarity_key]):
			result.append(rarity_key)
	return result

## Média esperada de itens por evento, para documentação e balanceamento.
static func expected_items(source_kind: String) -> float:
	var total := 0.0
	var table: Dictionary = CHANCE.get(source_kind, {})
	for rarity_key in table:
		total += float(table[rarity_key])
	return total
