class_name WorldCemeteries
extends Node3D
## Item 4 — Cemitérios Assombrados & Altares de Invocação:
## - 3 Cemitérios / Catacumbas a céu aberto espalhados por Aethra:
##   1. Cemitério Antigo de Asmeridios (Reino Humano · Nv 7)
##   2. Campo das Lápides do Brejo (Pântano Orc · Nv 13)
##   3. Cripta Aberta do Véu Eterno (Terras Sombrias · Nv 19)
## - Pacíficos durante o dia (mas o jogador pode ativar o Altar de Invocação [E] quando quiser!).
## - À noite (e fortalecidos na Lua de Sangue!), despertam automaticamente ondas de
##   Esqueletos/Espectros que guardam o Baú Amaldiçoado — derrotá-los quebra o selo e
##   libera ouro (2× na Lua de Sangue), cristais, relíquia rara/épica e reputação!

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const WorldMonsterScript := preload("res://world/npc/world_monster.gd")

const LOAD_DIST := 320.0
const UNLOAD_DIST := 420.0
const NIGHT_AWAKEN_DIST := 56.0
const COOLDOWN_SECONDS := 240.0

const CEMETERY_DEFS := [
	{
		"id": "cem_asmeridios", "nome": "Cemitério Antigo de Asmeridios",
		"pos": Vector2(-3560.0, 1080.0), "raca": &"humano",
		"lv": 7, "count": 4, "gold": 260, "xp": 210,
		"accent": Color(0.42, 0.96, 0.88),
	},
	{
		"id": "cem_brejo", "nome": "Campo das Lápides do Brejo",
		"pos": Vector2(-2680.0, -1040.0), "raca": &"orc",
		"lv": 13, "count": 5, "gold": 340, "xp": 280,
		"accent": Color(0.56, 0.96, 0.42),
	},
	{
		"id": "cem_veu", "nome": "Cripta Aberta do Véu Eterno",
		"pos": Vector2(3020.0, -820.0), "raca": &"sombrio",
		"lv": 19, "count": 5, "gold": 440, "xp": 360,
		"accent": Color(0.84, 0.48, 1.0),
	},
]

static func cemeteries() -> Array:
	return CEMETERY_DEFS

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _entries: Array[Dictionary] = []
var _near_action: String = "" # "altar" | "chest"
var _near_cem: Dictionary = {}
var _check_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	_rng.randomize()

	_entries.clear()
	for d_any in CEMETERY_DEFS:
		var d: Dictionary = (d_any as Dictionary).duplicate()
		d["node"] = null
		d["seal_node"] = null
		d["mobs"] = []
		d["state"] = "idle" # "idle" | "active" | "unlocked" | "cooldown"
		d["cd"] = 0.0
		d["blood_boost"] = false
		_entries.append(d)

	_build_ui()

func _any_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.keycode != KEY_E:
		return
	if bool(player.get("in_interior")) or bool(player.get("sailing")) or _any_modal_open():
		return
	if _near_cem.is_empty():
		return
	if _near_action == "altar":
		_awaken_cemetery(_near_cem, true)
		get_viewport().set_input_as_handled()
	elif _near_action == "chest":
		_open_cursed_chest(_near_cem)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	for c in _entries:
		if String(c["state"]) == "cooldown":
			c["cd"] = maxf(float(c["cd"]) - delta, 0.0)
			if float(c["cd"]) <= 0.0:
				c["state"] = "idle"
				_set_seal_visible(c, true)

	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")):
		_near_cem = {}
		_near_action = ""
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var is_night := WorldAtmosphere.global_night_factor >= 0.42

	var best_cem: Dictionary = {}
	var best_act := ""
	var best_d := 5.2

	for c in _entries:
		var cp: Vector2 = c["pos"] as Vector2
		var d2 := p2.distance_to(cp)
		var nd = c["node"]
		if nd == null and d2 <= LOAD_DIST:
			_spawn_cemetery(c)
		elif nd != null and d2 >= UNLOAD_DIST:
			_despawn_cemetery(c)

		if c["node"] == null:
			continue

		var st := String(c["state"])
		# Despertar automático à noite ao se aproximar!
		if st == "idle" and is_night and d2 <= NIGHT_AWAKEN_DIST:
			_awaken_cemetery(c, false)
			st = "active"
		elif st == "active":
			if _count_alive_mobs(c) == 0:
				c["state"] = "unlocked"
				_set_seal_visible(c, false)
				var gh := world_map.get_height(cp.x, cp.y)
				SpellVFX.sparkle_burst(self, Vector3(cp.x, gh + 1.8, cp.y - 6.0), c["accent"] as Color, 32, "star")
				status_message.emit("✦ Maldição quebrada no %s! O Baú Amaldiçoado está destravado [E]!" % String(c["nome"]))
				st = "unlocked"

		# Prompts de interação: Altar no centro (0, 0) e Baú Amaldiçoado em (0, -6.0)
		var altar_d := p2.distance_to(cp)
		var chest_d := p2.distance_to(cp + Vector2(0.0, -6.0))
		if st == "idle" and altar_d < best_d:
			best_d = altar_d; best_cem = c; best_act = "altar"
		elif st == "unlocked" and chest_d < best_d:
			best_d = chest_d; best_cem = c; best_act = "chest"

	_near_cem = best_cem
	_near_action = best_act

	if _prompt_panel != null:
		if _near_action == "altar":
			_prompt_panel.visible = true
			var bm_tag := " (🩸 Lua de Sangue: 2× Ouro!)" if WorldAtmosphere.global_blood_moon else ""
			_prompt_label.text = "[E] 🕯 Ativar Altar de Invocação — Despertar Mortos-Vivos%s" % bm_tag
		elif _near_action == "chest":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] ⚰ Abrir Baú Amaldiçoado do %s" % String(_near_cem["nome"])
		else:
			_prompt_panel.visible = false

func _count_alive_mobs(c: Dictionary) -> int:
	var alive := 0
	var mobs: Array = c["mobs"] as Array
	for m in mobs:
		if m != null and is_instance_valid(m):
			var mf = (m as Node).get("fighter")
			if mf == null or not bool(mf.get("dead")):
				alive += 1
	return alive

func _awaken_cemetery(c: Dictionary, manual: bool) -> void:
	if String(c["state"]) != "idle" or c["node"] == null or not is_instance_valid(c["node"]):
		return
	var root := c["node"] as Node3D
	var cp: Vector2 = c["pos"] as Vector2
	var lv := int(c["lv"])
	var count := int(c["count"])
	var is_bm := WorldAtmosphere.global_blood_moon
	c["state"] = "active"
	c["blood_boost"] = is_bm
	_clear_mobs(c)

	var total := count + (1 if is_bm else 0)
	var acc: Color = Color(1.0, 0.24, 0.22) if is_bm else (c["accent"] as Color)
	for i in total:
		var is_lord := (i == total - 1)
		var a := TAU * float(i) / float(total)
		var r := 7.5 + float(i % 2) * 3.0
		var mx := cp.x + cos(a) * r
		var mz := cp.y + sin(a) * r
		var my := world_map.get_height(mx, mz) + 1.0
		var mob := WorldMonsterScript.new()
		var sp := "Imp" if (i % 2 == 0 or is_lord) else "Puglin"
		var mname := ("Senhor Espectral Carmesim" if is_bm else "Guardião Espectral") if is_lord else (
			"Espectro da Cripta" if i % 2 == 0 else "Esqueleto Profanado")
		mob.setup_monster(sp, mname, 3 if is_lord else 2, lv + (3 if is_lord else 0),
			world_map, 95 if is_lord else 42, 1.38 if is_lord else 1.05)
		if is_lord:
			mob.is_boss_tier = true
			mob.boss_title = "Guardião do Cemitério"
		mob.respawn_time = 9999.0
		mob.position = Vector3(mx, my, mz) - root.position
		# Halo espectral brilhante para diferenciar mortos-vivos dos monstros comuns!
		var sl := OmniLight3D.new()
		sl.light_color = acc; sl.light_energy = 2.0; sl.omni_range = 8.0
		sl.shadow_enabled = false; sl.position = Vector3(0.0, 1.4, 0.0)
		mob.add_child(sl)
		root.add_child(mob)
		(c["mobs"] as Array).append(mob)

	var gh := world_map.get_height(cp.x, cp.y)
	SpellVFX.sparkle_burst(self, Vector3(cp.x, gh + 1.5, cp.y), acc, 28, "spark")
	if manual:
		status_message.emit("🕯 Altar profanado no %s! Derrote os %d mortos-vivos para destravar o Baú!" % [String(c["nome"]), total])
	elif is_bm:
		status_message.emit("🩸 LUA DE SANGUE! Horda espectral despertou no %s (2× Ouro no Baú!)" % String(c["nome"]))
	else:
		status_message.emit("👻 A noite despertou os mortos no %s! Purifique o local para abrir o Baú!" % String(c["nome"]))

func _open_cursed_chest(c: Dictionary) -> void:
	if profile == null or String(c["state"]) != "unlocked":
		return
	var cid := String(c["id"])
	var is_bm := bool(c["blood_boost"]) or WorldAtmosphere.global_blood_moon
	var g := int(c["gold"]) * (2 if is_bm else 1)
	var xp := int(c["xp"])
	profile.add_gold(g)
	profile.add_xp(xp)
	profile.add_material("cristal", 3)
	var drop_txt := ""
	var reward := RewardService.grant("sub_chefe" if is_bm else "evento", profile, _rng)
	var granted: Array = reward.get("concedidos", [])
	if not granted.is_empty():
		var iid := String((granted[0] as Dictionary).get("item", ""))
		var idef := ItemCatalog.definition(iid)
		drop_txt = " · Relíquia: " + (idef.nome if idef != null else iid)
	var first_key := "cemetery:" + cid
	if not profile.opened_secrets.has(first_key):
		profile.opened_secrets.append(first_key)
		get_tree().call_group("reputation_sys", "grant_reputation", String(c["raca"]), 140, "Cemitério Purificado")
	profile_changed.emit()

	c["state"] = "cooldown"
	c["cd"] = COOLDOWN_SECONDS
	_set_seal_visible(c, true)
	var cp: Vector2 = c["pos"] as Vector2
	var gh := world_map.get_height(cp.x, cp.y)
	SpellVFX.sparkle_burst(self, Vector3(cp.x, gh + 1.4, cp.y - 6.0), Color(1.0, 0.88, 0.36), 30, "star")
	status_message.emit("⚰ Baú Amaldiçoado purificado! +%d Ouro · +%d XP · +3 Cristais%s" % [g, xp, drop_txt])
	_near_cem = {}
	_near_action = ""

func _set_seal_visible(c: Dictionary, vis: bool) -> void:
	var sn = c.get("seal_node")
	if sn != null and is_instance_valid(sn):
		(sn as Node3D).visible = vis

func _clear_mobs(c: Dictionary) -> void:
	var mobs: Array = c["mobs"] as Array
	for m in mobs:
		if m != null and is_instance_valid(m):
			(m as Node).queue_free()
	mobs.clear()

func _despawn_cemetery(c: Dictionary) -> void:
	_clear_mobs(c)
	if String(c["state"]) == "active":
		c["state"] = "idle"
	var nd = c["node"]
	if nd != null and is_instance_valid(nd):
		(nd as Node).queue_free()
	c["node"] = null
	c["seal_node"] = null

# --- Construtor 3D do Cemitério Assombrado -----------------------------------

func _spawn_cemetery(c: Dictionary) -> void:
	var cp: Vector2 = c["pos"] as Vector2
	var gh := world_map.get_height(cp.x, cp.y)
	var acc: Color = c["accent"] as Color
	var root := Node3D.new()
	root.name = "Cemiterio_" + String(c["id"])
	root.position = Vector3(cp.x, gh, cp.y)
	add_child(root)

	var stone := WorldPBR.make("stone", Color("#787e8a"), 0.94, 0.0, 0.26)
	var dark_stone := WorldPBR.make("brick", Color("#4e525c"), 0.94, 0.0, 0.24)
	var iron := WorldPBR.make("metal", Color("#3a404c"), 0.52, 0.72, 0.38)
	var gold := WorldPBR.make("metal", Color("#e2b24a"), 0.34, 0.78, 0.38)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(acc.r, acc.g, acc.b, 0.52)
	glow.emission_enabled = true; glow.emission = acc; glow.emission_energy_multiplier = 3.0

	# 1. Portão monumental Wall_Arch + Cerca Gótica de Ferro Forjado + Mausoléu Real do kit!
	var kit_p: Array = []
	HouseFactory.place_scaled(kit_p, "Wall_Arch", Vector3(0.0, 0.0, 12.0), 0.0, 1.55)
	for cx in [-13.5, 13.5]:
		for cz in [-12.0, 12.0]:
			HouseFactory.place(kit_p, "Corner_Exterior_Brick", Vector3(cx, 0.0, cz), 0.0)
	# Cerca gótica de ferro nas 4 faces (espaçadas a cada 2,8 m)
	for sx in [-10.8, -7.8, -4.8, 4.8, 7.8, 10.8]:
		HouseFactory.place(kit_p, "Prop_MetalFence_Ornament", Vector3(sx, 0.0, 12.0), 0.0)
	for sx in [-10.8, -7.8, -4.8, -1.8, 1.8, 4.8, 7.8, 10.8]:
		HouseFactory.place(kit_p, "Prop_MetalFence_Simple", Vector3(sx, 0.0, -12.0), PI)
	for sz in [-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0]:
		HouseFactory.place(kit_p, "Prop_MetalFence_Ornament", Vector3(-13.5, 0.0, sz), -PI * 0.5)
		HouseFactory.place(kit_p, "Prop_MetalFence_Ornament", Vector3(13.5, 0.0, sz), PI * 0.5)

	# Mausoléu Gótico real no fundo (-Z = -9.4): 6×4 m de tijolo irregular + porta redonda + telhado + heras!
	var mz := -9.4
	for mx in [-2.0, 0.0, 2.0]:
		if is_zero_approx(mx):
			HouseFactory.place(kit_p, "Wall_UnevenBrick_Door_Round", Vector3(mx, 0.0, mz + 2.0), 0.0)
			HouseFactory.place(kit_p, "DoorFrame_Round_Brick", Vector3(mx, 0.0, mz + 2.0), 0.0)
			HouseFactory.place(kit_p, "Door_8_Round", Vector3(mx, 0.0, mz + 2.0), 0.0)
		else:
			HouseFactory.place(kit_p, "Wall_UnevenBrick_Straight", Vector3(mx, 0.0, mz + 2.0), 0.0)
		HouseFactory.place(kit_p, "Wall_UnevenBrick_Straight", Vector3(mx, 0.0, mz - 2.0), PI)
	for mzs in [-1.0, 1.0]:
		HouseFactory.place(kit_p, "Wall_UnevenBrick_Straight", Vector3(3.0, 0.0, mz + mzs), PI * 0.5)
		HouseFactory.place(kit_p, "Wall_UnevenBrick_Straight", Vector3(-3.0, 0.0, mz + mzs), -PI * 0.5)
	for mcx in [-3.0, 3.0]:
		for mcz in [-2.0, 2.0]:
			HouseFactory.place(kit_p, "Corner_Exterior_Brick", Vector3(mcx, 0.0, mz + mcz), 0.0)
	HouseFactory.place(kit_p, "Roof_RoundTiles_4x6", Vector3(0.0, 3.0, mz), PI * 0.5)
	HouseFactory.place(kit_p, "Roof_Front_Brick4", Vector3(3.0, 3.0, mz), PI * 0.5)
	HouseFactory.place(kit_p, "Roof_Front_Brick4", Vector3(-3.0, 3.0, mz), -PI * 0.5)
	HouseFactory.place(kit_p, "Prop_Vine1", Vector3(-2.1, 2.5, mz + 2.08), 0.0)
	HouseFactory.place(kit_p, "Prop_Vine2", Vector3(2.1, 2.4, mz + 2.08), 0.0)
	HouseFactory.place(kit_p, "Prop_Brick1", Vector3(-4.4, 0.0, 8.2), 0.5)
	HouseFactory.place(kit_p, "Prop_Brick2", Vector3(5.2, 0.0, -5.5), 1.3)
	HouseFactory.place(kit_p, "Prop_Brick4", Vector3(-3.8, 0.0, -4.2), 2.1)
	WorldPresets.spawn_kit_batch(root, kit_p, null, false, 280.0)

	# Colisões do Mausoléu + Caminho de lajotas + Árvores mortas/retorcidas reais + rochas & cogumelos
	var maus_sb := StaticBody3D.new()
	maus_sb.position = Vector3(0.0, 2.2, mz)
	var maus_cs := CollisionShape3D.new()
	var maus_sh := BoxShape3D.new(); maus_sh.size = Vector3(6.2, 4.4, 4.2)
	maus_cs.shape = maus_sh; maus_sb.add_child(maus_cs); root.add_child(maus_sb)

	for pz in [9.2, 5.4, 1.8, -2.8]:
		WorldPresets.spawn_nature(root, "RockPath_Square_Wide", Vector3(0.0, 0.03, pz), 0.0, 1.3)
	WorldPresets.spawn_nature(root, "DeadTree_1", Vector3(-11.4, 0.0, 8.8), 0.4, 1.05, true)
	WorldPresets.spawn_nature(root, "TwistedTree_1", Vector3(11.6, 0.0, 8.5), 1.8, 0.95, false)
	WorldPresets.spawn_nature(root, "DeadTree_3", Vector3(-11.2, 0.0, -8.6), 2.5, 1.15, true)
	WorldPresets.spawn_nature(root, "TwistedTree_2", Vector3(11.4, 0.0, -8.2), 0.9, 1.0, false)
	WorldPresets.spawn_nature(root, "Rock_Medium_1", Vector3(-8.5, 0.0, -9.8), 0.6, 0.72)
	WorldPresets.spawn_nature(root, "Rock_Medium_2", Vector3(8.8, 0.0, -9.4), 1.9, 0.68)
	WorldPresets.spawn_nature(root, "Mushroom_Common", Vector3(-3.8, 0.0, 4.4), 0.4, 1.1)
	WorldPresets.spawn_nature(root, "Mushroom_Common", Vector3(4.1, 0.0, -2.5), 1.5, 1.0)

	# 12 Lápides e cruzes de pedra inclinadas em fileiras
	for i in 12:
		var side_s := -1.0 if i < 6 else 1.0
		var k := i % 6
		var gx := side_s * (5.2 + float(k % 2) * 3.8)
		var gz: float = 7.2 - floor(float(k) * 0.5) * 4.8
		var slab := _add_box(root, Vector3(gx, 0.85, gz), Vector3(0.92, 1.65, 0.24), stone, false)
		slab.rotation.z = side_s * (0.06 + float(k % 3) * 0.04)
		if k % 2 == 0:
			_add_box(root, Vector3(gx, 1.82, gz), Vector3(0.62, 0.16, 0.20), dark_stone, false)

	# Pedestal + Baú Amaldiçoado + Selo Espectral diante do Mausoléu (-Z = -5.6)
	_add_box(root, Vector3(0.0, 0.35, -6.0), Vector3(2.2, 0.70, 1.6), stone, true)
	_add_box(root, Vector3(0.0, 1.05, -6.0), Vector3(1.35, 0.72, 0.85), gold, true)

	var seal := _add_cyl(root, Vector3(0.0, 1.35, -6.0), 1.35, 1.35, 2.4, glow, false)
	seal.visible = (String(c["state"]) != "unlocked")
	c["seal_node"] = seal

	# Altar de Invocação no centro (0, 0) + 2 braseiros noturnos
	_add_cyl(root, Vector3(0.0, 0.28, 0.0), 2.2, 2.6, 0.56, dark_stone, true)
	_add_box(root, Vector3(0.0, 1.05, 0.0), Vector3(1.4, 1.0, 1.0), stone, true)
	_add_cyl(root, Vector3(0.0, 1.62, 0.0), 0.35, 0.45, 0.25, glow, false)

	for bx in [-4.5, 4.5]:
		_add_cyl(root, Vector3(bx, 0.85, 11.4), 0.35, 0.45, 1.7, iron, false)
		_add_cyl(root, Vector3(bx, 1.85, 11.4), 0.10, 0.28, 0.55, glow, false)
		var blt := OmniLight3D.new()
		blt.light_color = acc; blt.light_energy = 2.8; blt.omni_range = 20.0
		blt.shadow_enabled = false; blt.position = Vector3(bx, 2.3, 11.4)
		blt.add_to_group("night_light")
		blt.set_meta("base_energy", 2.8); blt.set_meta("day_ratio", 0.25)
		root.add_child(blt)

	var lbl := Label3D.new()
	lbl.text = "⚰ %s (Nv %d)\nAltar de Invocação [E]" % [String(c["nome"]), int(c["lv"])]
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = acc.lightened(0.18); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 5.8, 0.0); lbl.visibility_range_end = 78.0
	root.add_child(lbl)

	c["node"] = root

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -270; _prompt_panel.offset_right = 270
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.76, 0.46, 1.0), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)
	_prompt_label = AETHRA_THEME.label("", 13, Color(0.92, 0.86, 1.0))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

func _make_mat(col: Color, rough: float = 0.90, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = metal
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new(); sh.size = size
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 10
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new(); sh.radius = maxf(rt, rb); sh.height = h
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi
