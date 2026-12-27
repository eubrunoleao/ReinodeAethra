class_name WorldOceans
extends Node3D
## Pacote 3 (parte 1) — Oceanos Vivos de Aethra:
## - 8 Naufrágios Submersos Resgatáveis ([E] direto do barco [B] ou nadando):
##   casco inclinado, mastro partido, caixas boiando, boia sinalizadora e pilar turquesa
##   subaquático visível de longe! Rende ouro, materiais raros e relíquias salvas no perfil.
## - 6 Bancos de Peixes Raros (Recifes Luminosos):
##   cardumes 3D animados nadando em círculos sob a superfície com brilho dourado;
##   interagir com [E] (do barco ou margem) garante +2 Peixes Raros e +2 Peixes!

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const SeaSerpentBossScript := preload("res://world/npc/sea_serpent_boss.gd")

const LOAD_DIST := 520.0
const UNLOAD_DIST := 660.0
const SERPENT_LOAD_DIST := 440.0
const SERPENT_UNLOAD_DIST := 580.0
const INTERACT_DIST := 17.5
const SHOAL_RESPAWN := 95.0

const SEA_SERPENT_DEF := {
	"id": "boss_leviata_mares",
	"nome": "Leviatã dos Mares",
	"pos": Vector2(-3950.0, 260.0),
	"level": 28,
}

const WRECK_DEFS := [
	{
		"id": "wreck_lago", "nome": "Caravela Submersa do Lago",
		"pos": Vector2(-240.0, -320.0), "water_hint": "lake",
		"gold": 260, "xp": 160, "mat": "madeira", "qty": 6, "cristal": 2,
	},
	{
		"id": "wreck_sul_o", "nome": "Galeão de Asmeridios",
		"pos": Vector2(-3820.0, 2120.0), "water_hint": "ocean",
		"gold": 320, "xp": 190, "mat": "ferro", "qty": 5, "cristal": 2,
	},
	{
		"id": "wreck_cabo_w", "nome": "Fragata do Cabo Oeste",
		"pos": Vector2(-4180.0, 740.0), "water_hint": "ocean",
		"gold": 350, "xp": 210, "mat": "tecido", "qty": 5, "cristal": 2,
	},
	{
		"id": "wreck_atol", "nome": "Barco dos Mercadores Élficos",
		"pos": Vector2(-3640.0, -2120.0), "water_hint": "ocean",
		"gold": 380, "xp": 230, "mat": "cristal", "qty": 4, "cristal": 2,
	},
	{
		"id": "wreck_norte", "nome": "Navio Quebra-Gelo de Eldros",
		"pos": Vector2(1820.0, -3380.0), "water_hint": "ocean",
		"gold": 400, "xp": 240, "mat": "ferro", "qty": 6, "cristal": 3,
	},
	{
		"id": "wreck_farol", "nome": "Corsário do Rochedo",
		"pos": Vector2(3680.0, -2140.0), "water_hint": "ocean",
		"gold": 410, "xp": 250, "mat": "minerio", "qty": 6, "cristal": 3,
	},
	{
		"id": "wreck_leste", "nome": "Veleiro do Véu Sombrio",
		"pos": Vector2(4160.0, 380.0), "water_hint": "ocean",
		"gold": 420, "xp": 260, "mat": "tecido", "qty": 6, "cristal": 3,
	},
	{
		"id": "wreck_vulcao", "nome": "Encouraçado das Cinzas",
		"pos": Vector2(2620.0, 2940.0), "water_hint": "ocean",
		"gold": 460, "xp": 290, "mat": "ferro", "qty": 7, "cristal": 4,
	},
]

const SHOAL_DEFS := [
	{"id": "shoal_lago_e",  "nome": "Cardume Dourado do Lago",    "pos": Vector2(260.0, -80.0)},
	{"id": "shoal_sul",     "nome": "Recife da Costa Sul",        "pos": Vector2(-2120.0, 2760.0)},
	{"id": "shoal_oeste",   "nome": "Banco dos Atuns do Oeste",   "pos": Vector2(-4120.0, -520.0)},
	{"id": "shoal_norte",   "nome": "Cardume Lunar de Elysiania", "pos": Vector2(-1480.0, -3320.0)},
	{"id": "shoal_leste",   "nome": "Recife das Pérolas Leste",   "pos": Vector2(4080.0, -840.0)},
	{"id": "shoal_draco",   "nome": "Cardume das Águas Quentes",  "pos": Vector2(980.0, 3140.0)},
]

static func shipwrecks() -> Array:
	return WRECK_DEFS

static func fish_shoals() -> Array:
	return SHOAL_DEFS

static func sea_serpent_spot() -> Dictionary:
	return SEA_SERPENT_DEF

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _wrecks: Array[Dictionary] = []
var _shoals: Array[Dictionary] = []
var _serpent_node: Node3D
var _near_wreck: Dictionary = {}
var _near_shoal: Dictionary = {}
var _check_timer: float = 0.0
var _anim_t: float = 0.0
var _rng := RandomNumberGenerator.new()

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	_rng.randomize()
	add_to_group("ocean_interact")
	_init_catalogs()
	_build_ui()

func _init_catalogs() -> void:
	_wrecks.clear()
	for w_any in WRECK_DEFS:
		var w: Dictionary = (w_any as Dictionary).duplicate()
		var p2: Vector2 = w["pos"] as Vector2
		var wy := _water_y_at(p2, String(w.get("water_hint", "ocean")))
		w["world_pos"] = Vector3(p2.x, wy, p2.y)
		w["node"] = null
		_wrecks.append(w)

	_shoals.clear()
	for s_any in SHOAL_DEFS:
		var s: Dictionary = (s_any as Dictionary).duplicate()
		var p2: Vector2 = s["pos"] as Vector2
		var wy := _water_y_at(p2, "lake" if p2.length() < 700.0 else "ocean")
		s["world_pos"] = Vector3(p2.x, wy, p2.y)
		s["node"] = null
		s["ring_pivot"] = null
		s["respawn"] = 0.0
		_shoals.append(s)

func _water_y_at(p2: Vector2, hint: String) -> float:
	if world_map != null:
		var wl := world_map.get_water_level(p2.x, p2.y)
		if wl > -100.0:
			return wl
		if hint == "lake":
			return float(world_map.lake.get("nivel", 3.5))
	return 0.0

func _is_wreck_salvaged(wid: String) -> bool:
	return profile != null and profile.opened_secrets.has("wreck:" + wid)

## Chamado pelo SailingSystem ao apertar [E] no barco (evita desembarcar quando há naufrágio/cardume!).
func try_interact_from_boat() -> bool:
	if not _near_wreck.is_empty():
		_salvage_wreck(_near_wreck)
		return true
	if not _near_shoal.is_empty():
		_fish_shoal(_near_shoal)
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.keycode != KEY_E:
		return
	if bool(player.get("in_interior")) or bool(player.get("sailing")):
		return
	if try_interact_from_boat():
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return
	_anim_t += delta

	# Gira suavemente os cardumes de peixes visíveis na água
	for s in _shoals:
		if float(s["respawn"]) > 0.0:
			s["respawn"] = maxf(float(s["respawn"]) - delta, 0.0)
			if float(s["respawn"]) <= 0.0 and s["node"] != null and is_instance_valid(s["node"]):
				(s["node"] as Node3D).visible = true
		var rp = s["ring_pivot"]
		if rp != null and is_instance_valid(rp):
			(rp as Node3D).rotation.y += delta * 1.45

	_check_timer += delta
	if _check_timer < 0.20:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")):
		_near_wreck = {}
		_near_shoal = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Streaming de Naufrágios
	var bw: Dictionary = {}
	var bwd := INTERACT_DIST
	for w in _wrecks:
		var wp: Vector3 = w["world_pos"] as Vector3
		var d2 := p2.distance_to(Vector2(wp.x, wp.z))
		var nd = w["node"]
		var done := _is_wreck_salvaged(String(w["id"]))
		if nd == null and not done and d2 <= LOAD_DIST:
			w["node"] = _spawn_wreck_3d(w)
		elif nd != null and (d2 >= UNLOAD_DIST or done):
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			w["node"] = null
		if not done and d2 < bwd:
			bwd = d2
			bw = w
	_near_wreck = bw

	# Streaming de Cardumes Raros
	var bs: Dictionary = {}
	var bsd := INTERACT_DIST
	for s in _shoals:
		var sp: Vector3 = s["world_pos"] as Vector3
		var d2 := p2.distance_to(Vector2(sp.x, sp.z))
		var nd = s["node"]
		if nd == null and d2 <= LOAD_DIST:
			var built := _spawn_shoal_3d(s)
			s["node"] = built["root"]
			s["ring_pivot"] = built["pivot"]
			(s["node"] as Node3D).visible = float(s["respawn"]) <= 0.0
		elif nd != null and d2 >= UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			s["node"] = null
			s["ring_pivot"] = null
		if float(s["respawn"]) <= 0.0 and d2 < bsd:
			bsd = d2
			bs = s
	_near_shoal = bs

	# Streaming do Chefe Marinho (Leviatã dos Mares — Oceano Oeste)
	var serpent_pos2: Vector2 = SEA_SERPENT_DEF["pos"] as Vector2
	var sd2 := p2.distance_to(serpent_pos2)
	if (_serpent_node == null or not is_instance_valid(_serpent_node)) and sd2 <= SERPENT_LOAD_DIST:
		_serpent_node = null
		var boss = SeaSerpentBossScript.new()
		boss.setup_serpent(world_map, Vector3(serpent_pos2.x, 0.0, serpent_pos2.y), int(SEA_SERPENT_DEF["level"]))
		boss.defeated.connect(_on_serpent_defeated)
		add_child(boss)
		_serpent_node = boss
	elif _serpent_node != null and is_instance_valid(_serpent_node) and sd2 >= SERPENT_UNLOAD_DIST:
		_serpent_node.queue_free()
		_serpent_node = null

	if _prompt_panel != null:
		if not _near_wreck.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] ⚓ Resgatar Naufrágio: %s" % String(_near_wreck["nome"])
		elif not _near_shoal.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🐟 Pescar no %s (+Peixe Raro!)" % String(_near_shoal["nome"])
		else:
			_prompt_panel.visible = false

# --- Interações: Resgatar Naufrágio & Pescar em Cardume ----------------------

func _salvage_wreck(w: Dictionary) -> void:
	if profile == null:
		return
	var wid := String(w["id"])
	if _is_wreck_salvaged(wid):
		return
	profile.opened_secrets.append("wreck:" + wid)
	var g := int(w["gold"])
	var xp := int(w["xp"])
	var mat_id := String(w["mat"])
	var qty := int(w["qty"])
	var cry := int(w["cristal"])
	profile.add_gold(g)
	profile.add_xp(xp)
	profile.add_material(mat_id, qty)
	profile.add_material("cristal", cry)
	var drop_txt := ""
	var reward := RewardService.grant("evento", profile, _rng)
	var granted: Array = reward.get("concedidos", [])
	if not granted.is_empty():
		var iid := String((granted[0] as Dictionary).get("item", ""))
		var idef := ItemCatalog.definition(iid)
		drop_txt = " · Relíquia: " + (idef.nome if idef != null else iid)
	profile_changed.emit()

	var wp: Vector3 = w["world_pos"] as Vector3
	SpellVFX.sparkle_burst(self, wp + Vector3(0.0, 2.0, 0.0), Color(0.32, 0.96, 1.0), 30, "star")
	if w["node"] != null and is_instance_valid(w["node"]):
		(w["node"] as Node).queue_free()
		w["node"] = null
	_near_wreck = {}
	status_message.emit("⚓ %s resgatado! +%d Ouro · +%d XP · +%d %s · +%d Cristal%s" % [
		String(w["nome"]), g, xp, qty, mat_id.capitalize(), cry, drop_txt])

func _fish_shoal(s: Dictionary) -> void:
	if profile == null or float(s["respawn"]) > 0.0:
		return
	s["respawn"] = SHOAL_RESPAWN
	if s["node"] != null and is_instance_valid(s["node"]):
		(s["node"] as Node3D).visible = false
	profile.add_material("peixe_raro", 2)
	profile.add_material("peixe", 2)
	profile.add_xp(55)
	profile_changed.emit()
	var sp: Vector3 = s["world_pos"] as Vector3
	SpellVFX.sparkle_burst(self, sp + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.90, 0.40), 20, "star")
	_near_shoal = {}
	status_message.emit("🐟 Pesca farta no %s! +2 Peixe Raro · +2 Peixe · +55 XP" % String(s["nome"]))

func _on_serpent_defeated(_mname: String, _xp: int, _loot: String) -> void:
	profile_changed.emit()

# --- Modelos 3D dos Naufrágios e Cardumes ------------------------------------

func _spawn_wreck_3d(w: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Wreck_" + String(w["id"])
	root.position = w["world_pos"] as Vector3
	add_child(root)

	var wood := WorldPBR.make("wood", Color("#5e4228"), 0.88, 0.0, 0.30)
	var wood_wet := WorldPBR.make("wood", Color("#402d1c"), 0.70, 0.0, 0.28)
	var sail := _make_mat(Color("#c4baa4"), 0.92)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.24, 0.94, 1.0, 0.36)
	glow.emission_enabled = true; glow.emission = Color(0.20, 0.92, 1.0); glow.emission_energy_multiplier = 3.0

	# Proa de galeão naufragado (madeira PBR molhada) + mastro partido + caixas reais boiando + recife de rochas!
	var hull := _add_box(root, Vector3(0.0, 0.25, 0.0), Vector3(3.4, 2.2, 6.2), wood_wet)
	hull.rotation = Vector3(0.32, 0.4, 0.26)
	var mast := _add_cyl(root, Vector3(0.4, 2.8, -0.5), 0.14, 0.22, 6.4, wood)
	mast.rotation = Vector3(0.28, 0.0, 0.24)
	var torn_sail := _add_box(root, Vector3(1.1, 3.6, -0.2), Vector3(2.2, 2.4, 0.08), sail)
	torn_sail.rotation = Vector3(0.22, 0.2, 0.28)
	# Caixotes reais do kit medieval flutuando + rochas de recife emergindo ao redor
	WorldPresets.spawn_kit(root, "Prop_Crate", Vector3(-3.4, -0.25, 2.1), 0.6, Vector3(1.05, 1.05, 1.05), false, null, Vector3(0.18, 0.6, 0.12))
	WorldPresets.spawn_kit(root, "Prop_Crate", Vector3(2.9, -0.22, 3.2), -0.9, Vector3(0.95, 0.95, 0.95), false, null, Vector3(-0.14, -0.9, 0.20))
	WorldPresets.spawn_nature(root, "Rock_Medium_1", Vector3(-4.2, -0.8, -2.5), 0.4, 1.35)
	WorldPresets.spawn_nature(root, "Rock_Medium_2", Vector3(3.8, -0.9, -2.1), 1.8, 1.25)

	# Pilar turquesa subaquático luminoso sinalizando o tesouro resgatável!
	_add_cyl(root, Vector3(0.0, 6.5, 0.0), 0.55, 1.4, 14.0, glow)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.24, 0.96, 1.0); lt.light_energy = 3.2; lt.omni_range = 32.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 2.4, 0.0)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "⚓ %s\n[E] Resgatar Tesouro" % String(w["nome"])
	lbl.pixel_size = 0.011; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.56, 0.98, 1.0); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 6.2, 0.0); lbl.visibility_range_end = 140.0
	root.add_child(lbl)
	return root

func _spawn_shoal_3d(s: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Shoal_" + String(s["id"])
	root.position = s["world_pos"] as Vector3
	add_child(root)

	var pivot := Node3D.new()
	root.add_child(pivot)

	var fish_mat := StandardMaterial3D.new()
	fish_mat.albedo_color = Color(1.0, 0.84, 0.34)
	fish_mat.roughness = 0.25; fish_mat.metallic = 0.55
	fish_mat.emission_enabled = true; fish_mat.emission = Color(1.0, 0.76, 0.22); fish_mat.emission_energy_multiplier = 1.6

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.60, 0.96, 1.0, 0.34)
	_add_cyl(root, Vector3(0.0, 0.08, 0.0), 4.6, 4.6, 0.06, ring_mat)

	for i in 7:
		var a := TAU * float(i) / 7.0
		var r := 2.4 + float(i % 2) * 1.15
		var fnode := _add_box(pivot, Vector3(cos(a) * r, 0.16, sin(a) * r), Vector3(0.24, 0.20, 0.72), fish_mat)
		fnode.rotation.y = -a

	var lbl := Label3D.new()
	lbl.text = "🐟 %s [E]" % String(s["nome"])
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.92, 0.52); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 2.2, 0.0); lbl.visibility_range_end = 110.0
	root.add_child(lbl)
	return {"root": root, "pivot": pivot}

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -240; _prompt_panel.offset_right = 240
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.36, 0.94, 1.0), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)
	_prompt_label = AETHRA_THEME.label("", 13, Color(0.86, 0.98, 1.0))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

func _make_mat(col: Color, rough: float = 0.88) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 10
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
