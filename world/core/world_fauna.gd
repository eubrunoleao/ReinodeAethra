class_name WorldFauna
extends Node3D
## Fauna viva otimizada ao redor do jogador:
## 1. Borboletas / Vagalumes (48 instâncias em 1 MultiMesh)
## 2. Coelhos / Criaturas saltitantes (22 instâncias em 1 MultiMesh com desvio físico de rochas/árvores)
## 3. Cervos articulados e animados (14 cervos com trote, galope, pastagem de cabeça/pescoço,
##    alinhamento ao declive do terreno e desvio físico real de pedras, árvores e muros)
## 4. Peixes saltando em rios, lago central e costa (16 instâncias em 1 MultiMesh)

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

var _deer_root: Node3D
var _deer_mat: StandardMaterial3D
var _deer: Array[Dictionary] = []

var _fish_mmi: MultiMeshInstance3D
var _fish_mat: StandardMaterial3D
var _fish: Array[Dictionary] = []

var _eagles_mmi: MultiMeshInstance3D
var _eagles: Array[Dictionary] = []
var _firefly_mode: bool = false

const BUTTERFLY_COUNT := 48
const CRITTER_COUNT := 22
const DEER_COUNT := 14
const FISH_COUNT := 16
const EAGLE_COUNT := 8
## Modelo animado do pack Ultimate Animated Animals (substitui as peças procedurais).
const DEER_MODEL := "res://assets/packs/ultimate_animals/glTF/Deer.gltf"
## Altura final do cervo em metros: o modelo do pack vem em escala própria.
const DEER_HEIGHT := 1.9

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_rng.seed = p_map.config.world_seed + 5511
	_build_butterflies()
	_build_critters()
	_build_deer()
	_build_fish()
	_build_mountain_eagles()
	if target != null:
		_cur_biome = world_map.get_biome_id(target.global_position.x, target.global_position.z)
		_apply_biome_palette(_cur_biome)
		_scatter_initial(target.global_position)

func _scatter_initial(origin: Vector3) -> void:
	for i in _butterflies.size():
		_respawn_butterfly(_butterflies[i], origin, true)
	for i in _critters.size():
		_respawn_ground_agent(_critters[i], origin, 10.0, 58.0)
	for i in _deer.size():
		_respawn_ground_agent(_deer[i], origin, 18.0, 82.0)
	for i in _fish.size():
		_respawn_fish(_fish[i], origin)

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

## Constrói os cervos com o modelo animado do pack Ultimate Animated Animals.
## O comportamento (andar, pastar, fugir, alinhamento ao terreno) permanece em
## _update_deer; o modelo apenas substitui as peças procedurais antigas.
func _build_deer() -> void:
	_deer_root = Node3D.new()
	_deer_root.name = "CervosAnimados"
	add_child(_deer_root)

	_deer_mat = StandardMaterial3D.new()
	_deer_mat.albedo_color = Color("#8f5e3b")
	_deer_mat.roughness = 0.88
	_deer_mat.metallic_specular = 0.08

	var packed := load(DEER_MODEL) as PackedScene
	if packed == null:
		push_warning("WorldFauna: modelo de cervo ausente em %s" % DEER_MODEL)
		return
	var base_height := 1.0
	var probe := packed.instantiate()
	var probe_box := _mesh_aabb(probe)
	if probe_box.size.y > 0.001:
		base_height = probe_box.size.y
	probe.free()

	for i in DEER_COUNT:
		var root := Node3D.new()
		root.name = "Cervo_%d" % i
		_deer_root.add_child(root)
		var visual := packed.instantiate()
		root.add_child(visual)
		for mi in _mesh_instances(visual):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.visibility_range_end = 135.0
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var mats := _prepare_animal_materials(visual)
		var sc := _rng.randf_range(0.92, 1.18) * DEER_HEIGHT / base_height
		root.scale = Vector3(sc, sc, sc)
		_deer.append({
			"node": root, "anim": _find_animation_player(visual), "anim_state": "",
			"mats": mats,
			"pos": Vector2.ZERO, "target": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0,
			"wait": _rng.randf_range(1.0, 5.0), "phase": _rng.randf() * TAU,
			"grazing": _rng.randf() < 0.6, "scale": sc, "fleeing": false,
			"ray_cd": _rng.randf_range(0.0, 0.18),
		})

## Textura procedural de pelagem: ruído grayscale sutil que multiplica a cor
## base (sem depender de textura externa, o pack é low-poly sem imagens).
var _fur_tex: Texture2D

func _fur_texture() -> Texture2D:
	if _fur_tex != null:
		return _fur_tex
	var noise := FastNoiseLite.new()
	noise.seed = world_map.config.world_seed if world_map != null else 7
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var v := lerpf(0.74, 1.0, clampf(n, 0.0, 1.0))
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	_fur_tex = ImageTexture.create_from_image(img)
	return _fur_tex

## Mantém os materiais originais do modelo (cores de corpo, galhada, casco,
## olhos) e acrescenta a pelagem procedural. O tom do bioma é aplicado depois
## por _retint_deer(), sem apagar a variação do próprio modelo.
func _prepare_animal_materials(visual: Node) -> Array[StandardMaterial3D]:
	var result: Array[StandardMaterial3D] = []
	for mi in _mesh_instances(visual):
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var base := mi.get_active_material(surface) as StandardMaterial3D
			var mat: StandardMaterial3D = base.duplicate() if base != null else StandardMaterial3D.new()
			mat.set_meta("base_albedo", mat.albedo_color)
			mat.albedo_texture = _fur_texture()
			mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
			mat.roughness = 0.92
			mat.metallic_specular = 0.12
			mi.set_surface_override_material(surface, mat)
			result.append(mat)
	return result

## Aplica o tom (e a emissão) do bioma sobre os materiais dos cervos,
## preservando a cor própria de cada superfície do modelo.
func _retint_deer() -> void:
	if _deer_mat == null:
		return
	for ag in _deer:
		for material in ag.get("mats", []):
			var mat := material as StandardMaterial3D
			if mat == null:
				continue
			var base: Color = mat.get_meta("base_albedo", Color.WHITE)
			mat.albedo_color = base.lerp(_deer_mat.albedo_color, 0.7)
			mat.emission_enabled = _deer_mat.emission_enabled
			mat.emission = _deer_mat.emission
			mat.emission_energy_multiplier = _deer_mat.emission_energy_multiplier

## Toca o estado de animação do pack: Idle, Walk, Gallop (fuga) ou Eating.
func _animate_deer(ag: Dictionary, moving: bool, fleeing: bool) -> void:
	var anim: AnimationPlayer = ag.get("anim")
	if anim == null:
		return
	var want := "Idle"
	if moving:
		want = "Gallop" if fleeing else "Walk"
	elif bool(ag["grazing"]):
		want = "Eating"
	if want == str(ag["anim_state"]):
		return
	ag["anim_state"] = want
	anim.play(want, 0.25)

func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		result.append_array(_mesh_instances(child))
	return result

func _mesh_aabb(node: Node) -> AABB:
	var result := AABB()
	var first := true
	for mi in _mesh_instances(node):
		var box := mi.get_aabb()
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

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
	_update_butterflies(tp)
	_update_critters(tp, delta)
	_update_deer(tp, delta)
	_update_fish(tp)
	_update_eagles(tp)

func _apply_biome_palette(bid: StringName) -> void:
	# Reseta emissões opcionais antes de aplicar o tema do bioma atual.
	_critters_mat.emission_enabled = false
	_critters_mat.emission_energy_multiplier = 0.0
	if _deer_mat != null:
		_deer_mat.emission_enabled = false
		_deer_mat.emission_energy_multiplier = 0.0
	if _fish_mat != null:
		_fish_mat.emission_enabled = false
		_fish_mat.emission_energy_multiplier = 0.0

	match bid:
		&"elfo":
			# Cervos Sagrados prateados com galhada de jade luminoso e espíritos esmeralda.
			_butterflies_mat.albedo_color = Color(0.45, 1.0, 0.85)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.35, 1.0, 0.82)
			_butterflies_mat.emission_energy_multiplier = 0.85
			_critters_mat.albedo_color = Color("#e0d9cc")
			_deer_mat.albedo_color = Color("#ded9ca")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6ce6dc")
		&"orc":
			# Fauna do pântano: cervos de musgo, sapos/criaturas do brejo e vagalumes tóxicos.
			_butterflies_mat.albedo_color = Color(0.60, 0.98, 0.30)
			_butterflies_mat.emission_enabled = true
			_butterflies_mat.emission = Color(0.52, 0.94, 0.24)
			_butterflies_mat.emission_energy_multiplier = 0.65
			_critters_mat.albedo_color = Color("#3e6928")
			_deer_mat.albedo_color = Color("#454f34")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#51783a")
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
			_deer_mat.emission_enabled = true
			_deer_mat.emission = Color(0.68, 0.32, 1.0)
			_deer_mat.emission_energy_multiplier = 0.55
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6f5aa3")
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
			_deer_mat.emission_enabled = true
			_deer_mat.emission = Color(1.0, 0.38, 0.06)
			_deer_mat.emission_energy_multiplier = 0.45
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#ff5c14")
				_fish_mat.emission_enabled = true
				_fish_mat.emission = Color(1.0, 0.40, 0.06)
				_fish_mat.emission_energy_multiplier = 1.75
		&"anao":
			_butterflies_mat.albedo_color = Color(0.85, 0.92, 1.0)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#d4d9e0")
			_deer_mat.albedo_color = Color("#b8bcc4")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#6cb5cc")
		_:
			_butterflies_mat.albedo_color = Color(1.0, 0.88, 0.38)
			_butterflies_mat.emission_enabled = false
			_butterflies_mat.emission_energy_multiplier = 0.0
			_critters_mat.albedo_color = Color("#b89a78")
			_deer_mat.albedo_color = Color("#8f5e3b")
			if _fish_mat != null:
				_fish_mat.albedo_color = Color("#5fd0d6")
	_retint_deer()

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

		var gh := world_map.get_height(pos.x, pos.y)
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
					ray_cd = 0.16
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

		gh = world_map.get_height(pos.x, pos.y)
		if gh < 2.2:
			node.visible = false
			continue
		node.visible = true

		var yaw := float(ag["yaw"])
		var fwd := Vector2(sin(yaw), cos(yaw))
		var h_front := world_map.get_height_fast(pos.x + fwd.x * 0.65, pos.y + fwd.y * 0.65)
		var h_back := world_map.get_height_fast(pos.x - fwd.x * 0.65, pos.y - fwd.y * 0.65)
		var slope_pitch := clampf(-atan2(h_front - h_back, 1.3), -0.45, 0.45)
		ag["pitch"] = lerpf(float(ag["pitch"]), slope_pitch, clampf(delta * 8.0, 0.0, 1.0))

		# O modelo do pack traz as animações: Idle, Walk, Gallop e Eating.
		_animate_deer(ag, moving, bool(ag["fleeing"]))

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
		Vector2(1900.0, -2300.0), Vector2(1900.0, -2520.0), Vector2(1500.0, -1900.0), Vector2(2400.0, -1850.0),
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
	if Vector2(tp.x, tp.z).distance_to(Vector2(1900.0, -2200.0)) > 1800.0:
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
