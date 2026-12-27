class_name WorldPBR
extends RefCounted
## Cache compartilhado de materiais PBR triplanares usando as texturas reais do kit medieval
## (pedra, reboco, madeira, telha, tijolo e metal), evitando criar duplicatas na GPU e
## elevando o acabamento visual das construções procedurais do continente.

const BASE := "res://assets/packs/medieval_village/glTF/"

static var _tex_cache: Dictionary = {}

static func _load_tex(file: String) -> Texture2D:
	if _tex_cache.has(file):
		return _tex_cache[file] as Texture2D
	var path := BASE + file
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	_tex_cache[file] = tex
	return tex

static func make(kind: String, tint: Color = Color.WHITE, rough: float = 0.88,
		met: float = 0.0, uv_scale: float = 0.32) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = met
	var albedo_f := ""
	var normal_f := ""
	var rough_f := ""
	match kind:
		"stone":
			albedo_f = "T_RockTrim_BaseColor.png"
			normal_f = "T_RockTrim_Normal.png"
		"brick":
			albedo_f = "T_UnevenBrick_BaseColor.png"
			normal_f = "T_UnevenBrick_Normal.png"
			rough_f = "T_UnevenBrick_Roughness.png"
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
	if albedo_f != "":
		var at := _load_tex(albedo_f)
		if at != null:
			m.albedo_texture = at
			m.uv1_triplanar = true
			m.uv1_world_triplanar = false
			m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if normal_f != "":
		var nt := _load_tex(normal_f)
		if nt != null:
			m.normal_enabled = true
			m.normal_texture = nt
			m.normal_scale = 0.65
	if rough_f != "":
		var rt := _load_tex(rough_f)
		if rt != null:
			m.roughness_texture = rt
	return m
