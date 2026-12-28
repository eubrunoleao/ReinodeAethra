class_name SettlementStreamer
extends Node3D
## Carrega cidades/vilarejos apenas quando o jogador se aproxima.
## Cada raça tem composição própria com o kit medieval e a natureza real,
## agrupada em MultiMesh (poucas draw calls), com colisões, NPCs e fauna.

var world_map: WorldMap
var target: Node3D
## Mantido abaixo do raio de colisão do terreno (450 m) para NPCs nunca caírem no vazio.
var load_radius := 430.0
var unload_radius := 560.0
var max_active := 5

var _defs: Array[Dictionary] = []
var _active: Dictionary = {}     # id -> Node3D
var _npc_queue: Array[Dictionary] = []
var _parts_cache: Dictionary = {}  # path -> Array de partes
var _collision_body: StaticBody3D

## Qualidade de sombras vinda do sistema de qualidade gráfica.
## 2 = referência atual (não altera nada do que já foi montado).
var _shadow_quality := 2
var _shadow_overrides: Dictionary = {}  # instance id -> cast_shadow original

const NATURE := "res://assets/packs/nature_stylized/glTF/"
const NATURE_ULT := "res://assets/packs/nature_ultimate/glTF/"
const BESTIARY := "res://assets/packs/bestiary/GLB/"
const WorldMonsterScript := preload("res://world/npc/world_monster.gd")

func setup(map: WorldMap, p_target: Node3D) -> void:
	world_map = map
	target = p_target
	_defs = SettlementData.settlements()

func _process(_delta: float) -> void:
	if target == null or world_map == null:
		return
	var tp := target.global_position
	for def in _defs:
		var pos: Vector2 = def["pos"]
		var d := Vector2(tp.x - pos.x, tp.z - pos.y).length()
		var id: String = def["id"]
		if d < load_radius and not _active.has(id):
			_spawn(def)
		elif d > unload_radius and _active.has(id):
			_despawn(id)
	_trim_active(tp)
	_process_npc_queue()

func _trim_active(tp: Vector3) -> void:
	if _active.size() <= max_active:
		return
	var farthest_id := ""
	var farthest_d := -1.0
	for id in _active:
		var node: Node3D = _active[id]
		var d := node.global_position.distance_to(tp)
		if d > farthest_d:
			farthest_d = d
			farthest_id = id
	if farthest_id != "":
		_despawn(farthest_id)

func _spawn(def: Dictionary) -> void:
	var t_start := Time.get_ticks_msec()
	_collision_body = null
	var pos: Vector2 = def["pos"]
	var ground := maxf(world_map.get_height(pos.x, pos.y), 2.0)
	var root := Node3D.new()
	root.name = "Assentamento_" + String(def["id"])
	root.position = Vector3(pos.x, ground, pos.y)
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(def["id"]))
	var ctx := {
		"root": root,
		"placements": [],
		"colliders": [],
		"occupied": [],
		"smoke_spots": [],
		"stall_spots": [],
		"rng": rng,
		"radius": float(def["raio"]),
		"capital": def["tipo"] == "capital",
		"city": def["tipo"] == "cidade",
		"hamlet": def["tipo"] == "aldeia",
		"raca": def["raca"],
		"style": String(def.get("kit", "medieval")),
	}
	match StringName(def["raca"]):
		&"humano": _compose_human(ctx)
		&"orc": _compose_orc(ctx)
		&"elfo": _compose_elf(ctx)
		&"anao": _compose_dwarf(ctx)
		&"draconiano": _compose_dragon(ctx)
		&"sombrio": _compose_shadow(ctx)
	# Tochas iluminando as entradas internas e o entorno da praça nas capitais, cidades, vilas e aldeias.
	var light_color := _race_light(ctx["raca"])
	var rad: float = float(ctx["radius"])
	if ctx["capital"] or ctx["city"]:
		if ctx["raca"] == &"humano":
			# Muralha quadrada rotacionada 45°: portões no apótema r * cos(45°).
			var apothem := rad * cos(PI * 0.25)
			var torch_r := apothem - 5.0
			for i in 4:
				var a := TAU * float(i) / 4.0
				var fwd := Vector2(cos(a), sin(a))
				var side := Vector2(-fwd.y, fwd.x)
				var tp := fwd * torch_r + side * 3.4
				_torch(ctx, tp.x, tp.y, light_color)
			_torch(ctx, 4.5, -16.5 if ctx["capital"] else -13.0, light_color)
		elif ctx["capital"] and (ctx["raca"] == &"elfo" or ctx["raca"] == &"anao"):
			# Elysiania (cidade nas árvores) e Eldros (cidade subterrânea) posicionam
			# suas próprias lanternas/forjas temáticas dentro do compositor.
			pass
		else:
			var torch_r := rad * 0.68
			for i in 4:
				var a := TAU * float(i) / 4.0 + 0.35
				var tx := cos(a) * torch_r
				var tz := sin(a) * torch_r
				if _is_clear(ctx, tx, tz, 1.2):
					_torch(ctx, tx, tz, light_color)
			_torch(ctx, 0.0, -13.5, light_color)
			_market(ctx, 16.0 if ctx["capital"] else 13.0)
	else:
		# Vilas e aldeias menores: 2 a 4 tochas acolhedoras na praça para iluminar à noite.
		var torch_r_small := 6.5 if bool(ctx["hamlet"]) else 9.0
		for ta in ([0.0, PI] if bool(ctx["hamlet"]) else [0.0, PI * 0.5, PI, PI * 1.5]):
			var tx := cos(ta) * torch_r_small
			var tz := sin(ta) * torch_r_small
			if _is_clear(ctx, tx, tz, 0.8):
				_torch(ctx, tx, tz, light_color)
	_build_living_plaza(ctx)
	_batch(root, ctx["placements"], StringName(ctx["raca"]))
	_build_racial_banners(ctx)
	_build_chimney_smoke(ctx)
	for c in ctx["colliders"]:
		_add_collider(root, c)
	_build_settlement_occluder(root, ctx["colliders"])
	var plaza_npc_r := 15.0 if bool(ctx["capital"]) else (11.5 if bool(ctx["city"]) else (6.5 if bool(ctx["hamlet"]) else 8.5))
	_spawn_npcs(root, def, rng, plaza_npc_r, ctx["stall_spots"])
	_spawn_guards(root, def, rng)
	_spawn_monsters(root, def, rng, float(def["raio"]))
	_active[def["id"]] = root
	if _shadow_quality != 2:
		_apply_shadow_to_node(root, _shadow_quality)
	print("AETHRA_SETTLE %s: %d colocacoes em %d ms" % [def["id"], (ctx["placements"] as Array).size(), Time.get_ticks_msec() - t_start])

# --- Auxiliares de composição e ocupação espacial -----------------------------

func _ground(ctx: Dictionary, x: float, z: float) -> float:
	var root: Node3D = ctx["root"]
	return world_map.get_height(root.position.x + x, root.position.z + z) - root.position.y

## Função de altura do terreno em coordenadas locais, para as fábricas.
func _ground_fn(ctx: Dictionary) -> Callable:
	return func(x: float, z: float) -> float: return _ground(ctx, x, z)

func _reserve(ctx: Dictionary, x: float, z: float, radius: float) -> void:
	(ctx["occupied"] as Array).append({"pos": Vector2(x, z), "r": radius})

func _is_clear(ctx: Dictionary, x: float, z: float, radius: float, avoid_cross_roads: bool = false) -> bool:
	if avoid_cross_roads:
		# Corredor das 4 ruas cardeais (largura 4 m + passeio).
		if absf(x) < 3.5 + radius or absf(z) < 3.5 + radius:
			return false
	var p := Vector2(x, z)
	for item in ctx["occupied"]:
		var o: Dictionary = item
		var op: Vector2 = o["pos"]
		var orad: float = float(o["r"])
		if p.distance_to(op) < orad + radius:
			return false
	return true

## Tenta posicionar uma casa ou cabana em um anel sem sobrepor praça, ruas ou outras casas.
func _try_place_house(ctx: Dictionary, base_angle: float, r_min: float, r_max: float,
		style: String, variant: int, avoid_cross_roads: bool = false,
		stilt: bool = false, out_pos: Array = [], as_cabin: bool = false) -> bool:
	var rng: RandomNumberGenerator = ctx["rng"]
	var eff_var := (0 if (variant % 2 == 0) else 2) if as_cabin else variant
	var fp := HouseFactory.house_footprint(eff_var)
	# Raio de folga cobre a diagonal da casa (fp * 0.68) + passagem entre vizinhos.
	var clearance := fp * 0.68 + 1.2
	for attempt in 22:
		var spread := 0.14 if attempt == 0 else 0.30 + float(attempt) * 0.08
		var a := base_angle + rng.randf_range(-spread, spread)
		var r := rng.randf_range(r_min, maxf(r_max, r_min + 0.5))
		var hx := cos(a) * r
		var hz := sin(a) * r
		if not _is_clear(ctx, hx, hz, clearance, avoid_cross_roads):
			continue
		var facing := atan2(-hx, -hz)
		if stilt:
			_stilt_house(ctx, hx, hz, facing, eff_var)
		elif as_cabin:
			_cabin(ctx, hx, hz, facing, style, eff_var)
		else:
			_house(ctx, hx, hz, facing, style, eff_var)
		_reserve(ctx, hx, hz, clearance)
		out_pos.append(Vector3(hx, 0.0, hz))
		return true
	return false

func _house(ctx: Dictionary, x: float, z: float, facing: float, style: String, variant: int, lift := 0.0) -> AABB:
	var p := Vector3(x, _ground(ctx, x, z) + lift, z)
	var placements: Array = ctx["placements"]
	var box := HouseFactory.build_house(placements, p, facing, style, variant, ctx["colliders"], _ground_fn(ctx), lift)
	if ctx.has("smoke_spots"):
		(ctx["smoke_spots"] as Array).append(Vector3(x, box.end.y + 0.25, z))
	return box

func _cabin(ctx: Dictionary, x: float, z: float, facing: float, style: String, variant: int) -> AABB:
	var p := Vector3(x, _ground(ctx, x, z), z)
	var placements: Array = ctx["placements"]
	var box := HouseFactory.build_cabin(placements, p, facing, style, variant, ctx["colliders"], _ground_fn(ctx), true)
	if ctx.has("smoke_spots"):
		(ctx["smoke_spots"] as Array).append(Vector3(x, box.end.y + 0.25, z))
	return box

## Prop apoiado sobre o chão com colisão alinhada ao volume visível.
func _prop(ctx: Dictionary, piece: String, x: float, z: float, rot: float) -> void:
	var g := _ground(ctx, x, z) + 0.04
	var p := Vector3(x, g, z)
	HouseFactory.place_grounded(ctx["placements"], piece, p, rot)
	var m := HouseFactory.metrics(piece)
	var size: Vector3 = m["size"]
	var ctr: Vector3 = m["center"]
	var min_y: float = (m["min"] as Vector3).y
	var c_local := Vector3(ctr.x, (ctr.y - min_y), ctr.z)
	var basis := Basis(Vector3.UP, rot)
	ctx["colliders"].append({
		"tipo": "box",
		"pos": p + basis * c_local,
		"size": Vector3(maxf(size.x, 0.4), size.y, maxf(size.z, 0.4)),
		"rot": rot,
	})
	_reserve(ctx, x, z, maxf(size.x, size.z) * 0.55 + 0.5)

## Palafita orc: casa elevada 1,0 m sobre postes verticais reais afundados no
## terreno, com escada de madeira ligando a porta diretamente ao solo.
func _stilt_house(ctx: Dictionary, x: float, z: float, facing: float, variant: int) -> void:
	var lift := 1.0
	var box := _house(ctx, x, z, facing, "rustico", variant, lift)
	var placements: Array = ctx["placements"]
	var basis := Basis(Vector3.UP, facing)
	var dims := HouseFactory.house_dims(variant)
	var nx := dims.x
	var nz := dims.y
	var half_x := float(nx) * HouseFactory.WALL_W * 0.5
	var half_z := float(nz) * HouseFactory.WALL_W * 0.5
	var g_max := _ground(ctx, x, z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cp := Vector3(x, 0.0, z) + basis * Vector3(sx * half_x, 0.0, sz * half_z)
			g_max = maxf(g_max, _ground(ctx, cp.x, cp.z))
	var floor_y := g_max + lift
	# Postes verticais (Corner_ExteriorWide_Wood, 3 m de altura) descendo do piso ao solo.
	var post_offs: Array[Vector2] = [
		Vector2(-half_x + 0.25, -half_z + 0.25),
		Vector2(half_x - 0.25, -half_z + 0.25),
		Vector2(-half_x + 0.25, half_z - 0.25),
		Vector2(half_x - 0.25, half_z - 0.25),
	]
	if nx >= 3 or nz >= 3:
		post_offs.append(Vector2(0.0, 0.0))
	for po in post_offs:
		var wp := Vector3(x, floor_y - 2.95, z) + basis * Vector3(po.x, 0.0, po.y)
		HouseFactory.place(placements, "Corner_ExteriorWide_Wood", wp, facing)
	# Escada de madeira (y = -0.20..+1.00) alinhada exatamente à porta da palafita.
	var door_ix := nx >> 1
	var door_cx := -half_x + HouseFactory.WALL_W * (float(door_ix) + 0.5)
	var stair_p := Vector3(x, g_max, z) + basis * Vector3(door_cx, 0.0, half_z + 1.0)
	HouseFactory.place(placements, "Stairs_Exterior_Straight", stair_p, facing)
	# Degraus de colisão para subir suavemente até o piso elevado.
	ctx["colliders"].append({
		"tipo": "box",
		"pos": Vector3(x, g_max + 0.25, z) + basis * Vector3(door_cx, 0.0, half_z + 1.45),
		"size": Vector3(1.9, 0.5, 1.0),
		"rot": facing,
	})
	ctx["colliders"].append({
		"tipo": "box",
		"pos": Vector3(x, g_max + 0.50, z) + basis * Vector3(door_cx, 0.0, half_z + 0.55),
		"size": Vector3(1.9, 1.0, 1.0),
		"rot": facing,
	})
	var _unused := box

## Escala calibrada em metros reais para cada espécie (personagem = 1,80 m).
func _nature_scale_range(sp: String) -> Vector2:
	if sp.begins_with("CommonTree") or sp.begins_with("Pine") or sp.begins_with("MapleTree"):
		return Vector2(2.0, 2.9)
	if sp.begins_with("BirchTree"):
		return Vector2(2.3, 3.3)
	if sp.begins_with("TwistedTree"):
		return Vector2(1.3, 1.9)
	if sp.begins_with("DeadTree"):
		return Vector2(1.6, 2.3)
	if sp.begins_with("Rock"):
		return Vector2(1.0, 1.9)
	if sp.begins_with("Bush"):
		return Vector2(0.50, 0.78)
	if sp.begins_with("Flower_3") or sp.begins_with("Flower_4"):
		return Vector2(0.15, 0.26)
	if sp.begins_with("Fern"):
		return Vector2(0.20, 0.32)
	if sp.begins_with("Grass"):
		return Vector2(0.24, 0.38)
	if sp.begins_with("Plant_1"):
		return Vector2(0.32, 0.50)
	if sp.begins_with("Mushroom"):
		return Vector2(0.45, 0.75)
	return Vector2(0.75, 1.15)

func _nature_ring(ctx: Dictionary, species: Array, count: int, r_min: float, r_max: float,
		_s_min := 0.8, _s_max := 1.4, avoid_cross_roads: bool = false) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var placed := 0
	var max_tries := count * 6
	for _attempt in max_tries:
		if placed >= count:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(r_min, r_max)
		var x := cos(a) * r
		var z := sin(a) * r
		var sp: String = String(species[rng.randi() % species.size()])
		var is_solid := sp.begins_with("Rock") or sp.contains("Tree") or sp.begins_with("Pine")
		var clear_r := 3.2 if is_solid else 0.9
		if not _is_clear(ctx, x, z, clear_r, avoid_cross_roads):
			continue
		var path := NATURE + sp + ".gltf"
		if not AssetLoader.exists(path):
			path = NATURE_ULT + sp + ".gltf"
		var srange := _nature_scale_range(sp)
		var s := rng.randf_range(srange.x, srange.y)
		var rot := rng.randf() * TAU
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, path, Vector3(x, g, z), rot, s)
		_add_flora_collider(ctx, sp, x, z, g, s, rot)
		if is_solid:
			_reserve(ctx, x, z, 2.4)
		placed += 1

## Árvores (cilindro no raio real do tronco) e rochas (caixa rotacionada no AABB real); arbustos e flores livres.
func _add_flora_collider(ctx: Dictionary, species: String, x: float, z: float, g: float, s: float, rot: float = 0.0) -> void:
	if species.begins_with("Rock_Medium"):
		var box_sz := Vector3(2.80, 1.95, 2.65)
		var box_off := Vector3(-0.12, 0.90, 0.30)
		if species.begins_with("Rock_Medium_2"):
			box_sz = Vector3(2.65, 1.70, 2.20)
			box_off = Vector3(-0.18, 0.85, 0.08)
		elif species.begins_with("Rock_Medium_3"):
			box_sz = Vector3(2.95, 2.05, 3.05)
			box_off = Vector3(-0.10, 0.86, 0.80)
		var rot_b := Basis(Vector3.UP, rot)
		ctx["colliders"].append({
			"tipo": "box",
			"pos": Vector3(x, g, z) + rot_b * (box_off * s),
			"size": box_sz * s,
			"rot": rot,
		})
		return
	var radius := 0.0
	var height := 0.0
	if species.begins_with("Rock"):
		radius = 1.35 * s
		height = 2.0 * s
	elif species.begins_with("TwistedTree"):
		radius = 1.25 * s
		height = 6.5 * s
	elif species.begins_with("DeadTree"):
		radius = 0.64 * s
		height = 5.5 * s
	elif species.begins_with("CommonTree") or species.begins_with("NormalTree"):
		radius = 0.56 * s
		height = 6.0 * s
	elif species.begins_with("Pine"):
		radius = 0.58 * s
		height = 6.0 * s
	elif species.begins_with("MapleTree"):
		radius = 0.42 * s
		height = 5.5 * s
	elif species.begins_with("BirchTree"):
		radius = 0.34 * s
		height = 5.5 * s
	if radius <= 0.0:
		return
	ctx["colliders"].append({
		"tipo": "cylinder", "pos": Vector3(x, g + height * 0.5, z),
		"radius": radius, "height": height,
	})

func _add_light(ctx: Dictionary, color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 26.0
	light.position = Vector3(0.0, _ground(ctx, 0.0, 0.0) + 7.0, 0.0)
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 90.0
	light.distance_fade_length = 30.0
	light.set_meta("base_energy", energy)
	light.set_meta("day_ratio", 0.20)
	light.set_meta("flicker", 0.0)
	light.add_to_group("night_light")
	ctx["root"].add_child(light)

func _race_light(raca: StringName) -> Color:
	match raca:
		&"elfo": return Color(0.5, 0.95, 0.8)
		&"anao": return Color(1.0, 0.72, 0.35)
		&"orc": return Color(0.6, 0.85, 0.4)
		&"draconiano": return Color(1.0, 0.5, 0.2)
		&"sombrio": return Color(0.65, 0.35, 1.0)
		_: return Color(1.0, 0.9, 0.7)

## Tocha: poste vertical de madeira plantado no solo + orbe apoiado no topo.
func _torch(ctx: Dictionary, x: float, z: float, color: Color) -> void:
	var g := _ground(ctx, x, z)
	# Corner_Exterior_Wood tem altura 3,0 m; escala Y = 0,80 -> 2,40 m (-0,20..+2,20 m).
	HouseFactory.place_scaled_xyz(ctx["placements"], "Corner_Exterior_Wood",
		Vector3(x, g - 0.20, z), 0.0, Vector3(0.75, 0.80, 0.75))
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.18
	sphere.height = 0.36
	orb.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	orb.material_override = mat
	orb.position = Vector3(x, g + 2.28, z)
	ctx["root"].add_child(orb)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.3
	light.omni_range = 15.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 75.0
	light.distance_fade_length = 25.0
	light.position = Vector3(x, g + 2.45, z)
	light.set_meta("base_energy", 1.55)
	light.set_meta("day_ratio", 0.22)
	light.set_meta("flicker", 0.09)
	light.add_to_group("night_light")
	ctx["root"].add_child(light)

## Mercado circular de bancas e carroças ao redor da praça (sem sobreposição).
func _market(ctx: Dictionary, ring: float) -> void:
	var pieces := ["Prop_Crate", "Prop_Wagon", "Prop_Crate"]
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.3
		var x := cos(a) * ring
		var z := sin(a) * ring
		if _is_clear(ctx, x, z, 2.2):
			_prop(ctx, pieces[i % pieces.size()], x, z, a)

## Passarela de madeira assentada no terreno (sem flutuar).
func _boardwalk(ctx: Dictionary, a: Vector3, b: Vector3) -> void:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	if length < 1.0:
		return
	var steps := maxi(ceili(length / 2.0), 1)
	var rot := atan2(b.x - a.x, b.z - a.z)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var p := a.lerp(b, t)
		var g := _ground(ctx, p.x, p.z)
		HouseFactory.place(ctx["placements"], "Floor_WoodDark", Vector3(p.x, g + 0.05, p.z), rot)

# --- Compositores por raça ----------------------------------------------------

## Humanos: planície urbanizada medieval, ruas, praça, fazendas, cabanas suburbanas e muralha.
func _compose_human(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var walled := capital or city
	var radius: float = ctx["radius"]
	var plaza_r := 15.0 if capital else (11.5 if city else (6.0 if hamlet else 8.5))
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var style_str := String(ctx.get("style", "medieval"))
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Na capital e cidades humanas, a muralha é um quadrado rotacionado 45°: o apótema é o limite real.
	var apothem := radius * cos(PI * 0.25) if walled else radius
	if walled:
		HouseFactory.build_city_wall(placements, Vector3.ZERO, radius, [0, 1, 2, 3],
			"medieval", ctx["colliders"], 4, _ground_fn(ctx), 3 if capital else 2, PI * 0.25)
		if capital:
			_magic_circle(ctx, plaza_r * 0.45)

	# Ruas principais em tijolo ligando a praça até os quatro portões (e continuando fora).
	var inner_tiles := int(apothem / 2.0)
	for i in range(-inner_tiles, inner_tiles + 1):
		var coord := float(i) * 2.0
		if absf(coord) < plaza_r - 1.0:
			continue
		for off in [-1.0, 1.0]:
			HouseFactory.place(placements, "Floor_RedBrick",
				Vector3(coord, _ground(ctx, coord, off) + 0.04, off), 0.0)
			HouseFactory.place(placements, "Floor_RedBrick",
				Vector3(off, _ground(ctx, off, coord) + 0.04, coord), 0.0)

	# Estradas externas saindo exatamente da face externa dos portões.
	for d in 4:
		var a := TAU * float(d) / 4.0
		var u := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-u.z, 0.0, u.x)
		for m in range(2, 24 if walled else 14, 2):
			var dist := apothem + float(m)
			for off in [-1.0, 1.0]:
				var rp: Vector3 = u * dist + side * float(off)
				HouseFactory.place(placements, "Floor_RedBrick",
					Vector3(rp.x, _ground(ctx, rp.x, rp.z) + 0.04, rp.z), 0.0)

	# Casas variadas (4×4, 4×6, 6×6, 6×8 e sobrados) em múltiplos anéis sem sobreposição.
	var count := 22 if capital else (15 if city else (7 if hamlet else 11))
	var max_house_r := (apothem - 7.5) if walled else (radius * 0.86)
	for i in count:
		var base_a := TAU * (float(i) + 0.5) / float(count)
		var ring_band := 0.0 if (i % 2 == 0 or hamlet) else (13.0 if capital else 9.5)
		var r_lo := minf(plaza_r + (6.0 if hamlet else 7.5) + ring_band, max_house_r - 3.0)
		var r_hi := minf(plaza_r + (11.0 if hamlet else 15.0) + ring_band, max_house_r)
		var use_cabin := hamlet and (i % 2 == 0)
		var st := "cabana" if (use_cabin or style_str == "cabana") else "medieval"
		_try_place_house(ctx, base_a, r_lo, r_hi, st, rng.randi() % 8, true, false, [], use_cabin)

	# Subúrbio de cabanas e fazendas ao redor das muralhas nas capitais e cidades!
	if walled:
		var sub_count := 6 if capital else 4
		for i in sub_count:
			var sa := PI * 0.25 + TAU * float(i) / float(sub_count) + rng.randf_range(-0.15, 0.15)
			_try_place_house(ctx, sa, apothem + 11.0, apothem + 22.0,
				"cabana" if i % 2 == 0 else "medieval", rng.randi() % 5, true, false, [], i % 2 == 0)

	# Mercado ao redor da praça fora das ruas principais.
	var market_slots := 10 if capital else (8 if city else (4 if hamlet else 6))
	for i in market_slots:
		var a := TAU * (float(i) + 0.5) / float(market_slots)
		var mx := cos(a) * (plaza_r + 3.0)
		var mz := sin(a) * (plaza_r + 3.0)
		if _is_clear(ctx, mx, mz, 2.2, true):
			_prop(ctx, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon", mx, mz, a)

	# Campos cercados na periferia externa (fora das muralhas e das estradas).
	var field_count := 4 if capital else (3 if not hamlet else 2)
	for i in field_count:
		var a := PI * 0.25 + float(i) * (PI * 0.5) + rng.randf_range(-0.18, 0.18)
		var r := (apothem + 14.0) if walled else (radius * 0.88)
		var cx := cos(a) * r
		var cz := sin(a) * r
		var c := Vector3(cx, _ground(ctx, cx, cz), cz)
		HouseFactory.build_fence(placements, c, c + Vector3(10.0, 0.0, 0.0), ctx["colliders"], _ground_fn(ctx))
		HouseFactory.build_fence(placements, c, c + Vector3(0.0, 0.0, 10.0), ctx["colliders"], _ground_fn(ctx))
		_prop(ctx, "Prop_Wagon" if i % 2 == 0 else "Prop_Crate", cx + 3.5, cz + 3.5, a)

	_nature_ring(ctx, ["CommonTree_1", "CommonTree_2", "Bush_Common", "Flower_3_Group"],
		16 if capital else (12 if city else (6 if hamlet else 9)), plaza_r + 3.0, max_house_r, 0.8, 1.3, true)

## Selo arcano permanente no centro da praça (pack de efeitos).
func _magic_circle(ctx: Dictionary, radius: float) -> void:
	var path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if not ResourceLoader.exists(path):
		return
	var circle: Node3D = load(path).instantiate()
	circle.position = Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.12, 0.0)
	circle.scale = Vector3(radius * 0.45, 1.0, radius * 0.45)
	ctx["root"].add_child(circle)

## Orcs: vilarejos temáticos no pântano, palafitas, totens tóxicos e passarelas.
func _compose_orc(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var radius: float = ctx["radius"]
	var plaza_r := 10.0 if capital else (8.5 if city else (5.0 if hamlet else 6.5))
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	# Pátio central de tábuas de madeira sobre o brejo.
	for ix in range(-int(plaza_r), int(plaza_r) + 1, 2):
		for iz in range(-int(plaza_r), int(plaza_r) + 1, 2):
			if Vector2(float(ix), float(iz)).length() <= plaza_r:
				HouseFactory.place(placements, "Floor_WoodDark",
					Vector3(float(ix), _ground(ctx, float(ix), float(iz)) + 0.04, float(iz)), 0.0)
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)
	# Fogueira/caldeirão xamânico central com brasa esverdeada do pântano.
	HouseFactory.place_grounded(placements, "Prop_Chimney",
		Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.04, 0.0), 0.0)
	_add_molten_hearth(ctx["root"], Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.08, 0.0),
		2.4 if (capital or city) else 1.5, Color(0.45, 0.96, 0.25))

	# Totens tribais com lanternas verde-tóxicas em volta do pátio.
	var totem_count := 6 if (capital or city) else 4
	for i in totem_count:
		var a := TAU * float(i) / float(totem_count) + 0.25
		var tx := cos(a) * (plaza_r + 0.4)
		var tz := sin(a) * (plaza_r + 0.4)
		var tg := _ground(ctx, tx, tz)
		HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
			Vector3(tx, tg - 0.2, tz), a, Vector3(0.95, 1.35, 0.95))
		_add_crystal_obelisk(ctx["root"], Vector3(tx, tg + 3.6, tz), 1.0,
			Color(0.48, 1.0, 0.26), Color(0.24, 0.28, 0.18), false)

	var count := 14 if capital else (11 if city else (6 if hamlet else 8))
	var huts: Array = []
	for i in count:
		var a := TAU * float(i) / float(count)
		var variant := rng.randi() % 6
		var ring_add := 12.0 if ((capital or city) and i % 2 == 1) else 0.0
		var r_lo := minf(plaza_r + 6.0 + ring_add, radius * 0.72)
		var r_hi := minf(plaza_r + 14.0 + ring_add, radius * 0.88)
		var placed_pos: Array = []
		if _try_place_house(ctx, a, r_lo, r_hi, "rustico", variant, false, true, placed_pos):
			huts.append({"pos": placed_pos[0], "half": HouseFactory.house_footprint(variant) * 0.5})

	# Passarelas de madeira ligando a borda do pátio até o pé da escada de cada palafita.
	for hp in huts:
		var hinfo: Dictionary = hp
		var hv: Vector3 = hinfo["pos"]
		var hhalf: float = float(hinfo["half"])
		var dir := Vector3(hv.x, 0.0, hv.z).normalized()
		var start_p := dir * (plaza_r - 0.5)
		var end_p := hv - dir * (hhalf + 2.0)
		if start_p.distance_to(end_p) > 1.5:
			_boardwalk(ctx, start_p, end_p)

	_nature_ring(ctx, ["TwistedTree_1", "TwistedTree_3", "DeadTree_2", "Bush_Common",
		"Mushroom_Common", "Fern_1", "Plant_7_Big"],
		24 if (capital or city) else 14, plaza_r + 2.0, radius * 0.94, 0.9, 1.6)
	_add_light(ctx, Color(0.45, 0.90, 0.30), 1.1)

## Elfos: Elysiania é uma cidade elevada NAS ÁRVORES GIGANTES ao redor da Yggdrasil;
## cidades, vilas e aldeias élficas ficam sob árvores colossais da floresta sagrada.
func _compose_elf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var radius: float = ctx["radius"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]

	if capital:
		_compose_elf_treetop_capital(ctx)
		return

	var plaza_r := 11.0 if city else (6.0 if hamlet else 7.5)
	var seg := 24 if city else 20
	for i in seg:
		var a := TAU * float(i) / float(seg)
		var rx := cos(a) * plaza_r
		var rz := sin(a) * plaza_r
		HouseFactory.place_nature(placements, NATURE + "RockPath_Round_Wide.gltf",
			Vector3(rx, _ground(ctx, rx, rz) + 0.04, rz), -a)
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)
	if city:
		_magic_circle(ctx, plaza_r * 0.55)

	var count := 13 if city else (6 if hamlet else 9)
	for i in count:
		var a := TAU * float(i) / float(count)
		var ring_add := 11.0 if (city and i % 2 == 1) else 0.0
		var r_lo := minf(plaza_r + 6.0 + ring_add, radius * 0.72)
		var r_hi := minf(plaza_r + 13.0 + ring_add, radius * 0.88)
		_try_place_house(ctx, a, r_lo, r_hi, "elfico", rng.randi() % 8, false, false, [], hamlet and i % 2 == 0)

	# Árvores gigantes colossais em volta das cidades e vilas élficas (38 a 54 m).
	var species := ["CommonTree_3", "CommonTree_5", "CommonTree_2"]
	var target_trees := 9 if city else (5 if hamlet else 7)
	var placed_trees := 0
	for _attempt in target_trees * 8:
		if placed_trees >= target_trees:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 6.0, radius * 0.90)
		var x := cos(a) * r
		var z := sin(a) * r
		var s := rng.randf_range(3.8, 5.4)
		if not _is_clear(ctx, x, z, 5.5):
			continue
		var sp: String = species[rng.randi() % species.size()]
		var rot := rng.randf() * TAU
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, NATURE + sp + ".gltf",
			Vector3(x, g, z), rot, s)
		_add_flora_collider(ctx, sp, x, z, g, s, rot)
		_reserve(ctx, x, z, 5.0)
		placed_trees += 1

	_nature_ring(ctx, ["Fern_1", "Flower_4_Group", "Bush_Common_Flowers", "Mushroom_Common"],
		24 if city else (14 if hamlet else 18), plaza_r + 1.5, radius * 0.92, 0.9, 1.5)
	_add_light(ctx, Color(0.5, 0.95, 0.8), 1.0)

## Capital Élfica (Elysiania): plataformas de madeira a +6,5 m abraçando 6 Árvores Anciãs
## gigantes ao redor da Yggdrasil central, ligadas por 6 pontes suspensas nas copas
## e 2 rampas amplas e caminháveis subindo do solo até a cidade aérea.
func _compose_elf_treetop_capital(ctx: Dictionary) -> void:
	var radius: float = ctx["radius"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var colliders: Array = ctx["colliders"]
	var deck_y := 6.5
	var plat_r := 39.0
	var tree_r := 46.5
	var elf_glow := Color(0.45, 0.96, 0.82)

	# Reserva o santuário central onde se ergue a Yggdrasil (construída em WorldLandmarks).
	var sanct_r := 15.5
	for i in 28:
		var a := TAU * float(i) / 28.0
		var rx := cos(a) * sanct_r
		var rz := sin(a) * sanct_r
		HouseFactory.place_nature(placements, NATURE + "RockPath_Round_Wide.gltf",
			Vector3(rx, _ground(ctx, rx, rz) + 0.04, rz), -a)
	_reserve(ctx, 0.0, 0.0, sanct_r + 1.5)
	_magic_circle(ctx, 13.5)

	# 6 plataformas aéreas (12×12 m) abraçadas a 6 Árvores Anciãs colossais (50–56 m).
	var plat_centers: Array[Vector3] = []
	var elder_species := ["CommonTree_3", "CommonTree_5", "CommonTree_2"]
	for i in 6:
		var a := TAU * float(i) / 6.0
		var dir2 := Vector2(cos(a), sin(a))
		var px := dir2.x * plat_r
		var pz := dir2.y * plat_r
		var g_plat := _ground(ctx, px, pz)
		var py := g_plat + deck_y
		var facing := atan2(-px, -pz)
		var basis := Basis(Vector3.UP, facing)
		plat_centers.append(Vector3(px, py, pz))

		# Árvore Anciã gigante imediatamente atrás da borda externa da plataforma.
		var tx := dir2.x * tree_r
		var tz := dir2.y * tree_r
		var tg := _ground(ctx, tx, tz)
		var ts := rng.randf_range(5.0, 5.6)
		var sp: String = elder_species[i % elder_species.size()]
		var trot := rng.randf() * TAU
		HouseFactory.place_nature(placements, NATURE + sp + ".gltf",
			Vector3(tx, tg - 0.3, tz), trot, ts)
		_add_flora_collider(ctx, sp, tx, tz, tg, ts, trot)
		_reserve(ctx, tx, tz, 6.0)

		# Deck 12×12 m (6×6 placas Floor_WoodDark) a +6,5 m de altura.
		for ix in 6:
			for iz in 6:
				var lx := -5.0 + float(ix) * 2.0
				var lz := -5.0 + float(iz) * 2.0
				var wp := Vector3(px, py, pz) + basis * Vector3(lx, 0.0, lz)
				HouseFactory.place(placements, "Floor_WoodDark", wp, facing)
		colliders.append({
			"tipo": "box",
			"pos": Vector3(px, py - 0.12, pz),
			"size": Vector3(12.2, 0.30, 12.2),
			"rot": facing,
		})

		# 4 pilares grossos de madeira sustentando a plataforma até o solo + travas no tronco.
		for sx in [-5.2, 5.2]:
			for sz in [-5.2, 5.2]:
				var col_p := Vector3(px, g_plat - 0.35, pz) + basis * Vector3(sx, 0.0, sz)
				var post_h := (py - (g_plat - 0.35)) / 3.0
				HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
					col_p, facing, Vector3(1.25, post_h, 1.25))
		_reserve(ctx, px, pz, 7.2)

		# Guarda-corpos na borda frontal (deixando o vão central aberto nas plataformas com rampa: 0 e 3).
		var has_ramp := (i == 0 or i == 3)
		for rx_off in [-4.5, -2.5, 0.0, 2.5, 4.5]:
			if has_ramp and absf(rx_off) < 2.2:
				continue
			var fp := Vector3(px, py, pz) + basis * Vector3(rx_off, 0.0, 5.85)
			HouseFactory.place_grounded(placements, "Prop_WoodenFence_Single", fp, facing)

		# Casa élfica assentada diretamente SOBRE a plataforma na árvore (sem saia de pedra).
		# Plataformas com rampa usam casa 4×4 m (mais espaço de acesso); demais usam 6×6 m (algumas de 2 andares).
		var variant := (0 if i == 0 else 2) if has_ramp else (3 if i % 2 == 1 else 1)
		var house_pos := Vector3(px, py + 0.02, pz) + basis * Vector3(0.0, 0.0, -1.3)
		HouseFactory.build_house(placements, house_pos, facing, "elfico", variant,
			colliders, Callable(), deck_y)

		# Lanterna élfica luminosa na varanda da plataforma aérea.
		var lpos := Vector3(px, py, pz) + basis * Vector3(4.6, 0.0, 4.8)
		_elevated_lantern(ctx, lpos, elf_glow)

	# 6 Pontes Suspensas nas Copas ligando todas as 6 plataformas em um anel aéreo!
	for i in 6:
		var p_a: Vector3 = plat_centers[i]
		var p_b: Vector3 = plat_centers[(i + 1) % 6]
		var ab := Vector3(p_b.x - p_a.x, 0.0, p_b.z - p_a.z)
		var dir := ab.normalized()
		var bridge_a := Vector3(p_a.x + dir.x * 5.4, p_a.y, p_a.z + dir.z * 5.4)
		var bridge_b := Vector3(p_b.x - dir.x * 5.4, p_b.y, p_b.z - dir.z * 5.4)
		_build_treetop_bridge(ctx, bridge_a, bridge_b, elf_glow)

		# Árvore gigante intermediária flanqueando o lado externo da ponte aérea.
		var mid_a := TAU * (float(i) + 0.5) / 6.0
		var mx := cos(mid_a) * 41.0
		var mz := sin(mid_a) * 41.0
		var mg := _ground(ctx, mx, mz)
		var ms := rng.randf_range(4.4, 5.2)
		var msp: String = elder_species[(i + 1) % elder_species.size()]
		HouseFactory.place_nature(placements, NATURE + msp + ".gltf",
			Vector3(mx, mg - 0.2, mz), rng.randf() * TAU, ms)
		_add_flora_collider(ctx, msp, mx, mz, mg, ms, 0.0)
		_reserve(ctx, mx, mz, 5.0)

	# 2 Rampas amplas e caminháveis subindo do santuário da Yggdrasil até as plataformas 0 e 3.
	for ramp_idx in [0, 3]:
		var ra := TAU * float(ramp_idx) / 6.0
		var rdir := Vector2(cos(ra), sin(ra))
		var g_start := Vector2(rdir.x * 17.5, rdir.y * 17.5)
		var p_end := Vector2(rdir.x * (plat_r - 5.8), rdir.y * (plat_r - 5.8))
		var start_3 := Vector3(g_start.x, _ground(ctx, g_start.x, g_start.y) + 0.04, g_start.y)
		var end_3 := Vector3(p_end.x, plat_centers[ramp_idx].y, p_end.y)
		_build_treetop_ramp(ctx, start_3, end_3, elf_glow)

	# Reserva o eixo norte (0, -24) para a Estátua Colossal do Cristal de Yggdrasil (WorldCapitalsLife).
	_reserve(ctx, 0.0, -24.0, 7.5)
	_reserve(ctx, -16.0, 10.0, 6.0)
	_reserve(ctx, 20.0, 4.0, 6.5)

	# 3 Pavilhões térreos acolhedores ao redor da Yggdrasil (longe da estátua em (0,-24) e das rampas 0°/180°).
	for g_ang in [PI * 0.5, PI * 0.72, PI * 1.28]:
		var gx := cos(g_ang) * 25.0
		var gz := sin(g_ang) * 25.0
		if _is_clear(ctx, gx, gz, 5.2):
			_house(ctx, gx, gz, atan2(-gx, -gz), "elfico", 0 if g_ang < PI else 2)
			_reserve(ctx, gx, gz, 5.5)

	# Anel residencial élfico térreo (8 casas & cabanas acolhedoras sob as copas ao redor de Elysiania!).
	for i in 8:
		var ea := TAU * (float(i) + 0.5) / 8.0
		_try_place_house(ctx, ea, 54.0, radius * 0.84, "elfico", rng.randi() % 6, false, false, [], i % 2 == 0)

	# Anel externo de árvores catedralícias gigantes (52 a 64 m) envolvendo toda Elysiania.
	for i in 10:
		var a := TAU * float(i) / 10.0 + rng.randf_range(-0.18, 0.18)
		var r := rng.randf_range(58.0, radius * 0.94)
		var ox := cos(a) * r
		var oz := sin(a) * r
		if not _is_clear(ctx, ox, oz, 6.0):
			continue
		var og := _ground(ctx, ox, oz)
		var os := rng.randf_range(5.2, 6.4)
		var osp: String = elder_species[i % elder_species.size()]
		HouseFactory.place_nature(placements, NATURE + osp + ".gltf",
			Vector3(ox, og - 0.3, oz), rng.randf() * TAU, os)
		_add_flora_collider(ctx, osp, ox, oz, og, os, 0.0)
		_reserve(ctx, ox, oz, 5.8)

	# Lanternas de solo guiando do santuário até a base das duas rampas.
	for a in [0.0, PI * 0.5, PI, PI * 1.5]:
		var lx := cos(a) * 16.5
		var lz := sin(a) * 16.5
		_torch(ctx, lx, lz, elf_glow)

	_nature_ring(ctx, ["Fern_1", "Flower_4_Group", "Bush_Common_Flowers", "Mushroom_Common"],
		26, sanct_r + 1.5, radius * 0.94, 0.9, 1.6)
	_add_light(ctx, elf_glow, 1.4)

## Anões: Eldros é uma cidade subterrânea escavada DENTRO do Monte Eldros (a maior
## montanha do mapa), acessada pelo Portão Sul com Grande Forja de magma no centro.
func _compose_dwarf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var radius: float = ctx["radius"]
	var plaza_r := 13.0 if capital else (10.5 if city else (6.0 if hamlet else 7.5))
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	if capital:
		_compose_dwarf_underground_capital(ctx, plaza_r)
		return

	# Cidades e vilas anãs externas: fortaleza murada de pedra ou aldeia de chalés na serra.
	var max_house_r := radius * 0.84
	var nature_r_lo := plaza_r + 3.0
	if not hamlet:
		var wall_r := radius * 0.90
		var wall_apothem := wall_r * cos(PI / 8.0)
		HouseFactory.build_city_wall(placements, Vector3.ZERO, wall_r, [0, 4] if city else [0], "anao",
			ctx["colliders"], 8, _ground_fn(ctx), 2)
		max_house_r = wall_apothem - 7.0
		nature_r_lo = wall_r + 4.0

	if city:
		_add_molten_hearth(ctx["root"], Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.08, 0.0), 2.2, Color(1.0, 0.56, 0.16))

	var count := 14 if city else (6 if hamlet else 9)
	for i in count:
		var a := TAU * float(i) / float(count)
		var ring_add := 10.0 if (city and i % 2 == 1) else 0.0
		var r_lo := minf(plaza_r + 6.0 + ring_add, max_house_r - 3.0)
		var r_hi := minf(plaza_r + 13.0 + ring_add, max_house_r)
		_try_place_house(ctx, a, r_lo, r_hi, "anao", rng.randi() % 8, false, false, [], hamlet and i % 2 == 1)

	for i in (6 if city else (4 if not hamlet else 3)):
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 2.0, maxf(max_house_r - 2.0, plaza_r + 3.0))
		var x := cos(a) * r
		var z := sin(a) * r
		if _is_clear(ctx, x, z, 1.5):
			_prop(ctx, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon", x, z, a)

	_nature_ring(ctx, ["Pine_1", "Pine_3", "Rock_Medium_2", "Rock_Medium_3"],
		8 if city else (6 if hamlet else 8), nature_r_lo, radius * 1.05, 1.0, 1.7)
	_add_light(ctx, Color(1.0, 0.7, 0.3), 1.2)

## Interior subterrâneo de Eldros (sob a abóbada da montanha construída em WorldLandmarks).
func _compose_dwarf_underground_capital(ctx: Dictionary, plaza_r: float) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var root: Node3D = ctx["root"]
	var forge_amber := Color(1.0, 0.62, 0.20)

	# Grande Forja Central de Eldros (caldeira de magma + braseiros).
	_add_molten_hearth(root, Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.08, 0.0), 3.6, Color(1.0, 0.45, 0.10))

	# Avenida Real Sul de pedra ligando o Portão Monumental da Montanha (z = +72) à Grande Forja!
	for iz in range(int(plaza_r), 74, 2):
		var z := float(iz)
		for x_off in [-3.0, -1.0, 1.0, 3.0]:
			HouseFactory.place(placements, "Floor_RedBrick",
				Vector3(x_off, _ground(ctx, x_off, z) + 0.04, z), 0.0)
	# Reserva todo o corredor de entrada Sul (livre para o jogador, cavalo e carroça!).
	for rz in range(16, 76, 8):
		_reserve(ctx, 0.0, float(rz), 9.5)

	# Tochas de forja ladeando a Avenida Sul até o Portão da Montanha.
	for tz in [18.0, 32.0, 46.0, 60.0]:
		_torch(ctx, -5.8, tz, forge_amber)
		_torch(ctx, 5.8, tz, forge_amber)

	# 4 Canais luminosos de metal fundido irradiando da Grande Forja (Norte, Leste, Oeste).
	var channel_mat := StandardMaterial3D.new()
	channel_mat.albedo_color = Color(1.0, 0.38, 0.06)
	channel_mat.emission_enabled = true
	channel_mat.emission = Color(1.0, 0.42, 0.08)
	channel_mat.emission_energy_multiplier = 2.4
	channel_mat.roughness = 0.25
	for ch_a in [0.0, PI, -PI * 0.5]:
		var ch_mesh := BoxMesh.new()
		ch_mesh.size = Vector3(1.15, 0.10, 42.0)
		var ch := MeshInstance3D.new()
		ch.mesh = ch_mesh
		ch.material_override = channel_mat
		ch.position = Vector3(cos(ch_a) * 35.0, _ground(ctx, 0.0, 0.0) + 0.05, sin(ch_a) * 35.0)
		ch.rotation.y = atan2(cos(ch_a), sin(ch_a))
		ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(ch)

	# 10 Salões de pedra subterrâneos ao redor da Grande Forja (dentro da abóbada r < 60 m).
	var placed_halls := 0
	for i in 12:
		if placed_halls >= 10:
			break
		var a := TAU * float(i) / 12.0
		# Pula o ângulo exato da Avenida Sul (+Z = PI/2).
		if absf(sin(a) - 1.0) < 0.14 and absf(cos(a)) < 0.45:
			continue
		if _try_place_house(ctx, a, plaza_r + 8.0, 56.0, "anao", rng.randi() % 6):
			placed_halls += 1

	# Bairro externo de chalés de pedra e oficinas ladeando a aproximação Sul do Portão de Eldros!
	for side_s in [-1.0, 1.0]:
		for row_z in [98.0, 112.0, 126.0]:
			var ox := side_s * 18.0
			var oz := row_z
			if _is_clear(ctx, ox, oz, 5.0):
				_house(ctx, ox, oz, atan2(-side_s, 0.0), "anao", rng.randi() % 5)
				_reserve(ctx, ox, oz, 5.5)

	# Caixas de minério, forjas auxiliares e cristais dourados da caverna.
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.2
		var cx := cos(a) * 63.0
		var cz := sin(a) * 63.0
		if absf(cx) < 10.0 and cz > 0.0:
			continue
		var cg := _ground(ctx, cx, cz)
		_add_crystal_obelisk(root, Vector3(cx, cg, cz), rng.randf_range(3.5, 5.8),
			Color(1.0, 0.72, 0.24), Color(0.28, 0.27, 0.30), true)

	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 3.0, 46.0)
		var x := cos(a) * r
		var z := sin(a) * r
		if _is_clear(ctx, x, z, 2.0):
			_prop(ctx, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon", x, z, a)

	# Iluminação ambiente subterrânea quente de forja preenchendo a caverna.
	for lpos in [Vector3(0, 14, 0), Vector3(-28, 13, -18), Vector3(28, 13, -18), Vector3(0, 13, -34)]:
		var lt := OmniLight3D.new()
		lt.light_color = forge_amber
		lt.light_energy = 2.6
		lt.omni_range = 48.0
		lt.shadow_enabled = false
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 110.0
		lt.distance_fade_length = 35.0
		lt.position = lpos
		root.add_child(lt)

## Dracônicos: fortaleza de pedra vulcânica aos pés do Vulcão Ragnar com braseiros de lava.
func _compose_dragon(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var radius: float = ctx["radius"]
	var plaza_r := 12.0 if capital else (10.0 if city else (5.5 if hamlet else 7.5))
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Braseiro vulcânico central + pilares de obsidiana com magma.
	_add_molten_hearth(ctx["root"], Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.08, 0.0),
		3.2 if capital else (2.4 if city else 1.8), Color(1.0, 0.36, 0.08))
	if capital or city:
		for i in 6:
			var a := TAU * float(i) / 6.0 + 0.25
			var ox := cos(a) * (plaza_r + 1.0)
			var oz := sin(a) * (plaza_r + 1.0)
			_add_crystal_obelisk(ctx["root"], Vector3(ox, _ground(ctx, ox, oz), oz),
				4.2 if capital else 3.4, Color(1.0, 0.38, 0.08), Color(0.14, 0.11, 0.11), true)

	var max_house_r := radius * 0.85
	if capital or city:
		var wall_r := radius * 0.88
		HouseFactory.build_city_wall(placements, Vector3.ZERO, wall_r, [0, 4], "draconiano",
			ctx["colliders"], 8, _ground_fn(ctx), 2)
		max_house_r = wall_r * cos(PI / 8.0) - 7.0

	var count := 16 if capital else (13 if city else (6 if hamlet else 9))
	for i in count:
		var a := TAU * float(i) / float(count)
		var ring_add := 11.0 if ((capital or city) and i % 2 == 1) else 0.0
		var r_lo := minf(plaza_r + 6.0 + ring_add, max_house_r - 3.0)
		var r_hi := minf(plaza_r + 14.0 + ring_add, max_house_r)
		_try_place_house(ctx, a, r_lo, r_hi, "draconiano", rng.randi() % 8, false, false, [], hamlet and i % 2 == 0)

	_nature_ring(ctx, ["DeadTree_1", "DeadTree_3", "Rock_Medium_1", "Rock_Medium_3", "Grass_Wispy_Short"],
		18 if (capital or city) else (7 if hamlet else 10), plaza_r + 2.0, radius * 0.9, 0.8, 1.6)
	_add_light(ctx, Color(1.0, 0.42, 0.12), 1.6)

## Sombrios: floresta morta acinzentada e roxa, muralha sombria e obeliscos de fenda violeta.
func _compose_shadow(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var city: bool = bool(ctx.get("city", false))
	var hamlet: bool = bool(ctx.get("hamlet", false))
	var radius: float = ctx["radius"]
	var plaza_r := 11.0 if capital else (9.5 if city else (5.5 if hamlet else 7.0))
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var seg := 20
	for i in seg:
		var a := TAU * float(i) / float(seg)
		var rx := cos(a) * plaza_r
		var rz := sin(a) * plaza_r
		HouseFactory.place_nature(placements, NATURE + "RockPath_Square_Thin.gltf",
			Vector3(rx, _ground(ctx, rx, rz) + 0.04, rz), -a)
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Obeliscos cinza-obsidiana com cristais violetas cintilantes cercando a praça sombria.
	var obelisk_count := 6 if (capital or city) else (3 if hamlet else 4)
	for i in obelisk_count:
		var a := TAU * float(i) / float(obelisk_count) + 0.3
		var ox := cos(a) * (plaza_r + 0.8)
		var oz := sin(a) * (plaza_r + 0.8)
		_add_crystal_obelisk(ctx["root"], Vector3(ox, _ground(ctx, ox, oz), oz),
			5.2 if capital else (4.2 if city else 3.4), Color(0.72, 0.34, 1.0), Color(0.24, 0.22, 0.28), true)
	if capital or city:
		_magic_circle(ctx, plaza_r * 0.55)

	var max_house_r := radius * 0.84
	if capital or city:
		var wall_r := radius * 0.86
		HouseFactory.build_city_wall(placements, Vector3.ZERO, wall_r, [0, 4], "sombrio",
			ctx["colliders"], 8, _ground_fn(ctx), 2)
		max_house_r = wall_r * cos(PI / 8.0) - 7.0

	var count := 16 if capital else (13 if city else (6 if hamlet else 9))
	for i in count:
		var a := TAU * float(i) / float(count)
		var ring_add := 11.0 if ((capital or city) and i % 2 == 1) else 0.0
		var r_lo := minf(plaza_r + 6.0 + ring_add, max_house_r - 3.0)
		var r_hi := minf(plaza_r + 14.0 + ring_add, max_house_r)
		_try_place_house(ctx, a, r_lo, r_hi, "sombrio", rng.randi() % 8, false, false, [], hamlet and i % 2 == 1)

	_nature_ring(ctx, ["DeadTree_2", "DeadTree_4", "TwistedTree_2", "TwistedTree_5", "Mushroom_Common", "Plant_1"],
		24 if (capital or city) else (9 if hamlet else 12), plaza_r + 2.0, radius * 0.96, 1.0, 1.8)
	_add_light(ctx, Color(0.66, 0.32, 1.0), 1.6)

# --- Construtores temáticos auxiliares (Elysiania, Eldros, Ragnar, Samodyr) ---

func _place_tilted(out: Array, piece: String, pos: Vector3, yaw: float, pitch: float,
		scale_v: Vector3 = Vector3.ONE) -> void:
	var path := HouseFactory.KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return
	var basis := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)).scaled_local(scale_v)
	out.append({"path": path, "xf": Transform3D(basis, pos)})

func _elevated_lantern(ctx: Dictionary, pos: Vector3, color: Color) -> void:
	HouseFactory.place_scaled_xyz(ctx["placements"], "Corner_Exterior_Wood",
		pos - Vector3(0.0, 0.15, 0.0), 0.0, Vector3(0.65, 0.75, 0.65))
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.20
	sphere.height = 0.40
	orb.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.8
	orb.material_override = mat
	orb.position = pos + Vector3(0.0, 2.25, 0.0)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ctx["root"].add_child(orb)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.4
	light.omni_range = 18.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 80.0
	light.distance_fade_length = 25.0
	light.position = pos + Vector3(0.0, 2.40, 0.0)
	light.set_meta("base_energy", 1.65)
	light.set_meta("day_ratio", 0.15)
	light.set_meta("flicker", 0.06)
	light.add_to_group("night_light")
	ctx["root"].add_child(light)

## Ponte aérea de 4 m de largura ligando duas plataformas de árvores em Elysiania.
func _build_treetop_bridge(ctx: Dictionary, a: Vector3, b: Vector3, glow_col: Color) -> void:
	var placements: Array = ctx["placements"]
	var colliders: Array = ctx["colliders"]
	var delta := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := delta.length()
	if length < 2.0:
		return
	var yaw := atan2(delta.x, delta.z)
	var basis := Basis(Vector3.UP, yaw)
	var steps := maxi(ceili(length / 2.0), 2)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var p := a.lerp(b, t)
		for side_x in [-1.0, 1.0]:
			var plank_p := p + basis * Vector3(side_x, 0.0, 0.0)
			HouseFactory.place(placements, "Floor_WoodDark", plank_p, yaw)
		for rail_x in [-1.95, 1.95]:
			var rp := p + basis * Vector3(rail_x, 0.0, 0.0)
			HouseFactory.place_grounded(placements, "Prop_WoodenFence_Single", rp, yaw + PI * 0.5)
	# Pilares centrais de madeira apoiando o vão da ponte no solo da floresta.
	var mid := a.lerp(b, 0.5)
	var mid_g := _ground(ctx, mid.x, mid.z)
	var post_sy := (mid.y - (mid_g - 0.35)) / 3.0
	for sx in [-1.65, 1.65]:
		var pp := Vector3(mid.x, mid_g - 0.35, mid.z) + basis * Vector3(sx, 0.0, 0.0)
		HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
			pp, yaw, Vector3(0.95, post_sy, 0.95))
	_elevated_lantern(ctx, mid + basis * Vector3(-1.85, 0.0, 0.0), glow_col)

	# Colisão sólida do piso da ponte + parapeitos laterais.
	colliders.append({
		"tipo": "box",
		"pos": mid - Vector3(0.0, 0.12, 0.0),
		"size": Vector3(4.1, 0.28, length + 0.8),
		"rot": yaw,
	})
	for rx in [-2.05, 2.05]:
		colliders.append({
			"tipo": "box",
			"pos": mid + basis * Vector3(rx, 0.65, 0.0),
			"size": Vector3(0.22, 1.25, length),
			"rot": yaw,
		})

## Rampa ampla de 4 m subindo suavemente do solo até uma plataforma aérea de Elysiania.
func _build_treetop_ramp(ctx: Dictionary, start_p: Vector3, end_p: Vector3, glow_col: Color) -> void:
	var placements: Array = ctx["placements"]
	var colliders: Array = ctx["colliders"]
	var dx := end_p.x - start_p.x
	var dz := end_p.z - start_p.z
	var dy := end_p.y - start_p.y
	var horiz_len := Vector2(dx, dz).length()
	if horiz_len < 2.0:
		return
	var slope_len := sqrt(horiz_len * horiz_len + dy * dy)
	var yaw := atan2(dx, dz)
	# Em Euler YXZ do Godot, pitch negativo inclina +Z para CIMA (subindo de start_p a end_p).
	var pitch := -atan2(dy, horiz_len)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var flat_basis := Basis(Vector3.UP, yaw)

	var steps := maxi(ceili(slope_len / 1.9), 4)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var p := start_p.lerp(end_p, t)
		for side_x in [-1.0, 1.0]:
			_place_tilted(placements, "Floor_WoodDark", p + flat_basis * Vector3(side_x, 0.0, 0.0), yaw, pitch)
		if i % 2 == 0:
			for rail_x in [-1.95, 1.95]:
				_place_tilted(placements, "Prop_WoodenFence_Single",
					p + flat_basis * Vector3(rail_x, 0.0, 0.0), yaw + PI * 0.5, 0.0)
			if t > 0.20 and t < 0.90:
				var g := _ground(ctx, p.x, p.z)
				var sy := maxf((p.y - (g - 0.3)) / 3.0, 0.4)
				for sx in [-1.75, 1.75]:
					HouseFactory.place_scaled_xyz(placements, "Corner_ExteriorWide_Wood",
						Vector3(p.x, g - 0.3, p.z) + flat_basis * Vector3(sx, 0.0, 0.0),
						yaw, Vector3(0.85, sy, 0.85))
	var mid := start_p.lerp(end_p, 0.5)
	_elevated_lantern(ctx, mid + flat_basis * Vector3(1.9, 0.0, 0.0), glow_col)
	# Colisor inclinado exato alinhado às tábuas (fácil de subir a pé ou a cavalo).
	colliders.append({
		"tipo": "box",
		"pos": mid - basis.y * 0.11,
		"size": Vector3(4.2, 0.28, slope_len + 0.9),
		"rot": yaw,
		"pitch": pitch,
	})

## Obelisco/monólito de pedra com cristal luminoso no topo (Sombrios, Anões, Dracônicos, Orcs).
func _add_crystal_obelisk(root: Node3D, pos: Vector3, height: float,
		crystal_col: Color, stone_col: Color, with_pedestal: bool = true) -> void:
	var grp := Node3D.new()
	grp.position = pos
	root.add_child(grp)
	if with_pedestal:
		var base_mesh := CylinderMesh.new()
		base_mesh.top_radius = 0.52
		base_mesh.bottom_radius = 0.85
		base_mesh.height = height * 0.72
		base_mesh.radial_segments = 6
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = stone_col
		base_mat.roughness = 0.92
		var base_mi := MeshInstance3D.new()
		base_mi.mesh = base_mesh
		base_mi.material_override = base_mat
		base_mi.position.y = height * 0.36 - 0.15
		base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		base_mi.visibility_range_end = 360.0
		grp.add_child(base_mi)
	var cry_mesh := CylinderMesh.new()
	cry_mesh.top_radius = 0.03
	cry_mesh.bottom_radius = 0.42 if with_pedestal else 0.24
	cry_mesh.height = height * (0.42 if with_pedestal else 0.95)
	cry_mesh.radial_segments = 5
	var cry_mat := StandardMaterial3D.new()
	cry_mat.albedo_color = crystal_col
	cry_mat.emission_enabled = true
	cry_mat.emission = crystal_col
	cry_mat.emission_energy_multiplier = 2.6
	cry_mat.roughness = 0.25
	var cry_mi := MeshInstance3D.new()
	cry_mi.mesh = cry_mesh
	cry_mi.material_override = cry_mat
	cry_mi.position.y = (height * 0.84) if with_pedestal else 0.35
	cry_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cry_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cry_mi.visibility_range_end = 360.0
	grp.add_child(cry_mi)

## Braseiro/forja central luminosa com disco incandescente e faíscas leves.
func _add_molten_hearth(root: Node3D, pos: Vector3, rad: float, flame_col: Color) -> void:
	var grp := Node3D.new()
	grp.position = pos
	root.add_child(grp)
	var rim := CylinderMesh.new()
	rim.top_radius = rad + 0.45
	rim.bottom_radius = rad + 0.70
	rim.height = 0.55
	rim.radial_segments = 12
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.20, 0.18, 0.19)
	rim_mat.roughness = 0.92
	var rim_mi := MeshInstance3D.new()
	rim_mi.mesh = rim
	rim_mi.material_override = rim_mat
	rim_mi.position.y = 0.22
	rim_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	grp.add_child(rim_mi)

	var core := CylinderMesh.new()
	core.top_radius = rad
	core.bottom_radius = rad
	core.height = 0.18
	core.radial_segments = 12
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = flame_col
	core_mat.emission_enabled = true
	core_mat.emission = flame_col
	core_mat.emission_energy_multiplier = 3.2
	core_mat.roughness = 0.2
	var core_mi := MeshInstance3D.new()
	core_mi.mesh = core
	core_mi.material_override = core_mat
	core_mi.position.y = 0.46
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	grp.add_child(core_mi)

	var lt := OmniLight3D.new()
	lt.light_color = flame_col
	lt.light_energy = 2.8
	lt.omni_range = 32.0
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 95.0
	lt.distance_fade_length = 30.0
	lt.position.y = 2.6
	grp.add_child(lt)

# --- Infraestrutura ----------------------------------------------------------

func _add_collider(root: Node3D, c: Dictionary) -> void:
	# Um único corpo estático por assentamento, com várias formas filhas.
	if _collision_body == null:
		_collision_body = StaticBody3D.new()
		root.add_child(_collision_body)
	var shape := CollisionShape3D.new()
	if String(c.get("tipo", "box")) == "cylinder":
		var cyl := CylinderShape3D.new()
		cyl.radius = c["radius"]
		cyl.height = c["height"]
		shape.shape = cyl
	else:
		var box := BoxShape3D.new()
		box.size = c["size"]
		shape.shape = box
		shape.rotation = Vector3(float(c.get("pitch", 0.0)), float(c.get("rot", 0.0)), 0.0)
	shape.position = c["pos"]
	_collision_body.add_child(shape)

## Define o alcance de LOD por categoria de peça (Detalhes <= 155 m, Médio <= 295 m, Estrutura <= 440 m).
static func _piece_lod_range(base_file: String, max_range: float) -> float:
	if base_file.begins_with("Prop_") or base_file.begins_with("Grass") or base_file.begins_with("Flower") \
			or base_file.begins_with("Fern") or base_file.begins_with("Clover") or base_file.begins_with("Plant") \
			or base_file.begins_with("Pebble") or base_file.begins_with("Mushroom") \
			or base_file.begins_with("WindowShutters") or base_file.begins_with("RockPath"):
		return minf(160.0, max_range)
	if base_file.begins_with("Window_") or base_file.begins_with("Door") or base_file.begins_with("Balcony") \
			or base_file.begins_with("Stairs") or base_file.begins_with("Fence") or base_file.begins_with("Bush") \
			or base_file.begins_with("Corner_Exterior_Wood"):
		return minf(300.0, max_range)
	return max_range

static func _compute_batch_aabb(xfs: Array, mesh: Mesh) -> AABB:
	var m_aabb := mesh.get_aabb() if mesh != null else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var rad := maxf(m_aabb.size.length() * 0.5, 1.5)
	var p0: Vector3 = (xfs[0] as Transform3D).origin
	var min_v := p0
	var max_v := p0
	for i in range(1, xfs.size()):
		var p: Vector3 = (xfs[i] as Transform3D).origin
		min_v.x = minf(min_v.x, p.x); min_v.y = minf(min_v.y, p.y); min_v.z = minf(min_v.z, p.z)
		max_v.x = maxf(max_v.x, p.x); max_v.y = maxf(max_v.y, p.y); max_v.z = maxf(max_v.z, p.z)
	return AABB(min_v - Vector3(rad, 1.0, rad), (max_v - min_v) + Vector3(rad * 2.0, rad * 2.2, rad * 2.0))

## Agrupa colocações em MultiMesh: 1 draw call por (peça, submalha), com LOD em 3 faixas e AABB exato.
func _batch(root: Node3D, placements: Array, biome_id: StringName = &"") -> void:
	var groups: Dictionary = {}
	for p in placements:
		var path: String = p["path"]
		var xf: Transform3D = p["xf"]
		var parts := _piece_parts(path, biome_id)
		for part in parts:
			var key: String = path + "#" + str(part["id"])
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": []}
			groups[key]["xfs"].append(xf * (part["xf"] as Transform3D))
	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"]
		if xfs.is_empty():
			continue
		var g_mesh: Mesh = g["mesh"] as Mesh
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g_mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var base_file := String(key).get_file()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = _compute_batch_aabb(xfs, g_mesh)
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = _piece_lod_range(base_file, 440.0)
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		# Janelas das casas: recebem cópia emissiva controlada à noite pelo WorldAtmosphere (0 draw calls extras).
		if base_file.begins_with("Window_") and not base_file.begins_with("WindowShutters") and (mm.mesh is ArrayMesh):
			var wmesh := (mm.mesh as ArrayMesh).duplicate() as ArrayMesh
			var win_col := _race_light(biome_id).lerp(Color(1.0, 0.84, 0.52), 0.45)
			var night_mats: Array = []
			for si in wmesh.get_surface_count():
				var sm := wmesh.surface_get_material(si)
				if sm is StandardMaterial3D:
					var dup_m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup_m.emission_enabled = true
					dup_m.emission = win_col
					dup_m.emission_energy_multiplier = 0.0
					wmesh.surface_set_material(si, dup_m)
					night_mats.append(dup_m)
			if not night_mats.is_empty():
				mm.mesh = wmesh
				mmi.set_meta("night_mats", night_mats)
				mmi.add_to_group("night_window")
		root.add_child(mmi)

static var _banner_shader: Shader
static var _banner_mats: Dictionary = {}
static var _smoke_tex: Texture2D

## Estandartes heráldicos animados ao vento nos portões e praça (1 draw call por cidade).
func _build_racial_banners(ctx: Dictionary) -> void:
	if bool(ctx.get("hamlet", false)):
		return
	var root: Node3D = ctx["root"]
	var raca: StringName = StringName(ctx["raca"])
	var is_cap: bool = bool(ctx["capital"]) or bool(ctx.get("city", false))
	var rad: float = float(ctx["radius"])
	var spots: Array[Dictionary] = []

	if is_cap:
		var ring_r := rad * cos(PI * 0.25) - 2.5 if raca == &"humano" else rad * 0.62
		for i in 4:
			var a := TAU * float(i) / 4.0 + (0.0 if raca == &"humano" else 0.4)
			var fwd := Vector2(cos(a), sin(a))
			var side := Vector2(-fwd.y, fwd.x)
			for s_dir in [-1.0, 1.0]:
				var bp := fwd * ring_r + side * (4.6 * s_dir)
				var bg := _ground(ctx, bp.x, bp.y)
				spots.append({"pos": Vector3(bp.x, bg, bp.y), "yaw": atan2(-fwd.x, -fwd.y)})
	else:
		for s_dir in [-1.0, 1.0]:
			var bx := 7.2 * s_dir
			var bz := -4.5
			spots.append({"pos": Vector3(bx, _ground(ctx, bx, bz), bz), "yaw": 0.0})

	if spots.is_empty():
		return

	# Mastros de madeira agrupados em 1 MultiMesh + panos heráldicos em 1 MultiMesh.
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09; pole_mesh.bottom_radius = 0.13; pole_mesh.height = 5.6; pole_mesh.radial_segments = 6
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("#4a3622")
	pmat.roughness = 0.90
	pole_mesh.material = pmat

	var pole_mm := MultiMesh.new()
	pole_mm.transform_format = MultiMesh.TRANSFORM_3D
	pole_mm.mesh = pole_mesh
	pole_mm.instance_count = spots.size()

	var cloth_mesh := _make_banner_cloth_mesh()
	var bmat: ShaderMaterial = _banner_mats.get(raca, null)
	if bmat == null:
		if _banner_shader == null:
			_banner_shader = load("res://world/shaders/banner_wind.gdshader") as Shader
		var pal := _race_banner_colors(raca)
		bmat = ShaderMaterial.new()
		bmat.shader = _banner_shader
		bmat.set_shader_parameter("primary_color", pal[0])
		bmat.set_shader_parameter("accent_color", pal[1])
		bmat.set_shader_parameter("wind_strength", 0.24)
		bmat.set_shader_parameter("wind_speed", 2.5)
		AssetLoader.register_wind_material(bmat, 0.24, 2.5, 0.0)
		_banner_mats[raca] = bmat
	cloth_mesh.surface_set_material(0, bmat)

	var cloth_mm := MultiMesh.new()
	cloth_mm.transform_format = MultiMesh.TRANSFORM_3D
	cloth_mm.mesh = cloth_mesh
	cloth_mm.instance_count = spots.size()

	for i in spots.size():
		var sp: Dictionary = spots[i]
		var p: Vector3 = sp["pos"]
		var yaw: float = float(sp["yaw"])
		pole_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 2.7, 0.0)))
		var fwd3 := Vector3(sin(yaw), 0.0, cos(yaw))
		cloth_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 5.15, 0.0) + fwd3 * 0.22))

	var pole_mmi := MultiMeshInstance3D.new()
	pole_mmi.name = "MastrosEstandartes"
	pole_mmi.multimesh = pole_mm
	pole_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pole_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pole_mmi.visibility_range_end = 360.0
	root.add_child(pole_mmi)

	var cloth_mmi := MultiMeshInstance3D.new()
	cloth_mmi.name = "Estandartes"
	cloth_mmi.multimesh = cloth_mm
	cloth_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloth_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cloth_mmi.visibility_range_end = 360.0
	root.add_child(cloth_mmi)

static func _make_banner_cloth_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 1.15
	var h := 2.75
	var seg_y := 6
	var seg_x := 2
	for j in seg_y:
		var v0 := float(j) / float(seg_y)
		var v1 := float(j + 1) / float(seg_y)
		var y0 := -v0 * h
		var y1 := -v1 * h
		for i in seg_x:
			var u0 := float(i) / float(seg_x)
			var u1 := float(i + 1) / float(seg_x)
			var x0 := (u0 - 0.5) * w
			var x1 := (u1 - 0.5) * w
			var p00 := Vector3(x0, y0, 0.0)
			var p10 := Vector3(x1, y0, 0.0)
			var p11 := Vector3(x1, y1, 0.0)
			var p01 := Vector3(x0, y1, 0.0)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.index()
	return st.commit()

static func _race_banner_colors(raca: StringName) -> Array[Color]:
	match raca:
		&"humano":     return [Color("#1d4588"), Color("#ecc654")]
		&"elfo":       return [Color("#1c6e4b"), Color("#8ef2d6")]
		&"anao":       return [Color("#434c5c"), Color("#f2a442")]
		&"orc":        return [Color("#3b4d24"), Color("#c79b44")]
		&"draconiano": return [Color("#6e1818"), Color("#ff7c2c")]
		&"sombrio":    return [Color("#2a1944"), Color("#b270ff")]
		_:             return [Color("#244c8a"), Color("#e8c860")]

## Fumaça suave subindo das chaminés das casas/forjas nas cidades e vilas.
func _build_chimney_smoke(ctx: Dictionary) -> void:
	var spots: Array = ctx.get("smoke_spots", [])
	if spots.is_empty():
		return
	var root: Node3D = ctx["root"]
	var is_cap: bool = bool(ctx["capital"]) or bool(ctx.get("city", false))
	var is_hamlet: bool = bool(ctx.get("hamlet", false))
	var max_emitters := 5 if bool(ctx["capital"]) else (3 if is_cap else (2 if is_hamlet else 3))
	var step_idx := maxi(int(floor(float(spots.size()) / float(max_emitters))), 1)
	var raca: StringName = StringName(ctx["raca"])
	var smoke_col := Color(0.74, 0.76, 0.80, 0.24)
	if raca == &"draconiano":
		smoke_col = Color(0.45, 0.34, 0.30, 0.30)
	elif raca == &"sombrio":
		smoke_col = Color(0.56, 0.46, 0.68, 0.26)
	elif raca == &"elfo":
		smoke_col = Color(0.76, 0.92, 0.88, 0.20)

	if _smoke_tex == null:
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		for y in 24:
			for x in 24:
				var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 12.0
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a * 0.85))
		_smoke_tex = ImageTexture.create_from_image(img)

	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.18, 1.0, 0.08)
	pm.spread = 16.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.55, 0.22, 0.20)
	pm.scale_min = 0.8
	pm.scale_max = 2.6

	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = _smoke_tex
	qm.albedo_color = smoke_col
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.2)
	quad.material = qm

	var spawned := 0
	var idx := 0
	while idx < spots.size() and spawned < max_emitters:
		var sp: Vector3 = spots[idx]
		var em := GPUParticles3D.new()
		em.name = "FumacaChamine_%d" % spawned
		em.position = sp
		em.amount = maxi(5, int(10.0 * Graphics.particle_scale))
		em.lifetime = 4.6
		em.preprocess = 2.0
		em.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(12, 14, 12))
		em.process_material = pm
		em.draw_pass_1 = quad
		root.add_child(em)
		spawned += 1
		idx += step_idx

## Gera um ArrayOccluder3D conservador (encolhido 14%) para muralhas e blocos de casas,
## descartando geometria ocluída atrás das estruturas dentro das cidades.
func _build_settlement_occluder(root: Node3D, colliders: Array) -> void:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	const BOX_TRIS := [
		0, 1, 2, 0, 2, 3,   # frente
		5, 4, 7, 5, 7, 6,   # trás
		4, 0, 3, 4, 3, 7,   # esquerda
		1, 5, 6, 1, 6, 2,   # direita
		3, 2, 6, 3, 6, 7,   # topo
		4, 5, 1, 4, 1, 0,   # base
	]
	for c in colliders:
		if String(c.get("tipo", "box")) != "box":
			continue
		var sz: Vector3 = c["size"]
		if sz.y < 2.6 or maxf(sz.x, sz.z) < 3.2:
			continue
		var pos: Vector3 = c["pos"]
		var rot := Basis.from_euler(Vector3(float(c.get("pitch", 0.0)), float(c.get("rot", 0.0)), 0.0))
		# Encolhe 14% em cada eixo para ser 100% conservador (sem falso pop-in em portas/quinas).
		var h := sz * 0.43
		var base_v := verts.size()
		var corners := [
			Vector3(-h.x, -h.y,  h.z), Vector3( h.x, -h.y,  h.z),
			Vector3( h.x,  h.y,  h.z), Vector3(-h.x,  h.y,  h.z),
			Vector3(-h.x, -h.y, -h.z), Vector3( h.x, -h.y, -h.z),
			Vector3( h.x,  h.y, -h.z), Vector3(-h.x,  h.y, -h.z),
		]
		for k in 8:
			verts.append(pos + rot * (corners[k] as Vector3))
		for ti in BOX_TRIS:
			indices.append(base_v + int(ti))
	if verts.is_empty():
		return
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, indices)
	var oi := OccluderInstance3D.new()
	oi.name = "OclusorAssentamento"
	oi.occluder = occ
	oi.visible = Settings.occlusion_culling
	oi.add_to_group("world_occluder")
	root.add_child(oi)

func _biome_foliage_tint(biome_id: StringName) -> Color:
	match biome_id:
		&"sombrio": return Color(0.60, 0.50, 0.72)
		&"draconiano": return Color(0.62, 0.50, 0.44)
		&"orc": return Color(0.74, 0.80, 0.56)
		&"elfo": return Color(0.92, 1.06, 0.96)
		_: return Color.WHITE

func _piece_parts(path: String, biome_id: StringName = &"") -> Array:
	var is_nature := path.contains("/nature_")
	var cache_key := (path + "|" + String(biome_id)) if is_nature else path
	if _parts_cache.has(cache_key):
		return _parts_cache[cache_key]
	var parts: Array = []
	var scene := AssetLoader.load_scene(path)
	if scene != null:
		var inst := scene.instantiate()
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		inst.free()
	if is_nature:
		var fname := path.get_file()
		var is_grass := fname.begins_with("Grass")
		var is_ground := is_grass or fname.begins_with("Flower") or fname.begins_with("Fern") or fname.begins_with("Clover") or fname.begins_with("Plant")
		var is_bush := fname.begins_with("Bush")
		var is_tree := fname.begins_with("CommonTree") or fname.begins_with("BirchTree") \
			or fname.begins_with("MapleTree") or fname.begins_with("Pine") \
			or fname.begins_with("TwistedTree") or fname.begins_with("DeadTree")
		var windy := is_ground or is_bush or is_tree
		var canopy_mode := 2 if is_tree else (1 if is_bush else 0)
		var tint := _biome_foliage_tint(biome_id)
		for part in parts:
			part["mesh"] = AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, is_grass, windy, tint, canopy_mode)
	_parts_cache[cache_key] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * node.transform
	if node is MeshInstance3D:
		parts.append({"mesh": node.mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

## Adiciona vida arquitetônica à praça de cada cidade, vila e aldeia:
## - Bancas de mercado com toldo colorido da raça, balcão de madeira, caixas e lanterna noturna
## - Fogueira comunitária acolhedora com bancos de madeira em cidades, vilas e aldeias
func _build_living_plaza(ctx: Dictionary) -> void:
	var root: Node3D = ctx["root"]
	var raca: StringName = StringName(ctx["raca"])
	var is_cap: bool = bool(ctx["capital"])
	var is_city: bool = bool(ctx.get("city", false))
	var is_hamlet: bool = bool(ctx.get("hamlet", false))
	var is_elf_cap := is_cap and raca == &"elfo"
	var is_dwarf_cap := is_cap and raca == &"anao"
	var avoid_roads := (raca == &"humano")
	var plaza_r := 15.0 if is_cap else (11.5 if is_city else (6.0 if is_hamlet else 8.5))
	var pal := _race_banner_colors(raca)
	var awning_col: Color = pal[0]
	var trim_col: Color = pal[1]
	var light_col := _race_light(raca)

	# 1. Bancas de mercado coloridas ao redor da praça (sem sobrepor casas, estátua ou bardo).
	var want_stalls := 3 if is_cap else (3 if is_city else (1 if is_hamlet else 2))
	var stall_ring := 14.5 if is_elf_cap else (17.0 if is_dwarf_cap else (plaza_r - 1.2 if is_cap else plaza_r + 1.8))
	var stall_angles: Array[float] = [0.68, 2.42, 3.88, 5.55, 1.25, 4.95]
	var placed_stalls := 0
	for a in stall_angles:
		if placed_stalls >= want_stalls:
			break
		var sx := cos(a) * stall_ring
		var sz := sin(a) * stall_ring
		# Evita colidir com a Estátua da Capital (0, -24), o Bardo (-12.5, 11.5) e ruas cardeais.
		if is_cap and (Vector2(sx, sz).distance_to(Vector2(0.0, -24.0)) < 8.5 or Vector2(sx, sz).distance_to(Vector2(-12.5, 11.5)) < 6.5):
			continue
		if avoid_roads and (absf(sx) < 5.5 or absf(sz) < 5.5):
			continue
		if not _is_clear(ctx, sx, sz, 2.2, avoid_roads):
			continue
		var yaw := atan2(-sx, -sz)
		_add_market_stall(ctx, Vector2(sx, sz), yaw, awning_col, trim_col, light_col)
		_reserve(ctx, sx, sz, 2.4)
		(ctx["stall_spots"] as Array).append({"pos": Vector2(sx, sz), "yaw": yaw})
		placed_stalls += 1

	# 2. Fogueira comunitária + bancos rústicos em cidades, vilas e aldeias (capitais já têm chafariz/braseiro).
	if not is_cap:
		var fire_pos := Vector2(0.0, 0.0)
		var can_fire := (raca != &"orc")
		if raca == &"draconiano":
			fire_pos = Vector2(3.8, 3.4)
		elif is_city:
			fire_pos = Vector2(0.0, 0.0)
		if can_fire:
			_add_community_campfire(ctx, fire_pos, light_col)

func _add_market_stall(ctx: Dictionary, p2: Vector2, yaw: float,
		awning_col: Color, trim_col: Color, light_col: Color) -> void:
	var root: Node3D = ctx["root"]
	var gy := _ground(ctx, p2.x, p2.y)
	var stall := Node3D.new()
	stall.position = Vector3(p2.x, gy, p2.y)
	stall.rotation.y = yaw
	root.add_child(stall)

	var wood_mat := WorldPBR.make("wood", Color("#6b4a2c"), 0.86, 0.0, 0.35)
	var counter_mat := WorldPBR.make("wood", Color("#8a613a"), 0.82, 0.0, 0.32)
	var awning_mat := StandardMaterial3D.new()
	awning_mat.albedo_color = awning_col; awning_mat.roughness = 0.84
	awning_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = trim_col; trim_mat.roughness = 0.72
	var goods_mat := StandardMaterial3D.new()
	goods_mat.albedo_color = Color("#c89844"); goods_mat.roughness = 0.85
	var goods2_mat := StandardMaterial3D.new()
	goods2_mat.albedo_color = Color("#a8382c"); goods2_mat.roughness = 0.82

	# 4 postes verticais + balcão frontal + toldo inclinado com barra heráldica.
	for px in [-1.35, 1.35]:
		for pz in [-0.72, 0.72]:
			var h := 2.48 if pz < 0.0 else 2.18
			_quick_box(stall, Vector3(0.11, h, 0.11), Vector3(px, h * 0.5, pz), wood_mat)
	_quick_box(stall, Vector3(2.86, 0.92, 0.76), Vector3(0.0, 0.46, 0.42), counter_mat)
	_quick_box(stall, Vector3(2.96, 0.08, 0.86), Vector3(0.0, 0.95, 0.42), wood_mat)
	# Toldo inclinado
	var roof := _quick_box(stall, Vector3(3.12, 0.08, 1.98), Vector3(0.0, 2.38, 0.02), awning_mat)
	roof.rotation.x = 0.20
	_quick_box(stall, Vector3(3.14, 0.24, 0.07), Vector3(0.0, 2.10, 0.98), trim_mat)
	# Mercadorias coloridas sobre o balcão (cestas, frutos, rolos de tecido).
	_quick_box(stall, Vector3(0.55, 0.28, 0.42), Vector3(-0.78, 1.12, 0.40), goods_mat)
	_quick_box(stall, Vector3(0.46, 0.22, 0.38), Vector3(0.12, 1.09, 0.42), goods2_mat)
	_quick_box(stall, Vector3(0.50, 0.26, 0.40), Vector3(0.84, 1.11, 0.38), trim_mat)

	# Lanterna pendente na frente da banca.
	var orb := MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.12; sp.height = 0.24; sp.radial_segments = 6; sp.rings = 4
	orb.mesh = sp
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = light_col; lmat.emission_enabled = true
	lmat.emission = light_col; lmat.emission_energy_multiplier = 2.6
	orb.material_override = lmat
	orb.position = Vector3(1.18, 1.88, 0.82)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	stall.add_child(orb)

	# Caixa de apoio lateral (do kit real via placements) + colisor do balcão.
	var basis := Basis(Vector3.UP, yaw)
	var crate_p := Vector3(p2.x, gy, p2.y) + basis * Vector3(-1.85, 0.03, 0.15)
	HouseFactory.place_grounded(ctx["placements"], "Prop_Crate", crate_p, yaw + 0.2)
	(ctx["colliders"] as Array).append({
		"tipo": "box", "pos": Vector3(p2.x, gy + 0.65, p2.y) + basis * Vector3(0.0, 0.0, 0.35),
		"size": Vector3(2.9, 1.3, 1.0), "rot": yaw,
	})

func _add_community_campfire(ctx: Dictionary, p2: Vector2, light_col: Color) -> void:
	var root: Node3D = ctx["root"]
	var gy := _ground(ctx, p2.x, p2.y)
	var camp := Node3D.new()
	camp.position = Vector3(p2.x, gy, p2.y)
	root.add_child(camp)

	var stone_mat := WorldPBR.make("stone", Color("#72706c"), 0.90, 0.0, 0.45)
	var wood_mat := WorldPBR.make("wood", Color("#50341c"), 0.90, 0.0, 0.35)
	var fire_col := light_col.lerp(Color(1.0, 0.56, 0.16), 0.58)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.albedo_color = fire_col
	ember_mat.emission_enabled = true; ember_mat.emission = fire_col
	ember_mat.emission_energy_multiplier = 3.4

	# Anel de pedras + toras cruzadas + brasas vivas.
	for i in 8:
		var a := TAU * float(i) / 8.0
		_quick_box(camp, Vector3(0.42, 0.28, 0.36), Vector3(cos(a) * 0.92, 0.12, sin(a) * 0.92), stone_mat, Vector3(0.0, a, 0.0))
	for i in 3:
		var a := float(i) * (PI / 3.0)
		_quick_box(camp, Vector3(1.15, 0.14, 0.16), Vector3(0.0, 0.16, 0.0), wood_mat, Vector3(0.18, a, 0.0))
	var flame := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.36; sm.height = 0.52; sm.radial_segments = 8; sm.rings = 5
	flame.mesh = sm; flame.material_override = ember_mat; flame.position = Vector3(0.0, 0.30, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	camp.add_child(flame)

	# 2 bancos de madeira acolhedores ao redor da fogueira.
	for ba in [0.45, 3.55]:
		var bp := Vector3(cos(ba) * 2.55, 0.0, sin(ba) * 2.55)
		var byaw := atan2(-bp.x, -bp.z)
		_quick_box(camp, Vector3(1.75, 0.10, 0.44), bp + Vector3(0.0, 0.46, 0.0), wood_mat, Vector3(0.0, byaw, 0.0))
		for lx in [-0.66, 0.66]:
			var lpos := bp + Basis(Vector3.UP, byaw) * Vector3(lx, 0.22, 0.0)
			_quick_box(camp, Vector3(0.14, 0.44, 0.38), lpos, wood_mat, Vector3(0.0, byaw, 0.0))

	# Luz quente tremeluzente controlada pelo ciclo dia/noite.
	var lt := OmniLight3D.new()
	lt.light_color = fire_col; lt.light_energy = 2.0; lt.omni_range = 18.0
	lt.shadow_enabled = false; lt.distance_fade_enabled = true
	lt.distance_fade_begin = 70.0; lt.distance_fade_length = 24.0
	lt.position = Vector3(0.0, 1.35, 0.0)
	lt.set_meta("base_energy", 2.2); lt.set_meta("day_ratio", 0.38); lt.set_meta("flicker", 0.14)
	lt.add_to_group("night_light")
	camp.add_child(lt)

	# Fagulhas subindo suavemente da fogueira.
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0); pm.spread = 22.0
	pm.initial_velocity_min = 1.0; pm.initial_velocity_max = 2.1
	pm.gravity = Vector3(0.25, 0.35, 0.12)
	pm.scale_min = 0.08; pm.scale_max = 0.18
	var em := GPUParticles3D.new()
	em.position = Vector3(0.0, 0.45, 0.0)
	em.amount = maxi(4, int(10.0 * Graphics.particle_scale))
	em.lifetime = 1.9; em.preprocess = 0.8
	em.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 7, 6))
	em.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.24, 0.24); qm.material = ember_mat
	em.draw_pass_1 = qm
	camp.add_child(em)

	(ctx["colliders"] as Array).append({
		"tipo": "box", "pos": Vector3(p2.x, gy + 0.35, p2.y),
		"size": Vector3(1.8, 0.7, 1.8), "rot": 0.0,
	})

static func _quick_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi

static func _race_guard_weapon(raca: String) -> String:
	match raca:
		"elfo": return "arco"
		"anao": return "martelo"
		"orc": return "clava"
		"sombrio": return "foice"
		"draconiano": return "tridente"
		_: return "espada"

func _spawn_npcs(root: Node3D, def: Dictionary, rng: RandomNumberGenerator, plaza_r: float,
		stall_spots: Array = []) -> void:
	var raca: String = String(def["raca"])
	var tipo_str := String(def["tipo"])
	var is_elf_cap := (StringName(def["raca"]) == &"elfo" and tipo_str == "capital")
	var is_dwarf_cap := (StringName(def["raca"]) == &"anao" and tipo_str == "capital")
	var is_big := (tipo_str == "capital" or tipo_str == "cidade")

	# 1. Mercadores dedicados sob o toldo atrás do balcão de cada banca da praça!
	for si in stall_spots.size():
		var st: Dictionary = stall_spots[si]
		var sp2: Vector2 = st["pos"] as Vector2
		var syaw: float = float(st["yaw"])
		var back := Vector2(-sin(syaw), -cos(syaw)) * 0.55
		var mp := sp2 + back
		var genero := "feminino" if (si % 2 == 0) else "masculino"
		var cpath := SettlementData.character_path(raca, genero)
		if not ResourceLoader.exists(cpath):
			cpath = SettlementData.character_path(raca, "masculino")
		if ResourceLoader.exists(cpath):
			var my := world_map.get_height(root.position.x + mp.x, root.position.z + mp.y) - root.position.y + 1.1
			_npc_queue.append({
				"root": root, "path": cpath, "pos": Vector3(mp.x, my, mp.y),
				"wander": 0.55, "raca": raca, "guard": false, "facing": syaw,
				"role": &"merchant", "look_yaw": syaw,
			})

	# 2. Duplas conversando na praça (1 dupla em vilas/aldeias, 2 duplas em capitais/cidades).
	var pair_count := 2 if is_big else 1
	for pi in pair_count:
		var pa := 1.15 + float(pi) * PI
		var pr := 13.5 if is_elf_cap else (8.5 if is_dwarf_cap else minf(plaza_r * 0.56, 7.5))
		var base2 := Vector2(cos(pa) * pr, sin(pa) * pr)
		var sep := Vector2(-sin(pa), cos(pa)) * 0.85
		var p_a := base2 - sep
		var p_b := base2 + sep
		var ya := world_map.get_height(root.position.x + p_a.x, root.position.z + p_a.y) - root.position.y + 1.1
		var yb := world_map.get_height(root.position.x + p_b.x, root.position.z + p_b.y) - root.position.y + 1.1
		var pos_a := Vector3(p_a.x, ya, p_a.y)
		var pos_b := Vector3(p_b.x, yb, p_b.y)
		for k in 2:
			var gstr := "masculino" if ((pi + k) % 2 == 0) else "feminino"
			var cpath := SettlementData.character_path(raca, gstr)
			if not ResourceLoader.exists(cpath):
				cpath = SettlementData.character_path(raca, "masculino")
			if ResourceLoader.exists(cpath):
				_npc_queue.append({
					"root": root, "path": cpath,
					"pos": pos_a if k == 0 else pos_b,
					"wander": 4.2, "raca": raca, "guard": false, "facing": 0.0,
					"role": &"chatter",
					"has_partner": true,
					"partner_pos": root.position + (pos_b if k == 0 else pos_a),
				})

	# 3. Cidadãos, lavradores, lenhadores e dançarinos festivos circulando pelo assentamento.
	var total: int = int(def.get("npcs", 6))
	for i in total:
		var genero := "masculino" if rng.randf() < 0.5 else "feminino"
		var path := SettlementData.character_path(raca, genero)
		if not ResourceLoader.exists(path):
			continue
		var nx := 0.0
		var nz := 0.0
		var y := 0.0
		var wander_r := 9.0
		var npc_role: StringName = &"citizen"
		if is_elf_cap and i < 6:
			# 6 elfos passeando nas varandas aéreas da cidade nas árvores (+6,5 m)!
			var pa := TAU * float(i) / 6.0
			nx = cos(pa) * 35.8
			nz = sin(pa) * 35.8
			y = world_map.get_height(root.position.x + nx, root.position.z + nz) - root.position.y + 7.5
			wander_r = 2.6
		else:
			var a := rng.randf() * TAU
			var r_min := 11.5 if is_elf_cap else (6.5 if is_dwarf_cap else 3.2)
			var r_max := 18.5 if is_elf_cap else (maxf(plaza_r * 1.12, r_min + 3.0))
			var r := rng.randf_range(r_min, r_max)
			nx = cos(a) * r
			nz = sin(a) * r
			y = world_map.get_height(root.position.x + nx, root.position.z + nz) - root.position.y + 1.5
			if is_big and i == 0:
				npc_role = &"dancer"
				wander_r = 4.5
			elif (i % 4 == 1) and (raca == "humano" or raca == "elfo" or raca == "orc"):
				npc_role = &"farmer"
				wander_r = 7.5
			elif (i % 5 == 2):
				npc_role = &"lumberjack"
				wander_r = 6.5
		_npc_queue.append({
			"root": root, "path": path, "pos": Vector3(nx, y, nz),
			"wander": wander_r, "raca": raca, "guard": false, "facing": 0.0,
			"role": npc_role,
		})

## Guardas posicionados nos acessos/portões das cidades (campo "guarda" do catálogo).
func _spawn_guards(root: Node3D, def: Dictionary, rng: RandomNumberGenerator) -> void:
	var count: int = int(def.get("guarda", 0))
	if count <= 0:
		return
	var raca: String = String(def["raca"])
	var rad: float = float(def["raio"])
	var is_human_cap := (StringName(def["raca"]) == &"humano" and String(def["tipo"]) == "capital")
	var is_dwarf_cap := (StringName(def["raca"]) == &"anao" and String(def["tipo"]) == "capital")
	var is_elf_cap := (StringName(def["raca"]) == &"elfo" and String(def["tipo"]) == "capital")
	var post_r := (rad * cos(PI * 0.25) - 4.0) if is_human_cap else (rad * 0.60)
	for i in count:
		var genero := "masculino" if rng.randf() < 0.7 else "feminino"
		var path := SettlementData.character_path(raca, genero)
		if not ResourceLoader.exists(path):
			continue
		var a := TAU * float(i) / float(maxi(count, 1))
		var gx := cos(a) * post_r
		var gz := sin(a) * post_r
		var facing := atan2(cos(a), sin(a))
		if is_human_cap:
			# Flanqueia os 4 portões cardeais (3,2 m para o lado da rua).
			var gate_a := TAU * float(i % 4) / 4.0
			var side_sign := 1.0 if i < 4 else -1.0
			var fwd := Vector2(cos(gate_a), sin(gate_a))
			var side := Vector2(-fwd.y, fwd.x)
			var gp := fwd * post_r + side * (3.2 * side_sign)
			gx = gp.x
			gz = gp.y
			facing = atan2(cos(gate_a), sin(gate_a))
		elif is_dwarf_cap:
			# Guardas anões flanqueando o Portão Monumental da Montanha e a Grande Forja.
			var side_s := -1.0 if (i % 2 == 0) else 1.0
			var row := int(float(i) / 2.0)
			var z_posts := [68.0, 56.0, 22.0, 14.0]
			gx = side_s * (6.2 if row < 2 else 5.0)
			gz = z_posts[row % z_posts.size()]
			facing = 0.0
		elif is_elf_cap:
			# Guardas élficos vigiando a base das duas rampas da cidade aérea.
			var side_s := -1.0 if (i % 2 == 0) else 1.0
			var ramp_sign := 1.0 if i < 2 else -1.0
			gx = ramp_sign * 16.5
			gz = side_s * 3.0
			facing = atan2(ramp_sign, 0.0)
		var gy := world_map.get_height(root.position.x + gx, root.position.z + gz) - root.position.y + 1.0
		_npc_queue.append({
			"root": root, "path": path, "pos": Vector3(gx, gy, gz),
			"wander": 0.0, "raca": raca, "guard": true, "facing": facing,
		})

func _process_npc_queue() -> void:
	if _npc_queue.is_empty():
		return
	var task: Dictionary = _npc_queue.pop_front()
	var root_ref = task["root"]
	if not is_instance_valid(root_ref):
		return
	var root: Node3D = root_ref
	var npc: CharacterBody3D = load(task["path"]).instantiate()
	npc.position = task["pos"]
	npc.set_script(load("res://world/npc/wanderer.gd"))
	npc.wander_radius = float(task["wander"])
	npc.race_id = task["raca"]
	npc.is_guard = bool(task.get("guard", false))
	npc.guard_facing = float(task.get("facing", 0.0))
	npc.role = task.get("role", &"citizen")
	npc.has_partner = bool(task.get("has_partner", false))
	npc.partner_pos = task.get("partner_pos", Vector3.ZERO)
	npc.look_yaw = float(task.get("look_yaw", 0.0))
	root.add_child(npc)
	# Equipa os guardas de portão com armas reais KayKit próprias de cada raça!
	if npc.is_guard:
		var skel := WorldPresets.find_skeleton(npc)
		if skel != null:
			WorldPresets.attach_weapon(skel, _race_guard_weapon(String(task["raca"])))

## Monstros vivos de combate na zona externa de cada território (fora da zona segura).
const BIOME_MONSTERS := {
	&"humano":     {"species": "Puglin", "name": "Puglin Saqueador", "variant": 1, "min_lv": 2,  "max_lv": 4,  "xp": 30},
	&"orc":        {"species": "Puglin", "name": "Puglin do Pântano", "variant": 2, "min_lv": 5,  "max_lv": 8,  "xp": 45},
	&"elfo":       {"species": "Imp",    "name": "Diabrete Silvestre", "variant": 2, "min_lv": 8,  "max_lv": 12, "xp": 60},
	&"anao":       {"species": "Puglin", "name": "Puglin da Serra", "variant": 3, "min_lv": 12, "max_lv": 16, "xp": 75},
	&"sombrio":    {"species": "Imp",    "name": "Diabrete do Véu", "variant": 1, "min_lv": 16, "max_lv": 20, "xp": 95},
	&"draconiano": {"species": "Imp",    "name": "Diabrete de Magma", "variant": 3, "min_lv": 20, "max_lv": 25, "xp": 120},
}

func _spawn_monsters(root: Node3D, def: Dictionary, rng: RandomNumberGenerator, radius: float) -> void:
	var raca: StringName = StringName(def["raca"])
	var info: Dictionary = BIOME_MONSTERS.get(raca, BIOME_MONSTERS[&"humano"])
	var species: String = String(info["species"])
	var path := BESTIARY + species + ".glb"
	if not AssetLoader.exists(path):
		return
	var tipo_str := String(def["tipo"])
	var total := 5 if tipo_str == "capital" else (4 if tipo_str == "cidade" else (3 if tipo_str == "vila" else 2))
	for i in total:
		var a := TAU * float(i) / float(total) + rng.randf_range(-0.35, 0.35)
		# Patrulhas ficam do lado de fora da cidade (1,22× a 1,55× do raio).
		var r := radius * rng.randf_range(1.22, 1.55)
		var nx := cos(a) * r
		var nz := sin(a) * r
		var wx := root.position.x + nx
		var wz := root.position.z + nz
		var gh := world_map.get_height(wx, wz)
		if gh < 2.2:
			continue
		var lv := rng.randi_range(int(info["min_lv"]), int(info["max_lv"]))
		var m := WorldMonsterScript.new()
		m.position = Vector3(nx, gh - root.position.y + 0.3, nz)
		m.setup_monster(species, String(info["name"]), int(info["variant"]), lv, world_map, int(info["xp"]))
		root.add_child(m)

func _despawn(id: String) -> void:
	var node: Node3D = _active.get(id)
	if node:
		node.queue_free()
	_active.erase(id)

# --- Qualidade gráfica -------------------------------------------------------

## Liga/desliga sombras das cidades ativas. 2 = referência (restaura o original),
## 3-4 = força sombras (Alto/Ultra), 0 = desliga (modo desempenho).
func apply_shadow_quality(quality: int) -> void:
	if quality == _shadow_quality:
		return
	_shadow_quality = quality
	for id in _active:
		_apply_shadow_to_node(_active[id], quality)
	if quality == 2:
		_shadow_overrides.clear()

func _apply_shadow_to_node(node: Node, quality: int) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			var geo := child as GeometryInstance3D
			var id := geo.get_instance_id()
			if quality >= 3:
				if not _shadow_overrides.has(id):
					_shadow_overrides[id] = geo.cast_shadow
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			elif quality <= 0:
				if not _shadow_overrides.has(id):
					_shadow_overrides[id] = geo.cast_shadow
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif _shadow_overrides.has(id):
				geo.cast_shadow = _shadow_overrides[id]
				_shadow_overrides.erase(id)
		_apply_shadow_to_node(child, quality)

func active_count() -> int:
	return _active.size()
