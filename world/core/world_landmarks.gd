class_name WorldLandmarks
extends Node3D
## Marcos continentais de Aethra:
## 1. Pontes de madeira/pedra automáticas onde estradas cruzam rios.
## 2. Cais neutro no Lago Central (Aethra) — ponto de encontro das 6 raças.
## 3. Pluma vulcânica ativa na cratera de Ragnar.
## 4. Waystones (pedras de teleporte rápido) nas 6 capitais.

var world_map: WorldMap
var _parts_cache: Dictionary = {}

func setup(p_map: WorldMap) -> void:
	world_map = p_map
	_build_bridges()
	_build_central_lake_dock()
	_build_volcano_plume()
	_build_capital_waystones()

## Constrói uma ponte sólida em cada cruzamento real entre estrada continental e rio.
func _build_bridges() -> void:
	var crossings := world_map.road_river_crossings()
	if crossings.is_empty():
		return
	var placements: Array = []
	var colliders: Array = []
	for c in crossings:
		var pos2: Vector2 = c["pos"]
		var rdir2: Vector2 = c["dir"]
		var river_w: float = float(c["width"])
		var water_y: float = float(c["water_level"])
		var dir := Vector3(rdir2.x, 0.0, rdir2.y).normalized()
		var side := Vector3(-dir.z, 0.0, dir.x)
		var rot := atan2(dir.x, dir.z)
		var rail_rot := atan2(-dir.z, dir.x)

		# Comprimento da ponte atravessa todo o leito + cabeceiras nas margens.
		var span := river_w + 18.0
		var half_span := span * 0.5
		var p_start := Vector3(pos2.x, 0.0, pos2.y) - dir * half_span
		var p_end := Vector3(pos2.x, 0.0, pos2.y) + dir * half_span
		var bank_y := maxf(
			world_map.get_height(p_start.x, p_start.z),
			world_map.get_height(p_end.x, p_end.z)
		)
		var deck_y := maxf(bank_y + 0.35, water_y + 2.2)

		var steps := maxi(ceili(span / 2.0), 4)
		for i in steps:
			var t := (float(i) + 0.5) / float(steps)
			var p := p_start.lerp(p_end, t)
			# Leve arco suave no centro da ponte (0,6 m de elevação).
			var arch := sin(t * PI) * 0.65
			var py := deck_y + arch
			# Tabuleiro largo de 4 m (2 faixas de Floor_WoodDark lado a lado).
			for lane in [-1.0, 1.0]:
				var lp: Vector3 = p + side * lane
				HouseFactory.place(placements, "Floor_WoodDark", Vector3(lp.x, py, lp.z), rot)
			# Guarda-corpos laterais em toda a extensão.
			for edge_s in [-1.95, 1.95]:
				var rp: Vector3 = p + side * edge_s
				HouseFactory.place_grounded(placements, "Prop_WoodenFence_Single",
					Vector3(rp.x, py, rp.z), rail_rot)
			# Pilares de apoio a cada 4 m descendo até o leito do rio.
			if i % 2 == 0:
				for pier_s in [-1.7, 1.7]:
					var pp: Vector3 = p + side * pier_s
					var bed := world_map.get_height(pp.x, pp.z)
					var pier_h := maxf(py - bed + 1.5, 3.0)
					HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
						Vector3(pp.x, py - pier_h, pp.z), rot, Vector3(1.2, pier_h / 3.0, 1.2))

		# Colisor transitável do tabuleiro da ponte + guarda-corpos.
		colliders.append({
			"pos": Vector3(pos2.x, deck_y + 0.15, pos2.y),
			"size": Vector3(4.2, 0.35, span + 2.0),
			"rot": rot,
		})
		for edge_s in [-2.0, 2.0]:
			var rail_c: Vector3 = Vector3(pos2.x, deck_y + 0.7, pos2.y) + side * edge_s
			colliders.append({
				"pos": rail_c,
				"size": Vector3(0.25, 0.9, span),
				"rot": rot,
			})

	var root := Node3D.new()
	root.name = "Pontes"
	add_child(root)
	_batch_static(root, placements)
	_build_colliders(root, colliders)

## Cais neutro na margem oeste do Lago Central de Aethra (ponto de encontro).
func _build_central_lake_dock() -> void:
	var lake: Dictionary = world_map.lake
	var center: Vector2 = lake["centro"]
	var rad: float = float(lake["raio"])
	var water_y: float = float(lake["nivel"])
	# Margem oeste onde chega a Estrada Real.
	var dock_origin := Vector3(center.x - rad - 10.0, water_y + 0.75, center.y)
	var placements: Array = []
	var colliders: Array = []

	# Píer de 28 m avançando sobre o lago (+X) com largura de 6 m (3 módulos).
	var pier_len := 28.0
	var pier_steps := int(pier_len / 2.0)
	for i in pier_steps:
		var x := dock_origin.x + float(i) * 2.0
		for iz in [-2.0, 0.0, 2.0]:
			var z: float = dock_origin.z + iz
			HouseFactory.place(placements, "Floor_WoodDark", Vector3(x, dock_origin.y, z), 0.0)
		if i % 3 == 0:
			for iz in [-2.7, 2.7]:
				var z: float = dock_origin.z + iz
				HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
					Vector3(x, dock_origin.y - 5.5, z), 0.0, Vector3(1.1, 2.0, 1.1))
		if i > 1 and i < pier_steps - 1:
			for iz in [-2.95, 2.95]:
				HouseFactory.place_grounded(placements, "Prop_WoodenFence_Single",
					Vector3(x, dock_origin.y, dock_origin.z + iz), 0.0)

	# Caixas e carroça no cais.
	HouseFactory.place_grounded(placements, "Prop_Crate",
		Vector3(dock_origin.x + 4.0, dock_origin.y + 0.02, dock_origin.z - 1.8), 0.3)
	HouseFactory.place_grounded(placements, "Prop_Crate",
		Vector3(dock_origin.x + 5.2, dock_origin.y + 0.02, dock_origin.z - 1.5), -0.2)

	colliders.append({
		"pos": Vector3(dock_origin.x + pier_len * 0.5 - 1.0, dock_origin.y - 0.1, dock_origin.z),
		"size": Vector3(pier_len + 2.0, 0.3, 6.2),
		"rot": 0.0,
	})

	var root := Node3D.new()
	root.name = "Cais_Lago_Aethra"
	add_child(root)
	_batch_static(root, placements)
	_build_colliders(root, colliders)

	# Lanterna guia na ponta do píer.
	var lantern := OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.85, 0.55)
	lantern.light_energy = 2.0
	lantern.omni_range = 24.0
	lantern.distance_fade_enabled = true
	lantern.distance_fade_begin = 95.0
	lantern.distance_fade_length = 30.0
	lantern.position = Vector3(dock_origin.x + pier_len - 2.0, dock_origin.y + 3.2, dock_origin.z)
	root.add_child(lantern)

## Pluma vulcânica visível de longe sobre a cratera dracônica.
func _build_volcano_plume() -> void:
	var vc := Vector2(3400.0, 2300.0)
	var vy := world_map.get_height(vc.x, vc.y)
	var root := Node3D.new()
	root.name = "Vulcao_Ragnar"
	root.position = Vector3(vc.x, vy + 4.0, vc.y)
	add_child(root)

	var p := GPUParticles3D.new()
	p.amount = maxi(18, int(60 * Graphics.particle_scale))
	p.lifetime = 8.0
	p.preprocess = 4.0
	p.visibility_aabb = AABB(Vector3(-120, -20, -120), Vector3(240, 280, 240))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = 45.0
	pm.emission_ring_inner_radius = 8.0
	pm.emission_ring_height = 6.0
	pm.direction = Vector3(0.12, 1.0, 0.05)
	pm.spread = 18.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 28.0
	pm.gravity = Vector3(2.0, 1.5, 0.5)
	pm.scale_min = 6.0
	pm.scale_max = 18.0
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.28, 0.16, 0.12, 0.45)
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.36, 0.08)
	sm.emission_energy_multiplier = 1.4
	quad.material = sm
	p.draw_pass_1 = quad
	root.add_child(p)

## Pedras de Viagem Rápida (Waystones) nas 6 capitais usando o VFX arcano do projeto.
func _build_capital_waystones() -> void:
	var root := Node3D.new()
	root.name = "Waystones"
	add_child(root)
	var orb_path := "res://addons/pd_arcane_vfx/effects/Energy_Orb.tscn"
	var has_orb := ResourceLoader.exists(orb_path)
	var placements: Array = []

	for def in SettlementData.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var pos2: Vector2 = def["pos"]
		# Posiciona a Waystone ao lado da praça central (livre de obstruções).
		var wx := pos2.x + 8.5
		var wz := pos2.y + 8.5
		var wy := world_map.get_height(wx, wz)
		HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Brick",
			Vector3(wx, wy - 0.15, wz), 0.0, Vector3(1.1, 0.95, 1.1))
		if has_orb:
			var orb: Node3D = load(orb_path).instantiate()
			orb.position = Vector3(wx, wy + 3.2, wz)
			orb.scale = Vector3(0.55, 0.55, 0.55)
			root.add_child(orb)
		var label := Label3D.new()
		label.text = "Waystone · " + String(def["nome"])
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 24
		label.pixel_size = 0.008
		label.outline_size = 5
		label.modulate = Color(0.75, 0.92, 1.0)
		label.position = Vector3(wx, wy + 4.1, wz)
		root.add_child(label)

	_batch_static(root, placements)

func _batch_static(root: Node3D, placements: Array) -> void:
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
		mmi.visibility_range_end = 580.0
		mmi.visibility_range_end_margin = 48.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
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

func _build_colliders(root: Node3D, colliders: Array) -> void:
	if colliders.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ColisaoMarcos"
	root.add_child(body)
	for c in colliders:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c["size"]
		shape.shape = box
		shape.position = c["pos"]
		shape.rotation.y = float(c.get("rot", 0.0))
		body.add_child(shape)
