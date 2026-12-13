class_name WorldRoot
extends Node3D
## Raiz do continente de Aethra: configura biomas, gera o mapa, abre o
## streaming de chunks, monta água, assentamentos e iluminação.
## Nada dos 70 km² é carregado de uma vez.

const MapOverlay := preload("res://world/ui/world_map_overlay.gd")
const WorldHudExtrasUI := preload("res://world/ui/world_hud_extras.gd")
const WorldAtmosphereScript := preload("res://world/core/world_atmosphere.gd")
const WorldLandmarksScript := preload("res://world/core/world_landmarks.gd")
const PlayerPanelUI := preload("res://world/ui/player_panel.gd")
const CombatHUDUI := preload("res://world/ui/combat_hud.gd")
const PauseMenuUI := preload("res://world/ui/pause_menu.gd")
const PerformanceOverlay := preload("res://world/ui/performance_overlay.gd")

@export var start_position := Vector3(-3200, 0, 1420)
@export var auto_start := true
@export var player_mode := true

var config: WorldConfig
var world_map: WorldMap
var chunk_manager: ChunkManager
var settlement_streamer: SettlementStreamer
var world_atmosphere
var world_landmarks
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

var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _swamp_mat: ShaderMaterial
var _magma_mat: ShaderMaterial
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
	# Platôs sob cada assentamento: raio cobre toda a cidade + margem de grade (16 m)
	# para interpolação bilinear 100% plana em ruas, casas, praças e muralhas.
	for def in SettlementData.settlements():
		var r: float = float(def["raio"])
		world_map.flat_zones.append({
			"center": def["pos"],
			"radius": r * 1.15 + 24.0,
			"clear_radius": r + 6.0,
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
	_build_waterways()
	_build_ocean()
	_build_settlements()
	_build_landmarks()
	_build_atmosphere()
	_build_hud()
	_build_map_overlay()
	_build_hud_extras()
	_build_player_panel()
	_build_player_combat()
	_build_pause_menu()
	_build_performance_overlay()
	Graphics.register_world(_environment, _sun, chunk_manager, settlement_streamer)
	# Restauração da conta (nuvem) chega assíncrona: aplica no perfil quando o
	# sinal disparar. Fica em _ready, e não depois de um return, para de fato
	# ser conectado.
	if not Account.progress_restored.is_connected(_on_progress_restored):
		Account.progress_restored.connect(_on_progress_restored)

func _build_config() -> void:
	config = WorldConfig.new()
	config.world_seed = 20261213
	var defs := [
		_make_biome(&"humano", "Humanos", 10.0, Vector2(-3200, 1400), 1750.0, 24.0, 8.0, 0.0, 0.0,
			"#86c94a", "#dfc05e", "#8a7a5a", "#5c9a45", "#bfd4e6", "#cfd8e3"),
		_make_biome(&"draconiano", "Dracônicos", 12.0, Vector2(2900, 1900), 1850.0, 45.0, 20.0, 0.55, 0.0,
			"#3b2b2b", "#8a5a4a", "#ff7a2a", "#6b5a3a", "#ffb08a", "#e8c0a8"),
		_make_biome(&"orc", "Orcs", 11.0, Vector2(-3000, -1200), 1750.0, 8.0, 5.0, 0.0, 8.0,
			"#5f8f3a", "#2c4a3a", "#5a4a2e", "#4e7a3a", "#a8b884", "#9fb08a"),
		_make_biome(&"elfo", "Elfos", 13.0, Vector2(-600, -2200), 1900.0, 62.0, 12.0, 0.12, 0.0,
			"#4fbf6a", "#6a5a3e", "#6fe3c8", "#3f8f5a", "#b8e6d0", "#c8e0d4"),
		_make_biome(&"anao", "Anões", 12.0, Vector2(1900, -2300), 1800.0, 150.0, 30.0, 0.8, 0.0,
			"#6b6f78", "#4a4e57", "#8a7f6a", "#5a6b52", "#b8c4d4", "#c4cad4"),
		_make_biome(&"sombrio", "Sombrios", 12.0, Vector2(3300, -1200), 1800.0, 40.0, 10.0, 0.1, 0.0,
			"#4a2f5e", "#3a3340", "#b06fe3", "#5a3a6b", "#d0b8e8", "#c8b8d8"),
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
	_terrain_mat.set_shader_parameter("detail_tex", _make_detail_texture())
	_terrain_mat.set_shader_parameter("detail_strength", 0.28)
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

## Textura de detalhe procedural (pinceladas) gerada em memória.
func _make_detail_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = config.world_seed
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var img := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://world/shaders/sky_fantasy.gdshader")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color("#cfd8e3")
	env.fog_light_energy = 0.7
	env.fog_density = 0.00012
	env.fog_height = 40.0
	env.fog_height_density = 0.02
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.05
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.08
	we.environment = env
	_environment = env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, 38, 0)
	_sun.light_color = Color("#fff1d6")
	_sun.light_energy = 1.45
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 320.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(_sun)

func _build_camera() -> void:
	var ground := world_map.get_height(start_position.x, start_position.z)
	if player_mode and ResourceLoader.exists(SettlementData.character_path("humano", "masculino")):
		player = load(SettlementData.character_path("humano", "masculino")).instantiate()
		player.set_script(load("res://world/player/player_controller.gd"))
		player.position = Vector3(start_position.x, ground + 2.0, start_position.z)
		add_child(player)
		player.world_map = world_map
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

func _register_scatter() -> void:
	var nature := "res://assets/packs/nature_stylized/glTF/"
	var ult := "res://assets/packs/nature_ultimate/glTF/"
	_add_scatter(&"humano", [
		_entry(nature + "CommonTree_1.gltf", 4, 0.9, 1.3),
		_entry(nature + "CommonTree_2.gltf", 3, 0.9, 1.4),
		_entry(ult + "BirchTree_2.gltf", 2, 1.0, 1.5),
		_entry(nature + "Bush_Common.gltf", 6, 0.8, 1.2, false),
		_entry(nature + "Grass_Common_Short.gltf", 110, 0.8, 1.3, false),
		_entry(nature + "Grass_Common_Tall.gltf", 40, 0.8, 1.2, false),
		_entry(nature + "Flower_3_Group.gltf", 14, 0.8, 1.2, false),
		_entry(nature + "Clover_1.gltf", 12, 0.9, 1.3, false),
	])
	_add_scatter(&"draconiano", [
		_entry(nature + "DeadTree_1.gltf", 3, 0.7, 1.2),
		_entry(nature + "DeadTree_3.gltf", 2, 0.7, 1.1),
		_entry(nature + "Rock_Medium_1.gltf", 7, 0.8, 1.6),
		_entry(nature + "Rock_Medium_3.gltf", 4, 0.8, 1.4),
		_entry(nature + "Grass_Wispy_Short.gltf", 10, 0.6, 1.0, false),
		_entry(nature + "Bush_Common.gltf", 2, 0.7, 1.0, false),
	])
	_add_scatter(&"orc", [
		_entry(nature + "TwistedTree_1.gltf", 5, 0.9, 1.5),
		_entry(nature + "TwistedTree_4.gltf", 3, 0.8, 1.3),
		_entry(nature + "DeadTree_2.gltf", 2, 0.8, 1.2),
		_entry(nature + "Bush_Common.gltf", 10, 1.0, 1.4, false),
		_entry(nature + "Mushroom_Common.gltf", 9, 0.8, 1.3, false),
		_entry(nature + "Fern_1.gltf", 12, 0.9, 1.4, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 30, 0.8, 1.2, false),
	])
	_add_scatter(&"elfo", [
		_entry(nature + "CommonTree_3.gltf", 4, 1.6, 2.4),
		_entry(nature + "CommonTree_5.gltf", 3, 1.8, 2.6),
		_entry(ult + "MapleTree_1.gltf", 3, 1.4, 2.0),
		_entry(nature + "Bush_Common_Flowers.gltf", 8, 0.9, 1.4, false),
		_entry(nature + "Fern_1.gltf", 14, 1.0, 1.5, false),
		_entry(nature + "Flower_4_Group.gltf", 10, 0.9, 1.3, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 40, 0.8, 1.2, false),
	])
	_add_scatter(&"anao", [
		_entry(nature + "Pine_1.gltf", 5, 1.0, 1.5),
		_entry(nature + "Pine_3.gltf", 3, 1.0, 1.4),
		_entry(nature + "Rock_Medium_2.gltf", 7, 1.0, 1.8),
		_entry(nature + "Rock_Medium_3.gltf", 4, 1.0, 1.6),
		_entry(nature + "Grass_Common_Short.gltf", 22, 0.8, 1.2, false),
		_entry(nature + "Clover_1.gltf", 6, 0.8, 1.2, false),
	])
	_add_scatter(&"sombrio", [
		_entry(nature + "TwistedTree_2.gltf", 5, 1.0, 1.6),
		_entry(nature + "TwistedTree_5.gltf", 3, 0.9, 1.4),
		_entry(nature + "DeadTree_2.gltf", 5, 0.9, 1.4),
		_entry(nature + "DeadTree_4.gltf", 3, 0.8, 1.2),
		_entry(nature + "Mushroom_Common.gltf", 8, 0.9, 1.5, false),
		_entry(nature + "Plant_1.gltf", 7, 0.8, 1.2, false),
		_entry(nature + "Grass_Wispy_Short.gltf", 16, 0.7, 1.1, false),
	])

func _entry(path: String, density: int, min_s: float, max_s: float, shadow: bool = true,
		collide: bool = false, collider_radius := 0.35, collider_height := 3.0) -> Dictionary:
	return {"path": path, "density": density, "min_scale": min_s, "max_scale": max_s,
		"shadow": shadow, "collide": collide,
		"collider_radius": collider_radius, "collider_height": collider_height}

## Espécies sólidas: tronco/rocha com raio e altura de colisão.
## Arbustos, grama, flores, samambaias e fungos ficam de fora (atravessáveis).
const SOLID_SPECIES := {
	"CommonTree": [0.45, 4.5], "Pine": [0.5, 4.5], "TwistedTree": [0.55, 5.0],
	"DeadTree": [0.5, 4.5], "MapleTree": [0.5, 4.5], "BirchTree": [0.4, 4.0],
	"Rock_Medium": [0.9, 1.6],
}

## Vegetação rasteira some mais cedo (alcance curto) para economizar draw calls.
const SHORT_RANGE := ["Grass", "Flower", "Clover", "Fern", "Mushroom", "Plant", "Petal"]

func _add_scatter(biome: StringName, entries: Array) -> void:
	var valid: Array = []
	for e in entries:
		if AssetLoader.exists(e["path"]):
			var base := String(e["path"]).get_file().get_basename()
			for key in SOLID_SPECIES:
				if base.begins_with(key):
					e["collide"] = true
					e["collider_radius"] = SOLID_SPECIES[key][0]
					e["collider_height"] = SOLID_SPECIES[key][1]
					break
			var short_range := false
			for key in SHORT_RANGE:
				if base.begins_with(key):
					short_range = true
					break
			e["max_dist"] = 320.0 if short_range else 640.0
			valid.append(e)
	chunk_manager.register_scatter(biome, valid)

func _build_waterways() -> void:
	var builder := WaterwaysBuilder.new()
	builder.name = "Rios"
	add_child(builder)
	builder.setup(world_map, _water_mat, _magma_mat, _swamp_mat)

func _build_ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(18000, 18000)
	plane.subdivide_width = 128
	plane.subdivide_depth = 128
	var mi := MeshInstance3D.new()
	mi.name = "Oceano"
	mi.mesh = plane
	mi.material_override = _water_mat
	mi.position.y = 0.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_settlements() -> void:
	settlement_streamer = SettlementStreamer.new()
	settlement_streamer.name = "Assentamentos"
	add_child(settlement_streamer)
	settlement_streamer.setup(world_map, camera_rig)

func _build_landmarks() -> void:
	world_landmarks = WorldLandmarksScript.new()
	world_landmarks.name = "Marcos"
	add_child(world_landmarks)
	world_landmarks.setup(world_map)

func _build_atmosphere() -> void:
	world_atmosphere = WorldAtmosphereScript.new()
	world_atmosphere.name = "Atmosfera"
	add_child(world_atmosphere)
	world_atmosphere.setup(world_map, camera_rig, _environment, _sun, _sky_mat)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# HUD compacto no canto inferior esquerdo: só o essencial fica na tela.
	var hud_panel := PanelContainer.new()
	hud_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_panel.offset_left = 14
	hud_panel.offset_top = -34
	hud_panel.offset_right = 760
	hud_panel.offset_bottom = -10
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

	# Aviso temporário (ex.: ajuste automático de qualidade).
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -420.0
	_toast.offset_right = 420.0
	_toast.offset_top = -84.0
	_toast.offset_bottom = -48.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_toast.add_theme_constant_override("shadow_offset_x", 1)
	_toast.add_theme_constant_override("shadow_offset_y", 1)
	_toast.modulate.a = 0.0
	layer.add_child(_toast)
	Graphics.auto_quality_changed.connect(_show_toast)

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
	var biome := world_map.get_biome_id(p.x, p.z)
	var biome_nome := "?"
	for b in config.biomes:
		if b.id == biome:
			biome_nome = b.display_name
	hud.text = "%s  ·  x %.0f  z %.0f  ·  %s mapa  ·  %s perfil  ·  ESC pausa" % [
		biome_nome, p.x, p.z,
		Settings.key_label(&"map"), Settings.key_label(&"profile")]

func _build_map_overlay() -> void:
	_map_texture = ImageTexture.create_from_image(world_map.build_map_image())
	var overlay := MapOverlay.new()
	add_child(overlay)
	overlay.setup(world_map, camera_rig, _map_texture)
	overlay.fast_travel_requested.connect(_fast_travel_to)

func _build_hud_extras() -> void:
	hud_extras = WorldHudExtrasUI.new()
	hud_extras.name = "HudNavegacao"
	add_child(hud_extras)
	hud_extras.setup(world_map, camera_rig, world_atmosphere, _map_texture)

## Viagem rápida para a Waystone de uma capital a partir do mapamundi.
func _fast_travel_to(pos2: Vector2, settlement_name: String) -> void:
	if camera_rig == null or world_map == null:
		return
	var dest_x := pos2.x + 11.0
	var dest_z := pos2.y + 11.0
	var gh := world_map.get_height(dest_x, dest_z)
	camera_rig.global_position = Vector3(dest_x, gh + 1.5, dest_z)
	if player != null:
		player.velocity = Vector3.ZERO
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
	combat_hud.set_aim_provider(_player_aim)

## Direção de mira usada pelos cliques nos slots da HUD.
func _player_aim() -> Vector3:
	return player.aim_direction() if player != null else Vector3.FORWARD

func _on_progress_restored(data: Dictionary) -> void:
	if player_profile == null:
		return
	Account.apply_snapshot(player_profile, data)
	if player_panel != null:
		player_panel._refresh_all()
	if combat_controller != null:
		combat_controller.sync_from_profile()
	if weapon_attachment != null:
		weapon_attachment.refresh()
	if weapon_manager != null:
		weapon_manager.reload_from_profile()

## Arma equipada mudou: o combate acompanha e o progresso é salvo.
func _on_equipment_changed() -> void:
	if combat_controller != null:
		combat_controller.sync_from_profile()
	if weapon_attachment != null:
		weapon_attachment.refresh()
	if weapon_manager != null:
		weapon_manager.reload_from_profile()
	_save_profile()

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
