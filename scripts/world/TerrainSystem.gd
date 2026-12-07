extends Node
class_name TerrainSystem

## Sistema de Terreno - Gera heightmap, splatmap, normalmap e mesh por chunk
## Usa macro heightmap global + detalhe procedural por chunk

signal chunk_generated(coord: Vector2i, chunk_data: ChunkData)
chunk_generation_failed(coord: Vector2i, error: String)

var config: WorldConfig
var biome_manager: BiomeManager
var macro_heightmap: Image = null
var biome_map: Image = null
var noise: FastNoiseLite
var chunk_cache: Dictionary = {}  # Vector2i -> ChunkData
var generation_queue: Array[Vector2i] = []
var is_generating: bool = false

# Constantes
const CHUNK_STATE_EMPTY = 0
const CHUNK_STATE_GENERATING = 1
const CHUNK_STATE_GENERATED = 2
const CHUNK_STATE_MESH_BUILT = 3

class ChunkData:
	var coord: Vector2i
	var bounds: AABB
	var heightmap: Image              # 512x512 R16F
	var splatmap: Image               # 512x512 RGBA8
	var normalmap: Image              # 512x512 RG8
	var collision_heightfield: PackedFloat32Array  # Para HeightfieldCollision3D
	var biome_id: int                 # Bioma dominante
	var biome_blend: Array[float]     # Blend dos 4 biomas mais próximos
	var mesh_lod0: ArrayMesh
	var mesh_lod1: ArrayMesh
	var mesh_lod2: ArrayMesh
	var state: int = CHUNK_STATE_EMPTY
	var generation_time: float = 0.0
	var vertex_count: int = 0

func _ready() -> void:
	config = WorldConfig.load("res://config/world_config.tres")
	biome_manager = BiomeManager.get_instance()
	
	# Inicializar noise
	noise = FastNoiseLite.new()
	noise.seed = config.world_seed
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 6
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	
	# Carregar ou gerar macro heightmap
	_load_or_generate_macro_heightmap()
	_load_or_generate_biome_map()
	
	# Iniciar thread de geração
	_start_generation_thread()

func _load_or_generate_macro_heightmap() -> void:
	var path = config.macro_heightmap_path
	if ResourceLoader.exists(path + ".tres"):
		macro_heightmap = Image.load_from_file(path)
		print("Macro heightmap carregado: ", macro_heightmap.get_size())
	else:
		print("Gerando macro heightmap procedural...")
		macro_heightmap = _generate_macro_heightmap_procedural()
		# Salvar para próximo uso
		var dir = path.get_base_dir()
		DirAccess.make_dir_recursive_absolute(dir)
		macro_heightmap.save_exr(path)
		print("Macro heightmap salvo em: ", path)

func _load_or_generate_biome_map() -> void:
	var path = config.biome_map_path
	if ResourceLoader.exists(path + ".tres"):
		biome_map = Image.load_from_file(path)
		print("Biome map carregado: ", biome_map.get_size())
	else:
		print("Gerando biome map procedural...")
		biome_map = _generate_biome_map_procedural()
		var dir = path.get_base_dir()
		DirAccess.make_dir_recursive_absolute(dir)
		biome_map.save_png(path)
		print("Biome map salvo em: ", path)

func _start_generation_thread() -> void:
	# Worker thread para geração assíncrona de chunks
	var thread = WorkerThreadPool.add_task(_generation_worker.bind())
	print("TerrainSystem: Generation worker iniciado")

func _generation_worker() -> void:
	while true:
		if generation_queue.is_empty():
			OS.delay_msec(50)
			continue
		
		var coord = generation_queue.pop_front()
		if chunk_cache.has(coord) and chunk_cache[coord].state >= CHUNK_STATE_GENERATED:
			continue
		
		_generate_chunk_data(coord)
		
		# Mesh building deve ser na main thread (RenderingServer)
		call_deferred("_build_chunk_mesh_main_thread", coord)

func request_chunk(coord: Vector2i, priority: bool = false) -> void:
	if chunk_cache.has(coord):
		var data = chunk_cache[coord]
		if data.state >= CHUNK_STATE_GENERATED:
			return
	
	if priority:
		generation_queue.push_front(coord)
	else:
		generation_queue.append(coord)

func cancel_chunk(coord: Vector2i) -> void:
	generation_queue.erase(coord)
	if chunk_cache.has(coord):
		chunk_cache.erase(coord)

func get_chunk_data(coord: Vector2i) -> ChunkData:
	return chunk_cache.get(coord)

func has_chunk(coord: Vector2i) -> bool:
	return chunk_cache.has(coord) and chunk_cache[coord].state >= CHUNK_STATE_GENERATED

func get_loaded_chunks() -> Array[Vector2i]:
	var result = []
	for coord in chunk_cache:
		if chunk_cache[coord].state >= CHUNK_STATE_GENERATED:
			result.append(coord)
	return result

# ==================== MACRO HEIGHTMAP GENERATION ====================

func _generate_macro_heightmap_procedural() -> Image:
	var size = config.macro_heightmap_size
	var img = Image.create(size, size, false, Image.FORMAT_R16F)
	
	var continent_noise = FastNoiseLite.new()
	continent_noise.seed = config.world_seed + 1000
	continent_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	continent_noise.fractal_octaves = 4
	continent_noise.frequency = config.continent_scale
	
	var mountain_noise = FastNoiseLite.new()
	mountain_noise.seed = config.world_seed + 2000
	mountain_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	mountain_noise.fractal_octaves = 6
	mountain_noise.frequency = config.mountain_scale
	
	var river_noise = FastNoiseLite.new()
	river_noise.seed = config.world_seed + 3000
	river_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	river_noise.frequency = 0.0005
	
	for x in range(size):
		for z in range(size):
			var wx = x * 30.0  # 30m per pixel at macro scale
			var wz = z * 30.0
			
			var continent = continent_noise.get_noise_2d(wx, wz)
			var mountain = mountain_noise.get_noise_2d(wx, wz)
			var river = river_noise.get_noise_2d(wx, wz)
			
			# Normalizar
			continent = (continent + 1.0) * 0.5
			mountain = (mountain + 1.0) * 0.5
			river = (river + 1.0) * 0.5
			
			# Combinar: continentes definem terra/água, montanhas adicionam elevação
			var height = continent
			
			# Áreas oceânicas (continente baixo)
			if continent < 0.35:
				height = continent * 0.2  # Fundo do mar raso
			else:
				# Terra: adicionar montanhas
				height = 0.35 + (continent - 0.35) * 0.65
				height += mountain * 0.4 * (continent - 0.35) / 0.65
			
			# Rios escavam o terreno
			if continent > 0.35 and river < 0.02:
				height *= 0.7
			
			img.set_pixel(x, z, Color(height, height, height, 1.0))
	
	# Erosão hidráulica simples
	img = _apply_hydraulic_erosion(img, config.erosion_iterations)
	
	return img

func _apply_hydraulic_erosion(img: Image, iterations: int) -> Image:
	var size = img.get_width()
	var result = img.duplicate()
	
	for iter in range(iterations):
		var new_img = Image.create(size, size, false, Image.FORMAT_R16F)
		
		for x in range(1, size - 1):
			for z in range(1, size - 1):
				var h = img.get_pixel(x, z).r
				var sum = 0.0
				var count = 0
				
				# Vizinhos 4-conectados
				for dx, dz in [(1,0), (-1,0), (0,1), (0,-1)]:
					var nh = img.get_pixel(x + dx, z + dz).r
					if nh < h:
						sum += nh
						count += 1
				
				if count > 0:
					var avg_lower = sum / count
					// Erosão: altura move em direção à média dos vizinhos mais baixos
					var erosion = (h - avg_lower) * 0.1
					new_img.set_pixel(x, z, Color(h - erosion, h - erosion, h - erosion, 1.0))
				else:
					new_img.set_pixel(x, z, img.get_pixel(x, z))
		
		img = new_img
	
	return img

func _generate_biome_map_procedural() -> Image:
	var size = config.macro_heightmap_size
	var img = Image.create(size, size, false, Image.FORMAT_R8)
	
	var biome_noise = FastNoiseLite.new()
	biome_noise.seed = config.world_seed + 4000
	biome_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	biome_noise.cellular_return_type = FastNoiseLite.CELLULAR_DISTANCE2DIV
	biome_noise.frequency = 0.00005
	
	# Biomas: 0=Asmeridios, 1=Elysiania, 2=Eldros, 3=Oritio, 4=Ragnar, 5=Samodyr
	var biome_centers = {
		0: Vector2(size * 0.4, size * 0.4),    # Asmeridios - centro
		1: Vector2(size * 0.2, size * 0.2),    # Elysiania - NW
		2: Vector2(size * 0.8, size * 0.2),    # Eldros - NE
		3: Vector2(size * 0.2, size * 0.8),    # Oritio - SW
		4: Vector2(size * 0.8, size * 0.8),    # Ragnar - SE
		5: Vector2(size * 0.5, size * 0.6),    # Samodyr - centro-leste
	}
	
	for x in range(size):
		for z in range(size):
			var wx = float(x)
			var wz = float(z)
			
			# Sample macro heightmap para saber se é oceano
			var macro_h = macro_heightmap.get_pixel(x, z).r
			
			if macro_h < 0.35:
				img.set_pixel(x, z, Color(255, 255, 255, 255)) # Oceano = 255 (special)
				continue
			
			# Encontrar bioma mais próximo (Voronoi com ruído)
			var best_biome = 0
			var best_dist = 1e9
			
			for biome_id in biome_centers:
				var center = biome_centers[biome_id]
				var dx = wx - center.x
				var dz = wz - center.y
				var dist = sqrt(dx*dx + dz*dz)
				
				// Adicionar ruído para fronteiras naturais
				var noise_val = biome_noise.get_noise_2d(wx, wz) * 5000.0
				dist += noise_val
				
				if dist < best_dist:
					best_dist = dist
					best_biome = biome_id
			
			img.set_pixel(x, z, Color(best_biome, best_biome, best_biome, 255))
	
	return img

# ==================== CHUNK GENERATION ====================

func _generate_chunk_data(coord: Vector2i) -> ChunkData:
	var start_time = Time.get_ticks_msec() / 1000.0
	
	var data = ChunkData.new()
	data.coord = coord
	data.bounds = config.get_chunk_bounds(coord)
	data.state = CHUNK_STATE_GENERATING
	data.generation_time = 0.0
	
	chunk_cache[coord] = data
	
	# 1. Sample macro heightmap para este chunk
	data.heightmap = _sample_macro_heightmap_for_chunk(coord)
	
	# 2. Adicionar detalhe procedural (ruído de alta frequência)
	_add_procedural_detail(data.heightmap, coord)
	
	# 3. Determinar bioma dominante e blend
	var biome_result = _determine_biome_for_chunk(coord)
	data.biome_id = biome_result.dominant
	data.biome_blend = biome_result.blend_weights
	
	# 4. Gerar splatmap baseado em bioma, inclinação, altura, umidade
	data.splatmap = _generate_splatmap(data.heightmap, data.biome_id, data.biome_blend, coord)
	
	# 5. Gerar normalmap do heightmap
	data.normalmap = _generate_normalmap(data.heightmap)
	
	# 6. Build collision heightfield (subsampled para performance)
	data.collision_heightfield = _build_collision_heightfield(data.heightmap)
	
	data.state = CHUNK_STATE_GENERATED
	data.generation_time = Time.get_ticks_msec() / 1000.0 - start_time
	
	chunk_generated.emit(coord, data)
	return data

func _sample_macro_heightmap_for_chunk(coord: Vector2i) -> Image:
	var res = config.chunk_resolution
	var img = Image.create(res, res, false, Image.FORMAT_R16F)
	
	var macro_size = config.macro_heightmap_size
	var chunk_world_size = config.chunk_size_m
	var macro_m_per_px = (macro_size * 30.0) / macro_size  # 30m per macro pixel
	
	// Centro do chunk em coordenadas macro
	var center_x = (coord.x + 0.5) * chunk_world_size
	var center_z = (coord.y + 0.5) * chunk_world_size
	
	var start_macro_x = (center_x - chunk_world_size * 0.5) / 30.0
	var start_macro_z = (center_z - chunk_world_size * 0.5) / 30.0
	
	for x in range(res):
		for z in range(res):
			var macro_x = start_macro_x + (float(x) / res) * (chunk_world_size / 30.0)
			var macro_z = start_macro_z + (float(z) / res) * (chunk_world_size / 30.0)
			
			// Bilinear sampling
			var h = _sample_macro_bilinear(macro_x, macro_z)
			img.set_pixel(x, z, Color(h, h, h, 1.0))
	
	return img

func _sample_macro_bilinear(x: float, z: float) -> float:
	var size = macro_heightmap.get_width()
	var ix = int(clamp(floor(x), 0, size - 2))
	var iz = int(clamp(floor(z), 0, size - 2))
	var fx = x - ix
	var fz = z - iz
	
	var h00 = macro_heightmap.get_pixel(ix, iz).r
	var h10 = macro_heightmap.get_pixel(ix + 1, iz).r
	var h01 = macro_heightmap.get_pixel(ix, iz + 1).r
	var h11 = macro_heightmap.get_pixel(ix + 1, iz + 1).r
	
	var h0 = lerp(h00, h10, fx)
	var h1 = lerp(h01, h11, fx)
	return lerp(h0, h1, fz)

func _add_procedural_detail(heightmap: Image, coord: Vector2i) -> void:
	var res = heightmap.get_width()
	
	// Noise de detalhe (alta frequência)
	var detail_noise = FastNoiseLite.new()
	detail_noise.seed = config.world_seed + 5000 + hash(coord)
	detail_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	detail_noise.frequency = 0.02  // ~50m wavelength
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 4
	
	// Noise de micro-detalhe
	var micro_noise = FastNoiseLite.new()
	micro_noise.seed = config.world_seed + 6000 + hash(coord)
	micro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	micro_noise.frequency = 0.1   // ~10m wavelength
	
	// Noise de erosão local
	var erosion_noise = FastNoiseLite.new()
	erosion_noise.seed = config.world_seed + 7000 + hash(coord)
	erosion_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	erosion_noise.frequency = 0.05
	
	for x in range(res):
		for z in range(res):
			var wx = coord.x * config.chunk_size_m + x
			var wz = coord.y * config.chunk_size_m + z
			
			var base_h = heightmap.get_pixel(x, z).r
			
			// Detalhe principal
			var detail = detail_noise.get_noise_2d(wx, wz) * 0.05
			
			// Micro-detalhe
			var micro = micro_noise.get_noise_2d(wx * 2.0, wz * 2.0) * 0.01
			
			// Erosão local (cria vales/ridges)
			var erosion = erosion_noise.get_noise_2d(wx, wz) * 0.02
			
			// Combinar
			var final_h = base_h + detail + micro + erosion
			
			// Cliffs: se inclinação muito alta, achatar topo
			if x > 0 and x < res - 1 and z > 0 and z < res - 1:
				var dx = heightmap.get_pixel(x + 1, z).r - heightmap.get_pixel(x - 1, z).r
				var dz = heightmap.get_pixel(x, z + 1).r - heightmap.get_pixel(x, z - 1).r
				var slope = sqrt(dx*dx + dz*dz) * 0.5
				if slope > 0.5:
					final_h = lerp(final_h, base_h, (slope - 0.5) * 2.0)
			
			heightmap.set_pixel(x, z, Color(clamp(final_h, 0.0, 1.0), 0, 0, 1.0))

func _determine_biome_for_chunk(coord: Vector2i) -> Dictionary:
	var res = config.macro_heightmap_size
	var chunk_world_size = config.chunk_size_m
	
	// Centro do chunk em coordenadas macro
	var center_x = ((coord.x + 0.5) * chunk_world_size) / 30.0
	var center_z = ((coord.y + 0.5) * chunk_world_size) / 30.0
	
	// Sample 3x3 area do biome map
	var biome_counts: Dictionary = {}
	var total_samples = 0
	
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var sx = int(clamp(center_x + dx * (chunk_world_size / 30.0 * 0.5), 0, res - 1))
			var sz = int(clamp(center_z + dz * (chunk_world_size / 30.0 * 0.5), 0, res - 1))
			var biome = int(biome_map.get_pixel(sx, sz).r)
			
			if biome == 255: // Oceano
				continue
				
			biome_counts[biome] = biome_counts.get(biome, 0) + 1
			total_samples += 1
	
	if total_samples == 0:
		return {"dominant": 0, "blend_weights": [1.0, 0.0, 0.0, 0.0]}
	
	// Encontrar top 4 biomas
	var sorted_biomes = biome_counts.keys()
	sorted_biomes.sort_custom(func(a, b): return biome_counts[b] - biome_counts[a])
	
	var blend_weights = [0.0, 0.0, 0.0, 0.0]
	var dominant = sorted_biomes[0]
	
	for i in range(min(4, sorted_biomes.size())):
		var b = sorted_biomes[i]
		blend_weights[i] = biome_counts[b] / total_samples
	
	// Normalizar
	var sum = 0.0
	for w in blend_weights: sum += w
	if sum > 0:
		for i in range(4): blend_weights[i] /= sum
	
	return {"dominant": dominant, "blend_weights": blend_weights}

func _generate_splatmap(heightmap: Image, dominant_biome: int, biome_blend: Array[float], coord: Vector2i) -> Image:
	var res = heightmap.get_width()
	var img = Image.create(res, res, false, Image.FORMAT_RGBA8)
	
	var biome_config = biome_manager.get_biome_config(dominant_biome)
	if not biome_config:
		biome_config = biome_manager.get_biome_config(0)
	
	// Calcular inclinação (slope) do heightmap
	var slope_map = _calculate_slope_map(heightmap)
	
	// Calcular umidade (baseado em proximidade a água/rios + noise)
	var moisture_map = _calculate_moisture_map(heightmap, coord)
	
	for x in range(res):
		for z in range(res):
			var h = heightmap.get_pixel(x, z).r
			var slope = slope_map.get_pixel(x, z).r
			var moisture = moisture_map.get_pixel(x, z).r
			
			// Normalizar altura (0-1 no chunk)
			var h_norm = h
			
			// 4 layers: Base, Slope, Height, Moisture/Detail
			var w0 = 1.0  // Base layer
			var w1 = smoothstep(biome_config.slope_blend_min, biome_config.slope_blend_max, slope)
			var w2 = smoothstep(biome_config.height_blend_min, biome_config.height_blend_max, h_norm)
			var w3 = smoothstep(biome_config.moisture_blend_min, biome_config.moisture_blend_max, moisture)
			
			// Se bioma blend tem múltiplos biomas, interpolar weights
			if biome_blend[1] > 0.01:
				// Blend com segundo bioma mais forte
				var bc2 = biome_manager.get_biome_config_from_blend_index(1, biome_blend)
				if bc2:
					w1 = lerp(w1, smoothstep(bc2.slope_blend_min, bc2.slope_blend_max, slope), biome_blend[1])
					w2 = lerp(w2, smoothstep(bc2.height_blend_min, bc2.height_blend_max, h_norm), biome_blend[1])
					w3 = lerp(w3, smoothstep(bc2.moisture_blend_min, bc2.moisture_blend_max, moisture), biome_blend[1])
			
			// Normalizar weights
			var sum = w0 + w1 + w2 + w3
			if sum > 0:
				w0 /= sum; w1 /= sum; w2 /= sum; w3 /= sum
			
			img.set_pixel(x, z, Color(w0, w1, w2, w3))
	
	return img

func _calculate_slope_map(heightmap: Image) -> Image:
	var res = heightmap.get_width()
	var img = Image.create(res, res, false, Image.FORMAT_R8)
	
	for x in range(res):
		for z in range(res):
			var h_center = heightmap.get_pixel(x, z).r
			
			var h_xp = (x < res - 1) ? heightmap.get_pixel(x + 1, z).r : h_center
			var h_xm = (x > 0) ? heightmap.get_pixel(x - 1, z).r : h_center
			var h_zp = (z < res - 1) ? heightmap.get_pixel(x, z + 1).r : h_center
			var h_zm = (z > 0) ? heightmap.get_pixel(x, z - 1).r : h_center
			
			var dx = (h_xp - h_xm) * 0.5
			var dz = (h_zp - h_zm) * 0.5
			var slope = sqrt(dx*dx + dz*dz) * config.terrain_height_scale
			
			img.set_pixel(x, z, Color(clamp(slope, 0.0, 1.0), 0, 0, 255))
	
	return img

func _calculate_moisture_map(heightmap: Image, coord: Vector2i) -> Image:
	var res = heightmap.get_width()
	var img = Image.create(res, res, false, Image.FORMAT_R8)
	
	var moisture_noise = FastNoiseLite.new()
	moisture_noise.seed = config.world_seed + 8000 + hash(coord)
	moisture_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	moisture_noise.frequency = 0.005
	moisture_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	moisture_noise.fractal_octaves = 3
	
	for x in range(res):
		for z in range(res):
			var wx = coord.x * config.chunk_size_m + x
			var wz = coord.y * config.chunk_size_m + z
			
			var base_moisture = moisture_noise.get_noise_2d(wx, wz) * 0.5 + 0.5
			
			// Áreas baixas = mais úmidas
			var h = heightmap.get_pixel(x, z).r
			if h < 0.4:
				base_moisture += (0.4 - h) * 0.5
			
			img.set_pixel(x, z, Color(clamp(base_moisture, 0.0, 1.0), 0, 0, 255))
	
	return img

func _generate_normalmap(heightmap: Image) -> Image:
	var res = heightmap.get_width()
	var img = Image.create(res, res, false, Image.FORMAT_RG8)
	var scale = config.terrain_height_scale / res
	
	for x in range(res):
		for z in range(res):
			var h_center = heightmap.get_pixel(x, z).r
			
			var h_l = (x > 0) ? heightmap.get_pixel(x - 1, z).r : h_center
			var h_r = (x < res - 1) ? heightmap.get_pixel(x + 1, z).r : h_center
			var h_d = (z > 0) ? heightmap.get_pixel(x, z - 1).r : h_center
			var h_u = (z < res - 1) ? heightmap.get_pixel(x, z + 1).r : h_center
			
			var dx = (h_l - h_r) * scale
			var dz = (h_d - h_u) * scale
			
			var normal = Vector3(-dx, 1.0, -dz).normalized()
			
			// Pack em RG (normal.x, normal.z), normal.y reconstruída no shader
			img.set_pixel(x, z, Color(normal.x * 0.5 + 0.5, normal.z * 0.5 + 0.5, 0, 255))
	
	return img

func _build_collision_heightfield(heightmap: Image) -> PackedFloat32Array:
	var res = heightmap.get_width()
	var collision_res = 128  // Subsample para collision (4x menor)
	var step = res / collision_res
	var arr = PackedFloat32Array()
	arr.resize(collision_res * collision_res)
	
	for cz in range(collision_res):
		for cx in range(collision_res):
			var sx = int(cx * step)
			var sz = int(cz * step)
			var h = heightmap.get_pixel(sx, sz).r * config.terrain_height_scale
			arr[cz * collision_res + cx] = h
	
	return arr

# ==================== MESH BUILDING (MAIN THREAD) ====================

func _build_chunk_mesh_main_thread(coord: Vector2i) -> void:
	if not chunk_cache.has(coord):
		return
	
	var data = chunk_cache[coord]
	if data.state != CHUNK_STATE_GENERATED:
		return
	
	data.state = CHUNK_STATE_MESH_BUILT
	
	// Build LOD0 (full resolution)
	data.mesh_lod0 = _build_terrain_mesh(data.heightmap, data.splatmap, data.normalmap, config.chunk_resolution)
	data.vertex_count = data.mesh_lod0.get_surface_vertex_count(0)
	
	// Build LOD1 (half resolution)
	data.mesh_lod1 = _build_terrain_mesh(data.heightmap, data.splatmap, data.normalmap, config.chunk_resolution / 2)
	
	// Build LOD2 (quarter resolution)
	data.mesh_lod2 = _build_terrain_mesh(data.heightmap, data.splatmap, data.normalmap, config.chunk_resolution / 4)
	
	print("Chunk ", coord, " mesh built: LOD0=", data.vertex_count, " verts, time=", data.generation_time)

func _build_terrain_mesh(heightmap: Image, splatmap: Image, normalmap: Image, resolution: int) -> ArrayMesh:
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	
	var vert_count = resolution * resolution
	var index_count = (resolution - 1) * (resolution - 1) * 6
	
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()  // Para splatmap
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	
	arrays[Mesh.ARRAY_VERTEX].resize(vert_count)
	arrays[Mesh.ARRAY_NORMAL].resize(vert_count)
	arrays[Mesh.ARRAY_TANGENT].resize(vert_count * 4)
	arrays[Mesh.ARRAY_TEX_UV].resize(vert_count)
	arrays[Mesh.ARRAY_TEX_UV2].resize(vert_count)
	arrays[Mesh.ARRAY_INDEX].resize(index_count)
	
	var chunk_size = config.chunk_size_m
	var uv_scale = config.terrain_uv_scale
	var height_scale = config.terrain_height_scale
	
	// Vertices
	for z in range(resolution):
		for x in range(resolution):
			var i = z * resolution + x
			
			var ux = float(x) / (resolution - 1)
			var uz = float(z) / (resolution - 1)
			
			var wx = ux * chunk_size
			var wz = uz * chunk_size
			var wy = heightmap.get_pixel(x * (heightmap.get_width() / resolution), z * (heightmap.get_height() / resolution)).r * height_scale
			
			arrays[Mesh.ARRAY_VERTEX][i] = Vector3(wx, wy, wz)
			arrays[Mesh.ARRAY_TEX_UV][i] = Vector2(ux * uv_scale, uz * uv_scale)
			arrays[Mesh.ARRAY_TEX_UV2][i] = Vector2(ux, uz)  // Splatmap UV (0-1)
			
			// Normal do normalmap
			var nm = normalmap.get_pixel(x * (normalmap.get_width() / resolution), z * (normalmap.get_height() / resolution))
			var nx = nm.r * 2.0 - 1.0
			var nz = nm.g * 2.0 - 1.0
			var ny = sqrt(max(0.0, 1.0 - nx*nx - nz*nz))
			arrays[Mesh.ARRAY_NORMAL][i] = Vector3(nx, ny, nz).normalized()
			
			// Tangent (aproximado)
			arrays[Mesh.ARRAY_TANGENT][i * 4 + 0] = 1.0
			arrays[Mesh.ARRAY_TANGENT][i * 4 + 1] = 0.0
			arrays[Mesh.ARRAY_TANGENT][i * 4 + 2] = 0.0
			arrays[Mesh.ARRAY_TANGENT][i * 4 + 3] = 1.0
	
	// Indices
	var idx = 0
	for gz in range(resolution - 1):
		for gx in range(resolution - 1):
			var a = gz * resolution + gx
			var b = gz * resolution + gx + 1
			var c = (gz + 1) * resolution + gx
			var d = (gz + 1) * resolution + gx + 1
			
			arrays[Mesh.ARRAY_INDEX][idx] = a; idx += 1
			arrays[Mesh.ARRAY_INDEX][idx] = c; idx += 1
			arrays[Mesh.ARRAY_INDEX][idx] = b; idx += 1
			arrays[Mesh.ARRAY_INDEX][idx] = b; idx += 1
			arrays[Mesh.ARRAY_INDEX][idx] = c; idx += 1
			arrays[Mesh.ARRAY_INDEX][idx] = d; idx += 1
	
	mesh.add_surface_from_arrays(Mesh.PRIMITIVES_TRIANGLES, arrays)
	return mesh

# ==================== UTILITY ====================

func hash(coord: Vector2i) -> int:
	// Hash simples para seed único por chunk
	var h = coord.x * 73856093 ^ coord.y * 19349663
	return h

func get_height_at(world_pos: Vector3) -> float:
	var coord = config.world_to_chunk_coord(world_pos)
	if not chunk_cache.has(coord):
		return 0.0
	
	var data = chunk_cache[coord]
	var local_x = world_pos.x - coord.x * config.chunk_size_m
	var local_z = world_pos.z - coord.y * config.chunk_size_m
	
	var res = data.heightmap.get_width()
	var ux = clamp(local_x / config.chunk_size_m, 0.0, 1.0)
	var uz = clamp(local_z / config.chunk_size_m, 0.0, 1.0)
	
	var x = int(ux * (res - 1))
	var z = int(uz * (res - 1))
	
	return data.heightmap.get_pixel(x, z).r * config.terrain_height_scale

func get_normal_at(world_pos: Vector3) -> Vector3:
	var coord = config.world_to_chunk_coord(world_pos)
	if not chunk_cache.has(coord):
		return Vector3(0, 1, 0)
	
	var data = chunk_cache[coord]
	var local_x = world_pos.x - coord.x * config.chunk_size_m
	var local_z = world_pos.z - coord.y * config.chunk_size_m
	
	var res = data.normalmap.get_width()
	var ux = clamp(local_x / config.chunk_size_m, 0.0, 1.0)
	var uz = clamp(local_z / config.chunk_size_m, 0.0, 1.0)
	
	var x = int(ux * (res - 1))
	var z = int(uz * (res - 1))
	
	var nm = data.normalmap.get_pixel(x, z)
	var nx = nm.r * 2.0 - 1.0
	var nz = nm.g * 2.0 - 1.0
	var ny = sqrt(max(0.0, 1.0 - nx*nx - nz*nz))
	
	return Vector3(nx, ny, nz).normalized()

func get_biome_at(world_pos: Vector3) -> int:
	var coord = config.world_to_chunk_coord(world_pos)
	if chunk_cache.has(coord):
		return chunk_cache[coord].biome_id
	
	// Fallback: sample biome map directly
	var macro_size = config.macro_heightmap_size
	var wx = (world_pos.x + macro_size * 15.0) / 30.0
	var wz = (world_pos.z + macro_size * 15.0) / 30.0
	var x = int(clamp(wx, 0, macro_size - 1))
	var z = int(clamp(wz, 0, macro_size - 1))
	
	if biome_map:
		return int(biome_map.get_pixel(x, z).r)
	return 0

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	var chunks_data = {}
	for coord in chunk_cache:
		var data = chunk_cache[coord]
		if data.state >= CHUNK_STATE_GENERATED:
			chunks_data["%d,%d" % [coord.x, coord.y]] = {
				"biome_id": data.biome_id,
				"biome_blend": data.biome_blend,
				"generation_time": data.generation_time
			}
	return {
		"chunks": chunks_data,
		"world_seed": config.world_seed
	}

func load_save_data(data: Dictionary) -> void:
	// Chunks são regenerados proceduralmente, só restauramos seed
	if data.has("world_seed"):
		config.world_seed = data.world_seed
		noise.seed = config.world_seed