class_name PlayerSave
extends RefCounted
## Serialização completa da ficha do jogador (usada por ProfileStore, pelo
## salvamento local versionado e pela nuvem).
##
## Guarda tudo que define o personagem entre sessões: identidade, nível,
## classe, equipamentos (armas como instância ou família), mochila com
## quantidades, livros aplicados e bônus permanentes.
##
## O arquivo em si é responsabilidade de CloudSave (scripts/account), que
## versiona o progresso e sincroniza com a nuvem. Aqui só há conversão pura
## Dictionary <-> PlayerProfile, testável sem tocar no disco.

# --- Conversão ---------------------------------------------------------------

static func to_dict(profile: PlayerProfile) -> Dictionary:
	var equipment := {}
	for slot in profile.equipment:
		equipment[slot] = _slot_to_dict(profile.equipment[slot])
	var slots: Array = []
	if profile.inventory != null:
		for item in profile.inventory.slots:
			var data := item as ItemData
			slots.append(data.to_dict() if data != null else null)
	return {
		"player_name": profile.player_name,
		"race_id": profile.race_id,
		"gender": profile.gender,
		"level": profile.level,
		"xp": profile.xp,
		"class_id": profile.class_id,
		"subclass_id": profile.subclass_id,
		"equipment": equipment,
		"inventory_capacity": profile.inventory.capacity if profile.inventory != null else 0,
		"inventory": slots,
		"permanent_bonus": profile.permanent_bonus.duplicate(true),
		"applied_books": profile.applied_books.duplicate(),
		"gold": profile.gold,
		"materials": profile.materials.duplicate(true),
		"owns_sailboat": profile.owns_sailboat,
	}

static func from_dict(profile: PlayerProfile, data: Dictionary) -> void:
	if data.is_empty():
		return
	profile.player_name = str(data.get("player_name", profile.player_name))
	var race := str(data.get("race_id", profile.race_id)).strip_edges().to_lower()
	profile.race_id = race if ProgressionData.RACES.has(race) else "humano"
	var gender := str(data.get("gender", profile.gender)).strip_edges().to_lower()
	profile.gender = gender if gender == "feminino" else "masculino"
	profile.level = maxi(int(data.get("level", profile.level)), 1)
	profile.xp = maxi(int(data.get("xp", profile.xp)), 0)
	profile.class_id = str(data.get("class_id", profile.class_id))
	profile.subclass_id = str(data.get("subclass_id", profile.subclass_id))

	var equipment: Dictionary = data.get("equipment", {})
	for slot in PlayerProfile.SLOT_IDS:
		profile.equipment[slot] = _slot_from_dict(equipment.get(slot, {}))

	var inventory := Inventory.new()
	inventory.capacity = maxi(int(data.get("inventory_capacity", inventory.capacity)), 1)
	inventory.slots = []
	inventory.ensure_capacity()
	var saved_slots: Array = data.get("inventory", [])
	for i in range(mini(saved_slots.size(), inventory.capacity)):
		var entry = saved_slots[i]
		if entry is Dictionary:
			inventory.slots[i] = ItemData.from_dict(entry as Dictionary)
	profile.inventory = inventory

	profile.permanent_bonus = (data.get("permanent_bonus", {}) as Dictionary).duplicate(true)
	var books: Array = data.get("applied_books", [])
	profile.applied_books = []
	for book_id in books:
		profile.applied_books.append(str(book_id))
	profile.gold = maxi(int(data.get("gold", 150)), 0)
	var saved_mats: Dictionary = data.get("materials", {})
	profile.materials = {
		"madeira": maxi(int(saved_mats.get("madeira", 0)), 0),
		"tecido": maxi(int(saved_mats.get("tecido", 0)), 0),
		"ferro": maxi(int(saved_mats.get("ferro", 0)), 0),
	}
	profile.owns_sailboat = bool(data.get("owns_sailboat", false))

static func _slot_to_dict(value: Variant) -> Dictionary:
	if value is ItemData:
		return {"kind": "item", "item": (value as ItemData).to_dict()}
	var text := str(value) if value != null else ""
	if text != "":
		return {"kind": "family", "id": text}
	return {"kind": "empty"}

static func _slot_from_dict(data: Dictionary) -> Variant:
	match str(data.get("kind", "empty")):
		"item":
			var item = data.get("item", null)
			if item is Dictionary:
				return ItemData.from_dict(item as Dictionary)
		"family":
			return str(data.get("id", ""))
	return ""
