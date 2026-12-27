extends Control
## Emblema vetorial de Aethra: losango dourado com o "A" e uma gema azul.
## Desenhado em codigo para nao depender de importacao de imagem.

const TAMANHO := Vector2(170, 170)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = TAMANHO


func _draw() -> void:
	var centro := size * 0.5
	var raio := minf(size.x, size.y) * 0.48
	var ouro := AethraTheme.GOLD
	var ouro_claro := AethraTheme.GOLD_BRIGHT
	var azul := AethraTheme.AZURE

	var externo := PackedVector2Array([
		centro + Vector2(0, -raio), centro + Vector2(raio, 0),
		centro + Vector2(0, raio), centro + Vector2(-raio, 0),
	])
	draw_colored_polygon(externo, Color(0.03, 0.035, 0.05, 0.92))
	var contorno := externo.duplicate()
	contorno.append(externo[0])
	draw_polyline(contorno, ouro, 3.0, true)

	var interno := PackedVector2Array([
		centro + Vector2(0, -raio * 0.78), centro + Vector2(raio * 0.78, 0),
		centro + Vector2(0, raio * 0.78), centro + Vector2(-raio * 0.78, 0),
	])
	var interno_contorno := interno.duplicate()
	interno_contorno.append(interno[0])
	draw_polyline(interno_contorno, Color(ouro, 0.45), 1.5, true)

	# Letra A estilizada.
	var base_y := centro.y + raio * 0.45
	var topo := centro + Vector2(0, -raio * 0.5)
	var esq := Vector2(centro.x - raio * 0.42, base_y)
	var dir := Vector2(centro.x + raio * 0.42, base_y)
	var meio := Vector2(centro.x, base_y - raio * 0.40)
	draw_line(topo, esq, ouro_claro, 9.0, true)
	draw_line(topo, dir, ouro_claro, 9.0, true)
	draw_line(meio + Vector2(-raio * 0.22, 0), meio + Vector2(raio * 0.22, 0), ouro_claro, 7.0, true)

	# Gema.
	var gema := centro + Vector2(0, -raio * 0.62)
	draw_circle(gema, raio * 0.09, azul)
	draw_circle(gema + Vector2(-raio * 0.02, -raio * 0.02), raio * 0.035, Color(0.85, 0.93, 1.0))
