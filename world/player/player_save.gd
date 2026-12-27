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
			var entry: Variant = null
			var data := item as ItemData
			slots.append(data.to_dict() if data != null else null)
	var stash_dicts: Array = []
	for s_item in profile.house_stash:
		var sdata := s_item as ItemData
		if sdata != null:
			stash_dicts.append(sdata.to_dict())
	var rack_dicts: Array = []
	for r_item in profile.house_weapon_rack:
		var rdata := r_item as ItemData
		if rdata != null:
			rack_dicts.append(rdata.to_dict())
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
		"potions": profile.potions.duplicate(true),
		"owns_sailboat": profile.owns_sailboat,
		"sail_theme": profile.sail_theme,
		"horse_theme": profile.horse_theme,
		"unlocked_themes": profile.unlocked_themes.duplicate(),
		"talked_sages": profile.talked_sages.duplicate(),
		"discovered_shrines": profile.discovered_shrines.duplicate(),
		"synced_towers": profile.synced_towers.duplicate(),
		"opened_secrets": profile.opened_secrets.duplicate(),
		"fog_explored": profile.fog_explored,
		"fog_enabled": profile.fog_enabled,
		"map_pins": profile.map_pins.duplicate(true),
		"minimap_rotate": profile.minimap_rotate,
		"house_data": profile.house_data.duplicate(true),
		"house_stash": stash_dicts,
		"house_weapon_rack": rack_dicts,
		"defeated_bosses": profile.defeated_bosses.duplicate(),
		"reputation": profile.reputation.duplicate(true),
		"active_title": profile.active_title,
		"season_idx": profile.season_idx,
		"season_day": profile.season_day,
		"ruined_villages": profile.ruined_villages.duplicate(),
		"rebuilt_villages": profile.rebuilt_villages.duplicate(),
		"village_rebuild_progress": profile.village_rebuild_progress.duplicate(true),
		"unlocked_mounts": profile.unlocked_mounts.duplicate(),
		"active_mount": profile.active_mount,
		"hired_companions": profile.hired_companions.duplicate(),
		"active_companion": profile.active_companion,
		"cooked_meals": profile.cooked_meals.duplicate(true),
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
		"pedra": maxi(int(saved_mats.get("pedra", 0)), 0),
		"tecido": maxi(int(saved_mats.get("tecido", 0)), 0),
		"ferro": maxi(int(saved_mats.get("ferro", 0)), 0),
		"minerio": maxi(int(saved_mats.get("minerio", 0)), 0),
		"cristal": maxi(int(saved_mats.get("cristal", 0)), 0),
		"peixe": maxi(int(saved_mats.get("peixe", 0)), 0),
		"peixe_raro": maxi(int(saved_mats.get("peixe_raro", 0)), 0),
		"erva": maxi(int(saved_mats.get("erva", 0)), 0),
		"ovo": maxi(int(saved_mats.get("ovo", 0)), 0),
		"leite": maxi(int(saved_mats.get("leite", 0)), 0),
	}
	var saved_pots: Dictionary = data.get("potions", {})
	profile.potions = {
		"vida": maxi(int(saved_pots.get("vida", 2)), 0),
		"mana": maxi(int(saved_pots.get("mana", 2)), 0),
	}
	profile.owns_sailboat = bool(data.get("owns_sailboat", false))
	profile.sail_theme = str(data.get("sail_theme", "classico"))
	profile.horse_theme = str(data.get("horse_theme", "real"))
	var saved_themes: Array = data.get("unlocked_themes", ["sail:classico", "horse:real"])
	profile.unlocked_themes = []
	for tk in saved_themes:
		profile.unlocked_themes.append(str(tk))
	if not profile.unlocked_themes.has("sail:classico"):
		profile.unlocked_themes.append("sail:classico")
	if not profile.unlocked_themes.has("horse:real"):
		profile.unlocked_themes.append("horse:real")
	var saved_sages: Array = data.get("talked_sages", [])
	profile.talked_sages = []
	for sid in saved_sages:
		profile.talked_sages.append(str(sid))
	profile.discovered_shrines = []
	for shid in data.get("discovered_shrines", []):
		profile.discovered_shrines.append(str(shid))
	profile.synced_towers = []
	for twid in data.get("synced_towers", []):
		profile.synced_towers.append(str(twid))
	profile.opened_secrets = []
	for scid in data.get("opened_secrets", []):
		profile.opened_secrets.append(str(scid))
	profile.fog_explored = str(data.get("fog_explored", ""))
	profile.fog_enabled = bool(data.get("fog_enabled", true))
	profile.minimap_rotate = bool(data.get("minimap_rotate", false))
	profile.map_pins = []
	var saved_pins = data.get("map_pins", [])
	if saved_pins is Array:
		for entry in saved_pins:
			if entry is Dictionary:
				var pd: Dictionary = entry
				profile.map_pins.append({
					"id": str(pd.get("id", "")),
					"x": float(pd.get("x", 0.0)),
					"z": float(pd.get("z", 0.0)),
					"icon": str(pd.get("icon", "⭐")),
					"label": str(pd.get("label", "Pino")),
				})
	var saved_house = data.get("house_data", {})
	profile.house_data = (saved_house as Dictionary).duplicate(true) if saved_house is Dictionary else {}
	profile.house_stash = []
	var saved_stash = data.get("house_stash", [])
	if saved_stash is Array:
		for entry in saved_stash:
			if entry is Dictionary:
				var inst := ItemData.from_dict(entry as Dictionary)
				if inst != null:
					profile.house_stash.append(inst)
	profile.house_weapon_rack = []
	var saved_rack = data.get("house_weapon_rack", [])
	if saved_rack is Array:
		for entry in saved_rack:
			if entry is Dictionary:
				var rinst := ItemData.from_dict(entry as Dictionary)
				if rinst != null:
					profile.house_weapon_rack.append(rinst)
	profile.defeated_bosses = []
	for bid in data.get("defeated_bosses", []):
		var bs := str(bid)
		if bs != "" and not profile.defeated_bosses.has(bs):
			profile.defeated_bosses.append(bs)
	var default_rep := {"humano": 0, "elfo": 0, "anao": 0, "orc": 0, "sombrio": 0, "draconiano": 0}
	var saved_rep = data.get("reputation", {})
	if saved_rep is Dictionary:
		for rk in default_rep:
			default_rep[rk] = maxi(int((saved_rep as Dictionary).get(rk, 0)), 0)
	profile.reputation = default_rep
	profile.active_title = str(data.get("active_title", ""))
	profile.season_idx = clampi(int(data.get("season_idx", 0)), 0, 3)
	profile.season_day = maxi(int(data.get("season_day", 0)), 0)
	profile.ruined_villages = []
	for vid in data.get("ruined_villages", []):
		var vs := str(vid)
		if vs != "" and not profile.ruined_villages.has(vs):
			profile.ruined_villages.append(vs)
	profile.rebuilt_villages = []
	for rvid in data.get("rebuilt_villages", []):
		var rvs := str(rvid)
		if rvs != "" and not profile.rebuilt_villages.has(rvs):
			profile.rebuilt_villages.append(rvs)
	var saved_vp = data.get("village_rebuild_progress", {})
	profile.village_rebuild_progress = (saved_vp as Dictionary).duplicate(true) if saved_vp is Dictionary else {}
	profile.unlocked_mounts = ["cavalo"]
	for um in data.get("unlocked_mounts", []):
		var ums := str(um)
		if ums != "" and not profile.unlocked_mounts.has(ums):
			profile.unlocked_mounts.append(ums)
	var act_m := str(data.get("active_mount", "cavalo"))
	profile.active_mount = act_m if profile.unlocked_mounts.has(act_m) else "cavalo"
	profile.hired_companions = []
	for hc in data.get("hired_companions", []):
		var hcs := str(hc)
		if hcs != "" and not profile.hired_companions.has(hcs):
			profile.hired_companions.append(hcs)
	var act_c := str(data.get("active_companion", ""))
	profile.active_companion = act_c if profile.hired_companions.has(act_c) else ""
	var saved_meals = data.get("cooked_meals", {})
	profile.cooked_meals = {}
	if saved_meals is Dictionary:
		for mk in (saved_meals as Dictionary):
			var mq := maxi(int((saved_meals as Dictionary)[mk]), 0)
			if mq > 0:
				profile.cooked_meals[str(mk)] = mq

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
