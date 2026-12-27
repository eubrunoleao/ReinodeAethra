class_name DamageSystem
extends RefCounted
## Fórmula central de dano do PvP. Nenhuma arma calcula o próprio dano.
##
## Ordem:
## 1. dano bruto da arma + habilidade (CombatCalculator);
## 2. curva de nível com retornos decrescentes (LevelScaling);
## 3. compensação parcial por equipamentos (EquipmentPower);
## 4. mitigação pela defesa do alvo;
## 5. resistência ao elemento oficial;
## 6. coeficiente de PvP;
## 7. limite de segurança por golpe (% da vida máxima);
## 8. postura, status e roubo de vida.

const PVP_TARGET_COEFFICIENT := 0.85
const MIN_DAMAGE := 1.0
const MAX_DAMAGE := 100000.0

## Sub-escolas de CombatData mapeadas nos seis elementos oficiais do PvP.
const ELEMENT_GROUP := {
	"fisico": "terra", "fogo": "fogo", "gelo": "agua", "raio": "vento",
	"veneno": "sombrio", "sombra": "sombrio", "sagrado": "luz",
	"arcano": "luz", "terra": "terra", "vento": "vento", "agua": "agua",
}

## Elemento oficial de uma escola de magia.
static func element_group(element: String) -> String:
	return str(ELEMENT_GROUP.get(element, "terra"))

## Fighter de um ator (o próprio ator ou o filho "Fighter").
static func fighter_of(node: Node) -> Node:
	if node == null:
		return null
	if node is Fighter:
		return node
	var direct := node.get_node_or_null("Fighter")
	if direct != null:
		return direct
	for child in node.get_children():
		if child is Fighter:
			return child
	return null

## Monta o pacote de dano de um golpe antes de a hurtbox aplicar a parte
## do corpo. Retorna também o detalhamento usado por testes e HUD.
static func attack_payload(attacker_fighter: Node, defender_fighter: Node,
		weapon: Dictionary, ability: Dictionary, rules: Dictionary = {},
		context: Dictionary = {}) -> Dictionary:
	var mode_rules: Dictionary = rules if not rules.is_empty() else PvpRules.mode("pvp_livre")
	var attacker := attacker_fighter as Fighter
	var defender := defender_fighter as Fighter
	var attacker_stats: Dictionary = {}
	var defender_stats: Dictionary = {}
	var attacker_level := 1
	var defender_level := 1
	if attacker != null:
		attacker_stats = attacker.effective_stats(mode_rules)
		attacker_level = attacker.level()
	if defender != null:
		defender_stats = defender.effective_stats(mode_rules)
		defender_level = defender.level()
	var defender_status: Array = defender.status_ids() if defender != null else []

	var damage_info := CombatCalculator.ability_damage(ability, weapon, attacker_stats, defender_status)
	var raw := float(damage_info.get("dano", 0.0))
	var advantage := LevelScaling.advantage(attacker_level, defender_level)
	var level_factor := LevelScaling.factor(advantage, float(mode_rules.get("level_intensity", 1.0)))
	raw *= level_factor

	var attacker_equipment := _equipment_total(attacker)
	var defender_equipment := _equipment_total(defender)
	var equipment_bonus := EquipmentPower.compensation(attacker_equipment, defender_equipment,
		float(mode_rules.get("equipment_cap", 0.35)))
	raw *= 1.0 + equipment_bonus

	var defense := _defense_of(defender, defender_stats)
	var before_mitigation := raw
	raw = CombatCalculator.mitigate(raw, defense)

	var element := str(damage_info.get("elemento", "fisico"))
	var official := element_group(element)
	var resistance := _resistance_of(defender, official)
	raw *= clampf(1.0 - resistance, 0.20, 1.80)
	raw *= PVP_TARGET_COEFFICIENT

	var max_health := _max_health_of(defender)
	var max_hit_fraction := float(mode_rules.get("max_hit_fraction", 0.60))
	raw = minf(raw, max_health * max_hit_fraction)
	raw = clampf(raw, MIN_DAMAGE, MAX_DAMAGE)

	var posture := raw * posture_ratio(weapon, ability)
	var statuses: Array = []
	for entry in ability.get("status", []):
		statuses.append(entry.duplicate())
	var passive_status := str(weapon.get("passiva_efeito", {}).get("aplica_status", ""))
	if passive_status != "":
		statuses.append({"id": passive_status, "chance": 1.0, "duracao": 0.0})

	var steal := float(attacker_stats.get("roubo_de_vida", 0.0))
	steal += CombatCalculator.passive_value(weapon, "roubo_de_vida", 0.0)
	steal = clampf(steal / 100.0 * float(mode_rules.get("lifesteal", 0.30)), 0.0, 0.50)

	return {
		"dano": raw,
		"postura": posture,
		"elemento": element,
		"elemento_oficial": official,
		"critico": bool(damage_info.get("critico", false)),
		"status": statuses,
		"roubo_vida": steal,
		"origem": str(ability.get("nome", "ataque")),
		"attack_id": str(context.get("attack_id", "")),
		"attacker_team": int(context.get("team", 0)),
		"breakdown": {
			"bruto": float(damage_info.get("dano", 0.0)),
			"nivel": level_factor,
			"nivel_diferenca": advantage,
			"equipamento": 1.0 + equipment_bonus,
			"defesa": defense,
			"mitigado": before_mitigation - raw,
			"resistencia": resistance,
			"coeficiente_pvp": PVP_TARGET_COEFFICIENT,
			"limite_golpe": max_health * max_hit_fraction,
			"final": raw,
		},
	}

## Peso do golpe na postura por família de arma.
static func posture_ratio(weapon: Dictionary, ability: Dictionary) -> float:
	if str(ability.get("tipo", "")) == "defesa":
		return 0.0
	match str(weapon.get("familia", "")):
		"impacto", "impacto_pesado":
			return 1.20
		"lamina":
			return 0.80
		"lamina_pesada":
			return 1.00
		"punho":
			return 0.90
		"distancia":
			return 0.35
		"magia_pesada", "magia_leve":
			return 0.40
		"haste":
			return 0.90
		"lamina_dupla":
			return 0.60
	return 0.60

static func _equipment_total(fighter: Fighter) -> float:
	if fighter != null:
		var rating: Dictionary = fighter.equipment_rating()
		return float(rating.get("total", 0.0))
	return 0.0

static func _defense_of(fighter: Fighter, stats: Dictionary) -> float:
	if fighter != null:
		return fighter.defense_value()
	return float(stats.get("defesa", 0.0))

static func _resistance_of(fighter: Fighter, official_element: String) -> float:
	if fighter != null:
		return fighter.resistance(official_element)
	return 0.0

static func _max_health_of(fighter: Fighter) -> float:
	if fighter != null:
		return fighter.max_health
	return 100.0
