class_name WorldSeasons
extends Node3D
## Sistema de Estações do Ano de Aethra (Primavera, Verão, Outono, Inverno):
## - Avança automaticamente a cada 3 dias de jogo (e alterna manualmente via [F9] para testes).
## - Transição suave na GPU para terreno, horizonte e toda a vegetação/árvores (via AssetLoader):
##   • Primavera: verde vibrante, flores e pólen · +1 Erva extra na coleta
##   • Verão: tons quentes ensolarados · +15% chance de Peixe Raro
##   • Outono: copas douradas/âmbar e folhas caindo · +1 Madeira/Minério extra na coleta
##   • Inverno: neve nas planícies (preservando o vulcão Dracônico), neve caindo no clima
##     e Lago Central congelado com superfície sólida caminhável até a Ilha Central!

signal season_changed(season_idx: int, season_label: String, bonus_text: String)
signal status_message(text: String)
signal profile_changed

enum Season {
	PRIMAVERA = 0,
	VERAO = 1,
	OUTONO = 2,
	INVERNO = 3,
}

const DAYS_PER_SEASON := 3

const SEASON_DEFS := [
	{
		"id": Season.PRIMAVERA,
		"nome": "Primavera",
		"icon": "🌸",
		"color": Color(0.98, 0.68, 0.84),
		"terrain_tint": Vector3(1.02, 1.06, 0.99),
		"foliage_tint": Vector3(1.03, 1.10, 0.98),
		"snow": 0.0,
		"particle_col": Color(1.0, 0.78, 0.88, 0.85),
		"bonus": "+1 Erva extra na colheita · Flores e pólen no ar",
	},
	{
		"id": Season.VERAO,
		"nome": "Verão",
		"icon": "☀",
		"color": Color(1.0, 0.88, 0.36),
		"terrain_tint": Vector3(1.06, 1.02, 0.91),
		"foliage_tint": Vector3(1.05, 1.02, 0.89),
		"snow": 0.0,
		"particle_col": Color(1.0, 0.96, 0.68, 0.78),
		"bonus": "+15% chance de Peixe Raro · Águas quentes e dias claros",
	},
	{
		"id": Season.OUTONO,
		"nome": "Outono",
		"icon": "🍂",
		"color": Color(0.98, 0.58, 0.24),
		"terrain_tint": Vector3(1.12, 0.94, 0.74),
		"foliage_tint": Vector3(1.30, 0.82, 0.40),
		"snow": 0.0,
		"particle_col": Color(0.98, 0.54, 0.18, 0.90),
		"bonus": "+1 Madeira e Minério extra na coleta · Folhas douradas",
	},
	{
		"id": Season.INVERNO,
		"nome": "Inverno",
		"icon": "❄",
		"color": Color(0.68, 0.90, 1.0),
		"terrain_tint": Vector3(0.88, 0.93, 1.04),
		"foliage_tint": Vector3(0.84, 0.91, 1.04),
		"snow": 0.92,
		"particle_col": Color(0.92, 0.97, 1.0, 0.90),
		"bonus": "Lago Central congelado a pé · Neve nas planícies & +1 Peixe de Gelo",
	},
]

static var global_season: int = Season.PRIMAVERA
static var global_season_day: int = 0
static var global_snow_cover: float = 0.0
static var global_ice_active: bool = false
static var global_lake_center: Vector2 = Vector2(0.0, -150.0)
static var global_lake_radius: float = 420.0
static var global_lake_level: float = 2.0

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var atmosphere
var terrain_mat: ShaderMaterial
var world_horizon
var sailing_system

var _cur_terrain_tint: Vector3 = Vector3.ONE
var _cur_foliage_tint: Vector3 = Vector3.ONE
var _cur_snow: float = 0.0
var _last_tod: float = 0.37
var _apply_timer: float = 0.0
var _initialized: bool = false

var _ice_root: Node3D
var _ice_mesh: MeshInstance3D
var _ice_mat: StandardMaterial3D
var _ice_col: CollisionShape3D

static func season_def(idx: int = -1) -> Dictionary:
	var s := global_season if idx < 0 else clampi(idx, 0, SEASON_DEFS.size() - 1)
	return SEASON_DEFS[s] as Dictionary

static func season_name(idx: int = -1) -> String:
	return String(season_def(idx)["nome"])

static func season_icon(idx: int = -1) -> String:
	return String(season_def(idx)["icon"])

static func season_color(idx: int = -1) -> Color:
	return season_def(idx)["color"] as Color

static func season_bonus_text(idx: int = -1) -> String:
	return String(season_def(idx)["bonus"])

static func season_short_label(idx: int = -1) -> String:
	var d := season_def(idx)
	return "%s %s" % [String(d["icon"]), String(d["nome"])]

static func season_full_label() -> String:
	var d := season_def(global_season)
	return "%s %s · Dia %d/%d" % [String(d["icon"]), String(d["nome"]), global_season_day + 1, DAYS_PER_SEASON]

static func is_winter() -> bool:
	return global_season == Season.INVERNO

static func is_frozen_lake_at(x: float, z: float, p_map: WorldMap = null) -> bool:
	if not global_ice_active:
		return false
	var dl := Vector2(x, z).distance_to(global_lake_center)
	var lr := p_map.lake_radius_at(x, z) if p_map != null else global_lake_radius
	if dl >= lr * 0.99:
		return false
	if p_map != null:
		var th := p_map.get_height_fast(x, z)
		if th >= global_lake_level - 0.12:
			return false
	return true

static func seasonal_fish_override(is_rare: bool, roll: float) -> String:
	if roll > 0.45:
		return ""
	match global_season:
		Season.PRIMAVERA:
			return "Koi Imperial de Florada" if is_rare else "Carpa da Primavera"
		Season.VERAO:
			return "Peixe-Sol Dourado" if is_rare else "Dourado Solar"
		Season.OUTONO:
			return "Esturjão de Âmbar" if is_rare else "Salmão do Outono"
		Season.INVERNO:
			return "Truta Cristalina de Gelo" if is_rare else "Perca Glacial"
	return ""

static func seasonal_herb_name() -> String:
	match global_season:
		Season.PRIMAVERA:
			return "Flor de Lótus Primaveril"
		Season.VERAO:
			return "Erva Solar"
		Season.OUTONO:
			return "Raiz Dourada de Outono"
		Season.INVERNO:
			return "Folha de Geada"
	return "Erva Silvestre"

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_atmo,
		p_terrain_mat: ShaderMaterial, p_horizon = null, p_sailing = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	atmosphere = p_atmo
	terrain_mat = p_terrain_mat
	world_horizon = p_horizon
	sailing_system = p_sailing

	if world_map != null:
		global_lake_center = world_map.lake.get("centro", Vector2(0.0, -150.0)) as Vector2
		global_lake_radius = float(world_map.lake.get("raio", 420.0))
		global_lake_level = float(world_map.lake.get("nivel", 2.0))
	if atmosphere != null:
		_last_tod = float(atmosphere.time_of_day)

	_build_lake_ice()
	refresh_from_profile(true)
	_initialized = true

func refresh_from_profile(instant: bool = false) -> void:
	if profile != null:
		global_season = clampi(profile.season_idx, 0, SEASON_DEFS.size() - 1)
		global_season_day = clampi(profile.season_day, 0, DAYS_PER_SEASON - 1)
	else:
		global_season = Season.PRIMAVERA
		global_season_day = 0
	if instant:
		var d := season_def(global_season)
		_cur_terrain_tint = d["terrain_tint"] as Vector3
		_cur_foliage_tint = d["foliage_tint"] as Vector3
		_cur_snow = float(d["snow"])
		global_snow_cover = _cur_snow
		_apply_visuals()
		_set_ice_active(_cur_snow >= 0.55, false)

func set_season(idx: int, reset_day: bool = true, announce: bool = true) -> void:
	var next := clampi(idx, 0, SEASON_DEFS.size() - 1)
	var changed := next != global_season
	global_season = next
	if reset_day:
		global_season_day = 0
	if profile != null:
		profile.season_idx = global_season
		profile.season_day = global_season_day
		profile_changed.emit()
	if changed or announce:
		var lbl := season_short_label(global_season)
		var btxt := season_bonus_text(global_season)
		season_changed.emit(global_season, lbl, btxt)
		if announce:
			status_message.emit("%s chegou a Aethra! %s" % [lbl, btxt])

func cycle_season() -> void:
	set_season((global_season + 1) % SEASON_DEFS.size(), true, true)

func _any_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if ke.pressed and not ke.echo and ke.keycode == KEY_F9 and not _any_modal_open():
		cycle_season()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not _initialized:
		return

	# Detecta virada de meia-noite no ciclo dia/noite para avançar os dias da estação.
	if atmosphere != null:
		var tod := float(atmosphere.time_of_day)
		if _last_tod > 0.85 and tod < 0.15:
			_on_new_day()
		_last_tod = tod

	_apply_timer += delta
	if _apply_timer < 0.12:
		return
	var step := clampf(_apply_timer * 0.85, 0.0, 1.0)
	_apply_timer = 0.0

	var d := season_def(global_season)
	var target_tt: Vector3 = d["terrain_tint"] as Vector3
	var target_ft: Vector3 = d["foliage_tint"] as Vector3
	var target_sn: float = float(d["snow"])

	var dirty := _cur_terrain_tint.distance_to(target_tt) > 0.002 \
			or _cur_foliage_tint.distance_to(target_ft) > 0.002 \
			or absf(_cur_snow - target_sn) > 0.002
	if dirty:
		_cur_terrain_tint = _cur_terrain_tint.lerp(target_tt, step)
		_cur_foliage_tint = _cur_foliage_tint.lerp(target_ft, step)
		_cur_snow = lerpf(_cur_snow, target_sn, step)
		global_snow_cover = _cur_snow
		_apply_visuals()

	var want_ice := _cur_snow >= 0.55
	if want_ice != global_ice_active:
		_set_ice_active(want_ice, true)

func _on_new_day() -> void:
	global_season_day += 1
	if global_season_day >= DAYS_PER_SEASON:
		set_season((global_season + 1) % SEASON_DEFS.size(), true, true)
	else:
		if profile != null:
			profile.season_day = global_season_day
			profile_changed.emit()

func _apply_visuals() -> void:
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("season_tint", _cur_terrain_tint)
		terrain_mat.set_shader_parameter("season_snow", _cur_snow)
	if world_horizon != null and world_horizon.has_method("set_season_visual"):
		world_horizon.set_season_visual(_cur_terrain_tint, _cur_snow)
	AssetLoader.set_global_season_visual(_cur_foliage_tint, _cur_snow)

	if _ice_mesh != null and _ice_mat != null:
		var ice_a := clampf((_cur_snow - 0.25) / 0.60, 0.0, 1.0)
		_ice_mesh.visible = ice_a > 0.02
		if _ice_mesh.visible:
			_ice_mat.albedo_color = Color(0.80, 0.93, 1.0, ice_a * 0.92)

func _set_ice_active(active: bool, notify_safety: bool) -> void:
	global_ice_active = active
	if _ice_col != null:
		_ice_col.disabled = not active
	if not active or not notify_safety or player == null:
		return

	# Se o jogador estiver velejando ou nadando no Lago Central quando o gelo solidificar,
	# coloca-o em segurança sobre a superfície congelada!
	var pp := player.global_position
	if is_frozen_lake_at(pp.x, pp.z, world_map):
		if sailing_system != null and bool(sailing_system.get("is_sailing")) and sailing_system.has_method("force_disembark"):
			sailing_system.force_disembark()
			player.global_position = Vector3(pp.x, global_lake_level + 0.55, pp.z)
			if player is CharacterBody3D:
				(player as CharacterBody3D).velocity = Vector3.ZERO
			status_message.emit("❄ O Lago Central congelou! Você desembarcou sobre o gelo firme!")
		elif pp.y < global_lake_level + 0.25:
			player.global_position = Vector3(pp.x, global_lake_level + 0.55, pp.z)
			if player is CharacterBody3D:
				(player as CharacterBody3D).velocity = Vector3.ZERO

func _build_lake_ice() -> void:
	_ice_root = Node3D.new()
	_ice_root.name = "LagoCongeladoInverno"
	add_child(_ice_root)

	var ice_r := global_lake_radius * 1.18
	var noise := FastNoiseLite.new()
	noise.seed = 9091
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.035
	var img := noise.get_seamless_image(256, 256)
	img.generate_mipmaps()
	var ice_tex := ImageTexture.create_from_image(img)

	_ice_mat = StandardMaterial3D.new()
	_ice_mat.albedo_color = Color(0.80, 0.93, 1.0, 0.0)
	_ice_mat.albedo_texture = ice_tex
	_ice_mat.uv1_scale = Vector3(22.0, 22.0, 22.0)
	_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ice_mat.roughness = 0.16
	_ice_mat.metallic = 0.08
	_ice_mat.metallic_specular = 0.65

	var cm := CylinderMesh.new()
	cm.top_radius = ice_r
	cm.bottom_radius = ice_r
	cm.height = 0.16
	cm.radial_segments = 64

	_ice_mesh = MeshInstance3D.new()
	_ice_mesh.name = "CamadaGeloLago"
	_ice_mesh.mesh = cm
	_ice_mesh.material_override = _ice_mat
	_ice_mesh.position = Vector3(global_lake_center.x, global_lake_level + 0.04, global_lake_center.y)
	_ice_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ice_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_ice_mesh.visible = false
	_ice_root.add_child(_ice_mesh)

	# Colisor caminhável na superfície do Lago Central (ativo apenas no Inverno).
	# Fica abaixo da Ilha Central (+5,2 m) e das margens, criando uma ponte natural de gelo!
	var sb := StaticBody3D.new()
	sb.name = "ColisorGeloLago"
	sb.position = Vector3(global_lake_center.x, global_lake_level - 0.06, global_lake_center.y)
	_ice_col = CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = ice_r
	cs.height = 0.36
	_ice_col.shape = cs
	_ice_col.disabled = true
	sb.add_child(_ice_col)
	_ice_root.add_child(sb)
