class_name HouseFactory
extends RefCounted
## Composição de casas, praças, torres e muralhas a partir do kit medieval.
## Não cria nós: devolve uma lista de colocações {"path", "xf"} que o
## SettlementStreamer agrupa em MultiMesh (poucas draw calls por cidade).
##
## Convenção do kit (glTF):
## - Pivô nativo em (0, 0, 0) na base de cada peça.
## - Paredes têm largura 2,0 m no eixo X local, altura útil 3,0 m no eixo Y,
##   face externa em Z = 0 (crescendo para dentro até Z = -0,2 m).
## - Telhados têm o encaixe da parede em Y = 0 e beirais descendo abaixo de 0.

const KIT := "res://assets/packs/medieval_village/glTF/"
const WALL_W := 2.0
const WALL_H := 3.0

const STYLES := {
	"medieval": {
		"wall": "Wall_Plaster_Straight",
		"wall_alt": "Wall_Plaster_WoodGrid",
		"window": "Wall_Plaster_Window_Wide_Flat",
		"window_alt": "Wall_Plaster_Window_Wide_Flat2",
		"window_pane": "Window_Wide_Flat1",
		"window_shutter": "WindowShutters_Wide_Flat_Open",
		"door": "Wall_Plaster_Door_Flat",
		"door_frame": "DoorFrame_Flat_WoodDark",
		"door_leaf": "Door_1_Flat",
		"corner": "Corner_Exterior_Brick",
		"floor": "Floor_WoodDark",
		"roof_type": "tiles",
		"balcony": "Balcony_Cross_Straight",
		"chimney": "Prop_Chimney",
	},
	"cabana": {
		"wall": "Wall_Plaster_WoodGrid",
		"wall_alt": "Wall_UnevenBrick_Straight",
		"window": "Wall_Plaster_Window_Wide_Flat2",
		"window_alt": "Wall_Plaster_Window_Wide_Flat",
		"window_pane": "Window_Wide_Flat1",
		"window_shutter": "WindowShutters_Wide_Flat_Open",
		"door": "Wall_Plaster_Door_Flat",
		"door_frame": "DoorFrame_Flat_WoodDark",
		"door_leaf": "Door_2_Flat",
		"corner": "Corner_ExteriorWide_Wood",
		"floor": "Floor_WoodDark",
		"roof_type": "wooden",
		"balcony": "Balcony_Simple_Straight",
		"chimney": "Prop_Chimney2",
	},
	"rustico": {
		"wall": "Wall_UnevenBrick_Straight",
		"wall_alt": "Wall_Plaster_WoodGrid",
		"window": "Wall_UnevenBrick_Window_Wide_Flat",
		"window_alt": "Wall_UnevenBrick_Window_Wide_Flat",
		"window_pane": "Window_Wide_Flat1",
		"window_shutter": "",
		"door": "Wall_UnevenBrick_Door_Flat",
		"door_frame": "DoorFrame_Flat_WoodDark",
		"door_leaf": "Door_2_Flat",
		"corner": "Corner_ExteriorWide_Wood",
		"floor": "Floor_WoodDark",
		"roof_type": "wooden",
		"balcony": "Balcony_Simple_Straight",
		"chimney": "Prop_Chimney2",
	},
	"elfico": {
		"wall": "Wall_Plaster_Straight",
		"wall_alt": "Wall_Plaster_WoodGrid",
		"window": "Wall_Plaster_Window_Wide_Round",
		"window_alt": "Wall_Plaster_Window_Thin_Round",
		"window_pane": "Window_Wide_Round1",
		"window_shutter": "WindowShutters_Wide_Round_Open",
		"door": "Wall_Plaster_Door_Round",
		"door_frame": "DoorFrame_Round_WoodDark",
		"door_leaf": "Door_4_Round",
		"corner": "Corner_Exterior_Wood",
		"floor": "Floor_WoodLight",
		"roof_type": "wooden",
		"balcony": "Balcony_Simple_Straight",
		"chimney": "Prop_Chimney2",
	},
	"anao": {
		"wall": "Wall_UnevenBrick_Straight",
		"wall_alt": "Wall_UnevenBrick_Straight",
		"window": "Wall_UnevenBrick_Window_Wide_Round",
		"window_alt": "Wall_UnevenBrick_Window_Wide_Flat",
		"window_pane": "Window_Wide_Round1",
		"window_shutter": "WindowShutters_Wide_Round_Open",
		"door": "Wall_UnevenBrick_Door_Round",
		"door_frame": "DoorFrame_Round_Brick",
		"door_leaf": "Door_4_Round",
		"corner": "Corner_ExteriorWide_Brick",
		"floor": "Floor_Brick",
		"roof_type": "tiles",
		"balcony": "Balcony_Cross_Straight",
		"chimney": "Prop_Chimney",
	},
	"draconiano": {
		"wall": "Wall_UnevenBrick_Straight",
		"wall_alt": "Wall_UnevenBrick_Straight",
		"window": "Wall_UnevenBrick_Window_Wide_Round",
		"window_alt": "Wall_UnevenBrick_Window_Thin_Round",
		"window_pane": "Window_Wide_Round1",
		"window_shutter": "",
		"door": "Wall_UnevenBrick_Door_Round",
		"door_frame": "DoorFrame_Round_Brick",
		"door_leaf": "Door_8_Round",
		"corner": "Corner_ExteriorWide_Brick",
		"floor": "Floor_UnevenBrick",
		"roof_type": "tiles",
		"balcony": "Balcony_Cross_Straight",
		"chimney": "Prop_Chimney",
	},
	"sombrio": {
		"wall": "Wall_UnevenBrick_Straight",
		"wall_alt": "Wall_UnevenBrick_Straight",
		"window": "Wall_UnevenBrick_Window_Thin_Round",
		"window_alt": "Wall_UnevenBrick_Window_Thin_Round",
		"window_pane": "Window_Thin_Round1",
		"window_shutter": "WindowShutters_Thin_Round_Open",
		"door": "Wall_UnevenBrick_Door_Round",
		"door_frame": "DoorFrame_Round_Brick",
		"door_leaf": "Door_8_Round",
		"corner": "Corner_ExteriorWide_Brick",
		"floor": "Floor_UnevenBrick",
		"roof_type": "tiles",
		"balcony": "Balcony_Cross_Straight",
		"chimney": "Prop_Chimney2",
	},
}

static var _metrics: Dictionary = {}

static func metrics(piece: String) -> Dictionary:
	if _metrics.has(piece):
		return _metrics[piece]
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		_metrics[piece] = {
			"size": Vector3(WALL_W, WALL_H, 0.3),
			"center": Vector3(0.0, WALL_H * 0.5, 0.0),
			"min": Vector3(-WALL_W * 0.5, 0.0, -0.15),
			"max": Vector3(WALL_W * 0.5, WALL_H, 0.15),
		}
		return _metrics[piece]
	var scene: PackedScene = AssetLoader.load_scene(path)
	var inst := scene.instantiate()
	var box := collect_aabb(inst, Transform3D.IDENTITY, AABB())
	inst.free()
	var m := {
		"size": box.size,
		"center": box.get_center(),
		"min": box.position,
		"max": box.end,
	}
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

## Adiciona uma peça preservando o pivô nativo do kit (base em Y = 0).
static func place(out: Array, piece: String, pos: Vector3, rot_y: float) -> void:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var basis := Basis(Vector3.UP, rot_y)
	out.append({"path": path, "xf": Transform3D(basis, pos)})

## Igual a place(), mas com escala uniforme em torno do pivô nativo.
static func place_scaled(out: Array, piece: String, pos: Vector3, rot_y: float, s: float) -> void:
	place_scaled_xyz(out, piece, pos, rot_y, Vector3(s, s, s))

## Igual a place(), mas com escala local independente por eixo (X, Y, Z).
static func place_scaled_xyz(out: Array, piece: String, pos: Vector3, rot_y: float, scale_v: Vector3) -> void:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var basis := Basis(Vector3.UP, rot_y).scaled_local(scale_v)
	out.append({"path": path, "xf": Transform3D(basis, pos)})

## Adiciona uma peça apoiando a base real do AABB (min.y) exatamente em pos.y.
static func place_grounded(out: Array, piece: String, pos: Vector3, rot_y: float, s: float = 1.0) -> void:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var m := metrics(piece)
	var min_y: float = (m["min"] as Vector3).y
	var basis := Basis(Vector3.UP, rot_y).scaled_local(Vector3(s, s, s))
	out.append({"path": path, "xf": Transform3D(basis, pos - Vector3(0.0, min_y * s, 0.0))})

## Adiciona um modelo de natureza (caminho completo) apoiado no chão.
static func place_nature(out: Array, path: String, pos: Vector3, rot_y: float, s: float = 1.0) -> void:
	if not AssetLoader.exists(path):
		return
	var basis := Basis(Vector3.UP, rot_y).scaled_local(Vector3(s, s, s))
	out.append({"path": path, "xf": Transform3D(basis, pos)})

## Dimensões modulares (nx módulos em X, nz módulos em Z) e andares por variante.
static func house_dims(variant: int) -> Vector3i:
	match posmod(variant, 8):
		0: return Vector3i(2, 2, 1)  # 4×4 m térrea (cabana/casa compacta)
		1: return Vector3i(3, 3, 1)  # 6×6 m térrea
		2: return Vector3i(2, 3, 1)  # 4×6 m retangular (chalé / casa comprida)
		3: return Vector3i(3, 3, 2)  # 6×6 m 2 andares (sobrado com varanda)
		4: return Vector3i(2, 3, 2)  # 4×6 m 2 andares (sobrado medieval estreito)
		5: return Vector3i(3, 4, 1)  # 6×8 m térrea (casarão / oficina / celeiro)
		6: return Vector3i(3, 4, 2)  # 6×8 m 2 andares (mansão / estalagem)
		_: return Vector3i(2, 2, 2)  # 4×4 m 2 andares (casa-torre)

## Retorna o lado máximo (em metros) de uma casa para a variante informada.
static func house_footprint(variant: int) -> float:
	var dims := house_dims(variant)
	return float(maxi(dims.x, dims.y)) * WALL_W

## Casa modular completa (quadrada ou retangular 4×4, 4×6, 6×6, 6×8 m): fundação,
## pisos, paredes com enxaimel (WoodGrid), janelas com vidro e venezianas, porta aberta
## no vão real, cantos rotacionados, varanda com laje e telhado vedado com empenas.
static func build_house(out: Array, base: Vector3, rot_y: float, style_id: String, variant: int,
		colliders: Array = [], ground_fn := Callable(), lift: float = 0.0) -> AABB:
	var style: Dictionary = STYLES.get(style_id, STYLES["medieval"])
	var w := WALL_W
	var h := WALL_H
	var dims := house_dims(variant)
	var nx := dims.x
	var nz := dims.y
	var floors := dims.z
	var half_x := float(nx) * w * 0.5
	var half_z := float(nz) * w * 0.5
	var basis := Basis(Vector3.UP, rot_y)

	# Amostra o terreno nos 4 cantos + centro para nunca flutuar nem enterrar o piso.
	var house_base := base
	var g_min := base.y
	var g_max := base.y
	if ground_fn.is_valid():
		g_min = ground_at(ground_fn, base.x, base.z)
		g_max = g_min
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var cp := base + basis * Vector3(sx * half_x, 0.0, sz * half_z)
				var gy := ground_at(ground_fn, cp.x, cp.z)
				g_min = minf(g_min, gy)
				g_max = maxf(g_max, gy)
		if lift > 0.01:
			house_base = Vector3(base.x, g_max + lift, base.z)
		else:
			house_base = Vector3(base.x, g_max + 0.03, base.z)

	# Fundação de pedra sob a casa (apenas para casas apoiadas no solo):
	# sela qualquer desnível residual entre os 4 cantos e transições de LOD.
	if lift <= 0.01:
		var skirt_h: float = maxf((house_base.y - g_min) + 0.48, 0.48)
		var skirt_sy: float = skirt_h / h
		var skirt_y: float = -skirt_h + 0.02
		var inset := 0.02
		for ix in nx:
			var x := -half_x + w * (float(ix) + 0.5)
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				house_base + basis * Vector3(x, skirt_y, half_z - inset), rot_y, Vector3(1.0, skirt_sy, 1.0))
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				house_base + basis * Vector3(x, skirt_y, -half_z + inset), rot_y + PI, Vector3(1.0, skirt_sy, 1.0))
		for iz in nz:
			var z := -half_z + w * (float(iz) + 0.5)
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				house_base + basis * Vector3(half_x - inset, skirt_y, z), rot_y + PI * 0.5, Vector3(1.0, skirt_sy, 1.0))
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				house_base + basis * Vector3(-half_x + inset, skirt_y, z), rot_y - PI * 0.5, Vector3(1.0, skirt_sy, 1.0))

	# Pisos (térreo e laje intermediária no 2º andar).
	var floor_piece: String = style["floor"]
	for ix in nx:
		for iz in nz:
			var fx := -half_x + w * (float(ix) + 0.5)
			var fz := -half_z + w * (float(iz) + 0.5)
			place(out, floor_piece, house_base + basis * Vector3(fx, 0.02, fz), rot_y)
			if floors >= 2:
				place(out, floor_piece, house_base + basis * Vector3(fx, h, fz), rot_y)

	# Andares de parede: +Z local sempre voltado para o exterior da casa.
	var door_ix := nx >> 1
	var door_cx := -half_x + w * (float(door_ix) + 0.5)
	var wall_piece: String = style["wall"]
	var wall_alt: String = String(style.get("wall_alt", wall_piece))
	var win_piece: String = style["window"]
	var win_pane: String = style["window_pane"]
	var win_shutter: String = String(style.get("window_shutter", ""))
	var door_wall: String = style["door"]
	var door_frame: String = style["door_frame"]
	var corner_piece: String = style["corner"]
	var has_vines := (style_id == "elfico" or style_id == "sombrio" or style_id == "cabana")

	for f in floors:
		var y := float(f) * h
		var use_wall := wall_alt if (f >= 1 or (variant % 3 == 2 and wall_alt != wall_piece)) else wall_piece
		for ix in nx:
			var x := -half_x + w * (float(ix) + 0.5)
			# Parede frontal (+Z)
			var fpos := house_base + basis * Vector3(x, y, half_z)
			if f == 0 and ix == door_ix:
				place(out, door_wall, fpos, rot_y)
				place(out, door_frame, fpos, rot_y)
			elif (ix + variant + f) % 2 == 0:
				place(out, win_piece, fpos, rot_y)
				place(out, win_pane, fpos, rot_y)
				if win_shutter != "":
					place(out, win_shutter, fpos, rot_y)
			else:
				place(out, use_wall, fpos, rot_y)
				if has_vines and f == 0 and (ix + variant) % 2 == 1:
					var vine := "Prop_Vine1" if variant % 2 == 0 else "Prop_Vine2"
					place(out, vine, house_base + basis * Vector3(x, y + 2.45, half_z + 0.03), rot_y)
			# Parede traseira (-Z)
			var bpos := house_base + basis * Vector3(x, y, -half_z)
			if (ix + variant + f + 1) % 3 == 0:
				place(out, win_piece, bpos, rot_y + PI)
				place(out, win_pane, bpos, rot_y + PI)
			else:
				place(out, use_wall, bpos, rot_y + PI)

		for iz in nz:
			var z := -half_z + w * (float(iz) + 0.5)
			# Parede direita (+X): +PI/2 aponta +Z local para +X (exterior)
			var rpos := house_base + basis * Vector3(half_x, y, z)
			if (iz + variant + f) % 3 == 0:
				place(out, win_piece, rpos, rot_y + PI * 0.5)
				place(out, win_pane, rpos, rot_y + PI * 0.5)
				if win_shutter != "" and f == 0:
					place(out, win_shutter, rpos, rot_y + PI * 0.5)
			else:
				place(out, use_wall, rpos, rot_y + PI * 0.5)
				if has_vines and f == 0 and iz == 0:
					place(out, "Prop_Vine4", house_base + basis * Vector3(half_x + 0.03, y + 2.2, z), rot_y + PI * 0.5)
			# Parede esquerda (-X): -PI/2 aponta +Z local para -X (exterior)
			var lpos := house_base + basis * Vector3(-half_x, y, z)
			if (iz + variant + f + 1) % 3 == 0:
				place(out, win_piece, lpos, rot_y - PI * 0.5)
				place(out, win_pane, lpos, rot_y - PI * 0.5)
			else:
				place(out, use_wall, lpos, rot_y - PI * 0.5)

		# 4 cantos exteriores rotacionados individualmente para abraçar cada quina.
		place(out, corner_piece, house_base + basis * Vector3(-half_x, y, half_z), rot_y)
		place(out, corner_piece, house_base + basis * Vector3(half_x, y, half_z), rot_y + PI * 0.5)
		place(out, corner_piece, house_base + basis * Vector3(half_x, y, -half_z), rot_y + PI)
		place(out, corner_piece, house_base + basis * Vector3(-half_x, y, -half_z), rot_y - PI * 0.5)

	# Folha da porta alinhada na dobradiça do vão real (door_cx) e aberta para dentro.
	var door_leaf: String = style["door_leaf"]
	place(out, door_leaf, house_base + basis * Vector3(door_cx - 0.54, 0.0, half_z - 0.14), rot_y + 1.50)

	# Colisão fiel às paredes: o vão da porta em door_cx é realmente passável.
	var wall_t := 0.45
	var wall_off_x := half_x - 0.10
	var wall_off_z := half_z - 0.10
	if lift > 0.01:
		colliders.append({
			"tipo": "box",
			"pos": house_base + basis * Vector3(0.0, -0.05, 0.0),
			"size": Vector3(float(nx) * w, 0.12, float(nz) * w),
			"rot": rot_y,
		})
	for f in floors:
		var cy := float(f) * h + h * 0.5
		colliders.append({
			"tipo": "box", "pos": house_base + basis * Vector3(0.0, cy, -wall_off_z),
			"size": Vector3(float(nx) * w, h, wall_t), "rot": rot_y,
		})
		for sx in [-1.0, 1.0]:
			colliders.append({
				"tipo": "box", "pos": house_base + basis * Vector3(sx * wall_off_x, cy, 0.0),
				"size": Vector3(float(nz) * w, h, wall_t), "rot": rot_y + PI * 0.5,
			})
		if f == 0:
			var left_len := (door_cx - w * 0.5) + half_x
			if left_len > 0.05:
				colliders.append({
					"tipo": "box",
					"pos": house_base + basis * Vector3((-half_x + door_cx - w * 0.5) * 0.5, cy, wall_off_z),
					"size": Vector3(left_len, h, wall_t), "rot": rot_y,
				})
			var right_start := door_cx + w * 0.5
			var right_len := half_x - right_start
			if right_len > 0.05:
				colliders.append({
					"tipo": "box",
					"pos": house_base + basis * Vector3((right_start + half_x) * 0.5, cy, wall_off_z),
					"size": Vector3(right_len, h, wall_t), "rot": rot_y,
				})
		else:
			colliders.append({
				"tipo": "box", "pos": house_base + basis * Vector3(0.0, cy, wall_off_z),
				"size": Vector3(float(nx) * w, h, wall_t), "rot": rot_y,
			})

	# Telhado assentado exatamente no topo das paredes (y = floors * 3.0) + empenas.
	var roof_y := float(floors) * h
	var chimney_piece: String = String(style.get("chimney", "Prop_Chimney"))
	var roof_height := _build_roof(out, house_base, basis, rot_y, nx, nz, half_x, half_z, roof_y, String(style["roof_type"]), chimney_piece)

	# Varanda no 2º andar com laje de apoio + guarda-corpo frontal e laterais.
	if floors >= 2 and variant % 2 == 0:
		var balc: String = String(style.get("balcony", "Balcony_Simple_Straight"))
		place(out, "Floor_WoodDark_Half3", house_base + basis * Vector3(0.0, h, half_z), rot_y + PI)
		place(out, balc, house_base + basis * Vector3(0.0, h, half_z), rot_y)
		place_scaled_xyz(out, "Balcony_Simple_Straight",
			house_base + basis * Vector3(0.0, h, half_z + 0.5), rot_y + PI * 0.5, Vector3(0.5, 1.0, 1.0))
		place_scaled_xyz(out, "Balcony_Simple_Straight",
			house_base + basis * Vector3(0.0, h, half_z + 0.5), rot_y - PI * 0.5, Vector3(0.5, 1.0, 1.0))

	var total_h := roof_y + roof_height
	return AABB(house_base - basis * Vector3(half_x, 0.0, half_z), Vector3(float(nx) * w, total_h, float(nz) * w))

## Cabana rústica acolhedora (4×4 ou 4×6 m) com varandinha/degrau frontal, caixote e cerca opcional.
static func build_cabin(out: Array, base: Vector3, rot_y: float, style_id: String, variant: int,
		colliders: Array = [], ground_fn := Callable(), with_porch: bool = true) -> AABB:
	var cabin_var := 0 if (variant % 2 == 0) else 2 # 4×4 m ou 4×6 m térrea
	var box := build_house(out, base, rot_y, style_id, cabin_var, colliders, ground_fn, 0.0)
	var dims := house_dims(cabin_var)
	var half_x := float(dims.x) * WALL_W * 0.5
	var half_z := float(dims.y) * WALL_W * 0.5
	var basis := Basis(Vector3.UP, rot_y)
	if with_porch:
		# Patamar de madeira na porta + caixote lateral para silhueta acolhedora de cabana.
		for sx in [-1.0, 1.0]:
			var fp := base + basis * Vector3(sx, 0.0, half_z + 1.0)
			var gy := ground_at(ground_fn, fp.x, fp.z) if ground_fn.is_valid() else base.y
			place(out, "Floor_WoodDark", Vector3(fp.x, gy + 0.04, fp.z), rot_y)
		var cp := base + basis * Vector3(-half_x + 0.65, 0.0, half_z + 1.25)
		var cgy := ground_at(ground_fn, cp.x, cp.z) if ground_fn.is_valid() else base.y
		place_grounded(out, "Prop_Crate", Vector3(cp.x, cgy + 0.04, cp.z), rot_y + 0.25)
		colliders.append({
			"tipo": "box",
			"pos": Vector3(cp.x, cgy + 0.55, cp.z),
			"size": Vector3(1.1, 1.1, 1.1),
			"rot": rot_y + 0.25,
		})
	return box

static func _build_roof(out: Array, house_base: Vector3, basis: Basis, rot_y: float,
		nx: int, nz: int, half_x: float, half_z: float, roof_y: float,
		roof_type: String, chimney_piece: String = "Prop_Chimney") -> float:
	if roof_type == "wooden":
		# Telhado modular de madeira em 4 águas com cumeeira plana (suporta qualquer nx × nz!).
		var inner_x := nx - 1
		var inner_z := nz - 1
		var edge_x := half_x - 1.0
		var edge_z := half_z - 1.0
		for ix in inner_x:
			for iz in inner_z:
				var mx := -float(inner_x - 1) + float(ix) * 2.0
				var mz := -float(inner_z - 1) + float(iz) * 2.0
				place(out, "Roof_Wooden_2x1_Middle", house_base + basis * Vector3(mx, roof_y, mz), rot_y)
		for kx in inner_x:
			var ox := -float(inner_x - 1) + float(kx) * 2.0
			place(out, "Roof_Wooden_2x1_Center", house_base + basis * Vector3(ox, roof_y, edge_z), rot_y)
			place(out, "Roof_Wooden_2x1_Center", house_base + basis * Vector3(ox, roof_y, -edge_z), rot_y + PI)
		for kz in inner_z:
			var oz := -float(inner_z - 1) + float(kz) * 2.0
			place(out, "Roof_Wooden_2x1_Center", house_base + basis * Vector3(edge_x, roof_y, oz), rot_y + PI * 0.5)
			place(out, "Roof_Wooden_2x1_Center", house_base + basis * Vector3(-edge_x, roof_y, oz), rot_y - PI * 0.5)
		place(out, "Roof_Wooden_2x1_Corner", house_base + basis * Vector3(edge_x, roof_y, -edge_z), rot_y)
		place(out, "Roof_Wooden_2x1_Corner", house_base + basis * Vector3(-edge_x, roof_y, -edge_z), rot_y + PI * 0.5)
		place(out, "Roof_Wooden_2x1_Corner", house_base + basis * Vector3(-edge_x, roof_y, edge_z), rot_y + PI)
		place(out, "Roof_Wooden_2x1_Corner", house_base + basis * Vector3(edge_x, roof_y, edge_z), rot_y - PI * 0.5)
		place(out, chimney_piece, house_base + basis * Vector3(half_x * 0.35, roof_y - 0.4, -0.3), rot_y)
		return 1.25
	# Telhado de telhas coloniais 4×4, 4×6, 6×6 ou 6×8 + empenas triangulares frente/fundo.
	if nx <= 2:
		var tile_piece := "Roof_RoundTiles_4x6" if nz >= 3 else "Roof_RoundTiles_4x4"
		place(out, tile_piece, house_base + basis * Vector3(0.0, roof_y, 0.0), rot_y)
		place(out, "Roof_Front_Brick4", house_base + basis * Vector3(0.0, roof_y, half_z), rot_y)
		place(out, "Roof_Front_Brick4", house_base + basis * Vector3(0.0, roof_y, -half_z), rot_y + PI)
		place(out, chimney_piece, house_base + basis * Vector3(half_x * 0.45, roof_y + 0.5, -0.3), rot_y)
		return 3.75
	var wide_piece := "Roof_RoundTiles_6x8" if nz >= 4 else "Roof_RoundTiles_6x6"
	place(out, wide_piece, house_base + basis * Vector3(0.0, roof_y, 0.0), rot_y)
	place(out, "Roof_Front_Brick6", house_base + basis * Vector3(0.0, roof_y, half_z), rot_y)
	place(out, "Roof_Front_Brick6", house_base + basis * Vector3(0.0, roof_y, -half_z), rot_y + PI)
	place(out, "Roof_Dormer_RoundTile", house_base + basis * Vector3(1.15, roof_y + 0.55, 0.0), rot_y)
	place(out, chimney_piece, house_base + basis * Vector3(half_x * 0.45, roof_y + 1.4, -0.3), rot_y)
	return 4.90

## Praça central com piso de tijolos assentado no terreno e pavilhão aberto de
## 4 arcos (permite passagem livre até o centro / selo arcano).
static func build_plaza(out: Array, center: Vector3, radius: float, colliders: Array = [],
		ground_fn := Callable()) -> void:
	var tile := 2.0
	var n := int(radius / tile)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var lx := float(ix) * tile
			var lz := float(iz) * tile
			if Vector2(lx, lz).length() <= radius:
				var x := center.x + lx
				var z := center.z + lz
				place(out, "Floor_RedBrick", Vector3(x, ground_at(ground_fn, x, z) + 0.04, z), 0.0)

	# Pavilhão central 4×4 m: 4 arcos abertos + 4 pilares de pedra + telhado de torre.
	var g := ground_at(ground_fn, center.x, center.z)
	var pav_y := g - 0.15
	var pav_half := 2.0
	var h := WALL_H
	# 4 arcos largos (4 m × 3 m) formando as 4 faces do pavilhão, alinhados aos pilares.
	var arch_in := pav_half - 0.22
	place_scaled_xyz(out, "Wall_Arch", Vector3(center.x, pav_y, center.z + arch_in), 0.0, Vector3(2.0, 1.0, 4.0))
	place_scaled_xyz(out, "Wall_Arch", Vector3(center.x, pav_y, center.z - arch_in), PI, Vector3(2.0, 1.0, 4.0))
	place_scaled_xyz(out, "Wall_Arch", Vector3(center.x + arch_in, pav_y, center.z), PI * 0.5, Vector3(2.0, 1.0, 4.0))
	place_scaled_xyz(out, "Wall_Arch", Vector3(center.x - arch_in, pav_y, center.z), -PI * 0.5, Vector3(2.0, 1.0, 4.0))
	# 4 pilares de canto rotacionados corretamente + colisores individuais.
	var corners := [
		[Vector3(-pav_half, 0.0, pav_half), 0.0],
		[Vector3(pav_half, 0.0, pav_half), PI * 0.5],
		[Vector3(pav_half, 0.0, -pav_half), PI],
		[Vector3(-pav_half, 0.0, -pav_half), -PI * 0.5],
	]
	for entry in corners:
		var off: Vector3 = entry[0]
		var rot: float = float(entry[1])
		var cp := Vector3(center.x + off.x, pav_y, center.z + off.z)
		place(out, "Corner_ExteriorWide_Brick", cp, rot)
		colliders.append({
			"tipo": "box",
			"pos": Vector3(cp.x, g + h * 0.5, cp.z),
			"size": Vector3(0.8, h, 0.8),
			"rot": 0.0,
		})
	place(out, "Roof_Tower_RoundTiles", Vector3(center.x, pav_y + h, center.z), 0.0)

	# Bancas/caixas apoiadas sobre o piso ao redor da praça.
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.35
		var px := center.x + cos(a) * (radius * 0.68)
		var pz := center.z + sin(a) * (radius * 0.68)
		var py := ground_at(ground_fn, px, pz) + 0.04
		var piece := "Prop_Crate" if i % 2 == 0 else "Prop_Wagon"
		place_grounded(out, piece, Vector3(px, py, pz), a)
		var m := metrics(piece)
		var sz: Vector3 = m["size"]
		var ctr: Vector3 = m["center"]
		var min_y: float = (m["min"] as Vector3).y
		var c_local := Vector3(ctr.x, ctr.y - min_y, ctr.z)
		colliders.append({
			"tipo": "box",
			"pos": Vector3(px, py, pz) + Basis(Vector3.UP, a) * c_local,
			"size": Vector3(maxf(sz.x, 0.4), sz.y, maxf(sz.z, 0.4)),
			"rot": a,
		})

## Altura do terreno em (x, z) via função fornecida pelo chamador.
static func ground_at(ground_fn: Callable, x: float, z: float) -> float:
	if ground_fn.is_valid():
		return float(ground_fn.call(x, z))
	return 0.0

## Muralha monumental contínua: paredes alinhadas paralelamente ao segmento,
## alvenaria dupla de 2,0 m com passadiço, ameias reais, torres 4×4 fechadas e
## casas de portão com arco monumental passável.
static func build_city_wall(out: Array, center: Vector3, radius: float, gates: Array,
		style_id: String = "medieval", colliders: Array = [], segments: int = 8,
		ground_fn := Callable(), rows: int = 2, phase: float = 0.0) -> void:
	var style: Dictionary = STYLES.get(style_id, STYLES["medieval"])
	var wall_piece: String = style["wall"]
	var corner_piece: String = style["corner"]
	var door_leaf: String = style["door_leaf"]
	var w := WALL_W
	var h := WALL_H
	var thickness := 2.0
	var gate_rows := mini(rows, 2)

	for s in segments:
		var a0 := TAU * float(s) / float(segments) + phase
		var a1 := TAU * float(s + 1) / float(segments) + phase
		var p0 := center + Vector3(cos(a0), 0.0, sin(a0)) * radius
		var p1 := center + Vector3(cos(a1), 0.0, sin(a1)) * radius
		var length := p0.distance_to(p1)
		var is_gate: bool = gates.has(s)
		# ceili() evita vãos horizontais; número par em segmentos com portão centraliza em t = 0,5.
		var count := maxi(ceili(length / w), 4)
		if is_gate and count % 2 == 1:
			count += 1
		var step_w := length / float(count)
		var dir := (p1 - p0).normalized()
		# Eixo X local paralelo ao muro; +Z local (face externa) apontando para fora.
		var rot_out := atan2(dir.z, -dir.x)
		var rot_in := rot_out + PI
		var seg_rot := atan2(-dir.z, dir.x)
		# Vetor perpendicular ao segmento apontando para dentro da cidade.
		var inward := Vector3(-dir.z, 0.0, dir.x)

		var gate_i0 := (count >> 1) - 1
		var gate_i1 := gate_i0 + 1
		var gy_sum := 0.0

		for i in count:
			var t := (float(i) + 0.5) / float(count)
			var p := p0.lerp(p1, t)
			var p_in := p + inward * thickness
			# Amostra externa e interna; afunda 0,25 m para nunca abrir fresta em rampa.
			var gy := minf(ground_at(ground_fn, p.x, p.z), ground_at(ground_fn, p_in.x, p_in.z))
			gy_sum += gy
			var base_y := gy - 0.25
			var in_gate_slot := is_gate and (i == gate_i0 or i == gate_i1)

			var start_row := gate_rows if in_gate_slot else 0
			for row in range(start_row, rows):
				var ry := base_y + float(row) * h
				place(out, wall_piece, Vector3(p.x, ry, p.z), rot_out)
				place(out, wall_piece, Vector3(p_in.x, ry, p_in.z), rot_in)

			# Passadiço de patrulha contínuo (2 m de largura) sobre o topo da muralha.
			var top_y := base_y + float(rows) * h
			var p_mid := p + inward * (thickness * 0.5)
			place(out, "Floor_WoodDark", Vector3(p_mid.x, top_y, p_mid.z), rot_out)

			# Ameias (merlões alternados) na face externa e mureta na face interna.
			var merlon_sy := 0.38 if i % 2 == 0 else 0.16
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				Vector3(p.x, top_y, p.z), rot_out, Vector3(1.0, merlon_sy, 1.0))
			place_scaled_xyz(out, "Wall_UnevenBrick_Straight",
				Vector3(p_in.x, top_y, p_in.z), rot_in, Vector3(1.0, 0.14, 1.0))

		var avg_gy := gy_sum / maxf(float(count), 1.0)
		var wall_top := h * float(rows)
		var mid_offset := inward * (thickness * 0.5)

		if is_gate:
			var t_gate := (float(gate_i0) + 1.0) / float(count)
			var gate_p := p0.lerp(p1, t_gate)
			var gate_in := gate_p + inward * thickness
			var gate_gy := minf(ground_at(ground_fn, gate_p.x, gate_p.z), ground_at(ground_fn, gate_in.x, gate_in.z))
			var gate_base := gate_gy - 0.25
			var gap := step_w * 2.0

			# Arco monumental cobrindo os 2 módulos do vão nas faces externa e interna.
			var arch_sx := (gap + 0.12) / w
			var arch_out_p := gate_p + inward * 0.22
			var arch_in_p := gate_in - inward * 0.22
			place_scaled_xyz(out, "Wall_Arch",
				Vector3(arch_out_p.x, gate_base, arch_out_p.z), rot_out, Vector3(arch_sx, float(gate_rows), 4.0))
			place_scaled_xyz(out, "Wall_Arch",
				Vector3(arch_in_p.x, gate_base, arch_in_p.z), rot_in, Vector3(arch_sx, float(gate_rows), 4.0))

			# Torres gêmeas coladas dos dois lados da casa do portão.
			for side in [-1.0, 1.0]:
				var tp := gate_p + mid_offset + dir * (float(side) * (gap * 0.5 + 2.0))
				_tower(out, tp, style_id, ground_fn, rows + 1, colliders, rot_out)

			# Folhas do portão abertas para dentro, encostadas nos batentes internos.
			var gate_scale := 1.65
			var leaf_rot := rot_in - PI * 0.5
			for side in [-1.0, 1.0]:
				var lp := gate_p + dir * (float(side) * (gap * 0.5 - 0.18)) + inward * 0.20
				place_scaled(out, door_leaf, Vector3(lp.x, gate_gy, lp.z), leaf_rot, gate_scale)

			# Dois colisores separados deixando o vão do portão 100% passável.
			var left_len := float(gate_i0) * step_w
			if left_len > 0.5:
				var lc := p0 + dir * (left_len * 0.5) + mid_offset
				colliders.append({
					"tipo": "box",
					"pos": Vector3(lc.x, avg_gy + wall_top * 0.5, lc.z),
					"size": Vector3(left_len, wall_top, thickness + 0.3),
					"rot": seg_rot,
				})
			var right_start := float(gate_i1 + 1) * step_w
			var right_len := length - right_start
			if right_len > 0.5:
				var rc := p0 + dir * (right_start + right_len * 0.5) + mid_offset
				colliders.append({
					"tipo": "box",
					"pos": Vector3(rc.x, avg_gy + wall_top * 0.5, rc.z),
					"size": Vector3(right_len, wall_top, thickness + 0.3),
					"rot": seg_rot,
				})
		else:
			var sc := (p0 + p1) * 0.5 + mid_offset
			colliders.append({
				"tipo": "box",
				"pos": Vector3(sc.x, avg_gy + wall_top * 0.5, sc.z),
				"size": Vector3(length, wall_top, thickness + 0.3),
				"rot": seg_rot,
			})

		# Torre de vértice fechada no encontro dos segmentos.
		var corner_in := (center - p1).normalized()
		_tower(out, p1 + corner_in * (thickness * 0.5), style_id, ground_fn, rows, colliders, 0.0, corner_piece)

## Torre quadrada 4×4 m (2×2 módulos) totalmente fechada nas 4 faces,
## com cantos rotacionados, andar superior com janelas e telhado cônico.
static func _tower(out: Array, p: Vector3, style_id: String, ground_fn: Callable,
		rows: int = 2, colliders: Array = [], rot_y: float = 0.0, corner_override: String = "") -> void:
	var style: Dictionary = STYLES.get(style_id, STYLES["medieval"])
	var wall_piece: String = style["wall"]
	var corner_piece: String = corner_override if corner_override != "" else String(style["corner"])
	var h := WALL_H
	var half := 2.0
	var basis := Basis(Vector3.UP, rot_y)

	# Menor altura nos 4 cantos da torre + afundamento de 0,3 m para nunca flutuar.
	var gy := ground_at(ground_fn, p.x, p.z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cp := p + basis * Vector3(sx * half, 0.0, sz * half)
			gy = minf(gy, ground_at(ground_fn, cp.x, cp.z))
	var base_y := gy - 0.30
	var total_rows := rows + 1

	for row in total_rows:
		var ry := base_y + float(row) * h
		var is_top := (row == rows)
		var face_wall := "Wall_Plaster_Window_Wide_Round" if is_top else wall_piece
		for k in [-1.0, 1.0]:
			# Sul (+Z)
			var ps := Vector3(p.x, ry, p.z) + basis * Vector3(k, 0.0, half)
			place(out, face_wall, ps, rot_y)
			if is_top:
				place(out, "Window_Wide_Round1", ps, rot_y)
			# Norte (-Z)
			var pn := Vector3(p.x, ry, p.z) + basis * Vector3(k, 0.0, -half)
			place(out, face_wall, pn, rot_y + PI)
			if is_top:
				place(out, "Window_Wide_Round1", pn, rot_y + PI)
			# Leste (+X)
			var pe := Vector3(p.x, ry, p.z) + basis * Vector3(half, 0.0, k)
			place(out, face_wall, pe, rot_y + PI * 0.5)
			if is_top:
				place(out, "Window_Wide_Round1", pe, rot_y + PI * 0.5)
			# Oeste (-X)
			var pw := Vector3(p.x, ry, p.z) + basis * Vector3(-half, 0.0, k)
			place(out, face_wall, pw, rot_y - PI * 0.5)
			if is_top:
				place(out, "Window_Wide_Round1", pw, rot_y - PI * 0.5)

		place(out, corner_piece, Vector3(p.x, ry, p.z) + basis * Vector3(-half, 0.0, half), rot_y)
		place(out, corner_piece, Vector3(p.x, ry, p.z) + basis * Vector3(half, 0.0, half), rot_y + PI * 0.5)
		place(out, corner_piece, Vector3(p.x, ry, p.z) + basis * Vector3(half, 0.0, -half), rot_y + PI)
		place(out, corner_piece, Vector3(p.x, ry, p.z) + basis * Vector3(-half, 0.0, -half), rot_y - PI * 0.5)

	place(out, "Roof_Tower_RoundTiles", Vector3(p.x, base_y + float(total_rows) * h, p.z), rot_y)

	var tower_h := float(total_rows) * h
	colliders.append({
		"tipo": "box",
		"pos": Vector3(p.x, gy + tower_h * 0.5, p.z),
		"size": Vector3(4.3, tower_h, 4.3),
		"rot": rot_y,
	})

## Cerca de madeira apoiada no terreno ao longo de um segmento.
static func build_fence(out: Array, a: Vector3, b: Vector3, colliders: Array = [],
		ground_fn := Callable()) -> void:
	var fw := 2.0
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var count := maxi(ceili(length / fw), 1)
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var rot := atan2(-dir.z, dir.x)
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var px := lerpf(a.x, b.x, t)
		var pz := lerpf(a.z, b.z, t)
		var py := ground_at(ground_fn, px, pz) if ground_fn.is_valid() else lerpf(a.y, b.y, t)
		place_grounded(out, "Prop_WoodenFence_Single", Vector3(px, py - 0.02, pz), rot)
		colliders.append({
			"tipo": "box",
			"pos": Vector3(px, py + 0.42, pz),
			"size": Vector3(fw, 0.84, 0.25),
			"rot": rot,
		})
