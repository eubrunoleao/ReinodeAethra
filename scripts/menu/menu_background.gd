extends Control
## Fundo do menu: gradiente radial escuro com brilho dourado e particulas lentas.
## Leve de proposito: nada de 3D no menu.

var _pontos: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var gradiente := Gradient.new()
	gradiente.set_color(0, Color(0.05, 0.06, 0.10))
	gradiente.set_color(1, AethraTheme.BG_DEEP)
	gradiente.add_point(0.55, Color(0.08, 0.065, 0.035))

	var textura := GradientTexture2D.new()
	textura.gradient = gradiente
	textura.fill = GradientTexture2D.FILL_RADIAL
	textura.fill_from = Vector2(0.5, 0.08)
	textura.fill_to = Vector2(0.5, 0.95)
	textura.width = 512
	textura.height = 512

	var fundo := TextureRect.new()
	fundo.texture = textura
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_SCALE
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)

	var rng := RandomNumberGenerator.new()
	rng.seed = 8421
	for i in 48:
		_pontos.append({
			"pos": Vector2(rng.randf(), rng.randf()),
			"vel": rng.randf_range(0.006, 0.022),
			"raio": rng.randf_range(0.8, 2.4),
			"alfa": rng.randf_range(0.12, 0.5),
			"fase": rng.randf_range(0.0, TAU),
		})


func _process(delta: float) -> void:
	for ponto in _pontos:
		var pos: Vector2 = ponto["pos"]
		pos.y -= float(ponto["vel"]) * delta
		if pos.y < -0.02:
			pos.y = 1.02
		ponto["pos"] = pos
	queue_redraw()


func _draw() -> void:
	var tamanho := get_rect().size
	for ponto in _pontos:
		var pos: Vector2 = ponto["pos"]
		var cintilar := 0.6 + 0.4 * sin(float(ponto["fase"]) + pos.y * 20.0)
		var alfa := float(ponto["alfa"]) * cintilar
		draw_circle(pos * tamanho, float(ponto["raio"]), Color(AethraTheme.GOLD, alfa))
