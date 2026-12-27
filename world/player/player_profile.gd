class_name PlayerProfile
extends Resource
## Ficha do jogador: raça, gênero, classe, subclasse, nível, experiência e
## equipamentos. Os atributos exibidos na aba do jogador (tecla Q) são
## calculados em stats() a partir do catálogo ProgressionData.

## Todos os slots de equipamento da ficha.
const SLOT_IDS := [
	"arma_1", "arma_2",
	"livro_1", "livro_2", "livro_3", "livro_4", "livro_5",
	"chapeu", "camisa", "calca", "sapato",
]

## Slots que aceitam uma família de arma do catálogo WeaponData.
const WEAPON_SLOTS := ["arma_1", "arma_2"]

## Nome exibido de cada slot (compartilhado pela ficha e pelo inventário).
const SLOT_LABELS := {
	"arma_1": "Arma I", "arma_2": "Arma II",
	"livro_1": "Livro I", "livro_2": "Livro II", "livro_3": "Livro III",
	"livro_4": "Livro IV", "livro_5": "Livro V",
	"chapeu": "Chapéu", "camisa": "Camisa", "calca": "Calça", "sapato": "Sapato",
}

@export var player_name := "Aventureiro"
@export var race_id := "humano"
@export var gender := "masculino"
@export var level := 1
@export var xp := 0
@export var class_id := ""
@export var subclass_id := ""
@export var equipment: Dictionary = {}
## Mochila do jogador (itens fora dos slots equipados).
@export var inventory: Inventory
## Bônus permanentes dos Livros de Adição já aplicados (não removíveis).
@export var permanent_bonus: Dictionary = {}
## Ids dos livros aplicados, em ordem de uso (registro anti-duplicação).
@export var applied_books: Array = []
## Economia e embarcação do jogador (salvos em PlayerSave/Account).
@export var gold: int = 150
@export var materials: Dictionary = {
	"madeira": 0, "pedra": 0, "tecido": 0, "ferro": 0,
	"minerio": 0, "cristal": 0, "peixe": 0, "peixe_raro": 0, "erva": 0,
	"ovo": 0, "leite": 0,
}
@export var potions: Dictionary = {"vida": 2, "mana": 2}
@export var owns_sailboat: bool = false
@export var sail_theme: String = "classico"
@export var horse_theme: String = "real"
@export var unlocked_themes: Array = ["sail:classico", "horse:real"]
@export var talked_sages: Array = []
@export var discovered_shrines: Array = []
@export var synced_towers: Array = []
@export var opened_secrets: Array = []
@export var fog_explored: String = ""
@export var fog_enabled: bool = true
@export var map_pins: Array = []
@export var minimap_rotate: bool = false
@export var house_data: Dictionary = {}
@export var house_stash: Array = []
@export var house_weapon_rack: Array = []
@export var defeated_bosses: Array = []
@export var reputation: Dictionary = {
	"humano": 0, "elfo": 0, "anao": 0, "orc": 0, "sombrio": 0, "draconiano": 0,
}
@export var active_title: String = ""
## Estações do Ano: 0 = Primavera, 1 = Verão, 2 = Outono, 3 = Inverno.
@export var season_idx: int = 0
@export var season_day: int = 0
## Vilas Dinâmicas: aldeias arruinadas, reconstruídas e progresso parcial de reconstrução.
@export var ruined_villages: Array = []
@export var rebuilt_villages: Array = []
@export var village_rebuild_progress: Dictionary = {}
## Montarias exóticas domadas, Companheiros NPC recrutados e Pratos cozinhados.
@export var unlocked_mounts: Array = ["cavalo"]
@export var active_mount: String = "cavalo"
@export var hired_companions: Array = []
@export var active_companion: String = ""
@export var cooked_meals: Dictionary = {}

const REPUTATION_TIERS := [
	{"tier": 0, "min": 0,   "rank": "Forasteiro", "discount": 0.00, "color": Color(0.68, 0.72, 0.78)},
	{"tier": 1, "min": 100, "rank": "Conhecido",  "discount": 0.05, "color": Color(0.56, 0.90, 0.64)},
	{"tier": 2, "min": 250, "rank": "Aliado",     "discount": 0.12, "color": Color(0.45, 0.84, 1.00)},
	{"tier": 3, "min": 500, "rank": "Campeão",    "discount": 0.20, "color": Color(0.84, 0.56, 1.00)},
	{"tier": 4, "min": 900, "rank": "Lenda",      "discount": 0.28, "color": Color(1.00, 0.86, 0.36)},
]

func _init() -> void:
	for slot in SLOT_IDS:
		if not equipment.has(slot):
			equipment[slot] = ""
	if inventory == null:
		inventory = Inventory.new()
	inventory.ensure_capacity()

## Define a identidade inicial (criação de personagem).
func setup(p_race: String, p_gender: String, p_name := "Aventureiro") -> void:
	race_id = p_race.strip_edges().to_lower()
	gender = p_gender.strip_edges().to_lower()
	player_name = p_name
	if not ProgressionData.RACES.has(race_id):
		race_id = "humano"
	if gender != "feminino":
		gender = "masculino"
	# Carga inicial: a arma de afinidade da raça no slot principal.
	# A regra de afinidade é só eficiência; qualquer raça pode trocar depois.
	if equipped_weapon_id("arma_1") == "":
		var family := WeaponData.starter_weapon(race_id)
		if family != "":
			var starter := ItemCatalog.create_instance(family + "_comum")
			if starter == null or not equip_weapon_item("arma_1", starter):
				equip("arma_1", family)

# --- Experiência e nível -----------------------------------------------------

func xp_to_next() -> int:
	return 80 + level * 40

## Soma experiência e resolve todos os níveis alcançados de uma vez.
## Devolve quantos níveis subiu.
func add_xp(amount: int) -> int:
	var gained := 0
	xp += maxi(amount, 0)
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		gained += 1
	return gained

func set_level(value: int) -> void:
	level = maxi(value, 1)
	xp = 0

# --- Ouro, materiais e barco à vela -----------------------------------------

func add_gold(amount: int) -> void:
	gold = maxi(gold + amount, 0)

func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	return true

func material_count(mat_id: String) -> int:
	return int(materials.get(mat_id, 0))

func add_material(mat_id: String, amount: int) -> void:
	materials[mat_id] = maxi(material_count(mat_id) + amount, 0)

func has_materials(cost: Dictionary) -> bool:
	for k in cost:
		if material_count(String(k)) < int(cost[k]):
			return false
	return true

func consume_materials(cost: Dictionary) -> bool:
	if not has_materials(cost):
		return false
	for k in cost:
		var ks := String(k)
		materials[ks] = maxi(material_count(ks) - int(cost[k]), 0)
	return true

func potion_count(kind: String) -> int:
	return int(potions.get(kind, 0))

func add_potion(kind: String, amount: int) -> void:
	potions[kind] = maxi(potion_count(kind) + amount, 0)

func consume_potion(kind: String) -> bool:
	if potion_count(kind) <= 0:
		return false
	potions[kind] = potion_count(kind) - 1
	return true

func has_theme(theme_key: String) -> bool:
	return unlocked_themes.has(theme_key)

func unlock_theme(theme_key: String) -> void:
	if not unlocked_themes.has(theme_key):
		unlocked_themes.append(theme_key)

# --- Reputação por Reino (6 Facções de Aethra) -------------------------------

func reputation_of(realm_id: String) -> int:
	var k := realm_id.strip_edges().to_lower()
	return int(reputation.get(k, 0))

func reputation_rank_info(realm_id: String) -> Dictionary:
	var val := reputation_of(realm_id)
	var cur: Dictionary = REPUTATION_TIERS[0]
	var next_min := -1
	for i in REPUTATION_TIERS.size():
		var t: Dictionary = REPUTATION_TIERS[i]
		if val >= int(t["min"]):
			cur = t
			next_min = int((REPUTATION_TIERS[i + 1] as Dictionary)["min"]) if i + 1 < REPUTATION_TIERS.size() else -1
	return {
		"points": val,
		"tier": int(cur["tier"]),
		"rank": String(cur["rank"]),
		"discount": float(cur["discount"]),
		"color": cur["color"] as Color,
		"min": int(cur["min"]),
		"next_min": next_min,
	}

func reputation_discount(realm_id: String) -> float:
	return float(reputation_rank_info(realm_id)["discount"])

func add_reputation(realm_id: String, amount: int) -> Dictionary:
	var k := realm_id.strip_edges().to_lower()
	if not reputation.has(k) or amount == 0:
		return {"promoted": false, "old_rank": "", "new_rank": "", "total": reputation_of(k)}
	var old_info := reputation_rank_info(k)
	reputation[k] = maxi(int(reputation[k]) + amount, 0)
	var new_info := reputation_rank_info(k)
	var promoted := int(new_info["tier"]) > int(old_info["tier"])
	return {
		"promoted": promoted,
		"old_rank": String(old_info["rank"]),
		"new_rank": String(new_info["rank"]),
		"tier": int(new_info["tier"]),
		"total": int(reputation[k]),
	}

# --- Classe e subclasse ------------------------------------------------------

func can_choose_class() -> bool:
	return class_id == "" and level >= ProgressionData.CLASS_LEVEL

func choose_class(id: String) -> bool:
	if not can_choose_class() or not ProgressionData.CLASSES.has(id):
		return false
	class_id = id
	subclass_id = ""
	return true

func can_choose_subclass() -> bool:
	return class_id != "" and subclass_id == "" and level >= ProgressionData.SUBCLASS_LEVEL

func choose_subclass(id: String) -> bool:
	if not can_choose_subclass():
		return false
	var def: Dictionary = ProgressionData.SUBCLASSES.get(id, {})
	if def.is_empty() or def.get("classe", "") != class_id:
		return false
	subclass_id = id
	return true

# --- Atributos ---------------------------------------------------------------

## Atributos finais: base + raça + classe + subclasse + crescimento por nível.
func stats() -> Dictionary:
	var result := ProgressionData.BASE_STATS.duplicate()
	_apply_bonus(result, _race_bonus())
	_apply_bonus(result, _class_bonus())
	_apply_bonus(result, _subclass_bonus())
	# Bônus permanentes de equipamentos e Livros de Adição equipados.
	# Um livro já aplicado permanentemente nunca conta de novo pelo slot.
	for slot in SLOT_IDS:
		var item := equipped_item(slot)
		if item != null and not (item.is_permanent() and applied_books.has(item.id)):
			_apply_bonus(result, item.bonus)
	# Bônus permanentes dos Livros de Adição consumidos (nunca removíveis).
	_apply_bonus(result, permanent_bonus)
	# Crescimento de nível: metade de um ponto por nível nos atributos
	# principais e 10 de mana por nível.
	var growth := int((level - 1) * 0.5)
	for key in ["forca", "magia", "defesa", "agilidade"]:
		result[key] += growth
	result["mana"] += (level - 1) * 10
	return result

func stat(key: String) -> int:
	return int(stats().get(key, 0))

func _race_bonus() -> Dictionary:
	var def: Dictionary = ProgressionData.RACES.get(race_id, {})
	return def.get("bonus", {})

func _class_bonus() -> Dictionary:
	var def: Dictionary = ProgressionData.CLASSES.get(class_id, {})
	return def.get("bonus", {})

func _subclass_bonus() -> Dictionary:
	var def: Dictionary = ProgressionData.SUBCLASSES.get(subclass_id, {})
	return def.get("bonus", {})

func _apply_bonus(target: Dictionary, bonus: Dictionary) -> void:
	for key in bonus:
		if target.has(key):
			target[key] += int(bonus[key])

# --- Nomes para exibição -----------------------------------------------------

func race_title() -> String:
	return ProgressionData.race_name(race_id)

func class_title() -> String:
	return ProgressionData.class_name_of(class_id)

func subclass_title() -> String:
	return ProgressionData.subclass_name_of(subclass_id)

# --- Equipamento -------------------------------------------------------------

func equip(slot: String, item: Variant) -> void:
	if equipment.has(slot):
		equipment[slot] = item

func unequip(slot: String) -> void:
	equip(slot, "")

func equipped(slot: String) -> String:
	var value = equipment.get(slot, "")
	if value is ItemData:
		return (value as ItemData).nome
	return str(value)

## Item equipado no slot (null quando o slot guarda uma família de arma).
func equipped_item(slot: String) -> ItemData:
	var value = equipment.get(slot, null)
	if value is ItemData:
		return value as ItemData
	return null

## Equipa um ItemData e devolve o item que estava no slot (ou null).
func equip_item(slot: String, item: ItemData) -> ItemData:
	if item == null or not equipment.has(slot):
		return null
	var previous = equipment[slot]
	equipment[slot] = item
	if previous is ItemData:
		return previous as ItemData
	return null

## Remove o ItemData do slot e devolve-o.
func unequip_item(slot: String) -> ItemData:
	var item := equipped_item(slot)
	if item == null:
		return null
	equipment[slot] = ""
	return item

## Equipa um item da mochila no slot compatível, devolvendo o antigo ao
## mesmo espaço. Funciona para armas e para os demais equipamentos.
func equip_from_inventory(index: int) -> bool:
	if inventory == null:
		return false
	inventory.ensure_capacity()
	var item := inventory.item_at(index)
	if item == null or item.equip_slot == "" or not equipment.has(item.equip_slot):
		return false
	# Livros de Adição são consumidos na mochila, nunca equipados.
	if item.is_permanent():
		return false
	var slot := item.equip_slot
	var previous: ItemData = null
	if WEAPON_SLOTS.has(slot):
		if item.weapon_id == "":
			return false
		previous = equipped_item(slot)
		if previous == null:
			var old_id := equipped_weapon_id(slot)
			if old_id != "":
				previous = ItemData.from_weapon(old_id, slot)
		if not equip_weapon_item(slot, item):
			return false
	else:
		previous = equip_item(slot, item)
	inventory.clear_slot(index)
	if previous != null:
		inventory.set_slot(index, previous)
	return true

## Move o item equipado de volta para a mochila.
func unequip_to_inventory(slot: String) -> bool:
	if inventory == null:
		return false
	inventory.ensure_capacity()
	var item := equipped_item(slot)
	if item == null and WEAPON_SLOTS.has(slot):
		var weapon_id := equipped_weapon_id(slot)
		if weapon_id != "":
			item = ItemCatalog.create_instance(weapon_id + "_comum")
			if item == null:
				item = ItemData.from_weapon(weapon_id, slot)
	if item == null:
		return false
	if inventory.add_item(item) < 0:
		return false
	equipment[slot] = ""
	return true

## Equipa uma família de arma (id de WeaponData) num slot de arma.
## Passar "" esvazia o slot. Devolve false se o slot ou a arma não existirem.
func equip_weapon(slot: String, weapon_id: String) -> bool:
	if not WEAPON_SLOTS.has(slot):
		return false
	if weapon_id == "":
		unequip(slot)
		return true
	if not WeaponData.WEAPONS.has(weapon_id):
		return false
	equip(slot, weapon_id)
	return true

## Ids das armas equipadas (ignora slots vazios).
func equipped_weapons() -> Array:
	var result: Array = []
	for slot in WEAPON_SLOTS:
		var id := equipped_weapon_id(slot)
		if id != "":
			result.append(id)
	return result

## Família de arma equipada no slot, seja uma instância de item ou o id
## legado guardado como texto.
func equipped_weapon_id(slot: String) -> String:
	var value = equipment.get(slot, "")
	if value is ItemData:
		return (value as ItemData).weapon_id
	return str(value)

## Instância de arma equipada (null quando o slot guarda só a família).
func equipped_weapon_item(slot: String) -> ItemData:
	var value = equipment.get(slot, null)
	if value is ItemData and (value as ItemData).weapon_id != "":
		return value as ItemData
	return null

## Equipa uma instância de arma (ItemData) num slot de arma.
func equip_weapon_item(slot: String, item: ItemData) -> bool:
	if not WEAPON_SLOTS.has(slot) or item == null or item.weapon_id == "":
		return false
	equipment[slot] = item
	return true

## Modificadores de combate da arma equipada no slot (vazio se não houver).
func weapon_combat_mods(slot: String) -> Dictionary:
	var item := equipped_weapon_item(slot)
	if item == null:
		return {}
	return item.combat_mods.duplicate(true)

## Modificadores da família em uso, procurando nos dois slots de arma.
func weapon_combat_mods_for(weapon_id: String) -> Dictionary:
	for slot in WEAPON_SLOTS:
		if equipped_weapon_id(slot) == weapon_id:
			return weapon_combat_mods(slot)
	return {}

## A raça do personagem é afim a esta família de arma?
func has_racial_affinity(weapon_id: String) -> bool:
	return WeaponData.has_racial_affinity(race_id, weapon_id)

## Eficiência da arma para esta raça (1.0 = padrão; afinidade melhora).
func weapon_affinity_multiplier(weapon_id: String) -> float:
	return WeaponData.efficiency_multiplier(race_id, weapon_id)

# --- Livros de Adição (permanentes) -------------------------------------------

## Pode aplicar este livro? Devolve {"ok", "motivo"}.
## Motivos: "desconhecido", "duplicado", "ausente".
func can_apply_book(book_id: String) -> Dictionary:
	if not BookData.has(book_id):
		return {"ok": false, "motivo": "desconhecido"}
	if applied_books.has(book_id):
		return {"ok": false, "motivo": "duplicado"}
	if inventory == null or not inventory.has_item(book_id):
		return {"ok": false, "motivo": "ausente"}
	return {"ok": true, "motivo": ""}

## Consome o livro do inventário e grava o bônus permanente.
## Transação única: valida, retira o item e só então registra o bônus.
## Em multiplayer esta função deve rodar SOMENTE no servidor.
func apply_book(book_id: String) -> Dictionary:
	var check := can_apply_book(book_id)
	if not bool(check["ok"]):
		return check
	if not inventory.remove_item(book_id, 1):
		return {"ok": false, "motivo": "corrida"}
	applied_books.append(book_id)
	var effect := BookData.effect_of(book_id)
	for key in effect:
		permanent_bonus[key] = int(permanent_bonus.get(key, 0)) + int(effect[key])
	return {"ok": true, "motivo": "", "efeito": effect.duplicate()}

## Reconstrói o bônus permanente a partir do registro de livros aplicados.
## Usado no carregamento para nunca contar o mesmo livro duas vezes.
func recompute_book_bonus() -> void:
	permanent_bonus = {}
	for book_id in applied_books:
		var effect := BookData.effect_of(str(book_id))
		for key in effect:
			permanent_bonus[key] = int(permanent_bonus.get(key, 0)) + int(effect[key])

func applied_book_count() -> int:
	return applied_books.size()
