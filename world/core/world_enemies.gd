class_name WorldEnemyStreamer
extends Node3D
## Espalha patrulhas e grupos de inimigos por todo o continente (70 km²) em
## células determinísticas de 260 m, mantendo ativos apenas os grupos ao redor
## do jogador (otimizado: máx. 6 grupos simultâneos, ~15-22 inimigos próximos).

const WorldMonsterScript := preload("res://world/npc/world_monster.gd")

const CELL_SIZE := 260.0
const LOAD_RADIUS := 270.0
const UNLOAD_RADIUS := 350.0
const MAX_ACTIVE_PACKS := 6

var world_map: WorldMap
var target: Node3D
var _active: Dictionary = {}   # Vector2i -> Node3D
var _timer := 0.0

## Arquétipos de inimigos por bioma (usando Imp e Puglin com as 3 variantes de textura).
const BIOME_PACKS := {
	&"humano": [
		{"species": "Puglin", "name": "Puglin Batedor", "variant": 1, "min_lv": 1, "max_lv": 4, "scale": 1.0, "xp": 28},
		{"species": "Puglin", "name": "Puglin Saqueador", "variant": 2, "min_lv": 3, "max_lv": 6, "scale": 1.15, "xp": 38},
		{"species": "Imp",    "name": "Diabrete Ladrão", "variant": 1, "min_lv": 2, "max_lv": 5, "scale": 0.92, "xp": 34},
	],
	&"orc": [
		{"species": "Puglin", "name": "Puglin do Brejo", "variant": 2, "min_lv": 5, "max_lv": 8, "scale": 1.08, "xp": 46},
		{"species": "Puglin", "name": "Bruto do Pântano", "variant": 2, "min_lv": 7, "max_lv": 10, "scale": 1.32, "xp": 62},
		{"species": "Imp",    "name": "Diabrete Venenoso", "variant": 2, "min_lv": 6, "max_lv": 9, "scale": 1.0, "xp": 52},
	],
	&"elfo": [
		{"species": "Imp",    "name": "Diabrete Silvestre", "variant": 2, "min_lv": 8, "max_lv": 12, "scale": 1.02, "xp": 60},
		{"species": "Imp",    "name": "Espírito Corrompido", "variant": 1, "min_lv": 10, "max_lv": 14, "scale": 1.18, "xp": 74},
		{"species": "Puglin", "name": "Puglin Caçador", "variant": 1, "min_lv": 9, "max_lv": 13, "scale": 1.05, "xp": 64},
	],
	&"anao": [
		{"species": "Puglin", "name": "Puglin das Pedras", "variant": 3, "min_lv": 12, "max_lv": 16, "scale": 1.12, "xp": 78},
		{"species": "Puglin", "name": "Bruto de Granito", "variant": 3, "min_lv": 15, "max_lv": 18, "scale": 1.38, "xp": 98},
		{"species": "Imp",    "name": "Diabrete da Mina", "variant": 3, "min_lv": 13, "max_lv": 17, "scale": 1.05, "xp": 84},
	],
	&"sombrio": [
		{"species": "Imp",    "name": "Diabrete do Véu", "variant": 1, "min_lv": 16, "max_lv": 20, "scale": 1.08, "xp": 96},
		{"species": "Imp",    "name": "Espectro Sombrio", "variant": 1, "min_lv": 19, "max_lv": 23, "scale": 1.32, "xp": 120},
		{"species": "Puglin", "name": "Puglin Corrompido", "variant": 3, "min_lv": 17, "max_lv": 21, "scale": 1.15, "xp": 102},
	],
	&"draconiano": [
		{"species": "Imp",    "name": "Diabrete de Magma", "variant": 3, "min_lv": 20, "max_lv": 25, "scale": 1.12, "xp": 122},
		{"species": "Puglin", "name": "Puglin de Cinzas", "variant": 3, "min_lv": 22, "max_lv": 26, "scale": 1.25, "xp": 134},
		{"species": "Imp",    "name": "Arauto Vulcânico", "variant": 3, "min_lv": 24, "max_lv": 28, "scale": 1.42, "xp": 155},
	],
}

func setup(p_map: WorldMap, p_target: Node3D) -> void:
	world_map = p_map
	target = p_target

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return
	_timer += delta
	if _timer < 0.55:
		return
	_timer = 0.0

	var tp := target.global_position
	var c_center := Vector2i(floori(tp.x / CELL_SIZE), floori(tp.z / CELL_SIZE))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cell := c_center + Vector2i(dx, dz)
			if _active.has(cell):
				continue
			var spawn_pos := _cell_spawn_pos(cell)
			if spawn_pos == Vector2.INF:
				continue
			if Vector2(tp.x, tp.z).distance_to(spawn_pos) <= LOAD_RADIUS:
				_spawn_pack(cell, spawn_pos)

	var to_unload: Array[Vector2i] = []
	for cell in _active:
		var node: Node3D = _active[cell]
		if not is_instance_valid(node):
			to_unload.append(cell)
			continue
		var d := Vector2(tp.x - node.global_position.x, tp.z - node.global_position.z).length()
		if d > UNLOAD_RADIUS:
			to_unload.append(cell)
	for cell in to_unload:
		_despawn_pack(cell)
	_trim_packs(Vector2(tp.x, tp.z))

func _cell_spawn_pos(cell: Vector2i) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, world_map.config.world_seed + 901))
	# ~82% das células válidas têm um grupo selvagem, variando a posição dentro da célula.
	if rng.randf() > 0.82:
		return Vector2.INF
	var wx := (float(cell.x) + rng.randf_range(0.18, 0.82)) * CELL_SIZE
	var wz := (float(cell.y) + rng.randf_range(0.18, 0.82)) * CELL_SIZE
	if absf(wx) > world_map.config.world_width * 0.48 or absf(wz) > world_map.config.world_depth * 0.48:
		return Vector2.INF
	if world_map.is_in_settlement(wx, wz) or world_map.is_on_road(wx, wz, 5.0):
		return Vector2.INF
	var gh := world_map.get_height(wx, wz)
	if gh < 3.0 or gh > 220.0:
		return Vector2.INF
	if world_map.get_water_level(wx, wz) != -INF or world_map.get_magma_level(wx, wz) != -INF:
		return Vector2.INF
	# Evita encostas quase verticais.
	var hx := world_map.get_height_fast(wx + 5.0, wz) - world_map.get_height_fast(wx - 5.0, wz)
	var hz := world_map.get_height_fast(wx, wz + 5.0) - world_map.get_height_fast(wx, wz - 5.0)
	if sqrt(hx * hx + hz * hz) / 10.0 > 0.62:
		return Vector2.INF
	return Vector2(wx, wz)

func _spawn_pack(cell: Vector2i, center2: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, world_map.config.world_seed + 1337))
	var biome := world_map.get_biome_id(center2.x, center2.y)
	var pool: Array = BIOME_PACKS.get(biome, BIOME_PACKS[&"humano"])
	var gh := world_map.get_height(center2.x, center2.y)

	var root := Node3D.new()
	root.name = "Pack_%d_%d" % [cell.x, cell.y]
	root.position = Vector3(center2.x, gh, center2.y)
	add_child(root)

	var pack_size := rng.randi_range(2, 4)
	var has_leader := rng.randf() < 0.25
	for i in pack_size:
		var arch: Dictionary = pool[rng.randi() % pool.size()]
		var a := TAU * float(i) / float(pack_size) + rng.randf_range(-0.4, 0.4)
		var r := rng.randf_range(2.5, 9.0)
		var mx := cos(a) * r
		var mz := sin(a) * r
		var wx := center2.x + mx
		var wz := center2.y + mz
		var mh := world_map.get_height(wx, wz)
		if mh < 2.5:
			continue
		var is_leader := (has_leader and i == 0)
		var lv := rng.randi_range(int(arch["min_lv"]), int(arch["max_lv"])) + (2 if is_leader else 0)
		var sc: float = float(arch["scale"]) * (1.28 if is_leader else rng.randf_range(0.92, 1.08))
		var mname: String = ("Líder " + String(arch["name"])) if is_leader else String(arch["name"])
		var xp := int(arch["xp"]) + (30 if is_leader else 0)
		var m := WorldMonsterScript.new()
		m.position = Vector3(mx, mh - gh + 0.3, mz)
		m.setup_monster(String(arch["species"]), mname, int(arch["variant"]), lv, world_map, xp, sc)
		root.add_child(m)

	_active[cell] = root

func _despawn_pack(cell: Vector2i) -> void:
	var node: Node3D = _active.get(cell)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_active.erase(cell)

func _trim_packs(tp: Vector2) -> void:
	while _active.size() > MAX_ACTIVE_PACKS:
		var far_cell := Vector2i.ZERO
		var far_d := -1.0
		for cell in _active:
			var n: Node3D = _active[cell]
			var d := Vector2(n.global_position.x, n.global_position.z).distance_to(tp)
			if d > far_d:
				far_d = d
				far_cell = cell
		if far_d < 0.0:
			break
		_despawn_pack(far_cell)
