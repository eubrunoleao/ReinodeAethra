class_name TerrainChunk
extends Node3D
## Um chunk de terreno (128 m) com malha por LOD e colisão HeightMapShape3D.

var coord: Vector2i = Vector2i.ZERO
var lod: int = 0
var world_map: WorldMap
var config: WorldConfig
var material: Material

var _mesh_instance: MeshInstance3D
var _body: StaticBody3D
var _collision: CollisionShape3D
var _built_lod: int = -1
var _scatter_root: Node3D
var _scatter_nodes: Array[Node] = []
var _scatter_signature: String = ""

const LOD_SEGMENTS := [32, 16, 8, 4]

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
		rebuild()

func rebuild() -> void:
	var segs: int = LOD_SEGMENTS[lod]
	var mesh := _build_mesh(segs)
	_mesh_instance.mesh = mesh
	_mesh_instance.material_override = material
	# Sem dither fade por pixel: mantém o terreno no passe opaco mais rápido da GPU.
	_mesh_instance.visibility_range_end = 0.0
	_mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod <= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_collision()
	_built_lod = lod

func _build_mesh(segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := config.chunk_size
	var origin_x := coord.x * size
	var origin_z := coord.y * size
	var cell := size / float(segs)

	# Grade estendida (segs + 3) com anel de 1 amostra ao redor:
	# calcula normais suaves e contínuas entre chunks sem reamostrar 5x por vértice (~4,5x mais rápido).
	var p_stride := segs + 3
	var padded := PackedFloat32Array()
	padded.resize(p_stride * p_stride)
	var fast_lod := lod >= 2
	for pj in p_stride:
		var wz := origin_z + float(pj - 1) * cell
		var row_off := pj * p_stride
		for pi in p_stride:
			var wx := origin_x + float(pi - 1) * cell
			padded[row_off + pi] = world_map.get_height_fast(wx, wz) if fast_lod else world_map.get_height(wx, wz)

	var stride := segs + 1
	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	heights.resize(stride * stride)
	normals.resize(stride * stride)
	colors.resize(stride * stride)
	uvs.resize(stride * stride)
	uv2s.resize(stride * stride)
	var two_cell := 2.0 * cell
	for j in stride:
		var wz := origin_z + float(j) * cell
		var pj := j + 1
		var p_row := pj * p_stride
		var row := j * stride
		for i in stride:
			var wx := origin_x + float(i) * cell
			var pi := i + 1
			var idx := row + i
			var h := padded[p_row + pi]
			heights[idx] = h
			var hx := padded[p_row + pi + 1] - padded[p_row + pi - 1]
			var hz := padded[(pj + 1) * p_stride + pi] - padded[(pj - 1) * p_stride + pi]
			var n := Vector3(-hx, two_cell, -hz).normalized()
			normals[idx] = n
			var slope := clampf((1.0 - n.y) * 2.2, 0.0, 1.0)
			world_map.sample_terrain_vertex(wx, wz, h, slope, colors, uvs, uv2s, idx)

	for j in segs:
		for i in segs:
			var idx := j * stride + i
			var x0 := float(i) * cell
			var z0 := float(j) * cell
			var x1 := x0 + cell
			var z1 := z0 + cell
			var i00 := idx
			var i10 := idx + 1
			var i01 := idx + stride
			var i11 := idx + stride + 1
			var a := Vector3(x0, heights[i00], z0)
			var b := Vector3(x1, heights[i10], z0)
			var c := Vector3(x1, heights[i11], z1)
			var d := Vector3(x0, heights[i01], z1)
			_emit_vertex(st, a, normals[i00], colors[i00], uvs[i00], uv2s[i00])
			_emit_vertex(st, b, normals[i10], colors[i10], uvs[i10], uv2s[i10])
			_emit_vertex(st, c, normals[i11], colors[i11], uvs[i11], uv2s[i11])
			_emit_vertex(st, a, normals[i00], colors[i00], uvs[i00], uv2s[i00])
			_emit_vertex(st, c, normals[i11], colors[i11], uvs[i11], uv2s[i11])
			_emit_vertex(st, d, normals[i01], colors[i01], uvs[i01], uv2s[i01])

	# Saias (skirts) nas 4 bordas: eliminam rachaduras T-junction entre chunks de LODs diferentes.
	var skirt_drop := 12.0
	for i in segs:
		var x0 := float(i) * cell
		var x1 := x0 + cell
		var n0 := i
		var n1 := i + 1
		_add_skirt_quad(st, Vector3(x1, heights[n1], 0.0), Vector3(x0, heights[n0], 0.0),
			normals[n1], normals[n0], colors[n1], colors[n0], uvs[n1], uvs[n0], uv2s[n1], uv2s[n0], skirt_drop)
		var s0 := segs * stride + i
		var s1 := s0 + 1
		_add_skirt_quad(st, Vector3(x0, heights[s0], size), Vector3(x1, heights[s1], size),
			normals[s0], normals[s1], colors[s0], colors[s1], uvs[s0], uvs[s1], uv2s[s0], uv2s[s1], skirt_drop)
	for j in segs:
		var z0 := float(j) * cell
		var z1 := z0 + cell
		var w0 := j * stride
		var w1 := (j + 1) * stride
		_add_skirt_quad(st, Vector3(0.0, heights[w0], z0), Vector3(0.0, heights[w1], z1),
			normals[w0], normals[w1], colors[w0], colors[w1], uvs[w0], uvs[w1], uv2s[w0], uv2s[w1], skirt_drop)
		var e0 := j * stride + segs
		var e1 := (j + 1) * stride + segs
		_add_skirt_quad(st, Vector3(size, heights[e1], z1), Vector3(size, heights[e0], z0),
			normals[e1], normals[e0], colors[e1], colors[e0], uvs[e1], uvs[e0], uv2s[e1], uv2s[e0], skirt_drop)

	st.index()
	return st.commit()

func _emit_vertex(st: SurfaceTool, v: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.add_vertex(v)

func _add_skirt_quad(st: SurfaceTool, p0: Vector3, p1: Vector3,
		n0: Vector3, n1: Vector3, c0: Color, c1: Color,
		uv0: Vector2, uv1: Vector2, uv2_0: Vector2, uv2_1: Vector2, drop: float) -> void:
	var b0 := Vector3(p0.x, p0.y - drop, p0.z)
	var b1 := Vector3(p1.x, p1.y - drop, p1.z)
	_emit_vertex(st, p0, n0, c0, uv0, uv2_0)
	_emit_vertex(st, p1, n1, c1, uv1, uv2_1)
	_emit_vertex(st, b1, n1, c1, uv1, uv2_1)
	_emit_vertex(st, p0, n0, c0, uv0, uv2_0)
	_emit_vertex(st, b1, n1, c1, uv1, uv2_1)
	_emit_vertex(st, b0, n0, c0, uv0, uv2_0)

func _build_collision() -> void:
	# Colisão só onde o jogador pode chegar (chunks próximos), em resolução
	# menor que a visual: economiza memória e custo de física.
	if lod > 1:
		_collision.shape = null
		return
	var segs := 32 if lod == 0 else 16
	var size := config.chunk_size
	var data := PackedFloat32Array()
	data.resize((segs + 1) * (segs + 1))
	var cell := size / float(segs)
	var origin_x := coord.x * size
	var origin_z := coord.y * size
	for j in segs + 1:
		for i in segs + 1:
			data[j * (segs + 1) + i] = world_map.get_height(origin_x + i * cell, origin_z + j * cell)
	var shape := HeightMapShape3D.new()
	shape.map_width = segs + 1
	shape.map_depth = segs + 1
	shape.map_data = data
	_collision.shape = shape
	_collision.position = Vector3(size * 0.5, 0.0, size * 0.5)
	_collision.scale = Vector3(cell, 1.0, cell)

## Agrupa as instâncias por malha e cria MultiMesh (1 draw call por vegetação).
func apply_scatter(placed: Array[Dictionary], signature: String) -> void:
	if signature == _scatter_signature:
		return
	_scatter_signature = signature
	clear_scatter()
	if placed.is_empty():
		return
	if _scatter_root == null:
		_scatter_root = Node3D.new()
		_scatter_root.name = "Vegetacao"
		add_child(_scatter_root)
	var groups: Dictionary = {}
	var solids: Array[Dictionary] = []
	for p in placed:
		var mesh: Mesh = p["mesh"]
		if bool(p.get("collide", false)):
			solids.append(p)
		if not groups.has(mesh):
			groups[mesh] = {
				"xfs": [],
				"shadow": bool(p.get("shadow", true)),
				"vis_end": float(p.get("vis_end", 680.0)),
			}
		groups[mesh]["xfs"].append(p["transform"])
	for mesh in groups:
		var group: Dictionary = groups[mesh]
		var transforms: Array = group["xfs"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if group["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var vend: float = float(group["vis_end"])
		mmi.visibility_range_end = vend
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_scatter_root.add_child(mmi)
		_scatter_nodes.append(mmi)
	_apply_scatter_collision(solids)

## Troncos (cilindro no raio real do tronco) e rochas (caixa rotacionada no AABB real);
## arbustos, grama e flores continuam atravessáveis.
func _apply_scatter_collision(solids: Array[Dictionary]) -> void:
	if solids.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoVegetacao"
	for p in solids:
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
	_mesh_instance.mesh = null
	if _collision.shape:
		_collision.shape = null
	queue_free()
