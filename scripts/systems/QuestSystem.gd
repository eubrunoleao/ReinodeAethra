extends Node

## Sistema de missões - gerencia missões ativas, concluídas, objetivos

signal quest_started(quest_id: String)
signal quest_updated(quest_id: String, objective_id: String, progress: int)
signal quest_completed(quest_id: String)
signal quest_failed(quest_id: String)
signal objective_completed(quest_id: String, objective_id: String)

const QUEST_DATABASE_PATH = "res://data/quests/quest_database.tres"

var active_quests: Dictionary = {} # quest_id -> {progress, objectives, state}
var completed_quests: Array[String] = []
var failed_quests: Array[String] = []
var quest_database: Dictionary = {}

enum QuestState {
	NOT_STARTED,
	ACTIVE,
	COMPLETED,
	FAILED,
	TURNED_IN
}

enum ObjectiveType {
	KILL,           # Matar inimigos
	COLLECT,        # Coletar itens
	TALK,           # Falar com NPC
	REACH,          # Chegar em localização
	INTERACT,       # Interagir com objeto
	CRAFT,          # Criar item
	DELIVER,        # Entregar item
	DISCOVER,       # Descobrir área
	CUSTOM          # Personalizado (script)
}

static var instance: QuestSystem = null

func _ready() -> void:
	if instance == null:
		instance = this
		_load_quest_database()
	else:
		queue_free()

func _load_quest_database() -> void:
	# Carrega base de dados de missões
	# Por enquanto, usa dados hardcoded - depois carrega de Resource
	quest_database = {
		"q001_welcome": {
			"id": "q001_welcome",
			"title": "Bem-vindo a Aethra",
			"description": "Converse com o Guarda da Vila para começar sua jornada.",
			"type": "main",
			"level_requirement": 1,
			"objectives": [
				{
					"id": "obj_talk_guard",
					"type": ObjectiveType.TALK,
					"target": "npc_village_guard",
					"description": "Fale com o Guarda da Vila",
					"required_count": 1,
				}
			],
			"rewards": {
				"experience": 100,
				"gold": 50,
				"items": [],
			},
			"next_quest": "q002_first_steps",
		},
		"q002_first_steps": {
			"id": "q002_first_steps",
			"title": "Primeiros Passos",
			"description": "Elimine 5 Lobos da Floresta perto da vila.",
			"type": "main",
			"level_requirement": 1,
			"objectives": [
				{
					"id": "obj_kill_wolves",
					"type": ObjectiveType.KILL,
					"target": "wolf_forest",
					"description": "Derrote Lobos da Floresta (0/5)",
					"required_count": 5,
				}
			],
			"rewards": {
				"experience": 250,
				"gold": 100,
				"items": [{"id": "iron_sword", "quantity": 1}],
			},
			"next_quest": "q003_herbs_for_healer",
		},
		"q003_herbs_for_healer": {
			"id": "q003_herbs_for_healer",
			"title": "Ervas para a Curandeira",
			"description": "Colete 3 Ervas Curativas na Floresta e entregue à Curandeira.",
			"type": "side",
			"level_requirement": 2,
			"objectives": [
				{
					"id": "obj_collect_herbs",
					"type": ObjectiveType.COLLECT,
					"target": "healing_herb",
					"description": "Colete Ervas Curativas (0/3)",
					"required_count": 3,
				},
				{
					"id": "obj_deliver_herbs",
					"type": ObjectiveType.DELIVER,
					"target": "npc_healer",
					"description": "Entregue as ervas à Curandeira",
					"required_count": 1,
				}
			],
			"rewards": {
				"experience": 150,
				"gold": 75,
				"items": [{"id": "health_potion", "quantity": 3}],
			},
		},
	}

func start_quest(quest_id: String) -> bool:
	if not quest_database.has(quest_id):
		push_error("Missão não encontrada: " + quest_id)
		return false
	
	if active_quests.has(quest_id):
		return false
	
	if completed_quests.has(quest_id) or failed_quests.has(quest_id):
		return false
	
	var quest_data = quest_database[quest_id]
	
	# Verifica requisito de nível
	if PlayerData.instance and PlayerData.instance.level < quest_data.get("level_requirement", 1):
		EventBus.instance.emit_show_notification("Nível insuficiente para esta missão!", "error")
		return false
	
	# Inicializa progresso
	var objectives_progress = {}
	for obj in quest_data.objectives:
		objectives_progress[obj.id] = {
			"current": 0,
			"required": obj.required_count,
			"completed": false,
		}
	
	active_quests[quest_id] = {
		"state": QuestState.ACTIVE,
		"progress": objectives_progress,
		"started_time": Time.get_unix_time_from_system(),
	}
	
	quest_started.emit(quest_id)
	EventBus.instance.emit_quest_started(quest_id)
	EventBus.instance.emit_show_notification("Missão iniciada: %s" % [quest_data.title], "info")
	
	return true

func update_objective(quest_id: String, objective_id: String, progress_amount: int = 1) -> void:
	if not active_quests.has(quest_id):
		return
	
	var quest = active_quests[quest_id]
	if not quest.progress.has(objective_id):
		return
	
	var obj_progress = quest.progress[objective_id]
	if obj_progress.completed:
		return
	
	obj_progress.current = min(obj_progress.required, obj_progress.current + progress_amount)
	
	# Atualiza descrição se for matar/coletar
	var quest_data = quest_database[quest_id]
	for obj in quest_data.objectives:
		if obj.id == objective_id:
			if obj.type in [ObjectiveType.KILL, ObjectiveType.COLLECT]:
				obj.description = obj.description.replaceregex(r"\(\d+/\d+\)", "(%d/%d)" % [obj_progress.current, obj_progress.required])
			break
	
	if obj_progress.current >= obj_progress.required:
		obj_progress.completed = true
		objective_completed.emit(quest_id, objective_id)
		EventBus.instance.emit_show_notification("Objetivo concluído!", "success")
		_check_quest_completion(quest_id)
	
	quest_updated.emit(quest_id, objective_id, obj_progress.current)
	EventBus.instance.emit_quest_updated(quest_id, objective_id, obj_progress.current)

func _check_quest_completion(quest_id: String) -> void:
	var quest = active_quests[quest_id]
	var all_completed = true
	
	for obj_id in quest.progress:
		if not quest.progress[obj_id].completed:
			all_completed = false
			break
	
	if all_completed:
		complete_quest(quest_id)

func complete_quest(quest_id: String) -> void:
	if not active_quests.has(quest_id):
		return
	
	var quest = active_quests[quest_id]
	quest.state = QuestState.COMPLETED
	
	var quest_data = quest_database[quest_id]
	
	# Dá recompensas
	_give_rewards(quest_data.rewards)
	
	active_quests.erase(quest_id)
	completed_quests.append(quest_id)
	
	quest_completed.emit(quest_id)
	EventBus.instance.emit_quest_completed(quest_id)
	EventBus.instance.emit_show_notification("Missão concluída: %s" % [quest_data.title], "success")
	
	# Inicia próxima missão em cadeia se houver
	if quest_data.has("next_quest"):
		start_quest(quest_data.next_quest)

func fail_quest(quest_id: String) -> void:
	if not active_quests.has(quest_id):
		return
	
	var quest_data = quest_database[quest_id]
	active_quests.erase(quest_id)
	failed_quests.append(quest_id)
	
	quest_failed.emit(quest_id)
	EventBus.instance.emit_quest_failed(quest_id)
	EventBus.instance.emit_show_notification("Missão falhada: %s" % [quest_data.title], "error")

func _give_rewards(rewards: Dictionary) -> void:
	if rewards.has("experience") and PlayerData.instance:
		PlayerData.instance.gain_experience(rewards.experience)
	
	if rewards.has("gold") and PlayerData.instance:
		PlayerData.instance.add_gold(rewards.gold)
	
	if rewards.has("items") and InventorySystem.instance:
		for item_reward in rewards.items:
			InventorySystem.instance.add_item(item_reward.id, item_reward.quantity)
	
	if rewards.has("skill_points") and PlayerData.instance:
		PlayerData.instance.skill_points += rewards.skill_points

func get_quest_state(quest_id: String) -> QuestState:
	if active_quests.has(quest_id):
		return active_quests[quest_id].state
	if completed_quests.has(quest_id):
		return QuestState.COMPLETED
	if failed_quests.has(quest_id):
		return QuestState.FAILED
	return QuestState.NOT_STARTED

func get_active_quests() -> Array[Dictionary]:
	var result = []
	for quest_id in active_quests:
		var quest_data = quest_database[quest_id]
		var progress = active_quests[quest_id].progress
		result.append({
			"id": quest_id,
			"title": quest_data.title,
			"description": quest_data.description,
			"type": quest_data.type,
			"objectives": progress,
		})
	return result

func get_quest_progress(quest_id: String) -> Dictionary:
	if active_quests.has(quest_id):
		return active_quests[quest_id].progress
	return {}

func is_quest_active(quest_id: String) -> bool:
	return active_quests.has(quest_id)

func is_quest_completed(quest_id: String) -> bool:
	return completed_quests.has(quest_id)

func get_save_data() -> Dictionary:
	var active_data = {}
	for quest_id in active_quests:
		active_data[quest_id] = {
			"state": int(active_quests[quest_id].state),
			"progress": active_quests[quest_id].progress,
			"started_time": active_quests[quest_id].started_time,
		}
	
	return {
		"active_quests": active_data,
		"completed_quests": completed_quests,
		"failed_quests": failed_quests,
	}

func load_save_data(save_data: Dictionary) -> void:
	active_quests.clear()
	completed_quests.clear()
	failed_quests.clear()
	
	for quest_id in save_data.get("active_quests", {}):
		var data = save_data["active_quests"][quest_id]
		active_quests[quest_id] = {
			"state": QuestState(data.state),
			"progress": data.progress,
			"started_time": data.started_time,
		}
	
	completed_quests = save_data.get("completed_quests", [])
	failed_quests = save_data.get("failed_quests", [])