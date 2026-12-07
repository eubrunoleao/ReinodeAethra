extends Resource
class_name WorldConfig

## Configuração global do mundo - chunk settings, biomas, performance
## Carregado como Resource em res://config/world_config.tres

@export_group("Chunk Settings")
@export var chunk_size_m: int = 512
@export var chunk_resolution: int = 512
@export var chunk_lod_distances: Array[float] = [50.0, 150.0, 400.0, 1000.0]

@export_group("Streaming")
@export var load_radius_chunks: int = 2
@export var unload_radius_chunks: int = 3
@export var max_chunks_loaded: int = 25
@export var streaming_thread_priority: int = 1

@export_group("Terrain")
@export var macro_heightmap_size: int = 2048
@export var macro_heightmap_path: String = "res://assets/world/macro_heightmap.exr"
@export var biome_map_path: String = "res://assets/world/biome_map.png"
@export var splatmap_layers: int = 4
@export var terrain_tessellation_max: float = 8.0
@export var terrain_tessellation_distance: float = 200.0
@export var terrain_height_scale: float = 2000.0
@export var terrain_uv_scale: float = 50.0

@export_group("Biomes")
@export var biome_configs: Array[BiomeConfig] = []

@export_group("Vegetation")
@export var vegetation_density_multiplier: float = 1.0
@export var vegetation_lod_distance_multiplier: float = 1.0
@export var max_vegetation_instances_per_chunk: int = 100000

@export_group("Performance")
@export var shadow_cascade_count: int = 4
@export var sdfgi_probe_grid_size: Vector3i = Vector3i(64, 64, 32)
@export var enable_tessellation: bool = true
@export var enable_compute_culling: bool = true

@export_group("World Generation (Procedural)")
@export var world_seed: int = 12345
@export var continent_scale: float = 0.0001
@export var mountain_scale: float = 0.001
@export var erosion_iterations: int = 4
@export var river_count: int = 8

func _validate() -> void:
	if chunk_size_m not in [256, 512, 1024, 2048]:
		push_warning("chunk_size_m deve ser potência de 2: 256, 512, 1024, 2048")
	if chunk_resolution < 128 or chunk_resolution > 2048:
		push_warning("chunk_resolution recomendado entre 128 e 2048")
	if load_radius_chunks < 1:
		load_radius_chunks = 1
	if unload_radius_chunks <= load_radius_chunks:
		unload_radius_chunks = load_radius_chunks + 1

func get_chunk_world_size() -> float:
	return float(chunk_size_m)

func get_chunk_bounds(coord: Vector2i) -> AABB:
	var min = Vector3(coord.x * chunk_size_m, -1000.0, coord.y * chunk_size_m)
	var max = Vector3((coord.x + 1) * chunk_size_m, 3000.0, (coord.y + 1) * chunk_size_m)
	return AABB(min, max - min)

func get_chunk_center(coord: Vector2i) -> Vector3:
	return Vector3(
		(coord.x + 0.5) * chunk_size_m,
		0.0,
		(coord.y + 0.5) * chunk_size_m
	)

func world_to_chunk_coord(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / chunk_size_m)),
		int(floor(world_pos.z / chunk_size_m))
	)

func get_chunks_in_radius(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result = []
	for x in range(-radius, radius + 1):
		for z in range(-radius, radius + 1):
			if x * x + z * z <= radius * radius:
				result.append(Vector2i(center.x + x, center.y + z))
	return result