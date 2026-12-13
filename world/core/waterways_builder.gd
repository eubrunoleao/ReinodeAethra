class_name WaterwaysBuilder
extends Node3D
## Constrói os rios, o lago central e o rio de magma como malhas contínuas
## subdivididas seguindo as splines do WorldMap, com vértices compartilhados
## nas curvas, UVs acompanhando o fluxo e orientação correta das normais (+Y).

var world_map: WorldMap
var water_material: Material
var swamp_material: Material
var magma_material: Material

func setup(map: WorldMap, p_water: Material, p_magma: Material, p_swamp: Material = null) -> void:
	world_map = map
	water_material = p_water
	magma_material = p_magma
	swamp_material = p_swamp if p_swamp != null else p_water
	_build_all()

func _build_all() -> void:
	for river in world_map.rivers:
		_build_river(river)
	_build_lake()

func _build_river(river: Dictionary) -> void:
	var pts: PackedVector2Array = river["pontos"]
	var levels: PackedFloat32Array = river["niveis"]
	var width: float = float(river["largura"])
	var depth: float = float(river["profundidade"])
	var is_magma: bool = StringName(river["tipo"]) == &"magma"
	var is_swamp: bool = String(river["nome"]).contains("Pantanoso")

	# Subdivide a spline em passos de ~24 m para acompanhar o relevo e animar ondas.
	var samples: Array[Dictionary] = []
	var accum_dist := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		var steps := maxi(ceili(seg_len / 24.0), 2)
		var start_s := 0 if i == 0 else 1
		for s in range(start_s, steps + 1):
			var t := float(s) / float(steps)
			var p := a.lerp(b, t)
			var target_y := lerpf(levels[i], levels[i + 1], t) - (1.2 if not is_magma else 1.8)
			# Mantém a superfície coerente com o leito real do terreno (sem flutuar nem sumir).
			var bed_h := world_map.get_height(p.x, p.y)
			var y := clampf(target_y, bed_h + 0.6, bed_h + depth * 0.92)
			if not samples.is_empty():
				var prev_p: Vector2 = samples[samples.size() - 1]["pos"]
				accum_dist += prev_p.distance_to(p)
			samples.append({"pos": p, "y": y, "dist": accum_dist})

	if samples.size() < 2:
		return

	# Calcula normais laterais suavizadas (miter) em cada vértice para eliminar fendas nas curvas.
	var left_pts := PackedVector3Array()
	var right_pts := PackedVector3Array()
	var dists := PackedFloat32Array()
	var half_w := width * 0.62  # margem extra para encaixar nas barrancas sem fresta
	for i in samples.size():
		var p: Vector2 = samples[i]["pos"]
		var y: float = float(samples[i]["y"])
		var d: float = float(samples[i]["dist"])
		var tang := Vector2.ZERO
		if i > 0:
			var prev_p: Vector2 = samples[i - 1]["pos"]
			tang += (p - prev_p).normalized()
		if i < samples.size() - 1:
			var next_p: Vector2 = samples[i + 1]["pos"]
			tang += (next_p - p).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector2(1.0, 0.0)
		else:
			tang = tang.normalized()
		var side := Vector2(-tang.y, tang.x) * half_w
		# Em Godot (+X direita, +Z baixo): left = p - side, right = p + side.
		left_pts.append(Vector3(p.x - side.x, y, p.y - side.y))
		right_pts.append(Vector3(p.x + side.x, y, p.y + side.y))
		dists.append(d)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_scale := 0.04
	for i in range(samples.size() - 1):
		var a0 := left_pts[i]
		var a1 := right_pts[i]
		var b0 := left_pts[i + 1]
		var b1 := right_pts[i + 1]
		var va := dists[i] * v_scale
		var vb := dists[i + 1] * v_scale
		# Winding horário visto de +Y -> normal +Y (visível de cima).
		_emit_river_quad(st, a0, b0, b1, a1, va, vb)

	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if is_magma:
		mi.material_override = magma_material
	elif is_swamp:
		mi.material_override = swamp_material
	else:
		mi.material_override = water_material
	mi.name = "Rio_" + String(river["nome"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_lake() -> void:
	var lake: Dictionary = world_map.lake
	var center: Vector2 = lake["centro"]
	var radius: float = float(lake["raio"])
	var level: float = float(lake["nivel"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 48
	var rings := 8
	var c := Vector3(center.x, level, center.y)

	# Disco subdividido em anéis concêntricos com winding horário (+Y para cima).
	for r_idx in rings:
		var r0 := radius * float(r_idx) / float(rings)
		var r1 := radius * float(r_idx + 1) / float(rings)
		for i in segments:
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var dir0 := Vector2(cos(a0), sin(a0))
			var dir1 := Vector2(cos(a1), sin(a1))
			if r_idx == 0:
				var p0 := Vector3(center.x + dir0.x * r1, level, center.y + dir0.y * r1)
				var p1 := Vector3(center.x + dir1.x * r1, level, center.y + dir1.y * r1)
				# Ordem (c, p0, p1) -> normal +Y (visível de cima com cull_back).
				_emit_water_v(st, c, Vector2(0.5, 0.5))
				_emit_water_v(st, p0, Vector2(0.5, 0.5) + dir0 * (0.5 / float(rings)))
				_emit_water_v(st, p1, Vector2(0.5, 0.5) + dir1 * (0.5 / float(rings)))
			else:
				var q00 := Vector3(center.x + dir0.x * r0, level, center.y + dir0.y * r0)
				var q10 := Vector3(center.x + dir0.x * r1, level, center.y + dir0.y * r1)
				var q11 := Vector3(center.x + dir1.x * r1, level, center.y + dir1.y * r1)
				var q01 := Vector3(center.x + dir1.x * r0, level, center.y + dir1.y * r0)
				var uv00 := Vector2(0.5, 0.5) + dir0 * (0.5 * float(r_idx) / float(rings))
				var uv10 := Vector2(0.5, 0.5) + dir0 * (0.5 * float(r_idx + 1) / float(rings))
				var uv11 := Vector2(0.5, 0.5) + dir1 * (0.5 * float(r_idx + 1) / float(rings))
				var uv01 := Vector2(0.5, 0.5) + dir1 * (0.5 * float(r_idx) / float(rings))
				_emit_water_v(st, q00, uv00)
				_emit_water_v(st, q10, uv10)
				_emit_water_v(st, q11, uv11)
				_emit_water_v(st, q00, uv00)
				_emit_water_v(st, q11, uv11)
				_emit_water_v(st, q01, uv01)

	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = water_material
	mi.name = "Lago_Aethra"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _emit_water_v(st: SurfaceTool, v: Vector3, uv: Vector2) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(uv)
	st.add_vertex(v)

func _emit_river_quad(st: SurfaceTool, a0: Vector3, b0: Vector3, b1: Vector3, a1: Vector3,
		va: float, vb: float) -> void:
	_emit_water_v(st, a0, Vector2(0.0, va))
	_emit_water_v(st, b0, Vector2(0.0, vb))
	_emit_water_v(st, b1, Vector2(1.0, vb))
	_emit_water_v(st, a0, Vector2(0.0, va))
	_emit_water_v(st, b1, Vector2(1.0, vb))
	_emit_water_v(st, a1, Vector2(1.0, va))
