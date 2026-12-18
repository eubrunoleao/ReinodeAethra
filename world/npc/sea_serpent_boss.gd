class_name SeaSerpentBoss
extends Node3D
## Chefe Marinho de 2 Fases — Leviatã dos Mares (Serpente Marinha do Oceano Oeste):
## - Patrulha em figura-8 nas águas profundas entre o Cabo Oeste, a Ilha do Naufrágio e o Atol de Cristal.
## - Corpo articulado de 8 segmentos serpenteando pelas ondas com cristas bioluminescentes,
##   cabeça com chifres marinhos, mandíbula articulada e barbatana caudal!
## - Combate jogável direto do Barco à Vela ([B]) ou nadando/costa:
##   • Fase I  (100%–55% · Terror das Correntes): Investida das Ondas + Jato Hidro-Abissal (3 projéteis)
##   • Fase II (< 55%   · Fúria do Abismo): Bioluminescência violeta, Redemoinho Leviatã (12 m) e Chuva de 4 Gêiseres!
## - Recompensa: +680 XP, +520 Ouro, +4 Peixe Raro, +4 Cristal, Drop Raro/Épico, +150 Rep (Humano + Elfo)
##   e o 8º Troféu (Presa do Leviatã Marinho) para a Parede de Troféus da Casa!

signal defeated(monster_name: String, xp_reward: int, loot_summary: String)
signal phase_changed(new_phase: int)

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const PHASE2_HP_RATIO := 0.55

enum State {
	PATROL_OR_CHASE,
	PHASE_TRANSITION,
	WAVE_LUNGE,
	HYDRO_BOLTS,
	WHIRLPOOL,
	GEYSER_RAIN,
}

@export var display_name := "Leviatã dos Mares"
@export var boss_title := "Chefe Marinho · Fase I · Terror das Correntes"
@export var monster_level := 28
@export var xp_reward := 680
@export var gold_reward := 520
@export var aggro_radius := 64.0
@export var leash_radius := 210.0
@export var respawn_time := 210.0
@export var is_boss_tier := true

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile
var current_phase := 1

var _home := Vector3.ZERO
var _state := State.PATROL_OR_CHASE
var _state_t := 0.0
var _sub_step := 0
var _action_cd := 1.4
var _pattern_idx := 0
var _provoked_timer := 0.0
var _respawn_timer := 0.0
var _hit_flash := 0.0
var _swim_t := 0.0
var _patrol_t := 0.0
var _lunge_dir := Vector3.FORWARD
var _rng := RandomNumberGenerator.new()

var _root_pivot: Node3D
var _head_pivot: Node3D
var _jaw_pivot: Node3D
var _segments: Array[Node3D] = []
var _glow_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _label: Label3D
var _telegraphs: Array[Node3D] = []
var _projectiles: Array[Dictionary] = []

func setup_serpent(p_map: WorldMap, p_home: Vector3, p_level: int = 28) -> void:
	world_map = p_map
	_home = Vector3(p_home.x, 0.0, p_home.z)
	position = _home
	monster_level = maxi(p_level, 20)
	is_boss_tier = true

func _ready() -> void:
	_rng.randomize()
	if _home == Vector3.ZERO:
		_home = Vector3(global_position.x, 0.0, global_position.z)
	name = "Leviata_dos_Mares"
	add_to_group("monster")
	add_to_group("world_monster")
	add_to_group("boss_monster")
	add_to_group("combat_target")

	_build_visual()
	_build_label()
	_build_combat()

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

# --- Modelo 3D Serpenteante de 8 Segmentos -----------------------------------

func _build_visual() -> void:
	_root_pivot = Node3D.new()
	_root_pivot.name = "SerpentPivot"
	add_child(_root_pivot)

	var mat_scale := _mat(Color("#123648"), 0.36, 0.35)
	var mat_belly := _mat(Color("#2a6a7c"), 0.50, 0.15)
	var mat_fin := StandardMaterial3D.new()
	mat_fin.albedo_color = Color(0.18, 0.88, 0.92, 0.78)
	mat_fin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_fin.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_fin.emission_enabled = true; mat_fin.emission = Color(0.16, 0.82, 0.92); mat_fin.emission_energy_multiplier = 1.6

	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(0.32, 0.98, 1.0)
	_glow_mat.emission_enabled = true; _glow_mat.emission = Color(0.24, 0.96, 1.0)
	_glow_mat.emission_energy_multiplier = 3.4; _glow_mat.roughness = 0.18

	# Pescoço erguido + Cabeça dracônica marinha
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 4.2, 2.2)
	_root_pivot.add_child(_head_pivot)

	_cyl(_head_pivot, 0.95, 1.35, 4.8, 10, mat_scale, Vector3(0.0, -2.0, -0.6), Vector3(0.30, 0.0, 0.0))
	_box(_head_pivot, Vector3(2.1, 1.45, 2.8), mat_scale, Vector3(0.0, 0.65, 1.0))
	_box(_head_pivot, Vector3(1.5, 0.65, 1.8), mat_scale, Vector3(0.0, 0.65, 2.6))

	_jaw_pivot = Node3D.new()
	_jaw_pivot.position = Vector3(0.0, 0.15, 0.8)
	_head_pivot.add_child(_jaw_pivot)
	_box(_jaw_pivot, Vector3(1.4, 0.42, 2.4), mat_belly, Vector3(0.0, -0.15, 1.2))

	# Olhos bioluminescentes + cristas laterais de barbatanas + chifres
	for sx in [-1.0, 1.0]:
		_box(_head_pivot, Vector3(0.32, 0.28, 0.42), _glow_mat, Vector3(sx * 0.95, 0.95, 1.75))
		_box(_head_pivot, Vector3(0.14, 1.5, 2.2), mat_fin, Vector3(sx * 1.45, 0.75, 0.25), Vector3(0.0, sx * 0.35, sx * 0.45))

	# 7 Segmentos articulados do corpo ondulando pela superfície do mar
	_segments.clear()
	for i in 7:
		var seg := Node3D.new()
		var t := float(i) / 6.0
		var rad := lerpf(1.45, 0.45, t)
		seg.position = Vector3(0.0, 0.35, -float(i) * 2.5)
		_root_pivot.add_child(seg)
		_cyl(seg, rad, rad * 1.05, 2.6, 10, mat_scale, Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0))
		_box(seg, Vector3(0.18, rad * 1.25, 1.8), mat_fin, Vector3(0.0, rad * 0.95, 0.0))
		if i % 2 == 0:
			_box(seg, Vector3(rad * 1.6, 0.28, 0.45), _glow_mat, Vector3(0.0, 0.1, 0.0))
		_segments.append(seg)

	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(0.28, 0.94, 1.0)
	_core_light.light_energy = 3.4; _core_light.omni_range = 28.0
	_core_light.shadow_enabled = false; _core_light.position = Vector3(0.0, 4.8, 3.0)
	_root_pivot.add_child(_core_light)

func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.013; _label.font_size = 32; _label.outline_size = 7
	_label.position = Vector3(0.0, 8.2, 1.5); _label.visibility_range_end = 130.0
	add_child(_label)

func _build_combat() -> void:
	profile = PlayerProfile.new()
	profile.setup("elfo", "masculino", display_name)
	profile.set_level(monster_level)
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.base_health = 1850.0
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))

	if fighter.hurtbox_rig != null:
		for ch in fighter.hurtbox_rig.get_children():
			ch.queue_free()
		# Hurtboxes amplas na altura da superfície da água para acertar fácil do Barco!
		_add_hb("corpo", 1.00, Vector3(4.8, 5.2, 8.5), Vector3(0.0, 2.2, -1.5))
		_add_hb("cabeca", 1.45, Vector3(3.2, 3.2, 3.8), Vector3(0.0, 4.8, 2.8))

	fighter.damage_taken.connect(_on_damage_taken)
	fighter.health_changed.connect(_on_health_changed)
	fighter.died.connect(_on_died)
	_update_label()

func _add_hb(part: String, mult: float, sz: Vector3, pos: Vector3) -> void:
	var hb := Hurtbox.new()
	hb.name = "Hurtbox_Serpent_" + part
	hb.setup(self, part, mult, 2)
	var sh := CollisionShape3D.new()
	var bx := BoxShape3D.new(); bx.size = sz
	sh.shape = bx; sh.position = pos
	hb.add_child(sh)
	fighter.hurtbox_rig.add_child(hb)

func _update_label() -> void:
	if _label == null or fighter == null:
		return
	if fighter.dead:
		_label.visible = false
		return
	_label.visible = true
	var ptag := "FASE II · ABISMO" if current_phase >= 2 else "FASE I"
	var col := Color(0.84, 0.44, 1.0) if current_phase >= 2 else Color(0.38, 0.98, 1.0)
	_label.modulate = col
	_label.text = "🌊 %s (Nv.%d · %s)\n%.0f / %.0f" % [display_name, monster_level, ptag, fighter.health, fighter.max_health]

func _on_health_changed(_cur: float, _mx: float) -> void:
	_update_label()
	if current_phase == 1 and fighter != null and not fighter.dead:
		if fighter.health <= fighter.max_health * PHASE2_HP_RATIO:
			_enter_phase_two()

func _on_damage_taken(amount: float, _elem: String, _crit: bool, _blocked: bool, _dodged: bool, _part: String) -> void:
	if amount > 0.0:
		_hit_flash = 0.16
		_provoked_timer = maxf(_provoked_timer, 35.0)
	_update_label()

func _enter_phase_two() -> void:
	current_phase = 2
	boss_title = "Chefe Marinho · Fase II · Fúria do Abismo"
	_clear_telegraphs()
	_state = State.PHASE_TRANSITION
	_state_t = 1.8
	_sub_step = 0
	phase_changed.emit(2)
	var c2 := Color(0.76, 0.34, 1.0)
	_glow_mat.albedo_color = c2.lightened(0.25)
	_glow_mat.emission = c2; _glow_mat.emission_energy_multiplier = 4.6
	_core_light.light_color = c2; _core_light.light_energy = 4.6
	_update_label()
	get_tree().call_group("combat_music_listener", "play_combat_sfx", "golem_roar")
	_shake_player_camera(0.45, 0.50)
	SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 3.2, 0.0), c2, 32, "star")
	var world := get_tree().current_scene
	if world != null and world.has_method("_show_toast"):
		world.call("_show_toast", "🌊 LEVIATÃ DOS MARES: FASE II — Fúria do Abismo!")

# --- Loop Principal, Natação Sinuosa e Ataques Aquáticos ---------------------

func _physics_process(delta: float) -> void:
	_update_projectiles(delta)
	if fighter == null:
		return
	if fighter.dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_swim_t += delta
	_action_cd = maxf(_action_cd - delta, 0.0)
	if _provoked_timer > 0.0:
		_provoked_timer = maxf(_provoked_timer - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)

	# Ondulação sinuosa real dos 7 segmentos da serpente pelas ondas!
	var wave_spd := 4.4 if current_phase >= 2 else 3.2
	for i in _segments.size():
		var seg := _segments[i]
		var ph := _swim_t * wave_spd - float(i) * 0.72
		seg.position.x = sin(ph) * (0.65 + float(i) * 0.14)
		seg.position.y = 0.25 + cos(ph * 1.15) * 0.75
		seg.rotation.y = cos(ph) * 0.22
	if _head_pivot != null:
		_head_pivot.position.y = 4.1 + sin(_swim_t * 2.4) * 0.45

	var tp := _find_player()
	match _state:
		State.PATROL_OR_CHASE:
			_tick_patrol_or_chase(delta, tp)
		State.PHASE_TRANSITION:
			_state_t -= delta
			_jaw_pivot.rotation.x = 0.55
			if _state_t <= 0.0:
				_jaw_pivot.rotation.x = 0.0
				_state = State.WHIRLPOOL; _state_t = 1.65; _sub_step = 0
				_spawn_ring(global_position, 13.0, Color(0.76, 0.34, 1.0, 0.42))
		State.WAVE_LUNGE:
			_tick_wave_lunge(delta)
		State.HYDRO_BOLTS:
			_tick_hydro_bolts(delta, tp)
		State.WHIRLPOOL:
			_tick_whirlpool(delta)
		State.GEYSER_RAIN:
			_tick_geyser_rain(delta, tp)

func _tick_patrol_or_chase(delta: float, tp: Node3D) -> void:
	_jaw_pivot.rotation.x = 0.0
	if tp == null:
		# Patrulha em figura-8 majestosa em alto-mar!
		_patrol_t += delta * 0.14
		var target_p := _home + Vector3(sin(_patrol_t) * 115.0, 0.0, sin(_patrol_t * 2.0) * 65.0)
		var diff := target_p - global_position
		diff.y = 0.0
		if diff.length() > 1.0:
			var d := diff.normalized()
			global_position += d * (10.5 * delta)
			global_position.y = 0.0
			rotation.y = atan2(d.x, d.z)
		return

	var to_p := tp.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 0.2:
		rotation.y = atan2(to_p.x, to_p.z)

	# Evita subir em terra firme — permanece em águas profundas
	var spd := 11.5 if current_phase == 1 else 14.5
	if dist > 11.5 and global_position.distance_to(_home) < leash_radius:
		var step_pos := global_position + (to_p / maxf(dist, 0.01)) * (spd * delta)
		if world_map == null or world_map.get_height(step_pos.x, step_pos.z) < 0.2:
			global_position = Vector3(step_pos.x, 0.0, step_pos.z)

	if _action_cd <= 0.0:
		_pattern_idx += 1
		_clear_telegraphs()
		if current_phase == 1:
			if dist <= 18.0 and _pattern_idx % 2 == 1:
				_state = State.WAVE_LUNGE; _state_t = 1.15; _sub_step = 0
				_lunge_dir = to_p.normalized() if dist > 0.1 else Vector3.FORWARD
			else:
				_state = State.HYDRO_BOLTS; _state_t = 1.9; _sub_step = 0
		else:
			match _pattern_idx % 3:
				0:
					_state = State.WHIRLPOOL; _state_t = 1.5; _sub_step = 0
					_spawn_ring(global_position, 13.5, Color(0.76, 0.34, 1.0, 0.44))
				1:
					_state = State.GEYSER_RAIN; _state_t = 2.6; _sub_step = 0
				_:
					_state = State.HYDRO_BOLTS; _state_t = 1.6; _sub_step = 0

func _tick_wave_lunge(delta: float) -> void:
	_state_t -= delta
	_jaw_pivot.rotation.x = 0.50
	if _state_t < 0.72 and _state_t > 0.18:
		var nxt := global_position + _lunge_dir * (22.0 * delta)
		if world_map == null or world_map.get_height(nxt.x, nxt.z) < 0.2:
			global_position = Vector3(nxt.x, 0.0, nxt.z)
	if _sub_step == 0 and _state_t <= 0.24:
		_sub_step = 1
		_detonate_aoe(global_position + _lunge_dir * 3.5, 6.8, 56.0, "gelo", "congelado", Color(0.32, 0.96, 1.0))
	if _state_t <= 0.0:
		_jaw_pivot.rotation.x = 0.0
		_action_cd = 1.5
		_state = State.PATROL_OR_CHASE

func _tick_hydro_bolts(delta: float, tp: Node3D) -> void:
	_state_t -= delta
	_jaw_pivot.rotation.x = 0.58
	var total := 3
	var elapsed := (1.9 if current_phase == 1 else 1.6) - _state_t
	if _sub_step < total and elapsed >= 0.35 + float(_sub_step) * 0.42:
		var target_p := tp.global_position if tp != null else (global_position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 18.0)
		var land := Vector3(target_p.x + _rng.randf_range(-2.2, 2.2), 0.1, target_p.z + _rng.randf_range(-2.2, 2.2))
		var col := Color(0.76, 0.36, 1.0) if current_phase >= 2 else Color(0.32, 0.96, 1.0)
		_launch_bolt(global_position + Vector3(0.0, 5.2, 0.0), land, col)
		_sub_step += 1
	if _state_t <= 0.0:
		_jaw_pivot.rotation.x = 0.0
		_action_cd = 1.6 if current_phase == 1 else 1.15
		_state = State.PATROL_OR_CHASE

func _tick_whirlpool(delta: float) -> void:
	_state_t -= delta
	rotation.y += delta * 5.2
	if _sub_step == 0 and _state_t <= 0.35:
		_sub_step = 1
		_clear_telegraphs()
		_detonate_aoe(global_position, 13.5, 74.0, "gelo", "congelado", Color(0.76, 0.36, 1.0))
	if _state_t <= 0.0:
		_action_cd = 1.35
		_state = State.PATROL_OR_CHASE

func _tick_geyser_rain(delta: float, tp: Node3D) -> void:
	_state_t -= delta
	var elapsed := 2.6 - _state_t
	if _sub_step < 4 and elapsed >= 0.35 + float(_sub_step) * 0.50:
		var base_p := tp.global_position if tp != null else global_position
		var gp := Vector3(base_p.x + _rng.randf_range(-4.5, 4.5), 0.1, base_p.z + _rng.randf_range(-4.5, 4.5))
		_launch_bolt(gp + Vector3(0.0, -5.0, 0.0), gp, Color(0.42, 0.96, 1.0))
		_sub_step += 1
	if _state_t <= 0.0:
		_action_cd = 1.35
		_state = State.PATROL_OR_CHASE

func _launch_bolt(sp: Vector3, ep: Vector3, col: Color) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.9; sm.height = 1.8; sm.radial_segments = 8; sm.rings = 5
	orb.mesh = sm
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = col.lightened(0.25)
	om.emission_enabled = true; om.emission = col; om.emission_energy_multiplier = 3.8
	orb.material_override = om; orb.top_level = true; orb.position = sp
	add_child(orb)
	var ring := _spawn_ring(ep, 4.4, Color(col.r, col.g, col.b, 0.42))
	_projectiles.append({"orb": orb, "ring": ring, "sp": sp, "ep": ep, "t": 0.0, "dur": 1.05, "col": col})

func _update_projectiles(delta: float) -> void:
	var i := _projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = _projectiles[i]
		var t := float(p["t"]) + delta
		var u := clampf(t / float(p["dur"]), 0.0, 1.0)
		var orb: Node3D = p["orb"]
		var ring: Node3D = p["ring"]
		var sp: Vector3 = p["sp"] as Vector3
		var ep: Vector3 = p["ep"] as Vector3
		if is_instance_valid(orb):
			var pos := sp.lerp(ep, u)
			pos.y += sin(u * PI) * 4.5
			orb.position = pos
		if u >= 1.0:
			_detonate_aoe(ep, 4.6, 54.0 + float(current_phase) * 10.0, "gelo", "congelado", p["col"] as Color)
			if is_instance_valid(orb): orb.queue_free()
			if is_instance_valid(ring): ring.queue_free()
			_projectiles.remove_at(i)
		else:
			p["t"] = t
		i -= 1

func _detonate_aoe(center: Vector3, radius: float, dmg: float, elem: String, st_id: String, col: Color) -> void:
	SpellVFX.glow_sprite(_vfx_root(), center + Vector3(0.0, 0.8, 0.0), "ring", Color(col.r, col.g, col.b, 0.90), radius * 0.55, 0.45, 0.2)
	SpellVFX.sparkle_burst(_vfx_root(), center + Vector3(0.0, 1.2, 0.0), col, 22, "spark")
	_shake_player_camera(0.32, 0.25)
	var tp := _find_player(radius + 14.0)
	if tp == null:
		return
	var dp := tp.global_position - center
	if Vector2(dp.x, dp.z).length() <= radius and absf(dp.y) <= 5.5:
		var pf := _resolve_player_fighter(tp)
		if pf == null or pf.dead:
			return
		var dir := Vector3(dp.x, 0.0, dp.z)
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var sts: Array = []
		if st_id != "":
			sts.append({"id": st_id, "duracao": 2.6, "chance": 0.72})
		pf.receive_hit({
			"dano": dmg, "postura": dmg * 1.1, "elemento": elem, "critico": false,
			"status": sts, "origem": "sea_serpent",
		}, self, tp.global_position + Vector3(0.0, 1.1, 0.0), dir)

func _spawn_ring(center: Vector3, radius: float, col: Color) -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	root.position = Vector3(center.x, 0.20, center.z)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius; cyl.bottom_radius = radius; cyl.height = 0.08; cyl.radial_segments = 24
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col; mat.emission_enabled = true; mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = 2.4
	mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	add_child(root)
	_telegraphs.append(root)
	return root

func _clear_telegraphs() -> void:
	for n in _telegraphs:
		if is_instance_valid(n): n.queue_free()
	_telegraphs.clear()

# --- Morte & Respawn ---------------------------------------------------------

func _on_died() -> void:
	_respawn_timer = respawn_time
	_state = State.PATROL_OR_CHASE
	_clear_telegraphs()
	_update_label()
	if _core_light != null:
		_core_light.light_energy = 0.0
	SpellVFX.sparkle_burst(_vfx_root(), global_position + Vector3(0.0, 2.5, 0.0), Color(0.32, 0.98, 1.0), 34, "star")
	if _root_pivot != null:
		var tw := create_tween()
		tw.tween_property(_root_pivot, "position:y", -6.5, 1.1)

	var loot_text := ""
	var world := get_tree().current_scene
	if world != null and world.get("player_profile") != null:
		var pprof: PlayerProfile = world.get("player_profile")
		var lvls := pprof.add_xp(xp_reward)
		pprof.add_gold(gold_reward)
		pprof.add_material("peixe_raro", 4)
		pprof.add_material("cristal", 4)
		if not pprof.defeated_bosses.has("sea_serpent"):
			pprof.defeated_bosses.append("sea_serpent")
			loot_text += "  ·  🌊 Troféu do Leviatã na Casa!"
		get_tree().call_group("reputation_sys", "grant_reputation", "humano", 150, "Leviatã dos Mares")
		get_tree().call_group("reputation_sys", "grant_reputation", "elfo", 150, "Leviatã dos Mares")
		var drop := RewardService.grant("sub_chefe", pprof, _rng)
		var granted: Array = drop.get("concedidos", [])
		if not granted.is_empty():
			var names: PackedStringArray = []
			for g in granted:
				names.append(String((g as Dictionary).get("item", "")))
			loot_text += "  ·  Drop: " + ", ".join(names)
		if lvls > 0:
			loot_text += "  ·  SUBIU PARA NV. %d!" % pprof.level
		if world.has_method("_show_toast"):
			world.call("_show_toast", "🌊 LEVIATÃ DOS MARES DERROTADO! +%d XP · +%d Ouro · +4 Peixe Raro · +4 Cristal%s" % [
				xp_reward, gold_reward, loot_text])
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home
	current_phase = 1
	boss_title = "Chefe Marinho · Fase I · Terror das Correntes"
	_state = State.PATROL_OR_CHASE
	_action_cd = 1.4
	fighter.dead = false
	fighter.health = fighter.max_health
	fighter.posture = fighter.max_posture
	if fighter.hurtbox_rig != null:
		for c in fighter.hurtbox_rig.get_children():
			if c is Hurtbox:
				(c as Hurtbox).active = true
	if _root_pivot != null:
		_root_pivot.position = Vector3.ZERO
	_glow_mat.albedo_color = Color(0.32, 0.98, 1.0)
	_glow_mat.emission = Color(0.24, 0.96, 1.0); _glow_mat.emission_energy_multiplier = 3.4
	_core_light.light_color = Color(0.28, 0.94, 1.0); _core_light.light_energy = 3.4
	_update_label()

func _find_player(custom_r: float = -1.0) -> Node3D:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or not is_instance_valid(p) or bool(p.get("in_interior")):
		return null
	var pf := _resolve_player_fighter(p)
	if pf != null and pf.dead:
		return null
	var lim := custom_r if custom_r > 0.0 else (maxf(aggro_radius * 1.4, 85.0) if _provoked_timer > 0.0 else aggro_radius)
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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, rt: float, rb: float, h: float, segs: int, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
