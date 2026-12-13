extends CanvasLayer
## Mapamundi do continente (tecla M): imagem gerada do WorldMap,
## marcadores dos assentamentos e seta azul com a posição do jogador.

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")

## Letra exibida sobre cada território no mapamundi.
const TERRITORY_LETTERS := {
	&"humano": "H", &"draconiano": "D", &"elfo": "E",
	&"anao": "A", &"orc": "O", &"sombrio": "S",
}

var world_map
var player: Node3D

var _root: Control
var _map_rect: TextureRect
var _arrow: Arrow
var _origin: Vector2 = Vector2.ZERO
var _extent: Vector2 = Vector2.ONE

class Arrow:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0, -14), Vector2(9, 11), Vector2(0, 5), Vector2(-9, 11),
		])
		draw_colored_polygon(pts, Color(0.22, 0.58, 1.0, 0.95))
		var outline := PackedVector2Array([
			Vector2(0, -14), Vector2(9, 11), Vector2(0, 5), Vector2(-9, 11), Vector2(0, -14),
		])
		draw_polyline(outline, Color(0.8, 0.92, 1.0), 1.5)

	func set_heading(rad: float) -> void:
		rotation = rad

class Dots:
	extends Control

	var norm_points: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for np in norm_points:
			var p: Vector2 = Vector2(np) * size
			draw_circle(p, 4.0, Color(1.0, 0.86, 0.35, 0.95))
			draw_circle(p, 2.0, Color(0.25, 0.2, 0.1, 0.9))

func setup(map, p_player: Node3D) -> void:
	world_map = map
	player = p_player
	_origin = map.origin
	_extent = Vector2(map.config.world_width, map.config.world_depth)
	_build_ui()

func _build_ui() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.07, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "AETHRA  ·  Mapa do Continente"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vb.add_child(title)

	_map_rect = TextureRect.new()
	_map_rect.custom_minimum_size = Vector2(760, 532)
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_map_rect.texture = ImageTexture.create_from_image(world_map.build_map_image())
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_map_rect)

	var dots := Dots.new()
	dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	for def in SETTLEMENTS.settlements():
		var pos: Vector2 = def["pos"]
		dots.norm_points.append(Vector2((pos.x - _origin.x) / _extent.x, (pos.y - _origin.y) / _extent.y))
	_map_rect.add_child(dots)

	_arrow = Arrow.new()
	_arrow.custom_minimum_size = Vector2.ZERO
	_map_rect.add_child(_arrow)
	_add_territory_letters()

	var legend := Label.new()
	legend.text = "Seta azul: você   ·   Pontos dourados: cidades e vilarejos   ·   %s: fechar" % Settings.key_label(&"map")
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 13)
	legend.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))
	vb.add_child(legend)
	_add_territory_legend(vb)

## Letra de cada território sobre o mapa: H, D, E, A, O, S.
func _add_territory_letters() -> void:
	var centroids: Dictionary = world_map.territory_centroids()
	var map_size: Vector2 = _map_rect.custom_minimum_size
	for b in world_map.config.biomes:
		var center: Vector2 = centroids.get(b.id, b.center)
		var norm := Vector2((center.x - _origin.x) / _extent.x, (center.y - _origin.y) / _extent.y)
		var l := Label.new()
		l.text = TERRITORY_LETTERS.get(b.id, "?")
		l.size = Vector2(56, 56)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 38)
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.98))
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.07, 0.95))
		l.add_theme_constant_override("outline_size", 7)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.position = norm * map_size - l.size * 0.5
		_map_rect.add_child(l)

## Legenda dos seis territórios com a cor de cada nação.
func _add_territory_legend(vb: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	for b in world_map.config.biomes:
		var l := Label.new()
		l.text = "■ " + b.display_name
		l.add_theme_color_override("font_color", b.color_primary.lightened(0.15))
		l.add_theme_font_size_override("font_size", 14)
		row.add_child(l)
	vb.add_child(row)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		_root.visible = not _root.visible
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if _root == null or not _root.visible or player == null:
		return
	var p := player.global_position
	var norm := Vector2((p.x - _origin.x) / _extent.x, (p.z - _origin.y) / _extent.y)
	norm = norm.clamp(Vector2.ZERO, Vector2.ONE)
	_arrow.position = norm * _map_rect.size
	var dir = player.get("facing_dir")
	if dir is Vector3 and (dir as Vector3).length_squared() > 0.01:
		var d: Vector3 = dir
		# No mapa o "norte" é para cima: ângulo a partir de -Z.
		_arrow.set_heading(atan2(d.x, -d.z))
