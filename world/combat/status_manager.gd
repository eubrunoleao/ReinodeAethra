class_name StatusManager
extends Node
## Controla os efeitos de status de um ator (jogador, NPC ou monstro).
##
## Uso típico: adicione como filho do ator e chame setup(ator).
## O ator precisa expor, opcionalmente:
##   take_damage(payload: Dictionary)
##   heal(amount: float)
##
## Os status são definidos em CombatData.STATUS. Efeitos de dano/cura
## aplicam tick a cada intervalo; os modificadores são consultados pelo
## controlador de combate e pelo movimento.

signal status_applied(id: String, duration: float)
signal status_expired(id: String)
signal status_ticked(id: String, amount: float)

## Elemento usado pelo tick de cada status de dano.
const TICK_ELEMENT := {
	"queimadura": "fogo",
	"sangramento": "fisico",
	"envenenado": "veneno",
}

var actor: Node
var _active: Dictionary = {}

func setup(p_actor: Node) -> void:
	actor = p_actor

func _process(delta: float) -> void:
	if _active.is_empty():
		return
	for id in _active.keys():
		var entry: Dictionary = _active[id]
		var definition: Dictionary = CombatData.STATUS.get(id, {})
		entry["tempo"] = float(entry.get("tempo", 0.0)) - delta
		var tick_time := float(definition.get("tick", 0.0))
		if tick_time > 0.0:
			entry["tick"] = float(entry.get("tick", 0.0)) + delta
			while float(entry["tick"]) >= tick_time:
				entry["tick"] = float(entry["tick"]) - tick_time
				_apply_tick(id, entry, definition)
		if float(entry["tempo"]) <= 0.0:
			_active.erase(id)
			status_expired.emit(id)

## Aplica (ou renova) um status. "poder" é o dano de origem, usado
## pelos efeitos de dano/cura ao longo do tempo.
func apply(id: String, duration := -1.0, power := 0.0, stacks := 1) -> void:
	var definition: Dictionary = CombatData.STATUS.get(id, {})
	if definition.is_empty():
		return
	var total_duration := duration
	if total_duration <= 0.0:
		total_duration = float(definition.get("duracao", 3.0))
	if _active.has(id):
		var entry: Dictionary = _active[id]
		entry["tempo"] = maxf(float(entry["tempo"]), total_duration)
		entry["stacks"] = mini(int(entry["stacks"]) + stacks, int(definition.get("max_stacks", 1)))
		entry["poder"] = maxf(float(entry["poder"]), power)
	else:
		_active[id] = {"tempo": total_duration, "stacks": stacks, "poder": power, "tick": 0.0}
	status_applied.emit(id, total_duration)

func has(id: String) -> bool:
	return _active.has(id)

func ids() -> Array:
	return _active.keys()

func remaining(id: String) -> float:
	if not _active.has(id):
		return 0.0
	return float((_active[id] as Dictionary).get("tempo", 0.0))

func remove(id: String) -> void:
	if _active.erase(id):
		status_expired.emit(id)

func clear() -> void:
	for id in _active.keys():
		status_expired.emit(id)
	_active.clear()

## Remove apenas os efeitos negativos (dano, controle e debuff).
func clear_debuffs() -> void:
	for id in _active.keys():
		var definition: Dictionary = CombatData.STATUS.get(id, {})
		if str(definition.get("tipo", "")) != "buff":
			remove(id)

## Produto dos modificadores ativos para uma chave (ex.: "velocidade").
func modifier(key: String, base := 1.0) -> float:
	var result := base
	for id in _active:
		var definition: Dictionary = CombatData.STATUS.get(id, {})
		var modifiers: Dictionary = definition.get("modificadores", {})
		if modifiers.has(key):
			result *= float(modifiers[key])
	return result

func speed_multiplier() -> float:
	return modifier("velocidade")

func damage_taken_multiplier() -> float:
	return modifier("dano_recebido")

func damage_dealt_multiplier() -> float:
	return modifier("dano_causado")

func evasion() -> float:
	var result := 0.0
	for id in _active:
		var modifiers: Dictionary = CombatData.STATUS.get(id, {}).get("modificadores", {})
		result += float(modifiers.get("esquiva", 0.0))
	return clampf(result, 0.0, 0.8)

## Lista pronta para HUD: [{id, nome, tempo, stacks, cor}].
func summary() -> Array:
	var result: Array = []
	for id in _active:
		var entry: Dictionary = _active[id]
		var definition: Dictionary = CombatData.STATUS.get(id, {})
		result.append({
			"id": id,
			"nome": definition.get("nome", id),
			"tempo": float(entry.get("tempo", 0.0)),
			"stacks": int(entry.get("stacks", 1)),
			"cor": definition.get("cor", Color.WHITE),
		})
	return result

func _apply_tick(id: String, entry: Dictionary, definition: Dictionary) -> void:
	var stacks := int(entry.get("stacks", 1))
	var power := float(entry.get("poder", 0.0))
	var damage_fraction := float(definition.get("dano_fracao", 0.0))
	if damage_fraction > 0.0 and actor != null:
		var amount := maxf(power, 1.0) * damage_fraction * stacks
		if actor.has_method("take_damage"):
			actor.take_damage({
				"dano": amount,
				"elemento": TICK_ELEMENT.get(id, "fisico"),
				"critico": false,
				"origem": "status:%s" % id,
			})
		status_ticked.emit(id, amount)
	var heal_fraction := float(definition.get("cura_fracao", 0.0))
	if heal_fraction > 0.0 and actor != null:
		var heal_amount := maxf(power, 10.0) * heal_fraction * stacks
		if actor.has_method("heal"):
			actor.heal(heal_amount)
		status_ticked.emit(id, -heal_amount)
