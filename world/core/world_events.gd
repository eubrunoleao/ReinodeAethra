class_name WorldEvents
extends Node3D
## Eventos Dinâmicos Mundiais de Aethra (anunciados no mapa, minimapa e bússola):
## 1. Erupção do Vulcão de Ragnar: meteoros de lava caindo nas encostas + Cristal de Obsidiana coletável [E]
## 2. Incursão de Bando de Guerra: pira de fogo/fumaça visível à distância + 4 saqueadores + Campeão
## 3. Queda de Estrela Cadente: pilar dourado visível de longe + Fragmento Estelar coletável [E]
## 4. Emboscada em Ponte Continental: atacantes tentando derrubar uma ponte destrutível — defenda para recompensa!
## Atalho [F7] dispara o próximo evento imediatamente para testes.

signal event_started(info: Dictionary)
signal event_ended(message: String)
signal status_message(text: String)
signal profile_changed

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const EVENT_CYCLE: Array[StringName] = [&"meteoro", &"incursao", &"erupcao", &"emboscada"]

const METEOR_SPOTS := [
	{"nome": "Campos de Asmeridios",  "pos": Vector2(-2480, 1020)},
	{"nome": "Margem do Lago Aethra", "pos": Vector2(-580, 260)},
	{"nome": "Clareira de Elysiania", "pos": Vector2(-420, -1480)},
	{"nome": "Encosta de Eldros",     "pos": Vector2(1260, -1380)},
	{"nome": "Fronteira das Cinzas",  "pos": Vector2(1420, 1860)},
]

const RAID_SPOTS := [
	{"nome": "Estrada Real",        "pos": Vector2(-2180, 220),   "raca": &"humano",     "lv": 6},
	{"nome": "Estrada do Sul",      "pos": Vector2(-1120, 1540),  "raca": &"humano",     "lv": 8},
	{"nome": "Trilha do Pântano",   "pos": Vector2(-2620, -680),  "raca": &"orc",        "lv": 11},
	{"nome": "Via Élfica",          "pos": Vector2(-340, -1260),  "raca": &"elfo",       "lv": 13},
	{"nome": "Rota da Cordilheira", "pos": Vector2(1220, -1080),  "raca": &"anao",       "lv": 17},
]

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var landmarks
var atmosphere

var _rng := RandomNumberGenerator.new()
var _active: Dictionary = {}
var _event_node: Node3D
var _monsters: Array[Node3D] = []
var _lava_bombs: Array[Dictionary] = []
var _cycle_idx: int = 0
var _next_event_timer: float = 75.0
var _remaining_time: float = 0.0
var _bomb_timer: float = 0.0
var _bridge_dmg_timer: float = 0.0
var _near_collectible: bool = false
var _check_timer: float = 0.0

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_landmarks = null, p_atmo = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	landmarks = p_landmarks
	atmosphere = p_atmo
	_rng.randomize()
	_build_hud()

func get_active_event() -> Dictionary:
	return _active

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 7
	add_child(_hud_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -230; _prompt_panel.offset_right = 230
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.03, 0.02, 0.90), AETHRA_THEME.GOLD_BRIGHT, 8, 1))
	_prompt_panel.visible = false
	_hud_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_F7:
		trigger_next_event()
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E and _near_collectible and not _active.is_empty():
		_collect_event_objective()
		get_viewport().set_input_as_handled()

func trigger_next_event() -> void:
	var kind: StringName = EVENT_CYCLE[_cycle_idx % EVENT_CYCLE.size()]
	_cycle_idx += 1
	start_event(kind)

func start_event(kind: StringName) -> void:
	_clear_active_event("")
	match kind:
		&"erupcao":
			_start_volcano_eruption()
		&"incursao":
			_start_warband_raid()
		&"emboscada":
			_start_bridge_ambush()
		_:
			_start_shooting_star()

func _start_shooting_star() -> void:
	var spot: Dictionary = METEOR_SPOTS[_rng.randi() % METEOR_SPOTS.size()]
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"meteoro",
		"title": "Estrela Cadente · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": true,
		"prompt": "[E] Coletar Fragmento Estelar (+200 Ouro · +140 XP)",
		"color": Color(1.0, 0.88, 0.36),
	}
	_remaining_time = 210.0

	_event_node = Node3D.new()
	_event_node.name = "EventoEstrela"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)

	# Meteorito incandescente no centro + pilar de luz dourada visível a quilômetros!
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 1.15; sm.height = 1.9; sm.radial_segments = 8; sm.rings = 5
	rock.mesh = sm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.86, 0.38)
	rmat.emission_enabled = true; rmat.emission = Color(1.0, 0.78, 0.25); rmat.emission_energy_multiplier = 3.6
	rock.material_override = rmat
	rock.position.y = 0.85
	_event_node.add_child(rock)

	_add_sky_beacon(_event_node, Color(1.0, 0.88, 0.42, 0.34), 190.0, 1.8)
	_add_event_light(_event_node, Color(1.0, 0.86, 0.40), 3.4, 38.0)
	_add_event_label(_event_node, "★ Fragmento Estelar [E]", Color(1.0, 0.94, 0.62), 3.2)
	add_child(_event_node)
	_announce_event("Uma Estrela Cadente atingiu %s! Siga o pilar dourado!" % String(spot["nome"]))

func _start_volcano_eruption() -> void:
	var vc := Vector2(3400.0, 2300.0)
	var collect_pos := Vector2(3020.0, 1980.0)
	var gh := world_map.get_height(collect_pos.x, collect_pos.y)
	_active = {
		"kind": &"erupcao",
		"title": "Erupção do Vulcão de Ragnar",
		"pos": collect_pos,
		"pos3": Vector3(collect_pos.x, gh, collect_pos.y),
		"volcano_pos": vc,
		"collectible": true,
		"prompt": "[E] Recolher Cristal de Magma (+220 Ouro · +3 Ferro)",
		"color": Color(1.0, 0.38, 0.10),
	}
	_remaining_time = 120.0
	_bomb_timer = 1.0

	_event_node = Node3D.new()
	_event_node.name = "EventoErupcao"
	add_child(_event_node)

	# Cristal de Magma ejetado na encosta do vulcão.
	var crystal_grp := Node3D.new()
	crystal_grp.position = Vector3(collect_pos.x, gh, collect_pos.y)
	var cm := CylinderMesh.new(); cm.top_radius = 0.08; cm.bottom_radius = 0.85; cm.height = 3.2; cm.radial_segments = 6
	var cmi := MeshInstance3D.new(); cmi.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.42, 0.12)
	cmat.emission_enabled = true; cmat.emission = Color(1.0, 0.34, 0.06); cmat.emission_energy_multiplier = 3.4
	cmi.material_override = cmat; cmi.position.y = 1.5
	crystal_grp.add_child(cmi)
	_add_sky_beacon(crystal_grp, Color(1.0, 0.40, 0.10, 0.32), 180.0, 2.2)
	_add_event_light(crystal_grp, Color(1.0, 0.40, 0.10), 3.6, 40.0)
	_add_event_label(crystal_grp, "🌋 Cristal de Magma [E]", Color(1.0, 0.72, 0.42), 4.0)
	_event_node.add_child(crystal_grp)

	if atmosphere != null and atmosphere.has_signal("thunder_struck"):
		atmosphere.thunder_struck.emit(0.95)
	_announce_event("O Vulcão de Ragnar entrou em erupção! Meteoros de lava caem nas encostas!")

func _start_warband_raid() -> void:
	var spot: Dictionary = RAID_SPOTS[_rng.randi() % RAID_SPOTS.size()]
	var pos2: Vector2 = spot["pos"]
	var gh := world_map.get_height(pos2.x, pos2.y)
	_active = {
		"kind": &"incursao",
		"title": "Incursão de Guerra · %s" % String(spot["nome"]),
		"pos": pos2,
		"pos3": Vector3(pos2.x, gh, pos2.y),
		"collectible": false,
		"spawned_mobs": false,
		"lv": int(spot["lv"]),
		"color": Color(1.0, 0.32, 0.28),
	}
	_remaining_time = 240.0

	_event_node = Node3D.new()
	_event_node.name = "EventoIncursao"
	_event_node.position = Vector3(pos2.x, gh, pos2.y)
	# Pira de sinalização de guerra (fogo + coluna de fumaça laranja visível à distância).
	var pyre := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.65; pm.bottom_radius = 1.25; pm.height = 2.4; pm.radial_segments = 7
	pyre.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.28, 0.16, 0.12)
	pmat.emission_enabled = true; pmat.emission = Color(1.0, 0.36, 0.08); pmat.emission_energy_multiplier = 2.6
	pyre.material_override = pmat; pyre.position.y = 1.1
	_event_node.add_child(pyre)
	_add_sky_beacon(_event_node, Color(1.0, 0.34, 0.16, 0.28), 165.0, 2.4)
	_add_event_light(_event_node, Color(1.0, 0.42, 0.16), 3.0, 32.0)
	_add_event_label(_event_node, "⚔ Incursão de Guerra — Derrote o Bando!", Color(1.0, 0.56, 0.44), 3.6)
	add_child(_event_node)
	_announce_event("Um Bando de Guerra acendeu uma pira na %s! Elimine os saqueadores!" % String(spot["nome"]))

func _start_bridge_ambush() -> void:
	var bridges_arr := world_map.continental_bridges()
	if bridges_arr.is_empty():
		_start_warband_raid()
		return
	# Escolhe uma ponte sobre água para a emboscada.
	var candidates: Array[Dictionary] = []
	for br in bridges_arr:
		if not bool(br.get("is_magma", false)):
			candidates.append(br)
	var chosen: Dictionary = candidates[_rng.randi() % candidates.size()] if not candidates.is_empty() else bridges_arr[0]
	var pos2: Vector2 = chosen["pos"]
	var dir2: Vector2 = (chosen["dir"] as Vector2).normalized()
	var approach := pos2 + dir2 * (float(chosen["width"]) * 0.65 + 14.0)
	var gh := world_map.get_height(approach.x, approach.y)
	_active = {
		"kind": &"emboscada",
		"title": "Emboscada · %s" % String(chosen["nome"]),
		"pos": approach,
		"pos3": Vector3(approach.x, gh, approach.y),
		"bridge_id": String(chosen["id"]),
		"bridge_name": String(chosen["nome"]),
		"collectible": false,
		"spawned_mobs": false,
		"lv": 10,
		"color": Color(1.0, 0.58, 0.20),
	}
	_remaining_time = 210.0
	_bridge_dmg_timer = 5.0

	_event_node = Node3D.new()
	_event_node.name = "EventoEmboscada"
	_event_node.position = Vector3(approach.x, gh, approach.y)
	_add_sky_beacon(_event_node, Color(1.0, 0.52, 0.18, 0.28), 150.0, 2.0)
	_add_event_label(_event_node, "⚔ Defenda a %s!" % String(chosen["nome"]), Color(1.0, 0.78, 0.42), 3.8)
	add_child(_event_node)
	_announce_event("Saqueadores estão atacando a %s! Defenda a ponte antes que desabe!" % String(chosen["nome"]))

func _process(delta: float) -> void:
	if world_map == null or player == null:
		return

	if _active.is_empty():
		_next_event_timer -= delta
		if _next_event_timer <= 0.0:
			_next_event_timer = _rng.randf_range(160.0, 260.0)
			trigger_next_event()
		return

	_remaining_time -= delta
	if _remaining_time <= 0.0:
		_clear_active_event("O evento mundial '%s' terminou." % String(_active["title"]))
		return

	var kind: StringName = _active["kind"]
	var p := player.global_position
	var ev_pos3: Vector3 = _active["pos3"]
	var dist := p.distance_to(ev_pos3)

	# 1. Meteoros de lava voando durante a erupção do vulcão.
	if kind == &"erupcao":
		_update_volcano_bombs(delta, p)

	# 2. Spawna os monstros de incursão/emboscada quando o jogador chega dentro de 220 m (colisão ativa!).
	if (kind == &"incursao" or kind == &"emboscada") and not bool(_active.get("spawned_mobs", false)):
		if dist < 210.0:
			_spawn_event_monsters()

	# 3. Checa vitória em incursão/emboscada (todos os monstros derrotados) e dano periódico na ponte.
	if bool(_active.get("spawned_mobs", false)):
		var alive := 0
		for m in _monsters:
			if is_instance_valid(m):
				var mf = m.get("fighter")
				if mf == null or not bool(mf.get("dead")):
					alive += 1
		if alive == 0:
			_grant_combat_event_victory()
			return
		if kind == &"emboscada":
			_bridge_dmg_timer -= delta
			if _bridge_dmg_timer <= 0.0:
				_bridge_dmg_timer = 4.5
				_damage_ambushed_bridge()

	# 4. Prompt [E] para eventos coletáveis (Estrela Cadente / Cristal de Magma).
	_check_timer += delta
	if _check_timer >= 0.18:
		_check_timer = 0.0
		_near_collectible = bool(_active.get("collectible", false)) and dist <= 7.0
		if _prompt_panel != null:
			_prompt_panel.visible = _near_collectible
			if _near_collectible:
				_prompt_label.text = String(_active.get("prompt", "[E] Coletar"))

func _spawn_event_monsters() -> void:
	_active["spawned_mobs"] = true
	_monsters.clear()
	var center: Vector2 = _active["pos"]
	var lv: int = int(_active.get("lv", 8))
	var count := 4
	for i in count + 1:
		var is_boss := i == count
		var a := TAU * float(i) / float(count)
		var r := 0.0 if is_boss else 5.8
		var mx := center.x + cos(a) * r
		var mz := center.y + sin(a) * r
		var my := world_map.get_height(mx, mz) + 1.2
		var mob := WorldMonsterScript.new()
		var sp := "Puglin" if (i % 2 == 0 or is_boss) else "Imp"
		var mname := "Campeão de Guerra" if is_boss else "Saqueador da Incursão"
		mob.setup_monster(sp, mname, 3 if is_boss else 2, lv + (3 if is_boss else 0),
			world_map, 110 if is_boss else 42, 1.48 if is_boss else 1.08)
		if is_boss:
			mob.is_boss_tier = true
			mob.boss_title = "Campeão de Incursão"
		mob.respawn_time = 9999.0
		mob.position = Vector3(mx, my, mz) - _event_node.position
		_event_node.add_child(mob)
		_monsters.append(mob)

func _damage_ambushed_bridge() -> void:
	if landmarks == null:
		return
	var bid := String(_active.get("bridge_id", ""))
	for br in landmarks.bridges:
		if is_instance_valid(br) and String(br.bridge_id) == bid:
			if bool(br.get("_broken")):
				_clear_active_event("A %s desabou na emboscada!" % String(_active.get("bridge_name", "Ponte")))
				return
			if br.has_method("take_damage"):
				br.call("take_damage", {"dano": 24.0, "elemento": "fisico"})
			if bool(br.get("_broken")):
				_clear_active_event("A %s desabou na emboscada!" % String(_active.get("bridge_name", "Ponte")))
			break

func _update_volcano_bombs(delta: float, player_pos: Vector3) -> void:
	var vc: Vector2 = _active["volcano_pos"]
	if Vector2(player_pos.x, player_pos.z).distance_to(vc) > 1500.0:
		return
	_bomb_timer -= delta
	if _bomb_timer <= 0.0 and _lava_bombs.size() < 6:
		_bomb_timer = _rng.randf_range(1.6, 3.0)
		var vh := world_map.get_height_fast(vc.x, vc.y) + 28.0
		var ang := _rng.randf() * TAU
		var spd := _rng.randf_range(38.0, 82.0)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 2.4; sm.height = 4.8; sm.radial_segments = 8; sm.rings = 5
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.56, 0.14)
		mat.emission_enabled = true; mat.emission = Color(1.0, 0.38, 0.05); mat.emission_energy_multiplier = 4.0
		mi.material_override = mat
		mi.position = Vector3(vc.x, vh, vc.y)
		_event_node.add_child(mi)
		_lava_bombs.append({
			"node": mi,
			"vel": Vector3(cos(ang) * spd, _rng.randf_range(42.0, 68.0), sin(ang) * spd),
		})
	var keep: Array[Dictionary] = []
	for b in _lava_bombs:
		var node: MeshInstance3D = b["node"]
		if not is_instance_valid(node):
			continue
		var vel: Vector3 = b["vel"]
		vel.y -= 28.0 * delta
		node.position += vel * delta
		b["vel"] = vel
		var gh := world_map.get_height_fast(node.position.x, node.position.z)
		if node.position.y <= gh:
			node.queue_free()
		else:
			keep.append(b)
	_lava_bombs = keep

func _collect_event_objective() -> void:
	var kind: StringName = _active["kind"]
	var gold_r := 220 if kind == &"erupcao" else 200
	var xp_r := 140
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(xp_r)
		if kind == &"erupcao":
			profile.add_material("ferro", 3)
		else:
			profile.add_material("tecido", 2)
			profile.add_material("ferro", 2)
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var def := ItemCatalog.definition(item_id)
			drop_txt = " · Item: " + (def.nome if def != null else item_id)
	profile_changed.emit()
	Sfx.play("coins", Vector3.INF, -2.0)
	Sfx.play("level_up", Vector3.INF, -8.0)
	var msg := "Evento concluído! +%d Ouro · +%d XP%s" % [gold_r, xp_r, drop_txt]
	_clear_active_event(msg)

func _grant_combat_event_victory() -> void:
	var kind: StringName = _active["kind"]
	var gold_r := 260 if kind == &"incursao" else 240
	var xp_r := 150
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(xp_r)
		profile.add_material("madeira", 3)
		profile.add_material("ferro", 2)
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var def := ItemCatalog.definition(item_id)
			drop_txt = " · Item: " + (def.nome if def != null else item_id)
	profile_changed.emit()
	Sfx.play("coins", Vector3.INF, -2.0)
	Sfx.play("level_up", Vector3.INF, -8.0)
	var prefix := "Ponte salva!" if kind == &"emboscada" else "Bando de Guerra derrotado!"
	_clear_active_event("%s +%d Ouro · +%d XP · +3 Madeira%s" % [prefix, gold_r, xp_r, drop_txt])

func _announce_event(msg: String) -> void:
	event_started.emit(_active.duplicate())
	Sfx.play("event_bell", Vector3.INF, 0.0, 1.0)
	status_message.emit("⚡ EVENTO MUNDIAL: " + msg)

func _clear_active_event(msg: String) -> void:
	_active.clear()
	_near_collectible = false
	_monsters.clear()
	_lava_bombs.clear()
	if _prompt_panel != null:
		_prompt_panel.visible = false
	if _event_node != null and is_instance_valid(_event_node):
		_event_node.queue_free()
	_event_node = null
	if msg != "":
		event_ended.emit(msg)
		status_message.emit(msg)

static func _add_sky_beacon(parent: Node3D, col: Color, height: float, rad: float) -> void:
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad * 0.35; cyl.bottom_radius = rad; cyl.height = height; cyl.radial_segments = 10
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = 2.4
	beam.material_override = mat
	beam.position.y = height * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	beam.visibility_range_end = 2600.0
	parent.add_child(beam)

static func _add_event_light(parent: Node3D, col: Color, energy: float, rng_m: float) -> void:
	var lt := OmniLight3D.new()
	lt.light_color = col; lt.light_energy = energy; lt.omni_range = rng_m
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true; lt.distance_fade_begin = 110.0; lt.distance_fade_length = 35.0
	lt.position.y = 3.2
	parent.add_child(lt)

static func _add_event_label(parent: Node3D, txt: String, col: Color, y_off: float) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26; lbl.pixel_size = 0.010; lbl.outline_size = 6
	lbl.modulate = col
	lbl.position.y = y_off
	lbl.visibility_range_end = 90.0
	parent.add_child(lbl)
