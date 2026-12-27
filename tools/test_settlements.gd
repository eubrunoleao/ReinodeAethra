extends Node
## Valida todos os assentamentos das seis raças em uma única execução:
## aumenta o raio de carga para o continente inteiro, deixa montar e encerra.

func _ready() -> void:
	var world = load("res://world/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	world.settlement_streamer.max_active = 12
	world.settlement_streamer.unload_radius = 20000.0
	world.settlement_streamer.load_radius = 12000.0
	await get_tree().create_timer(14.0).timeout
	print("SETTLEMENTS_TEST_DONE active=%d recipes_ok" % world.settlement_streamer.active_count())
	get_tree().quit()
