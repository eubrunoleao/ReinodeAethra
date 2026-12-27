extends Node
## Valida o mapa-múndi e grava os centroides dos territórios em JSON
## (arquivo próprio, para não competir com o log compartilhado).

func _ready() -> void:
	var world = load("res://world/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	var centroids: Dictionary = world.world_map.territory_centroids()
	var out := {}
	for b in world.world_map.config.biomes:
		var c: Vector2 = centroids.get(b.id, b.center)
		out[String(b.id)] = {"x": snappedf(c.x, 0.1), "z": snappedf(c.y, 0.1)}
	var img: Image = world.world_map.build_map_image()
	out["_mapa"] = {"largura": img.get_width(), "altura": img.get_height()}
	var f := FileAccess.open("res://docs/territory_centroids.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("MAP_TEST_DONE")
	get_tree().quit()
