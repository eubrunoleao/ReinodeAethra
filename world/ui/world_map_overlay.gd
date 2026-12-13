extends CanvasLayer
## Mapamundi interativo do continente (tecla M): exibe relevo, rios, magma,
## estradas, marcadores de cidades/vilarejos com nomes, seta do jogador e
## viagem rápida ao clicar nas capitais (Waystones).

signal fast_travel_requested(world_pos: Vector2, settlement_name: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WORLD_POIS := preload("res://world/core/world_pois.gd")

const TERRITORY_LETTERS := {
	&"humano": "H", &"draconiano": "D", &"elfo": "E",
	&"anao": "A", &"orc": "O", &"sombrio": "S",
}

var world_map
var player: Node3D
var map_texture: ImageTexture

var _root: Control
var _map_rect: TextureRect
var _arrow: Arrow
var _mount_marker: Button
var _origin: Vector2 = Vector2.ZERO
var _extent: Vector2 = Vector2.ONE
var _letter_items: Array[Dictionary] = []
var _marker_items: Array[Dictionary] = []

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

func setup(map, p_player: Node3D, p_texture: ImageTexture = null) -> void:
	world_map = map
	player = p_player
	_origin = map.origin
	_extent = Vector2(map.config.world_width, map.config.world_depth)
	map_texture = p_texture if p_texture != null else ImageTexture.create_from_image(world_map.build_map_image())
	_build_ui()

func _build_ui() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.07, 0.76)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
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
	_map_rect.custom_minimum_size = Vector2(780, 546)
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_map_rect.texture = map_texture
	_map_rect.mouse_filter = Control.MOUSE_FILTER_PASS
	_map_rect.resized.connect(_layout_markers)
	vb.add_child(_map_rect)

	_add_territory_letters()
	_add_settlement_markers()
	_add_camp_markers()
	_add_bridge_markers()
	_add_landmark_markers()

	_arrow = Arrow.new()
	_arrow.custom_minimum_size = Vector2.ZERO
	_map_rect.add_child(_arrow)

	_mount_marker = Button.new()
	_mount_marker.text = "♞"
	_mount_marker.custom_minimum_size = Vector2(20, 20)
	_mount_marker.size = Vector2(20, 20)
	_mount_marker.flat = true
	_mount_marker.focus_mode = Control.FOCUS_NONE
	_mount_marker.tooltip_text = "Seu Cavalo e Carroça (estacionado)\nPressione [E] perto ou [H]/[G] para chamar"
	_mount_marker.add_theme_font_size_override("font_size", 15)
	_mount_marker.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	_mount_marker.visible = false
	_map_rect.add_child(_mount_marker)

	var legend := Label.new()
	legend.text = "★ Capital  ·  • Vila / ◦ Aldeia  ·  ♞ Cavalo/Carroça  ·  ◆ Guardas  ·  ✕ Monstros  ·  ═ Ponte  ·  ▲ Marco  ·  ☠ Brejo  ·  %s: fechar" % Settings.key_label(&"map")
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 12)
	legend.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	vb.add_child(legend)
	_add_territory_legend(vb)
	_layout_markers()

func _add_territory_letters() -> void:
	var centroids: Dictionary = world_map.territory_centroids()
	for b in world_map.config.biomes:
		var center: Vector2 = centroids.get(b.id, b.center)
		var norm := Vector2((center.x - _origin.x) / _extent.x, (center.y - _origin.y) / _extent.y)
		var l := Label.new()
		l.text = String(TERRITORY_LETTERS.get(b.id, "?"))
		l.size = Vector2(56, 56)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 36)
		l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.45))
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.07, 0.70))
		l.add_theme_constant_override("outline_size", 6)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map_rect.add_child(l)
		_letter_items.append({"node": l, "norm": norm})

func _add_settlement_markers() -> void:
	for def in SETTLEMENTS.settlements():
		var pos: Vector2 = def["pos"]
		var tipo: String = String(def["tipo"])
		var is_cap: bool = tipo == "capital"
		var is_hamlet: bool = tipo == "aldeia"
		var nome: String = String(def["nome"])
		var norm := Vector2((pos.x - _origin.x) / _extent.x, (pos.y - _origin.y) / _extent.y)

		var btn := Button.new()
		btn.text = "★" if is_cap else ("◦" if is_hamlet else "•")
		btn.custom_minimum_size = Vector2(24, 24) if is_cap else (Vector2(14, 14) if is_hamlet else Vector2(16, 16))
		btn.size = btn.custom_minimum_size
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		var tipo_lbl := "Capital" if is_cap else ("Aldeia" if is_hamlet else "Vilarejo")
		btn.tooltip_text = "%s (%s)%s" % [
			nome, tipo_lbl,
			"\nClique para viagem rápida (Waystone)" if is_cap else "",
		]
		btn.add_theme_font_size_override("font_size", 16 if is_cap else (11 if is_hamlet else 13))
		btn.add_theme_color_override("font_color",
			Color(1.0, 0.88, 0.32) if is_cap else (Color(0.92, 0.86, 0.68, 0.90) if is_hamlet else Color(0.98, 0.92, 0.74)))
		btn.add_theme_color_override("font_hover_color", Color(0.45, 0.92, 1.0))
		if is_cap:
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			btn.pressed.connect(_on_fast_travel.bind(pos, nome))
		_map_rect.add_child(btn)

		var lbl: Label = null
		if not is_hamlet:
			lbl = Label.new()
			lbl.text = nome
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.size = Vector2(120, 18)
			lbl.add_theme_font_size_override("font_size", 11 if is_cap else 9)
			lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84) if is_cap else Color(0.84, 0.86, 0.90, 0.85))
			lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
			lbl.add_theme_constant_override("outline_size", 4)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_map_rect.add_child(lbl)

		_marker_items.append({"btn": btn, "lbl": lbl, "norm": norm})

func _add_camp_markers() -> void:
	for gc in WORLD_POIS.guard_camps():
		_make_camp_marker(gc["pos"], String(gc["nome"]), "Acampamento de Guardas", "◆", Color(0.45, 0.82, 1.0))
	for mc in WORLD_POIS.monster_camps():
		_make_camp_marker(mc["pos"], String(mc["nome"]), "Acampamento de Monstros", "✕", Color(1.0, 0.40, 0.32))

func _add_bridge_markers() -> void:
	if world_map == null or not world_map.has_method("continental_bridges"):
		return
	for br in world_map.continental_bridges():
		var is_mag := bool(br.get("is_magma", false))
		var col := Color(1.0, 0.65, 0.30) if is_mag else Color(0.95, 0.82, 0.45)
		var warn := " · Lava abaixo!" if is_mag else " · Cânion com crocodilos abaixo!"
		_make_camp_marker(br["pos"], String(br["nome"]),
			"Ponte Destrutível (%s)%s" % [String(br["river_name"]), warn], "═", col)

func _add_landmark_markers() -> void:
	_make_camp_marker(Vector2(3400.0, 2300.0), "Vulcão de Ragnar",
		"Cratera de Lava Ativa · Reino Dracônico", "▲", Color(1.0, 0.40, 0.12))
	_make_camp_marker(Vector2(1900.0, -2520.0), "Monte Eldros",
		"Pico Mais Alto de Aethra · Caverna Subterrânea dos Anões", "▲", Color(0.84, 0.90, 1.0))
	if world_map != null and world_map.has_method("swamp_hazards"):
		for h in world_map.swamp_hazards():
			_make_camp_marker(h["pos"], "Poço Tóxico",
				"Pântano Perigoso (lama + veneno)", "☠", Color(0.55, 0.96, 0.28))

func _make_camp_marker(pos: Vector2, nome: String, categoria: String, glyph: String, col: Color) -> void:
	var norm := Vector2((pos.x - _origin.x) / _extent.x, (pos.y - _origin.y) / _extent.y)
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(14, 14)
	btn.size = btn.custom_minimum_size
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "%s\n%s" % [nome, categoria]
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_map_rect.add_child(btn)
	_marker_items.append({"btn": btn, "lbl": null, "norm": norm})

func _layout_markers() -> void:
	if _map_rect == null:
		return
	var sz := _map_rect.size
	if sz.x < 10.0 or sz.y < 10.0:
		sz = _map_rect.custom_minimum_size
	for item in _letter_items:
		var l: Label = item["node"]
		var norm: Vector2 = item["norm"]
		l.position = norm * sz - l.size * 0.5
	for m in _marker_items:
		var btn: Button = m["btn"]
		var lbl = m["lbl"]
		var norm: Vector2 = m["norm"]
		var p := norm * sz
		btn.position = p - btn.size * 0.5
		if lbl != null:
			(lbl as Label).position = Vector2(p.x - (lbl as Label).size.x * 0.5, p.y + btn.size.y * 0.35)

func _on_fast_travel(pos: Vector2, settlement_name: String) -> void:
	_root.visible = false
	fast_travel_requested.emit(pos, settlement_name)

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
		if _root.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_layout_markers()
		get_viewport().set_input_as_handled()
	elif _root.visible and event.is_action_pressed("ui_cancel"):
		_root.visible = false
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
		_arrow.set_heading(atan2(d.x, -d.z))
	if _mount_marker != null:
		if player.has_method("get_parked_mount_pos"):
			var mpos: Vector3 = player.call("get_parked_mount_pos")
			if mpos != Vector3.INF:
				var mnorm := Vector2((mpos.x - _origin.x) / _extent.x, (mpos.z - _origin.y) / _extent.y).clamp(Vector2.ZERO, Vector2.ONE)
				_mount_marker.position = mnorm * _map_rect.size - _mount_marker.size * 0.5
				_mount_marker.visible = true
			else:
				_mount_marker.visible = false
		else:
			_mount_marker.visible = false
