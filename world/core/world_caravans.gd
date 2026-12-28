class_name WorldCaravans
extends Node3D
## Caravanas mercantes e patrulhas vivas que percorrem as 8 estradas continentais de Aethra:
## - Carruagem medieval elevada de 4 rodas raiadas com molas de ferro forjado, arcos de madeira,
##   toldo de lona com friso heráldico, estandarte ao vento, carga (caixotes, barril, sacos),
##   roda reserva lateral, lanternas em gaiola balançando como pêndulo e poeira de estrada.
## - Cavalo articulado completo (tronco esculpido, 4 pernas com joelhos e cascos, pescoço/cabeça
##   com crina e cabeçada, cauda articulada, manta real e rédeas ligadas às mãos do cocheiro).
## - Tripulação real das 6 raças com animações (UAL1/UAL2):
##   * Cocheiro sentado na boleia estofada conduzindo com rédeas e balanço natural
##   * Mercador acompanhante sentado ao lado (com ritmo de animação próprio)
##   * Guarda escolta armado com alabarda marchando ao lado (e recuando atrás em pontes!)
## - Streaming leve por distância (290 m) e parada automática diante de pontes desabadas.

const LOAD_RADIUS := 290.0
const UNLOAD_RADIUS := 370.0
const TRAVELER_LOAD_RADIUS := 230.0
const TRAVELER_UNLOAD_RADIUS := 300.0
const CRATE_PATH := "res://assets/packs/medieval_village/glTF/Prop_Crate.gltf"
const WOOD_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const WOOD_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Normal.png"
const WOOD_TEX_ROUGH := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Roughness.png"
const METAL_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_MetalOrnaments_BaseColor.png"
const METAL_TEX_ROUGH := "res://assets/packs/medieval_village/glTF/T_MetalOrnaments_Roughness.png"
const BANNER_SHADER := preload("res://world/shaders/banner_wind.gdshader")

const REAR_WHEEL_R := 0.56
const FRONT_WHEEL_R := 0.44

const ROAD_THEMES := {
	"Estrada Real": {
		"nome": "Caravana Real · Asmeridios", "raca": "humano",
		"tarp": Color("#214c8c"), "trim": Color("#e0b848"), "coat": Color("#6e3e22"),
		"speed": 4.7, "count": 3, "riders": 2, "walkers": 3,
	},
	"Estrada do Sul": {
		"nome": "Comboio da Fronteira Sul", "raca": "humano",
		"tarp": Color("#945e28"), "trim": Color("#e8c868"), "coat": Color("#825232"),
		"speed": 4.6, "count": 3, "riders": 2, "walkers": 3,
	},
	"Trilha do Pântano": {
		"nome": "Caravana do Pântano", "raca": "orc",
		"tarp": Color("#46642a"), "trim": Color("#b4c852"), "coat": Color("#4b3526"),
		"speed": 4.2, "count": 2, "riders": 1, "walkers": 2,
	},
	"Via Élfica": {
		"nome": "Escoltas de Elysiania", "raca": "elfo",
		"tarp": Color("#1e7e5c"), "trim": Color("#d8f0dc"), "coat": Color("#cfc2aa"),
		"speed": 4.9, "count": 2, "riders": 2, "walkers": 3,
	},
	"Rota da Cordilheira": {
		"nome": "Comboio de Ferro · Eldros", "raca": "anao",
		"tarp": Color("#4a586b"), "trim": Color("#e6a23c"), "coat": Color("#382b24"),
		"speed": 4.3, "count": 2, "riders": 1, "walkers": 2,
	},
	"Estrada das Cinzas": {
		"nome": "Caravana das Cinzas", "raca": "draconiano",
		"tarp": Color("#8c281c"), "trim": Color("#f58a2c"), "coat": Color("#2a2224"),
		"speed": 4.5, "count": 2, "riders": 1, "walkers": 2,
	},
	"Estrada do Vale": {
		"nome": "Mercadores do Vale", "raca": "humano",
		"tarp": Color("#7d5434"), "trim": Color("#e4be64"), "coat": Color("#7c4e2c"),
		"speed": 4.5, "count": 2, "riders": 1, "walkers": 2,
	},
	"Passagem do Norte": {
		"nome": "Patrulha do Norte", "raca": "sombrio",
		"tarp": Color("#4e2c72"), "trim": Color("#be92f2"), "coat": Color("#262030"),
		"speed": 4.6, "count": 2, "riders": 2, "walkers": 2,
	},
	"Rota de Valedouro": {
		"nome": "Comboio de Valedouro", "raca": "humano",
		"tarp": Color("#2d6e4e"), "trim": Color("#ecc452"), "coat": Color("#7a4a28"),
		"speed": 4.7, "count": 2, "riders": 1, "walkers": 3,
	},
	"Estrada da Penumbra": {
		"nome": "Caravana do Crepúsculo", "raca": "sombrio",
		"tarp": Color("#3d255e"), "trim": Color("#b48cf6"), "coat": Color("#2d2638"),
		"speed": 4.5, "count": 2, "riders": 1, "walkers": 2,
	},
	"Trilha das Copas": {
		"nome": "Mensageiros da Floresta", "raca": "elfo",
		"tarp": Color("#2b8668"), "trim": Color("#a8f2d8"), "coat": Color("#d4c8b4"),
		"speed": 4.8, "count": 2, "riders": 1, "walkers": 2,
	},
}

const TRAVELER_LINES := [
	"Boa viagem pelas estradas de Aethra!",
	"A estalagem adiante tem sopa quente e lareira acesa!",
	"As estradas estão muito mais movimentadas e seguras hoje!",
	"Acabei de passar pela praça da vila — o mercado está cheio!",
	"Se for cruzar o Lago Central, procure a balsa no cais!",
	"Que o vento sopre a favor da sua jornada, aventureiro!",
]
const RIDER_LINES := [
	"Patrulha das estradas! Caminho livre adiante!",
	"Levando despachos urgentes entre as cidades do reino!",
	"Mantenha a guarda erguida fora das muralhas, viajante!",
	"Saudações a cavalo! Belo dia para galopar por Aethra!",
]

var world_map: WorldMap
var target: Node3D
var _caravans: Array[Dictionary] = []
var _riders: Array[Dictionary] = []
var _travelers: Array[Dictionary] = []
var _broken_bridges: Dictionary = {}   # bridge_id -> Vector2 pos
var _bridge_positions: Dictionary = {} # bridge_id -> Vector2 pos
var _time: float = 0.0

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target
	if world_map != null and world_map.has_method("continental_bridges"):
		for br in world_map.continental_bridges():
			_bridge_positions[String(br.get("id", ""))] = br["pos"]
	_build_routes()

func set_bridge_broken(bridge_id: String, broken: bool) -> void:
	if broken:
		if _bridge_positions.has(bridge_id):
			_broken_bridges[bridge_id] = _bridge_positions[bridge_id]
	else:
		_broken_bridges.erase(bridge_id)

func _build_routes() -> void:
	_caravans.clear()
	_riders.clear()
	_travelers.clear()
	if world_map == null:
		return
	var cid := 0
	var rid := 0
	var tid := 0
	for road in world_map.roads:
		var rname: String = String(road.get("nome", "Estrada"))
		var pts: PackedVector2Array = road["pontos"]
		if pts.size() < 2:
			continue
		var cum := PackedFloat32Array([0.0])
		var total_len := 0.0
		for i in range(pts.size() - 1):
			total_len += pts[i].distance_to(pts[i + 1])
			cum.append(total_len)
		if total_len < 120.0:
			continue
		var theme: Dictionary = ROAD_THEMES.get(rname, {
			"nome": "Caravana Mercante", "raca": "humano",
			"tarp": Color("#7c6244"), "trim": Color("#d8b458"), "coat": Color("#6e3e22"),
			"speed": 4.5, "count": 1, "riders": 1, "walkers": 2,
		})
		var n_units: int = int(theme["count"])
		for k in n_units:
			var frac := (float(k) + 0.35) / float(n_units)
			_caravans.append({
				"id": cid,
				"nome": String(theme["nome"]),
				"raca": String(theme["raca"]),
				"tarp": theme["tarp"] as Color,
				"trim": theme["trim"] as Color,
				"coat": theme["coat"] as Color,
				"pts": pts,
				"cum": cum,
				"total_len": total_len,
				"dist": total_len * frac,
				"dir": 1.0 if k % 2 == 0 else -1.0,
				"speed": float(theme["speed"]),
				"phase": float(cid) * 1.9,
				"node": null,
				"rig": {},
				"gait_t": float(cid) * 1.3,
				"wheel_f_ang": 0.0,
				"wheel_r_ang": 0.0,
				"smooth_yaw": INF,
				"escort_blend": 0.0,
				"last_y": -INF,
			})
			cid += 1

		# Batedores e mensageiros montados patrulhando as estradas entre cidades.
		var n_riders: int = int(theme.get("riders", 1))
		for k in n_riders:
			var rfrac := fposmod(0.18 + (float(k) + 0.5) / float(maxi(n_riders, 1)), 0.92)
			_riders.append({
				"id": rid,
				"raca": String(theme["raca"]),
				"tarp": theme["tarp"] as Color,
				"trim": theme["trim"] as Color,
				"coat": (theme["coat"] as Color).lightened(0.08 if k % 2 == 0 else -0.06),
				"pts": pts, "cum": cum, "total_len": total_len,
				"dist": total_len * clampf(rfrac, 0.08, 0.92),
				"dir": 1.0 if (rid % 2 == 0) else -1.0,
				"speed": 6.6 + float(rid % 3) * 0.45,
				"side": 1.85 if (rid % 2 == 0) else -1.85,
				"gait_t": float(rid) * 1.7,
				"smooth_yaw": INF,
				"last_y": -INF,
				"greet_cd": 0.0,
				"greet_timer": 0.0,
				"node": null, "rig": {},
			})
			rid += 1

		# Viajantes, peregrinos e mascates caminhando pelo acostamento das estradas!
		var n_walkers: int = int(theme.get("walkers", 2))
		for k in n_walkers:
			var wfrac := (float(k) + 0.22) / float(maxi(n_walkers, 1))
			_travelers.append({
				"id": tid,
				"raca": String(theme["raca"]),
				"tarp": theme["tarp"] as Color,
				"trim": theme["trim"] as Color,
				"pts": pts, "cum": cum, "total_len": total_len,
				"dist": total_len * clampf(wfrac, 0.06, 0.94),
				"dir": 1.0 if (tid % 2 == 0) else -1.0,
				"speed": 1.95 + float(tid % 3) * 0.22,
				"side": 2.25 if (tid % 2 == 0) else -2.25,
				"is_peddler": (tid % 2 == 0),
				"smooth_yaw": INF,
				"last_y": -INF,
				"greet_cd": 0.0,
				"greet_timer": 0.0,
				"node": null, "rig": {},
			})
			tid += 1

func _process(delta: float) -> void:
	if world_map == null or target == null:
		return
	_time += delta
	var tp := Vector2(target.global_position.x, target.global_position.z)
	var is_night := WorldAtmosphere.global_night_factor > 0.35

	for c in _caravans:
		var sample := _sample_route(c["pts"], c["cum"], float(c["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tang: Vector2 = sample["dir"] * float(c["dir"])

		# Para educadamente antes de uma ponte desabada até ser reconstruída.
		var blocked := false
		if not _broken_bridges.is_empty():
			var ahead := pos2 + tang * 22.0
			for bid in _broken_bridges:
				var bpos: Vector2 = _broken_bridges[bid]
				if ahead.distance_to(bpos) < 34.0 and pos2.distance_to(bpos) > 10.0:
					blocked = true
					break

		if not blocked:
			var next_d := float(c["dist"]) + float(c["speed"]) * float(c["dir"]) * delta
			var tlen: float = float(c["total_len"])
			if next_d >= tlen - 45.0:
				next_d = tlen - 45.0
				c["dir"] = -1.0
			elif next_d <= 45.0:
				next_d = 45.0
				c["dir"] = 1.0
			c["dist"] = next_d

		var d_player := pos2.distance_to(tp)
		var node: Node3D = c["node"]
		if d_player < LOAD_RADIUS and node == null:
			_spawn_visual(c)
			node = c["node"]
		elif d_player > UNLOAD_RADIUS and node != null:
			node.queue_free()
			c["node"] = null
			c["rig"] = {}
			c["last_y"] = -INF
			c["smooth_yaw"] = INF
			node = null

		if node != null:
			_update_caravan_visual(c, delta, blocked, d_player, is_night)

	_update_riders(delta, tp, is_night)
	_update_travelers(delta, tp, is_night)

func _update_caravan_visual(c: Dictionary, delta: float, blocked: bool,
		d_player: float, is_night: bool) -> void:
	var node: Node3D = c["node"]
	var rig: Dictionary = c["rig"]
	var cur := _sample_route(c["pts"], c["cum"], float(c["dist"]))
	var p2: Vector2 = cur["pos"]
	var fwd2: Vector2 = (cur["dir"] as Vector2) * float(c["dir"])
	var near_bridge := _is_near_any_bridge(p2)
	var prev_y: float = float(c.get("last_y", -INF))
	var gh := _sample_caravan_ground(p2.x, p2.y, near_bridge, prev_y)
	c["last_y"] = gh

	# Alinha o pitch à inclinação real da estrada/ponte e suaviza curvas de yaw!
	var p_front := p2 + fwd2 * 2.5
	var p_back := p2 - fwd2 * 2.5
	var hf := _sample_caravan_ground(p_front.x, p_front.y, near_bridge, gh)
	var hb := _sample_caravan_ground(p_back.x, p_back.y, near_bridge, gh)
	var pitch := clampf(atan2(hb - hf, 5.0), -0.32, 0.32)
	var target_yaw := atan2(fwd2.x, fwd2.y)
	var cur_yaw: float = float(c.get("smooth_yaw", INF))
	if cur_yaw == INF:
		cur_yaw = target_yaw
	else:
		cur_yaw = lerp_angle(cur_yaw, target_yaw, clampf(delta * 4.5, 0.0, 1.0))
	c["smooth_yaw"] = cur_yaw
	var yaw_diff := clampf(wrapf(target_yaw - cur_yaw, -PI, PI), -0.42, 0.42)

	node.position = Vector3(p2.x, gh + 0.03, p2.y)
	node.rotation = Vector3(pitch, cur_yaw, 0.0)

	var spd := 0.0 if blocked else float(c["speed"])
	var ph_off: float = float(c["phase"])

	# Frustum Culling de animação: caravanas fora do frustum (ou > 140 m) pausam skinning/articulação fina!
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var in_frustum := (cam == null) or (d_player < 28.0) or cam.is_position_in_frustum(Vector3(p2.x, gh + 1.5, p2.y))
	var anim_active := in_frustum and d_player < 155.0
	for akey in ["driver_anim", "passenger_anim", "escort_anim"]:
		var ap: AnimationPlayer = rig.get(akey)
		if ap != null and ap.active != anim_active:
			ap.active = anim_active
	if not in_frustum:
		var dust_p: GPUParticles3D = rig.get("dust")
		if dust_p != null:
			dust_p.emitting = false
		return

	# 1. Eixo dianteiro esterça suavemente acompanhando as curvas + rodas giram na velocidade real!
	var front_axle: Node3D = rig.get("front_axle")
	if front_axle != null:
		front_axle.rotation.y = lerpf(front_axle.rotation.y, yaw_diff * 0.75, clampf(delta * 6.0, 0.0, 1.0))

	if spd > 0.05:
		var wf_ang := wrapf(float(c["wheel_f_ang"]) + spd * delta / FRONT_WHEEL_R, 0.0, TAU)
		var wr_ang := wrapf(float(c["wheel_r_ang"]) + spd * delta / REAR_WHEEL_R, 0.0, TAU)
		c["wheel_f_ang"] = wf_ang
		c["wheel_r_ang"] = wr_ang
		for w in rig.get("front_wheels", []):
			(w as Node3D).rotation.x = wf_ang
		for w in rig.get("rear_wheels", []):
			(w as Node3D).rotation.x = wr_ang

	# 2. Suspensão da carroceria (molejo suave ao rodar + balanço das lanternas em pêndulo).
	var gait_t: float = float(c["gait_t"]) + delta * (clampf(spd * 1.38, 4.5, 7.6) if spd > 0.1 else 0.0)
	c["gait_t"] = gait_t
	var body_pivot: Node3D = rig.get("wagon_body")
	if body_pivot != null:
		if spd > 0.1:
			body_pivot.position.y = sin(gait_t * 2.0) * 0.030
			body_pivot.rotation.z = sin(gait_t + ph_off) * 0.022
			body_pivot.rotation.x = cos(gait_t * 2.0) * 0.012
		else:
			body_pivot.position.y = lerpf(body_pivot.position.y, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			body_pivot.rotation.z = lerpf(body_pivot.rotation.z, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			body_pivot.rotation.x = lerpf(body_pivot.rotation.x, 0.0, clampf(delta * 6.0, 0.0, 1.0))

	for ln in rig.get("lantern_pivots", []):
		var lp: Node3D = ln
		if spd > 0.1:
			lp.rotation.x = sin(gait_t * 1.85 + ph_off) * 0.16
			lp.rotation.z = cos(gait_t * 1.35 + ph_off) * 0.09
		else:
			lp.rotation.x = sin(_time * 1.6 + ph_off) * 0.04
			lp.rotation.z = cos(_time * 1.1 + ph_off) * 0.03

	# Poeira leve atrás das rodas traseiras quando a caravana está em movimento e próxima.
	var dust: GPUParticles3D = rig.get("dust")
	if dust != null:
		var want_dust := (spd > 0.5) and (d_player < 75.0) and (not near_bridge)
		if dust.emitting != want_dust:
			dust.emitting = want_dust

	# 3. Animação completa do cavalo articulado (joelhos, cascos, tronco, cabeça/pescoço e cauda).
	_animate_horse(rig, gait_t, _time + ph_off, spd, delta)

	# 4. Animação dos personagens sentados (Cocheiro + Mercador Acompanhante).
	var driver_anim: AnimationPlayer = rig.get("driver_anim")
	if driver_anim != null:
		_ensure_anim(driver_anim, "UAL1/Sitting_Idle", 1.0)
	var driver_pivot: Node3D = rig.get("driver_pivot")
	if driver_pivot != null:
		# Cocheiro acompanha o balanço das rédeas e olha ocasionalmente para os lados da estrada.
		var look_yaw := sin(_time * 0.48 + ph_off) * 0.14
		var rein_lean := (0.04 + sin(gait_t * 2.0) * 0.035) if spd > 0.1 else 0.02
		driver_pivot.rotation = Vector3(rein_lean, look_yaw, sin(gait_t) * 0.025 if spd > 0.1 else 0.0)

	var pass_anim: AnimationPlayer = rig.get("passenger_anim")
	if pass_anim != null:
		_ensure_anim(pass_anim, "UAL1/Sitting_Idle", 0.92)
	var pass_pivot: Node3D = rig.get("passenger_pivot")
	if pass_pivot != null:
		# Passageiro se vira de vez em quando para conversar com o cocheiro ou observar a paisagem!
		var chat_yaw := -0.22 + sin(_time * 0.62 + ph_off * 1.4) * 0.24
		var sway_z := sin(gait_t + 0.8) * 0.030 if spd > 0.1 else 0.0
		pass_pivot.rotation = Vector3(sin(_time * 1.4 + ph_off) * 0.03, chat_yaw, sway_z)

	# 5. Guarda Escolta marchando ao lado (acompanha o chão real e recua atrás em pontes!).
	var escort_root: Node3D = rig.get("escort_root")
	var escort_anim: AnimationPlayer = rig.get("escort_anim")
	var escort_lantern: Node3D = rig.get("escort_lantern")
	if escort_root != null:
		var want_tuck := 1.0 if near_bridge else 0.0
		var eb := lerpf(float(c.get("escort_blend", 0.0)), want_tuck, clampf(delta * 2.5, 0.0, 1.0))
		c["escort_blend"] = eb
		var local_off := Vector3(lerpf(1.92, 0.45, eb), 0.0, lerpf(0.75, -3.55, eb))
		var fwd_v := Vector2(sin(cur_yaw), cos(cur_yaw))
		var right_v := Vector2(cos(cur_yaw), -sin(cur_yaw))
		var wp2 := p2 + right_v * local_off.x + fwd_v * local_off.z
		var eg_y := _sample_caravan_ground(wp2.x, wp2.y, near_bridge, gh)
		escort_root.global_position = Vector3(wp2.x, eg_y, wp2.y)
		escort_root.global_rotation = Vector3(0.0, cur_yaw, 0.0)
		if escort_lantern != null:
			escort_lantern.visible = is_night
		if escort_anim != null:
			if spd > 0.2:
				var move_clip := "UAL1/Jog_Fwd" if escort_anim.has_animation("UAL1/Jog_Fwd") else "UAL1/Walk"
				var sc := clampf(spd / 4.6, 0.78, 1.18) if move_clip == "UAL1/Jog_Fwd" else clampf(spd / 2.2, 1.0, 1.6)
				_ensure_anim(escort_anim, move_clip, sc)
			else:
				var idle_clip := "UAL2/Idle_Lantern" if (is_night and escort_anim.has_animation("UAL2/Idle_Lantern")) else (
					"UAL2/Idle_FoldArms" if escort_anim.has_animation("UAL2/Idle_FoldArms") else "UAL1/Idle")
				_ensure_anim(escort_anim, idle_clip, 1.0)

static func _ensure_anim(anim: AnimationPlayer, clip: String, speed_sc: float = 1.0) -> void:
	if not anim.has_animation(clip):
		if anim.has_animation("UAL1/Idle"):
			clip = "UAL1/Idle"
		else:
			return
	if anim.current_animation != clip or not anim.is_playing():
		anim.play(clip, 0.24, speed_sc)
	else:
		anim.speed_scale = speed_sc

static func _animate_horse(rig: Dictionary, gait_t: float, idle_t: float, spd: float, delta: float) -> void:
	var h_body: Node3D = rig.get("horse_body")
	var h_neck: Node3D = rig.get("horse_neck")
	var h_tail: Node3D = rig.get("horse_tail")
	var legs: Dictionary = rig.get("horse_legs", {})
	if h_body == null or legs.size() < 4:
		return
	var fl: Dictionary = legs["fl"]
	var fr: Dictionary = legs["fr"]
	var bl: Dictionary = legs["bl"]
	var br: Dictionary = legs["br"]
	if spd > 0.2:
		var amp := clampf(spd / 8.8, 0.42, 0.62)
		_pose_leg(fl, gait_t, amp, amp * 0.92)
		_pose_leg(br, gait_t, amp, amp * 0.76)
		_pose_leg(fr, gait_t + PI, amp, amp * 0.92)
		_pose_leg(bl, gait_t + PI, amp, amp * 0.76)
		h_body.position.y = 1.24 + absf(sin(gait_t)) * 0.065 * amp
		h_body.rotation.x = sin(gait_t * 2.0) * 0.028
		if h_neck != null:
			h_neck.rotation.x = 0.08 + sin(gait_t) * 0.085
			h_neck.rotation.y = sin(gait_t * 0.5) * 0.04
		if h_tail != null:
			h_tail.rotation.x = -0.34 + sin(gait_t) * 0.14
			h_tail.rotation.z = sin(gait_t * 0.85) * 0.14
	else:
		var damp := clampf(delta * 7.0, 0.0, 1.0)
		for key in legs:
			var l: Dictionary = legs[key]
			(l["hip"] as Node3D).rotation.x = lerpf((l["hip"] as Node3D).rotation.x, 0.0, damp)
			(l["knee"] as Node3D).rotation.x = lerpf((l["knee"] as Node3D).rotation.x, 0.0, damp)
		h_body.position.y = 1.24 + sin(idle_t * 2.1) * 0.016
		h_body.rotation.x = lerpf(h_body.rotation.x, 0.0, damp)
		if h_neck != null:
			h_neck.rotation.x = lerpf(h_neck.rotation.x, sin(idle_t * 1.15) * 0.10, damp)
			h_neck.rotation.y = lerpf(h_neck.rotation.y, sin(idle_t * 0.65) * 0.12, damp)
		if h_tail != null:
			h_tail.rotation.x = -0.18 + sin(idle_t * 2.2) * 0.09
			h_tail.rotation.z = sin(idle_t * 1.6) * 0.15

static func _pose_leg(leg: Dictionary, phase: float, hip_amp: float, knee_amp: float) -> void:
	var s := sin(phase)
	var lift := maxf(0.0, cos(phase))
	(leg["hip"] as Node3D).rotation.x = s * hip_amp
	(leg["knee"] as Node3D).rotation.x = lift * knee_amp

func _is_near_any_bridge(p2: Vector2) -> bool:
	for bid in _bridge_positions:
		var bpos: Vector2 = _bridge_positions[bid]
		if p2.distance_squared_to(bpos) <= 90.0 * 90.0:
			return true
	return false

func _sample_caravan_ground(wx: float, wz: float, near_bridge: bool, ref_y: float) -> float:
	var terrain_h := world_map.get_height(wx, wz)
	if near_bridge and is_inside_tree():
		var w3 := get_world_3d()
		if w3 != null and w3.direct_space_state != null:
			var y_from := (ref_y + 4.5) if ref_y != -INF else (terrain_h + 36.0)
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(wx, y_from, wz),
				Vector3(wx, terrain_h - 1.0, wz),
				CombatLayers.WORLD
			)
			q.hit_from_inside = false
			var hit := w3.direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var hit_n: Vector3 = hit.get("normal", Vector3.UP)
				var hit_p: Vector3 = hit.get("position", Vector3.ZERO)
				if hit_n.y >= 0.60 and hit_p.y <= y_from - 0.05:
					return maxf(terrain_h, hit_p.y)
	var wl := world_map.get_water_level(wx, wz)
	if wl != -INF:
		return maxf(terrain_h, wl + 3.0)
	return terrain_h

static func _sample_route(pts: PackedVector2Array, cum: PackedFloat32Array, dist: float) -> Dictionary:
	var n := pts.size()
	if n < 2:
		return {"pos": Vector2.ZERO, "dir": Vector2(1.0, 0.0)}
	var clamped := clampf(dist, 0.0, cum[n - 1])
	for i in range(n - 1):
		if clamped <= cum[i + 1] or i == n - 2:
			var seg_len := maxf(cum[i + 1] - cum[i], 0.001)
			var t := clampf((clamped - cum[i]) / seg_len, 0.0, 1.0)
			var a := pts[i]
			var b := pts[i + 1]
			return {"pos": a.lerp(b, t), "dir": (b - a).normalized()}
	return {"pos": pts[0], "dir": (pts[1] - pts[0]).normalized()}

# --- Construção Visual Completa (Carruagem + Cavalo + Tripulação Animada) ----

func _spawn_visual(c: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Caravana_%d" % int(c["id"])
	var tarp_col: Color = c["tarp"] as Color
	var trim_col: Color = c["trim"] as Color
	var coat_col: Color = c["coat"] as Color
	var raca := String(c.get("raca", "humano"))

	var rig := build_caravan_assembly(root, tarp_col, trim_col, coat_col, raca, true, int(c["id"]))

	var lbl := Label3D.new()
	lbl.text = String(c["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 22
	lbl.pixel_size = 0.008
	lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.94, 0.78)
	lbl.position = Vector3(0.0, 3.25, -0.35)
	lbl.visibility_range_end = 52.0
	root.add_child(lbl)

	add_child(root)
	c["node"] = root
	c["rig"] = rig

# --- Cavaleiros Patrulheiros & Viajantes a Pé nas 11 Estradas ----------------

func _is_route_blocked(pos2: Vector2, tang: Vector2) -> bool:
	if _broken_bridges.is_empty():
		return false
	var ahead := pos2 + tang * 18.0
	for bid in _broken_bridges:
		var bpos: Vector2 = _broken_bridges[bid]
		if ahead.distance_to(bpos) < 32.0 and pos2.distance_to(bpos) > 9.0:
			return true
	return false

func _update_riders(delta: float, tp: Vector2, is_night: bool) -> void:
	for r in _riders:
		var sample := _sample_route(r["pts"], r["cum"], float(r["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tang: Vector2 = (sample["dir"] as Vector2) * float(r["dir"])
		var blocked := _is_route_blocked(pos2, tang)
		if not blocked:
			var next_d := float(r["dist"]) + float(r["speed"]) * float(r["dir"]) * delta
			var tlen := float(r["total_len"])
			if next_d >= tlen - 35.0:
				next_d = tlen - 35.0; r["dir"] = -1.0
			elif next_d <= 35.0:
				next_d = 35.0; r["dir"] = 1.0
			r["dist"] = next_d

		var d_player := pos2.distance_to(tp)
		var node: Node3D = r["node"]
		if d_player < TRAVELER_LOAD_RADIUS and node == null:
			_spawn_rider_visual(r)
			node = r["node"]
		elif d_player > TRAVELER_UNLOAD_RADIUS and node != null:
			node.queue_free()
			r["node"] = null
			r["rig"] = {}
			r["last_y"] = -INF
			r["smooth_yaw"] = INF
			node = null

		if node == null:
			continue
		var cur := _sample_route(r["pts"], r["cum"], float(r["dist"]))
		var cp2: Vector2 = cur["pos"]
		var fwd2: Vector2 = (cur["dir"] as Vector2) * float(r["dir"])
		var right2 := Vector2(fwd2.y, -fwd2.x)
		var near_bridge := _is_near_any_bridge(cp2)
		var eff_side := 0.55 * signf(float(r["side"])) if near_bridge else float(r["side"])
		var wp2 := cp2 + right2 * eff_side
		var prev_y := float(r.get("last_y", -INF))
		var gh := _sample_caravan_ground(wp2.x, wp2.y, near_bridge, prev_y)
		r["last_y"] = gh

		var target_yaw := atan2(fwd2.x, fwd2.y)
		var cur_yaw := float(r.get("smooth_yaw", INF))
		cur_yaw = target_yaw if cur_yaw == INF else lerp_angle(cur_yaw, target_yaw, clampf(delta * 5.0, 0.0, 1.0))
		r["smooth_yaw"] = cur_yaw
		var hf := _sample_caravan_ground(wp2.x + fwd2.x * 1.4, wp2.y + fwd2.y * 1.4, near_bridge, gh)
		var hb := _sample_caravan_ground(wp2.x - fwd2.x * 1.4, wp2.y - fwd2.y * 1.4, near_bridge, gh)
		var pitch := clampf(atan2(hb - hf, 2.8), -0.35, 0.35)
		node.position = Vector3(wp2.x, gh + 0.02, wp2.y)
		node.rotation = Vector3(pitch, cur_yaw, 0.0)

		var spd := 0.0 if blocked else float(r["speed"])
		var gait_t := float(r["gait_t"]) + delta * (clampf(spd * 1.32, 5.5, 9.2) if spd > 0.1 else 0.0)
		r["gait_t"] = gait_t
		var rig: Dictionary = r["rig"]
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		var in_frustum := (cam == null) or (d_player < 22.0) or cam.is_position_in_frustum(Vector3(wp2.x, gh + 1.4, wp2.y))
		var r_anim: AnimationPlayer = rig.get("rider_anim")
		var want_anim := in_frustum and d_player < 135.0
		if r_anim != null and r_anim.active != want_anim:
			r_anim.active = want_anim
		if in_frustum:
			_animate_horse(rig, gait_t, _time + float(r["id"]), spd, delta)
			var lantern: Node3D = rig.get("lantern")
			if lantern != null:
				lantern.visible = is_night
			if r_anim != null and want_anim:
				_ensure_anim(r_anim, "UAL1/Sitting_Idle", 1.05 if spd > 0.2 else 0.85)
		_tick_road_greeting(r, rig, d_player, 11.5, delta, RIDER_LINES)

func _spawn_rider_visual(r: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Cavaleiro_%d" % int(r["id"])
	var rig: Dictionary = {}
	var coat_col: Color = r["coat"] as Color
	var tarp_col: Color = r["tarp"] as Color
	var trim_col: Color = r["trim"] as Color
	var raca := String(r["raca"])
	var leather_mat := _mat(Color("#472714"), 0.68)
	var gold_mat := _mat(trim_col, 0.36, 0.54)

	# Reutiliza o cavalo articulado centralizado em z = 0 (offset -2.48 do anchor da caravana).
	var horse_holder := Node3D.new()
	horse_holder.position = Vector3(0.0, 0.0, -2.48)
	root.add_child(horse_holder)
	_build_articulated_horse(horse_holder, rig, coat_col, tarp_col, trim_col, leather_mat, gold_mat)

	var body_p: Node3D = rig.get("horse_body")
	if body_p != null:
		var saddle := Node3D.new()
		saddle.position = Vector3(0.0, 0.34, -0.06)
		body_p.add_child(saddle)
		var gstr := "masculino" if (int(r["id"]) % 3 != 0) else "feminino"
		var res := _spawn_seated_npc(saddle, raca, gstr, float(r["id"]) * 0.6, 1.0)
		rig["rider_anim"] = res.get("anim")
		var rnode: Node3D = res.get("node")
		if rnode != null:
			var skel := WorldPresets.find_skeleton(rnode)
			if skel != null:
				WorldPresets.attach_weapon(skel, "espada" if raca == "humano" else ("arco" if raca == "elfo" else "tridente"))
		# Lanterna noturna presa à sela do batedor.
		var lan := Node3D.new()
		lan.position = Vector3(0.42, 0.48, 0.42)
		lan.visible = WorldAtmosphere.global_night_factor > 0.35
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new(); sp.radius = 0.095; sp.height = 0.19; sp.radial_segments = 6; sp.rings = 4
		orb.mesh = sp
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color(1.0, 0.86, 0.46)
		lmat.emission_enabled = true; lmat.emission = Color(1.0, 0.80, 0.38); lmat.emission_energy_multiplier = 3.2
		orb.material_override = lmat; orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lan.add_child(orb)
		body_p.add_child(lan)
		rig["lantern"] = lan

	var bubble := Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.font_size = 22; bubble.pixel_size = 0.0065; bubble.outline_size = 5
	bubble.modulate = Color(0.92, 0.96, 1.0)
	bubble.position = Vector3(0.0, 2.85, 0.0)
	bubble.visibility_range_end = 28.0
	bubble.visible = false
	root.add_child(bubble)
	rig["bubble"] = bubble

	add_child(root)
	r["node"] = root
	r["rig"] = rig

func _update_travelers(delta: float, tp: Vector2, is_night: bool) -> void:
	for tr_item in _travelers:
		var sample := _sample_route(tr_item["pts"], tr_item["cum"], float(tr_item["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tang: Vector2 = (sample["dir"] as Vector2) * float(tr_item["dir"])
		var blocked := _is_route_blocked(pos2, tang)
		if not blocked:
			var next_d := float(tr_item["dist"]) + float(tr_item["speed"]) * float(tr_item["dir"]) * delta
			var tlen := float(tr_item["total_len"])
			if next_d >= tlen - 30.0:
				next_d = tlen - 30.0; tr_item["dir"] = -1.0
			elif next_d <= 30.0:
				next_d = 30.0; tr_item["dir"] = 1.0
			tr_item["dist"] = next_d

		var d_player := pos2.distance_to(tp)
		var node: Node3D = tr_item["node"]
		if d_player < TRAVELER_LOAD_RADIUS and node == null:
			_spawn_traveler_visual(tr_item)
			node = tr_item["node"]
		elif d_player > TRAVELER_UNLOAD_RADIUS and node != null:
			node.queue_free()
			tr_item["node"] = null
			tr_item["rig"] = {}
			tr_item["last_y"] = -INF
			tr_item["smooth_yaw"] = INF
			node = null

		if node == null:
			continue
		var cur := _sample_route(tr_item["pts"], tr_item["cum"], float(tr_item["dist"]))
		var cp2: Vector2 = cur["pos"]
		var fwd2: Vector2 = (cur["dir"] as Vector2) * float(tr_item["dir"])
		var right2 := Vector2(fwd2.y, -fwd2.x)
		var near_bridge := _is_near_any_bridge(cp2)
		var eff_side := 0.75 * signf(float(tr_item["side"])) if near_bridge else float(tr_item["side"])
		var wp2 := cp2 + right2 * eff_side
		var prev_y := float(tr_item.get("last_y", -INF))
		var gh := _sample_caravan_ground(wp2.x, wp2.y, near_bridge, prev_y)
		tr_item["last_y"] = gh

		var target_yaw := atan2(fwd2.x, fwd2.y)
		var cur_yaw := float(tr_item.get("smooth_yaw", INF))
		cur_yaw = target_yaw if cur_yaw == INF else lerp_angle(cur_yaw, target_yaw, clampf(delta * 6.0, 0.0, 1.0))
		tr_item["smooth_yaw"] = cur_yaw
		node.position = Vector3(wp2.x, gh, wp2.y)
		node.rotation = Vector3(0.0, cur_yaw, 0.0)

		var rig: Dictionary = tr_item["rig"]
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		var in_frustum := (cam == null) or (d_player < 20.0) or cam.is_position_in_frustum(Vector3(wp2.x, gh + 1.0, wp2.y))
		var anim: AnimationPlayer = rig.get("anim")
		var want_anim := in_frustum and d_player < 125.0
		if anim != null and anim.active != want_anim:
			anim.active = want_anim
		var lan: Node3D = rig.get("lantern")
		if lan != null:
			lan.visible = is_night
		if anim != null and want_anim:
			if blocked:
				_ensure_anim(anim, "UAL2/Idle_Lantern" if is_night else "UAL1/Idle", 1.0)
			else:
				var clip := "UAL2/Walk_Carry" if (bool(tr_item["is_peddler"]) and anim.has_animation("UAL2/Walk_Carry")) else "UAL1/Walk"
				_ensure_anim(anim, clip, clampf(float(tr_item["speed"]) / 1.9, 0.85, 1.25))
		_tick_road_greeting(tr_item, rig, d_player, 9.5, delta, TRAVELER_LINES)

func _spawn_traveler_visual(tr_item: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Viajante_%d" % int(tr_item["id"])
	var raca := String(tr_item["raca"])
	var gstr := "feminino" if (int(tr_item["id"]) % 2 == 1) else "masculino"
	var inst := _instantiate_race_character(raca, gstr)
	var rig: Dictionary = {}
	if inst != null:
		root.add_child(inst)
		var anim := _find_anim_player(inst)
		rig["anim"] = anim
		var sy := _get_model_scale_y(inst)
		# Mochila de couro nas costas do viajante/mascate!
		if bool(tr_item["is_peddler"]):
			var pack_mat := _mat(Color("#6b4628"), 0.88)
			var roll_mat := _mat(tr_item["tarp"] as Color, 0.86)
			_box(root, Vector3(0.42, 0.48, 0.24), pack_mat, Vector3(0.0, 1.16 * sy, -0.24))
			_cyl(root, 0.09, 0.09, 0.46, 7, roll_mat, Vector3(0.0, 1.44 * sy, -0.24), Vector3(0.0, 0.0, PI * 0.5))
		# Lanterna de mão que acende à noite.
		var lan := Node3D.new()
		lan.position = Vector3(-0.34, 1.08 * sy, 0.24)
		lan.visible = WorldAtmosphere.global_night_factor > 0.35
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new(); sp.radius = 0.08; sp.height = 0.16; sp.radial_segments = 6; sp.rings = 4
		orb.mesh = sp
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color(1.0, 0.88, 0.48)
		lmat.emission_enabled = true; lmat.emission = Color(1.0, 0.82, 0.40); lmat.emission_energy_multiplier = 2.9
		orb.material_override = lmat; orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lan.add_child(orb)
		root.add_child(lan)
		rig["lantern"] = lan

	var bubble := Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.font_size = 22; bubble.pixel_size = 0.0062; bubble.outline_size = 5
	bubble.modulate = Color(1.0, 0.96, 0.84)
	bubble.position = Vector3(0.0, 2.28, 0.0)
	bubble.visibility_range_end = 24.0
	bubble.visible = false
	root.add_child(bubble)
	rig["bubble"] = bubble

	add_child(root)
	tr_item["node"] = root
	tr_item["rig"] = rig

func _tick_road_greeting(entry: Dictionary, rig: Dictionary, d_player: float,
		trigger_dist: float, delta: float, lines: Array) -> void:
	var bubble: Label3D = rig.get("bubble")
	if bubble == null:
		return
	var gt := float(entry.get("greet_timer", 0.0))
	if gt > 0.0:
		gt -= delta
		entry["greet_timer"] = gt
		if gt <= 0.0:
			bubble.visible = false
	var gcd := float(entry.get("greet_cd", 0.0))
	if gcd > 0.0:
		entry["greet_cd"] = gcd - delta
		return
	if d_player <= trigger_dist:
		var idx := (int(entry["id"]) + int(_time)) % lines.size()
		bubble.text = "\"%s\"" % String(lines[idx])
		bubble.visible = true
		entry["greet_timer"] = 4.2
		entry["greet_cd"] = 22.0

## Construtor reutilizável da caravana refinada (usado tanto nas estradas quanto no evento
## Caravana Sob Ataque em world_events.gd!).
static func build_caravan_assembly(root: Node3D, tarp_col: Color, trim_col: Color,
		coat_col: Color, race_id: String, with_escort: bool = true, seed_id: int = 0) -> Dictionary:
	var oak_mat := _wood_pbr_mat(Color("#f4e4ce"), Color("#a87d52"), 0.80)
	var dark_wood_mat := _wood_pbr_mat(Color("#a6886f"), Color("#5d3c23"), 0.86)
	var iron_mat := _iron_pbr_mat(Color("#767d88"), Color("#3c424c"), 0.42, 0.72)
	var gold_mat := _mat(trim_col, 0.36, 0.54)
	var cloth_mat := _mat(tarp_col, 0.86)
	var leather_mat := _mat(Color("#472714"), 0.68)
	var canvas_mat := _mat(Color("#efe5cf"), 0.92)
	canvas_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sack_mat := _mat(Color("#a88b62"), 0.94)

	var rig: Dictionary = {}

	# --- 1. Eixo traseiro + 2 rodas grandes raiadas (R = 0,56 m) ---
	var rear_wheels: Array[Node3D] = []
	var rear_axle := Node3D.new()
	rear_axle.name = "EixoTraseiro"
	rear_axle.position = Vector3(0.0, REAR_WHEEL_R, -2.08)
	root.add_child(rear_axle)
	_box(rear_axle, Vector3(1.96, 0.11, 0.11), dark_wood_mat, Vector3.ZERO)
	for sx in [-0.60, 0.60]:
		_box(rear_axle, Vector3(0.14, 0.15, 0.16), iron_mat, Vector3(sx, 0.02, 0.0))
	for sx in [-0.95, 0.95]:
		var rw := _build_spoked_wheel(REAR_WHEEL_R, 0.11, oak_mat, dark_wood_mat, iron_mat, gold_mat)
		rw.position = Vector3(sx, 0.0, 0.0)
		rear_axle.add_child(rw)
		rear_wheels.append(rw)
	rig["rear_wheels"] = rear_wheels

	# --- 2. Eixo dianteiro esterçável + 2 rodas menores (R = 0,44 m) + varais elevados ---
	var front_wheels: Array[Node3D] = []
	var front_axle := Node3D.new()
	front_axle.name = "EixoDianteiro"
	front_axle.position = Vector3(0.0, FRONT_WHEEL_R, -0.18)
	root.add_child(front_axle)
	_box(front_axle, Vector3(1.92, 0.10, 0.10), dark_wood_mat, Vector3.ZERO)
	_box(front_axle, Vector3(1.26, 0.10, 0.14), dark_wood_mat, Vector3(0.0, 0.14, 0.0))
	_cyl(front_axle, 0.36, 0.36, 0.06, 14, iron_mat, Vector3(0.0, 0.22, 0.0))
	for sx in [-0.94, 0.94]:
		var fw := _build_spoked_wheel(FRONT_WHEEL_R, 0.10, oak_mat, dark_wood_mat, iron_mat, gold_mat)
		fw.position = Vector3(sx, 0.0, 0.0)
		front_axle.add_child(fw)
		front_wheels.append(fw)
	rig["front_axle"] = front_axle
	rig["front_wheels"] = front_wheels

	# Varais gêmeos elevados ligando a carruagem aos flancos do cavalo (z_horse = +2.45).
	for sx in [-1.0, 1.0]:
		var p0 := Vector3(sx * 0.48, 0.22, 0.06)
		var p1 := Vector3(sx * 0.45, 0.50, 0.98)
		var p2 := Vector3(sx * 0.42, 0.80, 1.88)
		_beam_between(front_axle, p0, p1, 0.072, 0.072, dark_wood_mat)
		_beam_between(front_axle, p1, p2, 0.062, 0.062, dark_wood_mat)
		_box(front_axle, Vector3(0.09, 0.09, 0.12), gold_mat, p2)
		_box(front_axle, Vector3(0.09, 0.09, 0.09), iron_mat, p1)
	_box(front_axle, Vector3(1.06, 0.07, 0.09), oak_mat, Vector3(0.0, 0.50, 0.92))
	_box(front_axle, Vector3(0.14, 0.09, 0.12), iron_mat, Vector3(0.0, 0.50, 0.92))

	# --- 3. Superestrutura suspensa com molas de ferro forjado (vão livre ~0,76 m) ---
	var body := Node3D.new()
	body.name = "Carroceria"
	root.add_child(body)
	rig["wagon_body"] = body

	for sx in [-0.56, 0.56]:
		_box(body, Vector3(0.10, 0.11, 2.95), dark_wood_mat, Vector3(sx, 0.76, -1.30))
	for cz in [-2.68, -2.08, -1.35, -0.65, -0.18]:
		_box(body, Vector3(1.56, 0.08, 0.10), dark_wood_mat, Vector3(0.0, 0.78, cz))
	# Molas de feixe em arco sobre os eixos.
	for sx in [-0.58, 0.58]:
		_beam_between(body, Vector3(sx, 0.74, -2.42), Vector3(sx, 0.62, -2.08), 0.06, 0.045, iron_mat)
		_beam_between(body, Vector3(sx, 0.62, -2.08), Vector3(sx, 0.74, -1.74), 0.06, 0.045, iron_mat)
		_beam_between(body, Vector3(sx, 0.76, -0.46), Vector3(sx, 0.66, -0.18), 0.06, 0.045, iron_mat)
		_beam_between(body, Vector3(sx, 0.66, -0.18), Vector3(sx, 0.76, 0.08), 0.06, 0.045, iron_mat)

	# Assoalho entabuado + degrau traseiro de embarque.
	_box(body, Vector3(1.58, 0.08, 2.22), oak_mat, Vector3(0.0, 0.84, -1.72))
	_box(body, Vector3(0.76, 0.06, 0.28), dark_wood_mat, Vector3(0.0, 0.56, -2.96))
	for sx in [-0.30, 0.30]:
		_beam_between(body, Vector3(sx, 0.78, -2.76), Vector3(sx, 0.56, -2.96), 0.03, 0.03, iron_mat)

	# Paredes laterais com balaústres, cintas de ferro e faixas heráldicas do reino.
	for sx in [-1.0, 1.0]:
		var wx: float = sx * 0.77
		_box(body, Vector3(0.07, 0.38, 2.18), oak_mat, Vector3(wx, 1.07, -1.72))
		_box(body, Vector3(0.06, 0.055, 2.18), oak_mat, Vector3(wx, 1.35, -1.72))
		_box(body, Vector3(0.09, 0.07, 2.24), dark_wood_mat, Vector3(wx, 1.46, -1.72))
		for pz in [-2.76, -2.06, -1.36, -0.66]:
			_box(body, Vector3(0.09, 0.64, 0.09), dark_wood_mat, Vector3(wx, 1.18, pz))
			_box(body, Vector3(0.11, 0.07, 0.11), iron_mat, Vector3(wx, 0.90, pz))
			_box(body, Vector3(0.11, 0.06, 0.11), iron_mat, Vector3(wx, 1.44, pz))
		_box(body, Vector3(0.028, 0.24, 1.34), cloth_mat, Vector3(sx * 0.81, 1.07, -1.70))
		_box(body, Vector3(0.034, 0.03, 1.38), gold_mat, Vector3(sx * 0.814, 1.20, -1.70))
		_box(body, Vector3(0.034, 0.03, 1.38), gold_mat, Vector3(sx * 0.814, 0.94, -1.70))

	# Roda reserva presa na lateral esquerda da carruagem (charme medieval autêntico!).
	var spare := _build_spoked_wheel(0.38, 0.08, oak_mat, dark_wood_mat, iron_mat, gold_mat)
	spare.position = Vector3(-0.88, 1.22, -1.68)
	body.add_child(spare)

	# Tampa traseira com travessas em X, dobradiças e correntes de ferro.
	_box(body, Vector3(1.48, 0.42, 0.07), oak_mat, Vector3(0.0, 1.09, -2.80))
	_box(body, Vector3(1.52, 0.06, 0.09), dark_wood_mat, Vector3(0.0, 1.30, -2.80))
	_beam_between(body, Vector3(-0.66, 0.92, -2.84), Vector3(0.0, 1.26, -2.84), 0.055, 0.04, dark_wood_mat)
	_beam_between(body, Vector3(0.66, 0.92, -2.84), Vector3(0.0, 1.26, -2.84), 0.055, 0.04, dark_wood_mat)
	for sx in [-0.74, 0.74]:
		_beam_between(body, Vector3(sx, 1.44, -2.72), Vector3(sx, 1.28, -2.82), 0.028, 0.028, iron_mat)

	# Divisória entre caçamba e boleia.
	_box(body, Vector3(1.52, 0.58, 0.07), oak_mat, Vector3(0.0, 1.17, -0.64))

	# --- 4. Boleia ampla e estofada para Cocheiro + Mercador Acompanhante ---
	_box(body, Vector3(1.56, 0.08, 0.90), oak_mat, Vector3(0.0, 0.88, -0.18))
	_box(body, Vector3(1.46, 0.07, 0.48), oak_mat, Vector3(0.0, 0.98, 0.34), Vector3(-0.36, 0.0, 0.0))
	_box(body, Vector3(1.48, 0.36, 0.06), dark_wood_mat, Vector3(0.0, 1.21, 0.50), Vector3(-0.18, 0.0, 0.0))
	_box(body, Vector3(1.52, 0.04, 0.07), gold_mat, Vector3(0.0, 1.38, 0.53))
	_box(body, Vector3(1.56, 0.035, 0.035), iron_mat, Vector3(0.0, 1.48, 0.55))
	for sx in [-0.74, 0.74]:
		_box(body, Vector3(0.035, 0.14, 0.035), iron_mat, Vector3(sx, 1.41, 0.54))

	# Banco estofado duplo (topo da almofada em y = 1,35 m, z = -0,26).
	_box(body, Vector3(1.54, 0.34, 0.46), dark_wood_mat, Vector3(0.0, 1.09, -0.26))
	_box(body, Vector3(1.50, 0.10, 0.48), leather_mat, Vector3(0.0, 1.30, -0.25))
	_box(body, Vector3(0.84, 0.106, 0.49), cloth_mat, Vector3(0.0, 1.30, -0.25))
	_box(body, Vector3(1.48, 0.26, 0.08), leather_mat, Vector3(0.0, 1.52, -0.52), Vector3(0.14, 0.0, 0.0))
	for sx in [-0.77, 0.77]:
		_box(body, Vector3(0.07, 0.28, 0.54), dark_wood_mat, Vector3(sx, 1.37, -0.26))
		_box(body, Vector3(0.09, 0.05, 0.58), oak_mat, Vector3(sx, 1.52, -0.26))

	# --- 5. Toldo arqueado oco em lona creme com 5 arcos de madeira + barra heráldica ---
	for hz in [-2.78, -2.24, -1.70, -1.16, -0.62]:
		var hoop_mi := MeshInstance3D.new()
		hoop_mi.mesh = _build_arch_hoop_mesh(0.79, 1.46, 0.94, 0.055, 0.06, 14)
		hoop_mi.material_override = dark_wood_mat
		hoop_mi.position = Vector3(0.0, 0.0, hz)
		hoop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(hoop_mi)

	var canopy_mi := MeshInstance3D.new()
	canopy_mi.name = "ToldoLona"
	canopy_mi.mesh = _build_caravan_canopy(-2.82, -0.58, 0.82, 1.45, 0.98, 16, 12)
	canopy_mi.material_override = canvas_mat
	canopy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	canopy_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(canopy_mi)

	# Faixas laterais coloridas + debrum dourado no toldo.
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.026, 0.16, 2.26), cloth_mat, Vector3(sx * 0.832, 1.50, -1.70))
		_box(body, Vector3(0.032, 0.03, 2.27), gold_mat, Vector3(sx * 0.836, 1.42, -1.70))
	# Faixa de cumeada heráldica sobre o arco superior do toldo.
	_box(body, Vector3(0.26, 0.03, 2.26), cloth_mat, Vector3(0.0, 2.435, -1.70))

	# Flâmula heráldica da caravana tremulando ao vento em haste no canto dianteiro!
	_cyl(body, 0.025, 0.032, 1.45, 6, dark_wood_mat, Vector3(-0.78, 2.15, -0.56))
	_cyl(body, 0.01, 0.055, 0.14, 6, gold_mat, Vector3(-0.78, 2.92, -0.56))
	var pennant := MeshInstance3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.46, 0.95)
	pq.subdivide_width = 2
	pq.subdivide_depth = 5
	pennant.mesh = pq
	var pmat := ShaderMaterial.new()
	pmat.shader = BANNER_SHADER
	pmat.set_shader_parameter("primary_color", tarp_col)
	pmat.set_shader_parameter("accent_color", trim_col)
	pmat.set_shader_parameter("wind_strength", 0.18)
	pmat.set_shader_parameter("wind_speed", 2.8)
	AssetLoader.register_wind_material(pmat, 0.18, 2.8, 0.0)
	pennant.material_override = pmat
	pennant.position = Vector3(-0.78, 2.40, -0.79)
	pennant.rotation.y = PI * 0.5
	pennant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pennant.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(pennant)

	# --- 6. Carga mercante rica visível na caçamba (caixotes reais + barril + sacos + rolos) ---
	var crate_scene := AssetLoader.load_scene(CRATE_PATH)
	if crate_scene != null:
		for spec in [
			{"pos": Vector3(-0.34, 0.88, -1.24), "rot": 0.12, "sc": 0.50},
			{"pos": Vector3(0.30, 0.88, -2.02), "rot": -0.22, "sc": 0.48},
			{"pos": Vector3(0.24, 1.38, -2.02), "rot": 0.35, "sc": 0.34},
		]:
			var cr: Node3D = crate_scene.instantiate()
			cr.position = spec["pos"]
			cr.rotation.y = float(spec["rot"])
			var s: float = float(spec["sc"])
			cr.scale = Vector3(s, s, s)
			_strip_physics_and_gi(cr)
			body.add_child(cr)
	# Barril de carvalho com 4 aros de ferro.
	var barrel_pos := Vector3(-0.36, 1.22, -2.18)
	_cyl(body, 0.25, 0.24, 0.68, 10, oak_mat, barrel_pos)
	for by in [-0.24, -0.08, 0.08, 0.24]:
		_cyl(body, 0.262, 0.262, 0.03, 10, iron_mat, barrel_pos + Vector3(0.0, by, 0.0))
	# Sacos de provisões e rolo de tecido do reino amarrados.
	var sack := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.25; sm.height = 0.44; sm.radial_segments = 8; sm.rings = 5
	sack.mesh = sm; sack.material_override = sack_mat
	sack.position = Vector3(0.34, 1.07, -1.16); sack.scale = Vector3(1.05, 0.82, 1.32)
	sack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(sack)
	_cyl(body, 0.14, 0.14, 0.72, 8, cloth_mat, Vector3(-0.02, 1.04, -2.50), Vector3(0.0, 0.15, PI * 0.5))

	# --- 7. Lanternas de ferro forjado com gaiola pendular (balançam ao andar + acendem à noite) ---
	var lantern_glow := StandardMaterial3D.new()
	lantern_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern_glow.albedo_color = Color(1.0, 0.90, 0.54)
	lantern_glow.emission_enabled = true
	lantern_glow.emission = Color(1.0, 0.80, 0.36)
	lantern_glow.emission_energy_multiplier = 2.8

	var lantern_pivots: Array[Node3D] = []
	for sx in [-1.0, 1.0]:
		var lp := _build_swinging_lantern(body, Vector3(sx * 0.78, 1.54, 0.14), sx, iron_mat, lantern_glow)
		lantern_pivots.append(lp)
	rig["lantern_pivots"] = lantern_pivots

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.82, 0.46)
	lt.light_energy = 1.8
	lt.omni_range = 18.0
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 75.0
	lt.distance_fade_length = 25.0
	lt.position = Vector3(0.92, 1.72, 0.24)
	lt.set_meta("base_energy", 1.9)
	lt.set_meta("day_ratio", 0.0)
	lt.set_meta("flicker", 0.08)
	lt.add_to_group("night_light")
	body.add_child(lt)

	# --- 8. Poeira sutil de estrada atrás das rodas traseiras ---
	var dust := GPUParticles3D.new()
	dust.name = "PoeiraEstrada"
	dust.position = Vector3(0.0, 0.20, -2.55)
	dust.amount = 14
	dust.lifetime = 0.95
	dust.emitting = false
	var dpm := ParticleProcessMaterial.new()
	dpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dpm.emission_box_extents = Vector3(0.85, 0.12, 0.25)
	dpm.direction = Vector3(0.0, 0.45, -1.0)
	dpm.spread = 28.0
	dpm.initial_velocity_min = 0.6; dpm.initial_velocity_max = 1.6
	dpm.gravity = Vector3(0.0, 0.25, 0.0)
	dpm.scale_min = 0.35; dpm.scale_max = 0.85
	dust.process_material = dpm
	var dqm := QuadMesh.new(); dqm.size = Vector2(0.7, 0.7)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.76, 0.68, 0.56, 0.26)
	dqm.material = dmat
	dust.draw_pass_1 = dqm
	root.add_child(dust)
	rig["dust"] = dust

	# --- 9. Cavalo articulado completo (com joelhos, cascos, manta heráldica, arreios e rédeas!) ---
	_build_articulated_horse(root, rig, coat_col, tarp_col, trim_col, leather_mat, gold_mat)

	# Rédeas de couro ligando as argolas da cabeçada do cavalo (±0.17, 2.13, 3.78) até as mãos do cocheiro!
	for sx in [-1.0, 1.0]:
		_beam_between(body, Vector3(-0.34 + sx * 0.14, 1.62, 0.08), Vector3(sx * 0.17, 2.12, 3.76), 0.015, 0.015, leather_mat)

	# --- 10. Tripulação Real Animada (Cocheiro + Mercador Acompanhante + Guarda Escolta!) ---
	var driver_gender := "masculino" if (seed_id % 2 == 0) else "feminino"
	var pass_gender := "feminino" if driver_gender == "masculino" else "masculino"

	var driver_pivot := Node3D.new()
	driver_pivot.name = "PivoCocheiro"
	driver_pivot.position = Vector3(-0.34, 1.35, -0.22)
	body.add_child(driver_pivot)
	var d_res := _spawn_seated_npc(driver_pivot, race_id, driver_gender, 0.0, 1.0)
	rig["driver_pivot"] = driver_pivot
	rig["driver_anim"] = d_res.get("anim")
	# Chicote/vara de condução no suporte ao lado do cocheiro.
	_cyl(body, 0.012, 0.020, 1.25, 6, dark_wood_mat, Vector3(-0.74, 1.88, 0.24), Vector3(0.34, 0.0, 0.12))

	var pass_pivot := Node3D.new()
	pass_pivot.name = "PivoPassageiro"
	pass_pivot.position = Vector3(0.36, 1.35, -0.22)
	pass_pivot.rotation.y = -0.22
	body.add_child(pass_pivot)
	var p_res := _spawn_seated_npc(pass_pivot, race_id, pass_gender, 1.35, 0.92)
	rig["passenger_pivot"] = pass_pivot
	rig["passenger_anim"] = p_res.get("anim")

	if with_escort:
		var escort_root := Node3D.new()
		escort_root.name = "GuardaEscolta"
		escort_root.top_level = true
		root.add_child(escort_root)
		var e_gender := "masculino" if ((seed_id + 1) % 3 != 0) else "feminino"
		var e_res := _spawn_standing_npc(escort_root, race_id, e_gender, true, tarp_col, trim_col, iron_mat, dark_wood_mat)
		rig["escort_root"] = escort_root
		rig["escort_anim"] = e_res.get("anim")
		rig["escort_lantern"] = e_res.get("lantern")

	return rig

static func _build_articulated_horse(root: Node3D, rig: Dictionary, coat_col: Color,
		tarp_col: Color, trim_col: Color, leather_mat: Material, gold_mat: Material) -> void:
	var horse_root := Node3D.new()
	horse_root.name = "CavaloCaravana"
	horse_root.position = Vector3(0.0, 0.0, 2.48)
	root.add_child(horse_root)

	var coat_mat := _mat(coat_col, 0.80)
	var dark_mat := _mat(coat_col.darkened(0.62), 0.88)
	var blaze_mat := _mat(Color("#e8dec8"), 0.85)
	var cloth_mat := _mat(tarp_col, 0.84)

	var body_p := Node3D.new()
	body_p.position = Vector3(0.0, 1.24, 0.0)
	horse_root.add_child(body_p)
	rig["horse_body"] = body_p

	# Tronco musculoso, peito e garupa.
	_box(body_p, Vector3(0.68, 0.64, 1.56), coat_mat, Vector3(0.0, 0.0, 0.0))
	_box(body_p, Vector3(0.64, 0.56, 0.48), coat_mat, Vector3(0.0, 0.04, 0.68))
	_box(body_p, Vector3(0.64, 0.58, 0.46), coat_mat, Vector3(0.0, 0.03, -0.68))

	# Manta heráldica com friso dourado + arreios de tração + peitoral.
	_box(body_p, Vector3(0.74, 0.36, 0.78), cloth_mat, Vector3(0.0, 0.18, -0.04))
	_box(body_p, Vector3(0.76, 0.06, 0.80), gold_mat, Vector3(0.0, 0.02, -0.04))
	_box(body_p, Vector3(0.76, 0.14, 0.14), leather_mat, Vector3(0.0, 0.04, 0.88))
	_box(body_p, Vector3(0.78, 0.05, 0.16), gold_mat, Vector3(0.0, 0.04, 0.88))
	for sx in [-0.42, 0.42]:
		_box(body_p, Vector3(0.06, 0.08, 1.90), leather_mat, Vector3(sx, -0.02, -0.10))
		_box(body_p, Vector3(0.09, 0.11, 0.11), gold_mat, Vector3(sx, -0.02, -0.78))

	# Pescoço articulado, cabeça esculpida, focinho, testa branca, orelhas, crina e cabeçada.
	var neck_p := Node3D.new()
	neck_p.position = Vector3(0.0, 0.24, 0.72)
	body_p.add_child(neck_p)
	rig["horse_neck"] = neck_p

	_box(neck_p, Vector3(0.32, 0.74, 0.38), coat_mat, Vector3(0.0, 0.32, 0.14), Vector3(0.32, 0.0, 0.0))
	_box(neck_p, Vector3(0.11, 0.68, 0.18), dark_mat, Vector3(0.0, 0.36, -0.04), Vector3(0.32, 0.0, 0.0))
	_box(neck_p, Vector3(0.30, 0.30, 0.56), coat_mat, Vector3(0.0, 0.68, 0.38), Vector3(0.18, 0.0, 0.0))
	_box(neck_p, Vector3(0.24, 0.22, 0.28), dark_mat, Vector3(0.0, 0.62, 0.68), Vector3(0.18, 0.0, 0.0))
	_box(neck_p, Vector3(0.08, 0.06, 0.34), blaze_mat, Vector3(0.0, 0.80, 0.44), Vector3(0.18, 0.0, 0.0))
	_box(neck_p, Vector3(0.07, 0.18, 0.08), coat_mat, Vector3(-0.11, 0.88, 0.22), Vector3(-0.12, 0.0, 0.18))
	_box(neck_p, Vector3(0.07, 0.18, 0.08), coat_mat, Vector3(0.11, 0.88, 0.22), Vector3(-0.12, 0.0, -0.18))
	_box(neck_p, Vector3(0.33, 0.06, 0.08), leather_mat, Vector3(0.0, 0.68, 0.58))
	_box(neck_p, Vector3(0.05, 0.05, 0.05), gold_mat, Vector3(-0.17, 0.65, 0.58))
	_box(neck_p, Vector3(0.05, 0.05, 0.05), gold_mat, Vector3(0.17, 0.65, 0.58))

	# Cauda articulada.
	var tail_p := Node3D.new()
	tail_p.position = Vector3(0.0, 0.16, -0.92)
	body_p.add_child(tail_p)
	_box(tail_p, Vector3(0.14, 0.72, 0.16), dark_mat, Vector3(0.0, -0.34, -0.06), Vector3(0.20, 0.0, 0.0))
	rig["horse_tail"] = tail_p

	# 4 pernas com articulação dupla (quadril/ombro + joelho + meia clara + casco escuro).
	var legs: Dictionary = {}
	var leg_defs := {
		"fl": Vector3(-0.23, -0.10, 0.64),
		"fr": Vector3(0.23, -0.10, 0.64),
		"bl": Vector3(-0.23, -0.10, -0.64),
		"br": Vector3(0.23, -0.10, -0.64),
	}
	for key in leg_defs:
		var hip := Node3D.new()
		hip.position = leg_defs[key]
		body_p.add_child(hip)
		_box(hip, Vector3(0.16, 0.58, 0.18), coat_mat, Vector3(0.0, -0.28, 0.0))
		var knee := Node3D.new()
		knee.position = Vector3(0.0, -0.56, 0.0)
		hip.add_child(knee)
		_box(knee, Vector3(0.12, 0.44, 0.13), coat_mat, Vector3(0.0, -0.22, 0.0))
		_box(knee, Vector3(0.125, 0.12, 0.135), blaze_mat, Vector3(0.0, -0.44, 0.0))
		_box(knee, Vector3(0.14, 0.10, 0.16), dark_mat, Vector3(0.0, -0.54, 0.01))
		legs[key] = {"hip": hip, "knee": knee}
	rig["horse_legs"] = legs

static func _spawn_seated_npc(pivot: Node3D, race_id: String, gender: String,
		seek_time: float, anim_speed: float) -> Dictionary:
	var inst := _instantiate_race_character(race_id, gender)
	if inst == null:
		return {}
	# Compensa a escala vertical da raça (ex.: Anões 0,72 vs Humanos 1,00) para sentar rente à almofada!
	var sy := _get_model_scale_y(inst)
	inst.position = Vector3(0.0, -0.48 * sy, 0.06)
	pivot.add_child(inst)
	var anim := _find_anim_player(inst)
	if anim != null:
		var clip := "UAL1/Sitting_Idle" if anim.has_animation("UAL1/Sitting_Idle") else "UAL1/Idle"
		if anim.has_animation(clip):
			anim.play(clip, 0.0, anim_speed)
			if seek_time > 0.0:
				var alen := anim.get_animation(clip).length
				if alen > 0.1:
					anim.seek(fposmod(seek_time, alen), true)
	return {"node": inst, "anim": anim}

static func _spawn_standing_npc(parent: Node3D, race_id: String, gender: String,
		with_gear: bool, tarp_col: Color, trim_col: Color, iron_mat: Material, wood_mat: Material) -> Dictionary:
	var inst := _instantiate_race_character(race_id, gender)
	if inst == null:
		return {}
	parent.add_child(inst)
	var anim := _find_anim_player(inst)
	if anim != null and anim.has_animation("UAL1/Jog_Fwd"):
		anim.play("UAL1/Jog_Fwd", 0.0, 0.95)
	var lantern_node: Node3D = null
	if with_gear:
		var sy := _get_model_scale_y(inst)
		# Lança/alabarda medieval apoiada no ombro direito do guarda escolta.
		var spear := Node3D.new()
		spear.position = Vector3(0.32, 1.15 * sy, 0.05)
		spear.rotation = Vector3(-0.22, 0.0, -0.08)
		parent.add_child(spear)
		_cyl(spear, 0.022, 0.026, 2.25, 6, wood_mat, Vector3.ZERO)
		_box(spear, Vector3(0.04, 0.34, 0.12), iron_mat, Vector3(0.0, 1.18, 0.0))
		_box(spear, Vector3(0.025, 0.22, 0.18), _mat(tarp_col, 0.85), Vector3(0.0, 0.88, -0.10))
		_box(spear, Vector3(0.03, 0.03, 0.20), _mat(trim_col, 0.4, 0.5), Vector3(0.0, 0.98, -0.10))

		# Lanterna de mão que acende automaticamente à noite!
		lantern_node = Node3D.new()
		lantern_node.position = Vector3(-0.34, 1.08 * sy, 0.26)
		lantern_node.visible = WorldAtmosphere.global_night_factor > 0.35
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new(); sp.radius = 0.085; sp.height = 0.17; sp.radial_segments = 6; sp.rings = 4
		orb.mesh = sp
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color(1.0, 0.88, 0.48)
		lmat.emission_enabled = true
		lmat.emission = Color(1.0, 0.82, 0.40)
		lmat.emission_energy_multiplier = 3.0
		orb.material_override = lmat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern_node.add_child(orb)
		parent.add_child(lantern_node)
	return {"node": inst, "anim": anim, "lantern": lantern_node}

static func _instantiate_race_character(race_id: String, gender: String) -> Node3D:
	var path := SettlementData.character_path(race_id, gender)
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path(race_id, "masculino")
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path("humano", "masculino")
	if not ResourceLoader.exists(path):
		return null
	var sc: PackedScene = AssetLoader.load_scene(path)
	if sc == null:
		return null
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return null
	_strip_physics_and_gi(inst)
	return inst

static func _get_model_scale_y(char_root: Node3D) -> float:
	var modelo := char_root.get_node_or_null("Modelo")
	if modelo is Node3D:
		return clampf((modelo as Node3D).scale.y, 0.55, 1.35)
	return 1.0

static func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

static func _strip_physics_and_gi(node: Node) -> void:
	if node is CollisionObject3D:
		var co := node as CollisionObject3D
		co.collision_layer = 0
		co.collision_mask = 0
		co.set_physics_process(false)
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for ch in node.get_children():
		_strip_physics_and_gi(ch)

# --- Helpers de Malha e Materiais PBR ----------------------------------------

static func _build_spoked_wheel(radius: float, width: float, oak_mat: Material,
		dark_wood_mat: Material, iron_mat: Material, brass_mat: Material) -> Node3D:
	var wheel := Node3D.new()
	var r_tire_in := radius - 0.026
	var r_felloe_in := radius - 0.095

	var felloe := MeshInstance3D.new()
	felloe.mesh = _build_ring_mesh(r_felloe_in, r_tire_in, width * 0.92, 16)
	felloe.material_override = dark_wood_mat
	felloe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	felloe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(felloe)

	var tire := MeshInstance3D.new()
	tire.mesh = _build_ring_mesh(r_tire_in, radius, width, 16)
	tire.material_override = iron_mat
	tire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tire.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(tire)

	_cyl(wheel, 0.088, 0.088, width * 1.48, 10, dark_wood_mat, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5))
	_cyl(wheel, 0.095, 0.095, width * 0.45, 10, iron_mat, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5))
	_cyl(wheel, 0.052, 0.062, width * 1.66, 8, brass_mat, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5))

	var spoke_len := r_felloe_in * 2.0 + 0.02
	for i in 4:
		var ang := float(i) * (PI * 0.25)
		_cyl(wheel, 0.024, 0.024, spoke_len, 6, oak_mat, Vector3.ZERO, Vector3(ang, 0.0, 0.0))
	return wheel

static func _build_swinging_lantern(parent: Node3D, mount_pos: Vector3, side_sign: float,
		iron_mat: Material, glow_mat: Material) -> Node3D:
	var lx: float = mount_pos.x + side_sign * 0.16
	var ly: float = mount_pos.y + 0.14
	var lz: float = mount_pos.z + 0.04
	_beam_between(parent, mount_pos, Vector3(lx, ly + 0.08, lz), 0.026, 0.026, iron_mat)
	var pivot := Node3D.new()
	pivot.position = Vector3(lx, ly + 0.06, lz)
	parent.add_child(pivot)
	_box(pivot, Vector3(0.028, 0.08, 0.028), iron_mat, Vector3(0.0, -0.04, 0.0))
	_cyl(pivot, 0.02, 0.105, 0.07, 6, iron_mat, Vector3(0.0, -0.09, 0.0))
	_cyl(pivot, 0.095, 0.08, 0.035, 6, iron_mat, Vector3(0.0, -0.27, 0.0))
	_cyl(pivot, 0.062, 0.056, 0.14, 8, glow_mat, Vector3(0.0, -0.18, 0.0))
	for cx in [-0.072, 0.072]:
		for cz in [-0.072, 0.072]:
			_box(pivot, Vector3(0.015, 0.16, 0.015), iron_mat, Vector3(cx, -0.18, cz))
	return pivot

static func _build_ring_mesh(r_in: float, r_out: float, width: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var cm := cos((a0 + a1) * 0.5); var sm := sin((a0 + a1) * 0.5)
		var o0l := Vector3(-hw, c0 * r_out, s0 * r_out)
		var o1l := Vector3(-hw, c1 * r_out, s1 * r_out)
		var o0r := Vector3(hw, c0 * r_out, s0 * r_out)
		var o1r := Vector3(hw, c1 * r_out, s1 * r_out)
		var i0l := Vector3(-hw, c0 * r_in, s0 * r_in)
		var i1l := Vector3(-hw, c1 * r_in, s1 * r_in)
		var i0r := Vector3(hw, c0 * r_in, s0 * r_in)
		var i1r := Vector3(hw, c1 * r_in, s1 * r_in)
		var n_out := Vector3(0.0, cm, sm)
		_emit_quad_cw(st, o0l, o1l, o1r, o0r, n_out)
		_emit_quad_cw(st, i0r, i1r, i1l, i0l, -n_out)
		_emit_quad_cw(st, i0l, o0l, o1l, i1l, Vector3.LEFT)
		_emit_quad_cw(st, o0r, i0r, i1r, o1r, Vector3.RIGHT)
	return st.commit()

static func _build_arch_hoop_mesh(half_w: float, base_y: float, arch_h: float,
		thickness: float, depth: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hd := depth * 0.5
	for i in segs:
		var a0 := lerpf(PI, 0.0, float(i) / float(segs))
		var a1 := lerpf(PI, 0.0, float(i + 1) / float(segs))
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var n0 := Vector3(c0, s0, 0.0).normalized()
		var n1 := Vector3(c1, s1, 0.0).normalized()
		var nm := (n0 + n1).normalized()
		var o0f := Vector3(c0 * half_w, base_y + s0 * arch_h, hd)
		var o1f := Vector3(c1 * half_w, base_y + s1 * arch_h, hd)
		var o0b := Vector3(c0 * half_w, base_y + s0 * arch_h, -hd)
		var o1b := Vector3(c1 * half_w, base_y + s1 * arch_h, -hd)
		var i0f := Vector3(c0 * (half_w - thickness), base_y + s0 * (arch_h - thickness), hd)
		var i1f := Vector3(c1 * (half_w - thickness), base_y + s1 * (arch_h - thickness), hd)
		var i0b := Vector3(c0 * (half_w - thickness), base_y + s0 * (arch_h - thickness), -hd)
		var i1b := Vector3(c1 * (half_w - thickness), base_y + s1 * (arch_h - thickness), -hd)
		_emit_quad_cw(st, o0b, o1b, o1f, o0f, nm)
		_emit_quad_cw(st, i0f, i1f, i1b, i0b, -nm)
		_emit_quad_cw(st, i0f, o0f, o1f, i1f, Vector3.BACK)
		_emit_quad_cw(st, o0b, i0b, i1b, o1b, Vector3.FORWARD)
	return st.commit()

static func _build_caravan_canopy(z_back: float, z_front: float, half_w: float,
		base_y: float, arch_h: float, rad_segs: int, len_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in len_segs:
		var v0 := float(iz) / float(len_segs)
		var v1 := float(iz + 1) / float(len_segs)
		var z0 := lerpf(z_back, z_front, v0)
		var z1 := lerpf(z_back, z_front, v1)
		var sag0 := -0.024 * absf(sin(v0 * PI * 4.0))
		var sag1 := -0.024 * absf(sin(v1 * PI * 4.0))
		for ir in rad_segs:
			var u0 := float(ir) / float(rad_segs)
			var u1 := float(ir + 1) / float(rad_segs)
			var a0 := lerpf(PI, 0.0, u0)
			var a1 := lerpf(PI, 0.0, u1)
			var n0 := Vector3(cos(a0), sin(a0), 0.0).normalized()
			var n1 := Vector3(cos(a1), sin(a1), 0.0).normalized()
			var p00 := Vector3(cos(a0) * half_w, base_y + sin(a0) * (arch_h + sag0), z0)
			var p10 := Vector3(cos(a1) * half_w, base_y + sin(a1) * (arch_h + sag0), z0)
			var p11 := Vector3(cos(a1) * half_w, base_y + sin(a1) * (arch_h + sag1), z1)
			var p01 := Vector3(cos(a0) * half_w, base_y + sin(a0) * (arch_h + sag1), z1)
			_emit_quad_cw(st, p00, p10, p11, p01, (n0 + n1).normalized())
	return st.commit()

static func _emit_quad_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	if (c - a).cross(b - a).dot(n) >= 0.0:
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(b)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(d)
	else:
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(d)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(b)

static func _wood_pbr_mat(tex_tint: Color, fallback_col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough
	if ResourceLoader.exists(WOOD_TEX_ALBEDO):
		m.albedo_color = tex_tint
		m.albedo_texture = load(WOOD_TEX_ALBEDO) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.55, 0.55, 0.55)
		if ResourceLoader.exists(WOOD_TEX_NORMAL):
			m.normal_enabled = true
			m.normal_texture = load(WOOD_TEX_NORMAL) as Texture2D
			m.normal_scale = 0.65
		if ResourceLoader.exists(WOOD_TEX_ROUGH):
			m.roughness_texture = load(WOOD_TEX_ROUGH) as Texture2D
	else:
		m.albedo_color = fallback_col
	return m

static func _iron_pbr_mat(tex_tint: Color, fallback_col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough
	m.metallic = met
	if ResourceLoader.exists(METAL_TEX_ALBEDO):
		m.albedo_color = tex_tint
		m.albedo_texture = load(METAL_TEX_ALBEDO) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.85, 0.85, 0.85)
		if ResourceLoader.exists(METAL_TEX_ROUGH):
			m.roughness_texture = load(METAL_TEX_ROUGH) as Texture2D
	else:
		m.albedo_color = fallback_col
	return m

static func _mat(col: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = met
	return m

static func _box(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, segs: int,
		mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

static func _beam_between(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float, mat: Material) -> MeshInstance3D:
	var diff := b - a
	var length := diff.length()
	if length < 0.001:
		return null
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, length)
	mi.mesh = bm; mi.material_override = mat
	var dir := diff / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	var right := up.cross(dir).normalized()
	var ortho_up := dir.cross(right).normalized()
	mi.transform = Transform3D(Basis(right, ortho_up, dir), (a + b) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
