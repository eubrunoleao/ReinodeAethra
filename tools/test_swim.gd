extends Node
## Teste de natação: lago, oceano e ar. Imprime o resultado no log.

func _ready() -> void:
	var world = load("res://world/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var p = world.player
	if p == null:
		print("SWIM_TEST sem jogador")
		get_tree().quit()
		return
	# Lago central (nível 2 m): submerso, abaixo da superfície.
	p.global_position = Vector3(0, -2.0, -150)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var lake_water: bool = p._in_water()
	var lake_anim: String = p.get("_anim").current_animation if p.get("_anim") else "?"
	print("SWIM_TEST lago in_water=%s anim=%s nivel=%s" % [lake_water, lake_anim, world.world_map.get_water_level(0, -150)])
	# Na superfície continua nadando (sem alternar para pulo).
	p.global_position = Vector3(0, 2.1, -150)
	await get_tree().physics_frame
	print("SWIM_TEST superficie in_water=%s" % p._in_water())
	# Oceano (oeste, nível 0 m): submerso.
	p.global_position = Vector3(-4700, -3.0, 1500)
	await get_tree().physics_frame
	var sea_water: bool = p._in_water()
	print("SWIM_TEST mar in_water=%s nivel=%s" % [sea_water, world.world_map.get_water_level(-4700, 1500)])
	# Em terra firme.
	p.global_position = Vector3(-3200, 40, 1420)
	await get_tree().physics_frame
	print("SWIM_TEST terra in_water=%s" % p._in_water())
	print("SWIM_TEST_OK lake=%s sea=%s" % [lake_water, sea_water])
	get_tree().quit()
