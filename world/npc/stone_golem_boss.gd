class_name StoneGolemBoss
extends CharacterBody3D
## Sub-Chefe das Planícies Humanas: Colosso de Pedra (~5,2 m de altura).
## Combate em 2 fases com padrões distintos, golpes telegrafados de alto dano,
## arremesso de rochas parabólicas, investida colossal e ondas sísmicas triplas.
##
## Integra-se diretamente ao Fighter, Hurtbox, TargetLock, WorldCombatPolish
## (barra cinematográfica de chefe com indicador de Fase II), WorldAudio e RewardService.

signal defeated(monster_name: String, xp_reward: int, loot_summary: String)
signal phase_changed(new_phase: int)

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const ROCK_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"
const ROCK_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_RockTrim_Normal.png"
const BRICK_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_BaseColor.png"
const BRICK_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_Normal.png"

const PHASE2_HP_RATIO := 0.55

# Estados da máquina de combate do Colosso.
enum State {
	IDLE_OR_CHASE,
	PHASE_TRANSITION,
	P1_SMASH,
	P1_SWEEP,
	P1_SLAM,
	P1_BOULDER,
	P2_COMBO,
	P2_CHARGE,
	P2_TREMOR_RINGS,
	P2_BARRAGE,
}

@export var display_name := "Colosso de Pedra"
@export var boss_title := "Sub-Chefe · Guardião das Planícies"
@export var monster_level := 14
@export var xp_reward := 280
@export var gold_reward := 180
@export var aggro_radius := 28.0
@export var leash_radius := 58.0
@export var respawn_time := 150.0
@export var ancient_id := ""
@export var is_boss_tier := true

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile
var current_phase := 1

var _home := Vector3.ZERO
var _state := State.IDLE_OR_CHASE
var _state_t := 0.0
var _sub_step := 0
var _action_cd := 0.9
var _pattern_idx := 0
var _ranged_cd := 4.5
var _provoked_timer := 0.0
var _respawn_timer := 0.0
var _hit_flash := 0.0
var _walk_t := 0.0
var _idle_t := 0.0
var _step_sign := 1.0
var _rng := RandomNumberGenerator.new()

# Dados ativos do ataque atual (alvos, direção de investida, ondas e projéteis).
var _attack_target: Node3D
var _aim_pos := Vector3.ZERO
var _charge_dir := Vector3.FORWARD
var _charge_hit_done := false
var _slam_center := Vector3.ZERO
var _slam_radius := 6.2
var _ring_stage := 0
var _ring_timer := 0.0
var _ring_origin := Vector3.ZERO

# Nós visuais articulados.
var _root_pivot: Node3D
var _pelvis: Node3D
var _torso_pivot: Node3D
var _head_pivot: Node3D
var _left_arm: Node3D
var _left_forearm: Node3D
var _right_arm: Node3D
var _right_forearm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _armor_plates: Array[Dictionary] = []   # {node, base_pos, out_dir}
var _orbit_root: Node3D
var _orbit_shards: Array[Node3D] = []
var _core_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _dark_stone_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _label: Label3D

# Telegraphs no chão e projéteis de rocha em voo.
var _telegraph_nodes: Array[Node3D] = []
var _telegraph_fill: Node3D
var _boulders: Array[Dictionary] = []
var _debris: Array[Dictionary] = []

func setup_golem(p_map: WorldMap, p_name: String = "Colosso de Pedra",
		p_level: int = 14, p_xp: int = 280, p_gold: int = 180) -> void:
	world_map = p_map
	display_name = p_name
	monster_level = maxi(p_level, 8)
	xp_reward = p_xp
	gold_reward = p_gold
	is_boss_tier = true
	boss_title = "Sub-Chefe · Guardião das Planícies"

func _ready() -> void:
	_rng.randomize()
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

	# Cápsula massiva proporcional ao gigante de 5,2 m.
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.32
	cap.height = 4.90
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	_build_golem_visual()
	_build_label()
	_build_combat()

# --- Construção Visual do Colosso de Pedra (~5,2 m articulado) ----------------

func _build_golem_visual() -> void:
	_root_pivot = Node3D.new()
	_root_pivot.name = "VisualGolem"
	add_child(_root_pivot)

	_stone_mat = _make_stone_mat(ROCK_TEX_ALBEDO, ROCK_TEX_NORMAL, Color("#d4cfc4"), Color("#868074"), 0.88)
	_dark_stone_mat = _make_stone_mat(BRICK_TEX_ALBEDO, BRICK_TEX_NORMAL, Color("#9c958b"), Color("#56524b"), 0.92)
	var moss_mat := _make_plain_mat(Color("#466a32"), 0.94, 0.0)
	var dark_crack_mat := _make_plain_mat(Color("#252220"), 0.96, 0.0)

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 0.78, 0.30)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.68, 0.18)
	_core_mat.emission_energy_multiplier = 2.6
	_core_mat.roughness = 0.25

	# --- Pelve e Pernas monolíticas ---
	_pelvis = Node3D.new()
	_pelvis.position = Vector3(0.0, 2.05, 0.0)
	_root_pivot.add_child(_pelvis)
	_box(_pelvis, Vector3(2.05, 0.68, 1.25), _dark_stone_mat, Vector3(0.0, 0.0, 0.0), true)
	_box(_pelvis, Vector3(1.45, 0.50, 1.32), _stone_mat, Vector3(0.0, -0.10, 0.04), false)

	_left_leg = _build_leg(-0.74)
	_right_leg = _build_leg(0.74)

	# --- Torso colossal + placas de armadura que se separam na Fase II ---
	_torso_pivot = Node3D.new()
	_torso_pivot.position = Vector3(0.0, 0.36, 0.0)
	_pelvis.add_child(_torso_pivot)

	# Núcleo interno escuro com fissuras rúnicas visíveis quando a armadura abre na Fase II.
	_box(_torso_pivot, Vector3(2.05, 1.72, 1.20), dark_crack_mat, Vector3(0.0, 0.95, 0.0), true)
	_box(_torso_pivot, Vector3(1.52, 1.28, 1.28), _core_mat, Vector3(0.0, 1.02, 0.02), false)

	# Placas externas de granito esculpido (afastam-se ligeiramente na Fase II expondo lava!).
	_add_armor_plate(_torso_pivot, Vector3(0.95, 1.48, 0.56), _stone_mat, Vector3(-0.72, 1.06, 0.44), Vector3(-0.18, 0.06, 0.14), Vector3(0.0, 0.16, 0.0))
	_add_armor_plate(_torso_pivot, Vector3(0.95, 1.48, 0.56), _stone_mat, Vector3(0.72, 1.06, 0.44), Vector3(0.18, 0.06, 0.14), Vector3(0.0, -0.16, 0.0))
	_add_armor_plate(_torso_pivot, Vector3(2.38, 1.66, 0.58), _stone_mat, Vector3(0.0, 1.08, -0.48), Vector3(0.0, 0.08, -0.18), Vector3(-0.08, 0.0, 0.0))
	_add_armor_plate(_torso_pivot, Vector3(2.55, 0.62, 1.48), _dark_stone_mat, Vector3(0.0, 1.72, -0.02), Vector3(0.0, 0.16, 0.0))

	# Coração rúnico central em destaque no peito.
	var core_crystal := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.40; cm.height = 0.72; cm.radial_segments = 8; cm.rings = 4
	core_crystal.mesh = cm
	core_crystal.material_override = _core_mat
	core_crystal.position = Vector3(0.0, 1.08, 0.66)
	core_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_crystal.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_torso_pivot.add_child(core_crystal)

	# Musgo antigo nas costas e ombros (visual de estátua milenar das planícies).
	_box(_torso_pivot, Vector3(1.55, 0.22, 0.92), moss_mat, Vector3(-0.22, 2.02, -0.22), false, Vector3(0.05, 0.12, 0.06))
	_box(_torso_pivot, Vector3(0.88, 0.18, 0.68), moss_mat, Vector3(0.78, 1.98, 0.12), false, Vector3(-0.08, -0.2, -0.08))
	# Espigões rochosos nos ombros/dorso.
	_box(_torso_pivot, Vector3(0.42, 0.88, 0.42), _dark_stone_mat, Vector3(-0.98, 2.26, -0.25), true, Vector3(-0.22, 0.2, 0.28))
	_box(_torso_pivot, Vector3(0.46, 0.96, 0.44), _dark_stone_mat, Vector3(0.95, 2.30, -0.28), true, Vector3(-0.25, -0.18, -0.26))

	# Luz rúnica emanada do núcleo do Colosso.
	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(1.0, 0.72, 0.25)
	_core_light.light_energy = 2.0
	_core_light.omni_range = 14.0
	_core_light.shadow_enabled = false
	_core_light.distance_fade_enabled = true
	_core_light.distance_fade_begin = 65.0
	_core_light.distance_fade_length = 25.0
	_core_light.position = Vector3(0.0, 1.12, 0.95)
	_torso_pivot.add_child(_core_light)

	# --- Cabeça monolítica esculpida com olhos brilhantes e coroa de pedra ---
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 2.08, 0.18)
	_torso_pivot.add_child(_head_pivot)
	_box(_head_pivot, Vector3(0.92, 0.96, 0.92), _stone_mat, Vector3(0.0, 0.42, 0.0), true)
	_box(_head_pivot, Vector3(1.02, 0.28, 0.98), _dark_stone_mat, Vector3(0.0, 0.76, 0.04), false)
	_box(_head_pivot, Vector3(0.84, 0.26, 0.88), _dark_stone_mat, Vector3(0.0, 0.08, 0.08), false)
	# Sobrancelha pesada + dois olhos rúnicos brilhantes + runa na testa.
	_box(_head_pivot, Vector3(0.24, 0.11, 0.08), _core_mat, Vector3(-0.22, 0.50, 0.47), false)
	_box(_head_pivot, Vector3(0.24, 0.11, 0.08), _core_mat, Vector3(0.22, 0.50, 0.47), false)
	_box(_head_pivot, Vector3(0.12, 0.22, 0.08), _core_mat, Vector3(0.0, 0.76, 0.52), false)

	# --- Braços colossais (ombreiras gigantes, antebraços de granito e punhos demolidores) ---
	var la := _build_arm(-1.0)
	_left_arm = la["shoulder"]
	_left_forearm = la["elbow"]
	var ra := _build_arm(1.0)
	_right_arm = ra["shoulder"]
	_right_forearm = ra["elbow"]

	# --- 6 Rochas orbitantes invocadas ao despertar a Fase II ---
	_orbit_root = Node3D.new()
	_orbit_root.position = Vector3(0.0, 1.55, 0.0)
	_orbit_root.visible = false
	_torso_pivot.add_child(_orbit_root)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var shard := Node3D.new()
		shard.position = Vector3(cos(a) * 2.55, sin(float(i) * 1.3) * 0.45, sin(a) * 2.55)
		_box(shard, Vector3(0.52, 0.62, 0.46), _dark_stone_mat, Vector3.ZERO, false, Vector3(0.3 * i, 0.5 * i, 0.2 * i))
		_box(shard, Vector3(0.24, 0.24, 0.52), _core_mat, Vector3.ZERO, false)
		_orbit_root.add_child(shard)
		_orbit_shards.append(shard)

func _build_leg(side_x: float) -> Node3D:
	var leg := Node3D.new()
	leg.position = Vector3(side_x, -0.18, 0.0)
	_pelvis.add_child(leg)
	_box(leg, Vector3(0.84, 1.02, 0.88), _stone_mat, Vector3(0.0, -0.48, 0.0), true)
	_box(leg, Vector3(0.92, 0.34, 0.96), _dark_stone_mat, Vector3(0.0, -0.96, 0.04), false)
	_box(leg, Vector3(0.88, 0.88, 0.94), _stone_mat, Vector3(0.0, -1.44, 0.02), true)
	# Pé maciço de pedra.
	_box(leg, Vector3(1.04, 0.36, 1.28), _dark_stone_mat, Vector3(0.0, -1.72, 0.14), true)
	return leg

func _build_arm(side_sign: float) -> Dictionary:
	var shoulder := Node3D.new()
	shoulder.position = Vector3(side_sign * 1.58, 1.52, 0.0)
	_torso_pivot.add_child(shoulder)
	# Ombreira de rocha assimétrica + veia rúnica.
	_add_armor_plate(shoulder, Vector3(1.22, 0.98, 1.18), _stone_mat, Vector3(side_sign * 0.12, 0.18, 0.0), Vector3(side_sign * 0.16, 0.12, 0.0), Vector3(0.0, 0.0, -side_sign * 0.14))
	_box(shoulder, Vector3(0.76, 1.18, 0.78), _dark_stone_mat, Vector3(side_sign * 0.10, -0.58, 0.0), true)
	_box(shoulder, Vector3(0.18, 0.65, 0.82), _core_mat, Vector3(side_sign * 0.14, -0.58, 0.0), false)

	var elbow := Node3D.new()
	elbow.position = Vector3(side_sign * 0.12, -1.16, 0.0)
	shoulder.add_child(elbow)
	# Antebraço gigante + punho de granito demolidor.
	_box(elbow, Vector3(0.98, 1.28, 0.98), _stone_mat, Vector3(0.0, -0.58, 0.06), true)
	_box(elbow, Vector3(1.06, 0.26, 1.06), _dark_stone_mat, Vector3(0.0, -0.16, 0.06), false)
	_box(elbow, Vector3(0.24, 0.78, 1.02), _core_mat, Vector3(side_sign * 0.38, -0.60, 0.08), false)
	# Punho pesado com nós de pedra.
	_box(elbow, Vector3(1.12, 0.76, 1.12), _dark_stone_mat, Vector3(0.0, -1.36, 0.12), true)
	return {"shoulder": shoulder, "elbow": elbow}

func _add_armor_plate(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3,
		out_dir: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := _box(parent, sz, mat, pos, true, rot)
	_armor_plates.append({"node": mi, "base_pos": pos, "out_dir": out_dir})

func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	_label.pixel_size = 0.009
	_label.outline_size = 7
	_label.modulate = Color(1.0, 0.82, 0.32)
	_label.position = Vector3(0.0, 5.75, 0.0)
	_label.visibility_range_end = 62.0
	add_child(_label)

func _build_combat() -> void:
	profile = PlayerProfile.new()
	profile.setup("anao", "masculino", display_name)
	profile.set_level(monster_level)
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.base_health = 780.0
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))

	# Substitui as hurtboxes humanas padrão por hurtboxes proporcionais ao Colosso de 5,2 m!
	if fighter.hurtbox_rig != null:
		for ch in fighter.hurtbox_rig.get_children():
			ch.queue_free()
		_add_golem_hurtbox("pernas", 0.85, Vector3(2.6, 2.0, 2.2), Vector3(0.0, 1.05, 0.0))
		_add_golem_hurtbox("tronco", 1.00, Vector3(3.4, 2.3, 2.3), Vector3(0.0, 3.15, 0.0))
		_add_golem_hurtbox("cabeca", 1.45, Vector3(1.5, 1.3, 1.5), Vector3(0.0, 4.75, 0.15))

	fighter.damage_taken.connect(_on_damage_taken)
	fighter.health_changed.connect(_on_health_changed)
	fighter.died.connect(_on_died)
	_update_label()

func _add_golem_hurtbox(part: String, mult: float, sz: Vector3, pos: Vector3) -> void:
	var hb := Hurtbox.new()
	hb.name = "Hurtbox_Golem_" + part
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
	_label.modulate = Color(1.0, 0.42, 0.18) if current_phase >= 2 else Color(1.0, 0.82, 0.32)
	_label.text = "⛰ %s (Nv.%d%s)\n%.0f / %.0f" % [display_name, monster_level, ptag, fighter.health, fighter.max_health]

func _on_health_changed(_cur: float, _mx: float) -> void:
	_update_label()
	if current_phase == 1 and fighter != null and not fighter.dead:
		if fighter.health <= fighter.max_health * PHASE2_HP_RATIO:
			_trigger_phase_two()

func _on_damage_taken(amount: float, _elem: String, _crit: bool, _blocked: bool, _dodged: bool, _part: String) -> void:
	if amount > 0.0:
		_hit_flash = 0.16
		_provoked_timer = maxf(_provoked_timer, 24.0)
		# Durante a transformação para a Fase II, absorve metade do dano (super-armadura de rocha).
		if _state == State.PHASE_TRANSITION and fighter != null and not fighter.dead:
			fighter.health = minf(fighter.max_health, fighter.health + amount * 0.50)
	_update_label()

# --- Transição Cinematográfica para Fase II (<= 55% HP) -----------------------

func _trigger_phase_two() -> void:
	current_phase = 2
	boss_title = "Sub-Chefe · Fase II · Fúria Sísmica"
	_clear_telegraphs()
	_state = State.PHASE_TRANSITION
	_state_t = 2.05
	_sub_step = 0
	_pattern_idx = 0
	_action_cd = 0.7
	velocity = Vector3.ZERO
	phase_changed.emit(2)
	_update_label()

	get_tree().call_group("combat_music_listener", "notify_combat")
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")
	_shake_player_camera(0.48, 0.55)

	var world := get_tree().current_scene
	if world != null and world.has_method("_show_toast"):
		world.call("_show_toast", "⛰ %s despertou a FASE II — Fúria Sísmica!" % display_name)

	# Anel telegrafado de expulsão em volta do Colosso durante o rugido.
	_spawn_ground_ring(global_position, 8.2, Color(1.0, 0.30, 0.08, 0.34), Color(1.0, 0.45, 0.10, 0.56))

func _apply_phase_two_visuals() -> void:
	if _core_mat != null:
		_core_mat.albedo_color = Color(1.0, 0.45, 0.12)
		_core_mat.emission = Color(1.0, 0.24, 0.04)
		_core_mat.emission_energy_multiplier = 4.4
	if _core_light != null:
		_core_light.light_color = Color(1.0, 0.32, 0.08)
		_core_light.light_energy = 3.8
		_core_light.omni_range = 20.0
	if _orbit_root != null:
		_orbit_root.visible = true
	for ap in _armor_plates:
		var nd: Node3D = ap["node"]
		var bp: Vector3 = ap["base_pos"]
		var od: Vector3 = ap["out_dir"]
		var tw := create_tween()
		tw.tween_property(nd, "position", bp + od, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _reset_phase_one_visuals() -> void:
	current_phase = 1
	boss_title = "Sub-Chefe · Guardião das Planícies"
	if _core_mat != null:
		_core_mat.albedo_color = Color(1.0, 0.78, 0.30)
		_core_mat.emission = Color(1.0, 0.68, 0.18)
		_core_mat.emission_energy_multiplier = 2.6
	if _core_light != null:
		_core_light.light_color = Color(1.0, 0.72, 0.25)
		_core_light.light_energy = 2.0
		_core_light.omni_range = 14.0
	if _orbit_root != null:
		_orbit_root.visible = false
	for ap in _armor_plates:
		var nd: Node3D = ap["node"]
		nd.position = ap["base_pos"]

# --- Loop Principal de Física e IA --------------------------------------------

func _physics_process(delta: float) -> void:
	_update_boulders(delta)
	_update_debris(delta)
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

	# Anima rochas orbitantes e pulso do núcleo na Fase II.
	if current_phase >= 2 and _orbit_root != null:
		_orbit_root.rotation.y += delta * 1.95
		for i in _orbit_shards.size():
			_orbit_shards[i].rotation.x += delta * (1.2 + float(i) * 0.2)
			_orbit_shards[i].rotation.z += delta * 0.9
	if _core_mat != null:
		var base_e := 4.2 if current_phase >= 2 else 2.5
		var flash_e := 2.4 if _hit_flash > 0.0 else 0.0
		_core_mat.emission_energy_multiplier = base_e + sin(_idle_t * (5.2 if current_phase >= 2 else 2.4)) * 0.45 + flash_e

	# Gravidade e segurança de terreno.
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

	var target_player := _find_nearby_player()
	var moving := false
	if target_player != null:
		get_tree().call_group("combat_music_listener", "notify_combat")
		var to := target_player.global_position - global_position
		var d := Vector2(to.x, to.z).length()
		var home_d := Vector2(global_position.x - _home.x, global_position.z - _home.z).length()
		var eff_leash := maxf(leash_radius, 72.0) if _provoked_timer > 0.0 else leash_radius
		if home_d > eff_leash:
			_move_toward_point(_home, 5.8)
			moving = true
			if home_d > eff_leash + 8.0:
				_provoked_timer = 0.0
		elif _action_cd <= 0.0 and fighter.can_act():
			if _try_pick_pattern(target_player, d):
				velocity.x = 0.0
				velocity.z = 0.0
				move_and_slide()
				return
			else:
				var spd := (6.1 if current_phase >= 2 else 4.4) * fighter.movement_multiplier()
				_move_toward_point(target_player.global_position, spd)
				moving = true
		else:
			_face_vector(to)
			if d > 4.2:
				var spd := (6.1 if current_phase >= 2 else 4.4) * fighter.movement_multiplier()
				_move_toward_point(target_player.global_position, spd)
				moving = true
			else:
				velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	else:
		var to_home := _home - global_position
		if Vector2(to_home.x, to_home.z).length() > 2.2:
			_move_toward_point(_home, 3.8)
			moving = true
		else:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			# Regenera lentamente fora de combate.
			if fighter.health < fighter.max_health:
				fighter.health = minf(fighter.max_health, fighter.health + fighter.max_health * 0.03 * delta)
				_update_label()
				if current_phase >= 2 and fighter.health >= fighter.max_health * 0.95:
					_reset_phase_one_visuals()

	move_and_slide()
	_animate_locomotion(delta, moving)

# --- Seleção de Padrões (Fase I vs Fase II) -----------------------------------

func _try_pick_pattern(target_player: Node3D, dist: float) -> bool:
	_attack_target = target_player
	var to := target_player.global_position - global_position
	_face_vector(to)

	if current_phase == 1:
		# Fase I: ritmo pesado e legível.
		# Longe (9..28 m): arremessa rocha gigante se o cooldown estiver pronto.
		if dist >= 9.2 and dist <= 28.0 and _ranged_cd <= 0.0:
			_start_p1_boulder(target_player)
			return true
		if dist > 6.2:
			return false
		var cycle := _pattern_idx % 4
		_pattern_idx += 1
		match cycle:
			0:
				_start_p1_smash(target_player)
			1:
				_start_p1_sweep(target_player)
			2:
				_start_p1_slam(target_player)
			_:
				_start_p1_smash(target_player)
		return true

	# Fase II — Fúria Sísmica: padrões muito mais agressivos, combos e ameaça à distância!
	if dist >= 8.0 and dist <= 28.0 and _ranged_cd <= 0.0:
		if _pattern_idx % 2 == 0:
			_start_p2_charge(target_player)
		else:
			_start_p2_barrage(target_player)
		_pattern_idx += 1
		return true
	if dist > 6.8:
		return false
	var cycle2 := _pattern_idx % 4
	_pattern_idx += 1
	match cycle2:
		0:
			_start_p2_combo(target_player)
		1:
			_start_p2_tremor_rings()
		2:
			_start_p2_charge(target_player)
		_:
			_start_p2_barrage(target_player)
	return true

# --- Inicializadores de Cada Ataque -------------------------------------------

func _start_p1_smash(tp: Node3D) -> void:
	_state = State.P1_SMASH
	_sub_step = 0
	_state_t = 0.58
	_aim_pos = tp.global_position
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")

func _start_p1_sweep(tp: Node3D) -> void:
	_state = State.P1_SWEEP
	_sub_step = 0
	_state_t = 0.68
	_aim_pos = tp.global_position
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")

func _start_p1_slam(tp: Node3D) -> void:
	_state = State.P1_SLAM
	_sub_step = 0
	_state_t = 1.30
	_slam_radius = 6.2
	var fwd := _forward_dir()
	var c := global_position + fwd * 2.4
	if world_map != null:
		c.y = world_map.get_height(c.x, c.z)
	else:
		c.y = global_position.y
	_slam_center = c
	_aim_pos = tp.global_position
	_spawn_ground_ring(_slam_center, _slam_radius, Color(1.0, 0.20, 0.10, 0.30), Color(1.0, 0.44, 0.12, 0.54))

func _start_p1_boulder(tp: Node3D) -> void:
	_state = State.P1_BOULDER
	_sub_step = 0
	_state_t = 0.85
	_ranged_cd = 6.2
	_aim_pos = tp.global_position
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_throw")

func _start_p2_combo(tp: Node3D) -> void:
	_state = State.P2_COMBO
	_sub_step = 0   # 0: soco esq -> 1: revés dir -> 2: slam duplo -> 3: recuperação
	_state_t = 0.44
	_aim_pos = tp.global_position
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_swing")

func _start_p2_charge(tp: Node3D) -> void:
	_state = State.P2_CHARGE
	_sub_step = 0   # 0: telégrafo faixa vermelha -> 1: corrida 17,5 m/s -> 2: freio
	_state_t = 0.86
	_ranged_cd = 5.2
	_charge_hit_done = false
	var to := tp.global_position - global_position
	to.y = 0.0
	_charge_dir = to.normalized() if to.length_squared() > 0.01 else _forward_dir()
	_face_vector(_charge_dir)
	_spawn_charge_lane(global_position, _charge_dir, 18.0, 4.4)
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")

func _start_p2_tremor_rings() -> void:
	_state = State.P2_TREMOR_RINGS
	_sub_step = 0   # 0: preparo -> 1: 3 ondas concêntricas -> 2: recuperação
	_state_t = 0.92
	_ring_stage = 0
	_ring_timer = 0.0
	_ring_origin = global_position
	if world_map != null:
		_ring_origin.y = world_map.get_height(_ring_origin.x, _ring_origin.z)
	_spawn_ground_ring(_ring_origin, 5.8, Color(1.0, 0.24, 0.06, 0.34), Color(1.0, 0.48, 0.08, 0.58))
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")

func _start_p2_barrage(tp: Node3D) -> void:
	_state = State.P2_BARRAGE
	_sub_step = 0
	_state_t = 0.72
	_ranged_cd = 5.4
	_aim_pos = tp.global_position
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_throw")

# --- Execução Frame-a-Frame dos Padrões ---------------------------------------

func _update_active_pattern(delta: float) -> void:
	_state_t -= delta
	var valid_tp := _attack_target != null and is_instance_valid(_attack_target)

	match _state:
		State.PHASE_TRANSITION:
			velocity.x = 0.0
			velocity.z = 0.0
			var u := clampf(1.0 - _state_t / 2.05, 0.0, 1.0)
			if _telegraph_fill != null:
				_telegraph_fill.scale = Vector3(maxf(u * 1.45, 0.08), 1.0, maxf(u * 1.45, 0.08))
			if _sub_step == 0:
				# Agacha concentrando energia e ergue os braços para rugir.
				_pose_arms(-1.6 * u, -1.6 * u, -0.5, -0.5, -0.22 * u, 0.0)
				_root_pivot.position.y = -0.35 * sin(u * PI)
				if u >= 0.62:
					_sub_step = 1
					_clear_telegraphs()
					_apply_phase_two_visuals()
					_detonate_shockwave(global_position, 8.2, 34.0, "fogo", true, 12.0)
			else:
				var p := clampf((u - 0.62) / 0.38, 0.0, 1.0)
				_pose_arms(lerpf(-1.6, -2.5, p), lerpf(-1.6, -2.5, p), -0.3, -0.3, lerpf(-0.22, 0.24, p), 0.0)
				_root_pivot.position.y = 0.0
			if _state_t <= 0.0:
				_finish_pattern(0.65)

		State.P1_SMASH:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.58, 0.0, 1.0)
				if valid_tp and u < 0.75:
					_face_vector(_attack_target.global_position - global_position)
				_pose_arms(lerpf(0.0, -2.4, u), 0.35 * u, -0.45 * u, -0.2, -0.18 * u, -0.28 * u)
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.48
					_strike_melee(42.0, 5.4, 1.15, "terra", 1.15, [], 0.28)
					_spawn_ground_burst(global_position + _forward_dir() * 2.8, Color(0.95, 0.74, 0.38), 16, 2.2)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			else:
				var u := clampf(1.0 - _state_t / 0.48, 0.0, 1.0)
				_pose_arms(lerpf(0.85, 0.0, u), lerpf(0.35, 0.0, u), -0.15, -0.15, lerpf(0.32, 0.0, u), lerpf(0.26, 0.0, u))
				if _state_t <= 0.0:
					_finish_pattern(1.35)

		State.P1_SWEEP:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.68, 0.0, 1.0)
				if valid_tp and u < 0.72:
					_face_vector(_attack_target.global_position - global_position)
				_pose_arms(-0.9 * u, -0.85 * u, -0.25, -0.25, 0.06, -0.95 * u)
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.52
					_strike_melee(48.0, 6.0, 1.65, "terra", 1.25, [], 0.34, 10.5)
					_spawn_ground_burst(global_position + _forward_dir() * 2.6, Color(0.90, 0.78, 0.52), 20, 2.6)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			else:
				var u := clampf(1.0 - _state_t / 0.52, 0.0, 1.0)
				_pose_arms(lerpf(-0.9, 0.0, u), lerpf(-0.85, 0.0, u), -0.2, -0.2, 0.0, lerpf(0.95, 0.0, u))
				if _state_t <= 0.0:
					_finish_pattern(1.45)

		State.P1_SLAM:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 1.30, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.06), 1.0, maxf(u, 0.06))
				_pose_arms(-2.75 * u, -2.75 * u, -0.35 * u, -0.35 * u, -0.28 * u, 0.0)
				_root_pivot.position.y = sin(u * PI) * 0.30
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.78
					_clear_telegraphs()
					_detonate_shockwave(_slam_center, _slam_radius, 58.0, "terra", false, 8.5, true)
					_spawn_rock_debris(_slam_center, 14, false)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			else:
				var u := clampf(1.0 - _state_t / 0.78, 0.0, 1.0)
				_pose_arms(lerpf(0.95, 0.0, u), lerpf(0.95, 0.0, u), -0.15, -0.15, lerpf(0.45, 0.0, u), 0.0)
				_root_pivot.position.y = lerpf(-0.30, 0.0, u)
				if _state_t <= 0.0:
					_finish_pattern(1.65)

		State.P1_BOULDER:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.85, 0.0, 1.0)
				if valid_tp:
					_aim_pos = _attack_target.global_position
					_face_vector(_aim_pos - global_position)
				_pose_arms(-2.55 * u, -2.55 * u, -0.55 * u, -0.55 * u, -0.22 * u, 0.0)
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.55
					_launch_boulder(_aim_pos, 46.0, 3.5, false)
			else:
				var u := clampf(1.0 - _state_t / 0.55, 0.0, 1.0)
				_pose_arms(lerpf(0.65, 0.0, u), lerpf(0.65, 0.0, u), -0.15, -0.15, lerpf(0.24, 0.0, u), 0.0)
				if _state_t <= 0.0:
					_finish_pattern(1.30)

		State.P2_COMBO:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.44, 0.0, 1.0)
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_pose_arms(0.25, -2.2 * u, -0.2, -0.4 * u, -0.12 * u, 0.38 * u)
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.40
					_strike_melee(48.0, 5.6, 1.25, "fogo", 1.15, [{"id": "queimadura", "duracao": 3.5, "chance": 0.65}], 0.28)
					_spawn_ground_burst(global_position + _forward_dir() * 2.7, Color(1.0, 0.42, 0.12), 14, 2.2)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _sub_step == 1:
				var u := clampf(1.0 - _state_t / 0.40, 0.0, 1.0)
				if valid_tp:
					_face_vector(_attack_target.global_position - global_position)
				_pose_arms(-2.2 * u, 0.55 * (1.0 - u), -0.4 * u, -0.2, 0.0, lerpf(0.38, -0.52, u))
				if _state_t <= 0.0:
					_sub_step = 2
					_state_t = 0.68
					_strike_melee(52.0, 5.8, 1.40, "fogo", 1.25, [{"id": "queimadura", "duracao": 3.5, "chance": 0.70}], 0.34, 7.5)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
					_slam_center = global_position + _forward_dir() * 2.4
					if world_map != null:
						_slam_center.y = world_map.get_height(_slam_center.x, _slam_center.z)
					_slam_radius = 5.6
					_spawn_ground_ring(_slam_center, _slam_radius, Color(1.0, 0.22, 0.06, 0.34), Color(1.0, 0.46, 0.08, 0.60))
			elif _sub_step == 2:
				var u := clampf(1.0 - _state_t / 0.68, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.08), 1.0, maxf(u, 0.08))
				_pose_arms(-2.85 * u, -2.85 * u, -0.35, -0.35, -0.30 * u, 0.0)
				if _state_t <= 0.0:
					_sub_step = 3
					_state_t = 0.62
					_clear_telegraphs()
					_detonate_shockwave(_slam_center, _slam_radius, 68.0, "fogo", true, 10.0, true)
					_spawn_rock_debris(_slam_center, 16, true)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			else:
				var u := clampf(1.0 - _state_t / 0.62, 0.0, 1.0)
				_pose_arms(lerpf(0.95, 0.0, u), lerpf(0.95, 0.0, u), -0.15, -0.15, lerpf(0.42, 0.0, u), 0.0)
				if _state_t <= 0.0:
					_finish_pattern(0.95)

		State.P2_CHARGE:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.86, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(1.0, 1.0, maxf(u, 0.06))
				# Posição baixa de touro antes da investida colossal.
				_pose_arms(-0.45, -0.45, -1.05, -1.05, 0.42 * u, 0.0)
				_root_pivot.position.y = -0.28 * u
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 1.02
					_clear_telegraphs()
					_shake_player_camera(0.32, 0.35)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			elif _sub_step == 1:
				velocity.x = _charge_dir.x * 17.5
				velocity.z = _charge_dir.z * 17.5
				_face_vector(_charge_dir)
				_walk_t += delta * 14.0
				_left_leg.rotation.x = sin(_walk_t) * 0.72
				_right_leg.rotation.x = -sin(_walk_t) * 0.72
				_pose_arms(-0.65, -0.65, -1.15, -1.15, 0.48, 0.0)
				if fmod(_state_t, 0.16) < delta:
					_spawn_ground_burst(global_position, Color(1.0, 0.42, 0.10), 8, 1.8)
				if not _charge_hit_done and valid_tp:
					var dp := _attack_target.global_position - global_position
					if Vector2(dp.x, dp.z).length() <= 3.6 and absf(dp.y) <= 4.2:
						_charge_hit_done = true
						_apply_direct_hit(_attack_target, 72.0, "fogo", 1.45, [
							{"id": "atordoado", "duracao": 1.3, "chance": 0.90},
							{"id": "queimadura", "duracao": 4.0, "chance": 0.85},
						], 15.0)
						_spawn_rock_debris(_attack_target.global_position, 12, true)
						get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
						_shake_player_camera(0.55, 0.40)
				if _state_t <= 0.0 or is_on_wall():
					_sub_step = 2
					_state_t = 0.65
					velocity.x = 0.0
					velocity.z = 0.0
					_detonate_shockwave(global_position + _charge_dir * 2.0, 5.2, 46.0, "fogo", true, 9.0)
					get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			else:
				var u := clampf(1.0 - _state_t / 0.65, 0.0, 1.0)
				velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
				_pose_arms(lerpf(-0.65, 0.0, u), lerpf(-0.65, 0.0, u), lerpf(-1.15, -0.15, u), lerpf(-1.15, -0.15, u), lerpf(0.48, 0.0, u), 0.0)
				_root_pivot.position.y = lerpf(-0.28, 0.0, u)
				if _state_t <= 0.0:
					_finish_pattern(1.05)

		State.P2_TREMOR_RINGS:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.92, 0.0, 1.0)
				if _telegraph_fill != null:
					_telegraph_fill.scale = Vector3(maxf(u, 0.06), 1.0, maxf(u, 0.06))
				_pose_arms(-2.85 * u, -2.85 * u, -0.30, -0.30, -0.30 * u, 0.0)
				if _state_t <= 0.0:
					_sub_step = 1
					_ring_stage = 0
					_ring_timer = 0.0
					_clear_telegraphs()
					_fire_tremor_ring(0)
					# Telegrafa o próximo anel oco (médio: 5,4..11,2 m; centro fica seguro!).
					_spawn_ground_donut_ring(_ring_origin, 5.4, 11.2, Color(1.0, 0.24, 0.06, 0.34), Color(1.0, 0.46, 0.08, 0.56))
					_ring_timer = 0.64
			elif _sub_step == 1:
				_ring_timer -= delta
				var u := clampf(1.0 - _ring_timer / 0.64, 0.0, 1.0)
				if _telegraph_fill != null:
					var m_sc := lerpf(0.55, 1.0, u)
					_telegraph_fill.scale = Vector3(m_sc, 1.0, m_sc)
				_pose_arms(0.85, 0.85, -0.15, -0.15, 0.42, 0.0)
				_root_pivot.position.y = -0.32
				if _ring_timer <= 0.0:
					_ring_stage += 1
					_clear_telegraphs()
					_fire_tremor_ring(_ring_stage)
					if _ring_stage < 2:
						_spawn_ground_donut_ring(_ring_origin, 10.8, 17.0, Color(1.0, 0.20, 0.06, 0.30), Color(1.0, 0.44, 0.06, 0.52))
						_ring_timer = 0.64
					else:
						_sub_step = 2
						_state_t = 0.72
			else:
				var u := clampf(1.0 - _state_t / 0.72, 0.0, 1.0)
				_pose_arms(lerpf(0.85, 0.0, u), lerpf(0.85, 0.0, u), -0.15, -0.15, lerpf(0.42, 0.0, u), 0.0)
				_root_pivot.position.y = lerpf(-0.32, 0.0, u)
				if _state_t <= 0.0:
					_finish_pattern(1.10)

		State.P2_BARRAGE:
			if _sub_step == 0:
				var u := clampf(1.0 - _state_t / 0.72, 0.0, 1.0)
				if valid_tp:
					_aim_pos = _attack_target.global_position
					_face_vector(_aim_pos - global_position)
				_pose_arms(-2.70 * u, -2.70 * u, -0.50 * u, -0.50 * u, -0.26 * u, 0.0)
				if _state_t <= 0.0:
					_sub_step = 1
					_state_t = 0.56
					var fwd := _forward_dir()
					var right := Vector3(-fwd.z, 0.0, fwd.x)
					_launch_boulder(_aim_pos, 54.0, 3.6, true)
					_launch_boulder(_aim_pos + right * 4.8 + fwd * 1.4, 54.0, 3.6, true)
					_launch_boulder(_aim_pos - right * 4.8 + fwd * 1.4, 54.0, 3.6, true)
			else:
				var u := clampf(1.0 - _state_t / 0.56, 0.0, 1.0)
				_pose_arms(lerpf(0.70, 0.0, u), lerpf(0.70, 0.0, u), -0.15, -0.15, lerpf(0.28, 0.0, u), 0.0)
				if _state_t <= 0.0:
					_finish_pattern(0.95)

func _finish_pattern(cooldown: float) -> void:
	_clear_telegraphs()
	_state = State.IDLE_OR_CHASE
	_state_t = 0.0
	_sub_step = 0
	_action_cd = cooldown
	_root_pivot.position.y = 0.0

# --- Aplicação de Dano, Ondas Sísmicas e Projéteis de Rocha -------------------

func _strike_melee(dmg: float, reach: float, half_arc_rad: float, elem: String,
		posture_mult: float, statuses: Array, shake: float, knockback: float = 5.5) -> void:
	_shake_player_camera(shake, 0.24)
	var tp := _find_nearby_player(reach + 4.0)
	if tp == null:
		return
	var dp := tp.global_position - global_position
	var flat_d := Vector2(dp.x, dp.z).length()
	var eff_reach := reach + (1.0 if bool(tp.get("mounted")) else 0.0)
	if flat_d > eff_reach or absf(dp.y) > 4.6:
		return
	var dir2 := Vector2(dp.x, dp.z).normalized() if flat_d > 0.01 else Vector2(sin(rotation.y), cos(rotation.y))
	var fwd2 := Vector2(sin(rotation.y), cos(rotation.y))
	if flat_d > 2.2 and acos(clampf(dir2.dot(fwd2), -1.0, 1.0)) > half_arc_rad:
		return
	_apply_direct_hit(tp, dmg, elem, posture_mult, statuses, knockback)

func _detonate_shockwave(center: Vector3, radius: float, dmg: float, elem: String,
		burn: bool, knockback: float = 8.0, apply_stun: bool = false) -> void:
	var col := Color(1.0, 0.36, 0.08) if elem == "fogo" else Color(0.94, 0.72, 0.34)
	_spawn_ground_burst(center, col, 26, radius * 0.58)
	_shake_player_camera(0.46 if current_phase >= 2 else 0.36, 0.35)
	var tp := _find_nearby_player(radius + 8.0)
	if tp == null:
		return
	var dp := tp.global_position - center
	if Vector2(dp.x, dp.z).length() <= radius and absf(dp.y) <= 4.2:
		var sts: Array = []
		if apply_stun:
			sts.append({"id": "atordoado", "duracao": 1.2, "chance": 0.85})
		if burn:
			sts.append({"id": "queimadura", "duracao": 4.0, "chance": 0.85})
		_apply_direct_hit(tp, dmg, elem, 1.35, sts, knockback)

func _fire_tremor_ring(stage: int) -> void:
	var r_inner := 0.0 if stage == 0 else (5.4 if stage == 1 else 10.8)
	var r_outer := 5.8 if stage == 0 else (11.2 if stage == 1 else 17.0)
	var r_mid := (r_inner + r_outer) * 0.5
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
	_shake_player_camera(0.40, 0.28)
	# Erupções visuais em círculo ao redor do anel que acabou de detonar.
	var spikes := 10 + stage * 4
	for i in spikes:
		var a := TAU * float(i) / float(spikes)
		var px := _ring_origin.x + cos(a) * r_mid
		var pz := _ring_origin.z + sin(a) * r_mid
		var py := world_map.get_height(px, pz) if world_map != null else _ring_origin.y
		SpellVFX.glow_sprite(_vfx_root(), Vector3(px, py + 0.9, pz), "flame", Color(1.0, 0.38, 0.08, 0.92), 2.4, 0.45, 0.9)
		_spawn_rock_debris(Vector3(px, py + 0.2, pz), 2, true)
	var tp := _find_nearby_player(r_outer + 6.0)
	if tp == null:
		return
	var dp := tp.global_position - _ring_origin
	var d := Vector2(dp.x, dp.z).length()
	if d >= maxf(r_inner - 0.6, 0.0) and d <= r_outer + 0.4 and absf(dp.y) <= 3.6:
		_apply_direct_hit(tp, 62.0, "fogo", 1.35, [
			{"id": "queimadura", "duracao": 4.0, "chance": 0.90},
			{"id": "choque", "duracao": 2.2, "chance": 0.65},
		], 11.0)

func _apply_direct_hit(target_player: Node3D, dmg: float, elem: String,
		posture_mult: float, statuses: Array, knockback: float) -> void:
	var pf := _resolve_player_fighter(target_player)
	if pf == null or pf.dead:
		return
	var dir := target_player.global_position - global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else _forward_dir()
	var hit_pos := target_player.global_position + Vector3(0.0, 1.15, 0.0)
	var result := pf.receive_hit({
		"dano": dmg,
		"postura": dmg * posture_mult,
		"elemento": elem,
		"critico": false,
		"status": statuses,
		"origem": "subchefe:colosso_pedra",
	}, self, hit_pos, dir)
	if bool(result.get("esquivado", false)):
		return
	if bool(result.get("bloqueado", false)):
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "block")
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, Color(0.55, 0.84, 1.0), 14, "spark")
	elif float(result.get("dano", 0.0)) > 0.0:
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "monster_fire" if elem == "fogo" else "monster_hit")
		SpellVFX.sparkle_burst(_vfx_root(), hit_pos, Color(1.0, 0.46, 0.14) if elem == "fogo" else Color(1.0, 0.82, 0.42), 18, "spark")
		if target_player is CharacterBody3D and knockback > 0.0:
			var cb := target_player as CharacterBody3D
			cb.velocity += dir * knockback + Vector3(0.0, 3.2, 0.0)
		if target_player.has_method("play_hit_reaction"):
			target_player.call("play_hit_reaction")

func _launch_boulder(target_pos: Vector3, dmg: float, radius: float, molten: bool) -> void:
	var start_p := global_position + Vector3(0.0, 4.4, 0.0) + _forward_dir() * 1.4
	var end_p := target_pos
	if world_map != null:
		end_p.y = world_map.get_height(end_p.x, end_p.z) + 0.12
	var flat_d := Vector2(end_p.x - start_p.x, end_p.z - start_p.z).length()
	var flight_t := clampf(flat_d / (19.5 if molten else 16.5), 0.65, 1.35)

	var bnode := Node3D.new()
	bnode.top_level = true
	bnode.position = start_p
	_box(bnode, Vector3(1.15, 1.05, 1.15), _dark_stone_mat if molten else _stone_mat, Vector3.ZERO, true, Vector3(0.35, 0.4, 0.25))
	if molten:
		_box(bnode, Vector3(0.65, 0.65, 1.24), _core_mat, Vector3.ZERO, false)
	add_child(bnode)

	# Anel de impacto no ponto de queda para leitura clara de esquiva!
	var marker := _create_ring_node(end_p, radius,
		Color(1.0, 0.28, 0.06, 0.32) if molten else Color(1.0, 0.22, 0.14, 0.28),
		Color(1.0, 0.46, 0.10, 0.56))
	add_child(marker)

	_boulders.append({
		"node": bnode,
		"marker": marker,
		"fill": marker.get_node_or_null("Fill") as MeshInstance3D,
		"start": start_p,
		"end": end_p,
		"t": 0.0,
		"dur": flight_t,
		"arc_h": clampf(flat_d * 0.28, 3.2, 7.5),
		"dmg": dmg,
		"radius": radius,
		"molten": molten,
	})

func _update_boulders(delta: float) -> void:
	var i := _boulders.size() - 1
	while i >= 0:
		var b: Dictionary = _boulders[i]
		var t := float(b["t"]) + delta
		var dur := maxf(float(b["dur"]), 0.01)
		var u := clampf(t / dur, 0.0, 1.0)
		var bnode: Node3D = b["node"]
		var marker: Node3D = b["marker"]
		var fill: MeshInstance3D = b["fill"]
		if is_instance_valid(bnode):
			var sp: Vector3 = b["start"]
			var ep: Vector3 = b["end"]
			var p := sp.lerp(ep, u)
			p.y += sin(u * PI) * float(b["arc_h"])
			bnode.position = p
			bnode.rotation += Vector3(4.5, 3.2, 2.8) * delta
		if is_instance_valid(fill):
			fill.scale = Vector3(maxf(u, 0.08), 1.0, maxf(u, 0.08))
		if u >= 1.0:
			var ep: Vector3 = b["end"]
			var molten := bool(b["molten"])
			_detonate_shockwave(ep, float(b["radius"]), float(b["dmg"]), "fogo" if molten else "terra", molten, 9.0)
			_spawn_rock_debris(ep, 10, molten)
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			if is_instance_valid(bnode):
				bnode.queue_free()
			if is_instance_valid(marker):
				marker.queue_free()
			_boulders.remove_at(i)
		else:
			b["t"] = t
		i -= 1

func _spawn_rock_debris(at: Vector3, count: int, molten: bool) -> void:
	for i in count:
		var mi := MeshInstance3D.new()
		mi.top_level = true
		var bm := BoxMesh.new()
		var s := _rng.randf_range(0.22, 0.58)
		bm.size = Vector3(s, s * 0.8, s * 1.1)
		mi.mesh = bm
		mi.material_override = _core_mat if (molten and i % 3 == 0) else _dark_stone_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.position = at + Vector3(_rng.randf_range(-0.9, 0.9), 0.35, _rng.randf_range(-0.9, 0.9))
		add_child(mi)
		_debris.append({
			"node": mi,
			"vel": Vector3(_rng.randf_range(-6.5, 6.5), _rng.randf_range(5.5, 11.5), _rng.randf_range(-6.5, 6.5)),
			"spin": Vector3(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0)),
			"life": _rng.randf_range(0.9, 1.5),
		})

func _update_debris(delta: float) -> void:
	var i := _debris.size() - 1
	while i >= 0:
		var d: Dictionary = _debris[i]
		var life := float(d["life"]) - delta
		var nd: Node3D = d["node"]
		if life <= 0.0 or not is_instance_valid(nd):
			if is_instance_valid(nd):
				nd.queue_free()
			_debris.remove_at(i)
		else:
			d["life"] = life
			var vel: Vector3 = d["vel"]
			vel.y -= 22.0 * delta
			d["vel"] = vel
			nd.position += vel * delta
			nd.rotation += (d["spin"] as Vector3) * delta
		i -= 1

# --- Animação Procedural de Caminhada Pesada e Postura ------------------------

func _animate_locomotion(delta: float, moving: bool) -> void:
	var damp := clampf(delta * 8.0, 0.0, 1.0)
	if moving:
		var rate := 5.6 if current_phase >= 2 else 4.1
		var prev_s := sin(_walk_t)
		_walk_t += delta * rate
		var s := sin(_walk_t)
		# Passo sísmico leve a cada pisada pesada!
		if (prev_s < 0.0 and s >= 0.0) or (prev_s >= 0.0 and s < 0.0):
			_step_sign = -_step_sign
			var foot_p := global_position + Vector3(cos(rotation.y) * 0.75 * _step_sign, 0.15, -sin(rotation.y) * 0.75 * _step_sign)
			SpellVFX.glow_sprite(_vfx_root(), foot_p, "glow", Color(0.75, 0.68, 0.56, 0.45), 1.35, 0.28, 0.4)
		_left_leg.rotation.x = s * 0.52
		_right_leg.rotation.x = -s * 0.52
		_left_arm.rotation.x = -s * 0.42
		_right_arm.rotation.x = s * 0.42
		_left_forearm.rotation.x = lerpf(_left_forearm.rotation.x, -0.25, damp)
		_right_forearm.rotation.x = lerpf(_right_forearm.rotation.x, -0.25, damp)
		_torso_pivot.rotation.z = s * 0.07
		_torso_pivot.rotation.x = lerpf(_torso_pivot.rotation.x, 0.12 if current_phase >= 2 else 0.06, damp)
		_torso_pivot.rotation.y = lerpf(_torso_pivot.rotation.y, 0.0, damp)
		_root_pivot.position.y = absf(s) * 0.14
	else:
		var breathe := sin(_idle_t * (2.6 if current_phase >= 2 else 1.5))
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, damp)
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, damp)
		_left_arm.rotation.x = lerpf(_left_arm.rotation.x, -0.08 + breathe * 0.06, damp)
		_right_arm.rotation.x = lerpf(_right_arm.rotation.x, -0.08 - breathe * 0.06, damp)
		_left_forearm.rotation.x = lerpf(_left_forearm.rotation.x, -0.22, damp)
		_right_forearm.rotation.x = lerpf(_right_forearm.rotation.x, -0.22, damp)
		_torso_pivot.rotation.x = lerpf(_torso_pivot.rotation.x, breathe * 0.04, damp)
		_torso_pivot.rotation.y = lerpf(_torso_pivot.rotation.y, 0.0, damp)
		_torso_pivot.rotation.z = lerpf(_torso_pivot.rotation.z, 0.0, damp)
		_root_pivot.position.y = lerpf(_root_pivot.position.y, breathe * 0.05, damp)

func _pose_arms(r_arm_x: float, l_arm_x: float, r_el_x: float, l_el_x: float,
		torso_x: float, torso_y: float) -> void:
	_right_arm.rotation.x = r_arm_x
	_left_arm.rotation.x = l_arm_x
	_right_forearm.rotation.x = r_el_x
	_left_forearm.rotation.x = l_el_x
	_torso_pivot.rotation.x = torso_x
	_torso_pivot.rotation.y = torso_y

# --- Telegraphs Visuais no Chão (Anéis e Faixa de Investida) ------------------

func _spawn_ground_ring(center: Vector3, radius: float, outer_col: Color, fill_col: Color) -> void:
	var n := _create_ring_node(center, radius, outer_col, fill_col)
	add_child(n)
	_telegraph_nodes.append(n)
	_telegraph_fill = n.get_node_or_null("Fill") as Node3D

func _spawn_ground_donut_ring(center: Vector3, r_in: float, r_out: float,
		outer_col: Color, fill_col: Color) -> void:
	var root := Node3D.new()
	root.top_level = true
	root.position = Vector3(center.x, center.y + 0.14, center.z)
	var mesh := _make_donut_mesh(r_in, r_out, 36)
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
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.cull_mode = BaseMaterial3D.CULL_DISABLED
	imat.albedo_color = fill_col
	imat.emission_enabled = true; imat.emission = Color(fill_col.r, fill_col.g, fill_col.b); imat.emission_energy_multiplier = 2.6
	fill.material_override = imat
	fill.position.y = 0.03
	fill.scale = Vector3(0.55, 1.0, 0.55)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fill)

	add_child(root)
	_telegraph_nodes.append(root)
	_telegraph_fill = fill

static func _make_donut_mesh(r_in: float, r_out: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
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
	return st.commit()

func _create_ring_node(center: Vector3, radius: float, outer_col: Color, fill_col: Color) -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	root.position = Vector3(center.x, center.y + 0.10, center.z)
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

func _spawn_charge_lane(origin: Vector3, dir: Vector3, length: float, width: float) -> void:
	var root := Node3D.new()
	root.top_level = true
	var y0 := world_map.get_height(origin.x, origin.z) if world_map != null else origin.y
	root.position = Vector3(origin.x, y0 + 0.14, origin.z)
	root.rotation.y = atan2(dir.x, dir.z)

	var outer := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(width, 0.06, length)
	outer.mesh = om
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.albedo_color = Color(1.0, 0.18, 0.08, 0.28)
	omat.emission_enabled = true; omat.emission = Color(1.0, 0.25, 0.08); omat.emission_energy_multiplier = 1.8
	outer.material_override = omat
	outer.position = Vector3(0.0, 0.0, length * 0.5)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)

	var fill_pivot := Node3D.new()
	fill_pivot.position = Vector3.ZERO
	root.add_child(fill_pivot)
	var fill := MeshInstance3D.new()
	var im := BoxMesh.new()
	im.size = Vector3(width * 0.92, 0.09, length)
	fill.mesh = im
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.albedo_color = Color(1.0, 0.42, 0.08, 0.54)
	imat.emission_enabled = true; imat.emission = Color(1.0, 0.46, 0.10); imat.emission_energy_multiplier = 2.6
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
	_spawn_rock_debris(global_position + Vector3(0.0, 2.2, 0.0), 22, current_phase >= 2)
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
	_shake_player_camera(0.42, 0.45)
	if _root_pivot != null:
		var tw := create_tween()
		tw.tween_property(_root_pivot, "rotation:x", -PI * 0.46, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_root_pivot, "position:y", -0.65, 0.65)
	_grant_player_reward()

func _grant_player_reward() -> void:
	var loot_text := ""
	var world := get_tree().current_scene
	if world != null and world.get("player_profile") != null:
		var pprof: PlayerProfile = world.get("player_profile")
		var lvls := pprof.add_xp(xp_reward)
		pprof.add_gold(gold_reward)
		if not pprof.defeated_bosses.has("golem"):
			pprof.defeated_bosses.append("golem")
			loot_text += "  ·  🏆 Troféu para sua Casa!"
		get_tree().call_group("reputation_sys", "grant_reputation", "humano", 180, "Sub-Chefe Derrotado")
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
	var bid: StringName = world_map.get_biome_id(global_position.x, global_position.z) if world_map != null else &"humano"
	get_tree().call_group("bounty_listener", "on_monster_defeated", display_name, bid, "sub_chefe_golem")
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home + Vector3(0.0, 0.4, 0.0)
	velocity = Vector3.ZERO
	_clear_telegraphs()
	_state = State.IDLE_OR_CHASE
	_state_t = 0.0
	_sub_step = 0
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

# --- Utilitários de Busca, Movimento, VFX e Construção -----------------------

func _find_nearby_player(custom_radius: float = -1.0) -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	var p := players[0] as Node3D
	if p == null or not is_instance_valid(p):
		return null
	var pf := _resolve_player_fighter(p)
	if pf != null and pf.dead:
		return null
	var lim := custom_radius if custom_radius > 0.0 else (maxf(aggro_radius * 1.8, 46.0) if _provoked_timer > 0.0 else aggro_radius)
	if p.global_position.distance_to(global_position) <= lim:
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
	var p := get_parent()
	if p is Node3D:
		return p as Node3D
	return self

func _spawn_ground_burst(pos: Vector3, col: Color, sparks: int, ring_scale: float) -> void:
	var vr := _vfx_root()
	SpellVFX.glow_sprite(vr, pos + Vector3(0.0, 0.35, 0.0), "ring", Color(col.r, col.g, col.b, 0.92), ring_scale, 0.42, 0.18)
	SpellVFX.sparkle_burst(vr, pos + Vector3(0.0, 0.65, 0.0), col, sparks, "spark")

func _shake_player_camera(intensity: float, duration: float) -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var p := players[0]
		if p != null and p.has_method("trigger_camera_shake"):
			p.call("trigger_camera_shake", intensity, duration)

func _make_stone_mat(albedo_path: String, normal_path: String, tex_tint: Color,
		fallback_col: Color, rough: float) -> StandardMaterial3D:
	var has_tex := ResourceLoader.exists(albedo_path)
	var m := _make_plain_mat(tex_tint if has_tex else fallback_col, rough, 0.05)
	if has_tex:
		m.albedo_texture = load(albedo_path) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	if ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path) as Texture2D
		m.normal_scale = 0.85
	return m

func _make_plain_mat(col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	m.metallic_specular = 0.14
	return m

func _box(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3,
		shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
