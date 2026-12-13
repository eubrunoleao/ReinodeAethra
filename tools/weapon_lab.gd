extends Node3D
## Laboratório visual de empunhadura.
##
## Instancia o personagem real, usa o WeaponAttachment de produção e salva
## capturas em res://docs/weapon_lab/ (folha de contato 3x3 + imagens).
##
## Execução: iniciar a cena res://tools/weapon_lab.tscn.

const CHARACTER := "res://characters/humano/humano_masculino.tscn"
const OUT_DIR := "res://docs/weapon_lab"
const FAMILIES := ["espada", "arco", "manoplas", "foice", "martelo",
	"clava", "adagas", "varinha", "tridente"]
const CELL := Vector2i(480, 270)
const COLUMNS := 3

var character: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var camera: Camera3D
var attachment: WeaponAttachment

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	character = load(CHARACTER).instantiate()
	add_child(character)
	skeleton = _find_node(character, "Skeleton3D") as Skeleton3D
	anim = _find_node(character, "AnimationPlayer") as AnimationPlayer
	attachment = WeaponAttachment.new()
	attachment.name = "WeaponAttachment"
	character.add_child(attachment)
	attachment.setup(character, PlayerProfile.new())
	camera = Camera3D.new()
	camera.fov = 35.0
	camera.near = 0.02
	add_child(camera)
	camera.current = true
	await _frames(4)

	var rows := int(ceil(float(FAMILIES.size()) / COLUMNS))
	var sheet := Image.create(CELL.x * COLUMNS, CELL.y * rows, false, Image.FORMAT_RGBA8)
	for index in FAMILIES.size():
		var family: String = FAMILIES[index]
		_play_pose(family)
		attachment.set_weapon(family)
		await _frames(6)
		_frame_camera(family)
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		if shot == null:
			continue
		shot.save_png("%s/%s.png" % [OUT_DIR, family])
		shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		shot.convert(Image.FORMAT_RGBA8)
		var row := floori(float(index) / float(COLUMNS))
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL),
			Vector2i((index % COLUMNS) * CELL.x, row * CELL.y))
	sheet.save_png(OUT_DIR + "/contato.png")
	print("WEAPON_LAB_OK")
	get_tree().quit()

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.86)
	env.ambient_light_energy = 1.1
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.55
	add_child(fill)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _find_node(node: Node, name_fragment: String) -> Node:
	if node.name.contains(name_fragment):
		return node
	for child in node.get_children():
		var found := _find_node(child, name_fragment)
		if found != null:
			return found
	return null

func _play_pose(family: String) -> void:
	if anim == null:
		return
	var wanted := "UAL1/Sword_Idle"
	if family == "manoplas":
		wanted = "UAL1/Punch_Jab"
	elif family == "arco":
		wanted = "UAL2/OverhandThrow"
	if anim.has_animation(wanted):
		anim.play(wanted, 0.1)
		# Quase parado, mas ainda avançando: SkeletonModifier3D só roda no advance.
		anim.speed_scale = 0.001

func _frame_camera(family: String) -> void:
	var def: Dictionary = WeaponAttachment.GRIPS.get(family, {})
	var hand := str(def.get("hand", "hand_r"))
	var bone := skeleton.find_bone(hand)
	if bone < 0:
		bone = skeleton.find_bone("hand_r")
	var xform := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
	var target := xform.origin
	camera.global_position = target + Vector3(0.42, 0.18, 0.46)
	camera.look_at(target, Vector3.UP)
