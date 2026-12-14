class_name MountRig
extends Node3D
## Sistema de montaria do jogador:
## - Cavalo articulado estilizado (4 pernas com joelhos, pescoço/cabeça, crina, cauda,
##   sela com manta real e arreios) com animações de passo, trote, galope e salto.
## - Carroça medieval real (Prop_Wagon.gltf) engatável e removível a qualquer momento,
##   com engate articulado (física de reboque nas curvas), alinhamento ao declive do
##   terreno, carga de caixotes e lanterna traseira.
##
## Eixo +Z = frente do cavalo (alinhado ao PlayerController).

const WAGON_PATH := "res://assets/packs/medieval_village/glTF/Prop_Wagon.gltf"
const CRATE_PATH := "res://assets/packs/medieval_village/glTF/Prop_Crate.gltf"

var world_map: WorldMap
var active := false
var wagon_attached := false
var parked := false
var parked_with_wagon := false
var _park_pos := Vector3.ZERO
var _park_yaw := 0.0

var _horse_root: Node3D
var _body_pivot: Node3D
var _neck_pivot: Node3D
var _tail_pivot: Node3D
var _saddle_seat: Node3D
var _park_label: Label3D
var _legs: Dictionary = {}   # key -> {hip: Node3D, knee: Node3D}
var _harness_bars: Node3D

var _wagon_root: Node3D      # top_level = true: reboque articulado no mundo
var _wagon_body: Node3D
var _wagon_seat: Node3D
var _wagon_yaw := 0.0
var _wagon_pos := Vector3.ZERO
var _wagon_pitch := 0.0
var _wagon_roll := 0.0

var _cloth_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _coat_mat: StandardMaterial3D

const HORSE_THEMES := {
	"real":      {"cloth": Color("#1f477a"), "trim": Color("#cfa444"), "coat": Color("#6b3c20")},
	"esmeralda": {"cloth": Color("#1e6e48"), "trim": Color("#d8c26a"), "coat": Color("#4a2d18")},
	"obsidiana": {"cloth": Color("#7c2214"), "trim": Color("#f07828"), "coat": Color("#262022")},
	"prata":     {"cloth": Color("#4e5a6b"), "trim": Color("#d2dce8"), "coat": Color("#544c48")},
	"sombrio":   {"cloth": Color("#4a2468"), "trim": Color("#b472e8"), "coat": Color("#231c2b")},
	"dourado":   {"cloth": Color("#9c1f28"), "trim": Color("#f5d25c"), "coat": Color("#c8b698")},
}

var _gait_t := 0.0
var _idle_t := 0.0
var _horse_pitch := 0.0

## Distância horizontal do eixo do engate (traseira do cavalo) até o centro da carroça.
const HITCH_BACK_OFFSET := 1.15
const WAGON_TRAIL_LEN := 1.78

func setup(p_map: WorldMap) -> void:
	world_map = p_map
	_build_horse()
	_build_wagon()
	set_mounted(false, false)

# --- Controle de estado -------------------------------------------------------

func set_mounted(p_mounted: bool, p_wagon: bool) -> void:
	var was_wagon := wagon_attached
	active = p_mounted
	wagon_attached = p_mounted and p_wagon
	if active:
		parked = false
	if _horse_root != null:
		if active:
			_horse_root.top_level = false
			_horse_root.position = Vector3.ZERO
			_horse_root.rotation = Vector3.ZERO
			_horse_root.visible = true
		elif not parked:
			_horse_root.visible = false
	if _park_label != null:
		_park_label.visible = parked and not active
	if _harness_bars != null:
		_harness_bars.visible = wagon_attached or (parked and parked_with_wagon)
	if _wagon_root != null:
		_wagon_root.visible = wagon_attached or (parked and parked_with_wagon)
		if wagon_attached and not was_wagon:
			_snap_wagon_behind_horse()

## Estaciona o cavalo (e opcionalmente a carroça) fisicamente no mundo, visível e interativo.
func park_at(world_pos: Vector3, yaw: float, with_wagon: bool) -> void:
	active = false
	wagon_attached = false
	parked = true
	parked_with_wagon = with_wagon
	var owner_node := get_parent() as Node3D
	var surf := _sample_surface_y(world_pos.x, world_pos.z, world_pos.y, 1.05, 6.0, owner_node)
	if bool(surf["hit"]):
		world_pos.y = float(surf["y"])
	_park_pos = world_pos
	_park_yaw = yaw
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var sf := _sample_surface_y(world_pos.x + fwd.x * 1.1, world_pos.z + fwd.z * 1.1, world_pos.y, 0.85, 2.2, owner_node)
	var sb := _sample_surface_y(world_pos.x - fwd.x * 1.1, world_pos.z - fwd.z * 1.1, world_pos.y, 0.85, 2.2, owner_node)
	var hf := float(sf["y"]) if (bool(sf["hit"]) and absf(float(sf["y"]) - world_pos.y) <= 1.1) else world_pos.y
	var hb := float(sb["y"]) if (bool(sb["hit"]) and absf(float(sb["y"]) - world_pos.y) <= 1.1) else world_pos.y
	_horse_pitch = clampf(-atan2(hf - hb, 2.2), -0.35, 0.35)
	if _horse_root != null:
		_horse_root.top_level = true
		_horse_root.global_position = world_pos
		_horse_root.global_rotation = Vector3(_horse_pitch, yaw, 0.0)
		_horse_root.visible = true
	if _harness_bars != null:
		_harness_bars.visible = with_wagon
	if _wagon_root != null:
		_wagon_root.visible = with_wagon
		if with_wagon:
			_snap_wagon_to_pose(world_pos, yaw)
	if _park_label != null:
		_refresh_park_label()
		_park_label.visible = true

## Oculta a montaria estacionada (ex.: se o jogador desmontou na água funda).
func hide_parked() -> void:
	parked = false
	if not active:
		if _horse_root != null:
			_horse_root.visible = false
		if _wagon_root != null:
			_wagon_root.visible = false
		if _park_label != null:
			_park_label.visible = false

func parked_position() -> Vector3:
	return _park_pos

func parked_yaw() -> float:
	return _park_yaw

func distance_to_parked(world_pos: Vector3) -> float:
	if not parked:
		return INF
	var d := world_pos.distance_to(_park_pos)
	if parked_with_wagon and _wagon_root != null:
		d = minf(d, world_pos.distance_to(_wagon_pos))
	return d

## Aplica paleta de manta/armadura/pelagem escolhida na loja.
func apply_horse_theme(theme_id: String) -> void:
	var th: Dictionary = HORSE_THEMES.get(theme_id, HORSE_THEMES["real"])
	if _cloth_mat != null:
		_cloth_mat.albedo_color = th["cloth"] as Color
	if _gold_mat != null:
		_gold_mat.albedo_color = th["trim"] as Color
	if _coat_mat != null:
		_coat_mat.albedo_color = th["coat"] as Color

func _refresh_park_label() -> void:
	if _park_label == null:
		return
	var k_m := Settings.key_label(&"toggle_mount")
	var k_w := Settings.key_label(&"toggle_wagon")
	if parked_with_wagon:
		_park_label.text = "Cavalo e Carroça\n[E] ou [%s] Dirigir com Carroça  ·  [%s] Só Cavalo" % [k_w, k_m]
	else:
		_park_label.text = "Cavalo de Montaria\n[E] ou [%s] Montar  ·  [%s] Engatar Carroça" % [k_m, k_w]

## Animação suave de respiração e cauda enquanto o cavalo aguarda estacionado na cidade.
func update_parked(delta: float) -> void:
	if not parked or active or _body_pivot == null:
		return
	_idle_t += delta
	var damp := clampf(delta * 8.0, 0.0, 1.0)
	for key in _legs:
		var l: Dictionary = _legs[key]
		(l["hip"] as Node3D).rotation.x = lerpf((l["hip"] as Node3D).rotation.x, 0.0, damp)
		(l["knee"] as Node3D).rotation.x = lerpf((l["knee"] as Node3D).rotation.x, 0.0, damp)
	_body_pivot.position.y = 1.24 + sin(_idle_t * 2.0) * 0.015
	_body_pivot.rotation.x = 0.0
	if _neck_pivot != null:
		_neck_pivot.rotation.x = lerpf(_neck_pivot.rotation.x, sin(_idle_t * 1.1) * 0.08, damp)
	if _tail_pivot != null:
		_tail_pivot.rotation.x = -0.18 + sin(_idle_t * 2.3) * 0.10
		_tail_pivot.rotation.z = sin(_idle_t * 1.7) * 0.14

func _snap_wagon_behind_horse() -> void:
	var parent_3d := get_parent() as Node3D
	if parent_3d == null or _wagon_root == null:
		return
	var fwd := parent_3d.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()
	_snap_wagon_to_pose(parent_3d.global_position, atan2(fwd.x, fwd.z))

func _snap_wagon_to_pose(horse_pos: Vector3, horse_yaw: float) -> void:
	if _wagon_root == null:
		return
	var owner_node := get_parent() as Node3D
	var fwd := Vector3(sin(horse_yaw), 0.0, cos(horse_yaw))
	_wagon_yaw = horse_yaw
	var hitch := horse_pos - fwd * HITCH_BACK_OFFSET
	var wp := hitch - fwd * WAGON_TRAIL_LEN
	var surf := _sample_surface_y(wp.x, wp.z, horse_pos.y, 1.0, 6.0, owner_node)
	if bool(surf["hit"]) and float(surf["y"]) >= horse_pos.y - 2.0:
		wp.y = float(surf["y"])
	elif world_map != null:
		wp.y = maxf(world_map.get_height(wp.x, wp.z), horse_pos.y - 0.15)
	else:
		wp.y = horse_pos.y
	_wagon_pos = wp
	var att := _sample_wagon_attitude(wp, _wagon_yaw, owner_node)
	_wagon_pitch = float(att["pitch"])
	_wagon_roll = float(att["roll"])
	_wagon_root.global_position = _wagon_pos
	_wagon_root.rotation = Vector3(_wagon_pitch, _wagon_yaw, _wagon_roll)

## Retorna o Transform3D global onde o modelo do jogador deve sentar (sela ou boleia da carroça).
func seat_global_transform() -> Transform3D:
	if wagon_attached and _wagon_seat != null:
		return _wagon_seat.global_transform
	if _saddle_seat != null:
		return _saddle_seat.global_transform
	return global_transform

## Atualiza animação do cavalo, alinhamento ao terreno e física articulada da carroça.
func update_rig(delta: float, planar_speed: float, in_air: bool, owner_body: Node3D) -> void:
	if not active or owner_body == null:
		return
	_idle_t += delta

	# Alinha a inclinação longitudinal do cavalo com a superfície física real (terreno, pontes, rampas e píeres).
	if not in_air:
		var fwd := owner_body.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
			var p := owner_body.global_position
			var sf := _sample_surface_y(p.x + fwd.x * 1.1, p.z + fwd.z * 1.1, p.y, 0.85, 2.4, owner_body)
			var sb := _sample_surface_y(p.x - fwd.x * 1.1, p.z - fwd.z * 1.1, p.y, 0.85, 2.4, owner_body)
			var hf := float(sf["y"]) if (bool(sf["hit"]) and absf(float(sf["y"]) - p.y) <= 1.15) else p.y
			var hb := float(sb["y"]) if (bool(sb["hit"]) and absf(float(sb["y"]) - p.y) <= 1.15) else p.y
			var want_p := clampf(-atan2(hf - hb, 2.2), -0.42, 0.42)
			_horse_pitch = lerpf(_horse_pitch, want_p, clampf(delta * 10.0, 0.0, 1.0))
	else:
		_horse_pitch = lerpf(_horse_pitch, -0.22, clampf(delta * 6.0, 0.0, 1.0))
	_horse_root.rotation.x = _horse_pitch

	# Animação das 4 pernas com joelhos articulados + tronco + pescoço + cauda.
	var fl: Dictionary = _legs["fl"]
	var fr: Dictionary = _legs["fr"]
	var bl: Dictionary = _legs["bl"]
	var br: Dictionary = _legs["br"]

	var bounce := 0.0
	var body_pitch := 0.0
	var neck_pitch := 0.0

	if in_air:
		(fl["hip"] as Node3D).rotation.x = -0.75
		(fl["knee"] as Node3D).rotation.x = 1.05
		(fr["hip"] as Node3D).rotation.x = -0.65
		(fr["knee"] as Node3D).rotation.x = 0.95
		(bl["hip"] as Node3D).rotation.x = 0.65
		(bl["knee"] as Node3D).rotation.x = 0.25
		(br["hip"] as Node3D).rotation.x = 0.55
		(br["knee"] as Node3D).rotation.x = 0.25
		neck_pitch = 0.22
		_tail_pivot.rotation.x = -0.75
	elif planar_speed > 0.35:
		var gallop := planar_speed > 11.5
		var rate := clampf(planar_speed * (0.95 if gallop else 1.05), 4.0, 17.0)
		_gait_t += delta * rate
		if gallop:
			# Galope vigoroso: dianteiras adiantadas + traseiras empurrando com flexão real de joelho.
			_pose_leg(fl, _gait_t, 0.85, 0.95)
			_pose_leg(fr, _gait_t + 0.45, 0.85, 0.95)
			_pose_leg(bl, _gait_t + PI, 0.88, 0.75)
			_pose_leg(br, _gait_t + PI + 0.45, 0.88, 0.75)
			bounce = absf(sin(_gait_t)) * 0.16
			body_pitch = cos(_gait_t) * 0.11
			neck_pitch = 0.24 + sin(_gait_t) * 0.12
			_tail_pivot.rotation.x = -0.78 + sin(_gait_t * 2.0) * 0.12
		else:
			# Passo / trote diagonal (FL+BR vs FR+BL).
			var amp := clampf(planar_speed / 10.0, 0.35, 0.70)
			_pose_leg(fl, _gait_t, amp, amp * 0.9)
			_pose_leg(br, _gait_t, amp, amp * 0.75)
			_pose_leg(fr, _gait_t + PI, amp, amp * 0.9)
			_pose_leg(bl, _gait_t + PI, amp, amp * 0.75)
			bounce = absf(sin(_gait_t)) * 0.07 * amp
			body_pitch = sin(_gait_t * 2.0) * 0.03
			neck_pitch = 0.08 + sin(_gait_t) * 0.07
			_tail_pivot.rotation.x = -0.35 + sin(_gait_t) * 0.12
	else:
		# Parado: respiração suave, aceno ocasional da cabeça e balanço leve da cauda.
		var damp := clampf(delta * 10.0, 0.0, 1.0)
		for key in _legs:
			var l: Dictionary = _legs[key]
			(l["hip"] as Node3D).rotation.x = lerpf((l["hip"] as Node3D).rotation.x, 0.0, damp)
			(l["knee"] as Node3D).rotation.x = lerpf((l["knee"] as Node3D).rotation.x, 0.0, damp)
		bounce = sin(_idle_t * 2.0) * 0.015
		neck_pitch = sin(_idle_t * 1.1) * 0.07
		_tail_pivot.rotation.x = -0.18 + sin(_idle_t * 2.3) * 0.10
		_tail_pivot.rotation.z = sin(_idle_t * 1.7) * 0.14

	_body_pivot.position.y = 1.24 + bounce
	_body_pivot.rotation.x = body_pitch
	_neck_pivot.rotation.x = lerpf(_neck_pivot.rotation.x, neck_pitch, clampf(delta * 10.0, 0.0, 1.0))

	if wagon_attached:
		_update_wagon_trailer(delta, owner_body, in_air)

func _pose_leg(leg: Dictionary, phase: float, hip_amp: float, knee_amp: float) -> void:
	var hip: Node3D = leg["hip"]
	var knee: Node3D = leg["knee"]
	var s := sin(phase)
	var c := cos(phase)
	hip.rotation.x = s * hip_amp
	# Joelho dobra ao recolher a pata (fase positiva do cosseno) e estende no apoio.
	knee.rotation.x = maxf(0.0, -c) * knee_amp

## Consulta a superfície física caminhável (pontes, rampas, plataformas, terreno) em (wx, wz).
## Começa ligeiramente acima de ref_y com hit_from_inside = false para nunca grudar em
## guarda-corpos de pontes, troncos ou tetos acima do jogador.
func _sample_surface_y(wx: float, wz: float, ref_y: float, max_up: float = 0.90,
		max_down: float = 12.0, owner_body: Node3D = null) -> Dictionary:
	var terrain_y := world_map.get_height(wx, wz) if world_map != null else ref_y
	if is_inside_tree():
		var w3 := get_world_3d()
		if w3 != null:
			var space := w3.direct_space_state
			if space != null:
				var y_from := ref_y + max_up
				var y_to := minf(ref_y - max_down, terrain_y - 1.5)
				var q := PhysicsRayQueryParameters3D.create(
					Vector3(wx, y_from, wz),
					Vector3(wx, y_to, wz),
					CombatLayers.WORLD
				)
				q.hit_from_inside = false
				var excl: Array[RID] = []
				if owner_body is CollisionObject3D:
					excl.append((owner_body as CollisionObject3D).get_rid())
				else:
					var par := get_parent()
					if par is CollisionObject3D:
						excl.append((par as CollisionObject3D).get_rid())
				if not excl.is_empty():
					q.exclude = excl
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					var hit_n: Vector3 = hit.get("normal", Vector3.UP)
					var hit_p: Vector3 = hit.get("position", Vector3.ZERO)
					if hit_n.y >= 0.52 and hit_p.y <= y_from - 0.05:
						return {"hit": true, "y": hit_p.y}
	return {"hit": false, "y": terrain_y}

## Atalho público para alinhar montaria ou jogador ao piso físico real (inclusive em cima de pontes).
func sample_ground_y(wx: float, wz: float, ref_y: float, owner_body: Node3D = null) -> float:
	var surf := _sample_surface_y(wx, wz, ref_y, 1.05, 8.0, owner_body)
	return float(surf["y"])

func _sample_wagon_attitude(center: Vector3, yaw: float, owner_body: Node3D) -> Dictionary:
	var wf := Vector2(sin(yaw), cos(yaw))
	var wr := Vector2(wf.y, -wf.x)
	var sf := _sample_surface_y(center.x + wf.x * 1.25, center.z + wf.y * 1.25, center.y, 0.80, 2.2, owner_body)
	var sb := _sample_surface_y(center.x - wf.x * 1.25, center.z - wf.y * 1.25, center.y, 0.80, 2.2, owner_body)
	var sl := _sample_surface_y(center.x - wr.x * 0.85, center.z - wr.y * 0.85, center.y, 0.70, 2.0, owner_body)
	var sr := _sample_surface_y(center.x + wr.x * 0.85, center.z + wr.y * 0.85, center.y, 0.70, 2.0, owner_body)
	var hf := float(sf["y"]) if (bool(sf["hit"]) and absf(float(sf["y"]) - center.y) <= 1.05) else center.y
	var hb := float(sb["y"]) if (bool(sb["hit"]) and absf(float(sb["y"]) - center.y) <= 1.05) else center.y
	var hl := float(sl["y"]) if (bool(sl["hit"]) and absf(float(sl["y"]) - center.y) <= 0.90) else center.y
	var hr := float(sr["y"]) if (bool(sr["hit"]) and absf(float(sr["y"]) - center.y) <= 0.90) else center.y
	return {
		"pitch": clampf(-atan2(hf - hb, 2.5), -0.40, 0.40),
		"roll": clampf(atan2(hr - hl, 1.7), -0.28, 0.28),
	}

func _update_wagon_trailer(delta: float, owner_body: Node3D, in_air: bool = false) -> void:
	if _wagon_root == null:
		return
	var fwd := owner_body.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()

	var hitch := owner_body.global_position - fwd * HITCH_BACK_OFFSET
	var to_hitch := Vector2(hitch.x - _wagon_pos.x, hitch.z - _wagon_pos.z)
	var dist := to_hitch.length()
	var teleported := dist > 16.0
	if dist > 0.05:
		var dir2 := to_hitch / dist
		var target_yaw := atan2(dir2.x, dir2.y)
		# Evita jackknife extremo mantendo o ângulo entre cavalo e carroça natural (<= 72°).
		var horse_yaw := atan2(fwd.x, fwd.z)
		var rel := wrapf(target_yaw - horse_yaw, -PI, PI)
		rel = clampf(rel, -1.25, 1.25)
		_wagon_yaw = horse_yaw + rel
		var pull_dir := Vector2(sin(_wagon_yaw), cos(_wagon_yaw))
		_wagon_pos.x = hitch.x - pull_dir.x * WAGON_TRAIL_LEN
		_wagon_pos.z = hitch.z - pull_dir.y * WAGON_TRAIL_LEN

	var horse_y := owner_body.global_position.y
	var horse_terrain_y := world_map.get_height(owner_body.global_position.x, owner_body.global_position.z) if world_map != null else horse_y
	var horse_elevated := (not in_air) and (horse_y > horse_terrain_y + 0.55)
	var ref_y := horse_y if (in_air or teleported) else maxf(_wagon_pos.y, horse_y)
	var max_up := 0.85

	var c_surf := _sample_surface_y(_wagon_pos.x, _wagon_pos.z, ref_y, max_up, 12.0, owner_body)
	var wy := float(c_surf["y"])

	if not in_air:
		# Se o centro da carroça passar momentaneamente pela borda de uma ponte ou rampa,
		# sonda o eixo e o engate para manter as rodas apoiadas no tabuleiro em vez de cair no cânion.
		if (not bool(c_surf["hit"])) or wy < horse_y - 1.85:
			var wf := Vector2(sin(_wagon_yaw), cos(_wagon_yaw))
			var wr := Vector2(wf.y, -wf.x)
			var mid_hitch := Vector2(
				lerpf(_wagon_pos.x, hitch.x, 0.45),
				lerpf(_wagon_pos.z, hitch.z, 0.45)
			)
			var probes := [
				mid_hitch,
				Vector2(_wagon_pos.x - wr.x * 0.65, _wagon_pos.z - wr.y * 0.65),
				Vector2(_wagon_pos.x + wr.x * 0.65, _wagon_pos.z + wr.y * 0.65),
			]
			var found_support := false
			var best_y := -INF
			for pr in probes:
				var ps := _sample_surface_y(pr.x, pr.y, ref_y, max_up, 4.0, owner_body)
				if bool(ps["hit"]) and float(ps["y"]) >= horse_y - 1.85:
					found_support = true
					best_y = maxf(best_y, float(ps["y"]))
			if found_support:
				wy = best_y
			elif horse_elevated and wy < horse_y - 1.25:
				wy = horse_y - 0.10
	else:
		# Caindo no ar (ex.: ponte desabou ou desceu penhasco): carroça cai junto com o cavalo.
		if wy < horse_y - 0.65:
			wy = horse_y - 0.30

	var want_pitch := 0.0
	var want_roll := 0.0
	if not in_air:
		var att := _sample_wagon_attitude(Vector3(_wagon_pos.x, wy, _wagon_pos.z), _wagon_yaw, owner_body)
		want_pitch = float(att["pitch"])
		want_roll = float(att["roll"])

	if teleported:
		_wagon_pos.y = wy
		_wagon_pitch = want_pitch
		_wagon_roll = want_roll
	else:
		_wagon_pos.y = lerpf(_wagon_pos.y, wy, clampf(delta * 18.0, 0.0, 1.0))
		_wagon_pitch = lerpf(_wagon_pitch, want_pitch, clampf(delta * 10.0, 0.0, 1.0))
		_wagon_roll = lerpf(_wagon_roll, want_roll, clampf(delta * 10.0, 0.0, 1.0))
	_wagon_root.global_position = _wagon_pos
	_wagon_root.rotation = Vector3(_wagon_pitch, _wagon_yaw, _wagon_roll)

# --- Construção visual do cavalo ----------------------------------------------

func _build_horse() -> void:
	_horse_root = Node3D.new()
	_horse_root.name = "Cavalo"
	add_child(_horse_root)

	_coat_mat = _mat(Color("#6b3c20"), 0.82)
	var coat_mat := _coat_mat
	var dark_mat := _mat(Color("#24150d"), 0.88)
	var blaze_mat := _mat(Color("#e6dcc9"), 0.85)
	var leather_mat := _mat(Color("#3a2212"), 0.72)
	_cloth_mat = _mat(Color("#1f477a"), 0.84)
	var cloth_mat := _cloth_mat
	_gold_mat = _mat(Color("#cfa444"), 0.38, 0.45)
	var gold_mat := _gold_mat

	_body_pivot = Node3D.new()
	_body_pivot.position = Vector3(0.0, 1.24, 0.0)
	_horse_root.add_child(_body_pivot)

	# Placa flutuante visível enquanto o cavalo/carroça está estacionado na cidade ou estrada.
	_park_label = Label3D.new()
	_park_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_park_label.font_size = 26
	_park_label.pixel_size = 0.0085
	_park_label.outline_size = 6
	_park_label.modulate = Color(1.0, 0.90, 0.45)
	_park_label.position = Vector3(0.0, 2.75, 0.0)
	_park_label.visible = false
	_horse_root.add_child(_park_label)

	# Tronco, peito musculoso e garupa.
	_box(_body_pivot, Vector3(0.68, 0.64, 1.58), coat_mat, Vector3(0.0, 0.0, 0.0), true)
	_box(_body_pivot, Vector3(0.64, 0.56, 0.48), coat_mat, Vector3(0.0, 0.04, 0.68), true)
	_box(_body_pivot, Vector3(0.64, 0.58, 0.46), coat_mat, Vector3(0.0, 0.03, -0.68), true)

	# Manta azul-real, sela de couro, arção dianteiro/traseiro e estribos.
	_box(_body_pivot, Vector3(0.74, 0.36, 0.78), cloth_mat, Vector3(0.0, 0.18, -0.04), false)
	_box(_body_pivot, Vector3(0.76, 0.06, 0.80), gold_mat, Vector3(0.0, 0.02, -0.04), false)
	_box(_body_pivot, Vector3(0.58, 0.12, 0.56), leather_mat, Vector3(0.0, 0.36, -0.05), false)
	_box(_body_pivot, Vector3(0.52, 0.16, 0.12), leather_mat, Vector3(0.0, 0.44, 0.20), false)
	_box(_body_pivot, Vector3(0.52, 0.18, 0.12), leather_mat, Vector3(0.0, 0.45, -0.30), false)
	# Alforjes laterais de viagem.
	_box(_body_pivot, Vector3(0.16, 0.30, 0.36), leather_mat, Vector3(-0.42, 0.06, -0.44), false)
	_box(_body_pivot, Vector3(0.16, 0.30, 0.36), leather_mat, Vector3(0.42, 0.06, -0.44), false)

	# Arreios da carroça (peitoral e tirantes visíveis quando a carroça está engatada).
	_harness_bars = Node3D.new()
	_body_pivot.add_child(_harness_bars)
	_box(_harness_bars, Vector3(0.74, 0.14, 0.14), leather_mat, Vector3(0.0, 0.04, 0.88), false)
	_box(_harness_bars, Vector3(0.06, 0.08, 2.05), leather_mat, Vector3(-0.42, -0.02, -0.18), false)
	_box(_harness_bars, Vector3(0.06, 0.08, 2.05), leather_mat, Vector3(0.42, -0.02, -0.18), false)

	# Ponto de assento da sela (compensando a altura do quadril em UAL1/Sitting_Idle ~0,48 m).
	_saddle_seat = Node3D.new()
	_saddle_seat.position = Vector3(0.0, -0.04, -0.05)
	_body_pivot.add_child(_saddle_seat)

	# Pescoço articulado, cabeça, focinho, orelhas, crina e rédeas.
	_neck_pivot = Node3D.new()
	_neck_pivot.position = Vector3(0.0, 0.24, 0.72)
	_body_pivot.add_child(_neck_pivot)
	_box(_neck_pivot, Vector3(0.32, 0.74, 0.38), coat_mat, Vector3(0.0, 0.32, 0.14), true, Vector3(0.32, 0.0, 0.0))
	_box(_neck_pivot, Vector3(0.11, 0.68, 0.18), dark_mat, Vector3(0.0, 0.36, -0.04), false, Vector3(0.32, 0.0, 0.0))
	_box(_neck_pivot, Vector3(0.30, 0.30, 0.56), coat_mat, Vector3(0.0, 0.68, 0.38), true, Vector3(0.18, 0.0, 0.0))
	_box(_neck_pivot, Vector3(0.24, 0.22, 0.28), dark_mat, Vector3(0.0, 0.62, 0.68), false, Vector3(0.18, 0.0, 0.0))
	# Mancha branca estilizada na testa.
	_box(_neck_pivot, Vector3(0.08, 0.06, 0.34), blaze_mat, Vector3(0.0, 0.80, 0.44), false, Vector3(0.18, 0.0, 0.0))
	# Orelhas + cabeçada de couro.
	_box(_neck_pivot, Vector3(0.07, 0.18, 0.08), coat_mat, Vector3(-0.11, 0.88, 0.22), false, Vector3(-0.12, 0.0, 0.18))
	_box(_neck_pivot, Vector3(0.07, 0.18, 0.08), coat_mat, Vector3(0.11, 0.88, 0.22), false, Vector3(-0.12, 0.0, -0.18))
	_box(_neck_pivot, Vector3(0.33, 0.06, 0.08), leather_mat, Vector3(0.0, 0.68, 0.58), false)
	_box(_neck_pivot, Vector3(0.05, 0.05, 0.05), gold_mat, Vector3(-0.17, 0.65, 0.58), false)
	_box(_neck_pivot, Vector3(0.05, 0.05, 0.05), gold_mat, Vector3(0.17, 0.65, 0.58), false)

	# Cauda articulada.
	_tail_pivot = Node3D.new()
	_tail_pivot.position = Vector3(0.0, 0.16, -0.92)
	_body_pivot.add_child(_tail_pivot)
	_box(_tail_pivot, Vector3(0.14, 0.72, 0.16), dark_mat, Vector3(0.0, -0.34, -0.06), false, Vector3(0.20, 0.0, 0.0))

	# 4 pernas com articulação dupla (quadril/ombro + joelho + meia branca + casco).
	var leg_defs := {
		"fl": Vector3(-0.23, -0.10, 0.64),
		"fr": Vector3(0.23, -0.10, 0.64),
		"bl": Vector3(-0.23, -0.10, -0.64),
		"br": Vector3(0.23, -0.10, -0.64),
	}
	for key in leg_defs:
		var hip := Node3D.new()
		hip.position = leg_defs[key]
		_body_pivot.add_child(hip)
		_box(hip, Vector3(0.16, 0.58, 0.18), coat_mat, Vector3(0.0, -0.28, 0.0), false)
		var knee := Node3D.new()
		knee.position = Vector3(0.0, -0.56, 0.0)
		hip.add_child(knee)
		_box(knee, Vector3(0.12, 0.44, 0.13), coat_mat, Vector3(0.0, -0.22, 0.0), false)
		_box(knee, Vector3(0.125, 0.12, 0.135), blaze_mat, Vector3(0.0, -0.44, 0.0), false)
		_box(knee, Vector3(0.14, 0.10, 0.16), dark_mat, Vector3(0.0, -0.54, 0.01), false)
		_legs[key] = {"hip": hip, "knee": knee}

# --- Construção visual da carroça medieval real -------------------------------

func _build_wagon() -> void:
	_wagon_root = Node3D.new()
	_wagon_root.name = "CarrocaMontaria"
	_wagon_root.top_level = true
	add_child(_wagon_root)

	_wagon_body = Node3D.new()
	_wagon_root.add_child(_wagon_body)

	# Carrega o Prop_Wagon.gltf real do kit medieval.
	# No glTF: varais dianteiros vão até z = +0,87 e caçamba vai de -1,10 até -3,15.
	# Deslocando +1,15 em Z, os varais alcançam z = +2,02 (conectando exatamente no engate atrás do cavalo!).
	var wagon_scene := AssetLoader.load_scene(WAGON_PATH)
	if wagon_scene != null:
		var inst: Node3D = wagon_scene.instantiate()
		inst.position = Vector3(0.0, 0.0, 1.15)
		_set_gi_off(inst)
		_wagon_body.add_child(inst)
	else:
		# Fallback procedural caso o arquivo não exista.
		_box(_wagon_body, Vector3(1.8, 0.9, 2.4), _mat(Color("#5c3a21"), 0.85), Vector3(0.0, 0.85, -0.5), true)

	# Banco do condutor (boleia) apoiado na frente da caçamba (topo em y = 1,01 m).
	var wood_mat := _mat(Color("#4f331d"), 0.88)
	_box(_wagon_body, Vector3(1.52, 0.10, 0.44), wood_mat, Vector3(0.0, 0.96, 0.05), false)
	_wagon_seat = Node3D.new()
	_wagon_seat.position = Vector3(0.0, 0.54, 0.14)
	_wagon_body.add_child(_wagon_seat)

	# Carga de suprimentos na caçamba (caixotes reais do kit).
	var crate_scene := AssetLoader.load_scene(CRATE_PATH)
	if crate_scene != null:
		for spec in [
			{"pos": Vector3(-0.36, 0.56, -0.95), "rot": 0.15, "sc": 0.58},
			{"pos": Vector3(0.34, 0.56, -1.10), "rot": -0.22, "sc": 0.54},
		]:
			var cr: Node3D = crate_scene.instantiate()
			cr.position = spec["pos"]
			cr.rotation.y = float(spec["rot"])
			var s: float = float(spec["sc"])
			cr.scale = Vector3(s, s, s)
			_set_gi_off(cr)
			_wagon_body.add_child(cr)

	# Lanterna quente pendurada na lateral dianteira da carroça (ilumina a estrada à noite).
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12
	sp.height = 0.24
	orb.mesh = sp
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(1.0, 0.84, 0.45)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.78, 0.35)
	lmat.emission_energy_multiplier = 2.6
	orb.material_override = lmat
	orb.position = Vector3(0.86, 1.38, 0.12)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wagon_body.add_child(orb)

	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.80, 0.44)
	lamp.light_energy = 1.3
	lamp.omni_range = 14.0
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 60.0
	lamp.distance_fade_length = 20.0
	lamp.position = Vector3(0.88, 1.42, 0.18)
	_wagon_body.add_child(lamp)

func _set_gi_off(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for c in node.get_children():
		_set_gi_off(c)

func _mat(col: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	m.metallic_specular = 0.12 if met == 0.0 else 0.5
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
