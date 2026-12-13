class_name AethraTheme
extends RefCounted
## Paleta e componentes visuais compartilhados pelas janelas de Aethra.
## Só aparência: nada aqui guarda estado de jogo.

# --- Paleta ------------------------------------------------------------------

const BG_DEEP := Color(0.018, 0.022, 0.034)
const BG_PANEL := Color(0.038, 0.044, 0.060)
const BG_PANEL_ALT := Color(0.052, 0.060, 0.080)
const BG_SLOT := Color(0.044, 0.050, 0.066)
const BG_SLOT_HOVER := Color(0.085, 0.095, 0.120)

const GOLD := Color(0.84, 0.70, 0.40)
const GOLD_BRIGHT := Color(0.96, 0.84, 0.54)
const GOLD_DIM := Color(0.46, 0.39, 0.25)
const BRONZE := Color(0.52, 0.36, 0.20)
const AZURE := Color(0.42, 0.66, 1.00)
const AZURE_DIM := Color(0.24, 0.40, 0.66)
const SILVER := Color(0.70, 0.75, 0.84)
const TEXT := Color(0.88, 0.90, 0.95)
const TEXT_DIM := Color(0.58, 0.64, 0.74)
const DANGER := Color(0.82, 0.30, 0.36)

# --- Caixas ------------------------------------------------------------------

static func panel_box(bg: Color = BG_PANEL, border: Color = GOLD_DIM,
		radius: int = 12, width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box

static func inset_box() -> StyleBoxFlat:
	var box := panel_box(BG_PANEL_ALT, Color(GOLD_DIM, 0.55), 10, 1)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box

static func slot_box(border: Color, bg: Color = BG_SLOT, width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(6)
	box.content_margin_left = 4
	box.content_margin_right = 4
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

static func button_box(bg: Color = BG_SLOT, border: Color = AZURE_DIM,
		radius: int = 6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box

## Estilo de aba: ativa ganha sublinhado dourado, inativa fica discreta.
static func tab_box(active: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.10, 0.16, 0.9) if active else Color(0.0, 0.0, 0.0, 0.0)
	box.border_color = GOLD if active else Color(0.0, 0.0, 0.0, 0.0)
	box.border_width_bottom = 2 if active else 0
	box.set_corner_radius_all(4)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 6
	return box

# --- Componentes de texto ----------------------------------------------------

static func label(text: String, size: int = 13, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node

static func dim(text: String, size: int = 12) -> Label:
	return label(text, size, TEXT_DIM)

## Título de seção: ◆ NOME ─────────
static func section(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var mark := label("◆", 12, GOLD)
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(mark)
	var title := label(text, 14, GOLD)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var line := ColorRect.new()
	line.color = Color(GOLD_DIM, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row

static func divider(color: Color = Color(GOLD_DIM, 0.35)) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	return line

## Pequeno rótulo com moldura arredondada (raça, classe, raridade...).
static func chip(text: String, color: Color) -> PanelContainer:
	var chip_panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color, 0.14)
	box.border_color = Color(color, 0.65)
	box.set_border_width_all(1)
	box.set_corner_radius_all(9)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	chip_panel.add_theme_stylebox_override("panel", box)
	var text_label := label(text, 11, color)
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip_panel.add_child(text_label)
	return chip_panel
