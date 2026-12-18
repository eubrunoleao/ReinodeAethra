class_name AncientDragonBoss
extends CharacterBody3D
## Chefe Final de Aethra (3 Fases) — Dragão Ancestral de Aethra (Ilha Central):
## - Fase I  (100%–65% · Guardião da Convergência): Garra Pesada, Golpe de Cauda 360° e Sopro de Fogo em cone
## - Fase II  (65%–32% · Fúria Elemental dos Céus): Alça VOO (8,5 m), chuva de 3 Meteoros Elementais (Fogo/Gelo/Raio) e Mergulho Devastador
## - Fase III (< 32%  · Cataclisma de Aethra): Aura prismática, Nova Dupla em Anéis, Chuva de 5 Meteoros e combos acelerados
## - Recompensa Lendária: +900 XP, +750 Ouro, +5 Cristal, Drop Lendário, +200 Reputação em TODOS os 6 Reinos
##   e o 7º Grande Troféu (Crânio Coroado do Dragão) para a Parede de Troféus da Casa!

signal defeated(monster_name: String, xp_reward: int, loot_summary: String)
signal phase_changed(new_phase: int)

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const PHASE2_HP_RATIO := 0.65
const PHASE3_HP_RATIO := 0.32

enum State {
	IDLE_OR_CHASE,
	PHASE_TRANSITION,
	CLAW_SWIPE,
	TAIL_SWEEP,
	GROUND_BREATH,
	AERIAL_METEORS,
	DIVE_SLAM,
	CATACLYSM_NOVA,
}

@export var display_name := "Dragão Ancestral de Aethra"
@export var boss_title := "Chefe Final · Fase I · Guardião da Convergência"
@export var monster_level := 32
@export var xp_reward := 900
@export var gold_reward := 750
@export var aggro_radius := 34.0
@export var leash_radius := 58.0
@export var respawn_time := 240.0
@export var is_boss_tier := true

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile
var current_phase := 1

var _home := Vector3.ZERO
var _state := State.IDLE_OR_CHASE
var _state_t := 0.0
var _sub_step := 0
var _action_cd := 1.2
var _pattern_idx := 0
var _provoked_timer := 0.0
var _respawn_timer := 0.0
var _hit_flash := 0.0
var _anim_t := 0.0
var _hover_height := 0.0
var _dive_target := Vector3.ZERO
var _rng := RandomNumberGenerator.new()

# Partes articuladas do Dragão 3D
var _root_pivot: Node3D
var _body_pivot: Node3D
var _neck_pivot: Node3D
var _jaw_pivot: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _tail_pivot: Node3D
var _orbit_root: Node3D
var _core_mat: StandardMaterial3D
var _wing_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _label: Label3D

var _telegraphs: Array[Node3D] = []
var _meteors: Array[Dictionary] = []

func setup_dragon(p_map: WorldMap, p_level: int = 32) -> void:
	world_map = p_map
	monster_level = maxi(p_level, 25)
	is_boss_tier = true

func _ready() -> void:
	_rng.randomize()
	_home = global_position
	floor_snap_length = 1.0
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = false
	collision_layer = CombatLayers.ENEMY_BODY
	collision_mask = CombatLayers.WORLD | CombatLayers.PLAYER_BODY
	name = "Dragao_Ancestral_Aethra"
	add_to_group("monster")
	add_to_group("world_monster")
	add_to_group("boss_monster")
	add_to_group("combat_target")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 2.0
	cap.height = 5.4
	col.shape = cap
	col.position = Vector3(0.0, 2.7, 0.0)
	add_child(col)

	_build_dragon_visual()
	_build_label()
	_build_combat()

## Suporte direto para dano elemental extra de encantamentos.
func take_damage(payload: Dictionary) -> void:
	if fighter == null or fighter.dead:
		return
	var dmg := float(payload.get("dano", 0.0))
	if dmg <= 0.0:
		return
	fighter.receive_hit({
		"dano": dmg,
		"postura": dmg * 0.4,
		"elemento": String(payload.get("elemento", "fisico")),
		"critico": false,
		"status": [],
		"origem": "enchant",
	}, payload.get("origem", null), global_position + Vector3(0.0, 2.8, 0.0), Vector3.UP)

# --- Modelo 3D Articulado do Dragão Ancestral --------------------------------

func _build_dragon_visual() -> void:
	_root_pivot = Node3D.new()
	_root_pivot.name = "DragonPivot"
	add_child(_root_pivot)

	_body_pivot = Node3D.new()
	_body_pivot.position = Vector3(0.0, 2.5, 0.0)
	_root_pivot.add_child(_body_pivot)

	var mat_scale := _mat(Color("#1d2638"), 0.48, 0.42)
	var mat_belly := _mat(Color("#384864"), 0.56, 0.25)
	var mat_gold := _mat(Color("#d8a83e"), 0.30, 0.78)
	var mat_horn := _mat(Color("#e6dcc6"), 0.60, 0.15)

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.45, 0.94, 1.0)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(0.38, 0.88, 1.0)
	_core_mat.emission_energy_multiplier = 3.2
	_core_mat.roughness = 0.20

	_wing_mat = StandardMaterial3D.new()
	_wing_mat.albedo_color = Color(0.22, 0.50, 0.72, 0.86)
	_wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wing_mat.emission_enabled = true
	_wing_mat.emission = Color(0.28, 0.72, 0.96)
	_wing_mat.emission_energy_multiplier = 1.2

	# Torso blindado + peitoral cristalino brilhante + cristas dorsais douradas
	_box(_body_pivot, Vector3(2.8, 2.2, 4.8), mat_scale, Vector3(0.0, 0.2, 0.0))
	_box(_body_pivot, Vector3(2.2, 0.9, 4.2), mat_belly, Vector3(0.0, -0.75, 0.1))
	_box(_body_pivot, Vector3(1.5, 1.2, 1.6), _core_mat, Vector3(0.0, 0.1, 2.1))
	for i in 5:
		var sp_z := -1.8 + float(i) * 0.9
		_box(_body_pivot, Vector3(0.26, 0.72, 0.44), mat_gold, Vector3(0.0, 1.55, sp_z))

	# 4 Patas musculosas com garras douradas
	for sx in [-1.0, 1.0]:
		for sz in [-1.5, 1.5]:
			_box(_body_pivot, Vector3(0.75, 2.2, 0.85), mat_scale, Vector3(sx * 1.65, -1.25, sz))
			_box(_body_pivot, Vector3(0.95, 0.38, 1.15), mat_gold, Vector3(sx * 1.65, -2.30, sz + 0.22))

	# Pescoço + Cabeça com Chifres Reais + Mandíbula articulada + Olhos luminosos
	_neck_pivot = Node3D.new()
	_neck_pivot.position = Vector3(0.0, 0.85, 2.25)
	_body_pivot.add_child(_neck_pivot)
	_box(_neck_pivot, Vector3(1.25, 1.35, 2.4), mat_scale, Vector3(0.0, 0.65, 1.0), Vector3(-0.38, 0.0, 0.0))
	_box(_neck_pivot, Vector3(1.55, 1.15, 2.1), mat_scale, Vector3(0.0, 1.45, 2.35))
	_box(_neck_pivot, Vector3(1.15, 0.52, 1.25), mat_scale, Vector3(0.0, 1.48, 3.55))

	# Mandíbula inferior articulada (abre para o Sopro!)
	_jaw_pivot = Node3D.new()
	_jaw_pivot.position = Vector3(0.0, 1.05, 2.35)
	_neck_pivot.add_child(_jaw_pivot)
	_box(_jaw_pivot, Vector3(1.05, 0.36, 1.65), mat_belly, Vector3(0.0, -0.10, 0.90))

	# Olhos brilhantes e 4 chifres reais
	for ex in [-0.62, 0.62]:
		_box(_neck_pivot, Vector3(0.24, 0.22, 0.32), _core_mat, Vector3(ex, 1.66, 2.85))
		_cyl(_neck_pivot, 0.08, 0.24, 2.3, 8, mat_horn, Vector3(ex * 1.15, 2.25, 1.35), Vector3(-0.78, 0.0, -0.35 * signf(ex)))
		_cyl(_neck_pivot, 0.05, 0.16, 1.3, 6, mat_gold, Vector3(ex * 0.85, 2.10, 1.95), Vector3(-0.55, 0.0, -0.18 * signf(ex)))

	# Asas gigantes articuladas (envergadura ~15 metros!)
	_wing_l = _build_wing(-1.0, mat_scale, mat_gold)
	_wing_l.position = Vector3(-1.35, 0.95, 0.65)
	_body_pivot.add_child(_wing_l)
	_wing_r = _build_wing(1.0, mat_scale, mat_gold)
	_wing_r.position = Vector3(1.35, 0.95, 0.65)
	_body_pivot.add_child(_wing_r)

	# Cauda articulada longa com lâmina dourada na ponta
	_tail_pivot = Node3D.new()
	_tail_pivot.position = Vector3(0.0, 0.0, -2.35)
	_body_pivot.add_child(_tail_pivot)
	_box(_tail_pivot, Vector3(1.35, 1.15, 2.6), mat_scale, Vector3(0.0, -0.15, -1.25))
	_box(_tail_pivot, Vector3(0.88, 0.78, 2.8), mat_scale, Vector3(0.0, -0.25, -3.65))
	_box(_tail_pivot, Vector3(0.46, 0.44, 2.4), mat_scale, Vector3(0.0, -0.25, -5.90))
	_box(_tail_pivot, Vector3(1.45, 0.24, 1.35), mat_gold, Vector3(0.0, -0.22, -7.25))

	# Runas Elementais Orbitais (acendem nas Fases II e III!)
	_orbit_root = Node3D.new()
	_orbit_root.position = Vector3(0.0, 1.4, 0.0)
	_orbit_root.visible = false
	_body_pivot.add_child(_orbit_root)
	var orb_cols := [Color(1.0, 0.42, 0.12), Color(0.36, 0.90, 1.0), Color(1.0, 0.92, 0.30), Color(0.78, 0.36, 1.0)]
	for i in 4:
		var a := float(i) * TAU * 0.25
		var om := StandardMaterial3D.new()
		om.albedo_color = orb_cols[i] as Color
		om.emission_enabled = true; om.emission = orb_cols[i] as Color; om.emission_energy_multiplier = 3.4
		_box(_orbit_root, Vector3(0.55, 0.55, 0.55), om, Vector3(cos(a) * 4.4, 0.0, sin(a) * 4.4))

	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(0.45, 0.92, 1.0)
	_core_light.light_energy = 3.2
	_core_light.omni_range = 24.0
	_core_light.shadow_enabled = false
	_core_light.position = Vector3(0.0, 1.2, 2.2)
	_body_pivot.add_child(_core_light)

func _build_wing(side: float, mat_bone: Material, mat_tip: Material) -> Node3D:
	var w := Node3D.new()
	# Braço estrutural superior + membrana translúcida ampla + garras da asa
	_box(w, Vector3(3.6, 0.28, 0.34), mat_bone, Vector3(side * 1.8, 0.45, 0.0), Vector3(0.0, 0.0, side * 0.18))
	_box(w, Vector3(3.8, 0.22, 0.28), mat_tip, Vector3(side * 5.2, 0.85, -0.35), Vector3(0.0, -side * 0.12, -side * 0.14))
	_box(w, Vector3(6.6, 0.08, 3.6), _wing_mat, Vector3(side * 3.4, 0.15, -1.65), Vector3(0.10, 0.0, side * 0.04))
	return w

func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.012
	_label.font_size = 32
	_label.outline_size = 7
	_label.position = Vector3(0.0, 7.2, 0.0)
	_label.visibility_range_end = 90.0
	add_child(_label)

func _build_combat() -> void:
	profile = PlayerProfile.new()
	profile.setup("draconiano", "masculino", display_name)
	profile.set_level(monster_level)
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.base_health = 2400.0
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))

	if fighter.hurtbox_rig != null:
		for ch in fighter.hurtbox_rig.get_children():
			ch.queue_free()
		_add_hb("patas", 0.90, Vector3(4.2, 2.4, 5.2), Vector3(0.0, 1.2, 0.0))
		_add_hb("tronco", 1.00, Vector3(4.6, 3.0, 5.8), Vector3(0.0, 3.2, 0.0))
		_add_hb("cabeca", 1.50, Vector3(2.4, 2.0, 2.8), Vector3(0.0, 4.6, 3.2))

	fighter.damage_taken.connect(_on_damage_taken)
	fighter.health_changed.connect(_on_health_changed)
	fighter.died.connect(_on_died)
	_update_label()

func _add_hb(part: String, mult: float, sz: Vector3, pos: Vector3) -> void:
	var hb := Hurtbox.new()
	hb.name = "Hurtbox_Dragon_" + part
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
	var ptag := "FASE III · CATACLISMA" if current_phase >= 3 else ("FASE II · CÉUS" if current_phase == 2 else "FASE I")
	var col := Color(1.0, 0.34, 0.90) if current_phase >= 3 else (Color(1.0, 0.62, 0.24) if current_phase == 2 else Color(0.54, 0.94, 1.0))
	_label.modulate = col
	_label.text = "🐉 %s (Nv.%d · %s)\n%.0f / %.0f" % [display_name, monster_level, ptag, fighter.health, fighter.max_health]

# --- Transições de Fase (Fase II em 65% e Fase III em 32%) -------------------

func _on_health_changed(_cur: float, _mx: float) -> void:
	_update_label()
	if fighter == null or fighter.dead:
		return
	var ratio := fighter.health / maxf(fighter.max_health, 1.0)
	if current_phase == 1 and ratio <= PHASE2_HP_RATIO:
		_enter_phase(2)
	elif current_phase == 2 and ratio <= PHASE3_HP_RATIO:
		_enter_phase(3)

func _on_damage_taken(amount: float, _elem: String, _crit: bool, _blocked: bool, _dodged: bool, _part: String) -> void:
	if amount > 0.0:
		_hit_flash = 0.16
		_provoked_timer = maxf(_provoked_timer, 30.0)
	_update_label()

func _enter_phase(new_phase: int) -> void:
	current_phase = new_phase
	_clear_telegraphs()
	_state = State.PHASE_TRANSITION
	_state_t = 2.0
	_sub_step = 0
	_pattern_idx = 0
	_action_cd = 0.6
	velocity = Vector3.ZERO
	phase_changed.emit(new_phase)

	var col := Color(1.0, 0.44, 0.14) if new_phase == 2 else Color(0.96, 0.34, 1.0)
	boss_title = "Chefe Final · Fase II · Fúria Elemental dos Céus" if new_phase == 2 else "Chefe Final · Fase III · Cataclisma de Aethra"
	_core_mat.albedo_color = col.lightened(0.25)
	_core_mat.emission = col
	_core_mat.emission_energy_multiplier = 4.6 if new_phase == 2 else 5.8
	_wing_mat.emission = col
	_wing_mat.emission_energy_multiplier = 2.2 if new_phase == 2 else 3.2
	_core_light.light_color = col
	_core_light.light_energy = 4.4 if new_phase == 2 else 5.6
	_orbit_root.visible = true
	_update_label()

	get_tree().call_group("combat_music_listener", "notify_combat")
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")
	_shake_player_camera(0.55, 0.60)
	SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 3.5, 0.0), col, 34, "star")
	var world := get_tree().current_scene
	if world != null and world.has_method("_show_toast"):
		var msg := "🔥 DRAGÃO ANCESTRAL: FASE II — Fúria Elemental dos Céus!" if new_phase == 2 else "⚡ DRAGÃO ANCESTRAL: FASE III — CATACLISMA DE AETHRA!"
		world.call("_show_toast", msg)

# --- IA, Voo e Padrões das 3 Fases -------------------------------------------

func _physics_process(delta: float) -> void:
	_update_meteors(delta)
	if fighter == null:
		return
	if fighter.dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_anim_t += delta
	_action_cd = maxf(_action_cd - delta, 0.0)
	_provoked_timer = maxf(_provoked_timer, 0.0)
	if _provoked_timer > 0.0:
		_provoked_timer = maxf(_provoked_timer - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)

	# Animações orgânicas das asas, cauda, mandíbula e runas orbitais
	var flying := _hover_height > 0.4
	var flap_spd := 7.2 if flying else (3.4 if current_phase >= 3 else 2.0)
	var flap_amp := 0.72 if flying else 0.22
	var flap := sin(_anim_t * flap_spd) * flap_amp
	if _wing_l != null:
		_wing_l.rotation.z = flap + (0.28 if flying else 0.10)
	if _wing_r != null:
		_wing_r.rotation.z = -flap - (0.28 if flying else 0.10)
	if _tail_pivot != null:
		_tail_pivot.rotation.y = sin(_anim_t * 2.6) * 0.28
	if _orbit_root != null and _orbit_root.visible:
		_orbit_root.rotation.y += delta * (3.6 if current_phase >= 3 else 2.2)
	if _body_pivot != null:
		_body_pivot.position.y = lerpf(_body_pivot.position.y, 2.5 + _hover_height + sin(_anim_t * 3.0) * (0.45 if flying else 0.10), clampf(delta * 6.0, 0.0, 1.0))

	if not flying:
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		else:
			velocity.y = 0.0
	else:
		velocity.y = 0.0

	var tp := _find_player()
	match _state:
		State.IDLE_OR_CHASE:
			_tick_chase(delta, tp)
		State.PHASE_TRANSITION:
			_state_t -= delta
			velocity.x = 0.0; velocity.z = 0.0
			_jaw_pivot.rotation.x = 0.55
			if _state_t <= 0.0:
				_jaw_pivot.rotation.x = 0.0
				if current_phase >= 2:
					_start_aerial_meteors()
				else:
					_state = State.IDLE_OR_CHASE
		State.CLAW_SWIPE:
			_tick_claw_swipe(delta, tp)
		State.TAIL_SWEEP:
			_tick_tail_sweep(delta)
		State.GROUND_BREATH:
			_tick_ground_breath(delta, tp)
		State.AERIAL_METEORS:
			_tick_aerial_meteors(delta, tp)
		State.DIVE_SLAM:
			_tick_dive_slam(delta)
		State.CATACLYSM_NOVA:
			_tick_cataclysm_nova(delta)

	move_and_slide()

func _tick_chase(_delta: float, tp: Node3D) -> void:
	_hover_height = 0.0
	_jaw_pivot.rotation.x = 0.0
	if tp == null:
		var back := _home - global_position
		back.y = 0.0
		if back.length() > 3.0:
			var d := back.normalized()
			velocity.x = d.x * 5.0; velocity.z = d.z * 5.0
			rotation.y = atan2(d.x, d.z)
		else:
			velocity.x = 0.0; velocity.z = 0.0
		return

	# Verifica leash na ilha
	if global_position.distance_to(_home) > leash_radius:
		var to_h := (_home - global_position)
		to_h.y = 0.0
		var dh := to_h.normalized()
		velocity.x = dh.x * 8.0; velocity.z = dh.z * 8.0
		rotation.y = atan2(dh.x, dh.z)
		return

	var to_p := tp.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 0.1:
		rotation.y = atan2(to_p.x, to_p.z)

	var spd := 6.2 if current_phase == 1 else (7.6 if current_phase == 2 else 8.8)
	if dist > 6.8:
		var d := to_p / maxf(dist, 0.01)
		velocity.x = d.x * spd
		velocity.z = d.z * spd
	else:
		velocity.x = 0.0; velocity.z = 0.0

	if _action_cd <= 0.0:
		_choose_next_attack(dist)

func _choose_next_attack(dist: float) -> void:
	_pattern_idx += 1
	_clear_telegraphs()
	if current_phase == 1:
		if dist <= 7.5 and _pattern_idx % 3 == 1:
			_state = State.CLAW_SWIPE; _state_t = 0.95; _sub_step = 0
		elif dist <= 8.5 and _pattern_idx % 3 == 2:
			_state = State.TAIL_SWEEP; _state_t = 1.25; _sub_step = 0
			_spawn_ring(global_position, 8.0, Color(1.0, 0.56, 0.16, 0.36))
		else:
			_state = State.GROUND_BREATH; _state_t = 1.85; _sub_step = 0
	elif current_phase == 2:
		match _pattern_idx % 4:
			0:
				_start_aerial_meteors()
			1:
				_state = State.GROUND_BREATH; _state_t = 1.65; _sub_step = 0
			2:
				_state = State.TAIL_SWEEP; _state_t = 1.05; _sub_step = 0
				_spawn_ring(global_position, 8.6, Color(1.0, 0.36, 0.12, 0.42))
			_:
				_state = State.CLAW_SWIPE; _state_t = 0.78; _sub_step = 0
	else:
		match _pattern_idx % 4:
			0:
				_state = State.CATACLYSM_NOVA; _state_t = 2.1; _sub_step = 0
				_spawn_ring(global_position, 7.5, Color(0.92, 0.30, 1.0, 0.44))
			1:
				_start_aerial_meteors()
			2:
				_state = State.GROUND_BREATH; _state_t = 1.55; _sub_step = 0
			_:
				_state = State.TAIL_SWEEP; _state_t = 0.92; _sub_step = 0
				_spawn_ring(global_position, 9.2, Color(1.0, 0.30, 0.72, 0.46))

func _tick_claw_swipe(delta: float, tp: Node3D) -> void:
	velocity.x = 0.0; velocity.z = 0.0
	_state_t -= delta
	if _sub_step == 0 and _state_t <= 0.40:
		_sub_step = 1
		var hit_c := global_position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 4.2
		var dmg := 58.0 if current_phase == 1 else (70.0 if current_phase == 2 else 82.0)
		_detonate_aoe(hit_c, 5.2, dmg, "fisico", "", Color(1.0, 0.80, 0.36))
	if _state_t <= 0.0:
		_action_cd = 1.25 if current_phase == 1 else 0.85
		_state = State.IDLE_OR_CHASE
		if tp != null:
			var d := tp.global_position - global_position
			rotation.y = atan2(d.x, d.z)

func _tick_tail_sweep(delta: float) -> void:
	velocity.x = 0.0; velocity.z = 0.0
	_state_t -= delta
	if _sub_step == 0 and _state_t <= 0.42:
		_sub_step = 1
		_clear_telegraphs()
		var rad := 8.0 if current_phase == 1 else (8.6 if current_phase == 2 else 9.2)
		var dmg := 64.0 if current_phase == 1 else (76.0 if current_phase == 2 else 88.0)
		_detonate_aoe(global_position, rad, dmg, "fisico", "atordoado", Color(1.0, 0.54, 0.16))
	if _state_t <= 0.0:
		_action_cd = 1.4 if current_phase == 1 else 0.95
		_state = State.IDLE_OR_CHASE

func _tick_ground_breath(delta: float, tp: Node3D) -> void:
	velocity.x = 0.0; velocity.z = 0.0
	_jaw_pivot.rotation.x = 0.62
	_state_t -= delta
	if _sub_step == 0 and _state_t <= 1.15:
		_sub_step = 1
		var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		for s in range(1, 5):
			var bp := global_position + fwd * (float(s) * 3.4)
			var col := Color(1.0, 0.48, 0.14) if current_phase <= 2 else Color(0.92, 0.36, 1.0)
			var elem := "fogo" if current_phase <= 2 else "sombra"
			_detonate_aoe(bp, 3.6, 52.0 + float(current_phase) * 12.0, elem, "queimadura", col)
	if _state_t <= 0.0:
		_jaw_pivot.rotation.x = 0.0
		_action_cd = 1.5 if current_phase == 1 else 1.05
		_state = State.IDLE_OR_CHASE
		if tp != null:
			var d := tp.global_position - global_position
			rotation.y = atan2(d.x, d.z)

func _start_aerial_meteors() -> void:
	_state = State.AERIAL_METEORS
	_state_t = 3.2 if current_phase == 2 else 3.6
	_sub_step = 0
	_hover_height = 8.5
	velocity = Vector3.ZERO
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")

func _tick_aerial_meteors(delta: float, tp: Node3D) -> void:
	_hover_height = 8.5
	velocity.x = 0.0; velocity.z = 0.0
	_state_t -= delta
	var total_m := 3 if current_phase == 2 else 5
	var interval := 0.68 if current_phase == 2 else 0.50
	var elapsed := (3.2 if current_phase == 2 else 3.6) - _state_t
	if _sub_step < total_m and elapsed >= 0.45 + float(_sub_step) * interval:
		var target_pos := tp.global_position if tp != null else _home
		var spread := Vector3(_rng.randf_range(-3.2, 3.2), 0.0, _rng.randf_range(-3.2, 3.2))
		var land := target_pos + spread
		if world_map != null:
			land.y = world_map.get_height(land.x, land.z)
		var kinds := [
			{"elem": "fogo", "st": "queimadura", "col": Color(1.0, 0.42, 0.12)},
			{"elem": "gelo", "st": "congelado",  "col": Color(0.36, 0.90, 1.0)},
			{"elem": "raio", "st": "choque",     "col": Color(1.0, 0.92, 0.30)},
		]
		var kd: Dictionary = kinds[_sub_step % kinds.size()]
		_launch_meteor(global_position + Vector3(0.0, 10.5, 0.0), land, String(kd["elem"]), String(kd["st"]), kd["col"] as Color)
		_sub_step += 1

	if _state_t <= 0.0:
		# Inicia Mergulho Devastador (Dive Slam) sobre a arena!
		_state = State.DIVE_SLAM
		_state_t = 1.05
		_sub_step = 0
		_dive_target = tp.global_position if tp != null else _home
		if world_map != null:
			_dive_target.y = world_map.get_height(_dive_target.x, _dive_target.z)
		_spawn_ring(_dive_target, 9.0, Color(1.0, 0.32, 0.16, 0.45))

func _tick_dive_slam(delta: float) -> void:
	_state_t -= delta
	var u := clampf(1.0 - _state_t / 1.05, 0.0, 1.0)
	_hover_height = lerpf(8.5, 0.0, u * u)
	var diff := _dive_target - global_position
	diff.y = 0.0
	if diff.length() > 0.6:
		var d := diff.normalized()
		velocity.x = d.x * 16.0; velocity.z = d.z * 16.0
		rotation.y = atan2(d.x, d.z)
	else:
		velocity.x = 0.0; velocity.z = 0.0

	if _sub_step == 0 and _state_t <= 0.12:
		_sub_step = 1
		_hover_height = 0.0
		_clear_telegraphs()
		_detonate_aoe(global_position, 9.0, 78.0 + float(current_phase) * 10.0, "fogo", "atordoado", Color(1.0, 0.44, 0.14))
		get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
		_shake_player_camera(0.62, 0.55)
	if _state_t <= 0.0:
		_action_cd = 1.15
		_state = State.IDLE_OR_CHASE

func _tick_cataclysm_nova(delta: float) -> void:
	velocity.x = 0.0; velocity.z = 0.0
	_state_t -= delta
	if _sub_step == 0 and _state_t <= 1.25:
		_sub_step = 1
		_clear_telegraphs()
		_detonate_aoe(global_position, 7.6, 86.0, "sombra", "choque", Color(0.92, 0.32, 1.0))
		_spawn_ring(global_position, 14.5, Color(1.0, 0.84, 0.30, 0.42))
	elif _sub_step == 1 and _state_t <= 0.35:
		_sub_step = 2
		_clear_telegraphs()
		_detonate_aoe(global_position, 14.5, 92.0, "raio", "queimadura", Color(1.0, 0.84, 0.30))
	if _state_t <= 0.0:
		_action_cd = 1.1
		_state = State.IDLE_OR_CHASE

# --- Meteoros Elementais, AoE e Telegraph ------------------------------------

func _launch_meteor(start_p: Vector3, end_p: Vector3, elem: String, st_id: String, col: Color) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.95; sm.height = 1.9; sm.radial_segments = 10; sm.rings = 6
	orb.mesh = sm
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = col.lightened(0.25)
	om.emission_enabled = true; om.emission = col; om.emission_energy_multiplier = 4.2
	orb.material_override = om
	orb.top_level = true
	orb.position = start_p
	add_child(orb)

	var ring := _spawn_ring(end_p, 4.6, Color(col.r, col.g, col.b, 0.42))
	_meteors.append({
		"orb": orb, "ring": ring, "start": start_p, "end": end_p,
		"t": 0.0, "dur": 1.15, "elem": elem, "st": st_id, "col": col,
	})

func _update_meteors(delta: float) -> void:
	var i := _meteors.size() - 1
	while i >= 0:
		var m: Dictionary = _meteors[i]
		var t := float(m["t"]) + delta
		var dur := float(m["dur"])
		var u := clampf(t / dur, 0.0, 1.0)
		var orb: Node3D = m["orb"]
		var ring: Node3D = m["ring"]
		var sp: Vector3 = m["start"] as Vector3
		var ep: Vector3 = m["end"] as Vector3
		if is_instance_valid(orb):
			var pos := sp.lerp(ep, u)
			pos.y += sin(u * PI) * 4.0
			orb.position = pos
		if u >= 1.0:
			_detonate_aoe(ep, 4.8, 66.0 + float(current_phase) * 8.0, String(m["elem"]), String(m["st"]), m["col"] as Color)
			get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
			if is_instance_valid(orb):
				orb.queue_free()
			if is_instance_valid(ring):
				ring.queue_free()
			_meteors.remove_at(i)
		else:
			m["t"] = t
		i -= 1

func _detonate_aoe(center: Vector3, radius: float, dmg: float, elem: String, st_id: String, col: Color) -> void:
	SpellVFX.glow_sprite(_vfx_root(), center + Vector3(0.0, 0.45, 0.0), "ring", Color(col.r, col.g, col.b, 0.92), radius * 0.56, 0.45, 0.2)
	SpellVFX.sparkle_burst(_vfx_root(), center + Vector3(0.0, 0.9, 0.0), col, 24, "spark")
	_shake_player_camera(0.36, 0.28)
	var tp := _find_player(radius + 10.0)
	if tp == null:
		return
	var dp := tp.global_position - center
	if Vector2(dp.x, dp.z).length() <= radius and absf(dp.y) <= 4.8:
		var pf := _resolve_player_fighter(tp)
		if pf == null or pf.dead:
			return
		var dir := (tp.global_position - center)
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var sts: Array = []
		if st_id != "":
			sts.append({"id": st_id, "duracao": 3.0 if st_id != "atordoado" else 1.2, "chance": 0.78})
		pf.receive_hit({
			"dano": dmg,
			"postura": dmg * 1.3,
			"elemento": elem,
			"critico": false,
			"status": sts,
			"origem": "ancient_dragon",
		}, self, tp.global_position + Vector3(0.0, 1.15, 0.0), dir)

func _spawn_ring(center: Vector3, radius: float, col: Color) -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	var y0 := world_map.get_height(center.x, center.z) if world_map != null else center.y
	root.position = Vector3(center.x, y0 + 0.16, center.z)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius; cyl.bottom_radius = radius; cyl.height = 0.08; cyl.radial_segments = 28
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.emission_enabled = true; mat.emission = Color(col.r, col.g, col.b); mat.emission_energy_multiplier = 2.4
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	add_child(root)
	_telegraphs.append(root)
	return root

func _clear_telegraphs() -> void:
	for n in _telegraphs:
		if is_instance_valid(n):
			n.queue_free()
	_telegraphs.clear()

# --- Morte, Recompensa Lendária e Respawn ------------------------------------

func _on_died() -> void:
	_respawn_timer = respawn_time
	_hover_height = 0.0
	velocity = Vector3.ZERO
	_state = State.IDLE_OR_CHASE
	_clear_telegraphs()
	_update_label()
	if _orbit_root != null:
		_orbit_root.visible = false
	if _core_light != null:
		_core_light.light_energy = 0.0
	SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 3.0, 0.0), Color(1.0, 0.88, 0.34), 40, "star")
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_slam")
	_shake_player_camera(0.65, 0.65)
	if _root_pivot != null:
		var tw := create_tween()
		tw.tween_property(_root_pivot, "rotation:x", -PI * 0.42, 0.85)
		tw.parallel().tween_property(_root_pivot, "position:y", -0.8, 0.85)

	var loot_text := ""
	var world := get_tree().current_scene
	if world != null and world.get("player_profile") != null:
		var pprof: PlayerProfile = world.get("player_profile")
		var lvls := pprof.add_xp(xp_reward)
		pprof.add_gold(gold_reward)
		pprof.add_material("cristal", 5)
		if not pprof.defeated_bosses.has("ancient_dragon"):
			pprof.defeated_bosses.append("ancient_dragon")
			loot_text += "  ·  🐉 Troféu Lendário do Dragão na Casa!"
		if pprof.active_title == "":
			pprof.active_title = "Matador do Dragão Ancestral"
		for rid in ["humano", "elfo", "anao", "orc", "sombrio", "draconiano"]:
			get_tree().call_group("reputation_sys", "grant_reputation", rid, 200, "")
		var drop := RewardService.grant("sub_chefe", pprof, _rng)
		var granted: Array = drop.get("concedidos", [])
		if not granted.is_empty():
			var names: PackedStringArray = []
			for g in granted:
				names.append(String((g as Dictionary).get("item", "")))
			loot_text += "  ·  Relíquia: " + ", ".join(names)
		if lvls > 0:
			loot_text += "  ·  SUBIU PARA NV. %d!" % pprof.level
		if world.has_method("_show_toast"):
			world.call("_show_toast", "🐉 DRAGÃO ANCESTRAL DERROTADO! +%d XP · +%d Ouro · +5 Cristal · +200 Rep em TODOS os Reinos!%s" % [
				xp_reward, gold_reward, loot_text])
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home + Vector3(0.0, 0.4, 0.0)
	velocity = Vector3.ZERO
	_hover_height = 0.0
	current_phase = 1
	boss_title = "Chefe Final · Fase I · Guardião da Convergência"
	_state = State.IDLE_OR_CHASE
	_action_cd = 1.2
	_pattern_idx = 0
	fighter.dead = false
	fighter.health = fighter.max_health
	fighter.posture = fighter.max_posture
	if fighter.hurtbox_rig != null:
		for c in fighter.hurtbox_rig.get_children():
			if c is Hurtbox:
				(c as Hurtbox).active = true
	if _root_pivot != null:
		_root_pivot.rotation = Vector3.ZERO
		_root_pivot.position = Vector3.ZERO
	_core_mat.albedo_color = Color(0.45, 0.94, 1.0)
	_core_mat.emission = Color(0.38, 0.88, 1.0)
	_core_mat.emission_energy_multiplier = 3.2
	_core_light.light_color = Color(0.45, 0.92, 1.0)
	_core_light.light_energy = 3.2
	_orbit_root.visible = false
	_update_label()

# --- Utilitários -------------------------------------------------------------

func _find_player(custom_r: float = -1.0) -> Node3D:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or not is_instance_valid(p) or bool(p.get("in_interior")):
		return null
	var pf := _resolve_player_fighter(p)
	if pf != null and pf.dead:
		return null
	var lim := custom_r if custom_r > 0.0 else (maxf(aggro_radius * 1.5, 50.0) if _provoked_timer > 0.0 else aggro_radius)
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

func _vfx_root() -> Node3D:
	var scene := get_tree().current_scene
	return (scene as Node3D) if scene is Node3D else self

func _shake_player_camera(intensity: float, duration: float) -> void:
	var p := get_tree().get_first_node_in_group("player")
	if p != null and p.has_method("trigger_camera_shake"):
		p.call("trigger_camera_shake", intensity, duration)

func _mat(col: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = met
	return m

func _box(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, rt: float, rb: float, h: float, segs: int, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
