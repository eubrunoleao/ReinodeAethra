class_name WorldRoot
extends Node3D
## Raiz do continente de Aethra: configura biomas, gera o mapa, abre o
## streaming de chunks, monta água, assentamentos e iluminação.
## Nada dos 70 km² é carregado de uma vez.

const MapOverlay := preload("res://world/ui/world_map_overlay.gd")
const WorldHudExtrasUI := preload("res://world/ui/world_hud_extras.gd")
const WorldAtmosphereScript := preload("res://world/core/world_atmosphere.gd")
const WorldAudioScript := preload("res://world/core/world_audio.gd")
const WorldEffectsScript := preload("res://world/core/world_effects.gd")
const PlanarReflectionScript := preload("res://world/core/planar_reflection.gd")
const CameraPostFXScript := preload("res://world/core/camera_postfx.gd")
const WorldHorizonScript := preload("res://world/core/world_horizon.gd")
const WorldLandmarksScript := preload("res://world/core/world_landmarks.gd")
const WorldCaravansScript := preload("res://world/core/world_caravans.gd")
const LakeFerryScript := preload("res://world/core/lake_ferry.gd")
const SailingSystemScript := preload("res://world/core/sailing_system.gd")
const TradeRoutesScript := preload("res://world/core/trade_routes.gd")
const TravelerCampScript := preload("res://world/core/traveler_camp.gd")
const WorldEventsScript := preload("res://world/core/world_events.gd")
const WorldProfessionsScript := preload("res://world/core/world_professions.gd")
const WorldMerchantsScript := preload("res://world/core/world_merchants.gd")
const WorldCombatPolishScript := preload("res://world/core/world_combat_polish.gd")
const WorldInteriorsScript := preload("res://world/core/world_interiors.gd")
const WorldDialoguesScript := preload("res://world/core/world_dialogues.gd")
const WorldDeathRespawnScript := preload("res://world/core/world_death_respawn.gd")
const WorldExplorationScript := preload("res://world/core/world_exploration.gd")
const WorldArchipelagoScript := preload("res://world/core/world_archipelago.gd")
const WorldMonumentsScript := preload("res://world/core/world_monuments.gd")
const PlayerHouseScript := preload("res://world/core/player_house.gd")
const WorldReputationScript := preload("res://world/core/world_reputation.gd")
const WorldSecretsNightScript := preload("res://world/core/world_secrets_night.gd")
const WorldOceansScript := preload("res://world/core/world_oceans.gd")
const WorldSeasonsScript := preload("res://world/core/world_seasons.gd")
const WorldRoadsLifeScript := preload("res://world/core/world_roads_life.gd")
const WorldCemeteriesScript := preload("res://world/core/world_cemeteries.gd")
const WorldVillageRaidsScript := preload("res://world/core/world_village_raids.gd")
const WorldCapitalsLifeScript := preload("res://world/core/world_capitals_life.gd")
const WorldExoticMountsScript := preload("res://world/core/world_exotic_mounts.gd")
const WorldCompanionsScript := preload("res://world/core/world_companions.gd")
const WorldCookingScript := preload("res://world/core/world_cooking.gd")
const WorldPOIScript := preload("res://world/core/world_pois.gd")
const WildernessHomesteadsScript := preload("res://world/settlements/wilderness_homesteads.gd")
const WorldEnemiesScript := preload("res://world/core/world_enemies.gd")
const WorldFaunaScript := preload("res://world/core/world_fauna.gd")
const PlayerPanelUI := preload("res://world/ui/player_panel.gd")
const CombatHUDUI := preload("res://world/ui/combat_hud.gd")
const PauseMenuUI := preload("res://world/ui/pause_menu.gd")
const PerformanceOverlay := preload("res://world/ui/performance_overlay.gd")
const WorldHelpOverlayUI := preload("res://world/ui/world_help_overlay.gd")

@export var start_position := Vector3(-3200, 0, 1420)
@export var auto_start := true
@export var player_mode := true

var config: WorldConfig
var world_map: WorldMap
var chunk_manager: ChunkManager
var settlement_streamer: SettlementStreamer
var wilderness_homesteads
var waterways_builder: WaterwaysBuilder
var world_horizon
var world_atmosphere
var world_audio
var world_effects
var planar_reflection
var camera_postfx
var world_landmarks
var world_caravans
var lake_ferry
var sailing_system
var trade_routes
var traveler_camp
var world_events
var world_professions
var world_merchants
var world_combat_polish
var world_interiors
var world_dialogues
var world_death_respawn
var world_exploration
var world_archipelago
var world_monuments
var player_house
var world_reputation
var world_secrets_night
var world_oceans
var world_seasons
var world_roads_life
var world_cemeteries
var world_village_raids
var world_capitals_life
var world_exotic_mounts
var world_companions
var world_cooking
var world_pois
var world_enemies
var world_fauna
var map_overlay
var hud_extras
var camera_rig: Node3D
var player: CharacterBody3D
var hud: Label
var player_profile: PlayerProfile
var player_panel
var fighter: Fighter
var combat_controller: CombatController
var target_lock: TargetLock
var combat_input: CombatInput
var combat_hud: CombatHUD
var weapon_manager: WeaponManager
var skill_manager: SkillManager
var vfx_manager: VFXManager
var weapon_attachment: WeaponAttachment
var pause_menu
var help_overlay

var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _ocean_far_mat: ShaderMaterial
var _swamp_mat: ShaderMaterial
var _magma_mat: ShaderMaterial
var _ocean_near: MeshInstance3D
var _sun: DirectionalLight3D
var _environment: Environment
var _sky_mat: ShaderMaterial
var _map_texture: ImageTexture
var _toast: Label
var _toast_time := 0.0
var _autosave_time := 0.0

func _ready() -> void:
	_build_config()
	_build_materials()
	_build_environment()
	world_map = WorldMap.new(config)
	# Platôs sob cada assentamento (capitais, vilas e aldeias): raio cobre toda a área + margem de grade (16 m)
	# para interpolação bilinear 100% plana em ruas, casas, praças e muralhas.
	for def in SettlementData.settlements():
		var r: float = float(def["raio"])
		world_map.flat_zones.append({
			"center": def["pos"],
			"radius": r * 1.15 + 24.0,
			"clear_radius": r + 6.0,
		})
	# Clareiras niveladas para acampamentos de guardas e de monstros (evita árvores atravessando tendas/torres).
	for gc in WorldPOIScript.guard_camps():
		world_map.flat_zones.append({
			"center": gc["pos"],
			"radius": 18.0,
			"clear_radius": 14.0,
		})
	for mc in WorldPOIScript.monster_camps():
		world_map.flat_zones.append({
			"center": mc["pos"],
			"radius": 16.0,
			"clear_radius": 13.0,
		})
	for sb in WorldPOIScript.sub_bosses():
		world_map.flat_zones.append({
			"center": sb["pos"],
			"radius": 28.0,
			"clear_radius": 24.0,
		})
	for wm in WorldPOIScript.windmills():
		world_map.flat_zones.append({
			"center": wm["pos"],
			"radius": 18.0,
			"clear_radius": 16.0,
		})
	for rn in WorldMonumentsScript.monumental_ruins():
		world_map.flat_zones.append({
			"center": rn["pos"],
			"radius": 22.0,
			"clear_radius": 20.0,
		})
	# Clareiras niveladas sob as 72 cabanas/sítios do mundo aberto e 8 estalagens de estrada.
	for hs in WildernessHomesteadsScript.homesteads():
		world_map.flat_zones.append({
			"center": hs["pos"],
			"radius": 15.0,
			"clear_radius": 13.0,
		})
	for inn in WorldRoadsLifeScript.inns():
		world_map.flat_zones.append({
			"center": inn["pos"],
			"radius": 16.0,
			"clear_radius": 14.0,
		})
	# Clareira nivelada no topo da Ilha Central de Aethra (Santuário da Convergência).
	world_map.flat_zones.append({
		"center": Vector2(0.0, -150.0),
		"radius": 28.0,
		"clear_radius": 28.0,
	})
	var t0 := Time.get_ticks_msec()
	if world_map.load_cache():
		print("AETHRA: mapa carregado do cache em %d ms" % (Time.get_ticks_msec() - t0))
	else:
		world_map.bake()
		world_map.save_cache()
		print("AETHRA: mapa gerado em %d ms" % (Time.get_ticks_msec() - t0))
	_build_camera()
	_build_streaming()
	_build_horizon()
	_build_waterways()
	_build_ocean()
	_build_settlements()
	_build_landmarks()
	_build_caravans()
	_build_lake_ferry()
	_build_pois()
	_build_enemies()
	_build_fauna()
	_build_atmosphere()
	_build_audio()
	_build_effects()
	_build_postfx()
	_build_hud()
	_build_map_overlay()
	_build_hud_extras()
	_build_player_panel()
	_build_player_combat()
	_build_world_systems()
	_build_pause_menu()
	_build_performance_overlay()
	Graphics.register_world(_environment, _sun, chunk_manager, settlement_streamer)

func _build_config() -> void:
	config = WorldConfig.new()
	config.world_seed = 20261213
	var defs := [
		_make_biome(&"humano", "Humanos", 10.0, Vector2(-3200, 1400), 1750.0, 26.0, 24.0, 0.08, 0.0,
			"#489635", "#9d8e42", "#6e6250", "#429636", "#bfd4e6", "#c6d8ea"),
		_make_biome(&"draconiano", "Dracônicos", 12.0, Vector2(2900, 1900), 1850.0, 48.0, 34.0, 0.65, 0.0,
			"#281f22", "#542d25", "#f06820", "#5a4234", "#ffb08a", "#c97a58"),
		_make_biome(&"orc", "Orcs", 11.0, Vector2(-3000, -1200), 1750.0, 11.0, 13.0, 0.0, 6.5,
			"#3a5c24", "#1d3221", "#473b22", "#3a6128", "#8fa372", "#788a64"),
		_make_biome(&"elfo", "Elfos", 13.0, Vector2(-600, -2200), 1900.0, 62.0, 28.0, 0.25, 0.0,
			"#2a9e58", "#357353", "#48c9ae", "#2c8c58", "#b2ebd6", "#b2e0d2"),
		_make_biome(&"anao", "Anões", 12.0, Vector2(1900, -2300), 1800.0, 135.0, 42.0, 0.98, 0.0,
			"#586270", "#3a4250", "#7c7365", "#4c634a", "#b8c4d4", "#bcc8d8"),
		_make_biome(&"sombrio", "Sombrios", 12.0, Vector2(3300, -1200), 1800.0, 44.0, 26.0, 0.32, 0.0,
			"#40394a", "#282231", "#884cc7", "#523d68", "#baa4d6", "#76628c"),
	]
	config.biomes.assign(defs)

func _make_biome(id: StringName, nome: String, area: float, center: Vector2, radius: float,
		base: float, hills: float, mountain: float, basin: float,
		c1: String, c2: String, c3: String, fol: String, amb: String, fog: String) -> BiomeDef:
	var b := BiomeDef.new()
	b.id = id
	b.display_name = nome
	b.area_km2 = area
	b.center = center
	b.radius = radius
	b.base_height = base
	b.hilliness = hills
	b.mountain_mask = mountain
	b.basin_depth = basin
	b.color_primary = Color(c1)
	b.color_secondary = Color(c2)
	b.color_detail = Color(c3)
	b.foliage_tint = Color(fol)
	b.ambient_light = Color(amb)
	b.fog_color = Color(fog)
	return b

func _build_materials() -> void:
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://world/shaders/toon_terrain.gdshader")
	var terrain_maps := _build_terrain_pbr_maps()
	_terrain_mat.set_shader_parameter("detail_tex", terrain_maps["detail"])
	_terrain_mat.set_shader_parameter("terrain_normal_tex", terrain_maps["normal"])
	_terrain_mat.set_shader_parameter("terrain_roughness_tex", terrain_maps["roughness"])
	_terrain_mat.set_shader_parameter("detail_strength", 0.58)
	_terrain_mat.set_shader_parameter("procedural_noise_strength", 0.64)
	_terrain_mat.set_shader_parameter("ao_strength", 0.72)
	_terrain_mat.set_shader_parameter("bump_strength", 0.42)
	_terrain_mat.set_shader_parameter("bands", 4.0)
	_terrain_mat.set_shader_parameter("softness", 0.52)
	var kit_dir := "res://assets/packs/medieval_village/glTF/"
	if ResourceLoader.exists(kit_dir + "T_RockTrim_BaseColor.png"):
		_terrain_mat.set_shader_parameter("rock_albedo_tex", load(kit_dir + "T_RockTrim_BaseColor.png"))
	if ResourceLoader.exists(kit_dir + "T_RockTrim_Normal.png"):
		_terrain_mat.set_shader_parameter("rock_normal_tex", load(kit_dir + "T_RockTrim_Normal.png"))
	if ResourceLoader.exists(kit_dir + "T_RockTrim_ORM.png"):
		_terrain_mat.set_shader_parameter("rock_orm_tex", load(kit_dir + "T_RockTrim_ORM.png"))
	if ResourceLoader.exists(kit_dir + "T_UnevenBrick_BaseColor.png"):
		_terrain_mat.set_shader_parameter("road_albedo_tex", load(kit_dir + "T_UnevenBrick_BaseColor.png"))
	if ResourceLoader.exists(kit_dir + "T_UnevenBrick_Normal.png"):
		_terrain_mat.set_shader_parameter("road_normal_tex", load(kit_dir + "T_UnevenBrick_Normal.png"))
	if ResourceLoader.exists(kit_dir + "T_UnevenBrick_Roughness.png"):
		_terrain_mat.set_shader_parameter("road_roughness_tex", load(kit_dir + "T_UnevenBrick_Roughness.png"))
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://world/shaders/water_stylized.gdshader")
	# Água do pântano de Oritio: escura, esverdeada e quase parada.
	_swamp_mat = ShaderMaterial.new()
	_swamp_mat.shader = _water_mat.shader
	_swamp_mat.set_shader_parameter("shallow_color", Color("#3d4a26"))
	_swamp_mat.set_shader_parameter("deep_color", Color("#141c0e"))
	_swamp_mat.set_shader_parameter("foam_color", Color("#7a8a55"))
	_swamp_mat.set_shader_parameter("wave_speed", 0.22)
	_swamp_mat.set_shader_parameter("wave_strength", 0.05)
	_magma_mat = ShaderMaterial.new()
	_magma_mat.shader = load("res://world/shaders/magma.gdshader")

## Gera mapas PBR procedurais sem emendas (Detalhe + Normal Map Sobel + Roughness Map, 256×256 com mipmaps).
func _build_terrain_pbr_maps() -> Dictionary:
	var sz := 256
	var noise := FastNoiseLite.new()
	noise.seed = config.world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.032
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.54
	var detail_img := noise.get_seamless_image(sz, sz)

	var cell := FastNoiseLite.new()
	cell.seed = config.world_seed + 709
	cell.noise_type = FastNoiseLite.TYPE_CELLULAR
	cell.frequency = 0.085
	cell.cellular_return_type = FastNoiseLite.CELLULAR_RETURN_DISTANCE
	var cell_img := cell.get_seamless_image(sz, sz)

	# Deriva Normal Map tangente (Sobel sem emendas) e Roughness Map rico em micro-variação.
	var norm_img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rough_img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var hbuf := PackedFloat32Array()
	hbuf.resize(sz * sz)
	for y in sz:
		for x in sz:
			var h_fbm := detail_img.get_pixel(x, y).r
			var h_cel := cell_img.get_pixel(x, y).r
			var h_mix := h_fbm * 0.76 + (1.0 - h_cel) * 0.24
			hbuf[y * sz + x] = h_mix
			var r_val := clampf(0.42 + h_cel * 0.44 + (1.0 - h_fbm) * 0.14, 0.08, 0.98)
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))

	var strength := 3.4
	for y in sz:
		var ym := (y - 1 + sz) % sz
		var yp := (y + 1) % sz
		for x in sz:
			var xm := (x - 1 + sz) % sz
			var xp := (x + 1) % sz
			var tl := hbuf[ym * sz + xm]; var tc := hbuf[ym * sz + x]; var tr := hbuf[ym * sz + xp]
			var ml := hbuf[y * sz + xm];                                 var mr := hbuf[y * sz + xp]
			var bl := hbuf[yp * sz + xm]; var bc := hbuf[yp * sz + x]; var br := hbuf[yp * sz + xp]
			var dx := (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
			var dy := (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)
			var n := Vector3(-dx * strength, -dy * strength, 1.0).normalized()
			norm_img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	detail_img.generate_mipmaps()
	norm_img.generate_mipmaps()
	rough_img.generate_mipmaps()
	return {
		"detail": ImageTexture.create_from_image(detail_img),
		"normal": ImageTexture.create_from_image(norm_img),
		"roughness": ImageTexture.create_from_image(rough_img),
	}

## Gera um panorama HDRI equiretangular Float32 (FORMAT_RGBAF) para o céu e reflexos IBL PBR.
func _build_hdri_sky_panorama() -> ImageTexture:
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBAF)
	var n_cirrus := FastNoiseLite.new()
	n_cirrus.seed = config.world_seed + 313
	n_cirrus.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_cirrus.frequency = 2.4
	n_cirrus.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_cirrus.fractal_octaves = 4
	var n_nebula := FastNoiseLite.new()
	n_nebula.seed = config.world_seed + 919
	n_nebula.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_nebula.frequency = 3.2
	n_nebula.fractal_octaves = 3

	for y in h:
		var v := (float(y) + 0.5) / float(h)
		var theta := v * PI
		var sin_t := sin(theta)
		var cos_t := cos(theta) # +1 no zênite, 0 no horizonte, -1 no nadir
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var phi := u * TAU
			var dx := sin_t * cos(phi)
			var dz := sin_t * sin(phi)
			var dy := cos_t
			# R: modulação HDR de luminosidade celeste; G: banda atmosférica do horizonte;
			# B: densidade nebulosa da Via Láctea; A: nuvens cirrus altas sem emenda 3D.
			var c_raw := n_cirrus.get_noise_3d(dx * 1.4, dy * 3.6, dz * 1.4) * 0.5 + 0.5
			var cirrus := clampf((c_raw - 0.44) / 0.42, 0.0, 1.0)
			var sky_rad := 0.72 + clampf(dy, 0.0, 1.0) * 0.42 + (1.0 - absf(dy)) * 0.22 + cirrus * 0.35
			var hor_glow := exp(-absf(dy) * 7.5) * 1.35
			var neb := clampf(n_nebula.get_noise_3d(dx * 1.9, dy * 1.9, dz * 1.9) * 0.5 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(sky_rad, hor_glow, neb * neb * 1.4, cirrus))
	return ImageTexture.create_from_image(img)

## Gera um LUT 3D cinematográfico de Correção de Cor (16×16×16 ImageTexture3D):
## - Curva S fílmica suave preservando preto/branco puros
## - Split-toning sutil (luzes douradas quentes + sombras azuis luminosas) e vibrance natural.
func _build_filmic_lut() -> ImageTexture3D:
	var dim := 16
	var inv_d := 1.0 / float(dim - 1)
	var slices: Array[Image] = []
	for bi in dim:
		var b_in := float(bi) * inv_d
		var img := Image.create(dim, dim, false, Image.FORMAT_RGB8)
		for gi in dim:
			var g_in := float(gi) * inv_d
			for ri in dim:
				var r_in := float(ri) * inv_d
				# 1. Curva S fílmica suave.
				var r := lerpf(r_in, r_in * r_in * (3.0 - 2.0 * r_in), 0.14)
				var g := lerpf(g_in, g_in * g_in * (3.0 - 2.0 * g_in), 0.14)
				var b := lerpf(b_in, b_in * b_in * (3.0 - 2.0 * b_in), 0.14)
				# 2. Split-toning cinematográfico (sombras frescas, altas-luzes douradas, extremos preservados).
				var lum := r * 0.299 + g * 0.587 + b * 0.114
				var safe_mid := smoothstep(0.0, 0.08, lum) * smoothstep(1.0, 0.90, lum)
				var shd_w := pow(clampf(1.0 - lum, 0.0, 1.0), 1.7) * safe_mid
				var hi_w := pow(clampf(lum, 0.0, 1.0), 1.5) * safe_mid
				r += hi_w * 0.030 - shd_w * 0.015
				g += hi_w * 0.015 + shd_w * 0.002
				b += shd_w * 0.028 - hi_w * 0.016
				# 3. Vibrance seletiva (realça verdes/azuis/terracotas sem saturar cores já intensas).
				var max_c := maxf(r, maxf(g, b))
				var min_c := minf(r, minf(g, b))
				var sat := max_c - min_c
				var vib := 1.0 + (1.0 - sat) * 0.11 * safe_mid
				r = clampf(lerpf(lum, r, vib), 0.0, 1.0)
				g = clampf(lerpf(lum, g, vib), 0.0, 1.0)
				b = clampf(lerpf(lum, b, vib), 0.0, 1.0)
				img.set_pixel(ri, gi, Color(r, g, b, 1.0))
		slices.append(img)
	var lut := ImageTexture3D.new()
	lut.create(Image.FORMAT_RGB8, dim, dim, dim, false, slices)
	return lut

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://world/shaders/sky_fantasy.gdshader")
	_sky_mat.set_shader_parameter("hdri_panorama", _build_hdri_sky_panorama())
	_sky_mat.set_shader_parameter("hdri_exposure", 1.12)
	_sky_mat.set_shader_parameter("hdri_strength", 0.74)
	sky.sky_material = _sky_mat
	# Radiância incremental em 128×128: reflexos IBL HDRI nítidos em metais, água e armaduras.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.74
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02
	env.tonemap_white = 6.5
	env.fog_enabled = true
	env.fog_light_color = Color("#c8daec")
	env.fog_light_energy = 0.78
	env.fog_density = 0.00014
	env.fog_height = 42.0
	env.fog_height_density = 0.018
	env.fog_aerial_perspective = 0.64
	env.fog_sun_scatter = 0.38
	env.fog_sky_affect = 0.42
	# Luz Volumétrica / Raios Crepusculares 3D reais (Forward+ Volumetric Fog com reprojeção temporal).
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0024
	env.volumetric_fog_albedo = Color("#dce8f6")
	env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
	env.volumetric_fog_emission_energy = 0.0
	env.volumetric_fog_gi_inject = 0.35
	env.volumetric_fog_anisotropy = 0.78
	env.volumetric_fog_length = 185.0
	env.volumetric_fog_detail_spread = 1.65
	env.volumetric_fog_ambient_inject = 0.28
	env.volumetric_fog_sky_affect = 0.30
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.88
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_hdr_threshold = 1.05
	env.glow_hdr_scale = 1.65
	env.glow_intensity = 0.44
	env.glow_strength = 0.88
	env.glow_bloom = 0.09
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.35)
	env.set_glow_level(2, 0.68)
	env.set_glow_level(3, 0.56)
	env.set_glow_level(4, 0.32)
	# Oclusão de Ambiente (SSAO) calibrada para profundidade rica sem halo escuro.
	env.ssao_enabled = true
	env.ssao_radius = 1.65
	env.ssao_intensity = 1.65
	env.ssao_power = 1.45
	env.ssao_detail = 0.55
	env.ssao_horizon = 0.08
	env.ssao_light_affect = 0.30
	# Correção de Cor cinematográfica com LUT 3D próprio!
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.08
	env.adjustment_color_correction = _build_filmic_lut()
	we.environment = env
	_environment = env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, 38, 0)
	_sun.light_color = Color("#fff0d4")
	_sun.light_energy = 1.48
	_sun.light_volumetric_fog_energy = 1.75
	_sun.light_angular_distance = 0.85
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.6
	_sun.shadow_blur = 1.85
	_sun.directional_shadow_max_distance = 260.0
	_sun.directional_shadow_fade_start = 0.82
	_sun.directional_shadow_blend_splits = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_split_1 = 0.08
	_sun.directional_shadow_split_2 = 0.22
	_sun.directional_shadow_split_3 = 0.52
	_sun.directional_shadow_pancake_size = 24.0
	add_child(_sun)

func _build_camera() -> void:
	var ground := world_map.get_height(start_position.x, start_position.z)
	if player_mode and ResourceLoader.exists(SettlementData.character_path("humano", "masculino")):
		player = load(SettlementData.character_path("humano", "masculino")).instantiate()
		player.set_script(load("res://world/player/player_controller.gd"))
		player.position = Vector3(start_position.x, ground + 2.0, start_position.z)
		add_child(player)
		player.world_map = world_map
		player.setup_mount()
		# Estaciona o Cavalo e a Carroça logo à frente do spawn, na praça de Asmeridios!
		var park_x := start_position.x - 5.5
		var park_z := start_position.z - 8.0
		var park_y := world_map.get_height(park_x, park_z) + 0.04
		player.park_mount_at(Vector3(park_x, park_y, park_z), 0.55, true)
		camera_rig = player
	else:
		camera_rig = Node3D.new()
		camera_rig.name = "CameraRig"
		camera_rig.position = Vector3(start_position.x, ground + 40.0, start_position.z)
		add_child(camera_rig)
		var cam := SpectatorCamera.new()
		cam.name = "Camera"
		camera_rig.add_child(cam)
		cam.current = true

func _build_streaming() -> void:
	chunk_manager = ChunkManager.new()
	chunk_manager.name = "Streaming"
	add_child(chunk_manager)
	chunk_manager.setup(world_map, config, camera_rig, _terrain_mat)
	_register_scatter()
	# Garante colisão sólida imediata sob o ponto inicial antes do WorkerThreadPool preencher o resto.
	chunk_manager.ensure_chunk_loaded(start_position.x, start_position.z)

func _register_scatter() -> void:
	var nature := "res://assets/packs/nature_stylized/glTF/"
	var ult := "res://assets/packs/nature_ultimate/glTF/"
	# Escalas calibradas em metros reais em relação ao personagem (1,80 m):
	# - Árvores: 15 a 36 m de altura (imponentes sobre o jogador e casas)
	# - Arbustos: 0,85 a 1,35 m (altura da cintura/peito)
	# - Grama curta/alta: 0,30 a 0,68 m (tornozelo/joelho)
	# - Flores/trevos/samambaias: 0,25 a 0,75 m (nunca maiores que o jogador!)

	# Humanos: bosques densos + árvores esparsas nos campos, rochas, arbustos floridos e tapete rico de grama/flores.
	# Mesmas 10 camadas consolidadas (zero draw calls extras, mas muito mais vida sem vazios).
	_add_scatter(&"humano", [
		_entry(nature + "CommonTree_1.gltf", 24, 2.1, 3.1, true, 0.30, 1.0),
		_entry(nature + "CommonTree_2.gltf", 16, 1.9, 2.9, true, 0.0, 1.0),
		_entry(ult + "BirchTree_1.gltf", 16, 2.3, 3.4, true, 0.20, 1.0),
		_entry(nature + "Rock_Medium_1.gltf", 14, 1.1, 2.3, true),
		_entry(nature + "Bush_Common.gltf", 28, 0.52, 0.84, false),
		_entry(nature + "Bush_Common_Flowers.gltf", 22, 0.50, 0.80, false),
		_entry(nature + "Grass_Common_Short.gltf", 175, 0.25, 0.40, false),
		_entry(nature + "Grass_Common_Tall.gltf", 75, 0.28, 0.42, false),
		_entry(nature + "Flower_3_Group.gltf", 48, 0.16, 0.28, false),
		_entry(ult + "Flower_1_Clump.gltf", 28, 0.48, 0.80, false),
	])
	# Dracônicos: encostas vulcânicas com árvores mortas imponentes, grandes rochas basálticas e vegetação seca.
	_add_scatter(&"draconiano", [
		_entry(nature + "DeadTree_1.gltf", 20, 1.8, 2.7, true, 0.18, 1.0),
		_entry(ult + "DeadTree_6.gltf", 14, 2.3, 3.3, true),
		_entry(nature + "Rock_Medium_1.gltf", 26, 1.3, 2.9, true),
		_entry(nature + "Rock_Medium_3.gltf", 20, 1.3, 2.8, true),
		_entry(nature + "Pebble_Square_1.gltf", 44, 0.9, 1.9, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 52, 0.26, 0.44, false),
		_entry(nature + "Plant_1.gltf", 28, 0.32, 0.52, false),
	])
	# Orcs: pântano denso com árvores retorcidas colossais, samambaias/fungos em escala natural e junco.
	_add_scatter(&"orc", [
		_entry(nature + "TwistedTree_1.gltf", 22, 1.35, 2.05, true, 0.22, 1.0),
		_entry(nature + "TwistedTree_3.gltf", 18, 1.35, 2.00, true),
		_entry(nature + "DeadTree_2.gltf", 12, 1.65, 2.40, true),
		_entry(nature + "Rock_Medium_2.gltf", 13, 1.0, 2.0, true),
		_entry(nature + "Bush_Common.gltf", 32, 0.55, 0.88, false),
		_entry(nature + "Fern_1.gltf", 58, 0.20, 0.34, false),
		_entry(nature + "Mushroom_Common.gltf", 42, 0.45, 0.80, false),
		_entry(nature + "Plant_7_Big.gltf", 26, 0.85, 1.35, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 120, 0.28, 0.45, false),
	])
	# Elfos: floresta sagrada monumental (32 a 52 m), tapete denso de samambaias e flores silvestres.
	_add_scatter(&"elfo", [
		_entry(nature + "CommonTree_3.gltf", 22, 3.4, 5.2, true, 0.14, 1.0),
		_entry(ult + "MapleTree_1.gltf", 18, 3.3, 4.8, true),
		_entry(ult + "BirchTree_4.gltf", 16, 3.8, 5.4, true, 0.20, 1.0),
		_entry(nature + "Rock_Medium_2.gltf", 12, 1.1, 2.2, true),
		_entry(nature + "Bush_Common_Flowers.gltf", 34, 0.52, 0.84, false),
		_entry(nature + "Fern_1.gltf", 65, 0.20, 0.35, false),
		_entry(nature + "Flower_4_Group.gltf", 46, 0.14, 0.24, false),
		_entry(ult + "Flower_2_Clump.gltf", 30, 0.55, 0.90, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 125, 0.25, 0.42, false),
	])
	# Anões: pinheiros alpinos altíssimos (18 a 32 m) e grandes blocos de granito.
	_add_scatter(&"anao", [
		_entry(nature + "Pine_1.gltf", 26, 2.2, 3.3, true, 0.18, 1.0, 200.0),
		_entry(nature + "Pine_3.gltf", 22, 2.2, 3.3, true, 0.0, 1.0, 200.0),
		_entry(nature + "Pine_4.gltf", 16, 1.9, 2.8, true, 0.22, 1.0, 200.0),
		_entry(nature + "Rock_Medium_1.gltf", 24, 1.3, 2.8, true),
		_entry(nature + "Rock_Medium_2.gltf", 20, 1.3, 2.6, true),
		_entry(nature + "Pebble_Square_1.gltf", 36, 0.9, 1.8, false),
		_entry(nature + "Grass_Common_Short.gltf", 80, 0.22, 0.35, false, 0.0, 1.0, 190.0),
	])
	# Sombrios: floresta morta acinzentada e roxa, troncos retorcidos/secos altos e fungos violeta.
	_add_scatter(&"sombrio", [
		_entry(nature + "DeadTree_2.gltf", 26, 2.0, 3.1, true),
		_entry(ult + "DeadTree_8.gltf", 22, 2.6, 3.8, true),
		_entry(nature + "TwistedTree_2.gltf", 18, 1.45, 2.25, true, 0.20, 1.0),
		_entry(nature + "Rock_Medium_1.gltf", 20, 1.2, 2.6, true),
		_entry(nature + "Mushroom_Common.gltf", 52, 0.48, 0.90, false),
		_entry(nature + "Plant_7_Big.gltf", 26, 0.85, 1.35, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 85, 0.24, 0.40, false),
		_entry(nature + "Pebble_Square_3.gltf", 28, 0.9, 1.6, false),
	])

func _entry(path: String, density: int, min_s: float, max_s: float, shadow: bool = true,
		cluster_min: float = 0.0, cluster_max: float = 1.0, max_height: float = 999.0) -> Dictionary:
	return {
		"path": path, "density": density, "min_scale": min_s, "max_scale": max_s,
		"shadow": shadow, "collide": false, "collider_radius": 0.35, "collider_height": 3.0,
		"cluster_min": cluster_min, "cluster_max": cluster_max, "max_height": max_height,
	}

## Espécies sólidas medidas diretamente nos glTFs:
## - Árvores: cilindro calibrado ao raio real do tronco (y = 0,1..2,0 m).
## - Rochas: caixa rotacionada calibrada ao AABB real (com centro deslocado).
const SOLID_TREES := {
	"CommonTree": [0.56, 6.0], "Pine": [0.58, 6.0], "TwistedTree": [1.28, 6.5],
	"DeadTree": [0.64, 5.5], "MapleTree": [0.42, 5.5], "BirchTree": [0.34, 5.5],
}
const SOLID_ROCKS := {
	"Rock_Medium_1": {"size": Vector3(2.85, 2.00, 2.65), "offset": Vector3(-0.11, 0.90, 0.34)},
	"Rock_Medium_2": {"size": Vector3(2.70, 1.75, 2.20), "offset": Vector3(-0.19, 0.86, 0.08)},
	"Rock_Medium_3": {"size": Vector3(3.05, 2.05, 3.10), "offset": Vector3(-0.11, 0.86, 0.85)},
}

## Camadas de distância otimizadas:
## - Rasteiras (grama/flores/pedrinhas/fungos): só LOD 0 (<= 230 m), visível até 135 m.
## - Médias (arbustos/rochas): LOD 0..1 (<= 380 m), visível até 310 m.
## - Árvores: LOD 0..2 (<= 540 m), visível até 500 m, sombras só no LOD 0.
const SHORT_RANGE := ["Grass", "Flower", "Clover", "Fern", "Mushroom", "Plant", "Petal", "Pebble"]
const MID_RANGE := ["Bush", "Rock_Medium"]

func _add_scatter(biome: StringName, entries: Array) -> void:
	var valid: Array = []
	for e in entries:
		if AssetLoader.exists(e["path"]):
			var base := String(e["path"]).get_file().get_basename()
			if SOLID_ROCKS.has(base):
				var rk: Dictionary = SOLID_ROCKS[base]
				e["collide"] = true
				e["collider_type"] = "box"
				e["collider_size"] = rk["size"]
				e["collider_offset"] = rk["offset"]
			else:
				for key in SOLID_TREES:
					if base.begins_with(key):
						e["collide"] = true
						e["collider_type"] = "cylinder"
						e["collider_radius"] = SOLID_TREES[key][0]
						e["collider_height"] = SOLID_TREES[key][1]
						break
			var is_short := false
			for key in SHORT_RANGE:
				if base.begins_with(key):
					is_short = true
					break
			var is_mid := false
			if not is_short:
				for key in MID_RANGE:
					if base.begins_with(key):
						is_mid = true
						break
			if is_short:
				e["max_lod"] = 0
				e["max_dist"] = 230.0
				e["vis_end"] = 135.0
				e["shadow"] = false
			elif is_mid:
				e["max_lod"] = 1
				e["max_dist"] = 380.0
				e["vis_end"] = 310.0
			else:
				e["max_lod"] = 2
				e["max_dist"] = 540.0
				e["vis_end"] = 500.0
			valid.append(e)
	chunk_manager.register_scatter(biome, valid)

func _build_horizon() -> void:
	world_horizon = WorldHorizonScript.new()
	world_horizon.name = "Horizonte"
	add_child(world_horizon)
	world_horizon.setup(world_map, chunk_manager, camera_rig)

func _build_waterways() -> void:
	waterways_builder = WaterwaysBuilder.new()
	waterways_builder.name = "Rios"
	add_child(waterways_builder)
	waterways_builder.setup(world_map, _water_mat, _magma_mat, _swamp_mat, camera_rig)
	if waterways_builder.lake_material != null:
		planar_reflection = PlanarReflectionScript.new()
		planar_reflection.name = "ReflexoPlanarLago"
		add_child(planar_reflection)
		planar_reflection.setup(
			world_map.lake.get("centro", Vector2(0.0, -150.0)) as Vector2,
			float(world_map.lake.get("nivel", 2.0)),
			waterways_builder.lake_material)

func _build_ocean() -> void:
	# Camada próxima detalhada (2400×2400 m, células de 25 m) acompanha a câmera para ondas nítidas na costa.
	var near_plane := PlaneMesh.new()
	near_plane.size = Vector2(2400.0, 2400.0)
	near_plane.subdivide_width = 96
	near_plane.subdivide_depth = 96
	_ocean_near = MeshInstance3D.new()
	_ocean_near.name = "OceanoProximo"
	_ocean_near.mesh = near_plane
	_ocean_near.material_override = _water_mat
	_ocean_near.position.y = 0.0
	_ocean_near.layers = 2
	_ocean_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ocean_near.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_ocean_near)

	# Camada distante até o horizonte (sem deslocamento vertical para evitar z-fighting com a camada próxima).
	_ocean_far_mat = _water_mat.duplicate() as ShaderMaterial
	_ocean_far_mat.set_shader_parameter("wave_strength", 0.0)
	var far_plane := PlaneMesh.new()
	far_plane.size = Vector2(26000.0, 26000.0)
	far_plane.subdivide_width = 16
	far_plane.subdivide_depth = 16
	var far_mi := MeshInstance3D.new()
	far_mi.name = "OceanoDistante"
	far_mi.mesh = far_plane
	far_mi.material_override = _ocean_far_mat
	far_mi.position.y = -0.45
	far_mi.layers = 2
	far_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(far_mi)

func _build_settlements() -> void:
	settlement_streamer = SettlementStreamer.new()
	settlement_streamer.name = "Assentamentos"
	add_child(settlement_streamer)
	settlement_streamer.setup(world_map, camera_rig)
	wilderness_homesteads = WildernessHomesteadsScript.new()
	wilderness_homesteads.name = "CabanasMundo"
	add_child(wilderness_homesteads)
	wilderness_homesteads.setup(world_map, camera_rig)

func _build_landmarks() -> void:
	world_landmarks = WorldLandmarksScript.new()
	world_landmarks.name = "Marcos"
	add_child(world_landmarks)
	world_landmarks.setup(world_map, _magma_mat, camera_rig)

func _build_caravans() -> void:
	world_caravans = WorldCaravansScript.new()
	world_caravans.name = "Caravanas"
	add_child(world_caravans)
	world_caravans.setup(world_map, camera_rig)

func _build_lake_ferry() -> void:
	if world_landmarks == null:
		return
	lake_ferry = LakeFerryScript.new()
	lake_ferry.name = "BalsaLago"
	add_child(lake_ferry)
	lake_ferry.setup(camera_rig, chunk_manager, world_landmarks.ferry_stops)
	lake_ferry.ferry_traveled.connect(func(dest_name: String): _show_toast("Travessia de balsa: " + dest_name))

func _build_pois() -> void:
	world_pois = WorldPOIScript.new()
	world_pois.name = "PontosDeInteresse"
	add_child(world_pois)
	world_pois.setup(world_map, camera_rig)

func _build_enemies() -> void:
	world_enemies = WorldEnemiesScript.new()
	world_enemies.name = "InimigosMundo"
	add_child(world_enemies)
	world_enemies.setup(world_map, camera_rig)

func _build_fauna() -> void:
	world_fauna = WorldFaunaScript.new()
	world_fauna.name = "FaunaMundo"
	add_child(world_fauna)
	world_fauna.setup(world_map, camera_rig)

func _build_atmosphere() -> void:
	world_atmosphere = WorldAtmosphereScript.new()
	world_atmosphere.name = "Atmosfera"
	add_child(world_atmosphere)
	world_atmosphere.setup(world_map, camera_rig, _environment, _sun, _sky_mat)
	var all_water_mats: Array[ShaderMaterial] = []
	if waterways_builder != null:
		all_water_mats.append_array(waterways_builder.water_materials)
	if _ocean_far_mat != null and not all_water_mats.has(_ocean_far_mat):
		all_water_mats.append(_ocean_far_mat)
	world_atmosphere.set_water_materials(all_water_mats)

func _build_audio() -> void:
	world_audio = WorldAudioScript.new()
	world_audio.name = "AudioAmbiente"
	add_child(world_audio)
	world_audio.setup(world_map, camera_rig, world_atmosphere)

func _build_effects() -> void:
	world_effects = WorldEffectsScript.new()
	world_effects.name = "EfeitosSolo"
	add_child(world_effects)
	world_effects.setup(world_map, camera_rig, world_atmosphere)

func _build_postfx() -> void:
	camera_postfx = CameraPostFXScript.new()
	camera_postfx.name = "CameraPostFX"
	add_child(camera_postfx)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# HUD compacto no canto inferior esquerdo, abaixo do retrato e da barra de combate.
	var hud_panel := PanelContainer.new()
	hud_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_panel.offset_left = 14
	hud_panel.offset_top = -30
	hud_panel.offset_right = 880
	hud_panel.offset_bottom = -6
	hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hud_style := StyleBoxFlat.new()
	hud_style.bg_color = Color(0.02, 0.03, 0.06, 0.55)
	hud_style.border_color = Color(0.45, 0.60, 0.85, 0.20)
	hud_style.set_border_width_all(1)
	hud_style.set_corner_radius_all(6)
	hud_style.content_margin_left = 10
	hud_style.content_margin_right = 10
	hud_style.content_margin_top = 3
	hud_style.content_margin_bottom = 3
	hud_panel.add_theme_stylebox_override("panel", hud_style)
	layer.add_child(hud_panel)

	hud = Label.new()
	hud.add_theme_font_size_override("font_size", 11)
	hud.add_theme_color_override("font_color", Color(0.80, 0.86, 0.94, 0.90))
	hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	hud.add_theme_constant_override("shadow_offset_x", 1)
	hud.add_theme_constant_override("shadow_offset_y", 1)
	hud.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud_panel.add_child(hud)

	# Aviso temporário acima da barra de armas/habilidades (sem sobrepor os slots).
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -420.0
	_toast.offset_right = 420.0
	_toast.offset_top = -176.0
	_toast.offset_bottom = -142.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_toast.add_theme_constant_override("shadow_offset_x", 1)
	_toast.add_theme_constant_override("shadow_offset_y", 1)
	_toast.modulate.a = 0.0
	layer.add_child(_toast)
	Graphics.auto_quality_changed.connect(_show_toast)
	if player != null and player.has_signal("mount_status_changed"):
		player.mount_status_changed.connect(_show_toast)
	if world_landmarks != null and world_landmarks.has_signal("bridge_event"):
		world_landmarks.bridge_event.connect(_show_toast)
	if world_atmosphere != null and world_atmosphere.has_signal("weather_changed"):
		world_atmosphere.weather_changed.connect(func(_wid: StringName, wlabel: String): _show_toast("Clima: " + wlabel))
	if world_atmosphere != null and world_atmosphere.has_signal("sky_phenomenon_changed"):
		world_atmosphere.sky_phenomenon_changed.connect(_on_sky_phenomenon_changed)
	if player != null:
		_show_toast("Seu Cavalo e Carroça estão na praça de Asmeridios à frente! ([E]/[G] Carroça · [H] Cavalo)")

func _show_toast(message: String) -> void:
	if _toast == null:
		return
	_toast.text = message
	_toast.modulate.a = 1.0
	_toast_time = 6.0

func _process(delta: float) -> void:
	_autosave_time += delta
	if _autosave_time >= 30.0:
		_autosave_time = 0.0
		_save_profile()
	if _toast_time > 0.0:
		_toast_time = maxf(_toast_time - delta, 0.0)
		if _toast != null:
			_toast.modulate.a = minf(_toast_time, 1.0)
	if hud == null or world_map == null or camera_rig == null:
		return
	var p := camera_rig.global_position
	AssetLoader.update_wind_actor(p)
	if _ocean_near != null:
		_ocean_near.position.x = floorf(p.x / 25.0) * 25.0
		_ocean_near.position.z = floorf(p.z / 25.0) * 25.0
	var biome := world_map.get_biome_id(p.x, p.z)
	var biome_nome := "?"
	for b in config.biomes:
		if b.id == biome:
			biome_nome = b.display_name
	var weather_txt: String = world_atmosphere.weather_label() if (world_atmosphere != null and world_atmosphere.has_method("weather_label")) else ""
	var sky_txt: String = world_atmosphere.sky_phenomenon_label() if (world_atmosphere != null and world_atmosphere.has_method("sky_phenomenon_label")) else ""
	var region_txt := ("%s (%s)" % [biome_nome, weather_txt]) if weather_txt != "" else biome_nome
	region_txt += " · " + WorldSeasons.season_short_label()
	if sky_txt != "":
		region_txt += " · " + sky_txt
	var gold_txt := ("  ·  %d ouro" % player_profile.gold) if player_profile != null else ""
	hud.text = "%s%s  ·  x %.0f z %.0f  ·  %s Mapa · [U] Casa · [O] Cozinha · [J] Eventos · [F1] Guia de Teclas" % [
		region_txt, gold_txt, p.x, p.z, Settings.key_label(&"map")]

func _build_map_overlay() -> void:
	_map_texture = ImageTexture.create_from_image(world_map.build_map_image())
	map_overlay = MapOverlay.new()
	add_child(map_overlay)
	map_overlay.setup(world_map, camera_rig, _map_texture)
	map_overlay.fast_travel_requested.connect(_fast_travel_to)

func _build_hud_extras() -> void:
	hud_extras = WorldHudExtrasUI.new()
	hud_extras.name = "HudNavegacao"
	add_child(hud_extras)
	hud_extras.setup(world_map, camera_rig, world_atmosphere, _map_texture)
	hud_extras.profile_changed.connect(_save_profile)
	if map_overlay != null:
		map_overlay.waypoint_changed.connect(hud_extras.set_waypoint)
		map_overlay.fog_state_changed.connect(hud_extras.set_fog_overlay)
		map_overlay.pins_changed.connect(hud_extras.set_custom_pins)
		map_overlay.profile_changed.connect(_save_profile)
		hud_extras.set_fog_overlay(map_overlay.get_fog_texture(), map_overlay.is_fog_enabled())
		hud_extras.set_fog_checker(Callable(map_overlay, "is_world_pos_explored"))
		hud_extras.waypoint_arrived.connect(_on_waypoint_arrived)
	if world_landmarks != null and world_landmarks.has_signal("bridge_state_changed"):
		world_landmarks.bridge_state_changed.connect(_on_bridge_state_changed)

func _on_waypoint_arrived(label_name: String) -> void:
	if map_overlay != null and map_overlay.has_method("clear_waypoint"):
		map_overlay.clear_waypoint()
	_show_toast("Destino alcançado: " + label_name)

func _on_bridge_state_changed(bridge_id: String, broken: bool) -> void:
	if map_overlay != null and map_overlay.has_method("set_bridge_broken"):
		map_overlay.set_bridge_broken(bridge_id, broken)
	if hud_extras != null and hud_extras.has_method("set_bridge_broken"):
		hud_extras.set_bridge_broken(bridge_id, broken)
	if world_caravans != null and world_caravans.has_method("set_bridge_broken"):
		world_caravans.set_bridge_broken(bridge_id, broken)

## Viagem rápida para a Waystone de uma capital a partir do mapamundi.
func _fast_travel_to(pos2: Vector2, settlement_name: String) -> void:
	if camera_rig == null or world_map == null:
		return
	if sailing_system != null and sailing_system.is_sailing:
		sailing_system.force_disembark()
	if world_interiors != null and world_interiors.is_inside_interior():
		world_interiors.force_exit_interior()
	if player_house != null and player_house.is_inside_house():
		player_house.force_exit_house()
	if world_secrets_night != null and world_secrets_night.is_inside_grotto():
		world_secrets_night.force_exit_grotto()
	var dest_x := pos2.x + 11.0
	var dest_z := pos2.y + 11.0
	if settlement_name == "Minha Casa" and player_house != null and player_house.has_house():
		var d2: Vector2 = player_house.get_front_door_pos2()
		dest_x = d2.x
		dest_z = d2.y
	if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
		chunk_manager.ensure_chunk_loaded(dest_x, dest_z)
	var gh := world_map.get_height(dest_x, dest_z)
	camera_rig.global_position = Vector3(dest_x, gh + 1.5, dest_z)
	if player != null:
		player.velocity = Vector3.ZERO
	if map_overlay != null and map_overlay.has_method("on_fast_traveled"):
		map_overlay.on_fast_traveled(Vector2(dest_x, dest_z))
	_show_toast("Viagem rápida: " + settlement_name)

func _exit_tree() -> void:
	_save_profile()
	Graphics.unregister_world()

## Aba do jogador (tecla Q): perfil, atributos e equipamentos.
func _build_player_panel() -> void:
	if player == null:
		return
	player_profile = PlayerProfile.new()
	var saved := Account.load_local_profile()
	if saved.is_empty():
		player_profile.setup(
			str(player.get_meta("raca", "Humano")),
			str(player.get_meta("genero", "Masculino")),
			Settings.player_name)
		_grant_debug_starter_kit(player_profile)
	else:
		Account.apply_snapshot(player_profile, saved)
	player_panel = PlayerPanelUI.new()
	add_child(player_panel)
	player_panel.setup(player_profile, player)
	player.set_meta("profile", player_profile)

## Kit de teste (apenas build de depuração): dá itens reais do catálogo para
## exercitar inventário, equipamento e consumo permanente sem esperar drops.
func _grant_debug_starter_kit(profile: PlayerProfile) -> void:
	if not OS.is_debug_build():
		return
	for id in ["espada_comum", "arco_epica", "varinha_lendaria", "martelo_comum"]:
		var item := ItemCatalog.create_instance(id)
		if item != null:
			profile.inventory.add_item(item)
	for id in ["livro_comum_01", "livro_epico_01", "livro_lendario_01"]:
		var book := ItemCatalog.create_instance(id)
		if book != null:
			profile.inventory.add_item(book)

## Liga o combate PvP ao jogador: Fighter, controlador, alvo, teclas e HUD.
func _build_player_combat() -> void:
	if player == null or player_profile == null:
		return
	fighter = Fighter.new()
	fighter.name = "Fighter"
	player.add_child(fighter)
	fighter.setup(player_profile, player, 1, PvpRules.mode("pvp_livre"))

	combat_controller = CombatController.new()
	combat_controller.name = "Combat"
	combat_controller.profile = player_profile
	player.add_child(combat_controller)
	combat_controller.sync_from_profile()
	weapon_attachment = WeaponAttachment.new()
	weapon_attachment.name = "WeaponAttachment"
	weapon_attachment.combat = combat_controller
	player.add_child(weapon_attachment)
	weapon_attachment.setup(player, player_profile)
	player_panel.equipment_changed.connect(_on_equipment_changed)
	player_panel.inventory_changed.connect(_on_inventory_changed)
	player_panel.panel_closed.connect(_save_profile)

	weapon_manager = WeaponManager.new()
	weapon_manager.name = "WeaponManager"
	player.add_child(weapon_manager)
	weapon_manager.setup(player_profile, combat_controller, fighter, weapon_attachment)

	skill_manager = SkillManager.new()
	skill_manager.name = "SkillManager"
	player.add_child(skill_manager)
	skill_manager.setup(combat_controller, weapon_manager)

	vfx_manager = VFXManager.new()
	vfx_manager.name = "CombatVFX"
	add_child(vfx_manager)
	vfx_manager.setup(self)

	target_lock = TargetLock.new()
	target_lock.name = "TargetLock"
	player.add_child(target_lock)
	target_lock.setup(player)

	combat_input = CombatInput.new()
	combat_input.name = "CombatInput"
	player.add_child(combat_input)
	combat_input.setup(player, fighter, combat_controller, target_lock, weapon_manager, skill_manager)

	combat_hud = CombatHUDUI.new()
	add_child(combat_hud)
	combat_hud.setup(player_profile, fighter, combat_controller, target_lock, weapon_manager, skill_manager)
	Account.progress_restored.connect(_on_progress_restored)

## Sistemas de mundo vivo ligados ao perfil/combate do jogador (Pacotes C e A):
## Barco à Vela + Estaleiro, Rotas Comerciais, Fogueira de Viajante e Eventos Dinâmicos.
func _build_world_systems() -> void:
	sailing_system = SailingSystemScript.new()
	sailing_system.name = "NavegacaoBarco"
	add_child(sailing_system)
	sailing_system.setup(world_map, camera_rig, player_profile, world_atmosphere)
	sailing_system.status_message.connect(_show_toast)
	sailing_system.profile_changed.connect(_save_profile)
	if lake_ferry != null:
		lake_ferry.sailing_system = sailing_system
	if map_overlay != null and map_overlay.has_method("set_sailing_system"):
		map_overlay.set_sailing_system(sailing_system)
	if hud_extras != null and hud_extras.has_method("set_sailing_system"):
		hud_extras.set_sailing_system(sailing_system)

	trade_routes = TradeRoutesScript.new()
	trade_routes.name = "RotasComerciais"
	add_child(trade_routes)
	trade_routes.setup(world_map, camera_rig, player_profile)
	trade_routes.status_message.connect(_show_toast)
	trade_routes.profile_changed.connect(_save_profile)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		trade_routes.route_waypoint_requested.connect(map_overlay.set_waypoint)

	traveler_camp = TravelerCampScript.new()
	traveler_camp.name = "AcampamentoViajante"
	add_child(traveler_camp)
	traveler_camp.setup(world_map, camera_rig, fighter, world_atmosphere, player_profile, combat_controller)
	traveler_camp.status_message.connect(_show_toast)
	traveler_camp.profile_changed.connect(_save_profile)

	world_events = WorldEventsScript.new()
	world_events.name = "EventosMundiais"
	add_child(world_events)
	world_events.setup(world_map, camera_rig, player_profile, world_landmarks, world_atmosphere)
	world_events.status_message.connect(_show_toast)
	world_events.profile_changed.connect(_save_profile)
	world_events.event_started.connect(_on_world_event_started)
	world_events.event_ended.connect(_on_world_event_ended)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		world_events.waypoint_requested.connect(map_overlay.set_waypoint)

	# Pacote F: Pesca, Mineração e Forja & Ferreiro
	world_professions = WorldProfessionsScript.new()
	world_professions.name = "ProfissoesMundo"
	add_child(world_professions)
	world_professions.setup(world_map, camera_rig, player_profile, sailing_system)
	world_professions.status_message.connect(_show_toast)
	world_professions.profile_changed.connect(_save_profile)
	world_professions.equipment_upgraded.connect(_on_equipment_changed)

	# Pacote G: Mercadores Reais, Customização (Barco/Cavalo) e Quadro de Caçadas
	world_merchants = WorldMerchantsScript.new()
	world_merchants.name = "MercadoresECacadas"
	add_child(world_merchants)
	world_merchants.setup(world_map, camera_rig, player_profile, sailing_system)
	world_merchants.status_message.connect(_show_toast)
	world_merchants.profile_changed.connect(_save_profile)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		world_merchants.waypoint_requested.connect(map_overlay.set_waypoint)

	# Pacote H: Barra de Chefe, Poções Rápidas [5]/[6] e Arena de Duelo
	world_combat_polish = WorldCombatPolishScript.new()
	world_combat_polish.name = "CombateEArena"
	add_child(world_combat_polish)
	world_combat_polish.setup(world_map, camera_rig, player_profile, fighter)
	world_combat_polish.status_message.connect(_show_toast)
	world_combat_polish.profile_changed.connect(_save_profile)

	# Pacote I: Tavernas Entráveis nas 6 Capitais e 3 Masmorras
	world_interiors = WorldInteriorsScript.new()
	world_interiors.name = "InterioresEMasmorras"
	add_child(world_interiors)
	world_interiors.setup(world_map, camera_rig, player_profile, fighter, chunk_manager)
	world_interiors.status_message.connect(_show_toast)
	world_interiors.profile_changed.connect(_save_profile)

	# Pacote J: NPCs Sábios com Lore/Rumores e Morte/Ressurreição
	world_dialogues = WorldDialoguesScript.new()
	world_dialogues.name = "DialogosSabios"
	add_child(world_dialogues)
	world_dialogues.setup(world_map, camera_rig, player_profile)
	world_dialogues.status_message.connect(_show_toast)
	world_dialogues.profile_changed.connect(_save_profile)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		world_dialogues.waypoint_requested.connect(map_overlay.set_waypoint)

	world_death_respawn = WorldDeathRespawnScript.new()
	world_death_respawn.name = "MorteERessurreicao"
	add_child(world_death_respawn)
	world_death_respawn.setup(world_map, camera_rig, fighter, chunk_manager,
		traveler_camp, sailing_system, world_interiors)
	world_death_respawn.status_message.connect(_show_toast)

	# Exploração Viva: Santuários interativos, Torres reveladoras, Baús, Puzzles Rúnicos e Ervas
	world_exploration = WorldExplorationScript.new()
	world_exploration.name = "ExploracaoViva"
	add_child(world_exploration)
	world_exploration.setup(world_map, camera_rig, player_profile, fighter, combat_controller, chunk_manager)
	world_exploration.status_message.connect(_show_toast)
	world_exploration.profile_changed.connect(_save_profile)
	world_exploration.secrets_updated.connect(_refresh_revealed_secrets)
	if map_overlay != null and map_overlay.has_method("set_profile"):
		map_overlay.set_profile(player_profile)
		world_exploration.tower_synced.connect(map_overlay.on_tower_synced)
		world_exploration.shrine_discovered.connect(map_overlay.on_shrine_discovered)
	if hud_extras != null and hud_extras.has_method("set_profile"):
		hud_extras.set_profile(player_profile)
	_refresh_revealed_secrets()

	# Pacote 4: Arquipélago Oceânico (4 Ilhas Exploráveis), Faróis Costeiros e Baús Raros
	world_archipelago = WorldArchipelagoScript.new()
	world_archipelago.name = "ArquipelagoOceanico"
	add_child(world_archipelago)
	world_archipelago.setup(world_map, camera_rig, player_profile)
	world_archipelago.status_message.connect(_show_toast)
	world_archipelago.profile_changed.connect(_save_profile)

	# Pacote 6: Portões de Fronteira, Ruínas Monumentais e Relva/Flores 3D Interativas
	world_monuments = WorldMonumentsScript.new()
	world_monuments.name = "MonumentosERelva"
	add_child(world_monuments)
	world_monuments.setup(world_map, camera_rig)

	# Construção de Casa do Jogador ([U]): posicionamento livre, 5 etapas 3D, anexos, interior com Baú/Cama/Troféus
	player_house = PlayerHouseScript.new()
	player_house.name = "CasaDoJogador"
	add_child(player_house)
	player_house.status_message.connect(_show_toast)
	player_house.profile_changed.connect(_save_profile)
	player_house.inventory_changed.connect(_on_house_inventory_changed)
	player_house.house_updated.connect(_on_player_house_updated)
	if world_professions != null and world_professions.has_method("open_remote_forge"):
		player_house.forge_requested.connect(world_professions.open_remote_forge)
	player_house.setup(world_map, camera_rig, player_profile, fighter, world_atmosphere, chunk_manager)

	# Reputação dos 6 Reinos ([Y]): patentes, descontos em mercadores e títulos
	world_reputation = WorldReputationScript.new()
	world_reputation.name = "ReputacaoReinos"
	add_child(world_reputation)
	world_reputation.status_message.connect(_show_toast)
	world_reputation.profile_changed.connect(_save_profile)
	world_reputation.setup(player_profile)

	# Pacote 1: 4 Grutas Secretas atrás das Cachoeiras & Feira Noturna das Lanternas
	world_secrets_night = WorldSecretsNightScript.new()
	world_secrets_night.name = "GrutasEFeiraNoturna"
	add_child(world_secrets_night)
	world_secrets_night.status_message.connect(_show_toast)
	world_secrets_night.profile_changed.connect(_save_profile)
	world_secrets_night.night_fair_updated.connect(_on_night_fair_updated)
	world_secrets_night.setup(world_map, camera_rig, player_profile, world_atmosphere, chunk_manager)

	# Pacote 3: Oceanos Vivos — 8 Naufrágios Submersos, 6 Cardumes Raros e Leviatã dos Mares
	world_oceans = WorldOceansScript.new()
	world_oceans.name = "OceanosVivos"
	add_child(world_oceans)
	world_oceans.status_message.connect(_show_toast)
	world_oceans.profile_changed.connect(_save_profile)
	world_oceans.setup(world_map, camera_rig, player_profile)

	# Estações do Ano ([F9]): Primavera, Verão, Outono e Inverno (neve, folhas e Lago congelado)
	world_seasons = WorldSeasonsScript.new()
	world_seasons.name = "EstacoesDoAno"
	add_child(world_seasons)
	world_seasons.status_message.connect(_show_toast)
	world_seasons.profile_changed.connect(_save_profile)
	world_seasons.season_changed.connect(_on_season_changed)
	world_seasons.setup(world_map, camera_rig, player_profile, world_atmosphere, _terrain_mat, world_horizon, sailing_system)
	if world_atmosphere != null and world_atmosphere.has_method("refresh_season_particles"):
		world_atmosphere.refresh_season_particles()
	if map_overlay != null and map_overlay.has_method("refresh_season_badge"):
		map_overlay.refresh_season_badge()

	# Item 3: Sinalização e Vida nas Estradas Reais (Placas, 4 Estalagens, Lenhadores & Pedágios)
	world_roads_life = WorldRoadsLifeScript.new()
	world_roads_life.name = "VidaNasEstradas"
	add_child(world_roads_life)
	world_roads_life.status_message.connect(_show_toast)
	world_roads_life.profile_changed.connect(_save_profile)
	world_roads_life.setup(world_map, camera_rig, player_profile, fighter, world_atmosphere)

	# Item 4: 3 Cemitérios Assombrados & Altares de Invocação
	world_cemeteries = WorldCemeteriesScript.new()
	world_cemeteries.name = "CemiteriosAssombrados"
	add_child(world_cemeteries)
	world_cemeteries.status_message.connect(_show_toast)
	world_cemeteries.profile_changed.connect(_save_profile)
	world_cemeteries.setup(world_map, camera_rig, player_profile)

	# Item 6: Vilas Dinâmicas — Invasão de Aldeias & Reconstrução com Madeira/Pedra
	world_village_raids = WorldVillageRaidsScript.new()
	world_village_raids.name = "VilasDinamicas"
	add_child(world_village_raids)
	world_village_raids.status_message.connect(_show_toast)
	world_village_raids.profile_changed.connect(_save_profile)
	world_village_raids.raid_state_changed.connect(_on_village_raid_changed)
	world_village_raids.ruined_villages_changed.connect(_on_ruined_villages_changed)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		world_village_raids.waypoint_requested.connect(map_overlay.set_waypoint)
	world_village_raids.setup(world_map, camera_rig, player_profile)

	# Item 9: Identidade Única nas 6 Capitais (Estátuas, Chafarizes, Bardo & Fogos de Artifício)
	world_capitals_life = WorldCapitalsLifeScript.new()
	world_capitals_life.name = "VidaDasCapitais"
	add_child(world_capitals_life)
	world_capitals_life.status_message.connect(_show_toast)
	world_capitals_life.setup(world_map, camera_rig, fighter)

	# Item 4: Montarias Exóticas Domáveis (Lobo Sombrio, Lagarto de Magma, Grifo Alpino · [F11])
	world_exotic_mounts = WorldExoticMountsScript.new()
	world_exotic_mounts.name = "MontariasExoticas"
	add_child(world_exotic_mounts)
	world_exotic_mounts.status_message.connect(_show_toast)
	world_exotic_mounts.profile_changed.connect(_save_profile)
	if map_overlay != null and map_overlay.has_method("set_waypoint"):
		world_exotic_mounts.waypoint_requested.connect(map_overlay.set_waypoint)
	world_exotic_mounts.setup(world_map, camera_rig, player_profile)

	# Item 5: Companheiros NPC Recrutáveis na Taverna (Guerreiro, Arqueira, Mago · [F10])
	world_companions = WorldCompanionsScript.new()
	world_companions.name = "CompanheirosNPC"
	add_child(world_companions)
	world_companions.status_message.connect(_show_toast)
	world_companions.profile_changed.connect(_save_profile)
	world_companions.setup(world_map, camera_rig, player_profile, fighter)

	# Item 9 (Culinária): Receitas Avançadas & Barra de Buffs Ativos no HUD ([O])
	world_cooking = WorldCookingScript.new()
	world_cooking.name = "CulinariaAvancada"
	add_child(world_cooking)
	world_cooking.status_message.connect(_show_toast)
	world_cooking.profile_changed.connect(_save_profile)
	world_cooking.setup(camera_rig, player_profile, fighter)

	# Aplica temas cosméticos salvos do cavalo e do barco.
	if player != null and player_profile != null and player.has_method("apply_horse_theme"):
		player.apply_horse_theme(player_profile.horse_theme)

func _on_world_event_started(info: Dictionary) -> void:
	var pos2: Vector2 = info.get("pos", Vector2.ZERO)
	var title := String(info.get("title", "Evento Mundial"))
	var col: Color = info.get("color", Color(1.0, 0.56, 0.16))
	var kind: StringName = info.get("kind", &"meteoro")
	var glyph := "★" if kind == &"meteoro" else ("🌋" if kind == &"erupcao" else ("✦" if kind == &"mercador_errante" else ("🏰" if kind == &"cerco_portao" else "⚔")))
	if map_overlay != null and map_overlay.has_method("set_world_event"):
		map_overlay.set_world_event(true, pos2, title, col, glyph)
	if hud_extras != null and hud_extras.has_method("set_world_event"):
		hud_extras.set_world_event(true, pos2, title, col)

func _on_world_event_ended(_msg: String) -> void:
	if map_overlay != null and map_overlay.has_method("set_world_event"):
		map_overlay.set_world_event(false, Vector2.ZERO, "")
	if hud_extras != null and hud_extras.has_method("set_world_event"):
		hud_extras.set_world_event(false, Vector2.ZERO, "")

func _on_player_house_updated(placed: bool, pos2: Vector2, stage: int, label_name: String) -> void:
	if map_overlay != null and map_overlay.has_method("set_player_house"):
		map_overlay.set_player_house(placed, pos2, stage, label_name)
	if hud_extras != null and hud_extras.has_method("set_player_house"):
		hud_extras.set_player_house(placed, pos2, stage)
	if world_monuments != null and world_monuments.has_method("set_house_exclusion"):
		var excl_r := float(player_house.get_exclusion_radius()) if (player_house != null and placed) else 0.0
		world_monuments.set_house_exclusion(placed, pos2, excl_r)

func _on_house_inventory_changed() -> void:
	if player_panel != null:
		player_panel._refresh_all()
	_save_profile()

func _on_night_fair_updated(active: bool, pos2: Vector2, label_name: String) -> void:
	if map_overlay != null and map_overlay.has_method("set_night_fair"):
		map_overlay.set_night_fair(active, pos2, label_name)
	if hud_extras != null and hud_extras.has_method("set_night_fair"):
		hud_extras.set_night_fair(active, pos2)

func _on_sky_phenomenon_changed(phenom_id: StringName, display_label: String) -> void:
	if phenom_id == &"aurora":
		_show_toast("🌌 A Grande Aurora Boreal ilumina os céus de Aethra!")
	elif phenom_id == &"lua_sangue":
		_show_toast("🩸 LUA DE SANGUE! Monstros concedem 2× XP e Ouro extra esta noite!")
	elif display_label != "":
		_show_toast("✨ Céu: " + display_label)

func _on_season_changed(_sidx: int, _label: String, _bonus: String) -> void:
	if world_atmosphere != null and world_atmosphere.has_method("refresh_season_particles"):
		world_atmosphere.refresh_season_particles()
	if map_overlay != null and map_overlay.has_method("refresh_season_badge"):
		map_overlay.refresh_season_badge()

func _on_village_raid_changed(active: bool, pos2: Vector2, title: String, col: Color) -> void:
	if map_overlay != null and map_overlay.has_method("set_world_event"):
		map_overlay.set_world_event(active, pos2, title, col, "🔥")
	if hud_extras != null and hud_extras.has_method("set_world_event"):
		hud_extras.set_world_event(active, pos2, title, col)

func _on_ruined_villages_changed(ruined_ids: Array) -> void:
	if map_overlay != null and map_overlay.has_method("set_ruined_villages"):
		map_overlay.set_ruined_villages(ruined_ids)

func _on_progress_restored(data: Dictionary) -> void:
	if player_profile == null:
		return
	Account.apply_snapshot(player_profile, data)
	if map_overlay != null and map_overlay.has_method("set_profile"):
		map_overlay.set_profile(player_profile)
	if hud_extras != null and hud_extras.has_method("set_profile"):
		hud_extras.set_profile(player_profile)
	_refresh_revealed_secrets()
	if player_house != null and player_house.has_method("refresh_from_profile"):
		player_house.refresh_from_profile()
	if world_seasons != null and world_seasons.has_method("refresh_from_profile"):
		world_seasons.refresh_from_profile(true)
	if world_village_raids != null and world_village_raids.has_method("refresh_from_profile"):
		world_village_raids.refresh_from_profile()
	if world_exotic_mounts != null and world_exotic_mounts.has_method("refresh_from_profile"):
		world_exotic_mounts.refresh_from_profile()
	if world_companions != null and world_companions.has_method("refresh_from_profile"):
		world_companions.refresh_from_profile()
	if world_atmosphere != null and world_atmosphere.has_method("refresh_season_particles"):
		world_atmosphere.refresh_season_particles()
	if map_overlay != null and map_overlay.has_method("refresh_season_badge"):
		map_overlay.refresh_season_badge()
	if player_panel != null:
		player_panel._refresh_all()
	if combat_controller != null:
		combat_controller.sync_from_profile()
	if weapon_attachment != null:
		weapon_attachment.refresh()
	if player != null and player.has_method("apply_horse_theme"):
		player.apply_horse_theme(player_profile.horse_theme)
	if sailing_system != null and sailing_system.has_method("apply_sail_theme"):
		sailing_system.apply_sail_theme(player_profile.sail_theme)

## Arma equipada mudou: o combate acompanha e o progresso é salvo.
func _on_equipment_changed() -> void:
	if combat_controller != null:
		combat_controller.sync_from_profile()
	if weapon_attachment != null:
		weapon_attachment.refresh()
	if player != null and player.has_method("apply_horse_theme"):
		player.apply_horse_theme(player_profile.horse_theme)
	if sailing_system != null and sailing_system.has_method("apply_sail_theme"):
		sailing_system.apply_sail_theme(player_profile.sail_theme)
	_save_profile()

func _refresh_revealed_secrets() -> void:
	if world_exploration == null or map_overlay == null:
		return
	if world_exploration.has_method("get_revealed_map_secrets") and map_overlay.has_method("set_revealed_secrets"):
		map_overlay.set_revealed_secrets(world_exploration.get_revealed_map_secrets())

func _on_inventory_changed() -> void:
	_save_profile()

## Salva o progresso real do personagem (local e, se configurado, nuvem).
func _save_profile() -> void:
	if player_profile == null:
		return
	Account.save_profile(Account.profile_snapshot(player_profile))

## Menu de pausa (ESC): continuar, configurações e sair.
func _build_pause_menu() -> void:
	pause_menu = PauseMenuUI.new()
	pause_menu.name = "Pausa"
	pause_menu.closed.connect(_save_profile)
	add_child(pause_menu)

	help_overlay = WorldHelpOverlayUI.new()
	help_overlay.name = "GuiaControles"
	add_child(help_overlay)
	help_overlay.setup()

## Painel de diagnóstico opcional (F3), ligado pelas configurações.
func _build_performance_overlay() -> void:
	var overlay := PerformanceOverlay.new()
	overlay.name = "Diagnostico"
	add_child(overlay)

## Estatísticas de desempenho para diagnóstico (chamável em tempo de execução).
func perf_stats() -> Dictionary:
	return {
		"fps": Engine.get_frames_per_second(),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objetos": Performance.get_monitor(Performance.OBJECT_COUNT),
		"memoria_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"chunks": chunk_manager.loaded_chunks(),
		"cidades": settlement_streamer.active_count(),
	}

## Captura o viewport atual, salva em res://docs/screenshots e devolve
## estatísticas de luminância/cores para validação automática do render.
func capture_debug_stats() -> Dictionary:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://docs/screenshots")
	img.save_png("res://docs/screenshots/aethra_capture.png")
	var sum := 0.0
	var count := 0
	var colors := {}
	for y in range(0, img.get_height(), 24):
		for x in range(0, img.get_width(), 24):
			var c := img.get_pixel(x, y)
			sum += c.get_luminance()
			count += 1
			colors[c.to_rgba32()] = true
	return {
		"largura": img.get_width(), "altura": img.get_height(),
		"luminancia_media": sum / maxf(count, 1),
		"cores_distintas": colors.size(),
		"chunks": chunk_manager.loaded_chunks(),
		"cidades": settlement_streamer.active_count(),
	}
