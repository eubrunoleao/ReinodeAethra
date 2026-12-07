extends Node
class_name EntitySystem

## Sistema de Entidades - Spawns, NPCs, Inimigos, Criaturas por chunk

signal entity_spawned(entity: Node, coord: Vector2i)
signal entity_despawned(entity_id: String, coord: Vector2i)
signal spawn_point_registered(spawn_id: String, coord: Vector2i)

var config: WorldConfig
var terrain_system: TerrainSystem
var biome_manager: BiomeManager

// Spawn points por chunk
var chunk_spawns: Dictionary = {}  // coord -> Array[SpawnPoint]
// Entidades ativas por chunk
var chunk_entities: Dictionary = {}  // coord -> Array[EntityData]

// Templates de entidades (carregados de resources)
var entity_templates: Dictionary = {}  // template_id -> PackedScene
var spawn_tables: Dictionary = {}      // biome_id -> SpawnTable

// Pool de entidades para reutilização
var entity_pools: Dictionary = {}      // template_id -> Array[Node]

@export var max_entities_per_chunk: int = 50
@export var despawn_distance: float = 2000.0
@export var spawn_check_interval: float = 5.0

class SpawnPoint:
	var spawn_id: String
	var position: Vector3
	var entity_template: String
	var biome_id: int
	var min_level: int = 1
	var max_level: int = 10
	var spawn_chance: float = 1.0
	var respawn_time: float = 300.0  // 5 min
	var last_spawn_time: float = 0.0
	var max_concurrent: int = 1
	var current_spawned: Array[Node] = []
	var conditions: Dictionary = {}  // time_of_day, weather, quest_flags, etc.

class EntityData:
	var entity_id: String
	var node: Node
	var template_id: String
	var spawn_point: SpawnPoint
	var chunk_coord: Vector2i
	var spawn_time: float
	var is_pooled: bool = false

class SpawnTable:
	var biome_id: int
	var entries: Array[SpawnEntry] = []
	var total_weight: float = 0.0

class SpawnEntry:
	var template_id: String
	var weight: float = 1.0
	var min_level: int = 1
	var max_level: int = 10
	var group_size_min: int = 1
	var group_size_max: int = 1
	var conditions: Dictionary = {}

static var instance: EntitySystem = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()
	
	_load_entity_templates()
	_generate_spawn_tables()
	_start_spawn_processor()

func _load_entity_templates() -> void:
	// Carregar templates de res://entities/templates/
	// Por enquanto, criar placeholders
	var template_paths = {
		"wolf": "res://scenes/entities/enemies/Wolf.tscn",
		"boar": "res://scenes/entities/enemies/Boar.tscn",
		"bandit": "res://scenes/entities/enemies/Bandit.tscn",
		"deer": "res://scenes/entities/wildlife/Deer.tscn",
		"rabbit": "res://scenes/entities/wildlife/Rabbit.tscn",
		"villager": "res://scenes/entities/npcs/Villager.tscn",
		"guard": "res://scenes/entities/npcs/Guard.tscn",
		"merchant": "res://scenes/entities/npcs/Merchant.tscn",
	}
	
	for id in template_paths:
		if ResourceLoader.exists(template_paths[id]):
			entity_templates[id] = load(template_paths[id])
		else:
			// Criar template procedural básico
			entity_templates[id] = _create_procedural_template(id)

func _create_procedural_template(template_id: String) -> PackedScene:
	// Criar uma scene básica procedural para testing
	var scene = PackedScene.new()
	var root = CharacterBody3D.new()
	root.name = template_id
	
	var collision = CollisionShape3D.new()
	var shape = CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.8
	collision.shape = shape
	root.add_child(collision)
	
	var mesh = MeshInstance3D.new()
	var box_mesh = BoxMesh.new()
	box_mesh.size = Vector3(1, 2, 1)
	mesh.mesh = box_mesh
	
	// Cor baseada no tipo
	match template_id:
		"wolf": mesh.modulate = Color(0.4, 0.3, 0.2)
		"boar": mesh.modulate = Color(0.5, 0.2, 0.2)
		"bandit": mesh.modulate = Color(0.3, 0.3, 0.4)
		"deer": mesh.modulate = Color(0.6, 0.5, 0.3)
		"rabbit": mesh.modulate = Color(0.8, 0.8, 0.7)
		"villager": mesh.modulate = Color(0.5, 0.6, 0.7)
		"guard": mesh.modulate = Color(0.4, 0.4, 0.6)
		"merchant": mesh.modulate = Color(0.6, 0.5, 0.4)
		_: mesh.modulate = Color(0.5, 0.5, 0.5)
	
	root.add_child(mesh)
	
	// Script básico de IA
	var script = GDScript.new()
	script.source_code = """
extends CharacterBody3D
@export var move_speed: float = 3.0
@export var detection_range: float = 15.0
var target: Node3D = null
var wander_timer: float = 0.0
var wander_target: Vector3 = Vector3.ZERO

func _physics_process(delta):
	if target:
		var dir = (target.global_position - global_position).normalized()
		velocity = dir * move_speed
		move_and_slide()
	else:
		wander_timer -= delta
		if wander_timer <= 0:
			wander_target = global_position + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))
			wander_timer = randf_range(3, 8)
		var dir = (wander_target - global_position).normalized()
		if global_position.distance_to(wander_target) > 1.0:
			velocity = dir * move_speed * 0.5
			move_and_slide()
	"""
	root.script = script
	
	scene.pack(root)
	return scene

func _generate_spawn_tables() -> void:
	// Tabelas de spawn por bioma
	// 0: Asmeridios - Planícies Humanas
	spawn_tables[0] = SpawnTable.new()
	spawn_tables[0].biome_id = 0
	spawn_tables[0].entries = [
		SpawnEntry.new().setup("deer", 10, 1, 5, 1, 3),
		SpawnEntry.new().setup("rabbit", 15, 1, 3, 1, 2),
		SpawnEntry.new().setup("boar", 5, 3, 8, 1, 2),
		SpawnEntry.new().setup("wolf", 8, 5, 12, 2, 4),
		SpawnEntry.new().setup("bandit", 5, 8, 15, 1, 3),
		SpawnEntry.new().setup("villager", 20, 1, 5, 1, 1, {"near_road": true}),
		SpawnEntry.new().setup("guard", 10, 10, 20, 1, 2, {"near_settlement": true}),
		SpawnEntry.new().setup("merchant", 3, 5, 10, 1, 1, {"near_road": true}),
	]
	
	// 1: Elysiania - Floresta Élfica
	spawn_tables[1] = SpawnTable.new()
	spawn_tables[1].biome_id = 1
	spawn_tables[1].entries = [
		SpawnEntry.new().setup("deer", 15, 1, 8, 1, 3),
		SpawnEntry.new().setup("rabbit", 10, 1, 3, 1, 2),
		SpawnEntry.new().setup("wolf", 10, 8, 15, 2, 3),
		SpawnEntry.new().setup("elk", 5, 10, 20, 1, 1),
		SpawnEntry.new().setup("dryad", 3, 15, 25, 1, 1),
		SpawnEntry.new().setup("forest_spirit", 2, 20, 30, 1, 1),
	]
	
	// 2: Eldros - Montanhas Anãs
	spawn_tables[2] = SpawnTable.new()
	spawn_tables[2].biome_id = 2
	spawn_tables[2].entries = [
		SpawnEntry.new().setup("mountain_goat", 10, 5, 12, 1, 2),
		SpawnEntry.new().setup("cave_bear", 5, 12, 18, 1, 1),
		SpawnEntry.new().setup("rock_elemental", 3, 18, 25, 1, 1),
		SpawnEntry.new().setup("dwarf_patrol", 15, 10, 20, 2, 4, {"near_road": true}),
	]
	
	// 3: Oritio - Pântano Orc
	spawn_tables[3] = SpawnTable.new()
	spawn_tables[3].biome_id = 3
	spawn_tables[3].entries = [
		SpawnEntry.new().setup("swamp_rat", 15, 1, 5, 2, 5),
		SpawnEntry.new().setup("giant_frog", 8, 5, 10, 1, 2),
		SpawnEntry.new().setup("marsh_stalker", 10, 8, 15, 1, 2),
		SpawnEntry.new().setup("orc_scout", 12, 10, 18, 2, 4),
		SpawnEntry.new().setup("orc_warrior", 8, 15, 22, 1, 3),
		SpawnEntry.new().setup("shaman", 3, 20, 28, 1, 1),
	]
	
	// 4: Ragnar - Vulcão Draconiano
	spawn_tables[4] = SpawnTable.new()
	spawn_tables[4].biome_id = 4
	spawn_tables[4].entries = [
		SpawnEntry.new().setup("fire_lizard", 10, 8, 15, 1, 2),
		SpawnEntry.new().setup("lava_elemental", 5, 18, 25, 1, 1),
		SpawnEntry.new().setup("draconian_guard", 15, 20, 30, 2, 4),
		SpawnEntry.new().setup("ash_walker", 8, 12, 20, 1, 2),
	]
	
	// 5: Samodyr - Floresta Corrompida
	spawn_tables[5] = SpawnTable.new()
	spawn_tables[5].biome_id = 5
	spawn_tables[5].entries = [
		SpawnEntry.new().setup("corrupted_wolf", 12, 10, 18, 2, 4),
		SpawnEntry.new().setup("shadow_stalker", 10, 15, 22, 1, 2),
		SpawnEntry.new().setup("void_spirit", 5, 20, 28, 1, 1),
		SpawnEntry.new().setup("corrupted_druid", 3, 25, 35, 1, 1),
		SpawnEntry.new().setup("abomination", 2, 30, 40, 1, 1),
	]
	
	// Calcular pesos totais
	for biome_id in spawn_tables:
		var table = spawn_tables[biome_id]
		table.total_weight = 0
		for entry in table.entries:
			table.total_weight += entry.weight

func _start_spawn_processor() -> void:
	WorkerThreadPool.add_task(_spawn_processor_loop.bind()).start()

func _spawn_processor_loop() -> void:
	while true:
		OS.delay_msec(int(spawn_check_interval * 1000))
		call_deferred("_process_spawns")

func _process_spawns() -> void:
	if not WorldManager.has_instance() or not WorldManager.instance.player:
		return
	
	var player = WorldManager.instance.player
	var player_chunk = config.world_to_chunk_coord(player.global_position)
	
	// Verificar chunks carregados
	for coord in ChunkStreamer.instance.get_loaded_chunks():
		_process_chunk_spawns(coord, player)
	
	// Despawn entidades distantes
	_process_despawns(player)

func _process_chunk_spawns(coord: Vector2i, player: Node) -> void:
	var biome_id = terrain_system.get_biome_at(config.get_chunk_center(coord))
	var spawn_table = spawn_tables.get(biome_id)
	if not spawn_table:
		return
	
	// Verificar spawn points neste chunk
	var spawns = chunk_spawns.get(coord, [])
	
	for spawn in spawns:
		// Verificar condições
		if not _check_spawn_conditions(spawn):
			continue
		
		// Verificar max concurrent
		var alive_spawned = []
		for ent in spawn.current_spawned:
			if is_instance_valid(ent):
				alive_spawned.append(ent)
		spawn.current_spawned = alive_spawned
		
		if alive_spawned.size() >= spawn.max_concurrent:
			continue
		
		// Verificar tempo de respawn
		var now = Time.get_ticks_msec() / 1000.0
		if now - spawn.last_spawn_time < spawn.respawn_time:
			continue
		
		// Chance de spawn
		if randf() > spawn.spawn_chance:
			continue
		
		// Spawn!
		_spawn_at_point(spawn, coord)
		spawn.last_spawn_time = now

func _spawn_at_point(spawn: SpawnPoint, coord: Vector2i) -> void:
	var template = entity_templates.get(spawn.entity_template)
	if not template:
		return
	
	var instance = template.instantiate()
	if not instance:
		return
	
	// Posicionar no chão
	var ground_y = terrain_system.get_height_at(spawn.position) + 1.0
	instance.global_position = Vector3(spawn.position.x, ground_y, spawn.position.z)
	
	// Configurar nível
	var level = randi_range(spawn.min_level, spawn.max_level)
	if instance.has_method("set_level"):
		instance.set_level(level)
	
	get_tree().current_scene.add_child(instance)
	
	// Registrar
	spawn.current_spawned.append(instance)
	
	var entity_data = EntityData.new()
	entity_data.entity_id = "%s_%d" % [spawn.spawn_id, Time.get_ticks_msec()]
	entity_data.node = instance
	entity_data.template_id = spawn.entity_template
	entity_data.spawn_point = spawn
	entity_data.chunk_coord = coord
	entity_data.spawn_time = Time.get_ticks_msec() / 1000.0
	
	if not chunk_entities.has(coord):
		chunk_entities[coord] = []
	chunk_entities[coord].append(entity_data)
	
	entity_spawned.emit(instance, coord)

func _process_despawns(player: Node) -> void:
	var player_pos = player.global_position
	
	for coord in chunk_entities:
		var entities = chunk_entities[coord]
		var to_remove = []
		
		for i in range(entities.size()):
			var ent_data = entities[i]
			if not is_instance_valid(ent_data.node):
				to_remove.append(i)
				continue
			
			var dist = ent_data.node.global_position.distance_to(player_pos)
			if dist > despawn_distance:
				// Despawn
				if ent_data.node.has_method("despawn"):
					ent_data.node.despawn()
				else:
					ent_data.node.queue_free()
				
				// Retornar ao pool se aplicável
				_return_to_pool(ent_data)
				
				entity_despawned.emit(ent_data.entity_id, coord)
				to_remove.append(i)
		
		// Remover da lista (reverse para manter índices)
		for idx in to_remove.reverse():
			entities.remove_at(idx)
		
		if entities.is_empty():
			chunk_entities.erase(coord)

func _check_spawn_conditions(spawn: SpawnPoint) -> bool:
	var conditions = spawn.conditions
	if conditions.is_empty():
		return true
	
	// Time of day
	if conditions.has("time_of_day"):
		var tod = conditions.time_of_day
		var hour = WorldManager.instance.current_hour if WorldManager.instance else 12
		if tod == "day" and (hour < 6 or hour >= 20):
			return false
		if tod == "night" and (hour >= 6 and hour < 20):
			return false
	
	// Weather
	if conditions.has("weather"):
		var weather = conditions.weather
		if WorldManager.instance.current_weather != weather:
			return false
	
	// Near road/settlement - simplificado
	if conditions.has("near_road"):
		// TODO: Verificar proximidade de estrada
		pass
	
	if conditions.has("near_settlement"):
		// TODO: Verificar proximidade de assentamento
		pass
	
	return true

func _return_to_pool(entity_data: EntityData) -> void:
	// Pooling desabilitado por enquanto - apenas queue_free
	pass

func register_spawn_point(coord: Vector2i, spawn_point: SpawnPoint) -> void:
	if not chunk_spawns.has(coord):
		chunk_spawns[coord] = []
	chunk_spawns[coord].append(spawn_point)
	spawn_point_registered.emit(spawn_point.spawn_id, coord)

func unregister_spawn_point(coord: Vector2i, spawn_id: String) -> void:
	if chunk_spawns.has(coord):
		for i in range(chunk_spawns[coord].size()):
			if chunk_spawns[coord][i].spawn_id == spawn_id:
				chunk_spawns[coord].remove_at(i)
				break

func spawn_entity_at(template_id: String, position: Vector3, level: int = 1) -> Node:
	var template = entity_templates.get(template_id)
	if not template:
		return null
	
	var instance = template.instantiate()
	var ground_y = terrain_system.get_height_at(position) + 1.0
	instance.global_position = Vector3(position.x, ground_y, position.z)
	
	if instance.has_method("set_level"):
		instance.set_level(level)
	
	get_tree().current_scene.add_child(instance)
	return instance

func spawn_group(template_id: String, center: Vector3, count: int, radius: float = 5.0, level: int = 1) -> Array[Node]:
	var spawned = []
	for i in range(count):
		var angle = randf() * TAU
		var dist = randf() * radius
		var pos = center + Vector3(cos(angle), 0, sin(angle)) * dist
		var ent = spawn_entity_at(template_id, pos, level)
		if ent:
			spawned.append(ent)
	return spawned

func get_entities_in_chunk(coord: Vector2i) -> Array[Node]:
	var result = []
	if chunk_entities.has(coord):
		for ent_data in chunk_entities[coord]:
			if is_instance_valid(ent_data.node):
				result.append(ent_data.node)
	return result

func get_entities_in_radius(center: Vector3, radius: float) -> Array[Node]:
	var result = []
	var center_chunk = config.world_to_chunk_coord(center)
	var check_radius = int(ceil(radius / config.chunk_size_m)) + 1
	
	for dx in range(-check_radius, check_radius + 1):
		for dz in range(-check_radius, check_radius + 1):
			var coord = Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			if chunk_entities.has(coord):
				for ent_data in chunk_entities[coord]:
					if is_instance_valid(ent_data.node):
						if ent_data.node.global_position.distance_to(center) <= radius:
							result.append(ent_data.node)
	return result

func despawn_all_in_chunk(coord: Vector2i) -> void:
	if chunk_entities.has(coord):
		for ent_data in chunk_entities[coord]:
			if is_instance_valid(ent_data.node):
				ent_data.node.queue_free()
		chunk_entities.erase(coord)

func get_entity_count() -> int:
	var total = 0
	for coord in chunk_entities:
		total += chunk_entities[coord].size()
	return total

func get_chunk_entity_count(coord: Vector2i) -> int:
	return chunk_entities.get(coord, []).size()

func clear_all() -> void:
	for coord in chunk_entities:
		despawn_all_in_chunk(coord)
	chunk_spawns.clear()

func add_to_pool(template_id: String, node: Node) -> void:
	if not entity_pools.has(template_id):
		entity_pools[template_id] = []
	entity_pools[template_id].append(node)
	node.set_deferred("visible", false)
	node.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)

func get_from_pool(template_id: String) -> Node:
	if entity_pools.has(template_id) and entity_pools[template_id].size() > 0:
		var node = entity_pools[template_id].pop_back()
		node.set_deferred("visible", true)
		node.set_deferred("process_mode", Node.PROCESS_MODE_INHERIT)
		return node
	return null

func get_save_data() -> Dictionary:
	var spawns = {}
	for coord in chunk_spawns:
		spawns["%d,%d" % [coord.x, coord.y]] = []
		for sp in chunk_spawns[coord]:
			spawns["%d,%d" % [coord.x, coord.y]].append({
				"spawn_id": sp.spawn_id,
				"position": sp.position,
				"template": sp.entity_template,
				"last_spawn": sp.last_spawn_time
			})
	
	var entities = {}
	for coord in chunk_entities:
		entities["%d,%d" % [coord.x, coord.y]] = []
		for ent in chunk_entities[coord]:
			if is_instance_valid(ent.node):
				entities["%d,%d" % [coord.x, coord.y]].append({
					"entity_id": ent.entity_id,
					"template_id": ent.template_id,
					"position": ent.node.global_position,
					"spawn_time": ent.spawn_time
				})
	
	return {
		"spawns": spawns,
		"entities": entities
	}

func load_save_data(data: Dictionary) -> void:
	// Spawn points serão recriados
	// Entidades serão re-spawnadas baseado nos spawn points
	pass