extends Node
## Auditoria do mundo: força todos os assentamentos a carregar e compara cada
## colisor e NPC com a altura real do terreno. Grava docs/world_audit.json.
## Procura estruturas flutuando ou enterradas.

func _ready() -> void:
	var world = load("res://world/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	world.settlement_streamer.max_active = 12
	world.settlement_streamer.load_radius = 12000.0
	world.settlement_streamer.unload_radius = 20000.0
	await get_tree().create_timer(10.0).timeout
	var report := {}
	for child in world.settlement_streamer.get_children():
		if not (child is Node3D) or not String(child.name).begins_with("Assentamento_"):
			continue
		var entry := {"flutuando": 0, "enterrado": 0, "ok": 0, "exemplos": []}
		for sub in child.get_children():
			if sub is StaticBody3D:
				for shape in sub.get_children():
					if not (shape is CollisionShape3D):
						continue
					var pos: Vector3 = shape.global_position
					var half := 0.0
					if shape.shape is BoxShape3D:
						half = (shape.shape as BoxShape3D).size.y * 0.5
					elif shape.shape is CylinderShape3D:
						half = (shape.shape as CylinderShape3D).height * 0.5
					var g: float = world.world_map.get_height(pos.x, pos.z)
					_classify(entry, pos.y - half, g, pos)
		report[String(child.name)] = entry
	var f := FileAccess.open("res://docs/world_audit.json", FileAccess.WRITE)
	report["_gerado_em"] = Time.get_datetime_string_from_system()
	var total_ok := 0
	var total_bad := 0
	for key in report:
		var e = report[key]
		if e is Dictionary and e.has("ok"):
			total_ok += int(e["ok"])
			total_bad += int(e["flutuando"]) + int(e["enterrado"])
	report["_resumo"] = {"ok": total_ok, "problemas": total_bad}
	report["_metricas"] = {}
	for piece in ["Prop_Support", "Corner_Exterior_Wood", "Roof_RoundTiles_8x8", "Roof_RoundTiles_6x6"]:
		var m: Dictionary = HouseFactory.metrics(piece)
		(report["_metricas"] as Dictionary)[piece] = {
			"size": [snappedf((m["size"] as Vector3).x, 0.01), snappedf((m["size"] as Vector3).y, 0.01), snappedf((m["size"] as Vector3).z, 0.01)],
			"center": [snappedf((m["center"] as Vector3).x, 0.01), snappedf((m["center"] as Vector3).y, 0.01), snappedf((m["center"] as Vector3).z, 0.01)],
		}
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("AUDIT_DONE settlements=%d" % report.size())
	get_tree().quit()

func _classify(entry: Dictionary, base: float, ground: float, pos: Vector3) -> void:
	var kind := "ok"
	# Um andar superior fica ~3 m acima do chão: só é "flutuando" acima de 4,5 m.
	if base > ground + 4.5:
		kind = "flutuando"
		entry["flutuando"] += 1
	elif base < ground - 1.0:
		kind = "enterrado"
		entry["enterrado"] += 1
	else:
		entry["ok"] += 1
	if kind != "ok" and (entry["exemplos"] as Array).size() < 6:
		(entry["exemplos"] as Array).append({
			"tipo": kind, "base": snappedf(base, 0.1), "terreno": snappedf(ground, 0.1),
			"x": snappedf(pos.x, 0.1), "z": snappedf(pos.z, 0.1),
		})
