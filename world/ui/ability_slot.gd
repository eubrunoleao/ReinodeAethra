class_name AbilitySlot
extends PanelContainer
## Slot de habilidade ativa da HUD de combate.
##
## Mostra o ícone-runa da habilidade, a tecla de atalho, o custo de mana, a
## recarga (com preenchimento circular escurecido) e o estado de
## indisponibilidade. Não é clicável: as habilidades são disparadas pelas
## teclas mapeadas em Settings.

const KEY_COLOR := Color(0.84, 0.70, 0.40)
const DIM := Color(0.58, 0.64, 0.74)
const MANA_COLOR := Color(0.32, 0.58, 0.98)
const DANGER := Color(0.82, 0.30, 0.36)

var ability_id := ""
var ability: Dictionary = {}
var mana_cost := 0

var _element_color := Color.WHITE
var _overlay: CooldownOverlay
var _cooldown_label: Label
var _cost_label: Label
var _key_label: Label
var _last_remaining := 0.0
var _cooldown_total := 1.0
var _mana_ok := true

## Runa desenhada da habilidade.
class Glyph extends Control:
	var ability: Dictionary = {}

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.30
		var empty := ability.is_empty()
		var color := AethraTheme.GOLD_DIM if empty else CombatData.element_color(str(ability.get("elemento", "fisico")))
		var alpha := 0.35 if empty else 0.95
		draw_circle(center, radius, Color(0.02, 0.03, 0.05, 0.65))
		draw_arc(center, radius, 0.0, TAU, 40, Color(color, alpha), 1.4, true)
		if empty:
			draw_line(center + Vector2(-radius * 0.45, 0), center + Vector2(radius * 0.45, 0), Color(color, alpha), 1.2)
			draw_line(center + Vector2(0, -radius * 0.45), center + Vector2(0, radius * 0.45), Color(color, alpha), 1.2)
			return
		match str(ability.get("tipo", "ataque")):
			"magia":
				_star(center, radius * 0.72, color)
			"defesa", "suporte":
				_shield(center, radius * 0.72, color)
			"movimento":
				_arrow(center, radius * 0.72, color)
			_:
				_slashes(center, radius * 0.72, color)
		# Losango do elemento no topo.
		var gem := center + Vector2(radius * 0.62, -radius * 0.62)
		draw_colored_polygon(PackedVector2Array([
			gem + Vector2(0, -3), gem + Vector2(3, 0), gem + Vector2(0, 3), gem + Vector2(-3, 0),
		]), color)

	func _star(center: Vector2, radius: float, color: Color) -> void:
		var points := PackedVector2Array()
		for i in 8:
			var angle := -PI * 0.5 + i * TAU / 8.0
			var r := radius if i % 2 == 0 else radius * 0.34
			points.append(center + Vector2(cos(angle), sin(angle)) * r)
		draw_colored_polygon(points, Color(color, 0.85))

	func _shield(center: Vector2, radius: float, color: Color) -> void:
		var points := PackedVector2Array([
			center + Vector2(-radius * 0.72, -radius * 0.72),
			center + Vector2(radius * 0.72, -radius * 0.72),
			center + Vector2(radius * 0.72, radius * 0.20),
			center + Vector2(0, radius * 0.85),
			center + Vector2(-radius * 0.72, radius * 0.20),
			center + Vector2(-radius * 0.72, -radius * 0.72),
		])
		draw_polyline(points, color, 1.6, true)

	func _arrow(center: Vector2, radius: float, color: Color) -> void:
		var points := PackedVector2Array([
			center + Vector2(-radius * 0.7, radius * 0.5),
			center + Vector2(radius * 0.75, -radius * 0.3),
			center + Vector2(radius * 0.15, -radius * 0.45),
			center + Vector2(radius * 0.75, -radius * 0.3),
			center + Vector2(radius * 0.35, radius * 0.55),
		])
		draw_polyline(points, color, 1.6, true)

	func _slashes(center: Vector2, radius: float, color: Color) -> void:
		draw_line(center + Vector2(-radius * 0.72, radius * 0.72),
			center + Vector2(radius * 0.72, -radius * 0.72), color, 2.0, true)
		draw_line(center + Vector2(-radius * 0.72, -radius * 0.15),
			center + Vector2(radius * 0.2, -radius * 0.75), color, 1.4, true)

## Preenchimento escuro proporcional à recarga restante.
class CooldownOverlay extends Control:
	var fraction := 0.0

	func _draw() -> void:
		if fraction <= 0.001:
			return
		var center := size * 0.5
		var radius := maxf(size.x, size.y)
		var points := PackedVector2Array([center])
		var steps := 28
		var start := -PI * 0.5
		var end := start + TAU * fraction
		for i in steps + 1:
			var angle := lerpf(start, end, float(i) / steps)
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, Color(0.01, 0.02, 0.04, 0.72))

func setup(p_id: String, p_ability: Dictionary, key_text: String) -> void:
	ability_id = p_id
	ability = p_ability
	custom_minimum_size = Vector2(68, 68)
	clip_contents = true
	if not ability.is_empty():
		mana_cost = int(CombatCalculator.ability_cost(ability))
		_element_color = CombatData.element_color(str(ability.get("elemento", "fisico")))
		tooltip_text = "%s\n%s\nMana %d · Recarga %.1fs" % [
			str(ability.get("nome", p_id)), str(ability.get("descricao", "")),
			mana_cost, float(ability.get("recarga", 0.0))]
	else:
		tooltip_text = "Espaço reservado para habilidade."
	_build(key_text)
	_apply_border()

func _build(key_text: String) -> void:
	var area := Control.new()
	area.clip_contents = true
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(area)

	var glyph := Glyph.new()
	glyph.ability = ability
	glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	glyph.offset_left = 5
	glyph.offset_top = 5
	glyph.offset_right = -5
	glyph.offset_bottom = -5
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(glyph)

	_overlay = CooldownOverlay.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(_overlay)

	_cooldown_label = Label.new()
	_cooldown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cooldown_label.add_theme_font_size_override("font_size", 15)
	_cooldown_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	_cooldown_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_cooldown_label.add_theme_constant_override("outline_size", 3)
	_cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown_label.visible = false
	area.add_child(_cooldown_label)

	_key_label = Label.new()
	_key_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_key_label.offset_left = 5
	_key_label.offset_top = -17
	_key_label.offset_right = 24
	_key_label.offset_bottom = -2
	_key_label.text = key_text
	_key_label.add_theme_font_size_override("font_size", 10)
	_key_label.add_theme_color_override("font_color", KEY_COLOR)
	_key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(_key_label)

	_cost_label = Label.new()
	_cost_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_cost_label.offset_left = -30
	_cost_label.offset_top = -17
	_cost_label.offset_right = -5
	_cost_label.offset_bottom = -2
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cost_label.text = str(mana_cost) if mana_cost > 0 else ""
	_cost_label.add_theme_font_size_override("font_size", 9)
	_cost_label.add_theme_color_override("font_color", MANA_COLOR)
	_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(_cost_label)

## Atualiza recarga e disponibilidade. Só redesenha quando algo muda.
func set_state(remaining: float, available_mana: float) -> void:
	if remaining > _last_remaining + 0.001:
		_cooldown_total = maxf(_cooldown_total, remaining)
	elif remaining <= 0.0:
		_cooldown_total = 1.0
	_last_remaining = remaining

	var fraction := clampf(remaining / _cooldown_total, 0.0, 1.0) if _cooldown_total > 0.0 else 0.0
	if absf(fraction - _overlay.fraction) > 0.004:
		_overlay.fraction = fraction
		_overlay.queue_redraw()

	var show_cooldown := remaining > 0.05
	_cooldown_label.visible = show_cooldown
	if show_cooldown:
		var text := "%.1f" % remaining
		if _cooldown_label.text != text:
			_cooldown_label.text = text

	var mana_ok := available_mana >= float(mana_cost)
	if mana_ok != _mana_ok:
		_mana_ok = mana_ok
		_apply_border()

func _apply_border() -> void:
	var border := _element_color
	if not _mana_ok:
		border = DANGER
	add_theme_stylebox_override("panel", AethraTheme.slot_box(border, AethraTheme.BG_SLOT, 1))

## Pulso curto quando a habilidade é usada.
func flash() -> void:
	var tween := create_tween()
	modulate = Color(1.6, 1.6, 1.6, 1.0)
	tween.tween_property(self, "modulate", Color.WHITE, 0.28)
