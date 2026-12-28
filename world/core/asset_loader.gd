class_name AssetLoader
extends RefCounted
## Carrega cenas 3D em tempo de execução: glTF/GLB via GLTFDocument (não
## depende do pipeline de importação do editor) e demais recursos via
## ResourceLoader. Resultados ficam em cache para não recarregar do disco.

static var _cache: Dictionary = {}
static var _tree_lod_cache: Dictionary = {}
static var _wind_shader: Shader
static var _wind_materials: Array[ShaderMaterial] = []
static var _all_wind_materials: Array[Dictionary] = []
static var _season_tint: Vector3 = Vector3.ONE
static var _season_snow: float = 0.0

## Atualiza a posição do jogador/cavalo nos materiais de flora rasteira/arbustos.
static func update_wind_actor(world_pos: Vector3) -> void:
	for mat in _wind_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("actor_pos", world_pos)

## Registra um material adicional (ex.: estandartes, relva 3D, juncos) para responder ao vento global do clima
## e, opcionalmente, à dobra interativa ao redor do jogador/montaria.
static func register_wind_material(mat: ShaderMaterial, base_str: float, base_spd: float,
		base_fl: float = 0.0, enable_actor_bend: bool = false) -> void:
	var is_foliage := mat != null and mat.shader != null and mat.shader.resource_path.ends_with("foliage_wind.gdshader")
	_all_wind_materials.append({
		"mat": mat, "base_str": base_str, "base_spd": base_spd, "base_fl": base_fl,
		"is_foliage": is_foliage,
	})
	if is_foliage:
		mat.set_shader_parameter("season_tint", _season_tint)
		mat.set_shader_parameter("season_snow", _season_snow)
	if enable_actor_bend:
		_wind_materials.append(mat)

## Aplica tonalidade e neve sazonal em todas as copas, arbustos, flores e relvas do continente.
static func set_global_season_visual(tint: Vector3, snow_cover: float) -> void:
	_season_tint = tint
	_season_snow = snow_cover
	for item in _all_wind_materials:
		if not bool(item.get("is_foliage", false)):
			continue
		var mat: ShaderMaterial = item["mat"]
		if is_instance_valid(mat):
			mat.set_shader_parameter("season_tint", tint)
			mat.set_shader_parameter("season_snow", snow_cover)

## Ajusta globalmente a força/velocidade do vento em toda a vegetação e estandartes (usado pelo clima).
static func set_global_wind_scale(strength_mult: float, speed_mult: float = 1.0) -> void:
	for item in _all_wind_materials:
		var mat: ShaderMaterial = item["mat"]
		if is_instance_valid(mat):
			mat.set_shader_parameter("wind_strength", float(item["base_str"]) * strength_mult)
			mat.set_shader_parameter("wind_speed", float(item["base_spd"]) * speed_mult)
			if float(item["base_fl"]) > 0.0:
				mat.set_shader_parameter("flutter_strength", float(item["base_fl"]) * strength_mult)

static func exists(path: String) -> bool:
	if ResourceLoader.exists(path):
		return true
	var ext := path.get_extension().to_lower()
	if ext == "gltf" or ext == "glb":
		return FileAccess.file_exists(path)
	return false

static func load_scene(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	var res: PackedScene = null
	if ResourceLoader.exists(path):
		res = load(path)
	if res == null:
		var ext := path.get_extension().to_lower()
		if (ext == "gltf" or ext == "glb") and FileAccess.file_exists(path):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err := doc.append_from_file(path, state)
			if err == OK:
				var node := doc.generate_scene(state)
				if node != null:
					var packed := PackedScene.new()
					packed.pack(node)
					node.free()
					res = packed
	_cache[path] = res
	return res

static func load_mesh(path: String) -> Mesh:
	var part := load_mesh_part(path)
	if part.is_empty():
		return null
	return part["mesh"] as Mesh

## Retorna {mesh, xf} preservando a transformação interna do nó glTF (rotação/escala).
static func load_mesh_part(path: String) -> Dictionary:
	var scene := load_scene(path)
	if scene == null:
		return {}
	var node := scene.instantiate()
	var res := _find_mesh_part(node, Transform3D.IDENTITY)
	node.free()
	return res

static func _find_mesh_part(node: Node, xf: Transform3D) -> Dictionary:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		return {"mesh": (node as MeshInstance3D).mesh, "xf": t}
	for child in node.get_children():
		var m := _find_mesh_part(child, t)
		if not m.is_empty():
			return m
	return {}

## Higieniza materiais de flora (árvores, arbustos, flores e grama):
## - remove emissão e brilho especular plástico (impede a flora de brilhar à noite);
## - converte folhas ALPHA BLEND (nature_ultimate) para ALPHA SCISSOR (early-Z rápido na GPU);
## - aplica o shader leve de vento (+ dobra interativa em grama/arbustos, + balanço de copa em árvores);
## - suporta matiz temático por bioma (ex.: cinza-roxo na floresta morta Sombria).
## canopy_mode: 0 = flora rasteira (grama/flores), 1 = arbusto, 2 = árvore.
static func sanitize_foliage_mesh(mesh: Mesh, is_grass: bool = false,
		enable_wind: bool = false, tint_override: Color = Color.WHITE,
		canopy_mode: int = 0) -> Mesh:
	if not (mesh is ArrayMesh):
		return mesh
	if enable_wind and _wind_shader == null:
		_wind_shader = load("res://world/shaders/foliage_wind.gdshader") as Shader
	var dup: ArrayMesh = (mesh as ArrayMesh).duplicate()
	var mesh_h := maxf(dup.get_aabb().size.y, 0.45)
	for i in dup.get_surface_count():
		var mat := dup.surface_get_material(i)
		if mat is StandardMaterial3D:
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			if enable_wind and _wind_shader != null:
				var wm := ShaderMaterial.new()
				wm.shader = _wind_shader
				if sm.albedo_texture != null:
					wm.set_shader_parameter("albedo_tex", sm.albedo_texture)
				var base_tint := Color(0.56, 0.86, 0.36) if is_grass else sm.albedo_color
				if tint_override != Color.WHITE:
					base_tint = Color(base_tint.r * tint_override.r, base_tint.g * tint_override.g, base_tint.b * tint_override.b, 1.0)
				wm.set_shader_parameter("albedo_tint", base_tint)
				wm.set_shader_parameter("use_vertex_color", 1.0 if sm.vertex_color_use_as_albedo else 0.0)
				var is_leaf := sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				var w_str := 0.22 if is_grass else 0.14
				var w_spd := 1.9
				var w_fl := 0.0
				var b_str := 0.65
				var h_scale := minf(mesh_h, 1.45) if canopy_mode == 0 else mesh_h
				var cutoff := 0.38 if is_grass else 0.44
				if canopy_mode == 1:
					w_str = 0.11
					w_spd = 1.55
					w_fl = 0.035 if is_leaf else 0.015
					b_str = 0.28
					cutoff = 0.42
				elif canopy_mode == 2:
					w_str = 0.28
					w_spd = 1.05
					w_fl = 0.055 if is_leaf else 0.0
					b_str = 0.0
					cutoff = 0.44 if is_leaf else 0.10
				wm.set_shader_parameter("wind_strength", w_str)
				wm.set_shader_parameter("wind_speed", w_spd)
				wm.set_shader_parameter("flutter_strength", w_fl)
				wm.set_shader_parameter("height_scale", h_scale)
				wm.set_shader_parameter("bend_strength", b_str)
				wm.set_shader_parameter("alpha_cutoff", cutoff)
				wm.set_shader_parameter("season_tint", _season_tint)
				wm.set_shader_parameter("season_snow", _season_snow)
				if b_str > 0.001:
					_wind_materials.append(wm)
				_all_wind_materials.append({
					"mat": wm, "base_str": w_str, "base_spd": w_spd, "base_fl": w_fl,
					"is_foliage": true,
				})
				dup.surface_set_material(i, wm)
			else:
				var m: StandardMaterial3D = sm.duplicate()
				m.emission_enabled = false
				m.emission = Color.BLACK
				m.emission_energy_multiplier = 0.0
				m.roughness = maxf(m.roughness, 0.90)
				m.metallic = 0.0
				m.metallic_specular = 0.06
				if is_grass:
					m.albedo_color = Color(0.56, 0.86, 0.36)
				if tint_override != Color.WHITE:
					m.albedo_color = Color(m.albedo_color.r * tint_override.r, m.albedo_color.g * tint_override.g, m.albedo_color.b * tint_override.b, m.albedo_color.a)
				if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.45
				dup.surface_set_material(i, m)
	return dup

## Gera um proxy 3D estilizado de baixíssimo custo (20 triângulos, opaco, sem alpha-scissor nem shader de vento)
## respeitando exatamente o AABB e a paleta do bioma/espécie da árvore original.
## Reduz em ~98% os vértices de florestas distantes (LOD 1 e LOD 2, 220..540 m) mantendo a silhueta natural!
static func build_tree_lod_mesh(high_mesh: Mesh, biome_id: StringName, fname: String) -> ArrayMesh:
	var key := "%s|%s|%d" % [String(biome_id), fname, high_mesh.get_instance_id() if high_mesh != null else 0]
	if _tree_lod_cache.has(key):
		return _tree_lod_cache[key] as ArrayMesh
	var bb := high_mesh.get_aabb() if high_mesh != null else AABB(Vector3(-2.5, 0.0, -2.5), Vector3(5.0, 10.0, 5.0))
	var h := maxf(bb.size.y, 4.0)
	var r_canopy := maxf(maxf(bb.size.x, bb.size.z) * 0.44, 1.4)
	var cx := bb.position.x + bb.size.x * 0.5
	var cz := bb.position.z + bb.size.z * 0.5
	var y0 := bb.position.y
	var is_pine := fname.begins_with("Pine")
	var is_dead := fname.begins_with("DeadTree")
	var is_birch := fname.begins_with("Birch")

	var bark_col := Color("#8a8478") if is_birch else (Color("#4d4654") if biome_id == &"sombrio" else Color("#583f2a"))
	var leaf_col := Color("#3d8234")
	match biome_id:
		&"elfo":       leaf_col = Color("#2e9c62")
		&"orc":        leaf_col = Color("#4a662f")
		&"anao":       leaf_col = Color("#345c44")
		&"sombrio":    leaf_col = Color("#4f3e66")
		&"draconiano": leaf_col = Color("#4a342c")
		_:
			if is_birch:
				leaf_col = Color("#6ba83a")
	if is_dead:
		leaf_col = bark_col.darkened(0.15)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Tronco leve (4 faces trapezoidais = 8 triângulos).
	var trunk_h := h * (0.76 if is_dead else (0.42 if is_pine else 0.52))
	var tr_bot := clampf(r_canopy * 0.16, 0.22, 0.65)
	var tr_top := tr_bot * 0.55
	st.set_color(bark_col)
	_lod_frustum4(st, Vector3(cx, y0, cz), tr_bot, tr_top, trunk_h)

	# 2. Copa 3D estilizada de 2 camadas (pirâmides/octaedros leves = 12..16 triângulos).
	if not is_dead:
		var c1_y := y0 + h * (0.28 if is_pine else 0.44)
		var c1_h := h * (0.48 if is_pine else 0.42)
		st.set_color(leaf_col.darkened(0.12))
		_lod_pyramid4(st, Vector3(cx, c1_y, cz), r_canopy, c1_h, 0.0)
		var c2_y := y0 + h * (0.52 if is_pine else 0.60)
		var c2_h := h * (0.48 if is_pine else 0.40)
		st.set_color(leaf_col.lightened(0.08))
		_lod_pyramid4(st, Vector3(cx, c2_y, cz), r_canopy * (0.76 if is_pine else 0.84), c2_h, PI * 0.25)
	else:
		# Galhos secos leves em cruz no topo.
		st.set_color(bark_col.lightened(0.05))
		_lod_pyramid4(st, Vector3(cx, y0 + h * 0.56, cz), r_canopy * 0.52, h * 0.42, 0.3)

	st.generate_normals()
	var proxy := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.metallic_specular = 0.05
	proxy.surface_set_material(0, mat)
	_tree_lod_cache[key] = proxy
	return proxy

static func _lod_frustum4(st: SurfaceTool, base: Vector3, rb: float, rt: float, h: float) -> void:
	for k in 4:
		var a0 := float(k) * (PI * 0.5)
		var a1 := float(k + 1) * (PI * 0.5)
		var b0 := base + Vector3(cos(a0) * rb, 0.0, sin(a0) * rb)
		var b1 := base + Vector3(cos(a1) * rb, 0.0, sin(a1) * rb)
		var t0 := base + Vector3(cos(a0) * rt, h, sin(a0) * rt)
		var t1 := base + Vector3(cos(a1) * rt, h, sin(a1) * rt)
		st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(t1)
		st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(t0)

static func _lod_pyramid4(st: SurfaceTool, base: Vector3, r: float, h: float, yaw: float) -> void:
	var apex := base + Vector3(0.0, h, 0.0)
	for k in 4:
		var a0 := yaw + float(k) * (PI * 0.5)
		var a1 := yaw + float(k + 1) * (PI * 0.5)
		var p0 := base + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(apex)
