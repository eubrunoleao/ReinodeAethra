@tool
extends SceneTree
## Analisa as texturas do corpo dos sombrios: separa pixels de pele x roupa
## e grava uma mascara visual para inspecao.

const TEXTURAS := {
	"masculino": "res://assets/packs/universal_base_characters/Base Characters/Godot - UE/T_Superhero_Male_Dark.png",
	"feminino": "res://assets/packs/universal_base_characters/Base Characters/Godot - UE/T_Superhero_Female_Dark_BaseColor.png",
}
const SAIDA := "res://tools/analysis/"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(SAIDA)
	for genero in TEXTURAS:
		var caminho: String = TEXTURAS[genero]
		var img := Image.load_from_file(ProjectSettings.globalize_path(caminho))
		if img == null:
			print("FALHA: ", caminho)
			continue
		img.convert(Image.FORMAT_RGBA8)
		print("\n== %s  %dx%d  formato %d" % [genero, img.get_width(), img.get_height(), img.get_format()])

		var contagem := {}
		var total := 0
		var pele := 0
		var mascara := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a < 0.5:
					mascara.set_pixel(x, y, Color(1, 0, 1))
					continue
				total += 1
				var chave := Vector3i(int(c.r * 15.0), int(c.g * 15.0), int(c.b * 15.0))
				contagem[chave] = contagem.get(chave, 0) + 1
				var hsv := _hsv(c)
				if _e_pele(hsv):
					pele += 1
					mascara.set_pixel(x, y, Color(1, 1, 1))
				else:
					mascara.set_pixel(x, y, Color(0.15, 0.15, 0.15))

		var chaves := contagem.keys()
		chaves.sort_custom(func(a, b): return contagem[a] > contagem[b])
		print("cores dominantes (RGB aproximado, %% do total):")
		for i in mini(chaves.size(), 18):
			var k: Vector3i = chaves[i]
			var c := Color(k.x / 15.0, k.y / 15.0, k.z / 15.0)
			var hsv := _hsv(c)
			print("  %s  %5.2f%%  h=%.3f s=%.3f v=%.3f" % [
				str(c), 100.0 * contagem[k] / total, hsv.x, hsv.y, hsv.z])
		var pct := 100.0 * pele / maxi(total, 1)
		print("pele pela regra atual: %.1f%% do corpo" % pct)
		var out: String = SAIDA + "mascara_" + str(genero) + ".png"
		mascara.save_png(out)
		print("mascara salva em ", out)
	quit()


func _e_pele(hsv: Vector3) -> bool:
	return hsv.x >= 0.02 and hsv.x <= 0.12 and hsv.y >= 0.12 and hsv.y <= 0.8 and hsv.z >= 0.2


func _hsv(c: Color) -> Vector3:
	var maxc := maxf(c.r, maxf(c.g, c.b))
	var minc := minf(c.r, minf(c.g, c.b))
	var delta := maxc - minc
	var h := 0.0
	if delta > 0.00001:
		if maxc == c.r:
			h = fmod((c.g - c.b) / delta, 6.0)
		elif maxc == c.g:
			h = (c.b - c.r) / delta + 2.0
		else:
			h = (c.r - c.g) / delta + 4.0
		h /= 6.0
		if h < 0.0:
			h += 1.0
	var s := 0.0 if maxc <= 0.00001 else delta / maxc
	return Vector3(h, s, maxc)
