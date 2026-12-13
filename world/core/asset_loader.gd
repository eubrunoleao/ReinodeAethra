class_name AssetLoader
extends RefCounted
## Carrega cenas 3D em tempo de execução: glTF/GLB via GLTFDocument (não
## depende do pipeline de importação do editor) e demais recursos via
## ResourceLoader. Resultados ficam em cache para não recarregar do disco.

static var _cache: Dictionary = {}
static var _wind_shader: Shader
static var _wind_materials: Array[ShaderMaterial] = []

## Atualiza a posição do jogador/cavalo em todos os materiais de grama dinâmica (~12 uniforms/frame).
static func update_wind_actor(world_pos: Vector3) -> void:
	for mat in _wind_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("actor_pos", world_pos)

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
## - aplica o shader leve de vento + dobra interativa na grama, flores e samambaias;
## - suporta matiz temático por bioma (ex.: cinza-roxo na floresta morta Sombria).
static func sanitize_foliage_mesh(mesh: Mesh, is_grass: bool = false,
		enable_wind: bool = false, tint_override: Color = Color.WHITE) -> Mesh:
	if not (mesh is ArrayMesh):
		return mesh
	if enable_wind and _wind_shader == null:
		_wind_shader = load("res://world/shaders/foliage_wind.gdshader") as Shader
	var dup: ArrayMesh = (mesh as ArrayMesh).duplicate()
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
				wm.set_shader_parameter("wind_strength", 0.22 if is_grass else 0.14)
				wm.set_shader_parameter("height_scale", 1.15 if is_grass else 1.45)
				wm.set_shader_parameter("alpha_cutoff", 0.38 if is_grass else 0.44)
				_wind_materials.append(wm)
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
