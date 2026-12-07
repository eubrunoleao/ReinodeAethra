extends Node
class_name WorldManager

## Manager principal do mundo - coordena Terrain, ChunkStreamer, BiomeManager, Vegetation, etc.

signal world_ready
signal player_spawned(player: Node)
signal biome_changed(old_biome: int, new_biome: int)
signal time_changed(hour: int, minute: int)
signal weather_changed(weather_type: String)

var config: WorldConfig
var terrain_system: TerrainSystem
var chunk_streamer: ChunkStreamer
var biome_manager: BiomeManager
var vegetation_system: Node = null
var entity_system: Node = null
var weather_system: Node = null
var time_system: Node = null

var player: Node = null
var is_initialized: bool = false
var world_bounds: AABB = AABB(Vector3(-10000, -2000, -10000), Vector3(20000, 4000, 20000))

// Time of day
var current_hour: int = 12
var current_minute: int = 0
var time_speed: float = 1.0  // 1.0 = tempo real, 60.0 = 1 min real = 1 hora jogo
var day_length_minutes: float = 24.0  // Minutos reais para um dia completo

// Weather
var current_weather: String = "clear"
var weather_transition: float = 0.0

static var instance: WorldManager = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()
	
	config = WorldConfig.load("res://config/world_config.tres")
	
	// Obter referências dos sistemas (Autoloads ou filhos)
	terrain_system = TerrainSystem.get_instance()
	chunk_streamer = ChunkStreamer.get_instance()
	biome_manager = BiomeManager.get_instance()
	
	// Conectar sinais
	chunk_streamer.chunk_loaded.connect(_on_chunk_loaded)
	chunk_streamer.chunk_unloaded.connect(_on_chunk_unloaded)
	biome_manager.biome_configs_loaded.connect(_on_biome_configs_loaded)
	
	// Inicializar sistemas
	_initialize_systems()

func _initialize_systems() -> void:
	// Configurar ChunkStreamer
	if chunk_streamer:
		chunk_streamer.config = config
		chunk_streamer.terrain_system = terrain_system
		// vegetation_system e entity_system serão setados quando prontos
	
	// Configurar TerrainSystem
	if terrain_system:
		terrain_system.config = config
	
	// Configurar BiomeManager
	if biome_manager:
		biome_manager.config = config
	
	// Aguardar biome_manager carregar para prosseguir
	if biome_manager and not biome_manager.biome_configs_loaded.is_connected(_on_biome_configs_loaded):
		biome_manager.biome_configs_loaded.connect(_on_biome_configs_loaded)

func _on_biome_configs_loaded() -> void:
	print("WorldManager: Biome configs loaded, inicializando vegetação...")
	_initialize_vegetation()
	_initialize_entities()
	_initialize_weather_time()
	_is_initialized = true
	world_ready.emit()

func _initialize_vegetation() -> void:
	// VegetationSystem será um Autoload separado
	if VegetationSystem.has_instance():
		vegetation_system = VegetationSystem.get_instance()
		chunk_streamer.vegetation_system = vegetation_system
		vegetation_system.config = config
		vegetation_system.biome_manager = biome_manager
		vegetation_system.terrain_system = terrain_system
	else:
		print("WorldManager: VegetationSystem não encontrado (será criado depois)")

func _initialize_entities() -> void:
	// EntitySystem para spawns, NPCs, etc.
	if EntitySystem.has_instance():
		entity_system = EntitySystem.get_instance()
		chunk_streamer.entity_system = entity_system
	else:
		print("WorldManager: EntitySystem não encontrado")

func _initialize_weather_time() -> void:
	// TimeOfDaySystem e WeatherSystem
	if TimeOfDaySystem.has_instance():
		time_system = TimeOfDaySystem.get_instance()
		time_system.day_length_minutes = day_length_minutes
		time_system.time_speed = time_speed
		time_system.time_changed.connect(_on_time_changed)
	
	if WeatherSystem.has_instance():
		weather_system = WeatherSystem.get_instance()
		weather_system.weather_changed.connect(_on_weather_changed)

func _on_chunk_loaded(coord: Vector2i, chunk_instance: Node) -> void:
	// Atualizar biome do jogador se necessário
	if player:
		var player_chunk = config.world_to_chunk_coord(player.global_position)
		if coord == player_chunk:
			_update_player_biome()

func _on_chunk_unloaded(coord: Vector2i) -> void:
	pass

func _update_player_biome() -> void:
	if not player:
		return
	
	var new_biome = terrain_system.get_biome_at(player.global_position)
	if new_biome != biome_manager.current_biome_at_player:
		var old = biome_manager.current_biome_at_player
		biome_manager.set_player_biome(new_biome)
		biome_changed.emit(old, new_biome)
		
		// Notificar AudioManager para mudar ambience
		if AudioManager.has_instance():
			var audio_config = biome_manager.get_audio_config(new_biome)
			if audio_config.has("ambient_sound") and audio_config.ambient_sound != "":
				AudioManager.instance.play_music(audio_config.ambient_sound, 5.0)

func _on_time_changed(hour: int, minute: int) -> void:
	current_hour = hour
	current_minute = minute
	time_changed.emit(hour, minute)
	
	// Atualizar iluminação global
	_update_sun_position()
	
	// Atualizar shader time para wind, etc.
	_update_shader_time()

func _on_weather_changed(weather_type: String) -> void:
	current_weather = weather_type
	weather_changed.emit(weather_type)
	
	// Atualizar volumetric fog, partículas, etc.
	_update_weather_effects()

func _update_sun_position() -> void:
	var sun = get_tree().current_scene.get_node_or_null("DirectionalLight3D")
	if not sun:
		return
	
	// Calcular posição do sol baseada na hora
	var hour_float = current_hour + current_minute / 60.0
	var sun_angle = (hour_float / 24.0) * TAU - PI/2  // 0 = mezzanotte, PI/2 = amanhecer
	
	var altitude = sin(sun_angle)
	var azimuth = cos(sun_angle)
	
	sun.rotation = Vector3(
		-altitude * PI/2,  // Pitch
		azimuth * PI,      // Yaw
		0.0
	)
	
	// Intensidade baseada na altitude
	var intensity = clamp(altitude * 2.0, 0.0, 1.0)
	sun.light_energy = intensity * 2.0
	
	// Cor do sol muda ao longo do dia
	if altitude < 0.2:  // Amanhecer/entardecer
		sun.light_color = Color(1.0, 0.5, 0.3)
	elif altitude < 0.5:
		sun.light_color = Color(1.0, 0.9, 0.8)
	else:
		sun.light_color = Color(1.0, 1.0, 0.95)

func _update_shader_time() -> void:
	var shader_time = (current_hour * 3600 + current_minute * 60) / 3600.0
	
	// Atualizar todos os materials de terreno
	for biome_id in biome_manager.biome_materials:
		var mat = biome_manager.biome_materials[biome_id]
		if mat:
			mat.set_shader_parameter("time", shader_time)
	
	// Atualizar VegetationSystem shaders
	if vegetation_system and vegetation_system.has_method("update_shader_time"):
		vegetation_system.update_shader_time(shader_time)

func _update_weather_effects() -> void:
	// Implementar: chuva, neve, neblina, cinzas vulcânicas, etc.
	var env = get_tree().current_scene.get_node_or_null("WorldEnvironment")
	if not env or not env.environment:
		return
	
	match current_weather:
		"rain":
			env.environment.volumetric_fog_density *= 1.5
			// Ativar partículas de chuva
		"storm":
			env.environment.volumetric_fog_density *= 2.0
			// Raios, vento forte
		"snow":
			// Partículas de neve
		"ash":  // Ragnar
			env.environment.volumetric_fog_enabled = true
			env.environment.volumetric_fog_albedo = Color(0.2, 0.15, 0.1)
			env.environment.volumetric_fog_density = 0.01
		"corruption":  // Samodyr
			env.environment.volumetric_fog_enabled = true
			env.environment.volumetric_fog_albedo = Color(0.15, 0.05, 0.25)
			env.environment.volumetric_fog_density = 0.008
		"fog":
			env.environment.fog_density *= 3.0
		_:
			pass  // Clear

func spawn_player(spawn_position: Vector3 = Vector3.ZERO) -> Node:
	if player:
		player.queue_free()
	
	// Carregar cena do player
	var player_scene = load("res://scenes/entities/Player.tscn")
	if not player_scene:
		push_error("Player scene não encontrada!")
		return null
	
	player = player_scene.instantiate()
	player.name = "Player"
	
	// Posicionar no chão
	var ground_y = terrain_system.get_height_at(spawn_position) + 2.0
	player.global_position = Vector3(spawn_position.x, ground_y, spawn_position.z)
	
	get_tree().current_scene.add_child(player)
	
	// Iniciar streaming em torno do player
	chunk_streamer.update_player_position(player.global_position)
	
	// Atualizar biome
	_update_player_biome()
	
	player_spawned.emit(player)
	print("Player spawnado em: ", player.global_position)
	return player

func get_player() -> Node:
	return player

func set_player(new_player: Node) -> void:
	player = new_player
	if player:
		chunk_streamer.update_player_position(player.global_position)
		_update_player_biome()

func get_terrain_height(world_pos: Vector3) -> float:
	return terrain_system.get_height_at(world_pos)

func get_terrain_normal(world_pos: Vector3) -> Vector3:
	return terrain_system.get_normal_at(world_pos)

func get_biome_at(world_pos: Vector3) -> int:
	return terrain_system.get_biome_at(world_pos)

func get_world_bounds() -> AABB:
	return world_bounds

func is_position_in_world(world_pos: Vector3) -> bool:
	return world_bounds.has_point(world_pos)

func find_safe_spawn_position(center: Vector3, radius: float = 100.0) -> Vector3:
	// Procurar posição plana, não na água, sem obstáculos
	var best_pos = center
	var best_score = -1.0
	
	for i in range(20):
		var angle = randf() * TAU
		var dist = randf() * radius
		var test_pos = center + Vector3(cos(angle), 0, sin(angle)) * dist
		
		var height = terrain_system.get_height_at(test_pos)
		var biome = terrain_system.get_biome_at(test_pos)
		var normal = terrain_system.get_normal_at(test_pos)
		
		// Score: plano (normal.y alto), não muito alto/baixo, biome preferido
		var flatness = normal.y
		var height_score = 1.0 - abs(height - 100.0) / 500.0
		
		var score = flatness * 0.7 + height_score * 0.3
		if score > best_score:
			best_score = score
			best_pos = Vector3(test_pos.x, height + 2.0, test_pos.z)
	
	return best_pos

func teleport_player(target_pos: Vector3) -> void:
	if not player:
		return
	
	var ground_y = terrain_system.get_height_at(target_pos) + 2.0
	var final_pos = Vector3(target_pos.x, ground_y, target_pos.z)
	
	player.global_position = final_pos
	chunk_streamer.update_player_position(final_pos)
	_update_player_biome()
	
	// Efeito visual de teleporte
	if VFXManager.has_instance():
		VFXManager.instance.spawn_effect("teleport", final_pos)

func get_time_of_day() -> Dictionary:
	return {
		"hour": current_hour,
		"minute": current_minute,
		"hour_float": current_hour + current_minute / 60.0,
		"is_day": current_hour >= 6 and current_hour < 20,
		"is_night": current_hour < 6 or current_hour >= 20,
		"sun_angle": (current_hour + current_minute / 60.0) / 24.0 * TAU - PI/2
	}

func set_time(hour: int, minute: int) -> void:
	current_hour = clamp(hour, 0, 23)
	current_minute = clamp(minute, 0, 59)
	_on_time_changed(current_hour, current_minute)

func set_time_speed(speed: float) -> void:
	time_speed = speed
	if time_system:
		time_system.time_speed = speed

func force_load_area(center: Vector3, radius_chunks: int = 3) -> void:
	var center_chunk = config.world_to_chunk_coord(center)
	var chunks = config.get_chunks_in_radius(center_chunk, radius_chunks)
	
	for coord in chunks:
		chunk_streamer.force_load_chunk(coord)
	
	print("Forçando carregamento de ", chunks.size(), " chunks em torno de ", center_chunk)

func unload_all_chunks() -> void:
	var coords = chunk_streamer.get_loaded_chunks()
	for coord in coords:
		chunk_streamer.force_unload_chunk(coord)

func _process(delta: float) -> void:
	if not is_initialized or not player:
		return
	
	// Atualizar chunk streamer com posição do player
	chunk_streamer.update_player_position(player.global_position)
	
	// Debug keys
	if Input.is_key_pressed(KEY_F1):
		_print_debug_info()
	
	if Input.is_key_pressed(KEY_F2):
		// Toggle wireframe
		RenderingServer.set_debug_generate_wireframes(not RenderingServer.is_debug_generate_wireframes_enabled())

func _print_debug_info() -> void:
	print("=== WorldManager Debug ===")
	print("Player: ", player.global_position if player else "null")
	print("Chunk: ", config.world_to_chunk_coord(player.global_position) if player else "null")
	print("Biome: ", biome_manager.current_biome_at_player)
	print("Loaded chunks: ", chunk_streamer.get_loaded_chunk_count())
	print("Queued chunks: ", chunk_streamer.get_queued_chunk_count())
	print("Time: ", current_hour, ":", str(current_minute).pad_zeros(2))
	print("Weather: ", current_weather)
	print("============================")

# ==================== SINGLETON ACCESS ====================

static func has_instance() -> bool:
	return instance != null

static func get_instance() -> WorldManager:
	return instance

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	return {
		"player_position": player.global_position if player else Vector3.ZERO,
		"player_chunk": {"x": chunk_streamer.player_chunk.x, "y": chunk_streamer.player_chunk.y},
		"time": {"hour": current_hour, "minute": current_minute},
		"weather": current_weather,
		"time_speed": time_speed,
		"terrain": terrain_system.get_save_data(),
		"chunk_streamer": chunk_streamer.get_save_data(),
		"biome_manager": biome_manager.get_save_data()
	}

func load_save_data(data: Dictionary) -> void:
	if data.has("time"):
		current_hour = data.time.hour
		current_minute = data.time.minute
		_on_time_changed(current_hour, current_minute)
	
	if data.has("weather"):
		current_weather = data.weather
		_on_weather_changed(current_weather)
	
	if data.has("time_speed"):
		time_speed = data.time_speed
	
	if data.has("terrain"):
		terrain_system.load_save_data(data.terrain)
	
	if data.has("chunk_streamer"):
		chunk_streamer.load_save_data(data.chunk_streamer)
	
	if data.has("biome_manager"):
		biome_manager.load_save_data(data.biome_manager)
	
	// Spawn player na posição salva
	if data.has("player_position"):
		call_deferred("_spawn_player_deferred", data.player_position)

func _spawn_player_deferred(pos: Vector3) -> void:
	spawn_player(pos)