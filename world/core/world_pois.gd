class_name WorldPOIStreamer
extends Node3D
## Dá vida ao mundo aberto fora das cidades com streaming otimizado por distância:
## - Acampamentos de viajantes com fogueiras animadas e carroças
## - Torres de vigia em ruínas em colinas estratégicas
## - Santuários antigos com efeitos arcanos 3D
## - 4 Covis de Monstros Antigos (chefes mundiais com drop lendário 60%)
## - Postes de lanterna ao longo das 6 estradas continentais
## - Bando leve de pássaros planando no céu (1 único MultiMesh = 1 draw call)

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")

var world_map: WorldMap
var target: Node3D
var load_radius := 500.0
var unload_radius := 640.0
var max_active := 8

var _pois: Array[Dictionary] = []
var _active: Dictionary = {}   # id -> Node3D
var _parts_cache: Dictionary = {}
var _check_t := 0.0

## Bando de pássaros em 1 único MultiMeshInstance3D.
var _birds_mmi: MultiMeshInstance3D
var _birds_data: Array[Dictionary] = []
var _bird_time := 0.0

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	_build_poi_catalog()
	_build_road_lantern_pois()
	_build_sky_birds()

func _build_poi_catalog() -> void:
	# 6 Acampamentos de viajantes ao longo das estradas continentais.
	_add_poi("camp_real_1", "acampamento", Vector2(-2850, 820), &"humano", "Acampamento da Estrada Real")
	_add_poi("camp_real_2", "acampamento", Vector2(-1480, 20), &"humano", "Pouso dos Mercadores")
	_add_poi("camp_sul_1", "acampamento", Vector2(-1250, 1590), &"humano", "Parada da Fronteira Sul")
	_add_poi("camp_elfo_1", "acampamento", Vector2(-340, -1350), &"elfo", "Acampamento dos Batedores")
	_add_poi("camp_anao_1", "acampamento", Vector2(1180, -1120), &"anao", "Posto da Caravana Anã")
	_add_poi("camp_cinza_1", "acampamento", Vector2(1380, 1460), &"draconiano", "Refúgio das Cinzas")

	# 6 Torres de vigia / ruínas em colinas estratégicas com patrulhas.
	_add_poi("ruin_humano_1", "torre_ruina", Vector2(-2150, 950), &"humano", "Torre do Mirante")
	_add_poi("ruin_humano_2", "torre_ruina", Vector2(-2050, 1780), &"humano", "Atalaia do Sul")
	_add_poi("ruin_orc_1", "torre_ruina", Vector2(-2250, -920), &"orc", "Ruína do Brejo")
	_add_poi("ruin_elfo_1", "torre_ruina", Vector2(-1180, -1720), &"elfo", "Torre Musgosa")
	_add_poi("ruin_anao_1", "torre_ruina", Vector2(2180, -1480), &"anao", "Bastião da Serra")
	_add_poi("ruin_sombrio_1", "torre_ruina", Vector2(2980, -760), &"sombrio", "Torre do Crepúsculo")

	# 6 Santuários antigos com efeitos arcanos 3D.
	_add_poi("shrine_lago_n", "santuario", Vector2(30, -640), &"elfo", "Santuário das Águas")
	_add_poi("shrine_humano", "santuario", Vector2(-3580, 820), &"humano", "Altar da Alvorada")
	_add_poi("shrine_elfo", "santuario", Vector2(-220, -2520), &"elfo", "Círculo da Árvore-Mãe")
	_add_poi("shrine_anao", "santuario", Vector2(1280, -2420), &"anao", "Pedra Rúnica Antiga")
	_add_poi("shrine_sombrio", "santuario", Vector2(3620, -680), &"sombrio", "Obelisco do Véu")
	_add_poi("shrine_draco", "santuario", Vector2(2520, 1380), &"draconiano", "Altar da Chama")

	# 4 Covis de Monstros Antigos (World Bosses ligados a RewardService.ANCIENT_MONSTERS).
	_pois.append({
		"id": "boss_1", "tipo": "boss_antigo", "pos": Vector2(2850, 2080), "raca": &"draconiano",
		"nome": "Guardião das Cinzas", "ancient_id": "monstro_antigo_1",
		"species": "Imp", "variant": 3, "level": 30, "scale": 1.85, "xp": 350,
	})
	_pois.append({
		"id": "boss_2", "tipo": "boss_antigo", "pos": Vector2(3620, -1720), "raca": &"sombrio",
		"nome": "Senhor do Véu", "ancient_id": "monstro_antigo_2",
		"species": "Imp", "variant": 1, "level": 28, "scale": 1.85, "xp": 320,
	})
	_pois.append({
		"id": "boss_3", "tipo": "boss_antigo", "pos": Vector2(1420, -2520), "raca": &"anao",
		"nome": "Titã da Serra", "ancient_id": "monstro_antigo_3",
		"species": "Puglin", "variant": 3, "level": 26, "scale": 1.95, "xp": 290,
	})
	_pois.append({
		"id": "boss_4", "tipo": "boss_antigo", "pos": Vector2(-3520, -1480), "raca": &"orc",
		"nome": "Devastador do Pântano", "ancient_id": "monstro_antigo_4",
		"species": "Puglin", "variant": 2, "level": 24, "scale": 1.95, "xp": 260,
	})

func _add_poi(id: String, tipo: String, pos: Vector2, raca: StringName, nome: String) -> void:
	_pois.append({"id": id, "tipo": tipo, "pos": pos, "raca": raca, "nome": nome})

## Agrupa postes de lanterna ao longo das 6 estradas em lotes regionais para streaming leve.
func _build_road_lantern_pois() -> void:
	var idx := 0
	for road in world_map.roads:
		var pts: PackedVector2Array = road["pontos"]
		var batch_pts: Array[Dictionary] = []
		var accum := 0.0
		var next_lamp := 180.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var seg_len := a.distance_to(b)
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			var d := 0.0
			while accum + d < next_lamp and d < seg_len:
				d = minf(next_lamp - accum, seg_len)
				if accum + d >= next_lamp - 0.1:
					var p := a + dir * d + side * 4.8
					if not world_map.is_in_settlement(p.x, p.y) and world_map.get_height(p.x, p.y) > 2.5:
						batch_pts.append({"pos": p})
					next_lamp += 230.0
			accum += seg_len
		# Quebra cada estrada em blocos de 4 lanternas para streaming local.
		var chunk_i := 0
		while chunk_i < batch_pts.size():
			var slice: Array = []
			var avg := Vector2.ZERO
			var end_i := mini(chunk_i + 4, batch_pts.size())
			for k in range(chunk_i, end_i):
				var bp: Vector2 = batch_pts[k]["pos"]
				slice.append(bp)
				avg += bp
			avg /= float(maxi(slice.size(), 1))
			_pois.append({
				"id": "lamps_%d" % idx, "tipo": "lanternas", "pos": avg,
				"raca": &"humano", "nome": "Estrada", "lamps": slice,
			})
			idx += 1
			chunk_i = end_i

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_update_birds(delta)
	_check_t += delta
	if _check_t < 0.45:
		return
	_check_t = 0.0
	var tp := Vector2(target.global_position.x, target.global_position.z)
	for poi in _pois:
		var id: String = String(poi["id"])
		var p: Vector2 = poi["pos"]
		var d := tp.distance_to(p)
		if d < load_radius and not _active.has(id):
			_spawn_poi(poi)
		elif d > unload_radius and _active.has(id):
			_despawn_poi(id)
	_trim_active(tp)

func _trim_active(tp: Vector2) -> void:
	while _active.size() > max_active:
		var far_id := ""
		var far_d := -1.0
		for id in _active:
			var n: Node3D = _active[id]
			var d := Vector2(n.global_position.x, n.global_position.z).distance_to(tp)
			if d > far_d:
				far_d = d
				far_id = id
		if far_id == "":
			break
		_despawn_poi(far_id)

func _despawn_poi(id: String) -> void:
	var n: Node3D = _active.get(id)
	if n != null and is_instance_valid(n):
		n.queue_free()
	_active.erase(id)

func _spawn_poi(poi: Dictionary) -> void:
	var p2: Vector2 = poi["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	if gh < 2.2 and String(poi["tipo"]) != "lanternas":
		return
	var root := Node3D.new()
	root.name = "POI_" + String(poi["id"])
	root.position = Vector3(p2.x, gh, p2.y)
	add_child(root)

	var placements: Array = []
	var colliders: Array = []
	var gfn := func(x: float, z: float) -> float:
		return world_map.get_height(root.position.x + x, root.position.z + z) - root.position.y

	var tipo: String = String(poi["tipo"])
	match tipo:
		"acampamento":
			_build_camp(root, placements, colliders, gfn, poi)
		"torre_ruina":
			_build_ruin_tower(root, placements, colliders, gfn, poi)
		"santuario":
			_build_shrine(root, placements, colliders, gfn, poi)
		"boss_antigo":
			_build_ancient_lair(root, placements, colliders, gfn, poi)
		"lanternas":
			_build_lantern_group(root, placements, poi["lamps"])

	_batch(root, placements)
	_add_colliders(root, colliders)
	_active[String(poi["id"])] = root

# --- Construtores de cada tipo de POI -----------------------------------------

func _build_camp(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Carroça, caixas, cerca e fogueira quente ao lado da estrada.
	var g0: float = float(gfn.call(0.0, 0.0))
	_campfire(root, Vector3(0.0, g0, 0.0), Color(1.0, 0.55, 0.18))
	HouseFactory.place_grounded(out, "Prop_Wagon", Vector3(4.2, float(gfn.call(4.2, -2.5)), -2.5), 0.7)
	cols.append({"pos": Vector3(4.2, float(gfn.call(4.2, -2.5)) + 0.75, -2.5), "size": Vector3(2.0, 1.5, 3.8), "rot": 0.7})
	for off in [Vector2(-3.0, 2.2), Vector2(-4.1, 1.6), Vector2(2.6, 3.2)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x * 0.4)
		cols.append({"pos": Vector3(off.x, gy + 0.55, off.y), "size": Vector3(1.1, 1.1, 1.1), "rot": off.x * 0.4})
	HouseFactory.build_fence(out, Vector3(-5.5, 0.0, -4.5), Vector3(1.5, 0.0, -5.5), cols, gfn)
	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 3.2, 0.0), Color(1.0, 0.92, 0.72))

func _build_ruin_tower(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	var raca: StringName = poi["raca"]
	var style := "sombrio" if raca == &"sombrio" else ("rustico" if raca == &"orc" else "medieval")
	HouseFactory._tower(out, Vector3.ZERO, style, gfn, 2, cols, 0.35)
	for off in [Vector2(4.2, 2.0), Vector2(-3.8, 3.1)]:
		var gy: float = float(gfn.call(off.x, off.y))
		HouseFactory.place_grounded(out, "Prop_Crate", Vector3(off.x, gy, off.y), off.x)
	_campfire(root, Vector3(0.0, float(gfn.call(0.0, 4.8)), 4.8), Color(1.0, 0.62, 0.25))
	# Patrulha de 2 monstros guardando a torre em ruínas.
	var species := "Imp" if (raca == &"elfo" or raca == &"sombrio" or raca == &"draconiano") else "Puglin"
	var variant := 3 if raca == &"anao" else (2 if (raca == &"orc" or raca == &"elfo") else 1)
	var lv := 6 if raca == &"humano" else (10 if raca == &"orc" else (14 if raca == &"elfo" else 18))
	for i in 2:
		var a := float(i) * PI + 0.5
		var mx := cos(a) * 8.5
		var mz := sin(a) * 8.5
		var m := WorldMonsterScript.new()
		m.position = Vector3(mx, float(gfn.call(mx, mz)) + 0.3, mz)
		m.setup_monster(species, "Guarda da Ruína", variant, lv, world_map, 45 + lv * 3)
		root.add_child(m)

func _build_shrine(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Círculo de 6 monólitos de pedra + efeito arcano no centro.
	for i in 6:
		var a := TAU * float(i) / 6.0
		var sx := cos(a) * 6.0
		var sz := sin(a) * 6.0
		var gy: float = float(gfn.call(sx, sz))
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.3, sz), a, Vector3(1.15, 1.25, 1.15))
		cols.append({"pos": Vector3(sx, gy + 1.8, sz), "size": Vector3(0.95, 3.6, 0.95), "rot": a})
	var g0: float = float(gfn.call(0.0, 0.0))
	var raca: StringName = poi["raca"]
	var vfx_path := "res://assets/packs/efeitos/healing/effects/Shield_Verdant.tscn" if raca == &"elfo" \
		else ("res://assets/packs/efeitos/buff_shield/effects/AttackUp_Ember.tscn" if raca == &"draconiano" \
		else "res://addons/pd_arcane_vfx/effects/Arcane_Sparkles.tscn")
	if ResourceLoader.exists(vfx_path):
		var fx: Node3D = load(vfx_path).instantiate()
		fx.position = Vector3(0.0, g0 + 0.4, 0.0)
		root.add_child(fx)
	var col := Color(0.45, 0.95, 0.80) if raca == &"elfo" else (Color(0.75, 0.42, 1.0) if raca == &"sombrio" else Color(1.0, 0.78, 0.42))
	_make_light(root, Vector3(0.0, g0 + 2.5, 0.0), col, 1.8, 18.0)
	_poi_label(root, String(poi["nome"]), Vector3(0.0, g0 + 4.0, 0.0), col.lightened(0.25))

func _build_ancient_lair(root: Node3D, out: Array, cols: Array, gfn: Callable, poi: Dictionary) -> void:
	# Arena circular de 8 monólitos + selo arcano + Monstro Antigo gigante.
	for i in 8:
		var a := TAU * float(i) / 8.0
		var sx := cos(a) * 11.0
		var sz := sin(a) * 11.0
		var gy: float = float(gfn.call(sx, sz))
		HouseFactory.place_scaled_xyz(out, "Corner_ExteriorWide_Brick",
			Vector3(sx, gy - 0.4, sz), a, Vector3(1.35, 1.65, 1.35))
		cols.append({"pos": Vector3(sx, gy + 2.4, sz), "size": Vector3(1.1, 4.8, 1.1), "rot": a})
	var g0: float = float(gfn.call(0.0, 0.0))
	var circle_path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if ResourceLoader.exists(circle_path):
		var mc: Node3D = load(circle_path).instantiate()
		mc.position = Vector3(0.0, g0 + 0.18, 0.0)
		mc.scale = Vector3(3.2, 1.0, 3.2)
		root.add_child(mc)
	_make_light(root, Vector3(0.0, g0 + 3.5, 0.0), Color(1.0, 0.42, 0.18), 2.2, 24.0)
	var boss := WorldMonsterScript.new()
	boss.position = Vector3(0.0, g0 + 0.4, 0.0)
	boss.setup_monster(
		String(poi["species"]), String(poi["nome"]), int(poi["variant"]),
		int(poi["level"]), world_map, int(poi["xp"]), float(poi["scale"]), String(poi["ancient_id"])
	)
	root.add_child(boss)

func _build_lantern_group(root: Node3D, out: Array, lamps: Array) -> void:
	for lp in lamps:
		var p2: Vector2 = lp
		var lx := p2.x - root.position.x
		var lz := p2.y - root.position.z
		var ly := world_map.get_height(p2.x, p2.y) - root.position.y
		HouseFactory.place_scaled_xyz(out, "Corner_Exterior_Wood",
			Vector3(lx, ly - 0.25, lz), 0.0, Vector3(0.7, 0.95, 0.7))
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.32
		orb.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.88, 0.58)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.82, 0.45)
		mat.emission_energy_multiplier = 2.8
		orb.material_override = mat
		orb.position = Vector3(lx, ly + 2.68, lz)
		orb.visibility_range_end = 220.0
		root.add_child(orb)
		_make_light(root, Vector3(lx, ly + 2.8, lz), Color(1.0, 0.82, 0.48), 1.15, 13.0)

func _campfire(root: Node3D, pos: Vector3, color: Color) -> void:
	var core := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.32
	sp.height = 0.42
	core.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	core.material_override = mat
	core.position = pos + Vector3(0.0, 0.22, 0.0)
	root.add_child(core)
	_make_light(root, pos + Vector3(0.0, 1.1, 0.0), color, 1.8, 16.0)

func _make_light(root: Node3D, pos: Vector3, col: Color, energy: float, rng_m: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.shadow_enabled = false
	# Otimização Forward+: desliga luzes distantes suavemente antes de gastar shader.
	l.distance_fade_enabled = true
	l.distance_fade_begin = 75.0
	l.distance_fade_length = 25.0
	l.position = pos
	root.add_child(l)

func _poi_label(root: Node3D, text: String, pos: Vector3, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 24
	l.pixel_size = 0.008
	l.outline_size = 5
	l.modulate = col
	l.position = pos
	l.visibility_range_end = 55.0
	root.add_child(l)

# --- Bando de pássaros planando no céu (1 draw call) --------------------------

func _build_sky_birds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Silhueta estilizada em V de 2 asas (4 triângulos dupla-face).
	var verts := [
		Vector3(0.0, 0.0, 0.35), Vector3(-1.1, 0.22, -0.15), Vector3(0.0, 0.0, -0.30),
		Vector3(0.0, 0.0, 0.35), Vector3(0.0, 0.0, -0.30), Vector3(1.1, 0.22, -0.15),
	]
	for v in verts:
		st.add_vertex(v)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.15, 0.19)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)

	var count := 18
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	_birds_mmi = MultiMeshInstance3D.new()
	_birds_mmi.name = "PassarosCeu"
	_birds_mmi.multimesh = mm
	_birds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_birds_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_birds_mmi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in count:
		_birds_data.append({
			"radius": rng.randf_range(35.0, 115.0),
			"height": rng.randf_range(28.0, 62.0),
			"speed": rng.randf_range(0.14, 0.28) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf() * TAU,
			"scale": rng.randf_range(0.75, 1.35),
		})

func _update_birds(delta: float) -> void:
	if _birds_mmi == null or target == null:
		return
	_bird_time += delta
	var center := target.global_position
	var mm := _birds_mmi.multimesh
	for i in _birds_data.size():
		var b: Dictionary = _birds_data[i]
		var r: float = float(b["radius"])
		var spd: float = float(b["speed"])
		var a: float = float(b["phase"]) + _bird_time * spd
		var bx := center.x + cos(a) * r
		var bz := center.z + sin(a) * r
		var by := center.y + float(b["height"]) + sin(_bird_time * 1.4 + float(i)) * 2.2
		var dir_x := -sin(a) * signf(spd)
		var dir_z := cos(a) * signf(spd)
		var yaw := atan2(dir_x, dir_z)
		var flap := 0.8 + 0.35 * sin(_bird_time * 6.5 + float(i) * 1.7)
		var s: float = float(b["scale"])
		var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s * flap, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(bx, by, bz)))

# --- MultiMesh e colisão locais -----------------------------------------------

func _batch(root: Node3D, placements: Array) -> void:
	var groups: Dictionary = {}
	for p in placements:
		var path: String = p["path"]
		var xf: Transform3D = p["xf"]
		var parts := _piece_parts(path)
		for part in parts:
			var key: String = path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			groups[key]["xfs"].append(xf * (part["xf"] as Transform3D))
	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = 460.0
		root.add_child(mmi)

func _piece_parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var parts: Array = []
	var scene := AssetLoader.load_scene(path)
	if scene != null:
		var inst := scene.instantiate()
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		inst.free()
	_parts_cache[path] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		parts.append({"mesh": (node as MeshInstance3D).mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

func _add_colliders(root: Node3D, colliders: Array) -> void:
	if colliders.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoPOI"
	root.add_child(body)
	for c in colliders:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c["size"]
		shape.shape = box
		shape.position = c["pos"]
		shape.rotation.y = float(c.get("rot", 0.0))
		body.add_child(shape)
