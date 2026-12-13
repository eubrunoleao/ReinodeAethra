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
	_mesh_instance.visibility_range_end = _lod_visibility_end()
	_mesh_instance.visibility_range_end_margin = 64.0
	_mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod <= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_collision()
	_built_lod = lod

func _lod_visibility_end() -> float:
	match lod:
		0: return 380.0
		1: return 720.0
		2: return 1300.0
		_: return 2400.0

func _build_mesh(segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := config.chunk_size
	var origin_x := coord.x * size
	var origin_z := coord.y * size
	var cell := size / float(segs)
	# Amostras de altura com vizinho extra para normais suaves.
	var heights := PackedFloat32Array()
	heights.resize((segs + 1) * (segs + 1))
	for j in segs + 1:
		for i in segs + 1:
			var wx := origin_x + i * cell
			var wz := origin_z + j * cell
			heights[j * (segs + 1) + i] = world_map.get_height(wx, wz)
	for j in segs:
		for i in segs:
			var idx := j * (segs + 1) + i
			var x0 := i * cell
			var z0 := j * cell
			var x1 := x0 + cell
			var z1 := z0 + cell
			var h00 := heights[idx]
			var h10 := heights[idx + 1]
			var h01 := heights[idx + (segs + 1)]
			var h11 := heights[idx + (segs + 1) + 1]
			var wx0 := origin_x + x0
			var wz0 := origin_z + z0
			_add_quad(st, Vector3(x0, h00, z0), Vector3(x1, h10, z0),
				Vector3(x1, h11, z1), Vector3(x0, h01, z1),
				wx0, wz0, cell, h00, h10, h01)
	st.generate_normals()
	return st.commit()

func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		wx: float, wz: float, s: float, ha: float, hb: float, hd: float) -> void:
	# Duas triângulos (a, b, c) e (a, c, d), com cores pintadas por vértice.
	var slope := _slope_of(ha, hb, hd, s)
	var ca := world_map.get_terrain_color(wx, wz, ha, slope)
	var cb := world_map.get_terrain_color(wx + s, wz, hb, slope)
	var cd := world_map.get_terrain_color(wx, wz + s, hd, slope)
	var cc := world_map.get_terrain_color(wx + s, wz + s, minf(hb, hd), slope)
	var uv_scale := 0.25
	_colored_vertex(st, a, ca, Vector2(wx, wz) * uv_scale)
	_colored_vertex(st, b, cb, Vector2(wx + s, wz) * uv_scale)
	_colored_vertex(st, c, cc, Vector2(wx + s, wz + s) * uv_scale)
	_colored_vertex(st, a, ca, Vector2(wx, wz) * uv_scale)
	_colored_vertex(st, c, cc, Vector2(wx + s, wz + s) * uv_scale)
	_colored_vertex(st, d, cd, Vector2(wx, wz + s) * uv_scale)

func _colored_vertex(st: SurfaceTool, v: Vector3, c: Color, uv: Vector2) -> void:
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(v)

func _slope_of(ha: float, hb: float, hd: float, s: float) -> float:
	var dx := (hb - ha) / s
	var dz := (hd - ha) / s
	return clampf(sqrt(dx * dx + dz * dz), 0.0, 1.0)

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
			groups[mesh] = {"xfs": [], "shadow": bool(p.get("shadow", true))}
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
		mmi.visibility_range_end = 900.0
		_scatter_root.add_child(mmi)
		_scatter_nodes.append(mmi)
	_apply_scatter_collision(solids)

## Troncos e rochas sólidos; arbustos, grama e flores continuam atravessáveis.
func _apply_scatter_collision(solids: Array[Dictionary]) -> void:
	if solids.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoVegetacao"
	for p in solids:
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(float(p["collider_radius"]), 0.15)
		cyl.height = maxf(float(p["collider_height"]), 1.0)
		shape.shape = cyl
		var t: Transform3D = p["transform"]
		shape.position = t.origin + Vector3(0, cyl.height * 0.5, 0)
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
