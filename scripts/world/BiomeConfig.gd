extends Resource
class_name BiomeConfig

## Configuração de um bioma - aparência, vegetação, splatmaps, áudio, etc.

@export_group("Identidade")
@export var biome_id: int = 0
@export var biome_name: String = "Unknown"
@export var display_name: String = "Bioma Desconhecido"

@export_group("Terrain Layers (Splatmap - 4 layers max)")
@export var layer_names: Array[String] = ["Base", "Slope", "Height", "Detail"]
@export var layer_albedo_textures: Array[Texture2D] = []      # 4 textures
@export var layer_normal_textures: Array[Texture2D] = []       # 4 textures
@export var layer_orm_textures: Array[Texture2D] = []          # 4 textures (AO, Roughness, Metallic)
@export var layer_tiling: Array[float] = [50.0, 50.0, 50.0, 50.0]
@export var layer_offset: Array[Vector2] = [Vector2(0,0), Vector2(0,0), Vector2(0,0), Vector2(0,0)]

@export_group("Terrain Blending Rules")
@export var slope_blend_min: float = 0.3      # Inclinação mínima para layer 1 (slope)
@export var slope_blend_max: float = 0.7      # Inclinação máxima
@export var height_blend_min: float = 0.4     # Altura normalizada para layer 2 (height)
@export var height_blend_max: float = 0.8
@export var moisture_blend_min: float = 0.3   # Umidade para layer 3 (detail)
@export var moisture_blend_max: float = 0.7

@export_group("Height & Erosion")
@export var base_height: float = 0.0          # Offset de altura base (0-1)
@export var height_variation: float = 0.3     # Variação procedural
@export var erosion_strength: float = 0.5     # Força de erosão procedural
@export var cliff_threshold: float = 0.6      # Threshold para falésias

@export_group("Vegetation")
@export var vegetation_density: float = 1.0
@export var tree_density: float = 0.01        # Árvores por m²
@export var bush_density: float = 0.05        # Arbustos por m²
@export var grass_density: float = 2.0        # Grama por m²
@export var flora_species: Array[FloraSpecies] = []

@export_group("Trees (Large)")
@export var tree_species: Array[TreeSpecies] = []
@export var tree_min_distance: float = 8.0
@export var tree_max_slope: float = 0.5

@export_group("Bushes (Medium)")
@export var bush_species: Array[BushSpecies] = []
@export var bush_min_distance: float = 2.0
@export var bush_max_slope: float = 0.7

@export_group("Grass/Detail (Small)")
@export var grass_species: Array[GrassSpecies] = []
@export var grass_patch_size: float = 0.5

@export_group("Atmosphere & Lighting")
@export var fog_color: Color = Color(0.5, 0.6, 0.7, 0.5)
@export var fog_density: float = 0.001
@export var fog_height_falloff: float = 0.1
@export var ambient_light_color: Color = Color(0.3, 0.35, 0.4)
@export var sun_light_color: Color = Color(1.0, 0.95, 0.85)
@export var volumetric_fog_enabled: bool = true
@export var volumetric_fog_density: float = 0.5

@export_group("Audio Ambience")
@export var ambient_sound: String = ""
@export var ambient_volume: float = 0.3
@export var wildlife_sounds: Array[String] = []
@export var wind_sound: String = ""
@export var wind_volume: float = 0.2

@export_group("Water")
@export var water_color_shallow: Color = Color(0.2, 0.4, 0.6, 0.8)
@export var water_color_deep: Color = Color(0.05, 0.15, 0.3, 0.9)
@export var water_foam_color: Color = Color(1.0, 1.0, 1.0, 0.6)
@export var water_caustics_intensity: float = 0.5
@export var water_flow_speed: float = 1.0

@export_group("Special Effects")
@export var particle_systems: Array[ParticleSystemConfig] = []
@export var weather_overrides: Dictionary = {}  # weather_type -> overrides

func _validate() -> void:
	if layer_albedo_textures.size() != 4:
		push_warning("layer_albedo_textures deve ter exatamente 4 texturas")
	if layer_normal_textures.size() != 4:
		push_warning("layer_normal_textures deve ter exatamente 4 texturas")
	if layer_orm_textures.size() != 4:
		push_warning("layer_orm_textures deve ter exatamente 4 texturas")
	if layer_tiling.size() != 4:
		layer_tiling.resize(4)
		for i in 4: layer_tiling[i] = 50.0

func get_layer_texture_array_indices() -> Array[int]:
	# Retorna índices para texture array (será preenchido pelo TerrainSystem)
	return [0, 1, 2, 3]


class FloraSpecies:
	var species_id: String
	var mesh_lod0: Mesh
	var mesh_lod1: Mesh
	var billboard_texture: Texture2D
	var density: float = 1.0
	var min_scale: float = 0.8
	var max_scale: float = 1.2
	var allowed_biomes: Array[int] = []
	var min_height: float = 0.0
	var max_height: float = 1.0
	var min_slope: float = 0.0
	var max_slope: float = 1.0
	var align_to_normal: bool = true
	var cast_shadow: bool = true


class TreeSpecies:
	var species_id: String
	var mesh_lod0: Mesh
	var mesh_lod1: Mesh
	var mesh_lod2: Mesh
	var billboard_texture: Texture2D
	var density: float = 1.0
	var min_scale: float = 0.9
	var max_scale: float = 1.3
	var trunk_mesh: Mesh
	var leaf_mesh: Mesh
	var wind_intensity: float = 1.0
	var seasons: Dictionary = {}  # season -> {albedo_tint, leaf_density}


class BushSpecies:
	var species_id: String
	var mesh_lod0: Mesh
	var mesh_lod1: Mesh
	var billboard_texture: Texture2D
	var density: float = 1.0
	var min_scale: float = 0.7
	var max_scale: float = 1.2


class GrassSpecies:
	var species_id: String
	var mesh_lod0: Mesh
	var billboard_texture: Texture2D
	var density: float = 1.0
	var min_scale: float = 0.5
	var max_scale: float = 1.5
	var wind_affect: float = 1.0
	var flower_chance: float = 0.1
	var flower_texture: Texture2D


class ParticleSystemConfig:
	var system_id: String
	var particle_scene: PackedScene
	var spawn_rate: float = 10.0
	var spawn_area: AABB = AABB(Vector3(0,0,0), Vector3(10,10,10))
	var height_range: Vector2 = Vector2(0, 1)
	var biome_blend: bool = true