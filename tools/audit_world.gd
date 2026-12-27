extends Node
## Auditoria rigorosa do mundo: carrega todos os assentamentos e verifica:
## 1. Planura real do terreno (platô) em cada assentamento.
## 2. Colisores (StaticBody3D) contra a altura do terreno no centro e nos cantos.
## 3. Instâncias visuais (MultiMeshInstance3D) no nível do chão (flutuando/enterradas).
## Grava docs/world_audit.json.

func _ready() -> void:
	var world = load("res://world/world.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	world.settlement_streamer.max_active = 12
	world.settlement_streamer.load_radius = 12000.0
	world.settlement_streamer.unload_radius = 20000.0
	await get_tree().create_timer(10.0).timeout

	var report := {}
	var defs := SettlementData.settlements()
	var def_by_name := {}
	for d in defs:
		def_by_name["Assentamento_" + String(d["id"])] = d

	for child in world.settlement_streamer.get_children():
		if not (child is Node3D) or not String(child.name).begins_with("Assentamento_"):
			continue
		var cname := String(child.name)
		var def: Dictionary = def_by_name.get(cname, {})
		var is_orc: bool = StringName(def.get("raca", &"")) == &"orc"
		var rad: float = float(def.get("raio", 40.0))

		# 1. Planura do platô ao longo do raio construído.
		var cpos: Vector3 = (child as Node3D).global_position
		var g_center: float = world.world_map.get_height(cpos.x, cpos.z)
		var max_slope_delta := 0.0
		for a_idx in 16:
			var a := TAU * float(a_idx) / 16.0
			for frac in [0.5, 0.9]:
				var frac_f := float(frac)
				var sx := cpos.x + cos(a) * rad * frac_f
				var sz := cpos.z + sin(a) * rad * frac_f
				var delta := absf(world.world_map.get_height(sx, sz) - g_center)
				max_slope_delta = maxf(max_slope_delta, delta)

		var entry := {
			"flutuando": 0,
			"enterrado": 0,
			"ok": 0,
			"visual_flutuando": 0,
			"visual_enterrado": 0,
			"visual_ok": 0,
			"desnivel_plato_m": snappedf(max_slope_delta, 0.01),
			"exemplos": [],
		}

		for sub in child.get_children():
			if sub is StaticBody3D:
				for shape in sub.get_children():
					if not (shape is CollisionShape3D):
						continue
					var pos: Vector3 = shape.global_position
					var half_y := 0.0
					if shape.shape is BoxShape3D:
						half_y = (shape.shape as BoxShape3D).size.y * 0.5
					elif shape.shape is CylinderShape3D:
						half_y = (shape.shape as CylinderShape3D).height * 0.5
					var g: float = world.world_map.get_height(pos.x, pos.z)
					_classify_collider(entry, pos.y - half_y, g, pos, is_orc)
			elif sub is MultiMeshInstance3D:
				var mmi := sub as MultiMeshInstance3D
				var mm := mmi.multimesh
				if mm == null or mm.mesh == null:
					continue
				var mesh_aabb := mm.mesh.get_aabb()
				var parent_xf := mmi.global_transform
				for i in mm.instance_count:
					var xf := parent_xf * mm.get_instance_transform(i)
					var w_aabb := xf * mesh_aabb
					var cx := w_aabb.get_center().x
					var cz := w_aabb.get_center().z
					var g: float = world.world_map.get_height(cx, cz)
					_classify_visual(entry, w_aabb.position.y, w_aabb.end.y, g, w_aabb.get_center(), is_orc)

		report[cname] = entry

	var total_ok := 0
	var total_bad := 0
	var vis_ok := 0
	var vis_bad := 0
	for key in report:
		var e = report[key]
		if e is Dictionary and e.has("ok"):
			total_ok += int(e["ok"])
			total_bad += int(e["flutuando"]) + int(e["enterrado"])
			vis_ok += int(e["visual_ok"])
			vis_bad += int(e["visual_flutuando"]) + int(e["visual_enterrado"])

	report["_gerado_em"] = Time.get_datetime_string_from_system()
	report["_resumo"] = {
		"colisores_ok": total_ok,
		"colisores_problemas": total_bad,
		"visuais_ok": vis_ok,
		"visuais_problemas": vis_bad,
	}
	report["_metricas"] = {}
	for piece in ["Wall_Plaster_Straight", "Roof_RoundTiles_4x4", "Roof_RoundTiles_6x6", "Roof_Tower_RoundTiles", "Corner_ExteriorWide_Wood"]:
		var m: Dictionary = HouseFactory.metrics(piece)
		(report["_metricas"] as Dictionary)[piece] = {
			"size": [snappedf((m["size"] as Vector3).x, 0.01), snappedf((m["size"] as Vector3).y, 0.01), snappedf((m["size"] as Vector3).z, 0.01)],
			"min": [snappedf((m["min"] as Vector3).x, 0.01), snappedf((m["min"] as Vector3).y, 0.01), snappedf((m["min"] as Vector3).z, 0.01)],
		}

	var f := FileAccess.open("res://docs/world_audit.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("AUDIT_DONE settlements=%d col_bad=%d vis_bad=%d" % [defs.size(), total_bad, vis_bad])
	get_tree().quit()

func _classify_collider(entry: Dictionary, base: float, ground: float, pos: Vector3, is_orc: bool) -> void:
	var dy := base - ground
	# Andares superiores ficam em múltiplos de ~3,0 m (+1,0 m em palafitas): ignora-os aqui.
	var is_upper_floor := absf(dy - 3.0) < 0.35 or absf(dy - 6.0) < 0.35 or (is_orc and absf(dy - 4.0) < 0.35)
	if is_upper_floor:
		entry["ok"] += 1
		return
	var max_float := 1.25 if is_orc else 0.35
	var kind := "ok"
	if dy > max_float:
		kind = "flutuando"
		entry["flutuando"] += 1
	elif dy < -0.60:
		kind = "enterrado"
		entry["enterrado"] += 1
	else:
		entry["ok"] += 1
	if kind != "ok" and (entry["exemplos"] as Array).size() < 8:
		(entry["exemplos"] as Array).append({
			"origem": "colisor", "tipo": kind,
			"base": snappedf(base, 0.05), "terreno": snappedf(ground, 0.05),
			"x": snappedf(pos.x, 0.1), "z": snappedf(pos.z, 0.1),
		})

func _classify_visual(entry: Dictionary, min_y: float, max_y: float, ground: float,
		center: Vector3, is_orc: bool) -> void:
	var dy := min_y - ground
	var top_dy := max_y - ground
	# Ignora peças estruturais de andares superiores/telhados (base >= 2,2 m) ou fundações/estacas enterradas intencionalmente cujo topo emerge acima do chão.
	if dy >= 2.2:
		entry["visual_ok"] += 1
		return
	if dy < -0.10 and top_dy >= 0.0:
		entry["visual_ok"] += 1
		return
	var max_float := 1.25 if is_orc else 0.40
	var kind := "ok"
	if dy > max_float:
		kind = "flutuando"
		entry["visual_flutuando"] += 1
	elif top_dy < 0.0:
		kind = "enterrado"
		entry["visual_enterrado"] += 1
	else:
		entry["visual_ok"] += 1
	if kind != "ok" and (entry["exemplos"] as Array).size() < 8:
		(entry["exemplos"] as Array).append({
			"origem": "visual", "tipo": kind,
			"min_y": snappedf(min_y, 0.05), "max_y": snappedf(max_y, 0.05),
			"terreno": snappedf(ground, 0.05),
			"x": snappedf(center.x, 0.1), "z": snappedf(center.z, 0.1),
		})
