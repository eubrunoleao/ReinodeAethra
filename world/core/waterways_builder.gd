class_name WaterwaysBuilder
extends Node3D
## Constrói os rios (com correnteza, corredeiras e névoa de cachoeiras),
## o Lago Central (com margem orgânica) e o rio de magma a partir das splines
## do WorldMap, mantendo a altura 100% sincronizada com WorldMap.get_water_level().

const WATERFALL_SHADER := preload("res://world/shaders/waterfall.gdshader")
const WIND_SHADER := preload("res://world/shaders/foliage_wind.gdshader")
const ROCK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"
const WOOD_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"

## Catálogo das 4 grandes Cachoeiras 3D (Rio Aethra descendo Monte Eldros + Rio Sagrado).
static func waterfall_spots() -> Array[Dictionary]:
	return [
		{
			"id": "cachoeira_eldros", "nome": "Cachoeira Alta de Eldros",
			"river": "Rio Aethra", "seg": 0, "t": 0.22,
			"pos": Vector2(1663.0, -2107.0), "drop": 17.0, "width": 20.0,
			"color": Color(0.24, 0.72, 0.90),
		},
		{
			"id": "cachoeira_anoes", "nome": "Cachoeira da Serra Anã",
			"river": "Rio Aethra", "seg": 1, "t": 0.45,
			"pos": Vector2(1002.0, -1580.0), "drop": 15.0, "width": 21.0,
			"color": Color(0.22, 0.70, 0.88),
		},
		{
			"id": "cachoeira_vale", "nome": "Cachoeira do Vale de Aethra",
			"river": "Rio Aethra", "seg": 3, "t": 0.35,
			"pos": Vector2(162.0, -475.0), "drop": 13.0, "width": 22.0,
			"color": Color(0.24, 0.76, 0.90),
		},
		{
			"id": "cachoeira_elysiania", "nome": "Cachoeira de Elysiania",
			"river": "Rio Sagrado", "seg": 0, "t": 0.25,
			"pos": Vector2(-912.0, -2787.0), "drop": 13.5, "width": 16.0,
			"color": Color(0.18, 0.82, 0.72),
		},
	]

var world_map: WorldMap
var water_material: Material
var swamp_material: Material
var magma_material: Material
var viewer: Node3D
## Lista de ShaderMaterials de água criados para sincronização com dia/noite.
var water_materials: Array[ShaderMaterial] = []
## Material dedicado do Lago Central (permite Reflexo Planar sem afetar rios/oceanos).
var lake_material: ShaderMaterial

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
	_build_waterfalls()
	_build_living_shores()
	_build_shore_piers()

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
	if water_material is ShaderMaterial:
		lake_material = (water_material as ShaderMaterial).duplicate() as ShaderMaterial
		lake_material.set_shader_parameter("wave_strength", 0.10)
		lake_material.set_shader_parameter("wave_speed", 0.48)
		lake_material.set_shader_parameter("planar_distortion", 0.030)
		water_materials.append(lake_material)
		mi.material_override = lake_material
	else:
		mi.material_override = water_material
	mi.name = "Lago_Aethra"
	# Camada visual 2: visível pela câmera principal, ignorada pela câmera de Reflexo Planar.
	mi.layers = 2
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

# --- Cachoeiras 3D Animadas --------------------------------------------------

func _build_waterfalls() -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color("#747a82")
	rock_mat.roughness = 0.72
	rock_mat.metallic = 0.06
	rock_mat.uv1_triplanar = true
	rock_mat.uv1_scale = Vector3(1.8, 1.8, 1.8)
	if ResourceLoader.exists(ROCK_ALBEDO):
		rock_mat.albedo_texture = load(ROCK_ALBEDO) as Texture2D

	for wf in waterfall_spots():
		var rname := String(wf["river"])
		var river_def: Dictionary = {}
		for r in world_map.rivers:
			if String(r["nome"]) == rname:
				river_def = r
				break
		if river_def.is_empty():
			continue
		var pts: PackedVector2Array = river_def["pontos"]
		var lvls: PackedFloat32Array = river_def["niveis"]
		var depth: float = float(river_def["profundidade"])
		var seg := clampi(int(wf["seg"]), 0, pts.size() - 2)
		var t := float(wf["t"])
		var pa := pts[seg]
		var pb := pts[seg + 1]
		var p2 := pa.lerp(pb, t)
		var tang := (pb - pa).normalized()
		var side := Vector2(-tang.y, tang.x)
		var raw_lvl := lerpf(lvls[seg], lvls[seg + 1], t)
		var base_y := world_map.river_surface_y(p2.x, p2.y, raw_lvl, depth, false)
		var drop: float = float(wf["drop"])
		var top_y := base_y + drop
		var half_w: float = float(wf["width"]) * 0.5
		var wcol: Color = wf["color"] as Color

		var root := Node3D.new()
		root.name = "Cachoeira_" + String(wf["id"])
		add_child(root)

		# Degrau rochoso superior + paredões laterais molhados emoldurando a queda d'água.
		var ledge_p2 := p2 - tang * 3.8
		var ledge := MeshInstance3D.new()
		var lbm := BoxMesh.new()
		lbm.size = Vector3(half_w * 2.5, drop * 0.96, 7.5)
		ledge.mesh = lbm
		ledge.material_override = rock_mat
		ledge.position = Vector3(ledge_p2.x, base_y + drop * 0.45, ledge_p2.y)
		ledge.rotation.y = atan2(tang.x, tang.y)
		ledge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ledge.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(ledge)

		for s_dir in [-1.0, 1.0]:
			for k in 3:
				var bp2 := p2 + side * (s_dir * (half_w + 2.8 + float(k) * 2.4)) + tang * (float(k) * 3.0 - 2.0)
				var b_mi := MeshInstance3D.new()
				var sp := SphereMesh.new()
				sp.radius = 3.6 + float(k) * 0.9
				sp.height = (3.6 + float(k) * 0.9) * 1.45
				sp.radial_segments = 8
				sp.rings = 5
				b_mi.mesh = sp
				b_mi.material_override = rock_mat
				b_mi.position = Vector3(bp2.x, base_y + drop * (0.55 - float(k) * 0.22), bp2.y)
				b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				b_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				root.add_child(b_mi)

		# Cortina parabólica animada da cachoeira (10 fatias horizontais x 10 verticais).
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs_u := 10
		var segs_v := 10
		var grid_pts: Array[PackedVector3Array] = []
		var out_hint := Vector3(tang.x, 0.25, tang.y).normalized()
		for iv in segs_v + 1:
			var v := float(iv) / float(segs_v)
			# Trajetória parabólica natural da água caindo para frente.
			var fwd_off := sin(v * PI * 0.5) * 6.8 + v * 1.6
			var y := lerpf(top_y + 0.4, base_y - 0.6, v * v * 0.72 + v * 0.28)
			var row := PackedVector3Array()
			for iu in segs_u + 1:
				var u := float(iu) / float(segs_u)
				var s_off := lerpf(-half_w, half_w, u)
				var bulge := sin(u * PI) * 1.35 * sin(v * PI * 0.6)
				var wp := p2 + tang * (fwd_off + bulge) + side * s_off
				row.append(Vector3(wp.x, y, wp.y))
			grid_pts.append(row)

		for iv in segs_v:
			var v0 := float(iv) / float(segs_v)
			var v1 := float(iv + 1) / float(segs_v)
			for iu in segs_u:
				var u0 := float(iu) / float(segs_u)
				var u1 := float(iu + 1) / float(segs_u)
				var a0 := grid_pts[iv][iu]
				var a1 := grid_pts[iv][iu + 1]
				var b0 := grid_pts[iv + 1][iu]
				var b1 := grid_pts[iv + 1][iu + 1]
				var nrm := (a1 - a0).cross(b0 - a0)
				if nrm.length_squared() < 0.0001:
					nrm = out_hint
				else:
					nrm = nrm.normalized()
					if nrm.dot(out_hint) < 0.0:
						nrm = -nrm
				st.set_normal(nrm); st.set_uv(Vector2(u0, v0)); st.add_vertex(a0)
				st.set_normal(nrm); st.set_uv(Vector2(u1, v0)); st.add_vertex(a1)
				st.set_normal(nrm); st.set_uv(Vector2(u1, v1)); st.add_vertex(b1)
				st.set_normal(nrm); st.set_uv(Vector2(u0, v0)); st.add_vertex(a0)
				st.set_normal(nrm); st.set_uv(Vector2(u1, v1)); st.add_vertex(b1)
				st.set_normal(nrm); st.set_uv(Vector2(u0, v1)); st.add_vertex(b0)

		st.index()
		var wf_mat := ShaderMaterial.new()
		wf_mat.shader = WATERFALL_SHADER
		wf_mat.set_shader_parameter("water_color", wcol)
		wf_mat.set_shader_parameter("foam_color", Color(0.92, 0.98, 1.0))
		wf_mat.set_shader_parameter("flow_speed", 1.75)

		var curtain := MeshInstance3D.new()
		curtain.mesh = st.commit()
		curtain.material_override = wf_mat
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		curtain.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(curtain)

		# Piscina espumante na base da cachoeira + névoa espessa subindo.
		var splash_p2 := p2 + tang * 8.2
		var splash := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = half_w * 0.95
		sm.bottom_radius = half_w * 1.15
		sm.height = 0.25
		sm.radial_segments = 18
		splash.mesh = sm
		var sp_mat := StandardMaterial3D.new()
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_mat.albedo_color = Color(0.90, 0.97, 1.0, 0.62)
		splash.material_override = sp_mat
		splash.position = Vector3(splash_p2.x, base_y + 0.22, splash_p2.y)
		splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splash.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(splash)

		_spawn_cascade_mist(Vector3(splash_p2.x, base_y + 2.2, splash_p2.y), half_w * 0.78)
		_spawn_cascade_mist(Vector3(p2.x + tang.x * 3.5, base_y + drop * 0.55, p2.y + tang.y * 3.5), half_w * 0.55)

# --- Margens Vivas: Juncos, Vitórias-Régias, Lótus e Pedras de Rio -----------

func _build_living_shores() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90521

	var reed_xfs: Array[Transform3D] = []
	var lily_xfs: Array[Transform3D] = []
	var lotus_xfs: Array[Transform3D] = []
	var rock_xfs: Array[Transform3D] = []

	# 1. Margem inteira do Lago Central de Aethra (anel orgânico + margem da Ilha Central).
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var lake_lvl: float = float(world_map.lake.get("nivel", 2.0))
	for i in 190:
		var ang := float(i) * (TAU / 190.0) + rng.randf_range(-0.015, 0.015)
		var dir := Vector2(cos(ang), sin(ang))
		var lr := world_map.lake_radius_at(lake_c.x + dir.x * 380.0, lake_c.y + dir.y * 380.0)
		var shore_p := lake_c + dir * (lr + rng.randf_range(-10.0, 12.0))
		if world_map.is_on_road(shore_p.x, shore_p.y, 6.0):
			continue
		var h := world_map.get_height_fast(shore_p.x, shore_p.y)
		if h >= lake_lvl - 0.5 and h <= lake_lvl + 3.2:
			var s := rng.randf_range(0.85, 1.45)
			reed_xfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s)),
				Vector3(shore_p.x, h - 0.1, shore_p.y)))
			if i % 3 == 0:
				var rs := rng.randf_range(0.65, 1.55)
				rock_xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3))).scaled(Vector3(rs * 1.3, rs * 0.72, rs)),
					Vector3(shore_p.x + rng.randf_range(-2.5, 2.5), h - 0.15, shore_p.y + rng.randf_range(-2.5, 2.5))))
		# Vitórias-régias flutuando na água rasa próxima à margem.
		if i % 2 == 0:
			for k in 2:
				var wp := lake_c + dir * (lr - rng.randf_range(12.0, 34.0)) + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
				if world_map.get_height_fast(wp.x, wp.y) < lake_lvl - 0.35:
					var ls := rng.randf_range(0.75, 1.45)
					var xf := Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(ls, 1.0, ls)),
						Vector3(wp.x, lake_lvl + 0.06, wp.y))
					lily_xfs.append(xf)
					if rng.randf() < 0.32:
						lotus_xfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(ls, ls, ls)),
							Vector3(wp.x, lake_lvl + 0.14, wp.y)))

	# 2. Margens dos 3 rios de água (Rio Aethra, Rio Pantanoso e Rio Sagrado).
	for river in world_map.rivers:
		if StringName(river["tipo"]) == &"magma":
			continue
		var rname := String(river["nome"])
		var is_swamp := rname.contains("Pantanoso")
		var pts: PackedVector2Array = river["pontos"]
		var lvls: PackedFloat32Array = river["niveis"]
		var rw: float = float(river["largura"])
		var depth: float = float(river["profundidade"])
		for s_idx in range(pts.size() - 1):
			var a := pts[s_idx]
			var b := pts[s_idx + 1]
			var seg_len := a.distance_to(b)
			var steps := maxi(int(seg_len / 58.0), 2)
			var tang := (b - a).normalized()
			var side := Vector2(-tang.y, tang.x)
			for k in steps:
				var t := (float(k) + rng.randf_range(0.15, 0.85)) / float(steps)
				var mid := a.lerp(b, t)
				if mid.distance_to(lake_c) < 425.0:
					continue
				var raw_l := lerpf(lvls[s_idx], lvls[s_idx + 1], t)
				var wy := world_map.river_surface_y(mid.x, mid.y, raw_l, depth, false)
				for side_s in [-1.0, 1.0]:
					var bp := mid + side * (side_s * (rw * rng.randf_range(0.62, 0.98)))
					if world_map.is_on_road(bp.x, bp.y, 7.0):
						continue
					var bh := world_map.get_height_fast(bp.x, bp.y)
					if bh < wy - 0.6 or bh > wy + 4.0:
						continue
					var rs := rng.randf_range(0.85, 1.45)
					reed_xfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(rs, rs * rng.randf_range(0.95, 1.35), rs)),
						Vector3(bp.x, bh - 0.1, bp.y)))
					if rng.randf() < 0.48:
						var bs := rng.randf_range(0.75, 1.85)
						rock_xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3))).scaled(Vector3(bs * 1.35, bs * 0.72, bs)),
							Vector3(bp.x + rng.randf_range(-2.0, 2.0), bh - 0.12, bp.y + rng.randf_range(-2.0, 2.0))))
				# Vitórias-régias em rios calmos (Pantanoso, Sagrado e trecho sul de Aethra).
				if (is_swamp or wy < 14.0) and rng.randf() < 0.65:
					var lp := mid + side * rng.randf_range(-rw * 0.38, rw * 0.38)
					if world_map.get_height_fast(lp.x, lp.y) < wy - 0.25:
						var ls := rng.randf_range(0.8, 1.5)
						lily_xfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(ls, 1.0, ls)),
							Vector3(lp.x, wy + 0.06, lp.y)))
						if rng.randf() < 0.35:
							lotus_xfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(ls, ls, ls)),
								Vector3(lp.x, wy + 0.14, lp.y)))

	_spawn_shore_multimesh("JuncosMargens", _build_reed_mesh(), reed_xfs, 220.0)
	_spawn_shore_multimesh("VitoriasRegias", _build_lilypad_mesh(), lily_xfs, 190.0)
	_spawn_shore_multimesh("FloresLotus", _build_lotus_mesh(), lotus_xfs, 160.0)
	_spawn_shore_multimesh("PedrasRio", _build_river_rock_mesh(), rock_xfs, 240.0)

func _spawn_shore_multimesh(node_name: String, mesh: Mesh, xfs: Array[Transform3D], vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = vis_end
	add_child(mmi)

func _build_reed_mesh() -> ArrayMesh:
	# Tufo de 6 lâminas de junco + 2 espigas de taboa (cattails) com vento na GPU!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green_base := Color("#366224")
	var green_tip := Color("#6ca83e")
	var cattail_col := Color("#5c361a")
	for i in 6:
		var ang := float(i) * (TAU / 6.0) + 0.2
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		var off := dir * 0.22
		var h := 1.45 + float(i % 3) * 0.28
		var lean := dir * 0.24
		var b0 := Vector3(off.x - perp.x * 0.08, 0.0, off.y - perp.y * 0.08)
		var b1 := Vector3(off.x + perp.x * 0.08, 0.0, off.y + perp.y * 0.08)
		var tip := Vector3(off.x + lean.x, h, off.y + lean.y)
		st.set_normal(Vector3.UP); st.set_color(green_base); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)
		st.set_normal(Vector3.UP); st.set_color(green_base); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b1)
		st.set_normal(Vector3.UP); st.set_color(green_tip);  st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tip)
		if i < 2:
			var ch := h * 0.78
			var cp := Vector3(off.x + lean.x * 0.78, ch, off.y + lean.y * 0.78)
			var w := 0.085
			var c0 := cp + Vector3(-perp.x * w, -0.18, -perp.y * w)
			var c1 := cp + Vector3(perp.x * w, -0.18, perp.y * w)
			var c2 := cp + Vector3(perp.x * w, 0.18, perp.y * w)
			var c3 := cp + Vector3(-perp.x * w, 0.18, -perp.y * w)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(0, 0)); st.add_vertex(c0)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(1, 0)); st.add_vertex(c1)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(1, 1)); st.add_vertex(c2)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(0, 0)); st.add_vertex(c0)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(1, 1)); st.add_vertex(c2)
			st.set_normal(Vector3.UP); st.set_color(cattail_col); st.set_uv(Vector2(0, 1)); st.add_vertex(c3)
	var mesh := st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = WIND_SHADER
	wm.set_shader_parameter("use_vertex_color", 1.0)
	wm.set_shader_parameter("wind_strength", 0.22)
	wm.set_shader_parameter("wind_speed", 1.85)
	wm.set_shader_parameter("height_scale", 1.75)
	wm.set_shader_parameter("bend_strength", 0.70)
	wm.set_shader_parameter("alpha_cutoff", 0.05)
	AssetLoader.register_wind_material(wm, 0.22, 1.85, 0.0, true)
	mesh.surface_set_material(0, wm)
	return mesh

func _build_lilypad_mesh() -> ArrayMesh:
	# Disco verde-esmeralda com entalhe característico de vitória-régia.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3.ZERO
	var rad := 0.82
	var segs := 9
	var c_in := Color("#2e7d38")
	var c_out := Color("#54a846")
	for i in segs:
		var a0 := 0.24 + float(i) * ((TAU - 0.48) / float(segs))
		var a1 := 0.24 + float(i + 1) * ((TAU - 0.48) / float(segs))
		var p0 := Vector3(cos(a0) * rad, 0.0, sin(a0) * rad)
		var p1 := Vector3(cos(a1) * rad, 0.0, sin(a1) * rad)
		st.set_normal(Vector3.UP); st.set_color(c_in);  st.add_vertex(center)
		st.set_normal(Vector3.UP); st.set_color(c_out); st.add_vertex(p0)
		st.set_normal(Vector3.UP); st.set_color(c_out); st.add_vertex(p1)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.62
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	return mesh

func _build_lotus_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var petal_c := Color("#ffbfd4")
	var core_c := Color("#ffe062")
	for i in 6:
		var a := float(i) * (TAU / 6.0)
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := Vector3(-d.z, 0.0, d.x)
		st.set_normal(Vector3.UP); st.set_color(core_c);  st.add_vertex(Vector3(0.0, 0.03, 0.0))
		st.set_normal(Vector3.UP); st.set_color(petal_c); st.add_vertex(d * 0.22 + p * 0.11 + Vector3(0.0, 0.14, 0.0))
		st.set_normal(Vector3.UP); st.set_color(petal_c); st.add_vertex(d * 0.22 - p * 0.11 + Vector3(0.0, 0.14, 0.0))
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	return mesh

func _build_river_rock_mesh() -> Mesh:
	var sp := SphereMesh.new()
	sp.radius = 0.85
	sp.height = 1.25
	sp.radial_segments = 7
	sp.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#7a7d76")
	m.roughness = 0.78
	if ResourceLoader.exists(ROCK_ALBEDO):
		m.albedo_texture = load(ROCK_ALBEDO) as Texture2D
	sp.material = m
	return sp

# --- Pontilhões / Píeres de Pesca nas Margens --------------------------------

func _build_shore_piers() -> void:
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var lake_lvl: float = float(world_map.lake.get("nivel", 2.0))
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#b8946a")
	wmat.roughness = 0.86
	wmat.uv1_triplanar = true
	if ResourceLoader.exists(WOOD_ALBEDO):
		wmat.albedo_texture = load(WOOD_ALBEDO) as Texture2D
	var dark_w := StandardMaterial3D.new()
	dark_w.albedo_color = Color("#5e4328")
	dark_w.roughness = 0.90
	var glow_m := StandardMaterial3D.new()
	glow_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_m.albedo_color = Color(1.0, 0.90, 0.54)
	glow_m.emission_enabled = true
	glow_m.emission = Color(1.0, 0.82, 0.38)
	glow_m.emission_energy_multiplier = 2.6

	# 4 pontilhões ao redor do Lago Aethra (Norte, Leste, Sudeste e Sudoeste — Oeste já tem o Cais!).
	for ang_deg in [-90.0, 0.0, 52.0, 128.0]:
		var ang := deg_to_rad(ang_deg)
		var out_dir := Vector2(cos(ang), sin(ang))
		var lr := world_map.lake_radius_at(lake_c.x + out_dir.x * 400.0, lake_c.y + out_dir.y * 400.0)
		var p2 := lake_c + out_dir * (lr - 2.0)
		var in_dir := -out_dir
		var pier := Node3D.new()
		pier.name = "Pontilhao_Lago_%d" % int(ang_deg)
		pier.position = Vector3(p2.x, lake_lvl + 0.72, p2.y)
		pier.rotation.y = atan2(in_dir.x, in_dir.y)
		add_child(pier)
		_add_pier_box(pier, Vector3(0.0, 0.0, 4.0), Vector3(2.6, 0.24, 11.0), wmat, true)
		for pz in [0.0, 4.0, 8.5]:
			for px in [-1.1, 1.1]:
				_add_pier_box(pier, Vector3(px, -1.4, pz), Vector3(0.26, 3.2, 0.26), dark_w, false)
		# Poste de lanterna acolhedora para pescadores.
		_add_pier_box(pier, Vector3(1.1, 1.6, 8.5), Vector3(0.18, 3.2, 0.18), dark_w, false)
		_add_pier_box(pier, Vector3(0.85, 2.9, 8.5), Vector3(0.32, 0.38, 0.32), glow_m, false)

static func _add_pier_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new(); bs.size = sz
		cs.shape = bs; sb.add_child(cs); parent.add_child(sb)
