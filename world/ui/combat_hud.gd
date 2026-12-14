class_name CombatHUD
extends CanvasLayer
## HUD de combate do PvP.
##
## Layout:
## - retrato circular 3D do personagem à esquerda, com arcos semicirculares de
##   vida e mana ao redor (sem percentuais) e o nome abaixo;
## - barra central inferior com dois slots de arma + quatro slots de habilidade;
## - moldura do alvo travado, status ativos e números de dano.
##
## A HUD só lê os sistemas (Fighter, WeaponManager, SkillManager) e reage por
## sinais; nenhuma regra de combate vive aqui.

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const ACCENT := Color(0.52, 0.72, 1.0)
const GOLD := Color(0.85, 0.72, 0.35)
const TEXT_DIM := Color(0.68, 0.74, 0.84)
const HEALTH_COLOR := Color(0.84, 0.22, 0.28)
const MANA_COLOR := Color(0.32, 0.58, 0.98)
const ENEMY_COLOR := Color(0.92, 0.40, 0.32)
const ALLY_COLOR := Color(0.45, 0.85, 0.55)

const WEAPON_ICONS := {
	"espada": "res://assets/packs/armas_kaykit/icons/Sword00_icon.png",
	"arco": "res://assets/packs/armas_kaykit/icons/Bow00_icon.png",
	"manoplas": "res://assets/packs/armas_kaykit/icons/Mace00_icon.png",
	"martelo": "res://assets/packs/armas_kaykit/icons/Mace00_icon.png",
	"foice": "res://assets/packs/armas_kaykit/icons/Axe00_icon.png",
	"tridente": "res://assets/packs/armas_kaykit/icons/Staff00_icon.png",
	"adagas": "res://assets/packs/armas_kaykit/icons/Knife00_icon.png",
	"varinha": "res://assets/packs/armas_kaykit/icons/Staff00_icon.png",
	"clava": "res://assets/packs/armas_kaykit/icons/Mace00_icon.png",
	"cajado": "res://assets/packs/armas_kaykit/icons/Staff00_icon.png",
}

const ABILITY_ICON_DIR := "res://assets/packs/efeitos/ability_icons/"
const ELEMENT_ABILITY_ICONS := {
	"luz": "_Heal.png",
	"fogo": "_Immortal_Flame.png",
	"vento": "_Frozen_Time_Bomb.png",
	"terra": "_Taunt.png",
	"sombrio": "_Mana_Drain.png",
	"agua": "_Blizzard.png",
}

var profile: PlayerProfile
var fighter: Fighter
var combat: CombatController
var target_lock: TargetLock
var weapon_manager: WeaponManager
var skill_manager: SkillManager

var _root: Control
var _arc: CombatArcGauge
var _name_label: Label
var _level_label: Label
var _vitals_label: Label
var _status_row: HBoxContainer
var _lock_label: Label
var _damage_flash: ColorRect
var _damage_flash_tween: Tween
var _weapon_slots: Array = []
var _skill_slots: Array = []
var _target_panel: PanelContainer
var _target_name: Label
var _target_level: Label
var _target_health: ProgressBar
var _target_health_text: Label
var _feed: VBoxContainer
var _status_timer := 0.0
var _portrait_render_frames := 0

var _portrait_rect: TextureRect
var _portrait_viewport: SubViewport
var _portrait_model: Node3D
## Callable opcional que devolve a direção de mira do jogador para os cliques na HUD.
var aim_provider: Callable

func set_aim_provider(provider: Callable) -> void:
	aim_provider = provider

func setup(p_profile: PlayerProfile, p_fighter: Fighter, p_combat: CombatController,
		p_target_lock: TargetLock = null, p_weapon_manager: WeaponManager = null,
		p_skill_manager: SkillManager = null) -> void:
	profile = p_profile
	fighter = p_fighter
	combat = p_combat
	target_lock = p_target_lock
	weapon_manager = p_weapon_manager
	skill_manager = p_skill_manager
	_build_ui()
	_connect_signals()
	_refresh_all()
	_build_portrait()

func _connect_signals() -> void:
	if fighter != null:
		fighter.health_changed.connect(_on_health_changed)
		fighter.mana_changed.connect(_on_mana_changed)
		fighter.damage_taken.connect(_on_damage_taken)
		fighter.hit_landed.connect(_on_hit_landed)
		fighter.healed.connect(_on_healed)
		fighter.died.connect(_on_died)
		fighter.guard_broken.connect(_on_guard_broken)
	if combat != null:
		combat.ability_used.connect(_on_ability_used)
		combat.ability_failed.connect(_on_ability_failed)
	if weapon_manager != null:
		weapon_manager.slots_changed.connect(_on_weapon_slots_changed)
		weapon_manager.switch_started.connect(_on_switch_started)
		weapon_manager.switch_blocked.connect(_on_switch_blocked)
	if skill_manager != null:
		skill_manager.slots_changed.connect(_on_skill_slots_changed)
		skill_manager.skill_failed.connect(_on_skill_failed)
		skill_manager.skill_used.connect(_on_skill_used)

# --- Construção -------------------------------------------------------------

func _build_ui() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_damage_flash = ColorRect.new()
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_flash.color = Color(0.86, 0.10, 0.12, 0.0)
	_root.add_child(_damage_flash)
	_build_portrait_panel()
	_build_action_bar()
	_build_target_frame()
	_build_feed()

func _build_portrait_panel() -> void:
	var panel := _panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 14
	panel.offset_right = 214
	panel.offset_bottom = -40
	panel.offset_top = -290
	panel.custom_minimum_size = Vector2(200, 250)
	_root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)

	var stack := Control.new()
	stack.custom_minimum_size = Vector2(156, 156)
	stack.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(stack)

	_portrait_viewport = SubViewport.new()
	_portrait_viewport.size = Vector2i(128, 128)
	_portrait_viewport.own_world_3d = true
	_portrait_viewport.transparent_bg = true
	_portrait_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_portrait_viewport.msaa_3d = Viewport.MSAA_DISABLED
	stack.add_child(_portrait_viewport)

	_portrait_rect = TextureRect.new()
	_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.offset_left = 12
	_portrait_rect.offset_top = 12
	_portrait_rect.offset_right = -12
	_portrait_rect.offset_bottom = -12
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_rect.texture = _portrait_viewport.get_texture()
	var mask_mat := ShaderMaterial.new()
	var mask_shader := Shader.new()
	mask_shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = UV - vec2(0.5);
	if (length(p) > 0.5) {
		discard;
	}
	COLOR = texture(TEXTURE, UV);
}
"""
	mask_mat.shader = mask_shader
	_portrait_rect.material = mask_mat
	stack.add_child(_portrait_rect)

	_arc = CombatArcGauge.new()
	_arc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arc.stroke = 7.0
	stack.add_child(_arc)

	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 15)
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(_name_label)

	_level_label = Label.new()
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 11)
	_level_label.add_theme_color_override("font_color", TEXT_DIM)
	vb.add_child(_level_label)

	_vitals_label = Label.new()
	_vitals_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vitals_label.add_theme_font_size_override("font_size", 11)
	_vitals_label.add_theme_color_override("font_color", Color(0.95, 0.84, 0.84))
	vb.add_child(_vitals_label)

	_status_row = HBoxContainer.new()
	_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_status_row.add_theme_constant_override("separation", 4)
	vb.add_child(_status_row)

	_lock_label = Label.new()
	_lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lock_label.add_theme_font_size_override("font_size", 10)
	_lock_label.add_theme_color_override("font_color", TEXT_DIM)
	vb.add_child(_lock_label)

func _build_action_bar() -> void:
	# CenterContainer em faixa inferior inteira garante centralização real em qualquer
	# resolução sem nunca sobrepor o retrato à esquerda nem a barra de status abaixo.
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	holder.offset_left = 0
	holder.offset_right = 0
	holder.offset_bottom = -40
	holder.offset_top = -134
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar)

	for index in 2:
		_weapon_slots.append(_make_weapon_slot(index))
		bar.add_child(_weapon_slots[index]["panel"])

	var separator := VSeparator.new()
	separator.custom_minimum_size = Vector2(10, 0)
	bar.add_child(separator)

	for index in SkillManager.SLOT_COUNT:
		_skill_slots.append(_make_skill_slot(index))
		bar.add_child(_skill_slots[index]["panel"])

func _make_weapon_slot(index: int) -> Dictionary:
	var panel := _slot_panel()
	panel.custom_minimum_size = Vector2(72, 92)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	panel.add_child(vb)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon)
	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(name_label)
	var key_label := Label.new()
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 10)
	key_label.add_theme_color_override("font_color", GOLD)
	key_label.text = str(index + 1)
	vb.add_child(key_label)
	return {"panel": panel, "icon": icon, "name": name_label, "key": key_label}

func _make_skill_slot(_index: int) -> Dictionary:
	var panel := _slot_panel()
	panel.gui_input.connect(_on_skill_slot_input.bind(_index))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	panel.add_child(vb)
	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(48, 48)
	icon_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon_box.clip_contents = true
	vb.add_child(icon_box)
	var icon := TextureRect.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(icon)
	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.02, 0.04, 0.72)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	icon_box.add_child(overlay)
	var key_label := Label.new()
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 10)
	key_label.add_theme_color_override("font_color", GOLD)
	vb.add_child(key_label)
	var cooldown := Label.new()
	cooldown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cooldown.add_theme_font_size_override("font_size", 10)
	cooldown.add_theme_color_override("font_color", TEXT_DIM)
	vb.add_child(cooldown)
	return {
		"panel": panel, "icon": icon, "overlay": overlay,
		"key": key_label, "cooldown": cooldown, "icon_box": icon_box,
	}

func _slot_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(68, 92)
	panel.clip_contents = true
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _slot_style(false))
	return panel

func _slot_style(active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.10, 0.92)
	style.border_color = GOLD if active else Color(0.25, 0.34, 0.52, 0.8)
	style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.06, 0.11, 0.90)
	style.border_color = Color(0.28, 0.42, 0.68, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel

func _build_target_frame() -> void:
	_target_panel = _panel()
	_target_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_target_panel.offset_left = -296
	_target_panel.offset_right = -16
	_target_panel.offset_top = 16
	_target_panel.offset_bottom = 108
	_target_panel.custom_minimum_size = Vector2(280, 92)
	_target_panel.visible = false
	_root.add_child(_target_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_target_panel.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	_target_name = Label.new()
	_target_name.add_theme_font_size_override("font_size", 15)
	_target_name.add_theme_color_override("font_color", ENEMY_COLOR)
	_target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_target_name)
	_target_level = Label.new()
	_target_level.add_theme_font_size_override("font_size", 13)
	_target_level.add_theme_color_override("font_color", TEXT_DIM)
	header.add_child(_target_level)
	_target_health = _make_bar(ENEMY_COLOR)
	vb.add_child(_target_health)
	_target_health_text = Label.new()
	_target_health_text.add_theme_font_size_override("font_size", 11)
	_target_health_text.add_theme_color_override("font_color", TEXT_DIM)
	vb.add_child(_target_health_text)

func _make_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.13, 0.95)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _build_feed() -> void:
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.offset_left = -296
	_feed.offset_right = -16
	_feed.offset_top = 118
	_feed.offset_bottom = 340
	_feed.custom_minimum_size = Vector2(280, 0)
	_feed.add_theme_constant_override("separation", 2)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_feed)

# --- Retrato 3D -------------------------------------------------------------

func _build_portrait() -> void:
	if _portrait_viewport == null or profile == null:
		return
	for child in _portrait_viewport.get_children():
		_portrait_viewport.remove_child(child)
		child.queue_free()
	var path := SettlementData.character_path(profile.race_id, profile.gender)
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path(profile.race_id, "masculino")
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.06, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.82)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_portrait_viewport.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 28, 0)
	key.light_color = Color(1.0, 0.93, 0.82)
	key.light_energy = 1.6
	_portrait_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18, 160, 0)
	rim.light_color = Color(0.55, 0.70, 1.0)
	rim.light_energy = 0.9
	_portrait_viewport.add_child(rim)

	var camera := Camera3D.new()
	camera.fov = 28.0
	camera.current = true
	_portrait_viewport.add_child(camera)

	_portrait_model = packed.instantiate()
	_portrait_viewport.add_child(_portrait_model)
	var box := _model_bounds(_portrait_model)
	if box.size == Vector3.ZERO:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0))
	var center := box.get_center()
	var radius := maxf(box.size.y, maxf(box.size.x, box.size.z)) * 0.6
	var distance := radius / tan(deg_to_rad(camera.fov * 0.5)) * 1.05
	camera.position = center + Vector3(0.0, box.size.y * 0.10, distance)
	camera.look_at(center, Vector3.UP)
	var anim := _find_anim(_portrait_model)
	if anim != null and anim.has_animation("UAL1/Idle"):
		anim.play("UAL1/Idle")
	# Renderiza 6 frames para assentar a pose de Idle e depois congela (custo zero de GPU por frame).
	_portrait_render_frames = 6
	_portrait_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _model_bounds(root: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh_instance := node as MeshInstance3D
			var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child in node.get_children():
			stack.append(child)
	return result

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null

# --- Atualização ------------------------------------------------------------

func _process(delta: float) -> void:
	if _portrait_render_frames > 0:
		_portrait_render_frames -= 1
		if _portrait_render_frames == 0 and _portrait_viewport != null:
			_portrait_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_update_skill_cooldowns()
	_update_target()
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 0.25
		_update_statuses()

func _refresh_all() -> void:
	if fighter != null:
		_on_health_changed(fighter.health, fighter.max_health)
		_on_mana_changed(fighter.mana, fighter.max_mana)
		if profile != null:
			_name_label.text = profile.player_name
			_level_label.text = "Nível %d · %s" % [profile.level, profile.race_title()]
	_update_weapon_slots()
	_update_skill_slots()
	_update_statuses()

func _on_health_changed(current: float, maximum: float) -> void:
	if _arc != null:
		_arc.health_ratio = current / maxf(maximum, 1.0)
	_update_vitals_label()

func _on_mana_changed(current: float, maximum: float) -> void:
	if _arc != null:
		_arc.mana_ratio = current / maxf(maximum, 1.0)
	_update_vitals_label()

func _update_vitals_label() -> void:
	if _vitals_label == null or fighter == null:
		return
	_vitals_label.text = "HP %d/%d  ·  MP %d/%d" % [
		roundi(fighter.health), roundi(fighter.max_health),
		roundi(fighter.mana), roundi(fighter.max_mana),
	]

func _update_statuses() -> void:
	if _status_row == null or fighter == null or fighter.status_manager == null:
		return
	for child in _status_row.get_children():
		child.queue_free()
	for entry in fighter.status_manager.summary():
		var label := Label.new()
		label.text = "%s %.0fs" % [str(entry["nome"]), float(entry["tempo"])]
		label.add_theme_font_size_override("font_size", 9)
		label.add_theme_color_override("font_color", entry["cor"])
		_status_row.add_child(label)

func _on_weapon_slots_changed(_slots: Array, _active_index: int) -> void:
	_update_weapon_slots()

func _update_weapon_slots() -> void:
	if weapon_manager == null:
		return
	for index in _weapon_slots.size():
		var entry: Dictionary = _weapon_slots[index]
		var weapon_id := weapon_manager.weapon_at(index)
		var active := weapon_manager.active_index == index
		(entry["panel"] as PanelContainer).add_theme_stylebox_override("panel", _slot_style(active))
		(entry["name"] as Label).text = WeaponData.name_of(weapon_id) if weapon_id != "" else "vazio"
		(entry["icon"] as TextureRect).texture = _weapon_icon(weapon_id)
		(entry["key"] as Label).text = Settings.key_label(StringName("weapon_slot_%d" % (index + 1)))

func _on_skill_slots_changed(_ids: Array) -> void:
	_update_skill_slots()

func _update_skill_slots() -> void:
	if skill_manager == null:
		return
	for index in _skill_slots.size():
		var entry: Dictionary = _skill_slots[index]
		var id := str(skill_manager.slots[index])
		var icon: TextureRect = entry["icon"]
		var key: Label = entry["key"]
		key.text = skill_manager.key_label(index)
		if id == "":
			icon.texture = null
			(entry["cooldown"] as Label).text = ""
			(entry["overlay"] as ColorRect).visible = false
			continue
		var definition := CombatData.ability(id)
		icon.texture = _skill_icon(id)
		icon.modulate = CombatData.element_color(str(definition.get("elemento", "fisico")))
	_update_skill_cooldowns()

func _update_skill_cooldowns() -> void:
	if skill_manager == null:
		return
	for index in _skill_slots.size():
		var entry: Dictionary = _skill_slots[index]
		var id := str(skill_manager.slots[index])
		if id == "":
			(entry["cooldown"] as Label).text = ""
			(entry["overlay"] as ColorRect).visible = false
			continue
		var remaining := skill_manager.cooldown_remaining(index)
		var total := skill_manager.cooldown_total(index)
		var ratio := remaining / maxf(total, 0.01) if total > 0.0 else 0.0
		var overlay: ColorRect = entry["overlay"]
		var box: Control = entry["icon_box"]
		overlay.visible = ratio > 0.001
		if overlay.visible:
			overlay.size = Vector2(box.size.x, box.size.y * clampf(ratio, 0.0, 1.0))
			overlay.position = Vector2(0, box.size.y - overlay.size.y)
		(entry["cooldown"] as Label).text = "%.1fs" % remaining if remaining > 0.1 else ""

func _update_target() -> void:
	var target: Node3D = target_lock.current() if target_lock != null else null
	if target == null or not is_instance_valid(target):
		_target_panel.visible = false
		if _lock_label != null:
			_lock_label.text = "%s: travar alvo" % Settings.key_label(&"target_lock")
		return
	_target_panel.visible = true
	_target_name.text = target.name
	if _lock_label != null:
		_lock_label.text = "%s: soltar alvo" % Settings.key_label(&"target_lock")
	var target_fighter := DamageSystem.fighter_of(target) as Fighter
	if target_fighter != null:
		_target_level.text = "Nível %d" % target_fighter.level()
		_target_health.max_value = target_fighter.max_health
		_target_health.value = target_fighter.health
		_target_health_text.text = "%d / %d  ·  %s" % [
			roundi(target_fighter.health), roundi(target_fighter.max_health),
			target_fighter.race_id.capitalize()]
	else:
		_target_level.text = ""
		_target_health_text.text = "Sem dados de combate"

# --- Sinais de combate ------------------------------------------------------

func _on_damage_taken(amount: float, element: String, critical: bool, blocked: bool,
		dodged: bool, part: String) -> void:
	get_tree().call_group("combat_music_listener", "notify_combat")
	if dodged:
		_add_feed("ESQUIVA", Color(0.65, 0.70, 0.80))
		if fighter != null and fighter.actor != null:
			_spawn_floating_text(fighter.actor, "ESQUIVA!", Color(0.55, 0.92, 1.0), false)
		return
	var color := HEALTH_COLOR
	var prefix := ""
	if blocked:
		color = Color(0.45, 0.72, 1.0)
		prefix = "BLOQUEIO "
	elif critical:
		color = Color(1.0, 0.70, 0.25)
		prefix = "CRÍTICO "
	if amount > 0.0 and fighter != null and fighter.actor != null:
		var float_txt := ("BLOQ -%d" % roundi(amount)) if blocked else (("★ -%d!" % roundi(amount)) if critical else ("-%d" % roundi(amount)))
		_spawn_floating_text(fighter.actor, float_txt, color, critical)
		_trigger_damage_flash(critical, blocked)
		if fighter.actor.has_method("trigger_camera_shake"):
			var shake_amp := 0.24 if critical else (0.06 if blocked else 0.13)
			fighter.actor.call("trigger_camera_shake", shake_amp, 0.18)
	_add_feed("%s%d %s%s" % [prefix, roundi(amount), element.capitalize(),
		" (%s)" % part if part != "" else ""], color)

func _trigger_damage_flash(critical: bool, blocked: bool) -> void:
	if _damage_flash == null:
		return
	if _damage_flash_tween != null and _damage_flash_tween.is_valid():
		_damage_flash_tween.kill()
	var tint := Color(0.32, 0.56, 0.96, 0.14) if blocked else (
		Color(0.95, 0.18, 0.12, 0.30) if critical else Color(0.86, 0.10, 0.12, 0.20))
	_damage_flash.color = tint
	_damage_flash_tween = create_tween()
	_damage_flash_tween.tween_property(_damage_flash, "color:a", 0.0, 0.28)

func _on_hit_landed(target: Node, result: Dictionary, payload: Dictionary) -> void:
	get_tree().call_group("combat_music_listener", "notify_combat")
	if bool(result.get("esquivado", false)):
		_spawn_floating_text(target, "ESQUIVA", Color(0.70, 0.78, 0.88), false)
		return
	var amount := float(result.get("dano", 0.0))
	if amount <= 0.0:
		return
	var is_crit := bool(payload.get("critico", false))
	var is_blocked := bool(result.get("bloqueado", false))
	var elem := str(payload.get("elemento", "fisico"))
	var color := _element_damage_color(elem)
	var text := str(roundi(amount))
	if is_blocked:
		color = Color(0.55, 0.76, 1.0)
		text = "BLOQ %d" % roundi(amount)
	elif is_crit:
		color = Color(1.0, 0.88, 0.24)
		text = "★ %d!" % roundi(amount)
	_spawn_floating_text(target, text, color, is_crit)
	# Impacto tátil: camera shake e leve hitstop em golpes críticos/pesados.
	if fighter != null and fighter.actor != null and fighter.actor.has_method("trigger_camera_shake"):
		fighter.actor.call("trigger_camera_shake", 0.20 if is_crit else 0.08, 0.16 if is_crit else 0.10)
	if is_crit or amount >= 32.0:
		_trigger_hitstop(0.038)

func _trigger_hitstop(real_dur: float) -> void:
	if Engine.time_scale < 0.9:
		return
	Engine.time_scale = 0.28
	var t := get_tree().create_timer(real_dur, true, false, true)
	t.timeout.connect(func() -> void:
		Engine.time_scale = 1.0
	)

static func _element_damage_color(elem: String) -> Color:
	match elem:
		"fogo": return Color(1.0, 0.52, 0.22)
		"gelo", "agua": return Color(0.45, 0.88, 1.0)
		"raio", "vento": return Color(1.0, 0.94, 0.36)
		"veneno": return Color(0.46, 0.95, 0.38)
		"sombra", "sombrio": return Color(0.82, 0.48, 1.0)
		"sagrado", "arcano", "luz": return Color(1.0, 0.96, 0.70)
		_: return Color(1.0, 0.90, 0.62)

func _on_healed(amount: float) -> void:
	_add_feed("+%d vida" % roundi(amount), ALLY_COLOR)

func _on_died() -> void:
	_add_feed("VOCÊ FOI DERROTADO", ENEMY_COLOR)

func _on_guard_broken() -> void:
	_add_feed("GUARDA QUEBRADA", GOLD)

func _on_ability_used(id: String) -> void:
	_add_feed(str(CombatData.ability(id).get("nome", id)), ACCENT)

func _on_ability_failed(id: String, reason: String) -> void:
	_add_feed("%s: %s" % [str(CombatData.ability(id).get("nome", id)), reason], Color(0.80, 0.40, 0.40))
	Sfx.play("ui_denied")

func _on_skill_failed(id: String, _slot: int, reason: String) -> void:
	var skill_name := str(CombatData.ability(id).get("nome", "Habilidade")) if id != "" else "Habilidade"
	_add_feed("%s: %s" % [skill_name, reason], Color(0.80, 0.40, 0.40))

func _on_skill_used(_id: String, slot: int) -> void:
	if slot < 0 or slot >= _skill_slots.size():
		return
	var panel: PanelContainer = _skill_slots[slot]["panel"]
	panel.modulate = Color(1.6, 1.6, 1.6, 1.0)
	var tween := create_tween()
	tween.tween_property(panel, "modulate", Color.WHITE, 0.18)

func _on_switch_started(_from: String, _to: String) -> void:
	_add_feed("Trocando de arma…", GOLD)

func _on_switch_blocked(reason: String) -> void:
	_add_feed("Troca: %s" % reason, Color(0.80, 0.40, 0.40))

## Cliques nos slots: troca de arma e ativação de habilidade.
func _on_weapon_slot_input(event: InputEvent, index: int) -> void:
	if _is_left_click(event) and weapon_manager != null:
		weapon_manager.request_or_select(index)

func _on_skill_slot_input(event: InputEvent, index: int) -> void:
	if not _is_left_click(event) or skill_manager == null or fighter == null:
		return
	if not fighter.can_act():
		return
	var direction := Vector3.FORWARD
	if aim_provider.is_valid():
		direction = aim_provider.call()
	skill_manager.use_slot(index, direction)

func _is_left_click(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mouse := event as InputEventMouseButton
	return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT

# --- Feed e números ---------------------------------------------------------

func _add_feed(text: String, color: Color) -> void:
	if _feed == null:
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(label)
	label.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.08)
	tween.tween_interval(1.4)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(label.queue_free)
	while _feed.get_child_count() > 7:
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()

func _spawn_floating_text(target: Node, display_val, color: Color, is_crit: bool = false) -> void:
	if not (target is Node3D):
		return
	var host: Node = get_tree().current_scene
	if host == null:
		host = (target as Node3D).get_parent()
	if host == null:
		return
	var label := Label3D.new()
	label.top_level = true
	label.text = str(display_val)
	label.font_size = 86 if is_crit else 64
	label.pixel_size = 0.01
	label.modulate = color
	label.outline_size = 14 if is_crit else 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	var start_pos := (target as Node3D).global_position + Vector3(
		randf_range(-0.55, 0.55), 2.15 if is_crit else 2.0, randf_range(-0.55, 0.55))
	host.add_child(label)
	label.global_position = start_pos
	var tween := label.create_tween()
	if is_crit:
		label.scale = Vector3(1.5, 1.5, 1.5)
		tween.tween_property(label, "scale", Vector3.ONE, 0.16)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", start_pos.y + (1.75 if is_crit else 1.4), 0.95)
	tween.tween_property(label, "modulate:a", 0.0, 0.95)
	tween.chain().tween_callback(label.queue_free)

# --- Ícones -----------------------------------------------------------------

func _weapon_icon(weapon_id: String) -> Texture2D:
	var path := str(WEAPON_ICONS.get(weapon_id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _skill_icon(id: String) -> Texture2D:
	var definition := CombatData.ability(id)
	var form := str(definition.get("forma", "cone"))
	var element := DamageSystem.element_group(str(definition.get("elemento", "fisico")))
	var icon_file := str(ELEMENT_ABILITY_ICONS.get(element, ""))
	if form == "cura":
		icon_file = "_Heal.png"
	elif form == "buff" or form == "movimento":
		icon_file = "_Taunt.png"
	var icon_path := ABILITY_ICON_DIR + icon_file
	if icon_file != "" and ResourceLoader.exists(icon_path):
		return load(icon_path) as Texture2D
	var key := "spark"
	match form:
		"circulo", "aura":
			key = "ring"
		"buff":
			key = "hex"
		"cura":
			key = "heal_ring"
		"projetil":
			key = "star"
		"movimento":
			key = "chevron"
	return SpellVFX.texture(key)
