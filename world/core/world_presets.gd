class_name WorldPresets
extends RefCounted
## Biblioteca unificada de Presets 3D reais do projeto (Personagens animados UAL1/UAL2,
## Armas KayKit presas ao esqueleto, Kit Arquitetônico Medieval Village, Natureza 3D e
## Estátuas Monumentais esculpidas). Substitui primitivas simples por modelos reais do jogo
## com cache compartilhado, batching em MultiMesh e zero vazamento de física/GI.

const KIT := "res://assets/packs/medieval_village/glTF/"
const NATURE_STYLIZED := "res://assets/packs/nature_stylized/glTF/"
const NATURE_ULTIMATE := "res://assets/packs/nature_ultimate/glTF/"
const KAYKIT := "res://assets/weapons/kaykit/"

const WEAPON_PRESETS := {
	"espada":   {"path": KAYKIT + "sword_B.gltf",            "hand": "hand_r", "scale": 0.86, "rot": Vector3(-90.0, 0.0, 0.0)},
	"arco":     {"path": KAYKIT + "bow_A_withString.gltf",   "hand": "hand_l", "scale": 0.84, "rot": Vector3(0.0, 90.0, 0.0)},
	"cajado":   {"path": KAYKIT + "staff_A.gltf",            "hand": "hand_r", "scale": 0.90, "rot": Vector3(-90.0, 0.0, 0.0)},
	"martelo":  {"path": KAYKIT + "hammer_C.gltf",           "hand": "hand_r", "scale": 0.92, "rot": Vector3(-90.0, 0.0, 0.0)},
	"clava":    {"path": KAYKIT + "hammer_A.gltf",           "hand": "hand_r", "scale": 0.96, "rot": Vector3(-90.0, 0.0, 0.0)},
	"foice":    {"path": KAYKIT + "halberd.gltf",            "hand": "hand_r", "scale": 0.80, "rot": Vector3(-90.0, 0.0, 0.0)},
	"tridente": {"path": KAYKIT + "spear_A.gltf",            "hand": "hand_r", "scale": 0.78, "rot": Vector3(-90.0, 0.0, 0.0)},
	"adagas":   {"path": KAYKIT + "dagger_A.gltf",           "hand": "hand_r", "scale": 0.64, "rot": Vector3(-90.0, 0.0, 0.0)},
	"varinha":  {"path": KAYKIT + "wand_A.gltf",             "hand": "hand_r", "scale": 0.96, "rot": Vector3(-90.0, 0.0, 0.0)},
}

static var _parts_cache: Dictionary = {} # cache_key -> Array[{"mesh", "xf", "id"}]

# --- 1. Personagens Rigged Reais (res://characters/) + Armas KayKit ----------

## Instancia um personagem racial oficial do projeto, sem física/colisão própria,
## já tocando uma animação UAL1/UAL2 e opcionalmente segurando uma arma KayKit no osso da mão.
static func spawn_npc(parent: Node3D, race_id: String, gender: String = "masculino",
		pos: Vector3 = Vector3.ZERO, yaw: float = 0.0, anim_name: String = "UAL1/Idle",
		weapon_family: String = "", scale_mult: float = 1.0,
		seek_phase: float = -1.0) -> Dictionary:
	var inst := _instantiate_character(race_id, gender)
	if inst == null:
		return {}
	inst.position = pos
	inst.rotation.y = yaw
	if not is_equal_approx(scale_mult, 1.0):
		inst.scale = Vector3(scale_mult, scale_mult, scale_mult)
	parent.add_child(inst)

	var anim := find_anim_player(inst)
	if anim != null:
		anim.autoplay = ""
		play_safe(anim, anim_name, 0.0, 1.0, seek_phase)

	var skel := find_skeleton(inst)
	var weapon_node: Node3D = null
	if weapon_family != "" and skel != null:
		weapon_node = attach_weapon(skel, weapon_family)

	return {
		"node": inst,
		"anim": anim,
		"skeleton": skel,
		"weapon": weapon_node,
		"scale_y": get_model_scale_y(inst),
	}

## Cria uma Estátua Colossal Monumental real a partir do preset racial oficial do projeto:
## posiciona o esqueleto em pose heroica, congela o AnimationPlayer (zero custo por frame),
## acopla arma KayKit monumental e aplica material PBR esculpido em todas as malhas!
static func spawn_statue(parent: Node3D, race_id: String, gender: String,
		pos: Vector3, yaw: float, scale_mult: float, statue_mat: Material,
		pose_anim: String = "UAL1/Sword_Idle", weapon_family: String = "espada",
		weapon_mat: Material = null, pose_time: float = 0.35) -> Node3D:
	var inst := _instantiate_character(race_id, gender)
	if inst == null:
		return null
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3(scale_mult, scale_mult, scale_mult)
	parent.add_child(inst)

	var anim := find_anim_player(inst)
	if anim != null:
		anim.autoplay = ""
		var clip := resolve_anim(anim, [pose_anim, "UAL1/Sword_Idle", "UAL2/Idle_Shield", "UAL1/Idle"])
		if clip != "":
			anim.play(clip, 0.0, 0.0)
			var alen := anim.get_animation(clip).length
			anim.seek(clampf(pose_time, 0.0, maxf(alen - 0.02, 0.0)), true)
			anim.advance(0.0)
			anim.pause()
			anim.set_process(false)

	_override_all_materials(inst, statue_mat)

	var skel := find_skeleton(inst)
	if weapon_family != "" and skel != null:
		var w := attach_weapon(skel, weapon_family, 1.18, weapon_mat if weapon_mat != null else statue_mat)
		if w != null:
			_disable_gi_recursive(w)
	return inst

## Prende uma arma 3D real do pack KayKit ao osso "hand_r" ou "hand_l" do esqueleto.
static func attach_weapon(skel: Skeleton3D, weapon_family: String,
		extra_scale: float = 1.0, mat_override: Material = null) -> Node3D:
	if skel == null or not WEAPON_PRESETS.has(weapon_family):
		return null
	var def: Dictionary = WEAPON_PRESETS[weapon_family] as Dictionary
	var path := String(def["path"])
	if not AssetLoader.exists(path):
		return null
	var sc := AssetLoader.load_scene(path)
	if sc == null:
		return null
	var hand_name := String(def.get("hand", "hand_r"))
	if skel.find_bone(hand_name) == -1:
		return null
	var ba := BoneAttachment3D.new()
	ba.name = "PresetHand_" + hand_name
	ba.bone_name = hand_name
	skel.add_child(ba)

	var model := sc.instantiate() as Node3D
	if model == null:
		return null
	var s := float(def.get("scale", 0.85)) * extra_scale
	model.scale = Vector3(s, s, s)
	var rot_deg: Vector3 = def.get("rot", Vector3.ZERO) as Vector3
	model.rotation_degrees = rot_deg
	_strip_physics_and_gi(model)
	if mat_override != null:
		_override_all_materials(model, mat_override)
	ba.add_child(model)
	return model

static func resolve_anim(anim: AnimationPlayer, candidates: Array) -> String:
	if anim == null:
		return ""
	for c_any in candidates:
		var cname := String(c_any)
		if cname != "" and anim.has_animation(cname):
			return cname
	if anim.has_animation("UAL1/Idle"):
		return "UAL1/Idle"
	return ""

static func play_safe(anim: AnimationPlayer, clip: String, blend: float = 0.15,
		speed: float = 1.0, seek_phase: float = -1.0) -> void:
	if anim == null:
		return
	var target := clip if anim.has_animation(clip) else ("UAL1/Idle" if anim.has_animation("UAL1/Idle") else "")
	if target == "":
		return
	if anim.current_animation != target or not anim.is_playing():
		anim.play(target, blend, speed)
		if seek_phase >= 0.0:
			var alen := anim.get_animation(target).length
			if alen > 0.05:
				anim.seek(fposmod(seek_phase, alen), true)
	else:
		anim.speed_scale = speed

# --- 2. Kit Arquitetônico Real (medieval_village/glTF/) ----------------------

## Instancia uma peça glTF real do Medieval Village MegaKit com colisão e material opcionais.
static func spawn_kit(parent: Node3D, piece: String, pos: Vector3,
		rot_y: float = 0.0, scale_v: Vector3 = Vector3.ONE,
		solid: bool = false, mat_override: Material = null,
		rot_euler: Vector3 = Vector3.ZERO) -> Node3D:
	var path := KIT + piece + ".gltf"
	if not AssetLoader.exists(path):
		return null
	var sc := AssetLoader.load_scene(path)
	if sc == null:
		return null
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	if rot_euler != Vector3.ZERO:
		inst.rotation = rot_euler
	else:
		inst.rotation.y = rot_y
	inst.scale = scale_v
	_strip_physics_and_gi(inst)
	if mat_override != null:
		_override_all_materials(inst, mat_override)
	parent.add_child(inst)
	if solid:
		var m := HouseFactory.metrics(piece)
		var sz: Vector3 = (m["size"] as Vector3) * scale_v
		var ctr: Vector3 = (m["center"] as Vector3) * scale_v
		if sz.x > 0.1 and sz.y > 0.1 and sz.z > 0.1:
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(sz.x, 0.25), maxf(sz.y, 0.25), maxf(sz.z, 0.25))
			cs.shape = bs
			cs.position = ctr
			sb.add_child(cs)
			inst.add_child(sb)
	return inst

## Constrói uma casa/estalagem medieval real completa usando HouseFactory + MultiMesh batching
## + janelas com brilho noturno automático (grupo "night_window") + colisões sólidas!
static func spawn_house(parent: Node3D, style_id: String, variant: int,
		pos: Vector3, rot_y: float, ground_fn: Callable = Callable(),
		scale_mult: float = 1.0, night_windows: bool = true) -> Node3D:
	var h_root := Node3D.new()
	h_root.name = "PresetHouse_" + style_id
	h_root.position = pos
	if not is_equal_approx(scale_mult, 1.0):
		h_root.scale = Vector3(scale_mult, scale_mult, scale_mult)
	parent.add_child(h_root)

	var placements: Array = []
	var colliders: Array = []
	HouseFactory.build_house(placements, Vector3.ZERO, rot_y, style_id, variant, colliders, ground_fn)
	spawn_kit_batch(h_root, placements, null, night_windows)

	var sb := StaticBody3D.new()
	sb.name = "HouseColliders"
	for c_any in colliders:
		var c: Dictionary = c_any as Dictionary
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = c["size"] as Vector3
		cs.shape = bs
		var cyaw := float(c.get("rot", c.get("rot_y", 0.0)))
		var cpitch := float(c.get("pitch", 0.0))
		cs.transform = Transform3D(Basis.from_euler(Vector3(cpitch, cyaw, 0.0)), c["pos"] as Vector3)
		sb.add_child(cs)
	h_root.add_child(sb)
	return h_root

## Agrupa qualquer lista de {"path", "xf"} (produzida por HouseFactory.place* ou build_house)
## em MultiMeshInstance3D eficientes (1 draw call por peça única!).
static func spawn_kit_batch(parent: Node3D, placements: Array,
		mat_override: Material = null, night_windows: bool = false,
		vis_range: float = 340.0) -> void:
	var groups: Dictionary = {} # "path#id" -> {"mesh": Mesh, "xfs": Array[Transform3D], "path": String}
	for p_any in placements:
		var p: Dictionary = p_any as Dictionary
		var path := String(p["path"])
		var xf: Transform3D = p["xf"] as Transform3D
		for part in _get_parts(path):
			var key := "%s#%d" % [path, int(part["id"])]
			if not groups.has(key):
				groups[key] = {"mesh": part["mesh"], "xfs": [], "path": path}
			(groups[key]["xfs"] as Array).append(xf * (part["xf"] as Transform3D))

	for key in groups:
		var g: Dictionary = groups[key]
		var xfs: Array = g["xfs"] as Array
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"] as Mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = vis_range
		if mat_override != null:
			mmi.material_override = mat_override
		elif night_windows:
			var base_file := String(g["path"]).get_file()
			if base_file.begins_with("Window_") and not base_file.begins_with("WindowShutters") and (mm.mesh is ArrayMesh):
				var wmesh := (mm.mesh as ArrayMesh).duplicate() as ArrayMesh
				var night_mats: Array = []
				for si in wmesh.get_surface_count():
					var sm := wmesh.surface_get_material(si)
					if sm is StandardMaterial3D:
						var dup_m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup_m.emission_enabled = true
						dup_m.emission = Color(1.0, 0.84, 0.48)
						dup_m.emission_energy_multiplier = 0.0
						wmesh.surface_set_material(si, dup_m)
						night_mats.append(dup_m)
				if not night_mats.is_empty():
					mm.mesh = wmesh
					mmi.set_meta("night_mats", night_mats)
					mmi.add_to_group("night_window")
		parent.add_child(mmi)

# --- 3. Natureza 3D Real (nature_stylized & nature_ultimate) -----------------

## Instancia um modelo 3D real de natureza (árvores, rochas, caminhos de pedra, flores,
## cogumelos, samambaias) com higienização anti-brilho noturno e shader de vento/estação!
static func spawn_nature(parent: Node3D, model_name: String, pos: Vector3,
		rot_y: float = 0.0, scale_mult: float = 1.0, use_ultimate: bool = false,
		tint: Color = Color.WHITE, solid_radius: float = 0.0) -> Node3D:
	var base := NATURE_ULTIMATE if use_ultimate else NATURE_STYLIZED
	var path := base + model_name + ".gltf"
	if not AssetLoader.exists(path):
		path = (NATURE_STYLIZED if use_ultimate else NATURE_ULTIMATE) + model_name + ".gltf"
	if not AssetLoader.exists(path):
		return null

	var parts := _get_nature_parts(path, tint)
	if parts.is_empty():
		return null

	var node := Node3D.new()
	node.position = pos
	node.rotation.y = rot_y
	node.scale = Vector3(scale_mult, scale_mult, scale_mult)
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"] as Mesh
		mi.transform = part["xf"] as Transform3D
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visibility_range_end = 260.0
		node.add_child(mi)
	if solid_radius > 0.05:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = solid_radius
		sh.height = 3.2
		cs.shape = sh
		cs.position = Vector3(0.0, 1.6, 0.0)
		sb.add_child(cs)
		node.add_child(sb)
	parent.add_child(node)
	return node

# --- Helpers internos --------------------------------------------------------

static func _instantiate_character(race_id: String, gender: String) -> Node3D:
	var path := SettlementData.character_path(race_id, gender)
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path(race_id, "masculino")
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path("humano", "masculino")
	if not ResourceLoader.exists(path):
		return null
	var sc := AssetLoader.load_scene(path)
	if sc == null:
		return null
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return null
	_strip_physics_and_gi(inst)
	return inst

static func get_model_scale_y(char_root: Node3D) -> float:
	var modelo := char_root.get_node_or_null("Modelo")
	if modelo is Node3D:
		return clampf((modelo as Node3D).scale.y, 0.55, 1.35)
	return 1.0

static func find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := find_anim_player(ch)
		if found != null:
			return found
	return null

static func find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var found := find_skeleton(ch)
		if found != null:
			return found
	return null

static func _strip_physics_and_gi(node: Node) -> void:
	if node is CollisionObject3D:
		var co := node as CollisionObject3D
		co.collision_layer = 0
		co.collision_mask = 0
		co.set_physics_process(false)
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for ch in node.get_children():
		_strip_physics_and_gi(ch)

static func _disable_gi_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for ch in node.get_children():
		_disable_gi_recursive(ch)

static func _override_all_materials(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
	for ch in node.get_children():
		_override_all_materials(ch, mat)

static func _get_parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path] as Array
	var sc := AssetLoader.load_scene(path)
	if sc == null:
		_parts_cache[path] = []
		return []
	var root := sc.instantiate()
	var parts: Array = []
	_collect_parts(root, Transform3D.IDENTITY, parts)
	root.free()
	_parts_cache[path] = parts
	return parts

static func _get_nature_parts(path: String, tint: Color) -> Array:
	var key := "nat:%s|%s" % [path, tint.to_html(false)]
	if _parts_cache.has(key):
		return _parts_cache[key] as Array
	var raw := _get_parts(path)
	var fname := path.get_file()
	var is_grass := fname.begins_with("Grass")
	var is_ground := is_grass or fname.begins_with("Flower") or fname.begins_with("Fern") or fname.begins_with("Clover") or fname.begins_with("Plant")
	var is_bush := fname.begins_with("Bush")
	var is_tree := fname.begins_with("CommonTree") or fname.begins_with("BirchTree") \
		or fname.begins_with("MapleTree") or fname.begins_with("Pine") \
		or fname.begins_with("TwistedTree") or fname.begins_with("DeadTree")
	var windy := is_ground or is_bush or is_tree
	var canopy_mode := 2 if is_tree else (1 if is_bush else 0)
	var out: Array = []
	for p_any in raw:
		var p: Dictionary = p_any as Dictionary
		var sanitized := AssetLoader.sanitize_foliage_mesh(p["mesh"] as Mesh, is_grass, windy, tint, canopy_mode)
		out.append({"mesh": sanitized, "xf": p["xf"], "id": p["id"]})
	_parts_cache[key] = out
	return out

static func _collect_parts(node: Node, xf: Transform3D, parts: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		parts.append({"mesh": (node as MeshInstance3D).mesh, "xf": t, "id": parts.size()})
	for c in node.get_children():
		_collect_parts(c, t, parts)
