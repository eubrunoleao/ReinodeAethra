class_name Wanderer
extends CharacterBody3D
## NPC de mundo vivo:
## - Rotina Dia/Noite: de dia circula por praças/mercados; à noite acende lanterna
##   e recolhe-se perto da taverna/casas; guardas acendem tochas e fazem ronda noturna.
## - Reação ao Clima: durante chuva/tempestade, moradores apressam o passo para abrigo.
## - Balões de fala contextuais: reagem ao clima, horário, reputação no reino, casa
##   construída e feitos contra Sub-Chefes e o Dragão Ancestral!

@export var home: Vector3 = Vector3.ZERO
@export var wander_radius: float = 12.0
@export var walk_speed: float = 1.8
@export var race_id: StringName = &"humano"
@export var is_guard: bool = false
@export var guard_facing: float = 0.0
## Correção de orientação do modelo (glTF exporta olhando +Z; Godot usa -Z).
@export var model_yaw_offset := PI

const IDLES := [
	"UAL1/Idle", "UAL2/Idle_FoldArms", "UAL1/Idle_Talking",
	"UAL2/Idle_Lantern", "UAL1/Sitting_Idle",
]
const GUARD_IDLES := [
	"UAL1/Idle", "UAL2/Idle_FoldArms", "UAL2/Idle_Lantern",
]

var _target: Vector3
var _anim: AnimationPlayer
var _idle_time := 0.0
var _idle_anim := "UAL1/Idle"
var _stuck_time := 0.0
var _night_mode := false
var _rain_mode := false
var _routine_check := 0.0
var _lantern_node: Node3D
var _lantern_light: OmniLight3D
var _guard_patrol_dir := 1.0
var _guard_patrolling := false
var _speech_lbl: Label3D
var _speech_timer := 0.0
var _speech_cd := 4.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	home = global_position
	_target = home
	walk_speed = _rng.randf_range(1.45, 2.25)
	_speech_cd = _rng.randf_range(3.0, 9.0)
	_anim = _find_anim(self)
	if _anim and _anim.has_animation("UAL1/Idle"):
		_anim.play("UAL1/Idle")
	add_to_group("npc")
	if is_guard:
		rotation.y = guard_facing
		_pick_guard_idle()
	else:
		_pick_target()

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null

func _pick_guard_idle() -> void:
	_guard_patrolling = false
	_idle_time = _rng.randf_range(3.5, 7.5)
	if _night_mode:
		_idle_anim = "UAL2/Idle_Lantern"
	else:
		_idle_anim = GUARD_IDLES[_rng.randi() % GUARD_IDLES.size()]

func _pick_guard_patrol() -> void:
	_guard_patrolling = true
	_guard_patrol_dir = -_guard_patrol_dir
	var side := Vector3(cos(guard_facing), 0.0, -sin(guard_facing))
	_target = home + side * (_guard_patrol_dir * _rng.randf_range(2.6, 4.6))
	_idle_time = 0.0
	_stuck_time = 0.0

func _pick_target() -> void:
	var a := _rng.randf() * TAU
	var eff_rad := wander_radius
	if _rain_mode:
		eff_rad = minf(wander_radius * 0.24, 2.6)
	elif _night_mode:
		eff_rad = wander_radius * 0.48
	var r := sqrt(_rng.randf()) * eff_rad
	_target = home + Vector3(cos(a) * r, 0.0, sin(a) * r)
	if _rain_mode:
		_idle_time = _rng.randf_range(3.5, 8.0)
		_idle_anim = "UAL2/Idle_FoldArms"
	elif _night_mode:
		_idle_time = _rng.randf_range(2.6, 6.8)
		_idle_anim = "UAL2/Idle_Lantern" if _rng.randf() < 0.72 else "UAL1/Sitting_Idle"
	else:
		_idle_time = _rng.randf_range(1.4, 4.8)
		_idle_anim = IDLES[_rng.randi() % IDLES.size()]
		if _idle_time > 3.6:
			_idle_anim = "UAL1/Sitting_Idle"
	_stuck_time = 0.0

func _sync_world_routine(delta: float) -> void:
	_routine_check -= delta
	if _routine_check > 0.0:
		return
	_routine_check = 1.0
	var want_night := WorldAtmosphere.global_night_factor > 0.35
	var want_rain := WorldAtmosphere.global_is_raining

	if want_night != _night_mode:
		_night_mode = want_night
		if _night_mode:
			_ensure_hand_lantern()
			if _lantern_node != null:
				_lantern_node.visible = true
			if is_guard:
				_idle_anim = "UAL2/Idle_Lantern"
		else:
			if _lantern_node != null:
				_lantern_node.visible = false
			if is_guard:
				_guard_patrolling = false

	if want_rain != _rain_mode:
		_rain_mode = want_rain
		if not is_guard and _rain_mode:
			# Moradores correm imediatamente para abrigo próximo à casa/praça coberta!
			_idle_time = 0.0
			var a := _rng.randf() * TAU
			_target = home + Vector3(cos(a) * 1.8, 0.0, sin(a) * 1.8)
			if _rng.randf() < 0.45:
				_say_bubble("Essa chuva não dá trégua! Vamos para o abrigo!")

func _ensure_hand_lantern() -> void:
	if _lantern_node != null:
		return
	_lantern_node = Node3D.new()
	_lantern_node.name = "LanternaMao"
	_lantern_node.position = Vector3(0.36, 1.12, -0.32)
	var col := Color(1.0, 0.84, 0.44)
	if race_id == &"elfo":
		col = Color(0.45, 0.96, 0.80)
	elif race_id == &"sombrio":
		col = Color(0.74, 0.42, 1.0)
	elif race_id == &"draconiano":
		col = Color(1.0, 0.48, 0.16)

	# Cabo de madeira/ferro da tocha ou lanterna
	var stick := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.025; scyl.bottom_radius = 0.022; scyl.height = 0.44; scyl.radial_segments = 6
	stick.mesh = scyl
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("#4a331c"); smat.roughness = 0.9
	stick.material_override = smat
	stick.position = Vector3(0.0, -0.14, 0.0)
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_node.add_child(stick)

	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.10 if is_guard else 0.085
	sp.height = 0.22 if is_guard else 0.17
	sp.radial_segments = 6; sp.rings = 4
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.6 if is_guard else 3.0
	orb.material_override = mat
	orb.position = Vector3(0.0, 0.10, 0.0)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_node.add_child(orb)

	if is_guard:
		_lantern_light = OmniLight3D.new()
		_lantern_light.light_color = col
		_lantern_light.light_energy = 1.45
		_lantern_light.omni_range = 10.5
		_lantern_light.shadow_enabled = false
		_lantern_light.distance_fade_enabled = true
		_lantern_light.distance_fade_begin = 48.0
		_lantern_light.distance_fade_length = 16.0
		_lantern_node.add_child(_lantern_light)
	add_child(_lantern_node)

func _update_speech(delta: float) -> void:
	if _speech_timer > 0.0:
		_speech_timer -= delta
		if _speech_timer <= 0.0 and _speech_lbl != null:
			_speech_lbl.visible = false
	if _speech_cd > 0.0:
		_speech_cd -= delta
		return
	_speech_cd = 1.4
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	var dist := global_position.distance_to(p.global_position)
	if dist > 8.2:
		return
	_speech_cd = _rng.randf_range(16.0, 26.0)
	if _rng.randf() > 0.62:
		return
	_say_bubble(_pick_contextual_line(p))

func _say_bubble(txt: String) -> void:
	if txt == "":
		return
	if _speech_lbl == null:
		_speech_lbl = Label3D.new()
		_speech_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_speech_lbl.pixel_size = 0.0058
		_speech_lbl.font_size = 24
		_speech_lbl.outline_size = 6
		_speech_lbl.modulate = Color(1.0, 0.96, 0.84) if not is_guard else Color(0.82, 0.92, 1.0)
		_speech_lbl.position = Vector3(0.0, 2.28, 0.0)
		_speech_lbl.visibility_range_end = 24.0
		add_child(_speech_lbl)
	_speech_lbl.text = "\"%s\"" % txt
	_speech_lbl.visible = true
	_speech_timer = 4.6

func _pick_contextual_line(p: Node3D) -> String:
	var pool: Array[String] = []
	var prof = p.get_meta("profile", null)
	if prof is PlayerProfile:
		var pp := prof as PlayerProfile
		if pp.defeated_bosses.has("ancient_dragon"):
			pool.append("Saudações ao Matador do Dragão Ancestral de Aethra!")
			pool.append("As tavernas inteiras cantam sua vitória na Ilha Central!")
		elif pp.defeated_bosses.size() >= 2:
			pool.append("Ouvi dizer que você derrotou vários Sub-Chefes dos reinos!")
		elif pp.defeated_bosses.has("golem"):
			pool.append("Você derrubou o Colosso de Pedra! Que feito impressionante!")
		if bool(pp.house_data.get("placed", false)):
			var st := int(pp.house_data.get("stage", 0))
			if st >= 4:
				pool.append("Sua nova casa ficou espetacular! Um verdadeiro lar em Aethra.")
			else:
				pool.append("Fiquei sabendo da sua obra! Boa sorte erguendo sua casa!")
		var rinfo := pp.reputation_rank_info(String(race_id))
		var tier := int(rinfo.get("tier", 0))
		if tier >= 3:
			pool.append("É uma honra caminhar ao lado de um %s do nosso reino!" % String(rinfo["rank"]))
		elif tier >= 2:
			pool.append("Sempre bem-vindo, Aliado! Os mercadores comentam bem de você.")

	if _rain_mode:
		if WorldAtmosphere.global_weather_id == &"tempestade":
			pool.append("Tempestade brava! Melhor procurar abrigo até passar!")
			pool.append("Ouviu esse trovão? Os céus estão furiosos hoje!")
		else:
			pool.append("Chuva boa para as colheitas, mas molha até os ossos!")
	elif _night_mode:
		if is_guard:
			pool.append("Ronda noturna tranquila. Mantenha sua tocha acesa, viajante.")
			pool.append("Os portões seguem firmes durante a noite.")
		else:
			pool.append("A noite caiu rápido... hora de passar na taverna aquecida.")
			pool.append("As lanternas deixam a praça tão acolhedora à noite.")
	else:
		var tod := WorldAtmosphere.global_time_of_day
		if tod < 0.34:
			pool.append("Bom dia! Nada como o ar fresco do amanhecer em Aethra.")
		elif tod > 0.68:
			pool.append("Belo entardecer! As caravanas já estão recolhendo carga.")
		elif is_guard:
			pool.append("Tudo calmo nos portões. Fique atento a cercos nas fronteiras!")
			pool.append("Se avistar saqueadores na estrada, a guarda agradece ajuda!")
		else:
			pool.append("Os mercadores trouxeram suprimentos novos hoje na praça.")
			pool.append("Dizem que a Forja Real agora aplica encantamentos elementais!")

	if pool.is_empty():
		return "Saudações, viajante!"
	return pool[_rng.randi() % pool.size()]

func _physics_process(delta: float) -> void:
	_sync_world_routine(delta)
	_update_speech(delta)

	if _lantern_light != null and _night_mode:
		_lantern_light.light_energy = 1.35 + sin(float(Time.get_ticks_msec()) * 0.009) * 0.16

	# Rede de segurança: se cair fora do terreno carregado, volta para casa.
	if global_position.y < -10.0 or global_position.y < home.y - 6.0:
		global_position = home + Vector3(0, 1.5, 0)
		velocity = Vector3.ZERO
		return
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	if is_guard:
		if _night_mode and _guard_patrolling:
			var to_g := _target - global_position
			to_g.y = 0.0
			_stuck_time += delta
			if to_g.length() < 0.65 or _stuck_time > 5.5:
				_pick_guard_idle()
			else:
				var gdir := to_g.normalized()
				velocity.x = gdir.x * (walk_speed * 0.78)
				velocity.z = gdir.z * (walk_speed * 0.78)
				var glook := global_position + gdir
				glook.y = global_position.y
				if glook.distance_squared_to(global_position) > 0.001:
					look_at(glook, Vector3.UP)
					rotation.y += model_yaw_offset
				if _anim and _anim.current_animation != "UAL1/Walk" and _anim.has_animation("UAL1/Walk"):
					_anim.play("UAL1/Walk")
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_idle_time -= delta
			if _idle_time <= 0.0:
				if _night_mode and _rng.randf() < 0.55:
					_pick_guard_patrol()
				else:
					_pick_guard_idle()
			if _anim and _anim.current_animation != _idle_anim and _anim.has_animation(_idle_anim):
				_anim.play(_idle_anim)
		move_and_slide()
		return

	var to := _target - global_position
	to.y = 0.0
	if _idle_time > 0.0:
		_idle_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		if _anim and _anim.current_animation != _idle_anim and _anim.has_animation(_idle_anim):
			_anim.play(_idle_anim)
	else:
		_stuck_time += delta
		if to.length() < 0.8 or _stuck_time > 9.0:
			_pick_target()
		else:
			var dir := to.normalized()
			var spd := walk_speed * (1.55 if _rain_mode else (0.85 if _night_mode else 1.0))
			velocity.x = dir.x * spd
			velocity.z = dir.z * spd
			var look := global_position + dir
			look.y = global_position.y
			if look.distance_squared_to(global_position) > 0.001:
				look_at(look, Vector3.UP)
				rotation.y += model_yaw_offset
			var move_anim := "UAL1/Run" if (_rain_mode and _anim != null and _anim.has_animation("UAL1/Run")) else "UAL1/Walk"
			if _anim and _anim.current_animation != move_anim and _anim.has_animation(move_anim):
				_anim.play(move_anim)
	move_and_slide()
