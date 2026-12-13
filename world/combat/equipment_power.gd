class_name EquipmentPower
extends RefCounted
## Mede o peso real dos equipamentos no PvP.
##
## Não soma "nível do item + nível do jogador". Calcula uma nota de combate
## a partir de: atributos da arma para a build atual, bônus permanentes,
## raridade, nível do item, afinidade racial e sinergia com a arma.
## A nota serve para compensação parcial, nunca para anular o nível.

## Quanto da diferença relativa de equipamento vira vantagem de dano.
const COMPENSATION_SLOPE := 0.50
const DEFAULT_CAP := 0.35

## Nota de um item individual.
static func item_rating(item: ItemData, stats: Dictionary) -> float:
	if item == null:
		return 0.0
	var rarity_multiplier := 1.0 + float(item.raridade) * 0.08
	var level_multiplier := 1.0 + float(maxi(item.nivel - 1, 0)) * 0.05
	var bonus_sum := 0.0
	for key in item.bonus:
		var value := float(item.bonus[key])
		match str(key):
			"mana":
				bonus_sum += value * 0.15
			"roubo_de_vida":
				bonus_sum += value * 2.0
			_:
				bonus_sum += value
	var weapon_score := 0.0
	if item.weapon_id != "":
		var resolved := CombatData.resolve_weapon_id(item.weapon_id)
		var weapon: Dictionary = CombatData.WEAPONS.get(resolved, {})
		weapon_score = CombatCalculator.weapon_power(weapon, stats) * 0.35
	return (10.0 + bonus_sum + weapon_score) * rarity_multiplier * level_multiplier

## Nota da arma equipada em um slot (ItemData ou id de família).
static func weapon_slot_rating(profile: PlayerProfile, slot: String) -> float:
	var item := profile.equipped_item(slot)
	if item != null:
		var item_score := item_rating(item, profile.stats())
		if item.weapon_id != "":
			item_score *= WeaponData.efficiency_multiplier(profile.race_id, item.weapon_id)
		return item_score
	var weapon_id := profile.equipped(slot)
	if weapon_id == "":
		return 0.0
	var resolved := CombatData.resolve_weapon_id(weapon_id)
	var weapon: Dictionary = CombatData.WEAPONS.get(resolved, {})
	var rating := CombatCalculator.weapon_power(weapon, profile.stats()) * 0.35
	rating *= WeaponData.efficiency_multiplier(profile.race_id, resolved)
	return rating

## Nota completa: arma(s), equipamentos e Livros de Adição.
## Retorna {arma, equipamento, livros, total}.
static func rating(profile: PlayerProfile) -> Dictionary:
	if profile == null:
		return {"arma": 0.0, "equipamento": 0.0, "livros": 0.0, "total": 0.0}
	var stats := profile.stats()
	var weapon_score := 0.0
	for slot in PlayerProfile.WEAPON_SLOTS:
		weapon_score += weapon_slot_rating(profile, slot)
	var gear_score := 0.0
	var book_score := 0.0
	for slot in PlayerProfile.SLOT_IDS:
		if PlayerProfile.WEAPON_SLOTS.has(slot):
			continue
		var item := profile.equipped_item(slot)
		if item == null:
			continue
		var value := item_rating(item, stats)
		if slot.begins_with("livro"):
			book_score += value
		else:
			gear_score += value
	# Livros de Adição aplicados permanentemente também pesam no PvP.
	for book_id in profile.applied_books:
		var effect := BookData.effect_of(str(book_id))
		for key in effect:
			var amount := float(effect[key])
			match str(key):
				"mana":
					book_score += amount * 0.15
				"roubo_de_vida":
					book_score += amount * 2.0
				_:
					book_score += amount
	var total := weapon_score + gear_score + book_score
	return {"arma": weapon_score, "equipamento": gear_score, "livros": book_score, "total": total}

## Compensação relativa e limitada. Positiva favorece o atacante.
static func compensation(attacker_rating: float, defender_rating: float,
		cap := DEFAULT_CAP) -> float:
	var reference := maxf(defender_rating, 1.0)
	var relative := (attacker_rating - defender_rating) / reference
	return clampf(relative * COMPENSATION_SLOPE, -cap, cap)
