class_name WorldAtmosphere
extends Node3D
## Controla atmosfera dinâmica por bioma, ciclo dia/noite sincronizado entre
## DirectionalLight3D, céu e água, clima dinâmico (limpo, nublado, névoa, chuva/neve/cinzas
## e tempestade com relâmpagos), vento global da vegetação e iluminação noturna reativa.

signal region_changed(title: String, subtitle: String, is_safe: bool)
signal weather_changed(weather_id: StringName, display_label: String)
signal thunder_struck(intensity: float)
signal sky_phenomenon_changed(phenom_id: StringName, display_label: String)

@export var cycle_enabled := true
@export var dynamic_weather_enabled := true
## Duração de um dia completo em segundos (15 min = transição natural sem pressa).
@export var day_duration_seconds := 900.0
## 0.0 = meia-noite, 0.25 = amanhecer, 0.5 = meio-dia, 0.75 = entardecer.
@export var time_of_day := 0.37

const WEATHER_ORDER: Array[StringName] = [&"limpo", &"nublado", &"nevoa", &"chuva", &"tempestade"]
## Fator noturno global [0..1] e clima atual acessíveis em O(1) por NPCs e fauna.
static var global_night_factor: float = 0.0
static var global_weather_id: StringName = &"limpo"
static var global_is_raining: bool = false
static var global_time_of_day: float = 0.37
static var global_blood_moon: bool = false
static var global_sky_phenomenon: StringName = &"normal"

var _sky_phenomenon: StringName = &"normal"
var _cur_blood_moon: float = 0.0
var _cur_aurora_boost: float = 1.0
var _night_rolled: bool = false

## Parâmetros climáticos por estado: nuvens extras, multiplicador de neblina, escurecimento,
## chuva/precipitação, vento (força e velocidade) e intensidade de tempestade.
const WEATHER_PARAMS := {
	&"limpo":      {"clouds": 0.00, "fog_mul": 1.00, "darken": 0.00, "rain": 0.00, "wind_str": 1.00, "wind_spd": 1.00, "storm": 0.00},
	&"nublado":    {"clouds": 0.32, "fog_mul": 1.28, "darken": 0.16, "rain": 0.00, "wind_str": 1.25, "wind_spd": 1.12, "storm": 0.00},
	&"nevoa":      {"clouds": 0.24, "fog_mul": 2.60, "darken": 0.12, "rain": 0.00, "wind_str": 0.78, "wind_spd": 0.85, "storm": 0.00},
	&"chuva":      {"clouds": 0.48, "fog_mul": 1.85, "darken": 0.32, "rain": 0.72, "wind_str": 1.68, "wind_spd": 1.38, "storm": 0.25},
	&"tempestade": {"clouds": 0.62, "fog_mul": 2.35, "darken": 0.50, "rain": 1.00, "wind_str": 2.45, "wind_spd": 1.75, "storm": 1.00},
}

## Probabilidades relativas de clima por bioma (soma arbitrária, sorteio ponderado).
const BIOME_WEATHER_WEIGHTS := {
	&"humano":     {&"limpo": 42, &"nublado": 24, &"nevoa": 10, &"chuva": 16, &"tempestade": 8},
	&"elfo":       {&"limpo": 32, &"nublado": 20, &"nevoa": 24, &"chuva": 18, &"tempestade": 6},
	&"anao":       {&"limpo": 28, &"nublado": 24, &"nevoa": 12, &"chuva": 24, &"tempestade": 12},
	&"orc":        {&"limpo": 12, &"nublado": 22, &"nevoa": 32, &"chuva": 22, &"tempestade": 12},
	&"draconiano": {&"limpo": 18, &"nublado": 26, &"nevoa": 12, &"chuva": 28, &"tempestade": 16},
	&"sombrio":    {&"limpo": 10, &"nublado": 22, &"nevoa": 36, &"chuva": 18, &"tempestade": 14},
}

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

var world_map: WorldMap
var target: Node3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var _water_mats: Array[ShaderMaterial] = []

var _biome_id: StringName = &"humano"
var _settlement_id: String = ""
var _settlements: Array[Dictionary] = []
var _particles: GPUParticles3D
var _pmat: ParticleProcessMaterial
var _pquad_mat: StandardMaterial3D

var _weather_particles: GPUParticles3D
var _w_pmat: ParticleProcessMaterial
var _w_quad: QuadMesh
var _w_quad_mat: StandardMaterial3D

var _rng := RandomNumberGenerator.new()
var _weather_id: StringName = &"limpo"
var _weather_timer: float = 115.0
var _cur_w_clouds: float = 0.0
var _cur_w_fog_mul: float = 1.0
var _cur_w_darken: float = 0.0
var _cur_w_rain: float = 0.0
var _cur_w_wind_str: float = 1.0
var _cur_w_wind_spd: float = 1.0
var _cur_w_storm: float = 0.0
var _last_wind_applied: float = -1.0

var _lightning_flash: float = 0.0
var _lightning_cooldown: float = 9.0
var _pending_thunder_time: float = -1.0
var _pending_thunder_strength: float = 0.0

var _cur_night: float = 0.0
var _cur_top := Color(0.16, 0.44, 0.86)
var _cur_horizon := Color(0.72, 0.86, 0.96)
var _cur_fog := Color("#cfd8e3")
var _cur_fog_density := 0.00012
var _cur_sun_tint := Color("#fff1d6")
var _check_timer := 0.0
var _atmo_timer := 0.0
var _clock_time := 0.0

func setup(p_map: WorldMap, p_target: Node3D, p_env: Environment,
		p_sun: DirectionalLight3D, p_sky_mat: ShaderMaterial) -> void:
	world_map = p_map
	target = p_target
	env = p_env
	sun = p_sun
	sky_mat = p_sky_mat
	_rng.randomize()
	_settlements = SettlementData.settlements()
	_build_ambient_particles()
	_build_weather_particles()
	if target != null:
		_update_region(true)
		_configure_weather_particles()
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

func _build_weather_particles() -> void:
	_weather_particles = GPUParticles3D.new()
	_weather_particles.name = "ParticulasClima"
	_weather_particles.amount = maxi(36, int(140 * Graphics.particle_scale))
	_weather_particles.lifetime = 1.6
	_weather_particles.emitting = false
	_weather_particles.visibility_aabb = AABB(Vector3(-26, -24, -26), Vector3(52, 34, 52))
	_w_pmat = ParticleProcessMaterial.new()
	_w_pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_w_pmat.emission_box_extents = Vector3(20.0, 4.0, 20.0)
	_w_pmat.direction = Vector3(0.18, -1.0, 0.08)
	_w_pmat.spread = 8.0
	_w_pmat.initial_velocity_min = 18.0
	_w_pmat.initial_velocity_max = 26.0
	_w_pmat.gravity = Vector3(3.0, -24.0, 1.5)
	_w_pmat.scale_min = 0.85
	_w_pmat.scale_max = 1.25
	_weather_particles.process_material = _w_pmat

	_w_quad = QuadMesh.new()
	_w_quad.size = Vector2(0.06, 0.95)
	_w_quad_mat = StandardMaterial3D.new()
	_w_quad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_w_quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_w_quad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_w_quad_mat.albedo_texture = _soft_dot_texture()
	_w_quad_mat.albedo_color = Color(0.76, 0.86, 0.98, 0.42)
	_w_quad.material = _w_quad_mat
	_weather_particles.draw_pass_1 = _w_quad
	add_child(_weather_particles)

static func _soft_dot_texture() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 12.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_F6:
				cycle_weather()
				get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_F8:
				cycle_sky_phenomenon()
				get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_clock_time += delta
	if cycle_enabled and day_duration_seconds > 1.0:
		time_of_day = fmod(time_of_day + delta / day_duration_seconds, 1.0)
	global_time_of_day = time_of_day

	var tp := target.global_position
	_particles.global_position = tp + Vector3(0.0, 6.0, 0.0)
	if _weather_particles != null:
		_weather_particles.global_position = tp + Vector3(0.0, 15.0, 0.0)

	# Temporizador de mudança natural do clima.
	if dynamic_weather_enabled:
		_weather_timer -= delta
		if _weather_timer <= 0.0:
			_pick_next_weather()

	# Relâmpagos e trovões durante tempestades (exceto nevasca anã).
	_update_lightning(delta)

	_check_timer += delta
	if _check_timer >= 0.35:
		_check_timer = 0.0
		_update_region(false)

	# Atualiza uniforms de céu/ambiente/água/luzes a ~4 Hz (0,25 s) para leveza na GPU.
	_atmo_timer += delta
	if _atmo_timer >= 0.25 or _lightning_flash > 0.02:
		var step := maxf(_atmo_timer, delta)
		_atmo_timer = 0.0
		_apply_atmosphere(clampf(step * 1.4, 0.0, 1.0))

func _pick_next_weather() -> void:
	var table: Dictionary = BIOME_WEATHER_WEIGHTS.get(_biome_id, BIOME_WEATHER_WEIGHTS[&"humano"])
	var total := 0
	for k in table:
		total += int(table[k])
	var roll := _rng.randi_range(1, maxi(total, 1))
	var acc := 0
	var picked: StringName = &"limpo"
	for k in table:
		acc += int(table[k])
		if roll <= acc:
			picked = k as StringName
			break
	set_weather(picked)

func set_weather(new_weather: StringName) -> void:
	if not WEATHER_PARAMS.has(new_weather):
		return
	var changed := new_weather != _weather_id
	_weather_id = new_weather
	global_weather_id = new_weather
	global_is_raining = (new_weather == &"chuva" or new_weather == &"tempestade")
	_weather_timer = _rng.randf_range(95.0, 190.0)
	_configure_weather_particles()
	if changed:
		weather_changed.emit(_weather_id, weather_label())

## Avança manualmente o estado climático (útil para testes via F6).
func cycle_weather() -> void:
	var idx := WEATHER_ORDER.find(_weather_id)
	var next_id: StringName = WEATHER_ORDER[(idx + 1) % WEATHER_ORDER.size()]
	set_weather(next_id)

func sky_phenomenon_label() -> String:
	match _sky_phenomenon:
		&"aurora":
			return "🌌 Grande Aurora Boreal"
		&"lua_sangue":
			return "🩸 Lua de Sangue (2× Ouro/XP)"
	return ""

func set_sky_phenomenon(phenom_id: StringName, force_night: bool = false) -> void:
	_sky_phenomenon = phenom_id
	global_sky_phenomenon = phenom_id
	global_blood_moon = (phenom_id == &"lua_sangue")
	_night_rolled = true
	if force_night and phenom_id != &"normal" and global_night_factor < 0.45:
		time_of_day = 0.93
	sky_phenomenon_changed.emit(phenom_id, sky_phenomenon_label())

func cycle_sky_phenomenon() -> void:
	match _sky_phenomenon:
		&"normal":
			set_sky_phenomenon(&"aurora", true)
		&"aurora":
			set_sky_phenomenon(&"lua_sangue", true)
		_:
			set_sky_phenomenon(&"normal", false)

func _configure_weather_particles() -> void:
	if _weather_particles == null:
		return
	var wp: Dictionary = WEATHER_PARAMS.get(_weather_id, WEATHER_PARAMS[&"limpo"])
	var rain_v: float = float(wp["rain"])
	var storm_v: float = float(wp["storm"])
	if rain_v <= 0.05:
		_weather_particles.emitting = false
		return

	_weather_particles.emitting = true
	var scale_amt := lerpf(0.65, 1.0, storm_v)
	_weather_particles.amount = maxi(32, int(150.0 * scale_amt * Graphics.particle_scale))

	if is_snow_biome():
		# Neve / Nevasca (Montanhas dos Anões ou picos altos).
		_weather_particles.lifetime = 4.6
		_w_pmat.direction = Vector3(0.45 + storm_v * 0.6, -1.0, 0.2)
		_w_pmat.spread = 28.0
		_w_pmat.initial_velocity_min = 2.4 + storm_v * 3.0
		_w_pmat.initial_velocity_max = 4.8 + storm_v * 4.5
		_w_pmat.gravity = Vector3(2.8 + storm_v * 6.0, -3.2, 1.2)
		_w_pmat.turbulence_enabled = true
		_w_pmat.turbulence_noise_strength = 1.6
		_w_quad.size = Vector2(0.24, 0.24)
		_w_quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_w_quad_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.72)
		_w_quad_mat.emission_enabled = false
	elif _biome_id == &"draconiano":
		# Chuva de cinzas e brasas quentes.
		_weather_particles.lifetime = 3.8
		_w_pmat.direction = Vector3(0.6, -0.5, 0.25)
		_w_pmat.spread = 32.0
		_w_pmat.initial_velocity_min = 3.0 + storm_v * 4.5
		_w_pmat.initial_velocity_max = 6.5 + storm_v * 6.0
		_w_pmat.gravity = Vector3(3.5 + storm_v * 5.0, -1.8, 1.4)
		_w_pmat.turbulence_enabled = true
		_w_pmat.turbulence_noise_strength = 2.0
		_w_quad.size = Vector2(0.22, 0.22)
		_w_quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_w_quad_mat.albedo_color = Color(1.0, 0.48, 0.14, 0.85)
		_w_quad_mat.emission_enabled = true
		_w_quad_mat.emission = Color(1.0, 0.42, 0.10)
		_w_quad_mat.emission_energy_multiplier = 2.2
	elif _biome_id == &"sombrio":
		# Chuva fina / cintilação sombria violeta.
		_weather_particles.lifetime = 1.5
		_w_pmat.direction = Vector3(0.16 + storm_v * 0.25, -1.0, 0.10)
		_w_pmat.spread = 10.0
		_w_pmat.initial_velocity_min = 16.0
		_w_pmat.initial_velocity_max = 24.0
		_w_pmat.gravity = Vector3(3.0 + storm_v * 4.5, -22.0, 1.5)
		_w_pmat.turbulence_enabled = false
		_w_quad.size = Vector2(0.06, 0.95)
		_w_quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_w_quad_mat.albedo_color = Color(0.76, 0.58, 0.98, 0.44)
		_w_quad_mat.emission_enabled = true
		_w_quad_mat.emission = Color(0.65, 0.35, 1.0)
		_w_quad_mat.emission_energy_multiplier = 0.8
	else:
		# Chuva / Tempestade clássica (Humanos, Elfos, Orcs).
		_weather_particles.lifetime = 1.4
		_w_pmat.direction = Vector3(0.15 + storm_v * 0.28, -1.0, 0.08)
		_w_pmat.spread = 7.0
		_w_pmat.initial_velocity_min = 18.0 + storm_v * 5.0
		_w_pmat.initial_velocity_max = 25.0 + storm_v * 7.0
		_w_pmat.gravity = Vector3(2.8 + storm_v * 5.0, -26.0, 1.2)
		_w_pmat.turbulence_enabled = false
		_w_quad.size = Vector2(0.055, 0.95 + storm_v * 0.30)
		_w_quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_w_quad_mat.albedo_color = Color(0.78, 0.88, 0.98, 0.38 + storm_v * 0.14)
		_w_quad_mat.emission_enabled = false

func _update_lightning(delta: float) -> void:
	if _lightning_flash > 0.0:
		_lightning_flash = maxf(_lightning_flash - delta * 4.8, 0.0)
	if _pending_thunder_time >= 0.0:
		_pending_thunder_time -= delta
		if _pending_thunder_time <= 0.0:
			_pending_thunder_time = -1.0
			thunder_struck.emit(_pending_thunder_strength)
	if _weather_id != &"tempestade" or is_snow_biome():
		return
	_lightning_cooldown -= delta
	if _lightning_cooldown <= 0.0:
		_lightning_cooldown = _rng.randf_range(7.0, 16.0)
		var strength := _rng.randf_range(0.65, 1.0)
		_lightning_flash = strength
		_pending_thunder_strength = strength
		_pending_thunder_time = _rng.randf_range(0.28, 1.35)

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

	var biome_changed := force or (bid != _biome_id)
	var changed := biome_changed or (cur_settle_id != _settlement_id)
	_biome_id = bid
	_settlement_id = cur_settle_id
	if not changed:
		return

	# Atualiza partículas ambientais e estilo de precipitação para o novo bioma + estação.
	_apply_seasonal_ambient_particles()
	if biome_changed:
		_configure_weather_particles()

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
	var base_clouds: float = float(pal["clouds"])

	var wp: Dictionary = WEATHER_PARAMS.get(_weather_id, WEATHER_PARAMS[&"limpo"])
	var wt := clampf(t * 0.45, 0.0, 1.0) if t < 0.99 else 1.0
	_cur_w_clouds = lerpf(_cur_w_clouds, float(wp["clouds"]), wt)
	_cur_w_fog_mul = lerpf(_cur_w_fog_mul, float(wp["fog_mul"]), wt)
	_cur_w_darken = lerpf(_cur_w_darken, float(wp["darken"]), wt)
	_cur_w_rain = lerpf(_cur_w_rain, float(wp["rain"]), wt)
	_cur_w_wind_str = lerpf(_cur_w_wind_str, float(wp["wind_str"]), wt)
	_cur_w_wind_spd = lerpf(_cur_w_wind_spd, float(wp["wind_spd"]), wt)
	_cur_w_storm = lerpf(_cur_w_storm, float(wp["storm"]), wt)

	# Propaga rajadas de vento para todas as árvores, arbustos e gramados.
	if absf(_cur_w_wind_str - _last_wind_applied) >= 0.03:
		_last_wind_applied = _cur_w_wind_str
		AssetLoader.set_global_wind_scale(_cur_w_wind_str, _cur_w_wind_spd)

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
	_cur_night = night
	global_night_factor = night
	# Sorteio automático de fenômeno celeste ao cair da noite (e limpeza ao amanhecer).
	if night >= 0.48 and not _night_rolled:
		_night_rolled = true
		var r := _rng.randf()
		if r < 0.38:
			set_sky_phenomenon(&"aurora", false)
		elif r < 0.64:
			set_sky_phenomenon(&"lua_sangue", false)
		else:
			set_sky_phenomenon(&"normal", false)
	elif night < 0.14 and _night_rolled:
		_night_rolled = false
		if _sky_phenomenon != &"normal":
			set_sky_phenomenon(&"normal", false)

	var target_bm := 1.0 if (_sky_phenomenon == &"lua_sangue" and night > 0.25) else 0.0
	var target_ab := 1.95 if _sky_phenomenon == &"aurora" else 1.0
	_cur_blood_moon = lerpf(_cur_blood_moon, target_bm, clampf(t * 0.9, 0.0, 1.0))
	_cur_aurora_boost = lerpf(_cur_aurora_boost, target_ab, clampf(t * 0.9, 0.0, 1.0))
	global_blood_moon = _cur_blood_moon > 0.35
	var sunset := clampf(1.0 - absf(day_height - 0.06) / 0.22, 0.0, 1.0) * (1.0 - night * 0.6) * (1.0 - _cur_w_darken * 0.8)

	var night_top := Color(0.03, 0.05, 0.14)
	var night_hor := Color(0.08, 0.11, 0.22)
	var sunset_hor := Color(0.95, 0.48, 0.24)
	var storm_col := Color(0.22, 0.16, 0.30) if _biome_id == &"sombrio" else (
		Color(0.32, 0.18, 0.14) if _biome_id == &"draconiano" else Color(0.24, 0.29, 0.36))

	var final_top := _cur_top.lerp(storm_col.darkened(0.25), _cur_w_darken * 0.85).lerp(night_top, night * 0.90)
	var final_hor := _cur_horizon.lerp(storm_col, _cur_w_darken * 0.75).lerp(sunset_hor, sunset * 0.65).lerp(night_hor, night * 0.88)
	var final_fog := _cur_fog.lerp(storm_col.lightened(0.12), _cur_w_darken * 0.70).lerp(sunset_hor, sunset * 0.35).lerp(night_hor, night * 0.85)
	var final_sun := _cur_sun_tint.lerp(Color(0.75, 0.80, 0.88), _cur_w_darken * 0.65).lerp(Color(1.0, 0.58, 0.28), sunset * 0.75)

	# Clarão instantâneo de relâmpago no céu e neblina.
	if _lightning_flash > 0.02:
		var bolt_col := Color(0.78, 0.58, 1.0) if _biome_id == &"sombrio" else Color(0.86, 0.93, 1.0)
		final_top = final_top.lerp(bolt_col, _lightning_flash * 0.55)
		final_hor = final_hor.lerp(bolt_col, _lightning_flash * 0.65)
		final_fog = final_fog.lerp(bolt_col, _lightning_flash * 0.50)

	var clouds := clampf(base_clouds + _cur_w_clouds, 0.0, 0.96)
	sky_mat.set_shader_parameter("top_color", final_top)
	sky_mat.set_shader_parameter("horizon_color", final_hor)
	sky_mat.set_shader_parameter("ground_color", final_fog.darkened(0.25))
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("sun_color", final_sun)
	sky_mat.set_shader_parameter("cloud_amount", clouds)
	sky_mat.set_shader_parameter("night_factor", night)
	var aurora := 0.96 if (_biome_id == &"anao" or _biome_id == &"elfo" or _sky_phenomenon == &"aurora") else (
		0.58 if _biome_id == &"sombrio" else (0.14 if _biome_id == &"draconiano" else 0.34))
	sky_mat.set_shader_parameter("aurora_intensity", aurora * (1.0 - _cur_w_darken * 0.7))
	sky_mat.set_shader_parameter("aurora_boost", _cur_aurora_boost)
	sky_mat.set_shader_parameter("blood_moon_factor", _cur_blood_moon)

	for wm in _water_mats:
		if is_instance_valid(wm):
			wm.set_shader_parameter("night_factor", clampf(night + _cur_w_darken * 0.35, 0.0, 1.0))
			wm.set_shader_parameter("sun_dir", sun_dir)
			wm.set_shader_parameter("sun_color", final_sun)
			wm.set_shader_parameter("sky_top_color", final_top)
			wm.set_shader_parameter("sky_horizon_color", final_hor)

	# Sincroniza DirectionalLight3D com sol (dia), lua (noite) e relâmpagos.
	var light_dir := sun_dir if day_height >= 0.02 else -sun_dir
	if absf(light_dir.y) < 0.995:
		sun.basis = Basis.looking_at(-light_dir, Vector3.UP)
	var weather_sun_mul := 1.0 - _cur_w_darken * 0.56
	if day_height >= 0.02:
		sun.light_color = final_sun
		sun.light_energy = lerpf(0.42, 1.52, smoothstep(0.02, 0.38, day_height)) * weather_sun_mul
	else:
		sun.light_color = Color(0.46, 0.62, 0.90).lerp(Color(0.95, 0.26, 0.22), _cur_blood_moon * 0.85)
		sun.light_energy = lerpf(0.12, 0.28, smoothstep(-0.02, -0.25, day_height)) * lerpf(1.0, 0.65, _cur_w_darken) * (1.0 + _cur_blood_moon * 0.35)
	if _lightning_flash > 0.02:
		sun.light_energy += _lightning_flash * 1.45
		sun.light_color = sun.light_color.lerp(Color(0.86, 0.94, 1.0), _lightning_flash * 0.75)

	env.fog_light_color = final_fog
	env.fog_light_energy = lerpf(0.80, 0.22, night) * lerpf(1.0, 0.82, _cur_w_darken)
	env.fog_density = _cur_fog_density * _cur_w_fog_mul
	env.fog_sun_scatter = lerpf(0.36 + sunset * 0.42, 0.06, night) * (1.0 - _cur_w_darken * 0.70)
	env.ambient_light_color = final_fog.darkened(0.55)
	env.ambient_light_energy = lerpf(0.86, 0.24, night) * lerpf(1.0, 0.72, _cur_w_darken) + _lightning_flash * 0.35
	env.ambient_light_sky_contribution = lerpf(0.74, 0.34, night)

	# Luz Volumétrica / Raios Crepusculares dinâmicos sincronizados com sol, lua, bioma e clima!
	var v_base := 0.0020
	if _biome_id == &"orc" or _biome_id == &"sombrio":
		v_base = 0.0046
	elif _biome_id == &"elfo" or _biome_id == &"draconiano":
		v_base = 0.0032
	var weather_vol_mul := 1.0 + (_cur_w_fog_mul - 1.0) * 0.85
	var golden_boost := 1.0 + sunset * 0.65
	env.volumetric_fog_density = clampf(v_base * weather_vol_mul * golden_boost * lerpf(1.0, 0.68, night), 0.0012, 0.011)
	env.volumetric_fog_albedo = final_fog.lerp(final_sun, 0.22 + sunset * 0.34)
	env.volumetric_fog_anisotropy = lerpf(0.76 + sunset * 0.08, 0.48, maxf(night, _cur_w_darken * 0.7))
	env.volumetric_fog_ambient_inject = lerpf(0.28, 0.14, night)
	if _biome_id == &"draconiano":
		env.volumetric_fog_emission = Color(0.28, 0.09, 0.03)
		env.volumetric_fog_emission_energy = 0.22
	elif _biome_id == &"sombrio":
		env.volumetric_fog_emission = Color(0.14, 0.07, 0.24)
		env.volumetric_fog_emission_energy = 0.16
	elif _biome_id == &"elfo":
		env.volumetric_fog_emission = Color(0.06, 0.20, 0.15)
		env.volumetric_fog_emission_energy = 0.10
	else:
		env.volumetric_fog_emission = Color.BLACK
		env.volumetric_fog_emission_energy = 0.0
	sun.light_volumetric_fog_energy = lerpf(1.65 + sunset * 0.95, 0.68, night) * lerpf(1.0, 0.55, _cur_w_darken)

	# Correção de cor dinâmica sutil acompanhando hora dourada, noite e Lua de Sangue.
	if Settings.color_grading:
		env.adjustment_saturation = clampf(1.08 + sunset * 0.10 - night * 0.08 + _cur_blood_moon * 0.14, 0.94, 1.24)
		env.adjustment_contrast = clampf(1.04 + sunset * 0.04 + night * 0.04, 1.0, 1.12)

	if _pquad_mat != null:
		_pquad_mat.emission_energy_multiplier = lerpf(0.65, 0.25, night)

	# Iluminação noturna reativa: acende postes de estrada, tochas e faróis ao anoitecer ou em tempestade.
	_update_night_lights(night)

func _update_night_lights(night: float) -> void:
	if not is_inside_tree():
		return
	var darkness := maxf(smoothstep(0.08, 0.52, night), _cur_w_darken * 0.55)
	for node in get_tree().get_nodes_in_group("night_light"):
		if not is_instance_valid(node):
			continue
		if node is Light3D:
			var lt := node as Light3D
			var base_e: float = float(lt.get_meta("base_energy", 2.0))
			var day_ratio: float = float(lt.get_meta("day_ratio", 0.15))
			var flicker_amp: float = float(lt.get_meta("flicker", 0.0))
			var factor := lerpf(day_ratio, 1.35, darkness)
			if flicker_amp > 0.001 and factor > 0.04:
				var phase := float(lt.get_instance_id() % 97) * 0.37
				factor *= 1.0 + sin(_clock_time * 6.8 + phase) * flicker_amp
			var energy := base_e * factor
			lt.light_energy = energy
			lt.visible = energy > 0.04

	# Janelas acesas das casas nas cidades ao anoitecer / tempestades escuras.
	var win_energy := lerpf(0.0, 2.25, smoothstep(0.18, 0.60, darkness))
	for node in get_tree().get_nodes_in_group("night_window"):
		if not is_instance_valid(node):
			continue
		var mats = node.get_meta("night_mats", [])
		if mats is Array:
			for m in mats:
				if m is StandardMaterial3D:
					(m as StandardMaterial3D).emission_energy_multiplier = win_energy

# --- Consultas públicas de estado --------------------------------------------

func is_snow_biome() -> bool:
	if _biome_id == &"anao":
		return true
	if WorldSeasons.is_winter() and _biome_id != &"draconiano":
		return true
	if target != null and target.global_position.y > 185.0 and _biome_id != &"draconiano":
		return true
	return false

func _apply_seasonal_ambient_particles() -> void:
	if _pquad_mat == null or _pmat == null:
		return
	var pal: Dictionary = BIOME_SKY.get(_biome_id, BIOME_SKY[&"humano"])
	var pcol: Color = pal["particle"]
	var grav: Vector3 = pal["gravity"] as Vector3
	if _biome_id != &"draconiano":
		match WorldSeasons.global_season:
			WorldSeasons.Season.PRIMAVERA:
				pcol = pcol.lerp(Color(1.0, 0.78, 0.90, 0.85), 0.55)
				grav = Vector3(0.55, -0.45, 0.25)
			WorldSeasons.Season.OUTONO:
				pcol = Color(0.98, 0.56, 0.18, 0.88)
				grav = Vector3(1.15, -0.95, 0.45)
			WorldSeasons.Season.INVERNO:
				pcol = Color(0.92, 0.97, 1.0, 0.90)
				grav = Vector3(0.65, -1.25, 0.30)
	_pquad_mat.albedo_color = pcol
	_pquad_mat.emission = Color(pcol.r, pcol.g, pcol.b)
	_pmat.gravity = grav

func refresh_season_particles() -> void:
	_apply_seasonal_ambient_particles()
	_configure_weather_particles()

func current_biome_id() -> StringName:
	return _biome_id

func current_weather_id() -> StringName:
	return _weather_id

func night_factor() -> float:
	return _cur_night

func rain_intensity() -> float:
	return _cur_w_rain

func wind_intensity() -> float:
	return clampf((_cur_w_wind_str - 0.75) / 1.75, 0.0, 1.0)

func storm_intensity() -> float:
	return _cur_w_storm

func weather_label() -> String:
	match _weather_id:
		&"nublado": return "Nublado"
		&"nevoa":   return "Névoa Densa"
		&"chuva":
			if is_snow_biome(): return "Neve"
			if _biome_id == &"draconiano": return "Chuva de Cinzas"
			return "Chuva"
		&"tempestade":
			if is_snow_biome(): return "Nevasca"
			if _biome_id == &"draconiano": return "Tempestade de Cinzas"
			if _biome_id == &"sombrio": return "Tempestade do Véu"
			return "Tempestade"
		_:
			return "Noite Limpa" if _cur_night > 0.55 else "Céu Limpo"

func weather_icon() -> String:
	match _weather_id:
		&"nublado":    return "☁"
		&"nevoa":      return "🌫"
		&"chuva":      return "❄" if is_snow_biome() else ("🔥" if _biome_id == &"draconiano" else "🌧")
		&"tempestade": return "❄" if is_snow_biome() else ("⚡" if _biome_id == &"sombrio" else "⛈")
		_:             return "☾" if _cur_night > 0.55 else "☀"

## Horário formatado (HH:MM) para o HUD.
func formatted_clock() -> String:
	var total_min := int(time_of_day * 1440.0) % 1440
	var hh := int(float(total_min) / 60.0)
	var mm := total_min % 60
	return "%02d:%02d" % [hh, mm]

func is_safe_zone() -> bool:
	return _settlement_id != ""
