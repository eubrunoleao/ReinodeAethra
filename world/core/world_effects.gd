class_name WorldEffects
extends Node3D
## Feedback físico do terreno e névoa rasteira localizada:
## 1. Poeira atrás de corridas/galope do cavalo/rodas da carroça e flocos de neve em Eldros
## 2. Respingos de água (splash) ao correr em margens rasas, rios ou mergulhar no lago
## 3. Bancos de névoa rasteira sobre o Pântano de Oritio, Floresta Sombria e Lago ao amanhecer

var world_map: WorldMap
var target: Node3D
var atmosphere

var _dust: GPUParticles3D
var _dust_mat: StandardMaterial3D
var _dust_pmat: ParticleProcessMaterial

var _splash: GPUParticles3D
var _splash_mat: StandardMaterial3D

var _ground_mist: GPUParticles3D
var _mist_mat: StandardMaterial3D

var _ambient_life: GPUParticles3D
var _life_pmat: ParticleProcessMaterial
var _life_mat: StandardMaterial3D

var _sun_motes: GPUParticles3D
var _sun_motes_mat: StandardMaterial3D

var _last_pos: Vector3 = Vector3.ZERO
var _had_pos: bool = false
var _was_in_water: bool = false
var _mist_timer: float = 0.0

static var _soft_tex: Texture2D

func setup(p_map: WorldMap, p_target: Node3D, p_atmo = null) -> void:
	world_map = p_map
	target = p_target
	atmosphere = p_atmo
	_build_dust_emitter()
	_build_splash_emitter()
	_build_ground_mist()
	_build_ambient_life()
	_build_sun_motes()

static func _get_soft_tex() -> Texture2D:
	if _soft_tex != null:
		return _soft_tex
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 12.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

func _build_dust_emitter() -> void:
	_dust = GPUParticles3D.new()
	_dust.name = "PoeiraSolo"
	_dust.amount = maxi(10, int(28 * Graphics.particle_scale))
	_dust.lifetime = 0.85
	_dust.emitting = false
	_dust.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 8, 16))
	_dust_pmat = ParticleProcessMaterial.new()
	_dust_pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_dust_pmat.emission_box_extents = Vector3(0.55, 0.12, 0.55)
	_dust_pmat.direction = Vector3(0.0, 1.0, 0.0)
	_dust_pmat.spread = 55.0
	_dust_pmat.initial_velocity_min = 0.6
	_dust_pmat.initial_velocity_max = 1.8
	_dust_pmat.gravity = Vector3(0.0, 0.35, 0.0)
	_dust_pmat.scale_min = 0.45
	_dust_pmat.scale_max = 1.25
	_dust.process_material = _dust_pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.75, 0.75)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_texture = _get_soft_tex()
	_dust_mat.albedo_color = Color(0.84, 0.76, 0.60, 0.38)
	quad.material = _dust_mat
	_dust.draw_pass_1 = quad
	add_child(_dust)

func _build_splash_emitter() -> void:
	_splash = GPUParticles3D.new()
	_splash.name = "RespingosAgua"
	_splash.amount = maxi(12, int(34 * Graphics.particle_scale))
	_splash.lifetime = 0.65
	_splash.emitting = false
	_splash.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 6, 12))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = 0.65
	pm.emission_ring_inner_radius = 0.15
	pm.emission_ring_height = 0.15
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 48.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	pm.scale_min = 0.22
	pm.scale_max = 0.55
	_splash.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	_splash_mat = StandardMaterial3D.new()
	_splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splash_mat.albedo_texture = _get_soft_tex()
	_splash_mat.albedo_color = Color(0.86, 0.96, 1.0, 0.68)
	quad.material = _splash_mat
	_splash.draw_pass_1 = quad
	add_child(_splash)

func _build_ground_mist() -> void:
	_ground_mist = GPUParticles3D.new()
	_ground_mist.name = "NevoaRasteira"
	_ground_mist.amount = maxi(10, int(26 * Graphics.particle_scale))
	_ground_mist.lifetime = 7.5
	_ground_mist.preprocess = 3.0
	_ground_mist.emitting = false
	_ground_mist.visibility_aabb = AABB(Vector3(-34, -4, -34), Vector3(68, 12, 68))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 1.0, 26.0)
	pm.direction = Vector3(0.4, 0.05, 0.2)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0.0, 0.02, 0.0)
	pm.scale_min = 4.5
	pm.scale_max = 9.5
	_ground_mist.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 0.85)
	_mist_mat = StandardMaterial3D.new()
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.albedo_texture = _get_soft_tex()
	_mist_mat.albedo_color = Color(0.75, 0.82, 0.72, 0.16)
	quad.material = _mist_mat
	_ground_mist.draw_pass_1 = quad
	add_child(_ground_mist)

func _build_ambient_life() -> void:
	_ambient_life = GPUParticles3D.new()
	_ambient_life.name = "VidaAmbienteParticulas"
	_ambient_life.amount = maxi(18, int(52.0 * Graphics.particle_scale))
	_ambient_life.lifetime = 5.4
	_ambient_life.preprocess = 2.4
	_ambient_life.emitting = true
	_ambient_life.visibility_aabb = AABB(Vector3(-30, -8, -30), Vector3(60, 22, 60))
	_life_pmat = ParticleProcessMaterial.new()
	_life_pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_life_pmat.emission_box_extents = Vector3(24.0, 5.5, 24.0)
	_life_pmat.direction = Vector3(0.45, 0.15, 0.20)
	_life_pmat.spread = 65.0
	_life_pmat.initial_velocity_min = 0.35
	_life_pmat.initial_velocity_max = 1.15
	_life_pmat.gravity = Vector3(0.25, -0.18, 0.12)
	_life_pmat.turbulence_enabled = true
	_life_pmat.turbulence_noise_strength = 1.15
	_life_pmat.turbulence_noise_scale = 2.8
	_life_pmat.scale_min = 0.26
	_life_pmat.scale_max = 0.62
	_ambient_life.process_material = _life_pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.32, 0.32)
	_life_mat = StandardMaterial3D.new()
	_life_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_life_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_life_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_life_mat.albedo_texture = _get_soft_tex()
	_life_mat.albedo_color = Color(1.0, 0.94, 0.68, 0.72)
	_life_mat.emission_enabled = true
	_life_mat.emission = Color(1.0, 0.92, 0.58)
	_life_mat.emission_energy_multiplier = 0.85
	quad.material = _life_mat
	_ambient_life.draw_pass_1 = quad
	add_child(_ambient_life)

## Partículas luminosas finas dançando nos raios de sol (poeira dourada atmosférica).
func _build_sun_motes() -> void:
	_sun_motes = GPUParticles3D.new()
	_sun_motes.name = "PoeiraRaiosSol"
	_sun_motes.amount = maxi(20, int(60.0 * Graphics.particle_scale))
	_sun_motes.lifetime = 6.5
	_sun_motes.preprocess = 2.8
	_sun_motes.emitting = true
	_sun_motes.visibility_aabb = AABB(Vector3(-24, -6, -24), Vector3(48, 22, 48))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18.0, 7.5, 18.0)
	pm.direction = Vector3(0.2, 0.35, 0.1)
	pm.spread = 80.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.32
	pm.gravity = Vector3(0.06, 0.04, 0.04)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.55
	pm.turbulence_noise_scale = 3.2
	pm.scale_min = 0.14
	pm.scale_max = 0.34
	_sun_motes.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	_sun_motes_mat = StandardMaterial3D.new()
	_sun_motes_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sun_motes_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_sun_motes_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sun_motes_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_sun_motes_mat.albedo_texture = _get_soft_tex()
	_sun_motes_mat.albedo_color = Color(1.0, 0.94, 0.72, 0.34)
	_sun_motes_mat.emission_enabled = true
	_sun_motes_mat.emission = Color(1.0, 0.90, 0.62)
	_sun_motes_mat.emission_energy_multiplier = 1.45
	quad.material = _sun_motes_mat
	_sun_motes.draw_pass_1 = quad
	add_child(_sun_motes)

func _process(delta: float) -> void:
	if target == null or world_map == null or delta <= 0.0001:
		return
	var pos := target.global_position
	if not _had_pos:
		_last_pos = pos
		_had_pos = true
		return
	var disp := pos - _last_pos
	_last_pos = pos
	var speed_xz := Vector2(disp.x, disp.z).length() / delta
	var gh := world_map.get_height_fast(pos.x, pos.z)
	var wl := world_map.get_water_level(pos.x, pos.z)
	var in_water := wl != -INF and pos.y <= wl + 0.55

	# 1. Respingos de água (splash ao entrar na água ou correr/nadar na superfície).
	var just_entered := in_water and not _was_in_water
	_was_in_water = in_water
	if in_water and (speed_xz > 1.8 or just_entered):
		_splash.global_position = Vector3(pos.x, wl + 0.08, pos.z)
		_splash.emitting = true
	else:
		_splash.emitting = false

	# 2. Poeira / neve sob os pés, patas do cavalo e rodas da carroça.
	var mounted := bool(target.get("mounted")) if target.get("mounted") != null else false
	var wagon := bool(target.get("wagon_attached")) if target.get("wagon_attached") != null else false
	var on_ground := (not in_water) and absf(pos.y - gh) < 2.2
	var min_spd := 4.4 if mounted else 6.2
	if on_ground and speed_xz >= min_spd and speed_xz < 45.0:
		var bid := world_map.get_biome_id(pos.x, pos.z)
		_dust.global_position = Vector3(pos.x, gh + 0.14, pos.z)
		_dust_pmat.emission_box_extents = Vector3(1.15 if wagon else (0.75 if mounted else 0.45), 0.12, 1.35 if wagon else 0.55)
		if gh > 185.0 and bid != &"draconiano":
			_dust_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.48)
		elif bid == &"draconiano":
			_dust_mat.albedo_color = Color(0.32, 0.25, 0.24, 0.44)
		elif bid == &"orc":
			_dust_mat.albedo_color = Color(0.42, 0.48, 0.30, 0.40)
		elif bid == &"sombrio":
			_dust_mat.albedo_color = Color(0.52, 0.44, 0.62, 0.38)
		else:
			_dust_mat.albedo_color = Color(0.84, 0.76, 0.60, 0.42 if mounted else 0.32)
		_dust.emitting = true
	else:
		_dust.emitting = false

	# 3. Névoa rasteira de pântano / floresta sombria / lago ao amanhecer / clima de névoa.
	_mist_timer += delta
	if _mist_timer >= 0.45:
		_mist_timer = 0.0
		var bid := world_map.get_biome_id(pos.x, pos.z)
		var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
		var near_lake := Vector2(pos.x, pos.z).distance_to(lake_c) < float(world_map.lake.get("raio", 420.0)) + 160.0
		var weather_mist := atmosphere != null and atmosphere.has_method("current_weather_id") and atmosphere.current_weather_id() == &"nevoa"
		var is_dawn_dusk := atmosphere != null and (absf(atmosphere.time_of_day - 0.25) < 0.09 or absf(atmosphere.time_of_day - 0.75) < 0.09)
		var show_mist := (bid == &"orc") or (bid == &"sombrio") or weather_mist or (near_lake and is_dawn_dusk)
		_ground_mist.emitting = show_mist
		if show_mist:
			var base_y := maxf(gh, wl if wl != -INF else 0.0)
			_ground_mist.global_position = Vector3(pos.x, base_y + 1.4, pos.z)
			if bid == &"orc":
				_mist_mat.albedo_color = Color(0.56, 0.68, 0.46, 0.19)
			elif bid == &"sombrio":
				_mist_mat.albedo_color = Color(0.54, 0.42, 0.70, 0.18)
			else:
				_mist_mat.albedo_color = Color(0.82, 0.88, 0.94, 0.16)

		# 4. Vida atmosférica flutuante (pétalas, pólen, folhas de outono, brasas, esporos e vaga-lumes noturnos).
		if _ambient_life != null:
			var base_life_y := maxf(gh, wl if wl != -INF else 0.0)
			_ambient_life.global_position = Vector3(pos.x, base_life_y + 4.2, pos.z)
			var is_night := WorldAtmosphere.global_night_factor > 0.35
			var season := WorldSeasons.global_season
			if is_night and bid != &"anao":
				var fcol := Color(0.96, 1.0, 0.46, 0.88)
				if bid == &"elfo":
					fcol = Color(0.42, 1.0, 0.80, 0.90)
				elif bid == &"sombrio":
					fcol = Color(0.78, 0.44, 1.0, 0.90)
				elif bid == &"draconiano":
					fcol = Color(1.0, 0.48, 0.14, 0.92)
				elif bid == &"orc":
					fcol = Color(0.64, 0.98, 0.34, 0.86)
				_life_mat.albedo_color = fcol
				_life_mat.emission = Color(fcol.r, fcol.g, fcol.b)
				_life_mat.emission_energy_multiplier = 2.4
				_life_pmat.gravity = Vector3(0.08, 0.18, 0.06)
			else:
				match bid:
					&"draconiano":
						_life_mat.albedo_color = Color(1.0, 0.48, 0.14, 0.88)
						_life_mat.emission = Color(1.0, 0.42, 0.08)
						_life_mat.emission_energy_multiplier = 2.2
						_life_pmat.gravity = Vector3(0.45, 0.95, 0.18)
					&"elfo":
						_life_mat.albedo_color = Color(0.54, 1.0, 0.82, 0.78)
						_life_mat.emission = Color(0.40, 0.98, 0.78)
						_life_mat.emission_energy_multiplier = 1.45
						_life_pmat.gravity = Vector3(0.18, 0.16, 0.12)
					&"sombrio":
						_life_mat.albedo_color = Color(0.76, 0.48, 1.0, 0.76)
						_life_mat.emission = Color(0.70, 0.36, 1.0)
						_life_mat.emission_energy_multiplier = 1.55
						_life_pmat.gravity = Vector3(0.12, 0.24, 0.08)
					&"orc":
						_life_mat.albedo_color = Color(0.66, 0.96, 0.38, 0.72)
						_life_mat.emission = Color(0.56, 0.90, 0.30)
						_life_mat.emission_energy_multiplier = 1.05
						_life_pmat.gravity = Vector3(0.14, 0.14, 0.10)
					&"anao":
						_life_mat.albedo_color = Color(0.90, 0.96, 1.0, 0.72)
						_life_mat.emission = Color(0.78, 0.90, 1.0)
						_life_mat.emission_energy_multiplier = 0.55
						_life_pmat.gravity = Vector3(0.65, -0.85, 0.25)
					_:
						if season == WorldSeasons.Season.OUTONO:
							_life_mat.albedo_color = Color(0.98, 0.58, 0.22, 0.82)
							_life_mat.emission = Color(0.96, 0.54, 0.20)
							_life_mat.emission_energy_multiplier = 0.40
							_life_pmat.gravity = Vector3(0.52, -0.58, 0.24)
						elif season == WorldSeasons.Season.INVERNO:
							_life_mat.albedo_color = Color(0.92, 0.97, 1.0, 0.76)
							_life_mat.emission = Color(0.84, 0.92, 1.0)
							_life_mat.emission_energy_multiplier = 0.45
							_life_pmat.gravity = Vector3(0.45, -0.75, 0.20)
						elif season == WorldSeasons.Season.PRIMAVERA:
							_life_mat.albedo_color = Color(1.0, 0.82, 0.90, 0.80)
							_life_mat.emission = Color(1.0, 0.80, 0.86)
							_life_mat.emission_energy_multiplier = 0.55
							_life_pmat.gravity = Vector3(0.32, -0.24, 0.16)
						else:
							_life_mat.albedo_color = Color(1.0, 0.95, 0.68, 0.72)
							_life_mat.emission = Color(1.0, 0.92, 0.56)
							_life_mat.emission_energy_multiplier = 0.75
							_life_pmat.gravity = Vector3(0.28, -0.14, 0.15)

		# 5. Poeira luminosa nos raios de sol (mais intensa ao amanhecer/entardecer e clareiras ensolaradas).
		if _sun_motes != null:
			var base_m_y := maxf(gh, wl if wl != -INF else 0.0)
			_sun_motes.global_position = Vector3(pos.x, base_m_y + 5.5, pos.z)
			var is_rain := WorldAtmosphere.global_is_raining
			var night_f := WorldAtmosphere.global_night_factor
			_sun_motes.emitting = (not is_rain) and (night_f < 0.72)
			if _sun_motes.emitting:
				var tod := WorldAtmosphere.global_time_of_day
				var golden := clampf(1.0 - minf(absf(tod - 0.26), absf(tod - 0.74)) / 0.12, 0.0, 1.0)
				var mcol := Color(1.0, 0.94, 0.74, 0.28 + golden * 0.22)
				if bid == &"elfo":
					mcol = Color(0.56, 1.0, 0.84, 0.34 + golden * 0.18)
				elif bid == &"draconiano":
					mcol = Color(1.0, 0.54, 0.20, 0.36)
				elif bid == &"sombrio":
					mcol = Color(0.76, 0.52, 1.0, 0.30)
				_sun_motes_mat.albedo_color = mcol
				_sun_motes_mat.emission = Color(mcol.r, mcol.g, mcol.b)
				_sun_motes_mat.emission_energy_multiplier = 1.35 + golden * 0.95
