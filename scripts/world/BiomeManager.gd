extends Node
class_name BiomeManager

## Gerenciador de Biomas - carrega configs, cria materials, texture arrays, gerencia transições

signal biome_configs_loaded
signal texture_arrays_ready

var config: WorldConfig
var biome_configs: Dictionary = {}  # biome_id -> BiomeConfig
var biome_materials: Dictionary = {}  # biome_id -> ShaderMaterial
var texture_arrays: Dictionary = {}   # "albedo" -> Texture2DArray, etc.
var current_biome_at_player: int = 0

static var instance: BiomeManager = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()
	
	config = WorldConfig.load("res://config/world_config.tres")
	_load_biome_configs()
	_build_texture_arrays()
	_create_biome_materials()
	
	biome_configs_loaded.emit()

func _load_biome_configs() -> void:
	for bc in config.biome_configs:
		if bc:
			biome_configs[bc.biome_id] = bc
			print("Bioma carregado: ", bc.biome_name, " (ID: ", bc.biome_id, ")")
	
	// Se não há configs, criar padrões para os 6 biomas
	if biome_configs.is_empty():
		_create_default_biomes()

func _create_default_biomes() -> void:
	// 0: Asmeridios - Planícies Humanas
	var asmeridios = BiomeConfig.new()
	asmeridios.biome_id = 0
	asmeridios.biome_name = "asmeridios"
	asmeridios.display_name = "Asmeridios"
	asmeridios.base_height = 0.2
	asmeridios.height_variation = 0.15
	asmeridios.vegetation_density = 0.8
	asmeridios.tree_density = 0.005
	asmeridios.bush_density = 0.02
	asmeridios.grass_density = 3.0
	asmeridios.fog_color = Color(0.6, 0.7, 0.5)
	asmeridios.fog_density = 0.0005
	asmeridios.ambient_light_color = Color(0.4, 0.45, 0.35)
	asmeridios.sun_light_color = Color(1.0, 0.95, 0.8)
	biome_configs[0] = asmeridios
	
	// 1: Elysiania - Floresta Élfica
	var elysiania = BiomeConfig.new()
	elysiania.biome_id = 1
	elysiania.biome_name = "elysiania"
	elysiania.display_name = "Elysiania"
	elysiania.base_height = 0.35
	elysiania.height_variation = 0.25
	elysiania.vegetation_density = 1.5
	elysiania.tree_density = 0.02
	elysiania.bush_density = 0.08
	elysiania.grass_density = 2.0
	elysiania.fog_color = Color(0.3, 0.5, 0.3)
	elysiania.fog_density = 0.001
	elysiania.ambient_light_color = Color(0.25, 0.4, 0.25)
	elysiania.sun_light_color = Color(0.9, 1.0, 0.85)
	biome_configs[1] = elysiania
	
	// 2: Eldros - Montanhas Anãs
	var eldros = BiomeConfig.new()
	eldros.biome_id = 2
	eldros.biome_name = "eldros"
	eldros.display_name = "Eldros"
	eldros.base_height = 0.6
	eldros.height_variation = 0.4
	eldros.cliff_threshold = 0.5
	eldros.vegetation_density = 0.3
	eldros.tree_density = 0.002
	eldros.bush_density = 0.01
	eldros.grass_density = 0.5
	eldros.fog_color = Color(0.6, 0.65, 0.7)
	eldros.fog_density = 0.0015
	eldros.ambient_light_color = Color(0.35, 0.35, 0.4)
	eldros.sun_light_color = Color(1.0, 0.95, 0.9)
	biome_configs[2] = eldros
	
	// 3: Oritio - Pântano Orc
	var oritio = BiomeConfig.new()
	oritio.biome_id = 3
	oritio.biome_name = "oritio"
	oritio.display_name = "Oritio"
	oritio.base_height = 0.1
	oritio.height_variation = 0.08
	oritio.vegetation_density = 1.2
	oritio.tree_density = 0.008
	oritio.bush_density = 0.05
	oritio.grass_density = 1.5
	oritio.fog_color = Color(0.2, 0.35, 0.2)
	oritio.fog_density = 0.003
	oritio.ambient_light_color = Color(0.15, 0.25, 0.15)
	oritio.sun_light_color = Color(0.8, 0.85, 0.7)
	oritio.water_color_shallow = Color(0.15, 0.3, 0.2, 0.8)
	oritio.water_color_deep = Color(0.05, 0.15, 0.1, 0.95)
	biome_configs[3] = oritio
	
	// 4: Ragnar - Vulcão Draconiano
	var ragnar = BiomeConfig.new()
	ragnar.biome_id = 4
	ragnar.biome_name = "ragnar"
	ragnar.display_name = "Ragnar"
	ragnar.base_height = 0.5
	ragnar.height_variation = 0.3
	ragnar.vegetation_density = 0.1
	ragnar.tree_density = 0.0005
	ragnar.bush_density = 0.002
	ragnar.grass_density = 0.1
	ragnar.fog_color = Color(0.4, 0.15, 0.1)
	ragnar.fog_density = 0.005
	ragnar.ambient_light_color = Color(0.4, 0.1, 0.05)
	ragnar.sun_light_color = Color(1.0, 0.7, 0.5)
	ragnar.volumetric_fog_density = 1.5
	biome_configs[4] = ragnar
	
	// 5: Samodyr - Floresta Corrompida
	var samodyr = BiomeConfig.new()
	samodyr.biome_id = 5
	samodyr.biome_name = "samodyr"
	samodyr.display_name = "Samodyr"
	samodyr.base_height = 0.25
	samodyr.height_variation = 0.2
	samodyr.vegetation_density = 0.6
	samodyr.tree_density = 0.006
	samodyr.bush_density = 0.03
	samodyr.grass_density = 0.3
	samodyr.fog_color = Color(0.15, 0.05, 0.25)
	samodyr.fog_density = 0.004
	samodyr.ambient_light_color = Color(0.1, 0.05, 0.15)
	samodyr.sun_light_color = Color(0.7, 0.5, 0.8)
	samodyr.water_color_shallow = Color(0.2, 0.05, 0.3, 0.7)
	samodyr.water_color_deep = Color(0.1, 0.02, 0.2, 0.9)
	biome_configs[5] = samodyr

func _build_texture_arrays() -> void:
	// Texture Arrays: uma por tipo (albedo, normal, ORM)
	// Cada layer do array = uma textura de um bioma
	// Formato: 4 layers por bioma × 6 biomas = 24 layers total
	
	var layer_count = 0
	var biome_layer_map: Dictionary = {}  // biome_id -> {layer_index -> array_index}
	
	// Coletar todas as texturas únicas
	var albedo_textures: Array[Texture2D] = []
	var normal_textures: Array[Texture2D] = []
	var orm_textures: Array[Texture2D] = []
	
	for biome_id in range(6):
		var bc = biome_configs.get(biome_id)
		if not bc:
			continue
		
		biome_layer_map[biome_id] = {}
		
		for i in range(4):
			var albedo = bc.layer_albedo_textures[i] if i < bc.layer_albedo_textures.size() else null
			var normal = bc.layer_normal_textures[i] if i < bc.layer_normal_textures.size() else null
			var orm = bc.layer_orm_textures[i] if i < bc.layer_orm_textures.size() else null
			
			// Se não tem textura, criar placeholder
			if not albedo:
				albedo = _create_placeholder_texture(Color(0.5, 0.5, 0.5), "albedo_" + str(biome_id) + "_" + str(i))
			if not normal:
				normal = _create_placeholder_normal_texture()
			if not orm:
				orm = _create_placeholder_orm_texture()
			
			var array_idx = albedo_textures.size()
			albedo_textures.append(albedo)
			normal_textures.append(normal)
			orm_textures.append(orm)
			
			biome_layer_map[biome_id][i] = array_idx
			layer_count += 1
	
	// Criar Texture2DArrays
	// Nota: Godot 4.x cria via código
	var albedo_array = _create_texture_2d_array(albedo_textures, "albedo")
	var normal_array = _create_texture_2d_array(normal_textures, "normal")
	var orm_array = _create_texture_2d_array(orm_textures, "orm")
	
	texture_arrays["albedo"] = albedo_array
	texture_arrays["normal"] = normal_array
	texture_arrays["orm"] = orm_array
	
	// Salvar biome_layer_indices para shaders
	for biome_id in biome_layer_map:
		var indices = biome_layer_map[biome_id]
		// Armazenar no biome_config para uso no material
		if biome_configs.has(biome_id):
			var bc = biome_configs[biome_id]
			// Adicionar property dinâmico
			bc.set("texture_array_indices", [indices[0], indices[1], indices[2], indices[3]])
	
	texture_arrays_ready.emit()
	print("Texture arrays criados: ", layer_count, " layers total")

func _create_texture_2d_array(textures: Array[Texture2D], name: String) -> Texture2DArray:
	var array_tex = Texture2DArray.new()
	
	if textures.is_empty():
		return array_tex
	
	var first_tex = textures[0]
	var width = first_tex.get_width()
	var height = first_tex.get_height()
	var format = first_tex.get_format()
	var mipmaps = first_tex.get_mipmaps()
	
	// Verificar se todas têm mesmo tamanho
	for tex in textures:
		if tex.get_width() != width or tex.get_height() != height:
			push_warning("Textura ", tex.get_path(), " tem tamanho diferente, será redimensionada")
	
	array_tex.create(width, height, textures.size(), format, mipmaps > 0)
	
	for i in range(textures.size()):
		var tex = textures[i]
		var img = tex.get_image()
		if img.get_width() != width or img.get_height() != height:
			img.resize(width, height, Image.INTERPOLATE_LANCZOS)
		array_tex.set_layer_data(i, img)
	
	print("Texture2DArray ", name, " criado: ", width, "x", height, "x", textures.size())
	return array_tex

func _create_placeholder_texture(color: Color, name: String) -> Texture2D:
	var img = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(color)
	var tex = ImageTexture.create_from_image(img)
	tex.name = name
	return tex

func _create_placeholder_normal_texture() -> Texture2D:
	var img = Image.create(256, 256, false, Image.FORMAT_RG8)
	img.fill(Color(0.5, 0.5, 0.0, 1.0))  // Normal flat (0.5, 0.5) em RG
	var tex = ImageTexture.create_from_image(img)
	tex.name = "placeholder_normal"
	return tex

func _create_placeholder_orm_texture() -> Texture2D:
	var img = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 0.8, 0.0, 0.0))  // AO=1, Roughness=0.8, Metallic=0, Height=0
	var tex = ImageTexture.create_from_image(img)
	tex.name = "placeholder_orm"
	return tex

func _create_biome_materials() -> void:
	for biome_id in biome_configs:
		var bc = biome_configs[biome_id]
		var mat = ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/terrain/terrain_master.gdshader")
		
		// Shader parameters
		mat.set_shader_parameter("terrain_height_scale", config.terrain_height_scale)
		mat.set_shader_parameter("terrain_uv_scale", config.terrain_uv_scale)
		mat.set_shader_parameter("tessellation_max", config.terrain_tessellation_max)
		mat.set_shader_parameter("tessellation_distance", config.terrain_tessellation_distance)
		mat.set_shader_parameter("enable_tessellation", config.enable_tessellation)
		
		// Texture arrays
		mat.set_shader_parameter("texture_array_albedo", texture_arrays["albedo"])
		mat.set_shader_parameter("texture_array_normal", texture_arrays["normal"])
		mat.set_shader_parameter("texture_array_orm", texture_arrays["orm"])
		
		// Biome layer indices
		var indices = bc.get("texture_array_indices", [0, 1, 2, 3])
		mat.set_shader_parameter("biome_layer_indices", indices)
		
		// Layer tiling/offset
		mat.set_shader_parameter("layer_tiling", bc.layer_tiling)
		mat.set_shader_parameter("layer_offset", bc.layer_offset)
		
		// Fog/Atmosphere
		mat.set_shader_parameter("fog_color", bc.fog_color)
		mat.set_shader_parameter("fog_density", bc.fog_density)
		mat.set_shader_parameter("fog_height_falloff", bc.fog_height_falloff)
		
		biome_materials[biome_id] = mat
		print("Material criado para bioma: ", bc.biome_name)

func get_biome_config(biome_id: int) -> BiomeConfig:
	return biome_configs.get(biome_id)

func get_biome_material(biome_id: int) -> ShaderMaterial:
	return biome_materials.get(biome_id)

func get_biome_config_from_blend_index(blend_index: int, biome_blend: Array[float]) -> BiomeConfig:
	// Retorna config do bioma no índice de blend (0=dominante, 1=segundo, etc.)
	var sorted = biome_blend.duplicate()
	sorted.sort_custom(func(a, b): return b - a)
	if blend_index < sorted.size():
		var target_weight = sorted[blend_index]
		for i in range(biome_blend.size()):
			if biome_blend[i] == target_weight:
				return biome_configs.get(i)
	return biome_configs.get(0)

func get_texture_array(array_type: String) -> Texture2DArray:
	return texture_arrays.get(array_type)

func set_player_biome(biome_id: int) -> void:
	if current_biome_at_player != biome_id:
		current_biome_at_player = biome_id
		_update_global_environment(biome_id)

func _update_global_environment(biome_id: int) -> void:
	var bc = biome_configs.get(biome_id)
	if not bc:
		return
	
	var env = get_tree().current_scene.get_node_or_null("WorldEnvironment")
	if env and env.environment:
		env.environment.fog_enabled = true
		env.environment.fog_color = bc.fog_color
		env.environment.fog_density = bc.fog_density
		env.environment.fog_height = bc.fog_height_falloff * 1000.0
		env.environment.fog_height_density = bc.fog_height_falloff
		
		// Volumetric fog
		if bc.volumetric_fog_enabled:
			env.environment.volumetric_fog_enabled = true
			env.environment.volumetric_fog_density = bc.volumetric_fog_density
			env.environment.volumetric_fog_albedo = bc.fog_color
			env.environment.volumetric_fog_emission = bc.fog_color * 0.1
			env.environment.volumetric_fog_height = 500.0
		else:
			env.environment.volumetric_fog_enabled = false
		
		// Sky/Ambient
		if env.environment.sky and env.environment.sky.is_class("PhysicalSkyMaterial"):
			env.environment.sky.sun_color = bc.sun_light_color
			env.environment.sky.sun_latitude = 45.0
			env.environment.sky.sun_longitude = 0.0

func get_vegetation_config(biome_id: int) -> Dictionary:
	var bc = biome_configs.get(biome_id)
	if not bc:
		return {}
	
	return {
		"tree_density": bc.tree_density * config.vegetation_density_multiplier,
		"bush_density": bc.bush_density * config.vegetation_density_multiplier,
		"grass_density": bc.grass_density * config.vegetation_density_multiplier,
		"tree_species": bc.tree_species,
		"bush_species": bc.bush_species,
		"grass_species": bc.grass_species,
		"flora_species": bc.flora_species,
		"tree_min_distance": bc.tree_min_distance,
		"tree_max_slope": bc.tree_max_slope,
		"bush_min_distance": bc.bush_min_distance,
		"bush_max_slope": bc.bush_max_slope,
		"grass_patch_size": bc.grass_patch_size
	}

func get_audio_config(biome_id: int) -> Dictionary:
	var bc = biome_configs.get(biome_id)
	if not bc:
		return {}
	
	return {
		"ambient_sound": bc.ambient_sound,
		"ambient_volume": bc.ambient_volume,
		"wildlife_sounds": bc.wildlife_sounds,
		"wind_sound": bc.wind_sound,
		"wind_volume": bc.wind_volume
	}

func get_water_config(biome_id: int) -> Dictionary:
	var bc = biome_configs.get(biome_id)
	if not bc:
		return {}
	
	return {
		"shallow_color": bc.water_color_shallow,
		"deep_color": bc.water_color_deep,
		"foam_color": bc.water_foam_color,
		"caustics_intensity": bc.water_caustics_intensity,
		"flow_speed": bc.water_flow_speed
	}

func get_all_biome_names() -> Array[String]:
	var names = []
	for i in range(6):
		var bc = biome_configs.get(i)
		names.append(bc.display_name if bc else ("Bioma " + str(i)))
	return names

# ==================== SAVE/LOAD ====================

func get_save_data() -> Dictionary:
	return {
		"current_biome": current_biome_at_player
	}

func load_save_data(data: Dictionary) -> void:
	if data.has("current_biome"):
		current_biome_at_player = data.current_biome
		_update_global_environment(current_biome_at_player)