extends Node
class_name VegetationSystem

## Sistema de Vegetação - Instanciamento massivo via MultiMeshInstance3D + Compute Culling
## Gera vegetação procedural por chunk baseada em bioma, heightmap, slope, moisture

signal chunk_populated(coord: Vector2i, instance_count: int)
signal chunk_cleared(coord: Vector2i)

var config: WorldConfig
var biome_manager: BiomeManager
var terrain_system: TerrainSystem

// Vegetação por chunk
var chunk_vegetation: Dictionary = {}  // coord -> VegetationChunkData

// MultiMesh templates por espécie (compartilhados)
var tree_multimeshes: Dictionary = {}      // species_id -> MultiMesh
var bush_multimeshes: Dictionary = {}
var grass_multimeshes: Dictionary = {}

// Compute shader para culling (Godot 4.3+ RenderingDevice)
var compute_culling_shader: RDShaderSPIRV = null
var compute_pipeline: RID = null
var compute_shader_version: int = 0

// Buffers para compute culling
var instance_buffer: RID = null
var visible_buffer: RID = null
var indirect_buffer: RID = null
var frustum_buffer: RID = null

// Configurações
@export var enable_compute_culling: bool = true
@export var max_instances_per_chunk: int = 50000
@export var grass_patch_size: float = 1.0
@export var lod_distances: Array[float] = [30.0, 80.0, 200.0, 500.0]

class VegetationChunkData:
	var coord: Vector2i
	var biome_id: int
	var tree_instances: Array[InstanceData] = []
	var bush_instances: Array[InstanceData] = []
	var grass_patches: Array[GrassPatchData] = []
	var multimesh_trees: MultiMesh = null
	var multimesh_bushes: MultiMesh = null
	var multimesh_grass: MultiMesh = null
	var aabb: AABB
	var instance_count: int = 0

class InstanceData:
	var transform: Transform3D
	var species_id: String
	var lod_level: int = 0
	var color_variation: Color = Color(1, 1, 1, 1)
	var wind_phase: float = 0.0

class GrassPatchData:
	var position: Vector3
	var rotation: float
	var scale: float
	var species_id: String
	var flower_variant: int = 0

static var instance: VegetationSystem = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()
	
	// Inicializar compute culling se disponível
	if enable_compute_culling and RenderingDevice.has_feature(RenderingDevice.FEATURE_COMPUTE_SHADER):
		_init_compute_culling()

func _init_compute_culling() -> void:
	// Carregar shader SPIRV compilado
	// compute_culling_shader = RDShaderSPIRV.load("res://assets/shaders/vegetation/culling.spv")
	// TODO: Implementar quando shader estiver pronto
	print("VegetationSystem: Compute culling disponível: ", RenderingDevice.has_feature(RenderingDevice.FEATURE_COMPUTE_SHADER))

func populate_chunk(coord: Vector2i, container: Node3D, chunk_data: TerrainSystem.ChunkData) -> void:
	if chunk_vegetation.has(coord):
		_clear_chunk_data(coord)
	
	var biome_id = chunk_data.biome_id
	var veg_config = biome_manager.get_vegetation_config(biome_id)
	
	if veg_config.is_empty():
		return
	
	var chunk_data_obj = VegetationChunkData.new()
	chunk_data_obj.coord = coord
	chunk_data_obj.biome_id = biome_id
	chunk_data_obj.aabb = chunk_data.bounds
	
	// Gerar instâncias baseadas em densidade e regras
	_generate_tree_instances(chunk_data_obj, chunk_data, veg_config)
	_generate_bush_instances(chunk_data_obj, chunk_data, veg_config)
	_generate_grass_patches(chunk_data_obj, chunk_data, veg_config)
	
	// Criar MultiMeshInstances
	_create_multimesh_instances(chunk_data_obj, container)
	
	chunk_vegetation[coord] = chunk_data_obj
	
	chunk_populated.emit(coord, chunk_data_obj.instance_count)
	print("Chunk vegetado: ", coord, " - ", chunk_data_obj.instance_count, " instâncias")

func _generate_tree_instances(chunk_data_obj: VegetationChunkData, terrain_data: TerrainSystem.ChunkData, veg_config: Dictionary) -> void:
	var tree_density = veg_config.get("tree_density", 0.005)
	var tree_species = veg_config.get("tree_species", [])
	var min_dist = veg_config.get("tree_min_distance", 8.0)
	var max_slope = veg_config.get("tree_max_slope", 0.5)
	
	if tree_species.is_empty() or tree_density <= 0:
		return
	
	var chunk_size = config.chunk_size_m
	var res = terrain_data.heightmap.get_width()
	var world_origin = Vector2(coord.x * chunk_size, coord.y * chunk_size)
	
	// Poisson Disk Sampling para distribuição natural
	var points = _poisson_disk_sampling(chunk_size, min_dist, tree_density * chunk_size * chunk_size)
	
	for point in points:
		var local_x = point.x
		var local_z = point.y
		
		// Sample heightmap
		var ux = local_x / chunk_size
		var uz = local_z / chunk_size
		var hx = int(clamp(ux * (res - 1), 0, res - 1))
		var hz = int(clamp(uz * (res - 1), 0, res - 1))
		
		var height = terrain_data.heightmap.get_pixel(hx, hz).r * config.terrain_height_scale
		var slope_map = _get_slope_at(terrain_data, ux, uz)
		
		// Filtrar por slope
		if slope_map > max_slope:
			continue
		
		// Filtrar bioma (água, etc.)
		if biome_manager.get_biome_config(biome_id).base_height < 0.2 and height < 50.0:
			continue
		
		// Escolher espécie
		var species = _pick_weighted_species(tree_species)
		if not species:
			continue
		
		// Randomização
		var rot_y = randf() * TAU
		var scale = lerp(species.min_scale, species.max_scale, randf())
		var wind_phase = randf() * TAU
		var color_var = Color(1, 1, 1, 1).lerp(Color(0.9, 0.95, 0.85, 1), randf() * 0.3)
		
		var transform = Transform3D(
			Vector3(scale, scale, scale).rotated(Vector3(0, 1, 0), rot_y),
			Vector3(local_x, height, local_z) + Vector3(world_origin.x, 0, world_origin.y)
		)
		
		var inst = InstanceData.new()
		inst.transform = transform
		inst.species_id = species.species_id
		inst.wind_phase = wind_phase
		inst.color_variation = color_var
		
		chunk_data_obj.tree_instances.append(inst)

func _generate_bush_instances(chunk_data_obj: VegetationChunkData, terrain_data: TerrainSystem.ChunkData, veg_config: Dictionary) -> void:
	var bush_density = veg_config.get("bush_density", 0.05)
	var bush_species = veg_config.get("bush_species", [])
	var min_dist = veg_config.get("bush_min_distance", 2.0)
	var max_slope = veg_config.get("bush_max_slope", 0.7)
	
	if bush_species.is_empty() or bush_density <= 0:
		return
	
	var chunk_size = config.chunk_size_m
	var res = terrain_data.heightmap.get_width()
	var world_origin = Vector2(coord.x * chunk_size, coord.y * chunk_size)
	
	var points = _poisson_disk_sampling(chunk_size, min_dist, bush_density * chunk_size * chunk_size)
	
	for point in points:
		var local_x = point.x
		var local_z = point.y
		
		var ux = local_x / chunk_size
		var uz = local_z / chunk_size
		var hx = int(clamp(ux * (res - 1), 0, res - 1))
		var hz = int(clamp(uz * (res - 1), 0, res - 1))
		
		var height = terrain_data.heightmap.get_pixel(hx, hz).r * config.terrain_height_scale
		var slope_map = _get_slope_at(terrain_data, ux, uz)
		
		if slope_map > max_slope:
			continue
		
		var species = _pick_weighted_species(bush_species)
		if not species:
			continue
		
		var rot_y = randf() * TAU
		var scale = lerp(species.min_scale, species.max_scale, randf())
		var color_var = Color(1, 1, 1, 1).lerp(Color(0.85, 0.9, 0.8, 1), randf() * 0.4)
		
		var transform = Transform3D(
			Vector3(scale, scale, scale).rotated(Vector3(0, 1, 0), rot_y),
			Vector3(local_x, height, local_z) + Vector3(world_origin.x, 0, world_origin.y)
		)
		
		var inst = InstanceData.new()
		inst.transform = transform
		inst.species_id = species.species_id
		inst.color_variation = color_var
		
		chunk_data_obj.bush_instances.append(inst)

func _generate_grass_patches(chunk_data_obj: VegetationChunkData, terrain_data: TerrainSystem.ChunkData, veg_config: Dictionary) -> void:
	var grass_density = veg_config.get("grass_density", 2.0)
	var grass_species = veg_config.get("grass_species", [])
	var patch_size = veg_config.get("grass_patch_size", 0.5)
	
	if grass_species.is_empty() or grass_density <= 0:
		return
	
	var chunk_size = config.chunk_size_m
	var res = terrain_data.heightmap.get_width()
	var world_origin = Vector2(coord.x * chunk_size, coord.y * chunk_size)
	
	// Grid-based para grama (mais eficiente)
	var grid_size = patch_size * 2.0
	var patches_per_side = int(chunk_size / grid_size)
	var target_patches = int(grass_density * chunk_size * chunk_size / (patch_size * patch_size))
	
	var created = 0
	for gz in range(patches_per_side):
		for gx in range(patches_per_side):
			if created >= target_patches:
				break
			
			// Jitter
			var local_x = (gx + randf() * 0.5) * grid_size
			var local_z = (gz + randf() * 0.5) * grid_size
			
			var ux = local_x / chunk_size
			var uz = local_z / chunk_size
			var hx = int(clamp(ux * (res - 1), 0, res - 1))
			var hz = int(clamp(uz * (res - 1), 0, res - 1))
			
			var height = terrain_data.heightmap.get_pixel(hx, hz).r * config.terrain_height_scale
			var slope_map = _get_slope_at(terrain_data, ux, uz)
			
			// Grama cresce em slopes suaves
			if slope_map > 0.6:
				continue
			
			var species = _pick_weighted_species(grass_species)
			if not species:
				continue
			
			var patch = GrassPatchData.new()
			patch.position = Vector3(local_x, height, local_z) + Vector3(world_origin.x, 0, world_origin.y)
			patch.rotation = randf() * TAU
			patch.scale = lerp(0.8, 1.2, randf())
			patch.species_id = species.species_id
			patch.flower_variant = randi() % 4
			
			chunk_data_obj.grass_patches.append(patch)
			created += 1

func _poisson_disk_sampling(area_size: float, min_dist: float, target_count: int) -> Array[Vector2]:
	var cell_size = min_dist / sqrt(2.0)
	var grid_w = int(ceil(area_size / cell_size))
	var grid_h = int(ceil(area_size / cell_size))
	var grid: Array[Vector2] = []
	grid.resize(grid_w * grid_h)
	for i in grid.size(): grid[i] = Vector2(-1, -1)
	
	var active: Array[Vector2] = []
	var points: Array[Vector2] = []
	
	// Primeiro ponto aleatório
	var first = Vector2(randf() * area_size, randf() * area_size)
	active.append(first)
	points.append(first)
	grid[int(first.x / cell_size) * grid_h + int(first.y / cell_size)] = first
	
	var attempts = 30
	while active.size() > 0 and points.size() < target_count:
		var idx = randi() % active.size()
		var base = active[idx]
		var found = false
		
		for a in range(attempts):
			var angle = randf() * TAU
			var r = min_dist + randf() * min_dist
			var candidate = base + Vector2(cos(angle), sin(angle)) * r
			
			if candidate.x < 0 or candidate.x >= area_size or candidate.y < 0 or candidate.y >= area_size:
				continue
			
			var gx = int(candidate.x / cell_size)
			var gy = int(candidate.y / cell_size)
			var too_close = false
			
			for ox in range(-1, 2):
				for oy in range(-1, 2):
					var nx = gx + ox
					var ny = gy + oy
					if nx >= 0 and nx < grid_w and ny >= 0 and ny < grid_h:
						var neighbor = grid[nx * grid_h + ny]
						if neighbor != Vector2(-1, -1):
							if candidate.distance_to(neighbor) < min_dist:
								too_close = true
								break
				if too_close: break
			
			if not too_close:
				active.append(candidate)
				points.append(candidate)
				grid[gx * grid_h + gy] = candidate
				found = true
				break
		
		if not found:
			active.remove_at(idx)
	
	return points

func _get_slope_at(terrain_data: TerrainSystem.ChunkData, ux: float, uz: float) -> float:
	var res = terrain_data.heightmap.get_width()
	var x = ux * (res - 1)
	var z = uz * (res - 1)
	
	var x0 = int(floor(x))
	var z0 = int(floor(z))
	var x1 = min(x0 + 1, res - 1)
	var z1 = min(z0 + 1, res - 1)
	
	var fx = x - x0
	var fz = z - z0
	
	var h00 = terrain_data.heightmap.get_pixel(x0, z0).r
	var h10 = terrain_data.heightmap.get_pixel(x1, z0).r
	var h01 = terrain_data.heightmap.get_pixel(x0, z1).r
	var h11 = terrain_data.heightmap.get_pixel(x1, z1).r
	
	var hx = lerp(h00, h10, fx)
	var hz = lerp(h01, h11, fx)
	var h = lerp(hx, hz, fz)
	
	// Aproximação de slope via derivadas
	var dx = (h10 - h00) * config.terrain_height_scale
	var dz = (h01 - h00) * config.terrain_height_scale
	
	return sqrt(dx*dx + dz*dz)

func _pick_weighted_species(species_array: Array) -> Variant:
	if species_array.is_empty():
		return null
	
	var total_weight = 0.0
	for s in species_array:
		total_weight += s.density if s else 1.0
	
	if total_weight <= 0:
		return species_array[0]
	
	var pick = randf() * total_weight
	var accum = 0.0
	
	for s in species_array:
		if not s:
			continue
		accum += s.density
		if pick <= accum:
			return s
	
	return species_array[0]

func _create_multimesh_instances(chunk_data_obj: VegetationChunkData, container: Node3D) -> void:
	// Árvores
	if chunk_data_obj.tree_instances.size() > 0:
		var mm = _create_or_get_multimesh("tree", chunk_data_obj.tree_instances[0].species_id, chunk_data_obj.tree_instances.size())
		_fill_multimesh(mm, chunk_data_obj.tree_instances)
		chunk_data_obj.multimesh_trees = mm
		
		var mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.name = "Trees"
		container.add_child(mi)
		chunk_data_obj.instance_count += chunk_data_obj.tree_instances.size()
	
	// Arbustos
	if chunk_data_obj.bush_instances.size() > 0:
		var mm = _create_or_get_multimesh("bush", chunk_data_obj.bush_instances[0].species_id, chunk_data_obj.bush_instances.size())
		_fill_multimesh(mm, chunk_data_obj.bush_instances)
		chunk_data_obj.multimesh_bushes = mm
		
		var mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.name = "Bushes"
		container.add_child(mi)
		chunk_data_obj.instance_count += chunk_data_obj.bush_instances.size()
	
	// Grama (usa MultiMesh com transform 2D-like)
	if chunk_data_obj.grass_patches.size() > 0:
		var mm = _create_grass_multimesh(chunk_data_obj.grass_patches[0].species_id, chunk_data_obj.grass_patches.size())
		_fill_grass_multimesh(mm, chunk_data_obj.grass_patches)
		chunk_data_obj.multimesh_grass = mm
		
		var mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.name = "Grass"
		container.add_child(mi)
		chunk_data_obj.instance_count += chunk_data_obj.grass_patches.size()

func _create_or_get_multimesh(type: String, species_id: String, count: int) -> MultiMesh:
	var key = "%s_%s" % [type, species_id]
	var dict = tree_multimeshes if type == "tree" else bush_multimeshes
	
	if dict.has(key):
		var mm = dict[key]
		if mm.instance_count >= count:
			return mm
	
	// Criar novo com capacidade extra
	var capacity = max(count * 2, 1024)
	capacity = min(capacity, max_instances_per_chunk)
	
	var mm = MultiMesh.new()
	mm.instance_count = 0  // Será setado no _fill
	mm.visible_instance_count = capacity
	mm.use_colors = true
	mm.use_custom_data = true  // Para wind phase, LOD, etc.
	mm.transform_format = MultiMesh.TRANSFORM_3D
	
	// Mesh será setado externamente via species data
	// Por enquanto, placeholder
	
	dict[key] = mm
	return mm

func _create_grass_multimesh(species_id: String, count: int) -> MultiMesh:
	var key = "grass_%s" % [species_id]
	
	if grass_multimeshes.has(key):
		var mm = grass_multimeshes[key]
		if mm.visible_instance_count >= count:
			return mm
	
	var capacity = max(count * 2, 4096)
	capacity = min(capacity, max_instances_per_chunk)
	
	var mm = MultiMesh.new()
	mm.instance_count = 0
	mm.visible_instance_count = capacity
	mm.use_colors = true
	mm.use_custom_data = true
	mm.transform_format = MultiMesh.TRANSFORM_3D
	
	grass_multimeshes[key] = mm
	return mm

func _fill_multimesh(multimesh: MultiMesh, instances: Array[InstanceData]) -> void:
	var count = instances.size()
	multimesh.instance_count = count
	multimesh.visible_instance_count = count
	
	for i in range(count):
		var inst = instances[i]
		multimesh.set_instance_transform(i, inst.transform)
		multimesh.set_instance_color(i, inst.color_variation)
		// Custom data: x=wind_phase, y=lod_level, z=species_hash, w=reserved
		multimesh.set_instance_custom_data(i, Vector4(inst.wind_phase, inst.lod_level, hash(inst.species_id), 0.0))

func _fill_grass_multimesh(multimesh: MultiMesh, patches: Array[GrassPatchData]) -> void:
	var count = patches.size()
	multimesh.instance_count = count
	multimesh.visible_instance_count = count
	
	for i in range(count):
		var patch = patches[i]
		var transform = Transform3D(
			Basis().rotated(Vector3(0, 1, 0), patch.rotation).scaled(Vector3(patch.scale, patch.scale, patch.scale)),
			patch.position
		)
		multimesh.set_instance_transform(i, transform)
		multimesh.set_instance_color(i, Color(1, 1, 1, 1))
		// Custom data: x=rotation, y=scale, z=flower_variant, w=species_hash
		multimesh.set_instance_custom_data(i, Vector4(patch.rotation, patch.scale, patch.flower_variant, hash(patch.species_id)))

func clear_chunk(coord: Vector2i) -> void:
	if chunk_vegetation.has(coord):
		_clear_chunk_data(coord)
		chunk_cleared.emit(coord)

func _clear_chunk_data(coord: Vector2i) -> void:
	var data = chunk_vegetation[coord]
	
	// MultiMeshes são filhos do container, serão limpos quando container for freed
	// Mas podemos resetar contagem
	if data.multimesh_trees:
		data.multimesh_trees.instance_count = 0
	if data.multimesh_bushes:
		data.multimesh_bushes.instance_count = 0
	if data.multimesh_grass:
		data.multimesh_grass.instance_count = 0
	
	chunk_vegetation.erase(coord)

func update_lod(camera_pos: Vector3) -> void:
	for coord in chunk_vegetation:
		var data = chunk_vegetation[coord]
		var center = config.get_chunk_center(coord)
		var dist = camera_pos.distance_to(center)
		
		// Determinar LOD level
		var lod = 0
		for i in range(lod_distances.size()):
			if dist > lod_distances[i]:
				lod = i + 1
		
		// Atualizar visible_instance_count baseado no LOD
		// LOD0: full, LOD1: 50%, LOD2: 25%, LOD3: 0% (billboard only)
		var ratios = [1.0, 0.5, 0.25, 0.0]
		var ratio = ratios[min(lod, ratios.size() - 1)]
		
		if data.multimesh_trees:
			data.multimesh_trees.visible_instance_count = int(data.tree_instances.size() * ratio)
		if data.multimesh_bushes:
			data.multimesh_bushes.visible_instance_count = int(data.bush_instances.size() * ratio)
		if data.multimesh_grass:
			data.multimesh_grass.visible_instance_count = int(data.grass_patches.size() * ratio)

func update_shader_time(time: float) -> void:
	// Atualizar shader parameter 'time' em todos os materials de vegetação
	// Implementado quando shaders de vegetação estiverem prontos
	pass

func update_wind(wind_direction: Vector2, wind_speed: float, wind_strength: float) -> void:
	// Atualizar parâmetros de vento nos shaders
	pass

func get_total_instance_count() -> int:
	var total = 0
	for coord in chunk_vegetation:
		total += chunk_vegetation[coord].instance_count
	return total

func get_chunk_instance_count(coord: Vector2i) -> int:
	return chunk_vegetation.get(coord, VegetationChunkData.new()).instance_count

// ==================== UTILITY ====================

func hash(str: String) -> int:
	var h = 0
	for c in str:
		h = (h * 31 + ord(c)) & 0xFFFFFFFF
	return h

// ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	var chunks = {}
	for coord in chunk_vegetation:
		var data = chunk_vegetation[coord]
		chunks["%d,%d" % [coord.x, coord.y]] = {
			"biome_id": data.biome_id,
			"instance_count": data.instance_count
		}
	return {"chunks": chunks}

func load_save_data(data: Dictionary) -> void:
	// Vegetação é regenerada proceduralmente
	pass