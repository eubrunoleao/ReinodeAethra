class_name ChunkManager
extends Node3D
## Streaming do continente: carrega/descarrega chunks ao redor do alvo,
## escolhe LOD por distância e distribui vegetação com MultiMesh.
## Orçamento por frame evita travamentos; nada dos 70 km² fica em memória.

signal chunk_loaded(coord: Vector2i)

const LOD_BANDS := [220.0, 440.0, 840.0]
const SCATTER_DISTANCE := 520.0
const SCATTER_LOD_COUNTS := [1.0, 0.48, 0.22]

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
	# Identifica todos os biomas com influência significativa (> 10%) nos cantos + centro
	# para criar faixas orgânicas de transição nas fronteiras entre territórios.
	var chunk_biomes: Array[StringName] = []
	var sample_pts := [
		Vector2(center_x, center_z),
		Vector2(chunk.position.x + 8.0, chunk.position.z + 8.0),
		Vector2(chunk.position.x + config.chunk_size - 8.0, chunk.position.z + 8.0),
		Vector2(chunk.position.x + 8.0, chunk.position.z + config.chunk_size - 8.0),
		Vector2(chunk.position.x + config.chunk_size - 8.0, chunk.position.z + config.chunk_size - 8.0),
	]
	for sp in sample_pts:
		var weights := world_map.biome_weights(sp.x, sp.y)
		for k in weights.size():
			if weights[k] >= 0.12:
				var bid: StringName = config.biomes[k].id
				if not chunk_biomes.has(bid):
					chunk_biomes.append(bid)
	if chunk_biomes.is_empty():
		chunk_biomes.append(world_map.get_biome_id(center_x, center_z))
	var multi_biome := chunk_biomes.size() > 1
	var near_settlement := world_map.chunk_near_settlement(chunk.position.x, chunk.position.z, config.chunk_size)
	var count_mult: float = SCATTER_LOD_COUNTS[clampi(lod, 0, SCATTER_LOD_COUNTS.size() - 1)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(chunk.coord.x, chunk.coord.y, config.world_seed))
	var placed: Array[Dictionary] = []
	for biome_id in chunk_biomes:
		var entries: Array = scatter_layers.get(biome_id, [])
		if entries.is_empty():
			continue
		for entry in entries:
			var max_lod: int = int(entry.get("max_lod", 2))
			if lod > max_lod:
				continue
			if dist > float(entry.get("max_dist", SCATTER_DISTANCE)) * lod_scale:
				continue
			var epath := String(entry["path"])
			var cache_key := epath + "|" + String(biome_id)
			var part: Dictionary = _mesh_cache.get(cache_key, {})
			if part.is_empty():
				part = _load_mesh_part(epath, biome_id)
				if part.is_empty():
					continue
				_mesh_cache[cache_key] = part
			var mesh: Mesh = part["mesh"]
			var local_xf: Transform3D = part["xf"]
			var fname := epath.get_file()
			var align_k := _align_strength_for(fname)
			var sink_k := _slope_sink_for(fname)
			var count := int(float(entry["density"]) * count_mult * scatter_density)
			var cluster_min: float = float(entry.get("cluster_min", 0.0))
			var cluster_max: float = float(entry.get("cluster_max", 1.0))
			var min_h: float = float(entry.get("min_height", 2.5))
			var max_h: float = float(entry.get("max_height", 999.0))
			var max_slope: float = float(entry.get("max_slope", 0.58))
			var min_s: float = float(entry.get("min_scale", 0.8))
			var max_s: float = float(entry.get("max_scale", 1.3))
			var cast_sh := bool(entry.get("shadow", true)) and vegetation_shadows and lod == 0
			var do_col := bool(entry.get("collide", false)) and lod == 0
			var col_type: String = String(entry.get("collider_type", "cylinder"))
			var col_r: float = float(entry.get("collider_radius", 0.50))
			var col_h: float = float(entry.get("collider_height", 3.5))
			var col_size: Vector3 = entry.get("collider_size", Vector3(2.8, 2.0, 2.6))
			var col_offset: Vector3 = entry.get("collider_offset", Vector3.ZERO)
			var vis_end: float = float(entry.get("vis_end", 520.0)) * lod_scale
			for i in count:
				var lx := rng.randf() * config.chunk_size
				var lz := rng.randf() * config.chunk_size
				var wx := chunk.position.x + lx
				var wz := chunk.position.z + lz
				if multi_biome:
					var bw := world_map.get_biome_weight(wx, wz, biome_id)
					if bw < 0.08 or rng.randf() > bw:
						continue
				if near_settlement and world_map.is_in_settlement(wx, wz):
					continue
				if world_map.is_on_road(wx, wz, 2.5):
					continue
				if cluster_min > 0.0 or cluster_max < 1.0:
					var gd := world_map.get_grove_density(wx, wz)
					if gd < cluster_min or gd > cluster_max:
						continue
				var h := world_map.get_height(wx, wz)
				if h < min_h or h > max_h:
					continue
				var nrm := _normal_at(wx, wz)
				var slope := clampf(sqrt(maxf(1.0 - nrm.y * nrm.y, 0.0)) / maxf(nrm.y, 0.05), 0.0, 1.0)
				if slope > max_slope:
					continue
				var s := rng.randf_range(min_s, max_s)
				var yaw := rng.randf() * TAU
				var up_vec := Vector3.UP.lerp(nrm, align_k).normalized()
				var xf_basis := _aligned_basis(up_vec, yaw, Vector3(s, s, s))
				var y_pos := h - slope * sink_k * s
				var xf := Transform3D(xf_basis, Vector3(lx, y_pos, lz)) * local_xf
				placed.append({
					"mesh": mesh, "transform": xf,
					"shadow": cast_sh,
					"vis_end": vis_end,
					"collide": do_col,
					"collider_type": col_type,
					"collider_radius": col_r * s,
					"collider_height": col_h * s,
					"collider_size": col_size * s,
					"collider_offset": col_offset * s,
					"yaw": yaw,
				})
	if placed.is_empty():
		chunk.clear_scatter()
		return
	chunk.apply_scatter(placed, "%d:%d:%d:%.2f:%s" % [
		lod, chunk.coord.x, chunk.coord.y, scatter_density, str(vegetation_shadows)])

func _normal_at(x: float, z: float) -> Vector3:
	var d := 3.5
	var hx := world_map.get_height_fast(x + d, z) - world_map.get_height_fast(x - d, z)
	var hz := world_map.get_height_fast(x, z + d) - world_map.get_height_fast(x, z - d)
	return Vector3(-hx, 2.0 * d, -hz).normalized()

static func _aligned_basis(up_vec: Vector3, yaw: float, scale_v: Vector3) -> Basis:
	var y_axis := up_vec.normalized()
	var ref_fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var x_axis := y_axis.cross(ref_fwd)
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	else:
		x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).scaled_local(scale_v)

static func _align_strength_for(fname: String) -> float:
	if fname.begins_with("Rock") or fname.begins_with("Pebble"):
		return 0.82
	if fname.begins_with("Grass") or fname.begins_with("Flower") or fname.begins_with("Fern") \
			or fname.begins_with("Clover") or fname.begins_with("Mushroom") or fname.begins_with("Plant"):
		return 0.78
	if fname.begins_with("Bush"):
		return 0.65
	# Árvores: inclinação orgânica sutil (~14%) mantendo o tronco firme e natural.
	return 0.14

static func _slope_sink_for(fname: String) -> float:
	if fname.begins_with("Rock"):
		return 0.45
	if fname.begins_with("Bush"):
		return 0.28
	if fname.begins_with("Grass") or fname.begins_with("Flower") or fname.begins_with("Fern") \
			or fname.begins_with("Clover") or fname.begins_with("Mushroom") or fname.begins_with("Plant") \
			or fname.begins_with("Pebble"):
		return 0.16
	# Árvores enterram suavemente as raízes em encostas íngremes para nunca flutuarem.
	return 0.55

func _load_mesh_part(path: String, biome_id: StringName = &"humano") -> Dictionary:
	var part := AssetLoader.load_mesh_part(path)
	if not part.is_empty():
		var fname := path.get_file()
		var is_grass := fname.begins_with("Grass")
		var is_ground_flora := is_grass or fname.begins_with("Flower") or fname.begins_with("Fern") \
			or fname.begins_with("Clover") or fname.begins_with("Plant")
		var is_bush := fname.begins_with("Bush")
		var is_tree := fname.begins_with("CommonTree") or fname.begins_with("BirchTree") \
			or fname.begins_with("MapleTree") or fname.begins_with("Pine") \
			or fname.begins_with("TwistedTree") or fname.begins_with("DeadTree")
		var is_windy := is_ground_flora or is_bush or is_tree
		var canopy_mode := 2 if is_tree else (1 if is_bush else 0)
		var tint := _biome_flora_tint(biome_id, fname)
		part["mesh"] = AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, is_grass, is_windy, tint, canopy_mode)
	return part

func _biome_flora_tint(biome_id: StringName, fname: String) -> Color:
	match biome_id:
		&"sombrio":
			# Floresta morta acinzentada e roxa: desatura árvores/mato e tinge fungos de violeta.
			if fname.begins_with("Mushroom"):
				return Color(0.88, 0.52, 1.0)
			if fname.begins_with("Grass") or fname.begins_with("Plant"):
				return Color(0.62, 0.50, 0.78)
			return Color(0.68, 0.64, 0.76)
		&"draconiano":
			# Cinzas vulcânicas e vegetação tostada/avermelhada.
			if fname.begins_with("Rock") or fname.begins_with("Pebble"):
				return Color(0.42, 0.36, 0.38)
			return Color(0.76, 0.56, 0.44)
		&"orc":
			# Pântano musgoso escuro e carregado.
			if fname.begins_with("Mushroom"):
				return Color(0.75, 0.98, 0.52)
			return Color(0.78, 0.88, 0.62)
		&"elfo":
			# Floresta mágica verde-esmeralda luminosa.
			return Color(0.88, 1.06, 0.96)
		_:
			return Color.WHITE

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
	config.unload_distance = maxf(view * 1.18, view + 128.0)
	lod_scale = clampf(view / 1024.0, 0.70, 1.50)
	scatter_distance = minf(view * 0.52, SCATTER_DISTANCE * lod_scale)
	scatter_density = density
	vegetation_shadows = p_shadows
	if changed:
		_force_refresh = true
		_last_center = Vector2i(1 << 30, 1 << 30)

## Garante que o chunk sob (wx, wz) e seus vizinhos imediatos tenham malha e colisão
## prontos imediatamente (usado na viagem rápida para evitar quedas antes do streaming).
func ensure_chunk_loaded(wx: float, wz: float) -> void:
	if world_map == null or config == null:
		return
	var c := Vector2i(floori(wx / config.chunk_size), floori(wz / config.chunk_size))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cc := c + Vector2i(dx, dz)
			var dist := Vector2(dx, dz).length() * config.chunk_size
			_pending.erase(cc)
			_build_or_update(cc, 0 if dx == 0 and dz == 0 else 1, dist)
	_last_center = Vector2i(1 << 30, 1 << 30)

func loaded_chunks() -> int:
	return _loaded_count
