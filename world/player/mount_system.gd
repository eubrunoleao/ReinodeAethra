class_name MountRig
extends Node3D
## Sistema de montaria do jogador:
## - Cavalo articulado estilizado (4 pernas com joelhos, pescoço/cabeça, crina, cauda,
##   sela com manta real e arreios) com animações de passo, trote, galope e salto.
## - Carruagem/carroça medieval elevada de 4 rodas raiadas giratórias (eixo dianteiro
##   esterçável, molas de ferro forjado, varais ligados aos arreios, boleia estofada,
##   toldo arqueado em lona com arcos de madeira, carga de caixotes/barril e lanternas
##   de ferro forjado), com física de reboque articulado e alinhamento a pontes e terreno.
##
## Eixo +Z = frente do cavalo (alinhado ao PlayerController).

const CRATE_PATH := "res://assets/packs/medieval_village/glTF/Prop_Crate.gltf"
const WOOD_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_WoodTrim_BaseColor.png"
const WOOD_TEX_NORMAL := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Normal.png"
const WOOD_TEX_ROUGH := "res://assets/packs/medieval_village/glTF/T_WoodTrim_Roughness.png"
const METAL_TEX_ALBEDO := "res://assets/packs/medieval_village/glTF/T_MetalOrnaments_BaseColor.png"
const METAL_TEX_ROUGH := "res://assets/packs/medieval_village/glTF/T_MetalOrnaments_Roughness.png"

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
var _wagon_body: Node3D      # superestrutura suspensa sobre as molas
var _wagon_seat: Node3D
var _front_axle_pivot: Node3D
var _front_wheels: Array[Node3D] = []
var _rear_wheels: Array[Node3D] = []
var _wagon_yaw := 0.0
var _wagon_pos := Vector3.ZERO
var _wagon_pitch := 0.0
var _wagon_roll := 0.0
var _front_steer := 0.0
var _wheel_angle_front := 0.0
var _wheel_angle_rear := 0.0
var _wagon_bounce_t := 0.0

var _cloth_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _coat_mat: StandardMaterial3D
var _last_horse_theme: String = "real"

var species_id: String = "cavalo"
var _wolf_parts: Node3D
var _lizard_parts: Node3D
var _griffin_parts: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _wing_t: float = 0.0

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
const WAGON_TRAIL_LEN := 2.02
const WAGON_FRONT_WHEEL_R := 0.44
const WAGON_REAR_WHEEL_R := 0.56

func setup(p_map: WorldMap) -> void:
	world_map = p_map
	_build_horse()
	_build_wagon()
	set_mounted(false, false)

## Modo selvagem (santuários de doma): monta apenas a criatura articulada completa, sem carroça nem física.
func setup_wild(sp_id: String) -> void:
	_build_horse()
	set_mount_species(sp_id)
	active = false
	parked = false
	if _horse_root != null:
		_horse_root.top_level = false
		_horse_root.position = Vector3.ZERO
		_horse_root.rotation = Vector3.ZERO
		_horse_root.visible = true
	if _harness_bars != null:
		_harness_bars.visible = false
	if _park_label != null:
		_park_label.visible = false

## Animação orgânica da criatura selvagem aguardando doma (respiração, cabeça, cauda e asas do Grifo).
func update_wild(delta: float) -> void:
	if _body_pivot == null:
		return
	_idle_t += delta
	_body_pivot.position.y = 1.24 + sin(_idle_t * 2.2) * 0.025
	if _neck_pivot != null:
		_neck_pivot.rotation.x = sin(_idle_t * 1.45) * 0.08
		_neck_pivot.rotation.y = sin(_idle_t * 0.72) * 0.22
	if _tail_pivot != null:
		_tail_pivot.rotation.z = sin(_idle_t * 2.6) * 0.16
	if species_id == "grifo" and _wing_l != null and _wing_r != null:
		_wing_t += delta * 2.8
		var fl := 0.24 + sin(_wing_t) * 0.34
		_wing_l.rotation.z = fl
		_wing_r.rotation.z = -fl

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
	_last_horse_theme = theme_id
	if species_id != "cavalo":
		return
	var th: Dictionary = HORSE_THEMES.get(theme_id, HORSE_THEMES["real"])
	if _cloth_mat != null:
		_cloth_mat.albedo_color = th["cloth"] as Color
	if _gold_mat != null:
		_gold_mat.albedo_color = th["trim"] as Color
	if _coat_mat != null:
		_coat_mat.albedo_color = th["coat"] as Color

## Troca o modelo 3D ativo da montaria: "cavalo" | "lobo" | "lagarto" | "grifo".
func set_mount_species(sp_id: String) -> void:
	species_id = sp_id
	if _wolf_parts != null:
		_wolf_parts.visible = (sp_id == "lobo")
	if _lizard_parts != null:
		_lizard_parts.visible = (sp_id == "lagarto")
	if _griffin_parts != null:
		_griffin_parts.visible = (sp_id == "grifo")
	if sp_id == "cavalo":
		apply_horse_theme(_last_horse_theme)
	elif sp_id == "lobo":
		if _coat_mat != null: _coat_mat.albedo_color = Color("#20182c")
		if _cloth_mat != null: _cloth_mat.albedo_color = Color("#4a2468")
		if _gold_mat != null: _gold_mat.albedo_color = Color("#8658e8")
	elif sp_id == "lagarto":
		if _coat_mat != null: _coat_mat.albedo_color = Color("#2e1e1c")
		if _cloth_mat != null: _cloth_mat.albedo_color = Color("#8c2814")
		if _gold_mat != null: _gold_mat.albedo_color = Color("#ff6a18")
	elif sp_id == "grifo":
		if _coat_mat != null: _coat_mat.albedo_color = Color("#d8cbb2")
		if _cloth_mat != null: _cloth_mat.albedo_color = Color("#26527c")
		if _gold_mat != null: _gold_mat.albedo_color = Color("#f0c848")
	_refresh_park_label()

func _species_display_name() -> String:
	match species_id:
		"lobo": return "Lobo Sombrio"
		"lagarto": return "Lagarto de Magma"
		"grifo": return "Grifo Alpino"
	return "Cavalo"

func _refresh_park_label() -> void:
	if _park_label == null:
		return
	var k_m := Settings.key_label(&"toggle_mount")
	var k_w := Settings.key_label(&"toggle_wagon")
	var sp_nm := _species_display_name()
	if parked_with_wagon:
		_park_label.text = "%s e Carroça\n[E] ou [%s] Dirigir com Carroça  ·  [%s] Só Montaria" % [sp_nm, k_w, k_m]
	else:
		_park_label.text = "%s\n[E] ou [%s] Montar  ·  [%s] Engatar Carroça  ·  [F11] Trocar" % [sp_nm, k_m, k_w]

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
	_front_steer = 0.0
	if _front_axle_pivot != null:
		_front_axle_pivot.rotation.y = 0.0
	if _wagon_body != null:
		_wagon_body.position.y = 0.0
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

	# Animação de batida de asas do Grifo Alpino (bate vigorosamente no ar e recolhe no solo).
	if species_id == "grifo" and _wing_l != null and _wing_r != null:
		_wing_t += delta * (9.5 if in_air else 2.2)
		var flap := sin(_wing_t) * (0.62 if in_air else 0.08)
		var base_lift := 0.28 if in_air else -0.58
		_wing_l.rotation.z = lerpf(_wing_l.rotation.z, base_lift + flap, clampf(delta * 10.0, 0.0, 1.0))
		_wing_r.rotation.z = lerpf(_wing_r.rotation.z, -(base_lift + flap), clampf(delta * 10.0, 0.0, 1.0))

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
	var prev_wagon_xz := Vector2(_wagon_pos.x, _wagon_pos.z)
	var to_hitch := Vector2(hitch.x - _wagon_pos.x, hitch.z - _wagon_pos.z)
	var dist := to_hitch.length()
	var teleported := dist > 16.0
	var horse_yaw := atan2(fwd.x, fwd.z)
	var rel := 0.0
	if dist > 0.05:
		var dir2 := to_hitch / dist
		var target_yaw := atan2(dir2.x, dir2.y)
		# Evita jackknife extremo mantendo o ângulo entre cavalo e carroça natural (<= 72°).
		rel = wrapf(target_yaw - horse_yaw, -PI, PI)
		rel = clampf(rel, -1.25, 1.25)
		_wagon_yaw = horse_yaw + rel
		var pull_dir := Vector2(sin(_wagon_yaw), cos(_wagon_yaw))
		_wagon_pos.x = hitch.x - pull_dir.x * WAGON_TRAIL_LEN
		_wagon_pos.z = hitch.z - pull_dir.y * WAGON_TRAIL_LEN

	# Rotação realista das 4 rodas raiadas + esterçamento do eixo dianteiro + suspensão suave.
	if not teleported:
		var delta_xz := Vector2(_wagon_pos.x - prev_wagon_xz.x, _wagon_pos.z - prev_wagon_xz.y)
		var wagon_fwd2 := Vector2(sin(_wagon_yaw), cos(_wagon_yaw))
		var rolled := delta_xz.dot(wagon_fwd2)
		if absf(rolled) > 0.0005:
			_wheel_angle_front = wrapf(_wheel_angle_front + rolled / WAGON_FRONT_WHEEL_R, 0.0, TAU)
			_wheel_angle_rear = wrapf(_wheel_angle_rear + rolled / WAGON_REAR_WHEEL_R, 0.0, TAU)
			for w in _front_wheels:
				w.rotation.x = _wheel_angle_front
			for w in _rear_wheels:
				w.rotation.x = _wheel_angle_rear
		var spd := delta_xz.length() / maxf(delta, 0.001)
		if spd > 0.25 and not in_air:
			_wagon_bounce_t += delta * clampf(spd * 1.45, 4.0, 18.0)
			var bounce_amp := clampf(spd / 12.0, 0.0, 1.0) * 0.022
			if _wagon_body != null:
				_wagon_body.position.y = lerpf(_wagon_body.position.y, sin(_wagon_bounce_t) * bounce_amp, clampf(delta * 14.0, 0.0, 1.0))
		elif _wagon_body != null:
			_wagon_body.position.y = lerpf(_wagon_body.position.y, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	elif _wagon_body != null:
		_wagon_body.position.y = 0.0

	if _front_axle_pivot != null:
		var want_steer := clampf(wrapf(horse_yaw - _wagon_yaw, -PI, PI) * 0.62, -0.38, 0.38)
		_front_steer = lerpf(_front_steer, want_steer, clampf(delta * 10.0, 0.0, 1.0))
		_front_axle_pivot.rotation.y = _front_steer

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

	# Arreios da carroça (peitoral, tirantes laterais e fivelas de latão visíveis com a carroça engatada).
	_harness_bars = Node3D.new()
	_body_pivot.add_child(_harness_bars)
	_box(_harness_bars, Vector3(0.76, 0.15, 0.15), leather_mat, Vector3(0.0, 0.04, 0.88), false)
	_box(_harness_bars, Vector3(0.78, 0.05, 0.17), gold_mat, Vector3(0.0, 0.04, 0.88), false)
	_box(_harness_bars, Vector3(0.06, 0.08, 2.10), leather_mat, Vector3(-0.42, -0.02, -0.18), false)
	_box(_harness_bars, Vector3(0.06, 0.08, 2.10), leather_mat, Vector3(0.42, -0.02, -0.18), false)
	_box(_harness_bars, Vector3(0.09, 0.11, 0.11), gold_mat, Vector3(-0.42, -0.02, -0.82), false)
	_box(_harness_bars, Vector3(0.09, 0.11, 0.11), gold_mat, Vector3(0.42, -0.02, -0.82), false)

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

	# Anexos visuais exclusivos das montarias exóticas domáveis (Item 4).
	_build_exotic_mount_overlays()

func _build_exotic_mount_overlays() -> void:
	# 1. Lobo Sombrio: juba espectral, olhos violetas luminosos e aura caudal
	_wolf_parts = Node3D.new()
	_wolf_parts.visible = false
	_body_pivot.add_child(_wolf_parts)
	var w_fur := _mat(Color("#1a1426"), 0.88)
	var w_glow := StandardMaterial3D.new()
	w_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	w_glow.albedo_color = Color(0.76, 0.42, 1.0)
	w_glow.emission_enabled = true; w_glow.emission = Color(0.68, 0.30, 1.0); w_glow.emission_energy_multiplier = 3.2
	_box(_wolf_parts, Vector3(0.84, 0.42, 0.62), w_fur, Vector3(0.0, 0.24, 0.62), false, Vector3(-0.24, 0.0, 0.0))
	_box(_wolf_parts, Vector3(0.28, 0.34, 0.90), w_fur, Vector3(0.0, 0.32, -0.25), false)
	_box(_wolf_parts, Vector3(0.32, 0.30, 0.95), w_fur, Vector3(0.0, 0.14, -1.25), false, Vector3(-0.32, 0.0, 0.0))
	_box(_wolf_parts, Vector3(0.18, 0.18, 0.28), w_glow, Vector3(0.0, 0.24, -1.68), false)
	for ex in [-0.14, 0.14]:
		_box(_wolf_parts, Vector3(0.07, 0.07, 0.07), w_glow, Vector3(ex, 0.95, 1.18), false)

	# 2. Lagarto de Magma: placas vulcânicas dorsais, fissuras de lava e chifres
	_lizard_parts = Node3D.new()
	_lizard_parts.visible = false
	_body_pivot.add_child(_lizard_parts)
	var l_obs := _mat(Color("#221818"), 0.78, 0.25)
	var l_lava := StandardMaterial3D.new()
	l_lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	l_lava.albedo_color = Color(1.0, 0.46, 0.10)
	l_lava.emission_enabled = true; l_lava.emission = Color(1.0, 0.36, 0.06); l_lava.emission_energy_multiplier = 3.4
	for si in 5:
		var sz_p := 0.56 - float(si) * 0.36
		_box(_lizard_parts, Vector3(0.14, 0.28, 0.24), l_lava if si % 2 == 0 else l_obs, Vector3(0.0, 0.40, sz_p), false, Vector3(-0.35, 0.0, 0.0))
	_box(_lizard_parts, Vector3(0.36, 0.26, 1.45), l_obs, Vector3(0.0, 0.04, -1.42), false, Vector3(-0.18, 0.0, 0.0))
	_box(_lizard_parts, Vector3(0.76, 0.12, 1.25), l_lava, Vector3(0.0, 0.02, 0.0), false)
	for hx in [-0.18, 0.18]:
		_box(_lizard_parts, Vector3(0.08, 0.34, 0.09), l_lava, Vector3(hx, 1.16, 0.92), false, Vector3(-0.48, 0.0, hx * 1.1))

	# 3. Grifo Alpino: duas asas articuladas emplumadas, bico dourado e crista
	_griffin_parts = Node3D.new()
	_griffin_parts.visible = false
	_body_pivot.add_child(_griffin_parts)
	var g_feather := _mat(Color("#e8dfc8"), 0.80)
	var g_tip := _mat(Color("#8c6a3c"), 0.82)
	var g_beak := _mat(Color("#f2be34"), 0.36, 0.55)
	_box(_griffin_parts, Vector3(0.20, 0.20, 0.34), g_beak, Vector3(0.0, 0.86, 1.44), false, Vector3(0.35, 0.0, 0.0))
	_box(_griffin_parts, Vector3(0.14, 0.28, 0.38), g_feather, Vector3(0.0, 1.15, 0.98), false, Vector3(-0.28, 0.0, 0.0))

	_wing_l = Node3D.new()
	_wing_l.position = Vector3(-0.34, 0.28, 0.18)
	_griffin_parts.add_child(_wing_l)
	_box(_wing_l, Vector3(1.65, 0.12, 0.92), g_feather, Vector3(-0.82, 0.0, -0.10), false)
	_box(_wing_l, Vector3(1.25, 0.09, 0.72), g_tip, Vector3(-1.95, 0.02, -0.22), false, Vector3(0.0, 0.16, 0.0))

	_wing_r = Node3D.new()
	_wing_r.position = Vector3(0.34, 0.28, 0.18)
	_griffin_parts.add_child(_wing_r)
	_box(_wing_r, Vector3(1.65, 0.12, 0.92), g_feather, Vector3(0.82, 0.0, -0.10), false)
	_box(_wing_r, Vector3(1.25, 0.09, 0.72), g_tip, Vector3(1.95, 0.02, -0.22), false, Vector3(0.0, -0.16, 0.0))

# --- Construção visual da carruagem/carroça medieval elevada ------------------

func _build_wagon() -> void:
	_wagon_root = Node3D.new()
	_wagon_root.name = "CarrocaMontaria"
	_wagon_root.top_level = true
	add_child(_wagon_root)

	_front_wheels.clear()
	_rear_wheels.clear()

	# Materiais PBR com texturas reais de madeira desgastada e metal forjado do kit medieval.
	# Como T_WoodTrim_BaseColor já é carvalho médio (#8a694b) e T_MetalOrnaments é cinza (#85838f),
	# usamos matizes calibrados para preservar o grão e o contraste sem escurecer demais.
	var oak_mat := _wood_pbr_mat(Color("#f4e4ce"), Color("#a87d52"), 0.80)
	var dark_wood_mat := _wood_pbr_mat(Color("#a88b72"), Color("#634128"), 0.86)
	var iron_mat := _iron_pbr_mat(Color("#767d88"), Color("#3e434c"), 0.40, 0.72)
	var leather_mat := _mat(Color("#472714"), 0.66)
	var canvas_mat := _mat(Color("#ebe0c8"), 0.92)
	canvas_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sack_mat := _mat(Color("#9e835c"), 0.94)
	var cloth_mat := _cloth_mat if _cloth_mat != null else _mat(Color("#1f477a"), 0.84)
	var gold_mat := _gold_mat if _gold_mat != null else _mat(Color("#cfa444"), 0.36, 0.50)

	# --- 1. Eixo traseiro + 2 rodas grandes raiadas (R = 0,56 m, base tocando y = 0,00) ---
	var rear_axle := Node3D.new()
	rear_axle.name = "EixoTraseiro"
	rear_axle.position = Vector3(0.0, WAGON_REAR_WHEEL_R, -1.04)
	_wagon_root.add_child(rear_axle)
	_box(rear_axle, Vector3(1.94, 0.11, 0.11), dark_wood_mat, Vector3.ZERO, true)
	for sx in [-0.60, 0.60]:
		_box(rear_axle, Vector3(0.14, 0.15, 0.16), iron_mat, Vector3(sx, 0.02, 0.0), false)
	for sx in [-0.94, 0.94]:
		var rw := _build_spoked_wheel(WAGON_REAR_WHEEL_R, 0.11, oak_mat, dark_wood_mat, iron_mat, gold_mat)
		rw.position = Vector3(sx, 0.0, 0.0)
		rear_axle.add_child(rw)
		_rear_wheels.append(rw)

	# --- 2. Eixo dianteiro esterçável + rodas menores (R = 0,44 m) + varais elevados ---
	_front_axle_pivot = Node3D.new()
	_front_axle_pivot.name = "EixoDianteiro"
	_front_axle_pivot.position = Vector3(0.0, WAGON_FRONT_WHEEL_R, 0.84)
	_wagon_root.add_child(_front_axle_pivot)
	_box(_front_axle_pivot, Vector3(1.92, 0.10, 0.10), dark_wood_mat, Vector3.ZERO, true)
	# Travessa e quinta-roda (anel de giro de ferro forjado sob a boleia).
	_box(_front_axle_pivot, Vector3(1.26, 0.10, 0.14), dark_wood_mat, Vector3(0.0, 0.14, 0.0), false)
	_cyl(_front_axle_pivot, 0.36, 0.36, 0.06, 16, iron_mat, Vector3(0.0, 0.22, 0.0), false)
	for sx in [-0.94, 0.94]:
		var fw := _build_spoked_wheel(WAGON_FRONT_WHEEL_R, 0.10, oak_mat, dark_wood_mat, iron_mat, gold_mat)
		fw.position = Vector3(sx, 0.0, 0.0)
		_front_axle_pivot.add_child(fw)
		_front_wheels.append(fw)

	# Varais gêmeos elevados subindo do eixo dianteiro até o arreio lateral do cavalo (y = 1,22 m no mundo).
	for sx in [-1.0, 1.0]:
		var p0 := Vector3(sx * 0.48, 0.22, 0.06)
		var p1 := Vector3(sx * 0.45, 0.48, 0.82)
		var p2 := Vector3(sx * 0.42, 0.78, 1.56)
		_beam_between(_front_axle_pivot, p0, p1, 0.075, 0.075, dark_wood_mat, true)
		_beam_between(_front_axle_pivot, p1, p2, 0.065, 0.065, dark_wood_mat, true)
		# Ponteira de latão e anel de engate no arreio do cavalo.
		_box(_front_axle_pivot, Vector3(0.09, 0.09, 0.12), gold_mat, p2, false)
		_box(_front_axle_pivot, Vector3(0.09, 0.09, 0.09), iron_mat, p1, false)
	# Balancim (travessa de tração) + tirante central de ferro forjado.
	_box(_front_axle_pivot, Vector3(1.06, 0.07, 0.09), oak_mat, Vector3(0.0, 0.48, 0.76), false)
	_box(_front_axle_pivot, Vector3(0.14, 0.09, 0.12), iron_mat, Vector3(0.0, 0.48, 0.76), false)
	_beam_between(_front_axle_pivot, Vector3(0.0, 0.22, 0.06), Vector3(0.0, 0.48, 0.76), 0.05, 0.05, iron_mat, false)

	# --- 3. Superestrutura suspensa (_wagon_body com vão livre de ~0,76 m do chão) ---
	_wagon_body = Node3D.new()
	_wagon_body.name = "Carroceria"
	_wagon_root.add_child(_wagon_body)

	# Longarinas inferiores, travessas e molas de feixe em arco conectando chassi aos eixos.
	for sx in [-0.56, 0.56]:
		_box(_wagon_body, Vector3(0.10, 0.11, 2.74), dark_wood_mat, Vector3(sx, 0.76, -0.40), true)
	for cz in [-1.70, -1.04, -0.34, 0.30, 0.84]:
		_box(_wagon_body, Vector3(1.52, 0.08, 0.10), dark_wood_mat, Vector3(0.0, 0.78, cz), false)
	# Molas de ferro forjado sobre os dois eixos (dão leitura clara de suspensão elevada).
	for sx in [-0.58, 0.58]:
		_beam_between(_wagon_body, Vector3(sx, 0.74, -1.36), Vector3(sx, 0.62, -1.04), 0.06, 0.045, iron_mat, false)
		_beam_between(_wagon_body, Vector3(sx, 0.62, -1.04), Vector3(sx, 0.74, -0.72), 0.06, 0.045, iron_mat, false)
		_beam_between(_wagon_body, Vector3(sx, 0.76, 0.56), Vector3(sx, 0.66, 0.84), 0.06, 0.045, iron_mat, false)
		_beam_between(_wagon_body, Vector3(sx, 0.66, 0.84), Vector3(sx, 0.76, 1.06), 0.06, 0.045, iron_mat, false)

	# Assoalho entabuado da caçamba (topo em y = 0,88 m).
	_box(_wagon_body, Vector3(1.54, 0.08, 2.02), oak_mat, Vector3(0.0, 0.84, -0.77), true)
	# Frisos de madeira escura nas bordas do assoalho.
	for sx in [-0.78, 0.78]:
		_box(_wagon_body, Vector3(0.06, 0.10, 2.04), dark_wood_mat, Vector3(sx, 0.85, -0.77), false)

	# Paredes laterais esculpidas com painéis, balaústres, ferragens e brasão real.
	for sx in [-1.0, 1.0]:
		var wx: float = sx * 0.75
		# Painel inferior de tábuas de carvalho.
		_box(_wagon_body, Vector3(0.07, 0.36, 2.00), oak_mat, Vector3(wx, 1.06, -0.77), true)
		# Ripão superior vazado + corrimão escuro.
		_box(_wagon_body, Vector3(0.06, 0.055, 2.00), oak_mat, Vector3(wx, 1.33, -0.77), false)
		_box(_wagon_body, Vector3(0.09, 0.07, 2.06), dark_wood_mat, Vector3(wx, 1.44, -0.77), true)
		# 4 montantes verticais com cintas de ferro forjado.
		for pz in [-1.74, -1.08, -0.42, 0.20]:
			_box(_wagon_body, Vector3(0.09, 0.62, 0.09), dark_wood_mat, Vector3(wx, 1.16, pz), false)
			_box(_wagon_body, Vector3(0.11, 0.07, 0.11), iron_mat, Vector3(wx, 0.90, pz), false)
			_box(_wagon_body, Vector3(0.11, 0.06, 0.11), iron_mat, Vector3(wx, 1.42, pz), false)
		# Faixa heráldica lateral sincronizada com o tema da loja (_cloth_mat + _gold_mat).
		_box(_wagon_body, Vector3(0.026, 0.22, 1.14), cloth_mat, Vector3(sx * 0.79, 1.06, -0.75), false)
		_box(_wagon_body, Vector3(0.032, 0.028, 1.18), gold_mat, Vector3(sx * 0.792, 1.18, -0.75), false)
		_box(_wagon_body, Vector3(0.032, 0.028, 1.18), gold_mat, Vector3(sx * 0.792, 0.94, -0.75), false)

	# Tampa traseira com travessas em X, dobradiças e correntes de ferro.
	_box(_wagon_body, Vector3(1.44, 0.40, 0.07), oak_mat, Vector3(0.0, 1.08, -1.76), true)
	_box(_wagon_body, Vector3(1.48, 0.06, 0.09), dark_wood_mat, Vector3(0.0, 1.28, -1.76), false)
	_beam_between(_wagon_body, Vector3(-0.64, 0.92, -1.80), Vector3(0.0, 1.24, -1.80), 0.055, 0.04, dark_wood_mat, false)
	_beam_between(_wagon_body, Vector3(0.64, 0.92, -1.80), Vector3(0.0, 1.24, -1.80), 0.055, 0.04, dark_wood_mat, false)
	for hx in [-0.46, 0.0, 0.46]:
		_box(_wagon_body, Vector3(0.06, 0.24, 0.03), iron_mat, Vector3(hx, 0.98, -1.80), false)
	for sx in [-0.72, 0.72]:
		_beam_between(_wagon_body, Vector3(sx, 1.42, -1.68), Vector3(sx, 1.26, -1.78), 0.028, 0.028, iron_mat, false)

	# Divisória dianteira entre a caçamba e a boleia.
	_box(_wagon_body, Vector3(1.48, 0.56, 0.07), oak_mat, Vector3(0.0, 1.16, 0.20), true)

	# --- 4. Boleia elevada do condutor (assento estofado, apoio de pés e painel frontal) ---
	_box(_wagon_body, Vector3(1.44, 0.08, 0.80), oak_mat, Vector3(0.0, 0.88, 0.62), true)
	# Apoio de pés inclinado e guarda-lama dianteiro com corrimão de ferro e friso dourado.
	_box(_wagon_body, Vector3(1.36, 0.07, 0.46), oak_mat, Vector3(0.0, 0.97, 1.08), true, Vector3(-0.36, 0.0, 0.0))
	_box(_wagon_body, Vector3(1.38, 0.34, 0.06), dark_wood_mat, Vector3(0.0, 1.19, 1.22), true, Vector3(-0.18, 0.0, 0.0))
	_box(_wagon_body, Vector3(1.42, 0.04, 0.07), gold_mat, Vector3(0.0, 1.36, 1.25), false)
	_box(_wagon_body, Vector3(1.46, 0.035, 0.035), iron_mat, Vector3(0.0, 1.46, 1.27), false)
	for sx in [-0.68, 0.68]:
		_box(_wagon_body, Vector3(0.035, 0.14, 0.035), iron_mat, Vector3(sx, 1.39, 1.26), false)

	# Baú do assento + almofada estofada em couro e faixa real (topo em y = 1,35 m).
	_box(_wagon_body, Vector3(1.42, 0.34, 0.44), dark_wood_mat, Vector3(0.0, 1.09, 0.54), true)
	_box(_wagon_body, Vector3(1.38, 0.10, 0.46), leather_mat, Vector3(0.0, 1.30, 0.55), false)
	_box(_wagon_body, Vector3(0.56, 0.106, 0.47), cloth_mat, Vector3(0.0, 1.30, 0.55), false)
	_box(_wagon_body, Vector3(1.36, 0.24, 0.08), leather_mat, Vector3(0.0, 1.50, 0.28), false, Vector3(0.14, 0.0, 0.0))
	for sx in [-0.71, 0.71]:
		_box(_wagon_body, Vector3(0.07, 0.26, 0.52), dark_wood_mat, Vector3(sx, 1.36, 0.54), false)
		_box(_wagon_body, Vector3(0.09, 0.05, 0.56), oak_mat, Vector3(sx, 1.50, 0.54), false)

	_wagon_seat = Node3D.new()
	_wagon_seat.position = Vector3(0.0, 0.88, 0.62)
	_wagon_body.add_child(_wagon_seat)

	# --- 5. Toldo arqueado oco em lona com 4 arcos de madeira e barra real ---
	for hz in [-1.74, -1.10, -0.45, 0.18]:
		var hoop_mi := MeshInstance3D.new()
		hoop_mi.mesh = _build_arch_hoop_mesh(0.77, 1.44, 0.90, 0.055, 0.06, 14)
		hoop_mi.material_override = dark_wood_mat
		hoop_mi.position = Vector3(0.0, 0.0, hz)
		hoop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		hoop_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_wagon_body.add_child(hoop_mi)

	var canopy_mi := MeshInstance3D.new()
	canopy_mi.name = "ToldoLona"
	canopy_mi.mesh = _build_canopy_mesh(-1.78, 0.22, 0.80, 1.43, 0.94, 16, 12)
	canopy_mi.material_override = canvas_mat
	canopy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	canopy_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_wagon_body.add_child(canopy_mi)

	# Faixa lateral de tecido real + debrum dourado acompanhando as bordas do toldo.
	for sx in [-1.0, 1.0]:
		_box(_wagon_body, Vector3(0.024, 0.13, 2.02), cloth_mat, Vector3(sx * 0.812, 1.47, -0.78), false)
		_box(_wagon_body, Vector3(0.030, 0.026, 2.03), gold_mat, Vector3(sx * 0.815, 1.40, -0.78), false)

	# --- 6. Carga mercante rica na caçamba (caixotes reais + barril de carvalho + sacos) ---
	var crate_scene := AssetLoader.load_scene(CRATE_PATH)
	if crate_scene != null:
		for spec in [
			{"pos": Vector3(-0.34, 0.88, -0.44), "rot": 0.12, "sc": 0.50},
			{"pos": Vector3(0.30, 0.88, -1.16), "rot": -0.24, "sc": 0.48},
		]:
			var cr: Node3D = crate_scene.instantiate()
			cr.position = spec["pos"]
			cr.rotation.y = float(spec["rot"])
			var s: float = float(spec["sc"])
			cr.scale = Vector3(s, s, s)
			_set_gi_off(cr)
			_wagon_body.add_child(cr)
	# Barril de carvalho com aros de ferro forjado.
	var barrel_pos := Vector3(-0.36, 1.22, -1.24)
	_cyl(_wagon_body, 0.25, 0.24, 0.68, 12, oak_mat, barrel_pos, true)
	for by in [-0.24, -0.08, 0.08, 0.24]:
		_cyl(_wagon_body, 0.262, 0.262, 0.032, 12, iron_mat, barrel_pos + Vector3(0.0, by, 0.0), false)
	# Sacos de provisões e fardo amarrado com tiras de couro.
	var sack := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.24; sm.height = 0.44; sm.radial_segments = 10; sm.rings = 6
	sack.mesh = sm
	sack.material_override = sack_mat
	sack.position = Vector3(0.33, 1.06, -0.42)
	sack.scale = Vector3(1.05, 0.82, 1.32)
	sack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sack.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_wagon_body.add_child(sack)
	_box(_wagon_body, Vector3(0.52, 0.04, 0.06), leather_mat, Vector3(0.33, 1.12, -0.42), false)

	# --- 7. Lanternas medievais de ferro forjado nas laterais da boleia ---
	var lantern_glow := StandardMaterial3D.new()
	lantern_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern_glow.albedo_color = Color(1.0, 0.88, 0.52)
	lantern_glow.emission_enabled = true
	lantern_glow.emission = Color(1.0, 0.78, 0.34)
	lantern_glow.emission_energy_multiplier = 2.6

	for sx in [-1.0, 1.0]:
		_build_cage_lantern(_wagon_body, Vector3(sx * 0.74, 1.50, 0.74), sx, iron_mat, lantern_glow)

	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.80, 0.44)
	lamp.light_energy = 1.45
	lamp.omni_range = 16.0
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 65.0
	lamp.distance_fade_length = 22.0
	lamp.position = Vector3(0.88, 1.54, 0.88)
	_wagon_body.add_child(lamp)

func _build_spoked_wheel(radius: float, width: float, oak_mat: Material,
		dark_wood_mat: Material, iron_mat: Material, brass_mat: Material) -> Node3D:
	var wheel := Node3D.new()
	var r_tire_in := radius - 0.026
	var r_felloe_in := radius - 0.095

	# Aro de madeira (cambota) e banda externa de ferro forjado.
	var felloe := MeshInstance3D.new()
	felloe.mesh = _build_wheel_ring_mesh(r_felloe_in, r_tire_in, width * 0.92, 18)
	felloe.material_override = dark_wood_mat
	felloe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	felloe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(felloe)

	var tire := MeshInstance3D.new()
	tire.mesh = _build_wheel_ring_mesh(r_tire_in, radius, width, 18)
	tire.material_override = iron_mat
	tire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tire.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wheel.add_child(tire)

	# Cubo torneado + anel de ferro + calota central de latão.
	_cyl(wheel, 0.088, 0.088, width * 1.48, 10, dark_wood_mat, Vector3.ZERO, false, Vector3(0.0, 0.0, PI * 0.5))
	_cyl(wheel, 0.095, 0.095, width * 0.45, 10, iron_mat, Vector3.ZERO, false, Vector3(0.0, 0.0, PI * 0.5))
	_cyl(wheel, 0.052, 0.062, width * 1.66, 8, brass_mat, Vector3.ZERO, false, Vector3(0.0, 0.0, PI * 0.5))

	# 8 raios de carvalho ligando o cubo à cambota (diâmetros contínuos de lado a lado).
	var spoke_len := r_felloe_in * 2.0 + 0.02
	for i in 4:
		var ang := float(i) * (PI * 0.25)
		_cyl(wheel, 0.024, 0.024, spoke_len, 6, oak_mat, Vector3.ZERO, false, Vector3(ang, 0.0, 0.0))
	return wheel

func _build_cage_lantern(parent: Node3D, mount_pos: Vector3, side_sign: float,
		iron_mat: Material, glow_mat: Material) -> void:
	var lx: float = mount_pos.x + side_sign * 0.14
	var ly: float = mount_pos.y + 0.06
	var lz: float = mount_pos.z + 0.04
	# Suporte curvo de ferro forjado fixado à lateral da boleia.
	_beam_between(parent, mount_pos, Vector3(lx, ly + 0.14, lz), 0.028, 0.028, iron_mat, false)
	_box(parent, Vector3(0.03, 0.08, 0.03), iron_mat, Vector3(lx, ly + 0.10, lz), false)
	# Chapéu, base, 4 barras da gaiola e núcleo luminoso âmbar.
	_cyl(parent, 0.02, 0.105, 0.07, 6, iron_mat, Vector3(lx, ly + 0.065, lz), false)
	_cyl(parent, 0.095, 0.08, 0.035, 6, iron_mat, Vector3(lx, ly - 0.115, lz), false)
	_cyl(parent, 0.062, 0.056, 0.14, 8, glow_mat, Vector3(lx, ly - 0.025, lz), false)
	for cx in [-0.072, 0.072]:
		for cz in [-0.072, 0.072]:
			_box(parent, Vector3(0.015, 0.16, 0.015), iron_mat, Vector3(lx + cx, ly - 0.025, lz + cz), false)

func _build_wheel_ring_mesh(r_in: float, r_out: float, width: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	# 18 segmentos com normais suaves e UVs para mapeamento PBR sem alertas.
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
		_emit_quad(st, o0l, o1l, o1r, o0r, n_out)
		_emit_quad(st, i0r, i1r, i1l, i0l, -n_out)
		_emit_quad(st, i0l, o0l, o1l, i1l, Vector3.LEFT)
		_emit_quad(st, o0r, i0r, i1r, o1r, Vector3.RIGHT)
	st.generate_tangents()
	return st.commit()

func _build_arch_hoop_mesh(half_w: float, base_y: float, arch_h: float,
		thick: float, depth: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hd := depth * 0.5
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(PI, 0.0, t0)
		var a1 := lerpf(PI, 0.0, t1)
		var am := (a0 + a1) * 0.5
		var n_out := Vector3(cos(am), sin(am), 0.0).normalized()

		var o0f := Vector3(cos(a0) * half_w, base_y + sin(a0) * arch_h, hd)
		var o1f := Vector3(cos(a1) * half_w, base_y + sin(a1) * arch_h, hd)
		var o0b := Vector3(cos(a0) * half_w, base_y + sin(a0) * arch_h, -hd)
		var o1b := Vector3(cos(a1) * half_w, base_y + sin(a1) * arch_h, -hd)
		var i0f := Vector3(cos(a0) * (half_w - thick), base_y + sin(a0) * (arch_h - thick), hd)
		var i1f := Vector3(cos(a1) * (half_w - thick), base_y + sin(a1) * (arch_h - thick), hd)
		var i0b := Vector3(cos(a0) * (half_w - thick), base_y + sin(a0) * (arch_h - thick), -hd)
		var i1b := Vector3(cos(a1) * (half_w - thick), base_y + sin(a1) * (arch_h - thick), -hd)

		_emit_quad(st, o0b, o1b, o1f, o0f, n_out)
		_emit_quad(st, i0f, i1f, i1b, i0b, -n_out)
		_emit_quad(st, i0f, o0f, o1f, i1f, Vector3.BACK)
		_emit_quad(st, o0b, i0b, i1b, o1b, Vector3.FORWARD)
	st.generate_tangents()
	return st.commit()

func _build_canopy_mesh(z_back: float, z_front: float, half_w: float,
		base_y: float, arch_h: float, rad_segs: int, len_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in len_segs:
		var v0 := float(iz) / float(len_segs)
		var v1 := float(iz + 1) / float(len_segs)
		var z0 := lerpf(z_back, z_front, v0)
		var z1 := lerpf(z_back, z_front, v1)
		# Caimento orgânico suave da lona entre os 4 arcos de madeira.
		var sag0 := -0.024 * absf(sin(v0 * PI * 3.0))
		var sag1 := -0.024 * absf(sin(v1 * PI * 3.0))
		for ir in rad_segs:
			var u0 := float(ir) / float(rad_segs)
			var u1 := float(ir + 1) / float(rad_segs)
			var a0 := lerpf(PI + 0.06, -0.06, u0)
			var a1 := lerpf(PI + 0.06, -0.06, u1)
			var n0 := Vector3(cos(a0), maxf(sin(a0), 0.0), 0.0).normalized()
			var n1 := Vector3(cos(a1), maxf(sin(a1), 0.0), 0.0).normalized()
			var nm := (n0 + n1).normalized()

			var p00 := Vector3(cos(a0) * half_w, base_y + maxf(sin(a0), -0.06) * (arch_h + sag0), z0)
			var p10 := Vector3(cos(a1) * half_w, base_y + maxf(sin(a1), -0.06) * (arch_h + sag0), z0)
			var p11 := Vector3(cos(a1) * half_w, base_y + maxf(sin(a1), -0.06) * (arch_h + sag1), z1)
			var p01 := Vector3(cos(a0) * half_w, base_y + maxf(sin(a0), -0.06) * (arch_h + sag1), z1)
			_emit_quad_smooth(st, p00, p10, p11, p01, n0, n1, n1, n0, nm,
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
	return st.commit()

func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	if (c - a).cross(b - a).dot(n) >= 0.0:
		st.set_uv(Vector2(0.0, 0.0)); st.set_normal(n); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0)); st.set_normal(n); st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0)); st.set_normal(n); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 0.0)); st.set_normal(n); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0)); st.set_normal(n); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0)); st.set_normal(n); st.add_vertex(d)
	else:
		st.set_uv(Vector2(0.0, 0.0)); st.set_normal(n); st.add_vertex(a)
		st.set_uv(Vector2(0.0, 1.0)); st.set_normal(n); st.add_vertex(d)
		st.set_uv(Vector2(1.0, 1.0)); st.set_normal(n); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 0.0)); st.set_normal(n); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0)); st.set_normal(n); st.add_vertex(c)
		st.set_uv(Vector2(1.0, 0.0)); st.set_normal(n); st.add_vertex(b)

func _emit_quad_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ref_n: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	if (c - a).cross(b - a).dot(ref_n) >= 0.0:
		st.set_uv(uva); st.set_normal(na); st.add_vertex(a)
		st.set_uv(uvb); st.set_normal(nb); st.add_vertex(b)
		st.set_uv(uvc); st.set_normal(nc); st.add_vertex(c)
		st.set_uv(uva); st.set_normal(na); st.add_vertex(a)
		st.set_uv(uvc); st.set_normal(nc); st.add_vertex(c)
		st.set_uv(uvd); st.set_normal(nd); st.add_vertex(d)
	else:
		st.set_uv(uva); st.set_normal(na); st.add_vertex(a)
		st.set_uv(uvd); st.set_normal(nd); st.add_vertex(d)
		st.set_uv(uvc); st.set_normal(nc); st.add_vertex(c)
		st.set_uv(uva); st.set_normal(na); st.add_vertex(a)
		st.set_uv(uvc); st.set_normal(nc); st.add_vertex(c)
		st.set_uv(uvb); st.set_normal(nb); st.add_vertex(b)

func _wood_pbr_mat(tex_tint: Color, fallback_col: Color, rough: float) -> StandardMaterial3D:
	var has_tex := ResourceLoader.exists(WOOD_TEX_ALBEDO)
	var m := _mat(tex_tint if has_tex else fallback_col, rough, 0.0)
	if has_tex:
		m.albedo_texture = load(WOOD_TEX_ALBEDO) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.55, 0.55, 0.55)
	if ResourceLoader.exists(WOOD_TEX_NORMAL):
		m.normal_enabled = true
		m.normal_texture = load(WOOD_TEX_NORMAL) as Texture2D
		m.normal_scale = 0.72
	if ResourceLoader.exists(WOOD_TEX_ROUGH):
		m.roughness_texture = load(WOOD_TEX_ROUGH) as Texture2D
	return m

func _iron_pbr_mat(tex_tint: Color, fallback_col: Color, rough: float, met: float) -> StandardMaterial3D:
	var has_tex := ResourceLoader.exists(METAL_TEX_ALBEDO)
	var m := _mat(tex_tint if has_tex else fallback_col, rough, met)
	if has_tex:
		m.albedo_texture = load(METAL_TEX_ALBEDO) as Texture2D
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.75, 0.75, 0.75)
	if ResourceLoader.exists(METAL_TEX_ROUGH):
		m.roughness_texture = load(METAL_TEX_ROUGH) as Texture2D
	return m

func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, segs: int,
		mat: Material, pos: Vector3, shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

func _beam_between(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float,
		mat: Material, shadow: bool) -> MeshInstance3D:
	var d := b - a
	var length := d.length()
	if length < 0.005:
		return null
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, length)
	mi.mesh = bm
	mi.material_override = mat
	var dir := d / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(dir, up), a.lerp(b, 0.5))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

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
