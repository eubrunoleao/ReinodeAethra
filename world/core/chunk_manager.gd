class_name ChunkManager
extends Node3D
## Streaming do continente: carrega/descarrega chunks ao redor do alvo,
## escolhe LOD por distância e distribui vegetação com MultiMesh.
## Orçamento por frame evita travamentos; nada dos 70 km² fica em memória.

signal chunk_loaded(coord: Vector2i)

const LOD_BANDS := [288.0, 576.0, 1152.0]
const SCATTER_DISTANCE := 640.0
const SCATTER_LOD_COUNTS := [1.0, 0.55, 0.25]

var world_map: WorldMap
var config: WorldConfig
var target: Node3D
var terrain_material: Material
## biome id -> Array de camadas: {mesh, density, min_scale, max_scale}
var scatter_layers: Dictionary = {}

## Ajustes vindos do sistema de qualidade (Graphics/DEFINIÇÕES).
var scatter_density := 1.0
var vegetation_shadows := true
var scatter_distance := SCATTER_DISTANCE
var lod_scale := 1.0

var _chunks: Dictionary = {}        # Vector2i -> TerrainChunk
var _pending: Dictionary = {}       # Vector2i -> {lod, dist}
var _sorted_coords: Array[Vector2i] = []
var _last_center := Vector2i(1 << 30, 1 << 30)
var _loaded_count := 0
var _mesh_cache: Dictionary = {}   # path -> {mesh, xf}
var _force_refresh := false

func setup(p_map: WorldMap, p_config: WorldConfig, p_target: Node3D, p_material: Material) -> void:
	world_map = p_map
	config = p_config
	target = p_target
	terrain_material = p_material
	set_process(true)

func register_scatter(biome_id: StringName, entries: Array) -> void:
	scatter_layers[biome_id] = entries

func _process(_delta: float) -> void:
	if target == null or world_map == null:
		return
	var center := _chunk_of(target.global_position)
	if center != _last_center:
		_last_center = center
		_queue_visible(center)
		_unload_far(center)
	_process_pending()

func _chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / config.chunk_size), floori(pos.z / config.chunk_size))

func _lod_for(dist: float) -> int:
	var scaled := dist / maxf(lod_scale, 0.01)
	for i in LOD_BANDS.size():
		if scaled < LOD_BANDS[i]:
			return i
	return 3

func _queue_visible(center: Vector2i) -> void:
	var radius := int(ceil(config.view_distance / config.chunk_size))
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dz)
			var d := Vector2(dx, dz).length() * config.chunk_size
			if d > config.view_distance:
				continue
			var lod := _lod_for(d)
			var existing: TerrainChunk = _chunks.get(c)
			if _force_refresh or existing == null or existing.lod != lod:
				_pending[c] = {"lod": lod, "dist": d}
	_rebuild_sorted()
	_force_refresh = false

func _rebuild_sorted() -> void:
	_sorted_coords.clear()
	for c in _pending.keys():
		_sorted_coords.append(c)
	_sorted_coords.sort_custom(func(a, b): return _pending[a]["dist"] < _pending[b]["dist"])

func _unload_far(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for c in _chunks.keys():
		var d := (Vector2(c.x - center.x, c.y - center.y)).length() * config.chunk_size
		if d > config.unload_distance:
			to_remove.append(c)
	for c in to_remove:
		var chunk: TerrainChunk = _chunks[c]
		_chunks.erase(c)
		chunk.dispose()
		_loaded_count -= 1

func _process_pending() -> void:
	var start := Time.get_ticks_usec()
	var budget_us := int(config.generation_budget_ms * 1000.0)
	while not _sorted_coords.is_empty():
		if Time.get_ticks_usec() - start > budget_us:
			break
		var c: Vector2i = _sorted_coords.pop_front()
		var info: Dictionary = _pending.get(c, {})
		if info.is_empty():
			continue
		_pending.erase(c)
		_build_or_update(c, int(info["lod"]), float(info["dist"]))

func _build_or_update(c: Vector2i, lod: int, dist: float) -> void:
	var chunk: TerrainChunk = _chunks.get(c)
	if chunk == null:
		chunk = TerrainChunk.new()
		add_child(chunk)
		chunk.setup(c, world_map, config, terrain_material)
		_chunks[c] = chunk
		_loaded_count += 1
		chunk_loaded.emit(c)
	chunk.set_lod(lod)
	if dist < scatter_distance:
		_build_scatter(chunk, lod, dist)
	else:
		chunk.clear_scatter()

func _build_scatter(chunk: TerrainChunk, lod: int, dist: float) -> void:
	var center_x := (chunk.coord.x + 0.5) * config.chunk_size
	var center_z := (chunk.coord.y + 0.5) * config.chunk_size
	# Identifica todos os biomas presentes nos 4 cantos + centro do chunk para
	# eliminar fronteiras quadradas de 128 m entre territórios.
	var chunk_biomes: Array[StringName] = []
	var sample_pts := [
		Vector2(center_x, center_z),
		Vector2(chunk.position.x + 8.0, chunk.position.z + 8.0),
		Vector2(chunk.position.x + config.chunk_size - 8.0, chunk.position.z + 8.0),
		Vector2(chunk.position.x + 8.0, chunk.position.z + config.chunk_size - 8.0),
		Vector2(chunk.position.x + config.chunk_size - 8.0, chunk.position.z + config.chunk_size - 8.0),
	]
	for sp in sample_pts:
		var bid := world_map.get_biome_id(sp.x, sp.y)
		if not chunk_biomes.has(bid):
			chunk_biomes.append(bid)
	var multi_biome := chunk_biomes.size() > 1
	var count_mult: float = SCATTER_LOD_COUNTS[clampi(lod, 0, SCATTER_LOD_COUNTS.size() - 1)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(chunk.coord.x, chunk.coord.y, config.world_seed))
	var placed: Array[Dictionary] = []
	for biome_id in chunk_biomes:
		var entries: Array = scatter_layers.get(biome_id, [])
		if entries.is_empty():
			continue
		for entry in entries:
			if dist > float(entry.get("max_dist", SCATTER_DISTANCE)) * lod_scale:
				continue
			var part: Dictionary = _mesh_cache.get(entry["path"], {})
			if part.is_empty():
				part = _load_mesh_part(String(entry["path"]))
				if part.is_empty():
					continue
				_mesh_cache[entry["path"]] = part
			var mesh: Mesh = part["mesh"]
			var local_xf: Transform3D = part["xf"]
			var count := int(float(entry["density"]) * count_mult * scatter_density)
			for i in count:
				var lx := rng.randf() * config.chunk_size
				var lz := rng.randf() * config.chunk_size
				var wx := chunk.position.x + lx
				var wz := chunk.position.z + lz
				if multi_biome and world_map.get_biome_id(wx, wz) != biome_id:
					continue
				if world_map.is_in_settlement(wx, wz) or world_map.is_on_road(wx, wz, 2.5):
					continue
				var h := world_map.get_height(wx, wz)
				if h < 2.5:
					continue
				var slope := _slope_at(wx, wz)
				if slope > float(entry.get("max_slope", 0.55)):
					continue
				var s := rng.randf_range(float(entry.get("min_scale", 0.8)), float(entry.get("max_scale", 1.3)))
				var xf_basis := Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(s, s, s))
				var xf := Transform3D(xf_basis, Vector3(lx, h, lz)) * local_xf
				placed.append({
					"mesh": mesh, "transform": xf,
					"shadow": bool(entry.get("shadow", true)) and vegetation_shadows,
					# Colisão só no LOD mais próximo, para manter o custo baixo.
					"collide": bool(entry.get("collide", false)) and lod == 0,
					"collider_radius": float(entry.get("collider_radius", 0.35)) * s,
					"collider_height": float(entry.get("collider_height", 3.0)) * s,
				})
	if placed.is_empty():
		chunk.clear_scatter()
		return
	chunk.apply_scatter(placed, "%d:%d:%d:%.2f:%s" % [
		lod, chunk.coord.x, chunk.coord.y, scatter_density, str(vegetation_shadows)])

func _slope_at(x: float, z: float) -> float:
	var d := 4.0
	var hx := world_map.get_height(x + d, z) - world_map.get_height(x - d, z)
	var hz := world_map.get_height(x, z + d) - world_map.get_height(x, z - d)
	return clampf(sqrt(hx * hx + hz * hz) / (2.0 * d), 0.0, 1.0)

func _load_mesh_part(path: String) -> Dictionary:
	var part := AssetLoader.load_mesh_part(path)
	if not part.is_empty() and path.get_file().begins_with("Grass"):
		part["mesh"] = _tinted_grass(part["mesh"] as Mesh)
	return part

## Grama em verde vivo e claro, com alto contraste (emissão leve nas sombras).
func _tinted_grass(mesh: Mesh) -> Mesh:
	if not (mesh is ArrayMesh):
		return mesh
	var dup: ArrayMesh = (mesh as ArrayMesh).duplicate()
	for i in dup.get_surface_count():
		var mat := dup.surface_get_material(i)
		if mat is StandardMaterial3D:
			var m: StandardMaterial3D = mat.duplicate()
			m.albedo_color = Color(0.62, 1.0, 0.40)
			m.roughness = 0.8
			m.emission_enabled = true
			m.emission = Color(0.18, 0.45, 0.10)
			m.emission_energy_multiplier = 0.45
			dup.surface_set_material(i, m)
	return dup

## Aplica distância de visão, densidade de vegetação e sombras de vegetação
## vindas do sistema de qualidade. Reprocessa o streaming no próximo frame.
func apply_graphics_quality(p_view: float, p_density: float, p_shadows: bool) -> void:
	if config == null:
		return
	var view := clampf(p_view, 512.0, 4096.0)
	var density := clampf(p_density, 0.1, 3.0)
	var changed := absf(view - config.view_distance) >= 16.0 \
		or absf(density - scatter_density) >= 0.05 \
		or p_shadows != vegetation_shadows
	config.view_distance = view
	config.unload_distance = maxf(view * 1.166, view + 128.0)
	lod_scale = view / 1536.0
	scatter_distance = view * (SCATTER_DISTANCE / 1536.0)
	scatter_density = density
	vegetation_shadows = p_shadows
	if changed:
		_force_refresh = true
		_last_center = Vector2i(1 << 30, 1 << 30)

func loaded_chunks() -> int:
	return _loaded_count
