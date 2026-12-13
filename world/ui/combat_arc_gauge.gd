class_name CombatArcGauge
extends Control
## Arcos semicirculares de vida (esquerda) e mana (direita) ao redor do
## retrato. Desenha apenas as proporções: sem percentuais textuais.

var health_ratio := 1.0:
	set(value):
		health_ratio = clampf(value, 0.0, 1.0)
		queue_redraw()
var mana_ratio := 1.0:
	set(value):
		mana_ratio = clampf(value, 0.0, 1.0)
		queue_redraw()
var health_color := Color(0.84, 0.22, 0.28):
	set(value):
		health_color = value
		queue_redraw()
var mana_color := Color(0.32, 0.58, 0.98):
	set(value):
		mana_color = value
		queue_redraw()
var background_color := Color(0.06, 0.07, 0.11, 0.92):
	set(value):
		background_color = value
		queue_redraw()
var stroke := 8.0:
	set(value):
		stroke = value
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - stroke * 0.5
	if radius <= 1.0:
		return
	# Vida: metade esquerda (baixo -> esquerda -> topo).
	draw_arc(center, radius, PI * 0.5, PI * 1.5, 72, background_color, stroke, true)
	draw_arc(center, radius, PI * 0.5, PI * 0.5 + PI * health_ratio, 72, health_color, stroke, true)
	# Mana: metade direita (topo -> direita -> baixo).
	draw_arc(center, radius, -PI * 0.5, PI * 0.5, 72, background_color, stroke, true)
	draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + PI * mana_ratio, 72, mana_color, stroke, true)
