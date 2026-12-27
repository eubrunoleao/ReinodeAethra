class_name WorldCompanions
extends Node3D
## Item 5 — Companheiros NPC Recrutáveis na Taverna (tecla [F10] ou Taverneiro [E]):
## - 3 Companheiros com classes, visuais 3D, equipamento e IA de combate distintos:
##   • Thorin (Guerreiro da Guarda · 220 Ouro): combate corpo-a-corpo pesado com espada e escudo
##   • Sylphie (Arqueira Élfica · 250 Ouro): disparos de flechas luminosas à distância
##   • Orin (Mago Arcano · 280 Ouro): rajadas arcanas à distância + Cura Arcana no jogador (+18% HP)
## - Segue o jogador pelo mapa, teleporta se ficar longe, acompanha sobre o Lago congelado
##   e oculta suavemente em interiores/barcos! Salvo permanentemente no perfil.

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const COMP_ORDER := ["guerreiro", "arqueira", "mago"]

const COMP_DEFS := {
	"guerreiro": {
		"id": "guerreiro", "nome": "Thorin, Cavaleiro da Guarda", "short": "Thorin",
		"role": "Guerreiro Corpo-a-Corpo", "icon": "🛡", "cost": 220,
		"race": "anao", "gender": "masculino", "weapon": "espada", "scale": 1.16,
		"idle_anim": "UAL2/Idle_Shield", "atk_anim": "UAL2/Sword_Regular_A",
		"color": Color(1.0, 0.78, 0.34), "cloak": Color("#2a4a7c"), "armor": Color("#9ca6b4"),
		"range": 3.2, "cd": 1.35, "base_dmg": 20.0, "lv_scale": 2.6, "ranged": false, "elem": "fisico",
		"desc": "Avança contra inimigos próximos com espada e escudo, causando alto dano físico.",
	},
	"arqueira": {
		"id": "arqueira", "nome": "Sylphie, Arqueira Élfica", "short": "Sylphie",
		"role": "Atiradora à Distância", "icon": "🏹", "cost": 250,
		"race": "elfo", "gender": "feminino", "weapon": "arco", "scale": 1.02,
		"idle_anim": "UAL1/Idle", "atk_anim": "UAL1/Spell_Simple_Shoot",
		"color": Color(0.42, 0.98, 0.68), "cloak": Color("#266b46"), "armor": Color("#7c5c38"),
		"range": 22.0, "cd": 1.25, "base_dmg": 18.0, "lv_scale": 2.4, "ranged": true, "elem": "fisico",
		"desc": "Dispara flechas esmeralda precisas de longe contra monstros e chefes.",
	},
	"mago": {
		"id": "mago", "nome": "Orin, Mago Arcano", "short": "Orin",
		"role": "Mago & Curandeiro", "icon": "🔮", "cost": 280,
		"race": "humano", "gender": "masculino", "weapon": "cajado", "scale": 1.02,
		"idle_anim": "UAL1/Spell_Simple_Idle", "atk_anim": "UAL1/Spell_Simple_Shoot",
		"color": Color(0.56, 0.80, 1.0), "cloak": Color("#3c2874"), "armor": Color("#544684"),
		"range": 21.0, "cd": 1.50, "base_dmg": 16.0, "lv_scale": 2.2, "ranged": true, "elem": "arcano",
		"desc": "Lança projéteis arcanos nos inimigos e cura +18% da sua Vida periodicamente!",
	},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter

var _comp_root: Node3D
var _body_pivot: Node3D
var _weapon_pivot: Node3D
var _comp_anim: AnimationPlayer
var _comp_id: String = ""
var _comp_pos: Vector3 = Vector3.ZERO
var _comp_yaw: float = 0.0
var _atk_cd: float = 0.0
var _heal_cd: float = 4.0
var _swing_t: float = 0.0
var _atk_anim_t: float = 0.0
var _walk_t: float = 0.0
var _scan_t: float = 0.0
var _target_mob: Node3D
var _bolts: Array[Dictionary] = []
var _was_captured: bool = false

var _ui_layer: CanvasLayer
var _badge_panel: PanelContainer
var _badge_label: Label
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_fighter: Fighter) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	add_to_group("modal_ui")
	add_to_group("companions_sys")
	_build_ui()
	refresh_from_profile()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func refresh_from_profile() -> void:
	if profile == null:
		return
	var act := profile.active_companion
	if act != "" and COMP_DEFS.has(act) and profile.hired_companions.has(act):
		_spawn_companion(act)
	else:
		_despawn_companion()

func open_tavern_roster() -> void:
	if _any_other_modal_open():
		return
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_render_modal()
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_F10:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_F10 and not _any_other_modal_open():
		open_tavern_roster()
		get_viewport().set_input_as_handled()

# --- Loop de Seguimento, Combate & Projéteis ---------------------------------

func _process(delta: float) -> void:
	_update_bolts(delta)
	if player == null or world_map == null or _comp_root == null or not is_instance_valid(_comp_root):
		return

	var hide_now := bool(player.get("in_interior")) or bool(player.get("sailing"))
	_comp_root.visible = not hide_now
	if hide_now:
		return

	var def: Dictionary = COMP_DEFS.get(_comp_id, COMP_DEFS["guerreiro"]) as Dictionary
	var p := player.global_position
	if _comp_pos.distance_to(p) > 44.0:
		_comp_pos = p + Vector3(2.8, 0.0, 2.2)
		_comp_pos.y = _sample_ground(_comp_pos.x, _comp_pos.z)

	# Mago Arcano cura o jogador periodicamente quando HP < 75%!
	if _comp_id == "mago" and fighter != null and not fighter.dead:
		_heal_cd = maxf(_heal_cd - delta, 0.0)
		if _heal_cd <= 0.0 and fighter.health < fighter.max_health * 0.75:
			_heal_cd = 14.0
			var heal_amt := fighter.max_health * 0.18
			fighter.heal(heal_amt)
			_trigger_companion_action_anim("UAL1/Spell_Simple_Shoot", 0.65)
			SpellVFX.sparkle_burst(self, p + Vector3(0.0, 1.3, 0.0), Color(0.45, 0.96, 0.72), 18, "heal_ring")
			status_message.emit("🔮 Orin lançou Cura Arcana em você (+%.0f Vida)!" % heal_amt)

	# Busca inimigo mais próximo (4 Hz)
	_scan_t += delta
	if _scan_t >= 0.25:
		_scan_t = 0.0
		_target_mob = _find_nearest_enemy(p, 25.0)

	_atk_cd = maxf(_atk_cd - delta, 0.0)
	var move_goal := p + Vector3(-2.6, 0.0, -2.4)
	var move_spd := 10.5
	var in_combat := false

	if _target_mob != null and is_instance_valid(_target_mob):
		var tp := _target_mob.global_position
		var dist_t := Vector2(_comp_pos.x, _comp_pos.z).distance_to(Vector2(tp.x, tp.z))
		var atk_r := float(def["range"])
		in_combat = true
		if dist_t > atk_r * 0.88:
			move_goal = tp
			move_spd = 11.2
		elif bool(def["ranged"]) and dist_t < 7.5:
			var away := (_comp_pos - tp)
			away.y = 0.0
			if away.length_squared() > 0.01:
				move_goal = _comp_pos + away.normalized() * 4.0
		else:
			move_goal = _comp_pos
			var look_d := tp - _comp_pos
			if look_d.x * look_d.x + look_d.z * look_d.z > 0.01:
				_comp_yaw = lerp_angle(_comp_yaw, atan2(look_d.x, look_d.z), clampf(delta * 10.0, 0.0, 1.0))

		if dist_t <= atk_r and _atk_cd <= 0.0:
			_atk_cd = float(def["cd"])
			_perform_attack(def, _target_mob)

	var to_g := Vector3(move_goal.x - _comp_pos.x, 0.0, move_goal.z - _comp_pos.z)
	var gdist := to_g.length()
	var moving := false
	var cur_spd := 0.0
	if gdist > (0.6 if in_combat else 2.2):
		moving = true
		cur_spd = move_spd if gdist < 14.0 else 16.5
		var step_v := to_g.normalized() * minf(cur_spd * delta, gdist)
		_comp_pos.x += step_v.x
		_comp_pos.z += step_v.z
		_comp_yaw = lerp_angle(_comp_yaw, atan2(step_v.x, step_v.z), clampf(delta * 9.0, 0.0, 1.0))

	var gy := _sample_ground(_comp_pos.x, _comp_pos.z)
	_comp_pos.y = lerpf(_comp_pos.y, gy, clampf(delta * 12.0, 0.0, 1.0))
	_comp_root.position = _comp_pos
	_comp_root.rotation.y = _comp_yaw

	# Animação real do esqueleto UAL1/UAL2 (ou fallback procedural caso o preset não carregue)
	if _comp_anim != null and is_instance_valid(_comp_anim):
		if _atk_anim_t > 0.0:
			_atk_anim_t = maxf(_atk_anim_t - delta, 0.0)
		else:
			if moving:
				var move_clip := "UAL1/Sprint" if cur_spd >= 13.0 else ("UAL1/Jog_Fwd" if cur_spd >= 6.5 else "UAL1/Walk")
				var sp_sc := clampf(cur_spd / 9.5, 0.85, 1.45) if move_clip == "UAL1/Sprint" else clampf(cur_spd / 6.2, 0.85, 1.55)
				WorldPresets.play_safe(_comp_anim, move_clip, 0.16, sp_sc)
			else:
				var idle_c := String(def.get("idle_anim", "UAL1/Idle"))
				WorldPresets.play_safe(_comp_anim, idle_c, 0.20, 1.0)
	else:
		if _body_pivot != null:
			if moving:
				_walk_t += delta * 10.0
				_body_pivot.position.y = absf(sin(_walk_t)) * 0.14
				_body_pivot.rotation.z = sin(_walk_t) * 0.06
			else:
				_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.0, clampf(delta * 8.0, 0.0, 1.0))
				_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		if _weapon_pivot != null:
			if _swing_t > 0.0:
				_swing_t = maxf(_swing_t - delta * 4.5, 0.0)
				_weapon_pivot.rotation.x = sin(_swing_t * PI) * 1.25
			else:
				_weapon_pivot.rotation.x = 0.0

func _sample_ground(x: float, z: float) -> float:
	var h := world_map.get_height(x, z)
	if WorldSeasons.is_frozen_lake_at(x, z, world_map):
		h = maxf(h, WorldSeasons.global_lake_level + 0.12)
	return h

func _find_nearest_enemy(ref_p: Vector3, max_r: float) -> Node3D:
	var best: Node3D = null
	var best_d2 := max_r * max_r
	for node in get_tree().get_nodes_in_group("monster"):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var mf = node.get("fighter")
		if mf != null and bool(mf.get("dead")):
			continue
		var d2 := (node as Node3D).global_position.distance_squared_to(ref_p)
		if d2 < best_d2:
			best_d2 = d2
			best = node as Node3D
	return best

func _perform_attack(def: Dictionary, target: Node3D) -> void:
	_swing_t = 1.0
	_trigger_companion_action_anim(String(def.get("atk_anim", "UAL1/Sword_Attack")), 0.55)
	var plv := profile.level if profile != null else 1
	var dmg := float(def["base_dmg"]) + float(plv) * float(def["lv_scale"])
	var col: Color = def["color"] as Color
	var elem := String(def["elem"])
	if bool(def["ranged"]):
		_spawn_bolt(_comp_pos + Vector3(0.0, 1.45, 0.0), target, dmg, col, elem)
	else:
		_deal_companion_damage(target, dmg, elem)
		SpellVFX.sparkle_burst(self, target.global_position + Vector3(0.0, 1.3, 0.0), col, 12, "spark")

func _trigger_companion_action_anim(clip: String, duration: float) -> void:
	if _comp_anim == null or not is_instance_valid(_comp_anim):
		return
	var chosen := WorldPresets.resolve_anim(_comp_anim, [clip, "UAL1/Sword_Attack", "UAL2/Melee_Hook", "UAL1/Punch_Cross"])
	if chosen != "":
		_atk_anim_t = duration
		_comp_anim.play(chosen, 0.08, 1.25)

func _deal_companion_damage(target: Node3D, dmg: float, elem: String) -> void:
	if target == null or not is_instance_valid(target):
		return
	var payload := {
		"dano": dmg, "postura": dmg * 0.45, "elemento": elem,
		"critico": false, "status": [], "origem": "companion:" + _comp_id,
	}
	var mf = target.get("fighter")
	if mf != null and mf is Fighter and not (mf as Fighter).dead:
		var dir := (target.global_position - _comp_pos).normalized()
		(mf as Fighter).receive_hit(payload, player, target.global_position + Vector3(0.0, 1.2, 0.0), dir)
	elif target.has_method("take_damage"):
		target.call("take_damage", payload)

func _spawn_bolt(start_p: Vector3, target: Node3D, dmg: float, col: Color, elem: String) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.44
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.25)
	mat.emission_enabled = true; mat.emission = col; mat.emission_energy_multiplier = 4.0
	mi.material_override = mat
	mi.position = start_p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	_bolts.append({
		"node": mi, "target": target, "dmg": dmg, "color": col, "elem": elem, "life": 2.2,
	})

func _update_bolts(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var nd = b["node"]
		var tgt = b["target"]
		b["life"] = float(b["life"]) - delta
		if nd == null or not is_instance_valid(nd) or tgt == null or not is_instance_valid(tgt) or float(b["life"]) <= 0.0:
			if nd != null and is_instance_valid(nd):
				(nd as Node).queue_free()
			_bolts.remove_at(i)
			continue
		var m := nd as Node3D
		var goal := (tgt as Node3D).global_position + Vector3(0.0, 1.35, 0.0)
		var diff := goal - m.position
		var dist := diff.length()
		if dist <= 1.25:
			_deal_companion_damage(tgt as Node3D, float(b["dmg"]), String(b["elem"]))
			SpellVFX.sparkle_burst(self, goal, b["color"] as Color, 12, "spark")
			m.queue_free()
			_bolts.remove_at(i)
		else:
			m.position += diff.normalized() * minf(28.0 * delta, dist)

# --- Spawn 3D do Companheiro -------------------------------------------------

func _despawn_companion() -> void:
	_comp_id = ""
	if _comp_root != null and is_instance_valid(_comp_root):
		_comp_root.queue_free()
	_comp_root = null
	_body_pivot = null
	_weapon_pivot = null
	_comp_anim = null
	_atk_anim_t = 0.0
	_refresh_badge()

func _spawn_companion(cid: String) -> void:
	_despawn_companion()
	if not COMP_DEFS.has(cid):
		return
	_comp_id = cid
	var def: Dictionary = COMP_DEFS[cid] as Dictionary
	var acc: Color = def["color"] as Color

	_comp_root = Node3D.new()
	_comp_root.name = "Companheiro_" + cid
	if player != null:
		_comp_pos = player.global_position + Vector3(2.5, 0.0, 2.0)
		if world_map != null:
			_comp_pos.y = _sample_ground(_comp_pos.x, _comp_pos.z)
	_comp_root.position = _comp_pos
	add_child(_comp_root)

	# Usa o preset oficial rigged do projeto + arma 3D real KayKit no osso da mão!
	var npc_res := WorldPresets.spawn_npc(
		_comp_root,
		String(def.get("race", "humano")),
		String(def.get("gender", "masculino")),
		Vector3.ZERO, 0.0,
		String(def.get("idle_anim", "UAL1/Idle")),
		String(def.get("weapon", "espada")),
		float(def.get("scale", 1.0))
	)
	var gold_m := WorldPBR.make("metal", Color("#dfb03e"), 0.34, 0.72, 0.38)
	var glow_m := StandardMaterial3D.new()
	glow_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_m.albedo_color = acc
	glow_m.emission_enabled = true; glow_m.emission = acc; glow_m.emission_energy_multiplier = 3.2

	if not npc_res.is_empty():
		_comp_anim = npc_res.get("anim") as AnimationPlayer
		var skel := npc_res.get("skeleton") as Skeleton3D
		if skel != null:
			if cid == "guerreiro" and skel.find_bone("hand_l") != -1:
				# Escudo heráldico real preso à mão esquerda de Thorin!
				var ba := BoneAttachment3D.new()
				ba.bone_name = "hand_l"
				skel.add_child(ba)
				var shield_m := WorldPBR.make("metal", Color("#3a5a8c"), 0.42, 0.55, 0.45)
				_add_box(ba, Vector3(0.0, 0.04, 0.14), Vector3(0.46, 0.62, 0.08), shield_m)
				_add_box(ba, Vector3(0.0, 0.04, 0.18), Vector3(0.18, 0.24, 0.04), gold_m)
			elif cid == "mago":
				var w_nd := npc_res.get("weapon") as Node3D
				if w_nd != null:
					# Orbe arcano luminoso no topo do cajado KayKit de Orin!
					var orb := MeshInstance3D.new()
					var sp := SphereMesh.new(); sp.radius = 0.16; sp.height = 0.32
					orb.mesh = sp; orb.material_override = glow_m
					orb.position = Vector3(0.0, 1.68, 0.0)
					orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					w_nd.add_child(orb)
		# Aura discreta sob os pés indicando aliado recrutado
		var aura_m := StandardMaterial3D.new()
		aura_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		aura_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		aura_m.albedo_color = Color(acc.r, acc.g, acc.b, 0.26)
		_add_cyl(_comp_root, Vector3(0.0, 0.05, 0.0), 0.58, 0.58, 0.03, aura_m)
	else:
		# Fallback seguro caso cena não carregue
		_body_pivot = Node3D.new()
		_comp_root.add_child(_body_pivot)
		var cloak_m := _make_mat(def["cloak"] as Color, 0.82)
		var armor_m := _make_mat(def["armor"] as Color, 0.45, 0.45)
		var skin_m := _make_mat(Color("#e8c39e"), 0.72)
		for lx in [-0.14, 0.14]:
			_add_box(_body_pivot, Vector3(lx, 0.40, 0.0), Vector3(0.16, 0.78, 0.18), armor_m)
		_add_box(_body_pivot, Vector3(0.0, 1.12, 0.0), Vector3(0.50, 0.72, 0.32), cloak_m)
		_add_cyl(_body_pivot, Vector3(0.0, 1.68, 0.0), 0.18, 0.18, 0.34, skin_m)
		_weapon_pivot = Node3D.new()
		_weapon_pivot.position = Vector3(0.32, 1.25, 0.08)
		_body_pivot.add_child(_weapon_pivot)

	var lbl := Label3D.new()
	lbl.text = "%s %s" % [String(def["icon"]), String(def["short"])]
	lbl.pixel_size = 0.0078; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = acc.lightened(0.22); lbl.outline_size = 5
	lbl.position = Vector3(0.0, 2.38, 0.0); lbl.visibility_range_end = 45.0
	_comp_root.add_child(lbl)
	_refresh_badge()

func _refresh_badge() -> void:
	if _badge_panel == null or _badge_label == null:
		return
	if _comp_id == "" or not COMP_DEFS.has(_comp_id):
		_badge_panel.visible = false
		return
	var d: Dictionary = COMP_DEFS[_comp_id] as Dictionary
	var col: Color = d["color"] as Color
	_badge_panel.visible = true
	_badge_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.028, 0.034, 0.056, 0.86), col, 8, 1))
	_badge_label.text = "%s %s · Ativo  [F10]" % [String(d["icon"]), String(d["short"])]
	_badge_label.add_theme_color_override("font_color", col.lightened(0.20))

# --- Modal de Recrutamento / Gerenciamento -----------------------------------

func _render_modal() -> void:
	if _modal_body == null or profile == null:
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	_modal_body.add_child(AETHRA_THEME.label("⚔ COMPANHEIROS DE TAVERNA  [F10]", 18, Color(1.0, 0.86, 0.42)))
	_modal_body.add_child(AETHRA_THEME.dim("Recrute aliados para lutar ao seu lado em Aethra! · Seu Ouro: %d" % profile.gold, 12))
	_modal_body.add_child(AETHRA_THEME.divider())

	for cid in COMP_ORDER:
		var d: Dictionary = COMP_DEFS[cid] as Dictionary
		var col: Color = d["color"] as Color
		var hired := profile.hired_companions.has(cid)
		var active: bool = profile.active_companion == cid
		if hired:
			var tag := " (ACOMPANHANDO)" if active else " — Convocar"
			_modal_body.add_child(_make_btn("%s %s · %s%s\n   %s" % [
				String(d["icon"]), String(d["nome"]), String(d["role"]), tag, String(d["desc"])],
				col, _set_active_companion.bind(cid), active))
		else:
			var cost := int(d["cost"])
			_modal_body.add_child(_make_btn("%s Recrutar %s (%d Ouro) — %s\n   %s" % [
				String(d["icon"]), String(d["nome"]), cost, String(d["role"]), String(d["desc"])],
				col, _hire_companion.bind(cid), profile.gold < cost))

	_modal_body.add_child(AETHRA_THEME.divider())
	if profile.active_companion != "":
		_modal_body.add_child(_make_btn("🛌 Dispensar Companheiro para Descansar na Taverna",
			Color(0.92, 0.68, 0.56), _dismiss_companion, false))
	_modal_body.add_child(_make_btn("Fechar ([F10] ou ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _hire_companion(cid: String) -> void:
	if profile == null or not COMP_DEFS.has(cid) or profile.hired_companions.has(cid):
		return
	var d: Dictionary = COMP_DEFS[cid] as Dictionary
	var cost := int(d["cost"])
	if not profile.spend_gold(cost):
		return
	profile.hired_companions.append(cid)
	profile.active_companion = cid
	profile_changed.emit()
	_spawn_companion(cid)
	if player != null:
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.4, 0.0), d["color"] as Color, 24, "star")
	status_message.emit("%s %s juntou-se à sua jornada! ([F10] para gerenciar)" % [String(d["icon"]), String(d["nome"])])
	_render_modal()

func _set_active_companion(cid: String) -> void:
	if profile == null or not profile.hired_companions.has(cid):
		return
	profile.active_companion = cid
	profile_changed.emit()
	_spawn_companion(cid)
	var d: Dictionary = COMP_DEFS[cid] as Dictionary
	status_message.emit("%s %s agora luta ao seu lado!" % [String(d["icon"]), String(d["nome"])])
	_render_modal()

func _dismiss_companion() -> void:
	if profile == null:
		return
	profile.active_companion = ""
	profile_changed.emit()
	_despawn_companion()
	status_message.emit("🛌 Seu companheiro voltou para descansar na taverna. ([F10] para chamar de volta)")
	_render_modal()

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	# Selo compacto do Companheiro ativo logo abaixo do minimapa (acima dos buffs culinários)
	_badge_panel = PanelContainer.new()
	_badge_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_badge_panel.offset_left = 14; _badge_panel.offset_right = 200
	_badge_panel.offset_top = 216; _badge_panel.offset_bottom = 242
	_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_panel.visible = false
	_ui_layer.add_child(_badge_panel)

	_badge_label = AETHRA_THEME.label("", 11, Color(1.0, 0.90, 0.52))
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_panel.add_child(_badge_label)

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
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.80, 0.36), 14, 2))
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

func _make_mat(col: Color, rough: float = 0.86, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = met
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 10
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
