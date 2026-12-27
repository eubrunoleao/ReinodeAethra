class_name DestructibleBridge
extends Node3D
## Ponte continental destrutível de 6 m de largura (passa jogador, cavalo e carroça):
## - Cabeceiras permanentes de pedra com lanternas e rampas suaves nas duas margens.
## - Vão central destrutível integrado ao sistema de combate via Hurtbox (qualquer
##   arma física, arco ou magia causa dano, mostra números flutuantes e HP).
## - Ao zerar o HP, o vão central desaba em tábuas/vigas caindo no cânion e a
##   colisão é desativada (quem estiver em cima cai no rio!).
## - Reconstrução automática após 90 segundos para manter o mundo MMO jogável.

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

signal bridge_damaged(bridge_name: String, hp: float, max_hp: float)
signal bridge_destroyed(bridge_name: String)
signal bridge_rebuilt(bridge_name: String)

var bridge_id := ""
var bridge_name := "Ponte"
var max_hp := 240.0
var hp := 240.0
var rebuild_duration := 90.0

var _broken := false
var _rebuild_timer := 0.0
var _shake_t := 0.0
var _center_pos := Vector3.ZERO
var _dir := Vector3.FORWARD
var _side := Vector3.RIGHT
var _rot := 0.0
var _central_len := 24.0
var _deck_y := 0.0
var _is_magma := false

var _span_visual: Node3D
var _span_base_pos := Vector3.ZERO
var _span_body: StaticBody3D
var _span_shapes: Array[CollisionShape3D] = []
var _hurtbox: Hurtbox
var _status_label: Label3D
var _debris: Array[Dictionary] = []
var _parts_cache: Dictionary = {}

func setup(world_map: WorldMap, info: Dictionary) -> void:
	bridge_id = String(info.get("id", "ponte"))
	bridge_name = String(info.get("nome", "Ponte"))
	name = "Ponte_" + bridge_id
	_is_magma = bool(info.get("is_magma", false))
	max_hp = 320.0 if _is_magma else 240.0
	hp = max_hp

	var pos2: Vector2 = info["pos"]
	var rdir2: Vector2 = (info["dir"] as Vector2).normalized()
	var river_w: float = float(info["width"])
	var water_y: float = float(info["water_level"])

	_dir = Vector3(rdir2.x, 0.0, rdir2.y).normalized()
	_side = Vector3(-_dir.z, 0.0, _dir.x)
	_rot = atan2(_dir.x, _dir.z)
	var rail_rot := atan2(-_dir.z, _dir.x)

	# Encontra a borda real do cânion nos dois lados para a ponte ir de margem a margem.
	var half_neg := _find_rim_distance(world_map, pos2, -rdir2, river_w, water_y)
	var half_pos := _find_rim_distance(world_map, pos2, rdir2, river_w, water_y)
	var p_start := Vector3(pos2.x, 0.0, pos2.y) - _dir * half_neg
	var p_end := Vector3(pos2.x, 0.0, pos2.y) + _dir * half_pos
	var total_span := half_neg + half_pos
	var mid_pos := p_start.lerp(p_end, 0.5)

	var h_start := world_map.get_height(p_start.x, p_start.z)
	var h_end := world_map.get_height(p_end.x, p_end.z)
	var rim_y := maxf(h_start, h_end)
	_deck_y = maxf(rim_y + 0.35, water_y + (4.2 if _is_magma else 2.8))
	_center_pos = Vector3(mid_pos.x, _deck_y, mid_pos.z)

	# Divide a ponte em:
	# - Cabeceiras permanentes (22% de cada lado + rampas de 8 m assentadas no terreno)
	# - Vão central destrutível (56% centrais sobre o cânion/rio)
	var abut_placements: Array = []
	var abut_colliders: Array = []
	var span_placements: Array = []

	var deck_piece := "Floor_Brick" if _is_magma else "Floor_WoodDark"
	var rail_piece := "Prop_MetalFence_Simple" if _is_magma else "Prop_WoodenFence_Single"
	var pier_piece := "Corner_ExteriorWide_Brick" if _is_magma else "Corner_ExteriorWide_Wood"

	var steps := maxi(ceili(total_span / 2.0), 8)
	var break_start_i := maxi(int(floor(float(steps) * 0.22)), 2)
	var break_end_i := mini(int(ceil(float(steps) * 0.78)), steps - 2)
	var t_break_a := float(break_start_i) / float(steps)
	var t_break_b := float(break_end_i) / float(steps)
	var t_span_mid := (t_break_a + t_break_b) * 0.5
	var p_break_a := p_start.lerp(p_end, t_break_a)
	var p_break_b := p_start.lerp(p_end, t_break_b)
	var span_mid := p_break_a.lerp(p_break_b, 0.5)
	_central_len = maxf(p_break_a.distance_to(p_break_b), 8.0)
	_span_base_pos = Vector3(span_mid.x, _deck_y, span_mid.z)

	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var p := p_start.lerp(p_end, t)
		var arch := sin(t * PI) * 0.85
		var py := _deck_y + arch
		var is_central := (i >= break_start_i and i < break_end_i)
		var bucket: Array = span_placements if is_central else abut_placements
		var origin_off := _span_base_pos if is_central else Vector3.ZERO

		# Tabuleiro largo de 6 m (3 faixas lado a lado -> passa cavalo + carroça com folga).
		for lane in [-2.0, 0.0, 2.0]:
			var lp: Vector3 = p + _side * lane
			HouseFactory.place(bucket, deck_piece, Vector3(lp.x, py, lp.z) - origin_off, _rot)
		# Guarda-corpos laterais.
		for edge_s in [-2.95, 2.95]:
			var rp: Vector3 = p + _side * edge_s
			HouseFactory.place_grounded(bucket, rail_piece, Vector3(rp.x, py, rp.z) - origin_off, rail_rot)
		# Pilares descendo até o leito do cânion a cada 6 m.
		if i % 3 == 0:
			for pier_s in [-2.55, 2.55]:
				var pp: Vector3 = p + _side * pier_s
				var bed := world_map.get_height(pp.x, pp.z)
				var pier_h := clampf(py - bed + 2.0, 3.0, 36.0)
				HouseFactory.place_scaled_xyz(bucket, pier_piece,
					Vector3(pp.x, py - pier_h, pp.z) - origin_off, _rot, Vector3(1.25, pier_h / 3.0, 1.25))

	# Pilares de pedra com lanternas quentes nas duas entradas permanentes.
	var lamp_col := Color(1.0, 0.55, 0.22) if _is_magma else Color(1.0, 0.84, 0.48)
	for end_p in [p_start, p_end]:
		for side_s in [-3.2, 3.2]:
			var ep: Vector3 = end_p + _side * side_s
			var eg := world_map.get_height(ep.x, ep.z)
			var ph := maxf(_deck_y - eg + 3.4, 3.4)
			HouseFactory.place_scaled_xyz(abut_placements, "Corner_ExteriorWide_Brick",
				Vector3(ep.x, _deck_y + 3.2 - ph, ep.z), _rot, Vector3(1.15, ph / 3.0, 1.15))
			_add_lantern(Vector3(ep.x, _deck_y + 3.35, ep.z), lamp_col)

	# Rampas de acesso suaves (8 m de comprimento) ligando o solo natural das margens ao tabuleiro.
	_build_approach_ramp(world_map, abut_placements, abut_colliders, p_start, -_dir, deck_piece)
	_build_approach_ramp(world_map, abut_placements, abut_colliders, p_end, _dir, deck_piece)

	# Colisores permanentes das cabeceiras (alinhados exatamente ao arco visual, sem degraus).
	var arch_a := sin(t_break_a * PI) * 0.85
	var arch_mid := sin(t_span_mid * PI) * 0.85
	var arch_b := sin(t_break_b * PI) * 0.85
	var pt_start := Vector3(p_start.x, _deck_y + 0.01, p_start.z)
	var pt_break_a := Vector3(p_break_a.x, _deck_y + arch_a + 0.01, p_break_a.z)
	var pt_span_mid := Vector3(span_mid.x, _deck_y + arch_mid + 0.01, span_mid.z)
	var pt_break_b := Vector3(p_break_b.x, _deck_y + arch_b + 0.01, p_break_b.z)
	var pt_end := Vector3(p_end.x, _deck_y + 0.01, p_end.z)

	var abut_len_a := p_start.distance_to(p_break_a)
	var abut_mid_a := pt_start.lerp(pt_break_a, 0.5)
	abut_colliders.append(_make_sloped_deck_collider(pt_start, pt_break_a, 6.4, 0.55, 0.4))
	var abut_len_b := p_break_b.distance_to(p_end)
	var abut_mid_b := pt_break_b.lerp(pt_end, 0.5)
	abut_colliders.append(_make_sloped_deck_collider(pt_break_b, pt_end, 6.4, 0.55, 0.4))
	for edge_s in [-3.05, 3.05]:
		var ra: Vector3 = Vector3(abut_mid_a.x, abut_mid_a.y + 0.72, abut_mid_a.z) + _side * edge_s
		abut_colliders.append({"pos": ra, "size": Vector3(0.32, 1.45, abut_len_a + 0.4), "rot": _rot})
		var rb: Vector3 = Vector3(abut_mid_b.x, abut_mid_b.y + 0.72, abut_mid_b.z) + _side * edge_s
		abut_colliders.append({"pos": rb, "size": Vector3(0.32, 1.45, abut_len_b + 0.4), "rot": _rot})

	var abut_root := Node3D.new()
	abut_root.name = "Cabeceiras"
	add_child(abut_root)
	_batch_into(abut_root, abut_placements)
	_build_static_body(abut_root, "ColisaoCabeceiras", abut_colliders)

	# Vão central destrutível (visual + colisão contínua em duas rampas arqueadas + Hurtbox).
	_span_visual = Node3D.new()
	_span_visual.name = "VaoCentral"
	_span_visual.position = _span_base_pos
	add_child(_span_visual)
	_batch_into(_span_visual, span_placements)

	_span_body = StaticBody3D.new()
	_span_body.name = "ColisaoVaoCentral"
	add_child(_span_body)
	for span_seg in [
		_make_sloped_deck_collider(pt_break_a, pt_span_mid, 6.4, 0.55, 0.4),
		_make_sloped_deck_collider(pt_span_mid, pt_break_b, 6.4, 0.55, 0.4),
	]:
		var deck_col := CollisionShape3D.new()
		var deck_box := BoxShape3D.new()
		deck_box.size = span_seg["size"]
		deck_col.shape = deck_box
		deck_col.position = span_seg["pos"]
		deck_col.rotation = Vector3(float(span_seg["pitch"]), float(span_seg["rot"]), 0.0)
		_span_body.add_child(deck_col)
		_span_shapes.append(deck_col)

	for edge_s in [-3.05, 3.05]:
		var rc := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(0.32, 1.65, _central_len + 0.4)
		rc.shape = rbox
		var rp: Vector3 = Vector3(span_mid.x, _deck_y + arch_mid + 0.72, span_mid.z) + _side * edge_s
		rc.position = rp
		rc.rotation.y = _rot
		_span_body.add_child(rc)
		_span_shapes.append(rc)

	# Hurtbox de combate cobrindo o vão central e a junção das cabeceiras (atacável com qualquer arma/magia).
	_hurtbox = Hurtbox.new()
	_hurtbox.name = "HurtboxPonte"
	_hurtbox.setup(self, "estrutura", 1.0, 0)
	var hshape := CollisionShape3D.new()
	var hbox := BoxShape3D.new()
	hbox.size = Vector3(6.8, 3.2, _central_len + 4.0)
	hshape.shape = hbox
	hshape.position = Vector3(span_mid.x, _deck_y + 1.1, span_mid.z)
	hshape.rotation.y = _rot
	_hurtbox.add_child(hshape)
	add_child(_hurtbox)

	# Rótulo 3D de nome / integridade acima do centro da ponte.
	_status_label = Label3D.new()
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 24
	_status_label.pixel_size = 0.0085
	_status_label.outline_size = 5
	_status_label.position = Vector3(span_mid.x, _deck_y + 4.0, span_mid.z)
	_status_label.visibility_range_end = 58.0
	add_child(_status_label)
	_update_label()

func _find_rim_distance(world_map: WorldMap, center: Vector2, outward: Vector2,
		river_w: float, water_y: float) -> float:
	var min_d := river_w * 0.72 + 8.0
	var max_d := river_w * 1.45 + 16.0
	var best_d := max_d
	var best_h := -1e9
	var d := min_d
	while d <= max_d:
		var p := center + outward * d
		var h := world_map.get_height(p.x, p.y)
		if h > best_h:
			best_h = h
			best_d = d
		# Assim que atinge o topo estável da margem acima do rio, para ali.
		if d >= river_w * 0.95 + 8.0 and h > water_y + 2.2:
			var next_p := center + outward * (d + 4.0)
			var nh := world_map.get_height(next_p.x, next_p.y)
			if nh - h < 0.75:
				return d
		d += 4.0
	return best_d

func _make_sloped_deck_collider(p_a: Vector3, p_b: Vector3, width: float,
		thickness: float, extra_len: float = 0.4) -> Dictionary:
	var d := p_b - p_a
	var horiz := Vector2(d.x, d.z).length()
	var slope_len := maxf(d.length(), 0.2)
	var yaw := atan2(d.x, d.z)
	var pitch := -atan2(d.y, maxf(horiz, 0.001))
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var pos := p_a.lerp(p_b, 0.5) - b.y * (thickness * 0.5)
	return {
		"pos": pos,
		"size": Vector3(width, thickness, slope_len + extra_len),
		"rot": yaw,
		"pitch": pitch,
	}

func _build_approach_ramp(world_map: WorldMap, placements: Array, colliders: Array,
		rim_pos: Vector3, out_dir: Vector3, deck_piece: String) -> void:
	var ramp_len := 8.0
	var outer := rim_pos + out_dir * ramp_len
	var h_outer := world_map.get_height(outer.x, outer.z)
	var h_inner := _deck_y
	if absf(h_inner - h_outer) > 3.5:
		ramp_len = clampf(absf(h_inner - h_outer) * 2.2, 8.0, 14.0)
		outer = rim_pos + out_dir * ramp_len
		h_outer = world_map.get_height(outer.x, outer.z)
	var ramp_steps := maxi(ceili(ramp_len / 2.0), 4)
	for i in ramp_steps:
		var t := (float(i) + 0.5) / float(ramp_steps)
		var p := rim_pos.lerp(outer, t)
		var py := lerpf(h_inner, h_outer, t)
		for lane in [-2.0, 0.0, 2.0]:
			var lp: Vector3 = p + _side * lane
			HouseFactory.place(placements, deck_piece, Vector3(lp.x, py, lp.z), _rot)
	var p_outer := Vector3(outer.x, h_outer, outer.z)
	var p_inner := Vector3(rim_pos.x, h_inner + 0.01, rim_pos.z)
	colliders.append(_make_sloped_deck_collider(p_outer, p_inner, 6.4, 0.55, 0.8))

# --- Combate e destruição -----------------------------------------------------

func take_damage(payload: Dictionary) -> void:
	receive_hit(payload, null, _span_base_pos + Vector3(0.0, 1.0, 0.0), Vector3.FORWARD)

func receive_hit(payload: Dictionary, _attacker: Node, hit_position: Vector3,
		_hit_direction: Vector3) -> Dictionary:
	if _broken:
		return {"atingido": false}
	var dmg := maxf(float(payload.get("dano", 25.0)), 12.0)
	hp = maxf(hp - dmg, 0.0)
	_shake_t = 0.28
	var fx_pos := hit_position if hit_position != Vector3.ZERO else _span_base_pos + Vector3(0.0, 1.2, 0.0)
	SpellVFX.sparkle_burst(self, fx_pos, Color(0.92, 0.68, 0.36), 10, "spark")
	Sfx.play("bridge_hit", fx_pos)
	_spawn_splinters(fx_pos, 4)
	bridge_damaged.emit(bridge_name, hp, max_hp)
	if hp <= 0.0:
		_collapse()
	else:
		_update_label()
	return {
		"atingido": true, "dano": dmg, "parte": "ponte",
		"bloqueado": false, "esquivado": false,
	}

func _collapse() -> void:
	_broken = true
	_rebuild_timer = rebuild_duration
	Sfx.play("collapse", _span_base_pos)
	Sfx.play("bridge_hit", _span_base_pos, -2.0, 0.8)
	if _span_visual != null:
		_span_visual.visible = false
	for sh in _span_shapes:
		sh.set_deferred("disabled", true)
	if _hurtbox != null:
		_hurtbox.active = false
		_hurtbox.set_deferred("monitorable", false)
	# Efeito dramático de desabamento: tábuas e vigas caindo no cânion + poeira.
	for k in [-0.35, 0.0, 0.35]:
		var bp: Vector3 = _span_base_pos + _dir * (_central_len * k) + Vector3(0.0, 0.8, 0.0)
		SpellVFX.sparkle_burst(self, bp, Color(0.88, 0.66, 0.40), 14, "spark")
		SpellVFX.glow_sprite(self, bp, "glow", Color(0.85, 0.72, 0.50, 0.85), 3.6, 0.45, 0.8)
	_spawn_collapse_debris()
	_update_label()
	bridge_destroyed.emit(bridge_name)

func _rebuild() -> void:
	_broken = false
	hp = max_hp
	_shake_t = 0.0
	Sfx.play("bridge_rebuild", _span_base_pos)
	if _span_visual != null:
		_span_visual.visible = true
		_span_visual.position = _span_base_pos
		_span_visual.rotation = Vector3.ZERO
	for sh in _span_shapes:
		sh.set_deferred("disabled", false)
	if _hurtbox != null:
		_hurtbox.active = true
		_hurtbox.set_deferred("monitorable", true)
	SpellVFX.sparkle_burst(self, _span_base_pos + Vector3(0.0, 1.2, 0.0), Color(0.65, 0.90, 1.0), 16, "star")
	_update_label()
	bridge_rebuilt.emit(bridge_name)

func _spawn_splinters(at: Vector3, count: int) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#4a3832") if _is_magma else Color("#6b4426")
	mat.roughness = 0.90
	for i in count:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.18, 0.45), 0.08, randf_range(0.55, 1.15))
		mi.mesh = bm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.position = at + Vector3(randf_range(-0.8, 0.8), randf_range(0.1, 0.6), randf_range(-0.8, 0.8))
		add_child(mi)
		_debris.append({
			"node": mi,
			"vel": Vector3(randf_range(-4.0, 4.0), randf_range(2.5, 5.5), randf_range(-4.0, 4.0)),
			"spin": Vector3(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0), randf_range(-7.0, 7.0)),
			"life": 1.6,
		})

func _spawn_collapse_debris() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#443532") if _is_magma else Color("#5c3a21")
	mat.roughness = 0.90
	var count := 18
	for i in count:
		var t := (float(i) + 0.5) / float(count) - 0.5
		var pos := _span_base_pos + _dir * (t * _central_len) + _side * randf_range(-2.6, 2.6)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.35, 1.4), 0.14, randf_range(1.2, 2.6))
		mi.mesh = bm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.position = pos + Vector3(0.0, randf_range(0.0, 0.7), 0.0)
		mi.rotation.y = _rot + randf_range(-0.3, 0.3)
		add_child(mi)
		_debris.append({
			"node": mi,
			"vel": _side * randf_range(-3.2, 3.2) + Vector3(0.0, randf_range(-0.5, 2.8), 0.0),
			"spin": Vector3(randf_range(-4.5, 4.5), randf_range(-3.5, 3.5), randf_range(-4.5, 4.5)),
			"life": 3.4,
		})

func _process(delta: float) -> void:
	if _shake_t > 0.0 and not _broken and _span_visual != null:
		_shake_t = maxf(_shake_t - delta, 0.0)
		var amp := _shake_t * 0.45
		var sag := (1.0 - clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)) * 0.25
		_span_visual.position = _span_base_pos + Vector3(
			randf_range(-amp, amp), -sag + randf_range(-amp * 0.5, amp * 0.5), randf_range(-amp, amp))
		_span_visual.rotation.z = sin(_shake_t * 45.0) * 0.025
		if _shake_t <= 0.0:
			_span_visual.position = _span_base_pos - Vector3(0.0, sag, 0.0)
			_span_visual.rotation.z = (0.035 if hp < max_hp * 0.35 else 0.0)

	if _broken:
		var prev_sec := int(ceil(_rebuild_timer))
		_rebuild_timer -= delta
		if _rebuild_timer <= 0.0:
			_rebuild()
		elif int(ceil(_rebuild_timer)) != prev_sec:
			_update_label()

	if not _debris.is_empty():
		var i := _debris.size() - 1
		while i >= 0:
			var d: Dictionary = _debris[i]
			var life := float(d["life"]) - delta
			var node: Node3D = d["node"]
			if life <= 0.0 or not is_instance_valid(node):
				if is_instance_valid(node):
					node.queue_free()
				_debris.remove_at(i)
			else:
				d["life"] = life
				var vel: Vector3 = d["vel"]
				vel.y -= 18.0 * delta
				d["vel"] = vel
				node.position += vel * delta
				var spin: Vector3 = d["spin"]
				node.rotation += spin * delta
			i -= 1

func _update_label() -> void:
	if _status_label == null:
		return
	if _broken:
		_status_label.text = "%s (Destruída · %ds)" % [bridge_name, maxi(int(ceil(_rebuild_timer)), 1)]
		_status_label.modulate = Color(1.0, 0.38, 0.32)
	elif hp >= max_hp - 0.5:
		_status_label.text = bridge_name
		_status_label.modulate = Color(0.92, 0.88, 0.76)
	elif hp > max_hp * 0.35:
		_status_label.text = "%s · %d / %d HP" % [bridge_name, roundi(hp), roundi(max_hp)]
		_status_label.modulate = Color(1.0, 0.84, 0.35)
	else:
		_status_label.text = "%s · INSTÁVEL (%d / %d)" % [bridge_name, roundi(hp), roundi(max_hp)]
		_status_label.modulate = Color(1.0, 0.42, 0.28)

# --- Auxiliares de construção -------------------------------------------------

func _add_lantern(pos: Vector3, col: Color) -> void:
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.17
	sp.height = 0.34
	orb.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	orb.material_override = mat
	orb.position = pos
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.visibility_range_end = 220.0
	add_child(orb)

	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.3
	l.omni_range = 15.0
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 75.0
	l.distance_fade_length = 25.0
	l.position = pos + Vector3(0.0, 0.25, 0.0)
	add_child(l)

func _batch_into(root: Node3D, placements: Array) -> void:
	var groups: Dictionary = {}
	for p in placements:
		var path: String = p["path"]
		var xf: Transform3D = p["xf"]
		var parts := _piece_parts(path)
		for part in parts:
			var key: String = path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			groups[key]["xfs"].append(xf * (part["xf"] as Transform3D))
	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = 520.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mmi)

func _piece_parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var parts: Array = []
	var scene := AssetLoader.load_scene(path)
	if scene != null:
		var inst := scene.instantiate()
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		inst.free()
	_parts_cache[path] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		parts.append({"mesh": (node as MeshInstance3D).mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

func _build_static_body(root: Node3D, body_name: String, colliders: Array) -> void:
	if colliders.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = body_name
	root.add_child(body)
	for c in colliders:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c["size"]
		shape.shape = box
		shape.position = c["pos"]
		shape.rotation = Vector3(float(c.get("pitch", 0.0)), float(c.get("rot", 0.0)), 0.0)
		body.add_child(shape)
