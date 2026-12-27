extends Node
## Utilitário de preparação: copia os packs originais (somente leitura) para
## res://assets/packs. Roda uma vez via Godot e encerra.
## Os arquivos originais em C:/IA Local/Packs nunca são modificados.

const SRC := "C:/IA Local/Packs/"
const DST := "res://assets/packs/"

const JOBS := [
	["Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/glTF", "medieval_village/glTF"],
	["Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/Textures", "medieval_village/Textures"],
	["Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/License_Standard.txt", "medieval_village/License_Standard.txt"],
	["Stylized Nature MegaKit[Standard]/glTF", "nature_stylized/glTF"],
	["Stylized Nature MegaKit[Standard]/Textures", "nature_stylized/Textures"],
	["Stylized Nature MegaKit[Standard]/License_Standard.txt", "nature_stylized/License_Standard.txt"],
	["Ultimate Stylized Nature - May 2022-20261206T011806Z-1-001/Ultimate Stylized Nature - May 2022/glTF", "nature_ultimate/glTF"],
	["Ultimate Stylized Nature - May 2022-20261206T011806Z-1-001/Ultimate Stylized Nature - May 2022/FBX", "nature_ultimate/FBX"],
	["Ultimate Stylized Nature - May 2022-20261206T011806Z-1-001/Ultimate Stylized Nature - May 2022/Textures", "nature_ultimate/Textures"],
	["Ultimate Stylized Nature - May 2022-20261206T011806Z-1-001/Ultimate Stylized Nature - May 2022/License.txt", "nature_ultimate/License.txt"],
	["Bestiary - Dungeon Monsters Kit[Standard]/Bestiary - Dungeon Monsters Kit[Standard]/Exports/GLB (Godot-Unreal)", "bestiary/GLB"],
	["Bestiary - Dungeon Monsters Kit[Standard]/Bestiary - Dungeon Monsters Kit[Standard]/Textures", "bestiary/Textures"],
	["Bestiary - Dungeon Monsters Kit[Standard]/Bestiary - Dungeon Monsters Kit[Standard]/License_Standard.txt", "bestiary/License_Standard.txt"],
	["reinos_e_campos_humanos_babylon/assets", "human_realm"],
	["reinos_e_campos_humanos_babylon/reinos_e_campos_config.json", "human_realm/reinos_e_campos_config.json"],
	["reinos_e_campos_humanos_babylon/LEIA-ME.md", "human_realm/LEIA-ME.md"],
	["C:/IA Local/Efeitos/PixelDreamer_Arcane_VFX_Free_Godot4/addons/pd_arcane_vfx", "efeitos/arcane"],
	["C:/IA Local/Efeitos/PixelDreamer_Arcane_VFX_Free_Godot4/README.txt", "efeitos/arcane/README.txt"],
	["C:/IA Local/Efeitos/PixelDreamer_Arcane_VFX_Free_Godot4/LICENSE.txt", "efeitos/arcane/LICENSE.txt"],
	["C:/IA Local/Efeitos/Tidebone_BuffShieldFX_Godot4_Lite_v1.0/BuffShieldFX_Godot4_Lite/tidebone/buff_shield_fx", "efeitos/buff_shield"],
	["C:/IA Local/Efeitos/Tidebone_BuffShieldFX_Godot4_Lite_v1.0/BuffShieldFX_Godot4_Lite/README.md", "efeitos/buff_shield/README.md"],
	["C:/IA Local/Efeitos/Tidebone_BuffShieldFX_Godot4_Lite_v1.0/BuffShieldFX_Godot4_Lite/LICENSE.txt", "efeitos/buff_shield/LICENSE.txt"],
	["C:/IA Local/Efeitos/Tidebone_HealingMagicFX_Godot4_Lite_v1.0/HealingMagicFX_Godot4_Lite/tidebone/heal_magic_fx", "efeitos/healing"],
	["C:/IA Local/Efeitos/Tidebone_HealingMagicFX_Godot4_Lite_v1.0/HealingMagicFX_Godot4_Lite/README.md", "efeitos/healing/README.md"],
	["C:/IA Local/Efeitos/Tidebone_HealingMagicFX_Godot4_Lite_v1.0/HealingMagicFX_Godot4_Lite/LICENSE.txt", "efeitos/healing/LICENSE.txt"],
	["C:/IA Local/Efeitos/TinyLanternGlowVFX_v1.0/TinyLanternGlowVFX/addons/stylized_vfx", "efeitos/stylized"],
	["C:/IA Local/Efeitos/TinyLanternGlowVFX_v1.0/TinyLanternGlowVFX/examples", "efeitos/stylized/examples"],
	["C:/IA Local/Efeitos/TinyLanternGlowVFX_v1.0/TinyLanternGlowVFX/README.md", "efeitos/stylized/README.md"],
	["C:/IA Local/Efeitos/TinyLanternGlowVFX_v1.0/TinyLanternGlowVFX/LICENSE.txt", "efeitos/stylized/LICENSE.txt"],
	["C:/IA Local/Efeitos/TinyLanternGlowVFX_v1.0/TinyLanternGlowVFX/CHANGELOG.md", "efeitos/stylized/CHANGELOG.md"],
]

var _copied := 0
var _failed := 0

func _ready() -> void:
	for job in JOBS:
		var raw: String = job[0]
		var src: String = raw if raw.contains(":/") else SRC + raw
		var dst: String = DST + job[1]
		if DirAccess.dir_exists_absolute(src):
			_copy_dir(src, dst)
		else:
			_copy_file(src, dst)
	print("STAGE_DONE copied=%d failed=%d" % [_copied, _failed])
	get_tree().quit()

func _copy_dir(src: String, dst: String) -> void:
	var d := DirAccess.open(src)
	if d == null:
		push_warning("Fonte ausente: " + src)
		_failed += 1
		return
	DirAccess.make_dir_recursive_absolute(dst)
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n != "." and n != "..":
			var sp := src.path_join(n)
			var dp := dst.path_join(n)
			if d.current_is_dir():
				_copy_dir(sp, dp)
			else:
				_copy_file(sp, dp)
		n = d.get_next()
	d.list_dir_end()

func _copy_file(src: String, dst: String) -> void:
	# Metadados de importação de outros projetos não servem aqui.
	if dst.ends_with(".import"):
		return
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	if FileAccess.file_exists(dst):
		DirAccess.remove_absolute(dst)
	var err := DirAccess.copy_absolute(src, dst)
	if err == OK:
		_copied += 1
	else:
		_failed += 1
		push_warning("Falha ao copiar %s (%d)" % [src, err])
