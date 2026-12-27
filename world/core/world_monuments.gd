class_name WorldMonuments
extends Node3D
## Pacote 6 — Portões de Fronteira, Ruínas Monumentais & Relva/Flores 3D:
## 1. 6 Portões de Fronteira de pedra com estandartes animados ao vento e braseiros
##    marcando as divisas dos 6 reinos nas estradas continentais (vão amplo p/ cavalo e carroça).
## 2. 4 Ruínas Monumentais icônicas:
##    - Aqueduto Quebrado de Asmeridios (Planícies Humanas)
##    - Colossos da Serra Anã (estátuas gêmeas gigantes flanqueando a subida de Eldros)
##    - Arcos de Ossos do Brejo (túnel de costelas colossais no Pântano Orc)
##    - Santuário dos Megacristais (obelisco de cristal élfico flutuante em Elysiania)
## 3. Relva e Flores Silvestres 3D (2 MultiMeshInstance3D = 2 draw calls) em anel de 48 m
##    ao redor do jogador, tintadas por bioma, balançando ao vento e dobrando ao passar!

const WIND_SHADER := preload("res://world/shaders/foliage_wind.gdshader")
const BANNER_SHADER := preload("res://world/shaders/banner_wind.gdshader")
const ROCK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"
const ROCK_NORMAL := "res://assets/packs/medieval_village/glTF/T_RockTrim_Normal.png"
const BRICK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_BaseColor.png"
const BRICK_NORMAL := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_Normal.png"
const WOOD_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"

const MONUMENT_LOAD_DIST := 460.0
const MONUMENT_UNLOAD_DIST := 580.0
const GRASS_CELL := 3.9
const GRASS_RADIUS := 50.0
const MAX_GRASS := 1650
const MAX_FLOWERS := 540

## Catálogo dos 6 Portões de Fronteira nas estradas continentais.
static func border_gates() -> Array[Dictionary]:
	return [
		{
			"id": "gate_hum_lago", "nome": "Portão da Estrada Real",
			"sub": "Planícies Humanas ↔ Lago de Aethra",
			"pos": Vector2(-1360.0, 5.0), "dir": Vector2(750.0, -160.0).normalized(),
			"col_a": Color("#2a58b8"), "col_b": Color("#e0b844"), "stone": Color("#cfc5b4"),
		},
		{
			"id": "gate_hum_orc", "nome": "Portão do Brejo",
			"sub": "Reino Humano ↔ Pântano Orc",
			"pos": Vector2(-2534.0, 136.0), "dir": Vector2(120.0, -480.0).normalized(),
			"col_a": Color("#d4ad42"), "col_b": Color("#4c8832"), "stone": Color("#a8a692"),
		},
		{
			"id": "gate_elfo", "nome": "Portal de Elysiania",
			"sub": "Lago de Aethra ↔ Floresta Élfica",
			"pos": Vector2(-317.0, -1214.0), "dir": Vector2(-260.0, -520.0).normalized(),
			"col_a": Color("#28b482"), "col_b": Color("#cceee0"), "stone": Color("#d6dcd2"),
		},
		{
			"id": "gate_anao", "nome": "Portão da Cordilheira",
			"sub": "Lago de Aethra ↔ Montanhas Anãs",
			"pos": Vector2(720.0, -465.0), "dir": Vector2(600.0, -700.0).normalized(),
			"col_a": Color("#547296"), "col_b": Color("#e89a32"), "stone": Color("#9ca4b0"),
		},
		{
			"id": "gate_sombrio", "nome": "Divisa do Véu",
			"sub": "Montanhas Anãs ↔ Floresta Sombria",
			"pos": Vector2(2876.0, -1702.0), "dir": Vector2(320.0, 360.0).normalized(),
			"col_a": Color("#7c3ec8"), "col_b": Color("#b49ce8"), "stone": Color("#7a7288"),
		},
		{
			"id": "gate_draco", "nome": "Portão das Cinzas",
			"sub": "Lago de Aethra ↔ Terras Dracônicas",
			"pos": Vector2(1191.0, 1195.0), "dir": Vector2(660.0, 900.0).normalized(),
			"col_a": Color("#c83222"), "col_b": Color("#ff8a24"), "stone": Color("#5e5252"),
		},
	]

## Catálogo das 4 Ruínas Monumentais icônicas (também marcadas no Mapamundi [M]).
static func monumental_ruins() -> Array[Dictionary]:
	return [
		{
			"id": "ruina_aqueduto", "nome": "Aqueduto Quebrado",
			"desc": "Ruína Imperial · Planícies Humanas",
			"pos": Vector2(-2120.0, 1140.0), "kind": &"aqueduct",
			"color": Color(0.92, 0.86, 0.68),
		},
		{
			"id": "ruina_colossos", "nome": "Colossos da Serra Anã",
			"desc": "Estátuas Guardiãs de Granito · Montanhas Anãs",
			"pos": Vector2(1340.0, -1380.0), "kind": &"colossi",
			"color": Color(0.76, 0.86, 0.98),
		},
		{
			"id": "ruina_ossos", "nome": "Arcos de Ossos do Brejo",
			"desc": "Ossada Primordial · Pântano Orc",
			"pos": Vector2(-2640.0, -540.0), "kind": &"bones",
			"color": Color(0.78, 0.90, 0.58),
		},
		{
			"id": "ruina_megacristais", "nome": "Santuário dos Megacristais",
			"desc": "Cristais Arcanos Gigantes · Floresta Élfica",
			"pos": Vector2(-1080.0, -2380.0), "kind": &"crystals",
			"color": Color(0.45, 0.98, 0.86),
		},
	]

var world_map: WorldMap
var player: Node3D

var _gate_entries: Array[Dictionary] = []
var _ruin_entries: Array[Dictionary] = []
var _floating_shards: Array[Dictionary] = []
var _stream_timer: float = 0.0
var _time: float = 0.0

var _mat_brick: StandardMaterial3D
var _mat_rock: StandardMaterial3D
var _mat_granite: StandardMaterial3D
var _mat_bone: StandardMaterial3D
var _mat_iron: StandardMaterial3D
var _mat_fire: StandardMaterial3D
var _mat_green_fire: StandardMaterial3D
var _mat_crystal: StandardMaterial3D
var _mat_marble: StandardMaterial3D

# Campo de Relva e Flores 3D ao redor do jogador.
var _grass_mmi: MultiMeshInstance3D
var _flower_mmi: MultiMeshInstance3D
var _last_grass_center: Vector2 = Vector2(1e9, 1e9)
var _grass_timer: float = 0.0
var _house_excl_active: bool = false
var _house_excl_pos: Vector2 = Vector2.ZERO
var _house_excl_r2: float = 0.0

func set_house_exclusion(active: bool, center: Vector2, radius: float) -> void:
	_house_excl_active = active and radius > 0.1
	_house_excl_pos = center
	_house_excl_r2 = radius * radius
	# Força reconstrução imediata do anel de relva ao redor da casa.
	_last_grass_center = Vector2(1e9, 1e9)

func setup(p_map: WorldMap, p_player: Node3D) -> void:
	world_map = p_map
	player = p_player
	_build_materials()
	for g in border_gates():
		var e := g.duplicate()
		e["node"] = null
		_gate_entries.append(e)
	for r in monumental_ruins():
		var e := r.duplicate()
		e["node"] = null
		_ruin_entries.append(e)
	_setup_grass_and_flowers()

func _build_materials() -> void:
	_mat_brick = _make_pbr(BRICK_ALBEDO, BRICK_NORMAL, Color("#d4cabe"), 0.88, 0.04, Vector3(2.2, 2.2, 2.2))
	_mat_rock = _make_pbr(ROCK_ALBEDO, ROCK_NORMAL, Color("#beb8ae"), 0.90, 0.05, Vector3(2.0, 2.0, 2.0))
	_mat_granite = _make_pbr(ROCK_ALBEDO, ROCK_NORMAL, Color("#9ca6b2"), 0.84, 0.08, Vector3(1.8, 1.8, 1.8))
	_mat_marble = _make_pbr(BRICK_ALBEDO, BRICK_NORMAL, Color("#e6ece6"), 0.72, 0.05, Vector3(2.0, 2.0, 2.0))
	_mat_bone = _make_pbr(ROCK_ALBEDO, "", Color("#ded5be"), 0.86, 0.02, Vector3(2.0, 2.0, 2.0))

	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color("#343942")
	_mat_iron.roughness = 0.48
	_mat_iron.metallic = 0.75

	_mat_fire = StandardMaterial3D.new()
	_mat_fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fire.albedo_color = Color(1.0, 0.62, 0.16)
	_mat_fire.emission_enabled = true
	_mat_fire.emission = Color(1.0, 0.48, 0.10)
	_mat_fire.emission_energy_multiplier = 3.2

	_mat_green_fire = StandardMaterial3D.new()
	_mat_green_fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_green_fire.albedo_color = Color(0.42, 1.0, 0.34)
	_mat_green_fire.emission_enabled = true
	_mat_green_fire.emission = Color(0.32, 0.96, 0.24)
	_mat_green_fire.emission_energy_multiplier = 2.8

	_mat_crystal = StandardMaterial3D.new()
	_mat_crystal.albedo_color = Color(0.28, 0.98, 0.84, 0.86)
	_mat_crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_crystal.roughness = 0.14
	_mat_crystal.metallic = 0.12
	_mat_crystal.emission_enabled = true
	_mat_crystal.emission = Color(0.22, 0.92, 0.78)
	_mat_crystal.emission_energy_multiplier = 1.65

func _make_pbr(albedo_path: String, normal_path: String, tint: Color,
		rough: float, met: float, uv_sc: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint; m.roughness = rough; m.metallic = met
	m.uv1_triplanar = true; m.uv1_scale = uv_sc
	if ResourceLoader.exists(albedo_path):
		m.albedo_texture = load(albedo_path) as Texture2D
	if normal_path != "" and ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path) as Texture2D
		m.normal_scale = 0.85
	return m

func _process(delta: float) -> void:
	_time += delta
	# Anima estilhaços levitantes no Santuário dos Megacristais.
	for i in range(_floating_shards.size() - 1, -1, -1):
		var sh: Dictionary = _floating_shards[i]
		var nd: Node3D = sh["node"]
		if not is_instance_valid(nd):
			_floating_shards.remove_at(i)
			continue
		var ph: float = float(sh["phase"])
		nd.position.y = float(sh["base_y"]) + sin(_time * 1.9 + ph) * 0.75
		nd.rotation.y += delta * 0.65

	if player == null or world_map == null:
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Streaming da Relva e Flores 3D ao redor do jogador.
	_grass_timer -= delta
	if _grass_timer <= 0.0:
		_grass_timer = 0.18
		var in_water_or_int := bool(player.get("sailing")) or bool(player.get("in_interior"))
		if _grass_mmi != null:
			_grass_mmi.visible = not in_water_or_int
		if _flower_mmi != null:
			_flower_mmi.visible = not in_water_or_int and WorldSeasons.global_snow_cover < 0.45
		if not in_water_or_int and p2.distance_squared_to(_last_grass_center) >= 49.0: # >= 7 m
			_last_grass_center = p2
			_rebuild_grass_ring(p2)

	# Streaming de Portões de Fronteira e Ruínas Monumentais.
	_stream_timer -= delta
	if _stream_timer > 0.0:
		return
	_stream_timer = 0.35

	for g in _gate_entries:
		var d := p2.distance_to(g["pos"] as Vector2)
		var nd: Node3D = g["node"]
		if d < MONUMENT_LOAD_DIST and nd == null:
			g["node"] = _spawn_border_gate(g)
		elif d > MONUMENT_UNLOAD_DIST and nd != null:
			nd.queue_free()
			g["node"] = null

	for r in _ruin_entries:
		var d := p2.distance_to(r["pos"] as Vector2)
		var nd: Node3D = r["node"]
		if d < MONUMENT_LOAD_DIST and nd == null:
			r["node"] = _spawn_ruin(r)
		elif d > MONUMENT_UNLOAD_DIST and nd != null:
			nd.queue_free()
			r["node"] = null

# --- Portões de Fronteira nas Estradas ---------------------------------------

func _spawn_border_gate(g: Dictionary) -> Node3D:
	var p2: Vector2 = g["pos"]
	var dir: Vector2 = g["dir"]
	var gh := world_map.get_height(p2.x, p2.y)

	var root := Node3D.new()
	root.name = "Portao_" + String(g["id"])
	root.position = Vector3(p2.x, gh, p2.y)
	root.rotation.y = atan2(dir.x, dir.y)
	add_child(root)

	var stone_m := _mat_brick.duplicate() as StandardMaterial3D
	stone_m.albedo_color = g["stone"] as Color
	var banner_a := _make_banner_mat(g["col_a"] as Color, g["col_b"] as Color)
	var banner_b := _make_banner_mat(g["col_b"] as Color, g["col_a"] as Color)

	# Vão livre amplo: pilares em X = ±6.8 m (11.2 m livres na pista p/ cavalo e carroça!).
	for side in [-1.0, 1.0]:
		var px := side * 6.8
		# Pedestal robusto + torre lateral + ameias.
		_add_box(root, Vector3(px, 1.2, 0.0), Vector3(3.2, 3.0, 3.2), stone_m, true)
		_add_box(root, Vector3(px, 5.4, 0.0), Vector3(2.4, 6.2, 2.4), stone_m, true)
		_add_box(root, Vector3(px, 9.0, 0.0), Vector3(3.0, 1.1, 3.0), stone_m, false)
		for bx in [-1.0, 1.0]:
			for bz in [-1.0, 1.0]:
				_add_box(root, Vector3(px + bx, 9.9, bz), Vector3(0.65, 0.85, 0.65), stone_m, false)

		# Braseiro aceso no pedestal interno.
		var br_x := side * 5.2
		_add_cyl(root, Vector3(br_x, 1.5, 1.8), 0.55, 0.35, 0.8, _mat_iron, false, 8)
		_add_cyl(root, Vector3(br_x, 2.05, 1.8), 0.38, 0.45, 0.55, _mat_fire, false, 8)
		_add_cyl(root, Vector3(br_x, 1.5, -1.8), 0.55, 0.35, 0.8, _mat_iron, false, 8)
		_add_cyl(root, Vector3(br_x, 2.05, -1.8), 0.38, 0.45, 0.55, _mat_fire, false, 8)

		# Estandartes das duas facções tremulando ao vento nos dois lados do portão!
		_add_banner(root, Vector3(px, 6.4, 1.45), banner_a if side < 0.0 else banner_b)
		_add_banner(root, Vector3(px, 6.4, -1.45), banner_b if side < 0.0 else banner_a)

	# Viga monumental superior + arco escalonado a 8.4 m de altura (livre p/ carroças!).
	_add_box(root, Vector3(0.0, 8.6, 0.0), Vector3(14.8, 1.45, 2.0), stone_m, false)
	_add_box(root, Vector3(0.0, 9.7, 0.0), Vector3(13.2, 0.75, 2.3), stone_m, false)
	_add_box(root, Vector3(0.0, 10.6, 0.0), Vector3(3.2, 1.25, 2.5), stone_m, false) # Pedra-chave central
	# Mísulas diagonais de reforço nos cantos superiores do arco.
	for side in [-1.0, 1.0]:
		var corbel := _add_box(root, Vector3(side * 4.8, 7.2, 0.0), Vector3(2.4, 1.1, 1.7), stone_m, false)
		corbel.rotation.z = deg_to_rad(-38.0 * side)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.78, 0.40); lt.light_energy = 2.8; lt.omni_range = 24.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 7.2, 0.0)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "%s\n%s" % [String(g["nome"]), String(g["sub"])]
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.010; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.94, 0.76)
	lbl.position = Vector3(0.0, 12.4, 0.0)
	lbl.visibility_range_end = 68.0
	root.add_child(lbl)

	add_child(root)
	return root

func _make_banner_mat(primary_col: Color, accent_col: Color) -> ShaderMaterial:
	var bm := ShaderMaterial.new()
	bm.shader = BANNER_SHADER
	bm.set_shader_parameter("primary_color", primary_col)
	bm.set_shader_parameter("accent_color", accent_col)
	bm.set_shader_parameter("wind_strength", 0.22)
	bm.set_shader_parameter("wind_speed", 2.5)
	AssetLoader.register_wind_material(bm, 0.22, 2.5, 0.0)
	return bm

func _add_banner(parent: Node3D, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.45, 3.6)
	qm.subdivide_width = 2
	qm.subdivide_depth = 6
	mi.mesh = qm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)

# --- 4 Ruínas Monumentais Icônicas -------------------------------------------

func _spawn_ruin(r: Dictionary) -> Node3D:
	var p2: Vector2 = r["pos"]
	var kind: StringName = r["kind"]
	var root := Node3D.new()
	root.name = "Ruina_" + String(r["id"])
	add_child(root)

	match kind:
		&"aqueduct":
			_build_broken_aqueduct(root, p2)
		&"colossi":
			_build_dwarven_colossi(root, p2)
		&"bones":
			_build_swamp_bone_arches(root, p2)
		&"crystals":
			_build_elven_megacrystals(root, p2)

	var cy := world_map.get_height(p2.x, p2.y)
	var lbl := Label3D.new()
	lbl.text = "🏛 %s" % String(r["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28; lbl.pixel_size = 0.013; lbl.outline_size = 6
	lbl.modulate = r["color"] as Color
	lbl.position = Vector3(p2.x, cy + 19.5, p2.y)
	lbl.visibility_range_end = 120.0
	root.add_child(lbl)

	return root

func _build_broken_aqueduct(parent: Node3D, center: Vector2) -> void:
	# 7 arcos monumentais antigos (4 inteiros + vão central desabado + 2 em ruínas).
	var yaw := deg_to_rad(28.0)
	var dir := Vector2(cos(yaw), sin(yaw))
	var top_y := world_map.get_height(center.x, center.y) + 15.5
	var spacing := 11.5

	for i in range(-3, 4):
		var p2 := center + dir * (float(i) * spacing)
		var gh := world_map.get_height(p2.x, p2.y)
		var col_h := maxf(top_y - gh, 5.0)
		var broken_mid := (i == 0)
		var ruin_end := (i == 3)
		var actual_h := col_h * 0.42 if broken_mid else (col_h * 0.68 if ruin_end else col_h)

		var pillar := Node3D.new()
		pillar.position = Vector3(p2.x, gh, p2.y)
		pillar.rotation.y = -yaw
		parent.add_child(pillar)
		_add_box(pillar, Vector3(0.0, actual_h * 0.5, 0.0), Vector3(2.8, actual_h + 2.0, 3.2), _mat_brick, true)
		_add_box(pillar, Vector3(0.0, 0.8, 0.0), Vector3(3.6, 2.2, 3.9), _mat_rock, true)

		# Vão superior conectando ao pilar seguinte (pula os trechos desabados!).
		if i < 3 and i != -1 and i != 0 and i != 2:
			var span := _add_box(pillar, Vector3(spacing * 0.5, col_h - 1.1, 0.0), Vector3(spacing, 2.6, 3.1), _mat_brick, false)
			span.name = "Vao"
			# Mísulas de arco sob a calha.
			for side in [-1.0, 1.0]:
				var cor := _add_box(pillar, Vector3(spacing * 0.5 + side * 3.4, col_h - 3.2, 0.0), Vector3(2.6, 1.4, 2.6), _mat_rock, false)
				cor.rotation.z = deg_to_rad(-34.0 * side)
			# Parapeitos da antiga canaleta de água no topo.
			_add_box(pillar, Vector3(spacing * 0.5, col_h + 0.65, -1.25), Vector3(spacing, 0.9, 0.55), _mat_rock, false)
			_add_box(pillar, Vector3(spacing * 0.5, col_h + 0.65, 1.25), Vector3(spacing, 0.9, 0.55), _mat_rock, false)

	# Blocos caídos de ruína no vão central desabado.
	for off in [Vector2(-4.0, 2.2), Vector2(3.5, -2.5), Vector2(0.8, 4.2), Vector2(-2.2, -3.6)]:
		var bp := center + off
		var bh := world_map.get_height(bp.x, bp.y)
		var blk := _add_box(parent, Vector3(bp.x, bh + 0.7, bp.y), Vector3(2.6, 1.5, 2.0), _mat_brick, true)
		blk.rotation = Vector3(0.15, off.x * 0.7, -0.12)

func _build_dwarven_colossi(parent: Node3D, center: Vector2) -> void:
	# Duas estátuas gigantes de guerreiros anões de granito (17 m) flanqueando a subida de Eldros!
	var road_dir := Vector2(470.0, -770.0).normalized()
	var side_dir := Vector2(-road_dir.y, road_dir.x)
	for side in [-1.0, 1.0]:
		var sp2 := center + side_dir * (side * 12.5)
		var gh := world_map.get_height(sp2.x, sp2.y)
		var st := Node3D.new()
		st.position = Vector3(sp2.x, gh, sp2.y)
		# Estátuas se encaram levemente voltadas para a estrada.
		var face := (-side_dir * side + road_dir * -0.35).normalized()
		st.rotation.y = atan2(face.x, face.y)
		parent.add_child(st)

		# Pedestal monumental + corpo blindado + barba esculpida + elmo com chifres + machado colossal!
		_add_box(st, Vector3(0.0, 1.8, 0.0), Vector3(6.4, 4.2, 6.4), _mat_rock, true)
		_add_box(st, Vector3(-1.3, 5.8, 0.0), Vector3(2.0, 4.4, 2.4), _mat_granite, true)
		_add_box(st, Vector3(1.3, 5.8, 0.0), Vector3(2.0, 4.4, 2.4), _mat_granite, true)
		_add_box(st, Vector3(0.0, 10.2, 0.0), Vector3(5.6, 5.2, 3.2), _mat_granite, true)
		# Ombreiras maciças de granito.
		_add_box(st, Vector3(-3.4, 11.8, 0.0), Vector3(1.8, 2.4, 2.8), _mat_rock, false)
		_add_box(st, Vector3(3.4, 11.8, 0.0), Vector3(1.8, 2.4, 2.8), _mat_rock, false)
		# Cabeça, barba trançada de pedra e elmo com chifres.
		_add_box(st, Vector3(0.0, 14.0, 0.0), Vector3(2.8, 2.6, 2.6), _mat_granite, false)
		_add_box(st, Vector3(0.0, 12.0, 1.45), Vector3(2.4, 3.0, 0.9), _mat_rock, false)
		_add_box(st, Vector3(0.0, 15.5, 0.0), Vector3(3.2, 1.2, 3.0), _mat_iron, false)
		for hx in [-1.0, 1.0]:
			var horn := _add_cyl(st, Vector3(hx * 2.1, 16.0, 0.0), 0.14, 0.45, 2.4, _mat_bone, false, 8)
			horn.rotation.z = deg_to_rad(-42.0 * hx)
		# Braços segurando machado de pedra fincado à frente.
		_add_box(st, Vector3(-2.6, 9.2, 1.4), Vector3(1.4, 3.6, 1.6), _mat_granite, false)
		_add_box(st, Vector3(2.6, 9.2, 1.4), Vector3(1.4, 3.6, 1.6), _mat_granite, false)
		_add_cyl(st, Vector3(0.0, 7.6, 2.4), 0.28, 0.32, 11.8, _mat_iron, false, 8)
		_add_box(st, Vector3(0.0, 4.6, 2.4), Vector3(4.6, 3.2, 0.55), _mat_granite, false)
		# Braseiro de forja brilhante na frente do pedestal.
		_add_cyl(st, Vector3(0.0, 2.4, 3.6), 1.1, 0.7, 1.2, _mat_iron, false, 10)
		_add_cyl(st, Vector3(0.0, 3.2, 3.6), 0.78, 0.9, 0.8, _mat_fire, false, 10)
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.60, 0.18); lt.light_energy = 3.2; lt.omni_range = 28.0
		lt.shadow_enabled = false; lt.position = Vector3(0.0, 4.2, 3.6)
		st.add_child(lt)

func _build_swamp_bone_arches(parent: Node3D, center: Vector2) -> void:
	# 5 pares de costelas primordiais gigantes curvando-se em arco sobre a trilha do pântano!
	var yaw := deg_to_rad(-22.0)
	var dir := Vector2(cos(yaw), sin(yaw))
	var side := Vector2(-dir.y, dir.x)
	for i in range(-2, 3):
		var ap2 := center + dir * (float(i) * 8.5)
		var gh := world_map.get_height(ap2.x, ap2.y)
		var arch := Node3D.new()
		arch.position = Vector3(ap2.x, gh, ap2.y)
		arch.rotation.y = -yaw
		parent.add_child(arch)
		var scale_h := 1.0 - absf(float(i)) * 0.08
		for s in [-1.0, 1.0]:
			# 3 segmentos articulados formando a curva natural de uma costela colossal.
			var r1 := _add_cyl(arch, Vector3(s * 7.6, 3.2 * scale_h, 0.0), 0.58, 0.85, 7.2 * scale_h, _mat_bone, true, 8)
			r1.rotation.z = deg_to_rad(14.0 * s)
			var r2 := _add_cyl(arch, Vector3(s * 5.6, 8.8 * scale_h, 0.0), 0.42, 0.60, 6.2 * scale_h, _mat_bone, false, 8)
			r2.rotation.z = deg_to_rad(38.0 * s)
			var r3 := _add_cyl(arch, Vector3(s * 2.2, 12.6 * scale_h, 0.0), 0.14, 0.42, 5.2 * scale_h, _mat_bone, false, 8)
			r3.rotation.z = deg_to_rad(68.0 * s)
		if i == -2 or i == 2:
			var bp := ap2 + side * (7.2 * (1.0 if i > 0 else -1.0))
			var bh := world_map.get_height(bp.x, bp.y)
			_add_cyl(parent, Vector3(bp.x, bh + 1.2, bp.y), 0.65, 0.45, 2.4, _mat_iron, false, 8)
			_add_cyl(parent, Vector3(bp.x, bh + 2.6, bp.y), 0.50, 0.60, 0.7, _mat_green_fire, false, 8)
			var lt := OmniLight3D.new()
			lt.light_color = Color(0.42, 1.0, 0.34); lt.light_energy = 2.6; lt.omni_range = 24.0
			lt.shadow_enabled = false; lt.position = Vector3(bp.x, bh + 3.4, bp.y)
			parent.add_child(lt)

func _build_elven_megacrystals(parent: Node3D, center: Vector2) -> void:
	# Dais circular de mármore branco + megacristal central de 19 m + 6 cristais satélites + estilhaços levitantes!
	var gh := world_map.get_height(center.x, center.y)
	var dais := Node3D.new()
	dais.position = Vector3(center.x, gh, center.y)
	parent.add_child(dais)

	_add_cyl(dais, Vector3(0.0, 0.5, 0.0), 14.5, 15.8, 1.6, _mat_marble, true, 16)
	_add_cyl(dais, Vector3(0.0, 1.4, 0.0), 10.5, 11.4, 1.1, _mat_marble, true, 16)

	# Espira colossal central de cristal esmeralda-ciano.
	_add_cyl(dais, Vector3(0.0, 10.5, 0.0), 0.25, 2.4, 18.5, _mat_crystal, true, 6)
	for i in 6:
		var ang := float(i) * (TAU / 6.0)
		var r := 6.8
		var px := cos(ang) * r
		var pz := sin(ang) * r
		var cr := _add_cyl(dais, Vector3(px, 5.2, pz), 0.16, 1.15, 9.6, _mat_crystal, true, 6)
		cr.rotation = Vector3(sin(ang) * 0.24, ang, -cos(ang) * 0.24)
		# Estilhaço menor levitando suavemente acima de cada cristal satélite!
		var shard := _add_cyl(dais, Vector3(px * 1.12, 11.4, pz * 1.12), 0.08, 0.42, 2.4, _mat_crystal, false, 5)
		_floating_shards.append({"node": shard, "base_y": 11.4 + float(i % 2) * 0.9, "phase": float(i) * 1.1})

	var lt := OmniLight3D.new()
	lt.light_color = Color(0.32, 0.98, 0.86); lt.light_energy = 4.2; lt.omni_range = 42.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 11.0, 0.0)
	dais.add_child(lt)

# --- Relva e Flores Silvestres 3D (GPU MultiMesh ao redor do jogador) ---------

func _setup_grass_and_flowers() -> void:
	# 1. Malha de tufo de relva (3 lâminas cruzadas com gradiente de cor raiz->ponta).
	var g_mesh := _build_grass_tuft_mesh()
	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D
	g_mm.use_colors = true
	g_mm.mesh = g_mesh
	g_mm.instance_count = MAX_GRASS
	g_mm.visible_instance_count = 0

	_grass_mmi = MultiMeshInstance3D.new()
	_grass_mmi.name = "Relva3D"
	_grass_mmi.multimesh = g_mm
	_grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_grass_mmi)

	# 2. Malha de flor silvestre (haste + 3 pétalas coloridas).
	var f_mesh := _build_wildflower_mesh()
	var f_mm := MultiMesh.new()
	f_mm.transform_format = MultiMesh.TRANSFORM_3D
	f_mm.use_colors = true
	f_mm.mesh = f_mesh
	f_mm.instance_count = MAX_FLOWERS
	f_mm.visible_instance_count = 0

	_flower_mmi = MultiMeshInstance3D.new()
	_flower_mmi.name = "Flores3D"
	_flower_mmi.multimesh = f_mm
	_flower_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flower_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_flower_mmi)

func _build_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root_c := Color(0.54, 0.58, 0.50)
	var tip_c := Color(1.0, 1.0, 1.0)
	for i in 5:
		var ang := float(i) * (TAU / 5.0) + 0.18
		var d := Vector2(cos(ang), sin(ang))
		var p := Vector2(-d.y, d.x)
		var off := d * 0.16
		var h := 0.52 + float(i % 3) * 0.15
		var lean := d * 0.14
		var b0 := Vector3(off.x - p.x * 0.065, 0.0, off.y - p.y * 0.065)
		var b1 := Vector3(off.x + p.x * 0.065, 0.0, off.y + p.y * 0.065)
		var tip := Vector3(off.x + lean.x, h, off.y + lean.y)
		st.set_normal(Vector3.UP); st.set_color(root_c); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)
		st.set_normal(Vector3.UP); st.set_color(root_c); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b1)
		st.set_normal(Vector3.UP); st.set_color(tip_c);  st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tip)
	var mesh := st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = WIND_SHADER
	wm.set_shader_parameter("use_vertex_color", 1.0)
	wm.set_shader_parameter("wind_strength", 0.18)
	wm.set_shader_parameter("wind_speed", 2.1)
	wm.set_shader_parameter("height_scale", 0.72)
	wm.set_shader_parameter("bend_radius", 2.5)
	wm.set_shader_parameter("bend_strength", 0.78)
	wm.set_shader_parameter("alpha_cutoff", 0.05)
	AssetLoader.register_wind_material(wm, 0.18, 2.1, 0.0, true)
	mesh.surface_set_material(0, wm)
	return mesh

func _build_wildflower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem_c := Color(0.32, 0.56, 0.24)
	var bloom_c := Color(1.0, 1.0, 1.0)
	# Haste cruzada.
	for s in 2:
		var ang := float(s) * PI * 0.5
		var p := Vector2(cos(ang), sin(ang)) * 0.04
		st.set_normal(Vector3.UP); st.set_color(stem_c); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(-p.x, 0.0, -p.y))
		st.set_normal(Vector3.UP); st.set_color(stem_c); st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(p.x, 0.0, p.y))
		st.set_normal(Vector3.UP); st.set_color(stem_c); st.set_uv(Vector2(0.5, 1)); st.add_vertex(Vector3(0.0, 0.58, 0.0))
	# Corola com 4 pétalas no topo (tintadas pela cor da instância!).
	for k in 4:
		var a := float(k) * (TAU / 4.0)
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := Vector3(-d.z, 0.0, d.x)
		var ctr := Vector3(0.0, 0.56, 0.0)
		st.set_normal(Vector3.UP); st.set_color(bloom_c); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(ctr)
		st.set_normal(Vector3.UP); st.set_color(bloom_c); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(ctr + d * 0.17 + p * 0.08 + Vector3(0.0, 0.06, 0.0))
		st.set_normal(Vector3.UP); st.set_color(bloom_c); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(ctr + d * 0.17 - p * 0.08 + Vector3(0.0, 0.06, 0.0))
	var mesh := st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = WIND_SHADER
	wm.set_shader_parameter("use_vertex_color", 1.0)
	wm.set_shader_parameter("wind_strength", 0.20)
	wm.set_shader_parameter("wind_speed", 2.2)
	wm.set_shader_parameter("height_scale", 0.65)
	wm.set_shader_parameter("bend_radius", 2.5)
	wm.set_shader_parameter("bend_strength", 0.80)
	wm.set_shader_parameter("alpha_cutoff", 0.05)
	AssetLoader.register_wind_material(wm, 0.20, 2.2, 0.0, true)
	mesh.surface_set_material(0, wm)
	return mesh

static func _cell_hash(gx: int, gz: int, salt: int) -> float:
	var n := (gx * 73856093) ^ (gz * 19349663) ^ (salt * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0

func _rebuild_grass_ring(center: Vector2) -> void:
	if _grass_mmi == null or _flower_mmi == null or world_map == null:
		return
	var g_mm := _grass_mmi.multimesh
	var f_mm := _flower_mmi.multimesh
	var g_count := 0
	var f_count := 0
	var rad_cells := int(ceil(GRASS_RADIUS / GRASS_CELL))
	var cgx := floori(center.x / GRASS_CELL)
	var cgz := floori(center.y / GRASS_CELL)
	var r2 := GRASS_RADIUS * GRASS_RADIUS

	for dz in range(-rad_cells, rad_cells + 1):
		var gz := cgz + dz
		for dx in range(-rad_cells, rad_cells + 1):
			if g_count >= MAX_GRASS:
				break
			var gx := cgx + dx
			var jx := _cell_hash(gx, gz, 1)
			var jz := _cell_hash(gx, gz, 2)
			var wx := (float(gx) + jx) * GRASS_CELL
			var wz := (float(gz) + jz) * GRASS_CELL
			var rx := wx - center.x
			var rz := wz - center.y
			if rx * rx + rz * rz > r2:
				continue
			var h := world_map.get_height_fast(wx, wz)
			if h < 1.6 or h > 192.0:
				continue
			if world_map.is_on_road(wx, wz, 2.2):
				continue
			if world_map.flat_zone_factor(wx, wz) > 0.35:
				continue
			if _house_excl_active:
				var hx_d := wx - _house_excl_pos.x
				var hz_d := wz - _house_excl_pos.y
				if hx_d * hx_d + hz_d * hz_d <= _house_excl_r2:
					continue
			# Verifica inclinação local (evita relva em falésias verticais).
			var hx := world_map.get_height_fast(wx + 2.0, wz)
			var hz := world_map.get_height_fast(wx, wz + 2.0)
			if absf(hx - h) > 1.35 or absf(hz - h) > 1.35:
				continue
			if world_map.get_water_level(wx, wz) > -100.0:
				continue

			var bid: StringName = world_map.get_biome_id(wx, wz)
			var density_r := _cell_hash(gx, gz, 3)
			var col := Color("#5aa83a")
			var flower_chance := 0.24
			var flower_col := Color("#ffe062")
			match bid:
				&"humano":
					col = Color("#62b43c").lerp(Color("#9ac448"), _cell_hash(gx, gz, 4))
					flower_chance = 0.36
					flower_col = Color("#ffe25e") if density_r < 0.34 else (Color("#ffffff") if density_r < 0.60 else (Color("#ff8aa8") if density_r < 0.82 else Color("#7ec4ff")))
				&"elfo":
					col = Color("#3eb874").lerp(Color("#66d48e"), _cell_hash(gx, gz, 4))
					flower_chance = 0.42
					flower_col = Color("#6ef6e4") if density_r < 0.40 else (Color("#d2a8ff") if density_r < 0.76 else Color("#f2fff8"))
				&"orc":
					if density_r > 0.78:
						continue
					col = Color("#46642a").lerp(Color("#647832"), _cell_hash(gx, gz, 4))
					flower_chance = 0.16
					flower_col = Color("#b8f052") if density_r < 0.6 else Color("#e4c848")
				&"anao":
					if density_r > 0.64 or h > 150.0:
						continue
					col = Color("#5d8450").lerp(Color("#889a64"), _cell_hash(gx, gz, 4))
					flower_chance = 0.20
					flower_col = Color("#a8d6ff") if density_r < 0.65 else Color("#f0e49c")
				&"sombrio":
					if density_r > 0.68:
						continue
					col = Color("#483e5e").lerp(Color("#62527a"), _cell_hash(gx, gz, 4))
					flower_chance = 0.22
					flower_col = Color("#c87aff") if density_r < 0.65 else Color("#9cb4ff")
				&"draconiano":
					if density_r > 0.34 or h > 90.0:
						continue
					col = Color("#6e4832").lerp(Color("#8c5634"), _cell_hash(gx, gz, 4))
					flower_chance = 0.14
					flower_col = Color("#ff7628") if density_r < 0.6 else Color("#ff4638")

			# 2 tufos por célula fértil para cobertura orgânica e natural.
			for k in 2:
				if g_count >= MAX_GRASS:
					break
				var ox := (_cell_hash(gx, gz, 10 + k) - 0.5) * 2.4
				var oz := (_cell_hash(gx, gz, 20 + k) - 0.5) * 2.4
				var gx_p := wx + ox
				var gz_p := wz + oz
				var gh := world_map.get_height_fast(gx_p, gz_p)
				var sc := 0.85 + _cell_hash(gx, gz, 30 + k) * 0.65
				var rot := _cell_hash(gx, gz, 40 + k) * TAU
				var xf := Transform3D(Basis.from_euler(Vector3(0.0, rot, 0.0)).scaled(Vector3(sc, sc, sc)),
					Vector3(gx_p, gh - 0.04, gz_p))
				g_mm.set_instance_transform(g_count, xf)
				g_mm.set_instance_color(g_count, col)
				g_count += 1

			# Flor silvestre opcional na mesma célula.
			if f_count < MAX_FLOWERS and _cell_hash(gx, gz, 5) < flower_chance:
				var fsc := 0.85 + _cell_hash(gx, gz, 6) * 0.55
				var frot := _cell_hash(gx, gz, 7) * TAU
				var fxf := Transform3D(Basis.from_euler(Vector3(0.0, frot, 0.0)).scaled(Vector3(fsc, fsc, fsc)),
					Vector3(wx, h - 0.02, wz))
				f_mm.set_instance_transform(f_count, fxf)
				f_mm.set_instance_color(f_count, flower_col)
				f_count += 1

	g_mm.visible_instance_count = g_count
	f_mm.visible_instance_count = f_count

static func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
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
	return mi

static func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float,
		mat: Material, solid: bool, segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new(); cyl.radius = maxf(rt, rb); cyl.height = h
		cs.shape = cyl; sb.add_child(cs); parent.add_child(sb)
	return mi
