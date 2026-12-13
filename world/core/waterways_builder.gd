class_name WaterwaysBuilder
extends Node3D
## Constrói os rios, o lago central e o rio de magma como malhas contínuas
## seguindo as splines definidas no WorldMap.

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
	var width: float = river["largura"]
	var is_magma: bool = StringName(river["tipo"]) == &"magma"
	var is_swamp: bool = String(river["nome"]).contains("Pantanoso")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * width * 0.5
		var ya: float = levels[i] - (1.2 if not is_magma else 2.0)
		var yb: float = levels[i + 1] - (1.2 if not is_magma else 2.0)
		var a0 := Vector3(a.x - side.x, ya, a.y - side.y)
		var a1 := Vector3(a.x + side.x, ya, a.y + side.y)
		var b0 := Vector3(b.x - side.x, yb, b.y - side.y)
		var b1 := Vector3(b.x + side.x, yb, b.y + side.y)
		_add_quad(st, a0, b0, b1, a1)
	st.generate_normals()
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
	var radius: float = lake["raio"]
	var level: float = lake["nivel"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 48
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var p0 := Vector3(center.x + cos(a0) * radius, level, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, level, center.y + sin(a1) * radius)
		var c := Vector3(center.x, level, center.y)
		st.set_uv(Vector2(0, 0)); st.add_vertex(c)
		st.set_uv(Vector2(cos(a1), sin(a1))); st.add_vertex(p1)
		st.set_uv(Vector2(cos(a0), sin(a0))); st.add_vertex(p0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = water_material
	mi.name = "Lago_Aethra"
	add_child(mi)

func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var uv_scale := 0.08
	var verts := [a, b, c, a, c, d]
	for v in verts:
		st.set_uv(Vector2(v.x, v.z) * uv_scale)
		st.add_vertex(v)
