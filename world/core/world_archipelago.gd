class_name WorldArchipelago
extends Node3D
## Pacote 4 — Arquipélago Oceânico & Faróis Costeiros de Aethra:
## - 4 Ilhas Exploráveis (navegando de barco [B]):
##   1. Ilha do Naufrágio (galeão encalhado, mastros, doca e Tesouro do Capitão)
##   2. Atol de Cristal (lagoa turquesa navegável, megacristais brilhantes e Relicário)
##   3. Rochedo do Farol (torre de farol de 26 m com feixe giratório, casa do faroleiro e Cofre)
##   4. Ilhota Vulcânica (cratera de lava ativa, obeliscos de basalto, barco carbonizado e Baú)
## - 3 Faróis Costeiros adicionais no continente (Costa Sul, Cabo Oeste e Costa Leste)
##   com feixes de luz giratórios visíveis a longa distância no mar!
## - 4 Baús de Ilha interativos ([E]) salvos em profile.opened_secrets com drop épico/lendário.

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const ROCK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"
const ROCK_NORMAL := "res://assets/packs/medieval_village/glTF/T_RockTrim_Normal.png"
const WOOD_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const BRICK_ALBEDO := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_BaseColor.png"
const BRICK_NORMAL := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_Normal.png"

const ISLAND_LOAD_DIST := 620.0
const ISLAND_UNLOAD_DIST := 780.0
const LIGHTHOUSE_LOAD_DIST := 1700.0
const LIGHTHOUSE_UNLOAD_DIST := 1950.0

## Definição dos 4 Baús Raros das Ilhas (um por ilha).
const ISLAND_CHESTS := {
	"ilha_naufragio":   {"id": "isl_chest_naufragio", "nome": "Tesouro do Capitão Naufragado", "gold": 420, "xp": 240, "mat": "ferro",   "qty": 5, "offset": Vector2(18.0, -14.0)},
	"atol_cristal":     {"id": "isl_chest_atol",      "nome": "Relicário do Atol de Cristal",  "gold": 460, "xp": 260, "mat": "cristal", "qty": 6, "offset": Vector2(-72.0, -44.0)},
	"rochedo_farol":    {"id": "isl_chest_farol",     "nome": "Cofre do Faroleiro",            "gold": 450, "xp": 260, "mat": "ferro",   "qty": 6, "offset": Vector2(-12.0, 14.0)},
	"ilhota_vulcanica": {"id": "isl_chest_vulcao",    "nome": "Baú da Forja Vulcânica",        "gold": 540, "xp": 320, "mat": "minerio", "qty": 6, "offset": Vector2(-38.0, -34.0)},
}

## Direções de busca costeira para os 3 Faróis Costeiros do continente (além do Farol do Rochedo).
const COASTAL_LIGHTHOUSE_SEEDS := [
	{"id": "farol_costa_sul",  "nome": "Farol da Costa Sul",  "from": Vector2(-2400.0, 1800.0), "dir": Vector2(-0.20, 0.98),  "accent": Color(1.0, 0.88, 0.48)},
	{"id": "farol_cabo_oeste", "nome": "Farol do Cabo Oeste", "from": Vector2(-3400.0, 200.0),  "dir": Vector2(-0.98, 0.16),  "accent": Color(1.0, 0.86, 0.44)},
	{"id": "farol_veu_leste",  "nome": "Farol do Véu Leste",  "from": Vector2(3400.0, -400.0),  "dir": Vector2(0.98, 0.20),   "accent": Color(0.76, 0.92, 1.0)},
]

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _rng := RandomNumberGenerator.new()
var _islands: Array[Dictionary] = []
var _lighthouses: Array[Dictionary] = []
var _rotating_beams: Array[Node3D] = []
var _beam_mats: Array[StandardMaterial3D] = []
var _chest_entries: Array[Dictionary] = []
var _near_chest: Dictionary = {}
var _check_timer: float = 0.0

var _mat_stone: StandardMaterial3D
var _mat_brick: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_wood_dark: StandardMaterial3D
var _mat_sail: StandardMaterial3D
var _mat_iron: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_basalt: StandardMaterial3D
var _mat_lava: StandardMaterial3D
var _mat_crystal_a: StandardMaterial3D
var _mat_crystal_b: StandardMaterial3D
var _mat_beacon_white: StandardMaterial3D
var _mat_beacon_red: StandardMaterial3D
var _mat_lantern: StandardMaterial3D

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	_rng.randomize()
	_build_materials()
	_build_catalogs()
	_build_ui()

func get_lighthouses() -> Array[Dictionary]:
	return _lighthouses

func _build_materials() -> void:
	_mat_stone = _make_pbr_mat(ROCK_ALBEDO, ROCK_NORMAL, Color("#d4cec4"), 0.88, 0.04, Vector3(2.2, 2.2, 2.2))
	_mat_brick = _make_pbr_mat(BRICK_ALBEDO, BRICK_NORMAL, Color("#d6ccc0"), 0.86, 0.05, Vector3(2.4, 2.4, 2.4))
	_mat_wood = _make_pbr_mat(WOOD_ALBEDO, "", Color("#c8a882"), 0.84, 0.04, Vector3(2.0, 2.0, 2.0))
	_mat_wood_dark = _make_pbr_mat(WOOD_ALBEDO, "", Color("#72543a"), 0.90, 0.04, Vector3(2.0, 2.0, 2.0))
	_mat_basalt = _make_pbr_mat(ROCK_ALBEDO, ROCK_NORMAL, Color("#42383c"), 0.92, 0.08, Vector3(2.0, 2.0, 2.0))

	_mat_sail = StandardMaterial3D.new()
	_mat_sail.albedo_color = Color("#d8cfb8")
	_mat_sail.roughness = 0.92
	_mat_sail.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color("#343840")
	_mat_iron.roughness = 0.52
	_mat_iron.metallic = 0.72

	_mat_gold = StandardMaterial3D.new()
	_mat_gold.albedo_color = Color("#e2b43c")
	_mat_gold.roughness = 0.36
	_mat_gold.metallic = 0.65

	_mat_lava = StandardMaterial3D.new()
	_mat_lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_lava.albedo_color = Color(1.0, 0.42, 0.08)
	_mat_lava.emission_enabled = true
	_mat_lava.emission = Color(1.0, 0.36, 0.05)
	_mat_lava.emission_energy_multiplier = 2.8

	_mat_crystal_a = StandardMaterial3D.new()
	_mat_crystal_a.albedo_color = Color(0.28, 0.95, 0.86, 0.84)
	_mat_crystal_a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_crystal_a.roughness = 0.16
	_mat_crystal_a.metallic = 0.12
	_mat_crystal_a.emission_enabled = true
	_mat_crystal_a.emission = Color(0.20, 0.88, 0.82)
	_mat_crystal_a.emission_energy_multiplier = 1.4

	_mat_crystal_b = StandardMaterial3D.new()
	_mat_crystal_b.albedo_color = Color(0.42, 0.78, 1.0, 0.84)
	_mat_crystal_b.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_crystal_b.roughness = 0.18
	_mat_crystal_b.metallic = 0.14
	_mat_crystal_b.emission_enabled = true
	_mat_crystal_b.emission = Color(0.32, 0.68, 1.0)
	_mat_crystal_b.emission_energy_multiplier = 1.3

	_mat_beacon_white = _make_pbr_mat(BRICK_ALBEDO, BRICK_NORMAL, Color("#efe8d8"), 0.82, 0.04, Vector3(2.0, 2.0, 2.0))
	_mat_beacon_red = _make_pbr_mat(BRICK_ALBEDO, BRICK_NORMAL, Color("#b84236"), 0.84, 0.04, Vector3(2.0, 2.0, 2.0))

	_mat_lantern = StandardMaterial3D.new()
	_mat_lantern.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_lantern.albedo_color = Color(1.0, 0.94, 0.68)
	_mat_lantern.emission_enabled = true
	_mat_lantern.emission = Color(1.0, 0.88, 0.50)
	_mat_lantern.emission_energy_multiplier = 3.6

func _make_pbr_mat(albedo_path: String, normal_path: String, tint: Color,
		rough: float, met: float, uv_sc: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = met
	m.uv1_triplanar = true
	m.uv1_scale = uv_sc
	if ResourceLoader.exists(albedo_path):
		m.albedo_texture = load(albedo_path) as Texture2D
	if normal_path != "" and ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path) as Texture2D
		m.normal_scale = 0.8
	return m

func _build_catalogs() -> void:
	_islands.clear()
	_lighthouses.clear()
	_chest_entries.clear()

	for isl in WorldMap.ocean_islands():
		var entry := isl.duplicate()
		entry["node"] = null
		_islands.append(entry)
		var iid := String(isl["id"])
		var ipos: Vector2 = isl["pos"]
		if ISLAND_CHESTS.has(iid):
			var cdef: Dictionary = ISLAND_CHESTS[iid]
			var cpos2: Vector2 = ipos + (cdef["offset"] as Vector2)
			var ch_y := maxf(world_map.get_height(cpos2.x, cpos2.y), 1.5)
			var centry := cdef.duplicate()
			centry["island_id"] = iid
			centry["pos"] = cpos2
			centry["pos3"] = Vector3(cpos2.x, ch_y, cpos2.y)
			centry["lid"] = null
			_chest_entries.append(centry)
		if StringName(isl["kind"]) == &"lighthouse":
			_lighthouses.append({
				"id": "farol_rochedo", "nome": "Farol do Rochedo",
				"pos": ipos, "accent": Color(1.0, 0.90, 0.52),
				"node": null, "beam": null, "beam_mat": null,
			})

	# Encontra a borda exata da falésia/costa para cada um dos 3 Faróis Costeiros continentais.
	for seed_def in COASTAL_LIGHTHOUSE_SEEDS:
		var spot := _find_coastal_point(seed_def["from"] as Vector2, (seed_def["dir"] as Vector2).normalized())
		if spot != Vector2.INF:
			_lighthouses.append({
				"id": String(seed_def["id"]),
				"nome": String(seed_def["nome"]),
				"pos": spot,
				"accent": seed_def["accent"] as Color,
				"node": null, "beam": null, "beam_mat": null,
			})

func _find_coastal_point(start: Vector2, dir: Vector2) -> Vector2:
	var last_land := Vector2.INF
	for step_i in 90:
		var p := start + dir * (float(step_i) * 32.0)
		if absf(p.x) > world_map.config.world_width * 0.48 or absf(p.y) > world_map.config.world_depth * 0.48:
			break
		var h := world_map.get_height_fast(p.x, p.y)
		if h >= 4.5:
			last_land = p
		elif h < 0.0 and last_land != Vector2.INF:
			return last_land
	return last_land

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -240; _prompt_panel.offset_right = 240
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.03, 0.035, 0.05, 0.90), AETHRA_THEME.GOLD_BRIGHT, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

func _unhandled_input(event: InputEvent) -> void:
	if _near_chest.is_empty() or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if ke.pressed and not ke.echo and ke.keycode == KEY_E:
		_open_island_chest(_near_chest)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	# Rotação contínua e suave dos feixes de luz dos faróis.
	var night_f := clampf(WorldAtmosphere.global_night_factor, 0.0, 1.0)
	var beam_alpha := lerpf(0.09, 0.30, night_f)
	for i in _rotating_beams.size():
		var bm: Node3D = _rotating_beams[i]
		if is_instance_valid(bm):
			bm.rotation.y += delta * 0.55
	for mat in _beam_mats:
		if is_instance_valid(mat):
			var c := mat.albedo_color
			mat.albedo_color = Color(c.r, c.g, c.b, beam_alpha)

	if player == null or world_map == null:
		return
	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Streaming das 4 Ilhas Oceânicas.
	for isl in _islands:
		var d := p2.distance_to(isl["pos"] as Vector2)
		var nd: Node3D = isl["node"]
		if d < ISLAND_LOAD_DIST and nd == null:
			isl["node"] = _spawn_island_props(isl)
		elif d > ISLAND_UNLOAD_DIST and nd != null:
			nd.queue_free()
			isl["node"] = null
			_clear_chest_lid_for_island(String(isl["id"]))

	# Streaming de longo alcance dos Faróis (visíveis de longe no oceano!).
	for lh in _lighthouses:
		var d := p2.distance_to(lh["pos"] as Vector2)
		var nd: Node3D = lh["node"]
		if d < LIGHTHOUSE_LOAD_DIST and nd == null:
			_spawn_lighthouse(lh)
		elif d > LIGHTHOUSE_UNLOAD_DIST and nd != null:
			var bm: Node3D = lh["beam"]
			if bm != null:
				_rotating_beams.erase(bm)
			var bmat: StandardMaterial3D = lh["beam_mat"]
			if bmat != null:
				_beam_mats.erase(bmat)
			nd.queue_free()
			lh["node"] = null
			lh["beam"] = null
			lh["beam_mat"] = null

	# Proximidade com Baú de Ilha.
	var best_c: Dictionary = {}
	var best_d := 4.8
	if not bool(player.get("sailing")) and not bool(player.get("in_interior")):
		for c in _chest_entries:
			var cid := String(c["id"])
			if profile != null and profile.opened_secrets.has(cid):
				continue
			var d := p2.distance_to(c["pos"] as Vector2)
			if d < best_d:
				best_d = d
				best_c = c
	_near_chest = best_c
	if _prompt_panel != null:
		if not _near_chest.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 💎 Abrir %s" % String(_near_chest["nome"])
		else:
			_prompt_panel.visible = false

func _clear_chest_lid_for_island(iid: String) -> void:
	for c in _chest_entries:
		if String(c["island_id"]) == iid:
			c["lid"] = null

func _open_island_chest(c: Dictionary) -> void:
	var cid := String(c["id"])
	if profile == null or profile.opened_secrets.has(cid):
		return
	profile.opened_secrets.append(cid)
	var gold := int(c["gold"])
	var xp := int(c["xp"])
	var mat := String(c["mat"])
	var qty := int(c["qty"])
	profile.add_gold(gold)
	profile.add_xp(xp)
	profile.add_material(mat, qty)
	profile.add_material("cristal", 2)
	profile.add_potion("vida", 2)
	var reward := RewardService.grant("sub_chefe", profile, _rng)
	var drop_txt := ""
	var granted: Array = reward.get("concedidos", [])
	if not granted.is_empty():
		var item_id := String((granted[0] as Dictionary).get("item", ""))
		var idef := ItemCatalog.definition(item_id)
		drop_txt = " · Item Raro: " + (idef.nome if idef != null else item_id)
	var lid = c.get("lid")
	if lid != null and is_instance_valid(lid):
		var tw := create_tween()
		tw.tween_property(lid as Node3D, "rotation:x", -1.45, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var p3: Vector3 = c["pos3"]
	SpellVFX.sparkle_burst(self, p3 + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.88, 0.34), 32, "star")
	profile_changed.emit()
	status_message.emit("💎 %s aberto! +%d Ouro · +%d XP · +%d %s · +2 Poções%s" % [
		String(c["nome"]), gold, xp, qty, mat.capitalize(), drop_txt])

# --- Construção 3D das Ilhas e Faróis ----------------------------------------

func _spawn_island_props(isl: Dictionary) -> Node3D:
	var root := Node3D.new()
	var iid := String(isl["id"])
	var ipos: Vector2 = isl["pos"]
	var kind: StringName = isl["kind"]
	root.name = "Ilha_" + iid
	add_child(root)

	# Doca de madeira para desembarque de barco na enseada da ilha.
	var dock_dir: Vector2 = isl["dock_dir"]
	_build_island_dock(root, ipos, dock_dir, float(isl["radius"]), kind == &"volcanic")

	match kind:
		&"shipwreck":
			_build_shipwreck_island(root, ipos)
		&"atoll":
			_build_crystal_atoll(root, ipos, float(isl["radius"]))
		&"lighthouse":
			_build_lighthouse_island_extras(root, ipos)
		&"volcanic":
			_build_volcanic_islet(root, ipos)

	# Baú de Tesouro Raro da ilha.
	for c in _chest_entries:
		if String(c["island_id"]) == iid:
			_spawn_chest_mesh(root, c)
			break

	return root

func _build_island_dock(parent: Node3D, center: Vector2, dir: Vector2, rad: float, charred: bool) -> void:
	# Encontra o ponto onde a praia mergulha na água (h ~ 0.6 m).
	var shore_pt := center + dir * (rad * 0.72)
	for s in 24:
		var test := center + dir * (rad * 0.45 + float(s) * 4.5)
		var h := world_map.get_height_fast(test.x, test.y)
		if h <= 1.2:
			shore_pt = test
			break
	var dock := Node3D.new()
	dock.position = Vector3(shore_pt.x, 0.85, shore_pt.y)
	dock.rotation.y = atan2(dir.x, dir.y)
	parent.add_child(dock)

	var wmat := _mat_wood_dark if charred else _mat_wood
	# Pranchão principal de 16 m avançando sobre o mar.
	_add_box(dock, Vector3(0.0, 0.0, 5.5), Vector3(3.4, 0.28, 16.0), wmat, true)
	# Estacas de sustentação + cabeços de amarração.
	for pz in [-1.5, 2.5, 6.5, 10.5, 13.0]:
		for px in [-1.45, 1.45]:
			_add_cyl(dock, Vector3(px, -1.6, pz), 0.18, 0.22, 4.2, _mat_wood_dark, false)
	# Poste de lanterna na ponta da doca (guia visual para atracar à noite!).
	_add_cyl(dock, Vector3(1.45, 1.9, 13.0), 0.11, 0.14, 3.8, _mat_wood_dark, false)
	_add_box(dock, Vector3(1.15, 3.6, 13.0), Vector3(0.75, 0.12, 0.12), _mat_iron, false)
	_add_box(dock, Vector3(0.85, 3.25, 13.0), Vector3(0.32, 0.44, 0.32), _mat_lantern, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.80, 0.42); lt.light_energy = 2.4; lt.omni_range = 18.0
	lt.shadow_enabled = false; lt.position = Vector3(0.85, 3.2, 13.0)
	dock.add_child(lt)

func _build_shipwreck_island(parent: Node3D, center: Vector2) -> void:
	# Galeão naufragado inclinado na praia nordeste.
	var wp2 := center + Vector2(36.0, -34.0)
	var wy := maxf(world_map.get_height(wp2.x, wp2.y), 1.2)
	var ship := Node3D.new()
	ship.position = Vector3(wp2.x, wy + 0.6, wp2.y)
	ship.rotation = Vector3(deg_to_rad(6.0), deg_to_rad(-38.0), deg_to_rad(19.0))
	parent.add_child(ship)

	# Quilha, costado e convés do galeão (22 m de comprimento).
	_add_box(ship, Vector3(0.0, 0.6, 0.0), Vector3(5.6, 1.2, 19.5), _mat_wood_dark, true)
	_add_box(ship, Vector3(-2.7, 2.2, 0.0), Vector3(0.45, 2.6, 19.0), _mat_wood, true)
	_add_box(ship, Vector3(2.7, 2.2, 0.0), Vector3(0.45, 2.6, 19.0), _mat_wood, true)
	# Castelo de popa elevado + proa afilada com gurupés.
	_add_box(ship, Vector3(0.0, 3.4, -7.2), Vector3(5.4, 2.2, 5.2), _mat_wood_dark, true)
	_add_box(ship, Vector3(0.0, 2.3, 10.6), Vector3(3.2, 1.8, 3.8), _mat_wood_dark, false)
	var bowsprit := _add_cyl(ship, Vector3(0.0, 3.6, 13.8), 0.14, 0.24, 7.2, _mat_wood, false)
	bowsprit.rotation.x = deg_to_rad(68.0)

	# Costelas de madeira quebradas (detalhe de naufrágio dramático).
	for rz in [-4.0, -1.5, 1.0, 3.5, 6.0]:
		_add_box(ship, Vector3(-2.6, 3.8, rz), Vector3(0.28, 1.5, 0.32), _mat_wood_dark, false)
		_add_box(ship, Vector3(2.6, 3.6, rz), Vector3(0.28, 1.2, 0.32), _mat_wood_dark, false)

	# Mastro principal partido + verga + vela rasgada.
	_add_cyl(ship, Vector3(0.0, 7.5, 1.2), 0.28, 0.38, 13.5, _mat_wood_dark, true)
	var yard := _add_cyl(ship, Vector3(0.0, 11.2, 1.5), 0.14, 0.16, 10.5, _mat_wood, false)
	yard.rotation.z = deg_to_rad(82.0)
	var sail := _add_box(ship, Vector3(0.0, 8.2, 1.8), Vector3(8.6, 5.6, 0.08), _mat_sail, false)
	sail.rotation.z = deg_to_rad(-8.0)
	# Mastro de popa caído atravessado no convés.
	var broken_mast := _add_cyl(ship, Vector3(1.8, 4.2, -3.5), 0.18, 0.24, 9.0, _mat_wood_dark, false)
	broken_mast.rotation = Vector3(deg_to_rad(25.0), 0.0, deg_to_rad(66.0))

	# Caixotes, barris e fogueira de náufrago na areia próxima.
	for off in [Vector2(-12.0, -8.0), Vector2(-10.0, -6.5), Vector2(10.0, -16.0)]:
		var cp: Vector2 = center + off
		var ch := maxf(world_map.get_height(cp.x, cp.y), 1.5)
		_add_box(parent, Vector3(cp.x, ch + 0.55, cp.y), Vector3(1.2, 1.1, 1.2), _mat_wood, true)

	var lbl := _make_island_label("⚓ Ilha do Naufrágio", Vector3(center.x, world_map.get_height(center.x, center.y) + 14.0, center.y), Color(1.0, 0.90, 0.58))
	parent.add_child(lbl)

func _build_crystal_atoll(parent: Node3D, center: Vector2, rad: float) -> void:
	# 16 agrupamentos de megacristais bioluminescentes ao redor do anel do atol!
	var rng := RandomNumberGenerator.new()
	rng.seed = 40417
	for i in 16:
		var ang := float(i) * (TAU / 16.0)
		# Pula o canal navegável ao sudeste (ang ~ 1.10).
		if absf(wrapf(ang - 1.10, -PI, PI)) < 0.36:
			continue
		var dist := rad * rng.randf_range(0.50, 0.70)
		var px := center.x + cos(ang) * dist
		var pz := center.y + sin(ang) * dist
		var py := world_map.get_height(px, pz)
		if py < 1.2:
			continue
		var cmat := _mat_crystal_a if (i % 2 == 0) else _mat_crystal_b
		var cluster := Node3D.new()
		cluster.position = Vector3(px, py - 0.3, pz)
		parent.add_child(cluster)
		for k in 3:
			var h := rng.randf_range(4.2, 10.5) if k == 0 else rng.randf_range(2.2, 5.4)
			var r := h * 0.14
			var prism := _add_cyl(cluster, Vector3(rng.randf_range(-0.9, 0.9), h * 0.45, rng.randf_range(-0.9, 0.9)),
				r * 0.12, r, h, cmat, k == 0, 6)
			prism.rotation = Vector3(rng.randf_range(-0.32, 0.32), rng.randf_range(0.0, TAU), rng.randf_range(-0.32, 0.32))
		if i % 4 == 0:
			var lt := OmniLight3D.new()
			lt.light_color = Color(0.32, 0.96, 0.88)
			lt.light_energy = 2.2; lt.omni_range = 24.0; lt.shadow_enabled = false
			lt.position = Vector3(0.0, 5.5, 0.0)
			cluster.add_child(lt)

	# Arco antigo de pedra na margem oeste da lagoa.
	var ap := center + Vector2(-rad * 0.56, -12.0)
	var ay := maxf(world_map.get_height(ap.x, ap.y), 2.0)
	var arch := Node3D.new()
	arch.position = Vector3(ap.x, ay, ap.y)
	arch.rotation.y = deg_to_rad(18.0)
	parent.add_child(arch)
	_add_box(arch, Vector3(-3.8, 4.0, 0.0), Vector3(1.5, 8.0, 1.5), _mat_stone, true)
	_add_box(arch, Vector3(3.8, 4.0, 0.0), Vector3(1.5, 8.0, 1.5), _mat_stone, true)
	_add_box(arch, Vector3(0.0, 8.3, 0.0), Vector3(9.4, 1.3, 1.8), _mat_stone, true)

	parent.add_child(_make_island_label("💎 Atol de Cristal", Vector3(center.x, 16.0, center.y), Color(0.45, 0.98, 0.92)))

func _build_lighthouse_island_extras(parent: Node3D, center: Vector2) -> void:
	# Casa de pedra do faroleiro ao lado da torre + lanternas de guia descendo até a doca.
	var hp := center + Vector2(-16.0, -8.0)
	var hy := world_map.get_height(hp.x, hp.y)
	var hut := Node3D.new()
	hut.position = Vector3(hp.x, hy, hp.y)
	hut.rotation.y = deg_to_rad(28.0)
	parent.add_child(hut)
	_add_box(hut, Vector3(0.0, 2.1, 0.0), Vector3(6.4, 4.2, 5.2), _mat_brick, true)
	_add_box(hut, Vector3(0.0, 4.6, 0.0), Vector3(7.2, 0.9, 6.0), _mat_beacon_red, false)
	_add_box(hut, Vector3(0.0, 1.8, 2.65), Vector3(1.2, 2.2, 0.14), _mat_wood_dark, false)
	_add_box(hut, Vector3(2.0, 2.3, 2.65), Vector3(1.0, 1.0, 0.14), _mat_lantern, false)

	parent.add_child(_make_island_label("🗼 Rochedo do Farol", Vector3(center.x, world_map.get_height(center.x, center.y) + 31.0, center.y), Color(1.0, 0.92, 0.56)))

func _build_volcanic_islet(parent: Node3D, center: Vector2) -> void:
	# Lago de lava no interior da cratera + 8 obeliscos de basalto ao redor + fumaça/brasas!
	var cy := world_map.get_height(center.x, center.y)
	_add_cyl(parent, Vector3(center.x, cy + 1.8, center.y), 14.5, 14.5, 0.8, _mat_lava, false, 20)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.42, 0.10); lt.light_energy = 4.2; lt.omni_range = 48.0
	lt.shadow_enabled = false; lt.position = Vector3(center.x, cy + 7.5, center.y)
	parent.add_child(lt)

	# Coluna de brasas subindo da cratera.
	var em := GPUParticles3D.new()
	em.position = Vector3(center.x, cy + 2.5, center.y)
	em.amount = 28; em.lifetime = 3.6; em.emitting = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 8.0
	pm.direction = Vector3(0.0, 1.0, 0.0); pm.spread = 22.0
	pm.initial_velocity_min = 3.5; pm.initial_velocity_max = 7.5
	pm.gravity = Vector3(0.4, 0.5, 0.2)
	pm.scale_min = 0.25; pm.scale_max = 0.65
	em.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.85, 0.85)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.albedo_color = Color(1.0, 0.48, 0.12)
	qmat.emission_enabled = true; qmat.emission = Color(1.0, 0.36, 0.06); qmat.emission_energy_multiplier = 2.6
	qm.material = qmat; em.draw_pass_1 = qm
	parent.add_child(em)

	# 8 obeliscos de basalto ao redor da borda da cratera.
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + 0.25
		var px := center.x + cos(ang) * 28.0
		var pz := center.y + sin(ang) * 28.0
		var py := world_map.get_height(px, pz)
		var ob := _add_cyl(parent, Vector3(px, py + 4.0, pz), 0.35, 1.45, 9.2, _mat_basalt, true, 5)
		ob.rotation.z = deg_to_rad(10.0) * (1.0 if i % 2 == 0 else -1.0)

	parent.add_child(_make_island_label("🌋 Ilhota Vulcânica", Vector3(center.x, cy + 19.0, center.y), Color(1.0, 0.56, 0.28)))

func _spawn_lighthouse(lh: Dictionary) -> void:
	var pos2: Vector2 = lh["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	var acc: Color = lh["accent"] as Color
	var root := Node3D.new()
	root.name = "Farol_" + String(lh["id"])
	root.position = Vector3(pos2.x, gh, pos2.y)
	add_child(root)

	# Base octogonal sólida de pedra + 4 faixas alternadas creme/vermelho (26 m de altura!).
	_add_cyl(root, Vector3(0.0, 2.2, 0.0), 4.8, 5.6, 5.2, _mat_stone, true, 10)
	_add_cyl(root, Vector3(0.0, 7.6, 0.0), 4.0, 4.6, 5.8, _mat_beacon_white, true, 12)
	_add_cyl(root, Vector3(0.0, 13.0, 0.0), 3.4, 4.0, 5.4, _mat_beacon_red, true, 12)
	_add_cyl(root, Vector3(0.0, 18.2, 0.0), 2.9, 3.4, 5.2, _mat_beacon_white, true, 12)
	# Galeria de observação + guarda-corpo de ferro.
	_add_cyl(root, Vector3(0.0, 21.1, 0.0), 3.9, 3.6, 0.7, _mat_stone, false, 14)
	_add_cyl(root, Vector3(0.0, 22.0, 0.0), 3.7, 3.7, 0.25, _mat_iron, false, 14)
	# Sala da lanterna brilhante + cúpula vermelha com pináculo dourado.
	_add_cyl(root, Vector3(0.0, 23.2, 0.0), 2.2, 2.2, 3.0, _mat_lantern, false, 12)
	_add_cyl(root, Vector3(0.0, 25.8, 0.0), 0.15, 2.7, 2.6, _mat_beacon_red, false, 12)
	_add_cyl(root, Vector3(0.0, 27.6, 0.0), 0.06, 0.16, 1.8, _mat_gold, false, 8)

	var lt := OmniLight3D.new()
	lt.light_color = acc; lt.light_energy = 5.5; lt.omni_range = 65.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 23.2, 0.0)
	root.add_child(lt)

	# Feixe duplo giratório translúcido visível a longa distância no mar!
	var beam_pivot := Node3D.new()
	beam_pivot.position = Vector3(0.0, 23.2, 0.0)
	beam_pivot.rotation.y = _rng.randf_range(0.0, TAU)
	root.add_child(beam_pivot)

	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bmat.albedo_color = Color(acc.r, acc.g, acc.b, 0.16)
	bmat.emission_enabled = true
	bmat.emission = acc
	bmat.emission_energy_multiplier = 1.6

	for side in [-1.0, 1.0]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 14.0
		cm.bottom_radius = 1.2
		cm.height = 115.0
		cm.radial_segments = 14
		cone.mesh = cm
		cone.material_override = bmat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		cone.position = Vector3(0.0, -5.0, side * 57.5)
		cone.rotation.x = deg_to_rad(95.0) * side
		beam_pivot.add_child(cone)

	lh["node"] = root
	lh["beam"] = beam_pivot
	lh["beam_mat"] = bmat
	_rotating_beams.append(beam_pivot)
	_beam_mats.append(bmat)

func _spawn_chest_mesh(parent: Node3D, c: Dictionary) -> void:
	var p3: Vector3 = c["pos3"]
	var opened := profile != null and profile.opened_secrets.has(String(c["id"]))
	var ch := Node3D.new()
	ch.position = p3
	parent.add_child(ch)
	_add_box(ch, Vector3(0.0, 0.48, 0.0), Vector3(1.55, 0.96, 1.05), _mat_wood_dark, true)
	_add_box(ch, Vector3(0.0, 0.48, 0.54), Vector3(0.28, 0.34, 0.08), _mat_gold, false)
	var lid := Node3D.new()
	lid.position = Vector3(0.0, 0.96, -0.52)
	lid.rotation.x = -1.45 if opened else 0.0
	ch.add_child(lid)
	_add_box(lid, Vector3(0.0, 0.18, 0.52), Vector3(1.62, 0.34, 1.10), _mat_gold, false)
	c["lid"] = lid

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.88, 0.38); lt.light_energy = 1.8; lt.omni_range = 10.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 1.6, 0.0)
	ch.add_child(lt)

func _make_island_label(txt: String, pos: Vector3, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 30
	l.pixel_size = 0.016
	l.outline_size = 6
	l.modulate = col
	l.visibility_range_end = 260.0
	return l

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
