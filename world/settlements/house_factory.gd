class_name HouseFactory
extends RefCounted
## Composição de casas, praças, torres e muralhas a partir do kit medieval.
## Não cria nós: devolve uma lista de colocações {"path", "xf"} que o
## SettlementStreamer agrupa em MultiMesh (poucas draw calls por cidade).

const KIT := "res://assets/packs/medieval_village/glTF/"

const STYLES := {
	"medieval": {
		"wall": "Wall_Plaster_Straight", "window": "Wall_Plaster_Window_Wide_Flat",
		"door": "Wall_Plaster_Door_Flat", "corner": "Corner_Exterior_Brick",
		"floor": "Floor_WoodDark", "roof4": "Roof_RoundTiles_4x4",
		"roof6": "Roof_RoundTiles_6x6", "door_leaf": "Door_1_Flat",
	},
	"rustico": {
		"wall": "Wall_UnevenBrick_Straight", "window": "Wall_UnevenBrick_Window_Wide_Flat",
		"door": "Wall_UnevenBrick_Door_Flat", "corner": "Corner_Exterior_Wood",
		"floor": "Floor_WoodDark", "roof4": "Roof_Wooden_2x1",
		"roof6": "Roof_Wooden_2x1_Center", "door_leaf": "Door_2_Flat",
	},
	"elfico": {
		"wall": "Wall_Plaster_Straight", "window": "Wall_Plaster_Window_Wide_Round",
		"door": "Wall_Plaster_Door_Round", "corner": "Corner_Exterior_Wood",
		"floor": "Floor_WoodLight", "roof4": "Roof_Wooden_2x1_Corner",
		"roof6": "Roof_Wooden_2x1", "door_leaf": "Door_4_Round",
	},
	"sombrio": {
		"wall": "Wall_UnevenBrick_Straight", "window": "Wall_UnevenBrick_Window_Thin_Round",
		"door": "Wall_UnevenBrick_Door_Round", "corner": "Corner_ExteriorWide_Brick",
		"floor": "Floor_UnevenBrick", "roof4": "Roof_RoundTiles_4x4",
		"roof6": "Roof_RoundTiles_6x6", "door_leaf": "Door_8_Round",
	},
}

static var _metrics: Dictionary = {}

static func metrics(piece: String) -> Dictionary:
	if _metrics.has(piece):
		return _metrics[piece]
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		_metrics[piece] = {"size": Vector3(4, 4, 0.3), "center": Vector3.ZERO}
		return _metrics[piece]
	var scene: PackedScene = AssetLoader.load_scene(path)
	var inst := scene.instantiate()
	var box := collect_aabb(inst, Transform3D.IDENTITY, AABB())
	inst.free()
	var m := {"size": box.size, "center": box.get_center()}
	_metrics[piece] = m
	return m

static func collect_aabb(node: Node, xform: Transform3D, acc: AABB) -> AABB:
	var t := xform
	if node is Node3D:
		t = xform * node.transform
	if node is MeshInstance3D:
		var b: AABB = t * node.get_aabb()
		acc = b if acc.size == Vector3.ZERO else acc.merge(b)
	for c in node.get_children():
		acc = collect_aabb(c, t, acc)
	return acc

## Adiciona uma peça alinhada pelo centro do AABB.
static func place(out: Array, piece: String, pos: Vector3, rot_y: float) -> void:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var m := metrics(piece)
	var basis := Basis(Vector3.UP, rot_y)
	var xf := Transform3D(basis, pos - basis * (m["center"] as Vector3))
	out.append({"path": path, "xf": xf})

## Igual a place(), mas com escala uniforme (ex.: folhas de portão maiores).
static func place_scaled(out: Array, piece: String, pos: Vector3, rot_y: float, s: float) -> void:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var m := metrics(piece)
	var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(s, s, s))
	var xf := Transform3D(basis, pos - basis * (m["center"] as Vector3))
	out.append({"path": path, "xf": xf})

## Adiciona um modelo de natureza (caminho completo) apoiado no chão.
static func place_nature(out: Array, path: String, pos: Vector3, rot_y: float, s: float = 1.0) -> void:
	if not AssetLoader.exists(path):
		return
	var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(s, s, s))
	out.append({"path": path, "xf": Transform3D(basis, pos)})

## Casa modular. Retorna o AABB local aproximado (para colisão).
static func build_house(out: Array, base: Vector3, rot_y: float, style_id: String, variant: int, colliders: Array = []) -> AABB:
	var style: Dictionary = STYLES.get(style_id, STYLES["medieval"])
	var wall := metrics(style["wall"])
	var wall_size: Vector3 = wall["size"]
	var w: float = maxf(wall_size.x, 1.0)
	var h: float = maxf(wall_size.y, 1.0)
	var n := 2 + (variant % 2)            # módulos por lado
	var half := n * w * 0.5
	var floors := 2 if n >= 3 and variant % 3 == 0 else 1
	var basis := Basis(Vector3.UP, rot_y)
	# Piso.
	for ix in n:
		for iz in n:
			var fp := Vector3(-half + w * (ix + 0.5), 0.04, -half + w * (iz + 0.5))
			place(out, style["floor"], base + basis * fp, rot_y)
	# Andares de parede.
	for f in floors:
		var y := f * h
		for ix in n:
			var x := -half + w * (ix + 0.5)
			var front: String = style["wall"]
			if f == 0 and ix == int(n * 0.5):
				front = style["door"]
			elif (ix + variant) % 2 == 0:
				front = style["window"]
			place(out, front, base + basis * Vector3(x, y + h * 0.5, half), rot_y)
			place(out, style["wall"], base + basis * Vector3(x, y + h * 0.5, -half), rot_y + PI)
		for iz in n:
			var z := -half + w * (iz + 0.5)
			var side: String = style["window"] if (iz + variant) % 3 == 0 else style["wall"]
			place(out, side, base + basis * Vector3(half, y + h * 0.5, z), rot_y - PI * 0.5)
			place(out, side, base + basis * Vector3(-half, y + h * 0.5, z), rot_y + PI * 0.5)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				place(out, style["corner"], base + basis * Vector3(sx * half, y + h * 0.5, sz * half), rot_y)
	# Colisão fiel às paredes: o vão da porta é realmente passável.
	for f in floors:
		var cy := f * h + h * 0.5
		colliders.append({"tipo": "box", "pos": base + basis * Vector3(0, cy, -half),
			"size": Vector3(n * w, h, 0.6), "rot": rot_y})
		for sx in [-1.0, 1.0]:
			colliders.append({"tipo": "box", "pos": base + basis * Vector3(sx * half, cy, 0),
				"size": Vector3(n * w, h, 0.6), "rot": rot_y + PI * 0.5})
		if f == 0:
			var door_cx := -half + w * (int(n * 0.5) + 0.5)
			var left_len := (door_cx - w * 0.5) + half
			if left_len > 0.05:
				colliders.append({"tipo": "box",
					"pos": base + basis * Vector3((-half + door_cx - w * 0.5) * 0.5, cy, half),
					"size": Vector3(left_len, h, 0.6), "rot": rot_y})
			var right_start := door_cx + w * 0.5
			var right_len := half - right_start
			if right_len > 0.05:
				colliders.append({"tipo": "box",
					"pos": base + basis * Vector3((right_start + half) * 0.5, cy, half),
					"size": Vector3(right_len, h, 0.6), "rot": rot_y})
		else:
			colliders.append({"tipo": "box", "pos": base + basis * Vector3(0, cy, half),
				"size": Vector3(n * w, h, 0.6), "rot": rot_y})
	# Telhado.
	var roof_piece: String = style["roof4"] if n == 2 else style["roof6"]
	var roof := metrics(roof_piece)
	var roof_size: Vector3 = roof["size"]
	var roof_y: float = floors * h + roof_size.y * 0.5
	place(out, roof_piece, base + basis * Vector3(0, roof_y, 0), rot_y)
	# Porta, chaminé e varanda.
	place(out, style["door_leaf"], base + basis * Vector3(0, h * 0.42, half + 0.22), rot_y)
	place(out, "Prop_Chimney", base + basis * Vector3(half * 0.45, floors * h + 2.0, 0.0), rot_y)
	if floors >= 2 and variant % 2 == 0:
		place(out, "Balcony_Simple_Straight", base + basis * Vector3(0, h + 1.0, half + 0.35), rot_y)
	var total_h := floors * h + roof_size.y
	return AABB(base - basis * Vector3(half, 0, half), Vector3(n * w, total_h, n * w))

## Praça central com piso de tijolos assentado no terreno e torre de vigia.
static func build_plaza(out: Array, center: Vector3, radius: float, colliders: Array = [],
		ground_fn := Callable()) -> void:
	var tile := 2.0
	var n := int(radius / tile)
	for ix in range(-n, n):
		for iz in range(-n, n):
			if Vector2(ix, iz).length() * tile <= radius:
				var x := center.x + ix * tile
				var z := center.z + iz * tile
				place(out, "Floor_RedBrick", Vector3(x, ground_at(ground_fn, x, z) + 0.03, z), 0.0)
	var wall := metrics("Wall_Plaster_Straight")
	var h: float = (wall["size"] as Vector3).y
	var g := ground_at(ground_fn, center.x, center.z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			place(out, "Wall_Plaster_Window_Wide_Flat", center + Vector3(sx * 2.0, g + h * 0.5, sz * 2.0), 0.0)
			place(out, "Wall_Plaster_Door_Flat", center + Vector3(sx * 4.0, g + h * 0.5, sz * 2.0), 0.0)
	place(out, "Roof_Tower_RoundTiles", center + Vector3(0, g + h + 3.6, 0), 0.0)
	colliders.append({"tipo": "box", "pos": center + Vector3(0, g + h * 0.5, 0),
		"size": Vector3(6.0, h, 6.0), "rot": 0.0})
	# Bancas e caixas ao redor da praça.
	for i in 6:
		var a := TAU * i / 6.0
		var px := center.x + cos(a) * (radius * 0.62)
		var pz := center.z + sin(a) * (radius * 0.62)
		place(out, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon",
			Vector3(px, ground_at(ground_fn, px, pz), pz), a)

## Altura do terreno em (x, z) via função fornecida pelo chamador.
static func ground_at(ground_fn: Callable, x: float, z: float) -> float:
	if ground_fn.is_valid():
		return float(ground_fn.call(x, z))
	return 0.0

## Muralha monumental: alvenaria espessa (linha externa + interna), várias
## fiadas, passadiço, ameias, torres e casas de portão com folhas visíveis.
## Acompanha a altura do terreno em cada módulo.
static func build_city_wall(out: Array, center: Vector3, radius: float, gates: Array,
		style_id: String = "medieval", colliders: Array = [], segments: int = 8,
		ground_fn := Callable(), rows: int = 2, phase: float = 0.0) -> void:
	var style: Dictionary = STYLES.get(style_id, STYLES["medieval"])
	var wall := metrics(style["wall"])
	var wall_size: Vector3 = wall["size"]
	var w: float = maxf(wall_size.x, 1.0)
	var h: float = maxf(wall_size.y, 1.0)
	var thickness := 1.15
	for s in segments:
		var a0 := TAU * s / segments + phase
		var a1 := TAU * (s + 1) / segments + phase
		var p0 := center + Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := center + Vector3(cos(a1), 0, sin(a1)) * radius
		var length := p0.distance_to(p1)
		var count := maxi(int(length / w), 2)
		var dir := (p1 - p0).normalized()
		var rot := atan2(dir.x, dir.z) + PI
		var is_gate: bool = gates.has(s)
		var gate_center := int(count * 0.5)
		var gate_half := 1
		var gy_sum := 0.0
		for i in count:
			var t := (i + 0.5) / count
			var p := p0.lerp(p1, t)
			var gy := ground_at(ground_fn, p.x, p.z)
			gy_sum += gy
			var inward: Vector3 = (center - p).normalized()
			if is_gate and absi(i - gate_center) <= gate_half:
				if i == gate_center:
					# Arco empilhado: portão alto e realmente passável.
					for row in rows:
						place(out, "Wall_Arch", p + Vector3(0, gy + h * (row + 0.5), 0), rot)
				continue
			# Corpo duplo (externo + interno) = muralha espessa.
			for row in rows:
				place(out, style["wall"], p + Vector3(0, gy + h * (row + 0.5), 0), rot)
				place(out, style["wall"], p + Vector3(0, gy + h * (row + 0.5), 0) + inward * thickness, rot)
			# Passadiço de patrulha e ameias.
			place(out, "Floor_WoodDark", p + Vector3(0, gy + h * rows + 0.04, 0) + inward * (thickness * 0.5), rot)
			if i % 2 == 0:
				place(out, "Prop_Brick1", p + Vector3(0, gy + h * rows + 0.5, 0), rot)
		var avg_gy := gy_sum / maxf(count, 1.0)
		var seg_rot := atan2(-dir.z, dir.x)
		var wall_top := h * rows
		if is_gate:
			var gap := (gate_half * 2 + 1) * w
			var part := maxf((length - gap) * 0.5, 1.0)
			for side in [-1.0, 1.0]:
				var gc: Vector3 = (p0 + p1) * 0.5 + dir * float(side) * (gap * 0.5 + part * 0.5)
				colliders.append({"tipo": "box", "pos": gc + Vector3(0, avg_gy + wall_top * 0.5, 0),
					"size": Vector3(part, wall_top, 3.2), "rot": seg_rot})
			var gate_p := (p0 + p1) * 0.5
			var gate_gy := ground_at(ground_fn, gate_p.x, gate_p.z)
			var inward_g: Vector3 = (center - gate_p).normalized()
			# Torres gêmeas da casa do portão.
			for side in [-1.0, 1.0]:
				var tp: Vector3 = gate_p + dir * float(side) * (gap * 0.5 + w)
				_tower(out, tp, h, ground_fn, rows + 1)
			# Folhas do portão abertas contra a parede interna.
			for side in [-1.0, 1.0]:
				var lp: Vector3 = gate_p + dir * float(side) * (gap * 0.5 - 0.4) + inward_g * 0.7
				place_scaled(out, style["door_leaf"], lp + Vector3(0, gate_gy + 1.6, 0),
					rot + PI * 0.5 * float(side), 2.6)
		else:
			colliders.append({"tipo": "box", "pos": (p0 + p1) * 0.5 + Vector3(0, avg_gy + wall_top * 0.5, 0),
				"size": Vector3(length, wall_top, 3.2), "rot": seg_rot})
		# Torre no vértice.
		_tower(out, p1, h, ground_fn, rows)

static func _tower(out: Array, p: Vector3, h: float, ground_fn: Callable, rows: int = 2) -> void:
	var gy := ground_at(ground_fn, p.x, p.z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for row in rows:
				place(out, "Wall_Plaster_Straight", Vector3(p.x + sx * 2.0, gy + h * (row + 0.5), p.z + sz * 2.0), 0.0)
			place(out, "Wall_Plaster_Window_Wide_Round", Vector3(p.x + sx * 2.0, gy + h * (rows + 0.5), p.z + sz * 2.0), 0.0)
	place(out, "Roof_Tower_RoundTiles", Vector3(p.x, gy + h * (rows + 1.0) + 3.1, p.z), 0.0)

## Cerca de madeira ao longo de um segmento.
static func build_fence(out: Array, a: Vector3, b: Vector3, colliders: Array = []) -> void:
	var fence := metrics("Prop_WoodenFence_Single")
	var fw: float = maxf((fence["size"] as Vector3).x, 1.0)
	var length := a.distance_to(b)
	var count := int(length / fw)
	var dir := (b - a).normalized()
	var rot := atan2(dir.x, dir.z) + PI * 0.5
	var col_rot := atan2(-dir.z, dir.x)
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count)
		place(out, "Prop_WoodenFence_Single", p, rot)
		colliders.append({"tipo": "box", "pos": p + Vector3(0, 0.4, 0),
			"size": Vector3(fw, 0.8, 0.3), "rot": col_rot})
