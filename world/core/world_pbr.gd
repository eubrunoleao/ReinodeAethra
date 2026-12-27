class_name WorldPBR
extends RefCounted
## Cache compartilhado de materiais PBR triplanares usando as texturas reais do kit medieval
## (pedra, reboco, madeira, telha, tijolo e metal), evitando criar duplicatas na GPU e
## elevando o acabamento visual das construções procedurais do continente.

const BASE := "res://assets/packs/medieval_village/glTF/"
const NATURE := "res://assets/packs/nature_stylized/glTF/"

static var _tex_cache: Dictionary = {}

static func _load_tex(file: String, base_dir: String = BASE) -> Texture2D:
	var key := base_dir + file
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(key):
		tex = ResourceLoader.load(key) as Texture2D
	_tex_cache[key] = tex
	return tex

static func make(kind: String, tint: Color = Color.WHITE, rough: float = 0.88,
		met: float = 0.0, uv_scale: float = 0.32) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = met
	var base_dir := BASE
	var albedo_f := ""
	var normal_f := ""
	var rough_f := ""
	var n_scale := 0.72
	match kind:
		"stone":
			albedo_f = "T_RockTrim_BaseColor.png"
			normal_f = "T_RockTrim_Normal.png"
			n_scale = 0.82
		"brick":
			albedo_f = "T_UnevenBrick_BaseColor.png"
			normal_f = "T_UnevenBrick_Normal.png"
			rough_f = "T_UnevenBrick_Roughness.png"
			n_scale = 0.78
		"plaster":
			albedo_f = "T_Plaster_BaseColor.png"
			normal_f = "T_Plaster_Normal.png"
		"wood":
			albedo_f = "T_WoodTrim_BaseColor.png"
			normal_f = "T_WoodTrim_Normal.png"
			rough_f = "T_WoodTrim_Roughness.png"
		"roof":
			albedo_f = "T_RoundTiles_BaseColor.png"
			normal_f = "T_RoundTiles_Normal.png"
			rough_f = "T_RoundTiles_Roughness.png"
		"metal":
			albedo_f = "T_MetalOrnaments_BaseColor.png"
			rough_f = "T_MetalOrnaments_Roughness.png"
		"bark":
			base_dir = NATURE
			albedo_f = "Bark_TwistedTree.png"
			normal_f = "Bark_TwistedTree_Normal.png"
			n_scale = 0.95
		"bark_smooth":
			base_dir = NATURE
			albedo_f = "Bark_NormalTree.png"
			normal_f = "Bark_NormalTree_Normal.png"
			n_scale = 0.85
		"leaves":
			base_dir = NATURE
			albedo_f = "Leaves_NormalTree_C.png"
			n_scale = 0.45
		"rock_nature":
			base_dir = NATURE
			albedo_f = "Rocks_Diffuse.png"
			n_scale = 0.75
	if albedo_f != "":
		var at := _load_tex(albedo_f, base_dir)
		if at != null:
			m.albedo_texture = at
			m.uv1_triplanar = true
			m.uv1_world_triplanar = false
			m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if normal_f != "":
		var nt := _load_tex(normal_f, base_dir)
		if nt != null:
			m.normal_enabled = true
			m.normal_texture = nt
			m.normal_scale = n_scale
	if rough_f != "":
		var rt := _load_tex(rough_f, base_dir)
		if rt != null:
			m.roughness_texture = rt
	return m
