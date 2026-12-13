class_name WorldFauna
extends Node3D
## Fauna viva otimizada ao redor do jogador (apenas 4 draw calls no total):
## 1. Borboletas / Vagalumes (36 instâncias voando entre flores e gramas)
## 2. Coelhos / Sapos saltitantes (16 instâncias que fogem quando o jogador chega perto)
## 3. Cervos / Cabras selvagens (10 instâncias pastando em colinas e bosques)
## 4. Peixes saltando em rios, lago central e costa (12 instâncias)
##
## Tudo reciclado continuamente ao redor do jogador em MultiMeshInstance3D:
## custo constante de memória e CPU em qualquer ponto dos 70 km².

var world_map: WorldMap
var target: Node3D

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _cur_biome: StringName = &"humano"

var _butterflies_mmi: MultiMeshInstance3D
var _butterflies_mat: StandardMaterial3D
var _butterflies: Array[Dictionary] = []

var _critters_mmi: MultiMeshInstance3D
var _critters_mat: StandardMaterial3D
var _critters: Array[Dictionary] = []

var _deer_mmi: MultiMeshInstance3D
var _deer_mat: StandardMaterial3D
var _deer: Array[Dictionary] = []

var _fish_mmi: MultiMeshInstance3D
var _fish: Array[Dictionary] = []

const BUTTERFLY_COUNT := 36
const CRITTER_COUNT := 16
const DEER_COUNT := 10
const FISH_COUNT := 12

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_rng.seed = p_map.config.world_seed + 5511
	_build_butterflies()
	_build_critters()
	_build_deer()
	_build_fish()
	if target != null:
		_scatter_initial(target.global_position)

func _scatter_initial(origin: Vector3) -> void:
	for i in _butterflies.size():
		_respawn_butterfly(_butterflies[i], origin, true)
	for i in _critters.size():
		_respawn_ground_agent(_critters[i], origin, 10.0, 52.0)
	for i in _deer.size():
		_respawn_ground_agent(_deer[i], origin, 18.0, 72.0)
	for i in _fish.size():
		_respawn_fish(_fish[i], origin)

# --- Construtores de malhas estilizadas (baixo polígono, 1 draw call cada) ---

func _build_butterflies() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Duas asas estilizadas em losango.
	var verts := [
		Vector3(0.0, 0.0, 0.08), Vector3(-0.22, 0.08, 0.04), Vector3(-0.16, 0.05, -0.10),
		Vector3(0.0, 0.0, 0.08), Vector3(-0.16, 0.05, -0.10), Vector3(0.0, 0.0, -0.08),
		Vector3(0.0, 0.0, 0.08), Vector3(0.16, 0.05, -0.10), Vector3(0.22, 0.08, 0.04),
		Vector3(0.0, 0.0, 0.08), Vector3(0.0, 0.0, -0.08), Vector3(0.16, 0.05, -0.10),
	]
	for v in verts:
		st.add_vertex(v)
	st.generate_normals()
	_butterflies_mat = StandardMaterial3D.new()
	_butterflies_mat.albedo_color = Color(1.0, 0.88, 0.38)
	_butterflies_mat.roughness = 0.82
	_butterflies_mat.emission_enabled = false
	_butterflies_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, _butterflies_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = BUTTERFLY_COUNT
	_butterflies_mmi = MultiMeshInstance3D.new()
	_butterflies_mmi.name = "Borboletas"
	_butterflies_mmi.multimesh = mm
	_butterflies_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_butterflies_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_butterflies_mmi.visibility_range_end = 55.0
	add_child(_butterflies_mmi)

	for i in BUTTERFLY_COUNT:
		_butterflies.append({
			"anchor": Vector2.ZERO, "radius": _rng.randf_range(1.5, 4.5),
			"height": _rng.randf_range(0.55, 2.2), "speed": _rng.randf_range(0.8, 1.8),
			"phase": _rng.randf() * TAU, "scale": _rng.randf_range(0.75, 1.35),
		})

func _build_critters() -> void:
	# Coelho/criatura terrestre estilizada (~0,36 m de altura): corpo + cabeça + orelhas + cauda.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.24, 0.22, 0.38))
	_add_box(st, Vector3(0.0, 0.28, 0.20), Vector3(0.18, 0.17, 0.18))
	_add_box(st, Vector3(-0.05, 0.43, 0.19), Vector3(0.04, 0.16, 0.05))
	_add_box(st, Vector3(0.05, 0.43, 0.19), Vector3(0.04, 0.16, 0.05))
	_add_box(st, Vector3(0.0, 0.19, -0.22), Vector3(0.09, 0.09, 0.09))
	st.generate_normals()
	_critters_mat = StandardMaterial3D.new()
	_critters_mat.albedo_color = Color("#b89a78")
	_critters_mat.roughness = 0.85
	var mesh := st.commit()
	mesh.surface_set_material(0, _critters_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = CRITTER_COUNT
	_critters_mmi = MultiMeshInstance3D.new()
	_critters_mmi.name = "FaunaPequena"
	_critters_mmi.multimesh = mm
	_critters_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_critters_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_critters_mmi.visibility_range_end = 85.0
	add_child(_critters_mmi)

	for i in CRITTER_COUNT:
		_critters.append({
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": 0.0,
			"wait": _rng.randf_range(0.5, 3.0), "phase": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.85, 1.2), "fleeing": false,
		})

func _build_deer() -> void:
	# Cervo estilizado (~1,25 m no dorso + pescoço/cabeça/galhada).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tronco
	_add_box(st, Vector3(0.0, 0.92, 0.0), Vector3(0.46, 0.48, 1.25))
	# 4 pernas
	for sx in [-0.15, 0.15]:
		for sz in [-0.45, 0.45]:
			_add_box(st, Vector3(sx, 0.38, sz), Vector3(0.11, 0.76, 0.11))
	# Pescoço e cabeça
	_add_box(st, Vector3(0.0, 1.32, 0.56), Vector3(0.22, 0.52, 0.24))
	_add_box(st, Vector3(0.0, 1.56, 0.72), Vector3(0.24, 0.22, 0.38))
	# Galhada estilizada
	_add_box(st, Vector3(-0.14, 1.84, 0.64), Vector3(0.05, 0.42, 0.06))
	_add_box(st, Vector3(0.14, 1.84, 0.64), Vector3(0.05, 0.42, 0.06))
	_add_box(st, Vector3(-0.24, 1.94, 0.68), Vector3(0.20, 0.05, 0.05))
	_add_box(st, Vector3(0.24, 1.94, 0.68), Vector3(0.20, 0.05, 0.05))
	st.generate_normals()
	_deer_mat = StandardMaterial3D.new()
	_deer_mat.albedo_color = Color("#8f5e3b")
	_deer_mat.roughness = 0.82
	var mesh := st.commit()
	mesh.surface_set_material(0, _deer_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = DEER_COUNT
	_deer_mmi = MultiMeshInstance3D.new()
	_deer_mmi.name = "Cervos"
	_deer_mmi.multimesh = mm
	_deer_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_deer_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_deer_mmi.visibility_range_end = 140.0
	add_child(_deer_mmi)

	for i in DEER_COUNT:
		_deer.append({
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": 0.0,
			"wait": _rng.randf_range(1.0, 5.0), "phase": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.90, 1.18), "fleeing": false,
		})

func _build_fish() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.12, 0.18, 0.48))
	_add_box(st, Vector3(0.0, 0.0, -0.32), Vector3(0.05, 0.24, 0.18))
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#5fd0d6")
	mat.metallic = 0.25
	mat.roughness = 0.25
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = FISH_COUNT
	_fish_mmi = MultiMeshInstance3D.new()
	_fish_mmi.name = "Peixes"
	_fish_mmi.multimesh = mm
	_fish_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fish_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_fish_mmi.visibility_range_end = 90.0
	add_child(_fish_mmi)

	for i in FISH_COUNT:
		_fish.append({
			"anchor": Vector2.ZERO, "water_y": -999.0, "radius": _rng.randf_range(3.0, 9.0),
			"speed": _rng.randf_range(0.5, 1.1), "phase": _rng.randf() * TAU, "valid": false,
		})

static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := center
	var v000 := c + Vector3(-hx, -hy, -hz)
	var v100 := c + Vector3(hx, -hy, -hz)
	var v110 := c + Vector3(hx, hy, -hz)
	var v010 := c + Vector3(-hx, hy, -hz)
	var v001 := c + Vector3(-hx, -hy, hz)
	var v101 := c + Vector3(hx, -hy, hz)
	var v111 := c + Vector3(hx, hy, hz)
	var v011 := c + Vector3(-hx, hy, hz)
	var quads := [
		[v001, v101, v111, v011], [v100, v000, v010, v110],
		[v010, v011, v111, v110], [v001, v000, v100, v101],
		[v101, v100, v110, v111], [v000, v001, v011, v010],
	]
	for q in quads:
		st.add_vertex(q[0]); st.add_vertex(q[1]); st.add_vertex(q[2])
		st.add_vertex(q[0]); st.add_vertex(q[2]); st.add_vertex(q[3])

# --- Atualização por frame ----------------------------------------------------

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_time += delta
	var tp := target.global_position
	var bid := world_map.get_biome_id(tp.x, tp.z)
	if bid != _cur_biome:
		_cur_biome = bid
		_apply_biome_palette(bid)
	_update_butterflies(tp)
	_update_ground_fauna(_critters, _critters_mmi, tp, delta, 5.8, 6.5, 62.0, 0.28)
	_update_ground_fauna(_deer, _deer_mmi, tp, delta, 2.6, 12.0, 88.0, 0.08)
	_update_fish(tp)

func _apply_biome_palette(bid: StringName) -> void:
	match bid:
		&"elfo":
			_butterflies_mat.albedo_color = Color(0.45, 1.0, 0.85)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.35, 1.0, 0.82)
			_butterflies_mat.emission_energy_multiplier = 0.75
			_critters_mat.albedo_color = Color("#d8d2c5")
			_deer_mat.albedo_color = Color("#c8b698")
		&"orc":
			_butterflies_mat.albedo_color = Color(0.68, 0.95, 0.35)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.55, 0.90, 0.25)
			_butterflies_mat.emission_energy_multiplier = 0.50
			_critters_mat.albedo_color = Color("#4d6e35")
			_deer_mat.albedo_color = Color("#5d4f3d")
		&"sombrio":
			_butterflies_mat.albedo_color = Color(0.78, 0.45, 1.0)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.72, 0.35, 1.0)
			_butterflies_mat.emission_energy_multiplier = 0.80
			_critters_mat.albedo_color = Color("#453854")
			_deer_mat.albedo_color = Color("#3a3247")
		&"draconiano":
			_butterflies_mat.albedo_color = Color(1.0, 0.48, 0.14)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(1.0, 0.42, 0.08)
			_butterflies_mat.emission_energy_multiplier = 0.90
			_critters_mat.albedo_color = Color("#5c443c")
			_deer_mat.albedo_color = Color("#4d3a35")
		&"anao":
			_butterflies_mat.albedo_color = Color(0.85, 0.92, 1.0)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#d4d9e0")
			_deer_mat.albedo_color = Color("#b8bcc4")
		_:
			_butterflies_mat.albedo_color = Color(1.0, 0.88, 0.38)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#b89a78")
			_deer_mat.albedo_color = Color("#8f5e3b")

func _respawn_butterfly(b: Dictionary, origin: Vector3, initial: bool) -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(3.0 if initial else 20.0, 34.0)
	b["anchor"] = Vector2(origin.x + cos(a) * r, origin.z + sin(a) * r)

func _update_butterflies(tp: Vector3) -> void:
	var mm := _butterflies_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _butterflies.size():
		var b: Dictionary = _butterflies[i]
		var anc: Vector2 = b["anchor"]
		if anc.distance_to(tp2) > 40.0:
			_respawn_butterfly(b, tp, false)
			anc = b["anchor"]
		var spd: float = float(b["speed"])
		var ph: float = float(b["phase"])
		var r: float = float(b["radius"])
		var ang := _time * spd + ph
		var bx := anc.x + cos(ang) * r
		var bz := anc.y + sin(ang * 1.3) * r
		var gh := world_map.get_height_fast(bx, bz)
		if gh < 1.5:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(bx, -50.0, bz)))
			continue
		var by := gh + float(b["height"]) + sin(_time * 3.5 + ph) * 0.35
		var yaw := atan2(-sin(ang), cos(ang * 1.3))
		var flap := 0.35 + 0.85 * absf(sin(_time * 14.0 + ph))
		var s: float = float(b["scale"])
		var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s * flap, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(bx, by, bz)))

func _respawn_ground_agent(ag: Dictionary, origin: Vector3, r_min: float, r_max: float) -> void:
	for _try in 8:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(r_min, r_max)
		var px := origin.x + cos(a) * r
		var pz := origin.z + sin(a) * r
		var gh := world_map.get_height_fast(px, pz)
		if gh < 2.8 or world_map.is_in_settlement(px, pz):
			continue
		ag["pos"] = Vector2(px, pz)
		ag["target"] = Vector2(px + _rng.randf_range(-10.0, 10.0), pz + _rng.randf_range(-10.0, 10.0))
		ag["wait"] = _rng.randf_range(0.5, 3.0)
		ag["fleeing"] = false
		return
	ag["pos"] = Vector2(origin.x + r_max, origin.z)
	ag["target"] = ag["pos"]

func _update_ground_fauna(agents: Array[Dictionary], mmi: MultiMeshInstance3D, tp: Vector3,
		delta: float, walk_spd: float, flee_dist: float, max_dist: float, hop_amp: float) -> void:
	var mm := mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in agents.size():
		var ag: Dictionary = agents[i]
		var pos: Vector2 = ag["pos"]
		var d_player := pos.distance_to(tp2)
		if d_player > max_dist:
			_respawn_ground_agent(ag, tp, max_dist * 0.45, max_dist * 0.88)
			pos = ag["pos"]
			d_player = pos.distance_to(tp2)

		var moving := false
		var cur_spd := walk_spd
		if d_player < flee_dist and d_player > 0.1:
			# Foge suavemente do jogador quando ele se aproxima correndo.
			var away := (pos - tp2).normalized()
			ag["target"] = pos + away * (flee_dist * 1.6)
			ag["wait"] = 0.0
			ag["fleeing"] = true
			cur_spd = walk_spd * 1.65

		var wait_t: float = float(ag["wait"])
		if wait_t > 0.0:
			ag["wait"] = wait_t - delta
		else:
			var tgt: Vector2 = ag["target"]
			var to := tgt - pos
			if to.length() < 1.2:
				ag["wait"] = _rng.randf_range(1.5, 5.0)
				ag["fleeing"] = false
				ag["target"] = pos + Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-14.0, 14.0))
			else:
				var dir := to.normalized()
				var next_p := pos + dir * (cur_spd * delta)
				var next_h := world_map.get_height_fast(next_p.x, next_p.y)
				if next_h < 2.6 or world_map.is_in_settlement(next_p.x, next_p.y):
					ag["target"] = pos - dir * 10.0
				else:
					pos = next_p
					ag["pos"] = pos
					ag["yaw"] = lerp_angle(float(ag["yaw"]), atan2(dir.x, dir.y), clampf(delta * 7.0, 0.0, 1.0))
					moving = true

		var gh := world_map.get_height(pos.x, pos.y)
		if gh < 2.2:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(pos.x, -50.0, pos.y)))
			continue
		var ph: float = float(ag["phase"])
		var hop := absf(sin(_time * (11.0 if bool(ag["fleeing"]) else 7.5) + ph)) * hop_amp if moving else 0.0
		var s: float = float(ag["scale"])
		var basis := Basis(Vector3.UP, float(ag["yaw"])).scaled_local(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(pos.x, gh + hop, pos.y)))

func _respawn_fish(f: Dictionary, origin: Vector3) -> void:
	for _try in 10:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(6.0, 55.0)
		var px := origin.x + cos(a) * r
		var pz := origin.z + sin(a) * r
		var wl := world_map.get_water_level(px, pz)
		if wl != -INF and world_map.get_height_fast(px, pz) < wl - 1.2:
			f["anchor"] = Vector2(px, pz)
			f["water_y"] = wl
			f["valid"] = true
			return
	f["valid"] = false

func _update_fish(tp: Vector3) -> void:
	var mm := _fish_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _fish.size():
		var f: Dictionary = _fish[i]
		var anc: Vector2 = f["anchor"]
		if not bool(f["valid"]) or anc.distance_to(tp2) > 70.0:
			_respawn_fish(f, tp)
		if not bool(f["valid"]):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(tp.x, -80.0, tp.z)))
			continue
		anc = f["anchor"]
		var wy: float = float(f["water_y"])
		var r: float = float(f["radius"])
		var ph: float = float(f["phase"])
		var ang := _time * float(f["speed"]) + ph
		var fx := anc.x + cos(ang) * r
		var fz := anc.y + sin(ang) * r
		# Salto periódico gracioso acima da linha d'água.
		var leap_cycle := fmod(_time * 0.45 + ph, 3.0)
		var fy := wy - 0.35
		var pitch := 0.0
		if leap_cycle < 0.7:
			var u := leap_cycle / 0.7
			fy = wy - 0.35 + sin(u * PI) * 1.45
			pitch = -cos(u * PI) * 0.75
		var yaw := atan2(-sin(ang), cos(ang))
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(fx, fy, fz)))
