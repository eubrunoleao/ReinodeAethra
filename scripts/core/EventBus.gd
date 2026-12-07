extends Node

## Barramento de eventos global - permite comunicação desacoplada entre sistemas

# Sinais do jogador
signal player_health_changed(current_health: int, max_health: int)
signal player_mana_changed(current_mana: int, max_mana: int)
signal player_experience_gained(amount: int)
signal player_level_up(new_level: int)
signal player_died

# Sinais de inventário
signal item_added(item_id: String, quantity: int)
signal item_removed(item_id: String, quantity: int)
signal item_used(item_id: String)
signal equipment_changed(slot: String, item_id: String)

# Sinais de combate
signal combat_started(enemy_id: String)
signal combat_ended(victory: bool)
signal damage_dealt(target_id: String, amount: int, is_critical: bool)
signal damage_taken(amount: int, source: String)
signal enemy_defeated(enemy_id: String, experience: int, loot: Array)

# Sinais de missões
signal quest_started(quest_id: String)
signal quest_updated(quest_id: String, objective: String, progress: int)
signal quest_completed(quest_id: String)
signal quest_failed(quest_id: String)

# Sinais de diálogo
signal dialogue_started(dialogue_id: String, npc_name: String)
signal dialogue_ended
signal dialogue_choice_selected(choice_index: int)

# Sinais de UI
signal show_notification(message: String, type: String = "info", duration: float = 3.0)
signal show_damage_number(position: Vector2, amount: int, is_critical: bool = false)
signal update_hud

# Sinais de áudio
signal play_sfx(sound_name: String, position: Vector3 = Vector3.ZERO)
signal play_music(music_name: String, fade_time: float = 1.0)
signal stop_music(fade_time: float = 1.0)

# Sinais de save/load
signal game_saved(slot: int)
signal game_loaded(slot: int)
signal save_failed(error: String)

# Sinais de sistema
signal settings_changed(category: String, key: String, value: Variant)
signal language_changed(language_code: String)

static var instance: EventBus = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()

## Métodos de conveniência para emissão de sinais comuns

func emit_player_health_changed(current: int, max: int) -> void:
	player_health_changed.emit(current, max)

func emit_show_notification(message: String, type: String = "info", duration: float = 3.0) -> void:
	show_notification.emit(message, type, duration)

func emit_play_sfx(sound_name: String, position: Vector3 = Vector3.ZERO) -> void:
	play_sfx.emit(sound_name, position)

func emit_play_music(music_name: String, fade_time: float = 1.0) -> void:
	play_music.emit(music_name, fade_time)