extends Node

## Sistema de Diálogo - Interface base para conversas com NPCs
## Implementação completa virá na Fase 4

signal dialogue_started(dialogue_id: String, npc_name: String, npc_id: String)
signal dialogue_line(text: String, speaker: String, speaker_name: String, portrait: Texture2D, choices: Array[Dictionary])
signal dialogue_choice_selected(choice_index: int, choice_data: Dictionary)
signal dialogue_ended(dialogue_id: String)
signal dialogue_event(event_name: String, data: Dictionary)

var current_dialogue: Dictionary = {}
var current_line_index: int = 0
var dialogue_history: Array[Dictionary] = []
var is_active: bool = false

static var instance: DialogueSystem = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()

func start_dialogue(dialogue_id: String, npc_id: String, npc_name: String = "") -> void:
	if is_active:
		end_dialogue()
	
	# Carregar dados do diálogo (virá de Resource/Database depois)
	current_dialogue = _load_dialogue_data(dialogue_id)
	if current_dialogue.is_empty():
		push_error("Diálogo não encontrado: " + dialogue_id)
		return
	
	current_line_index = 0
	is_active = true
	dialogue_history.clear()
	
	dialogue_started.emit(dialogue_id, npc_name, npc_id)
	_show_current_line()

func _load_dialogue_data(dialogue_id: String) -> Dictionary:
	# Placeholder - implementação completa virá com database de diálogos
	return {
		"id": dialogue_id,
		"lines": [
			{
				"speaker": "npc",
				"text": "Olá, viajante! Bem-vindo a Aethra.",
				"portrait": "",
				"choices": [
					{"text": "Quem é você?", "next": 1, "event": {}},
					{"text": "Onde estou?", "next": 2, "event": {}},
					{"text": "Tenho pressa.", "next": -1, "event": {"end_dialogue": true}}
				]
			},
			{
				"speaker": "npc",
				"text": "Sou um guardião destes territórios. E você?",
				"portrait": "",
				"choices": [
					{"text": "Sou um aventureiro.", "next": 3, "event": {}},
					{"text": "Estou perdido.", "next": 4, "event": {}}
				]
			},
			{
				"speaker": "npc",
				"text": "Você está nas planícies de Asmeridios, terra dos humanos.",
				"portrait": "",
				"choices": [
					{"text": "Interessante.", "next": 3, "event": {}},
					{"text": "Como chego na cidade?", "next": 5, "event": {}}
				]
			},
			{
				"speaker": "npc",
				"text": "Valoria fica ao norte. Siga a estrada principal.",
				"portrait": "",
				"choices": [
					{"text": "Obrigado!", "next": -1, "event": {"end_dialogue": true}},
					{"text": "Há perigos no caminho?", "next": 6, "event": {}}
				]
			},
			{
				"speaker": "npc",
				"text": "Cuidado com os lobos na floresta ao entardecer.",
				"portrait": "",
				"choices": [
					{"text": "Entendido.", "next": -1, "event": {"end_dialogue": true}}
				]
			},
			{
				"speaker": "npc",
				"text": "A estrada é segura durante o dia. Boa viagem!",
				"portrait": "",
				"choices": [
					{"text": "Até mais.", "next": -1, "event": {"end_dialogue": true}}
				]
			}
		]
	}

func _show_current_line() -> void:
	if current_line_index >= current_dialogue.lines.size():
		end_dialogue()
		return
	
	var line = current_dialogue.lines[current_line_index]
	var speaker_name = line.speaker == "player" ? "Você" : current_dialogue.get("npc_name", "NPC")
	var portrait = load(line.portrait) if line.portrait != "" else null
	
	dialogue_line.emit(
		line.text,
		line.speaker,
		speaker_name,
		portrait,
		line.choices
	)
	
	dialogue_history.append({
		"index": current_line_index,
		"speaker": line.speaker,
		"text": line.text
	})

func select_choice(choice_index: int) -> void:
	if not is_active or current_line_index >= current_dialogue.lines.size():
		return
	
	var line = current_dialogue.lines[current_line_index]
	if choice_index >= line.choices.size():
		return
	
	var choice = line.choices[choice_index]
	dialogue_choice_selected.emit(choice_index, choice)
	
	# Processar eventos da escolha
	if choice.has("event"):
		_process_dialogue_event(choice.event)
	
	# Navegar para próxima linha
	var next_index = choice.get("next", current_line_index + 1)
	if next_index == -1:
		end_dialogue()
	else:
		current_line_index = next_index
		_show_current_line()

func _process_dialogue_event(event: Dictionary) -> void:
	for key in event:
		dialogue_event.emit(key, event[key])
		
		match key:
			"end_dialogue":
				if event[key]:
					call_deferred("end_dialogue")
			"give_item":
				# Integração com InventorySystem
				pass
			"start_quest":
				# Integração com QuestSystem
				pass
			"give_gold":
				# Integração com PlayerData
				pass
			"set_flag":
				# Flags de progressão
				pass

func next_line() -> void:
	if not is_active:
		return
	
	current_line_index += 1
	_show_current_line()

func end_dialogue() -> void:
	if not is_active:
		return
	
	is_active = false
	current_dialogue = {}
	current_line_index = 0
	dialogue_ended.emit("")
	EventBus.instance.emit_dialogue_ended()

func skip_dialogue() -> void:
	end_dialogue()

func get_dialogue_history() -> Array[Dictionary]:
	return dialogue_history.duplicate()

func is_dialogue_active() -> bool:
	return is_active

func get_current_dialogue_id() -> String:
	return current_dialogue.get("id", "")

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	return {
		"current_dialogue": current_dialogue,
		"current_line_index": current_line_index,
		"dialogue_history": dialogue_history,
		"is_active": is_active
	}

func load_save_data(data: Dictionary) -> void:
	current_dialogue = data.get("current_dialogue", {})
	current_line_index = data.get("current_line_index", 0)
	dialogue_history = data.get("dialogue_history", [])
	is_active = data.get("is_active", false)
	
	if is_active and not current_dialogue.is_empty():
		_show_current_line()