class_name WorldVillageRaids
extends Node3D
## Item 6 — Vilas Dinâmicas (Invasão e Reconstrução):
## - Periodicamente (ou via painel de Eventos [J] -> tecla [8]), uma das 12 aldeias
##   menores de Aethra sofre invasão de Orcs/Sombrios com chamas, fumaça e invasores 3D!
## - Se o jogador defender e derrotar a horda antes do tempo acabar: salva a aldeia e
##   recebe +320 Ouro, +280 XP, +160 Reputação e relíquia!
## - Se a aldeia cair: entra em Estado Arruinado (persistido no save!) com destroços,
##   brasas, fumaça e um Marco de Reconstrução [E] onde o jogador doa 10 Madeira + 10 Pedra
##   para reconstruí-la, ganhando +220 Reputação e +3% desconto extra permanente nos mercadores!

signal status_message(text: String)
signal profile_changed
signal waypoint_requested(pos2: Vector2, label_name: String)
signal raid_state_changed(active: bool, pos2: Vector2, title: String, col: Color)
signal ruined_villages_changed(ruined_ids: Array)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const WorldMonsterScript := preload("res://world/npc/world_monster.gd")

const RAID_DURATION := 240.0
const RUIN_LOAD_DIST := 320.0
const RUIN_UNLOAD_DIST := 420.0
const REBUILD_WOOD := 10
const REBUILD_STONE := 10

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _villages: Array[Dictionary] = []
var _ruin_nodes: Dictionary = {} # village_id -> Node3D
var _active_raid: Dictionary = {}
var _raid_node: Node3D
var _raid_mobs: Array = []
var _raid_mobs_spawned: bool = false
var _raid_timer: float = 0.0
var _next_auto_raid: float = 480.0
var _check_timer: float = 0.0
var _near_ruin: Dictionary = {}
var _modal_ruin: Dictionary = {}
var _was_captured: bool = false
var _rng := RandomNumberGenerator.new()

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	_rng.randomize()
	_next_auto_raid = _rng.randf_range(460.0, 720.0)
	add_to_group("modal_ui")
	add_to_group("village_raids_sys")

	_villages.clear()
	for s in SettlementData.settlements():
		if String(s["tipo"]) == "aldeia":
			_villages.append(s.duplicate())

	_build_ui()
	_emit_ruined_list()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func refresh_from_profile() -> void:
	_clear_all_ruin_nodes()
	_emit_ruined_list()

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _is_ruined(vid: String) -> bool:
	return profile != null and profile.ruined_villages.has(vid)

func _emit_ruined_list() -> void:
	if profile != null:
		ruined_villages_changed.emit(profile.ruined_villages.duplicate())

## Inicia uma invasão em uma aldeia (chamado automaticamente ou pelo painel [J] tecla [8]).
func start_village_raid(prefer_near_player: bool = true) -> void:
	if _villages.is_empty():
		return
	if not _active_raid.is_empty():
		var ap: Vector2 = _active_raid["pos"] as Vector2
		waypoint_requested.emit(ap, "🔥 Invasão: " + String(_active_raid["nome"]))
		status_message.emit("🔥 Já há uma invasão ativa em %s! Destino marcado no mapa." % String(_active_raid["nome"]))
		return

	var candidates: Array[Dictionary] = []
	for v in _villages:
		if not _is_ruined(String(v["id"])):
			candidates.append(v)
	if candidates.is_empty():
		status_message.emit("Todas as aldeias disponíveis já estão arruinadas — reconstrua uma com [E]!")
		return

	var chosen: Dictionary = candidates[0]
	if prefer_near_player and player != null:
		var p2 := Vector2(player.global_position.x, player.global_position.z)
		var best_d := INF
		for c in candidates:
			var d := p2.distance_to(c["pos"] as Vector2)
			if d < best_d:
				best_d = d
				chosen = c
	else:
		chosen = candidates[_rng.randi() % candidates.size()]

	_active_raid = chosen.duplicate()
	_raid_timer = RAID_DURATION
	_raid_mobs_spawned = false
	_clear_raid_visuals()

	var pos2: Vector2 = chosen["pos"] as Vector2
	var title := "Invasão em %s" % String(chosen["nome"])
	raid_state_changed.emit(true, pos2, title, Color(1.0, 0.36, 0.22))
	if prefer_near_player:
		waypoint_requested.emit(pos2, "🔥 " + title)
	status_message.emit("🔥 ALERTA! Saqueadores atacam %s! Defenda a aldeia antes que caia em ruínas (4 min)!" % String(chosen["nome"]))

## Simula imediatamente a queda de uma aldeia para testar o fluxo de Reconstrução!
func simulate_raid_fall() -> void:
	if not _active_raid.is_empty():
		_fail_active_raid()
		return
	var target_v: Dictionary = {}
	var best_d := INF
	var p2 := Vector2(player.global_position.x, player.global_position.z) if player != null else Vector2.ZERO
	for v in _villages:
		if _is_ruined(String(v["id"])):
			continue
		var d := p2.distance_to(v["pos"] as Vector2)
		if d < best_d:
			best_d = d
			target_v = v
	if target_v.is_empty():
		status_message.emit("Já existe uma aldeia arruinada esperando sua reconstrução!")
		return
	_active_raid = target_v.duplicate()
	_fail_active_raid()
	waypoint_requested.emit(target_v["pos"] as Vector2, "🏚 Reconstruir: " + String(target_v["nome"]))

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_E and not _near_ruin.is_empty():
		if not bool(player.get("in_interior")) and not bool(player.get("sailing")) and not _any_other_modal_open():
			_open_rebuild_modal(_near_ruin)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	if _active_raid.is_empty():
		_next_auto_raid -= delta
		if _next_auto_raid <= 0.0:
			_next_auto_raid = _rng.randf_range(540.0, 820.0)
			start_village_raid(false)
	else:
		_raid_timer -= delta
		if _raid_timer <= 0.0:
			_fail_active_raid()

	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")) or is_open():
		_near_ruin = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Gerencia invasão ativa (spawn dos invasores ao se aproximar e checagem de vitória)
	if not _active_raid.is_empty():
		var rp: Vector2 = _active_raid["pos"] as Vector2
		var rd := p2.distance_to(rp)
		if not _raid_mobs_spawned and rd <= 240.0:
			_spawn_raid_encounter(_active_raid)
		elif _raid_mobs_spawned and _count_alive_raiders() == 0:
			_win_active_raid()

	# Streaming de ruínas das aldeias destruídas
	var best_ruin: Dictionary = {}
	var best_d := 8.5
	for v in _villages:
		var vid := String(v["id"])
		var vp: Vector2 = v["pos"] as Vector2
		var d2 := p2.distance_to(vp)
		var ruined := _is_ruined(vid)
		var has_nd := _ruin_nodes.has(vid)
		if ruined and not has_nd and d2 <= RUIN_LOAD_DIST:
			_ruin_nodes[vid] = _spawn_ruin_visual(v)
		elif has_nd and (not ruined or d2 >= RUIN_UNLOAD_DIST):
			var nd = _ruin_nodes[vid]
			if nd != null and is_instance_valid(nd):
				(nd as Node).queue_free()
			_ruin_nodes.erase(vid)
		if ruined and d2 < best_d:
			best_d = d2
			best_ruin = v
	_near_ruin = best_ruin

	if _prompt_panel != null:
		if not _near_ruin.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🔨 Reconstruir %s (Doar Madeira & Pedra)" % String(_near_ruin["nome"])
		else:
			_prompt_panel.visible = false

func _spawn_raid_encounter(v: Dictionary) -> void:
	_clear_raid_visuals()
	_raid_mobs_spawned = true
	var vp: Vector2 = v["pos"] as Vector2
	var gh := world_map.get_height(vp.x, vp.y)

	_raid_node = Node3D.new()
	_raid_node.name = "Invasao_" + String(v["id"])
	_raid_node.position = Vector3(vp.x, gh, vp.y)
	add_child(_raid_node)

	# Sinalizador de incêndio + chamas nos arredores da praça
	var fire_m := StandardMaterial3D.new()
	fire_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_m.albedo_color = Color(1.0, 0.42, 0.12)
	fire_m.emission_enabled = true; fire_m.emission = Color(1.0, 0.34, 0.08); fire_m.emission_energy_multiplier = 3.6
	for fi in 4:
		var a := TAU * float(fi) / 4.0 + 0.4
		_add_cyl(_raid_node, Vector3(cos(a) * 8.5, 1.0, sin(a) * 8.5), 0.14, 0.65, 2.0, fire_m, false)
	var beacon_m := StandardMaterial3D.new()
	beacon_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_m.albedo_color = Color(1.0, 0.34, 0.14, 0.28)
	_add_cyl(_raid_node, Vector3(0.0, 22.0, 0.0), 0.9, 2.2, 44.0, beacon_m, false)

	var lv := 10
	var raca := StringName(v["raca"])
	if raca == &"draconiano" or raca == &"sombrio":
		lv = 17
	elif raca == &"anao" or raca == &"elfo":
		lv = 13

	var count := 5
	for i in count:
		var is_cmd := (i == count - 1)
		var a := TAU * float(i) / float(count)
		var r := 9.0 if not is_cmd else 3.5
		var mx := vp.x + cos(a) * r
		var mz := vp.y + sin(a) * r
		var my := world_map.get_height(mx, mz) + 1.1
		var mob := WorldMonsterScript.new()
		var sp := "Puglin" if (i % 2 == 0 or is_cmd) else "Imp"
		var mname := "Comandante Invasor" if is_cmd else ("Saqueador Orc" if i % 2 == 0 else "Incendiário Sombrio")
		mob.setup_monster(sp, mname, 3 if is_cmd else 2, lv + (3 if is_cmd else 0),
			world_map, 115 if is_cmd else 46, 1.42 if is_cmd else 1.08)
		if is_cmd:
			mob.is_boss_tier = true
			mob.boss_title = "Líder da Invasão"
		mob.respawn_time = 9999.0
		mob.position = Vector3(mx, my, mz) - _raid_node.position
		_raid_node.add_child(mob)
		_raid_mobs.append(mob)

func _count_alive_raiders() -> int:
	var n := 0
	for m in _raid_mobs:
		if m != null and is_instance_valid(m):
			var mf = (m as Node).get("fighter")
			if mf == null or not bool(mf.get("dead")):
				n += 1
	return n

func _win_active_raid() -> void:
	var v := _active_raid.duplicate()
	_active_raid = {}
	_clear_raid_visuals()
	raid_state_changed.emit(false, Vector2.ZERO, "", Color.WHITE)
	if profile != null:
		profile.add_gold(320)
		profile.add_xp(280)
		var drop_txt := ""
		var reward := RewardService.grant("evento", profile, _rng)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var iid := String((granted[0] as Dictionary).get("item", ""))
			var idef := ItemCatalog.definition(iid)
			drop_txt = " · Relíquia: " + (idef.nome if idef != null else iid)
		get_tree().call_group("reputation_sys", "grant_reputation", String(v["raca"]), 160, "Aldeia Defendida")
		profile_changed.emit()
		var vp: Vector2 = v["pos"] as Vector2
		var gh := world_map.get_height(vp.x, vp.y)
		SpellVFX.sparkle_burst(self, Vector3(vp.x, gh + 2.0, vp.y), Color(1.0, 0.90, 0.38), 32, "star")
		status_message.emit("🛡 %s foi salva da invasão! +320 Ouro · +280 XP · +160 Reputação%s" % [String(v["nome"]), drop_txt])

func _fail_active_raid() -> void:
	var v := _active_raid.duplicate()
	_active_raid = {}
	_clear_raid_visuals()
	raid_state_changed.emit(false, Vector2.ZERO, "", Color.WHITE)
	if profile == null or v.is_empty():
		return
	var vid := String(v["id"])
	if not profile.ruined_villages.has(vid):
		profile.ruined_villages.append(vid)
	profile_changed.emit()
	_emit_ruined_list()
	status_message.emit("🏚 %s caiu em ruínas! Leve Madeira e Pedra até o Marco de Reconstrução [E] para erguê-la!" % String(v["nome"]))

func _clear_raid_visuals() -> void:
	_raid_mobs.clear()
	_raid_mobs_spawned = false
	if _raid_node != null and is_instance_valid(_raid_node):
		_raid_node.queue_free()
	_raid_node = null

func _clear_all_ruin_nodes() -> void:
	for vid in _ruin_nodes:
		var nd = _ruin_nodes[vid]
		if nd != null and is_instance_valid(nd):
			(nd as Node).queue_free()
	_ruin_nodes.clear()

# --- Visual de Aldeia Arruinada & Modal de Reconstrução ----------------------

func _spawn_ruin_visual(v: Dictionary) -> Node3D:
	var vp: Vector2 = v["pos"] as Vector2
	var gh := world_map.get_height(vp.x, vp.y)
	var root := Node3D.new()
	root.name = "Ruinas_" + String(v["id"])
	root.position = Vector3(vp.x, gh, vp.y)
	add_child(root)

	var char_wood := WorldPBR.make("wood", Color("#382e28"), 0.96, 0.0, 0.34)
	var ash_stone := WorldPBR.make("brick", Color("#585252"), 0.96, 0.0, 0.28)
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.albedo_color = Color(1.0, 0.36, 0.08)
	ember.emission_enabled = true; ember.emission = Color(1.0, 0.30, 0.06); ember.emission_energy_multiplier = 3.2
	var smoke_m := StandardMaterial3D.new()
	smoke_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_m.albedo_color = Color(0.18, 0.16, 0.18, 0.42)

	# Pilhas reais de destroços do kit medieval (paredes quebradas, tijolos, carroça tombada, caixotes, árvores secas)
	var bricks := ["Prop_Brick1", "Prop_Brick2", "Prop_Brick3", "Prop_Brick4"]
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var rx := cos(a) * 9.5
		var rz := sin(a) * 9.5
		WorldPresets.spawn_kit(root, "Wall_UnevenBrick_Straight", Vector3(rx, -0.85, rz), a,
			Vector3(1.0, 0.65, 1.0), false, ash_stone, Vector3(0.24, a, 0.18))
		WorldPresets.spawn_kit(root, String(bricks[i % bricks.size()]), Vector3(rx + 1.1, 0.0, rz - 0.8), a + 0.7, Vector3(1.4, 1.4, 1.4), false, ash_stone)
		WorldPresets.spawn_kit(root, "Prop_Crate", Vector3(rx - 0.9, 0.0, rz + 0.7), a * 1.4, Vector3(0.95, 0.95, 0.95), false, char_wood)
		if i % 2 == 0:
			WorldPresets.spawn_nature(root, "DeadTree_2" if i == 0 else "DeadTree_4", Vector3(rx * 1.28, 0.0, rz * 1.28), a, 0.85, true)
		_add_cyl(root, Vector3(rx, 0.65, rz), 0.18, 0.55, 0.85, ember, false)
		_add_cyl(root, Vector3(rx, 5.2, rz), 1.4, 0.55, 9.0, smoke_m, false)

	# Carroça tombada + cerca quebrada + materiais de reconstrução no marco central!
	WorldPresets.spawn_kit(root, "Prop_Wagon", Vector3(-4.8, 0.12, 4.2), 0.8, Vector3.ONE, false, char_wood, Vector3(0.18, 0.8, 0.34))
	WorldPresets.spawn_kit(root, "Prop_WoodenFence_Single", Vector3(4.2, 0.0, 3.6), -0.5, Vector3.ONE, false, char_wood, Vector3(0.25, -0.5, 0.1))
	WorldPresets.spawn_kit(root, "Prop_Crate", Vector3(1.6, 0.0, 0.8), 0.4, Vector3.ONE, false)
	WorldPresets.spawn_kit(root, "Roof_Log", Vector3(-1.8, 0.25, 0.9), 0.2, Vector3.ONE, false)
	WorldPresets.spawn_kit(root, "Prop_Support", Vector3(1.3, 0.0, -0.9), 0.0, Vector3.ONE, false)

	# Marco central de Reconstrução [E]
	var sign_wood := WorldPBR.make("wood", Color("#a27848"), 0.86, 0.0, 0.36)
	_add_box(root, Vector3(0.0, 1.1, 0.0), Vector3(0.22, 2.2, 0.22), sign_wood, true)
	_add_box(root, Vector3(0.0, 1.9, 0.0), Vector3(1.8, 0.95, 0.16), sign_wood, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.62, 0.24); lt.light_energy = 3.0; lt.omni_range = 24.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 2.6, 0.0)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "🏚 %s (Arruinada)\n[E] Doar Madeira & Pedra para Reconstruir" % String(v["nome"])
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.72, 0.38); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 3.6, 0.0); lbl.visibility_range_end = 75.0
	root.add_child(lbl)
	return root

func _open_rebuild_modal(v: Dictionary) -> void:
	_modal_ruin = v
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_refresh_rebuild_modal()
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _get_progress(vid: String) -> Dictionary:
	if profile == null:
		return {"madeira": 0, "pedra": 0}
	var entry = profile.village_rebuild_progress.get(vid, null)
	if entry is Dictionary:
		return entry as Dictionary
	return {"madeira": 0, "pedra": 0}

func _refresh_rebuild_modal() -> void:
	if _modal_body == null or profile == null or _modal_ruin.is_empty():
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	var vid := String(_modal_ruin["id"])
	var prog := _get_progress(vid)
	var done_w := int(prog.get("madeira", 0))
	var done_s := int(prog.get("pedra", 0))
	var need_w := maxi(REBUILD_WOOD - done_w, 0)
	var need_s := maxi(REBUILD_STONE - done_s, 0)
	var have_w := profile.material_count("madeira")
	var have_s := profile.material_count("pedra")

	_modal_body.add_child(AETHRA_THEME.label("🔨 RECONSTRUÇÃO DE %s" % String(_modal_ruin["nome"]).to_upper(), 17, Color(1.0, 0.84, 0.38)))
	_modal_body.add_child(AETHRA_THEME.dim(
		"Doe materiais para erguer a aldeia e ganhar +220 Reputação, +350 Ouro e +3% desconto permanente nos mercadores!", 11))
	_modal_body.add_child(AETHRA_THEME.divider())

	_modal_body.add_child(AETHRA_THEME.label("🪵 Madeira: %d / %d  (Você tem: %d)" % [done_w, REBUILD_WOOD, have_w], 13, Color(0.92, 0.72, 0.40)))
	_modal_body.add_child(AETHRA_THEME.label("🪨 Pedra:   %d / %d  (Você tem: %d)" % [done_s, REBUILD_STONE, have_s], 13, Color(0.78, 0.84, 0.90)))
	_modal_body.add_child(AETHRA_THEME.divider())

	_modal_body.add_child(_make_btn("🪵 Doar Madeira Disponível (%d faltando)" % need_w,
		Color(0.95, 0.74, 0.38), _donate_material.bind("madeira"), need_w <= 0 or have_w <= 0))
	_modal_body.add_child(_make_btn("🪨 Doar Pedra Disponível (%d faltando)" % need_s,
		Color(0.76, 0.86, 0.96), _donate_material.bind("pedra"), need_s <= 0 or have_s <= 0))
	_modal_body.add_child(_make_btn("✨ Doar Tudo & Concluir Reconstrução Agora!",
		Color(0.45, 0.98, 0.64), _donate_all_and_finish, have_w < need_w or have_s < need_s))
	_modal_body.add_child(_make_btn("Fechar (ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _donate_material(mat_id: String) -> void:
	if profile == null or _modal_ruin.is_empty():
		return
	var vid := String(_modal_ruin["id"])
	var prog := _get_progress(vid).duplicate()
	var cap := REBUILD_WOOD if mat_id == "madeira" else REBUILD_STONE
	var cur := int(prog.get(mat_id, 0))
	var need := maxi(cap - cur, 0)
	var give := mini(need, profile.material_count(mat_id))
	if give <= 0:
		return
	if not profile.consume_materials({mat_id: give}):
		return
	prog[mat_id] = cur + give
	profile.village_rebuild_progress[vid] = prog
	profile_changed.emit()
	if int(prog.get("madeira", 0)) >= REBUILD_WOOD and int(prog.get("pedra", 0)) >= REBUILD_STONE:
		_complete_reconstruction(_modal_ruin)
	else:
		status_message.emit("🔨 Doou +%d %s para a reconstrução de %s!" % [give, mat_id.capitalize(), String(_modal_ruin["nome"])])
		_refresh_rebuild_modal()

func _donate_all_and_finish() -> void:
	if profile == null or _modal_ruin.is_empty():
		return
	var vid := String(_modal_ruin["id"])
	var prog := _get_progress(vid)
	var need_w := maxi(REBUILD_WOOD - int(prog.get("madeira", 0)), 0)
	var need_s := maxi(REBUILD_STONE - int(prog.get("pedra", 0)), 0)
	var cost: Dictionary = {}
	if need_w > 0:
		cost["madeira"] = need_w
	if need_s > 0:
		cost["pedra"] = need_s
	if not cost.is_empty() and not profile.consume_materials(cost):
		return
	_complete_reconstruction(_modal_ruin)

func _complete_reconstruction(v: Dictionary) -> void:
	var vid := String(v["id"])
	profile.ruined_villages.erase(vid)
	profile.village_rebuild_progress.erase(vid)
	if not profile.rebuilt_villages.has(vid):
		profile.rebuilt_villages.append(vid)
	profile.add_gold(350)
	profile.add_xp(300)
	get_tree().call_group("reputation_sys", "grant_reputation", String(v["raca"]), 220, "Aldeia Reconstruída")
	profile_changed.emit()
	_emit_ruined_list()

	if _ruin_nodes.has(vid):
		var nd = _ruin_nodes[vid]
		if nd != null and is_instance_valid(nd):
			(nd as Node).queue_free()
		_ruin_nodes.erase(vid)

	var vp: Vector2 = v["pos"] as Vector2
	var gh := world_map.get_height(vp.x, vp.y)
	SpellVFX.sparkle_burst(self, Vector3(vp.x, gh + 2.4, vp.y), Color(0.45, 1.0, 0.68), 38, "star")
	var disc_total := mini(profile.rebuilt_villages.size() * 3, 15)
	status_message.emit("🏘 %s foi reconstruída! +350 Ouro · +300 XP · +220 Reputação · Desconto extra permanente: -%d%%!" % [
		String(v["nome"]), disc_total])
	_near_ruin = {}
	_close_modal()

# --- UI & Primitivas ---------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -265; _prompt_panel.offset_right = 265
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.72, 0.28), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(1.0, 0.94, 0.78))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.76, 0.34), 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 8)
	margin.add_child(_modal_body)

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.52, 0.58))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	return b

func _make_mat(col: Color, rough: float = 0.90) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough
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
