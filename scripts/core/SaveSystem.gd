extends Node

## Sistema de save/load - gerencia salvamento de progresso do jogo

const SAVE_VERSION = 1
const MAX_SAVE_SLOTS = 10

signal save_completed(slot: int)
signal load_completed(slot: int)
signal save_failed(slot: int, error: String)
signal load_failed(slot: int, error: String)
signal save_deleted(slot: int)

static var instance: SaveSystem = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()

## Estrutura de dados do save
func _create_save_data() -> Dictionary:
	var save_data = {
		"version": SAVE_VERSION,
		"timestamp": Time.get_unix_time_from_system(),
		"playtime": Time.get_ticks_msec() / 1000.0, # Tempo de jogo em segundos
		"player": PlayerData.instance.get_save_data() if PlayerData.instance else {},
		"inventory": InventorySystem.instance.get_save_data() if InventorySystem.instance else {},
		"quests": QuestSystem.instance.get_save_data() if QuestSystem.instance else {},
		"world": _get_world_state(),
		"settings": _get_settings_data(),
	}
	return save_data

func _get_world_state() -> Dictionary:
	# Estado do mundo: posições de objetos, portas abertas, inimigos derrotados, etc.
	var world_state = {}
	
	# Exemplo: estado de áreas visitadas
	# world_state["visited_areas"] = []
	# world_state["unlocked_doors"] = []
	# world_state["defeated_bosses"] = []
	
	return world_state

func _get_settings_data() -> Dictionary:
	var config = ConfigFile.new()
	config.load("user://settings.cfg")
	return {
		"audio": {
			"master_volume": config.get_value("audio", "master_volume", 1.0),
			"music_volume": config.get_value("audio", "music_volume", 0.7),
			"sfx_volume": config.get_value("audio", "sfx_volume", 1.0),
			"voice_volume": config.get_value("audio", "voice_volume", 1.0),
		},
		"graphics": {
			"fullscreen": config.get_value("graphics", "fullscreen", false),
			"vsync": config.get_value("graphics", "vsync", true),
			"resolution": config.get_value("graphics", "resolution", "1280x720"),
		},
		"gameplay": {
			"difficulty": config.get_value("gameplay", "difficulty", "normal"),
			"language": config.get_value("gameplay", "language", "pt_BR"),
		}
	}

func save_game(slot: int) -> void:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		save_failed.emit(slot, "Slot inválido")
		return
	
	var save_data = _create_save_data()
	var file = FileAccess.open("user://save_slot_%d.save" % [slot], FileAccess.WRITE)
	
	if not file:
		save_failed.emit(slot, "Não foi possível criar arquivo de save")
		return
	
	var json_string = JSON.stringify(save_data, "\t")
	file.store_string(json_string)
	file.close()
	
	# Salva thumbnail (opcional)
	_save_thumbnail(slot)
	
	save_completed.emit(slot)
	EventBus.instance.emit_game_saved(slot)

func load_game(slot: int) -> void:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		load_failed.emit(slot, "Slot inválido")
		return
	
	var file_path = "user://save_slot_%d.save" % [slot]
	if not FileAccess.file_exists(file_path):
		load_failed.emit(slot, "Arquivo de save não encontrado")
		return
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		load_failed.emit(slot, "Não foi possível ler arquivo de save")
		return
	
	var json_string = file.get_as_text()
	file.close()
	
	var parse_result = JSON.parse_string(json_string)
	if parse_result[0] != OK:
		load_failed.emit(slot, "Arquivo de save corrompido: " + parse_result[1])
		return
	
	var save_data = parse_result[1]
	
	# Verifica versão
	if save_data.get("version", 0) != SAVE_VERSION:
		push_warning("Versão do save diferente (%s). Tentando migrar..." % [save_data.get("version")])
		save_data = _migrate_save(save_data)
	
	_apply_save_data(save_data)
	
	load_completed.emit(slot)
	EventBus.instance.emit_game_loaded(slot)

func _apply_save_data(save_data: Dictionary) -> void:
	# Restaura dados do jogador
	if PlayerData.instance and save_data.has("player"):
		PlayerData.instance.load_save_data(save_data["player"])
	
	# Restaura inventário
	if InventorySystem.instance and save_data.has("inventory"):
		InventorySystem.instance.load_save_data(save_data["inventory"])
	
	# Restaura missões
	if QuestSystem.instance and save_data.has("quests"):
		QuestSystem.instance.load_save_data(save_data["quests"])
	
	# Restaura configurações
	if save_data.has("settings"):
		_apply_settings(save_data["settings"])
	
	# Restaura estado do mundo
	if save_data.has("world"):
		_apply_world_state(save_data["world"])

func _apply_settings(settings: Dictionary) -> void:
	var config = ConfigFile.new()
	
	if settings.has("audio"):
		for key in settings["audio"]:
			config.set_value("audio", key, settings["audio"][key])
	
	if settings.has("graphics"):
		for key in settings["graphics"]:
			config.set_value("graphics", key, settings["graphics"][key])
	
	if settings.has("gameplay"):
		for key in settings["gameplay"]:
			config.set_value("gameplay", key, settings["gameplay"][key])
	
	config.save("user://settings.cfg")
	
	# Aplica volumes imediatamente
	if AudioManager.instance:
		AudioManager.instance.master_volume = config.get_value("audio", "master_volume", 1.0)
		AudioManager.instance.music_volume = config.get_value("audio", "music_volume", 0.7)
		AudioManager.instance.sfx_volume = config.get_value("audio", "sfx_volume", 1.0)
		AudioManager.instance.voice_volume = config.get_value("audio", "voice_volume", 1.0)

func _apply_world_state(world_state: Dictionary) -> void:
	# Aplica estado do mundo (portas, áreas, etc.)
	pass

func _migrate_save(save_data: Dictionary) -> Dictionary:
	# Migração de versões antigas
	return save_data

func _save_thumbnail(slot: int) -> void:
	# Captura screenshot para thumbnail do save
	# Implementar se necessário
	pass

func get_save_info(slot: int) -> Dictionary:
	var file_path = "user://save_slot_%d.save" % [slot]
	if not FileAccess.file_exists(file_path):
		return {"exists": false}
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return {"exists": false, "error": "Não foi possível ler"}
	
	var json_string = file.get_as_text()
	file.close()
	
	var parse_result = JSON.parse_string(json_string)
	if parse_result[0] != OK:
		return {"exists": false, "error": "Corrompido"}
	
	var save_data = parse_result[1]
	return {
		"exists": true,
		"timestamp": save_data.get("timestamp", 0),
		"playtime": save_data.get("playtime", 0),
		"player_name": save_data.get("player", {}).get("name", "Desconhecido"),
		"player_level": save_data.get("player", {}).get("level", 1),
		"location": save_data.get("player", {}).get("current_scene", "Desconhecido"),
	}

func delete_save(slot: int) -> void:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		return
	
	var file_path = "user://save_slot_%d.save" % [slot]
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
		save_deleted.emit(slot)
	
	# Remove thumbnail
	var thumb_path = "user://save_slot_%d_thumb.png" % [slot]
	if FileAccess.file_exists(thumb_path):
		DirAccess.remove_absolute(thumb_path)

func get_all_saves_info() -> Array[Dictionary]:
	var saves = []
	for i in range(1, MAX_SAVE_SLOTS + 1):
		saves.append(get_save_info(i))
	return saves

func has_save(slot: int) -> bool:
	return FileAccess.file_exists("user://save_slot_%d.save" % [slot])

func auto_save() -> void:
	# Salva no slot 0 (auto-save)
	var save_data = _create_save_data()
	var file = FileAccess.open("user://autosave.save", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(save_data))
		file.close()

func load_auto_save() -> bool:
	var file_path = "user://autosave.save"
	if not FileAccess.file_exists(file_path):
		return false
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return false
	
	var json_string = file.get_as_text()
	file.close()
	
	var parse_result = JSON.parse_string(json_string)
	if parse_result[0] != OK:
		return false
	
	_apply_save_data(parse_result[1])
	return true