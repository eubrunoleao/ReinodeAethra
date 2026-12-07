extends Node
class_name ChunkStreamer

## Gerenciador de streaming de chunks - carrega/descarrega chunks ao redor do jogador
## Trabalha com TerrainSystem, VegetationSystem e EntitySystem

signal chunk_loaded(coord: Vector2i, chunk_instance: Node)
signal chunk_unloaded(coord: Vector2i)
signal chunk_load_failed(coord: Vector2i, error: String)
signal streaming_update(loaded_count: int, queued_count: int)

@export var config: WorldConfig
@export var terrain_system: TerrainSystem
@export var vegetation_system: Node = null  // VegetationSystem
@export var entity_system: Node = null      // EntitySystem (spawns, NPCs)

var loaded_chunks: Dictionary = {}  # Vector2i -> ChunkInstance
var load_queue: Array[LoadRequest] = []
var unload_queue: Array[Vector2i] = []
var player_chunk: Vector2i = Vector2i(0, 0)
var last_player_chunk: Vector2i = Vector2i(-9999, -9999)
var is_processing: bool = false
var frame_budget_ms: float = 4.0  // Max ms por frame para streaming

class LoadRequest:
	var coord: Vector2i
	var priority: float = 0.0
	var callback: Callable = null
	var state: int = 0  // 0=queued, 1=generating, 2=instantiating, 3=done
	var terrain_data: TerrainSystem.ChunkData = null
	var instance: Node = null

class ChunkInstance:
	var coord: Vector2i
	var root: Node3D
	var terrain_mesh_instance: MeshInstance3D
	var collision_body: StaticBody3D
	var vegetation_container: Node3D
	var entity_container: Node3D
	var bounds: AABB
	var lod_level: int = 0
	var last_camera_distance: float = 0.0

func _ready() -> void:
	if not config:
		config = WorldConfig.load("res://config/world_config.tres")
	if not terrain_system:
		terrain_system = TerrainSystem.get_instance()
	
	// Conectar sinais do TerrainSystem
	terrain_system.chunk_generated.connect(_on_terrain_chunk_generated)
	
	// Iniciar processamento assíncrono
	_start_streaming_processor()

func _start_streaming_processor() -> void:
	// Worker thread para processar queue de carregamento
	WorkerThreadPool.add_task(_process_load_queue.bind()).start()

func _process_load_queue() -> void:
	while true:
		if load_queue.is_empty():
			OS.delay_msec(16)
			continue
		
		// Ordenar por prioridade (distância + direção movimento)
		load_queue.sort_custom(func(a, b): return b.priority - a.priority)
		
		var request = load_queue[0]
		if request.state == 0:
			request.state = 1
			// Solicitar geração do terreno
			terrain_system.request_chunk(request.coord, true)
		
		OS.delay_msec(2)

func _on_terrain_chunk_generated(coord: Vector2i, chunk_data: TerrainSystem.ChunkData) -> void:
	// Encontrar request correspondente
	for req in load_queue:
		if req.coord == coord and req.state == 1:
			req.state = 2
			req.terrain_data = chunk_data
			// Instanciar na main thread
			call_deferred("_instantiate_chunk", req)
			return
	
	// Se não há request (prefetch), só cachear
	print("Chunk gerado (prefetch): ", coord)

func _instantiate_chunk(request: LoadRequest) -> void:
	var coord = request.coord
	var data = request.terrain_data
	
	if not data or data.state != TerrainSystem.CHUNK_STATE_MESH_BUILT:
		chunk_load_failed.emit(coord, "Terrain data not ready")
		load_queue.erase(request)
		return
	
	// Criar instância do chunk
	var instance = _create_chunk_instance(coord, data)
	if not instance:
		chunk_load_failed.emit(coord, "Failed to create instance")
		load_queue.erase(request)
		return
	
	// Registrar
	loaded_chunks[coord] = instance
	
	// Vegetação (async)
	if vegetation_system and vegetation_system.has_method("populate_chunk"):
		vegetation_system.call_deferred("populate_chunk", coord, instance.vegetation_container, data)
	
	// Entidades (spawns)
	if entity_system and entity_system.has_method("spawn_chunk_entities"):
		entity_system.call_deferred("spawn_chunk_entities", coord, instance.entity_container, data)
	
	// Callback
	if request.callback and request.callback.is_valid():
		request.callback.call(coord, instance.root)
	
	chunk_loaded.emit(coord, instance.root)
	load_queue.erase(request)
	
	print("Chunk instanciado: ", coord, " | Total carregados: ", loaded_chunks.size())

func _create_chunk_instance(coord: Vector2i, data: TerrainSystem.ChunkData) -> ChunkInstance:
	var root = Node3D.new()
	root.name = "Chunk_%dx%d" % [coord.x, coord.y]
	root.position = Vector3(coord.x * config.chunk_size_m, 0, coord.y * config.chunk_size_m)
	
	// Terrain MeshInstance3D (LOD0)
	var terrain_mi = MeshInstance3D.new()
	terrain_mi.name = "Terrain_LOD0"
	terrain_mi.mesh = data.mesh_lod0
	terrain_mi.material_override = _get_terrain_material(data.biome_id)
	terrain_mi.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_ON
	terrain_mi.gi_mode = RenderingServer.INSTANCE_GI_MODE_STATIC
	root.add_child(terrain_mi)
	
	// LOD1 MeshInstance3D (distance-based visibility via shader ou manual)
	var terrain_lod1 = MeshInstance3D.new()
	terrain_lod1.name = "Terrain_LOD1"
	terrain_lod1.mesh = data.mesh_lod1
	terrain_lod1.material_override = terrain_mi.material_override
	terrain_lod1.visible = false
	terrain_lod1.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_ON
	root.add_child(terrain_lod1)
	
	// LOD2
	var terrain_lod2 = MeshInstance3D.new()
	terrain_lod2.name = "Terrain_LOD2"
	terrain_lod2.mesh = data.mesh_lod2
	terrain_lod2.material_override = terrain_mi.material_override
	terrain_lod2.visible = false
	terrain_lod2.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	root.add_child(terrain_lod2)
	
	// Collision
	var collision = StaticBody3D.new()
	collision.name = "Collision"
	collision.collision_layer = 1  // World layer
	collision.collision_mask = 0b1111111111111111111111111111111
	var col_shape = CollisionShape3D.new()
	var heightfield = HeightfieldCollision3D.new()
	heightfield.heightfield_data = data.collision_heightfield
	heightfield.width = config.chunk_size_m
	heightfield.depth = config.chunk_size_m
	heightfield.height_scale = config.terrain_height_scale
	col_shape.shape = heightfield
	collision.add_child(col_shape)
	root.add_child(collision)
	
	// Vegetation container
	var veg_container = Node3D.new()
	veg_container.name = "Vegetation"
	root.add_child(veg_container)
	
	// Entity container
	var ent_container = Node3D.new()
	ent_container.name = "Entities"
	root.add_child(ent_container)
	
	// Adicionar à cena principal
	get_tree().current_scene.add_child(root)
	
	var instance = ChunkInstance.new()
	instance.coord = coord
	instance.root = root
	instance.terrain_mesh_instance = terrain_mi
	instance.collision_body = collision
	instance.vegetation_container = veg_container
	instance.entity_container = ent_container
	instance.bounds = data.bounds
	instance.lod_level = 0
	
	return instance

func _get_terrain_material(biome_id: int) -> ShaderMaterial:
	// Material será criado pelo BiomeManager/TerrainSystem
	// Por enquanto, retorna material padrão
	var mat = ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/terrain/terrain_master.gdshader")
	return mat

func update_player_position(world_pos: Vector3) -> void:
	var new_chunk = config.world_to_chunk_coord(world_pos)
	if new_chunk != player_chunk:
		last_player_chunk = player_chunk
		player_chunk = new_chunk
		_update_chunk_visibility()

func _update_chunk_visibility() -> void:
	var load_coords = config.get_chunks_in_radius(player_chunk, config.load_radius_chunks)
	var unload_coords = _get_chunks_to_unload()
	
	// Priorizar loads por distância e direção de movimento
	var movement_dir = (player_chunk - last_player_chunk).normalized()
	if movement_dir == Vector2i(0, 0):
		movement_dir = Vector2i(0, 0)
	
	for coord in load_coords:
		if loaded_chunks.has(coord):
			// Já carregado - atualizar LOD
			_update_chunk_lod(coord)
			continue
		
		if _is_queued(coord):
			// Já na queue - atualizar prioridade
			_update_queue_priority(coord, movement_dir)
			continue
		
		// Nova request
		var priority = _calculate_load_priority(coord, movement_dir)
		var req = LoadRequest.new()
		req.coord = coord
		req.priority = priority
		load_queue.append(req)
	
	// Unload chunks fora do raio
	for coord in unload_coords:
		_unload_chunk(coord)
	
	streaming_update.emit(loaded_chunks.size(), load_queue.size())

func _get_chunks_to_unload() -> Array[Vector2i]:
	var result = []
	var unload_radius = config.unload_radius_chunks
	
	for coord in loaded_chunks:
		var dx = abs(coord.x - player_chunk.x)
		var dz = abs(coord.y - player_chunk.y)
		var dist = max(dx, dz)  // Chebyshev distance
		
		if dist > unload_radius:
			result.append(coord)
	
	return result

func _is_queued(coord: Vector2i) -> bool:
	for req in load_queue:
		if req.coord == coord:
			return true
	return false

func _update_queue_priority(coord: Vector2i, movement_dir: Vector2i) -> void:
	for req in load_queue:
		if req.coord == coord:
			req.priority = _calculate_load_priority(coord, movement_dir)
			break

func _calculate_load_priority(coord: Vector2i, movement_dir: Vector2i) -> float:
	var dx = coord.x - player_chunk.x
	var dz = coord.y - player_chunk.y
	var dist_sq = dx * dx + dz * dz
	
	// Base priority: inverse distance
	var priority = 10000.0 / (dist_sq + 1)
	
	// Boost se na direção de movimento
	if movement_dir != Vector2i(0, 0):
		var dot = (dx * movement_dir.x + dz * movement_dir.y) / sqrt(dist_sq + 0.001)
		if dot > 0.5:
			priority *= 2.0
		elif dot > 0.0:
			priority *= 1.5
	
	return priority

func _unload_chunk(coord: Vector2i) -> void:
	if not loaded_chunks.has(coord):
		return
	
	var instance = loaded_chunks[coord]
	
	// Limpar vegetação
	if vegetation_system and vegetation_system.has_method("clear_chunk"):
		vegetation_system.call_deferred("clear_chunk", coord)
	
	// Limpar entidades
	if entity_system and entity_system.has_method("despawn_chunk_entities"):
		entity_system.call_deferred("despawn_chunk_entities", coord)
	
	// Queue free root node
	instance.root.queue_free()
	loaded_chunks.erase(coord)
	
	chunk_unloaded.emit(coord)
	print("Chunk descarregado: ", coord, " | Restantes: ", loaded_chunks.size())

func _update_chunk_lod(coord: Vector2i) -> void:
	if not loaded_chunks.has(coord):
		return
	
	var instance = loaded_chunks[coord]
	var camera_pos = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else Vector3.ZERO
	var chunk_center = config.get_chunk_center(coord)
	var dist = camera_pos.distance_to(chunk_center)
	
	var lod_distances = config.chunk_lod_distances
	var new_lod = 0
	
	for i in range(lod_distances.size()):
		if dist > lod_distances[i]:
			new_lod = i + 1
	
	new_lod = clamp(new_lod, 0, 2)
	
	if new_lod != instance.lod_level:
		instance.lod_level = new_lod
		instance.terrain_mesh_instance.visible = (new_lod == 0)
		instance.get_node_or_null("Terrain_LOD1").visible = (new_lod == 1)
		instance.get_node_or_null("Terrain_LOD2").visible = (new_lod == 2)

func force_load_chunk(coord: Vector2i, callback: Callable = null) -> void:
	if loaded_chunks.has(coord):
		if callback and callback.is_valid():
			callback.call(coord, loaded_chunks[coord].root)
		return
	
	if _is_queued(coord):
		// Adicionar callback à request existente
		for req in load_queue:
			if req.coord == coord:
				req.callback = callback
				break
		return
	
	var req = LoadRequest.new()
	req.coord = coord
	req.priority = 100000.0  // Máxima prioridade
	req.callback = callback
	load_queue.push_front(req)

func force_unload_chunk(coord: Vector2i) -> void:
	_unload_chunk(coord)
	// Também cancelar se estiver na queue
	load_queue.erase(func(req): return req.coord == coord)

func get_loaded_chunk_count() -> int:
	return loaded_chunks.size()

func get_queued_chunk_count() -> int:
	return load_queue.size()

func is_chunk_loaded(coord: Vector2i) -> bool:
	return loaded_chunks.has(coord)

func get_loaded_chunks() -> Array[Vector2i]:
	var result = []
	for coord in loaded_chunks:
		result.append(coord)
	return result

func get_chunk_instance(coord: Vector2i) -> ChunkInstance:
	return loaded_chunks.get(coord)

func get_chunk_bounds(coord: Vector2i) -> AABB:
	return config.get_chunk_bounds(coord)

func get_player_chunk() -> Vector2i:
	return player_chunk

# ==================== DEBUG ====================

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	
	// Debug info
	if Input.is_key_pressed(KEY_F3):
		_print_debug_info()

func _print_debug_info() -> void:
	print("=== ChunkStreamer Debug ===")
	print("Player chunk: ", player_chunk)
	print("Loaded: ", loaded_chunks.size())
	print("Queued: ", load_queue.size())
	print("=============================")

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	var chunks = {}
	for coord in loaded_chunks:
		chunks["%d,%d" % [coord.x, coord.y]] = {
			"lod_level": loaded_chunks[coord].lod_level
		}
	return {
		"player_chunk": {"x": player_chunk.x, "y": player_chunk.y},
		"loaded_chunks": chunks
	}

func load_save_data(data: Dictionary) -> void:
	if data.has("player_chunk"):
		player_chunk = Vector2i(data.player_chunk.x, data.player_chunk.y)
		last_player_chunk = player_chunk
	
	// Chunks serão recarregados automaticamente via update_player_position
	// ao spawnar o jogador