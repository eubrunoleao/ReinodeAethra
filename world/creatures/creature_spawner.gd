extends Node3D
## Cria monstros ao redor do jogador conforme o território, com limite de
## quantidade e descarregamento por distância (sem pesar o mundo).

const MONSTER_SCRIPT := preload("res://world/creatures/monster.gd")
const HorseScript := preload("res://world/creatures/horse.gd")

var world_map: WorldMap
var target: Node3D
var max_monsters := 8
var spawn_radius_min := 26.0
var spawn_radius_max := 62.0
var despawn_radius := 130.0

var _timer := 0.0
var _horse: Node3D
var _rng := RandomNumberGenerator.new()

## Criaturas por bioma (GLB do Bestiário + atributos + arma e estilo).
const CREATURES := [
	{"path": "res://assets/packs/bestiary/GLB/Imp.glb", "nome": "Diabrete",
		"hp": 26, "dano": 6, "xp": 12, "vel": 3.6, "escala": 1.0, "yaw": 0.0,
		"arma": "adagas", "estilo": "agil"},
	{"path": "res://assets/packs/bestiary/GLB/Puglin.glb", "nome": "Puglin",
		"hp": 42, "dano": 9, "xp": 20, "vel": 2.8, "escala": 1.15, "yaw": 0.0,
		"arma": "clava", "estilo": "bruto"},
]

func setup(map: WorldMap, p_target: Node3D) -> void:
	world_map = map
	target = p_target
	_rng.randomize()

func _process(delta: float) -> void:
	# Auto-inicialização: encontra jogador e mapa mesmo sem chamada do WorldRoot.
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	if world_map == null:
		var world = get_tree().current_scene
		if world != null:
			world_map = world.get("world_map")
	if target == null or world_map == null:
		return
	_ensure_horse()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.2
	_despawn_far()
	if get_tree().get_nodes_in_group("monster").size() >= max_monsters:
		return
	_try_spawn()

func _despawn_far() -> void:
	for m in get_tree().get_nodes_in_group("monster"):
		if m is Node3D and (m as Node3D).global_position.distance_to(target.global_position) > despawn_radius:
			m.queue_free()

## Cavalo de montaria no território humano, perto do jogador.
func _ensure_horse() -> void:
	if _horse != null and is_instance_valid(_horse):
		if (_horse as Node3D).global_position.distance_to(target.global_position) > 220.0:
			_horse.queue_free()
			_horse = null
		return
	if world_map.get_biome_id(target.global_position.x, target.global_position.z) != &"humano":
		return
	var spot := target.global_position + Vector3(5.0, 0.0, 5.0)
	spot.y = world_map.get_height(spot.x, spot.z)
	var horse := HorseScript.new()
	horse.position = spot
	add_child(horse)
	_horse = horse

func _try_spawn() -> void:
	for attempt in 10:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(spawn_radius_min, spawn_radius_max)
		var p := target.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var h := world_map.get_height(p.x, p.z)
		if h < 2.5:
			continue
		if world_map.get_water_level(p.x, p.z) > -INF:
			continue
		_spawn_at(Vector3(p.x, h + 1.2, p.z))
		return

func _spawn_at(pos: Vector3) -> void:
	var def: Dictionary = CREATURES[_rng.randi() % CREATURES.size()]
	var scene := AssetLoader.load_scene(def["path"])
	if scene == null:
		return
	var body := CharacterBody3D.new()
	body.set_script(MONSTER_SCRIPT)
	body.position = pos
	body.set("monster_name", def["nome"])
	body.set("max_health", int(def["hp"]))
	body.set("attack_damage", int(def["dano"]))
	body.set("xp_reward", int(def["xp"]))
	body.set("move_speed", float(def["vel"]))
	body.set("weapon_id", str(def.get("arma", "")))
	body.set("monster_style", str(def.get("estilo", "feral")))
	var visual: Node3D = scene.instantiate()
	var s: float = def["escala"]
	visual.scale = Vector3(s, s, s)
	body.add_child(visual)
	add_child(body)
