class_name PvpRules
extends RefCounted
## Regras por modo de PvP. A normalização de arena é TEMPORÁRIA: os valores
## derivados só existem durante a luta e nunca são gravados no perfil.

const MODES := {
	"duelo": {
		"nome": "Duelo", "level_intensity": 0.75, "equipment_cap": 0.30,
		"normalization": 0.0, "lifesteal": 0.35, "friendly_fire": false,
		"max_hit_fraction": 0.45, "allow_consumables": false,
	},
	"pvp_livre": {
		"nome": "PvP Livre", "level_intensity": 1.0, "equipment_cap": 0.35,
		"normalization": 0.0, "lifesteal": 0.30, "friendly_fire": false,
		"max_hit_fraction": 0.60, "allow_consumables": true,
	},
	"arena": {
		"nome": "Arena", "level_intensity": 0.55, "equipment_cap": 0.25,
		"normalization": 0.35, "lifesteal": 0.25, "friendly_fire": false,
		"max_hit_fraction": 0.35, "allow_consumables": false,
	},
	"grupo": {
		"nome": "PvP em Grupo", "level_intensity": 0.85, "equipment_cap": 0.30,
		"normalization": 0.0, "lifesteal": 0.30, "friendly_fire": false,
		"max_hit_fraction": 0.50, "allow_consumables": true,
	},
	"evento": {
		"nome": "Evento", "level_intensity": 0.65, "equipment_cap": 0.30,
		"normalization": 0.15, "lifesteal": 0.30, "friendly_fire": false,
		"max_hit_fraction": 0.45, "allow_consumables": true,
	},
}

static func mode(id: String) -> Dictionary:
	return MODES.get(id, MODES["pvp_livre"])

static func ids() -> Array:
	return MODES.keys()

## Atributos derivados para o combate. Com normalização 0 devolve uma cópia
## dos atributos reais. Com normalização > 0 comprime parte do bônus de
## equipamento, mantendo raça, classe, nível e build.
static func derived_stats(profile: PlayerProfile, rules: Dictionary) -> Dictionary:
	if profile == null:
		return ProgressionData.BASE_STATS.duplicate()
	var raw := profile.stats()
	var normalization := clampf(float(rules.get("normalization", 0.0)), 0.0, 1.0)
	if normalization <= 0.0:
		return raw
	var item_bonus := _equipped_bonus(profile)
	var result := raw.duplicate()
	for key in item_bonus:
		if not result.has(key):
			continue
		var kept := float(item_bonus[key]) * (1.0 - normalization * 0.65)
		result[key] = float(result[key]) - float(item_bonus[key]) + kept
	return result

## Soma dos bônus dos itens equipados (sem alterar nada no perfil).
static func _equipped_bonus(profile: PlayerProfile) -> Dictionary:
	var total: Dictionary = {}
	for slot in PlayerProfile.SLOT_IDS:
		var item := profile.equipped_item(slot)
		if item == null:
			continue
		for key in item.bonus:
			total[key] = float(total.get(key, 0.0)) + float(item.bonus[key])
	return total

## Os seis elementos oficiais do PvP.
static func official_elements() -> Array:
	return ["luz", "fogo", "vento", "terra", "sombrio", "agua"]
