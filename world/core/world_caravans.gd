class_name WorldCaravans
extends Node3D
## Caravanas mercantes e patrulhas que percorrem continuamente as 8 estradas
## continentais de Aethra com streaming leve por distância:
## - Fora de 310 m: avança apenas posição 2D em custo O(1)
## - Dentro de 290 m: instancia carroça com toldo, cavalo troteando, cocheiro,
##   lanterna frontal reativa à noite ("night_light") e rótulo discreto.
## - Respeita pontes desabadas (para antes do cânion até a reconstrução).

const LOAD_RADIUS := 290.0
const UNLOAD_RADIUS := 370.0
const WOOD_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const WOOD_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Normal.png"

const ROAD_THEMES := {
	"Estrada Real":        {"nome": "Caravana Real · Asmeridios", "tarp": Color("#2a5496"), "speed": 5.6, "count": 2},
	"Estrada do Sul":      {"nome": "Comboio da Fronteira Sul",   "tarp": Color("#9c6e32"), "speed": 5.4, "count": 2},
	"Trilha do Pântano":   {"nome": "Caravana do Pântano",        "tarp": Color("#4b6130"), "speed": 4.8, "count": 1},
	"Via Élfica":          {"nome": "Escoltas de Elysiania",      "tarp": Color("#2c8c68"), "speed": 5.8, "count": 1},
	"Rota da Cordilheira": {"nome": "Comboio de Ferro · Eldros",  "tarp": Color("#5c6675"), "speed": 5.0, "count": 2},
	"Estrada das Cinzas":  {"nome": "Caravana das Cinzas",        "tarp": Color("#8c3220"), "speed": 5.2, "count": 1},
	"Estrada do Vale":     {"nome": "Mercadores do Vale",         "tarp": Color("#8a6840"), "speed": 5.3, "count": 1},
	"Passagem do Norte":   {"nome": "Patrulha do Norte",          "tarp": Color("#46756b"), "speed": 5.4, "count": 1},
}

var world_map: WorldMap
var target: Node3D
var _caravans: Array[Dictionary] = []
var _broken_bridges: Dictionary = {}   # bridge_id -> Vector2 pos
var _bridge_positions: Dictionary = {} # bridge_id -> Vector2 pos
var _time: float = 0.0

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	if world_map != null and world_map.has_method("continental_bridges"):
		for br in world_map.continental_bridges():
			_bridge_positions[String(br.get("id", ""))] = br["pos"]
	_build_routes()

func set_bridge_broken(bridge_id: String, broken: bool) -> void:
	if broken:
		if _bridge_positions.has(bridge_id):
			_broken_bridges[bridge_id] = _bridge_positions[bridge_id]
	else:
		_broken_bridges.erase(bridge_id)

func _build_routes() -> void:
	_caravans.clear()
	if world_map == null:
		return
	var cid := 0
	for road in world_map.roads:
		var rname: String = String(road.get("nome", "Estrada"))
		var pts: PackedVector2Array = road["pontos"]
		if pts.size() < 2:
			continue
		var cum := PackedFloat32Array([0.0])
		var total_len := 0.0
		for i in range(pts.size() - 1):
			total_len += pts[i].distance_to(pts[i + 1])
			cum.append(total_len)
		if total_len < 120.0:
			continue
		var theme: Dictionary = ROAD_THEMES.get(rname, {"nome": "Caravana Mercante", "tarp": Color("#7c6244"), "speed": 5.2, "count": 1})
		var n_units: int = int(theme["count"])
		for k in n_units:
			var frac := (float(k) + 0.35) / float(n_units)
			_caravans.append({
				"id": cid,
				"nome": String(theme["nome"]),
				"tarp": theme["tarp"] as Color,
				"pts": pts,
				"cum": cum,
				"total_len": total_len,
				"dist": total_len * frac,
				"dir": 1.0 if k % 2 == 0 else -1.0,
				"speed": float(theme["speed"]),
				"phase": float(cid) * 1.7,
				"node": null,
				"legs": [],
				"wheels": [],
				"wheel_ang": 0.0,
				"last_y": -INF,
			})
			cid += 1

func _process(delta: float) -> void:
	if world_map == null or target == null:
		return
	_time += delta
	var tp := Vector2(target.global_position.x, target.global_position.z)

	for c in _caravans:
		var sample := _sample_route(c["pts"], c["cum"], float(c["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tang: Vector2 = sample["dir"] * float(c["dir"])

		# Para educadamente antes de uma ponte desabada até ser reconstruída.
		var blocked := false
		if not _broken_bridges.is_empty():
			var ahead := pos2 + tang * 22.0
			for bid in _broken_bridges:
				var bpos: Vector2 = _broken_bridges[bid]
				if ahead.distance_to(bpos) < 34.0 and pos2.distance_to(bpos) > 10.0:
					blocked = true
					break

		if not blocked:
			var next_d := float(c["dist"]) + float(c["speed"]) * float(c["dir"]) * delta
			var tlen: float = float(c["total_len"])
			if next_d >= tlen - 45.0:
				next_d = tlen - 45.0
				c["dir"] = -1.0
			elif next_d <= 45.0:
				next_d = 45.0
				c["dir"] = 1.0
			c["dist"] = next_d

		var d_player := pos2.distance_to(tp)
		var node: Node3D = c["node"]
		if d_player < LOAD_RADIUS and node == null:
			_spawn_visual(c)
			node = c["node"]
		elif d_player > UNLOAD_RADIUS and node != null:
			node.queue_free()
			c["node"] = null
			c["legs"] = []
			c["wheels"] = []
			c["last_y"] = -INF
			node = null

		if node != null:
			var cur := _sample_route(c["pts"], c["cum"], float(c["dist"]))
			var p2: Vector2 = cur["pos"]
			var fwd2: Vector2 = (cur["dir"] as Vector2) * float(c["dir"])
			var near_bridge := _is_near_any_bridge(p2)
			var prev_y: float = float(c.get("last_y", -INF))
			var gh := _sample_caravan_ground(p2.x, p2.y, near_bridge, prev_y)
			c["last_y"] = gh
			var p_front := p2 + fwd2 * 2.4
			var p_back := p2 - fwd2 * 2.4
			var hf := _sample_caravan_ground(p_front.x, p_front.y, near_bridge, gh)
			var hb := _sample_caravan_ground(p_back.x, p_back.y, near_bridge, gh)
			var pitch := clampf(atan2(hb - hf, 4.8), -0.32, 0.32)
			var yaw := atan2(fwd2.x, fwd2.y)
			node.position = Vector3(p2.x, gh + 0.04, p2.y)
			node.rotation = Vector3(pitch, yaw, 0.0)

			# Animação leve do trote das 4 patas do cavalo e giro das 4 rodas da carroça.
			var legs: Array = c["legs"]
			if legs.size() == 4:
				var amp := 0.0 if blocked else 0.42
				var ph := _time * 6.8 + float(c["phase"])
				(legs[0] as Node3D).rotation.x = sin(ph) * amp
				(legs[1] as Node3D).rotation.x = sin(ph + PI) * amp
				(legs[2] as Node3D).rotation.x = sin(ph + PI) * amp
				(legs[3] as Node3D).rotation.x = sin(ph) * amp
			var wheels: Array = c.get("wheels", [])
			if not blocked and not wheels.is_empty():
				var wang := wrapf(float(c.get("wheel_ang", 0.0)) + float(c["speed"]) * delta / 0.50, 0.0, TAU)
				c["wheel_ang"] = wang
				for w in wheels:
					(w as Node3D).rotation.x = wang

func _is_near_any_bridge(p2: Vector2) -> bool:
	for bid in _bridge_positions:
		var bpos: Vector2 = _bridge_positions[bid]
		if p2.distance_squared_to(bpos) <= 90.0 * 90.0:
			return true
	return false

func _sample_caravan_ground(wx: float, wz: float, near_bridge: bool, ref_y: float) -> float:
	var terrain_h := world_map.get_height(wx, wz)
	if near_bridge and is_inside_tree():
		var w3 := get_world_3d()
		if w3 != null and w3.direct_space_state != null:
			var y_from := (ref_y + 4.5) if ref_y != -INF else (terrain_h + 36.0)
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(wx, y_from, wz),
				Vector3(wx, terrain_h - 1.0, wz),
				CombatLayers.WORLD
			)
			q.hit_from_inside = false
			var hit := w3.direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var hit_n: Vector3 = hit.get("normal", Vector3.UP)
				var hit_p: Vector3 = hit.get("position", Vector3.ZERO)
				if hit_n.y >= 0.60 and hit_p.y <= y_from - 0.05:
					return maxf(terrain_h, hit_p.y)
	var wl := world_map.get_water_level(wx, wz)
	if wl != -INF:
		return maxf(terrain_h, wl + 3.0)
	return terrain_h

static func _sample_route(pts: PackedVector2Array, cum: PackedFloat32Array, dist: float) -> Dictionary:
	var n := pts.size()
	if n < 2:
		return {"pos": Vector2.ZERO, "dir": Vector2(1.0, 0.0)}
	var clamped := clampf(dist, 0.0, cum[n - 1])
	for i in range(n - 1):
		if clamped <= cum[i + 1] or i == n - 2:
			var seg_len := maxf(cum[i + 1] - cum[i], 0.001)
			var t := clampf((clamped - cum[i]) / seg_len, 0.0, 1.0)
			var a := pts[i]
			var b := pts[i + 1]
			return {"pos": a.lerp(b, t), "dir": (b - a).normalized()}
	return {"pos": pts[0], "dir": (pts[1] - pts[0]).normalized()}

func _spawn_visual(c: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Caravana_%d" % int(c["id"])

	var has_wood_tex := ResourceLoader.exists(WOOD_TEX_ALBEDO)
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#e8d4b8") if has_wood_tex else Color("#8a613b")
	wood_mat.roughness = 0.84
	if has_wood_tex:
		wood_mat.albedo_texture = load(WOOD_TEX_ALBEDO) as Texture2D
		wood_mat.uv1_triplanar = true
		wood_mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
	if ResourceLoader.exists(WOOD_TEX_NORMAL):
		wood_mat.normal_enabled = true
		wood_mat.normal_texture = load(WOOD_TEX_NORMAL) as Texture2D
		wood_mat.normal_scale = 0.65

	var dark_wood_mat := StandardMaterial3D.new()
	dark_wood_mat.albedo_color = Color("#9c8068") if has_wood_tex else Color("#57381f")
	dark_wood_mat.roughness = 0.88
	if has_wood_tex:
		dark_wood_mat.albedo_texture = wood_mat.albedo_texture
		dark_wood_mat.uv1_triplanar = true
		dark_wood_mat.uv1_scale = Vector3(0.55, 0.55, 0.55)

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#3d424b")
	iron_mat.roughness = 0.44
	iron_mat.metallic = 0.68

	var tarp_mat := StandardMaterial3D.new()
	tarp_mat.albedo_color = c["tarp"] as Color
	tarp_mat.roughness = 0.88
	tarp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var horse_mat := StandardMaterial3D.new()
	horse_mat.albedo_color = Color("#7a5030")
	horse_mat.roughness = 0.84

	# --- Carroça elevada de 4 rodas raiadas giratórias com vão livre real ---
	var wheels: Array = []
	for spec in [
		{"z": -2.05, "r": 0.54},
		{"z": -0.25, "r": 0.44},
	]:
		var wz: float = float(spec["z"])
		var wr: float = float(spec["r"])
		var axle := _make_box_mi(Vector3(1.90, 0.10, 0.10), dark_wood_mat)
		axle.position = Vector3(0.0, wr, wz)
		root.add_child(axle)
		for sx in [-0.92, 0.92]:
			var wnode := _build_caravan_wheel(wr, 0.10, wood_mat, dark_wood_mat, iron_mat)
			wnode.position = Vector3(sx, wr, wz)
			root.add_child(wnode)
			wheels.append(wnode)

	# Chassi elevado (topo do assoalho em y = 0,88 m) + paredes laterais e boleia.
	for sx in [-0.56, 0.56]:
		var rail := _make_box_mi(Vector3(0.10, 0.10, 2.75), dark_wood_mat)
		rail.position = Vector3(sx, 0.76, -1.15)
		root.add_child(rail)
	var floor_mi := _make_box_mi(Vector3(1.56, 0.08, 2.75), wood_mat)
	floor_mi.position = Vector3(0.0, 0.84, -1.15)
	root.add_child(floor_mi)
	for sx in [-0.75, 0.75]:
		var wall := _make_box_mi(Vector3(0.07, 0.52, 2.35), wood_mat)
		wall.position = Vector3(sx, 1.14, -1.35)
		root.add_child(wall)
		var top_rail := _make_box_mi(Vector3(0.09, 0.07, 2.40), dark_wood_mat)
		top_rail.position = Vector3(sx, 1.42, -1.35)
		root.add_child(top_rail)
	var tail := _make_box_mi(Vector3(1.50, 0.46, 0.07), wood_mat)
	tail.position = Vector3(0.0, 1.11, -2.52)
	root.add_child(tail)
	var bench := _make_box_mi(Vector3(1.46, 0.36, 0.48), dark_wood_mat)
	bench.position = Vector3(0.0, 1.06, 0.02)
	root.add_child(bench)
	# Varais elevados ligando a carruagem aos flancos do cavalo.
	for sx in [-0.46, 0.46]:
		var shaft := _make_box_mi(Vector3(0.065, 0.065, 2.05), dark_wood_mat)
		shaft.position = Vector3(sx, 0.98, 1.18)
		shaft.rotation.x = -0.18
		root.add_child(shaft)

	# Toldo arqueado oco na cor heráldica do reino.
	var tarp := MeshInstance3D.new()
	tarp.mesh = _build_caravan_canopy(-2.55, -0.18, 0.80, 1.42, 0.96, 12, 8)
	tarp.material_override = tarp_mat
	tarp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tarp.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(tarp)

	# Cocheiro sentado à frente na boleia elevada.
	var cloak_mat := StandardMaterial3D.new()
	cloak_mat.albedo_color = (c["tarp"] as Color).darkened(0.28)
	cloak_mat.roughness = 0.90
	var driver_body := _make_box_mi(Vector3(0.48, 0.72, 0.36), cloak_mat)
	driver_body.position = Vector3(0.0, 1.60, 0.04)
	root.add_child(driver_body)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color("#e3be9a")
	head_mat.roughness = 0.80
	var driver_head := MeshInstance3D.new()
	var hs := SphereMesh.new(); hs.radius = 0.19; hs.height = 0.38; hs.radial_segments = 8; hs.rings = 4
	driver_head.mesh = hs
	driver_head.material_override = head_mat
	driver_head.position = Vector3(0.0, 2.15, 0.07)
	driver_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(driver_head)

	# Cavalo estilizado puxando a caravana à frente (+Z = frente).
	var horse_body := _make_box_mi(Vector3(0.68, 0.66, 1.55), horse_mat)
	horse_body.position = Vector3(0.0, 1.18, 2.35)
	root.add_child(horse_body)
	var horse_neck := _make_box_mi(Vector3(0.32, 0.72, 0.42), horse_mat)
	horse_neck.position = Vector3(0.0, 1.66, 3.05)
	horse_neck.rotation.x = 0.42
	root.add_child(horse_neck)
	var horse_head := _make_box_mi(Vector3(0.28, 0.32, 0.56), horse_mat)
	horse_head.position = Vector3(0.0, 1.98, 3.36)
	horse_head.rotation.x = 0.18
	root.add_child(horse_head)

	var legs: Array = []
	var leg_offsets := [
		Vector3(-0.24, 0.92, 2.92), Vector3(0.24, 0.92, 2.92),
		Vector3(-0.24, 0.92, 1.78), Vector3(0.24, 0.92, 1.78),
	]
	for lo in leg_offsets:
		var pivot := Node3D.new()
		pivot.position = lo
		var leg_mi := _make_box_mi(Vector3(0.16, 0.92, 0.16), horse_mat)
		leg_mi.position = Vector3(0.0, -0.46, 0.0)
		pivot.add_child(leg_mi)
		root.add_child(pivot)
		legs.append(pivot)

	# Lanterna frontal quente de ferro forjado (acende à noite e em tempestades).
	var post_mi := _make_box_mi(Vector3(0.04, 0.34, 0.04), iron_mat)
	post_mi.position = Vector3(0.76, 1.62, 0.24)
	root.add_child(post_mi)
	var lamp_orb := MeshInstance3D.new()
	var lsp := SphereMesh.new(); lsp.radius = 0.11; lsp.height = 0.22
	lamp_orb.mesh = lsp
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(1.0, 0.88, 0.52)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.82, 0.42)
	lmat.emission_energy_multiplier = 2.6
	lamp_orb.material_override = lmat
	lamp_orb.position = Vector3(0.84, 1.74, 0.28)
	root.add_child(lamp_orb)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.82, 0.46)
	lt.light_energy = 1.6
	lt.omni_range = 16.0
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 75.0
	lt.distance_fade_length = 25.0
	lt.position = Vector3(0.84, 1.82, 0.35)
	lt.set_meta("base_energy", 1.7)
	lt.set_meta("day_ratio", 0.0)
	lt.set_meta("flicker", 0.08)
	lt.add_to_group("night_light")
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = String(c["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 22
	lbl.pixel_size = 0.008
	lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.94, 0.78)
	lbl.position = Vector3(0.0, 3.15, -0.5)
	lbl.visibility_range_end = 48.0
	root.add_child(lbl)

	add_child(root)
	c["node"] = root
	c["legs"] = legs
	c["wheels"] = wheels

static func _build_caravan_wheel(radius: float, width: float, wood_mat: Material,
		dark_wood_mat: Material, iron_mat: Material) -> Node3D:
	var wheel := Node3D.new()
	var rim := MeshInstance3D.new()
	rim.mesh = _build_ring_mesh(radius - 0.08, radius, width, 14)
	rim.material_override = iron_mat
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rim.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(rim)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.08; hm.bottom_radius = 0.08; hm.height = width * 1.4; hm.radial_segments = 8
	hub.mesh = hm
	hub.material_override = dark_wood_mat
	hub.rotation.z = PI * 0.5
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hub.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(hub)
	for i in 4:
		var sp := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.022; sm.bottom_radius = 0.022; sm.height = (radius - 0.06) * 2.0; sm.radial_segments = 6
		sp.mesh = sm
		sp.material_override = wood_mat
		sp.rotation.x = float(i) * (PI * 0.25)
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		wheel.add_child(sp)
	return wheel

static func _build_ring_mesh(r_in: float, r_out: float, width: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var cm := cos((a0 + a1) * 0.5); var sm := sin((a0 + a1) * 0.5)
		var o0l := Vector3(-hw, c0 * r_out, s0 * r_out)
		var o1l := Vector3(-hw, c1 * r_out, s1 * r_out)
		var o0r := Vector3(hw, c0 * r_out, s0 * r_out)
		var o1r := Vector3(hw, c1 * r_out, s1 * r_out)
		var i0l := Vector3(-hw, c0 * r_in, s0 * r_in)
		var i1l := Vector3(-hw, c1 * r_in, s1 * r_in)
		var i0r := Vector3(hw, c0 * r_in, s0 * r_in)
		var i1r := Vector3(hw, c1 * r_in, s1 * r_in)
		var n_out := Vector3(0.0, cm, sm)
		_emit_quad_cw(st, o0l, o1l, o1r, o0r, n_out)
		_emit_quad_cw(st, i0r, i1r, i1l, i0l, -n_out)
		_emit_quad_cw(st, i0l, o0l, o1l, i1l, Vector3.LEFT)
		_emit_quad_cw(st, o0r, i0r, i1r, o1r, Vector3.RIGHT)
	return st.commit()

static func _build_caravan_canopy(z_back: float, z_front: float, half_w: float,
		base_y: float, arch_h: float, rad_segs: int, len_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in len_segs:
		var v0 := float(iz) / float(len_segs)
		var v1 := float(iz + 1) / float(len_segs)
		var z0 := lerpf(z_back, z_front, v0)
		var z1 := lerpf(z_back, z_front, v1)
		var sag0 := -0.025 * absf(sin(v0 * PI * 3.0))
		var sag1 := -0.025 * absf(sin(v1 * PI * 3.0))
		for ir in rad_segs:
			var u0 := float(ir) / float(rad_segs)
			var u1 := float(ir + 1) / float(rad_segs)
			var a0 := lerpf(PI, 0.0, u0)
			var a1 := lerpf(PI, 0.0, u1)
			var n0 := Vector3(cos(a0), sin(a0), 0.0).normalized()
			var n1 := Vector3(cos(a1), sin(a1), 0.0).normalized()
			var p00 := Vector3(cos(a0) * half_w, base_y + sin(a0) * (arch_h + sag0), z0)
			var p10 := Vector3(cos(a1) * half_w, base_y + sin(a1) * (arch_h + sag0), z0)
			var p11 := Vector3(cos(a1) * half_w, base_y + sin(a1) * (arch_h + sag1), z1)
			var p01 := Vector3(cos(a0) * half_w, base_y + sin(a0) * (arch_h + sag1), z1)
			_emit_quad_cw(st, p00, p10, p11, p01, (n0 + n1).normalized())
	return st.commit()

static func _emit_quad_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	if (c - a).cross(b - a).dot(n) >= 0.0:
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(d)
	else:
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(d)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(b)

static func _make_box_mi(sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi
