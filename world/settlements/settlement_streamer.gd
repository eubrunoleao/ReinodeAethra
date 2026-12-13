class_name SettlementStreamer
extends Node3D
## Carrega cidades/vilarejos apenas quando o jogador se aproxima.
## Cada raça tem composição própria com o kit medieval e a natureza real,
## agrupada em MultiMesh (poucas draw calls), com colisões, NPCs e fauna.

var world_map: WorldMap
var target: Node3D
var load_radius := 700.0
var unload_radius := 900.0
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
		"root": root, "placements": [], "colliders": [], "rng": rng,
		"radius": float(def["raio"]), "capital": def["tipo"] == "capital",
		"raca": def["raca"], "style": String(def.get("kit", "medieval")),
	}
	match StringName(def["raca"]):
		&"humano": _compose_human(ctx)
		&"orc": _compose_orc(ctx)
		&"elfo": _compose_elf(ctx)
		&"anao": _compose_dwarf(ctx)
		&"draconiano": _compose_dragon(ctx)
		&"sombrio": _compose_shadow(ctx)
	# Tochas iluminando as entradas e o centro das capitais.
	if ctx["capital"]:
		var light_color := _race_light(ctx["raca"])
		for i in 4:
			var a := TAU * i / 4.0
			var torch_r := float(ctx["radius"]) * 0.88
			_torch(ctx, cos(a) * torch_r, sin(a) * torch_r, light_color)
		_torch(ctx, 0.0, -float(ctx["radius"]) * 0.5, light_color)
		if ctx["raca"] != &"humano":
			_market(ctx, 18.0)
	_batch(root, ctx["placements"])
	for c in ctx["colliders"]:
		_add_collider(root, c)
	_spawn_npcs(root, def, rng, 15.0 if def["tipo"] == "capital" else 8.0)
	_spawn_monsters(root, def, rng, float(def["raio"]))
	_active[def["id"]] = root
	if _shadow_quality != 2:
		_apply_shadow_to_node(root, _shadow_quality)
	print("AETHRA_SETTLE %s: %d colocacoes em %d ms" % [def["id"], (ctx["placements"] as Array).size(), Time.get_ticks_msec() - t_start])

# --- Auxiliares de composição -------------------------------------------------

func _ground(ctx: Dictionary, x: float, z: float) -> float:
	var root: Node3D = ctx["root"]
	return world_map.get_height(root.position.x + x, root.position.z + z) - root.position.y

## Função de altura do terreno em coordenadas locais, para as fábricas.
func _ground_fn(ctx: Dictionary) -> Callable:
	return func(x: float, z: float) -> float: return _ground(ctx, x, z)

func _house(ctx: Dictionary, x: float, z: float, facing: float, style: String, variant: int, lift := 0.0) -> AABB:
	var p := Vector3(x, _ground(ctx, x, z) + lift, z)
	var placements: Array = ctx["placements"]
	return HouseFactory.build_house(placements, p, facing, style, variant, ctx["colliders"])

## Prop com colisão coerente com o volume visível.
func _prop(ctx: Dictionary, piece: String, x: float, z: float, rot: float) -> void:
	var p := Vector3(x, _ground(ctx, x, z) + 0.2, z)
	HouseFactory.place(ctx["placements"], piece, p, rot)
	var m := HouseFactory.metrics(piece)
	var size: Vector3 = m["size"]
	ctx["colliders"].append({
		"tipo": "box", "pos": p + Vector3(0, size.y * 0.5, 0),
		"size": Vector3(maxf(size.x, 0.4), size.y, maxf(size.z, 0.4)), "rot": rot,
	})

func _stilt_house(ctx: Dictionary, x: float, z: float, facing: float, variant: int) -> void:
	var lift := 1.1
	var box := _house(ctx, x, z, facing, "rustico", variant, lift)
	var placements: Array = ctx["placements"]
	var g := _ground(ctx, x, z)
	var sup := HouseFactory.metrics("Prop_Support")
	var sup_h: float = (sup["size"] as Vector3).y
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(x, g, z) + Basis(Vector3.UP, facing) * Vector3(sx * box.size.x * 0.38, 0, sz * box.size.z * 0.38)
			HouseFactory.place(placements, "Prop_Support", Vector3(c.x, g + lift - sup_h * 0.5, c.z), facing)
	# Passarela de madeira até a praça.
	HouseFactory.place(placements, "Floor_WoodDark", Vector3(x * 0.6, g + lift * 0.6, z * 0.6), facing)

func _nature_ring(ctx: Dictionary, species: Array, count: int, r_min: float, r_max: float,
		s_min := 0.8, s_max := 1.4) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(r_min, r_max)
		var x := cos(a) * r
		var z := sin(a) * r
		var sp: String = String(species[rng.randi() % species.size()])
		var path := NATURE + sp + ".gltf"
		if not AssetLoader.exists(path):
			path = NATURE_ULT + sp + ".gltf"
		var s := rng.randf_range(s_min, s_max)
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, path, Vector3(x, g, z), rng.randf() * TAU, s)
		_add_flora_collider(ctx, sp, x, z, g, s)
## Árvores e rochas do assentamento são sólidas; arbustos e flores não.
func _add_flora_collider(ctx: Dictionary, species: String, x: float, z: float, g: float, s: float) -> void:
	var radius := 0.0
	var height := 0.0
	if species.begins_with("Rock"):
		radius = 0.9 * s
		height = 1.6 * s
	elif species.begins_with("CommonTree") or species.begins_with("Pine") \
			or species.begins_with("TwistedTree") or species.begins_with("DeadTree") \
			or species.begins_with("MapleTree") or species.begins_with("BirchTree") \
			or species.begins_with("NormalTree"):
		radius = 0.5 * s
		height = 4.5 * s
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
	light.position = Vector3(0, 7, 0)
	light.shadow_enabled = false
	ctx["root"].add_child(light)

func _race_light(raca: StringName) -> Color:
	match raca:
		&"elfo": return Color(0.5, 0.95, 0.8)
		&"anao": return Color(1.0, 0.72, 0.35)
		&"orc": return Color(0.6, 0.85, 0.4)
		&"draconiano": return Color(1.0, 0.5, 0.2)
		&"sombrio": return Color(0.65, 0.35, 1.0)
		_: return Color(1.0, 0.9, 0.7)

## Tocha: mastro de madeira, orbe luminoso e luz colorida.
func _torch(ctx: Dictionary, x: float, z: float, color: Color) -> void:
	var g := _ground(ctx, x, z)
	HouseFactory.place(ctx["placements"], "Prop_Support", Vector3(x, g, z), 0.0)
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
	orb.position = Vector3(x, g + 2.2, z)
	ctx["root"].add_child(orb)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.3
	light.omni_range = 15.0
	light.shadow_enabled = false
	light.position = Vector3(x, g + 2.4, z)
	ctx["root"].add_child(light)

## Mercado circular de bancas e carroças ao redor da praça.
func _market(ctx: Dictionary, ring: float) -> void:
	for i in 10:
		var a := TAU * i / 10.0 + 0.3
		var x := cos(a) * ring
		var z := sin(a) * ring
		var pieces := ["Prop_Crate", "Prop_Wagon", "Prop_Crate"]
		_prop(ctx, pieces[i % pieces.size()], x, z, a)

## Passarela de madeira assentada no terreno (sem flutuar).
func _boardwalk(ctx: Dictionary, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var steps := int(length / 2.0)
	var rot := atan2(b.x - a.x, b.z - a.z)
	for i in steps:
		var t := (i + 0.5) / steps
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
	HouseFactory.build_plaza(placements, Vector3(0, 0, 0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	if capital:
		# Muralha monumental (3 fiadas, espessa) com 4 portões cardeais.
		HouseFactory.build_city_wall(placements, Vector3.ZERO, radius, [0, 1, 2, 3],
			"medieval", ctx["colliders"], 4, _ground_fn(ctx), 3, PI * 0.25)
		_magic_circle(ctx, plaza_r * 0.55)
	# Ruas principais em tijolo, ligando os quatro portões à praça.
	var road_tiles := int(radius / 2.0)
	for i in range(-road_tiles, road_tiles):
		var x := i * 2.0
		for off in [-1.0, 1.0]:
			HouseFactory.place(placements, "Floor_RedBrick", Vector3(x, _ground(ctx, x, off) + 0.02, off), 0.0)
			HouseFactory.place(placements, "Floor_RedBrick", Vector3(off, _ground(ctx, off, x) + 0.02, x), 0.0)
	# Estradas externas saindo de cada portão.
	for d in 4:
		var a := TAU * d / 4.0
		var u := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-u.z, 0, u.x)
		for m in range(0, 20, 2):
			var dist := radius + float(m)
			for off in [-1.0, 1.0]:
				var rp: Vector3 = u * dist + side * float(off)
				HouseFactory.place(placements, "Floor_RedBrick",
					Vector3(rp.x, _ground(ctx, rp.x, rp.z) + 0.02, rp.z), 0.0)
	# Casas em dois anéis, portas voltadas para as ruas.
	var count := 18 if capital else 8
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.12, 0.12)
		var ring := 0.0 if i % 2 == 0 else 0.18
		var r := rng.randf_range(plaza_r + 9.0 + radius * ring, plaza_r + 16.0 + radius * ring)
		r = minf(r, radius * 0.82)
		_house(ctx, cos(a) * r, sin(a) * r, atan2(-cos(a), -sin(a)), "medieval", rng.randi() % 6)
	# Mercado no entorno da praça.
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var mp := Vector3(cos(a), 0, sin(a)) * (plaza_r + 3.5)
		_prop(ctx, "Prop_Crate" if i % 2 == 0 else "Prop_Wagon", mp.x, mp.z, a)
	# Campos cercados na periferia.
	for i in 3:
		var a := rng.randf() * TAU
		var r := radius * 0.9
		var c := Vector3(cos(a) * r, _ground(ctx, cos(a) * r, sin(a) * r), sin(a) * r)
		HouseFactory.build_fence(placements, c, c + Vector3(12, 0, 0), ctx["colliders"])
		HouseFactory.build_fence(placements, c, c + Vector3(0, 0, 12), ctx["colliders"])
		_prop(ctx, "Prop_Wagon" if i % 2 == 0 else "Prop_Crate", c.x + 3.0, c.z + 3.0, a)
	_nature_ring(ctx, ["CommonTree_1", "CommonTree_2", "Bush_Common", "Flower_3_Group"], 14 if capital else 7, plaza_r + 2.0, radius * 0.85)

## Selo arcano permanente no centro da praça (pack de efeitos).
func _magic_circle(ctx: Dictionary, radius: float) -> void:
	var path := "res://addons/pd_arcane_vfx/effects/Magic_Circle.tscn"
	if not ResourceLoader.exists(path):
		return
	var circle: Node3D = load(path).instantiate()
	circle.position = Vector3(0, 0.12, 0)
	circle.scale = Vector3(radius * 0.5, 1.0, radius * 0.5)
	ctx["root"].add_child(circle)

## Orcs: vilarejos simples no pântano, casas sobre estacas e passarelas.
func _compose_orc(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 9.0 if capital else 6.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	# Pátio de terra batida.
	for ix in range(-int(plaza_r), int(plaza_r), 2):
		for iz in range(-int(plaza_r), int(plaza_r), 2):
			if Vector2(ix, iz).length() < plaza_r:
				HouseFactory.place(placements, "Floor_WoodDark", Vector3(ix * 1.0, _ground(ctx, ix, iz) + 0.02, iz * 1.0), 0.0)
	# Fogueira central e totem.
	HouseFactory.place(placements, "Prop_Chimney", Vector3(0, _ground(ctx, 0, 0) + 1.2, 0), 0.0)
	var count := 7 if capital else 4
	var huts: Array[Vector3] = []
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(plaza_r + 5.0, radius * 0.7)
		var hx := cos(a) * r
		var hz := sin(a) * r
		_stilt_house(ctx, hx, hz, atan2(-hx, -hz), rng.randi() % 4)
		huts.append(Vector3(hx, 0, hz))
	# Passarelas de madeira ligando as palafitas ao centro.
	for hp in huts:
		_boardwalk(ctx, Vector3.ZERO, hp)
	_nature_ring(ctx, ["TwistedTree_1", "TwistedTree_4", "Bush_Common", "Mushroom_Common", "Fern_1"], 16 if capital else 8, plaza_r + 1.0, radius * 0.9, 0.9, 1.5)

## Elfos: floresta sagrada com árvores gigantes e construções integradas.
func _compose_elf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 13.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	# Clareira: círculo de pedra e flores.
	var seg := 24
	for i in seg:
		var a := TAU * i / seg
		HouseFactory.place_nature(placements, NATURE + "RockPath_Round_Wide.gltf",
			Vector3(cos(a) * plaza_r, _ground(ctx, cos(a) * plaza_r, sin(a) * plaza_r) + 0.02, sin(a) * plaza_r), -a)
	# Árvores gigantes: o traço do bioma.
	var species := ["CommonTree_3", "CommonTree_5", "CommonTree_2"]
	for i in (7 if capital else 4):
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r + 4.0, radius * 0.65)
		var x := cos(a) * r
		var z := sin(a) * r
		var sp: String = species[rng.randi() % species.size()]
		var s := rng.randf_range(2.8, 4.2)
		var g := _ground(ctx, x, z)
		HouseFactory.place_nature(placements, NATURE + sp + ".gltf",
			Vector3(x, g, z), rng.randf() * TAU, s)
		_add_flora_collider(ctx, sp, x, z, g, s)
	var count := 8 if capital else 5
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(plaza_r + 6.0, radius * 0.72)
		_house(ctx, cos(a) * r, sin(a) * r, atan2(-cos(a), -sin(a)), "elfico", rng.randi() % 6)
	_nature_ring(ctx, ["Fern_1", "Flower_4_Group", "Bush_Common_Flowers", "Mushroom_Common"], 18 if capital else 9, plaza_r + 1.0, radius * 0.9, 0.9, 1.5)
	_add_light(ctx, Color(0.5, 0.95, 0.8), 1.0)

## Anões: fortaleza de pedra escavada na montanha.
func _compose_dwarf(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 12.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0, 0, 0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	# A fortaleza é sempre murada.
	HouseFactory.build_city_wall(placements, Vector3.ZERO, radius * (0.8 if capital else 0.65), [0] if capital else [], "medieval", ctx["colliders"], 8, _ground_fn(ctx))
	var count := 10 if capital else 5
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(plaza_r + 6.0, radius * 0.55)
		_house(ctx, cos(a) * r, sin(a) * r, atan2(-cos(a), -sin(a)), "medieval", rng.randi() % 6)
	# Forja e pedras.
	for i in 4:
		var a := rng.randf() * TAU
		var r := rng.randf_range(plaza_r, radius * 0.6)
		var x := cos(a) * r
		var z := sin(a) * r
		HouseFactory.place(placements, "Prop_Brick1", Vector3(x, _ground(ctx, x, z) + 0.3, z), a)
	_nature_ring(ctx, ["Pine_1", "Pine_3", "Rock_Medium_2", "Rock_Medium_3"], 14 if capital else 7, plaza_r + 2.0, radius * 0.8, 1.0, 1.7)
	_add_light(ctx, Color(1.0, 0.7, 0.3), 1.2)

## Dracônicos: vilarejos de pedra aos pés do vulcão.
func _compose_dragon(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 12.0 if capital else 7.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	HouseFactory.build_plaza(placements, Vector3(0, 0, 0), plaza_r, ctx["colliders"], _ground_fn(ctx))
	var count := 8 if capital else 4
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(plaza_r + 7.0, radius * 0.7)
		_house(ctx, cos(a) * r, sin(a) * r, atan2(-cos(a), -sin(a)), "medieval", rng.randi() % 6)
	_nature_ring(ctx, ["DeadTree_1", "DeadTree_3", "Rock_Medium_1", "Rock_Medium_3", "Grass_Wispy_Short"], 16 if capital else 8, plaza_r + 1.0, radius * 0.9, 0.8, 1.6)
	_add_light(ctx, Color(1.0, 0.45, 0.15), 1.4)

## Sombrios: floresta roxa e morta, ruínas e luz violeta.
func _compose_shadow(ctx: Dictionary) -> void:
	var capital: bool = ctx["capital"]
	var radius: float = ctx["radius"]
	var plaza_r := 11.0 if capital else 6.0
	var rng: RandomNumberGenerator = ctx["rng"]
	var placements: Array = ctx["placements"]
	var seg := 20
	for i in seg:
		var a := TAU * i / seg
		HouseFactory.place_nature(placements, NATURE + "RockPath_Square_Thin.gltf",
			Vector3(cos(a) * plaza_r, _ground(ctx, cos(a) * plaza_r, sin(a) * plaza_r) + 0.02, sin(a) * plaza_r), -a)
	if capital:
		# Muralha em ruínas (apenas trechos).
		HouseFactory.build_city_wall(placements, Vector3.ZERO, radius * 0.8, [], "sombrio", ctx["colliders"], 8, _ground_fn(ctx))
	var count := 8 if capital else 4
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(plaza_r + 5.0, radius * 0.72)
		_house(ctx, cos(a) * r, sin(a) * r, atan2(-cos(a), -sin(a)), "sombrio", rng.randi() % 6)
	_nature_ring(ctx, ["TwistedTree_2", "TwistedTree_5", "DeadTree_2", "DeadTree_4", "Mushroom_Common", "Plant_1"], 20 if capital else 10, plaza_r + 1.0, radius * 0.92, 1.0, 1.7)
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
		var r := rng.randf_range(2.0, plaza_r * 0.9)
		var nx := cos(a) * r
		var nz := sin(a) * r
		var y := world_map.get_height(root.position.x + nx, root.position.z + nz) - root.position.y + 2.5
		# Instanciação cara (esqueleto + bibliotecas de animação): feita em
		# fila, um NPC por frame, para não travar o streaming do terreno.
		_npc_queue.append({"root": root, "path": path, "pos": Vector3(nx, y, nz),
			"wander": 8.0, "raca": raca})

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
	npc.wander_radius = task["wander"]
	npc.race_id = task["raca"]
	root.add_child(npc)

func _spawn_monsters(root: Node3D, def: Dictionary, rng: RandomNumberGenerator, radius: float) -> void:
	var raca: StringName = def["raca"]
	if raca != &"sombrio" and raca != &"draconiano":
		return
	var monster := "Imp" if raca == &"sombrio" else "Puglin"
	var path := BESTIARY + monster + ".glb"
	if not AssetLoader.exists(path):
		return
	for i in 2:
		var scene := AssetLoader.load_scene(path)
		if scene == null:
			continue
		var node: Node3D = scene.instantiate()
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(0.6, 0.95)
		var nx := cos(a) * r
		var nz := sin(a) * r
		node.position = Vector3(nx, world_map.get_height(root.position.x + nx, root.position.z + nz) - root.position.y + 0.2, nz)
		root.add_child(node)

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
