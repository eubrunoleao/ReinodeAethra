extends Node

## Inicializador do jogo - configura sistemas, spawn player, etc.

@export var auto_spawn_player: bool = true
@export var spawn_position: Vector3 = Vector3(0, 100, 0)
@export var test_mode: bool = false

func _ready() -> void:
	print("=== Reino de Aethra - Iniciando ===")
	
	# Aguardar sistemas estarem prontos
	await _wait_for_systems()
	
	# Configurar referências cruzadas
	_setup_cross_references()
	
	# Spawn player se habilitado
	if auto_spawn_player:
		_spawn_player()
	
	# Modo de teste
	if test_mode:
		_run_tests()
	
	print("=== Reino de Aethra - Pronto ===")

func _wait_for_systems() -> void:
	# Aguardar WorldManager estar pronto
	var max_wait = 10.0
	var waited = 0.0
	while not WorldManager.has_instance() or not WorldManager.instance.is_initialized:
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > max_wait:
			push_error("Timeout aguardando WorldManager!")
			break
	
	if WorldManager.has_instance() and WorldManager.instance.is_initialized:
		print("WorldManager inicializado")

func _setup_cross_references() -> void:
	if not WorldManager.has_instance():
		return
	
	var wm = WorldManager.instance
	
	# Conectar sistemas ao ChunkStreamer
	if ChunkStreamer.has_instance():
		var cs = ChunkStreamer.instance
		if VegetationSystem.has_instance():
			cs.vegetation_system = VegetationSystem.instance
		if EntitySystem.has_instance():
			cs.entity_system = EntitySystem.instance
	
	# Configurar VegetationSystem
	if VegetationSystem.has_instance():
		var vs = VegetationSystem.instance
		vs.config = wm.config
		vs.biome_manager = wm.biome_manager
		vs.terrain_system = wm.terrain_system
	
	# Configurar EntitySystem
	if EntitySystem.has_instance():
		var es = EntitySystem.instance
		es.config = wm.config
		es.terrain_system = wm.terrain_system
		es.biome_manager = wm.biome_manager
	
	# Configurar TerrainSystem
	if TerrainSystem.has_instance():
		var ts = TerrainSystem.instance
		ts.config = wm.config
	
	print("Referências cruzadas configuradas")

func _spawn_player() -> void:
	if not WorldManager.has_instance():
		return
	
	var wm = WorldManager.instance
	
	# Encontrar posição segura de spawn
	var safe_pos = wm.find_safe_spawn_position(spawn_position, 500.0)
	
	# Spawn player
	wm.spawn_player(safe_pos)
	
	print("Player spawnado em: ", safe_pos)

func _run_tests() -> void:
	print("=== MODO DE TESTE ATIVADO ===")
	
	# Teste 1: Verificar sistemas
	_test_systems()
	
	# Teste 2: Terrain sampling
	_test_terrain()
	
	# Teste 3: Biome detection
	_test_biomes()
	
	# Teste 4: Chunk streaming
	_test_chunk_streaming()
	
	print("=== TESTES CONCLUÍDOS ===")

func _test_systems() -> void:
	var systems = {
		"GameManager": GameManager,
		"PlayerData": PlayerData,
		"InventorySystem": InventorySystem,
		"QuestSystem": QuestSystem,
		"CombatSystem": CombatSystem,
		"DialogueSystem": DialogueSystem,
		"AudioManager": AudioManager,
		"UIManager": UIManager,
		"SaveSystem": SaveSystem,
		"EventBus": EventBus,
		"WorldManager": WorldManager,
		"TerrainSystem": TerrainSystem,
		"ChunkStreamer": ChunkStreamer,
		"BiomeManager": BiomeManager,
		"VegetationSystem": VegetationSystem,
		"EntitySystem": EntitySystem,
	}
	
	for name in systems:
		var instance = systems[name]
		if instance.has_instance():
			print("✓ ", name, " - OK")
		else:
			print("✗ ", name, " - NÃO ENCONTRADO")

func _test_terrain() -> void:
	if not TerrainSystem.has_instance() or not WorldManager.has_instance():
		return
	
	var ts = TerrainSystem.instance
	var wm = WorldManager.instance
	
	# Testar altura em várias posições
	var test_positions = [
		Vector3(0, 0, 0),
		Vector3(512, 0, 0),
		Vector3(0, 0, 512),
		Vector3(-512, 0, -512),
		Vector3(1000, 0, 1000),
	]
	
	for pos in test_positions:
		var height = ts.get_height_at(pos)
		var normal = ts.get_normal_at(pos)
		var biome = ts.get_biome_at(pos)
		print("Terrain @ ", pos, ": height=", height, " normal=", normal, " biome=", biome)

func _test_biomes() -> void:
	if not BiomeManager.has_instance():
		return
	
	var bm = BiomeManager.instance
	
	for i in range(6):
		var config = bm.get_biome_config(i)
		if config:
			print("Bioma ", i, ": ", config.display_name, " (", config.biome_name, ")")
		else:
			print("Bioma ", i, ": NÃO CONFIGURADO")

func _test_chunk_streaming() -> void:
	if not ChunkStreamer.has_instance() or not WorldManager.has_instance():
		return
	
	var cs = ChunkStreamer.instance
	var wm = WorldManager.instance
	
	if wm.player:
		var player_chunk = wm.config.world_to_chunk_coord(wm.player.global_position)
		print("Player chunk: ", player_chunk)
		print("Chunks carregados: ", cs.get_loaded_chunk_count())
		print("Chunks na queue: ", cs.get_queued_chunk_count())
		
		# Forçar carregamento de área ao redor
		wm.force_load_area(wm.player.global_position, 2)
		await get_tree().process_frame
		await get_tree().process_frame
		
		print("Após force_load: ", cs.get_loaded_chunk_count(), " chunks")

# ==================== DEBUG KEYS ====================

func _input(event: InputEvent) -> void:
	if not test_mode:
		return
	
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_F5:
				_run_tests()
			KEY_F6:
				_test_terrain()
			KEY_F7:
				_test_chunk_streaming()
			KEY_F8:
				_save_game()
			KEY_F9:
				_load_game()

func _save_game() -> void:
	if SaveSystem.has_instance():
		SaveSystem.instance.save_game(1)
		print("Jogo salvo no slot 1")

func _load_game() -> void:
	if SaveSystem.has_instance():
		SaveSystem.instance.load_game(1)
		print("Jogo carregado do slot 1")