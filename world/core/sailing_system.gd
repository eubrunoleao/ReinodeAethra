class_name SailingSystem
extends Node3D
## Sistema de barco à vela comprável ou construível + navegação livre:
## - Jogadores podem COMPRAR o barco no Estaleiro (320 Ouro) ou CONSTRUÍ-LO
##   coletando Madeira (10), Tecido (5) e Ferro (4) pelo continente.
## - Pilota livremente no Lago Central e em toda a costa oceânica (WASD + vento).
## - Tecla [B] ou [E] embarca/desembarca; barco ancorado aparece no mapamundi e minimapa.

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const BUY_PRICE := 320
const CRAFT_COST := {"madeira": 10, "tecido": 5, "ferro": 4}
const MAX_SPEED := 18.5
const REVERSE_SPEED := -4.2
const TURN_RATE := 1.55
const RESOURCE_RESPAWN := 160.0

const SAIL_THEMES := {
	"classico":  {"main": Color("#f7eed4"), "crest": Color("#d9aa42")},
	"real":      {"main": Color("#2a5ea8"), "crest": Color("#f5d25c")},
	"elfico":    {"main": Color("#289460"), "crest": Color("#9ef5c8")},
	"draconico": {"main": Color("#9e2618"), "crest": Color("#ff9438")},
	"sombrio":   {"main": Color("#381f54"), "crest": Color("#c87cff")},
	"dourado":   {"main": Color("#f0c648"), "crest": Color("#fff8d6")},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var atmosphere

var is_sailing: bool = false
var _boat_spawned: bool = false
var _boat_root: Node3D
var _sail_pivot: Node3D
var _sail_mesh_inst: MeshInstance3D
var _wake_particles: GPUParticles3D
var _boat_pos: Vector3 = Vector3.ZERO
var _boat_yaw: float = 0.0
var _boat_speed: float = 0.0
var _boat_heel: float = 0.0
var _time: float = 0.0

var _resources: Array[Dictionary] = []
var _near_resource: Dictionary = {}
var _near_boat: bool = false
var _check_timer: float = 0.0

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _sail_hud: PanelContainer
var _sail_hud_label: Label

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile, p_atmo = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	atmosphere = p_atmo
	_build_resource_catalog()
	_build_hud()

# --- Compra e construção no Estaleiro ----------------------------------------

func owns_boat() -> bool:
	return profile != null and profile.owns_sailboat

func can_buy_boat() -> bool:
	return profile != null and not profile.owns_sailboat and profile.gold >= BUY_PRICE

func can_craft_boat() -> bool:
	return profile != null and not profile.owns_sailboat and profile.has_materials(CRAFT_COST)

func craft_progress_text() -> String:
	if profile == null:
		return "0/10 Madeira · 0/5 Tecido · 0/4 Ferro"
	return "%d/%d Madeira · %d/%d Tecido · %d/%d Ferro" % [
		profile.material_count("madeira"), int(CRAFT_COST["madeira"]),
		profile.material_count("tecido"), int(CRAFT_COST["tecido"]),
		profile.material_count("ferro"), int(CRAFT_COST["ferro"]),
	]

func buy_boat() -> bool:
	if profile == null:
		return false
	if profile.owns_sailboat:
		status_message.emit("Você já possui um Barco à Vela!")
		return true
	if not profile.spend_gold(BUY_PRICE):
		status_message.emit("Ouro insuficiente (%d/%d Ouro). Faça Rotas Comerciais ou eventos!" % [profile.gold, BUY_PRICE])
		return false
	profile.owns_sailboat = true
	profile_changed.emit()
	Sfx.play("coins")
	status_message.emit("Barco à Vela comprado! Use [B] perto da água ou lance no Cais.")
	return true

func craft_boat() -> bool:
	if profile == null:
		return false
	if profile.owns_sailboat:
		status_message.emit("Você já possui um Barco à Vela!")
		return true
	if not profile.consume_materials(CRAFT_COST):
		status_message.emit("Materiais insuficientes (%s). Colete perto dos cais e estradas!" % craft_progress_text())
		return false
	profile.owns_sailboat = true
	profile_changed.emit()
	Sfx.play("forge_hammer")
	status_message.emit("Barco à Vela construído com sucesso! Use [B] perto da água ou lance no Cais.")
	return true

## Posição do barco ancorado/ativo no mundo (ou Vector3.INF se ainda não lançado).
func get_boat_world_pos() -> Vector3:
	if not _boat_spawned or _boat_root == null:
		return Vector3.INF
	return _boat_pos

## Atualiza imediatamente as cores da vela e do brasão do barco conforme o tema comprado.
func apply_sail_theme(theme_id: String) -> void:
	if _sail_mesh_inst == null:
		return
	var th: Dictionary = SAIL_THEMES.get(theme_id, SAIL_THEMES["classico"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(th["main"] as Color)
	var a := Vector3(0.0, 4.95, 0.0)
	var b := Vector3(0.0, 0.15, 2.55)
	var c := Vector3(0.45, 0.15, -2.05)
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.set_color(th["crest"] as Color)
	var d := Vector3(0.12, 3.6, 0.0)
	var e := Vector3(0.12, 2.3, 1.15)
	var f := Vector3(0.32, 2.3, -0.95)
	st.add_vertex(d); st.add_vertex(e); st.add_vertex(f)
	st.add_vertex(d); st.add_vertex(f); st.add_vertex(e)
	st.generate_normals()
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smat.roughness = 0.86
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var smesh := st.commit()
	smesh.surface_set_material(0, smat)
	_sail_mesh_inst.mesh = smesh

## Lança o barco na água perto de um ponto (ex.: ao sair de um cais) e embarca imediatamente.
func launch_and_board_near(ref_pos: Vector3) -> bool:
	if not owns_boat() or player == null or world_map == null:
		status_message.emit("Você ainda não tem um Barco à Vela! Compre ou construa no Estaleiro de um Cais.")
		return false
	var water_pt := _find_nearby_water(Vector2(ref_pos.x, ref_pos.z), 28.0)
	if water_pt == Vector3.INF:
		if WorldSeasons.global_ice_active and Vector2(ref_pos.x, ref_pos.z).distance_to(WorldSeasons.global_lake_center) < WorldSeasons.global_lake_radius + 80.0:
			status_message.emit("❄ O Lago Central está congelado no Inverno — atravesse a pé sobre o gelo ou veleje no oceano!")
		else:
			status_message.emit("Aproxime-se mais do Lago Central ou da costa do mar para lançar o barco.")
		return false
	_ensure_boat_visual()
	_boat_spawned = true
	_boat_pos = water_pt
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var to_center := lake_c - Vector2(water_pt.x, water_pt.z)
	if to_center.length() < 600.0 and to_center.length() > 10.0:
		_boat_yaw = atan2(to_center.x, to_center.y)
	else:
		_boat_yaw = player.rotation.y
	_boat_speed = 0.0
	_boat_root.visible = true
	_boat_root.position = _boat_pos
	_boat_root.rotation = Vector3(0.0, _boat_yaw, 0.0)
	_enter_sailing()
	return true

# --- Embarque, Desembarque e Navegação ---------------------------------------

func _enter_sailing() -> void:
	if is_sailing or player == null:
		return
	if bool(player.get("mounted")) and player.has_method("toggle_mount"):
		player.call("toggle_mount")
	is_sailing = true
	player.set("sailing", true)
	player.set_physics_process(false)
	Sfx.play("boat_creak", player.global_position)
	Sfx.play("sail_cloth", player.global_position, -4.0)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	if _sail_hud != null:
		_sail_hud.visible = true
	if _prompt_panel != null:
		_prompt_panel.visible = false
	status_message.emit("Velejando! [W/S] Vela · [A/D] Leme · [B]/[E] Ancorar e desembarcar")

func _exit_sailing() -> void:
	if not is_sailing or player == null:
		return
	is_sailing = false
	_boat_speed = 0.0
	if _wake_particles != null:
		_wake_particles.emitting = false
	if _sail_hud != null:
		_sail_hud.visible = false
	Sfx.play("boat_creak", player.global_position, 2.0, 0.9)
	player.set("sailing", false)
	# Procura terra firme ao redor para desembarcar suavemente na praia/cais.
	var drop := _find_nearby_land(Vector2(_boat_pos.x, _boat_pos.z), 11.0)
	if drop == Vector3.INF:
		drop = _boat_pos + Vector3(cos(_boat_yaw) * 2.8, 0.6, -sin(_boat_yaw) * 2.8)
	player.global_position = drop
	player.set_physics_process(true)
	status_message.emit("Barco ancorado! Volte e pressione [E]/[B] para embarcar.")

## Sai do modo barco silenciosamente (usado antes de viagem rápida pelo mapamundi).
func force_disembark() -> void:
	if not is_sailing or player == null:
		return
	is_sailing = false
	_boat_speed = 0.0
	if _wake_particles != null:
		_wake_particles.emitting = false
	if _sail_hud != null:
		_sail_hud.visible = false
	player.set("sailing", false)
	player.set_physics_process(true)

func _find_nearby_water(origin2: Vector2, max_r: float) -> Vector3:
	for r_step in [4.0, 8.0, 12.0, 17.0, 22.0, max_r]:
		for i in 16:
			var a := TAU * float(i) / 16.0
			var px: float = origin2.x + cos(a) * r_step
			var pz: float = origin2.y + sin(a) * r_step
			if WorldSeasons.is_frozen_lake_at(px, pz, world_map):
				continue
			var wl := world_map.get_water_level(px, pz)
			if wl != -INF and world_map.get_height_fast(px, pz) < wl - 0.65:
				return Vector3(px, wl, pz)
	return Vector3.INF

func _find_nearby_land(origin2: Vector2, max_r: float) -> Vector3:
	for r_step in [3.5, 6.0, 8.5, max_r]:
		for i in 16:
			var a := TAU * float(i) / 16.0
			var px: float = origin2.x + cos(a) * r_step
			var pz: float = origin2.y + sin(a) * r_step
			var gh := world_map.get_height(px, pz)
			var wl := world_map.get_water_level(px, pz)
			if wl == -INF and gh > 0.35:
				return Vector3(px, gh + 0.9, pz)
	return Vector3.INF

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if is_sailing:
		if ke.keycode == KEY_E:
			for oi in get_tree().get_nodes_in_group("ocean_interact"):
				if oi.has_method("try_interact_from_boat") and bool(oi.call("try_interact_from_boat")):
					get_viewport().set_input_as_handled()
					return
		if ke.keycode == KEY_B or ke.keycode == KEY_E:
			_exit_sailing()
			get_viewport().set_input_as_handled()
		return

	if ke.keycode == KEY_E:
		if not _near_resource.is_empty():
			_collect_resource(_near_resource)
			get_viewport().set_input_as_handled()
			return
		if _near_boat and owns_boat():
			_enter_sailing()
			get_viewport().set_input_as_handled()
			return
	elif ke.keycode == KEY_B:
		if _near_boat and owns_boat():
			_enter_sailing()
			get_viewport().set_input_as_handled()
		elif player != null:
			launch_and_board_near(player.global_position)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if world_map == null or player == null:
		return
	_time += delta
	if is_sailing:
		_update_sailing(delta)
		return

	# Mantém o barco ancorado balançando suavemente nas ondas.
	if _boat_spawned and _boat_root != null:
		var bob := sin(_time * 1.9) * 0.14
		var roll := sin(_time * 1.35) * 0.05
		_boat_root.position = Vector3(_boat_pos.x, _boat_pos.y + bob, _boat_pos.z)
		_boat_root.rotation = Vector3(cos(_time * 1.1) * 0.03, _boat_yaw, roll)

	# Streaming de pilhas de recursos e detecção de proximidade.
	_check_timer += delta
	if _check_timer >= 0.20:
		_check_timer = 0.0
		_update_resources_and_prompts(delta * 0.20)

	# Atualiza cooldown de respawn dos recursos coletados.
	for r in _resources:
		var cd: float = float(r["respawn"])
		if cd > 0.0:
			cd = maxf(cd - delta, 0.0)
			r["respawn"] = cd
			if cd <= 0.0 and r["node"] != null:
				(r["node"] as Node3D).visible = true

func _update_sailing(delta: float) -> void:
	var throttle := 0.0
	if Input.is_action_pressed("move_forward"):
		throttle += 1.0
	if Input.is_action_pressed("move_back"):
		throttle -= 1.0
	var steer := 0.0
	if Input.is_action_pressed("move_left"):
		steer += 1.0
	if Input.is_action_pressed("move_right"):
		steer -= 1.0

	var wind_boost: float = 1.0 + (atmosphere.wind_intensity() * 0.22 if (atmosphere != null and atmosphere.has_method("wind_intensity")) else 0.0)
	var target_spd: float = (MAX_SPEED * wind_boost) if throttle > 0.0 else (REVERSE_SPEED if throttle < 0.0 else 0.0)
	var accel := 7.5 if throttle != 0.0 else 3.2
	_boat_speed = lerpf(_boat_speed, target_spd, clampf(delta * accel * 0.35, 0.0, 1.0))

	var steer_factor := 0.65 + 0.35 * clampf(absf(_boat_speed) / 8.0, 0.0, 1.0)
	_boat_yaw += steer * TURN_RATE * steer_factor * delta
	_boat_heel = lerpf(_boat_heel, -steer * 0.16 * clampf(absf(_boat_speed) / 10.0, 0.0, 1.0), clampf(delta * 5.0, 0.0, 1.0))

	var fwd := Vector2(sin(_boat_yaw), cos(_boat_yaw))
	var next_x := _boat_pos.x + fwd.x * _boat_speed * delta
	var next_z := _boat_pos.z + fwd.y * _boat_speed * delta
	var probe_x := next_x + fwd.x * (2.6 if _boat_speed >= 0.0 else -2.6)
	var probe_z := next_z + fwd.y * (2.6 if _boat_speed >= 0.0 else -2.6)
	var next_wl := world_map.get_water_level(probe_x, probe_z)
	var next_gh := world_map.get_height_fast(probe_x, probe_z)
	var hit_ice := WorldSeasons.is_frozen_lake_at(probe_x, probe_z, world_map)
	if next_wl != -INF and next_gh < next_wl - 0.30 and not hit_ice:
		_boat_pos.x = next_x
		_boat_pos.z = next_z
		_boat_pos.y = lerpf(_boat_pos.y, next_wl, clampf(delta * 6.0, 0.0, 1.0))
	else:
		# Bateu suavemente na margem: freia para facilitar atracagem.
		_boat_speed *= 0.25

	var bob := sin(_time * 2.2) * 0.14
	var pitch := -clampf(_boat_speed / MAX_SPEED, -0.3, 1.0) * 0.06 + cos(_time * 1.5) * 0.03
	_boat_root.position = Vector3(_boat_pos.x, _boat_pos.y + bob, _boat_pos.z)
	_boat_root.rotation = Vector3(pitch, _boat_yaw, _boat_heel)

	if _sail_pivot != null:
		var sail_ang := clampf(steer * 0.32, -0.35, 0.35)
		_sail_pivot.rotation.y = lerpf(_sail_pivot.rotation.y, sail_ang, clampf(delta * 5.0, 0.0, 1.0))
		var billow := 0.85 + 0.35 * clampf(_boat_speed / MAX_SPEED, 0.0, 1.0)
		_sail_pivot.scale = Vector3(billow, 1.0, 1.0)

	if _wake_particles != null:
		_wake_particles.emitting = absf(_boat_speed) > 2.2

	# Posiciona o jogador no leme do barco e atualiza facing_dir para o mapa/minimapa.
	var seat_off := Basis(Vector3.UP, _boat_yaw) * Vector3(0.0, 0.88, -1.15)
	player.global_position = _boat_root.position + seat_off
	player.rotation.y = _boat_yaw
	player.set("facing_dir", Vector3(fwd.x, 0.0, fwd.y))

	if _sail_hud_label != null:
		var knots := absf(_boat_speed) * 1.94
		_sail_hud_label.text = "⛵ Barco à Vela  ·  %.0f nós  ·  [W/S] Vela  [A/D] Leme  [B]/[E] Ancorar" % knots

# --- Pilhas coletáveis de Madeira, Tecido e Ferro ----------------------------

func _build_resource_catalog() -> void:
	_resources.clear()
	var spots := [
		# Madeira Nobre (margens do Lago Central, bosques humanos e Elysiania)
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-460, -210)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-500, -70)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-45, -620)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(110, -590)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-3070, 1340)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-2640, 460)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-780, -2010)},
		{"tipo": "madeira", "nome": "Madeira Nobre", "qtd": 2, "pos": Vector2(-2880, -1180)},
		# Fardos de Lona / Tecido (cais, mercados e estradas)
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(-480, -120)},
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(465, -190)},
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(-3120, 1480)},
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(-2540, 360)},
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(-630, -2170)},
		{"tipo": "tecido", "nome": "Fardo de Lona", "qtd": 2, "pos": Vector2(305, 195)},
		# Lingotes de Ferro (Lago Leste, Eldros, Ragnar e acampamentos)
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(470, -110)},
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(1820, -2210)},
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(2540, -1660)},
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(3060, 1690)},
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(-3290, 1340)},
		{"tipo": "ferro", "nome": "Lingotes de Ferro", "qtd": 2, "pos": Vector2(345, 115)},
	]
	for i in spots.size():
		var s: Dictionary = spots[i]
		_resources.append({
			"id": i, "tipo": s["tipo"], "nome": s["nome"], "qtd": s["qtd"],
			"pos": s["pos"], "node": null, "respawn": 0.0,
		})

func _update_resources_and_prompts(_dt: float) -> void:
	var tp := player.global_position
	var tp2 := Vector2(tp.x, tp.z)
	var best_res: Dictionary = {}
	var best_d := 5.8

	for r in _resources:
		var rp2: Vector2 = r["pos"]
		var d := tp2.distance_to(rp2)
		var node: Node3D = r["node"]
		if d < 175.0 and node == null:
			node = _spawn_resource_node(r)
			r["node"] = node
		elif d > 225.0 and node != null:
			node.queue_free()
			r["node"] = null
			node = null
		if node != null and float(r["respawn"]) <= 0.0 and d < best_d:
			best_d = d
			best_res = r

	_near_resource = best_res
	_near_boat = _boat_spawned and owns_boat() and tp.distance_to(_boat_pos) <= 12.0

	if _prompt_panel != null:
		if not _near_resource.is_empty():
			_prompt_panel.visible = true
			_prompt_label.text = "[E] Coletar %s (+%d)" % [String(_near_resource["nome"]), int(_near_resource["qtd"])]
		elif _near_boat:
			_prompt_panel.visible = true
			_prompt_label.text = "[E] / [B] Embarcar no Barco à Vela"
		else:
			_prompt_panel.visible = false

func _collect_resource(r: Dictionary) -> void:
	if profile == null:
		return
	var tipo := String(r["tipo"])
	var qtd := int(r["qtd"])
	profile.add_material(tipo, qtd)
	r["respawn"] = RESOURCE_RESPAWN
	if r["node"] != null:
		(r["node"] as Node3D).visible = false
	_near_resource = {}
	Sfx.play("item_pickup", player.global_position if player != null else Vector3.INF)
	profile_changed.emit()
	if not profile.owns_sailboat:
		status_message.emit("+%d %s! Barco: %s" % [qtd, String(r["nome"]), craft_progress_text()])
	else:
		status_message.emit("+%d %s coletado." % [qtd, String(r["nome"])])

func _spawn_resource_node(r: Dictionary) -> Node3D:
	var p2: Vector2 = r["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	var root := Node3D.new()
	root.position = Vector3(p2.x, gh, p2.y)
	var tipo := String(r["tipo"])
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.85
	var col := Color("#7d542d")
	if tipo == "madeira":
		mat.albedo_color = Color("#7a4f28")
		for k in 3:
			var log_mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.22; cyl.bottom_radius = 0.22; cyl.height = 1.9; cyl.radial_segments = 7
			log_mi.mesh = cyl; log_mi.material_override = mat
			log_mi.rotation.z = PI * 0.5
			log_mi.position = Vector3(0.0, 0.22 + (0.34 if k == 2 else 0.0), (float(k) - 0.5) * 0.42 if k < 2 else 0.0)
			log_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(log_mi)
	elif tipo == "tecido":
		col = Color("#f0e6c8")
		mat.albedo_color = col
		for k in 2:
			var roll := MeshInstance3D.new()
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.28; cyl.bottom_radius = 0.28; cyl.height = 1.35; cyl.radial_segments = 8
			roll.mesh = cyl; roll.material_override = mat
			roll.rotation = Vector3(PI * 0.5, float(k) * 0.4, 0.0)
			roll.position = Vector3((float(k) - 0.5) * 0.55, 0.28, 0.0)
			roll.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(roll)
	else:
		col = Color("#8fa4bd")
		mat.albedo_color = Color("#4a5566")
		mat.metallic = 0.65; mat.roughness = 0.42
		for k in 3:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(0.82, 0.24, 0.34)
			bar.mesh = bm; bar.material_override = mat
			bar.position = Vector3(0.0, 0.14 + (0.24 if k == 2 else 0.0), (float(k) - 0.5) * 0.38 if k < 2 else 0.0)
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(bar)

	var lbl := Label3D.new()
	lbl.text = "%s [E]" % String(r["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 4
	lbl.modulate = col.lightened(0.3)
	lbl.position.y = 1.35
	lbl.visibility_range_end = 26.0
	root.add_child(lbl)
	root.visible = float(r["respawn"]) <= 0.0
	add_child(root)
	return root

# --- Modelo 3D do Barco à Vela do Jogador + HUD ------------------------------

func _ensure_boat_visual() -> void:
	if _boat_root != null:
		return
	_boat_root = Node3D.new()
	_boat_root.name = "BarcoJogador"

	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color("#6e4320")
	hull_mat.roughness = 0.85
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#b88d42")
	trim_mat.roughness = 0.72
	var mast_mat := StandardMaterial3D.new()
	mast_mat.albedo_color = Color("#4a2f18")
	mast_mat.roughness = 0.90

	# Casco, proa, popa, bordas e banco do timoneiro.
	_add_boat_box(_boat_root, Vector3(0.0, 0.38, 0.0), Vector3(2.35, 0.78, 5.2), hull_mat)
	_add_boat_box(_boat_root, Vector3(0.0, 0.58, 2.85), Vector3(1.35, 0.65, 1.35), hull_mat)
	_add_boat_box(_boat_root, Vector3(0.0, 0.58, -2.70), Vector3(1.85, 0.68, 0.95), hull_mat)
	_add_boat_box(_boat_root, Vector3(-1.12, 0.84, 0.0), Vector3(0.16, 0.32, 5.1), trim_mat)
	_add_boat_box(_boat_root, Vector3(1.12, 0.84, 0.0), Vector3(0.16, 0.32, 5.1), trim_mat)
	_add_boat_box(_boat_root, Vector3(0.0, 0.76, -1.15), Vector3(1.9, 0.16, 0.65), trim_mat)
	# Mastro central.
	_add_boat_box(_boat_root, Vector3(0.0, 3.65, 0.35), Vector3(0.20, 6.2, 0.20), mast_mat)

	# Conjunto da vela principal + bujarrona (rotaciona com o leme).
	_sail_pivot = Node3D.new()
	_sail_pivot.position = Vector3(0.0, 1.4, 0.35)
	_boat_root.add_child(_sail_pivot)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var th_id := profile.sail_theme if profile != null else "classico"
	var th: Dictionary = SAIL_THEMES.get(th_id, SAIL_THEMES["classico"])
	st.set_color(th["main"] as Color)
	var a := Vector3(0.0, 4.95, 0.0)
	var b := Vector3(0.0, 0.15, 2.55)
	var c := Vector3(0.45, 0.15, -2.05)
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.set_color(th["crest"] as Color)
	var d := Vector3(0.12, 3.6, 0.0)
	var e := Vector3(0.12, 2.3, 1.15)
	var f := Vector3(0.32, 2.3, -0.95)
	st.add_vertex(d); st.add_vertex(e); st.add_vertex(f)
	st.add_vertex(d); st.add_vertex(f); st.add_vertex(e)
	st.generate_normals()
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smat.roughness = 0.86
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var smesh := st.commit()
	smesh.surface_set_material(0, smat)
	_sail_mesh_inst = MeshInstance3D.new()
	_sail_mesh_inst.mesh = smesh
	_sail_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sail_pivot.add_child(_sail_mesh_inst)

	# Lanterna de proa (acende automaticamente à noite).
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.14; sp.height = 0.28
	orb.mesh = sp
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(1.0, 0.88, 0.54)
	lmat.emission_enabled = true; lmat.emission = Color(1.0, 0.82, 0.45); lmat.emission_energy_multiplier = 2.6
	orb.material_override = lmat
	orb.position = Vector3(0.0, 1.55, 3.35)
	_boat_root.add_child(orb)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.85, 0.48)
	lt.light_energy = 1.8; lt.omni_range = 18.0; lt.shadow_enabled = false
	lt.position = Vector3(0.0, 1.75, 3.45)
	lt.set_meta("base_energy", 1.8); lt.set_meta("day_ratio", 0.05); lt.set_meta("flicker", 0.06)
	lt.add_to_group("night_light")
	_boat_root.add_child(lt)

	# Rastro de espuma branca na popa ao navegar.
	_wake_particles = GPUParticles3D.new()
	_wake_particles.position = Vector3(0.0, 0.12, -3.1)
	_wake_particles.amount = maxi(12, int(28 * Graphics.particle_scale))
	_wake_particles.lifetime = 1.35
	_wake_particles.emitting = false
	_wake_particles.visibility_aabb = AABB(Vector3(-8, -2, -16), Vector3(16, 4, 20))
	var wpm := ParticleProcessMaterial.new()
	wpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wpm.emission_box_extents = Vector3(0.85, 0.05, 0.3)
	wpm.direction = Vector3(0.0, 0.2, -1.0)
	wpm.spread = 28.0
	wpm.initial_velocity_min = 0.8; wpm.initial_velocity_max = 2.0
	wpm.gravity = Vector3(0.0, -0.4, 0.0)
	wpm.scale_min = 0.6; wpm.scale_max = 1.6
	_wake_particles.process_material = wpm
	var wq := QuadMesh.new(); wq.size = Vector2(0.85, 0.85)
	var wqm := StandardMaterial3D.new()
	wqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	wqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wqm.albedo_color = Color(0.92, 0.98, 1.0, 0.45)
	wq.material = wqm
	_wake_particles.draw_pass_1 = wq
	_boat_root.add_child(_wake_particles)

	add_child(_boat_root)

static func _add_boat_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 6
	add_child(_hud_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -210; _prompt_panel.offset_right = 210
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.036, 0.060, 0.88), AETHRA_THEME.AZURE, 8, 1))
	_prompt_panel.visible = false
	_hud_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(0.75, 0.94, 1.0))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_sail_hud = PanelContainer.new()
	_sail_hud.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sail_hud.offset_left = -280; _sail_hud.offset_right = 280
	_sail_hud.offset_top = -178; _sail_hud.offset_bottom = -144
	_sail_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sail_hud.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.022, 0.038, 0.064, 0.86), AETHRA_THEME.GOLD, 8, 1))
	_sail_hud.visible = false
	_hud_layer.add_child(_sail_hud)

	_sail_hud_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_sail_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sail_hud.add_child(_sail_hud_label)
