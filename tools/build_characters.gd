@tool
extends SceneTree
## Gera as bibliotecas de animacao e as 12 cenas de personagem (6 racas x
## masculino/feminino) a partir dos packs.
## Uso: godot --headless --path <projeto> --script res://tools/build_characters.gd
##
## Fontes (Quaternius):
## - Universal Base Characters  -> corpos base, cabelos e barba
## - Characters - Fantasy Races -> elfos e orcs
## - Modular Character Outfits  -> roupas
## - Universal Animation Library 1 e 2 -> animacoes (CC0)

const BASE := "res://assets/packs/"
const OUT_CHAR := "res://characters/"
const OUT_ANIM := "res://animations/"
const OUT_SCENES := "res://scenes/"

const UAL1_PATH := BASE + "animations/universal_animation_library/Unreal-Godot/UAL1_Standard.glb"
const UAL2_PATH := BASE + "animations/universal_animation_library_2/Unreal-Godot/UAL2_Standard.glb"
const UAL1_RM_PATH := BASE + "animations/universal_animation_library/Unreal-Godot/UAL1_Standard_RM.glb"
const UAL2_RM_PATH := BASE + "animations/universal_animation_library_2/Unreal-Godot/UAL2_Standard_RM.glb"

const MODEL_MALE := BASE + "universal_base_characters/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf"
const MODEL_FEMALE := BASE + "universal_base_characters/Base Characters/Godot - UE/Superhero_Female_FullBody.gltf"
const ELF_MODEL := BASE + "characters_fantasy_races/Exports/GLB (Godot-Unreal)/Elf_Male.glb"
const ELF_F_MODEL := BASE + "characters_fantasy_races/Exports/GLB (Godot-Unreal)/Elf_Female.glb"
const ORC_MODEL := BASE + "characters_fantasy_races/Exports/GLB (Godot-Unreal)/Orc_Male.glb"
const ORC_F_MODEL := BASE + "characters_fantasy_races/Exports/GLB (Godot-Unreal)/Orc_Female.glb"

const HAIR_DIR := BASE + "universal_base_characters/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/"
const HAIR_LONG := HAIR_DIR + "Hair_Long.gltf"
const HAIR_BUNS := HAIR_DIR + "Hair_Buns.gltf"
const HAIR_BUZZED_FEMALE := HAIR_DIR + "Hair_BuzzedFemale.gltf"
const HAIR_PARTED := HAIR_DIR + "Hair_SimpleParted.gltf"
const HAIR_BUZZED := HAIR_DIR + "Hair_Buzzed.gltf"
const HAIR_BEARD := HAIR_DIR + "Hair_Beard.gltf"

const OUTFIT_DIR := BASE + "modular_outfits/Exports/glTF (Godot-Unreal)/Outfits/"
const OUTFIT_M_PEASANT := OUTFIT_DIR + "Male_Peasant.gltf"
const OUTFIT_F_PEASANT := OUTFIT_DIR + "Female_Peasant.gltf"

const UAL1_RES := OUT_ANIM + "UAL1.res"
const UAL2_RES := OUT_ANIM + "UAL2.res"
const UAL1_RM_RES := OUT_ANIM + "UAL1_RM.res"
const UAL2_RM_RES := OUT_ANIM + "UAL2_RM.res"
const GALERIA_SCRIPT := "res://scripts/animation_showcase.gd"
const SHADER_SOMBRIO := "res://shaders/sombrio.gdshader"
# Pele neutra/escura dos sombrios e cor apenas da roupa intima.
const SOMBRIO_PELE := Color(0.32, 0.25, 0.45)
const SOMBRIO_ROUPA := Color(0.06, 0.08, 0.25)


func _init() -> void:
	_make_dirs()
	_extract_library(UAL1_PATH, UAL1_RES, "UAL1")
	_extract_library(UAL2_PATH, UAL2_RES, "UAL2")
	_extract_library(UAL1_RM_PATH, UAL1_RM_RES, "UAL1_RM")
	_extract_library(UAL2_RM_PATH, UAL2_RM_RES, "UAL2_RM")
	var races := _races()
	for race in races:
		_build_race(race)
	_build_gallery(races)
	_set_main_scene(OUT_SCENES + "character_gallery.tscn")
	print("\nBUILD CONCLUIDO")
	quit()


func _make_dirs() -> void:
	for dir in [OUT_CHAR, OUT_ANIM, OUT_SCENES]:
		DirAccess.make_dir_recursive_absolute(dir)


## Uma entrada por personagem. tom = null mantem o material original do pack.
## cabelo/barba/roupa sao GLTF cujo esqueleto de 65 ossos e igual ao dos corpos.
func _races() -> Array:
	return [
		{"id": "humano", "nome": "Humano", "genero": "Masculino", "modelo": MODEL_MALE,
			"escala": Vector3(1.0, 1.0, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.6,
			"cabelo": HAIR_PARTED},
		{"id": "humano", "nome": "Humano", "genero": "Feminino", "modelo": MODEL_FEMALE,
			"escala": Vector3(1.0, 1.0, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.6,
			"cabelo": HAIR_LONG},
		{"id": "elfo", "nome": "Elfo", "genero": "Masculino", "modelo": ELF_MODEL,
			"escala": Vector3(1.0, 1.02, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.55,
			"remover_chifres": true},
		{"id": "elfo", "nome": "Elfo", "genero": "Feminino", "modelo": ELF_F_MODEL,
			"escala": Vector3(1.0, 1.02, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.55,
			"remover_chifres": true},
		{"id": "anao", "nome": "Anão", "genero": "Masculino", "modelo": MODEL_MALE,
			"escala": Vector3(0.86, 0.72, 0.86), "tom": Color(0.86, 0.66, 0.5), "metalico": 0.05, "rugosidade": 0.75,
			"cabelo": HAIR_BUZZED, "barba": HAIR_BEARD},
		{"id": "anao", "nome": "Anão", "genero": "Feminino", "modelo": MODEL_FEMALE,
			"escala": Vector3(0.86, 0.72, 0.86), "tom": Color(0.86, 0.66, 0.5), "metalico": 0.05, "rugosidade": 0.75,
			"cabelo": HAIR_BUNS},
		{"id": "orc", "nome": "Orc", "genero": "Masculino", "modelo": ORC_MODEL,
			"escala": Vector3(1.08, 1.05, 1.08), "tom": null, "metalico": 0.0, "rugosidade": 0.7},
		{"id": "orc", "nome": "Orc", "genero": "Feminino", "modelo": ORC_F_MODEL,
			"escala": Vector3(1.08, 1.05, 1.08), "tom": null, "metalico": 0.0, "rugosidade": 0.7},
		{"id": "draconiano", "nome": "Draconiano", "genero": "Masculino", "modelo": MODEL_MALE,
			"escala": Vector3(1.06, 1.08, 1.06), "tom": Color(0.78, 0.13, 0.11), "metalico": 0.3, "rugosidade": 0.35,
			"adicionar_chifres": true, "cabelo": HAIR_BUZZED},
		{"id": "draconiano", "nome": "Draconiano", "genero": "Feminino", "modelo": MODEL_FEMALE,
			"escala": Vector3(1.06, 1.08, 1.06), "tom": Color(0.78, 0.13, 0.11), "metalico": 0.3, "rugosidade": 0.35,
			"adicionar_chifres": true, "cabelo": HAIR_BUZZED_FEMALE},
		{"id": "sombrio", "nome": "Sombrio", "genero": "Masculino", "modelo": MODEL_MALE,
			"escala": Vector3(1.0, 1.04, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.5,
			"cabelo": HAIR_PARTED, "sombrio": true},
		{"id": "sombrio", "nome": "Sombrio", "genero": "Feminino", "modelo": MODEL_FEMALE,
			"escala": Vector3(1.0, 1.04, 1.0), "tom": null, "metalico": 0.0, "rugosidade": 0.5,
			"cabelo": HAIR_LONG, "sombrio": true},
	]


func _file_stem(race: Dictionary) -> String:
	var sufixo := "masculino" if str(race["genero"]) == "Masculino" else "feminino"
	return str(race["id"]) + "_" + sufixo


func _extract_library(glb_path: String, out_path: String, lib_name: String) -> void:
	var scene: PackedScene = load(glb_path)
	if scene == null:
		push_error("Nao foi possivel carregar " + glb_path)
		return
	var inst: Node = scene.instantiate()
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		push_error("AnimationPlayer ausente em " + glb_path)
		inst.free()
		return
	var lib: AnimationLibrary = ap.get_animation_library("").duplicate(true)
	var err := ResourceSaver.save(lib, out_path)
	print("[ANIM] %s -> %s (%d animacoes, err %d)" % [lib_name, out_path, lib.get_animation_list().size(), err])
	inst.free()


func _build_race(race: Dictionary) -> void:
	var root := CharacterBody3D.new()
	root.name = str(race["nome"]) + "_" + str(race["genero"])

	var model_scene: PackedScene = load(race["modelo"])
	if model_scene == null:
		push_error("Modelo ausente: " + str(race["modelo"]))
		root.free()
		return
	var model: Node3D = model_scene.instantiate()
	model.name = "Modelo"
	model.scale = race["escala"]
	# Desvincula da cena importada para que a arvore completa seja salva na cena do personagem.
	model.scene_file_path = ""
	root.add_child(model)
	model.owner = root

	# Ajustes de chifres (o elfo do pack nasce com chifres separados).
	if race.get("remover_chifres", false):
		_remove_horns(model)
	if race.get("adicionar_chifres", false):
		_attach_horns(model)

	# O tom do corpo deve ser aplicado ANTES dos acessorios: os nomes das roupas
	# tambem contem "Body" e nao devem receber o tom da pele.
	if race["tom"] != null:
		_apply_tint(model, race["tom"], race["metalico"], race["rugosidade"])

	if race.get("sombrio", false):
		_apply_sombrio_shader(model)

	# Cabelo, barba e roupa: meshes com skin no mesmo esqueleto de 65 ossos.
	if race.has("cabelo"):
		_attach_meshes(model, str(race["cabelo"]), null)
	if race.has("barba"):
		_attach_meshes(model, str(race["barba"]), null)
	if race.has("roupa"):
		_attach_meshes(model, str(race["roupa"]), race.get("roupa_tom", null))

	_set_owner_recursive(model, root)

	var escala: Vector3 = race["escala"]
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35 * maxf(escala.x, escala.z)
	capsule.height = 1.8 * escala.y
	var collision := CollisionShape3D.new()
	collision.name = "Colisao"
	collision.shape = capsule
	collision.position = Vector3(0, capsule.height * 0.5, 0)
	root.add_child(collision)
	collision.owner = root

	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	ap.owner = root
	ap.root_node = ap.get_path_to(model)
	var libs := {
		"UAL1": UAL1_RES, "UAL2": UAL2_RES,
		"UAL1_RM": UAL1_RM_RES, "UAL2_RM": UAL2_RM_RES,
	}
	for lib_name in libs:
		var lib: AnimationLibrary = load(libs[lib_name])
		if lib != null:
			ap.add_animation_library(lib_name, lib)
	ap.autoplay = "UAL1/Idle"

	root.set_meta("raca", race["nome"])
	root.set_meta("genero", race["genero"])
	root.set_meta("modelo_origem", race["modelo"])
	root.set_meta("animacoes", ["UAL1", "UAL2", "UAL1_RM", "UAL2_RM"])

	var path: String = OUT_CHAR + str(race["id"]) + "/" + _file_stem(race) + ".tscn"
	DirAccess.make_dir_recursive_absolute(OUT_CHAR + str(race["id"]))
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	print("[RACA] %-22s -> %s (err %d)" % [root.name, path, err])
	root.free()


func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		_set_owner_recursive(child, owner_root)


## Remove o mesh de chifres do modelo (usado nos elfos).
func _remove_horns(model: Node) -> void:
	var horns: Node = model.find_child("*Horns*", true, false)
	if horns == null:
		return
	horns.get_parent().remove_child(horns)
	horns.free()
	print("[CHIFRES] removidos do elfo")


## Transplanta o mesh de chifres do elfo para o esqueleto de outra raca.
## Os esqueletos tem os mesmos 65 ossos, entao a skin funciona sem retargeting.
func _attach_horns(model: Node) -> void:
	var elf_scene: PackedScene = load(ELF_MODEL)
	var elf: Node = elf_scene.instantiate()
	var source := elf.find_child("*Horns*", true, false) as MeshInstance3D
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if source == null or skeleton == null:
		push_error("Nao foi possivel transplantar os chifres")
		elf.free()
		return
	source.get_parent().remove_child(source)
	source.owner = null
	skeleton.add_child(source)
	source.name = "Chifres"
	source.skeleton = NodePath("..")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.72, 0.6)
	mat.roughness = 0.55
	source.set_surface_override_material(0, mat)
	elf.free()
	print("[CHIFRES] adicionados ao draconiano")


## Transplanta todos os MeshInstance3D de um GLTF para o esqueleto do modelo.
## tint != null substitui a cor difusa do material (mantendo o normal map).
func _attach_meshes(model: Node, source_path: String, tint) -> void:
	var scene: PackedScene = load(source_path)
	if scene == null:
		push_error("Acessorio ausente: " + source_path)
		return
	var source: Node = scene.instantiate()
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		push_error("Esqueleto ausente no modelo")
		source.free()
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(source, meshes)
	for mesh in meshes:
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		skeleton.add_child(mesh)
		mesh.skeleton = NodePath("..")
		if tint is Color:
			_apply_material_color(mesh, tint)
	source.free()
	print("[ACESSORIO] %d mesh(es) de %s" % [meshes.size(), source_path.get_file()])


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)


func _apply_material_color(mesh: MeshInstance3D, color: Color) -> void:
	if mesh.mesh == null:
		return
	for i in mesh.mesh.get_surface_count():
		var original: Material = mesh.mesh.surface_get_material(i)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.0
		mat.roughness = 0.65
		if original is StandardMaterial3D:
			var std := original as StandardMaterial3D
			mat.normal_enabled = std.normal_enabled
			mat.normal_texture = std.normal_texture
		mesh.set_surface_override_material(i, mat)


## Aplica o shader dos sombrios no mesh do corpo: pele neutra/escura e apenas a
## roupa intima em azul-escuro (classificada pela cor da textura do pack).
func _apply_sombrio_shader(model: Node) -> void:
	var shader: Shader = load(SHADER_SOMBRIO)
	if shader == null:
		push_error("Shader dos sombrios ausente")
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	for mesh in meshes:
		var lower := mesh.name.to_lower()
		if mesh.mesh == null or not (lower.contains("body") or lower.contains("super")):
			continue
		for i in mesh.mesh.get_surface_count():
			var original: Material = mesh.mesh.surface_get_material(i)
			if not (original is StandardMaterial3D):
				continue
			var std := original as StandardMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("albedo_tex", std.albedo_texture)
			mat.set_shader_parameter("normal_tex", std.normal_texture)
			mat.set_shader_parameter("roughness_tex", std.roughness_texture)
			mat.set_shader_parameter("cor_pele", SOMBRIO_PELE)
			mat.set_shader_parameter("cor_roupa", SOMBRIO_ROUPA)
			mesh.set_surface_override_material(i, mat)
		print("[SOMBRIO] shader aplicado em ", mesh.name)


func _apply_tint(node: Node, tint: Color, metallic: float, roughness: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var lower := mi.name.to_lower()
		if mi.mesh != null and (lower.contains("body") or lower.contains("super")):
			for i in mi.mesh.get_surface_count():
				var current: Material = mi.get_surface_override_material(i)
				if current == null:
					current = mi.mesh.surface_get_material(i)
				var std: StandardMaterial3D
				if current is StandardMaterial3D:
					std = (current as StandardMaterial3D).duplicate() as StandardMaterial3D
				else:
					std = StandardMaterial3D.new()
				std.albedo_color = tint
				std.metallic = metallic
				std.roughness = roughness
				mi.set_surface_override_material(i, std)
	for child in node.get_children():
		_apply_tint(child, tint, metallic, roughness)


func _build_gallery(races: Array) -> void:
	var root := Node3D.new()
	root.name = "CharacterGallery"
	root.set_script(load(GALERIA_SCRIPT))

	var ground := MeshInstance3D.new()
	ground.name = "Chao"
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.2, 0.22, 0.26)
	ground_mat.roughness = 1.0
	ground.material_override = ground_mat
	root.add_child(ground)
	ground.owner = root

	var light := DirectionalLight3D.new()
	light.name = "LuzPrincipal"
	light.rotation_degrees = Vector3(-50, -30, 0)
	light.light_energy = 1.1
	light.shadow_enabled = true
	root.add_child(light)
	light.owner = root

	var world := WorldEnvironment.new()
	world.name = "Ambiente"
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	root.add_child(world)
	world.owner = root

	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	root.add_child(camera)
	camera.owner = root
	camera.look_at_from_position(Vector3(0, 2.8, 8.8), Vector3(0, 0.95, -1.0), Vector3.UP)

	# 6 colunas (uma raca por coluna) x 2 linhas (masculino na frente, feminino atras).
	var colunas := 6
	var espacamento := 1.75
	for i in races.size():
		var race: Dictionary = races[i]
		var coluna := i % colunas
		var linha := floori(float(i) / colunas)
		var x := (coluna - (colunas - 1) / 2.0) * espacamento
		var z := -linha * 2.1
		var scene: PackedScene = load(OUT_CHAR + str(race["id"]) + "/" + _file_stem(race) + ".tscn")
		if scene == null:
			continue
		var inst: Node3D = scene.instantiate()
		inst.name = "Personagem_%d" % i
		inst.position = Vector3(x, 0, z)
		root.add_child(inst)
		inst.owner = root

		var label := Label3D.new()
		label.name = "Legenda_%d" % i
		label.text = "%s %s" % [race["nome"], race["genero"]]
		label.font_size = 36
		label.pixel_size = 0.0035
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(x, 2.05, z)
		root.add_child(label)
		label.owner = root

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT_SCENES + "character_gallery.tscn")
	print("[GALERIA] %s (err %d)" % [OUT_SCENES + "character_gallery.tscn", err])
	root.free()


func _set_main_scene(path: String) -> void:
	ProjectSettings.set_setting("application/run/main_scene", path)
	var err := ProjectSettings.save()
	print("[PROJETO] main_scene = %s (err %d)" % [path, err])
