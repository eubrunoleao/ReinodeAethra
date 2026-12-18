class_name RealmSubBoss
extends CharacterBody3D
## Sub-Chefes exclusivos de 2 fases para os 5 reinos além das planícies humanas:
## - "hydra"     (Pântano Orc):       Hidra do Brejo — 3 cabeças, veneno e poças ácidas
## - "ent"       (Floresta Élfica):   Ent Ancião — raízes aprisionadoras e cura natural na Fase II
## - "automaton" (Monte Eldros):      Autômato de Forja — martelo a vapor, investida e escória
## - "eclipse"   (Samodyr Sombrio):   Cavaleiro do Eclipse — espadão arcano, dash sombrio e ondas do véu
## - "wyvern"    (Vulcão de Ragnar):  Wyvern Ancião — asas articuladas, mergulho flamejante e meteoros
##
## Segue o mesmo contrato do Colosso de Pedra (boss_monster, current_phase, Hurtbox, WorldCombatPolish).

signal defeated(monster_name: String, xp_reward: int, loot_summary: String)
signal phase_changed(new_phase: int)

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const WOOD_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const WOOD_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Normal.png"
const METAL_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_MetalOrnaments_BaseColor.png"
const ROCK_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"

const PHASE2_HP_RATIO := 0.55

enum State {
	IDLE_OR_CHASE,
	PHASE_TRANSITION,
	P1_STRIKE,
	P1_CLEAVE,
	P1_AOE,
	P1_PROJECTILE,
	P2_COMBO,
	P2_CHARGE,
	P2_RINGS,
	P2_VOLLEY,
}

const ARCHETYPES := {
	"hydra": {
		"title_p1": "Sub-Chefe · Serpente do Brejo",
		"title_p2": "Sub-Chefe · Fase II · Fúria Tóxica",
		"elem_p1": "veneno", "elem_p2": "veneno",
		"status_p1": "envenenado", "status_p2": "envenenado",
		"col_p1": Color(0.28, 0.92, 0.34), "col_p2": Color(0.58, 1.0, 0.16),
		"base_hp": 860.0, "base_dmg": 44.0, "speed_p1": 4.8, "speed_p2": 6.4,
		"charge_spd": 16.0, "heal_p2": 0.0, "label_h": 5.3, "cap_r": 1.35, "cap_h": 4.6,
	},
	"ent": {
		"title_p1": "Sub-Chefe · Guardião das Raízes",
		"title_p2": "Sub-Chefe · Fase II · Despertar da Floresta",
		"elem_p1": "terra", "elem_p2": "terra",
		"status_p1": "congelado", "status_p2": "congelado",
		"col_p1": Color(0.32, 0.95, 0.72), "col_p2": Color(0.92, 1.0, 0.34),
		"base_hp": 960.0, "base_dmg": 48.0, "speed_p1": 4.3, "speed_p2": 5.9,
		"charge_spd": 15.5, "heal_p2": 0.12, "label_h": 6.3, "cap_r": 1.38, "cap_h": 5.5,
	},
	"automaton": {
		"title_p1": "Sub-Chefe · Sentinela de Vapor",
		"title_p2": "Sub-Chefe · Fase II · Caldeira em Sobrecarga",
		"elem_p1": "fisico", "elem_p2": "fogo",
		"status_p1": "atordoado", "status_p2": "queimadura",
		"col_p1": Color(1.0, 0.68, 0.22), "col_p2": Color(1.0, 0.32, 0.06),
		"base_hp": 1060.0, "base_dmg": 52.0, "speed_p1": 4.5, "speed_p2": 6.2,
		"charge_spd": 18.0, "heal_p2": 0.0, "label_h": 5.7, "cap_r": 1.35, "cap_h": 5.0,
	},
	"eclipse": {
		"title_p1": "Sub-Chefe · Lâmina do Véu",
		"title_p2": "Sub-Chefe · Fase II · Eclipse Total",
		"elem_p1": "sombra", "elem_p2": "sombra",
		"status_p1": "sangramento", "status_p2": "choque",
		"col_p1": Color(0.68, 0.36, 1.0), "col_p2": Color(1.0, 0.20, 0.56),
		"base_hp": 1100.0, "base_dmg": 56.0, "speed_p1": 5.4, "speed_p2": 7.1,
		"charge_spd": 20.5, "heal_p2": 0.0, "label_h": 5.3, "cap_r": 1.15, "cap_h": 4.5,
	},
	"wyvern": {
		"title_p1": "Sub-Chefe · Soberano das Cinzas",
		"title_p2": "Sub-Chefe · Fase II · Ira do Vulcão",
		"elem_p1": "fogo", "elem_p2": "fogo",
		"status_p1": "queimadura", "status_p2": "queimadura",
		"col_p1": Color(1.0, 0.48, 0.14), "col_p2": Color(1.0, 0.22, 0.04),
		"base_hp": 1240.0, "base_dmg": 60.0, "speed_p1": 5.6, "speed_p2": 7.4,
		"charge_spd": 21.0, "heal_p2": 0.0, "label_h": 6.0, "cap_r": 1.45, "cap_h": 5.1,
	},
}

@export var archetype := "hydra"
@export var display_name := "Hidra do Brejo"
@export var boss_title := "Sub-Chefe Regional"
@export var monster_level := 16
@export var xp_reward := 320
@export var gold_reward := 210
@export var aggro_radius := 28.0
@export var leash_radius := 60.0
@export var respawn_time := 150.0
@export var ancient_id := ""
@export var is_boss_tier := true

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile
var current_phase := 1

var _def: Dictionary = {}
var _home := Vector3.ZERO
var _state := State.IDLE_OR_CHASE
var _state_t := 0.0
var _sub_step := 0
var _action_cd := 0.9
var _ranged_cd := 4.0
var _pattern_idx := 0
var _provoked_timer := 0.0
var _respawn_timer := 0.0
var _hit_flash := 0.0
var _walk_t := 0.0
var _idle_t := 0.0
var _rng := RandomNumberGenerator.new()

var _attack_target: Node3D
var _aim_pos := Vector3.ZERO
var _charge_dir := Vector3.FORWARD
var _charge_hit_done := false
var _aoe_center := Vector3.ZERO
var _aoe_radius := 6.0
var _ring_stage := 0
var _ring_timer := 0.0
var _ring_origin := Vector3.ZERO

# Nós visuais articulados comuns (cada arquétipo popula o que usa).
var _root_pivot: Node3D
var _body_pivot: Node3D
var _left_limb: Node3D
var _right_limb: Node3D
var _extra_parts: Array[Node3D] = []    # pescoços da hidra, asas do wyvern, halo do eclipse
var _orbit_root: Node3D
var _core_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _label: Label3D

var _telegraph_nodes: Array[Node3D] = []
var _telegraph_fill: Node3D
var _orbs: Array[Dictionary] = []

func setup_subboss(p_map: WorldMap, p_arch: String, p_name: String,
		p_level: int, p_xp: int, p_gold: int) -> void:
	world_map = p_map
	archetype = p_arch if ARCHETYPES.has(p_arch) else "hydra"
	display_name = p_name
	monster_level = maxi(p_level, 10)
	xp_reward = p_xp
	gold_reward = p_gold
	is_boss_tier = true
	_def = ARCHETYPES[archetype]
	boss_title = String(_def["title_p1"])

func _ready() -> void:
	_rng.randomize()
	if _def.is_empty():
		_def = ARCHETYPES.get(archetype, ARCHETYPES["hydra"])
		boss_title = String(_def["title_p1"])
	_home = global_position
	floor_snap_length = 1.0
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = false
	collision_layer = CombatLayers.ENEMY_BODY
	collision_mask = CombatLayers.WORLD | CombatLayers.PLAYER_BODY
	name = display_name.replace(" ", "_")
	add_to_group("monster")
	add_to_group("boss_monster")
	add_to_group("combat_target")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(_def["cap_r"])
	cap.height = float(_def["cap_h"])
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	_build_visual()
	_build_label(float(_def["label_h"]))
	_build_combat()

# --- Construção Visual por Arquétipo (5 silhuetas 100% únicas!) ---------------

func _build_visual() -> void:
	_root_pivot = Node3D.new()
	_root_pivot.name = "VisualSubChefe"
	add_child(_root_pivot)

	_body_pivot = Node3D.new()
	_root_pivot.add_child(_body_pivot)

	var c1: Color = _def["col_p1"] as Color
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = c1.lightened(0.25)
	_core_mat.emission_enabled = true
	_core_mat.emission = c1
	_core_mat.emission_energy_multiplier = 2.8
	_core_mat.roughness = 0.25

	_core_light = OmniLight3D.new()
	_core_light.light_color = c1
	_core_light.light_energy = 2.4
	_core_light.omni_range = 16.0
	_core_light.shadow_enabled = false
	_core_light.distance_fade_enabled = true
	_core_light.distance_fade_begin = 65.0
	_core_light.distance_fade_length = 25.0
	_core_light.position = Vector3(0.0, 2.8, 0.6)
	_body_pivot.add_child(_core_light)

	match archetype:
		"hydra":
			_build_hydra_model()
		"ent":
			_build_ent_model()
		"automaton":
			_build_automaton_model()
		"eclipse":
			_build_eclipse_model()
		_:
			_build_wyvern_model()

	# Orbe / fragmentos orbitando na Fase II.
	_orbit_root = Node3D.new()
	_orbit_root.position = Vector3(0.0, 2.9, 0.0)
	_orbit_root.visible = false
	_body_pivot.add_child(_orbit_root)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var orb := _box(_orbit_root, Vector3(0.38, 0.38, 0.38), _core_mat,
			Vector3(cos(a) * 2.5, sin(float(i) * 1.4) * 0.45, sin(a) * 2.5), false, Vector3(0.4 * i, 0.6 * i, 0.2))
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_hydra_model() -> void:
	var scale_m := _mat(Color("#254a28"), 0.78, 0.08)
	var belly_m := _mat(Color("#547842"), 0.84, 0.0)
	var spine_m := _mat(Color("#1a2b1c"), 0.82, 0.12)
	# Corpo escamoso enroscado + cauda espessa.
	_cyl(_body_pivot, 1.45, 1.85, 1.35, 10, scale_m, Vector3(0.0, 0.68, -0.2), true)
	_box(_body_pivot, Vector3(2.1, 1.25, 2.4), scale_m, Vector3(0.0, 1.45, -0.15), true)
	_box(_body_pivot, Vector3(1.5, 0.55, 2.2), belly_m, Vector3(0.0, 1.08, 0.15), false)
	_box(_body_pivot, Vector3(0.85, 0.75, 2.6), scale_m, Vector3(0.0, 0.72, -2.1), true, Vector3(-0.18, 0.0, 0.0))
	# 3 pescoços longos com cabeças de hidra independentes e olhos tóxicos!
	var neck_specs := [
		{"x": -0.95, "yaw": 0.28, "h": 2.35},
		{"x": 0.0,   "yaw": 0.0,  "h": 2.85},
		{"x": 0.95,  "yaw": -0.28,"h": 2.35},
	]
	for idx in neck_specs.size():
		var ns: Dictionary = neck_specs[idx]
		var neck := Node3D.new()
		neck.position = Vector3(float(ns["x"]), 1.85, 0.55)
		neck.rotation.y = float(ns["yaw"])
		_body_pivot.add_child(neck)
		var nh: float = float(ns["h"])
		_cyl(neck, 0.34, 0.48, nh, 8, scale_m, Vector3(0.0, nh * 0.45, 0.35), true, Vector3(0.28, 0.0, 0.0))
		_box(neck, Vector3(0.22, 0.55, 0.25), _core_mat, Vector3(0.0, nh * 0.55, 0.62), false)
		# Cabeça reptiliana + mandíbula + presas + crista.
		var head_p := Vector3(0.0, nh * 0.92, 0.85)
		_box(neck, Vector3(0.76, 0.52, 1.18), scale_m, head_p, true)
		_box(neck, Vector3(0.64, 0.22, 1.05), belly_m, head_p + Vector3(0.0, -0.28, 0.08), false, Vector3(0.22, 0.0, 0.0))
		_box(neck, Vector3(0.18, 0.35, 0.75), spine_m, head_p + Vector3(0.0, 0.34, -0.20), false, Vector3(-0.3, 0.0, 0.0))
		_box(neck, Vector3(0.16, 0.14, 0.12), _core_mat, head_p + Vector3(-0.34, 0.10, 0.32), false)
		_box(neck, Vector3(0.16, 0.14, 0.12), _core_mat, head_p + Vector3(0.34, 0.10, 0.32), false)
		_extra_parts.append(neck)
	_left_limb = _extra_parts[0]
	_right_limb = _extra_parts[2]

func _build_ent_model() -> void:
	var bark := _tex_mat(WOOD_TEX_ALBEDO, WOOD_TEX_NORMAL, Color("#8a745c"), Color("#4f3822"), 0.92)
	var leaf := _mat(Color("#2d7a3c"), 0.86, 0.0)
	var dark_bark := _mat(Color("#3a2818"), 0.94, 0.0)
	# Raízes-pernas maciças + tronco oco com núcleo espiritual ciano.
	for sx in [-0.72, 0.72]:
		_cyl(_body_pivot, 0.42, 0.62, 2.2, 7, bark, Vector3(sx, 1.1, 0.0), true)
		_box(_body_pivot, Vector3(0.75, 0.38, 1.35), dark_bark, Vector3(sx, 0.18, 0.22), true)
	_cyl(_body_pivot, 1.15, 1.35, 2.65, 8, bark, Vector3(0.0, 3.1, 0.0), true)
	_box(_body_pivot, Vector3(0.85, 1.25, 0.85), _core_mat, Vector3(0.0, 3.15, 0.68), false)
	# Rosto entalhado na casca + galhada/copa frondosa.
	_box(_body_pivot, Vector3(1.15, 1.15, 1.05), dark_bark, Vector3(0.0, 4.75, 0.12), true)
	_box(_body_pivot, Vector3(0.24, 0.12, 0.10), _core_mat, Vector3(-0.26, 4.86, 0.64), false)
	_box(_body_pivot, Vector3(0.24, 0.12, 0.10), _core_mat, Vector3(0.26, 4.86, 0.64), false)
	for cp in [Vector3(0.0, 5.75, -0.1), Vector3(-1.25, 5.35, -0.25), Vector3(1.25, 5.35, -0.25), Vector3(0.0, 5.45, -1.0)]:
		var sp := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 1.15; sm.height = 1.65; sm.radial_segments = 8; sm.rings = 5
		sp.mesh = sm; sp.material_override = leaf; sp.position = cp
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		sp.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_body_pivot.add_child(sp)
	# Braços-galhos longos articulados.
	for sx in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(sx * 1.48, 3.95, 0.0)
		_body_pivot.add_child(arm)
		_cyl(arm, 0.34, 0.44, 2.15, 7, bark, Vector3(sx * 0.12, -1.0, 0.0), true)
		_cyl(arm, 0.28, 0.36, 1.65, 7, dark_bark, Vector3(sx * 0.18, -2.55, 0.22), true, Vector3(-0.24, 0.0, 0.0))
		_box(arm, Vector3(0.65, 0.35, 0.72), _core_mat, Vector3(sx * 0.18, -3.25, 0.35), false)
		if sx < 0.0:
			_left_limb = arm
		else:
			_right_limb = arm

func _build_automaton_model() -> void:
	var bronze := _tex_mat(METAL_TEX_ALBEDO, "", Color("#c49a58"), Color("#9a7234"), 0.38, 0.78)
	var iron := _tex_mat(METAL_TEX_ALBEDO, "", Color("#68707d"), Color("#3c424c"), 0.44, 0.76)
	# Pernas mecânicas pesadas + peitoral fornalha com grades e chaminés a vapor!
	for sx in [-0.74, 0.74]:
		_box(_body_pivot, Vector3(0.78, 1.95, 0.88), iron, Vector3(sx, 1.0, 0.0), true)
		_box(_body_pivot, Vector3(0.92, 0.42, 1.18), bronze, Vector3(sx, 0.22, 0.10), true)
	_box(_body_pivot, Vector3(2.45, 2.05, 1.55), iron, Vector3(0.0, 3.05, 0.0), true)
	_box(_body_pivot, Vector3(1.55, 1.15, 0.25), _core_mat, Vector3(0.0, 3.08, 0.72), false)
	# Grade da fornalha no peito.
	for gx in [-0.45, 0.0, 0.45]:
		_box(_body_pivot, Vector3(0.10, 1.22, 0.12), iron, Vector3(gx, 3.08, 0.84), false)
	# Cabeça blindada + 2 chaminés a vapor nas costas.
	_cyl(_body_pivot, 0.56, 0.64, 0.92, 8, bronze, Vector3(0.0, 4.50, 0.06), true)
	_box(_body_pivot, Vector3(0.68, 0.16, 0.12), _core_mat, Vector3(0.0, 4.56, 0.58), false)
	for sx in [-0.72, 0.72]:
		_cyl(_body_pivot, 0.22, 0.28, 1.45, 8, iron, Vector3(sx, 4.75, -0.58), true)
		_cyl(_body_pivot, 0.28, 0.24, 0.18, 8, bronze, Vector3(sx, 5.48, -0.58), false)
	# Braço esquerdo (escudo-bigorna) e braço direito (martelo colossal de forja!).
	_left_limb = Node3D.new()
	_left_limb.position = Vector3(-1.62, 3.72, 0.0)
	_body_pivot.add_child(_left_limb)
	_box(_left_limb, Vector3(0.86, 2.2, 0.86), iron, Vector3(-0.1, -1.0, 0.0), true)
	_box(_left_limb, Vector3(0.32, 1.95, 1.38), bronze, Vector3(-0.56, -1.55, 0.25), true)

	_right_limb = Node3D.new()
	_right_limb.position = Vector3(1.62, 3.72, 0.0)
	_body_pivot.add_child(_right_limb)
	_box(_right_limb, Vector3(0.86, 2.2, 0.86), iron, Vector3(0.1, -1.0, 0.0), true)
	# Cabo + cabeça gigante de martelo de forja.
	_cyl(_right_limb, 0.12, 0.12, 2.95, 8, iron, Vector3(0.15, -2.05, 0.95), true, Vector3(PI * 0.42, 0.0, 0.0))
	_box(_right_limb, Vector3(1.18, 0.98, 1.42), bronze, Vector3(0.15, -2.35, 2.15), true)
	_box(_right_limb, Vector3(1.24, 0.34, 0.42), _core_mat, Vector3(0.15, -2.35, 2.75), false)

func _build_eclipse_model() -> void:
	var obsidian := _mat(Color("#1d1726"), 0.36, 0.72)
	var cloak := _mat(Color("#2a193d"), 0.88, 0.0)
	var silver := _mat(Color("#7c7a8c"), 0.32, 0.82)
	# Armadura esguia de cavaleiro do eclipse pairando com manto sombrio + halo giratório!
	_cyl(_body_pivot, 0.78, 1.28, 2.25, 8, cloak, Vector3(0.0, 1.35, -0.08), true)
	_box(_body_pivot, Vector3(1.52, 1.65, 0.96), obsidian, Vector3(0.0, 2.95, 0.0), true)
	_box(_body_pivot, Vector3(0.24, 1.35, 1.02), _core_mat, Vector3(0.0, 2.95, 0.02), false)
	# Elmo com chifres sombrios e visor brilhante.
	_box(_body_pivot, Vector3(0.76, 0.88, 0.78), obsidian, Vector3(0.0, 4.22, 0.0), true)
	_box(_body_pivot, Vector3(0.56, 0.12, 0.10), _core_mat, Vector3(0.0, 4.26, 0.40), false)
	for sx in [-1.0, 1.0]:
		_cyl(_body_pivot, 0.05, 0.16, 0.95, 6, silver, Vector3(sx * 0.45, 4.82, -0.05), false, Vector3(-0.2, 0.0, -sx * 0.42))
		_box(_body_pivot, Vector3(0.95, 0.48, 0.92), obsidian, Vector3(sx * 1.15, 3.68, 0.0), true, Vector3(0.0, 0.0, -sx * 0.25))
	# Halo de eclipse atrás dos ombros (gira continuamente!).
	var halo := Node3D.new()
	halo.position = Vector3(0.0, 3.85, -0.78)
	_body_pivot.add_child(halo)
	for i in 12:
		var a := TAU * float(i) / 12.0
		_box(halo, Vector3(0.24, 0.42, 0.14), _core_mat if i % 2 == 0 else obsidian,
			Vector3(cos(a) * 1.65, sin(a) * 1.65, 0.0), false, Vector3(0.0, 0.0, a))
	_extra_parts.append(halo)
	# Braços + Espadão colossal de energia ametista (3,8 m)!
	_left_limb = Node3D.new()
	_left_limb.position = Vector3(-1.18, 3.55, 0.0)
	_body_pivot.add_child(_left_limb)
	_box(_left_limb, Vector3(0.46, 1.85, 0.48), obsidian, Vector3(0.0, -0.9, 0.0), true)

	_right_limb = Node3D.new()
	_right_limb.position = Vector3(1.18, 3.55, 0.0)
	_body_pivot.add_child(_right_limb)
	_box(_right_limb, Vector3(0.46, 1.85, 0.48), obsidian, Vector3(0.0, -0.9, 0.0), true)
	_box(_right_limb, Vector3(0.88, 0.14, 0.18), silver, Vector3(0.0, -1.78, 0.55), false)
	_box(_right_limb, Vector3(0.30, 0.09, 3.65), _core_mat, Vector3(0.0, -1.78, 2.38), false)

func _build_wyvern_model() -> void:
	var scale_m := _tex_mat(ROCK_TEX_ALBEDO, "", Color("#5c362e"), Color("#42221c"), 0.72, 0.18)
	var horn_m := _mat(Color("#241b1a"), 0.65, 0.25)
	var wing_m := _mat(Color("#a83416"), 0.65, 0.0)
	wing_m.emission_enabled = true; wing_m.emission = Color(1.0, 0.34, 0.06); wing_m.emission_energy_multiplier = 1.1
	# Corpo dracônico, pescoço arqueado, cabeça com chifres, cauda longa e 2 asas articuladas (8,4 m de envergadura!).
	_box(_body_pivot, Vector3(1.75, 1.42, 2.85), scale_m, Vector3(0.0, 2.65, -0.2), true, Vector3(-0.18, 0.0, 0.0))
	_box(_body_pivot, Vector3(1.25, 0.52, 2.25), _core_mat, Vector3(0.0, 2.02, 0.05), false)
	# Pescoço + crânio de wyvern + chifres.
	_cyl(_body_pivot, 0.38, 0.56, 1.75, 8, scale_m, Vector3(0.0, 3.55, 1.45), true, Vector3(0.45, 0.0, 0.0))
	_box(_body_pivot, Vector3(0.95, 0.72, 1.55), scale_m, Vector3(0.0, 4.18, 2.32), true)
	_box(_body_pivot, Vector3(0.74, 0.24, 1.32), horn_m, Vector3(0.0, 3.75, 2.36), false, Vector3(0.24, 0.0, 0.0))
	for sx in [-1.0, 1.0]:
		_box(_body_pivot, Vector3(0.18, 0.16, 0.14), _core_mat, Vector3(sx * 0.42, 4.30, 2.65), false)
		_cyl(_body_pivot, 0.06, 0.18, 1.25, 6, horn_m, Vector3(sx * 0.42, 4.68, 1.65), false, Vector3(-0.75, 0.0, -sx * 0.25))
		# Garras traseiras.
		_cyl(_body_pivot, 0.24, 0.32, 1.65, 6, scale_m, Vector3(sx * 0.75, 1.18, -0.45), true)
	# Cauda com espigão flamejante.
	_box(_body_pivot, Vector3(0.55, 0.52, 3.45), scale_m, Vector3(0.0, 2.10, -2.95), true, Vector3(-0.22, 0.0, 0.0))
	_box(_body_pivot, Vector3(0.72, 0.32, 0.85), _core_mat, Vector3(0.0, 1.68, -4.65), false)
	# Asas gigantes articuladas que batem continuamente!
	for sx in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(sx * 0.92, 3.18, 0.18)
		_body_pivot.add_child(wing)
		_box(wing, Vector3(2.45, 0.22, 0.26), horn_m, Vector3(sx * 1.20, 0.25, 0.15), true, Vector3(0.0, -sx * 0.12, sx * 0.18))
		_box(wing, Vector3(2.35, 0.08, 2.15), wing_m, Vector3(sx * 1.25, 0.15, -0.82), true, Vector3(0.0, 0.0, sx * 0.15))
		_box(wing, Vector3(2.10, 0.07, 1.75), wing_m, Vector3(sx * 3.15, 0.35, -0.95), true, Vector3(0.0, sx * 0.16, -sx * 0.12))
		_extra_parts.append(wing)
	_left_limb = _extra_parts[0]
	_right_limb = _extra_parts[1]

func _build_label(height_y: float) -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	_label.pixel_size = 0.009
	_label.outline_size = 7
	_label.modulate = (_def["col_p1"] as Color).lightened(0.25)
	_label.position = Vector3(0.0, height_y, 0.0)
	_label.visibility_range_end = 64.0
	add_child(_label)

func _build_combat() -> void:
	profile = PlayerProfile.new()
	profile.setup("draconiano" if archetype == "wyvern" else "orc", "masculino", display_name)
	profile.set_level(monster_level)
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.base_health = float(_def["base_hp"])
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))

	if fighter.hurtbox_rig != null:
		for ch in fighter.hurtbox_rig.get_children():
			ch.queue_free()
		_add_hb("pernas", 0.85, Vector3(2.5, 1.9, 2.5), Vector3(0.0, 1.0, 0.0))
		_add_hb("tronco", 1.00, Vector3(3.4, 2.4, 2.8), Vector3(0.0, 2.9, 0.0))
		_add_hb("cabeca", 1.45, Vector3(1.8, 1.5, 1.8), Vector3(0.0, 4.5, 0.35))

	fighter.damage_taken.connect(_on_damage_taken)
	fighter.health_changed.connect(_on_health_changed)
	fighter.died.connect(_on_died)
	_update_label()

func _add_hb(part: String, mult: float, sz: Vector3, pos: Vector3) -> void:
	var hb := Hurtbox.new()
	hb.name = "Hurtbox_SB_" + part
	hb.setup(self, part, mult, 2)
	var sh := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	sh.shape = bx
	sh.position = pos
	hb.add_child(sh)
	fighter.hurtbox_rig.add_child(hb)

func _update_label() -> void:
	if _label == null or fighter == null:
		return
	if fighter.dead:
		_label.visible = false
		return
	_label.visible = true
	var ptag := " · FASE II" if current_phase >= 2 else ""
	var c: Color = (_def["col_p2"] if current_phase >= 2 else _def["col_p1"]) as Color
	_label.modulate = c.lightened(0.25)
	_label.text = "☠ %s (Nv.%d%s)\n%.0f / %.0f" % [display_name, monster_level, ptag, fighter.health, fighter.max_health]

func _on_health_changed(_cur: float, _mx: float) -> void:
	_update_label()
	if current_phase == 1 and fighter != null and not fighter.dead:
		if fighter.health <= fighter.max_health * PHASE2_HP_RATIO:
			_trigger_phase_two()

func _on_damage_taken(amount: float, _elem: String, _crit: bool, _blocked: bool, _dodged: bool, _part: String) -> void:
	if amount > 0.0:
		_hit_flash = 0.16
		_provoked_timer = maxf(_provoked_timer, 24.0)
		if _state == State.PHASE_TRANSITION and fighter != null and not fighter.dead:
			fighter.health = minf(fighter.max_health, fighter.health + amount * 0.50)
	_update_label()

# --- Transição para Fase II ---------------------------------------------------

func _trigger_phase_two() -> void:
	current_phase = 2
	boss_title = String(_def["title_p2"])
	_clear_telegraphs()
	_state = State.PHASE_TRANSITION
	_state_t = 1.95
	_sub_step = 0
	_pattern_idx = 0
	_action_cd = 0.65
	velocity = Vector3.ZERO
	phase_changed.emit(2)
	_update_label()

	get_tree().call_group("combat_music_listener", "notify_combat")
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")
	_shake_player_camera(0.46, 0.50)

	var world := get_tree().current_scene
	if world != null and world.has_method("_show_toast"):
		world.call("_show_toast", "🔥 %s despertou a FASE II!" % display_name)

	var c2: Color = _def["col_p2"] as Color
	_spawn_ground_ring(global_position, 8.2, Color(c2.r, c2.g, c2.b, 0.34), Color(c2.r, c2.g, c2.b, 0.58))

func _apply_phase_two_visuals() -> void:
	var c2: Color = _def["col_p2"] as Color
	if _core_mat != null:
		_core_mat.albedo_color = c2.lightened(0.20)
		_core_mat.emission = c2
		_core_mat.emission_energy_multiplier = 4.5
	if _core_light != null:
		_core_light.light_color = c2
		_core_light.light_energy = 4.0
		_core_light.omni_range = 22.0
	if _orbit_root != null:
		_orbit_root.visible = true
	var heal_frac := float(_def.get("heal_p2", 0.0))
	if heal_frac > 0.0 and fighter != null and not fighter.dead:
		fighter.heal(fighter.max_health * heal_frac)
		SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 3.0, 0.0), c2, 24, "heal_ring")

func _reset_phase_one_visuals() -> void:
	current_phase = 1
	boss_title = String(_def["title_p1"])
	var c1: Color = _def["col_p1"] as Color
	if _core_mat != null:
		_core_mat.albedo_color = c1.lightened(0.25)
		_core_mat.emission = c1
		_core_mat.emission_energy_multiplier = 2.8
	if _core_light != null:
		_core_light.light_color = c1
		_core_light.light_energy = 2.4
		_core_light.omni_range = 16.0
	if _orbit_root != null:
		_orbit_root.visible = false

# --- Loop Principal -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	_update_orbs(delta)
	if fighter == null:
		return
	if fighter.dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_idle_t += delta
	_action_cd = maxf(_action_cd - delta, 0.0)
	_ranged_cd = maxf(_ranged_cd - delta, 0.0)
	_provoked_timer = maxf(_provoked_timer - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)

	if current_phase >= 2 and _orbit_root != null:
		_orbit_root.rotation.y += delta * 2.1
	if _core_mat != null:
		var base_e := 4.4 if current_phase >= 2 else 2.7
		_core_mat.emission_energy_multiplier = base_e + sin(_idle_t * 4.5) * 0.45 + (2.2 if _hit_flash > 0.0 else 0.0)
	_animate_archetype_ambient(delta)

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0
	if world_map != null:
		var gh := world_map.get_height(global_position.x, global_position.z)
		if global_position.y < gh - 2.0:
			global_position.y = gh + 0.35
			velocity.y = 0.0

	if _state != State.IDLE_OR_CHASE:
		_update_active_pattern(delta)
		move_and_slide()
		return

	var tp := _find_nearby_player()
	var moving := false
	if tp != null:
		get_tree().call_group("combat_music_listener", "notify_combat")
		var to := tp.global_position - global_position
		var d := Vector2(to.x, to.z).length()
		var home_d := Vector2(global_position.x - _home.x, global_position.z - _home.z).length()
		var eff_leash := maxf(leash_radius, 74.0) if _provoked_timer > 0.0 else leash_radius
		if home_d > eff_leash:
			_move_toward_point(_home, 6.2)
			moving = true
			if home_d > eff_leash + 8.0:
				_provoked_timer = 0.0
		elif _action_cd <= 0.0 and fighter.can_act():
			if _try_pick_pattern(tp, d):
				velocity.x = 0.0
				velocity.z = 0.0
				move_and_slide()
				return
			var spd := (float(_def["speed_p2"]) if current_phase >= 2 else float(_def["speed_p1"])) * fighter.movement_multiplier()
			_move_toward_point(tp.global_position, spd)
			moving = true
		else:
			_face_vector(to)
			if d > 4.4:
				var spd := (float(_def["speed_p2"]) if current_phase >= 2 else float(_def["speed_p1"])) * fighter.movement_multiplier()
				_move_toward_point(tp.global_position, spd)
				moving = true
			else:
				velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	else:
		var to_home := _home - global_position
		if Vector2(to_home.x, to_home.z).length() > 2.4:
			_move_toward_point(_home, 4.0)
			moving = true
		else:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			if fighter.health < fighter.max_health:
				fighter.health = minf(fighter.max_health, fighter.health + fighter.max_health * 0.03 * delta)
				_update_label()
				if current_phase >= 2 and fighter.health >= fighter.max_health * 0.95:
					_reset_phase_one_visuals()

	move_and_slide()
	if moving:
		_walk_t += delta * (6.2 if current_phase >= 2 else 4.5)
		_body_pivot.position.y = absf(sin(_walk_t)) * 0.16
		_body_pivot.rotation.z = sin(_walk_t) * 0.06
	else:
		_body_pivot.position.y = lerpf(_body_pivot.position.y, sin(_idle_t * 2.0) * 0.06, clampf(delta * 6.0, 0.0, 1.0))
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, 0.0, clampf(delta * 8.0, 0.0, 1.0))

func _animate_archetype_ambient(delta: float) -> void:
	if archetype == "wyvern" and _extra_parts.size() >= 2:
		var flap := sin(_idle_t * (6.8 if current_phase >= 2 else 4.4)) * 0.48
		_extra_parts[0].rotation.z = flap
		_extra_parts[1].rotation.z = -flap
		_root_pivot.position.y = 0.55 + sin(_idle_t * 3.0) * 0.24 + (0.35 if current_phase >= 2 else 0.0)
	elif archetype == "eclipse" and not _extra_parts.is_empty():
		_extra_parts[0].rotation.z += delta * (2.6 if current_phase >= 2 else 1.2)
		_root_pivot.position.y = 0.25 + sin(_idle_t * 2.8) * 0.16
	elif archetype == "hydra":
		for i in _extra_parts.size():
			_extra_parts[i].rotation.x = sin(_idle_t * 2.6 + float(i) * 2.0) * 0.16

# --- Padrões de Ataque (Fase I e Fase II) -------------------------------------

func _try_pick_pattern(tp: Node3D, dist: float) -> bool:
	_attack_target = tp
	_face_vector(tp.global_position - global_position)
	if current_phase == 1:
		if dist >= 8.8 and dist <= 28.0 and _ranged_cd <= 0.0:
			_state = State.P1_PROJECTILE
			_sub_step = 0; _state_t = 0.78; _ranged_cd = 5.8
			_aim_pos = tp.global_position
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_throw")
			return true
		if dist > 6.4:
			return false
		var cyc := _pattern_idx % 3
		_pattern_idx += 1
		if cyc == 0:
			_state = State.P1_STRIKE; _sub_step = 0; _state_t = 0.52
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")
		elif cyc == 1:
			_state = State.P1_CLEAVE; _sub_step = 0; _state_t = 0.64
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")
		else:
			_state = State.P1_AOE; _sub_step = 0; _state_t = 1.22
			_aoe_radius = 6.2
			_aoe_center = tp.global_position if archetype == "ent" else (global_position + _forward_dir() * 2.4)
			if world_map != null:
				_aoe_center.y = world_map.get_height(_aoe_center.x, _aoe_center.z)
			var c1: Color = _def["col_p1"] as Color
			_spawn_ground_ring(_aoe_center, _aoe_radius, Color(c1.r, c1.g, c1.b, 0.32), Color(c1.r, c1.g, c1.b, 0.58))
		return true

	# Fase II — pressão constante, combos, investidas, 3 anéis e salva tripla!
	if dist >= 8.0 and dist <= 28.0 and _ranged_cd <= 0.0:
		if _pattern_idx % 2 == 0:
			_start_p2_charge(tp)
		else:
			_state = State.P2_VOLLEY; _sub_step = 0; _state_t = 0.68; _ranged_cd = 5.0
			_aim_pos = tp.global_position
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_throw")
		_pattern_idx += 1
		return true
	if dist > 6.8:
		return false
	var cyc2 := _pattern_idx % 4
	_pattern_idx += 1
	match cyc2:
		0:
			_state = State.P2_COMBO; _sub_step = 0; _state_t = 0.40
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")
		1:
			_start_p2_rings()
		2:
			_start_p2_charge(tp)
		_:
			_state = State.P2_VOLLEY; _sub_step = 0; _state_t = 0.68; _ranged_cd = 5.0
			_aim_pos = tp.global_position
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_throw")
	return true

func _start_p2_charge(tp: Node3D) -> void:
	_state = State.P2_CHARGE
	_sub_step = 0; _state_t = 0.80; _ranged_cd = 4.8
	_charge_hit_done = false
	var to := tp.global_position - global_position
	to.y = 0.0
	_charge_dir = to.normalized() if to.length_squared() > 0.01 else _forward_dir()
	_face_vector(_charge_dir)
	var c2: Color = _def["col_p2"] as Color
	_spawn_charge_lane(global_position, _charge_dir, 19.0, 4.4, c2)
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")

func _start_p2_rings() -> void:
	_state = State.P2_RINGS
	_sub_step = 0; _state_t = 0.88
	_ring_stage = 0; _ring_timer = 0.0
	_ring_origin = global_position
	if world_map != null:
		_ring_origin.y = world_map.get_height(_ring_origin.x, _ring_origin.z)
	var c2: Color = _def["col_p2"] as Color
	_spawn_ground_ring(_ring_origin, 5.8, Color(c2.r, c2.g, c2.b, 0.34), Color(c2.r, c2.g, c2.b, 0.58))
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")

func _update_active_pattern(delta: float) -> void:
	_state_t -= delta
	var valid_tp := _attack_target != null and is_instance_valid(_attack_target)
	var dmg := float(_def["base_dmg"])
	var elem := String(_def["elem_p2"] if current_phase >= 2 else _def["elem_p1"])
	var st_id := String(_def["status_p2"] if current_phase >= 2 else _def["status_p1"])
	var col: Color = (_def["col_p2"] if current_phase >= 2 else _def["col_p1"]) as Color

	match _state:
		State.PHASE_TRANSITION:
			velocity.x = 0.0; velocity.z = 0.0
			var u := clampf(1.0 - _state_t / 1.95, 0.0, 1.0)
			if _telegraph_fill != null:
				_telegraph_fill.scale = Vector3(maxf(u * 1.45, 0.08), 1.0, maxf(u * 1.45, 0.08))
			_body_pivot.rotation.x = -0.24 * sin(u * PI)
			if _sub_step == 0 and u >= 0.62:
				_sub_step = 1
				_clear_telegraphs()
				_apply_phase_two_visuals()
				_detonate_aoe(global_position, 8.2, dmg * 0.78, elem, st_id, col, 12.0)
			if _state_t <= 0.0:
				_finish_pattern(0.60)

		State.P1_STRIKE:
			if _sub_step == 0:
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_body_pivot.rotation.x = -0.22
				if _right_limb != null:
					_right_limb.rotation.x = -1.6
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.44
					_body_pivot.rotation.x = 0.28
					if _right_limb != null:
						_right_limb.rotation.x = 0.75
					_strike_melee(dmg, 5.8, 1.20, elem, st_id, col, 6.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _state_t <= 0.0:
				_finish_pattern(1.25)

		State.P1_CLEAVE:
			if _sub_step == 0:
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_body_pivot.rotation.y = -0.78
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.48
					_body_pivot.rotation.y = 0.82
					_strike_melee(dmg * 1.12, 6.3, 1.75, elem, st_id, col, 10.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _state_t <= 0.0:
				_finish_pattern(1.35)

		State.P1_AOE:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 1.22, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.06), 1.0, maxf(u, 0.06))
				_body_pivot.rotation.x = -0.28 * u
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.65
					_clear_telegraphs()
					_detonate_aoe(_aoe_center, _aoe_radius, dmg * 1.26, elem, st_id, col, 9.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _state_t <= 0.0:
				_finish_pattern(1.45)

		State.P1_PROJECTILE:
			if _sub_step == 0:
				if valid_tp:
					_aim_pos = _attack_target.global_position
					_face_vector(_aim_pos - global_position)
				_body_pivot.rotation.x = -0.22
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.48
					_launch_orb(_aim_pos, dmg * 1.05, 3.8, elem, st_id, col)
			elif _state_t <= 0.0:
				_finish_pattern(1.15)

		State.P2_COMBO:
			if _sub_step == 0:
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_body_pivot.rotation.y = 0.55
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.36
					_strike_melee(dmg * 1.06, 6.0, 1.35, elem, st_id, col, 5.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _sub_step == 1:
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_body_pivot.rotation.y = -0.65
				if _state_t <= 0.0:
					_sub_step = 2; _state_t = 0.62
					_strike_melee(dmg * 1.16, 6.2, 1.55, elem, st_id, col, 7.5)
					_aoe_center = global_position + _forward_dir() * 2.5
					if world_map != null:
						_aoe_center.y = world_map.get_height(_aoe_center.x, _aoe_center.z)
					_aoe_radius = 6.0
					_spawn_ground_ring(_aoe_center, _aoe_radius, Color(col.r, col.g, col.b, 0.36), Color(col.r, col.g, col.b, 0.60))
			elif _sub_step == 2:
				var u := clampf(1.0 - _state_t / 0.62, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.08), 1.0, maxf(u, 0.08))
				_body_pivot.rotation.x = -0.30 * u
				if _state_t <= 0.0:
					_sub_step = 3; _state_t = 0.55
					_clear_telegraphs()
					_detonate_aoe(_aoe_center, _aoe_radius, dmg * 1.42, elem, st_id, col, 11.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _state_t <= 0.0:
				_finish_pattern(0.85)

		State.P2_CHARGE:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.80, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(1.0, 1.0, maxf(u, 0.06))
				_body_pivot.rotation.x = 0.35 * u
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.96
					_clear_telegraphs()
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _sub_step == 1:
				var cspd := float(_def["charge_spd"])
				velocity.x = _charge_dir.x * cspd
				velocity.z = _charge_dir.z * cspd
				_face_vector(_charge_dir)
				if fmod(_state_t, 0.14) < delta:
					SpellVFX.glow_sprite(_vfx_root(), global_position + Vector3(0.0, 0.6, 0.0), "flame", Color(col.r, col.g, col.b, 0.9), 2.1, 0.35, 0.6)
				if not _charge_hit_done and valid_tp:
					var dp := _attack_target.global_position - global_position
					if Vector2(dp.x, dp.z).length() <= 3.7 and absf(dp.y) <= 4.5:
						_charge_hit_done = true
						_apply_direct_hit(_attack_target, dmg * 1.46, elem, st_id, col, 15.0)
						_shake_player_camera(0.55, 0.40)
				if _state_t <= 0.0 or is_on_wall():
					_sub_step = 2; _state_t = 0.58
					velocity.x = 0.0; velocity.z = 0.0
					_detonate_aoe(global_position + _charge_dir * 2.0, 5.2, dmg * 1.05, elem, st_id, col, 9.0)
			elif _state_t <= 0.0:
				_finish_pattern(0.95)

		State.P2_RINGS:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.88, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.06), 1.0, maxf(u, 0.06))
				if _state_t <= 0.0:
					_sub_step = 1; _ring_stage = 0
					_clear_telegraphs()
					_fire_ring(0, dmg * 1.28, elem, st_id, col)
					_spawn_ground_donut_ring(_ring_origin, 5.4, 11.4, Color(col.r, col.g, col.b, 0.34), Color(col.r, col.g, col.b, 0.56))
					_ring_timer = 0.62
			elif _sub_step == 1:
				_ring_timer -= delta
				var u := clampf(1.0 - _ring_timer / 0.62, 0.0, 1.0)
				if _telegraph_fill != null:
					var sc := lerpf(0.55, 1.0, u)
					_telegraph_fill.scale = Vector3(sc, 1.0, sc)
				if _ring_timer <= 0.0:
					_ring_stage += 1
					_clear_telegraphs()
					_fire_ring(_ring_stage, dmg * 1.28, elem, st_id, col)
					if _ring_stage < 2:
						_spawn_ground_donut_ring(_ring_origin, 10.8, 17.2, Color(col.r, col.g, col.b, 0.30), Color(col.r, col.g, col.b, 0.52))
						_ring_timer = 0.62
					else:
						_sub_step = 2; _state_t = 0.65
			elif _state_t <= 0.0:
				_finish_pattern(1.00)

		State.P2_VOLLEY:
			if _sub_step == 0:
				if valid_tp:
					_aim_pos = _attack_target.global_position
					_face_vector(_aim_pos - global_position)
				_body_pivot.rotation.x = -0.26
				if _state_t <= 0.0:
					_sub_step = 1; _state_t = 0.50
					var fwd := _forward_dir()
					var right := Vector3(-fwd.z, 0.0, fwd.x)
					_launch_orb(_aim_pos, dmg * 1.18, 3.8, elem, st_id, col)
					_launch_orb(_aim_pos + right * 4.8 + fwd * 1.5, dmg * 1.18, 3.8, elem, st_id, col)
					_launch_orb(_aim_pos - right * 4.8 + fwd * 1.5, dmg * 1.18, 3.8, elem, st_id, col)
			elif _state_t <= 0.0:
				_finish_pattern(0.90)

func _finish_pattern(cd: float) -> void:
	_clear_telegraphs()
	_state = State.IDLE_OR_CHASE
	_state_t = 0.0
	_sub_step = 0
	_action_cd = cd
	if _left_limb != null:
		_left_limb.rotation.x = 0.0
	if _right_limb != null:
		_right_limb.rotation.x = 0.0

# --- Dano, Orbes e Ondas ------------------------------------------------------

func _strike_melee(dmg: float, reach: float, half_arc: float, elem: String,
		st_id: String, col: Color, knockback: float) -> void:
	_shake_player_camera(0.30, 0.22)
	SpellVFX.sparkle_burst(_vfx_root(), global_position + _forward_dir() * 2.8 + Vector3(0.0, 1.5, 0.0), col, 16, "spark")
	var tp := _find_nearby_player(reach + 4.0)
	if tp == null:
		return
	var dp := tp.global_position - global_position
	var flat_d := Vector2(dp.x, dp.z).length()
	if flat_d > reach + (1.0 if bool(tp.get("mounted")) else 0.0) or absf(dp.y) > 4.6:
		return
	var dir2 := Vector2(dp.x, dp.z).normalized() if flat_d > 0.01 else Vector2(sin(rotation.y), cos(rotation.y))
	var fwd2 := Vector2(sin(rotation.y), cos(rotation.y))
	if flat_d > 2.2 and acos(clampf(dir2.dot(fwd2), -1.0, 1.0)) > half_arc:
		return
	_apply_direct_hit(tp, dmg, elem, st_id, col, knockback)

func _detonate_aoe(center: Vector3, radius: float, dmg: float, elem: String,
		st_id: String, col: Color, knockback: float) -> void:
	SpellVFX.glow_sprite(_vfx_root(), center + Vector3(0.0, 0.45, 0.0), "ring", Color(col.r, col.g, col.b, 0.92), radius * 0.56, 0.45, 0.2)
	SpellVFX.sparkle_burst(_vfx_root(), center + Vector3(0.0, 0.85, 0.0), col, 24, "spark")
	_shake_player_camera(0.44 if current_phase >= 2 else 0.34, 0.32)
	var tp := _find_nearby_player(radius + 8.0)
	if tp == null:
		return
	var dp := tp.global_position - center
	if Vector2(dp.x, dp.z).length() <= radius and absf(dp.y) <= 4.4:
		_apply_direct_hit(tp, dmg, elem, st_id, col, knockback)

func _fire_ring(stage: int, dmg: float, elem: String, st_id: String, col: Color) -> void:
	var r_in := 0.0 if stage == 0 else (5.4 if stage == 1 else 10.8)
	var r_out := 5.8 if stage == 0 else (11.4 if stage == 1 else 17.2)
	var r_mid := (r_in + r_out) * 0.5
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
	_shake_player_camera(0.40, 0.28)
	var spikes := 10 + stage * 4
	for i in spikes:
		var a := TAU * float(i) / float(spikes)
		var px := _ring_origin.x + cos(a) * r_mid
		var pz := _ring_origin.z + sin(a) * r_mid
		var py := world_map.get_height(px, pz) if world_map != null else _ring_origin.y
		SpellVFX.glow_sprite(_vfx_root(), Vector3(px, py + 0.9, pz), "flame", Color(col.r, col.g, col.b, 0.92), 2.3, 0.42, 0.8)
	var tp := _find_nearby_player(r_out + 6.0)
	if tp == null:
		return
	var dp := tp.global_position - _ring_origin
	var d := Vector2(dp.x, dp.z).length()
	if d >= maxf(r_in - 0.6, 0.0) and d <= r_out + 0.4 and absf(dp.y) <= 4.0:
		_apply_direct_hit(tp, dmg, elem, st_id, col, 10.5)

func _apply_direct_hit(tp: Node3D, dmg: float, elem: String, st_id: String, col: Color, knockback: float) -> void:
	var pf := _resolve_player_fighter(tp)
	if pf == null or pf.dead:
		return
	var dir := tp.global_position - global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else _forward_dir()
	var hit_pos := tp.global_position + Vector3(0.0, 1.15, 0.0)
	var sts: Array = []
	if st_id != "":
		sts.append({"id": st_id, "duracao": 3.2 if st_id != "atordoado" else 1.2, "chance": 0.78})
	var res := pf.receive_hit({
		"dano": dmg,
		"postura": dmg * 1.25,
		"elemento": elem,
		"critico": false,
		"status": sts,
		"origem": "subchefe:" + archetype,
	}, self, hit_pos, dir)
	if bool(res.get("esquivado", false)):
		return
	if bool(res.get("bloqueado", false)):
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "block")
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, Color(0.55, 0.84, 1.0), 14, "spark")
	elif float(res.get("dano", 0.0)) > 0.0:
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_fire" if elem != "fisico" else "monster_hit")
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, col, 18, "spark")
		if tp is CharacterBody3D and knockback > 0.0:
			(tp as CharacterBody3D).velocity += dir * knockback + Vector3(0.0, 3.0, 0.0)
		if tp.has_method("play_hit_reaction"):
			tp.call("play_hit_reaction")

func _launch_orb(target_pos: Vector3, dmg: float, radius: float, elem: String, st_id: String, col: Color) -> void:
	var sp := global_position + Vector3(0.0, 3.8, 0.0) + _forward_dir() * 1.6
	var ep := target_pos
	if world_map != null:
		ep.y = world_map.get_height(ep.x, ep.z) + 0.12
	var flat_d := Vector2(ep.x - sp.x, ep.z - sp.z).length()
	var dur := clampf(flat_d / 18.5, 0.62, 1.30)

	var orb := MeshInstance3D.new()
	orb.top_level = true
	var sm := SphereMesh.new(); sm.radius = 0.62; sm.height = 1.24; sm.radial_segments = 10; sm.rings = 6
	orb.mesh = sm
	orb.material_override = _core_mat
	orb.position = sp
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(orb)

	var marker := _create_ring_node(ep, radius, Color(col.r, col.g, col.b, 0.30), Color(col.r, col.g, col.b, 0.56))
	add_child(marker)
	_orbs.append({
		"node": orb, "marker": marker, "fill": marker.get_node_or_null("Fill") as Node3D,
		"start": sp, "end": ep, "t": 0.0, "dur": dur,
		"arc_h": clampf(flat_d * 0.25, 2.8, 7.0),
		"dmg": dmg, "radius": radius, "elem": elem, "st_id": st_id, "col": col,
	})

func _update_orbs(delta: float) -> void:
	var i := _orbs.size() - 1
	while i >= 0:
		var b: Dictionary = _orbs[i]
		var t := float(b["t"]) + delta
		var u := clampf(t / maxf(float(b["dur"]), 0.01), 0.0, 1.0)
		var nd: Node3D = b["node"]
		var mk: Node3D = b["marker"]
		var fl: Node3D = b["fill"]
		if is_instance_valid(nd):
			var p := (b["start"] as Vector3).lerp(b["end"] as Vector3, u)
			p.y += sin(u * PI) * float(b["arc_h"])
			nd.position = p
			nd.rotation += Vector3(4.0, 3.0, 2.5) * delta
		if is_instance_valid(fl):
			fl.scale = Vector3(maxf(u, 0.08), 1.0, maxf(u, 0.08))
		if u >= 1.0:
			_detonate_aoe(b["end"] as Vector3, float(b["radius"]), float(b["dmg"]),
				String(b["elem"]), String(b["st_id"]), b["col"] as Color, 8.5)
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			if is_instance_valid(nd):
				nd.queue_free()
			if is_instance_valid(mk):
				mk.queue_free()
			_orbs.remove_at(i)
		else:
			b["t"] = t
		i -= 1

# --- Morte, Recompensa e Respawn ----------------------------------------------

func _on_died() -> void:
	_respawn_timer = respawn_time
	velocity = Vector3.ZERO
	_state = State.IDLE_OR_CHASE
	_clear_telegraphs()
	_update_label()
	if _orbit_root != null:
		_orbit_root.visible = false
	if _core_light != null:
		_core_light.light_energy = 0.0
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = 0.0
	SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 2.5, 0.0), _def["col_p2"] as Color, 28, "star")
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
	_shake_player_camera(0.42, 0.45)
	if _root_pivot != null:
		var tw := create_tween()
		tw.tween_property(_root_pivot, "rotation:x", -PI * 0.46, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_root_pivot, "position:y", -0.65, 0.65)

	var loot_text := ""
	var world := get_tree().current_scene
	if world != null and world.get("player_profile") != null:
		var pprof: PlayerProfile = world.get("player_profile")
		var lvls := pprof.add_xp(xp_reward)
		pprof.add_gold(gold_reward)
		if not pprof.defeated_bosses.has(archetype):
			pprof.defeated_bosses.append(archetype)
			loot_text += "  ·  🏆 Troféu para sua Casa!"
		var rep_bid: StringName = world_map.get_biome_id(global_position.x, global_position.z) if world_map != null else &"humano"
		get_tree().call_group("reputation_sys", "grant_reputation", String(rep_bid), 180, "Sub-Chefe Derrotado")
		var drop := RewardService.grant("sub_chefe", pprof, _rng)
		var granted: Array = drop.get("concedidos", [])
		if not granted.is_empty():
			var names: PackedStringArray = []
			for g in granted:
				var gd: Dictionary = g
				names.append(String(gd.get("item", "")))
			loot_text = "  ·  Drop: " + ", ".join(names)
		if lvls > 0:
			loot_text += "  ·  SUBIU PARA NV. %d!" % pprof.level
		if world.has_method("_show_toast"):
			world.call("_show_toast", "🏆 %s derrotado! +%d XP · +%d Ouro%s" % [
				display_name, xp_reward, gold_reward, loot_text])
	var bid: StringName = world_map.get_biome_id(global_position.x, global_position.z) if world_map != null else &""
	get_tree().call_group("bounty_listener", "on_monster_defeated", display_name, bid, "sub_chefe_" + archetype)
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home + Vector3(0.0, 0.4, 0.0)
	velocity = Vector3.ZERO
	_clear_telegraphs()
	_state = State.IDLE_OR_CHASE
	_action_cd = 1.0
	_pattern_idx = 0
	_provoked_timer = 0.0
	fighter.dead = false
	fighter.health = fighter.max_health
	fighter.posture = fighter.max_posture
	if fighter.hurtbox_rig != null:
		for child in fighter.hurtbox_rig.get_children():
			if child is Hurtbox:
				(child as Hurtbox).active = true
	if _root_pivot != null:
		_root_pivot.rotation = Vector3.ZERO
		_root_pivot.position = Vector3.ZERO
	_reset_phase_one_visuals()
	_update_label()

# --- Telegraphs e Utilitários -------------------------------------------------

func _spawn_ground_ring(center: Vector3, radius: float, outer_col: Color, fill_col: Color) -> void:
	var n := _create_ring_node(center, radius, outer_col, fill_col)
	add_child(n)
	_telegraph_nodes.append(n)
	_telegraph_fill = n.get_node_or_null("Fill") as Node3D

func _create_ring_node(center: Vector3, radius: float, outer_col: Color, fill_col: Color) -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	root.position = Vector3(center.x, center.y + 0.12, center.z)
	var outer := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = radius; om.bottom_radius = radius; om.height = 0.06; om.radial_segments = 32
	outer.mesh = om
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.albedo_color = outer_col
	omat.emission_enabled = true; omat.emission = Color(outer_col.r, outer_col.g, outer_col.b); omat.emission_energy_multiplier = 1.8
	outer.material_override = omat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)

	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	var im := CylinderMesh.new()
	im.top_radius = radius; im.bottom_radius = radius; im.height = 0.09; im.radial_segments = 32
	fill.mesh = im
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.albedo_color = fill_col
	imat.emission_enabled = true; imat.emission = Color(fill_col.r, fill_col.g, fill_col.b); imat.emission_energy_multiplier = 2.6
	fill.material_override = imat
	fill.scale = Vector3(0.08, 1.0, 0.08)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fill)
	return root

func _spawn_ground_donut_ring(center: Vector3, r_in: float, r_out: float, outer_col: Color, fill_col: Color) -> void:
	var root := Node3D.new()
	root.top_level = true
	root.position = Vector3(center.x, center.y + 0.14, center.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a0 := float(i) * TAU / 32.0
		var a1 := float(i + 1) * TAU / 32.0
		var i0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var o0 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var o1 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var i1 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_normal(Vector3.UP); st.add_vertex(o0)
		st.set_normal(Vector3.UP); st.add_vertex(o1)
		st.set_normal(Vector3.UP); st.add_vertex(i0)
		st.set_normal(Vector3.UP); st.add_vertex(o1)
		st.set_normal(Vector3.UP); st.add_vertex(i1)
	var mesh := st.commit()
	var outer := MeshInstance3D.new()
	outer.mesh = mesh
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.cull_mode = BaseMaterial3D.CULL_DISABLED
	omat.albedo_color = outer_col
	omat.emission_enabled = true; omat.emission = Color(outer_col.r, outer_col.g, outer_col.b); omat.emission_energy_multiplier = 1.9
	outer.material_override = omat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)
	var fill := MeshInstance3D.new()
	fill.mesh = mesh
	var imat := omat.duplicate() as StandardMaterial3D
	imat.albedo_color = fill_col; imat.emission_energy_multiplier = 2.6
	fill.material_override = imat
	fill.position.y = 0.03
	fill.scale = Vector3(0.55, 1.0, 0.55)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fill)
	add_child(root)
	_telegraph_nodes.append(root)
	_telegraph_fill = fill

func _spawn_charge_lane(origin: Vector3, dir: Vector3, length: float, width: float, col: Color) -> void:
	var root := Node3D.new()
	root.top_level = true
	var y0 := world_map.get_height(origin.x, origin.z) if world_map != null else origin.y
	root.position = Vector3(origin.x, y0 + 0.14, origin.z)
	root.rotation.y = atan2(dir.x, dir.z)
	var outer := MeshInstance3D.new()
	var om := BoxMesh.new(); om.size = Vector3(width, 0.06, length)
	outer.mesh = om
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.albedo_color = Color(col.r, col.g, col.b, 0.28)
	omat.emission_enabled = true; omat.emission = col; omat.emission_energy_multiplier = 1.8
	outer.material_override = omat
	outer.position = Vector3(0.0, 0.0, length * 0.5)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)
	var fill_pivot := Node3D.new()
	root.add_child(fill_pivot)
	var fill := MeshInstance3D.new()
	var im := BoxMesh.new(); im.size = Vector3(width * 0.92, 0.09, length)
	fill.mesh = im
	var imat := omat.duplicate() as StandardMaterial3D
	imat.albedo_color = Color(col.r, col.g, col.b, 0.56); imat.emission_energy_multiplier = 2.6
	fill.material_override = imat
	fill.position = Vector3(0.0, 0.02, length * 0.5)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill_pivot.add_child(fill)
	add_child(root)
	_telegraph_nodes.append(root)
	_telegraph_fill = fill_pivot

func _clear_telegraphs() -> void:
	for n in _telegraph_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_telegraph_nodes.clear()
	_telegraph_fill = null

func _find_nearby_player(custom_r: float = -1.0) -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	var p := players[0] as Node3D
	if p == null or not is_instance_valid(p):
		return null
	var pf := _resolve_player_fighter(p)
	if pf != null and pf.dead:
		return null
	var lim := custom_r if custom_r > 0.0 else (maxf(aggro_radius * 1.8, 46.0) if _provoked_timer > 0.0 else aggro_radius)
	if p.global_position.distance_to(global_position) <= lim:
		return p
	return null

func _resolve_player_fighter(tp: Node3D) -> Fighter:
	if tp == null or not is_instance_valid(tp):
		return null
	var pf := DamageSystem.fighter_of(tp) as Fighter
	if pf != null:
		return pf
	pf = tp.get_node_or_null("Fighter") as Fighter
	if pf != null:
		return pf
	var scene := get_tree().current_scene
	if scene != null and scene.get("fighter") is Fighter:
		return scene.get("fighter") as Fighter
	return null

func _move_toward_point(pt: Vector3, spd: float) -> void:
	var dir := pt - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		return
	dir = dir.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	_face_vector(dir)

func _face_vector(dir: Vector3) -> void:
	if dir.length_squared() < 0.001:
		return
	rotation.y = atan2(dir.x, dir.z)

func _forward_dir() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y)).normalized()

func _vfx_root() -> Node3D:
	var scene := get_tree().current_scene
	if scene is Node3D:
		return scene as Node3D
	return self

func _shake_player_camera(intensity: float, duration: float) -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var p := players[0]
		if p != null and p.has_method("trigger_camera_shake"):
			p.call("trigger_camera_shake", intensity, duration)

func _mat(col: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	m.metallic_specular = 0.14 if met == 0.0 else 0.5
	return m

func _tex_mat(albedo: String, normal: String, tint: Color, fallback: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var has_t := ResourceLoader.exists(albedo)
	var m := _mat(tint if has_t else fallback, rough, met)
	if has_t:
		m.albedo_texture = load(albedo) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	if normal != "" and ResourceLoader.exists(normal):
		m.normal_enabled = true
		m.normal_texture = load(normal) as Texture2D
		m.normal_scale = 0.75
	return m

func _box(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3, shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, rt: float, rb: float, h: float, segs: int, mat: Material, pos: Vector3, shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
