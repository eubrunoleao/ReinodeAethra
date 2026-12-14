class_name WorldLandmarks
extends Node3D
## Marcos continentais de Aethra:
## 1. 11 Pontes destrutíveis de madeira/pedra conectando todos os 6 reinos sobre cânions e rios.
## 2. Cais neutro no Lago Central (Aethra) — ponto de encontro das 6 raças.
## 3. Vulcão de Ragnar: caldeira de lava ativa, pluma de cinzas/brasas, 8 gêiseres de fogo e 6 wyverns de fogo.
## 4. Yggdrasil: Árvore-Mundo colossal (~102 m) no centro de Elysiania (Reino dos Elfos).
## 5. Abóbada do Monte Eldros: caverna monumental na montanha + Portão Sul da cidade subterrânea dos Anões.
## 6. 10 Poços Tóxicos borbulhantes visíveis no Pântano Orc.
## 7. 8 Monólitos de Fenda Violeta espalhados pela Floresta Morta Sombria.
## 8. Waystones (pedras de teleporte rápido) nas 6 capitais.

const DestructibleBridgeScript := preload("res://world/core/destructible_bridge.gd")

signal bridge_event(message: String)
signal bridge_state_changed(bridge_id: String, broken: bool)

var world_map: WorldMap
var magma_material: Material
var viewer: Node3D
var bridges: Array = []
var ferry_stops: Array[Dictionary] = []
var _parts_cache: Dictionary = {}
var _wyvern_mmi: MultiMeshInstance3D
var _wyverns: Array[Dictionary] = []
var _boat_mmi: MultiMeshInstance3D
var _boats: Array[Dictionary] = []
var _distance_emitters: Array[Dictionary] = []
var _cull_timer: float = 0.0
var _time := 0.0

func setup(p_map: WorldMap, p_magma_mat: Material = null, p_viewer: Node3D = null) -> void:
	world_map = p_map
	magma_material = p_magma_mat
	viewer = p_viewer
	_build_bridges()
	_build_central_lake_dock()
	_build_central_lake_island()
	_build_lake_boats()
	_build_draconic_volcano_features()
	_build_yggdrasil()
	_build_eldros_mountain_vault()
	_build_orc_toxic_bogs()
	_build_shadow_monoliths()
	_build_capital_waystones()

func _process(delta: float) -> void:
	_time += delta
	if _wyvern_mmi != null and not _wyverns.is_empty():
		var mm := _wyvern_mmi.multimesh
		for i in _wyverns.size():
			var w: Dictionary = _wyverns[i]
			var ang: float = float(w["phase"]) + _time * float(w["speed"])
			var rad: float = float(w["radius"])
			var ctr: Vector3 = w["center"]
			var bob := sin(_time * 1.4 + float(w["phase"])) * 7.5
			var px := ctr.x + cos(ang) * rad
			var pz := ctr.z + sin(ang) * rad
			var py := ctr.y + bob
			# Tangente do voo circular para orientar o bico do wyvern à frente.
			var tx := -sin(ang) * float(w["dir"])
			var tz := cos(ang) * float(w["dir"])
			var yaw := atan2(tx, tz)
			var bank := 0.34 * float(w["dir"])
			var flap := 1.0 + sin(_time * 4.8 + float(w["phase"]) * 2.0) * 0.14
			var s: float = float(w["scale"])
			var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, bank)).scaled_local(
				Vector3(s * flap, s, s))
			mm.set_instance_transform(i, Transform3D(b, Vector3(px, py, pz)))

	# Barcos à vela deslizando suavemente pelo Lago Central (pausa se o jogador estiver longe).
	if _boat_mmi != null and not _boats.is_empty():
		var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
		var near_lake := viewer == null or Vector2(viewer.global_position.x, viewer.global_position.z).distance_to(lake_c) < 1350.0
		if near_lake:
			var bmm := _boat_mmi.multimesh
			var water_y: float = float(world_map.lake.get("nivel", 2.0))
			for i in _boats.size():
				var bt: Dictionary = _boats[i]
				var ang: float = float(bt["phase"]) + _time * float(bt["speed"]) * float(bt["dir"])
				var rx: float = float(bt["rx"])
				var rz: float = float(bt["rz"])
				var px := lake_c.x + cos(ang) * rx
				var pz := lake_c.y + sin(ang) * rz
				var tx := -sin(ang) * rx * float(bt["dir"])
				var tz := cos(ang) * rz * float(bt["dir"])
				var yaw := atan2(tx, tz)
				var bob := sin(_time * 1.9 + float(bt["phase"]) * 2.3) * 0.16
				var roll := sin(_time * 1.5 + float(bt["phase"])) * 0.06
				var pitch := cos(_time * 1.2 + float(bt["phase"])) * 0.04
				var s: float = float(bt["scale"])
				var basis := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)).scaled_local(Vector3(s, s, s))
				bmm.set_instance_transform(i, Transform3D(basis, Vector3(px, water_y + 0.05 + bob, pz)))

	# Culling por distância das partículas pesadas dos marcos (poupa GPU fora da região).
	if viewer != null and not _distance_emitters.is_empty():
		_cull_timer += delta
		if _cull_timer >= 0.60:
			_cull_timer = 0.0
			var vp := viewer.global_position
			for item in _distance_emitters:
				var em: GPUParticles3D = item["node"]
				if is_instance_valid(em):
					var max_r: float = float(item["range"])
					var should_emit := em.global_position.distance_squared_to(vp) <= max_r * max_r
					if em.emitting != should_emit:
						em.emitting = should_emit

## Constrói uma ponte destrutível em cada cruzamento continental sobre rios e cânions.
func _build_bridges() -> void:
	var crossings := world_map.continental_bridges()
	if crossings.is_empty():
		return
	var root := Node3D.new()
	root.name = "Pontes"
	add_child(root)
	for c in crossings:
		var br := DestructibleBridgeScript.new()
		root.add_child(br)
		br.setup(world_map, c)
		var bid: String = br.bridge_id
		br.bridge_destroyed.connect(func(bname: String):
			bridge_event.emit("A %s desabou!" % bname)
			bridge_state_changed.emit(bid, true))
		br.bridge_rebuilt.connect(func(bname: String):
			bridge_event.emit("A %s foi reconstruída." % bname)
			bridge_state_changed.emit(bid, false))
		bridges.append(br)

## 4 Cais neutros ao redor do Lago Central de Aethra (Oeste, Norte, Leste e Sul).
func _build_central_lake_dock() -> void:
	var lake: Dictionary = world_map.lake
	var center: Vector2 = lake["centro"]
	var water_y: float = float(lake["nivel"])
	var placements: Array = []
	var colliders: Array = []
	var root := Node3D.new()
	root.name = "Cais_Lago_Aethra"
	add_child(root)

	var dock_specs := [
		{"id": "cais_oeste", "nome": "Cais Oeste", "regiao": "Estrada Real · Asmeridios", "dir": Vector2(-1.0, 0.0), "color": Color(1.0, 0.85, 0.55)},
		{"id": "cais_norte", "nome": "Cais Norte", "regiao": "Via Élfica · Elysiania",   "dir": Vector2(0.0, -1.0), "color": Color(0.45, 0.96, 0.82)},
		{"id": "cais_leste", "nome": "Cais Leste", "regiao": "Cordilheira · Eldros",     "dir": Vector2(1.0, 0.0),  "color": Color(1.0, 0.72, 0.35)},
		{"id": "cais_sul",   "nome": "Cais Sul",   "regiao": "Cinzas · Forte de Ragnar", "dir": Vector2(0.70, 0.71).normalized(), "color": Color(1.0, 0.52, 0.24)},
	]

	for spec in dock_specs:
		var out_dir: Vector2 = spec["dir"]
		var in_dir := -out_dir
		var fwd3 := Vector3(in_dir.x, 0.0, in_dir.y).normalized()
		var side3 := Vector3(-fwd3.z, 0.0, fwd3.x)
		var rot := atan2(fwd3.x, fwd3.z)
		var rail_rot := atan2(-fwd3.z, fwd3.x)

		# Localiza a margem orgânica real andando do lago para fora até achar solo firme.
		var shore_r := float(lake["raio"]) * 0.85
		while shore_r < float(lake["raio"]) * 1.35:
			var sp := center + out_dir * shore_r
			if world_map.get_height_fast(sp.x, sp.y) >= water_y + 0.55:
				break
			shore_r += 4.0
		var dock_start2 := center + out_dir * (shore_r + 4.0)
		var dock_y := water_y + 0.78
		var dock_origin := Vector3(dock_start2.x, dock_y, dock_start2.y)

		var pier_len := 26.0
		var pier_steps := int(pier_len / 2.0)
		for i in pier_steps:
			var base_p := dock_origin + fwd3 * (float(i) * 2.0)
			for lane in [-2.0, 0.0, 2.0]:
				var wp: Vector3 = base_p + side3 * lane
				HouseFactory.place(placements, "Floor_WoodDark", wp, rot)
			if i % 3 == 0:
				for edge_s in [-2.7, 2.7]:
					var pp: Vector3 = base_p + side3 * edge_s
					HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
						Vector3(pp.x, dock_y - 5.5, pp.z), rot, Vector3(1.1, 2.0, 1.1))
			if i > 1 and i < pier_steps - 1:
				for edge_s in [-2.95, 2.95]:
					var rp: Vector3 = base_p + side3 * edge_s
					HouseFactory.place_grounded(placements, "Prop_WoodenFence_Single", rp, rail_rot)

		HouseFactory.place_grounded(placements, "Prop_Crate",
			dock_origin + fwd3 * 4.0 - side3 * 1.8 + Vector3(0, 0.02, 0), rot + 0.3)
		HouseFactory.place_grounded(placements, "Prop_Crate",
			dock_origin + fwd3 * 5.2 - side3 * 1.5 + Vector3(0, 0.02, 0), rot - 0.2)

		colliders.append({
			"pos": dock_origin + fwd3 * (pier_len * 0.5 - 1.0) + Vector3(0, -0.1, 0),
			"size": Vector3(6.2, 0.3, pier_len + 2.0),
			"rot": rot,
		})

		var tip := dock_origin + fwd3 * (pier_len - 2.0) + Vector3(0, 3.2, 0)
		var lantern := OmniLight3D.new()
		lantern.light_color = spec["color"] as Color
		lantern.light_energy = 2.0
		lantern.omni_range = 24.0
		lantern.distance_fade_enabled = true
		lantern.distance_fade_begin = 95.0
		lantern.distance_fade_length = 30.0
		lantern.position = tip
		lantern.set_meta("base_energy", 2.2)
		lantern.set_meta("day_ratio", 0.05)
		lantern.set_meta("flicker", 0.05)
		lantern.add_to_group("night_light")
		root.add_child(lantern)

		var dock_board := dock_origin + fwd3 * (pier_len - 5.0)
		ferry_stops.append({
			"id": String(spec["id"]),
			"nome": String(spec["nome"]),
			"regiao": String(spec["regiao"]),
			"pos": Vector3(dock_board.x, dock_y + 0.15, dock_board.z),
			"color": spec["color"] as Color,
		})
		var dlbl := Label3D.new()
		dlbl.text = "⚓ %s · Balsa [E]" % String(spec["nome"])
		dlbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		dlbl.font_size = 22
		dlbl.pixel_size = 0.008
		dlbl.outline_size = 5
		dlbl.modulate = (spec["color"] as Color).lightened(0.25)
		dlbl.position = tip + Vector3(0.0, 0.85, 0.0)
		dlbl.visibility_range_end = 55.0
		root.add_child(dlbl)

	_batch_static(root, placements)
	_build_colliders(root, colliders)

## Ilha Central de Aethra: Santuário da Convergência (ponto neutro visível de todas as margens).
func _build_central_lake_island() -> void:
	var lake: Dictionary = world_map.lake
	var center: Vector2 = lake["centro"]
	var water_y: float = float(lake["nivel"])
	var gy := world_map.get_height(center.x, center.y)
	var root := Node3D.new()
	root.name = "Ilha_Convergencia_Aethra"
	root.position = Vector3(center.x, gy, center.y)
	add_child(root)

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#8f959e")
	stone_mat.roughness = 0.85

	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.55, 0.94, 1.0)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.38, 0.88, 1.0)
	crystal_mat.emission_energy_multiplier = 2.6
	crystal_mat.roughness = 0.18

	# Base octogonal em dois degraus no topo da ilha.
	for step_i in 2:
		var dais := CylinderMesh.new()
		dais.top_radius = 12.0 - float(step_i) * 3.4
		dais.bottom_radius = 13.0 - float(step_i) * 3.2
		dais.height = 0.85
		dais.radial_segments = 8
		var dmi := MeshInstance3D.new()
		dmi.mesh = dais
		dmi.material_override = stone_mat
		dmi.position.y = 0.4 + float(step_i) * 0.8
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(dmi)

	# Obelisco de Cristal da Convergência (24 m de altura, visível de todo o lago).
	var spire := CylinderMesh.new()
	spire.top_radius = 0.15
	spire.bottom_radius = 2.4
	spire.height = 24.0
	spire.radial_segments = 6
	var smi := MeshInstance3D.new()
	smi.mesh = spire
	smi.material_override = crystal_mat
	smi.position.y = 13.5
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	smi.visibility_range_end = 1600.0
	root.add_child(smi)

	var orb_path := "res://addons/pd_arcane_vfx/effects/Energy_Orb.tscn"
	if ResourceLoader.exists(orb_path):
		var orb: Node3D = load(orb_path).instantiate()
		orb.position.y = 27.0
		orb.scale = Vector3(1.15, 1.15, 1.15)
		root.add_child(orb)

	var beacon := OmniLight3D.new()
	beacon.light_color = Color(0.55, 0.94, 1.0)
	beacon.light_energy = 3.2
	beacon.omni_range = 42.0
	beacon.shadow_enabled = false
	beacon.distance_fade_enabled = true
	beacon.distance_fade_begin = 140.0
	beacon.distance_fade_length = 45.0
	beacon.position.y = 16.0
	root.add_child(beacon)

	# 6 Pilares-braseiros representando os 6 reinos ao redor do altar.
	var race_colors := [
		Color(1.0, 0.86, 0.42), Color(0.38, 1.0, 0.72), Color(0.66, 0.82, 1.0),
		Color(0.56, 0.94, 0.34), Color(1.0, 0.46, 0.14), Color(0.76, 0.42, 1.0),
	]
	var col_list: Array = [
		{"pos": Vector3(center.x, gy + 12.0, center.y), "size": Vector3(4.6, 24.0, 4.6), "rot": 0.0},
	]
	for i in 6:
		var a := TAU * float(i) / 6.0
		var px := cos(a) * 16.5
		var pz := sin(a) * 16.5
		var pil := CylinderMesh.new()
		pil.top_radius = 0.72; pil.bottom_radius = 0.95; pil.height = 5.4; pil.radial_segments = 6
		var pmi := MeshInstance3D.new()
		pmi.mesh = pil
		pmi.material_override = stone_mat
		pmi.position = Vector3(px, 2.5, pz)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(pmi)

		var gem := SphereMesh.new()
		gem.radius = 0.52; gem.height = 1.04; gem.radial_segments = 8; gem.rings = 4
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = race_colors[i]
		gmat.emission_enabled = true
		gmat.emission = race_colors[i]
		gmat.emission_energy_multiplier = 2.8
		var gmi := MeshInstance3D.new()
		gmi.mesh = gem
		gmi.material_override = gmat
		gmi.position = Vector3(px, 5.75, pz)
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(gmi)

		col_list.append({
			"pos": Vector3(center.x + px, gy + 2.5, center.y + pz),
			"size": Vector3(1.8, 5.4, 1.8), "rot": a,
		})

	# Pequeno píer de desembarque na margem oeste da Ilha Central.
	var placements: Array = []
	var pier_y := water_y + 0.65
	var pier_start_x := center.x - 52.0
	for k in 9:
		var wx := pier_start_x - float(k) * 2.0
		for iz in [-1.5, 0.5]:
			HouseFactory.place(placements, "Floor_WoodDark", Vector3(wx, pier_y, center.y + iz), 0.0)
	col_list.append({
		"pos": Vector3(pier_start_x - 8.0, pier_y - 0.1, center.y - 0.5),
		"size": Vector3(18.0, 0.3, 4.2), "rot": 0.0,
	})
	var pier_root := Node3D.new()
	pier_root.name = "PierIlhaCentral"
	add_child(pier_root)
	_batch_static(pier_root, placements)
	_build_colliders(pier_root, col_list)

	ferry_stops.append({
		"id": "ilha_central",
		"nome": "Ilha de Aethra",
		"regiao": "Santuário da Convergência",
		"pos": Vector3(pier_start_x - 10.0, pier_y + 0.15, center.y - 0.5),
		"color": Color(0.55, 0.96, 1.0),
	})
	var plbl := Label3D.new()
	plbl.text = "⚓ Ilha de Aethra · Balsa [E]"
	plbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plbl.font_size = 22
	plbl.pixel_size = 0.008
	plbl.outline_size = 5
	plbl.modulate = Color(0.74, 0.96, 1.0)
	plbl.position = Vector3(pier_start_x - 14.0, pier_y + 3.2, center.y - 0.5)
	plbl.visibility_range_end = 55.0
	pier_root.add_child(plbl)

	var lbl := Label3D.new()
	lbl.text = "Santuário da Convergência · Ilha de Aethra"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.pixel_size = 0.011
	lbl.outline_size = 6
	lbl.modulate = Color(0.74, 0.96, 1.0)
	lbl.position.y = 29.0
	root.add_child(lbl)

## 8 Barcos à vela navegando pelo Lago Central (1 único MultiMesh = 1 draw call).
func _build_lake_boats() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Casco de madeira estilizado + mastro + vela triangular.
	st.set_color(Color("#6b4423"))
	_st_add_box(st, Vector3(0.0, 0.35, 0.0), Vector3(1.9, 0.72, 4.4))
	_st_add_box(st, Vector3(0.0, 0.52, 2.35), Vector3(1.15, 0.58, 1.15))
	_st_add_box(st, Vector3(0.0, 0.52, -2.25), Vector3(1.45, 0.62, 0.85))
	st.set_color(Color("#4c3019"))
	_st_add_box(st, Vector3(0.0, 2.9, 0.1), Vector3(0.18, 4.8, 0.18))
	st.set_color(Color("#f4ebd0"))
	# Vela principal (dupla face para visibilidade de ambos os lados).
	var s0 := Vector3(0.0, 5.1, 0.2)
	var s1 := Vector3(0.0, 1.25, 2.35)
	var s2 := Vector3(0.28, 1.25, -1.55)
	st.add_vertex(s0); st.add_vertex(s1); st.add_vertex(s2)
	st.add_vertex(s0); st.add_vertex(s2); st.add_vertex(s1)
	st.generate_normals()

	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.roughness = 0.84
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bmesh := st.commit()
	bmesh.surface_set_material(0, bmat)

	var count := 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bmesh
	mm.instance_count = count
	_boat_mmi = MultiMeshInstance3D.new()
	_boat_mmi.name = "BarcosLagoAethra"
	_boat_mmi.multimesh = mm
	_boat_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boat_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_boat_mmi.visibility_range_end = 1100.0
	add_child(_boat_mmi)

	_boats.clear()
	for i in count:
		var lane_r := 145.0 + float(i % 4) * 52.0
		_boats.append({
			"rx": lane_r,
			"rz": lane_r * (0.92 if i % 2 == 0 else 1.04),
			"phase": TAU * float(i) / float(count),
			"speed": 0.042 + float(i % 3) * 0.011,
			"dir": 1.0 if i % 2 == 0 else -1.0,
			"scale": 0.92 + float(i % 3) * 0.14,
		})

## Vulcão Ragnar: lago de lava na cratera, espirais de obsidiana, pluma de brasas,
## 8 gêiseres de fogo pelo reino dracônico e 6 wyverns de fogo sobrevoando a cratera.
func _build_draconic_volcano_features() -> void:
	var vc := Vector2(3400.0, 2300.0)
	var vy := world_map.get_height(vc.x, vc.y)
	var root := Node3D.new()
	root.name = "Vulcao_Ragnar"
	root.position = Vector3(vc.x, vy, vc.y)
	add_child(root)

	# 1. Lago de lava incandescente na caldeira do vulcão (raio 122 m).
	var caldera_y := maxf(world_map.get_magma_level(vc.x, vc.y) - vy, 3.0)
	var lava_mesh := CylinderMesh.new()
	lava_mesh.top_radius = 122.0
	lava_mesh.bottom_radius = 124.0
	lava_mesh.height = 4.0
	lava_mesh.radial_segments = 24
	var lava_mi := MeshInstance3D.new()
	lava_mi.name = "CaldeiraLava"
	lava_mi.mesh = lava_mesh
	if magma_material != null:
		lava_mi.material_override = magma_material
	else:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(1.0, 0.34, 0.05)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.38, 0.06)
		lm.emission_energy_multiplier = 3.0
		lava_mi.material_override = lm
	lava_mi.position.y = caldera_y
	lava_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lava_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(lava_mi)

	# 2. 14 Espirais de obsidiana dentadas ao redor da borda da cratera.
	var obs_mat := StandardMaterial3D.new()
	obs_mat.albedo_color = Color("#1b1518")
	obs_mat.roughness = 0.85
	var spire_mesh := CylinderMesh.new()
	spire_mesh.top_radius = 2.0
	spire_mesh.bottom_radius = 13.0
	spire_mesh.height = 54.0
	spire_mesh.radial_segments = 6
	var spire_mm := MultiMesh.new()
	spire_mm.transform_format = MultiMesh.TRANSFORM_3D
	spire_mm.mesh = spire_mesh
	spire_mm.instance_count = 14
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.14
		var r := 142.0 + sin(float(i) * 2.3) * 14.0
		var sx := cos(a) * r
		var sz := sin(a) * r
		var sg := world_map.get_height(vc.x + sx, vc.y + sz) - vy
		var sc := 0.75 + 0.55 * absf(sin(float(i) * 1.7))
		var tilt := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.14)
		spire_mm.set_instance_transform(i,
			Transform3D(tilt.scaled_local(Vector3(sc, sc, sc)), Vector3(sx, sg + 18.0 * sc, sz)))
	var spire_mmi := MultiMeshInstance3D.new()
	spire_mmi.name = "ObsidianasCratera"
	spire_mmi.multimesh = spire_mm
	spire_mmi.material_override = obs_mat
	spire_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spire_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(spire_mmi)

	# 3. Pluma vulcânica ativa de fumaça + brasas visível de todo o sul do mapa.
	var p := GPUParticles3D.new()
	p.position.y = caldera_y + 4.0
	p.amount = maxi(24, int(72 * Graphics.particle_scale))
	p.lifetime = 8.5
	p.preprocess = 4.0
	p.visibility_aabb = AABB(Vector3(-140, -20, -140), Vector3(280, 320, 280))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = 65.0
	pm.emission_ring_inner_radius = 10.0
	pm.emission_ring_height = 8.0
	pm.direction = Vector3(0.12, 1.0, 0.05)
	pm.spread = 22.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3(2.2, 2.0, 0.6)
	pm.scale_min = 7.0
	pm.scale_max = 22.0
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 2.4)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.28, 0.14, 0.10, 0.50)
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.36, 0.06)
	sm.emission_energy_multiplier = 2.0
	quad.material = sm
	p.draw_pass_1 = quad
	root.add_child(p)
	_distance_emitters.append({"node": p, "range": 3200.0})

	# 4. 8 Gêiseres de Fogo / Poços de Magma ativos espalhados pelo Reino Dracônico.
	var geyser_coords: Array[Vector2] = [
		Vector2(3040.0, 2120.0), Vector2(3580.0, 1880.0), Vector2(2820.0, 2320.0),
		Vector2(2640.0, 1720.0), Vector2(2150.0, 2180.0), Vector2(3180.0, 2660.0),
		Vector2(2480.0, 1320.0), Vector2(1920.0, 1780.0),
	]
	var geyser_root := Node3D.new()
	geyser_root.name = "Geiseres_Fogo"
	add_child(geyser_root)
	var geyser_pool_mat := StandardMaterial3D.new()
	geyser_pool_mat.albedo_color = Color(1.0, 0.38, 0.06)
	geyser_pool_mat.emission_enabled = true
	geyser_pool_mat.emission = Color(1.0, 0.42, 0.08)
	geyser_pool_mat.emission_energy_multiplier = 2.8
	geyser_pool_mat.roughness = 0.25
	var fire_quad := QuadMesh.new()
	fire_quad.size = Vector2(0.95, 1.35)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.albedo_color = Color(1.0, 0.55, 0.14, 0.80)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.42, 0.08)
	fire_mat.emission_energy_multiplier = 2.6
	fire_quad.material = fire_mat
	var fire_pm := ParticleProcessMaterial.new()
	fire_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire_pm.emission_sphere_radius = 2.2
	fire_pm.direction = Vector3(0.0, 1.0, 0.0)
	fire_pm.spread = 16.0
	fire_pm.initial_velocity_min = 5.0
	fire_pm.initial_velocity_max = 11.0
	fire_pm.gravity = Vector3(0.0, 1.5, 0.0)
	fire_pm.scale_min = 0.7
	fire_pm.scale_max = 1.9

	for i in geyser_coords.size():
		var gc: Vector2 = geyser_coords[i]
		var gy := world_map.get_height(gc.x, gc.y)
		if gy < 3.0:
			continue
		var gnode := Node3D.new()
		gnode.position = Vector3(gc.x, gy, gc.y)
		geyser_root.add_child(gnode)

		var rim := CylinderMesh.new()
		rim.top_radius = 4.8 + float(i % 3) * 0.8
		rim.bottom_radius = 6.2 + float(i % 3) * 0.9
		rim.height = 1.4
		rim.radial_segments = 10
		var rim_mi := MeshInstance3D.new()
		rim_mi.mesh = rim
		rim_mi.material_override = obs_mat
		rim_mi.position.y = 0.25
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		rim_mi.visibility_range_end = 420.0
		gnode.add_child(rim_mi)

		var pool := CylinderMesh.new()
		pool.top_radius = rim.top_radius - 0.6
		pool.bottom_radius = rim.top_radius - 0.6
		pool.height = 0.25
		pool.radial_segments = 10
		var pool_mi := MeshInstance3D.new()
		pool_mi.mesh = pool
		pool_mi.material_override = magma_material if magma_material != null else geyser_pool_mat
		pool_mi.position.y = 0.92
		pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		pool_mi.visibility_range_end = 420.0
		gnode.add_child(pool_mi)

		var gp := GPUParticles3D.new()
		gp.position.y = 1.1
		gp.amount = maxi(8, int(20 * Graphics.particle_scale))
		gp.lifetime = 1.9
		gp.preprocess = 1.0
		gp.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 24, 24))
		gp.process_material = fire_pm
		gp.draw_pass_1 = fire_quad
		gnode.add_child(gp)
		_distance_emitters.append({"node": gp, "range": 480.0})

		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.44, 0.12)
		lt.light_energy = 2.4
		lt.omni_range = 28.0
		lt.shadow_enabled = false
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 95.0
		lt.distance_fade_length = 30.0
		lt.position.y = 3.2
		gnode.add_child(lt)

	# 5. 6 Wyverns / Dracos de Fogo planando ao redor do Vulcão Ragnar (1 MultiMesh leve).
	_build_fire_wyverns(Vector3(vc.x, vy + 95.0, vc.y))

func _build_fire_wyverns(center: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Corpo + pescoço + cauda + asas largas estilizadas de wyvern de fogo.
	var body_boxes := [
		[Vector3(0.0, 0.0, 0.0), Vector3(1.1, 0.9, 3.6)],    # tronco
		[Vector3(0.0, 0.35, 2.3), Vector3(0.65, 0.65, 1.7)], # pescoço/cabeça
		[Vector3(0.0, -0.1, -3.2), Vector3(0.42, 0.36, 3.4)],# cauda longa
	]
	for b in body_boxes:
		_st_add_box(st, b[0], b[1])
	# Asas triangulares abertas (envergadura 12 m).
	var wing_tris := [
		[Vector3(-0.4, 0.2, 1.2), Vector3(-6.2, 0.9, -0.4), Vector3(-0.4, 0.1, -1.6)],
		[Vector3(-0.4, 0.2, 1.2), Vector3(-0.4, 0.1, -1.6), Vector3(-6.2, 0.9, -0.4)],
		[Vector3(0.4, 0.2, 1.2), Vector3(0.4, 0.1, -1.6), Vector3(6.2, 0.9, -0.4)],
		[Vector3(0.4, 0.2, 1.2), Vector3(6.2, 0.9, -0.4), Vector3(0.4, 0.1, -1.6)],
	]
	for tri in wing_tris:
		st.add_vertex(tri[0]); st.add_vertex(tri[1]); st.add_vertex(tri[2])
	st.generate_normals()
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#2e1614")
	wmat.emission_enabled = true
	wmat.emission = Color(1.0, 0.36, 0.06)
	wmat.emission_energy_multiplier = 0.85
	wmat.roughness = 0.65
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wmesh := st.commit()
	wmesh.surface_set_material(0, wmat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = wmesh
	mm.instance_count = 6
	_wyvern_mmi = MultiMeshInstance3D.new()
	_wyvern_mmi.name = "WyvernsDeFogo"
	_wyvern_mmi.multimesh = mm
	_wyvern_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wyvern_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_wyvern_mmi)

	_wyverns.clear()
	for i in 6:
		var alt := float(i % 3) * 28.0 - 20.0
		var rad := 165.0 + float(i) * 42.0
		var dir := 1.0 if i % 2 == 0 else -1.0
		_wyverns.append({
			"center": center + Vector3(0.0, alt, 0.0),
			"radius": rad,
			"speed": (0.14 + float(i % 3) * 0.03) * dir,
			"dir": dir,
			"phase": TAU * float(i) / 6.0,
			"scale": 1.35 + float(i % 2) * 0.45,
		})

## Tinge a Yggdrasil: folhas em esmeralda luminosa, tronco dourado.
func _tint_yggdrasil(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var m: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				# Filtragem anisotrópica: superfícies nítidas, sem serrilhado.
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				var tex_path := ""
				if m.albedo_texture != null:
					tex_path = m.albedo_texture.resource_path
				if tex_path.contains("Leaves"):
					m.albedo_color = Color(0.55, 1.0, 0.62)
					m.emission_enabled = true
					m.emission = Color(0.2, 0.75, 0.35)
					m.emission_energy_multiplier = 0.5
				else:
					m.albedo_color = Color(0.72, 0.68, 0.55)
				mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_tint_yggdrasil(c)

## Yggdrasil: quatro árvores normais fundidas no mesmo ponto, em direções
## opostas (400 m cada), com um caule espiral abraçando o conjunto.
func _build_yggdrasil() -> void:
	var pos2 := Vector2(-700.0, -2100.0)
	var gy := world_map.get_height(pos2.x, pos2.y)
	var root := Node3D.new()
	root.name = "Yggdrasil"
	root.position = Vector3(pos2.x, gy, pos2.y)
	add_child(root)
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color("#5a412d")
	bark_mat.roughness = 0.95
	var species := ["CommonTree_3", "CommonTree_5", "CommonTree_2", "CommonTree_4"]
	for i in 4:
		var path: String = "res://assets/packs/nature_stylized/glTF/" + species[i] + ".gltf"
		var scene: PackedScene = AssetLoader.load_scene(path)
		if scene == null:
			continue
		var inst: Node3D = scene.instantiate()
		var box := HouseFactory.collect_aabb(inst, Transform3D.IDENTITY, AABB())
		var s: float = 550.0 / maxf(box.size.y, 1.0)
		inst.scale = Vector3(s * 2.2, s * (1.0 + i * 0.03), s * 2.2)
		inst.rotation.y = PI * 0.5 * float(i) + PI * 0.25
		root.add_child(inst)
		_tint_yggdrasil(inst)
	_build_yggdrasil_stem(root, bark_mat)
	# Colisão do tronco.
	var body := StaticBody3D.new()
	body.name = "ColisaoYggdrasil"
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 14.0
	cyl.height = 120.0
	cs.shape = cyl
	cs.position.y = 60.0
	body.add_child(cs)
	root.add_child(body)

## Caule espiral que circunda a Yggdrasil, no mesmo estilo/textura do tronco.
func _build_yggdrasil_stem(root: Node3D, bark_mat: Material) -> void:
	var turns := 3.5
	var steps := 64
	var prev := Vector3.ZERO
	for i in steps + 1:
		var t := float(i) / steps
		var y := 3.0 + t * 260.0
		# Raio sempre externo ao tronco (envolve a árvore por fora).
		var radius := lerpf(42.0, 16.0, t)
		var a := t * TAU * turns
		var p := Vector3(cos(a) * radius, y, sin(a) * radius)
		if i > 0:
			var seg := CylinderMesh.new()
			seg.radial_segments = 8
			seg.bottom_radius = lerpf(5.0, 2.2, float(i - 1) / steps)
			seg.top_radius = lerpf(5.0, 2.2, float(i) / steps)
			seg.height = prev.distance_to(p) * 1.1
			var mi := MeshInstance3D.new()
			mi.mesh = seg
			mi.material_override = bark_mat
			mi.position = (prev + p) * 0.5
			var dir := (p - prev).normalized()
			mi.basis = Basis(Quaternion(Vector3.UP, dir))
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			root.add_child(mi)
		prev = p

## (legado, não utilizado) Yggdrasil procedural anterior.
func _build_yggdrasil_legacy() -> void:
	var pos2 := Vector2(-700.0, -2100.0)
	var gy := world_map.get_height(pos2.x, pos2.y)
	var root := Node3D.new()
	root.name = "Yggdrasil"
	root.position = Vector3(pos2.x, gy, pos2.y)
	add_child(root)

	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color("#5a412d")
	bark_mat.roughness = 0.95
	bark_mat.metallic_specular = 0.05

	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = Color(0.45, 0.98, 0.84)
	rune_mat.emission_enabled = true
	rune_mat.emission = Color(0.36, 0.96, 0.78)
	rune_mat.emission_energy_multiplier = 2.0
	rune_mat.roughness = 0.3

	# Tronco monumental (60 m de altura, base 6,2 m de raio).
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.bottom_radius = 6.2
	trunk_mesh.top_radius = 3.5
	trunk_mesh.height = 60.0
	trunk_mesh.radial_segments = 12
	var trunk_mi := MeshInstance3D.new()
	trunk_mi.name = "TroncoYggdrasil"
	trunk_mi.mesh = trunk_mesh
	trunk_mi.material_override = bark_mat
	trunk_mi.position.y = 28.0
	trunk_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(trunk_mi)

	# Quatro árvores normais fundidas no mesmo ponto, em direções opostas,
	# cada uma com 200 m: a maior árvore do continente.
	var species := ["CommonTree_3", "CommonTree_5", "CommonTree_2", "CommonTree_4"]
	for i in 4:
		var path: String = "res://assets/packs/nature_stylized/glTF/" + species[i] + ".gltf"
		var scene: PackedScene = AssetLoader.load_scene(path)
		if scene == null:
			continue
		var inst: Node3D = scene.instantiate()
		var box := HouseFactory.collect_aabb(inst, Transform3D.IDENTITY, AABB())
		var s: float = 200.0 / maxf(box.size.y, 1.0)
		inst.scale = Vector3(s, s * (1.0 + i * 0.03), s)
		inst.rotation.y = PI * 0.5 * float(i) + PI * 0.25
		root.add_child(inst)
		_tint_yggdrasil(inst)

	# 8 Raízes colossais em ângulos 22,5° + k*45° (deixando Waystone em 45° e rampas em 0°/180° livres!).
	var root_mesh := CylinderMesh.new()
	root_mesh.bottom_radius = 2.4
	root_mesh.top_radius = 0.9
	root_mesh.height = 15.5
	root_mesh.radial_segments = 8
	for k in 8:
		var a := PI * 0.125 + TAU * float(k) / 8.0
		var rmi := MeshInstance3D.new()
		rmi.mesh = root_mesh
		rmi.material_override = bark_mat
		var rdir := Vector3(cos(a), 0.0, sin(a))
		rmi.position = rdir * 7.6 + Vector3(0.0, 4.2, 0.0)
		var yaw := atan2(rdir.x, rdir.z)
		rmi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.88)
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(rmi)

	# 3 Anéis rúnicos turquesa-dourados abraçando o tronco sagrado.
	for ring_info in [[10.0, 5.75], [26.0, 4.95], [42.0, 4.20]]:
		var torus := TorusMesh.new()
		var r_base: float = float(ring_info[1])
		torus.inner_radius = r_base - 0.18
		torus.outer_radius = r_base + 0.34
		torus.rings = 16
		torus.ring_segments = 8
		var tmi := MeshInstance3D.new()
		tmi.mesh = torus
		tmi.material_override = rune_mat
		tmi.position.y = float(ring_info[0])
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(tmi)

	# 8 Galhos monumentais sustentando a copa aérea.
	var bough_mesh := CylinderMesh.new()
	bough_mesh.bottom_radius = 2.0
	bough_mesh.top_radius = 0.85
	bough_mesh.height = 30.0
	bough_mesh.radial_segments = 8
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.2
		var bmi := MeshInstance3D.new()
		bmi.mesh = bough_mesh
		bmi.material_override = bark_mat
		var bdir := Vector3(cos(a), 0.0, sin(a))
		bmi.position = bdir * 13.5 + Vector3(0.0, 58.0, 0.0)
		var yaw := atan2(bdir.x, bdir.z)
		bmi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.72)
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(bmi)

	# Copa colossal esmeralda/jade (~68 m de largura, alcançando ~102 m de altura; zero emissão noturna!).
	var leaf_colors := [Color("#1e7a52"), Color("#2c9665"), Color("#1b6948"), Color("#39ab74")]
	var leaf_mats: Array[StandardMaterial3D] = []
	for col in leaf_colors:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = col
		lm.roughness = 0.94
		lm.metallic_specular = 0.04
		leaf_mats.append(lm)

	var crowns := [
		[Vector3(0.0, 84.0, 0.0), 22.0, 0.72, 1],
		[Vector3(0.0, 94.0, 0.0), 15.0, 0.65, 3],
		[Vector3(24.0, 68.0, 0.0), 17.0, 0.68, 0],
		[Vector3(-24.0, 68.0, 0.0), 17.0, 0.68, 2],
		[Vector3(0.0, 69.0, 24.0), 17.0, 0.68, 1],
		[Vector3(0.0, 69.0, -24.0), 17.0, 0.68, 0],
		[Vector3(18.0, 74.0, 18.0), 16.0, 0.70, 3],
		[Vector3(-18.0, 74.0, 18.0), 16.0, 0.70, 1],
		[Vector3(18.0, 74.0, -18.0), 16.0, 0.70, 2],
		[Vector3(-18.0, 74.0, -18.0), 16.0, 0.70, 0],
		[Vector3(13.0, 84.0, -10.0), 14.0, 0.70, 1],
		[Vector3(-13.0, 84.0, 10.0), 14.0, 0.70, 3],
		[Vector3(0.0, 62.0, 0.0), 19.0, 0.62, 2],
	]
	for cr in crowns:
		var sph := SphereMesh.new()
		var rad: float = float(cr[1])
		sph.radius = rad
		sph.height = rad * 2.0
		sph.radial_segments = 10
		sph.rings = 5
		var cmi := MeshInstance3D.new()
		cmi.mesh = sph
		cmi.material_override = leaf_mats[int(cr[3]) % leaf_mats.size()]
		cmi.position = cr[0] as Vector3
		cmi.scale = Vector3(1.0, float(cr[2]), 1.0)
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(cmi)

	# Esporos dourado-esmeralda caindo suavemente da copa da Yggdrasil.
	var sp := GPUParticles3D.new()
	sp.position.y = 48.0
	sp.amount = maxi(14, int(36 * Graphics.particle_scale))
	sp.lifetime = 9.0
	sp.preprocess = 4.0
	sp.visibility_aabb = AABB(Vector3(-42, -48, -42), Vector3(84, 58, 84))
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	spm.emission_ring_radius = 28.0
	spm.emission_ring_inner_radius = 6.0
	spm.emission_ring_height = 12.0
	spm.gravity = Vector3(0.0, -0.8, 0.0)
	spm.initial_velocity_min = 0.3
	spm.initial_velocity_max = 1.0
	spm.scale_min = 0.25
	spm.scale_max = 0.65
	sp.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.55, 0.55)
	var sqm := StandardMaterial3D.new()
	sqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sqm.albedo_color = Color(0.55, 1.0, 0.82, 0.80)
	sqm.emission_enabled = true
	sqm.emission = Color(0.45, 1.0, 0.78)
	sqm.emission_energy_multiplier = 1.8
	sq.material = sqm
	sp.draw_pass_1 = sq
	root.add_child(sp)
	_distance_emitters.append({"node": sp, "range": 520.0})

	# Colisão física do tronco central (raio 5,4 m).
	var body := StaticBody3D.new()
	body.name = "ColisaoYggdrasil"
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 5.4
	cyl.height = 30.0
	shape.shape = cyl
	shape.position.y = 14.0
	body.add_child(shape)
	root.add_child(body)

	var lbl := Label3D.new()
	lbl.text = "Yggdrasil · Árvore Sagrada"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 32
	lbl.pixel_size = 0.012
	lbl.outline_size = 6
	lbl.modulate = Color(0.62, 1.0, 0.86)
	lbl.position = Vector3(0.0, 12.5, 0.0)
	root.add_child(lbl)

## Abóbada Subterrânea do Monte Eldros: enorme caverna escavada na montanha mais alta do mapa,
## com teto de granito de 35 m, pilares anões internos e Portão Monumental aberto ao Sul (+Z).
func _build_eldros_mountain_vault() -> void:
	var pos2 := Vector2(1900.0, -2300.0)
	var gy := world_map.get_height(pos2.x, pos2.y)
	var root := Node3D.new()
	root.name = "Caverna_Monte_Eldros"
	root.position = Vector3(pos2.x, gy, pos2.y)
	add_child(root)

	var sectors := 32
	# Anéis [y, raio]: cúpula externa de granito+neve (73 m) e abóbada interna escavada (35 m).
	var out_rings := [
		[-8.0, 92.0], [14.0, 86.0], [28.0, 76.0], [42.0, 60.0],
		[55.0, 38.0], [66.0, 16.0], [73.0, 0.0],
	]
	var in_rings := [
		[-6.0, 76.0], [13.5, 74.5], [22.0, 65.0], [28.5, 49.0],
		[32.5, 28.0], [34.5, 9.0], [35.0, 0.0],
	]

	var st_out := SurfaceTool.new()
	st_out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_in := SurfaceTool.new()
	st_in.begin(Mesh.PRIMITIVE_TRIANGLES)

	for r_idx in range(out_rings.size() - 1):
		for s in sectors:
			# Setores 7 e 8 correspondem à direção Sul (+Z, a = 78,75°..101,25°):
			# deixamos o anel 0 (y = -6..+13,5 m) aberto para o Portão Monumental de Eldros!
			if r_idx == 0 and (s == 7 or s == 8):
				continue
			var a0 := TAU * float(s) / float(sectors)
			var a1 := TAU * float((s + 1) % sectors) / float(sectors)

			var op00 := _dome_pt(out_rings[r_idx], a0, true, r_idx, s)
			var op01 := _dome_pt(out_rings[r_idx], a1, true, r_idx, (s + 1) % sectors)
			var op10 := _dome_pt(out_rings[r_idx + 1], a0, true, r_idx + 1, s)
			var op11 := _dome_pt(out_rings[r_idx + 1], a1, true, r_idx + 1, (s + 1) % sectors)
			var col_lo := Color("#545b68") if r_idx < 2 else (Color("#737c8a") if r_idx < 4 else Color("#dce5ef"))
			var col_hi := Color("#545b68") if r_idx + 1 < 2 else (Color("#737c8a") if r_idx + 1 < 4 else Color("#eef4fb"))
			# Winding horário visto de fora -> normal apontando para fora.
			_st_quad_colored(st_out, op00, op01, op11, op10, col_lo, col_hi)

			var ip00 := _dome_pt(in_rings[r_idx], a0, false, r_idx, s)
			var ip01 := _dome_pt(in_rings[r_idx], a1, false, r_idx, (s + 1) % sectors)
			var ip10 := _dome_pt(in_rings[r_idx + 1], a0, false, r_idx + 1, s)
			var ip11 := _dome_pt(in_rings[r_idx + 1], a1, false, r_idx + 1, (s + 1) % sectors)
			var ic_lo := Color("#3a3432")
			var ic_hi := Color("#2a2628")
			# Winding invertido -> normal apontando para dentro da caverna subterrânea!
			_st_quad_colored(st_in, ip00, ip10, ip11, ip01, ic_lo, ic_hi)

	st_out.generate_normals()
	var out_mat := StandardMaterial3D.new()
	out_mat.vertex_color_use_as_albedo = true
	out_mat.roughness = 0.94
	out_mat.metallic_specular = 0.06
	var out_mi := MeshInstance3D.new()
	out_mi.name = "ExteriorMontanhaEldros"
	out_mi.mesh = st_out.commit()
	out_mi.material_override = out_mat
	out_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(out_mi)

	st_in.generate_normals()
	var in_mat := StandardMaterial3D.new()
	in_mat.vertex_color_use_as_albedo = true
	in_mat.roughness = 0.92
	in_mat.metallic_specular = 0.08
	var in_mi := MeshInstance3D.new()
	in_mi.name = "AbobadaSubterraneaEldros"
	in_mi.mesh = st_in.commit()
	in_mi.material_override = in_mat
	in_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	in_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(in_mi)

	# Portão Monumental Sul de Eldros (vão livre 16 m × 12,5 m em x ∈ [-8, +8], z = +75 m).
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#4a4c54")
	stone_mat.roughness = 0.90
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.72, 0.22)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.64, 0.16)
	gold_mat.emission_energy_multiplier = 2.0
	gold_mat.roughness = 0.35

	var gate_colliders: Array = []
	for sx in [-1.0, 1.0]:
		var bastion := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(8.5, 25.0, 18.0)
		bastion.mesh = bm
		bastion.material_override = stone_mat
		bastion.position = Vector3(sx * 12.25, 11.5, 79.0)
		bastion.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(bastion)
		gate_colliders.append({
			"pos": Vector3(sx * 12.25, 11.5, 79.0),
			"size": Vector3(8.5, 25.0, 18.0),
			"rot": 0.0,
		})

	# Verga monumental + faixa rúnica dourada sobre o Portão Sul.
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(34.0, 9.5, 19.0)
	lintel.mesh = lm
	lintel.material_override = stone_mat
	lintel.position = Vector3(0.0, 17.25, 79.0)
	lintel.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(lintel)

	var rune_bar := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(22.0, 0.85, 0.6)
	rune_bar.mesh = rbm
	rune_bar.material_override = gold_mat
	rune_bar.position = Vector3(0.0, 14.5, 88.6)
	rune_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rune_bar.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(rune_bar)

	var gate_lbl := Label3D.new()
	gate_lbl.text = "ELDROS · CIDADE SUBTERRÂNEA"
	gate_lbl.font_size = 44
	gate_lbl.pixel_size = 0.015
	gate_lbl.outline_size = 8
	gate_lbl.modulate = Color(1.0, 0.82, 0.42)
	gate_lbl.position = Vector3(0.0, 17.5, 89.0)
	root.add_child(gate_lbl)

	# 4 Braseiros monumentais flanqueando o Portão Sul (externos e internos).
	for bpos in [Vector3(-9.5, 0.0, 89.0), Vector3(9.5, 0.0, 89.0),
			Vector3(-8.5, 0.0, 70.0), Vector3(8.5, 0.0, 70.0)]:
		var ped := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 1.3; pm.bottom_radius = 1.7; pm.height = 3.2; pm.radial_segments = 8
		ped.mesh = pm
		ped.material_override = stone_mat
		ped.position = bpos + Vector3(0.0, 1.5, 0.0)
		ped.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(ped)
		var fl := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.95; fm.height = 1.8; fm.radial_segments = 8; fm.rings = 4
		fl.mesh = fm
		fl.material_override = gold_mat
		fl.position = bpos + Vector3(0.0, 3.6, 0.0)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(fl)
		var bl := OmniLight3D.new()
		bl.light_color = Color(1.0, 0.56, 0.16)
		bl.light_energy = 2.6
		bl.omni_range = 34.0
		bl.shadow_enabled = false
		bl.distance_fade_enabled = true
		bl.distance_fade_begin = 110.0
		bl.distance_fade_length = 35.0
		bl.position = bpos + Vector3(0.0, 5.2, 0.0)
		root.add_child(bl)

	# 8 Pilares colossais internos sustentando a abóbada + lustres âmbar.
	var pillar_mesh := CylinderMesh.new()
	pillar_mesh.top_radius = 2.8; pillar_mesh.bottom_radius = 3.4; pillar_mesh.height = 28.0; pillar_mesh.radial_segments = 8
	for k in 8:
		var a := TAU * float(k) / 8.0
		# Pula o pilar exatamente sobre o corredor Sul (+Z = PI/2).
		if absf(sin(a) - 1.0) < 0.08:
			continue
		var px := cos(a) * 58.0
		var pz := sin(a) * 58.0
		var pmi := MeshInstance3D.new()
		pmi.mesh = pillar_mesh
		pmi.material_override = stone_mat
		pmi.position = Vector3(px, 13.0, pz)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(pmi)
		gate_colliders.append({
			"pos": Vector3(px, 10.0, pz),
			"size": Vector3(5.8, 22.0, 5.8),
			"rot": a,
		})

	# Colisores curvos da parede da caverna (30 setores fechados, deixando o Portão Sul 100% aberto).
	for s in sectors:
		if s == 7 or s == 8:
			continue
		var am := TAU * (float(s) + 0.5) / float(sectors)
		var cx := cos(am) * 76.5
		var cz := sin(am) * 76.5
		gate_colliders.append({
			"pos": Vector3(cx, 12.0, cz),
			"size": Vector3(16.0, 26.0, 5.0),
			"rot": atan2(cos(am), sin(am)),
		})
	_build_colliders(root, gate_colliders)

static func _dome_pt(ring: Array, ang: float, rocky: bool, r_idx: int, s_idx: int) -> Vector3:
	var y: float = float(ring[0])
	var r: float = float(ring[1])
	if rocky and r > 1.0:
		var jitter := sin(float(s_idx) * 2.7 + float(r_idx) * 1.9) * 5.2 + cos(float(s_idx) * 4.1) * 2.8
		r += jitter
		y += sin(float(s_idx) * 3.3 + float(r_idx)) * 2.2
	return Vector3(cos(ang) * r, y, sin(ang) * r)

static func _st_quad_colored(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		c_lo: Color, c_hi: Color) -> void:
	st.set_color(c_lo); st.add_vertex(p0)
	st.set_color(c_lo); st.add_vertex(p1)
	st.set_color(c_hi); st.add_vertex(p2)
	st.set_color(c_lo); st.add_vertex(p0)
	st.set_color(c_hi); st.add_vertex(p2)
	st.set_color(c_hi); st.add_vertex(p3)

## 10 Poços Tóxicos borbulhantes visíveis no Pântano Orc (sincronizados com world_map.swamp_hazards()).
func _build_orc_toxic_bogs() -> void:
	var hazards := world_map.swamp_hazards()
	if hazards.is_empty():
		return
	var root := Node3D.new()
	root.name = "Pocos_Toxicos_Orc"
	add_child(root)

	var bog_mat := StandardMaterial3D.new()
	bog_mat.albedo_color = Color(0.28, 0.56, 0.16, 0.86)
	bog_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bog_mat.emission_enabled = true
	bog_mat.emission = Color(0.36, 0.85, 0.18)
	bog_mat.emission_energy_multiplier = 0.65
	bog_mat.roughness = 0.22

	var gas_quad := QuadMesh.new()
	gas_quad.size = Vector2(1.1, 1.1)
	var gas_mat := StandardMaterial3D.new()
	gas_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gas_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gas_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gas_mat.albedo_color = Color(0.46, 0.92, 0.26, 0.50)
	gas_mat.emission_enabled = true
	gas_mat.emission = Color(0.42, 0.90, 0.22)
	gas_mat.emission_energy_multiplier = 1.1
	gas_quad.material = gas_mat
	var gas_pm := ParticleProcessMaterial.new()
	gas_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	gas_pm.emission_ring_radius = 9.0
	gas_pm.emission_ring_inner_radius = 1.0
	gas_pm.emission_ring_height = 0.6
	gas_pm.direction = Vector3(0.0, 1.0, 0.0)
	gas_pm.spread = 22.0
	gas_pm.initial_velocity_min = 0.8
	gas_pm.initial_velocity_max = 2.0
	gas_pm.gravity = Vector3(0.2, 0.3, 0.1)
	gas_pm.scale_min = 0.7
	gas_pm.scale_max = 1.8

	for h in hazards:
		var pos2: Vector2 = h["pos"]
		var rad: float = float(h["radius"])
		var gy := world_map.get_height(pos2.x, pos2.y)
		var node := Node3D.new()
		node.position = Vector3(pos2.x, gy, pos2.y)
		root.add_child(node)

		var disc := CylinderMesh.new()
		disc.top_radius = rad * 0.92
		disc.bottom_radius = rad * 0.95
		disc.height = 0.22
		disc.radial_segments = 16
		var dmi := MeshInstance3D.new()
		dmi.mesh = disc
		dmi.material_override = bog_mat
		dmi.position.y = 0.22
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		dmi.visibility_range_end = 380.0
		node.add_child(dmi)

		var gp := GPUParticles3D.new()
		gp.position.y = 0.45
		gp.amount = maxi(6, int(14 * Graphics.particle_scale))
		gp.lifetime = 3.2
		gp.preprocess = 1.5
		gp.visibility_aabb = AABB(Vector3(-rad, -1, -rad), Vector3(rad * 2.0, 12.0, rad * 2.0))
		gp.process_material = gas_pm
		gp.draw_pass_1 = gas_quad
		node.add_child(gp)
		_distance_emitters.append({"node": gp, "range": 360.0})

## 8 Monólitos de Fenda Violeta espalhados pela Floresta Morta Sombria.
func _build_shadow_monoliths() -> void:
	var coords: Array[Vector2] = [
		Vector2(3060.0, -1080.0), Vector2(3540.0, -1060.0), Vector2(3220.0, -1490.0),
		Vector2(2880.0, -1620.0), Vector2(2580.0, -1340.0), Vector2(3640.0, -1480.0),
		Vector2(3140.0, -760.0),  Vector2(3480.0, -680.0),
	]
	var root := Node3D.new()
	root.name = "Monolitos_Sombrios"
	add_child(root)

	var ash_mat := StandardMaterial3D.new()
	ash_mat.albedo_color = Color("#2e2936")
	ash_mat.roughness = 0.94
	var violet_mat := StandardMaterial3D.new()
	violet_mat.albedo_color = Color(0.68, 0.34, 1.0)
	violet_mat.emission_enabled = true
	violet_mat.emission = Color(0.64, 0.28, 1.0)
	violet_mat.emission_energy_multiplier = 2.8
	violet_mat.roughness = 0.22

	var mono_colliders: Array = []
	for i in coords.size():
		var c: Vector2 = coords[i]
		var gy := world_map.get_height(c.x, c.y)
		if gy < 2.5:
			continue
		var h := 10.5 + float(i % 3) * 2.4
		var grp := Node3D.new()
		grp.position = Vector3(c.x, gy, c.y)
		root.add_child(grp)

		var pillar := CylinderMesh.new()
		pillar.top_radius = 1.05; pillar.bottom_radius = 1.95; pillar.height = h; pillar.radial_segments = 6
		var pmi := MeshInstance3D.new()
		pmi.mesh = pillar
		pmi.material_override = ash_mat
		pmi.position.y = h * 0.5 - 0.5
		pmi.rotation = Vector3(0.04 * (1.0 if i % 2 == 0 else -1.0), float(i) * 0.7, 0.03)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		pmi.visibility_range_end = 460.0
		grp.add_child(pmi)

		var shard := CylinderMesh.new()
		shard.top_radius = 0.05; shard.bottom_radius = 0.85; shard.height = 3.8; shard.radial_segments = 5
		var smi := MeshInstance3D.new()
		smi.mesh = shard
		smi.material_override = violet_mat
		smi.position.y = h + 2.2
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		smi.visibility_range_end = 460.0
		grp.add_child(smi)

		var lt := OmniLight3D.new()
		lt.light_color = Color(0.68, 0.34, 1.0)
		lt.light_energy = 2.2
		lt.omni_range = 28.0
		lt.shadow_enabled = false
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 95.0
		lt.distance_fade_length = 30.0
		lt.position.y = h + 1.5
		grp.add_child(lt)

		mono_colliders.append({
			"pos": Vector3(c.x, gy + h * 0.5, c.y),
			"size": Vector3(3.2, h, 3.2),
			"rot": float(i) * 0.7,
		})
	_build_colliders(root, mono_colliders)

static func _st_add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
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
		mmi.visibility_range_end = 520.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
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
