class_name WorldHorizon
extends Node3D
## Malha macro de baixíssima resolução (1 draw call) cobrindo os 10 × 7 km de Aethra
## para que o Monte Eldros, o Vulcão de Ragnar, as cordilheiras e a silhueta da
## Yggdrasil sejam visíveis no horizonte de qualquer ponto do continente.

const MACRO_STEP := 64.0

var world_map: WorldMap
var chunk_manager: ChunkManager
var target: Node3D
var _mat: ShaderMaterial

func setup(p_map: WorldMap, p_chunks: ChunkManager, p_target: Node3D) -> void:
	world_map = p_map
	chunk_manager = p_chunks
	target = p_target
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://world/shaders/horizon_terrain.gdshader")
	_build_macro_mesh()
	# _build_distant_yggdrasil()  # removida: a Yggdrasil real (500 m) já aparece

func _process(_delta: float) -> void:
	if _mat == null or target == null:
		return
	_mat.set_shader_parameter("viewer_pos", target.global_position)
	if chunk_manager != null and chunk_manager.config != null:
		var cut := maxf(chunk_manager.config.view_distance - 115.0, 380.0)
		_mat.set_shader_parameter("cutout_radius", cut)

func set_season_visual(tint: Vector3, snow_cover: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("season_tint", tint)
		_mat.set_shader_parameter("season_snow", snow_cover)

func _build_macro_mesh() -> void:
	var w := world_map.config.world_width
	var d := world_map.config.world_depth
	var cols := int(ceil(w / MACRO_STEP)) + 1
	var rows := int(ceil(d / MACRO_STEP)) + 1
	var ox := world_map.origin.x
	var oz := world_map.origin.y
	var total := cols * rows

	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	heights.resize(total)
	normals.resize(total)
	colors.resize(total)
	uvs.resize(total)
	uv2s.resize(total)

	for j in rows:
		var wz := oz + float(j) * MACRO_STEP
		var row := j * cols
		for i in cols:
			var wx := ox + float(i) * MACRO_STEP
			heights[row + i] = world_map.get_height_fast(wx, wz)

	var two_step := 2.0 * MACRO_STEP
	for j in rows:
		var wz := oz + float(j) * MACRO_STEP
		var j0 := maxi(j - 1, 0)
		var j1 := mini(j + 1, rows - 1)
		var row := j * cols
		for i in cols:
			var wx := ox + float(i) * MACRO_STEP
			var i0 := maxi(i - 1, 0)
			var i1 := mini(i + 1, cols - 1)
			var idx := row + i
			var h := heights[idx]
			var hx := heights[row + i1] - heights[row + i0]
			var hz := heights[j1 * cols + i] - heights[j0 * cols + i]
			var n := Vector3(-hx, two_step, -hz).normalized()
			normals[idx] = n
			var slope := clampf((1.0 - n.y) * 2.2, 0.0, 1.0)
			world_map.sample_terrain_vertex(wx, wz, h, slope, colors, uvs, uv2s, idx)
			# Reforça o brilho distante da cratera do Vulcão de Ragnar.
			var dv := Vector2(wx, wz).distance_to(Vector2(3400.0, 2300.0))
			var caldera_ember := clampf(1.0 - dv / 220.0, 0.0, 1.0)
			uv2s[idx].y = maxf(uv2s[idx].y, caldera_ember)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(rows - 1):
		var z0 := oz + float(j) * MACRO_STEP
		var z1 := z0 + MACRO_STEP
		for i in range(cols - 1):
			var i00 := j * cols + i
			var i10 := i00 + 1
			var i01 := i00 + cols
			var i11 := i01 + 1
			# Ignora células completamente submersas no oceano profundo.
			if heights[i00] < -4.0 and heights[i10] < -4.0 and heights[i01] < -4.0 and heights[i11] < -4.0:
				continue
			var x0 := ox + float(i) * MACRO_STEP
			var x1 := x0 + MACRO_STEP
			var a := Vector3(x0, heights[i00], z0)
			var b := Vector3(x1, heights[i10], z0)
			var c := Vector3(x1, heights[i11], z1)
			var dd := Vector3(x0, heights[i01], z1)
			_emit_v(st, a, normals[i00], colors[i00], Vector2(uv2s[i00].y, uvs[i00].y))
			_emit_v(st, b, normals[i10], colors[i10], Vector2(uv2s[i10].y, uvs[i10].y))
			_emit_v(st, c, normals[i11], colors[i11], Vector2(uv2s[i11].y, uvs[i11].y))
			_emit_v(st, a, normals[i00], colors[i00], Vector2(uv2s[i00].y, uvs[i00].y))
			_emit_v(st, c, normals[i11], colors[i11], Vector2(uv2s[i11].y, uvs[i11].y))
			_emit_v(st, dd, normals[i01], colors[i01], Vector2(uv2s[i01].y, uvs[i01].y))

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "ContinenteDistante"
	mi.mesh = st.commit()
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

## Silhueta leve da Árvore-Mundo Yggdrasil visível apenas de longe (> 650 m).
func _build_distant_yggdrasil() -> void:
	var pos2 := Vector2(-700.0, -2100.0)
	var gy := world_map.get_height_fast(pos2.x, pos2.y)
	var root := Node3D.new()
	root.name = "SilhuetaYggdrasil"
	root.position = Vector3(pos2.x, gy, pos2.y)
	add_child(root)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 6.5
	trunk.bottom_radius = 12.5
	trunk.height = 68.0
	trunk.radial_segments = 8
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color("#4f3e2d")
	tmat.roughness = 0.95
	var tmi := MeshInstance3D.new()
	tmi.mesh = trunk
	tmi.material_override = tmat
	tmi.position.y = 32.0
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	tmi.visibility_range_begin = 680.0
	tmi.visibility_range_end = 9200.0
	root.add_child(tmi)

	var canopy := SphereMesh.new()
	canopy.radius = 46.0
	canopy.height = 54.0
	canopy.radial_segments = 10
	canopy.rings = 6
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color("#2e9c63")
	cmat.roughness = 0.92
	var cmi := MeshInstance3D.new()
	cmi.mesh = canopy
	cmi.material_override = cmat
	cmi.position.y = 78.0
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cmi.visibility_range_begin = 680.0
	cmi.visibility_range_end = 9200.0
	root.add_child(cmi)

func _emit_v(st: SurfaceTool, v: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(v)
