class_name TeleportTarget
extends RefCounted
## Calcula o ponto de chegada de um teletransporte pelo mapa.
##
## A altura é a do terreno, mas nunca abaixo da superfície da água quando
## existe água sobre ele, e sempre com uma folga vertical para o personagem
## não nascer dentro do chão. Funciona com o WorldMap real ou com qualquer
## objeto que exponha get_height()/get_water_level() (testes).

const DEFAULT_CLEARANCE := 2.5

static func compute(world_map, world_pos: Vector2, clearance := DEFAULT_CLEARANCE) -> Vector3:
	var ground := 0.0
	var water := -INF
	if world_map != null:
		ground = float(world_map.get_height(world_pos.x, world_pos.y))
		if world_map.has_method("get_water_level"):
			water = float(world_map.get_water_level(world_pos.x, world_pos.y))
	var base := ground
	if water != -INF and water > base:
		base = water
	return Vector3(world_pos.x, base + maxf(clearance, 0.0), world_pos.y)
