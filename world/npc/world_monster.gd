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
@export var aggro_radius := 18.0
@export var leash_radius := 36.0
@export var attack_range := 2.3
@export var move_speed := 4.4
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

var world_map: WorldMap
var fighter: Fighter
var profile: PlayerProfile

var _home: Vector3 = Vector3.ZERO
var _patrol_target: Vector3 = Vector3.ZERO
var _visual_pivot: Node3D
var _animator: MonsterAnimator
var _label: Label3D
var _attack_cd := 0.0
var _patrol_wait := 0.0
var _anim_phase := 0.0
var _hit_flash := 0.0
var _lunge_t := 0.0
var _respawn_timer := 0.0
var _rng := RandomNumberGenerator.new()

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
	attack_damage = (8.0 + float(monster_level) * 1.8) * boss_mult
	if ancient_id != "":
		aggro_radius = 24.0
		leash_radius = 48.0
		attack_range = 3.2
		respawn_time = 120.0

func _ready() -> void:
	_rng.randomize()
	_home = global_position
	_patrol_target = _home
	collision_layer = CombatLayers.ENEMY_BODY
	collision_mask = CombatLayers.WORLD | CombatLayers.PLAYER_BODY | CombatLayers.ENEMY_BODY
	name = display_name.replace(" ", "_")
	add_to_group("monster")
	add_to_group("combat_target")

	# Cápsula de colisão proporcional ao modelo (Imp ~1,68 m, Puglin ~0,93 m).
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var is_imp := species == "Imp"
	cap.radius = (0.45 if is_imp else 0.42) * visual_scale
	cap.height = (1.60 if is_imp else 1.05) * visual_scale
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	_build_visual()
	_build_label((1.95 if is_imp else 1.35) * visual_scale)
	_build_combat()
	_pick_patrol()

func _build_visual() -> void:
	_visual_pivot = Node3D.new()
	_visual_pivot.name = "Visual"
	add_child(_visual_pivot)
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
	_build_animator(model)

## Injeta as animações UAL e a arma da variante no GLB do bestiário.
func _build_animator(model: Node3D) -> void:
	var loadout := equipped_loadout()
	_animator = MonsterAnimator.new()
	_animator.name = "Animator"
	add_child(_animator)
	if not _animator.setup(model, str(loadout["arma"]), str(loadout["estilo"])):
		_animator.queue_free()
		_animator = null

## Arma e estilo da criatura (público para a HUD e os testes).
func equipped_loadout() -> Dictionary:
	if weapon_id != "":
		return {"arma": weapon_id, "estilo": monster_style if monster_style != "" else "feral"}
	var table: Array = SPECIES_LOADOUTS.get(species, [])
	if table.is_empty():
		return {"arma": "", "estilo": "feral"}
	return table[clampi(variant_index - 1, 0, table.size() - 1)]

## Animador injetado no modelo (público para os testes).
func animator() -> MonsterAnimator:
	return _animator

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
	fighter.base_health = 320.0 if ancient_id != "" else 45.0
	add_child(fighter)
	fighter.setup(profile, self, 2, PvpRules.mode("pvp_livre"))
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
		if _animator != null:
			_animator.play_hit()
	_update_label()

func _on_died() -> void:
	_respawn_timer = respawn_time
	velocity = Vector3.ZERO
	_update_label()
	if _animator != null:
		_animator.play_death()
	elif _visual_pivot != null:
		var tw := create_tween()
		tw.tween_property(_visual_pivot, "rotation:x", -PI * 0.48, 0.35)
		tw.parallel().tween_property(_visual_pivot, "position:y", -0.25, 0.35)
	_grant_player_reward()

func _grant_player_reward() -> void:
	var loot_text := ""
	var players := get_tree().get_nodes_in_group("player")
	var player_pos := global_position
	if not players.is_empty() and players[0] is Node3D:
		player_pos = (players[0] as Node3D).global_position
	if not players.is_empty():
		var world := get_tree().current_scene
		if world != null and world.get("player_profile") != null:
			var pprof: PlayerProfile = world.get("player_profile")
			var lvls := pprof.add_xp(xp_reward)
			var drop := RewardService.grant_ancient(ancient_id, pprof, _rng) if ancient_id != "" else RewardService.grant("monstro_comum", pprof, _rng)
			var granted: Array = drop.get("concedidos", [])
			if not granted.is_empty():
				var names: PackedStringArray = []
				for g in granted:
					var gd: Dictionary = g
					names.append(String(gd.get("item", "")))
				loot_text = "  ·  Drop: " + ", ".join(names)
				Sfx.play("coins", player_pos, -2.0)
			if lvls > 0:
				loot_text += "  ·  SUBIU PARA NV. %d!" % pprof.level
				Sfx.play("level_up", player_pos)
			if world.has_method("_show_toast"):
				world.call("_show_toast", "+%d XP (%s)%s" % [xp_reward, display_name, loot_text])
	defeated.emit(display_name, xp_reward, loot_text)

func _respawn() -> void:
	global_position = _home + Vector3(0.0, 0.4, 0.0)
	velocity = Vector3.ZERO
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
	if _animator != null:
		_animator.play_idle()
	_update_label()
	_pick_patrol()

func _pick_patrol() -> void:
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

	# Segurança de terreno.
	if world_map != null:
		var gh := world_map.get_height(global_position.x, global_position.z)
		if global_position.y < gh - 3.0:
			global_position.y = gh + 0.5
			velocity.y = 0.0
	if not is_on_floor():
		velocity.y -= 12.0 * delta
	else:
		velocity.y = 0.0

	var target_player := _find_nearby_player()
	var moving := false

	if target_player != null:
		var to := target_player.global_position - global_position
		to.y = 0.0
		var d := to.length()
		var home_d := Vector2(global_position.x - _home.x, global_position.z - _home.z).length()
		if home_d > leash_radius:
			# Volta ao território de origem.
			_move_toward_point(_home, move_speed * 1.1)
			moving = true
		elif d <= attack_range:
			velocity.x = 0.0
			velocity.z = 0.0
			_face_vector(to)
			if _attack_cd <= 0.0 and fighter.can_act():
				_perform_attack(target_player)
		else:
			_move_toward_point(target_player.global_position, move_speed * fighter.movement_multiplier())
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
				_move_toward_point(_patrol_target, move_speed * 0.45)
				moving = true

	move_and_slide()
	_animate_procedural(delta, moving)

func _find_nearby_player() -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	var p := players[0] as Node3D
	if p == null or not is_instance_valid(p):
		return null
	var d := p.global_position.distance_to(global_position)
	if d <= aggro_radius:
		return p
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

func _perform_attack(target_player: Node3D) -> void:
	_attack_cd = 1.65
	_lunge_t = 0.25
	if _animator != null:
		_animator.play_attack()
	Sfx.play("swing_heavy" if species == "Puglin" else "swing_light", global_position)
	var pf := target_player.get_node_or_null("Fighter") as Fighter
	if pf != null and not pf.dead:
		var dir := (target_player.global_position - global_position).normalized()
		var elem := "fogo" if species == "Imp" else "fisico"
		pf.receive_hit({
			"dano": attack_damage,
			"postura": attack_damage * 0.7,
			"elemento": elem,
			"origem": "monstro:" + species,
		}, self, target_player.global_position + Vector3(0.0, 1.0, 0.0), dir)

func _animate_procedural(delta: float, moving: bool) -> void:
	if _visual_pivot == null:
		return
	if _animator != null:
		_animator.update_movement(Vector2(velocity.x, velocity.z).length())
		return
	_anim_phase += delta * (9.0 if moving else 2.6)
	var bob := absf(sin(_anim_phase)) * 0.14 if moving else sin(_anim_phase) * 0.04
	var tilt := sin(_anim_phase) * 0.07 if moving else 0.0
	var lunge_pitch := sin((_lunge_t / 0.25) * PI) * 0.45 if _lunge_t > 0.0 else 0.0
	var recoil_pitch := -0.25 if _hit_flash > 0.0 else 0.0
	_visual_pivot.position.y = bob
	_visual_pivot.rotation.z = tilt
	_visual_pivot.rotation.x = lunge_pitch + recoil_pitch
