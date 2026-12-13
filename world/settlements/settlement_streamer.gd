class_name SettlementStreamer
extends Node3D
## Carrega cidades/vilarejos apenas quando o jogador se aproxima.
## Cada raça tem composição própria com o kit medieval e a natureza real,
## agrupada em MultiMesh (poucas draw calls), com colisões, NPCs e fauna.

var world_map: WorldMap
var target: Node3D
## Mantido abaixo do raio de colisão do terreno (420 m) para NPCs nunca caírem no vazio.
var load_radius := 400.0
var unload_radius := 520.0
var max_active := 2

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
		"rng": rng,
		"radius": float(def["raio"]),
		"capital": def["tipo"] == "capital",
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
	# Tochas iluminando as entradas internas e o entorno da praça nas capitais.
	if ctx["capital"]:
		var light_color := _race_light(ctx["raca"])
		var rad: float = float(ctx["radius"])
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
			_torch(ctx, 4.5, -16.5, light_color)
		else:
			var torch_r := rad * 0.68
			for i in 4:
				var a := TAU * float(i) / 4.0 + 0.35
				var tx := cos(a) * torch_r
				var tz := sin(a) * torch_r
				if _is_clear(ctx, tx, tz, 1.2):
					_torch(ctx, tx, tz, light_color)
			_torch(ctx, 0.0, -14.0, light_color)
			_market(ctx, 18.0)
	_batch(root, ctx["placements"])
	for c in ctx["colliders"]:
		_add_collider(root, c)
	_spawn_npcs(root, def, rng, 15.0 if def["tipo"] == "capital" else 8.0)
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

## Tenta posicionar uma casa em um anel sem sobrepor praça, ruas ou outras casas.
func _try_place_house(ctx: Dictionary, base_angle: float, r_min: float, r_max: float,
		style: String, variant: int, avoid_cross_roads: bool = false,
		stilt: bool = false, out_pos: Array = []) -> bool:
	var rng: RandomNumberGenerator = ctx["rng"]
	var fp := HouseFactory.house_footprint(variant)
	# Raio de folga cobre a diagonal da casa (fp * 0.71) + passagem entre vizinhos.
	var clearance := fp * 0.72 + 1.4
	for attempt in 18:
		var spread := 0.14 if attempt == 0 else 0.35 + float(attempt) * 0.08
		var a := base_angle + rng.randf_range(-spread, spread)
		var r := rng.randf_range(r_min, maxf(r_max, r_min + 0.5))
		var hx := cos(a) * r
		var hz := sin(a) * r
		if not _is_clear(ctx, hx, hz, clearance, avoid_cross_roads):
			continue
		var facing := atan2(-hx, -hz)
		if stilt:
			_stilt_house(ctx, hx, hz, facing, variant)
		else:
			_house(ctx, hx, hz, facing, style, variant)
		_reserve(ctx, hx, hz, clearance)
		out_pos.append(Vector3(hx, 0.0, hz))
		return true
	return false

func _house(ctx: Dictionary, x: float, z: float, facing: float, style: String, variant: int, lift := 0.0) -> AABB:
	var p := Vector3(x, _ground(ctx, x, z) + lift, z)
	var placements: Array = ctx["placements"]
	return HouseFactory.build_house(placements, p, facing, style, variant, ctx["colliders"], _ground_fn(ctx), lift)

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
	var n := 2 + (variant % 2)
	var half := float(n) * HouseFactory.WALL_W * 0.5
	var g_max := _ground(ctx, x, z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cp := Vector3(x, 0.0, z) + basis * Vector3(sx * half, 0.0, sz * half)
			g_max = maxf(g_max, _ground(ctx, cp.x, cp.z))
	var floor_y := g_max + lift
	# Postes verticais (Corner_ExteriorWide_Wood, 3 m de altura) descendo do piso ao solo.
	var post_offs: Array[Vector2] = [
		Vector2(-half + 0.25, -half + 0.25),
		Vector2(half - 0.25, -half + 0.25),
		Vector2(-half + 0.25, half - 0.25),
		Vector2(half - 0.25, half - 0.25),
	]
	if n >= 3:
		post_offs.append(Vector2(0.0, 0.0))
	for po in post_offs:
		var wp := Vector3(x, floor_y - 2.95, z) + basis * Vector3(po.x, 0.0, po.y)
		HouseFactory.place(placements, "Corner_ExteriorWide_Wood", wp, facing)
	# Escada de madeira (y = -0.20..+1.00) alinhada exatamente à porta da palafita.
	var door_ix := n >> 1
	var door_cx := -half + HouseFactory.WALL_W * (float(door_ix) + 0.5)
	var stair_p := Vector3(x, g_max, z) + basis * Vector3(door_cx, 0.0, half + 1.0)
	HouseFactory.place(placements, "Stairs_Exterior_Straight", stair_p, facing)
	# Degraus de colisão para subir suavemente até o piso elevado.
	ctx["colliders"].append({
		"tipo": "box",
		"pos": Vector3(x, g_max + 0.25, z) + basis * Vector3(door_cx, 0.0, half + 1.45),
		"size": Vector3(1.9, 0.5, 1.0),
		"rot": facing,
	})
	ctx["colliders"].append({
		"tipo": "box",
		"pos": Vector3(x, g_max + 0.50, z) + basis * Vector3(door_cx, 0.0, half + 0.55),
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
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, path, Vector3(x, g, z), rng.randf() * TAU, s)
		_add_flora_collider(ctx, sp, x, z, g, s)
		if is_solid:
			_reserve(ctx, x, z, 2.4)
		placed += 1

## Árvores e rochas do assentamento são sólidas; arbustos e flores não.
func _add_flora_collider(ctx: Dictionary, species: String, x: float, z: float, g: float, s: float) -> void:
	var radius := 0.0
	var height := 0.0
	if species.begins_with("Rock"):
		radius = 0.85 * s
		height = 1.6 * s
	elif species.begins_with("CommonTree") or species.begins_with("Pine") \
			or species.begins_with("TwistedTree") or species.begins_with("DeadTree") \
			or species.begins_with("MapleTree") or species.begins_with("BirchTree") \
			or species.begins_with("NormalTree"):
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

## Humanos: planície urbanizada medieval, ruas, praça, fazendas e muralha.
func _compose_human(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 15.0 if capital else 8.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Na capital a muralha é um quadrado rotacionado 45°: o apótema é o limite real.
	var apothem := radius * cos(PI * 0.25) if capital else radius
	if capital:
		HouseFactory.build_city_wall(placements, Vector3.ZERO, radius, [0, 1, 2, 3],
			"medieval", ctx["colliders"], 4, _ground_fn(ctx), 3, PI * 0.25)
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
		for m in range(2, 22, 2):
			var dist := apothem + float(m)
			for off in [-1.0, 1.0]:
				var rp: Vector3 = u * dist + side * float(off)
				HouseFactory.place(placements, "Floor_RedBrick",
					Vector3(rp.x, _ground(ctx, rp.x, rp.z) + 0.04, rp.z), 0.0)

	# Casas em dois anéis dentro da muralha, respeitando ruas cardeais e sem sobreposição.
	var count := 16 if capital else 8
	var max_house_r := (apothem - 9.0) if capital else (radius * 0.78)
	for i in count:
		var base_a := TAU * (float(i) + 0.5) / float(count)
		var ring_band := 0.0 if i % 2 == 0 else 12.0
		var r_lo := minf(plaza_r + 8.0 + ring_band, max_house_r - 4.0)
		var r_hi := minf(plaza_r + 15.0 + ring_band, max_house_r)
		_try_place_house(ctx, base_a, r_lo, r_hi, "medieval", rng.randi() % 6, true)

	# Mercado ao redor da praça fora das ruas principais.
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		var mx := cos(a) * (plaza_r + 3.5)
		var mz := sin(a) * (plaza_r + 3.5)
		if _is_clear(ctx, mx, mz, 2.2, true):
			_prop(ctx, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon", mx, mz, a)

	# Campos cercados na periferia externa (fora das muralhas e das estradas).
	for i in 3:
		var a := PI * 0.25 + float(i) * (PI * 0.5) + rng.randf_range(-0.18, 0.18)
		var r := (apothem + 14.0) if capital else (radius * 0.88)
		var cx := cos(a) * r
		var cz := sin(a) * r
		var c := Vector3(cx, _ground(ctx, cx, cz), cz)
		HouseFactory.build_fence(placements, c, c + Vector3(12.0, 0.0, 0.0), ctx["colliders"], _ground_fn(ctx))
		HouseFactory.build_fence(placements, c, c + Vector3(0.0, 0.0, 12.0), ctx["colliders"], _ground_fn(ctx))
		_prop(ctx, "Prop_Wagon" if i % 2 == 0 else "Prop_Crate", cx + 4.0, cz + 4.0, a)

	_nature_ring(ctx, ["CommonTree_1", "CommonTree_2", "Bush_Common", "Flower_3_Group"],
		14 if capital else 7, plaza_r + 3.0, max_house_r, 0.8, 1.3, true)

## Selo arcano permanente no centro da praça (pack de efeitos).
func _magic_circle(ctx: Dictionary, radius: float) -> void:
	var path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if not ResourceLoader.exists(path):
		return
	var circle: Node3D = load(path).instantiate()
	circle.position = Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.12, 0.0)
	circle.scale = Vector3(radius * 0.45, 1.0, radius * 0.45)
	ctx["root"].add_child(circle)

## Orcs: vilarejos no pântano, casas sobre estacas verticais, escadas e passarelas.
func _compose_orc(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 9.0 if capital else 6.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	# Pátio central de tábuas de madeira.
	for ix in range(-int(plaza_r), int(plaza_r) + 1, 2):
		for iz in range(-int(plaza_r), int(plaza_r) + 1, 2):
			if Vector2(float(ix), float(iz)).length() <= plaza_r:
				HouseFactory.place(placements, "Floor_WoodDark",
					Vector3(float(ix), _ground(ctx, float(ix), float(iz)) + 0.04, float(iz)), 0.0)
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)
	# Totem/fogueira central apoiado sobre o pátio.
	HouseFactory.place_grounded(placements, "Prop_Chimney",
		Vector3(0.0, _ground(ctx, 0.0, 0.0) + 0.04, 0.0), 0.0)

	var count := 7 if capital else 4
	var huts: Array = []
	for i in count:
		var a := TAU * float(i) / float(count)
		var variant := rng.randi() % 4
		var placed_pos: Array = []
		if _try_place_house(ctx, a, plaza_r + 7.5, radius * 0.72, "rustico", variant, false, true, placed_pos):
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

	_nature_ring(ctx, ["TwistedTree_1", "TwistedTree_4", "Bush_Common", "Mushroom_Common", "Fern_1"],
		16 if capital else 8, plaza_r + 2.0, radius * 0.9, 0.9, 1.5)

## Elfos: floresta sagrada com árvores gigantes e construções integradas (sem sobreposição).
func _compose_elf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 13.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	# Clareira: círculo de pedras.
	var seg := 24
	for i in seg:
		var a := TAU * float(i) / float(seg)
		var rx := cos(a) * plaza_r
		var rz := sin(a) * plaza_r
		HouseFactory.place_nature(placements, NATURE + "RockPath_Round_Wide.gltf",
			Vector3(rx, _ground(ctx, rx, rz) + 0.04, rz), -a)
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Casas élficas primeiro, garantindo áreas limpas antes das árvores gigantes.
	var count := 8 if capital else 5
	for i in count:
		var a := TAU * float(i) / float(count)
		_try_place_house(ctx, a, plaza_r + 7.0, radius * 0.72, "elfico", rng.randi() % 6)

	# Árvores gigantes do bioma em espaços livres (nunca atravessando casas).
	var species := ["CommonTree_3", "CommonTree_5", "CommonTree_2"]
	var target_trees := 7 if capital else 4
	var placed_trees := 0
	for _attempt in target_trees * 8:
		if placed_trees >= target_trees:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 5.0, radius * 0.78)
		var x := cos(a) * r
		var z := sin(a) * r
		var s := rng.randf_range(3.4, 4.8)
		if not _is_clear(ctx, x, z, 5.0):
			continue
		var sp: String = species[rng.randi() % species.size()]
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, NATURE + sp + ".gltf",
			Vector3(x, g, z), rng.randf() * TAU, s)
		_add_flora_collider(ctx, sp, x, z, g, s)
		_reserve(ctx, x, z, 4.5)
		placed_trees += 1

	_nature_ring(ctx, ["Fern_1", "Flower_4_Group", "Bush_Common_Flowers", "Mushroom_Common"],
		18 if capital else 9, plaza_r + 1.5, radius * 0.9, 0.9, 1.5)
	_add_light(ctx, Color(0.5, 0.95, 0.8), 1.0)

## Anões: fortaleza de pedra murada com portão passável e casas internas organizadas.
func _compose_dwarf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 12.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	# Fortaleza murada (8 lados) com portões passáveis tanto na capital quanto na vila.
	var wall_r := radius * (0.85 if capital else 0.90)
	var wall_apothem := wall_r * cos(PI / 8.0)
	var gates: Array = [0, 4] if capital else [0]
	HouseFactory.build_city_wall(placements, Vector3.ZERO, wall_r, gates, "medieval",
		ctx["colliders"], 8, _ground_fn(ctx), 2)

	var count := 10 if capital else 4
	var max_house_r := wall_apothem - 8.0
	for i in count:
		var a := TAU * float(i) / float(count)
		_try_place_house(ctx, a, plaza_r + 6.5, max_house_r, "medieval", rng.randi() % 6)

	# Blocos de forja e caixas apoiados no solo.
	for i in 4:
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 2.0, maxf(max_house_r - 2.0, plaza_r + 3.0))
		var x := cos(a) * r
		var z := sin(a) * r
		if _is_clear(ctx, x, z, 1.5):
			_prop(ctx, "Prop_Crate", x, z, a)

	_nature_ring(ctx, ["Pine_1", "Pine_3", "Rock_Medium_2", "Rock_Medium_3"],
		14 if capital else 7, wall_r + 4.0, radius * 1.05, 1.0, 1.7)
	_add_light(ctx, Color(1.0, 0.7, 0.3), 1.2)

## Dracônicos: vilarejos de pedra aos pés do vulcão.
func _compose_dragon(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 12.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0.0, 0.0, 0.0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	_reserve(ctx, 0.0, 0.0, plaza_r + 1.5)

	var count := 8 if capital else 4
	for i in count:
		var a := TAU * float(i) / float(count)
		_try_place_house(ctx, a, plaza_r + 7.5, radius * 0.72, "medieval", rng.randi() % 6)

	_nature_ring(ctx, ["DeadTree_1", "DeadTree_3", "Rock_Medium_1", "Rock_Medium_3", "Grass_Wispy_Short"],
		16 if capital else 8, plaza_r + 2.0, radius * 0.9, 0.8, 1.6)
	_add_light(ctx, Color(1.0, 0.45, 0.15), 1.4)

## Sombrios: floresta morta, muralha sombria com portões e luz violeta.
func _compose_shadow(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 11.0 if capital else 6.0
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

	var max_house_r := radius * 0.72
	if capital:
		var wall_r := radius * 0.85
		HouseFactory.build_city_wall(placements, Vector3.ZERO, wall_r, [0, 4], "sombrio",
			ctx["colliders"], 8, _ground_fn(ctx), 2)
		max_house_r = wall_r * cos(PI / 8.0) - 8.0

	var count := 8 if capital else 4
	for i in count:
		var a := TAU * float(i) / float(count)
		_try_place_house(ctx, a, plaza_r + 6.5, max_house_r, "sombrio", rng.randi() % 6)

	_nature_ring(ctx, ["TwistedTree_2", "TwistedTree_5", "DeadTree_2", "DeadTree_4", "Mushroom_Common", "Plant_1"],
		20 if capital else 10, plaza_r + 2.0, radius * 0.95, 1.0, 1.7)
	_add_light(ctx, Color(0.65, 0.35, 1.0), 1.5)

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
		shape.rotation.y = c.get("rot", 0.0)
	shape.position = c["pos"]
	_collision_body.add_child(shape)

## Agrupa colocações em MultiMesh: 1 draw call por (peça, submalha).
func _batch(root: Node3D, placements: Array) -> void:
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
		mmi.visibility_range_end = 440.0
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
	if path.contains("/nature_"):
		var is_grass := path.get_file().begins_with("Grass")
		for part in parts:
			part["mesh"] = AssetLoader.sanitize_foliage_mesh(part["mesh"] as Mesh, is_grass)
	_parts_cache[path] = parts
	return parts

func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * node.transform
	if node is MeshInstance3D:
		parts.append({"mesh": node.mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)

func _spawn_npcs(root: Node3D, def: Dictionary, rng: RandomNumberGenerator, plaza_r: float) -> void:
	var raca: String = String(def["raca"])
	var total: int = int(def.get("npcs", 6))
	for i in total:
		var genero := "masculino" if rng.randf() < 0.5 else "feminino"
		var path := SettlementData.character_path(raca, genero)
		if not ResourceLoader.exists(path):
			continue
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.0, plaza_r * 0.9)
		var nx := cos(a) * r
		var nz := sin(a) * r
		var y := world_map.get_height(root.position.x + nx, root.position.z + nz) - root.position.y + 1.5
		# Instanciação cara (esqueleto + bibliotecas de animação): feita em
		# fila, um NPC por frame, para não travar o streaming do terreno.
		_npc_queue.append({"root": root, "path": path, "pos": Vector3(nx, y, nz),
			"wander": 8.0, "raca": raca, "guard": false, "facing": 0.0})

## Guardas posicionados nos acessos/portões das cidades (campo "guarda" do catálogo).
func _spawn_guards(root: Node3D, def: Dictionary, rng: RandomNumberGenerator) -> void:
	var count: int = int(def.get("guarda", 0))
	if count <= 0:
		return
	var raca: String = String(def["raca"])
	var rad: float = float(def["raio"])
	var is_human_cap := (StringName(def["raca"]) == &"humano" and String(def["tipo"]) == "capital")
	var post_r := (rad * cos(PI * 0.25) - 4.0) if is_human_cap else (rad * 0.60)
	for i in count:
		var genero := "masculino" if rng.randf() < 0.7 else "feminino"
		var path := SettlementData.character_path(raca, genero)
		if not ResourceLoader.exists(path):
			continue
		var a := TAU * float(i) / float(maxi(count, 1))
		var gx := cos(a) * post_r
		var gz := sin(a) * post_r
		if is_human_cap:
			# Flanqueia os 4 portões cardeais (3,2 m para o lado da rua).
			var gate_a := TAU * float(i % 4) / 4.0
			var side_sign := 1.0 if i < 4 else -1.0
			var fwd := Vector2(cos(gate_a), sin(gate_a))
			var side := Vector2(-fwd.y, fwd.x)
			var gp := fwd * post_r + side * (3.2 * side_sign)
			gx = gp.x
			gz = gp.y
			a = gate_a
		var gy := world_map.get_height(root.position.x + gx, root.position.z + gz) - root.position.y + 1.0
		_npc_queue.append({
			"root": root, "path": path, "pos": Vector3(gx, gy, gz),
			"wander": 0.0, "raca": raca, "guard": true, "facing": atan2(cos(a), sin(a)),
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
	root.add_child(npc)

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
	var total := 5 if String(def["tipo"]) == "capital" else 3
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
