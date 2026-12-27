class_name WorldMonster
extends CharacterBody3D
## Monstro vivo do mundo aberto (Imp / Puglin com variantes de textura),
## integrado ao Fighter, Hurtbox, TargetLock, combate e DropTable/RewardService.

signal defeated(monster_name: String, xp_reward: int, loot_summary: String)

const BESTIARY_GLB := "res://assets/packs/bestiary/GLB/"
const BESTIARY_TEX := "res://assets/packs/bestiary/Textures/"

@export var species := "Imp"
@export var display_name := "Diabrete Selvagem"
@export var variant_index := 1
@export var monster_level := 3
@export var attack_damage := 11.0
@export var aggro_radius := 20.0
@export var leash_radius := 40.0
@export var attack_range := 2.85
@export var move_speed := 6.2
@export var respawn_time := 35.0
@export var xp_reward := 35
@export var visual_scale := 1.0
@export var ancient_id := ""
## Arma e estilo de animação; vazio = derivado da espécie/variante.
@export var weapon_id := ""
@export var monster_style := ""

## Cada variante de criatura empunha uma arma e usa um estilo próprio.
const SPECIES_LOADOUTS := {
	"Imp": [
		{"arma": "adagas", "estilo": "agil"},
		{"arma": "varinha", "estilo": "arcano"},
		{"arma": "cajado", "estilo": "arcano"},
	],
	"Puglin": [
		{"arma": "clava", "estilo": "bruto"},
		{"arma": "martelo", "estilo": "pesado"},
		{"arma": "manoplas", "estilo": "bruto"},
	],
}
@export var is_boss_tier := false
@export var boss_title := "Monstro Antigo"
@export var custom_drop_enabled := true

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const UAL1_PATH := "res://animations/UAL1.res"
const UAL2_PATH := "res://animations/UAL2.res"

const ATK_IDLE := 0
const ATK_WINDUP := 1
const ATK_RECOVERY := 2

const MONSTER_ATTACK_ANIMS := [
	"M/Sword_Attack",
	"M/Sword_Regular_A",
	"M/Melee_Hook",
	"M/Sword_Regular_B",
]

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile

var _home: Vector3 = Vector3.ZERO
var _patrol_target: Vector3 = Vector3.ZERO
var _visual_pivot: Node3D
var _anim: AnimationPlayer
var _weapon_rig: MonsterWeapon
var _label: Label3D
var _attack_cd := 0.0
var _attack_state := ATK_IDLE
var _attack_timer := 0.0
var _attack_windup_dur := 0.28
var _attack_target: Node3D
var _attack_combo_idx := 0
var _provoked_timer := 0.0
var _hurt_anim_t := 0.0
var _steer_sign := 1.0
var _steer_timer := 0.0
var _patrol_wait := 0.0
var _anim_phase := 0.0
var _hit_flash := 0.0
var _lunge_t := 0.0
var _respawn_timer := 0.0
var _rng := RandomNumberGenerator.new()

# Ataque pesado telegrafado no chão (para Chefes / Monstros Antigos).
var _telegraph_cd := 6.5
var _telegraph_t := 0.0
var _telegraph_dur := 1.45
var _telegraph_rad := 5.2
var _telegraph_center := Vector3.ZERO
var _telegraph_node: Node3D
var _telegraph_fill: MeshInstance3D

# Articulação dedicada de crocodilo (natação, caminhada reptiliana, cauda e mordida).
var _croc_in_water := false
var _croc_jaw: Node3D
var _croc_tail_1: Node3D
var _croc_tail_2: Node3D
var _croc_legs: Dictionary = {}

static var _croc_meshes: Dictionary = {}
static var _monster_anim_lib: AnimationLibrary
static var _monster_anim_checked := false

func setup_monster(p_species: String, p_name: String, p_variant: int, p_level: int,
		p_map: WorldMap, p_xp: int = 35, p_scale: float = 1.0, p_ancient_id: String = "") -> void:
	species = p_species
	display_name = p_name
	variant_index = clampi(p_variant, 1, 3)
	monster_level = maxi(p_level, 1)
	world_map = p_map
	xp_reward = p_xp
	visual_scale = maxf(p_scale, 0.5)
	ancient_id = p_ancient_id
	var boss_mult := 1.8 if ancient_id != "" else 1.0
	attack_damage = (8.5 + float(monster_level) * 1.9) * boss_mult
	if ancient_id != "":
		is_boss_tier = true
		aggro_radius = 26.0
		leash_radius = 50.0
		attack_range = clampf(2.6 + 0.95 * visual_scale, 3.6, 5.2)
		move_speed = 5.9
		respawn_time = 120.0
	elif species == "Crocodile":
		aggro_radius = 26.0
		leash_radius = 48.0
		attack_range = 3.0 * visual_scale
		move_speed = 6.3
		attack_damage = (11.0 + float(monster_level) * 2.1)
		respawn_time = 30.0
	else:
		aggro_radius = 20.0
		leash_radius = 40.0
		attack_range = clampf(2.0 + 0.90 * visual_scale, 2.85, 4.6)
		move_speed = 6.5 if species == "Imp" else 6.1

func _ready() -> void:
	_rng.randomize()
	_steer_sign = -1.0 if _rng.randf() < 0.5 else 1.0
	_home = global_position
	_patrol_target = _home
	floor_snap_length = 0.8
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = false
	collision_layer = CombatLayers.ENEMY_BODY
	# Sem ENEMY_BODY na máscara para o bando não se travar atrás um do outro (separação suave no AI).
	collision_mask = CombatLayers.WORLD | CombatLayers.PLAYER_BODY
	name = display_name.replace(" ", "_")
	add_to_group("monster")
	add_to_group("combat_target")
	if is_boss_tier:
		add_to_group("boss_monster")
		attack_range = maxf(attack_range, clampf(2.5 + 0.95 * visual_scale, 3.4, 5.2))
		move_speed = maxf(move_speed, 5.9)
	else:
		var scaled_range := (3.0 * visual_scale) if species == "Crocodile" else clampf(2.0 + 0.90 * visual_scale, 2.85, 4.6)
		attack_range = maxf(attack_range, scaled_range)

	# Cápsula de colisão proporcional ao modelo (Imp ~1,68 m, Puglin ~0,93 m, Crocodilo ~3,6 m).
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var is_imp := species == "Imp"
	var is_croc := species == "Crocodile"
	cap.radius = (0.62 if is_croc else (0.45 if is_imp else 0.42)) * visual_scale
	cap.height = (1.30 if is_croc else (1.60 if is_imp else 1.05)) * visual_scale
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	_build_visual()
	_build_label((1.55 if is_croc else (1.95 if is_imp else 1.35)) * visual_scale)
	_build_combat()
	_pick_patrol()

func _build_visual() -> void:
	_visual_pivot = Node3D.new()
	_visual_pivot.name = "Visual"
	add_child(_visual_pivot)
	if species == "Crocodile":
		_build_crocodile_visual()
		return
	var path := BESTIARY_GLB + species + ".glb"
	var scene := AssetLoader.load_scene(path)
	if scene == null:
		return
	var model: Node3D = scene.instantiate()
	model.scale = Vector3(visual_scale, visual_scale, visual_scale)
	_visual_pivot.add_child(model)
	# Aplica variante de cor do pack Bestiary (1, 2 ou 3) se diferente da padrão.
	if variant_index > 1:
		var tex_path := BESTIARY_TEX + "T_%s_BaseColor_%d.png" % [species, variant_index]
		if ResourceLoader.exists(tex_path):
			var tex: Texture2D = load(tex_path)
			if tex != null:
				_apply_variant_texture(model, tex)
	_setup_skeleton_animations(model)
	_build_weapon_rig(model)

## Arma visível na mão, escolhida pela espécie/variante.
func _build_weapon_rig(model: Node3D) -> void:
	var loadout := equipped_loadout()
	if str(loadout.get("arma", "")) == "":
		return
	_weapon_rig = MonsterWeapon.new()
	_weapon_rig.name = "Arma"
	add_child(_weapon_rig)
	if not _weapon_rig.setup(model, str(loadout["arma"])):
		_weapon_rig.queue_free()
		_weapon_rig = null

## Arma e estilo da criatura (público para a HUD e os testes).
func equipped_loadout() -> Dictionary:
	if weapon_id != "":
		return {"arma": weapon_id, "estilo": monster_style if monster_style != "" else "feral"}
	var table: Array = SPECIES_LOADOUTS.get(species, [])
	if table.is_empty():
		return {"arma": "", "estilo": "feral"}
	return table[clampi(variant_index - 1, 0, table.size() - 1)]

## Arma presa à mão (público para os testes).
func weapon_rig() -> MonsterWeapon:
	return _weapon_rig

## Reaproveita animações universais (UAL1/UAL2) no rig humanoide de Imp/Puglin,
## removendo trilhas de translação de osso para respeitar a altura nativa de cada espécie.
static func _ensure_monster_anim_library() -> AnimationLibrary:
	if _monster_anim_checked:
		return _monster_anim_lib
	_monster_anim_checked = true
	var lib := AnimationLibrary.new()
	var wanted := {
		UAL1_PATH: {
			"Idle": true,
			"Walk": true,
			"Jog_Fwd": true,
			"Sprint": true,
			"Sword_Attack": false,
			"Punch_Cross": false,
			"Spell_Simple_Shoot": false,
			"Hit_Chest": false,
			"Death01": false,
		},
		UAL2_PATH: {
			"Sword_Regular_A": false,
			"Sword_Regular_B": false,
			"Melee_Hook": false,
		},
	}
	var added := 0
	for res_path in wanted:
		if not ResourceLoader.exists(res_path):
			continue
		var src_lib := load(res_path) as AnimationLibrary
		if src_lib == null:
			continue
		var entries: Dictionary = wanted[res_path]
		for aname in entries:
			if not src_lib.has_animation(aname):
				continue
			var src_anim := src_lib.get_animation(aname)
			if src_anim == null:
				continue
			var dup := src_anim.duplicate() as Animation
			for t in range(dup.get_track_count() - 1, -1, -1):
				if dup.track_get_type(t) == Animation.TYPE_POSITION_3D:
					dup.remove_track(t)
			dup.loop_mode = Animation.LOOP_LINEAR if bool(entries[aname]) else Animation.LOOP_NONE
			lib.add_animation(StringName(aname), dup)
			added += 1
	if added > 0:
		_monster_anim_lib = lib
	return _monster_anim_lib

func _setup_skeleton_animations(model: Node3D) -> void:
	var lib := _ensure_monster_anim_library()
	if lib == null:
		return
	var skel := _find_skeleton(model)
	if skel == null:
		return
	var anim_root: Node = model
	var use_lib: AnimationLibrary = lib
	if skel.get_parent() != null and skel.get_parent().name == "Armature" \
			and skel.name == "Skeleton3D" and skel.get_parent().get_parent() != null:
		anim_root = skel.get_parent().get_parent()
	else:
		var rel_path := String(model.get_path_to(skel))
		var custom_lib := AnimationLibrary.new()
		for aname in lib.get_animation_list():
			var dup := lib.get_animation(aname).duplicate() as Animation
			for t in dup.get_track_count():
				var tp := String(dup.track_get_path(t))
				var colon := tp.find(":")
				if colon != -1:
					dup.track_set_path(t, NodePath(rel_path + tp.substr(colon)))
			custom_lib.add_animation(aname, dup)
		use_lib = custom_lib
	var ap := AnimationPlayer.new()
	ap.name = "MonsterAnim"
	_visual_pivot.add_child(ap)
	ap.root_node = ap.get_path_to(anim_root)
	ap.add_animation_library("M", use_lib)
	_anim = ap
	if _anim.has_animation("M/Idle"):
		_anim.play("M/Idle")

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null

## Malhas compartilhadas de crocodilo estilizado (baixo custo de GPU mesmo com 25+ no cânion).
static func _ensure_croc_meshes() -> void:
	if not _croc_meshes.is_empty():
		return
	var specs := {
		"torso": Vector3(0.76, 0.36, 1.48),
		"belly": Vector3(0.64, 0.14, 1.38),
		"scute": Vector3(0.14, 0.14, 0.22),
		"head": Vector3(0.56, 0.26, 0.46),
		"snout_top": Vector3(0.38, 0.14, 0.78),
		"snout_bot": Vector3(0.34, 0.10, 0.72),
		"tooth": Vector3(0.045, 0.09, 0.045),
		"eye_bump": Vector3(0.14, 0.11, 0.15),
		"eye": Vector3(0.07, 0.07, 0.08),
		"tail_1": Vector3(0.46, 0.26, 0.92),
		"tail_2": Vector3(0.24, 0.18, 0.98),
		"leg": Vector3(0.22, 0.34, 0.26),
		"foot": Vector3(0.26, 0.08, 0.34),
	}
	for k in specs:
		var b := BoxMesh.new()
		b.size = specs[k]
		_croc_meshes[k] = b

func _croc_part(parent: Node3D, key: String, mat: Material, pos: Vector3,
		rot: Vector3 = Vector3.ZERO, cast_shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _croc_meshes[key] as Mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visibility_range_end = 160.0
	parent.add_child(mi)
	return mi

## Constrói crocodilo 3D articulado (~3,6 m, olhando +Z): tronco couraçado, placas dorsais,
## mandíbula articulada com presas, olhos reptilianos, 4 patas e cauda em 2 segmentos.
func _build_crocodile_visual() -> void:
	_ensure_croc_meshes()
	var scale_col := Color("#2a4626")
	var ridge_col := Color("#1c2f19")
	var belly_col := Color("#9d9572")
	var eye_col := Color(1.0, 0.84, 0.12)
	if variant_index == 2:
		scale_col = Color("#24391c")
		ridge_col = Color("#182612")
		belly_col = Color("#7e8a5c")
		eye_col = Color(0.75, 1.0, 0.18)
	elif variant_index == 3:
		scale_col = Color("#3a4a3c")
		ridge_col = Color("#6e756a")
		belly_col = Color("#b8b29c")
		eye_col = Color(1.0, 0.48, 0.12)

	var scale_mat := StandardMaterial3D.new()
	scale_mat.albedo_color = scale_col
	scale_mat.roughness = 0.78
	scale_mat.metallic_specular = 0.16

	var ridge_mat := StandardMaterial3D.new()
	ridge_mat.albedo_color = ridge_col
	ridge_mat.roughness = 0.88

	var belly_mat := StandardMaterial3D.new()
	belly_mat.albedo_color = belly_col
	belly_mat.roughness = 0.85

	var tooth_mat := StandardMaterial3D.new()
	tooth_mat.albedo_color = Color("#f0ebd8")
	tooth_mat.roughness = 0.45

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = eye_col
	eye_mat.emission_enabled = true
	eye_mat.emission = eye_col
	eye_mat.emission_energy_multiplier = 1.4

	var root := Node3D.new()
	root.name = "CrocodiloRig"
	root.scale = Vector3(visual_scale, visual_scale, visual_scale)
	root.position.y = 0.36 * visual_scale
	_visual_pivot.add_child(root)

	# Corpo couraçado + barriga + cristas dorsais (osteodermas).
	_croc_part(root, "torso", scale_mat, Vector3.ZERO, Vector3.ZERO, true)
	_croc_part(root, "belly", belly_mat, Vector3(0.0, -0.17, 0.0))
	for iz in [-0.52, -0.26, 0.0, 0.26, 0.52]:
		_croc_part(root, "scute", ridge_mat, Vector3(-0.18, 0.20, iz))
		_croc_part(root, "scute", ridge_mat, Vector3(0.18, 0.20, iz))

	# Cabeça + focinho superior + olhos reptilianos + presas superiores.
	_croc_part(root, "head", scale_mat, Vector3(0.0, 0.05, 0.90))
	_croc_part(root, "snout_top", scale_mat, Vector3(0.0, 0.04, 1.46))
	for sx in [-1.0, 1.0]:
		_croc_part(root, "eye_bump", ridge_mat, Vector3(sx * 0.21, 0.19, 0.96))
		_croc_part(root, "eye", eye_mat, Vector3(sx * 0.23, 0.21, 1.01))
		for tz in [1.20, 1.42, 1.64, 1.80]:
			_croc_part(root, "tooth", tooth_mat, Vector3(sx * 0.16, -0.05, tz))

	# Mandíbula inferior articulada (abre e fecha com estalo na mordida!).
	_croc_jaw = Node3D.new()
	_croc_jaw.position = Vector3(0.0, -0.04, 0.98)
	root.add_child(_croc_jaw)
	_croc_part(_croc_jaw, "snout_bot", belly_mat, Vector3(0.0, -0.04, 0.44))
	for sx in [-1.0, 1.0]:
		for tz in [0.24, 0.48, 0.70]:
			_croc_part(_croc_jaw, "tooth", tooth_mat, Vector3(sx * 0.14, 0.03, tz))

	# Cauda articulada em 2 segmentos (chicoteia na água e na corrida).
	_croc_tail_1 = Node3D.new()
	_croc_tail_1.position = Vector3(0.0, -0.02, -0.74)
	root.add_child(_croc_tail_1)
	_croc_part(_croc_tail_1, "tail_1", scale_mat, Vector3(0.0, 0.0, -0.44))
	_croc_part(_croc_tail_1, "scute", ridge_mat, Vector3(0.0, 0.16, -0.25))
	_croc_part(_croc_tail_1, "scute", ridge_mat, Vector3(0.0, 0.15, -0.60))

	_croc_tail_2 = Node3D.new()
	_croc_tail_2.position = Vector3(0.0, -0.01, -0.88)
	_croc_tail_1.add_child(_croc_tail_2)
	_croc_part(_croc_tail_2, "tail_2", scale_mat, Vector3(0.0, 0.0, -0.46))
	_croc_part(_croc_tail_2, "scute", ridge_mat, Vector3(0.0, 0.12, -0.30))
	_croc_part(_croc_tail_2, "scute", ridge_mat, Vector3(0.0, 0.10, -0.68))

	# 4 Patas reptilianas laterais articuladas.
	_croc_legs.clear()
	var leg_defs := {
		"fl": Vector3(-0.44, -0.06, 0.48),
		"fr": Vector3(0.44, -0.06, 0.48),
		"bl": Vector3(-0.44, -0.06, -0.48),
		"br": Vector3(0.44, -0.06, -0.48),
	}
	for lk in leg_defs:
		var lp := Node3D.new()
		lp.position = leg_defs[lk]
		root.add_child(lp)
		var out_s := -1.0 if lk.ends_with("l") else 1.0
		_croc_part(lp, "leg", scale_mat, Vector3(out_s * 0.06, -0.14, 0.0), Vector3(0.0, 0.0, out_s * 0.35))
		_croc_part(lp, "foot", ridge_mat, Vector3(out_s * 0.12, -0.28, 0.08))
		_croc_legs[lk] = lp

func _apply_variant_texture(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
					dup.albedo_texture = tex
					mi.set_surface_override_material(s, dup)
	for c in node.get_children():
		_apply_variant_texture(c, tex)

func _build_label(height_y: float) -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.font_size = 24
	_label.pixel_size = 0.008
	_label.outline_size = 6
	_label.modulate = Color(1.0, 0.80, 0.25) if ancient_id != "" else Color(1.0, 0.85, 0.65)
	_label.font_size = 30 if ancient_id != "" else 24
	_label.position = Vector3(0.0, height_y, 0.0)
	add_child(_label)

func _build_combat() -> void:
	profile = PlayerProfile.new()
	profile.setup("sombrio" if species == "Imp" else "orc", "masculino", display_name)
	profile.set_level(monster_level)
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.base_health = 320.0 if ancient_id != "" else (70.0 if species == "Crocodile" else 45.0)
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))
	if species == "Crocodile" and fighter.hurtbox_rig != null:
		# Hurtbox horizontal adicional cobrindo todo o corpo/focinho do crocodilo (3,4 m).
		var hb := Hurtbox.new()
		hb.name = "Hurtbox_CrocBody"
		hb.setup(self, "tronco", 1.0, 2)
		var sh := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(1.15, 0.90, 3.30) * visual_scale
		sh.shape = bx
		sh.position = Vector3(0.0, 0.45 * visual_scale, 0.15 * visual_scale)
		hb.add_child(sh)
		fighter.hurtbox_rig.add_child(hb)
	fighter.damage_taken.connect(_on_damage_taken)
	fighter.health_changed.connect(_on_health_changed)
	fighter.died.connect(_on_died)
	_update_label()

func _update_label() -> void:
	if _label == null or fighter == null:
		return
	if fighter.dead:
		_label.visible = false
		return
	_label.visible = true
	_label.text = "%s (Nv.%d)\n%.0f / %.0f" % [display_name, monster_level, fighter.health, fighter.max_health]

func _on_health_changed(_cur: float, _mx: float) -> void:
	_update_label()

func _on_damage_taken(amount: float, _elem: String, _crit: bool, _blocked: bool, _dodged: bool, _part: String) -> void:
	if amount > 0.0:
		_hit_flash = 0.18
		_provoked_timer = maxf(_provoked_timer, 14.0)
		_alert_nearby_allies(14.0)
		if _attack_state == ATK_IDLE and _telegraph_t <= 0.0 and _anim != null and _anim.has_animation("M/Hit_Chest"):
			_hurt_anim_t = 0.24
			_anim.play("M/Hit_Chest", 0.06)
			_anim.speed_scale = 1.25
	_update_label()

func _alert_nearby_allies(radius: float) -> void:
	if not is_inside_tree():
		return
	var r2 := radius * radius
	for node in get_tree().get_nodes_in_group("monster"):
		if node == self or not (node is WorldMonster):
			continue
		var ally := node as WorldMonster
		if ally.fighter == null or ally.fighter.dead:
			continue
		if ally.global_position.distance_squared_to(global_position) <= r2:
			ally._provoked_timer = maxf(ally._provoked_timer, 10.0)

func _on_died() -> void:
	_respawn_timer = respawn_time
	velocity = Vector3.ZERO
	_cancel_attack()
	_clear_telegraph()
	_update_label()
	if _anim != null and _anim.has_animation("M/Death01"):
		_anim.speed_scale = 1.0
		_anim.play("M/Death01", 0.10)
		if _visual_pivot != null:
			var tw_anim := create_tween()
			tw_anim.tween_property(_visual_pivot, "position:y", -0.18, 0.55)
	elif _visual_pivot != null:
		var tw := create_tween()
		if species == "Crocodile":
			# Crocodilo morto vira de barriga para cima no rio do cânion.
			tw.tween_property(_visual_pivot, "rotation:z", PI * 0.92, 0.42)
			tw.parallel().tween_property(_visual_pivot, "position:y", -0.15, 0.42)
		else:
			tw.tween_property(_visual_pivot, "rotation:x", -PI * 0.48, 0.35)
			tw.parallel().tween_property(_visual_pivot, "position:y", -0.25, 0.35)
	_grant_player_reward()

func _grant_player_reward() -> void:
	var loot_text := ""
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var world := get_tree().current_scene
		if world != null and world.get("player_profile") != null:
			var pprof: PlayerProfile = world.get("player_profile")
			var is_bm := WorldAtmosphere.global_blood_moon
			var cook_loot := WorldCooking.loot_mult()
			var eff_xp := int(round(float(xp_reward * (2 if is_bm else 1)) * cook_loot))
			var lvls := pprof.add_xp(eff_xp)
			if is_bm:
				var bm_gold := maxi(18 + monster_level * 3, 25)
				pprof.add_gold(bm_gold)
				loot_text += "  ·  🩸 +%d Ouro (Lua de Sangue 2×!)" % bm_gold
			if cook_loot > 1.01:
				var lucky_g := maxi(int(round(float(12 + monster_level * 2) * (cook_loot - 1.0))), 8)
				pprof.add_gold(lucky_g)
				loot_text += "  ·  🍀 +%d Ouro (Buff Culinário!)" % lucky_g
			if custom_drop_enabled:
				var drop := RewardService.grant_ancient(ancient_id, pprof, _rng) if ancient_id != "" else RewardService.grant("monstro_comum", pprof, _rng)
				var granted: Array = drop.get("concedidos", [])
				if not granted.is_empty():
					var names: PackedStringArray = []
					for g in granted:
						var gd: Dictionary = g
						names.append(String(gd.get("item", "")))
					loot_text += "  ·  Drop: " + ", ".join(names)
			if lvls > 0:
				loot_text += "  ·  SUBIU PARA NV. %d!" % pprof.level
			if world.has_method("_show_toast"):
				world.call("_show_toast", "+%d XP (%s)%s" % [eff_xp, display_name, loot_text])
	var bid: StringName = world_map.get_biome_id(global_position.x, global_position.z) if world_map != null else &""
	get_tree().call_group("bounty_listener", "on_monster_defeated", display_name, bid, ancient_id)
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home + Vector3(0.0, 0.4, 0.0)
	velocity = Vector3.ZERO
	_cancel_attack()
	_attack_cd = 0.0
	_provoked_timer = 0.0
	_hurt_anim_t = 0.0
	fighter.dead = false
	fighter.health = fighter.max_health
	fighter.posture = fighter.max_posture
	if fighter.hurtbox_rig != null:
		for child in fighter.hurtbox_rig.get_children():
			if child is Hurtbox:
				(child as Hurtbox).active = true
	if _visual_pivot != null:
		_visual_pivot.rotation = Vector3.ZERO
		_visual_pivot.position = Vector3.ZERO
	if _anim != null and _anim.has_animation("M/Idle"):
		_anim.speed_scale = 1.0
		_anim.play("M/Idle")
	_update_label()
	_pick_patrol()

func _pick_patrol() -> void:
	if species == "Crocodile" and world_map != null:
		# Patrulha ao longo do leito alagado do cânion (prefere pontos dentro do rio).
		for _try in 8:
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(5.0, 20.0)
			var cand := _home + Vector3(cos(a) * r, 0.0, sin(a) * r)
			if world_map.get_water_level(cand.x, cand.z) != -INF:
				_patrol_target = cand
				_patrol_wait = _rng.randf_range(0.8, 2.6)
				return
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(3.0, 10.0)
	_patrol_target = _home + Vector3(cos(a) * r, 0.0, sin(a) * r)
	_patrol_wait = _rng.randf_range(1.5, 4.0)

func _physics_process(delta: float) -> void:
	if fighter == null:
		return
	if fighter.dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_lunge_t = maxf(_lunge_t - delta, 0.0)
	_provoked_timer = maxf(_provoked_timer - delta, 0.0)
	_hurt_anim_t = maxf(_hurt_anim_t - delta, 0.0)
	_steer_timer = maxf(_steer_timer - delta, 0.0)
	if is_boss_tier:
		_telegraph_cd = maxf(_telegraph_cd - delta, 0.0)
		if _telegraph_t > 0.0:
			_update_telegraph(delta)
			return

	# Segurança de terreno e flutuabilidade anfíbia (crocodilos nadam na superfície do rio!).
	_croc_in_water = false
	if world_map != null:
		var gh := world_map.get_height(global_position.x, global_position.z)
		if species == "Crocodile":
			var wl := world_map.get_water_level(global_position.x, global_position.z)
			if wl != -INF and wl > gh + 0.35:
				_croc_in_water = true
				var target_y := wl - 0.16 * visual_scale
				velocity.y = clampf((target_y - global_position.y) * 6.0, -4.5, 4.5)
		if not _croc_in_water and global_position.y < gh - 3.0:
			global_position.y = gh + 0.5
			velocity.y = 0.0
	if not _croc_in_water:
		if not is_on_floor():
			velocity.y -= 12.0 * delta
		else:
			velocity.y = 0.0

	var target_player := _find_nearby_player()
	var moving := false
	var chasing := target_player != null

	# Máquina de ataque (preparo com animação/investida -> impacto real -> recuperação).
	if _attack_state != ATK_IDLE:
		if not fighter.can_act():
			_cancel_attack()
		else:
			_update_attack_state(delta)
			move_and_slide()
			_animate_monster(delta, false, true)
			return

	if target_player != null:
		get_tree().call_group("combat_music_listener", "notify_combat")
		var to := target_player.global_position - global_position
		to.y = 0.0
		var d := to.length()
		var home_d := Vector2(global_position.x - _home.x, global_position.z - _home.z).length()
		var eff_leash := maxf(leash_radius, 54.0) if _provoked_timer > 0.0 else leash_radius
		var eff_range := _effective_attack_range(target_player)
		if home_d > eff_leash:
			# Volta ao território de origem.
			_move_toward_point(_home, move_speed * 1.1)
			moving = true
		elif is_boss_tier and _telegraph_cd <= 0.0 and d <= 10.5 and fighter.can_act():
			velocity.x = 0.0
			velocity.z = 0.0
			_face_vector(to)
			_start_telegraph(target_player.global_position)
		elif d <= eff_range:
			_face_vector(to)
			if _attack_cd <= 0.0 and fighter.can_act():
				_start_attack(target_player)
			else:
				# Mantém pressão próxima durante a recarga sem perder o alcance.
				if d > eff_range * 0.72:
					_move_toward_point(target_player.global_position, move_speed * 0.45 * fighter.movement_multiplier(), true)
					moving = true
				else:
					velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
					velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		else:
			_move_toward_point(target_player.global_position, move_speed * fighter.movement_multiplier(), true)
			moving = true
	else:
		if _patrol_wait > 0.0:
			_patrol_wait -= delta
			velocity.x = 0.0
			velocity.z = 0.0
		else:
			var to_p := _patrol_target - global_position
			to_p.y = 0.0
			if to_p.length() < 1.0 or is_on_wall():
				_pick_patrol()
			else:
				_move_toward_point(_patrol_target, move_speed * 0.42)
				moving = true

	move_and_slide()
	_animate_monster(delta, moving, chasing)

func _effective_attack_range(target_player: Node3D) -> float:
	var r := attack_range
	if target_player != null and is_instance_valid(target_player):
		var mounted_value = target_player.get("mounted")
		if mounted_value is bool and mounted_value:
			r += 0.85
	return r

func _find_nearby_player() -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	var p := players[0] as Node3D
	if p == null or not is_instance_valid(p):
		return null
	var pf := _resolve_player_fighter(p)
	if pf != null and pf.dead:
		return null
	var d := p.global_position.distance_to(global_position)
	if species == "Crocodile":
		# Só ataca quando o jogador cai no cânion ou se aproxima da água (não escala paredão vertical!).
		var dy := absf(p.global_position.y - global_position.y)
		if dy > 12.0:
			return null
	var eff_aggro := maxf(aggro_radius * 2.0, 34.0) if _provoked_timer > 0.0 else aggro_radius
	if d <= eff_aggro:
		return p
	return null

func _resolve_player_fighter(target_player: Node3D) -> Fighter:
	if target_player == null or not is_instance_valid(target_player):
		return null
	var pf := DamageSystem.fighter_of(target_player) as Fighter
	if pf != null:
		return pf
	pf = target_player.get_node_or_null("Fighter") as Fighter
	if pf != null:
		return pf
	var scene := get_tree().current_scene
	if scene != null and scene.get("fighter") is Fighter:
		return scene.get("fighter") as Fighter
	return null

func _move_toward_point(pt: Vector3, spd: float, use_steering: bool = false) -> void:
	var dir := pt - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		return
	dir = dir.normalized()
	if use_steering:
		# Desvio de obstáculos (caixotes, cercas, árvores, fogueiras) durante perseguição.
		if is_on_wall():
			if _steer_timer <= 0.0:
				_steer_timer = 0.75
			var wn := get_wall_normal()
			wn.y = 0.0
			if wn.length_squared() > 0.01:
				var tangent := Vector3(-wn.z, 0.0, wn.x).normalized() * _steer_sign
				dir = (dir * 0.45 + tangent * 0.85).normalized()
		var sep := _pack_separation()
		if sep.length_squared() > 0.001:
			dir = (dir + sep * 0.55).normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	_face_vector(dir)

## Separação suave entre monstros próximos para o bando cercar o jogador sem se travar.
func _pack_separation() -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var push := Vector3.ZERO
	var min_d := 1.35 * visual_scale
	var min_d2 := min_d * min_d
	for node in get_tree().get_nodes_in_group("monster"):
		if node == self or not (node is WorldMonster):
			continue
		var other := node as WorldMonster
		if other.fighter != null and other.fighter.dead:
			continue
		var diff := global_position - other.global_position
		diff.y = 0.0
		var d2 := diff.length_squared()
		if d2 > 0.0001 and d2 < min_d2:
			var d := sqrt(d2)
			push += (diff / d) * ((min_d - d) / min_d)
	return push

func _face_vector(dir: Vector3) -> void:
	if dir.length_squared() < 0.001:
		return
	rotation.y = atan2(dir.x, dir.z)

func _vfx_root() -> Node3D:
	var scene := get_tree().current_scene
	if scene is Node3D:
		return scene as Node3D
	var p := get_parent()
	if p is Node3D:
		return p as Node3D
	return self

# --- Ciclo de Ataque Corpo a Corpo (Animação + Investida + Dano + VFX/SFX) ---

func _start_attack(target_player: Node3D) -> void:
	_attack_target = target_player
	_attack_state = ATK_WINDUP
	_attack_windup_dur = 0.24 if species == "Crocodile" else (0.30 if is_boss_tier else 0.26)
	_attack_timer = _attack_windup_dur
	_lunge_t = 0.42 if species == "Crocodile" else 0.36
	velocity.x = 0.0
	velocity.z = 0.0
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")

	if _anim != null:
		var chosen := String(MONSTER_ATTACK_ANIMS[_attack_combo_idx % MONSTER_ATTACK_ANIMS.size()])
		_attack_combo_idx += 1
		if not _anim.has_animation(chosen):
			chosen = "M/Sword_Attack"
		if _anim.has_animation(chosen):
			_anim.speed_scale = 1.35 if is_boss_tier else 1.45
			if _anim.current_animation == chosen:
				_anim.seek(0.0, true)
			_anim.play(chosen, 0.06)

func _update_attack_state(delta: float) -> void:
	_attack_timer -= delta
	var valid_target := _attack_target != null and is_instance_valid(_attack_target)
	if _attack_state == ATK_WINDUP:
		if valid_target:
			var to := _attack_target.global_position - global_position
			to.y = 0.0
			var d := to.length()
			_face_vector(to)
			# Passo curto de investida durante o golpe para encurtar distância e dar peso visual.
			if d > 1.25 * visual_scale:
				var dir := to / maxf(d, 0.01)
				var step_spd := move_speed * 0.55
				velocity.x = dir.x * step_spd
				velocity.z = dir.z * step_spd
			else:
				velocity.x = 0.0
				velocity.z = 0.0
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		if _attack_timer <= 0.0:
			_execute_attack_hit(_attack_target)
			_attack_cd = 1.20 if species == "Crocodile" else (1.35 if is_boss_tier else 1.45)
			_attack_state = ATK_RECOVERY
			_attack_timer = 0.28
	elif _attack_state == ATK_RECOVERY:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		if valid_target:
			var to := _attack_target.global_position - global_position
			to.y = 0.0
			_face_vector(to)
		if _attack_timer <= 0.0:
			_attack_state = ATK_IDLE
			_attack_target = null

func _cancel_attack() -> void:
	_attack_state = ATK_IDLE
	_attack_timer = 0.0
	_attack_target = null

func _execute_attack_hit(target_player: Node3D) -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	var elem := "fogo" if species == "Imp" else "fisico"
	var swing_col := Color(1.0, 0.45, 0.16, 0.92) if elem == "fogo" else Color(1.0, 0.86, 0.58, 0.88)
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y)).normalized()
	var swing_pos := global_position + Vector3(0.0, 0.95 * visual_scale, 0.0) + fwd * (0.95 * visual_scale)

	# Efeito visual do golpe (arco de corte / brilho elemental na frente do monstro).
	var vfx_mgr := get_tree().get_first_node_in_group("vfx_manager")
	if vfx_mgr != null and vfx_mgr.has_method("play"):
		vfx_mgr.call("play", "slash", elem, swing_pos, fwd, _vfx_root(), clampf(0.85 * visual_scale, 0.7, 1.8), 0.45)
	SpellVFX.glow_sprite(_vfx_root(), swing_pos, "spark", swing_col, 1.05 * visual_scale, 0.24, 0.15)

	# Verifica alcance real no instante do impacto (permite esquivar ou correr para longe no preparo).
	var delta_p := target_player.global_position - global_position
	var flat_d := Vector2(delta_p.x, delta_p.z).length()
	var hit_reach := _effective_attack_range(target_player) * 1.38 + 0.45
	if flat_d > hit_reach or absf(delta_p.y) > 3.0 * maxf(visual_scale, 1.0):
		return

	var pf := _resolve_player_fighter(target_player)
	if pf == null or pf.dead:
		return

	var dir := delta_p
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else fwd
	var posture_mult := 1.05 if species == "Crocodile" else (0.95 if is_boss_tier else 0.75)
	var is_crit := _rng.randf() < (0.18 if is_boss_tier else 0.08)
	var dmg := attack_damage * (1.45 if is_crit else 1.0)
	var statuses: Array = []
	if species == "Imp" and (is_boss_tier or is_crit):
		statuses.append({"id": "queimadura", "duracao": 3.0, "chance": 0.45})
	elif species == "Crocodile":
		statuses.append({"id": "sangramento", "duracao": 3.5, "chance": 0.35})

	var hit_pos := target_player.global_position + Vector3(0.0, 1.1, 0.0)
	var result := pf.receive_hit({
		"dano": dmg,
		"postura": dmg * posture_mult,
		"elemento": elem,
		"critico": is_crit,
		"status": statuses,
		"origem": "monstro:" + species,
	}, self, hit_pos, dir)

	var dodged := bool(result.get("esquivado", false))
	var blocked := bool(result.get("bloqueado", false))
	var dealt := float(result.get("dano", 0.0))
	if dodged:
		return
	if blocked:
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "block")
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, Color(0.55, 0.80, 1.0), 12, "spark")
	elif dealt > 0.0:
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_fire" if elem == "fogo" else "monster_hit")
		if vfx_mgr != null and vfx_mgr.has_method("play"):
			vfx_mgr.call("play", "impact", elem, hit_pos, -dir, _vfx_root(), clampf(0.85 * visual_scale, 0.7, 1.6), 0.55)
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, swing_col, 14 if is_crit else 10, "spark")
		if target_player.has_method("play_hit_reaction"):
			target_player.call("play_hit_reaction")

# --- Ataque Telegrafado no Chão (Chefes / Monstros Antigos) ------------------

func _start_telegraph(target_pos: Vector3) -> void:
	_clear_telegraph()
	_cancel_attack()
	_telegraph_cd = 7.5
	_telegraph_t = _telegraph_dur
	var ty := target_pos.y
	if world_map != null and target_pos.y > -120.0:
		ty = world_map.get_height(target_pos.x, target_pos.z)
	_telegraph_center = Vector3(target_pos.x, ty + 0.08, target_pos.z)

	if _anim != null and _anim.has_animation("M/Spell_Simple_Shoot"):
		_anim.speed_scale = 0.75
		_anim.play("M/Spell_Simple_Shoot", 0.10)

	_telegraph_node = Node3D.new()
	_telegraph_node.top_level = true
	_telegraph_node.position = _telegraph_center

	# Anel externo vermelho indicando exatamente a área de impacto.
	var outer := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = _telegraph_rad; om.bottom_radius = _telegraph_rad; om.height = 0.06; om.radial_segments = 28
	outer.mesh = om
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.albedo_color = Color(1.0, 0.16, 0.12, 0.28)
	omat.emission_enabled = true; omat.emission = Color(1.0, 0.22, 0.12); omat.emission_energy_multiplier = 1.6
	outer.material_override = omat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_node.add_child(outer)

	# Disco interno crescendo até a borda — quando encosta, explode!
	_telegraph_fill = MeshInstance3D.new()
	var im := CylinderMesh.new()
	im.top_radius = _telegraph_rad; im.bottom_radius = _telegraph_rad; im.height = 0.09; im.radial_segments = 28
	_telegraph_fill.mesh = im
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.albedo_color = Color(1.0, 0.36, 0.10, 0.52)
	imat.emission_enabled = true; imat.emission = Color(1.0, 0.42, 0.12); imat.emission_energy_multiplier = 2.4
	_telegraph_fill.material_override = imat
	_telegraph_fill.scale = Vector3(0.08, 1.0, 0.08)
	_telegraph_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_node.add_child(_telegraph_fill)

	add_child(_telegraph_node)

func _update_telegraph(delta: float) -> void:
	_telegraph_t -= delta
	var u := clampf(1.0 - _telegraph_t / maxf(_telegraph_dur, 0.01), 0.05, 1.0)
	if _telegraph_fill != null:
		_telegraph_fill.scale = Vector3(u, 1.0, u)
	if _visual_pivot != null:
		_visual_pivot.position.y = sin(u * PI) * 0.45
	if _telegraph_t <= 0.0:
		_detonate_telegraph()

func _detonate_telegraph() -> void:
	var blast_pos := _telegraph_center
	_clear_telegraph()
	_lunge_t = 0.35
	if _visual_pivot != null:
		_visual_pivot.position.y = 0.0
	if _anim != null and _anim.has_animation("M/Sword_Attack"):
		_anim.speed_scale = 1.25
		_anim.play("M/Sword_Attack", 0.05)

	var vroot := _vfx_root()
	SpellVFX.sparkle_burst(vroot, blast_pos + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.42, 0.12), 24, "spark")
	SpellVFX.glow_sprite(vroot, blast_pos + Vector3(0.0, 0.5, 0.0), "ring", Color(1.0, 0.35, 0.14, 0.9), _telegraph_rad * 1.4, 0.42, 0.55)
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_fire")

	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var p := players[0] as Node3D
		if p != null and is_instance_valid(p):
			var flat_d := Vector2(p.global_position.x - blast_pos.x, p.global_position.z - blast_pos.z).length()
			var dy := absf(p.global_position.y - blast_pos.y)
			if flat_d <= 16.0 and dy <= 8.0 and p.has_method("trigger_camera_shake"):
				p.call("trigger_camera_shake", 0.34 if flat_d <= _telegraph_rad else 0.16, 0.28)
			if flat_d <= _telegraph_rad + 0.45 and dy <= 4.5:
				var pf := _resolve_player_fighter(p)
				if pf != null and not pf.dead:
					var dir := p.global_position - blast_pos
					dir.y = 0.0
					dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
					var res := pf.receive_hit({
						"dano": attack_damage * 1.65,
						"postura": attack_damage * 1.5,
						"elemento": "fogo" if species == "Imp" else "terra",
						"critico": true,
						"origem": "chefe_slam:" + display_name,
					}, self, p.global_position + Vector3(0.0, 1.0, 0.0), dir)
					if not bool(res.get("esquivado", false)) and float(res.get("dano", 0.0)) > 0.0 and p.has_method("play_hit_reaction"):
						p.call("play_hit_reaction")

func _clear_telegraph() -> void:
	_telegraph_t = 0.0
	if _telegraph_node != null and is_instance_valid(_telegraph_node):
		_telegraph_node.queue_free()
	_telegraph_node = null
	_telegraph_fill = null

func _animate_monster(delta: float, moving: bool, chasing: bool) -> void:
	if _visual_pivot == null:
		return
	if species == "Crocodile":
		_animate_crocodile(delta, moving)
		return
	if _anim != null:
		# Locomoção esquelética real (Idle / Walk / Jog_Fwd) sem sobrescrever golpes ou recuo.
		if _attack_state == ATK_IDLE and _hurt_anim_t <= 0.0:
			var planar := Vector2(velocity.x, velocity.z).length()
			var wanted := "M/Idle"
			var spd_scale := 1.0
			if moving and planar > 0.35:
				if chasing and planar >= move_speed * 0.65 and _anim.has_animation("M/Jog_Fwd"):
					wanted = "M/Jog_Fwd"
					spd_scale = clampf(planar / 5.2, 0.9, 1.5)
				elif _anim.has_animation("M/Walk"):
					wanted = "M/Walk"
					spd_scale = clampf(planar / 3.0, 0.85, 1.5)
			if _anim.current_animation != wanted and _anim.has_animation(wanted):
				_anim.play(wanted, 0.14)
			_anim.speed_scale = spd_scale
		# Pequeno impulso físico adicional no pivô para reforçar impacto e recuo.
		var lunge_z := sin((_lunge_t / 0.36) * PI) * 0.24 * visual_scale if _lunge_t > 0.0 else 0.0
		var recoil_x := -0.14 if _hit_flash > 0.0 else 0.0
		_visual_pivot.position.y = 0.0
		_visual_pivot.position.z = lunge_z
		_visual_pivot.rotation.z = 0.0
		_visual_pivot.rotation.x = recoil_x
		return

	# Fallback procedural caso o modelo não possua esqueleto compatível.
	_anim_phase += delta * (10.0 if moving else 2.6)
	var bob := absf(sin(_anim_phase)) * 0.14 if moving else sin(_anim_phase) * 0.04
	var tilt := sin(_anim_phase) * 0.07 if moving else 0.0
	var lunge_u := sin((_lunge_t / 0.36) * PI) if _lunge_t > 0.0 else 0.0
	var lunge_pitch := lunge_u * 0.55
	var recoil_pitch := -0.25 if _hit_flash > 0.0 else 0.0
	_visual_pivot.position.y = bob
	_visual_pivot.position.z = lunge_u * 0.42 * visual_scale
	_visual_pivot.rotation.z = tilt
	_visual_pivot.rotation.x = lunge_pitch + recoil_pitch

func _animate_crocodile(delta: float, moving: bool) -> void:
	var spd := (8.5 if _croc_in_water else 7.2) if moving else 2.2
	_anim_phase += delta * spd
	var swim_sway := sin(_anim_phase) * ((0.11 if _croc_in_water else 0.08) if moving else 0.025)
	var lunge_u := sin((_lunge_t / 0.42) * PI) if _lunge_t > 0.0 else 0.0
	_visual_pivot.rotation.y = swim_sway
	_visual_pivot.position.z = lunge_u * 0.65 * visual_scale
	_visual_pivot.position.y = sin(_anim_phase * 0.7) * (0.04 if _croc_in_water else 0.02)
	_visual_pivot.rotation.x = -0.16 * lunge_u + (-0.20 if _hit_flash > 0.0 else 0.0)

	# Chicoteamento sinuoso em 2 segmentos da cauda (muito expressivo na água!).
	if _croc_tail_1 != null:
		var amp1 := (0.48 if _croc_in_water else 0.30) if moving else 0.12
		_croc_tail_1.rotation.y = sin(_anim_phase - 0.9) * amp1
	if _croc_tail_2 != null:
		var amp2 := (0.62 if _croc_in_water else 0.36) if moving else 0.16
		_croc_tail_2.rotation.y = sin(_anim_phase - 1.9) * amp2

	# Mandíbula escancara no bote e fecha com estalo (além de abrir ameaçadoramente em perseguição).
	if _croc_jaw != null:
		var jaw_open := lunge_u * 0.78 if _lunge_t > 0.0 else (0.18 if moving else 0.05)
		_croc_jaw.rotation.x = jaw_open

	# Patas remam na água ou caminham em passo diagonal reptiliano no leito/margem.
	if not _croc_legs.is_empty():
		var leg_amp := (0.35 if _croc_in_water else 0.65) if moving else 0.05
		var s := sin(_anim_phase) * leg_amp
		(_croc_legs["fl"] as Node3D).rotation.x = s
		(_croc_legs["br"] as Node3D).rotation.x = s
		(_croc_legs["fr"] as Node3D).rotation.x = -s
		(_croc_legs["bl"] as Node3D).rotation.x = -s
