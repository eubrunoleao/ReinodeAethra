class_name WorldAtmosphere
extends Node3D
## Controla atmosfera dinâmica por bioma, ciclo dia/noite sincronizado entre
## DirectionalLight3D e o shader de céu, partículas ambientais 3D por território
## e detecção de entrada de região / zona segura.

signal region_changed(title: String, subtitle: String, is_safe: bool)

@export var cycle_enabled := true
## Duração de um dia completo em segundos (15 min = transição natural sem pressa).
@export var day_duration_seconds := 900.0
## 0.0 = meia-noite, 0.25 = amanhecer, 0.5 = meio-dia, 0.75 = entardecer.
@export var time_of_day := 0.37

var world_map: WorldMap
var target: Node3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var _water_mats: Array[ShaderMaterial] = []

var _biome_id: StringName = &""
var _settlement_id: String = ""
var _settlements: Array[Dictionary] = []
var _particles: GPUParticles3D
var _pmat: ParticleProcessMaterial
var _pquad_mat: StandardMaterial3D

var _cur_top := Color(0.16, 0.44, 0.86)
var _cur_horizon := Color(0.72, 0.86, 0.96)
var _cur_fog := Color("#cfd8e3")
var _cur_fog_density := 0.00012
var _cur_sun_tint := Color("#fff1d6")
var _check_timer := 0.0
var _atmo_timer := 0.0

## Paletas atmosféricas de cada território (dia).
const BIOME_SKY := {
	&"humano": {
		"top": Color("#2a72d6"), "horizon": Color("#b8dcf5"), "fog": Color("#cfdbe8"),
		"fog_density": 0.00010, "sun": Color("#fff2d6"),
		"particle": Color(1.0, 0.95, 0.72, 0.75), "gravity": Vector3(0.4, -0.35, 0.2), "clouds": 0.36,
	},
	&"elfo": {
		"top": Color("#1b747d"), "horizon": Color("#99e3c6"), "fog": Color("#ace0c8"),
		"fog_density": 0.00017, "sun": Color("#e8ffe6"),
		"particle": Color(0.45, 1.0, 0.80, 0.90), "gravity": Vector3(0.0, 0.35, 0.0), "clouds": 0.28,
	},
	&"anao": {
		"top": Color("#2e517a"), "horizon": Color("#b6c6d9"), "fog": Color("#c2ccd8"),
		"fog_density": 0.00016, "sun": Color("#e8f0ff"),
		"particle": Color(0.92, 0.96, 1.0, 0.85), "gravity": Vector3(0.8, -1.6, 0.3), "clouds": 0.52,
	},
	&"orc": {
		"top": Color("#344d2e"), "horizon": Color("#7e9664"), "fog": Color("#758c5d"),
		"fog_density": 0.00046, "sun": Color("#d2e39a"),
		"particle": Color(0.62, 0.98, 0.32, 0.82), "gravity": Vector3(0.15, 0.22, 0.1), "clouds": 0.68,
	},
	&"draconiano": {
		"top": Color("#451812"), "horizon": Color("#d45c2a"), "fog": Color("#bd5c38"),
		"fog_density": 0.00032, "sun": Color("#ffb67a"),
		"particle": Color(1.0, 0.44, 0.10, 0.96), "gravity": Vector3(0.55, 1.45, 0.2), "clouds": 0.58,
	},
	&"sombrio": {
		"top": Color("#1b1329"), "horizon": Color("#5c4875"), "fog": Color("#4d3f5e"),
		"fog_density": 0.00040, "sun": Color("#c4b2e6"),
		"particle": Color(0.76, 0.42, 1.0, 0.92), "gravity": Vector3(0.0, 0.48, 0.0), "clouds": 0.56,
	},
}

func setup(p_map: WorldMap, p_target: Node3D, p_env: Environment,
		p_sun: DirectionalLight3D, p_sky_mat: ShaderMaterial) -> void:
	world_map = p_map
	target = p_target
	env = p_env
	sun = p_sun
	sky_mat = p_sky_mat
	_settlements = SettlementData.settlements()
	_build_ambient_particles()
	if target != null:
		_update_region(true)
		_apply_atmosphere(1.0)

func set_water_materials(mats: Array[ShaderMaterial]) -> void:
	_water_mats = mats
	_apply_atmosphere(0.0)

func _build_ambient_particles() -> void:
	_particles = GPUParticles3D.new()
	_particles.name = "ParticulasBioma"
	_particles.amount = maxi(12, int(48 * Graphics.particle_scale))
	_particles.lifetime = 4.5
	_particles.preprocess = 2.0
	_particles.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 30, 60))
	_pmat = ParticleProcessMaterial.new()
	_pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_pmat.emission_box_extents = Vector3(24.0, 8.0, 24.0)
	_pmat.gravity = Vector3(0.3, -0.35, 0.2)
	_pmat.initial_velocity_min = 0.2
	_pmat.initial_velocity_max = 0.8
	_pmat.scale_min = 0.08
	_pmat.scale_max = 0.22
	_pmat.turbulence_enabled = true
	_pmat.turbulence_noise_strength = 0.8
	_pmat.turbulence_noise_scale = 2.5
	_particles.process_material = _pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	_pquad_mat = StandardMaterial3D.new()
	_pquad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pquad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_pquad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pquad_mat.albedo_texture = _soft_dot_texture()
	_pquad_mat.albedo_color = Color(1.0, 0.95, 0.75, 0.65)
	_pquad_mat.emission_enabled = true
	_pquad_mat.emission = Color(1.0, 0.95, 0.75)
	_pquad_mat.emission_energy_multiplier = 0.65
	quad.material = _pquad_mat
	_particles.draw_pass_1 = quad
	add_child(_particles)

static func _soft_dot_texture() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 12.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	if cycle_enabled and day_duration_seconds > 1.0:
		time_of_day = fmod(time_of_day + delta / day_duration_seconds, 1.0)
	_particles.global_position = target.global_position + Vector3(0.0, 6.0, 0.0)
	_check_timer += delta
	if _check_timer >= 0.35:
		_check_timer = 0.0
		_update_region(false)
	# Atualiza uniforms de céu/ambiente a 4 Hz (0,25 s) em vez de todo frame:
	# evita reconstrução contínua do cubemap de radiância do céu na GPU.
	_atmo_timer += delta
	if _atmo_timer >= 0.25:
		var step := _atmo_timer
		_atmo_timer = 0.0
		_apply_atmosphere(clampf(step * 1.8, 0.0, 1.0))

func _update_region(force: bool) -> void:
	var p := target.global_position
	var bid := world_map.get_biome_id(p.x, p.z)
	var cur_settle_id := ""
	var cur_settle_name := ""
	var p2 := Vector2(p.x, p.z)
	for def in _settlements:
		var spos: Vector2 = def["pos"]
		var srad: float = float(def["raio"]) + 10.0
		if p2.distance_to(spos) <= srad:
			cur_settle_id = String(def["id"])
			cur_settle_name = String(def["nome"])
			break

	var changed := force or (bid != _biome_id) or (cur_settle_id != _settlement_id)
	_biome_id = bid
	_settlement_id = cur_settle_id
	if not changed:
		return

	# Atualiza partículas ambientais para o novo bioma.
	var pal: Dictionary = BIOME_SKY.get(_biome_id, BIOME_SKY[&"humano"])
	var pcol: Color = pal["particle"]
	_pquad_mat.albedo_color = pcol
	_pquad_mat.emission = Color(pcol.r, pcol.g, pcol.b)
	_pmat.gravity = pal["gravity"] as Vector3

	var biome_nome := String(_biome_id)
	for b in world_map.config.biomes:
		if b.id == _biome_id:
			biome_nome = b.display_name
			break
	if cur_settle_id != "":
		region_changed.emit(cur_settle_name, "Território: %s  ·  Zona Segura" % biome_nome, true)
	else:
		region_changed.emit(biome_nome, "Terras Abertas  ·  Zona PvP", false)

func _apply_atmosphere(t: float) -> void:
	if env == null or sun == null or sky_mat == null:
		return
	var pal: Dictionary = BIOME_SKY.get(_biome_id, BIOME_SKY[&"humano"])
	var target_top: Color = pal["top"]
	var target_hor: Color = pal["horizon"]
	var target_fog: Color = pal["fog"]
	var target_dens: float = float(pal["fog_density"])
	var target_sun: Color = pal["sun"]
	var clouds: float = float(pal["clouds"])

	_cur_top = _cur_top.lerp(target_top, t)
	_cur_horizon = _cur_horizon.lerp(target_hor, t)
	_cur_fog = _cur_fog.lerp(target_fog, t)
	_cur_fog_density = lerpf(_cur_fog_density, target_dens, t)
	_cur_sun_tint = _cur_sun_tint.lerp(target_sun, t)

	# Ângulo real do sol: 0.25 = nasce leste (+X), 0.5 = zênite (+Y), 0.75 = põe oeste (-X).
	var angle := (time_of_day - 0.25) * TAU
	var sun_dir := Vector3(cos(angle) * 0.85, sin(angle), 0.48).normalized()
	var day_height := clampf(sun_dir.y, -1.0, 1.0)
	var night := 1.0 - smoothstep(-0.12, 0.16, day_height)
	var sunset := clampf(1.0 - absf(day_height - 0.06) / 0.22, 0.0, 1.0) * (1.0 - night * 0.6)

	var night_top := Color(0.03, 0.05, 0.14)
	var night_hor := Color(0.08, 0.11, 0.22)
	var sunset_hor := Color(0.95, 0.48, 0.24)

	var final_top := _cur_top.lerp(night_top, night * 0.90)
	var final_hor := _cur_horizon.lerp(sunset_hor, sunset * 0.65).lerp(night_hor, night * 0.88)
	var final_fog := _cur_fog.lerp(sunset_hor, sunset * 0.35).lerp(night_hor, night * 0.85)
	var final_sun := _cur_sun_tint.lerp(Color(1.0, 0.58, 0.28), sunset * 0.75)

	sky_mat.set_shader_parameter("top_color", final_top)
	sky_mat.set_shader_parameter("horizon_color", final_hor)
	sky_mat.set_shader_parameter("ground_color", final_fog.darkened(0.25))
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("sun_color", final_sun)
	sky_mat.set_shader_parameter("cloud_amount", clouds)
	sky_mat.set_shader_parameter("night_factor", night)

	for wm in _water_mats:
		if is_instance_valid(wm):
			wm.set_shader_parameter("night_factor", night)
			wm.set_shader_parameter("sun_dir", sun_dir)
			wm.set_shader_parameter("sun_color", final_sun)

	# Sincroniza DirectionalLight3D com o sol (dia) ou lua (noite).
	var light_dir := sun_dir if day_height >= 0.02 else -sun_dir
	if absf(light_dir.y) < 0.995:
		sun.basis = Basis.looking_at(-light_dir, Vector3.UP)
	if day_height >= 0.02:
		sun.light_color = final_sun
		sun.light_energy = lerpf(0.35, 1.35, smoothstep(0.02, 0.38, day_height))
	else:
		sun.light_color = Color(0.46, 0.60, 0.86)
		sun.light_energy = lerpf(0.10, 0.22, smoothstep(-0.02, -0.25, day_height))

	env.fog_light_color = final_fog
	env.fog_light_energy = lerpf(0.75, 0.20, night)
	env.fog_density = _cur_fog_density
	# Escurece a luz ambiente real à noite para a flora não parecer autoiluminada.
	env.ambient_light_color = final_fog.darkened(0.60)
	env.ambient_light_energy = lerpf(0.95, 0.22, night)
	env.ambient_light_sky_contribution = lerpf(0.68, 0.30, night)
	if _pquad_mat != null:
		_pquad_mat.emission_energy_multiplier = lerpf(0.65, 0.25, night)

## Horário formatado (HH:MM) para o HUD.
func formatted_clock() -> String:
	var total_min := int(time_of_day * 1440.0) % 1440
	var hh := int(float(total_min) / 60.0)
	var mm := total_min % 60
	return "%02d:%02d" % [hh, mm]

func is_safe_zone() -> bool:
	return _settlement_id != ""
