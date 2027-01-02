class_name ChunkManager
extends Node3D
## Streaming multi-thread do continente usando WorkerThreadPool:
## - Geração de vértices, normais, cores, colisão e scatter roda em threads de fundo
## - A thread principal apenas pré-resolve meshes em cache e aplica os resultados prontos
##   dentro do orçamento por frame, eliminando travamentos ao galopar ou teleportar.

signal chunk_loaded(coord: Vector2i)

const LOD_BANDS := [220.0, 440.0, 840.0]
const SCATTER_DISTANCE := 520.0
const SCATTER_LOD_COUNTS := [1.0, 0.48, 0.22]
const MAX_IN_FLIGHT := 4

var world_map: WorldMap
var config: WorldConfig
var target: Node3D
var terrain_material: Material
## biome id -> Array de camadas: {path, density, min_scale, max_scale, ...}
var scatter_layers: Dictionary = {}

## Ajustes vindos do sistema de qualidade (Graphics/DEFINIÇÕES).
var scatter_density := 1.0
var vegetation_shadows := true
var scatter_distance := SCATTER_DISTANCE
var lod_scale := 1.0

var _chunks: Dictionary = {}        # Vector2i -> TerrainChunk
var _pending: Dictionary = {}       # Vector2i -> {lod, dist}
var _in_flight: Dictionary = {}     # Vector2i -> {task_id, result_box, lod, dist}
var _sorted_coords: Array[Vector2i] = []
var _last_center := Vector2i(1 << 30, 1 << 30)
var _last_cam_fwd := Vector2(0.0, -1.0)
var _loaded_count := 0
var _mesh_cache: Dictionary = {}    # path|biome -> {mesh, xf, lod_mesh, is_tree}
var _force_refresh := false
var _frustum_resort_cd := 0.0

func setup(p_map: WorldMap, p_config: WorldConfig, p_target: Node3D, p_material: Material) -> void:
	world_map = p_map
	config = p_config
	target = p_target
	terrain_material = p_material
	set_process(true)

func register_scatter(biome_id: StringName, entries: Array) -> void:
	scatter_layers[biome_id] = entries

func _exit_tree() -> void:
	for c in _in_flight.keys():
		var job: Dictionary = _in_flight[c]
		WorkerThreadPool.wait_for_task_completion(int(job["task_id"]))
	_in_flight.clear()

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	var center := _chunk_of(target.global_position)
	if center != _last_center:
		_last_center = center
		_queue_visible(center)
		_unload_far(center)
	elif not _sorted_coords.is_empty():
		# Reordena a fila quando o jogador gira a câmera, priorizando chunks dentro do frustum!
		_frustum_resort_cd -= delta
		if _frustum_resort_cd <= 0.0:
			_frustum_resort_cd = 0.45
			var fwd := _camera_forward_xz()
			if fwd.dot(_last_cam_fwd) < 0.88:
				_last_cam_fwd = fwd
				_rebuild_sorted()
	_collect_completed_tasks(center)
	_dispatch_pending_tasks()

func _camera_forward_xz() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			var f := -cam.global_transform.basis.z
			var v := Vector2(f.x, f.z)
			if v.length_squared() > 0.0001:
				return v.normalized()
	return _last_cam_fwd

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
	if _pending.is_empty():
		return
	var cam_fwd := _camera_forward_xz()
	_last_cam_fwd = cam_fwd
	var origin_xz := Vector2(target.global_position.x, target.global_position.z) if target != null else Vector2.ZERO
	var chunk_sz := config.chunk_size
	for c in _pending.keys():
		var info: Dictionary = _pending[c]
		var dist := float(info["dist"])
		var cc := Vector2((float(c.x) + 0.5) * chunk_sz, (float(c.y) + 0.5) * chunk_sz)
		var to_c := cc - origin_xz
		var align := to_c.normalized().dot(cam_fwd) if to_c.length_squared() > 1.0 else 1.0
		# Prioridade de Frustum: chunks à frente da câmera carregam ~2,4x antes dos que estão atrás!
		var frustum_weight := 0.42 if align >= 0.25 else (0.78 if align >= -0.25 else 1.18)
		info["prio"] = dist * frustum_weight
		_sorted_coords.append(c)
	_sorted_coords.sort_custom(func(a, b): return float(_pending[a]["prio"]) < float(_pending[b]["prio"]))

func _unload_far(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for c in _chunks.keys():
		var d := Vector2(c.x - center.x, c.y - center.y).length() * config.chunk_size
		if d > config.unload_distance:
			to_remove.append(c)
	for c in to_remove:
		_pending.erase(c)
		var chunk: TerrainChunk = _chunks[c]
		_chunks.erase(c)
		chunk.dispose()
		_loaded_count -= 1

func _collect_completed_tasks(center: Vector2i) -> void:
	if _in_flight.is_empty():
		return
	var start := Time.get_ticks_usec()
	var budget_us := int(config.generation_budget_ms * 1000.0)
	var done_coords: Array[Vector2i] = []
	for c in _in_flight.keys():
		var job: Dictionary = _in_flight[c]
		if WorkerThreadPool.is_task_completed(int(job["task_id"])):
			done_coords.append(c)
	for c in done_coords:
		var job: Dictionary = _in_flight[c]
		WorkerThreadPool.wait_for_task_completion(int(job["task_id"]))
		_in_flight.erase(c)
		var d := Vector2(c.x - center.x, c.y - center.y).length() * config.chunk_size
		if d > config.unload_distance:
			continue
		var box: Dictionary = job["result_box"]
		if box.has("data"):
			_commit_chunk_data(c, box["data"] as Dictionary)
		if Time.get_ticks_usec() - start > budget_us:
			break

func _dispatch_pending_tasks() -> void:
	var start := Time.get_ticks_usec()
	var prep_budget_us := int(maxf(config.generation_budget_ms * 0.65, 2.0) * 1000.0)
	var deferred: Array[Vector2i] = []
	while _in_flight.size() < MAX_IN_FLIGHT and not _sorted_coords.is_empty():
		if Time.get_ticks_usec() - start > prep_budget_us:
			break
		var c: Vector2i = _sorted_coords.pop_front()
		var info: Dictionary = _pending.get(c, {})
		if info.is_empty():
			continue
		if _in_flight.has(c):
			deferred.append(c)
			continue
		_pending.erase(c)
		var lod: int = int(info["lod"])
		var dist: float = float(info["dist"])
		var prep := _prepare_scatter_job(c, lod, dist)
		var result_box: Dictionary = {}
		var map_ref := world_map
		var cfg_ref := config
		var do_scat: bool = bool(prep["do_scatter"])
		var scat_sig: String = String(prep["sig"])
		var scat_specs: Array[Dictionary] = prep["specs"]
		var is_multi: bool = bool(prep["multi_biome"])
		var is_near_settle: bool = bool(prep["near_settlement"])
		var task_id := WorkerThreadPool.add_task(func() -> void:
			result_box["data"] = TerrainChunk.compute_chunk_data(
				c, lod, map_ref, cfg_ref, do_scat, scat_sig, scat_specs, is_multi, is_near_settle)
		)
		_in_flight[c] = {"task_id": task_id, "result_box": result_box, "lod": lod, "dist": dist}
	for dc in deferred:
		_sorted_coords.append(dc)

func _commit_chunk_data(c: Vector2i, data: Dictionary) -> void:
	var chunk: TerrainChunk = _chunks.get(c)
	if chunk == null:
		chunk = TerrainChunk.new()
		add_child(chunk)
		chunk.setup(c, world_map, config, terrain_material)
		_chunks[c] = chunk
		_loaded_count += 1
		chunk_loaded.emit(c)
	chunk.apply_baked_data(data, true)

## Pré-resolve os meshes em cache na thread principal (garantindo 100% thread-safety nos workers).
func _prepare_scatter_job(c: Vector2i, lod: int, dist: float) -> Dictionary:
	var specs: Array[Dictionary] = []
	if dist >= scatter_distance:
		return {"do_scatter": false, "sig": "", "specs": specs, "multi_biome": false, "near_settlement": false}
	var chunk_sz := config.chunk_size
	var ox := float(c.x) * chunk_sz
	var oz := float(c.y) * chunk_sz
	var cx := ox + chunk_sz * 0.5
	var cz := oz + chunk_sz * 0.5

	var chunk_biomes: Array[StringName] = []
	var sample_pts := [
		Vector2(cx, cz),
		Vector2(ox + 8.0, oz + 8.0),
		Vector2(ox + chunk_sz - 8.0, oz + 8.0),
		Vector2(ox + 8.0, oz + chunk_sz - 8.0),
		Vector2(ox + chunk_sz - 8.0, oz + chunk_sz - 8.0),
	]
	for sp in sample_pts:
		var weights := world_map.biome_weights(sp.x, sp.y)
		for k in weights.size():
			if weights[k] >= 0.12:
				var bid: StringName = config.biomes[k].id
				if not chunk_biomes.has(bid):
					chunk_biomes.append(bid)
	if chunk_biomes.is_empty():
		chunk_biomes.append(world_map.get_biome_id(cx, cz))

	var multi_biome := chunk_biomes.size() > 1
	var near_settlement := world_map.chunk_near_settlement(ox, oz, chunk_sz)
	var count_mult: float = SCATTER_LOD_COUNTS[clampi(lod, 0, SCATTER_LOD_COUNTS.size() - 1)]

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
			var fname := epath.get_file()
			specs.append({
				"biome_id": biome_id,
				"mesh": part["mesh"] as Mesh,
				"lod_mesh": part.get("lod_mesh", null),
				"is_tree": bool(part.get("is_tree", false)),
				"local_xf": part["xf"] as Transform3D,
				"count": int(float(entry["density"]) * count_mult * scatter_density),
				"align_k": _align_strength_for(fname),
				"sink_k": _slope_sink_for(fname),
				"cluster_min": float(entry.get("cluster_min", 0.0)),
				"cluster_max": float(entry.get("cluster_max", 1.0)),
				"min_h": float(entry.get("min_height", 2.5)),
				"max_h": float(entry.get("max_height", 999.0)),
				"max_slope": float(entry.get("max_slope", 0.58)),
				"min_s": float(entry.get("min_scale", 0.8)),
				"max_s": float(entry.get("max_scale", 1.3)),
				"shadow": bool(entry.get("shadow", true)) and vegetation_shadows and lod == 0,
				"vis_end": float(entry.get("vis_end", 520.0)) * lod_scale,
				"collide": bool(entry.get("collide", false)) and lod == 0,
				"collider_type": String(entry.get("collider_type", "cylinder")),
				"collider_radius": float(entry.get("collider_radius", 0.50)),
				"collider_height": float(entry.get("collider_height", 3.5)),
				"collider_size": entry.get("collider_size", Vector3(2.8, 2.0, 2.6)),
				"collider_offset": entry.get("collider_offset", Vector3.ZERO),
			})
	var sig := "%d:%d:%d:%.2f:%s" % [lod, c.x, c.y, scatter_density, str(vegetation_shadows)]
	return {
		"do_scatter": true, "sig": sig, "specs": specs,
		"multi_biome": multi_biome, "near_settlement": near_settlement,
	}

static func _align_strength_for(fname: String) -> float:
	if fname.begins_with("Rock") or fname.begins_with("Pebble"):
		return 0.82
	if fname.begins_with("Grass") or fname.begins_with("Flower") or fname.begins_with("Fern") \
			or fname.begins_with("Clover") or fname.begins_with("Mushroom") or fname.begins_with("Plant"):
		return 0.78
	if fname.begins_with("Bush"):
		return 0.65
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
		var sanitized := AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, is_grass, is_windy, tint, canopy_mode)
		part["mesh"] = sanitized
		part["is_tree"] = is_tree
		part["lod_mesh"] = AssetLoader.build_tree_lod_mesh(sanitized, biome_id, fname) if is_tree else null
	return part

func _biome_flora_tint(biome_id: StringName, fname: String) -> Color:
	match biome_id:
		&"sombrio":
			if fname.begins_with("Mushroom"):
				return Color(0.88, 0.52, 1.0)
			if fname.begins_with("Grass") or fname.begins_with("Plant"):
				return Color(0.62, 0.50, 0.78)
			return Color(0.68, 0.64, 0.76)
		&"draconiano":
			if fname.begins_with("Rock") or fname.begins_with("Pebble"):
				return Color(0.42, 0.36, 0.38)
			return Color(0.76, 0.56, 0.44)
		&"orc":
			if fname.begins_with("Mushroom"):
				return Color(0.75, 0.98, 0.52)
			return Color(0.78, 0.88, 0.62)
		&"elfo":
			return Color(0.88, 1.06, 0.96)
		_:
			return Color.WHITE

## Aplica distância de visão, densidade de vegetação, sombras e escala de LOD
## vindas do sistema de qualidade. Reprocessa o streaming no próximo frame.
func apply_graphics_quality(p_view: float, p_density: float, p_shadows: bool, p_lod_bias: float = 1.0) -> void:
	if config == null:
		return
	var view := clampf(p_view, 512.0, 4096.0)
	var density := clampf(p_density, 0.1, 3.0)
	var new_lod_scale := clampf((view / 1024.0) * clampf(p_lod_bias, 0.5, 1.6), 0.55, 1.85)
	var changed := absf(view - config.view_distance) >= 16.0 \
		or absf(density - scatter_density) >= 0.05 \
		or absf(new_lod_scale - lod_scale) >= 0.04 \
		or p_shadows != vegetation_shadows
	config.view_distance = view
	config.unload_distance = maxf(view * 1.18, view + 128.0)
	lod_scale = new_lod_scale
	scatter_distance = minf(view * 0.52, SCATTER_DISTANCE * lod_scale)
	scatter_density = density
	vegetation_shadows = p_shadows
	if changed:
		_force_refresh = true
		_last_center = Vector2i(1 << 30, 1 << 30)

## Garante que o chunk sob (wx, wz) e seus vizinhos imediatos tenham malha e colisão
## prontos síncronos imediatamente (usado na viagem rápida e balsa).
func ensure_chunk_loaded(wx: float, wz: float) -> void:
	if world_map == null or config == null:
		return
	var c := Vector2i(floori(wx / config.chunk_size), floori(wz / config.chunk_size))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cc := c + Vector2i(dx, dz)
			if _in_flight.has(cc):
				var job: Dictionary = _in_flight[cc]
				WorkerThreadPool.wait_for_task_completion(int(job["task_id"]))
				_in_flight.erase(cc)
			_pending.erase(cc)
			var dist := Vector2(dx, dz).length() * config.chunk_size
			var lod := 0 if (dx == 0 and dz == 0) else 1
			var prep := _prepare_scatter_job(cc, lod, dist)
			var prep_specs: Array[Dictionary] = prep["specs"]
			var data := TerrainChunk.compute_chunk_data(
				cc, lod, world_map, config,
				bool(prep["do_scatter"]), String(prep["sig"]), prep_specs,
				bool(prep["multi_biome"]), bool(prep["near_settlement"]))
			_commit_chunk_data(cc, data)
	_last_center = Vector2i(1 << 30, 1 << 30)

func set_occluders_enabled(enabled: bool) -> void:
	for c in _chunks:
		var chunk: TerrainChunk = _chunks[c]
		if is_instance_valid(chunk):
			chunk.set_occluder_enabled(enabled)

func loaded_chunks() -> int:
	return _loaded_count

## Estatísticas reais de LOD, Frustum Culling e Occlusion Culling (exibidas no painel F3).
func culling_stats() -> Dictionary:
	var lods: Array[int] = [0, 0, 0, 0]
	var occ_count := 0
	var frustum_vis := 0
	var cam: Camera3D = null
	var vp := get_viewport()
	if vp != null:
		cam = vp.get_camera_3d()
	var planes: Array[Plane] = cam.get_frustum() if cam != null else ([] as Array[Plane])
	for c in _chunks:
		var ch: TerrainChunk = _chunks[c]
		if not is_instance_valid(ch):
			continue
		lods[clampi(ch.lod, 0, 3)] += 1
		if ch.has_occluder and Settings.occlusion_culling:
			occ_count += 1
		if planes.size() == 6 and ch.world_aabb.size.x > 0.0:
			if _aabb_in_frustum(ch.world_aabb, planes):
				frustum_vis += 1
		else:
			frustum_vis += 1
	return {
		"total": _loaded_count,
		"frustum_visible": frustum_vis,
		"frustum_culled": maxi(_loaded_count - frustum_vis, 0),
		"occluders": occ_count,
		"lods": lods,
	}

static func _aabb_in_frustum(aabb: AABB, planes: Array[Plane]) -> bool:
	var p_min := aabb.position
	var p_max := aabb.end
	for pl in planes:
		var n := pl.normal
		var pos_v := Vector3(
			p_max.x if n.x >= 0.0 else p_min.x,
			p_max.y if n.y >= 0.0 else p_min.y,
			p_max.z if n.z >= 0.0 else p_min.z
		)
		if pl.distance_to(pos_v) < 0.0:
			return false
	return true
