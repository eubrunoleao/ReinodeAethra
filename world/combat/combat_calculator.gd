class_name CombatCalculator
extends RefCounted
## Fórmulas de combate. Tudo aqui é estático e independente de cena, para
## poder ser testado sem carregar o mundo.
##
## Poder da arma   = dano_base * (1 + escala * 3%) * (1 + secundária * 1%)
## Dano da magia   = poder * multiplicador * golpes + bônus de magia
## Mitigação       = 100 / (100 + defesa efetiva * 2)
## Crítico         = chance da arma + bônus da habilidade + agilidade * 0,1%

const STAT_SCALE := 0.03
const SECONDARY_SCALE := 0.01
const AGILITY_CRIT := 0.001
const CRIT_MULTIPLIER := 1.6
const MITIGATION_FACTOR := 2.0

## Poder médio de um golpe da arma, já com as escalas de atributo.
static func weapon_power(weapon: Dictionary, stats: Dictionary) -> float:
	var base := float(weapon.get("dano_base", 10.0))
	var scale_key := str(weapon.get("escala", "forca"))
	var power := base * (1.0 + float(stats.get(scale_key, 0)) * STAT_SCALE)
	var secondary := str(weapon.get("escala_secundaria", ""))
	if secondary != "":
		power *= 1.0 + float(stats.get(secondary, 0)) * SECONDARY_SCALE
	return power

## Chance de crítico de uma habilidade com a arma atual.
static func crit_chance(weapon: Dictionary, ability: Dictionary, stats: Dictionary) -> float:
	var chance := float(weapon.get("critico", 0.05))
	chance += float(ability.get("critico_bonus", 0.0))
	chance += float(stats.get("agilidade", 0)) * AGILITY_CRIT
	return clampf(chance, 0.0, 0.9)

## Afinidades elementais contra os status do alvo (ex.: raio em alvo molhado).
static func element_interaction(element: String, target_statuses: Array) -> float:
	var multiplier := 1.0
	if target_statuses.has("congelado") and element == "fogo":
		multiplier *= 1.35
	if target_statuses.has("molhado") and element == "raio":
		multiplier *= 1.40
	if target_statuses.has("queimadura") and element == "gelo":
		multiplier *= 1.20
	if target_statuses.has("choque") and element == "terra":
		multiplier *= 1.15
	if target_statuses.has("vulneravel"):
		multiplier *= 1.20
	return multiplier

## Dano bruto de uma habilidade antes da defesa do alvo.
## Retorna {dano, elemento, critico, golpes}.
static func ability_damage(ability: Dictionary, weapon: Dictionary, stats: Dictionary,
		target_statuses: Array = []) -> Dictionary:
	var power := weapon_power(weapon, stats)
	var multiplier := float(ability.get("dano", 1.0))
	var hits := maxi(int(ability.get("golpes", 1)), 1)
	var bonus_magic := float(ability.get("escala_magia", 0.0)) * float(stats.get("magia", 0))
	var element := str(ability.get("elemento", "fisico"))
	var total := power * multiplier * hits + bonus_magic
	total *= element_interaction(element, target_statuses)
	var is_crit := randf() < crit_chance(weapon, ability, stats)
	if is_crit:
		total *= CRIT_MULTIPLIER
	return {
		"dano": total,
		"elemento": element,
		"critico": is_crit,
		"golpes": hits,
	}

## Reduz o dano pela defesa do alvo.
static func mitigate(raw_damage: float, defense: float, ignore_defense := 0.0) -> float:
	var effective := maxf(defense * (1.0 - clampf(ignore_defense, 0.0, 0.9)), 0.0)
	return raw_damage * (100.0 / (100.0 + effective * MITIGATION_FACTOR))

## Dano final aplicado a um alvo, considerando defesa, perfuração e escudo.
## Retorna {dano, absorvido}.
static func resolve_damage(raw_damage: float, target_defense: float,
		ignore_defense := 0.0, target_statuses: Array = []) -> Dictionary:
	var final_damage := mitigate(raw_damage, target_defense, ignore_defense)
	var absorbed := 0.0
	if target_statuses.has("escudo"):
		absorbed = final_damage * 0.25
		final_damage -= absorbed
	return {"dano": final_damage, "absorvido": absorbed}

## Cura de uma habilidade de suporte.
static func heal_amount(ability: Dictionary, stats: Dictionary) -> float:
	var base := float(ability.get("cura", 0.0))
	var scale_key := str(ability.get("cura_escala", "magia"))
	return base * (1.0 + float(stats.get(scale_key, 0)) * STAT_SCALE)

## Custo de mana da habilidade (0 para ataques básicos).
static func ability_cost(ability: Dictionary) -> int:
	return maxi(int(ability.get("custo", 0)), 0)

## Recarga efetiva, já com modificadores da arma (ex.: varinha).
static func ability_cooldown(ability: Dictionary, weapon: Dictionary) -> float:
	var cooldown := float(ability.get("recarga", 1.0))
	var reduction := float(weapon.get("passiva_efeito", {}).get("recarga_pct", 0.0))
	return maxf(cooldown * (1.0 + reduction), 0.1)

## Bônus percentual de uma passiva, se existir.
static func passive_value(weapon: Dictionary, key: String, fallback := 0.0) -> float:
	var effect: Dictionary = weapon.get("passiva_efeito", {})
	return float(effect.get(key, fallback))
