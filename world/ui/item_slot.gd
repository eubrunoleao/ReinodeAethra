class_name ItemSlot
extends Button
## Slot de item reutilizável (equipamento, arma, livro e inventário).
##
## Desenha o ícone da categoria por código, a moldura na cor da raridade,
## a quantidade e o estado selecionado. O botão em si continua sendo um
## Button normal: quem usa conecta ao sinal `pressed`.

## Fração da altura do slot ocupada pelo ícone; o restante fica para a
## moldura, o nome e a raridade.
const ICON_FRACTION := 0.38
const ICON_MIN := 16.0
const ICON_MAX := 40.0

var item: ItemData
var glyph_kind := "empty"
var selected := false

var _glyph: Glyph
var _icon: TextureRect
var _icon_holder: CenterContainer
var _title: Label
var _subtitle: Label
var _quantity: Label
var _rarity_mark: RarityMark

## Desenho vetorial do ícone do item.
class Glyph extends Control:
	var kind := "empty"
	var tint := Color(0.70, 0.75, 0.84, 0.35)

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var side := minf(size.x, size.y)
		var origin := (size - Vector2(side, side)) * 0.5
		var line := maxf(1.3, side * 0.035)
		match kind:
			"sword":
				_draw_sword(origin, side, line)
			"book":
				_draw_book(origin, side, line)
			"hat":
				_draw_hat(origin, side, line)
			"shirt":
				_draw_closed(origin, side, line, [
					Vector2(0.30, 0.22), Vector2(0.18, 0.34), Vector2(0.30, 0.46),
					Vector2(0.32, 0.80), Vector2(0.68, 0.80), Vector2(0.70, 0.46),
					Vector2(0.82, 0.34), Vector2(0.70, 0.22), Vector2(0.58, 0.30),
					Vector2(0.42, 0.30),
				])
			"pants":
				_draw_closed(origin, side, line, [
					Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.72, 0.82),
					Vector2(0.56, 0.82), Vector2(0.50, 0.48), Vector2(0.44, 0.82),
					Vector2(0.28, 0.82),
				])
			"shoes":
				_draw_closed(origin, side, line, [
					Vector2(0.24, 0.30), Vector2(0.48, 0.30), Vector2(0.48, 0.58),
					Vector2(0.78, 0.58), Vector2(0.80, 0.76), Vector2(0.24, 0.76),
				])
			"potion":
				_draw_potion(origin, side, line)
			"material":
				_draw_material(origin, side, line)
			"ring":
				_draw_ring(origin, side, line)
			"generic":
				_draw_generic(origin, side, line)
			_:
				_draw_empty(origin, side, line)

	func _pt(origin: Vector2, side: float, x: float, y: float) -> Vector2:
		return origin + Vector2(x, y) * side

	func _draw_closed(origin: Vector2, side: float, line: float, points: Array) -> void:
		var packed := PackedVector2Array()
		for p in points:
			packed.append(_pt(origin, side, p.x, p.y))
		packed.append(packed[0])
		draw_polyline(packed, tint, line, true)

	func _draw_sword(origin: Vector2, side: float, line: float) -> void:
		var hilt := _pt(origin, side, 0.28, 0.82)
		var tip := _pt(origin, side, 0.80, 0.20)
		draw_line(hilt, tip, tint, line * 1.2, true)
		var dir := (tip - hilt).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var guard := _pt(origin, side, 0.36, 0.72)
		draw_line(guard - perp * side * 0.13, guard + perp * side * 0.13, tint, line, true)
		draw_circle(_pt(origin, side, 0.23, 0.87), side * 0.05, tint)

	func _draw_book(origin: Vector2, side: float, line: float) -> void:
		var rect := Rect2(_pt(origin, side, 0.25, 0.16), Vector2(side * 0.50, side * 0.68))
		draw_rect(rect, tint, false, line)
		draw_line(_pt(origin, side, 0.34, 0.16), _pt(origin, side, 0.34, 0.84), tint, line)
		var faded := Color(tint, tint.a * 0.55)
		for i in 3:
			var y := 0.30 + i * 0.15
			draw_line(_pt(origin, side, 0.41, y), _pt(origin, side, 0.68, y), faded, line * 0.7)

	func _draw_hat(origin: Vector2, side: float, line: float) -> void:
		draw_line(_pt(origin, side, 0.12, 0.70), _pt(origin, side, 0.88, 0.70), tint, line)
		var top := PackedVector2Array([
			_pt(origin, side, 0.34, 0.70), _pt(origin, side, 0.50, 0.24),
			_pt(origin, side, 0.66, 0.70),
		])
		draw_polyline(top, tint, line, true)

	func _draw_potion(origin: Vector2, side: float, line: float) -> void:
		draw_line(_pt(origin, side, 0.42, 0.18), _pt(origin, side, 0.42, 0.36), tint, line)
		draw_line(_pt(origin, side, 0.58, 0.18), _pt(origin, side, 0.58, 0.36), tint, line)
		_draw_closed(origin, side, line, [
			Vector2(0.42, 0.36), Vector2(0.58, 0.36), Vector2(0.72, 0.64),
			Vector2(0.62, 0.82), Vector2(0.38, 0.82), Vector2(0.28, 0.64),
		])
		var liquid := PackedVector2Array([
			_pt(origin, side, 0.34, 0.66), _pt(origin, side, 0.66, 0.66),
			_pt(origin, side, 0.62, 0.80), _pt(origin, side, 0.38, 0.80),
		])
		draw_colored_polygon(liquid, Color(tint, tint.a * 0.45))

	func _draw_material(origin: Vector2, side: float, line: float) -> void:
		_draw_closed(origin, side, line, [
			Vector2(0.50, 0.16), Vector2(0.82, 0.50), Vector2(0.50, 0.84), Vector2(0.18, 0.50),
		])
		draw_line(_pt(origin, side, 0.50, 0.16), _pt(origin, side, 0.50, 0.84), Color(tint, tint.a * 0.45), line * 0.6)

	func _draw_ring(origin: Vector2, side: float, line: float) -> void:
		draw_arc(_pt(origin, side, 0.50, 0.58), side * 0.24, 0.0, TAU, 28, tint, line, true)
		var gem := PackedVector2Array([
			_pt(origin, side, 0.50, 0.12), _pt(origin, side, 0.62, 0.28),
			_pt(origin, side, 0.50, 0.42), _pt(origin, side, 0.38, 0.28),
		])
		draw_colored_polygon(gem, Color(tint, tint.a * 0.6))

	func _draw_generic(origin: Vector2, side: float, line: float) -> void:
		_draw_closed(origin, side, line, [
			Vector2(0.50, 0.18), Vector2(0.80, 0.50), Vector2(0.50, 0.82), Vector2(0.20, 0.50),
		])
		draw_circle(_pt(origin, side, 0.50, 0.50), side * 0.06, tint)

	func _draw_empty(origin: Vector2, side: float, line: float) -> void:
		var faded := Color(tint, tint.a * 0.7)
		draw_arc(_pt(origin, side, 0.50, 0.50), side * 0.20, 0.0, TAU, 28, faded, line, true)
		draw_line(_pt(origin, side, 0.50, 0.38), _pt(origin, side, 0.50, 0.62), faded, line, true)
		draw_line(_pt(origin, side, 0.38, 0.50), _pt(origin, side, 0.62, 0.50), faded, line, true)

## Losango de raridade no canto do slot (cor + forma, além do texto).
class RarityMark extends Control:
	var color := Color(0.70, 0.73, 0.78)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0),
		]), color)

func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_build()

func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	add_child(margin)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	margin.add_child(box)

	_glyph = Glyph.new()
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_glyph.custom_minimum_size = Vector2(0, 18)
	box.add_child(_glyph)

	_icon_holder = CenterContainer.new()
	_icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_icon_holder)

	_icon = TextureRect.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_icon.custom_minimum_size = Vector2(0, 18)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.visible = false
	_icon_holder.add_child(_icon)

	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 11)
	_title.add_theme_color_override("font_color", AethraTheme.TEXT)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_title)

	_subtitle = Label.new()
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 10)
	_subtitle.add_theme_color_override("font_color", AethraTheme.TEXT_DIM)
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_subtitle)

	_quantity = Label.new()
	_quantity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quantity.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_quantity.offset_left = 5
	_quantity.offset_top = 3
	_quantity.offset_right = 44
	_quantity.offset_bottom = 18
	_quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quantity.add_theme_font_size_override("font_size", 10)
	_quantity.add_theme_color_override("font_color", AethraTheme.GOLD_BRIGHT)
	_quantity.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_quantity.add_theme_constant_override("outline_size", 3)
	_quantity.visible = false
	add_child(_quantity)

	_rarity_mark = RarityMark.new()
	_rarity_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rarity_mark.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rarity_mark.offset_left = -14
	_rarity_mark.offset_top = 4
	_rarity_mark.offset_right = -5
	_rarity_mark.offset_bottom = 13
	_rarity_mark.visible = false
	add_child(_rarity_mark)

	_update_style()
	resized.connect(_layout_icon)
	_layout_icon()

func set_empty(kind: String, title: String) -> void:
	item = null
	glyph_kind = kind
	_glyph.kind = kind
	_glyph.tint = Color(AethraTheme.SILVER, 0.32)
	_glyph.queue_redraw()
	_show_icon("")
	_title.text = title
	_subtitle.text = "Vazio"
	_subtitle.add_theme_color_override("font_color", AethraTheme.TEXT_DIM)
	_quantity.visible = false
	_rarity_mark.visible = false
	tooltip_text = "%s (vazio)" % title
	_update_style()

## Espaço reservado sem textos (usado na grade do inventário).
func set_blank(kind: String = "empty") -> void:
	item = null
	glyph_kind = kind
	_glyph.kind = kind
	_glyph.tint = Color(AethraTheme.SILVER, 0.22)
	_glyph.queue_redraw()
	_show_icon("")
	_title.text = ""
	_subtitle.text = ""
	_quantity.visible = false
	_rarity_mark.visible = false
	tooltip_text = "Espaço disponível"
	_update_style()

## Uso genérico: arma equipada, item sem ItemData, etc.
func set_display(kind: String, title: String, subtitle: String,
		rarity_index: int = ItemData.Rarity.COMUM, quantity: int = 0,
		icon_path: String = "") -> void:
	item = null
	glyph_kind = kind
	_glyph.kind = kind
	var color: Color = ItemData.RARITY_COLORS.get(rarity_index, AethraTheme.SILVER)
	_glyph.tint = Color(color, 0.85)
	_glyph.queue_redraw()
	_show_icon(icon_path)
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.add_theme_color_override("font_color", color)
	_rarity_mark.color = color
	_rarity_mark.visible = true
	_set_quantity(quantity)
	tooltip_text = "%s\n%s" % [title, subtitle]
	_update_style(color)

func set_item(p_item: ItemData) -> void:
	item = p_item
	if item == null:
		set_empty("empty", "")
		return
	glyph_kind = item.glyph_kind()
	_glyph.kind = glyph_kind
	var color := item.rarity_color()
	_glyph.tint = Color(color, 0.9)
	_glyph.queue_redraw()
	_show_icon(item.icon_path)
	_title.text = item.nome
	_subtitle.text = item.rarity_name()
	_subtitle.add_theme_color_override("font_color", color)
	_rarity_mark.color = color
	_rarity_mark.visible = true
	_set_quantity(item.quantidade)
	tooltip_text = "%s\n%s · %s" % [item.nome, item.rarity_name(), item.category_name()]
	_update_style(color)

func set_selected(value: bool) -> void:
	selected = value
	_update_style(item.rarity_color() if item != null else AethraTheme.AZURE_DIM)

func _set_quantity(quantity: int) -> void:
	_quantity.visible = quantity > 1
	_quantity.text = "×%d" % quantity

## Mostra o ícone PNG do item; sem ícone, volta ao desenho vetorial.
func _show_icon(path: String) -> bool:
	var has_icon := path != "" and ResourceLoader.exists(path)
	if has_icon:
		_icon.texture = load(path) as Texture2D
	_icon.visible = has_icon
	_glyph.visible = not has_icon
	if has_icon:
		_layout_icon()
	return has_icon

## Mantém o ícone pequeno o bastante para caber no slot com o texto.
func _layout_icon() -> void:
	if _icon == null:
		return
	var side := clampf(size.y * ICON_FRACTION, ICON_MIN, ICON_MAX)
	_icon.custom_minimum_size = Vector2(side, side)

func _update_style(border: Color = AethraTheme.GOLD_DIM) -> void:
	var base := AethraTheme.BG_SLOT
	if item != null:
		base = AethraTheme.BG_SLOT.lerp(item.rarity_color(), 0.08)
	var normal_border := border
	var width := 1
	if selected:
		normal_border = AethraTheme.GOLD_BRIGHT
		width = 2
	add_theme_stylebox_override("normal", AethraTheme.slot_box(normal_border, base, width))
	add_theme_stylebox_override("hover", AethraTheme.slot_box(AethraTheme.GOLD_BRIGHT, AethraTheme.BG_SLOT_HOVER, 1))
	add_theme_stylebox_override("pressed", AethraTheme.slot_box(AethraTheme.GOLD, AethraTheme.BG_SLOT_HOVER, 1))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_theme_color_override("font_color", Color.TRANSPARENT)
