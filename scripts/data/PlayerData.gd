extends Node

## Dados do jogador - stats, atributos, progressão

signal health_changed(current: int, max: int)
signal mana_changed(current: int, max: int)
signal stamina_changed(current: float, max: float)
signal experience_changed(current: int, required: int)
signal level_up(new_level: int)
signal stat_changed(stat_name: String, old_value: Variant, new_value: Variant)
signal gold_changed(amount: int)

enum StatType {
	STRENGTH,      # Força - dano físico, carga
	DEXTERITY,     # Destreza - precisão, esquiva, critico
	INTELLIGENCE,  # Inteligência - dano mágico, mana
	VITALITY,      # Vitalidade - vida, regeneração
	SPIRIT,        # Espírito - mana, regeneração de mana
	LUCK           # Sorte - drop rate, critico, esquiva
}

# Atributos base
@export var base_stats: Dictionary = {
	"strength": 10,
	"dexterity": 10,
	"intelligence": 10,
	"vitality": 10,
	"spirit": 10,
	"luck": 10
}

# Atributos calculados (base + equipamentos + buffs)
var calculated_stats: Dictionary = {}

# Recursos
@export var max_health: int = 100
var current_health: int = 100
@export var max_mana: int = 50
var current_mana: int = 50
@export var max_stamina: float = 100.0
var current_stamina: float = 100.0

# Progressão
var level: int = 1
var experience: int = 0
var experience_to_next_level: int = 100
var attribute_points: int = 0
var skill_points: int = 0

# Identidade
var player_name: String = "Aventureiro"
var character_class: String = "Warrior"
var current_scene: String = "res://scenes/main_menu.tscn"
var position: Vector3 = Vector3.ZERO

# Ouro
var gold: int = 0

# Skills/Habilidades desbloqueadas
var unlocked_skills: Array[String] = []
var active_skills: Array[String] = [] # Skills equipadas (slots)

# Efeitos ativos (buffs/debuffs)
var active_effects: Array[Dictionary] = []

static var instance: PlayerData = null

func _ready() -> void:
	if instance == null:
		instance = this
		_calculate_derived_stats()
		_recalculate_resources()
	else:
		queue_free()

func _calculate_derived_stats() -> void:
	calculated_stats = base_stats.duplicate()
	
	# Aplica bônus de equipamentos
	if InventorySystem.instance:
		var equipment_bonuses = InventorySystem.instance.get_equipment_stat_bonuses()
		for stat in equipment_bonuses:
			if calculated_stats.has(stat):
				calculated_stats[stat] += equipment_bonuses[stat]
	
	# Aplica bônus de buffs ativos
	for effect in active_effects:
		if effect.has("stat_bonuses"):
			for stat in effect.stat_bonuses:
				if calculated_stats.has(stat):
					calculated_stats[stat] += effect.stat_bonuses[stat]

func _recalculate_resources() -> void:
	# Vida = 50 + Vitalidade * 10
	max_health = 50 + calculated_stats["vitality"] * 10
	current_health = min(current_health, max_health)
	
	# Mana = 20 + Inteligência * 5 + Espírito * 3
	max_mana = 20 + calculated_stats["intelligence"] * 5 + calculated_stats["spirit"] * 3
	current_mana = min(current_mana, max_mana)
	
	# Stamina = 50 + Força * 2 + Vitalidade * 3
	max_stamina = 50.0 + calculated_stats["strength"] * 2.0 + calculated_stats["vitality"] * 3.0
	current_stamina = min(current_stamina, max_stamina)
	
	# Experiência para próximo nível = 100 * nível^1.5
	experience_to_next_level = int(100 * pow(level, 1.5))

func add_stat(stat_name: String, amount: int) -> void:
	if base_stats.has(stat_name):
		var old_value = base_stats[stat_name]
		base_stats[stat_name] += amount
		_calculate_derived_stats()
		_recalculate_resources()
		stat_changed.emit(stat_name, old_value, base_stats[stat_name])
		EventBus.instance.emit_show_notification("%s aumentou para %d" % [stat_name.capitalize(), base_stats[stat_name]])

func add_attribute_point(stat_name: String) -> void:
	if attribute_points > 0 and base_stats.has(stat_name):
		attribute_points -= 1
		add_stat(stat_name, 1)

func gain_experience(amount: int) -> void:
	experience += amount
	EventBus.instance.emit_player_experience_gained(amount)
	
	while experience >= experience_to_next_level:
		experience -= experience_to_next_level
		level_up()

func level_up() -> void:
	level += 1
	attribute_points += 3
	skill_points += 1
	_recalculate_resources()
	
	# Cura total ao subir de nível
	current_health = max_health
	current_mana = max_mana
	current_stamina = max_stamina
	
	level_up.emit(level)
	EventBus.instance.emit_player_level_up(level)
	EventBus.instance.emit_show_notification("Subiu para o nível %d!" % [level], "success")

func take_damage(amount: int) -> bool:
	var old_health = current_health
	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	EventBus.instance.emit_player_health_changed(current_health, max_health)
	EventBus.instance.emit_damage_taken(amount, "unknown")
	
	if current_health <= 0:
		die()
		return true
	return false

func heal(amount: int) -> void:
	var old_health = current_health
	current_health = min(max_health, current_health + amount)
	if current_health != old_health:
		health_changed.emit(current_health, max_health)
		EventBus.instance.emit_player_health_changed(current_health, max_health)

func use_mana(amount: int) -> bool:
	if current_mana >= amount:
		current_mana -= amount
		mana_changed.emit(current_mana, max_mana)
		EventBus.instance.emit_player_mana_changed(current_mana, max_mana)
		return true
	return false

func restore_mana(amount: int) -> void:
	var old_mana = current_mana
	current_mana = min(max_mana, current_mana + amount)
	if current_mana != old_mana:
		mana_changed.emit(current_mana, max_mana)
		EventBus.instance.emit_player_mana_changed(current_mana, max_mana)

func use_stamina(amount: float) -> bool:
	if current_stamina >= amount:
		current_stamina -= amount
		stamina_changed.emit(current_stamina, max_stamina)
		return true
	return false

func restore_stamina(amount: float) -> void:
	current_stamina = min(max_stamina, current_stamina + amount)
	stamina_changed.emit(current_stamina, max_stamina)

func add_gold(amount: int) -> void:
	gold += amount
	gold_changed.emit(gold)

func spend_gold(amount: int) -> bool:
	if gold >= amount:
		gold -= amount
		gold_changed.emit(gold)
		return true
	return false

func unlock_skill(skill_id: String) -> void:
	if skill_id not in unlocked_skills:
		unlocked_skills.append(skill_id)
		EventBus.instance.emit_show_notification("Habilidade desbloqueada: %s" % [skill_id], "success")

func equip_skill(skill_id: String, slot_index: int) -> bool:
	if skill_id in unlocked_skills:
		while active_skills.size() <= slot_index:
			active_skills.append("")
		active_skills[slot_index] = skill_id
		return true
	return false

func unequip_skill(slot_index: int) -> void:
	if slot_index < active_skills.size():
		active_skills[slot_index] = ""

func add_effect(effect_data: Dictionary) -> void:
	# effect_data: {id, name, duration, stat_bonuses: {}, tick_effect: callable}
	active_effects.append(effect_data)
	_calculate_derived_stats()
	_recalculate_resources()

func remove_effect(effect_id: String) -> void:
	for i in range(active_effects.size()):
		if active_effects[i].get("id") == effect_id:
			active_effects.remove_at(i)
			_calculate_derived_stats()
			_recalculate_resources()
			return

func get_save_data() -> Dictionary:
	return {
		"base_stats": base_stats,
		"current_health": current_health,
		"current_mana": current_mana,
		"current_stamina": current_stamina,
		"level": level,
		"experience": experience,
		"attribute_points": attribute_points,
		"skill_points": skill_points,
		"player_name": player_name,
		"character_class": character_class,
		"current_scene": current_scene,
		"position": position,
		"gold": gold,
		"unlocked_skills": unlocked_skills,
		"active_skills": active_skills,
		"active_effects": active_effects,
	}

func load_save_data(save_data: Dictionary) -> void:
	base_stats = save_data.get("base_stats", base_stats)
	current_health = save_data.get("current_health", current_health)
	current_mana = save_data.get("current_mana", current_mana)
	current_stamina = save_data.get("current_stamina", current_stamina)
	level = save_data.get("level", level)
	experience = save_data.get("experience", experience)
	attribute_points = save_data.get("attribute_points", attribute_points)
	skill_points = save_data.get("skill_points", skill_points)
	player_name = save_data.get("player_name", player_name)
	character_class = save_data.get("character_class", character_class)
	current_scene = save_data.get("current_scene", current_scene)
	position = save_data.get("position", position)
	gold = save_data.get("gold", gold)
	unlocked_skills = save_data.get("unlocked_skills", unlocked_skills)
	active_skills = save_data.get("active_skills", active_skills)
	active_effects = save_data.get("active_effects", active_effects)
	
	_calculate_derived_stats()
	_recalculate_resources()
	
	# Emite sinais para atualizar UI
	health_changed.emit(current_health, max_health)
	mana_changed.emit(current_mana, max_mana)
	stamina_changed.emit(current_stamina, max_stamina)
	gold_changed.emit(gold)