class_name RewardService
extends RefCounted
## Converte o resultado de DropTable em itens reais na mochila do jogador.
##
## AUTORIDADE: em multiplayer só o servidor executa grant()/grant_once().
## O cliente recebe o resultado. A proteção contra duplicação usa o id do
## evento de recompensa; o servidor deve persistir esses ids entre sessões
## (a tabela em memória abaixo cobre apenas a sessão atual).

const RARITY_INDEX := {"comum": 0, "epico": 3, "lendario": 4}

## Os quatro Monstros Antigos. Nomes e associação chefe->item permanecem
## PENDENTES: o documento não os define. A tabela de recompensa (60% lendário)
## é oficial.
const ANCIENT_MONSTERS := {
	"monstro_antigo_1": {"nome": "Monstro Antigo I", "tabela": "monstro_antigo", "pendente_aprovacao": true},
	"monstro_antigo_2": {"nome": "Monstro Antigo II", "tabela": "monstro_antigo", "pendente_aprovacao": true},
	"monstro_antigo_3": {"nome": "Monstro Antigo III", "tabela": "monstro_antigo", "pendente_aprovacao": true},
	"monstro_antigo_4": {"nome": "Monstro Antigo IV", "tabela": "monstro_antigo", "pendente_aprovacao": true},
}

static var _granted_events: Dictionary = {}

## Pool de itens de uma raridade. Hoje é o catálogo inteiro daquela raridade;
## no futuro pode ser filtrado por região, monstro ou evento.
static func pool_for(rarity_key: String, _source_kind: String = "") -> Array:
	var index := int(RARITY_INDEX.get(rarity_key, 0))
	return ItemCatalog.by_rarity(index)

## Rola a tabela e entrega os itens. Devolve um relatório:
## {raridades, concedidos, falhas}.
static func grant(source_kind: String, profile: PlayerProfile,
		rng: RandomNumberGenerator = null, policy: int = DropTable.DEFAULT_POLICY) -> Dictionary:
	if profile == null:
		return {"raridades": [], "concedidos": [], "falhas": [{"motivo": "perfil_ausente"}]}
	var roller := rng
	if roller == null:
		roller = RandomNumberGenerator.new()
		roller.randomize()
	var rarities := DropTable.roll(source_kind, roller, policy)
	var granted: Array = []
	var failed: Array = []
	for rarity_key in rarities:
		var pool := pool_for(str(rarity_key), source_kind)
		if pool.is_empty():
			failed.append({"raridade": rarity_key, "motivo": "sem_item_no_catalogo"})
			continue
		var item_id := str(pool[roller.randi_range(0, pool.size() - 1)])
		var item := ItemCatalog.create_instance(item_id, 1)
		if item == null:
			failed.append({"raridade": rarity_key, "item": item_id, "motivo": "definicao_ausente"})
			continue
		if profile.inventory == null or profile.inventory.add_item(item) < 0:
			failed.append({"raridade": rarity_key, "item": item_id, "motivo": "inventario_cheio"})
			continue
		granted.append({"raridade": rarity_key, "item": item_id})
	return {"raridades": rarities, "concedidos": granted, "falhas": failed}

## Recompensa de um Monstro Antigo (valida o id e usa a tabela oficial).
static func grant_ancient(monster_id: String, profile: PlayerProfile,
		rng: RandomNumberGenerator = null) -> Dictionary:
	if not ANCIENT_MONSTERS.has(monster_id):
		return {"raridades": [], "concedidos": [], "falhas": [{"motivo": "monstro_desconhecido"}]}
	return grant(str(ANCIENT_MONSTERS[monster_id]["tabela"]), profile, rng)

## Concessão idempotente por evento: a mesma recompensa nunca é dada duas
## vezes. O servidor deve persistir `event_id` na sua base de dados.
static func grant_once(event_id: String, source_kind: String, profile: PlayerProfile,
		rng: RandomNumberGenerator = null, policy: int = DropTable.DEFAULT_POLICY) -> Dictionary:
	if event_id == "":
		return {"duplicado": false, "erro": "evento_sem_id"}
	if _granted_events.has(event_id):
		return {"duplicado": true, "raridades": [], "concedidos": [], "falhas": []}
	var result := grant(source_kind, profile, rng, policy)
	_granted_events[event_id] = true
	result["duplicado"] = false
	return result

## Limpa o registro de eventos (apenas para testes).
static func reset_event_log() -> void:
	_granted_events = {}
