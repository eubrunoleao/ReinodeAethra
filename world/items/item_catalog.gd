class_name ItemCatalog
extends RefCounted
## Fonte central de dados dos itens de Aethra.
##
## - ItemDef: o tipo do item (imutável, compartilhado).
## - ItemData: a instância de um jogador (quantidade, nível, bônus próprios).
## - ItemCatalog: registra todas as definições e cria instâncias.
##
## Inventário, equipamentos, drops, interface e salvamento consultam este
## catálogo. Novos itens entram por register(), sem reconstruir o sistema.

## Níveis de arma por família. Os nomes/valores são PROVISÓRIOS: a prancha
## oficial apresenta as nove famílias, não armas individuais.
const WEAPON_TIERS := [
	{"key": "comum", "label": "Comum", "raridade": 0, "nivel": 1,
		"dano_pct": 0.0, "velocidade_pct": 0.0, "alcance_pct": 0.0, "atributo": 1},
	{"key": "epica", "label": "Épica", "raridade": 3, "nivel": 15,
		"dano_pct": 0.18, "velocidade_pct": 0.05, "alcance_pct": 0.05, "atributo": 3},
	{"key": "lendaria", "label": "Lendária", "raridade": 4, "nivel": 40,
		"dano_pct": 0.45, "velocidade_pct": 0.10, "alcance_pct": 0.10, "atributo": 8},
]

const WEAPONS_ORIGEM := "Aethra_9_Armas_Conceito_Visual.pdf"

static var _defs: Dictionary = {}
static var _seq := 0

# --- Registro ---------------------------------------------------------------

static func _ensure_built() -> void:
	if not _defs.is_empty():
		return
	for family_id in WeaponData.ids():
		for tier in WEAPON_TIERS:
			register(_make_weapon_def(family_id, tier))
	for book_id in BookData.ids():
		register(_make_book_def(book_id))

static func register(def: ItemDef) -> void:
	if def != null and def.id != "":
		_defs[def.id] = def

static func has(id: String) -> bool:
	_ensure_built()
	return _defs.has(id)

static func definition(id: String) -> ItemDef:
	_ensure_built()
	return _defs.get(id, null) as ItemDef

static func ids() -> Array:
	_ensure_built()
	return _defs.keys()

static func all() -> Dictionary:
	_ensure_built()
	return _defs

static func by_category(category: int) -> Array:
	_ensure_built()
	var result: Array = []
	for id in _defs:
		if int(_defs[id].categoria) == category:
			result.append(id)
	return result

static func by_rarity(rarity: int) -> Array:
	_ensure_built()
	var result: Array = []
	for id in _defs:
		if int(_defs[id].raridade) == rarity:
			result.append(id)
	return result

static func by_tag(tag: String) -> Array:
	_ensure_built()
	var result: Array = []
	for id in _defs:
		if (_defs[id] as ItemDef).has_tag(tag):
			result.append(id)
	return result

# --- Armas ------------------------------------------------------------------

static func _make_weapon_def(family_id: String, tier: Dictionary) -> ItemDef:
	var family: Dictionary = WeaponData.get_weapon(family_id)
	var combat: Dictionary = CombatData.WEAPONS.get(family_id, {})
	var scale_stat := str(combat.get("escala", "forca"))
	var tier_key := str(tier["key"])
	var def := ItemDef.new()
	def.id = "%s_%s" % [family_id, tier_key]
	def.nome = "%s %s" % [str(family.get("nome", family_id.capitalize())), str(tier["label"])]
	def.categoria = ItemData.Category.ARMA
	def.subcategoria = str(family.get("familia", family_id))
	def.raridade = int(tier["raridade"])
	def.descricao = "%s\nModelo %s. Nome individual pendente de aprovação: a prancha oficial define a família, não a arma." % [
		str(family.get("descricao", "")), str(tier["label"])]
	def.glyph = "sword"
	def.icon_path = "res://assets/icons/items/armas/arma_%s.png" % family_id
	def.equip_slot = "arma_1"
	def.weapon_id = family_id
	def.stackable = false
	def.base_bonus = {scale_stat: int(tier["atributo"])}
	def.combat_mods = {
		"dano_pct": float(tier["dano_pct"]),
		"velocidade_pct": float(tier["velocidade_pct"]),
		"alcance_pct": float(tier["alcance_pct"]),
	}
	def.tags = ["arma", family_id, tier_key]
	def.origem = WEAPONS_ORIGEM
	def.pendente_aprovacao = true
	return def

## Ids das armas de uma família, da mais simples à mais rara.
static func weapon_ids_of(family_id: String) -> Array:
	_ensure_built()
	var result: Array = []
	for tier in WEAPON_TIERS:
		var id := "%s_%s" % [family_id, str(tier["key"])]
		if _defs.has(id):
			result.append(id)
	return result

# --- Livros -----------------------------------------------------------------

static func _make_book_def(book_id: String) -> ItemDef:
	var book: Dictionary = BookData.get_book(book_id)
	var def := ItemDef.new()
	def.id = book_id
	def.nome = str(book.get("nome", book_id))
	def.categoria = ItemData.Category.LIVRO
	def.subcategoria = str(book.get("raridade", "comum"))
	def.raridade = int(book.get("raridade_index", 0))
	def.descricao = "%s\n%s" % [
		str(book.get("descricao", "")), str(book.get("visual", ""))]
	def.glyph = "book"
	def.icon_path = str(book.get("icone", ""))
	def.equip_slot = ""
	def.stackable = false
	def.consumable = true
	def.permanent = true
	def.base_bonus = {}
	def.tags = ["livro", str(book.get("raridade", "comum")), "permanente"]
	def.origem = BookData.ORIGEM
	def.pendente_aprovacao = true
	return def

static func book_ids() -> Array:
	_ensure_built()
	var result: Array = []
	for id in _defs:
		if (_defs[id] as ItemDef).is_book():
			result.append(id)
	return result

# --- Instâncias -------------------------------------------------------------

static func _new_instance_id() -> String:
	_seq += 1
	return "it_%d_%d" % [Time.get_ticks_usec(), _seq]

## Cria a instância pertencente a um jogador a partir da definição central.
static func create_instance(def_id: String, amount: int = 1) -> ItemData:
	var def := definition(def_id)
	if def == null:
		return null
	var item := ItemData.new()
	item.def_id = def.id
	item.instance_id = _new_instance_id()
	item.id = def.id
	item.nome = def.nome
	item.descricao = def.descricao
	item.raridade = def.raridade
	item.categoria = def.categoria
	item.quantidade = maxi(amount, 1)
	item.stackable = def.stackable
	item.equip_slot = def.equip_slot
	item.weapon_id = def.weapon_id
	item.combat_mods = def.combat_mods.duplicate(true)
	item.bonus = def.base_bonus.duplicate(true)
	item.tags = def.tags.duplicate()
	item.icon_path = def.icon_path
	return item
