class_name WorldHudExtras
extends CanvasLayer
## Complementos de navegação do MMO:
## 1. Minimapa compacto no canto superior esquerdo (livre de sobreposição com o HUD de combate),
##    mostrando terreno, estradas, rios, cidades próximas, seta do jogador, zona segura/PvP e relógio.
## 2. Banner cinematográfico no topo-centro ao entrar em uma cidade ou novo território.

const MINIMAP_SIZE := 148.0
## Metros de mundo cobertos pela janela do minimapa (lado a lado).
const MINIMAP_SPAN_M := 1600.0

var world_map: WorldMap
var player: Node3D
var atmosphere

var _map_tex: ImageTexture
var _mini_img: TextureRect
var _mini_arrow: Control
var _zone_label: Label
var _clock_label: Label

var _banner_box: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween

class MiniArrow:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0, -7), Vector2(5, 6), Vector2(0, 3), Vector2(-5, 6),
		])
		draw_colored_polygon(pts, Color(0.25, 0.65, 1.0, 0.98))
		draw_polyline(PackedVector2Array([
			Vector2(0, -7), Vector2(5, 6), Vector2(0, 3), Vector2(-5, 6), Vector2(0, -7),
		]), Color(0.92, 0.97, 1.0), 1.2)

func setup(p_map: WorldMap, p_player: Node3D, p_atmo, p_tex: ImageTexture) -> void:
	world_map = p_map
	player = p_player
	atmosphere = p_atmo
	_map_tex = p_tex
	layer = 2
	_build_minimap()
	_build_region_banner()
	if atmosphere != null:
		atmosphere.region_changed.connect(_on_region_changed)

func _build_minimap() -> void:
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.offset_left = 14
	frame.offset_top = 14
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.08, 0.78)
	style.border_color = Color(0.65, 0.72, 0.85, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(vb)

	var clip := Control.new()
	clip.custom_minimum_size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(clip)

	_mini_img = TextureRect.new()
	_mini_img.texture = _map_tex
	_mini_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_img.stretch_mode = TextureRect.STRETCH_SCALE
	var px_per_m := MINIMAP_SIZE / MINIMAP_SPAN_M
	_mini_img.size = Vector2(world_map.config.world_width * px_per_m, world_map.config.world_depth * px_per_m)
	_mini_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(_mini_img)

	# Rótulo discreto de Norte no topo do minimapa.
	var north := Label.new()
	north.text = "N"
	north.position = Vector2(MINIMAP_SIZE * 0.5 - 6.0, 2.0)
	north.add_theme_font_size_override("font_size", 10)
	north.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
	north.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	north.add_theme_constant_override("outline_size", 3)
	north.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(north)

	_mini_arrow = MiniArrow.new()
	_mini_arrow.position = Vector2(MINIMAP_SIZE * 0.5, MINIMAP_SIZE * 0.5)
	clip.add_child(_mini_arrow)

	var info_row := HBoxContainer.new()
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(info_row)

	_zone_label = Label.new()
	_zone_label.text = "Zona Segura"
	_zone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zone_label.add_theme_font_size_override("font_size", 10)
	_zone_label.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
	_zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_zone_label)

	_clock_label = Label.new()
	_clock_label.text = "09:00"
	_clock_label.add_theme_font_size_override("font_size", 10)
	_clock_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95))
	_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_clock_label)

func _build_region_banner() -> void:
	_banner_box = VBoxContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -260
	_banner_box.offset_right = 260
	_banner_box.offset_top = 28
	_banner_box.offset_bottom = 96
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	add_child(_banner_box)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 26)
	_banner_title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	_banner_title.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.92))
	_banner_title.add_theme_constant_override("outline_size", 6)
	_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 13)
	_banner_sub.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	_banner_sub.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.90))
	_banner_sub.add_theme_constant_override("outline_size", 4)
	_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.add_child(_banner_sub)

func _on_region_changed(title: String, subtitle: String, is_safe: bool) -> void:
	if _zone_label != null:
		_zone_label.text = "Zona Segura" if is_safe else "Zona PvP"
		_zone_label.add_theme_color_override("font_color",
			Color(0.45, 0.92, 0.62) if is_safe else Color(1.0, 0.52, 0.42))
	if _banner_box == null:
		return
	_banner_title.text = title
	_banner_sub.text = subtitle
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_box.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_box, "modulate:a", 1.0, 0.45)
	_banner_tween.tween_interval(2.6)
	_banner_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.9)

func _process(_delta: float) -> void:
	if player == null or world_map == null or _mini_img == null:
		return
	var p := player.global_position
	var px_per_m := MINIMAP_SIZE / MINIMAP_SPAN_M
	var map_x := (p.x - world_map.origin.x) * px_per_m
	var map_y := (p.z - world_map.origin.y) * px_per_m
	_mini_img.position = Vector2(MINIMAP_SIZE * 0.5 - map_x, MINIMAP_SIZE * 0.5 - map_y)
	var dir = player.get("facing_dir")
	if dir is Vector3 and (dir as Vector3).length_squared() > 0.01:
		var d: Vector3 = dir
		_mini_arrow.rotation = atan2(d.x, -d.z)
	if atmosphere != null and _clock_label != null:
		_clock_label.text = atmosphere.formatted_clock()
