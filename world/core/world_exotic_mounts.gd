class_name WorldExoticMounts
extends Node3D
## Item 4 — Montarias Novas Domáveis no Mundo & Seletor Rápido ([F11]):
## - 3 Santuários de Doma selvagens no mapa:
##   • Lobo Sombrio (Terras Sombrias): +32% velocidade e salto ágil
##   • Lagarto de Magma (Terras Dracônicas): 100% imune ao Rio de Magma (atravessa lava!)
##   • Grifo Alpino (Montanhas Anãs): asas articuladas + voo curto/planagem segurando [Espaço]
## - Interaja com [E] no santuário para domar com alimento/cristal (ou ração em Ouro),
##   e aperte [F11] em qualquer lugar para alternar entre todas as montarias domadas!

signal status_message(text: String)
signal profile_changed
signal waypoint_requested(pos2: Vector2, label_name: String)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const LOAD_DIST := 280.0
const UNLOAD_DIST := 360.0

const MOUNT_ORDER := ["cavalo", "lobo", "lagarto", "grifo"]

const MOUNT_DEFS := {
	"cavalo": {
		"id": "cavalo", "nome": "Cavalo Real", "icon": "🐴",
		"perk": "Montaria fiel de Aethra · Puxa a Carroça",
		"color": Color(0.95, 0.80, 0.42),
		"wild": false,
	},
	"lobo": {
		"id": "lobo", "nome": "Lobo Sombrio", "icon": "🐺",
		"perk": "+32% Velocidade de corrida & salto ágil",
		"color": Color(0.78, 0.48, 1.0),
		"wild": true, "pos": Vector2(2880.0, -760.0), "realm": "Terras Sombrias",
		"mat": "peixe", "mat_qty": 2, "mat_label": "2 Peixes", "gold_alt": 100,
	},
	"lagarto": {
		"id": "lagarto", "nome": "Lagarto de Magma", "icon": "🦎",
		"perk": "Imune ao fogo e repulsão — atravessa o Rio de Magma!",
		"color": Color(1.0, 0.46, 0.16),
		"wild": true, "pos": Vector2(2560.0, 2060.0), "realm": "Terras Dracônicas",
		"mat": "cristal", "mat_qty": 2, "mat_label": "2 Cristais", "gold_alt": 120,
	},
	"grifo": {
		"id": "grifo", "nome": "Grifo Alpino", "icon": "🦅",
		"perk": "Voo curto & planagem segurando [Espaço] no ar!",
		"color": Color(0.55, 0.94, 1.0),
		"wild": true, "pos": Vector2(1740.0, -2060.0), "realm": "Montanhas Anãs",
		"mat": "peixe_raro", "mat_qty": 1, "mat_label": "1 Peixe Raro", "gold_alt": 150,
	},
}

static func wild_sanctuaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mid in MOUNT_ORDER:
		var d: Dictionary = MOUNT_DEFS[mid] as Dictionary
		if bool(d.get("wild", false)):
			out.append(d)
	return out

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _spots: Array[Dictionary] = []
var _near_spot: Dictionary = {}
var _check_timer: float = 0.0
var _anim_t: float = 0.0
var _was_captured: bool = false

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _fly_panel: PanelContainer
var _fly_bar: ProgressBar
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	add_to_group("modal_ui")
	add_to_group("exotic_mounts_sys")

	_spots.clear()
	for d in wild_sanctuaries():
		var e := d.duplicate()
		e["node"] = null
		e["beast_pivot"] = null
		_spots.append(e)

	_build_ui()
	refresh_from_profile()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func refresh_from_profile() -> void:
	if profile != null and player != null and player.has_method("set_mount_species"):
		player.call("set_mount_species", profile.active_mount)

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _is_unlocked(mid: String) -> bool:
	return mid == "cavalo" or (profile != null and profile.unlocked_mounts.has(mid))

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_F11:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_F11 and not _any_other_modal_open():
		open_mount_selector()
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_E and not _near_spot.is_empty():
		if not bool(player.get("in_interior")) and not bool(player.get("sailing")) and not _any_other_modal_open():
			_open_tame_modal(_near_spot)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return
	_anim_t += delta
	for s in _spots:
		var bp = s.get("beast_pivot")
		if bp != null and is_instance_valid(bp):
			if bp.has_method("update_wild"):
				bp.call("update_wild", delta)
				(bp as Node3D).rotation.y += delta * 0.22
			else:
				(bp as Node3D).position.y = 0.08 + sin(_anim_t * 2.5) * 0.12
				(bp as Node3D).rotation.y += delta * 0.35

	# Barra discreta de Energia de Voo do Grifo (visível só ao voar ou recarregar!)
	if _fly_panel != null and _fly_bar != null:
		var is_gr := bool(player.get("mounted")) and not bool(player.get("wagon_attached")) \
				and String(player.get("active_mount_species")) == "grifo"
		var fuel := float(player.get("_griffin_fly_fuel")) if is_gr else 3.6
		var show_fly := is_gr and (fuel < 3.55 or (player is CharacterBody3D and not (player as CharacterBody3D).is_on_floor()))
		_fly_panel.visible = show_fly
		if show_fly:
			_fly_bar.value = clampf(fuel / 3.6 * 100.0, 0.0, 100.0)

	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")) or is_open():
		_near_spot = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var best: Dictionary = {}
	var best_d := 7.5
	for s in _spots:
		var sp: Vector2 = s["pos"] as Vector2
		var d2 := p2.distance_to(sp)
		var nd = s["node"]
		var owned := _is_unlocked(String(s["id"]))
		if nd == null and not owned and d2 <= LOAD_DIST:
			_spawn_wild_spot(s)
		elif nd != null and (d2 >= UNLOAD_DIST or owned):
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			s["node"] = null
			s["beast_pivot"] = null
		if not owned and d2 < best_d:
			best_d = d2
			best = s
	_near_spot = best

	if _prompt_panel != null:
		if not _near_spot.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] %s Domar %s Selvagem!" % [String(_near_spot["icon"]), String(_near_spot["nome"])]
		else:
			_prompt_panel.visible = false

# --- Modais: Doma Selvagem & Seletor Rápido [F11] ----------------------------

func open_mount_selector() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_render_selector_modal()
	_modal_root.visible = true

func _open_tame_modal(spot: Dictionary) -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_render_tame_modal(spot)
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _render_tame_modal(spot: Dictionary) -> void:
	if _modal_body == null or profile == null:
		return
	for ch in _modal_body.get_children():
		ch.queue_free()
	var mid := String(spot["id"])
	var col: Color = spot["color"] as Color
	var mat_id := String(spot["mat"])
	var mat_q := int(spot["mat_qty"])
	var gold_alt := int(spot["gold_alt"])
	var have_m := profile.material_count(mat_id)

	_modal_body.add_child(AETHRA_THEME.label("%s DOMAR %s" % [String(spot["icon"]), String(spot["nome"]).to_upper()], 18, col))
	_modal_body.add_child(AETHRA_THEME.dim("Habilidade especial: %s" % String(spot["perk"]), 12))
	_modal_body.add_child(AETHRA_THEME.divider())

	_modal_body.add_child(_make_btn("🐾 Domar oferecendo %s (Você tem: %d)" % [String(spot["mat_label"]), have_m],
		Color(0.45, 0.98, 0.64), _tame_mount.bind(mid, false), have_m < mat_q))
	_modal_body.add_child(_make_btn("🪙 Domar com Ração Mística (%d Ouro · Seu Ouro: %d)" % [gold_alt, profile.gold],
		Color(1.0, 0.86, 0.36), _tame_mount.bind(mid, true), profile.gold < gold_alt))
	_modal_body.add_child(_make_btn("Voltar (ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _tame_mount(mid: String, use_gold: bool) -> void:
	if profile == null or not MOUNT_DEFS.has(mid) or _is_unlocked(mid):
		return
	var d: Dictionary = MOUNT_DEFS[mid] as Dictionary
	if use_gold:
		if not profile.spend_gold(int(d["gold_alt"])):
			return
	else:
		if not profile.consume_materials({String(d["mat"]): int(d["mat_qty"])}):
			return

	profile.unlocked_mounts.append(mid)
	profile.active_mount = mid
	profile.add_xp(180)
	profile_changed.emit()
	if player != null and player.has_method("set_mount_species"):
		player.call("set_mount_species", mid)
	var sp: Vector2 = d["pos"] as Vector2
	var gh := world_map.get_height(sp.x, sp.y)
	SpellVFX.sparkle_burst(self, Vector3(sp.x, gh + 1.8, sp.y), d["color"] as Color, 32, "star")
	status_message.emit("%s Você domou o %s! (+180 XP · Use [H] para montar ou [F11] para trocar!)" % [
		String(d["icon"]), String(d["nome"])])
	_near_spot = {}
	_close_modal()

func _render_selector_modal() -> void:
	if _modal_body == null or profile == null:
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	_modal_body.add_child(AETHRA_THEME.label("🐾 MONTARIAS DE AETHRA  [F11]", 18, Color(1.0, 0.88, 0.42)))
	_modal_body.add_child(AETHRA_THEME.dim("Troque sua montaria ativa ou marque no mapa onde domar criaturas exóticas!", 11))
	_modal_body.add_child(AETHRA_THEME.divider())

	for mid in MOUNT_ORDER:
		var d: Dictionary = MOUNT_DEFS[mid] as Dictionary
		var owned := _is_unlocked(mid)
		var active: bool = profile.active_mount == mid
		var col: Color = d["color"] as Color
		if owned:
			var tag := " (ATIVA)" if active else " — Equipar"
			_modal_body.add_child(_make_btn("%s %s%s\n   %s" % [String(d["icon"]), String(d["nome"]), tag, String(d["perk"])],
				col, _select_mount.bind(mid), active))
		else:
			_modal_body.add_child(_make_btn("🔒 %s (%s) — Clique para marcar Santuário de Doma no Mapa" % [
				String(d["nome"]), String(d["realm"])], Color(0.68, 0.76, 0.86), _mark_wild_mount.bind(mid), false))

	_modal_body.add_child(AETHRA_THEME.divider())
	_modal_body.add_child(_make_btn("Fechar ([F11] ou ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _select_mount(mid: String) -> void:
	if profile == null or not _is_unlocked(mid):
		return
	profile.active_mount = mid
	profile_changed.emit()
	if player != null and player.has_method("set_mount_species"):
		player.call("set_mount_species", mid)
	var d: Dictionary = MOUNT_DEFS[mid] as Dictionary
	status_message.emit("%s Montaria ativa trocada para: %s! (%s)" % [
		String(d["icon"]), String(d["nome"]), String(d["perk"])])
	_render_selector_modal()

func _mark_wild_mount(mid: String) -> void:
	var d: Dictionary = MOUNT_DEFS[mid] as Dictionary
	var sp: Vector2 = d["pos"] as Vector2
	waypoint_requested.emit(sp, "🐾 Doma: " + String(d["nome"]))
	status_message.emit("📍 Santuário do %s marcado no mapa (%s)!" % [String(d["nome"]), String(d["realm"])])
	_close_modal()

# --- Modelo 3D dos Santuários de Doma Selvagens ------------------------------

func _spawn_wild_spot(s: Dictionary) -> void:
	var sp: Vector2 = s["pos"] as Vector2
	var gh := world_map.get_height(sp.x, sp.y)
	var col: Color = s["color"] as Color
	var mid := String(s["id"])

	var root := Node3D.new()
	root.name = "Doma_" + mid
	root.position = Vector3(sp.x, gh, sp.y)
	add_child(root)

	var ring_m := StandardMaterial3D.new()
	ring_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_m.albedo_color = Color(col.r, col.g, col.b, 0.42)
	ring_m.emission_enabled = true; ring_m.emission = col; ring_m.emission_energy_multiplier = 2.6
	_add_cyl(root, Vector3(0.0, 0.08, 0.0), 4.2, 4.2, 0.06, ring_m)

	# Santuário 3D real ao redor da criatura selvagem (rochas, árvores do bioma, ruínas e flores)
	WorldPresets.spawn_nature(root, "RockPath_Round_Wide", Vector3(0.0, 0.03, 0.0), 0.3, 1.8)
	var rock_models := ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		var rr := 5.4 + float(i % 2) * 1.4
		WorldPresets.spawn_nature(root, String(rock_models[i % 3]),
			Vector3(cos(a) * rr, 0.0, sin(a) * rr), a, 0.72 + float(i % 2) * 0.25)
	if mid == "lobo":
		WorldPresets.spawn_nature(root, "TwistedTree_1", Vector3(-6.2, 0.0, -4.4), 0.6, 1.0)
		WorldPresets.spawn_nature(root, "TwistedTree_2", Vector3(6.0, 0.0, -4.8), 2.1, 0.95)
		WorldPresets.spawn_nature(root, "Mushroom_Common", Vector3(-2.6, 0.0, 3.2), 0.5, 1.25)
		WorldPresets.spawn_kit(root, "Corner_Exterior_Brick", Vector3(0.0, 0.0, -6.2), 0.0, Vector3(1.1, 1.0, 1.1), false)
	elif mid == "lagarto":
		WorldPresets.spawn_nature(root, "DeadTree_2", Vector3(-6.4, 0.0, -4.2), 1.0, 0.95, true)
		WorldPresets.spawn_nature(root, "DeadTree_4", Vector3(6.2, 0.0, -4.6), 2.4, 0.90, true)
		WorldPresets.spawn_kit(root, "Prop_Brick2", Vector3(-3.4, 0.0, 2.8), 0.8, Vector3(1.6, 1.6, 1.6), false)
		WorldPresets.spawn_kit(root, "Prop_Brick4", Vector3(3.6, 0.0, 2.4), 1.9, Vector3(1.5, 1.5, 1.5), false)
	else:
		WorldPresets.spawn_nature(root, "Pine_1", Vector3(-6.8, 0.0, -4.8), 0.5, 0.95)
		WorldPresets.spawn_nature(root, "Pine_2", Vector3(6.6, 0.0, -5.0), 1.7, 0.90)
		WorldPresets.spawn_nature(root, "Bush_Common_Flowers", Vector3(-3.4, 0.0, 3.4), 0.4, 1.05)
		WorldPresets.spawn_kit(root, "Wall_Arch", Vector3(0.0, 0.0, -6.4), 0.0, Vector3(1.35, 1.35, 1.35), false)

	# Usa o rig articulado real do MountRig (com patas, cabeça esculpida, espinhos de lava ou asas do Grifo!)
	var wild_rig := MountRig.new()
	wild_rig.name = "CriaturaSelvagem_" + mid
	wild_rig.scale = Vector3(1.16, 1.16, 1.16)
	root.add_child(wild_rig)
	wild_rig.setup_wild(mid)
	var pivot: Node3D = wild_rig

	var lt := OmniLight3D.new()
	lt.light_color = col; lt.light_energy = 2.8; lt.omni_range = 20.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 2.8, 0.0)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "%s %s Selvagem\n[E] Domar Montaria" % [String(s["icon"]), String(s["nome"])]
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col.lightened(0.20); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 3.6, 0.0); lbl.visibility_range_end = 78.0
	root.add_child(lbl)

	s["node"] = root
	s["beast_pivot"] = pivot

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -245; _prompt_panel.offset_right = 245
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.55, 0.94, 1.0), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(0.92, 0.98, 1.0))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Barra compacta de Energia de Voo do Grifo Alpino
	_fly_panel = PanelContainer.new()
	_fly_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fly_panel.offset_left = -110; _fly_panel.offset_right = 110
	_fly_panel.offset_top = -248; _fly_panel.offset_bottom = -222
	_fly_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.04, 0.07, 0.86), Color(0.55, 0.94, 1.0), 8, 1))
	_fly_panel.visible = false
	_ui_layer.add_child(_fly_panel)

	var fvb := HBoxContainer.new()
	fvb.add_theme_constant_override("separation", 6)
	fvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_panel.add_child(fvb)
	var flbl := AETHRA_THEME.label("🦅 Voo", 10, Color(0.68, 0.96, 1.0))
	flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fvb.add_child(flbl)
	_fly_bar = ProgressBar.new()
	_fly_bar.min_value = 0.0; _fly_bar.max_value = 100.0; _fly_bar.value = 100.0
	_fly_bar.show_percentage = false
	_fly_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fly_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fly_bar.custom_minimum_size = Vector2(0, 8)
	_fly_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fbg := StyleBoxFlat.new(); fbg.bg_color = Color(0.05, 0.08, 0.14, 0.9); fbg.set_corner_radius_all(3)
	var ffl := StyleBoxFlat.new(); ffl.bg_color = Color(0.45, 0.94, 1.0, 0.95); ffl.set_corner_radius_all(3)
	_fly_bar.add_theme_stylebox_override("background", fbg)
	_fly_bar.add_theme_stylebox_override("fill", ffl)
	fvb.add_child(_fly_bar)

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
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.55, 0.92, 1.0), 14, 2))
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

func _make_mat(col: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough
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
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 14
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
