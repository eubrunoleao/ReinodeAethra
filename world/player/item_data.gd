class_name ItemData
extends Resource
## Item do jogo: equipamentos, armas, livros, consumíveis e materiais.
##
## É a única fonte de verdade sobre um objeto: a ficha e o inventário leem
## os mesmos campos. A raridade define a moldura e a cor do slot; a categoria
## define o filtro do inventário e o ícone desenhado.

enum Rarity { COMUM, INCOMUM, RARO, EPICO, LENDARIO }
enum Category { EQUIPAMENTO, ARMA, CONSUMIVEL, LIVRO, MATERIAL, OUTRO }

const RARITY_NAMES := {
	Rarity.COMUM: "Comum",
	Rarity.INCOMUM: "Incomum",
	Rarity.RARO: "Raro",
	Rarity.EPICO: "Épico",
	Rarity.LENDARIO: "Lendário",
}

const RARITY_COLORS := {
	Rarity.COMUM: Color(0.70, 0.73, 0.78),
	Rarity.INCOMUM: Color(0.42, 0.78, 0.45),
	Rarity.RARO: Color(0.36, 0.62, 0.95),
	Rarity.EPICO: Color(0.68, 0.45, 0.95),
	Rarity.LENDARIO: Color(0.93, 0.75, 0.34),
}

const CATEGORY_NAMES := {
	Category.EQUIPAMENTO: "Equipamento",
	Category.ARMA: "Arma",
	Category.CONSUMIVEL: "Consumível",
	Category.LIVRO: "Livro",
	Category.MATERIAL: "Material",
	Category.OUTRO: "Outro",
}

@export var id := ""
@export var nome := "Item"
@export_multiline var descricao := ""
@export var raridade: int = Rarity.COMUM
@export var categoria: int = Category.OUTRO
@export var quantidade := 1
## Nível do item, usado pelo balanceamento de PvP e pela progressão de equipamento.
@export var nivel := 1
@export var stackable := false
## Slot da ficha que aceita este item (ex.: "chapeu", "livro_2", "arma_1").
@export var equip_slot := ""
## Família de arma (id de WeaponData), quando for uma arma.
@export var weapon_id := ""
## Bônus permanentes enquanto equipado.
@export var bonus: Dictionary = {}
## Definição central (ItemCatalog) que originou esta instância.
@export var def_id := ""
## Identificador único desta instância (dois jogadores podem ter o mesmo
## tipo de arma com instâncias, níveis e bônus diferentes).
@export var instance_id := ""
## Modificadores de combate da instância (dano_pct, velocidade_pct...).
@export var combat_mods: Dictionary = {}
## Marcas do item: "arma", "livro", "permanente", família...
@export var tags: Array = []
## Ícone PNG individual do item (vazio = desenho vetorial do ItemSlot).
@export var icon_path := ""

func rarity_name() -> String:
	return str(RARITY_NAMES.get(raridade, "Comum"))

func rarity_color() -> Color:
	return RARITY_COLORS.get(raridade, RARITY_COLORS[Rarity.COMUM])

func category_name() -> String:
	return str(CATEGORY_NAMES.get(categoria, "Outro"))

## Ícone desenhado pelo ItemSlot.
func glyph_kind() -> String:
	match equip_slot:
		"chapeu":
			return "hat"
		"camisa":
			return "shirt"
		"calca":
			return "pants"
		"sapato":
			return "shoes"
		"arma_1", "arma_2":
			return "sword"
	if equip_slot.begins_with("livro"):
		return "book"
	match categoria:
		Category.ARMA:
			return "sword"
		Category.LIVRO:
			return "book"
		Category.CONSUMIVEL:
			return "potion"
		Category.MATERIAL:
			return "material"
	return "generic"

func bonus_text() -> String:
	return ProgressionData.bonus_text(bonus)

## Este item pode ser empilhado com o outro?
func can_stack_with(other: ItemData) -> bool:
	return other != null and stackable and other.stackable and id != "" and id == other.id

## Cópia independente (o dicionário de bônus também é duplicado).
func copy_item(amount: int = -1) -> ItemData:
	var copy := ItemData.new()
	copy.id = id
	copy.nome = nome
	copy.descricao = descricao
	copy.raridade = raridade
	copy.categoria = categoria
	copy.quantidade = quantidade if amount < 0 else maxi(amount, 1)
	copy.nivel = nivel
	copy.stackable = stackable
	copy.equip_slot = equip_slot
	copy.weapon_id = weapon_id
	copy.bonus = bonus.duplicate()
	copy.def_id = def_id
	copy.instance_id = _next_instance_id()
	copy.combat_mods = combat_mods.duplicate(true)
	copy.tags = tags.duplicate()
	copy.icon_path = icon_path
	return copy

static var _instance_seq := 0

static func _next_instance_id() -> String:
	_instance_seq += 1
	return "it_%d_%d" % [Time.get_ticks_usec(), _instance_seq]

## É um consumível permanente (Livro de Adição)?
func is_permanent() -> bool:
	return categoria == Category.LIVRO or tags.has("permanente")

# --- Serialização -----------------------------------------------------------

## Representação pura para salvamento (JSON/ConfigFile).
func to_dict() -> Dictionary:
	return {
		"def_id": def_id,
		"instance_id": instance_id,
		"id": id,
		"nome": nome,
		"descricao": descricao,
		"raridade": raridade,
		"categoria": categoria,
		"quantidade": quantidade,
		"nivel": nivel,
		"stackable": stackable,
		"equip_slot": equip_slot,
		"weapon_id": weapon_id,
		"bonus": bonus.duplicate(true),
		"combat_mods": combat_mods.duplicate(true),
		"tags": tags.duplicate(),
		"icon_path": icon_path,
	}

static func from_dict(data: Dictionary) -> ItemData:
	var item := ItemData.new()
	item.def_id = str(data.get("def_id", ""))
	item.instance_id = str(data.get("instance_id", ""))
	item.id = str(data.get("id", ""))
	item.nome = str(data.get("nome", "Item"))
	item.descricao = str(data.get("descricao", ""))
	item.raridade = int(data.get("raridade", Rarity.COMUM))
	item.categoria = int(data.get("categoria", Category.OUTRO))
	item.quantidade = maxi(int(data.get("quantidade", 1)), 1)
	item.nivel = maxi(int(data.get("nivel", 1)), 1)
	item.stackable = bool(data.get("stackable", false))
	item.equip_slot = str(data.get("equip_slot", ""))
	item.weapon_id = str(data.get("weapon_id", ""))
	item.bonus = (data.get("bonus", {}) as Dictionary).duplicate(true)
	item.combat_mods = (data.get("combat_mods", {}) as Dictionary).duplicate(true)
	item.tags = (data.get("tags", []) as Array).duplicate()
	item.icon_path = str(data.get("icon_path", ""))
	return item

## Cria um item a partir de uma família de arma real do catálogo.
static func from_weapon(p_weapon_id: String, p_slot: String) -> ItemData:
	var def := WeaponData.get_weapon(p_weapon_id)
	var item := ItemData.new()
	item.id = "arma_" + p_weapon_id
	item.nome = str(def.get("nome", p_weapon_id.capitalize()))
	item.descricao = str(def.get("descricao", ""))
	item.categoria = Category.ARMA
	item.raridade = Rarity.COMUM
	item.equip_slot = p_slot
	item.weapon_id = p_weapon_id
	return item
