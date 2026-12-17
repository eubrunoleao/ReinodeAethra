class_name WorldCombatPolish
extends Node3D
## Pacote H — Polimento de Combate, Barra de Chefe Cinematográfica, Poções Rápidas e Arena de Duelo:
## 1. Barra de Chefe no topo da tela para qualquer chefe vivo (Monstro Antigo, Campeão de Incursão,
##    Mini-Chefe de Masmorra ou Campeão da Arena) dentro de 48 m, com rastro dourado de dano.
## 2. Poções rápidas em combate: [5] Poção de Vida (+55% HP), [6] Poção de Mana (+65% Mana).
## 3. Arena de Duelo na Ilha de Aethra (centro do Lago): desafie campeões das 6 raças 1v1 ([E])!

signal status_message(text: String)
signal profile_changed

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const ARENA_POS := Vector2(-14.0, -152.0)
const ARENA_CHAMPIONS := [
	{"id": "duel_hum",   "nome": "Cavaleiro de Asmeridios", "titulo": "Campeão Humano",     "species": "Puglin", "var": 1, "lv": 6,  "gold": 120, "xp": 95},
	{"id": "duel_orc",   "nome": "Chefe de Oritio",         "titulo": "Campeão Orc",        "species": "Puglin", "var": 2, "lv": 10, "gold": 170, "xp": 135},
	{"id": "duel_elf",   "nome": "Guardião de Elysiania",   "titulo": "Campeão Élfico",     "species": "Imp",    "var": 2, "lv": 14, "gold": 220, "xp": 175},
	{"id": "duel_ana",   "nome": "Martelo de Eldros",       "titulo": "Campeão Anão",       "species": "Puglin", "var": 3, "lv": 18, "gold": 280, "xp": 220},
	{"id": "duel_som",   "nome": "Lâmina de Samodyr",       "titulo": "Campeão Sombrio",    "species": "Imp",    "var": 1, "lv": 22, "gold": 340, "xp": 270},
	{"id": "duel_dra",   "nome": "Dragão de Ragnar",        "titulo": "Campeão Dracônico",  "species": "Imp",    "var": 3, "lv": 26, "gold": 420, "xp": 340},
]

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter

var _arena_node: Node3D
var _arena_master_pos: Vector3 = Vector3.ZERO
var _near_arena: bool = false
var _active_duel_mob: Node3D
var _active_duel_def: Dictionary = {}
var _was_captured: bool = false
var _potion_cd: float = 0.0
var _scan_timer: float = 0.0

var _current_boss: Node3D
var _boss_trail_val: float = 100.0

var _ui_layer: CanvasLayer
var _boss_panel: PanelContainer
var _boss_name_lbl: Label
var _boss_title_lbl: Label
var _boss_trail_bar: ProgressBar
var _boss_hp_bar: ProgressBar
var _boss_hp_fill: StyleBoxFlat
var _boss_hp_txt: Label
var _potion_bar: PanelContainer
var _potion_lbl: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _champs_box: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_fighter: Fighter) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	add_to_group("modal_ui")
	_build_arena_podium()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _build_arena_podium() -> void:
	var gh := world_map.get_height(ARENA_POS.x, ARENA_POS.y)
	_arena_master_pos = Vector3(ARENA_POS.x, gh, ARENA_POS.y)
	_arena_node = Node3D.new()
	_arena_node.name = "ArenaIlhaAethra"
	_arena_node.position = _arena_master_pos

	var stone := StandardMaterial3D.new(); stone.albedo_color = Color("#5d6470"); stone.roughness = 0.85
	var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#e0b64a"); gold.metallic = 0.5; gold.roughness = 0.35

	var ped := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 1.4; pm.bottom_radius = 1.7; pm.height = 0.7; pm.radial_segments = 10
	ped.mesh = pm; ped.material_override = stone; ped.position.y = 0.35
	_arena_node.add_child(ped)

	# Espada / estandarte de arena dourado no pedestal.
	var pole := MeshInstance3D.new()
	var plm := CylinderMesh.new(); plm.top_radius = 0.08; plm.bottom_radius = 0.08; plm.height = 3.2
	pole.mesh = plm; pole.material_override = gold; pole.position.y = 2.0
	_arena_node.add_child(pole)

	var cross := MeshInstance3D.new()
	var cbm := BoxMesh.new(); cbm.size = Vector3(1.1, 0.16, 0.16)
	cross.mesh = cbm; cross.material_override = gold; cross.position.y = 2.65
	_arena_node.add_child(cross)

	var lbl := Label3D.new()
	lbl.text = "⚔ Arena de Duelo de Aethra\n[E] Desafiar Campeões das 6 Raças"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26; lbl.pixel_size = 0.0085; lbl.outline_size = 6
	lbl.modulate = Color(1.0, 0.84, 0.38)
	lbl.position.y = 4.1
	lbl.visibility_range_end = 52.0
	_arena_node.add_child(lbl)
	add_child(_arena_node)

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 8
	add_child(_ui_layer)

	# --- Barra de Chefe Cinematográfica (abaixo da bússola) ---
	_boss_panel = PanelContainer.new()
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -270; _boss_panel.offset_right = 270
	_boss_panel.offset_top = 48; _boss_panel.offset_bottom = 114
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.018, 0.020, 0.88), AETHRA_THEME.GOLD, 10, 2))
	_boss_panel.visible = false
	_ui_layer.add_child(_boss_panel)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 3)
	_boss_panel.add_child(bvb)

	var head := HBoxContainer.new()
	bvb.add_child(head)
	_boss_name_lbl = AETHRA_THEME.label("CHEFE", 15, AETHRA_THEME.GOLD_BRIGHT)
	_boss_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_boss_name_lbl)
	_boss_title_lbl = AETHRA_THEME.label("", 11, Color(1.0, 0.62, 0.56))
	head.add_child(_boss_title_lbl)

	var bar_stack := Control.new()
	bar_stack.custom_minimum_size = Vector2(510, 18)
	bvb.add_child(bar_stack)

	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.08, 0.04, 0.05, 0.95)
	bg_bar.set_corner_radius_all(4)
	var trail_fill := StyleBoxFlat.new()
	trail_fill.bg_color = Color(1.0, 0.78, 0.28, 0.85)
	trail_fill.set_corner_radius_all(4)
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.84, 0.16, 0.22, 0.98)
	hp_fill.set_corner_radius_all(4)
	_boss_hp_fill = hp_fill

	_boss_trail_bar = ProgressBar.new()
	_boss_trail_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_trail_bar.show_percentage = false
	_boss_trail_bar.add_theme_stylebox_override("background", bg_bar)
	_boss_trail_bar.add_theme_stylebox_override("fill", trail_fill)
	bar_stack.add_child(_boss_trail_bar)

	var empty_bg := StyleBoxEmpty.new()
	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.add_theme_stylebox_override("background", empty_bg)
	_boss_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	bar_stack.add_child(_boss_hp_bar)

	_boss_hp_txt = AETHRA_THEME.label("", 11, Color.WHITE)
	_boss_hp_txt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_hp_txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_stack.add_child(_boss_hp_txt)

	# --- Pill discreto de Poções Rápidas [5] / [6] acima da barra inferior direita ---
	_potion_bar = PanelContainer.new()
	_potion_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_potion_bar.offset_left = -225; _potion_bar.offset_right = -14
	_potion_bar.offset_top = -34; _potion_bar.offset_bottom = -6
	_potion_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_bar.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.032, 0.055, 0.72), AETHRA_THEME.GOLD_DIM, 6, 1))
	_ui_layer.add_child(_potion_bar)

	_potion_lbl = AETHRA_THEME.label("", 11, Color(0.90, 0.94, 0.98))
	_potion_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_bar.add_child(_potion_lbl)

	# --- Prompt Arena + Modal ---
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -220; _prompt_panel.offset_right = 220
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.025, 0.02, 0.90), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("[E] Arena de Duelo · Desafiar Campeão Racial", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.018, 0.028, 0.76)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := AETHRA_THEME.label("⚔ Arena de Duelo · Ilha de Aethra", 18, AETHRA_THEME.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var sub := AETHRA_THEME.dim("Escolha um Campeão para duelar no Santuário da Convergência:", 12)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	vb.add_child(AETHRA_THEME.divider())

	_champs_box = VBoxContainer.new()
	_champs_box.add_theme_constant_override("separation", 6)
	vb.add_child(_champs_box)
	for ch in ARENA_CHAMPIONS:
		var btn := Button.new()
		btn.text = "⚔ %s (%s · Nv.%d) — +%d Ouro · +%d XP" % [
			String(ch["nome"]), String(ch["titulo"]), int(ch["lv"]), int(ch["gold"]), int(ch["xp"])]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT)
		btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 8))
		btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 8))
		btn.pressed.connect(_start_duel.bind(ch))
		_champs_box.add_child(btn)

	var close_btn := Button.new()
	close_btn.text = "Fechar (ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	close_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	close_btn.pressed.connect(_close_modal)
	vb.add_child(close_btn)

func _process(delta: float) -> void:
	if player == null:
		return
	if _potion_cd > 0.0:
		_potion_cd = maxf(_potion_cd - delta, 0.0)
	if _potion_lbl != null and profile != null:
		_potion_lbl.text = "[5] 🧪 Vida: %d   ·   [6] 🔮 Mana: %d" % [
			profile.potion_count("vida"), profile.potion_count("mana")]

	# Checa vitória em duelo da Arena.
	if _active_duel_mob != null:
		if not is_instance_valid(_active_duel_mob):
			_active_duel_mob = null
			_active_duel_def.clear()
		else:
			var df = _active_duel_mob.get("fighter")
			if df != null and bool(df.get("dead")):
				_finish_duel_victory()

	# Atualiza Barra de Chefe suavemente.
	_scan_timer += delta
	if _scan_timer >= 0.25:
		_scan_timer = 0.0
		_scan_nearby_boss()
		_near_arena = not bool(player.get("in_interior")) and not bool(player.get("sailing")) \
			and player.global_position.distance_to(_arena_master_pos) <= 7.0 \
			and _active_duel_mob == null
		if _prompt_panel != null:
			_prompt_panel.visible = _near_arena and not is_open()

	_update_boss_bar(delta)

func _scan_nearby_boss() -> void:
	var best: Node3D = null
	var best_d := 58.0
	var p := player.global_position
	for node in get_tree().get_nodes_in_group("boss_monster"):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var mf = node.get("fighter")
		if mf == null or bool(mf.get("dead")):
			continue
		var d := p.distance_to((node as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = node as Node3D
	if best != _current_boss:
		_current_boss = best
		if _current_boss != null:
			var bf: Fighter = _current_boss.get("fighter")
			_boss_trail_val = bf.health if bf != null else 100.0

func _update_boss_bar(delta: float) -> void:
	if _boss_panel == null:
		return
	if _current_boss == null or not is_instance_valid(_current_boss):
		_boss_panel.visible = false
		return
	var bf: Fighter = _current_boss.get("fighter")
	if bf == null or bf.dead:
		_boss_panel.visible = false
		_current_boss = null
		return
	_boss_panel.visible = true
	var dname := String(_current_boss.get("display_name"))
	var btitle := String(_current_boss.get("boss_title"))
	var lv := int(_current_boss.get("monster_level"))
	var phase_v = _current_boss.get("current_phase")
	var phase: int = int(phase_v) if phase_v != null else 1
	if phase >= 2:
		_boss_name_lbl.text = "🔥 %s  (Nv.%d · FASE II)" % [dname, lv]
		_boss_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.26))
		if _boss_hp_fill != null:
			_boss_hp_fill.bg_color = Color(1.0, 0.34, 0.08, 0.98)
	else:
		_boss_name_lbl.text = "☠ %s  (Nv.%d)" % [dname, lv]
		_boss_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56))
		if _boss_hp_fill != null:
			_boss_hp_fill.bg_color = Color(0.84, 0.16, 0.22, 0.98)
	_boss_title_lbl.text = btitle
	_boss_hp_bar.max_value = bf.max_health
	_boss_hp_bar.value = bf.health
	_boss_trail_bar.max_value = bf.max_health
	_boss_trail_val = lerpf(_boss_trail_val, bf.health, clampf(delta * 3.5, 0.0, 1.0))
	if _boss_trail_val < bf.health:
		_boss_trail_val = bf.health
	_boss_trail_bar.value = _boss_trail_val
	_boss_hp_txt.text = "%.0f / %.0f" % [bf.health, bf.max_health]

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return
	if ke.keycode == KEY_5:
		_use_potion("vida")
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_6:
		_use_potion("mana")
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E and _near_arena:
		_open_modal()
		get_viewport().set_input_as_handled()

func _use_potion(kind: String) -> void:
	if profile == null or fighter == null or fighter.dead:
		return
	if _potion_cd > 0.0:
		status_message.emit("Poção em recarga (%.1fs)..." % _potion_cd)
		Sfx.play("ui_denied")
		return
	if not profile.consume_potion(kind):
		status_message.emit("Sem Poção de %s! Compre no Mercador Real ou destile na Forja." % kind.capitalize())
		Sfx.play("ui_denied")
		return
	_potion_cd = 2.0
	Sfx.play("potion", player.global_position)
	if kind == "vida":
		var heal_amt := fighter.max_health * 0.55
		fighter.heal(heal_amt)
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.42, 0.96, 0.58), 14, "heal_ring")
		status_message.emit("🧪 Poção de Vida usada! (+%.0f HP)" % heal_amt)
	else:
		var mana_amt := fighter.max_mana * 0.65
		fighter.restore_mana(mana_amt)
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.45, 0.78, 1.0), 14, "ring")
		status_message.emit("🔮 Poção de Mana usada! (+%.0f Mana)" % mana_amt)
	profile_changed.emit()

func _open_modal() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	_modal_root.visible = true
	Sfx.play("page_place", Vector3.INF, -4.0)

func _close_modal() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	Sfx.play("pouch")
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _start_duel(ch: Dictionary) -> void:
	_close_modal()
	Sfx.play("arena_gong")
	if _active_duel_mob != null and is_instance_valid(_active_duel_mob):
		_active_duel_mob.queue_free()
	_active_duel_def = ch.duplicate()
	var spawn2 := Vector2(0.0, -150.0)
	var sy := world_map.get_height(spawn2.x, spawn2.y) + 1.0
	var mob := WorldMonsterScript.new()
	mob.setup_monster(String(ch["species"]), String(ch["nome"]), int(ch["var"]),
		int(ch["lv"]), world_map, int(ch["xp"]), 1.42)
	mob.is_boss_tier = true
	mob.boss_title = String(ch["titulo"])
	mob.respawn_time = 9999.0
	mob.aggro_radius = 36.0
	mob.leash_radius = 44.0
	mob.position = Vector3(spawn2.x, sy, spawn2.y)
	add_child(mob)
	_active_duel_mob = mob
	SpellVFX.sparkle_burst(self, Vector3(spawn2.x, sy + 1.0, spawn2.y), Color(1.0, 0.85, 0.35), 18, "star")
	status_message.emit("⚔ Duelo iniciado contra %s (%s)!" % [String(ch["nome"]), String(ch["titulo"])])

func _finish_duel_victory() -> void:
	var ch := _active_duel_def.duplicate()
	_active_duel_def.clear()
	var mob_ref := _active_duel_mob
	_active_duel_mob = null
	if mob_ref != null and is_instance_valid(mob_ref):
		var t := get_tree().create_timer(2.5)
		t.timeout.connect(func() -> void:
			if is_instance_valid(mob_ref):
				mob_ref.queue_free()
		)
	var g := int(ch.get("gold", 150))
	if profile != null:
		profile.add_gold(g)
		profile_changed.emit()
	Sfx.play("level_up")
	Sfx.play("coins", Vector3.INF, -3.0)
	status_message.emit("🏆 Vitória na Arena contra %s! +%d Ouro de prêmio!" % [String(ch.get("nome", "Campeão")), g])
