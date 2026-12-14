extends CanvasLayer
## Mapamundi interativo do continente (tecla P):
## - Relevo sombreado, rios, magma, estradas e fronteiras
## - Zoom suave no cursor (1x–4.5x) e arrastar (pan)
## - Filtros de camada (cidades, bosses, marcos, pontes, guardas, monstros, perigos)
## - Marcador de destino (waypoint) com clique direito ou clique em POIs + linha de rota
## - Viagem rápida (Waystone) ao clicar nas capitais (★)
## - Teletransporte ao clicar em qualquer ponto do mapa (clique esquerdo sem arraste)
## - Estado ao vivo das 11 pontes destrutíveis e posição da montaria estacionada

signal fast_travel_requested(world_pos: Vector2, settlement_name: String)
signal waypoint_changed(active: bool, world_pos: Vector2, label_name: String)
signal teleport_requested(world_pos: Vector2)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WORLD_POIS := preload("res://world/core/world_pois.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const MIN_ZOOM := 1.0
const MAX_ZOOM := 4.5
const ZOOM_STEP := 1.25
const DEFAULT_VIEW_SIZE := Vector2(780.0, 546.0)

const TERRITORY_LETTERS := {
	&"humano": "H", &"draconiano": "D", &"elfo": "E",
	&"anao": "A", &"orc": "O", &"sombrio": "S",
}

const FILTER_DEFS := [
	{"id": "settlements", "glyph": "★", "name": "Cidades",  "color": Color(1.0, 0.88, 0.36)},
	{"id": "bosses",      "glyph": "☠", "name": "Bosses",   "color": Color(1.0, 0.34, 0.42)},
	{"id": "landmarks",   "glyph": "✦", "name": "Marcos",   "color": Color(0.55, 0.94, 1.0)},
	{"id": "bridges",     "glyph": "═", "name": "Pontes",   "color": Color(0.95, 0.82, 0.45)},
	{"id": "guards",      "glyph": "◆", "name": "Guardas",  "color": Color(0.45, 0.82, 1.0)},
	{"id": "monsters",    "glyph": "✕", "name": "Monstros", "color": Color(1.0, 0.46, 0.34)},
	{"id": "hazards",     "glyph": "☣", "name": "Perigos",  "color": Color(0.58, 0.96, 0.32)},
]

var world_map
var player: Node3D
var sailing_system
var map_texture: ImageTexture

var _root: Control
var _viewport: Control
var _canvas: Control
var _map_rect: TextureRect
var _vector_layer: MapVectorOverlay
var _arrow: Arrow
var _mount_marker: Button
var _boat_marker: Button
var _event_marker: Button
var _status_label: Label
var _zoom_label: Label
var _clear_wp_btn: Button

var _origin: Vector2 = Vector2.ZERO
var _extent: Vector2 = Vector2.ONE
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _was_captured: bool = false

var _drag_candidate: bool = false
var _drag_active: bool = false
var _drag_press_pos: Vector2 = Vector2.ZERO
var _anim_time: float = 0.0

var _has_waypoint: bool = false
var _waypoint_world: Vector2 = Vector2.ZERO
var _waypoint_name: String = ""

var _has_event: bool = false
var _event_world: Vector2 = Vector2.ZERO
var _event_title: String = ""
var _event_color: Color = Color(1.0, 0.56, 0.16)

var _filters: Dictionary = {}
var _filter_buttons: Dictionary = {}
var _letter_items: Array[Dictionary] = []
var _marker_items: Array[Dictionary] = []
var _bridge_markers: Dictionary = {}   # bridge_id -> item dict
var _broken_bridges: Dictionary = {}   # bridge_id -> bool
var _secret_markers: Array[Dictionary] = []

class Arrow:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0, -13), Vector2(8.5, 10), Vector2(0, 4.5), Vector2(-8.5, 10),
		])
		draw_colored_polygon(pts, Color(0.24, 0.64, 1.0, 0.96))
		var outline := PackedVector2Array([
			Vector2(0, -13), Vector2(8.5, 10), Vector2(0, 4.5), Vector2(-8.5, 10), Vector2(0, -13),
		])
		draw_polyline(outline, Color(0.88, 0.96, 1.0), 1.6, true)

	func set_heading(rad: float) -> void:
		rotation = rad

class MapVectorOverlay:
	extends Control

	var player_pos: Vector2 = Vector2.ZERO
	var has_player: bool = false
	var has_waypoint: bool = false
	var waypoint_pos: Vector2 = Vector2.ZERO
	var waypoint_dist_text: String = ""
	var has_event: bool = false
	var event_pos: Vector2 = Vector2.ZERO
	var event_color: Color = Color(1.0, 0.56, 0.16)
	var broken_bridge_pts: Array[Vector2] = []
	var pulse_time: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(pulse_time * 4.2)

		# Anel vermelho pulsante nas pontes desabadas.
		for bp in broken_bridge_pts:
			var r_outer := 8.0 + pulse * 6.0
			draw_arc(bp, r_outer, 0.0, TAU, 24, Color(1.0, 0.25, 0.22, 0.85 - pulse * 0.45), 2.0, true)
			draw_circle(bp, 3.0, Color(1.0, 0.28, 0.24, 0.9))

		# Anel duplo pulsante no Evento Mundial ativo.
		if has_event:
			var r_ev1 := 11.0 + pulse * 9.0
			var r_ev2 := 16.0 + (1.0 - pulse) * 7.0
			draw_arc(event_pos, r_ev1, 0.0, TAU, 32, Color(event_color.r, event_color.g, event_color.b, 0.92 - pulse * 0.45), 2.4, true)
			draw_arc(event_pos, r_ev2, 0.0, TAU, 32, Color(event_color.r, event_color.g, event_color.b, 0.50 * pulse), 1.5, true)

		if not has_waypoint:
			return

		# Linha tracejada entre jogador e marcador de destino.
		if has_player:
			var diff := waypoint_pos - player_pos
			var dist := diff.length()
			if dist > 10.0:
				var dir := diff / dist
				var step_len := 10.0
				var dash_len := 5.5
				var pos := 12.0
				while pos < dist - 10.0:
					var a := player_pos + dir * pos
					var b := player_pos + dir * minf(pos + dash_len, dist - 8.0)
					draw_line(a, b, Color(0.05, 0.08, 0.12, 0.65), 3.2, true)
					draw_line(a, b, Color(0.45, 0.92, 1.0, 0.88), 1.6, true)
					pos += step_len

		# Marcador pulsante de destino (losango dourado + anel ciano).
		var ring_r := 9.0 + pulse * 6.5
		draw_arc(waypoint_pos, ring_r, 0.0, TAU, 28, Color(0.45, 0.92, 1.0, 0.85 - pulse * 0.45), 1.8, true)
		var diamond := PackedVector2Array([
			waypoint_pos + Vector2(0, -10),
			waypoint_pos + Vector2(7, 0),
			waypoint_pos + Vector2(0, 10),
			waypoint_pos + Vector2(-7, 0),
		])
		draw_colored_polygon(diamond, Color(1.0, 0.86, 0.34, 0.96))
		var outline := PackedVector2Array([
			diamond[0], diamond[1], diamond[2], diamond[3], diamond[0],
		])
		draw_polyline(outline, Color(0.08, 0.10, 0.16, 0.95), 1.8, true)
		draw_circle(waypoint_pos, 2.5, Color(0.32, 0.90, 1.0, 1.0))

func setup(map, p_player: Node3D, p_texture: ImageTexture = null) -> void:
	world_map = map
	player = p_player
	_origin = map.origin
	_extent = Vector2(map.config.world_width, map.config.world_depth)
	map_texture = p_texture if p_texture != null else ImageTexture.create_from_image(world_map.build_map_image())
	for fdef in FILTER_DEFS:
		_filters[String(fdef["id"])] = true
	_build_ui()

func _build_ui() -> void:
	add_to_group("modal_ui")
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.016, 0.020, 0.032, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD_DIM, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	# --- Cabeçalho: título + controles de zoom / centralizar / limpar marcador ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vb.add_child(header)

	var title := AETHRA_THEME.label("AETHRA  ·  Mapa do Continente", 20, AETHRA_THEME.GOLD_BRIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_zoom_label = AETHRA_THEME.label("1.0×", 12, AETHRA_THEME.SILVER)
	_zoom_label.custom_minimum_size = Vector2(40, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_zoom_label)

	var btn_zoom_out := _make_tool_button("−", "Afastar zoom (-)")
	btn_zoom_out.pressed.connect(func(): _zoom_at(_zoom / ZOOM_STEP, _base_size() * 0.5))
	header.add_child(btn_zoom_out)

	var btn_zoom_in := _make_tool_button("+", "Aproximar zoom (+)")
	btn_zoom_in.pressed.connect(func(): _zoom_at(_zoom * ZOOM_STEP, _base_size() * 0.5))
	header.add_child(btn_zoom_in)

	var btn_reset := _make_tool_button("1:1", "Mostrar continente inteiro (R)")
	btn_reset.pressed.connect(_reset_view)
	header.add_child(btn_reset)

	var btn_center := _make_tool_button("◎ Jogador", "Centralizar no jogador (C)")
	btn_center.pressed.connect(_center_on_player)
	header.add_child(btn_center)

	_clear_wp_btn = _make_tool_button("✕ Marcador", "Remover marcador de destino (Del)")
	_clear_wp_btn.disabled = true
	_clear_wp_btn.pressed.connect(clear_waypoint)
	header.add_child(_clear_wp_btn)

	var btn_close := _make_tool_button("✕", "Fechar mapa (%s / ESC)" % Settings.key_label(&"map"))
	btn_close.pressed.connect(_close_map)
	header.add_child(btn_close)

	# --- Barra de filtros de camada ---
	var filter_row := HBoxContainer.new()
	filter_row.alignment = BoxContainer.ALIGNMENT_CENTER
	filter_row.add_theme_constant_override("separation", 6)
	vb.add_child(filter_row)
	for fdef in FILTER_DEFS:
		var fid: String = String(fdef["id"])
		var fbtn := Button.new()
		fbtn.toggle_mode = true
		fbtn.button_pressed = true
		fbtn.focus_mode = Control.FOCUS_NONE
		fbtn.text = "%s %s" % [String(fdef["glyph"]), String(fdef["name"])]
		fbtn.add_theme_font_size_override("font_size", 11)
		fbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var fcol: Color = fdef["color"]
		fbtn.toggled.connect(_on_filter_toggled.bind(fid, fbtn, fcol))
		_style_filter_button(fbtn, fcol, true)
		filter_row.add_child(fbtn)
		_filter_buttons[fid] = fbtn

	# --- Moldura do viewport recortado (clip_contents) ---
	var frame := PanelContainer.new()
	var frame_box := StyleBoxFlat.new()
	frame_box.bg_color = Color(0.02, 0.04, 0.07, 1.0)
	frame_box.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.75)
	frame_box.set_border_width_all(1)
	frame_box.set_corner_radius_all(6)
	frame_box.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", frame_box)
	vb.add_child(frame)

	_viewport = Control.new()
	_viewport.custom_minimum_size = DEFAULT_VIEW_SIZE
	_viewport.clip_contents = true
	_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport.resized.connect(_on_viewport_resized)
	frame.add_child(_viewport)

	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas.size = DEFAULT_VIEW_SIZE
	_viewport.add_child(_canvas)

	_map_rect = TextureRect.new()
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_map_rect.texture = map_texture
	_map_rect.size = DEFAULT_VIEW_SIZE
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_map_rect)

	_vector_layer = MapVectorOverlay.new()
	_vector_layer.size = DEFAULT_VIEW_SIZE
	_canvas.add_child(_vector_layer)

	_add_territory_letters()
	_add_settlement_markers()
	_add_boss_markers()
	_add_camp_markers()
	_add_bridge_markers()
	_add_landmark_markers()

	_mount_marker = Button.new()
	_mount_marker.text = "♞"
	_mount_marker.custom_minimum_size = Vector2(22, 22)
	_mount_marker.size = Vector2(22, 22)
	_mount_marker.flat = true
	_mount_marker.focus_mode = Control.FOCUS_NONE
	_mount_marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_mount_marker.tooltip_text = "Seu Cavalo e Carroça (estacionado)\nClique para marcar no mapa · [E] perto ou [H]/[G] para chamar"
	_mount_marker.add_theme_font_size_override("font_size", 16)
	_mount_marker.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	_mount_marker.add_theme_color_override("font_hover_color", Color.WHITE)
	_mount_marker.pressed.connect(_on_mount_clicked)
	_mount_marker.visible = false
	_canvas.add_child(_mount_marker)

	_boat_marker = Button.new()
	_boat_marker.text = "⛵"
	_boat_marker.custom_minimum_size = Vector2(22, 22)
	_boat_marker.size = Vector2(22, 22)
	_boat_marker.flat = true
	_boat_marker.focus_mode = Control.FOCUS_NONE
	_boat_marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_boat_marker.tooltip_text = "Seu Barco à Vela (ancorado)\nClique para marcar no mapa · [B] perto da água para lançar"
	_boat_marker.add_theme_font_size_override("font_size", 16)
	_boat_marker.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0))
	_boat_marker.add_theme_color_override("font_hover_color", Color.WHITE)
	_boat_marker.pressed.connect(_on_boat_clicked)
	_boat_marker.visible = false
	_canvas.add_child(_boat_marker)

	_event_marker = Button.new()
	_event_marker.text = "⚡"
	_event_marker.custom_minimum_size = Vector2(26, 26)
	_event_marker.size = Vector2(26, 26)
	_event_marker.flat = true
	_event_marker.focus_mode = Control.FOCUS_NONE
	_event_marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_event_marker.add_theme_font_size_override("font_size", 18)
	_event_marker.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	_event_marker.add_theme_color_override("font_hover_color", Color.WHITE)
	_event_marker.pressed.connect(_on_event_clicked)
	_event_marker.visible = false
	_canvas.add_child(_event_marker)

	_arrow = Arrow.new()
	_arrow.custom_minimum_size = Vector2.ZERO
	_canvas.add_child(_arrow)

	# --- Rodapé: coordenadas ao passar o mouse + dicas de controle ---
	_status_label = AETHRA_THEME.label(
		"Scroll: zoom · Arrastar: mover · Clique esquerdo: teletransportar · Botão direito: marcador · ★ Capital: viagem rápida",
		12, AETHRA_THEME.TEXT)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_status_label)

	_add_territory_legend(vb)
	_fit_viewport_to_screen()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_fit_viewport_to_screen)
	_apply_transform()

func _fit_viewport_to_screen() -> void:
	if _viewport == null:
		return
	var win_sz := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	var aspect := _extent.x / maxf(_extent.y, 1.0)
	var max_w := clampf(win_sz.x - 110.0, 560.0, 980.0)
	var max_h := clampf(win_sz.y - 190.0, 392.0, 686.0)
	var h := minf(max_h, max_w / aspect)
	var w := h * aspect
	_viewport.custom_minimum_size = Vector2(roundf(w), roundf(h))
	_clamp_pan()
	_apply_transform()

func _make_tool_button(text: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT)
	btn.add_theme_color_override("font_hover_color", AETHRA_THEME.GOLD_BRIGHT)
	btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 6))
	btn.add_theme_stylebox_override("pressed", AETHRA_THEME.button_box(AETHRA_THEME.BG_PANEL_ALT, AETHRA_THEME.AZURE, 6))
	btn.add_theme_stylebox_override("disabled", AETHRA_THEME.button_box(Color(0.03, 0.035, 0.05, 0.6), Color(0.25, 0.28, 0.34, 0.4), 6))
	return btn

func _style_filter_button(btn: Button, col: Color, active: bool) -> void:
	var bg := Color(col.r, col.g, col.b, 0.18) if active else Color(0.04, 0.045, 0.06, 0.65)
	var border := Color(col.r, col.g, col.b, 0.72) if active else Color(0.32, 0.36, 0.44, 0.40)
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("pressed", box)
	var hov := box.duplicate() as StyleBoxFlat
	hov.bg_color = Color(col.r, col.g, col.b, 0.28)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_color_override("font_color", col.lightened(0.15) if active else AETHRA_THEME.TEXT_DIM)
	btn.add_theme_color_override("font_pressed_color", col.lightened(0.22))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _on_filter_toggled(pressed: bool, fid: String, btn: Button, col: Color) -> void:
	_filters[fid] = pressed
	_style_filter_button(btn, col, pressed)
	_refresh_visibility()

# --- Criação dos marcadores --------------------------------------------------

func _add_territory_letters() -> void:
	var centroids: Dictionary = world_map.territory_centroids()
	for b in world_map.config.biomes:
		var center: Vector2 = centroids.get(b.id, b.center)
		var norm := _world_to_norm(center)
		var l := Label.new()
		l.text = String(TERRITORY_LETTERS.get(b.id, "?"))
		l.size = Vector2(56, 56)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 36)
		l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.40))
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.07, 0.65))
		l.add_theme_constant_override("outline_size", 6)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(l)
		_letter_items.append({"node": l, "norm": norm})

func _add_settlement_markers() -> void:
	for def in SETTLEMENTS.settlements():
		var pos: Vector2 = def["pos"]
		var tipo: String = String(def["tipo"])
		var is_cap: bool = tipo == "capital"
		var is_hamlet: bool = tipo == "aldeia"
		var nome: String = String(def["nome"])
		var norm := _world_to_norm(pos)

		var btn := Button.new()
		btn.text = "★" if is_cap else ("◦" if is_hamlet else "•")
		btn.custom_minimum_size = Vector2(24, 24) if is_cap else (Vector2(14, 14) if is_hamlet else Vector2(18, 18))
		btn.size = btn.custom_minimum_size
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var tipo_lbl := "Capital" if is_cap else ("Aldeia" if is_hamlet else "Vilarejo")
		var action_hint := "\nClique esquerdo: viagem rápida (Waystone)\nBotão direito: marcar destino" \
			if is_cap else "\nClique: marcar destino no mapa"
		btn.tooltip_text = "%s (%s)%s" % [nome, tipo_lbl, action_hint]
		btn.add_theme_font_size_override("font_size", 17 if is_cap else (12 if is_hamlet else 14))
		btn.add_theme_color_override("font_color",
			Color(1.0, 0.88, 0.34) if is_cap else (Color(0.92, 0.86, 0.68, 0.90) if is_hamlet else Color(0.98, 0.92, 0.74)))
		btn.add_theme_color_override("font_hover_color", Color(0.45, 0.92, 1.0))
		if is_cap:
			btn.pressed.connect(_on_fast_travel.bind(pos, nome))
		else:
			btn.pressed.connect(set_waypoint.bind(pos, nome))
		_canvas.add_child(btn)

		var lbl := _make_marker_label(
			nome,
			11 if is_cap else 9,
			Color(1.0, 0.96, 0.84) if is_cap else Color(0.86, 0.88, 0.92, 0.90))
		_canvas.add_child(lbl)

		_marker_items.append({
			"btn": btn, "lbl": lbl, "norm": norm, "world": pos, "name": nome,
			"category": "settlements", "min_label_zoom": 1.0 if not is_hamlet else 1.75,
		})

func _add_boss_markers() -> void:
	for boss in WORLD_POIS.ancient_bosses():
		var pos: Vector2 = boss["pos"]
		var nome: String = String(boss["nome"])
		var lv: int = int(boss.get("level", 25))
		_add_poi_marker(
			pos, nome,
			"Monstro Antigo (Nív. %d) · Drop lendário!\nClique para marcar destino" % lv,
			"☠", Color(1.0, 0.32, 0.42), "bosses", 14, 1.55)
	for sb in WORLD_POIS.sub_bosses():
		var pos: Vector2 = sb["pos"]
		var nome: String = String(sb["nome"])
		var arena: String = String(sb.get("arena_nome", "Arena"))
		var lv: int = int(sb.get("level", 14))
		_add_poi_marker(
			pos, nome,
			"Sub-Chefe · 2 Fases (Nív. %d) · %s\nDrop épico/lendário! Clique para marcar destino" % [lv, arena],
			"⛰", Color(1.0, 0.68, 0.22), "bosses", 14, 1.25)

func _add_camp_markers() -> void:
	for gc in WORLD_POIS.guard_camps():
		_add_poi_marker(
			gc["pos"], String(gc["nome"]),
			"Acampamento de Guardas\nClique para marcar destino",
			"◆", Color(0.45, 0.82, 1.0), "guards", 11, 2.5)
	for mc in WORLD_POIS.monster_camps():
		_add_poi_marker(
			mc["pos"], String(mc["nome"]),
			"Acampamento de Monstros\nClique para marcar destino",
			"✕", Color(1.0, 0.44, 0.34), "monsters", 11, 2.5)

func _add_bridge_markers() -> void:
	if world_map == null or not world_map.has_method("continental_bridges"):
		return
	for br in world_map.continental_bridges():
		var bid := String(br.get("id", ""))
		var is_mag := bool(br.get("is_magma", false))
		var col := Color(1.0, 0.65, 0.30) if is_mag else Color(0.95, 0.82, 0.45)
		var warn := " · Lava abaixo!" if is_mag else " · Cânion com crocodilos abaixo!"
		var tip := "Ponte Destrutível (%s)%s\nClique para marcar destino" % [String(br["river_name"]), warn]
		var item := _add_poi_marker(
			br["pos"], String(br["nome"]), tip, "═", col, "bridges", 12, 1.9)
		item["bridge_id"] = bid
		item["base_color"] = col
		item["base_tip"] = "%s\n%s" % [String(br["nome"]), tip]
		if bid != "":
			_bridge_markers[bid] = item
			if bool(_broken_bridges.get(bid, false)):
				_apply_bridge_visual(item, true)

func _add_landmark_markers() -> void:
	_add_poi_marker(
		Vector2(3400.0, 2300.0), "Vulcão de Ragnar",
		"Cratera de Lava Ativa · Reino Dracônico\nClique para marcar destino",
		"▲", Color(1.0, 0.42, 0.14), "landmarks", 14, 1.35)
	_add_poi_marker(
		Vector2(1900.0, -2520.0), "Monte Eldros",
		"Pico Mais Alto de Aethra · Caverna dos Anões\nClique para marcar destino",
		"▲", Color(0.86, 0.92, 1.0), "landmarks", 14, 1.35)
	_add_poi_marker(
		Vector2(-700.0, -2100.0), "Yggdrasil",
		"Árvore-Mundo Sagrada · Elysiania\nClique para marcar destino",
		"✿", Color(0.45, 1.0, 0.72), "landmarks", 14, 1.65)
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var lake_r: float = float(world_map.lake.get("raio", 420.0))
	_add_poi_marker(
		lake_c, "Ilha de Aethra",
		"Santuário da Convergência · Arena de Duelo & Santuário Submerso\nClique para marcar destino",
		"❖", Color(0.55, 0.96, 1.0), "landmarks", 13, 1.45)
	_add_poi_marker(
		Vector2(lake_c.x - lake_r - 10.0, lake_c.y), "Cais de Aethra",
		"Porto Neutro & Estaleiro do Lago Central\nClique para marcar destino",
		"⚓", Color(0.68, 0.90, 1.0), "landmarks", 12, 1.85)
	_add_poi_marker(
		Vector2(1920.0, -2440.0), "Mina Profunda de Eldros",
		"Masmorra Entrável · Mini-Chefe: Golem de Granito\nClique para marcar destino",
		"⛩", Color(1.0, 0.72, 0.34), "landmarks", 12, 1.65)
	_add_poi_marker(
		Vector2(3220.0, -1280.0), "Cripta Sombria",
		"Masmorra Entrável · Mini-Chefe: Carcereiro do Véu\nClique para marcar destino",
		"⛩", Color(0.82, 0.48, 1.0), "landmarks", 12, 1.65)
	_add_poi_marker(
		Vector2(18.0, -140.0), "Santuário Submerso",
		"Masmorra Entrável · Mini-Chefe: Sentinela das Águas\nClique para marcar destino",
		"⛩", Color(0.38, 0.92, 1.0), "landmarks", 12, 1.85)
	for sh in WORLD_POIS.shrines():
		_add_poi_marker(
			sh["pos"], String(sh["nome"]),
			"Santuário Antigo · Bênção & Viagem Rápida [E]\nClique para marcar destino",
			"✦", Color(0.55, 0.96, 1.0), "landmarks", 12, 1.85)
	for rt in WORLD_POIS.ruin_towers():
		_add_poi_marker(
			rt["pos"], String(rt["nome"]),
			"Torre de Vigia · Sincronize [E] para revelar tesouros!\nClique para marcar destino",
			"♜", Color(0.84, 0.80, 0.74), "landmarks", 11, 2.2)
	if world_map != null and world_map.has_method("swamp_hazards"):
		for h in world_map.swamp_hazards():
			_add_poi_marker(
				h["pos"], "Poço Tóxico",
				"Pântano Perigoso (lama + veneno)\nClique para marcar destino",
				"☣", Color(0.56, 0.96, 0.30), "hazards", 11, 99.0)

func _add_poi_marker(pos: Vector2, nome: String, categoria: String, glyph: String,
		col: Color, category: String, font_sz: int, min_label_zoom: float) -> Dictionary:
	var norm := _world_to_norm(pos)
	var btn := Button.new()
	btn.text = glyph
	var side := float(maxi(font_sz + 6, 16))
	btn.custom_minimum_size = Vector2(side, side)
	btn.size = btn.custom_minimum_size
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = "%s\n%s" % [nome, categoria]
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.pressed.connect(set_waypoint.bind(pos, nome))
	_canvas.add_child(btn)

	var lbl: Label = null
	if min_label_zoom < 50.0:
		lbl = _make_marker_label(nome, 9, col.lightened(0.32))
		_canvas.add_child(lbl)

	var item := {
		"btn": btn, "lbl": lbl, "norm": norm, "world": pos, "name": nome,
		"category": category, "min_label_zoom": min_label_zoom,
	}
	_marker_items.append(item)
	return item

func _make_marker_label(text: String, font_sz: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(130, 18)
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl

# --- Estado dinâmico (Waypoint & Pontes) -------------------------------------

func set_waypoint(world_pos: Vector2, label_name: String = "Marcador") -> void:
	_has_waypoint = true
	_waypoint_world = world_pos
	_waypoint_name = label_name
	if _clear_wp_btn != null:
		_clear_wp_btn.disabled = false
	_update_vector_overlay()
	waypoint_changed.emit(true, world_pos, label_name)

func clear_waypoint() -> void:
	if not _has_waypoint:
		return
	_has_waypoint = false
	_waypoint_name = ""
	if _clear_wp_btn != null:
		_clear_wp_btn.disabled = true
	_update_vector_overlay()
	waypoint_changed.emit(false, Vector2.ZERO, "")

func set_bridge_broken(bridge_id: String, broken: bool) -> void:
	_broken_bridges[bridge_id] = broken
	if _bridge_markers.has(bridge_id):
		_apply_bridge_visual(_bridge_markers[bridge_id], broken)
	_update_vector_overlay()

func _apply_bridge_visual(item: Dictionary, broken: bool) -> void:
	var btn: Button = item["btn"]
	if broken:
		btn.text = "⊘"
		btn.add_theme_color_override("font_color", Color(1.0, 0.28, 0.24))
		btn.tooltip_text = "%s\n⚠ PONTE DESABADA! Reconstruindo em breve..." % String(item["name"])
	else:
		btn.text = "═"
		btn.add_theme_color_override("font_color", item["base_color"] as Color)
		btn.tooltip_text = String(item["base_tip"])

func _on_mount_clicked() -> void:
	if player != null and player.has_method("get_parked_mount_pos"):
		var mpos: Vector3 = player.call("get_parked_mount_pos")
		if mpos != Vector3.INF:
			set_waypoint(Vector2(mpos.x, mpos.z), "Cavalo e Carroça")

func set_sailing_system(s) -> void:
	sailing_system = s

## Atualiza marcadores de Baús Escondidos e Puzzles Rúnicos revelados pelas Torres de Vigia.
func set_revealed_secrets(secrets: Array) -> void:
	for sm in _secret_markers:
		_marker_items.erase(sm)
		var btn: Button = sm.get("btn")
		if btn != null and is_instance_valid(btn):
			btn.queue_free()
		var lbl = sm.get("lbl")
		if lbl != null and is_instance_valid(lbl):
			(lbl as Node).queue_free()
	_secret_markers.clear()
	if _canvas == null:
		return
	for sc in secrets:
		var kind: StringName = sc.get("kind", &"chest")
		var is_pz := kind == &"puzzle"
		var tip := "Puzzle Rúnico (I → II → III) · Drop Épico/Lendário!\nClique para marcar destino" if is_pz \
			else "Baú de Tesouro Revelado!\nClique para marcar destino"
		var item := _add_poi_marker(
			sc["pos"], String(sc["nome"]), tip,
			"❖" if is_pz else "💎",
			Color(0.86, 0.56, 1.0) if is_pz else Color(1.0, 0.88, 0.34),
			"landmarks", 12, 1.65)
		_secret_markers.append(item)
	_apply_transform()

func set_world_event(active: bool, world_pos: Vector2, title: String = "",
		col: Color = Color(1.0, 0.56, 0.16), glyph: String = "⚡") -> void:
	_has_event = active
	_event_world = world_pos
	_event_title = title
	_event_color = col
	if _event_marker != null:
		_event_marker.visible = active
		_event_marker.text = glyph
		_event_marker.add_theme_color_override("font_color", col.lightened(0.18))
		_event_marker.tooltip_text = "EVENTO MUNDIAL: %s\nClique para marcar destino" % title
	_update_dynamic_positions()

func _on_boat_clicked() -> void:
	if sailing_system != null and sailing_system.has_method("get_boat_world_pos"):
		var bpos: Vector3 = sailing_system.call("get_boat_world_pos")
		if bpos != Vector3.INF:
			set_waypoint(Vector2(bpos.x, bpos.z), "Meu Barco à Vela")

func _on_event_clicked() -> void:
	if _has_event:
		set_waypoint(_event_world, _event_title)

# --- Layout, Zoom e Pan ------------------------------------------------------

func is_open() -> bool:
	return _root != null and _root.visible

func _base_size() -> Vector2:
	if _viewport != null:
		if _viewport.size.x >= 10.0 and _viewport.size.y >= 10.0:
			return _viewport.size
		if _viewport.custom_minimum_size.x >= 10.0 and _viewport.custom_minimum_size.y >= 10.0:
			return _viewport.custom_minimum_size
	return DEFAULT_VIEW_SIZE

func _world_to_norm(world_pos: Vector2) -> Vector2:
	return Vector2(
		(world_pos.x - _origin.x) / maxf(_extent.x, 1.0),
		(world_pos.y - _origin.y) / maxf(_extent.y, 1.0)
	).clamp(Vector2.ZERO, Vector2.ONE)

func _local_vp_to_world(vp_pos: Vector2) -> Vector2:
	var csz := _base_size() * _zoom
	var norm := (vp_pos - _pan) / Vector2(maxf(csz.x, 1.0), maxf(csz.y, 1.0))
	norm = norm.clamp(Vector2.ZERO, Vector2.ONE)
	return _origin + norm * _extent

func _clamp_pan() -> void:
	var vsz := _base_size()
	var csz := vsz * _zoom
	_pan.x = clampf(_pan.x, minf(0.0, vsz.x - csz.x), 0.0)
	_pan.y = clampf(_pan.y, minf(0.0, vsz.y - csz.y), 0.0)

func _zoom_at(new_zoom: float, vp_anchor: Vector2) -> void:
	var clamped := clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(clamped, _zoom):
		return
	var vsz := _base_size()
	var old_csz := vsz * _zoom
	var norm := (vp_anchor - _pan) / Vector2(maxf(old_csz.x, 1.0), maxf(old_csz.y, 1.0))
	_zoom = clamped
	var new_csz := vsz * _zoom
	_pan = vp_anchor - norm * new_csz
	_clamp_pan()
	_apply_transform()

func _reset_view() -> void:
	_zoom = MIN_ZOOM
	_pan = Vector2.ZERO
	_apply_transform()

func _center_on_player() -> void:
	if player == null:
		return
	var target_zoom := maxf(_zoom, 2.2)
	_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	var vsz := _base_size()
	var csz := vsz * _zoom
	var p := player.global_position
	var norm := _world_to_norm(Vector2(p.x, p.z))
	_pan = vsz * 0.5 - norm * csz
	_clamp_pan()
	_apply_transform()

func _on_viewport_resized() -> void:
	_clamp_pan()
	_apply_transform()

func _apply_transform() -> void:
	if _canvas == null or _map_rect == null:
		return
	var csz := _base_size() * _zoom
	_canvas.position = _pan
	_canvas.size = csz
	_map_rect.size = csz
	if _vector_layer != null:
		_vector_layer.size = csz
	if _zoom_label != null:
		_zoom_label.text = "%.1f×" % _zoom

	var letter_alpha := lerpf(0.42, 0.14, clampf((_zoom - 1.0) / 2.2, 0.0, 1.0))
	for item in _letter_items:
		var l: Label = item["node"]
		var norm: Vector2 = item["norm"]
		l.position = norm * csz - l.size * 0.5
		l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, letter_alpha))

	for m in _marker_items:
		var btn: Button = m["btn"]
		var lbl = m["lbl"]
		var norm: Vector2 = m["norm"]
		var p := norm * csz
		btn.position = p - btn.size * 0.5
		if lbl != null:
			var label_node := lbl as Label
			label_node.position = Vector2(p.x - label_node.size.x * 0.5, p.y + btn.size.y * 0.35)

	_refresh_visibility()
	_update_dynamic_positions()

func _refresh_visibility() -> void:
	for m in _marker_items:
		var cat: String = String(m["category"])
		var cat_on: bool = bool(_filters.get(cat, true))
		var btn: Button = m["btn"]
		btn.visible = cat_on
		var lbl = m["lbl"]
		if lbl != null:
			var min_z: float = float(m.get("min_label_zoom", 1.0))
			(lbl as Label).visible = cat_on and (_zoom >= min_z)
	_update_vector_overlay()

func _update_dynamic_positions() -> void:
	if _canvas == null:
		return
	var csz := _canvas.size
	if player != null and _arrow != null:
		var p := player.global_position
		var norm := _world_to_norm(Vector2(p.x, p.z))
		_arrow.position = norm * csz
		var dir = player.get("facing_dir")
		if dir is Vector3 and (dir as Vector3).length_squared() > 0.01:
			var d: Vector3 = dir
			_arrow.set_heading(atan2(d.x, -d.z))
		elif get_viewport().get_camera_3d() != null:
			var fwd := -get_viewport().get_camera_3d().global_basis.z
			_arrow.set_heading(atan2(fwd.x, -fwd.z))

	if _mount_marker != null:
		if player != null and player.has_method("get_parked_mount_pos"):
			var mpos: Vector3 = player.call("get_parked_mount_pos")
			if mpos != Vector3.INF:
				var mnorm := _world_to_norm(Vector2(mpos.x, mpos.z))
				_mount_marker.position = mnorm * csz - _mount_marker.size * 0.5
				_mount_marker.visible = true
			else:
				_mount_marker.visible = false
		else:
			_mount_marker.visible = false

	if _boat_marker != null:
		if sailing_system != null and sailing_system.has_method("get_boat_world_pos"):
			var bpos: Vector3 = sailing_system.call("get_boat_world_pos")
			if bpos != Vector3.INF:
				var bnorm := _world_to_norm(Vector2(bpos.x, bpos.z))
				_boat_marker.position = bnorm * csz - _boat_marker.size * 0.5
				_boat_marker.visible = true
			else:
				_boat_marker.visible = false
		else:
			_boat_marker.visible = false

	if _event_marker != null:
		_event_marker.visible = _has_event
		if _has_event:
			var enorm := _world_to_norm(_event_world)
			_event_marker.position = enorm * csz - _event_marker.size * 0.5

	_update_vector_overlay()

func _update_vector_overlay() -> void:
	if _vector_layer == null or _canvas == null:
		return
	var csz := _canvas.size
	_vector_layer.has_player = player != null
	if player != null:
		var p := player.global_position
		_vector_layer.player_pos = _world_to_norm(Vector2(p.x, p.z)) * csz
	_vector_layer.has_waypoint = _has_waypoint
	if _has_waypoint:
		_vector_layer.waypoint_pos = _world_to_norm(_waypoint_world) * csz
	_vector_layer.has_event = _has_event
	if _has_event:
		_vector_layer.event_pos = _world_to_norm(_event_world) * csz
		_vector_layer.event_color = _event_color
	_vector_layer.broken_bridge_pts.clear()
	if bool(_filters.get("bridges", true)):
		for bid in _broken_bridges:
			if bool(_broken_bridges[bid]) and _bridge_markers.has(bid):
				var item: Dictionary = _bridge_markers[bid]
				var norm: Vector2 = item["norm"]
				_vector_layer.broken_bridge_pts.append(norm * csz)
	_vector_layer.queue_redraw()

# --- Eventos de entrada (Zoom, Pan, Waypoint, Teclado) -----------------------

func _open_map() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("book_open", Vector3.INF, -4.0)
	_apply_transform()

func _close_map() -> void:
	if _root != null:
		_root.visible = false
	Sfx.play("book_close", Vector3.INF, -4.0)
	_drag_candidate = false
	_drag_active = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_fast_travel(pos: Vector2, settlement_name: String) -> void:
	_close_map()
	fast_travel_requested.emit(pos, settlement_name)

## Teletransporta para o ponto do mapa sob a posição local informada.
## Público para permitir teste sem depender do layout da UI.
func request_teleport_at(local_vp_pos: Vector2) -> Vector2:
	var world_pos := _local_vp_to_world(local_vp_pos)
	_close_map()
	teleport_requested.emit(world_pos)
	return world_pos

## Há um botão de marcador visível sob o ponto global? Evita que o clique em
## uma cidade/boss dispare também o teletransporte do fundo do mapa.
func _over_marker(global_pos: Vector2) -> bool:
	if _canvas == null:
		return false
	for child in _canvas.get_children():
		if child is Button:
			var button := child as Button
			if button.visible and button.get_global_rect().has_point(global_pos):
				return true
	for item in _marker_items:
		var label = item.get("lbl")
		if label is Label and (label as Label).visible \
				and (label as Label).get_global_rect().has_point(global_pos):
			return true
	return false

func _add_territory_legend(vb: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	for b in world_map.config.biomes:
		var l := Label.new()
		l.text = "■ " + b.display_name
		l.add_theme_color_override("font_color", b.color_primary.lightened(0.18))
		l.add_theme_font_size_override("font_size", 13)
		row.add_child(l)
	vb.add_child(row)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		if _root.visible:
			_close_map()
		else:
			_open_map()
		get_viewport().set_input_as_handled()
	elif _root.visible and event.is_action_pressed("ui_cancel"):
		_close_map()
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if _root == null or not _root.visible:
		return

	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
					_zoom_at(_zoom * ZOOM_STEP, _base_size() * 0.5)
					get_viewport().set_input_as_handled()
					return
				KEY_MINUS, KEY_KP_SUBTRACT:
					_zoom_at(_zoom / ZOOM_STEP, _base_size() * 0.5)
					get_viewport().set_input_as_handled()
					return
				KEY_C:
					_center_on_player()
					get_viewport().set_input_as_handled()
					return
				KEY_R:
					_reset_view()
					get_viewport().set_input_as_handled()
					return
				KEY_DELETE, KEY_BACKSPACE:
					clear_waypoint()
					get_viewport().set_input_as_handled()
					return

	if _viewport == null:
		return
	var vp_rect := _viewport.get_global_rect()

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var inside := vp_rect.has_point(mb.global_position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and inside:
			_zoom_at(_zoom * ZOOM_STEP, mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and inside:
			_zoom_at(_zoom / ZOOM_STEP, mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and inside:
			_handle_right_click(mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and inside:
				_drag_candidate = true
				_drag_active = false
				_drag_press_pos = mb.global_position
			elif not mb.pressed and _drag_candidate:
				_drag_candidate = false
				if _drag_active:
					_drag_active = false
					get_viewport().set_input_as_handled()
					return
				# Clique simples no fundo do mapa: teletransporta.
				if inside and not _over_marker(mb.global_position):
					request_teleport_at(mb.global_position - vp_rect.position)
					get_viewport().set_input_as_handled()
					return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_candidate:
			if not _drag_active and mm.global_position.distance_to(_drag_press_pos) > 5.0:
				_drag_active = true
			if _drag_active:
				_pan += mm.relative
				_clamp_pan()
				_apply_transform()
				get_viewport().set_input_as_handled()
				return
		if vp_rect.has_point(mm.global_position):
			_update_hover_status(mm.global_position - vp_rect.position)

func _handle_right_click(local_vp_pos: Vector2) -> void:
	var csz := _base_size() * _zoom
	var canvas_pt := local_vp_pos - _pan
	# Se clicou perto do marcador atual, remove o marcador.
	if _has_waypoint:
		var wp_pt := _world_to_norm(_waypoint_world) * csz
		if canvas_pt.distance_to(wp_pt) <= 18.0:
			clear_waypoint()
			return
	# Se clicou em cima de um marcador visível, encaixa no ponto exato dele.
	var best_item: Dictionary = {}
	var best_d := 16.0
	for m in _marker_items:
		var btn: Button = m["btn"]
		if not btn.visible:
			continue
		var norm: Vector2 = m["norm"]
		var d := canvas_pt.distance_to(norm * csz)
		if d < best_d:
			best_d = d
			best_item = m
	if not best_item.is_empty():
		set_waypoint(best_item["world"] as Vector2, String(best_item["name"]))
		return
	var wpos := _local_vp_to_world(local_vp_pos)
	var bname := _biome_name_at(wpos.x, wpos.y)
	set_waypoint(wpos, "Destino (%s)" % bname)

func _update_hover_status(local_vp_pos: Vector2) -> void:
	if _status_label == null or world_map == null:
		return
	var wpos := _local_vp_to_world(local_vp_pos)
	var bname := _biome_name_at(wpos.x, wpos.y)
	var h: float = world_map.get_height_fast(wpos.x, wpos.y)
	var alt_txt := "Oceano" if h < 0.0 else ("Alt: %.0f m" % h)
	var parts: PackedStringArray = [
		"Território: %s" % bname,
		"X: %.0f  Z: %.0f" % [wpos.x, wpos.y],
		alt_txt,
	]
	if player != null:
		var p := player.global_position
		var d := Vector2(p.x, p.z).distance_to(wpos)
		parts.append("Dist: %s" % _format_dist(d))
	if _has_waypoint and player != null:
		var p := player.global_position
		var wd := Vector2(p.x, p.z).distance_to(_waypoint_world)
		parts.append("◎ %s (%s)" % [_waypoint_name, _format_dist(wd)])
	_status_label.text = "  ·  ".join(parts)

func _biome_name_at(wx: float, wz: float) -> String:
	var bid: StringName = world_map.get_biome_id(wx, wz)
	for b in world_map.config.biomes:
		if b.id == bid:
			return b.display_name
	return String(bid)

static func _format_dist(meters: float) -> String:
	if meters >= 1000.0:
		return "%.1f km" % (meters / 1000.0)
	return "%.0f m" % meters

func _process(delta: float) -> void:
	if _root == null or not _root.visible:
		return
	_anim_time += delta
	if _vector_layer != null:
		_vector_layer.pulse_time = _anim_time
	_update_dynamic_positions()
