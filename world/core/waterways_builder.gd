class_name WaterwaysBuilder
extends Node3D
## Constrói os rios (com correnteza, corredeiras e névoa de cachoeiras),
## o Lago Central (com margem orgânica) e o rio de magma a partir das splines
## do WorldMap, mantendo a altura 100% sincronizada com WorldMap.get_water_level().

var world_map: WorldMap
var water_material: Material
var swamp_material: Material
var magma_material: Material
var viewer: Node3D
## Lista de ShaderMaterials de água criados para sincronização com dia/noite.
var water_materials: Array[ShaderMaterial] = []

var _mist_emitters: Array[GPUParticles3D] = []
var _cull_timer: float = 0.0

func setup(map: WorldMap, p_water: Material, p_magma: Material,
		p_swamp: Material = null, p_viewer: Node3D = null) -> void:
	world_map = map
	water_material = p_water
	magma_material = p_magma
	swamp_material = p_swamp if p_swamp != null else p_water
	viewer = p_viewer
	water_materials.clear()
	if water_material is ShaderMaterial:
		water_materials.append(water_material as ShaderMaterial)
	if swamp_material is ShaderMaterial and not water_materials.has(swamp_material):
		water_materials.append(swamp_material as ShaderMaterial)
	_build_all()

func _process(delta: float) -> void:
	if viewer == null or _mist_emitters.is_empty():
		return
	_cull_timer += delta
	if _cull_timer < 0.65:
		return
	_cull_timer = 0.0
	var vp := viewer.global_position
	for em in _mist_emitters:
		if is_instance_valid(em):
			var d2 := em.global_position.distance_squared_to(vp)
			var should_emit := d2 <= 420.0 * 420.0
			if em.emitting != should_emit:
				em.emitting = should_emit

func _build_all() -> void:
	for river in world_map.rivers:
		_build_river(river)
	_build_lake()

func _make_river_material(rname: String, is_swamp: bool) -> Material:
	var base := swamp_material if is_swamp else water_material
	if not (base is ShaderMaterial):
		return base
	var mat := (base as ShaderMaterial).duplicate() as ShaderMaterial
	mat.set_shader_parameter("is_river", 1.0)
	if is_swamp:
		mat.set_shader_parameter("flow_speed", 0.36)
		mat.set_shader_parameter("wave_strength", 0.04)
	elif rname.contains("Sagrado"):
		mat.set_shader_parameter("flow_speed", 1.25)
		mat.set_shader_parameter("wave_strength", 0.07)
		mat.set_shader_parameter("shallow_color", Color(0.16, 0.82, 0.68))
		mat.set_shader_parameter("deep_color", Color(0.04, 0.28, 0.36))
	else:
		mat.set_shader_parameter("flow_speed", 1.48)
		mat.set_shader_parameter("wave_strength", 0.08)
	water_materials.append(mat)
	return mat

func _build_river(river: Dictionary) -> void:
	var pts: PackedVector2Array = river["pontos"]
	var levels: PackedFloat32Array = river["niveis"]
	var width: float = float(river["largura"])
	var depth: float = float(river["profundidade"])
	var is_magma: bool = StringName(river["tipo"]) == &"magma"
	var rname: String = String(river["nome"])
	var is_swamp: bool = rname.contains("Pantanoso")

	# Subdivide a spline em passos de ~18 m para capturar corredeiras e curvas suaves.
	var samples: Array[Dictionary] = []
	var accum_dist := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		var steps := maxi(ceili(seg_len / 18.0), 2)
		var start_s := 0 if i == 0 else 1
		for s in range(start_s, steps + 1):
			var t := float(s) / float(steps)
			var p := a.lerp(b, t)
			var raw_lvl := lerpf(levels[i], levels[i + 1], t)
			var y := world_map.river_surface_y(p.x, p.y, raw_lvl, depth, is_magma)
			if not samples.is_empty():
				var prev_p: Vector2 = samples[samples.size() - 1]["pos"]
				accum_dist += prev_p.distance_to(p)
			samples.append({"pos": p, "y": y, "dist": accum_dist})

	if samples.size() < 2:
		return

	# Calcula declive suavizado por amostra para gerar espuma de corredeiras e cachoeiras.
	var raw_slopes := PackedFloat32Array()
	raw_slopes.resize(samples.size())
	for i in samples.size():
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, samples.size() - 1)
		var ds := maxf(float(samples[i1]["dist"]) - float(samples[i0]["dist"]), 1.0)
		var dy := absf(float(samples[i1]["y"]) - float(samples[i0]["y"]))
		raw_slopes[i] = dy / ds

	var rapids := PackedFloat32Array()
	rapids.resize(samples.size())
	for i in samples.size():
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, samples.size() - 1)
		var avg_sl := (raw_slopes[i0] + raw_slopes[i] * 2.0 + raw_slopes[i1]) * 0.25
		rapids[i] = clampf(smoothstep(0.032, 0.135, avg_sl), 0.0, 1.0)

	# 4 colunas transversais [-1.0, -0.45, +0.45, +1.0] para espuma real nas margens e centro fluido.
	var cols: Array[PackedVector3Array] = [
		PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(),
	]
	const LANE_OFFS := [-1.0, -0.45, 0.45, 1.0]
	const LANE_U := [0.0, 0.275, 0.725, 1.0]
	const LANE_BANK := [1.0, 0.08, 0.08, 1.0]
	var dists := PackedFloat32Array()
	var half_w := width * 0.64
	for i in samples.size():
		var p: Vector2 = samples[i]["pos"]
		var y: float = float(samples[i]["y"])
		var d: float = float(samples[i]["dist"])
		var tang := Vector2.ZERO
		if i > 0:
			tang += (p - (samples[i - 1]["pos"] as Vector2)).normalized()
		if i < samples.size() - 1:
			tang += ((samples[i + 1]["pos"] as Vector2) - p).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector2(1.0, 0.0)
		else:
			tang = tang.normalized()
		var side := Vector2(-tang.y, tang.x) * half_w
		for c_idx in 4:
			var f: float = LANE_OFFS[c_idx]
			cols[c_idx].append(Vector3(p.x + side.x * f, y, p.y + side.y * f))
		dists.append(d)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_scale := 0.04
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var last_mist_dist := -999.0

	for i in range(samples.size() - 1):
		var pa: Vector2 = samples[i]["pos"]
		var pb: Vector2 = samples[i + 1]["pos"]
		var mid := pa.lerp(pb, 0.5)
		# Não duplica malha de água dentro do Lago Central (evita z-fighting e preserva a Ilha Central).
		if not is_magma:
			var lr := world_map.lake_radius_at(mid.x, mid.y)
			if mid.distance_to(lake_c) < lr * 0.88:
				continue
		var va := dists[i] * v_scale
		var vb := dists[i + 1] * v_scale
		var ra := rapids[i]
		var rb := rapids[i + 1]
		for c_idx in 3:
			var a0 := cols[c_idx][i]
			var a1 := cols[c_idx + 1][i]
			var b0 := cols[c_idx][i + 1]
			var b1 := cols[c_idx + 1][i + 1]
			var u0: float = LANE_U[c_idx]
			var u1: float = LANE_U[c_idx + 1]
			var bk0: float = LANE_BANK[c_idx]
			var bk1: float = LANE_BANK[c_idx + 1]
			_emit_river_quad(st, a0, b0, b1, a1, u0, u1, va, vb, ra, rb, bk0, bk1)

		# Névoa estilizada de cachoeira/corredeira nos trechos mais íngremes dos rios de água.
		if not is_magma and not is_swamp and raw_slopes[i] >= 0.072 and (dists[i] - last_mist_dist) >= 95.0:
			last_mist_dist = dists[i]
			var my := lerpf(float(samples[i]["y"]), float(samples[i + 1]["y"]), 0.5)
			_spawn_cascade_mist(Vector3(mid.x, my + 0.6, mid.y), width * 0.42)

	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if is_magma:
		mi.material_override = magma_material
	else:
		mi.material_override = _make_river_material(rname, is_swamp)
	mi.name = "Rio_" + rname
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

func _spawn_cascade_mist(world_pos: Vector3, spread: float) -> void:
	var p := GPUParticles3D.new()
	p.name = "NevoaCorredeira"
	p.position = world_pos
	p.amount = maxi(8, int(18 * Graphics.particle_scale))
	p.lifetime = 2.6
	p.preprocess = 1.0
	p.visibility_aabb = AABB(Vector3(-spread - 6.0, -4.0, -spread - 6.0), Vector3(spread * 2.0 + 12.0, 14.0, spread * 2.0 + 12.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(spread, 0.6, spread)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 35.0
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.0, -0.5, 0.0)
	pm.scale_min = 1.6
	pm.scale_max = 3.6
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 1.4)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.90, 0.96, 1.0, 0.24)
	qm.albedo_texture = _mist_dot_texture()
	quad.material = qm
	p.draw_pass_1 = quad
	add_child(p)
	_mist_emitters.append(p)

static var _mist_tex: Texture2D
static func _mist_dot_texture() -> Texture2D:
	if _mist_tex != null:
		return _mist_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(float(x) - 15.5, float(y) - 15.5).length() / 16.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a * 0.85))
	_mist_tex = ImageTexture.create_from_image(img)
	return _mist_tex

func _build_lake() -> void:
	var lake: Dictionary = world_map.lake
	var center: Vector2 = lake["centro"]
	# Estende o disco além da margem orgânica para encaixar sob todas as enseadas sem fresta.
	var radius: float = float(lake["raio"]) * 1.18
	var level: float = float(lake["nivel"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 64
	var rings := 12
	var c := Vector3(center.x, level, center.y)

	for r_idx in rings:
		var r0 := radius * float(r_idx) / float(rings)
		var r1 := radius * float(r_idx + 1) / float(rings)
		for i in segments:
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var dir0 := Vector2(cos(a0), sin(a0))
			var dir1 := Vector2(cos(a1), sin(a1))
			if r_idx == 0:
				var p0 := Vector3(center.x + dir0.x * r1, level, center.y + dir0.y * r1)
				var p1 := Vector3(center.x + dir1.x * r1, level, center.y + dir1.y * r1)
				_emit_water_v(st, c, Vector2(0.5, 0.5), Color(0, 0, 0, 1))
				_emit_water_v(st, p0, Vector2(0.5, 0.5) + dir0 * (0.5 / float(rings)), Color(0, 0, 0, 1))
				_emit_water_v(st, p1, Vector2(0.5, 0.5) + dir1 * (0.5 / float(rings)), Color(0, 0, 0, 1))
			else:
				var q00 := Vector3(center.x + dir0.x * r0, level, center.y + dir0.y * r0)
				var q10 := Vector3(center.x + dir0.x * r1, level, center.y + dir0.y * r1)
				var q11 := Vector3(center.x + dir1.x * r1, level, center.y + dir1.y * r1)
				var q01 := Vector3(center.x + dir1.x * r0, level, center.y + dir1.y * r0)
				var uv00 := Vector2(0.5, 0.5) + dir0 * (0.5 * float(r_idx) / float(rings))
				var uv10 := Vector2(0.5, 0.5) + dir0 * (0.5 * float(r_idx + 1) / float(rings))
				var uv11 := Vector2(0.5, 0.5) + dir1 * (0.5 * float(r_idx + 1) / float(rings))
				var uv01 := Vector2(0.5, 0.5) + dir1 * (0.5 * float(r_idx) / float(rings))
				_emit_water_v(st, q00, uv00, Color(0, 0, 0, 1))
				_emit_water_v(st, q10, uv10, Color(0, 0, 0, 1))
				_emit_water_v(st, q11, uv11, Color(0, 0, 0, 1))
				_emit_water_v(st, q00, uv00, Color(0, 0, 0, 1))
				_emit_water_v(st, q11, uv11, Color(0, 0, 0, 1))
				_emit_water_v(st, q01, uv01, Color(0, 0, 0, 1))

	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = water_material
	mi.name = "Lago_Aethra"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

func _emit_water_v(st: SurfaceTool, v: Vector3, uv: Vector2, col: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(col)
	st.set_uv(uv)
	st.add_vertex(v)

func _emit_river_quad(st: SurfaceTool, a0: Vector3, b0: Vector3, b1: Vector3, a1: Vector3,
		u0: float, u1: float, va: float, vb: float, ra: float, rb: float, bk0: float, bk1: float) -> void:
	var ca0 := Color(ra, bk0, 0.0, 1.0)
	var cb0 := Color(rb, bk0, 0.0, 1.0)
	var cb1 := Color(rb, bk1, 0.0, 1.0)
	var ca1 := Color(ra, bk1, 0.0, 1.0)
	_emit_water_v(st, a0, Vector2(u0, va), ca0)
	_emit_water_v(st, b0, Vector2(u0, vb), cb0)
	_emit_water_v(st, b1, Vector2(u1, vb), cb1)
	_emit_water_v(st, a0, Vector2(u0, va), ca0)
	_emit_water_v(st, b1, Vector2(u1, vb), cb1)
	_emit_water_v(st, a1, Vector2(u1, va), ca1)
