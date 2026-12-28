class_name WorldFauna
extends Node3D
## Fauna viva otimizada ao redor do jogador (quase tudo em MultiMesh = pouquíssimas draw calls):
## 1. Borboletas / Vagalumes luminescentes (84 instâncias em 1 MultiMesh)
## 2. Coelhos / Sapos / Salamandras / Lebres (36 instâncias em 1 MultiMesh)
## 3. Cervos articulados em manadas familiares (20 cervos com trote, galope, pastagem e desvio físico)
## 4. Peixes e Enguias de Lava saltando em rios, lago e costa (26 instâncias em 1 MultiMesh)
## 5. Rebanhos de Ovelhas / Cabras da Serra / Javalis do Brejo pastando em campos (28 em 1 MultiMesh)
## 6. Galinhas e Aves de Quintal ciscando automaticamente nas 54 vilas/cidades e 72 sítios (30 em 1 MultiMesh)
## 7. Bandos de Pássaros, Gaivotas, Corvos e Falcões de Fogo cruzando os céus de todos os biomas (42 em 1 MultiMesh)
## 8. Cisnes e Patos Silvestres nadando em lagos, rios e enseadas (16 em 1 MultiMesh)
## 9. Águias gigantes planando sobre o Monte Eldros e cordilheiras (12 em 1 MultiMesh)

const WildernessHomesteadsScript := preload("res://world/settlements/wilderness_homesteads.gd")

var world_map: WorldMap
var target: Node3D

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _cur_biome: StringName = &"humano"
var _habited_spots: Array[Dictionary] = [] # {"pos": Vector2, "radius": float}

var _butterflies_mmi: MultiMeshInstance3D
var _butterflies_mat: StandardMaterial3D
var _butterflies: Array[Dictionary] = []

var _critters_mmi: MultiMeshInstance3D
var _critters_mat: StandardMaterial3D
var _critters: Array[Dictionary] = []

var _deer_root: Node3D
var _deer_mat: StandardMaterial3D
var _deer_belly_mat: StandardMaterial3D
var _deer_antler_mat: StandardMaterial3D
var _deer: Array[Dictionary] = []

var _fish_mmi: MultiMeshInstance3D
var _fish_mat: StandardMaterial3D
var _fish: Array[Dictionary] = []

var _herd_mmi: MultiMeshInstance3D
var _herd_mat: StandardMaterial3D
var _herd: Array[Dictionary] = []

var _chickens_mmi: MultiMeshInstance3D
var _chickens: Array[Dictionary] = []

var _flocks_mmi: MultiMeshInstance3D
var _flocks_mat: StandardMaterial3D
var _flocks: Array[Dictionary] = []

var _waterfowl_mmi: MultiMeshInstance3D
var _waterfowl_mat: StandardMaterial3D
var _waterfowl: Array[Dictionary] = []

var _eagles_mmi: MultiMeshInstance3D
var _eagles: Array[Dictionary] = []
var _firefly_mode: bool = false
var _aabb_sync_cd: float = 0.0

const BUTTERFLY_COUNT := 84
const CRITTER_COUNT := 36
const DEER_COUNT := 20
const FISH_COUNT := 26
const HERD_COUNT := 28
const CHICKEN_COUNT := 30
const FLOCK_COUNT := 42
const WATERFOWL_COUNT := 16
const EAGLE_COUNT := 12

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_rng.seed = p_map.config.world_seed + 5511
	_cache_habited_spots()
	_build_butterflies()
	_build_critters()
	_build_deer()
	_build_fish()
	_build_herd()
	_build_chickens()
	_build_bird_flocks()
	_build_waterfowl()
	_build_mountain_eagles()
	if target != null:
		_cur_biome = world_map.get_biome_id(target.global_position.x, target.global_position.z)
		_apply_biome_palette(_cur_biome)
		_scatter_initial(target.global_position)

func _cache_habited_spots() -> void:
	_habited_spots.clear()
	for s in SettlementData.settlements():
		_habited_spots.append({
			"pos": s["pos"] as Vector2,
			"radius": clampf(float(s.get("raio", 32.0)) * 0.62, 12.0, 42.0),
		})
	for hs in WildernessHomesteadsScript.homesteads():
		if String(hs.get("kind", "cabin")) == "stilt":
			continue
		_habited_spots.append({
			"pos": hs["pos"] as Vector2,
			"radius": 11.0,
		})

func _scatter_initial(origin: Vector3) -> void:
	for i in _butterflies.size():
		_respawn_butterfly(_butterflies[i], origin, true)
	for i in _critters.size():
		_respawn_ground_agent(_critters[i], origin, 10.0, 58.0)
	for i in _deer.size():
		if i > 0 and i % 3 != 0:
			var lead_p: Vector2 = _deer[i - 1]["pos"]
			_respawn_ground_agent(_deer[i], Vector3(lead_p.x, origin.y, lead_p.y), 4.0, 12.0)
		else:
			_respawn_ground_agent(_deer[i], origin, 18.0, 82.0)
	for i in _fish.size():
		_respawn_fish(_fish[i], origin)
	for i in _herd.size():
		if i > 0 and i % 4 != 0:
			var lp: Vector2 = _herd[i - 1]["pos"]
			_respawn_ground_agent(_herd[i], Vector3(lp.x, origin.y, lp.y), 3.0, 9.5)
		else:
			_respawn_ground_agent(_herd[i], origin, 20.0, 88.0)
	for i in _chickens.size():
		_respawn_chicken(_chickens[i], origin)
	for i in _waterfowl.size():
		_respawn_waterfowl(_waterfowl[i], origin)

# --- Construtores de malhas estilizadas ---------------------------------------

func _build_butterflies() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	_butterflies_mmi.visibility_range_end = 60.0
	add_child(_butterflies_mmi)

	for i in BUTTERFLY_COUNT:
		_butterflies.append({
			"anchor": Vector2.ZERO, "radius": _rng.randf_range(1.5, 5.0),
			"height": _rng.randf_range(0.55, 2.3), "speed": _rng.randf_range(0.8, 1.8),
			"phase": _rng.randf() * TAU, "scale": _rng.randf_range(0.75, 1.35),
		})

func _build_critters() -> void:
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
	_critters_mat.roughness = 0.88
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
	_critters_mmi.visibility_range_end = 90.0
	add_child(_critters_mmi)

	for i in CRITTER_COUNT:
		_critters.append({
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": 0.0,
			"wait": _rng.randf_range(0.5, 3.0), "phase": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.85, 1.2), "fleeing": false,
			"ray_cd": _rng.randf_range(0.0, 0.2),
		})

## Constrói 14 cervos articulados (corpo, 4 pernas pivotantes, pescoço/cabeça/galhada e cauda)
## compartilhando os mesmos recursos de malha/material para manter custo mínimo na GPU.
func _build_deer() -> void:
	_deer_root = Node3D.new()
	_deer_root.name = "CervosAnimados"
	add_child(_deer_root)

	_deer_mat = StandardMaterial3D.new()
	_deer_mat.albedo_color = Color("#8f5e3b")
	_deer_mat.roughness = 0.88
	_deer_mat.metallic_specular = 0.08

	_deer_belly_mat = StandardMaterial3D.new()
	_deer_belly_mat.albedo_color = Color("#e3d8c4")
	_deer_belly_mat.roughness = 0.90
	_deer_belly_mat.metallic_specular = 0.05

	_deer_antler_mat = StandardMaterial3D.new()
	_deer_antler_mat.albedo_color = Color("#4a3728")
	_deer_antler_mat.roughness = 0.90

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.46, 0.46, 1.24)
	var belly_mesh := BoxMesh.new()
	belly_mesh.size = Vector3(0.38, 0.14, 0.96)
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.11, 0.14, 0.22)
	var leg_mesh := BoxMesh.new()
	leg_mesh.size = Vector3(0.10, 0.78, 0.10)
	var hoof_mesh := BoxMesh.new()
	hoof_mesh.size = Vector3(0.11, 0.10, 0.12)
	var neck_mesh := BoxMesh.new()
	neck_mesh.size = Vector3(0.21, 0.56, 0.23)
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.23, 0.21, 0.40)
	var ear_mesh := BoxMesh.new()
	ear_mesh.size = Vector3(0.06, 0.14, 0.07)
	var antler_stem := BoxMesh.new()
	antler_stem.size = Vector3(0.045, 0.42, 0.05)
	var antler_tine := BoxMesh.new()
	antler_tine.size = Vector3(0.18, 0.045, 0.045)

	for i in DEER_COUNT:
		var root := Node3D.new()
		root.name = "Cervo_%d" % i
		_deer_root.add_child(root)

		var body_pivot := Node3D.new()
		body_pivot.position = Vector3(0.0, 0.92, 0.0)
		root.add_child(body_pivot)

		_part(body_pivot, body_mesh, _deer_mat, Vector3.ZERO, true)
		_part(body_pivot, belly_mesh, _deer_belly_mat, Vector3(0.0, -0.20, 0.0), false)

		var tail_pivot := Node3D.new()
		tail_pivot.position = Vector3(0.0, 0.12, -0.62)
		body_pivot.add_child(tail_pivot)
		_part(tail_pivot, tail_mesh, _deer_belly_mat, Vector3(0.0, -0.04, -0.08), false)

		# Pescoço + cabeça + orelhas + galhada (apenas machos / metade do bando têm galhada grande).
		var neck_pivot := Node3D.new()
		neck_pivot.position = Vector3(0.0, 0.14, 0.50)
		body_pivot.add_child(neck_pivot)
		_part(neck_pivot, neck_mesh, _deer_mat, Vector3(0.0, 0.24, 0.06), false)
		_part(neck_pivot, head_mesh, _deer_mat, Vector3(0.0, 0.52, 0.22), false)
		_part(neck_pivot, ear_mesh, _deer_mat, Vector3(-0.13, 0.65, 0.08), false, Vector3(0.0, 0.0, 0.35))
		_part(neck_pivot, ear_mesh, _deer_mat, Vector3(0.13, 0.65, 0.08), false, Vector3(0.0, 0.0, -0.35))
		if i % 2 == 0:
			_part(neck_pivot, antler_stem, _deer_antler_mat, Vector3(-0.12, 0.78, 0.12), false, Vector3(-0.15, 0.0, 0.22))
			_part(neck_pivot, antler_stem, _deer_antler_mat, Vector3(0.12, 0.78, 0.12), false, Vector3(-0.15, 0.0, -0.22))
			_part(neck_pivot, antler_tine, _deer_antler_mat, Vector3(-0.22, 0.88, 0.17), false)
			_part(neck_pivot, antler_tine, _deer_antler_mat, Vector3(0.22, 0.88, 0.17), false)

		# 4 pernas articuladas no quadril/ombro.
		var leg_positions := {
			"fl": Vector3(-0.16, -0.16, 0.44),
			"fr": Vector3(0.16, -0.16, 0.44),
			"bl": Vector3(-0.16, -0.16, -0.44),
			"br": Vector3(0.16, -0.16, -0.44),
		}
		var legs := {}
		for key in leg_positions:
			var lp := Node3D.new()
			lp.position = leg_positions[key]
			body_pivot.add_child(lp)
			_part(lp, leg_mesh, _deer_mat, Vector3(0.0, -0.37, 0.0), false)
			_part(lp, hoof_mesh, _deer_antler_mat, Vector3(0.0, -0.74, 0.01), false)
			legs[key] = lp

		var sc := _rng.randf_range(0.92, 1.18)
		root.scale = Vector3(sc, sc, sc)
		_deer.append({
			"node": root, "body": body_pivot, "neck": neck_pivot, "tail": tail_pivot, "legs": legs,
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0,
			"wait": _rng.randf_range(1.0, 5.0), "phase": _rng.randf() * TAU,
			"walk_t": _rng.randf() * TAU, "grazing": _rng.randf() < 0.6,
			"neck_pitch": 0.0, "scale": sc, "fleeing": false,
			"ray_cd": _rng.randf_range(0.0, 0.18),
		})

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
		cast_shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visibility_range_end = 135.0
	parent.add_child(mi)
	return mi

func _build_fish() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.12, 0.18, 0.48))
	_add_box(st, Vector3(0.0, 0.0, -0.32), Vector3(0.05, 0.24, 0.18))
	st.generate_normals()
	_fish_mat = StandardMaterial3D.new()
	_fish_mat.albedo_color = Color("#5fd0d6")
	_fish_mat.metallic = 0.25
	_fish_mat.roughness = 0.25
	var mesh := st.commit()
	mesh.surface_set_material(0, _fish_mat)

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
	_aabb_sync_cd -= delta
	if _aabb_sync_cd <= 0.0:
		_aabb_sync_cd = 0.55
		_sync_dynamic_aabbs(tp)
	_update_butterflies(tp)
	_update_critters(tp, delta)
	_update_deer(tp, delta)
	_update_fish(tp)
	_update_herd(tp, delta)
	_update_chickens(tp, delta)
	_update_bird_flocks(tp)
	_update_waterfowl(tp, delta)
	_update_eagles(tp)

## Atualiza custom_aabb ao redor do jogador para que o Frustum Culling da GPU funcione com precisão.
func _sync_dynamic_aabbs(tp: Vector3) -> void:
	_set_local_aabb(_butterflies_mmi, tp, 52.0, 35.0)
	_set_local_aabb(_critters_mmi, tp, 74.0, 45.0)
	_set_local_aabb(_fish_mmi, tp, 78.0, 45.0)
	_set_local_aabb(_herd_mmi, tp, 118.0, 55.0)
	_set_local_aabb(_chickens_mmi, tp, 102.0, 45.0)
	_set_local_aabb(_flocks_mmi, tp, 195.0, 120.0)
	_set_local_aabb(_waterfowl_mmi, tp, 115.0, 45.0)

static func _set_local_aabb(mmi: MultiMeshInstance3D, tp: Vector3, rad_xz: float, rad_y: float) -> void:
	if mmi != null:
		mmi.custom_aabb = AABB(
			Vector3(tp.x - rad_xz, tp.y - rad_y, tp.z - rad_xz),
			Vector3(rad_xz * 2.0, rad_y * 2.0, rad_xz * 2.0)
		)

func _apply_biome_palette(bid: StringName) -> void:
	# Reseta emissões opcionais antes de aplicar o tema do bioma atual.
	_critters_mat.emission_enabled = false
	_critters_mat.emission_energy_multiplier = 0.0
	_deer_belly_mat.emission_enabled = false
	_deer_belly_mat.emission_energy_multiplier = 0.0
	_deer_antler_mat.emission_enabled = false
	_deer_antler_mat.emission_energy_multiplier = 0.0
	if _fish_mat != null:
		_fish_mat.emission_enabled = false
		_fish_mat.emission_energy_multiplier = 0.0
	if _herd_mat != null:
		_herd_mat.emission_enabled = false
		_herd_mat.emission_energy_multiplier = 0.0
	if _flocks_mat != null:
		_flocks_mat.emission_enabled = false
		_flocks_mat.emission_energy_multiplier = 0.0
	if _waterfowl_mat != null:
		_waterfowl_mat.albedo_color = Color.WHITE

	match bid:
		&"elfo":
			# Cervos Sagrados prateados com galhada de jade luminoso e espíritos esmeralda.
			_butterflies_mat.albedo_color = Color(0.45, 1.0, 0.85)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.35, 1.0, 0.82)
			_butterflies_mat.emission_energy_multiplier = 0.85
			_critters_mat.albedo_color = Color("#e0d9cc")
			_deer_mat.albedo_color = Color("#ded9ca")
			_deer_belly_mat.albedo_color = Color("#f2f0e6")
			_deer_antler_mat.albedo_color = Color("#5be3b2")
			_deer_antler_mat.emission_enabled = true
			_deer_antler_mat.emission = Color(0.36, 0.94, 0.72)
			_deer_antler_mat.emission_energy_multiplier = 0.75
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6ce6dc")
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#e8f4e8")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#8ef2d0")
		&"orc":
			# Fauna do pântano: cervos de musgo, sapos/criaturas do brejo e vagalumes tóxicos.
			_butterflies_mat.albedo_color = Color(0.60, 0.98, 0.30)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.52, 0.94, 0.24)
			_butterflies_mat.emission_energy_multiplier = 0.65
			_critters_mat.albedo_color = Color("#3e6928")
			_deer_mat.albedo_color = Color("#454f34")
			_deer_belly_mat.albedo_color = Color("#7d8a60")
			_deer_antler_mat.albedo_color = Color("#303b22")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#51783a")
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#6e654d")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#363d2d")
			if _waterfowl_mat != null:
				_waterfowl_mat.albedo_color = Color("#8fa372")
		&"sombrio":
			# Floresta morta cinza e roxa: cervos espectrais de galhada violeta e espíritos do véu.
			_butterflies_mat.albedo_color = Color(0.76, 0.44, 1.0)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.70, 0.34, 1.0)
			_butterflies_mat.emission_energy_multiplier = 0.95
			_critters_mat.albedo_color = Color("#4a4059")
			_critters_mat.emission_enabled = true
			_critters_mat.emission = Color(0.58, 0.28, 0.92)
			_critters_mat.emission_energy_multiplier = 0.32
			_deer_mat.albedo_color = Color("#4a4457")
			_deer_belly_mat.albedo_color = Color("#827a94")
			_deer_antler_mat.albedo_color = Color("#a864ff")
			_deer_antler_mat.emission_enabled = true
			_deer_antler_mat.emission = Color(0.68, 0.32, 1.0)
			_deer_antler_mat.emission_energy_multiplier = 1.45
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6f5aa3")
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#6e647e")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#281f38")
			if _waterfowl_mat != null:
				_waterfowl_mat.albedo_color = Color("#9f8fc0")
		&"draconiano":
			# Fauna de fogo: Cervos-Draco de obsidiana e brasa, salamandras de magma, fagulhas e enguias de lava.
			_butterflies_mat.albedo_color = Color(1.0, 0.52, 0.14)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(1.0, 0.40, 0.06)
			_butterflies_mat.emission_energy_multiplier = 1.60
			_critters_mat.albedo_color = Color("#381d17")
			_critters_mat.emission_enabled = true
			_critters_mat.emission = Color(1.0, 0.36, 0.06)
			_critters_mat.emission_energy_multiplier = 0.65
			_deer_mat.albedo_color = Color("#24191b")
			_deer_belly_mat.albedo_color = Color("#ff681c")
			_deer_belly_mat.emission_enabled = true
			_deer_belly_mat.emission = Color(1.0, 0.38, 0.06)
			_deer_belly_mat.emission_energy_multiplier = 0.75
			_deer_antler_mat.albedo_color = Color("#ff5012")
			_deer_antler_mat.emission_enabled = true
			_deer_antler_mat.emission = Color(1.0, 0.38, 0.05)
			_deer_antler_mat.emission_energy_multiplier = 1.85
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#ff5c14")
				_fish_mat.emission_enabled = true
				_fish_mat.emission = Color(1.0, 0.40, 0.06)
				_fish_mat.emission_energy_multiplier = 1.75
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#4d342e")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#ff6822")
				_flocks_mat.emission_enabled = true
				_flocks_mat.emission = Color(1.0, 0.42, 0.08)
				_flocks_mat.emission_energy_multiplier = 1.25
		&"anao":
			_butterflies_mat.albedo_color = Color(0.85, 0.92, 1.0)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#d4d9e0")
			_deer_mat.albedo_color = Color("#b8bcc4")
			_deer_belly_mat.albedo_color = Color("#e8edf2")
			_deer_antler_mat.albedo_color = Color("#5c5a58")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6cb5cc")
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#e2e8f0")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#c8d6e6")
		_:
			_butterflies_mat.albedo_color = Color(1.0, 0.88, 0.38)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#b89a78")
			_deer_mat.albedo_color = Color("#8f5e3b")
			_deer_belly_mat.albedo_color = Color("#e3d8c4")
			_deer_antler_mat.albedo_color = Color("#4a3728")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#5fd0d6")
			if _herd_mat != null:
				_herd_mat.albedo_color = Color("#f2ece0")
			if _flocks_mat != null:
				_flocks_mat.albedo_color = Color("#e8ecf2")

## Verifica por raycast físico se há rocha, tronco, cerca ou parede à frente do animal.
func _obstacle_ahead(pos: Vector2, gh: float, dir: Vector2, dist: float, ray_h: float) -> bool:
	var w3 := get_world_3d()
	if w3 == null:
		return false
	var space := w3.direct_space_state
	if space == null:
		return false
	var from := Vector3(pos.x, gh + ray_h, pos.y)
	var to := Vector3(pos.x + dir.x * dist, gh + ray_h, pos.y + dir.y * dist)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	# Ignora colisão rasa com o próprio chão em subida suave (normal muito vertical).
	var n: Vector3 = hit.get("normal", Vector3.UP)
	return n.y < 0.72

func _steer_around_obstacle(pos: Vector2, gh: float, dir: Vector2, dist: float, ray_h: float) -> Vector2:
	for ang in [0.85, -0.85, 1.65, -1.65, PI]:
		var cand := dir.rotated(ang)
		if not _obstacle_ahead(pos, gh, cand, dist, ray_h):
			return cand
	return -dir

func _respawn_butterfly(b: Dictionary, origin: Vector3, initial: bool) -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(3.0 if initial else 22.0, 38.0)
	b["anchor"] = Vector2(origin.x + cos(a) * r, origin.z + sin(a) * r)

func _update_butterflies(tp: Vector3) -> void:
	# À noite, borboletas viram vagalumes luminescentes pulsantes dançando pela flora.
	var night := WorldAtmosphere.global_night_factor
	var want_firefly := night > 0.28
	if want_firefly != _firefly_mode:
		_firefly_mode = want_firefly
		_butterflies_mat.emission_enabled = _firefly_mode
	if _firefly_mode:
		var glow_col := Color(0.96, 1.0, 0.42)
		if _cur_biome == &"elfo":
			glow_col = Color(0.42, 1.0, 0.78)
		elif _cur_biome == &"sombrio":
			glow_col = Color(0.78, 0.42, 1.0)
		elif _cur_biome == &"draconiano":
			glow_col = Color(1.0, 0.48, 0.14)
		elif _cur_biome == &"anao":
			glow_col = Color(0.68, 0.90, 1.0)
		_butterflies_mat.emission = glow_col
		_butterflies_mat.emission_energy_multiplier = (1.6 + 0.65 * sin(_time * 3.8)) * clampf((night - 0.25) / 0.4, 0.2, 1.0)

	var mm := _butterflies_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _butterflies.size():
		var b: Dictionary = _butterflies[i]
		var anc: Vector2 = b["anchor"]
		if anc.distance_to(tp2) > 46.0:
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
	for _try in 10:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(r_min, r_max)
		var px := origin.x + cos(a) * r
		var pz := origin.z + sin(a) * r
		var gh := world_map.get_height_fast(px, pz)
		if gh < 2.8 or world_map.is_in_settlement(px, pz):
			continue
		if world_map.get_water_level(px, pz) != -INF or world_map.get_magma_level(px, pz) != -INF:
			continue
		# Evita nascer dentro de uma pedra ou tronco.
		if _obstacle_ahead(Vector2(px, pz), gh, Vector2(1.0, 0.0), 1.6, 0.7):
			continue
		ag["pos"] = Vector2(px, pz)
		ag["target"] = Vector2(px + _rng.randf_range(-12.0, 12.0), pz + _rng.randf_range(-12.0, 12.0))
		ag["wait"] = _rng.randf_range(0.5, 3.5)
		ag["fleeing"] = false
		return
	ag["pos"] = Vector2(origin.x + r_max, origin.z)
	ag["target"] = ag["pos"]

func _update_critters(tp: Vector3, delta: float) -> void:
	var mm := _critters_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _critters.size():
		var ag: Dictionary = _critters[i]
		var pos: Vector2 = ag["pos"]
		var d_player := pos.distance_to(tp2)
		if d_player > 68.0:
			_respawn_ground_agent(ag, tp, 28.0, 58.0)
			pos = ag["pos"]
			d_player = pos.distance_to(tp2)

		var moving := false
		var cur_spd := 5.6
		if d_player < 7.0 and d_player > 0.1:
			var away := (pos - tp2).normalized()
			ag["target"] = pos + away * 12.0
			ag["wait"] = 0.0
			ag["fleeing"] = true
			cur_spd = 9.0

		var gh := world_map.get_height(pos.x, pos.y)
		var wait_t: float = float(ag["wait"])
		if wait_t > 0.0:
			ag["wait"] = wait_t - delta
		else:
			var tgt: Vector2 = ag["target"]
			var to := tgt - pos
			if to.length() < 1.2:
				ag["wait"] = _rng.randf_range(1.4, 4.5)
				ag["fleeing"] = false
				ag["target"] = pos + Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-14.0, 14.0))
			else:
				var dir := to.normalized()
				var ray_cd := float(ag["ray_cd"]) - delta
				if ray_cd <= 0.0:
					ray_cd = 0.22
					if _obstacle_ahead(pos, gh, dir, 2.0, 0.35):
						dir = _steer_around_obstacle(pos, gh, dir, 2.0, 0.35)
						ag["target"] = pos + dir * 8.0
				ag["ray_cd"] = ray_cd
				var next_p := pos + dir * (cur_spd * delta)
				var next_h := world_map.get_height_fast(next_p.x, next_p.y)
				if next_h < 2.6 or world_map.is_in_settlement(next_p.x, next_p.y):
					ag["target"] = pos - dir * 10.0
				else:
					pos = next_p
					ag["pos"] = pos
					ag["yaw"] = lerp_angle(float(ag["yaw"]), atan2(dir.x, dir.y), clampf(delta * 8.0, 0.0, 1.0))
					moving = true

		gh = world_map.get_height(pos.x, pos.y)
		if gh < 2.2:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(pos.x, -50.0, pos.y)))
			continue
		var ph: float = float(ag["phase"])
		var hop := absf(sin(_time * (12.0 if bool(ag["fleeing"]) else 8.0) + ph)) * 0.28 if moving else 0.0
		var s: float = float(ag["scale"])
		var basis := Basis(Vector3.UP, float(ag["yaw"])).scaled_local(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(pos.x, gh + hop, pos.y)))

func _update_deer(tp: Vector3, delta: float) -> void:
	var tp2 := Vector2(tp.x, tp.z)
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	for i in _deer.size():
		var ag: Dictionary = _deer[i]
		var node: Node3D = ag["node"]
		var pos: Vector2 = ag["pos"]
		var d_player := pos.distance_to(tp2)
		if d_player > 96.0:
			_respawn_ground_agent(ag, tp, 40.0, 82.0)
			pos = ag["pos"]
			d_player = pos.distance_to(tp2)

		var moving := false
		var cur_spd := 2.8
		if d_player < 13.0 and d_player > 0.1:
			var away := (pos - tp2).normalized()
			ag["target"] = pos + away * 22.0
			ag["wait"] = 0.0
			ag["fleeing"] = true
			ag["grazing"] = false
			cur_spd = 7.4

		var gh := world_map.get_height_fast(pos.x, pos.y) if d_player > 36.0 else world_map.get_height(pos.x, pos.y)
		var wait_t: float = float(ag["wait"])
		if wait_t > 0.0:
			ag["wait"] = wait_t - delta
		else:
			var tgt: Vector2 = ag["target"]
			var to := tgt - pos
			if to.length() < 1.5:
				ag["wait"] = _rng.randf_range(2.2, 6.0)
				ag["fleeing"] = false
				ag["grazing"] = _rng.randf() < 0.72
				ag["target"] = pos + Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-18.0, 18.0))
			else:
				var dir := to.normalized()
				var ray_cd := float(ag["ray_cd"]) - delta
				if ray_cd <= 0.0:
					ray_cd = 0.24 if d_player > 36.0 else 0.16
					var check_dist := 3.6 if bool(ag["fleeing"]) else 2.8
					if _obstacle_ahead(pos, gh, dir, check_dist, 0.75):
						dir = _steer_around_obstacle(pos, gh, dir, check_dist, 0.75)
						ag["target"] = pos + dir * 14.0
				ag["ray_cd"] = ray_cd
				var next_p := pos + dir * (cur_spd * delta)
				var next_h := world_map.get_height_fast(next_p.x, next_p.y)
				if next_h < 2.6 or world_map.is_in_settlement(next_p.x, next_p.y) \
						or world_map.get_water_level(next_p.x, next_p.y) != -INF:
					ag["target"] = pos - dir * 12.0
				else:
					pos = next_p
					ag["pos"] = pos
					ag["yaw"] = lerp_angle(float(ag["yaw"]), atan2(dir.x, dir.y), clampf(delta * 6.5, 0.0, 1.0))
					moving = true

		gh = world_map.get_height_fast(pos.x, pos.y) if d_player > 36.0 else world_map.get_height(pos.x, pos.y)
		if gh < 2.2:
			node.visible = false
			continue
		node.visible = true

		var yaw := float(ag["yaw"])
		node.position = Vector3(pos.x, gh, pos.y)

		# Frustum Culling de animação: cervos fora do campo de visão da câmera pulam a articulação das patas/pescoço!
		var in_frustum := (cam == null) or (d_player < 18.0) or cam.is_position_in_frustum(Vector3(pos.x, gh + 1.0, pos.y))
		if not in_frustum:
			node.rotation = Vector3(0.0, yaw, 0.0)
			continue
		var fwd := Vector2(sin(yaw), cos(yaw))
		var h_front := world_map.get_height_fast(pos.x + fwd.x * 0.65, pos.y + fwd.y * 0.65)
		var h_back := world_map.get_height_fast(pos.x - fwd.x * 0.65, pos.y - fwd.y * 0.65)
		var slope_pitch := clampf(-atan2(h_front - h_back, 1.3), -0.45, 0.45)
		ag["pitch"] = lerpf(float(ag["pitch"]), slope_pitch, clampf(delta * 8.0, 0.0, 1.0))

		var fleeing := bool(ag["fleeing"])
		var walk_t := float(ag["walk_t"])
		var body_pivot: Node3D = ag["body"]
		var neck_pivot: Node3D = ag["neck"]
		var tail_pivot: Node3D = ag["tail"]
		var legs: Dictionary = ag["legs"]
		var fl: Node3D = legs["fl"]
		var fr: Node3D = legs["fr"]
		var bl: Node3D = legs["bl"]
		var br: Node3D = legs["br"]

		var bounce := 0.0
		var body_pitch := 0.0
		var want_neck := 0.0
		if moving:
			walk_t += delta * (12.5 if fleeing else 6.8)
			ag["walk_t"] = walk_t
			if fleeing:
				# Galope saltado: par dianteiro oposto ao par traseiro.
				var s_front := sin(walk_t)
				var s_back := sin(walk_t + PI)
				fl.rotation.x = s_front * 0.82
				fr.rotation.x = sin(walk_t + 0.35) * 0.82
				bl.rotation.x = s_back * 0.85
				br.rotation.x = sin(walk_t + PI + 0.35) * 0.85
				bounce = absf(sin(walk_t)) * 0.24
				body_pitch = cos(walk_t) * 0.14
				want_neck = 0.18 + sin(walk_t) * 0.10
				tail_pivot.rotation.x = -0.65 + sin(walk_t * 2.0) * 0.15
			else:
				# Trote diagonal suave: FL+BR vs FR+BL.
				var sw := sin(walk_t) * 0.52
				fl.rotation.x = sw
				br.rotation.x = sw
				fr.rotation.x = -sw
				bl.rotation.x = -sw
				bounce = absf(sin(walk_t)) * 0.07
				body_pitch = sin(walk_t * 2.0) * 0.03
				want_neck = 0.08 + sin(walk_t) * 0.06
				tail_pivot.rotation.x = -0.15 + sin(_time * 4.0 + float(ag["phase"])) * 0.08
		else:
			# Parado: relaxa pernas e abaixa o pescoço para pastar ou ergue alerta.
			var damp := clampf(delta * 8.0, 0.0, 1.0)
			fl.rotation.x = lerpf(fl.rotation.x, 0.0, damp)
			fr.rotation.x = lerpf(fr.rotation.x, 0.0, damp)
			bl.rotation.x = lerpf(bl.rotation.x, 0.0, damp)
			br.rotation.x = lerpf(br.rotation.x, 0.0, damp)
			var ph := float(ag["phase"])
			if bool(ag["grazing"]):
				want_neck = 0.92 + sin(_time * 2.8 + ph) * 0.09
			else:
				want_neck = -0.05 + sin(_time * 1.4 + ph) * 0.05
			tail_pivot.rotation.x = -0.10 + sin(_time * 3.0 + ph) * 0.12

		ag["neck_pitch"] = lerpf(float(ag["neck_pitch"]), want_neck, clampf(delta * 5.0, 0.0, 1.0))
		neck_pivot.rotation.x = float(ag["neck_pitch"])
		body_pivot.position.y = 0.92 + bounce
		body_pivot.rotation.x = body_pitch

		node.position = Vector3(pos.x, gh, pos.y)
		node.rotation = Vector3(float(ag["pitch"]), yaw, 0.0)

func _respawn_fish(f: Dictionary, origin: Vector3) -> void:
	for _try in 12:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(6.0, 58.0)
		var px := origin.x + cos(a) * r
		var pz := origin.z + sin(a) * r
		var wl := world_map.get_water_level(px, pz)
		if wl != -INF and world_map.get_height_fast(px, pz) < wl - 1.2:
			f["anchor"] = Vector2(px, pz)
			f["water_y"] = wl
			f["valid"] = true
			return
		# No Reino Dracônico, enguias de magma saltam dos rios de lava e da caldeira!
		if _cur_biome == &"draconiano":
			var ml := world_map.get_magma_level(px, pz)
			if ml != -INF:
				f["anchor"] = Vector2(px, pz)
				f["water_y"] = ml
				f["valid"] = true
				return
	f["valid"] = false

func _update_fish(tp: Vector3) -> void:
	var mm := _fish_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _fish.size():
		var f: Dictionary = _fish[i]
		var anc: Vector2 = f["anchor"]
		if not bool(f["valid"]) or anc.distance_to(tp2) > 72.0:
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

## Águias gigantes planando sobre o Monte Eldros e os picos da cordilheira (1 draw call).
func _build_mountain_eagles() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("#4c331e"))
	# Corpo + cauda em leque + duas grandes asas arqueadas.
	_add_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.36, 0.28, 1.15))
	st.set_color(Color("#ece8de"))
	_add_box(st, Vector3(0.0, 0.06, 0.68), Vector3(0.24, 0.24, 0.36))
	st.set_color(Color("#3e2816"))
	var wings := [
		[Vector3(-0.15, 0.04, 0.30), Vector3(-1.85, 0.20, 0.05), Vector3(-0.15, 0.02, -0.40)],
		[Vector3(-1.85, 0.20, 0.05), Vector3(-1.40, 0.14, -0.42), Vector3(-0.15, 0.02, -0.40)],
		[Vector3(0.15, 0.04, 0.30), Vector3(0.15, 0.02, -0.40), Vector3(1.85, 0.20, 0.05)],
		[Vector3(1.85, 0.20, 0.05), Vector3(0.15, 0.02, -0.40), Vector3(1.40, 0.14, -0.42)],
	]
	for w in wings:
		st.add_vertex(w[0]); st.add_vertex(w[1]); st.add_vertex(w[2])
		st.add_vertex(w[0]); st.add_vertex(w[2]); st.add_vertex(w[1])
	st.generate_normals()

	var emat := StandardMaterial3D.new()
	emat.vertex_color_use_as_albedo = true
	emat.roughness = 0.88
	emat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var emesh := st.commit()
	emesh.surface_set_material(0, emat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = emesh
	mm.instance_count = EAGLE_COUNT
	_eagles_mmi = MultiMeshInstance3D.new()
	_eagles_mmi.name = "AguiasMontanha"
	_eagles_mmi.multimesh = mm
	_eagles_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eagles_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_eagles_mmi.visibility_range_end = 900.0
	add_child(_eagles_mmi)

	var anchors := [
		Vector2(1900.0, -2300.0), Vector2(1900.0, -2520.0), Vector2(1500.0, -1900.0),
		Vector2(2400.0, -1850.0), Vector2(1240.0, -2120.0), Vector2(2150.0, -2450.0),
	]
	for i in EAGLE_COUNT:
		var anc: Vector2 = anchors[i % anchors.size()]
		var base_h := world_map.get_height_fast(anc.x, anc.y) + 55.0 + float(i % 4) * 22.0
		_eagles.append({
			"center": Vector3(anc.x, base_h, anc.y),
			"radius": 95.0 + float(i % 4) * 45.0,
			"speed": 0.16 + float(i % 3) * 0.04,
			"phase": TAU * float(i) / float(EAGLE_COUNT),
			"dir": 1.0 if i % 2 == 0 else -1.0,
			"scale": 1.0 + float(i % 3) * 0.18,
		})

func _update_eagles(tp: Vector3) -> void:
	if _eagles_mmi == null or _eagles.is_empty():
		return
	if Vector2(tp.x, tp.z).distance_to(Vector2(1900.0, -2200.0)) > 1900.0:
		return
	var mm := _eagles_mmi.multimesh
	for i in _eagles.size():
		var e: Dictionary = _eagles[i]
		var ang: float = float(e["phase"]) + _time * float(e["speed"]) * float(e["dir"])
		var rad: float = float(e["radius"])
		var ctr: Vector3 = e["center"]
		var px := ctr.x + cos(ang) * rad
		var pz := ctr.z + sin(ang) * rad
		var py := ctr.y + sin(_time * 0.9 + float(e["phase"])) * 6.5
		var tx := -sin(ang) * float(e["dir"])
		var tz := cos(ang) * float(e["dir"])
		var yaw := atan2(tx, tz)
		var bank := 0.28 * float(e["dir"])
		var flap := 1.0 + sin(_time * 4.2 + float(e["phase"]) * 2.0) * 0.12
		var s: float = float(e["scale"])
		var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, bank)).scaled_local(Vector3(s * flap, s, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(px, py, pz)))

# --- Rebanhos de Ovelhas / Cabras da Serra / Javalis (1 draw call) -----------

func _build_herd() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Corpo lanoso fofo + cabeça escura + orelhas + 4 perninhas + rabinho.
	st.set_color(Color("#ffffff"))
	_add_box(st, Vector3(0.0, 0.56, 0.0), Vector3(0.56, 0.48, 0.86))
	_add_box(st, Vector3(0.0, 0.62, -0.44), Vector3(0.16, 0.18, 0.16))
	st.set_color(Color("#3b332d"))
	_add_box(st, Vector3(0.0, 0.66, 0.52), Vector3(0.26, 0.24, 0.34))
	_add_box(st, Vector3(-0.16, 0.72, 0.45), Vector3(0.12, 0.07, 0.08))
	_add_box(st, Vector3(0.16, 0.72, 0.45), Vector3(0.12, 0.07, 0.08))
	for lx in [-0.18, 0.18]:
		for lz in [-0.28, 0.28]:
			_add_box(st, Vector3(lx, 0.19, lz), Vector3(0.10, 0.38, 0.10))
	st.generate_normals()

	_herd_mat = StandardMaterial3D.new()
	_herd_mat.vertex_color_use_as_albedo = true
	_herd_mat.albedo_color = Color("#f2ece0")
	_herd_mat.roughness = 0.92
	var mesh := st.commit()
	mesh.surface_set_material(0, _herd_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = HERD_COUNT
	_herd_mmi = MultiMeshInstance3D.new()
	_herd_mmi.name = "RebanhosCampos"
	_herd_mmi.multimesh = mm
	_herd_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_herd_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_herd_mmi.visibility_range_end = 130.0
	add_child(_herd_mmi)

	for i in HERD_COUNT:
		_herd.append({
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": _rng.randf() * TAU,
			"wait": _rng.randf_range(1.5, 5.5), "phase": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.86, 1.16), "grazing": _rng.randf() < 0.72,
			"fleeing": false, "ray_cd": _rng.randf_range(0.0, 0.25),
		})

func _update_herd(tp: Vector3, delta: float) -> void:
	if _herd_mmi == null:
		return
	var mm := _herd_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _herd.size():
		var ag: Dictionary = _herd[i]
		var pos: Vector2 = ag["pos"]
		var d_player := pos.distance_to(tp2)
		if d_player > 110.0:
			if i > 0 and i % 4 != 0:
				var lp: Vector2 = _herd[i - 1]["pos"]
				_respawn_ground_agent(ag, Vector3(lp.x, tp.y, lp.y), 3.0, 10.0)
			else:
				_respawn_ground_agent(ag, tp, 34.0, 92.0)
			pos = ag["pos"]
			d_player = pos.distance_to(tp2)

		var moving := false
		var cur_spd := 1.65
		if d_player < 5.5 and d_player > 0.1:
			var away := (pos - tp2).normalized()
			ag["target"] = pos + away * 9.0
			ag["wait"] = 0.0
			ag["fleeing"] = true
			ag["grazing"] = false
			cur_spd = 4.2

		var gh := world_map.get_height_fast(pos.x, pos.y)
		var wait_t: float = float(ag["wait"])
		if wait_t > 0.0:
			ag["wait"] = wait_t - delta
		else:
			var tgt: Vector2 = ag["target"]
			var to := tgt - pos
			if to.length() < 1.2:
				ag["wait"] = _rng.randf_range(2.6, 6.8)
				ag["fleeing"] = false
				ag["grazing"] = _rng.randf() < 0.76
				ag["target"] = pos + Vector2(_rng.randf_range(-11.0, 11.0), _rng.randf_range(-11.0, 11.0))
			else:
				var dir := to.normalized()
				var ray_cd := float(ag["ray_cd"]) - delta
				if ray_cd <= 0.0:
					ray_cd = 0.28
					if _obstacle_ahead(pos, gh, dir, 2.2, 0.55):
						dir = _steer_around_obstacle(pos, gh, dir, 2.2, 0.55)
						ag["target"] = pos + dir * 7.5
				ag["ray_cd"] = ray_cd
				var next_p := pos + dir * (cur_spd * delta)
				var next_h := world_map.get_height_fast(next_p.x, next_p.y)
				if next_h < 2.6 or world_map.is_on_road(next_p.x, next_p.y, 1.5) \
						or world_map.get_water_level(next_p.x, next_p.y) != -INF:
					ag["target"] = pos - dir * 8.0
				else:
					pos = next_p
					ag["pos"] = pos
					ag["yaw"] = lerp_angle(float(ag["yaw"]), atan2(dir.x, dir.y), clampf(delta * 5.5, 0.0, 1.0))
					moving = true

		gh = world_map.get_height(pos.x, pos.y)
		if gh < 2.4:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(pos.x, -60.0, pos.y)))
			continue
		var ph: float = float(ag["phase"])
		var hop := absf(sin(_time * (9.5 if bool(ag["fleeing"]) else 5.8) + ph)) * 0.09 if moving else 0.0
		var graze_pitch := (0.28 + sin(_time * 3.4 + ph) * 0.06) if (not moving and bool(ag["grazing"])) else 0.0
		var s: float = float(ag["scale"])
		var basis := (Basis(Vector3.UP, float(ag["yaw"])) * Basis(Vector3.RIGHT, graze_pitch)).scaled_local(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(pos.x, gh + hop, pos.y)))

# --- Galinhas e Aves de Quintal em Vilas, Cidades e Sítios (1 draw call) -----

func _build_chickens() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("#f7f2e6"))
	_add_box(st, Vector3(0.0, 0.24, 0.0), Vector3(0.24, 0.22, 0.34))
	_add_box(st, Vector3(0.0, 0.37, 0.16), Vector3(0.14, 0.15, 0.15))
	_add_box(st, Vector3(0.0, 0.31, -0.20), Vector3(0.12, 0.16, 0.14))
	st.set_color(Color("#e8dec8"))
	_add_box(st, Vector3(-0.14, 0.25, 0.0), Vector3(0.05, 0.14, 0.22))
	_add_box(st, Vector3(0.14, 0.25, 0.0), Vector3(0.05, 0.14, 0.22))
	st.set_color(Color("#d92b2b"))
	_add_box(st, Vector3(0.0, 0.47, 0.16), Vector3(0.04, 0.09, 0.11))
	st.set_color(Color("#f29d24"))
	_add_box(st, Vector3(0.0, 0.36, 0.26), Vector3(0.06, 0.05, 0.09))
	_add_box(st, Vector3(-0.06, 0.07, 0.02), Vector3(0.035, 0.14, 0.035))
	_add_box(st, Vector3(0.06, 0.07, 0.02), Vector3(0.035, 0.14, 0.035))
	st.generate_normals()

	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.roughness = 0.88
	var mesh := st.commit()
	mesh.surface_set_material(0, cmat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = CHICKEN_COUNT
	_chickens_mmi = MultiMeshInstance3D.new()
	_chickens_mmi.name = "GalinhasVila"
	_chickens_mmi.multimesh = mm
	_chickens_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chickens_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_chickens_mmi.visibility_range_end = 75.0
	add_child(_chickens_mmi)

	for i in CHICKEN_COUNT:
		_chickens.append({
			"pos": Vector2.ZERO, "home": Vector2.ZERO, "target": Vector2.ZERO,
			"yaw": _rng.randf() * TAU, "wait": _rng.randf_range(0.5, 2.5),
			"phase": _rng.randf() * TAU, "scale": _rng.randf_range(0.88, 1.18),
			"valid": false, "fleeing": false, "pecking": false,
		})

func _respawn_chicken(ch: Dictionary, origin: Vector3) -> void:
	var o2 := Vector2(origin.x, origin.z)
	var nearby: Array[Dictionary] = []
	for sp in _habited_spots:
		var sp_p: Vector2 = sp["pos"] as Vector2
		if sp_p.distance_to(o2) <= 135.0:
			nearby.append(sp)
	if nearby.is_empty():
		ch["valid"] = false
		return
	var chosen: Dictionary = nearby[_rng.randi() % nearby.size()]
	var ctr: Vector2 = chosen["pos"] as Vector2
	var rad: float = float(chosen["radius"])
	for _try in 8:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(3.5, rad)
		var px := ctr.x + cos(a) * r
		var pz := ctr.y + sin(a) * r
		var gh := world_map.get_height_fast(px, pz)
		if gh < 2.5 or world_map.get_water_level(px, pz) != -INF:
			continue
		if _obstacle_ahead(Vector2(px, pz), gh, Vector2(1.0, 0.0), 1.0, 0.45):
			continue
		ch["home"] = Vector2(px, pz)
		ch["pos"] = Vector2(px, pz)
		ch["target"] = Vector2(px + _rng.randf_range(-4.5, 4.5), pz + _rng.randf_range(-4.5, 4.5))
		ch["wait"] = _rng.randf_range(0.4, 2.4)
		ch["valid"] = true
		ch["fleeing"] = false
		return
	ch["valid"] = false

func _update_chickens(tp: Vector3, delta: float) -> void:
	if _chickens_mmi == null:
		return
	var mm := _chickens_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _chickens.size():
		var ch: Dictionary = _chickens[i]
		var pos: Vector2 = ch["pos"]
		if not bool(ch["valid"]) or pos.distance_to(tp2) > 95.0:
			if i % 3 == int(_time * 2.0) % 3 or bool(ch["valid"]):
				_respawn_chicken(ch, tp)
		if not bool(ch["valid"]):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(tp.x, -70.0, tp.z)))
			continue
		pos = ch["pos"]
		var d_player := pos.distance_to(tp2)
		var moving := false
		var cur_spd := 1.45
		if d_player < 4.0 and d_player > 0.1:
			var away := (pos - tp2).normalized()
			ch["target"] = pos + away * 5.5
			ch["wait"] = 0.0
			ch["fleeing"] = true
			ch["pecking"] = false
			cur_spd = 4.4

		var wait_t := float(ch["wait"])
		if wait_t > 0.0:
			ch["wait"] = wait_t - delta
		else:
			var tgt: Vector2 = ch["target"]
			var to := tgt - pos
			if to.length() < 0.7:
				ch["wait"] = _rng.randf_range(1.2, 3.6)
				ch["fleeing"] = false
				ch["pecking"] = _rng.randf() < 0.80
				var home_p: Vector2 = ch["home"]
				ch["target"] = home_p + Vector2(_rng.randf_range(-6.5, 6.5), _rng.randf_range(-6.5, 6.5))
			else:
				var dir := to.normalized()
				var next_p := pos + dir * (cur_spd * delta)
				var next_h := world_map.get_height_fast(next_p.x, next_p.y)
				if next_h < 2.4 or world_map.get_water_level(next_p.x, next_p.y) != -INF:
					ch["target"] = ch["home"]
				else:
					pos = next_p
					ch["pos"] = pos
					ch["yaw"] = lerp_angle(float(ch["yaw"]), atan2(dir.x, dir.y), clampf(delta * 9.0, 0.0, 1.0))
					moving = true

		var gh := world_map.get_height(pos.x, pos.y)
		var ph: float = float(ch["phase"])
		var hop := absf(sin(_time * (15.0 if bool(ch["fleeing"]) else 9.0) + ph)) * (0.24 if bool(ch["fleeing"]) else 0.06) if moving else 0.0
		var peck_pitch := 0.0
		if not moving and bool(ch["pecking"]):
			var cyc := fmod(_time * 1.4 + ph, 2.2)
			if cyc < 0.55:
				peck_pitch = maxf(0.0, sin(cyc * 18.0)) * 0.58
		var s: float = float(ch["scale"])
		var b := (Basis(Vector3.UP, float(ch["yaw"])) * Basis(Vector3.RIGHT, peck_pitch)).scaled_local(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(pos.x, gh + hop, pos.y)))

# --- Bandos de Pássaros / Gaivotas / Corvos por todo o Continente (1 draw call) ---

func _build_bird_flocks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.14, 0.12, 0.48))
	var wings := [
		[Vector3(-0.06, 0.02, 0.14), Vector3(-0.78, 0.14, -0.02), Vector3(-0.06, 0.0, -0.18)],
		[Vector3(0.06, 0.02, 0.14), Vector3(0.06, 0.0, -0.18), Vector3(0.78, 0.14, -0.02)],
	]
	for w in wings:
		st.add_vertex(w[0]); st.add_vertex(w[1]); st.add_vertex(w[2])
		st.add_vertex(w[0]); st.add_vertex(w[2]); st.add_vertex(w[1])
	st.generate_normals()

	_flocks_mat = StandardMaterial3D.new()
	_flocks_mat.albedo_color = Color("#e8ecf2")
	_flocks_mat.roughness = 0.85
	_flocks_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, _flocks_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = FLOCK_COUNT
	_flocks_mmi = MultiMeshInstance3D.new()
	_flocks_mmi.name = "BandosPassaros"
	_flocks_mmi.multimesh = mm
	_flocks_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flocks_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_flocks_mmi.visibility_range_end = 260.0
	add_child(_flocks_mmi)

	# 7 bandos de 6 pássaros cada em formação em V ao redor do jogador.
	for i in FLOCK_COUNT:
		var flock_id := int(floor(float(i) / 6.0))
		var slot := i % 6
		var side := -1.0 if (slot % 2 == 0) else 1.0
		var rank := int(floor(float(slot + 1) / 2.0))
		_flocks.append({
			"flock": flock_id,
			"radius": 52.0 + float(flock_id) * 18.0,
			"height": 18.0 + float(flock_id % 4) * 9.5,
			"speed": (0.14 + float(flock_id % 3) * 0.035) * (1.0 if flock_id % 2 == 0 else -1.0),
			"phase": float(flock_id) * 1.15,
			"off_side": side * float(rank) * 2.1,
			"off_back": -float(rank) * 1.85,
			"off_y": (float(slot % 3) - 1.0) * 0.65,
			"flap_ph": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.85, 1.28),
		})

func _update_bird_flocks(tp: Vector3) -> void:
	if _flocks_mmi == null:
		return
	var mm := _flocks_mmi.multimesh
	for i in _flocks.size():
		var f: Dictionary = _flocks[i]
		var spd: float = float(f["speed"])
		var r: float = float(f["radius"])
		var ang := float(f["phase"]) + _time * spd
		var dir_x := -sin(ang) * signf(spd)
		var dir_z := cos(ang) * signf(spd)
		var right_x := dir_z
		var right_z := -dir_x
		var bx := tp.x + cos(ang) * r + right_x * float(f["off_side"]) + dir_x * float(f["off_back"])
		var bz := tp.z + sin(ang) * r + right_z * float(f["off_side"]) + dir_z * float(f["off_back"])
		var gh := world_map.get_height_fast(bx, bz)
		var by := maxf(gh, 2.0) + float(f["height"]) + float(f["off_y"]) + sin(_time * 1.3 + float(f["flock"])) * 2.4
		var yaw := atan2(dir_x, dir_z)
		var bank := 0.22 * signf(spd)
		var glide_wave := sin(_time * 0.8 + float(f["flap_ph"]))
		var flap := 1.0 if glide_wave > 0.35 else (0.55 + 0.72 * absf(sin(_time * 8.5 + float(f["flap_ph"]))))
		var s: float = float(f["scale"])
		var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, bank)).scaled_local(Vector3(s, s * flap, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(bx, by, bz)))

# --- Cisnes e Patos Silvestres em Lagos, Rios e Enseadas (1 draw call) -------

func _build_waterfowl() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("#f8f6f0"))
	_add_box(st, Vector3(0.0, 0.14, 0.0), Vector3(0.36, 0.24, 0.64))
	_add_box(st, Vector3(0.0, 0.24, -0.34), Vector3(0.20, 0.14, 0.18))
	_add_box(st, Vector3(0.0, 0.42, 0.26), Vector3(0.11, 0.38, 0.12))
	_add_box(st, Vector3(0.0, 0.60, 0.34), Vector3(0.14, 0.13, 0.20))
	st.set_color(Color("#f08824"))
	_add_box(st, Vector3(0.0, 0.58, 0.47), Vector3(0.08, 0.06, 0.13))
	st.generate_normals()

	_waterfowl_mat = StandardMaterial3D.new()
	_waterfowl_mat.vertex_color_use_as_albedo = true
	_waterfowl_mat.albedo_color = Color.WHITE
	_waterfowl_mat.roughness = 0.78
	var mesh := st.commit()
	mesh.surface_set_material(0, _waterfowl_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = WATERFOWL_COUNT
	_waterfowl_mmi = MultiMeshInstance3D.new()
	_waterfowl_mmi.name = "AvesAquaticas"
	_waterfowl_mmi.multimesh = mm
	_waterfowl_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waterfowl_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_waterfowl_mmi.visibility_range_end = 135.0
	add_child(_waterfowl_mmi)

	for i in WATERFOWL_COUNT:
		_waterfowl.append({
			"anchor": Vector2.ZERO, "water_y": 2.0, "radius": _rng.randf_range(4.5, 14.0),
			"speed": _rng.randf_range(0.16, 0.34) * (1.0 if i % 2 == 0 else -1.0),
			"phase": _rng.randf() * TAU, "scale": _rng.randf_range(0.88, 1.22), "valid": false,
		})

func _respawn_waterfowl(wf: Dictionary, origin: Vector3) -> void:
	for _try in 14:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(12.0, 88.0)
		var px := origin.x + cos(a) * r
		var pz := origin.z + sin(a) * r
		var wl := world_map.get_water_level(px, pz)
		if wl != -INF and world_map.get_height_fast(px, pz) < wl - 0.75:
			wf["anchor"] = Vector2(px, pz)
			wf["water_y"] = wl
			wf["valid"] = true
			return
	wf["valid"] = false

func _update_waterfowl(tp: Vector3, _delta: float) -> void:
	if _waterfowl_mmi == null:
		return
	var mm := _waterfowl_mmi.multimesh
	var tp2 := Vector2(tp.x, tp.z)
	for i in _waterfowl.size():
		var wf: Dictionary = _waterfowl[i]
		var anc: Vector2 = wf["anchor"]
		if not bool(wf["valid"]) or anc.distance_to(tp2) > 105.0:
			_respawn_waterfowl(wf, tp)
		if not bool(wf["valid"]):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(tp.x, -80.0, tp.z)))
			continue
		anc = wf["anchor"]
		# No Inverno o Lago Central congela — esconde aves aquáticas sobre o gelo sólido.
		if WorldSeasons.global_ice_active and anc.distance_to(WorldSeasons.global_lake_center) < WorldSeasons.global_lake_radius + 14.0:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(tp.x, -80.0, tp.z)))
			continue
		var r: float = float(wf["radius"])
		var spd: float = float(wf["speed"])
		var ph: float = float(wf["phase"])
		var ang := _time * spd + ph
		var wx := anc.x + cos(ang) * r
		var wz := anc.y + sin(ang * 0.85) * r
		var wl := world_map.get_water_level(wx, wz)
		if wl == -INF or world_map.get_height_fast(wx, wz) > wl - 0.25:
			wf["valid"] = false
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(tp.x, -80.0, tp.z)))
			continue
		var bob := sin(_time * 2.4 + ph) * 0.045
		var yaw := atan2(-sin(ang) * spd, cos(ang * 0.85) * 0.85 * spd)
		var s: float = float(wf["scale"])
		var b := Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(wx, wl + bob, wz)))
