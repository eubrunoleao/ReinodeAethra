class_name TerrainChunk
extends Node3D
## Um chunk de terreno (128 m) com malha indexada por LOD, colisão HeightMapShape3D
## e vegetação MultiMesh. Toda a geração pesada de vértices, colisão e scatter roda
## em `compute_chunk_data()` (100% thread-safe para WorkerThreadPool) e só o commit
## leve roda na thread principal via `apply_baked_data()`.

var coord: Vector2i = Vector2i.ZERO
var lod: int = 0
var world_map: WorldMap
var config: WorldConfig
var material: Material
var world_aabb: AABB = AABB()
var has_occluder: bool = false

var _mesh_instance: MeshInstance3D
var _occluder: OccluderInstance3D
var _body: StaticBody3D
var _collision: CollisionShape3D
var _built_lod: int = -1
var _scatter_root: Node3D
var _scatter_nodes: Array[Node] = []
var _scatter_signature: String = ""

const LOD_SEGMENTS := [32, 16, 8, 4]
const OCC_GRID := 4 # Grade 4×4 = 32 triângulos conservadores por chunk montanhoso/ondulado

func setup(p_coord: Vector2i, p_map: WorldMap, p_config: WorldConfig, p_material: Material) -> void:
	coord = p_coord
	world_map = p_map
	config = p_config
	material = p_material
	position = Vector3(coord.x * config.chunk_size, 0.0, coord.y * config.chunk_size)
	name = "Chunk_%d_%d" % [coord.x, coord.y]
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Malha"
	add_child(_mesh_instance)
	_body = StaticBody3D.new()
	_body.name = "Colisao"
	add_child(_body)
	_collision = CollisionShape3D.new()
	_body.add_child(_collision)

func set_lod(p_lod: int) -> void:
	lod = clampi(p_lod, 0, LOD_SEGMENTS.size() - 1)
	if lod != _built_lod:
		var data := compute_chunk_data(coord, lod, world_map, config, false, "", [], false, false)
		apply_baked_data(data, false)

## Aplica na thread principal os arrays pré-calculados pelo WorkerThreadPool (ou síncronos).
func apply_baked_data(data: Dictionary, update_scatter: bool = true) -> void:
	var target_lod := clampi(int(data["lod"]), 0, LOD_SEGMENTS.size() - 1)
	lod = target_lod
	if data.has("world_aabb"):
		world_aabb = data["world_aabb"] as AABB
	if target_lod != _built_lod:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data["arrays"] as Array)
		_mesh_instance.mesh = mesh
		_mesh_instance.material_override = material
		# Sem dither fade por pixel: mantém o terreno no passe opaco mais rápido da GPU.
		_mesh_instance.visibility_range_end = 0.0
		_mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod <= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Occlusion Culling conservador de terreno (bloqueia florestas/vilas ocultas atrás de colinas e montanhas!).
		_apply_terrain_occluder(data.get("occ_verts", PackedVector3Array()) as PackedVector3Array,
			data.get("occ_indices", PackedInt32Array()) as PackedInt32Array)

		var col_segs: int = int(data.get("col_segs", 0))
		if col_segs > 0:
			var col_data: PackedFloat32Array = data["col_data"]
			var cell := config.chunk_size / float(col_segs)
			var shape := HeightMapShape3D.new()
			shape.map_width = col_segs + 1
			shape.map_depth = col_segs + 1
			shape.map_data = col_data
			_collision.shape = shape
			_collision.position = Vector3(config.chunk_size * 0.5, 0.0, config.chunk_size * 0.5)
			_collision.scale = Vector3(cell, 1.0, cell)
		else:
			_collision.shape = null
		_built_lod = target_lod

func _apply_terrain_occluder(occ_verts: PackedVector3Array, occ_indices: PackedInt32Array) -> void:
	if occ_verts.is_empty() or occ_indices.is_empty():
		has_occluder = false
		if _occluder != null and is_instance_valid(_occluder):
			_occluder.queue_free()
			_occluder = null
		return
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(occ_verts, occ_indices)
	if _occluder == null or not is_instance_valid(_occluder):
		_occluder = OccluderInstance3D.new()
		_occluder.name = "OclusorTerreno"
		add_child(_occluder)
	_occluder.occluder = occ
	_occluder.visible = Settings.occlusion_culling
	has_occluder = true

func set_occluder_enabled(enabled: bool) -> void:
	if _occluder != null and is_instance_valid(_occluder):
		_occluder.visible = enabled

	if not update_scatter:
		return
	var sig: String = String(data.get("scatter_sig", ""))
	if sig == "":
		_scatter_signature = ""
		clear_scatter()
		return
	if sig == _scatter_signature:
		return
	_scatter_signature = sig
	var groups: Array = data.get("scatter_groups", [])
	var solids: Array = data.get("scatter_solids", [])
	_apply_precomputed_scatter(groups, solids)

## Cálculo 100% thread-safe (sem tocar em SceneTree/Nodes/Servers):
## gera arrays diretos para ArrayMesh (com saias anti-rachadura), mapa de altura
## da colisão e instâncias de vegetação agrupadas por espécie.
static func compute_chunk_data(p_coord: Vector2i, p_lod: int, p_map: WorldMap, p_config: WorldConfig,
		do_scatter: bool, scatter_sig: String, scatter_specs: Array[Dictionary],
		multi_biome: bool, near_settlement: bool) -> Dictionary:
	var clamped_lod := clampi(p_lod, 0, LOD_SEGMENTS.size() - 1)
	var segs: int = LOD_SEGMENTS[clamped_lod]
	var chunk_sz := p_config.chunk_size
	var origin_x := float(p_coord.x) * chunk_sz
	var origin_z := float(p_coord.y) * chunk_sz
	var cell := chunk_sz / float(segs)

	# 1. Grade estendida (segs + 3) com anel de 1 amostra ao redor para normais contínuas entre chunks.
	var p_stride := segs + 3
	var padded := PackedFloat32Array()
	padded.resize(p_stride * p_stride)
	var fast_lod := clamped_lod >= 2
	for pj in p_stride:
		var wz := origin_z + float(pj - 1) * cell
		var row_off := pj * p_stride
		for pi in p_stride:
			var wx := origin_x + float(pi - 1) * cell
			padded[row_off + pi] = p_map.get_height_fast(wx, wz) if fast_lod else p_map.get_height(wx, wz)

	var stride := segs + 1
	var grid_verts := stride * stride
	var skirt_verts := stride * 4
	var total_verts := grid_verts + skirt_verts

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	verts.resize(total_verts)
	normals.resize(total_verts)
	colors.resize(total_verts)
	uvs.resize(total_verts)
	uv2s.resize(total_verts)

	var two_cell := 2.0 * cell
	var min_h := INF
	var max_h := -INF
	for j in stride:
		var wz := origin_z + float(j) * cell
		var z_local := float(j) * cell
		var pj := j + 1
		var p_row := pj * p_stride
		var row := j * stride
		for i in stride:
			var wx := origin_x + float(i) * cell
			var pi := i + 1
			var idx := row + i
			var h := padded[p_row + pi]
			if h < min_h:
				min_h = h
			if h > max_h:
				max_h = h
			verts[idx] = Vector3(float(i) * cell, h, z_local)
			var hx := padded[p_row + pi + 1] - padded[p_row + pi - 1]
			var hz := padded[(pj + 1) * p_stride + pi] - padded[(pj - 1) * p_stride + pi]
			var n := Vector3(-hx, two_cell, -hz).normalized()
			normals[idx] = n
			var slope := clampf((1.0 - n.y) * 2.2, 0.0, 1.0)
			p_map.sample_terrain_vertex(wx, wz, h, slope, colors, uvs, uv2s, idx)

	# 1b. Malha conservadora de Occlusion Culling (4×4 = 32 triângulos, afundada sob a superfície)
	#     para chunks com relevo significativo (colinas, montanhas, cânions e encostas).
	var occ_verts := PackedVector3Array()
	var occ_indices := PackedInt32Array()
	if clamped_lod <= 1 and (max_h - min_h) >= 5.5 and max_h > 4.0:
		var o_stride := OCC_GRID + 1
		occ_verts.resize(o_stride * o_stride)
		var o_step := chunk_sz / float(OCC_GRID)
		var step_cells := maxi(int(float(segs) / float(OCC_GRID)), 1)
		for oj in o_stride:
			var gj := mini(oj * step_cells, segs)
			for oi in o_stride:
				var gi := mini(oi * step_cells, segs)
				# Usa o mínimo da vizinhança local menos 1,8 m para nunca causar oclusão falsa!
				var h_min := verts[gj * stride + gi].y
				for dj in range(-1, 2):
					var nj := clampi(gj + dj, 0, segs)
					for di in range(-1, 2):
						var ni := clampi(gi + di, 0, segs)
						h_min = minf(h_min, verts[nj * stride + ni].y)
				occ_verts[oj * o_stride + oi] = Vector3(float(oi) * o_step, h_min - 1.8, float(oj) * o_step)
		occ_indices.resize(OCC_GRID * OCC_GRID * 6)
		var oc := 0
		for oj in OCC_GRID:
			for oi in OCC_GRID:
				var o00 := oj * o_stride + oi
				var o10 := o00 + 1
				var o01 := o00 + o_stride
				var o11 := o01 + 1
				occ_indices[oc] = o00; occ_indices[oc + 1] = o10; occ_indices[oc + 2] = o11
				occ_indices[oc + 3] = o00; occ_indices[oc + 4] = o11; occ_indices[oc + 5] = o01
				oc += 6

	# Vértices inferiores das 4 saias (skirts) para eliminar frestas T-junction entre LODs.
	var skirt_drop := 12.0
	var base_n := grid_verts
	var base_s := base_n + stride
	var base_w := base_s + stride
	var base_e := base_w + stride
	for i in stride:
		var ni := i
		verts[base_n + i] = verts[ni] - Vector3(0.0, skirt_drop, 0.0)
		normals[base_n + i] = normals[ni]; colors[base_n + i] = colors[ni]
		uvs[base_n + i] = uvs[ni]; uv2s[base_n + i] = uv2s[ni]

		var si := segs * stride + i
		verts[base_s + i] = verts[si] - Vector3(0.0, skirt_drop, 0.0)
		normals[base_s + i] = normals[si]; colors[base_s + i] = colors[si]
		uvs[base_s + i] = uvs[si]; uv2s[base_s + i] = uv2s[si]
	for j in stride:
		var wi := j * stride
		verts[base_w + j] = verts[wi] - Vector3(0.0, skirt_drop, 0.0)
		normals[base_w + j] = normals[wi]; colors[base_w + j] = colors[wi]
		uvs[base_w + j] = uvs[wi]; uv2s[base_w + j] = uv2s[wi]

		var ei := j * stride + segs
		verts[base_e + j] = verts[ei] - Vector3(0.0, skirt_drop, 0.0)
		normals[base_e + j] = normals[ei]; colors[base_e + j] = colors[ei]
		uvs[base_e + j] = uvs[ei]; uv2s[base_e + j] = uv2s[ei]

	# Índices da malha principal + 4 saias.
	var indices := PackedInt32Array()
	indices.resize((segs * segs + segs * 4) * 6)
	var cursor := 0
	for j in segs:
		var row := j * stride
		for i in segs:
			var i00 := row + i
			var i10 := i00 + 1
			var i01 := i00 + stride
			var i11 := i01 + 1
			indices[cursor] = i00; indices[cursor + 1] = i10; indices[cursor + 2] = i11
			indices[cursor + 3] = i00; indices[cursor + 4] = i11; indices[cursor + 5] = i01
			cursor += 6
	for i in segs:
		var n0 := i; var n1 := i + 1
		var bn0 := base_n + i; var bn1 := base_n + i + 1
		indices[cursor] = n1; indices[cursor + 1] = n0; indices[cursor + 2] = bn0
		indices[cursor + 3] = n1; indices[cursor + 4] = bn0; indices[cursor + 5] = bn1
		cursor += 6

		var s0 := segs * stride + i; var s1 := s0 + 1
		var bs0 := base_s + i; var bs1 := base_s + i + 1
		indices[cursor] = s0; indices[cursor + 1] = s1; indices[cursor + 2] = bs1
		indices[cursor + 3] = s0; indices[cursor + 4] = bs1; indices[cursor + 5] = bs0
		cursor += 6
	for j in segs:
		var w0 := j * stride; var w1 := w0 + stride
		var bw0 := base_w + j; var bw1 := base_w + j + 1
		indices[cursor] = w0; indices[cursor + 1] = w1; indices[cursor + 2] = bw1
		indices[cursor + 3] = w0; indices[cursor + 4] = bw1; indices[cursor + 5] = bw0
		cursor += 6

		var e0 := j * stride + segs; var e1 := e0 + stride
		var be0 := base_e + j; var be1 := base_e + j + 1
		indices[cursor] = e1; indices[cursor + 1] = e0; indices[cursor + 2] = be0
		indices[cursor + 3] = e1; indices[cursor + 4] = be0; indices[cursor + 5] = be1
		cursor += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices

	# 2. Grade de colisão HeightMapShape3D (somente LOD 0 e 1).
	var col_segs := 0
	var col_data := PackedFloat32Array()
	if clamped_lod <= 1:
		col_segs = 32 if clamped_lod == 0 else 16
		var cstride := col_segs + 1
		col_data.resize(cstride * cstride)
		if col_segs == segs:
			for k in grid_verts:
				col_data[k] = verts[k].y
		else:
			var ccell := chunk_sz / float(col_segs)
			for cj in cstride:
				var wz := origin_z + float(cj) * ccell
				var crow := cj * cstride
				for ci in cstride:
					col_data[crow + ci] = p_map.get_height(origin_x + float(ci) * ccell, wz)

	# 3. Scatter de vegetação e rochas (pré-calculado em paralelo fora da main thread).
	var scatter_groups: Array[Dictionary] = []
	var scatter_solids: Array[Dictionary] = []
	if do_scatter and not scatter_specs.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(p_coord.x, p_coord.y, p_config.world_seed))
		for spec in scatter_specs:
			var biome_id: StringName = spec["biome_id"]
			var mesh: Mesh = spec["mesh"]
			var local_xf: Transform3D = spec["local_xf"]
			var count: int = int(spec["count"])
			var align_k: float = float(spec["align_k"])
			var sink_k: float = float(spec["sink_k"])
			var cluster_min: float = float(spec["cluster_min"])
			var cluster_max: float = float(spec["cluster_max"])
			var min_h: float = float(spec["min_h"])
			var max_h: float = float(spec["max_h"])
			var max_slope: float = float(spec["max_slope"])
			var min_s: float = float(spec["min_s"])
			var max_s: float = float(spec["max_s"])
			var cast_sh: bool = bool(spec["shadow"])
			var vis_end: float = float(spec["vis_end"])
			var do_col: bool = bool(spec["collide"])
			var col_type: String = String(spec["collider_type"])
			var col_r: float = float(spec["collider_radius"])
			var col_h: float = float(spec["collider_height"])
			var col_size: Vector3 = spec["collider_size"]
			var col_offset: Vector3 = spec["collider_offset"]
			var xfs: Array[Transform3D] = []

			for i in count:
				var lx := rng.randf() * chunk_sz
				var lz := rng.randf() * chunk_sz
				var wx := origin_x + lx
				var wz := origin_z + lz
				if multi_biome:
					var bw := p_map.get_biome_weight(wx, wz, biome_id)
					if bw < 0.08 or rng.randf() > bw:
						continue
				if near_settlement and p_map.is_in_settlement(wx, wz):
					continue
				if p_map.is_on_road(wx, wz, 2.5):
					continue
				if cluster_min > 0.0 or cluster_max < 1.0:
					var gd := p_map.get_grove_density(wx, wz)
					if gd < cluster_min or gd > cluster_max:
						continue
				var h := p_map.get_height(wx, wz)
				if h < min_h or h > max_h:
					continue
				var nrm := _sample_normal(p_map, wx, wz)
				var slope := clampf(sqrt(maxf(1.0 - nrm.y * nrm.y, 0.0)) / maxf(nrm.y, 0.05), 0.0, 1.0)
				if slope > max_slope:
					continue
				var s := rng.randf_range(min_s, max_s)
				var yaw := rng.randf() * TAU
				var up_vec := Vector3.UP.lerp(nrm, align_k).normalized()
				var xf_basis := _aligned_basis(up_vec, yaw, Vector3(s, s, s))
				var y_pos := h - slope * sink_k * s
				var xf := Transform3D(xf_basis, Vector3(lx, y_pos, lz)) * local_xf

				xfs.append(xf)
				if do_col:
					scatter_solids.append({
						"transform": xf,
						"collider_type": col_type,
						"collider_radius": col_r * s,
						"collider_height": col_h * s,
						"collider_size": col_size * s,
						"collider_offset": col_offset * s,
						"yaw": yaw,
					})
			if not xfs.is_empty():
				var use_mesh: Mesh = mesh
				var lod_proxy: Mesh = spec.get("lod_mesh", null)
				if clamped_lod >= 1 and lod_proxy != null:
					use_mesh = lod_proxy
				scatter_groups.append({
					"mesh": use_mesh,
					"lod_mesh": lod_proxy if clamped_lod == 0 else null,
					"xfs": xfs,
					"shadow": cast_sh,
					"vis_end": vis_end,
					"is_tree": bool(spec.get("is_tree", false)),
				})

	var chunk_aabb := AABB(
		Vector3(origin_x, min_h - 4.0, origin_z),
		Vector3(chunk_sz, maxf(max_h - min_h + 24.0, 28.0), chunk_sz)
	)
	return {
		"lod": clamped_lod,
		"arrays": arrays,
		"world_aabb": chunk_aabb,
		"occ_verts": occ_verts,
		"occ_indices": occ_indices,
		"col_segs": col_segs,
		"col_data": col_data,
		"scatter_sig": scatter_sig if do_scatter else "",
		"scatter_groups": scatter_groups,
		"scatter_solids": scatter_solids,
	}

static func _sample_normal(p_map: WorldMap, x: float, z: float) -> Vector3:
	var d := 3.5
	var hx := p_map.get_height_fast(x + d, z) - p_map.get_height_fast(x - d, z)
	var hz := p_map.get_height_fast(x, z + d) - p_map.get_height_fast(x, z - d)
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

func _apply_precomputed_scatter(groups: Array, solids: Array) -> void:
	clear_scatter()
	if groups.is_empty():
		return
	if _scatter_root == null:
		_scatter_root = Node3D.new()
		_scatter_root.name = "Vegetacao"
		add_child(_scatter_root)
	for g_any in groups:
		var group: Dictionary = g_any
		var transforms: Array = group["xfs"]
		if transforms.is_empty():
			continue
		var g_mesh: Mesh = group["mesh"] as Mesh
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g_mesh
		mm.instance_count = transforms.size()
		var tight_aabb := _compute_multimesh_aabb(transforms, g_mesh)
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = tight_aabb
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(group["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var vis_end := float(group["vis_end"])
		var lod_proxy: Mesh = group.get("lod_mesh", null)
		if lod_proxy != null and bool(group.get("is_tree", false)):
			# Árvores em LOD 0: malha detalhada até ~240 m + proxy 3D leve (20 tris) de 225 m até vis_end!
			var handoff := minf(245.0, vis_end * 0.58)
			mmi.visibility_range_end = handoff
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			var pmm := MultiMesh.new()
			pmm.transform_format = MultiMesh.TRANSFORM_3D
			pmm.mesh = lod_proxy
			pmm.instance_count = transforms.size()
			for i in transforms.size():
				pmm.set_instance_transform(i, transforms[i] as Transform3D)
			var pmmi := MultiMeshInstance3D.new()
			pmmi.multimesh = pmm
			pmmi.custom_aabb = tight_aabb
			pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pmmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			pmmi.visibility_range_begin = maxf(handoff - 18.0, 60.0)
			pmmi.visibility_range_end = vis_end
			pmmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_scatter_root.add_child(pmmi)
			_scatter_nodes.append(pmmi)
		else:
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_scatter_root.add_child(mmi)
		_scatter_nodes.append(mmi)
	_apply_scatter_collision(solids)

## Calcula o AABB exato do MultiMesh para Frustum Culling e Occlusion Culling cirúrgicos na GPU.
static func _compute_multimesh_aabb(transforms: Array, mesh: Mesh) -> AABB:
	var m_aabb := mesh.get_aabb() if mesh != null else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var rad := maxf(m_aabb.size.length() * 0.5, 1.0)
	var p0: Vector3 = (transforms[0] as Transform3D).origin
	var min_v := p0
	var max_v := p0
	for i in range(1, transforms.size()):
		var p: Vector3 = (transforms[i] as Transform3D).origin
		min_v.x = minf(min_v.x, p.x); min_v.y = minf(min_v.y, p.y); min_v.z = minf(min_v.z, p.z)
		max_v.x = maxf(max_v.x, p.x); max_v.y = maxf(max_v.y, p.y); max_v.z = maxf(max_v.z, p.z)
	return AABB(min_v - Vector3(rad, 1.0, rad), (max_v - min_v) + Vector3(rad * 2.0, rad * 2.2, rad * 2.0))

## Troncos (cilindro no raio real do tronco) e rochas (caixa rotacionada no AABB real);
## arbustos, grama e flores continuam atravessáveis.
func _apply_scatter_collision(solids: Array) -> void:
	if solids.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoVegetacao"
	for p_any in solids:
		var p: Dictionary = p_any
		var shape := CollisionShape3D.new()
		var t: Transform3D = p["transform"]
		var yaw: float = float(p.get("yaw", 0.0))
		var rot_basis := Basis(Vector3.UP, yaw)
		var local_off: Vector3 = p.get("collider_offset", Vector3.ZERO)
		if String(p.get("collider_type", "cylinder")) == "box":
			var box := BoxShape3D.new()
			var sz: Vector3 = p.get("collider_size", Vector3(2.8, 2.0, 2.6))
			box.size = Vector3(maxf(sz.x, 0.5), maxf(sz.y, 0.5), maxf(sz.z, 0.5))
			shape.shape = box
			shape.position = t.origin + rot_basis * local_off
			shape.rotation.y = yaw
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = maxf(float(p["collider_radius"]), 0.22)
			cyl.height = maxf(float(p["collider_height"]), 1.5)
			shape.shape = cyl
			shape.position = t.origin + rot_basis * Vector3(local_off.x, cyl.height * 0.5, local_off.z)
		body.add_child(shape)
	_scatter_root.add_child(body)
	_scatter_nodes.append(body)

func clear_scatter() -> void:
	for n in _scatter_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_scatter_nodes.clear()

func dispose() -> void:
	clear_scatter()
	if _occluder != null and is_instance_valid(_occluder):
		_occluder.queue_free()
		_occluder = null
	has_occluder = false
	_mesh_instance.mesh = null
	if _collision.shape:
		_collision.shape = null
	queue_free()
