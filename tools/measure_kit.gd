extends Node
## Mede o AABB real das peças dos kits e grava docs/kit_metrics.json.
## Executado uma vez pelo Godot; usado para dimensionar casas e cidades.

const MEDIEVAL := "res://assets/packs/medieval_village/glTF/"
const NATURE := "res://assets/packs/nature_stylized/glTF/"

const PIECES := [
	"Wall_Plaster_Straight", "Wall_Plaster_Straight_Base", "Wall_Plaster_Window_Wide_Flat",
	"Wall_Plaster_Door_Flat", "Wall_UnevenBrick_Straight", "Corner_Exterior_Brick",
	"Corner_Exterior_Wood", "Floor_WoodDark", "Floor_WoodLight", "Roof_RoundTiles_4x4",
	"Roof_RoundTiles_6x6", "Roof_Wooden_2x1", "Roof_Wooden_2x1_Corner", "Door_1_Flat",
	"Door_4_Round", "Stairs_Exterior_Straight", "Balcony_Simple_Straight",
	"Prop_Wagon", "Prop_Crate", "Prop_WoodenFence_Single", "Prop_Chimney",
	"Wall_Arch", "Roof_Tower_RoundTiles", "Roof_Dormer_RoundTile",
]

const TREES := [
	"CommonTree_1", "CommonTree_3", "Pine_1", "Pine_3", "TwistedTree_1", "TwistedTree_4",
	"DeadTree_1", "DeadTree_4", "Bush_Common", "Bush_Common_Flowers", "Grass_Common_Short",
	"Grass_Common_Tall", "Grass_Wispy_Short", "Fern_1", "Flower_3_Group", "Mushroom_Common",
	"Rock_Medium_1", "Plant_1", "Clover_1",
]

func _ready() -> void:
	var out := {}
	for p in PIECES:
		out[p] = _vec_dict(HouseFactory.metrics(p))
	for t in TREES:
		var path: String = NATURE + String(t) + ".gltf"
		if not AssetLoader.exists(path):
			continue
		var scene := AssetLoader.load_scene(path)
		if scene == null:
			continue
		var inst := scene.instantiate()
		var box := HouseFactory.collect_aabb(inst, Transform3D.IDENTITY, AABB())
		inst.free()
		out[t] = {"size": _v3(box.size), "center": _v3(box.get_center())}
	var f := FileAccess.open("res://docs/kit_metrics.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("METRICS_DONE %d" % out.size())
	get_tree().quit()

func _vec_dict(m: Dictionary) -> Dictionary:
	return {"size": _v3(m["size"]), "center": _v3(m["center"])}

func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
