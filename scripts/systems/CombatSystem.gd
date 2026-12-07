extends Node

## Sistema de Combate - Interface base para mecânicas de combate
## Implementação completa virá na Fase 4

signal combat_started(attacker_id: String, defender_id: String)
signal combat_ended(entity_id: String, victory: bool)
signal damage_dealt(target_id: String, amount: int, is_critical: bool, damage_type: String)
signal damage_taken(amount: int, source_id: String, damage_type: String)
signal entity_died(entity_id: String, killer_id: String)
signal skill_used(user_id: String, skill_id: String, targets: Array[String])
signal skill_cooldown_changed(skill_id: String, remaining_time: float)
signal block_parried(attacker_id: String, defender_id: String)
signal dodge_successful(entity_id: String)
signal status_effect_applied(target_id: String, effect_id: String, duration: float)
signal status_effect_removed(target_id: String, effect_id: String)

enum DamageType {
	PHYSICAL,
	MAGICAL,
	FIRE,
	ICE,
	LIGHTNING,
	POISON,
	HOLY,
	DARK,
	TRUE
}

enum CombatState {
	IDLE,
	IN_COMBAT,
	CASTING,
	CHANNELING,
	STUNNED,
	DEAD
}

# Registros de combate ativos
var active_combats: Dictionary = {} # combat_id -> CombatData
var entity_combat_state: Dictionary = {} # entity_id -> CombatState
var skill_cooldowns: Dictionary = {} # entity_id -> {skill_id -> end_time}
var status_effects: Dictionary = {} # entity_id -> {effect_id -> EffectData}

class CombatData:
	var attacker_id: String
	var defender_id: String
	var start_time: float
	var last_action_time: float
	var damage_dealt: int = 0
	var damage_taken: int = 0

class EffectData:
	var effect_id: String
	var start_time: float
	var duration: float
	var tick_interval: float = 0.0
	var last_tick_time: float = 0.0
	var stacks: int = 1
	var source_id: String
	var data: Dictionary = {}

func _ready() -> void:
	# Inicialização básica
	pass

func _process(delta: float) -> void:
	_process_skill_cooldowns(delta)
	_process_status_effects(delta)
	_process_combat_timeouts(delta)

# ==================== COMBATE BÁSICO ====================

func start_combat(attacker_id: String, defender_id: String) -> String:
	"""Inicia um registro de combate entre duas entidades"""
	var combat_id = "%s_vs_%s_%d" % [attacker_id, defender_id, Time.get_ticks_msec()]
	
	var combat_data = CombatData.new()
	combat_data.attacker_id = attacker_id
	combat_data.defender_id = defender_id
	combat_data.start_time = Time.get_time_dict_from_system()["unix_time"]
	combat_data.last_action_time = combat_data.start_time
	
	active_combats[combat_id] = combat_data
	entity_combat_state[attacker_id] = CombatState.IN_COMBAT
	entity_combat_state[defender_id] = CombatState.IN_COMBAT
	
	combat_started.emit(attacker_id, defender_id)
	EventBus.instance.emit_combat_started(defender_id)
	
	return combat_id

func end_combat(entity_id: String, victory: bool) -> void:
	"""Finaliza combate para uma entidade"""
	# Encontrar e remover combates envolvendo esta entidade
	var to_remove = []
	for combat_id in active_combats:
		var combat = active_combats[combat_id]
		if combat.attacker_id == entity_id or combat.defender_id == entity_id:
			to_remove.append(combat_id)
	
	for cid in to_remove:
		active_combats.erase(cid)
	
	entity_combat_state[entity_id] = CombatState.IDLE
	combat_ended.emit(entity_id, victory)
	EventBus.instance.emit_combat_ended(victory)

func is_in_combat(entity_id: String) -> bool:
	return entity_combat_state.get(entity_id, CombatState.IDLE) == CombatState.IN_COMBAT

func get_combat_state(entity_id: String) -> CombatState:
	return entity_combat_state.get(entity_id, CombatState.IDLE)

func set_combat_state(entity_id: String, state: CombatState) -> void:
	entity_combat_state[entity_id] = state

# ==================== DANO ====================

func calculate_damage(attacker_data: Dictionary, defender_data: Dictionary, skill_data: Dictionary = {}) -> Dictionary:
	"""
	Calcula dano baseado em stats do atacante, defensor e skill usada
	Retorna: {base_damage, final_damage, is_critical, damage_type, mitigated_amount}
	"""
	# Placeholder - implementação completa na Fase 4
	var base_damage = skill_data.get("base_damage", 10)
	var damage_type = DamageType.PHYSICAL
	
	# Stats do atacante
	var attack_power = attacker_data.get("attack_power", 10)
	var crit_chance = attacker_data.get("crit_chance", 0.05)
	var crit_multiplier = attacker_data.get("crit_multiplier", 1.5)
	var penetration = attacker_data.get("penetration", 0)
	
	# Stats do defensor
	var armor = defender_data.get("armor", 0)
	var resistance = defender_data.get("resistance", 0)
	var evasion = defender_data.get("evasion", 0.0)
	
	# Cálculo simplificado
	var is_critical = randf() < crit_chance
	var damage = base_damage + attack_power
	
	if is_critical:
		damage = int(damage * crit_multiplier)
	
	# Mitigação básica
	var mitigation = 0
	if damage_type == DamageType.PHYSICAL:
		mitigation = max(0, armor - penetration)
		damage = max(1, damage - mitigation)
	else:
		mitigation = max(0, resistance - penetration)
		damage = max(1, damage - mitigation)
	
	# Evasion check
	if randf() < evasion:
		return {
			"base_damage": base_damage,
			"final_damage": 0,
			"is_critical": false,
			"damage_type": damage_type,
			"mitigated_amount": damage,
			"evaded": true
		}
	
	return {
		"base_damage": base_damage,
		"final_damage": damage,
		"is_critical": is_critical,
		"damage_type": damage_type,
		"mitigated_amount": mitigation,
		"evaded": false
	}

func apply_damage(target_id: String, amount: int, source_id: String, damage_type: int = DamageType.PHYSICAL, is_critical: bool = false) -> void:
	"""Aplica dano a uma entidade"""
	if amount <= 0:
		return
	
	var type_name = DamageType.keys()[damage_type] if damage_type < DamageType.keys().size() else "PHYSICAL"
	
	damage_dealt.emit(target_id, amount, is_critical, type_name)
	damage_taken.emit(amount, source_id, type_name)
	EventBus.instance.emit_damage_dealt(target_id, amount, is_critical)
	EventBus.instance.emit_damage_taken(amount, source_id)
	EventBus.instance.emit_show_damage_number(Vector2.ZERO, amount, is_critical) # Posição real virá da entidade
	
	# Verificar morte (integração com PlayerData/EntitySystem virá depois)
	# if target_health <= 0: entity_died.emit(target_id, source_id)

func heal(target_id: String, amount: int, source_id: String) -> void:
	"""Cura uma entidade"""
	if amount <= 0:
		return
	# Integração com sistema de vida virá depois
	EventBus.instance.emit_show_notification("Curado: %d" % [amount], "success")

# ==================== SKILLS ====================

func use_skill(user_id: String, skill_id: String, targets: Array[String]) -> bool:
	"""Tenta usar uma skill"""
	# Verificar cooldown
	if is_skill_on_cooldown(user_id, skill_id):
		var remaining = get_skill_cooldown_remaining(user_id, skill_id)
		EventBus.instance.emit_show_notification("Skill em cooldown: %.1fs" % [remaining], "warning")
		return false
	
	# Verificar recursos (mana, stamina) - integração posterior
	# Verificar range, line of sight, etc.
	
	# Aplicar cooldown
	var skill_data = _get_skill_data(skill_id)
	var cooldown = skill_data.get("cooldown", 1.0)
	set_skill_cooldown(user_id, skill_id, cooldown)
	
	# Executar efeito da skill
	_execute_skill_effect(user_id, skill_id, targets)
	
	skill_used.emit(user_id, skill_id, targets)
	return true

func is_skill_on_cooldown(user_id: String, skill_id: String) -> bool:
	if not skill_cooldowns.has(user_id):
		return false
	if not skill_cooldowns[user_id].has(skill_id):
		return false
	return Time.get_time_dict_from_system()["unix_time"] < skill_cooldowns[user_id][skill_id]

func get_skill_cooldown_remaining(user_id: String, skill_id: String) -> float:
	if not skill_cooldowns.has(user_id) or not skill_cooldowns[user_id].has(skill_id):
		return 0.0
	var remaining = skill_cooldowns[user_id][skill_id] - Time.get_time_dict_from_system()["unix_time"]
	return max(0.0, remaining)

func set_skill_cooldown(user_id: String, skill_id: String, duration: float) -> void:
	if not skill_cooldowns.has(user_id):
		skill_cooldowns[user_id] = {}
	skill_cooldowns[user_id][skill_id] = Time.get_time_dict_from_system()["unix_time"] + duration
	skill_cooldown_changed.emit(skill_id, duration)

func _process_skill_cooldowns(delta: float) -> void:
	# Limpar cooldowns expirados
	var now = Time.get_time_dict_from_system()["unix_time"]
	for user_id in skill_cooldowns:
		var to_remove = []
		for skill_id in skill_cooldowns[user_id]:
			if skill_cooldowns[user_id][skill_id] <= now:
				to_remove.append(skill_id)
		for sid in to_remove:
			skill_cooldowns[user_id].erase(sid)

func _get_skill_data(skill_id: String) -> Dictionary:
	# Database de skills - virá de Resource depois
	return {
		"cooldown": 1.0,
		"mana_cost": 10,
		"stamina_cost": 0,
		"range": 5.0,
		"base_damage": 20,
		"damage_type": DamageType.PHYSICAL,
		"effects": []
	}

func _execute_skill_effect(user_id: String, skill_id: String, targets: Array[String]) -> void:
	# Placeholder - efeitos reais virão na Fase 4
	for target in targets:
		var damage_result = calculate_damage({}, {}, _get_skill_data(skill_id))
		apply_damage(target, damage_result.final_damage, user_id, damage_result.damage_type, damage_result.is_critical)

# ==================== STATUS EFFECTS ====================

func apply_status_effect(target_id: String, effect_id: String, duration: float, source_id: String, data: Dictionary = {}) -> void:
	if not status_effects.has(target_id):
		status_effects[target_id] = {}
	
	var effect = EffectData.new()
	effect.effect_id = effect_id
	effect.start_time = Time.get_time_dict_from_system()["unix_time"]
	effect.duration = duration
	effect.source_id = source_id
	effect.data = data
	
	# Stacking logic
	if status_effects[target_id].has(effect_id):
		var existing = status_effects[target_id][effect_id]
		effect.stacks = existing.stacks + 1
		effect.duration = max(existing.duration, duration) # Refresh ou extend
	
	status_effects[target_id][effect_id] = effect
	status_effect_applied.emit(target_id, effect_id, duration)
	EventBus.instance.emit_show_notification("%s aplicado" % [effect_id], "info")

func remove_status_effect(target_id: String, effect_id: String) -> void:
	if status_effects.has(target_id) and status_effects[target_id].has(effect_id):
		status_effects[target_id].erase(effect_id)
		status_effect_removed.emit(target_id, effect_id)

func has_status_effect(target_id: String, effect_id: String) -> bool:
	return status_effects.has(target_id) and status_effects[target_id].has(effect_id)

func get_status_effect_stacks(target_id: String, effect_id: String) -> int:
	if status_effects.has(target_id) and status_effects[target_id].has(effect_id):
		return status_effects[target_id][effect_id].stacks
	return 0

func _process_status_effects(delta: float) -> void:
	var now = Time.get_time_dict_from_system()["unix_time"]
	for target_id in status_effects:
		var to_remove = []
		for effect_id in status_effects[target_id]:
			var effect = status_effects[target_id][effect_id]
			if now - effect.start_time >= effect.duration:
				to_remove.append(effect_id)
			# Tick effects (DoT, HoT)
			elif effect.tick_interval > 0 and now - effect.last_tick_time >= effect.tick_interval:
				_tick_status_effect(target_id, effect)
				effect.last_tick_time = now
		for eid in to_remove:
			remove_status_effect(target_id, eid)

func _tick_status_effect(target_id: String, effect: EffectData) -> void:
	# Placeholder - damage over time, heal over time, etc.
	pass

# ==================== DEFESA ====================

func try_block(attacker_id: String, defender_id: String) -> bool:
	"""Tenta bloquear um ataque"""
	var block_chance = 0.3 # Base, virá de stats
	if randf() < block_chance:
		block_parried.emit(attacker_id, defender_id)
		EventBus.instance.emit_show_notification("Bloqueado!", "success")
		return true
	return false

func try_parry(attacker_id: String, defender_id: String) -> bool:
	"""Tenta parry (bloqueio perfeito com contra-ataque)"""
	var parry_chance = 0.1
	if randf() < parry_chance:
		block_parried.emit(attacker_id, defender_id)
		EventBus.instance.emit_show_notification("Parry!", "success")
		# Trigger counter-attack
		return true
	return false

func try_dodge(entity_id: String) -> bool:
	"""Tenta esquivar"""
	var dodge_chance = 0.15 # Base, virá de stats (dexterity)
	if randf() < dodge_chance:
		dodge_successful.emit(entity_id)
		EventBus.instance.emit_show_notification("Esquivou!", "success")
		return true
	return false

# ==================== COMBAT TIMEOUTS ====================

func _process_combat_timeouts(delta: float) -> void:
	# Sair de combate após X segundos sem ação
	var now = Time.get_time_dict_from_system()["unix_time"]
	var timeout = 10.0 # segundos
	
	for combat_id in active_combats:
		var combat = active_combats[combat_id]
		if now - combat.last_action_time > timeout:
			end_combat(combat.attacker_id, false)
			end_combat(combat.defender_id, false)

func register_combat_action(entity_id: String) -> void:
	# Atualiza last_action_time para todos combates desta entidade
	var now = Time.get_time_dict_from_system()["unix_time"]
	for combat_id in active_combats:
		var combat = active_combats[combat_id]
		if combat.attacker_id == entity_id or combat.defender_id == entity_id:
			combat.last_action_time = now

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	return {
		"active_combats": {},
		"skill_cooldowns": skill_cooldowns,
		"status_effects": {},
		"entity_combat_state": entity_combat_state
	}

func load_save_data(data: Dictionary) -> void:
	skill_cooldowns = data.get("skill_cooldowns", {})
	entity_combat_state = data.get("entity_combat_state", {})
	# Combats ativos e status effects não persistem entre sessões normalmente