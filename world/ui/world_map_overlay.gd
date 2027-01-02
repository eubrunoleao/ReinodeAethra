extends CanvasLayer
## Mapamundi interativo do continente de Aethra (tecla M):
## - Névoa de Exploração (Fog of War) persistente + % de descoberta (total e por reino)
## - Sincronização de Torres de Vigia dissipa grande raio de névoa
## - Cartografia completa: nomes estilizados dos 6 reinos + nível recomendado, rosa-dos-ventos e barra de escala
## - Painel lateral de busca, viagem rápida (Capitais + Santuários descobertos), chefes, reinos e pinos
## - Pinos personalizados do jogador (⚔, 💎, 🏕, ⭐, ⚠) salvos no perfil e sincronizados com o minimapa
## - 12 filtros de camada, zoom suave (1x–4.5x), pan, waypoint e estado ao vivo das pontes/eventos

signal fast_travel_requested(world_pos: Vector2, settlement_name: String)
signal waypoint_changed(active: bool, world_pos: Vector2, label_name: String)
signal fog_state_changed(tex: ImageTexture, enabled: bool)
signal pins_changed(pins: Array)
signal profile_changed

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WORLD_POIS := preload("res://world/core/world_pois.gd")
const WORLD_INTERIORS := preload("res://world/core/world_interiors.gd")
const WORLD_MONUMENTS := preload("res://world/core/world_monuments.gd")
const WATERWAYS := preload("res://world/core/waterways_builder.gd")
const PLAYER_HOUSE := preload("res://world/core/player_house.gd")
const WORLD_SECRETS_NIGHT := preload("res://world/core/world_secrets_night.gd")
const WORLD_OCEANS := preload("res://world/core/world_oceans.gd")
const WORLD_ROADS_LIFE := preload("res://world/core/world_roads_life.gd")
const WORLD_CEMETERIES := preload("res://world/core/world_cemeteries.gd")
const WORLD_EXOTIC_MOUNTS := preload("res://world/core/world_exotic_mounts.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const MIN_ZOOM := 1.0
const MAX_ZOOM := 4.5
const ZOOM_STEP := 1.25
const DEFAULT_VIEW_SIZE := Vector2(740.0, 518.0)

const FOG_W := 100
const FOG_H := 70
const FOG_CELLS := FOG_W * FOG_H
const PLAYER_REVEAL_RADIUS := 360.0
const TOWER_REVEAL_RADIUS := 1450.0
const SHRINE_REVEAL_RADIUS := 520.0
const FAST_TRAVEL_REVEAL_RADIUS := 440.0
const MAX_PINS := 30

const REALM_INFO := {
	&"humano":     {"title": "REINO HUMANO",     "sub": "Planícies · Nv 1–8",        "lv": "Nv 1–8",   "color": Color("#f0dc92")},
	&"orc":        {"title": "PÂNTANO ORC",      "sub": "Brejo · Nv 8–14",           "lv": "Nv 8–14",  "color": Color("#98d870")},
	&"elfo":       {"title": "FLORESTA ÉLFICA",  "sub": "Elysiania · Nv 10–16",      "lv": "Nv 10–16", "color": Color("#70ecc0")},
	&"anao":       {"title": "MONTANHAS ANÃS",   "sub": "Serra de Eldros · Nv 14–20","lv": "Nv 14–20", "color": Color("#a8ccee")},
	&"sombrio":    {"title": "FLORESTA SOMBRIA", "sub": "Terras do Véu · Nv 16–22",  "lv": "Nv 16–22", "color": Color("#c292f8")},
	&"draconiano": {"title": "TERRAS DRACÔNICAS","sub": "Vulcão de Ragnar · Nv 18–26","lv": "Nv 18–26","color": Color("#ff905c")},
}

const PIN_PRESETS := [
	{"icon": "⚔", "name": "Combate",     "color": Color(1.0, 0.38, 0.36)},
	{"icon": "💎", "name": "Tesouro",     "color": Color(1.0, 0.88, 0.34)},
	{"icon": "🏕", "name": "Acampamento", "color": Color(0.55, 0.96, 0.62)},
	{"icon": "⭐", "name": "Favorito",    "color": Color(0.50, 0.90, 1.0)},
	{"icon": "⚠", "name": "Perigo",      "color": Color(1.0, 0.62, 0.24)},
]

const FILTER_DEFS := [
	{"id": "settlements", "glyph": "★", "name": "Cidades",    "color": Color(1.0, 0.88, 0.36)},
	{"id": "bosses",      "glyph": "☠", "name": "Bosses",     "color": Color(1.0, 0.34, 0.42)},
	{"id": "shrines",     "glyph": "✦", "name": "Santuários", "color": Color(0.50, 0.96, 1.0)},
	{"id": "towers",      "glyph": "♜", "name": "Torres",     "color": Color(0.92, 0.84, 0.66)},
	{"id": "dungeons",    "glyph": "⛩", "name": "Masmorras",  "color": Color(0.86, 0.54, 1.0)},
	{"id": "secrets",     "glyph": "💎", "name": "Tesouros",   "color": Color(1.0, 0.86, 0.30)},
	{"id": "pins",        "glyph": "📌", "name": "Pinos",      "color": Color(0.45, 0.94, 0.78)},
	{"id": "bridges",     "glyph": "═", "name": "Pontes",     "color": Color(0.95, 0.82, 0.45)},
	{"id": "landmarks",   "glyph": "▲", "name": "Marcos",     "color": Color(0.76, 0.92, 1.0)},
	{"id": "guards",      "glyph": "◆", "name": "Guardas",    "color": Color(0.45, 0.82, 1.0)},
	{"id": "monsters",    "glyph": "✕", "name": "Monstros",   "color": Color(1.0, 0.46, 0.34)},
	{"id": "hazards",     "glyph": "☣", "name": "Perigos",    "color": Color(0.58, 0.96, 0.32)},
]

var world_map
var player: Node3D
var profile: PlayerProfile
var sailing_system
var map_texture: ImageTexture

var _root: Control
var _viewport: Control
var _canvas: Control
var _map_rect: TextureRect
var _fog_rect: TextureRect
var _vector_layer: MapVectorOverlay
var _chrome_layer: CartographyChrome
var _arrow: Arrow
var _mount_marker: Button
var _boat_marker: Button
var _event_marker: Button
var _house_marker: Button
var _has_house: bool = false
var _house_world: Vector2 = Vector2.ZERO
var _house_stage: int = -1
var _house_label: String = ""
var _fair_marker: Button
var _has_fair: bool = false
var _fair_world: Vector2 = Vector2.ZERO
var _fair_label: String = ""
var _hamlet_markers: Dictionary = {}
var _status_label: Label
var _zoom_label: Label
var _explore_badge: Label
var _season_badge: Label
var _clear_wp_btn: Button
var _fog_toggle_btn: Button
var _pin_mode_btn: Button
var _sidebar_toggle_btn: Button
var _pin_banner: PanelContainer
var _pin_banner_lbl: Label

# Painel lateral (Índice / Viagem Rápida / Chefes / Reinos / Pinos)
var _sidebar_panel: PanelContainer
var _sidebar_open: bool = true
var _sidebar_tab: String = "travel"
var _sidebar_tab_btns: Dictionary = {}
var _sidebar_search: LineEdit
var _sidebar_list: VBoxContainer
var _sidebar_explore_lbl: Label
var _sidebar_explore_bar: ProgressBar
var _pin_label_input: LineEdit
var _selected_pin_preset: int = 3 # ⭐ Favorito por padrão
var _pin_place_mode: bool = false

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
var _realm_labels: Array[Dictionary] = []
var _marker_items: Array[Dictionary] = []
var _bridge_markers: Dictionary = {}   # bridge_id -> item dict
var _broken_bridges: Dictionary = {}   # bridge_id -> bool
var _secret_markers: Array[Dictionary] = []
var _pin_markers: Array[Dictionary] = []
var _shrine_markers: Dictionary = {}   # shrine_id -> item dict

# Estado da Névoa de Exploração (Fog of War)
var _fog_enabled: bool = true
var _fog_bits: PackedByteArray = PackedByteArray()
var _fog_noise: PackedFloat32Array = PackedFloat32Array()
var _cell_land: PackedByteArray = PackedByteArray()
var _cell_biome: PackedInt32Array = PackedInt32Array()
var _total_land_cells: int = 1
var _explored_land_cells: int = 0
var _biome_land_total: Dictionary = {}
var _biome_land_explored: Dictionary = {}
var _fog_img: Image
var _fog_tex: ImageTexture
var _fog_check_timer: float = 0.0
var _fog_save_timer: float = 0.0
var _fog_dirty_save: bool = false
var _last_fog_pos: Vector2 = Vector2(1e9, 1e9)
var _pin_seq: int = 0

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

class CartographyChrome:
	extends Control

	var meters_per_px: float = 12.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 120.0 or h < 120.0:
			return
		var font := ThemeDB.fallback_font
		var gold_line := Color(0.84, 0.72, 0.44, 0.42)
		var gold_bright := Color(1.0, 0.88, 0.52, 0.88)

		# Moldura cartográfica dupla discreta com cantoneiras douradas.
		draw_rect(Rect2(6.0, 6.0, w - 12.0, h - 12.0), gold_line, false, 1.0)
		var c_len := 16.0
		for corner in [
			[Vector2(6.0, 6.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)],
			[Vector2(w - 6.0, 6.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0)],
			[Vector2(6.0, h - 6.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0)],
			[Vector2(w - 6.0, h - 6.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)],
		]:
			var o: Vector2 = corner[0]
			var dx: Vector2 = corner[1]
			var dy: Vector2 = corner[2]
			draw_line(o, o + dx * c_len, gold_bright, 2.0, true)
			draw_line(o, o + dy * c_len, gold_bright, 2.0, true)

		# Rosa-dos-Ventos (canto superior direito do mapa).
		var rc := Vector2(w - 44.0, 44.0)
		draw_circle(rc, 27.0, Color(0.03, 0.04, 0.07, 0.58))
		draw_arc(rc, 24.0, 0.0, TAU, 36, Color(0.84, 0.72, 0.44, 0.65), 1.2, true)
		draw_arc(rc, 19.0, 0.0, TAU, 28, Color(0.84, 0.72, 0.44, 0.30), 1.0, true)
		# Pontas diagonais (menores).
		for i in 4:
			var ang := PI * 0.25 + float(i) * PI * 0.5
			var tip := rc + Vector2(cos(ang), sin(ang)) * 13.5
			var lpt := rc + Vector2(cos(ang - 0.35), sin(ang - 0.35)) * 4.0
			var rpt := rc + Vector2(cos(ang + 0.35), sin(ang + 0.35)) * 4.0
			draw_colored_polygon(PackedVector2Array([rc, lpt, tip, rpt]), Color(0.66, 0.56, 0.36, 0.72))
		# Pontas cardeais (maiores — Norte em dourado brilhante).
		for i in 4:
			var ang := -PI * 0.5 + float(i) * PI * 0.5
			var tip := rc + Vector2(cos(ang), sin(ang)) * 20.0
			var lpt := rc + Vector2(cos(ang - 0.28), sin(ang - 0.28)) * 5.0
			var rpt := rc + Vector2(cos(ang + 0.28), sin(ang + 0.28)) * 5.0
			var col_a := Color(1.0, 0.88, 0.42, 0.96) if i == 0 else Color(0.88, 0.84, 0.72, 0.88)
			var col_b := Color(0.68, 0.52, 0.22, 0.92) if i == 0 else Color(0.46, 0.42, 0.36, 0.82)
			draw_colored_polygon(PackedVector2Array([rc, lpt, tip]), col_a)
			draw_colored_polygon(PackedVector2Array([rc, tip, rpt]), col_b)
		draw_circle(rc, 2.6, Color(1.0, 0.92, 0.62))
		draw_string(font, rc + Vector2(-8.0, -25.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 10, gold_bright)
		draw_string(font, rc + Vector2(-8.0, 33.0), "S", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 9, Color(0.84, 0.80, 0.72, 0.80))
		draw_string(font, rc + Vector2(21.0, 3.5), "L", HORIZONTAL_ALIGNMENT_CENTER, 14.0, 9, Color(0.84, 0.80, 0.72, 0.80))
		draw_string(font, rc + Vector2(-36.0, 3.5), "O", HORIZONTAL_ALIGNMENT_CENTER, 14.0, 9, Color(0.84, 0.80, 0.72, 0.80))

		# Barra de escala dinâmica (canto inferior esquerdo do mapa).
		var target_m := meters_per_px * 95.0
		var nice_m := 1000.0
		if target_m < 350.0:
			nice_m = 250.0
		elif target_m < 750.0:
			nice_m = 500.0
		elif target_m < 1500.0:
			nice_m = 1000.0
		else:
			nice_m = 2000.0
		var bar_px := clampf(nice_m / maxf(meters_per_px, 0.1), 44.0, 150.0)
		var bx := 18.0
		var by := h - 22.0
		draw_rect(Rect2(bx - 5.0, by - 16.0, bar_px + 10.0, 24.0), Color(0.03, 0.04, 0.07, 0.62))
		draw_rect(Rect2(bx, by, bar_px * 0.5, 4.0), gold_bright)
		draw_rect(Rect2(bx + bar_px * 0.5, by, bar_px * 0.5, 4.0), Color(0.18, 0.22, 0.30, 0.90))
		draw_rect(Rect2(bx, by, bar_px, 4.0), gold_bright, false, 1.0)
		var scale_txt := ("%.0f km" % (nice_m / 1000.0)) if nice_m >= 1000.0 else ("%.0f m" % nice_m)
		draw_string(font, Vector2(bx, by - 4.0), scale_txt, HORIZONTAL_ALIGNMENT_LEFT, bar_px + 16.0, 10, Color(0.95, 0.92, 0.82, 0.92))

func setup(map, p_player: Node3D, p_texture: ImageTexture = null) -> void:
	world_map = map
	player = p_player
	_origin = map.origin
	_extent = Vector2(map.config.world_width, map.config.world_depth)
	map_texture = p_texture if p_texture != null else ImageTexture.create_from_image(world_map.build_map_image())
	for fdef in FILTER_DEFS:
		_filters[String(fdef["id"])] = true
	_init_fog_grid()
	_build_ui()

func set_profile(p_profile: PlayerProfile) -> void:
	profile = p_profile
	if profile == null:
		return
	_fog_enabled = profile.fog_enabled
	if _fog_toggle_btn != null:
		_fog_toggle_btn.set_pressed_no_signal(_fog_enabled)
		_update_fog_button_style()
	var loaded := _decode_fog_string(profile.fog_explored)
	if not loaded:
		_seed_initial_fog()
	else:
		# Garante que torres sincronizadas e santuários descobertos estejam sempre revelados.
		_reveal_known_exploration_pois()
	_rebuild_fog_image_full()
	_rebuild_pin_markers()
	_update_exploration_labels()
	_refresh_visibility()
	_rebuild_sidebar_list()
	fog_state_changed.emit(_fog_tex, _fog_enabled)
	pins_changed.emit(get_pins())

func get_fog_texture() -> ImageTexture:
	return _fog_tex

func is_fog_enabled() -> bool:
	return _fog_enabled

func get_pins() -> Array:
	if profile == null:
		return []
	return profile.map_pins

# --- Névoa de Exploração (Fog of War) ----------------------------------------

func _init_fog_grid() -> void:
	_fog_bits.resize(FOG_CELLS)
	_fog_bits.fill(0)
	_fog_noise.resize(FOG_CELLS)
	_cell_land.resize(FOG_CELLS)
	_cell_biome.resize(FOG_CELLS)
	_biome_land_total.clear()
	_biome_land_explored.clear()
	_total_land_cells = 0
	_explored_land_cells = 0
	for b in world_map.config.biomes:
		_biome_land_total[b.id] = 0
		_biome_land_explored[b.id] = 0

	var cell_w := _extent.x / float(FOG_W)
	var cell_h := _extent.y / float(FOG_H)
	for cy in FOG_H:
		var wz := _origin.y + (float(cy) + 0.5) * cell_h
		for cx in FOG_W:
			var wx := _origin.x + (float(cx) + 0.5) * cell_w
			var idx := cy * FOG_W + cx
			# Ruído suave determinístico para aparência de nuvem/pergaminho na névoa.
			var n := sin(float(cx) * 0.43 + float(cy) * 0.29) * 0.5 + cos(float(cx) * 0.19 - float(cy) * 0.51) * 0.5
			_fog_noise[idx] = clampf(0.5 + n * 0.35, 0.0, 1.0)
			var h: float = world_map.get_height_fast(wx, wz)
			if h >= -2.0:
				_cell_land[idx] = 1
				_total_land_cells += 1
				var bid: StringName = world_map.get_biome_id(wx, wz)
				var bidx := -1
				for k in world_map.config.biomes.size():
					if world_map.config.biomes[k].id == bid:
						bidx = k
						break
				_cell_biome[idx] = bidx
				if bidx >= 0:
					_biome_land_total[bid] = int(_biome_land_total.get(bid, 0)) + 1
			else:
				_cell_land[idx] = 0
				_cell_biome[idx] = -1

	_total_land_cells = maxi(_total_land_cells, 1)
	_fog_img = Image.create(FOG_W, FOG_H, false, Image.FORMAT_RGBA8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	_seed_initial_fog()
	_rebuild_fog_image_full()

func _seed_initial_fog() -> void:
	if player != null:
		var p := player.global_position
		reveal_circle(Vector2(p.x, p.z), 520.0, false)
	if profile != null:
		var race_sn := StringName(profile.race_id)
		for def in SETTLEMENTS.settlements():
			if String(def["tipo"]) == "capital" and StringName(def["raca"]) == race_sn:
				reveal_circle(def["pos"] as Vector2, 420.0, false)
				break
	_reveal_known_exploration_pois()

func _reveal_known_exploration_pois() -> void:
	if profile == null:
		return
	for tw in WORLD_POIS.ruin_towers():
		if profile.synced_towers.has(String(tw["id"])):
			reveal_circle(tw["pos"] as Vector2, TOWER_REVEAL_RADIUS, false)
	for sh in WORLD_POIS.shrines():
		if profile.discovered_shrines.has(String(sh["id"])):
			reveal_circle(sh["pos"] as Vector2, SHRINE_REVEAL_RADIUS, false)

func reveal_circle(world_pos: Vector2, radius_m: float, save_now: bool = false) -> bool:
	if _fog_bits.is_empty():
		return false
	var cell_w := _extent.x / float(FOG_W)
	var cell_h := _extent.y / float(FOG_H)
	var cx0 := maxi(int(floor((world_pos.x - radius_m - _origin.x) / cell_w)), 0)
	var cx1 := mini(int(ceil((world_pos.x + radius_m - _origin.x) / cell_w)), FOG_W - 1)
	var cy0 := maxi(int(floor((world_pos.y - radius_m - _origin.y) / cell_h)), 0)
	var cy1 := mini(int(ceil((world_pos.y + radius_m - _origin.y) / cell_h)), FOG_H - 1)
	var r2 := radius_m * radius_m
	var changed := false
	for cy in range(cy0, cy1 + 1):
		var wz := _origin.y + (float(cy) + 0.5) * cell_h
		var dz := wz - world_pos.y
		var row := cy * FOG_W
		for cx in range(cx0, cx1 + 1):
			var idx := row + cx
			if _fog_bits[idx] != 0:
				continue
			var wx := _origin.x + (float(cx) + 0.5) * cell_w
			var dx := wx - world_pos.x
			if dx * dx + dz * dz <= r2:
				_fog_bits[idx] = 1
				changed = true
				if _cell_land[idx] != 0:
					_explored_land_cells += 1
					var bidx := _cell_biome[idx]
					if bidx >= 0 and bidx < world_map.config.biomes.size():
						var bid: StringName = world_map.config.biomes[bidx].id
						_biome_land_explored[bid] = int(_biome_land_explored.get(bid, 0)) + 1
	if not changed:
		return false
	# Atualiza a região afetada (+1 célula de borda suave) na textura de névoa.
	_update_fog_image_region(maxi(cx0 - 1, 0), maxi(cy0 - 1, 0), mini(cx1 + 1, FOG_W - 1), mini(cy1 + 1, FOG_H - 1))
	if profile != null:
		profile.fog_explored = _encode_fog_string()
		_fog_dirty_save = true
		if save_now:
			_fog_dirty_save = false
			profile_changed.emit()
	_update_exploration_labels()
	if _root != null and _root.visible:
		_refresh_visibility()
		if _sidebar_tab == "realms":
			_rebuild_sidebar_list()
	return true

func on_tower_synced(world_pos: Vector2, _tower_name: String = "") -> void:
	reveal_circle(world_pos, TOWER_REVEAL_RADIUS, true)

func on_shrine_discovered(_shrine_id: String, world_pos: Vector2, _shrine_name: String = "") -> void:
	reveal_circle(world_pos, SHRINE_REVEAL_RADIUS, true)
	_refresh_shrine_tooltips()
	if _root != null and _root.visible:
		_rebuild_sidebar_list()

func on_fast_traveled(world_pos: Vector2) -> void:
	reveal_circle(world_pos, FAST_TRAVEL_REVEAL_RADIUS, true)

func is_world_pos_explored(world_pos: Vector2) -> bool:
	if not _fog_enabled or _fog_bits.is_empty():
		return true
	var cx := clampi(int(floor((world_pos.x - _origin.x) / (_extent.x / float(FOG_W)))), 0, FOG_W - 1)
	var cy := clampi(int(floor((world_pos.y - _origin.y) / (_extent.y / float(FOG_H)))), 0, FOG_H - 1)
	return _fog_bits[cy * FOG_W + cx] != 0

func get_total_exploration_pct() -> float:
	return clampf(float(_explored_land_cells) / float(maxi(_total_land_cells, 1)) * 100.0, 0.0, 100.0)

func get_biome_exploration_pct(bid: StringName) -> float:
	var tot := maxi(int(_biome_land_total.get(bid, 1)), 1)
	var exp := int(_biome_land_explored.get(bid, 0))
	return clampf(float(exp) / float(tot) * 100.0, 0.0, 100.0)

func _fog_pixel_color(cx: int, cy: int) -> Color:
	var idx := cy * FOG_W + cx
	if _fog_bits[idx] != 0:
		return Color(0.0, 0.0, 0.0, 0.0)
	# Conta vizinhos explorados para criar borda de névoa macia.
	var adj := 0
	for dy in range(-1, 2):
		var ny := cy + dy
		if ny < 0 or ny >= FOG_H:
			continue
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx := cx + dx
			if nx >= 0 and nx < FOG_W and _fog_bits[ny * FOG_W + nx] != 0:
				adj += 1
	var n := _fog_noise[idx]
	var base := Color(0.055 + n * 0.042, 0.062 + n * 0.040, 0.088 + n * 0.036, 1.0)
	if adj > 0:
		base.a = clampf(0.76 - float(adj) * 0.085, 0.26, 0.72)
	else:
		base.a = 0.90 + n * 0.05
	return base

func _rebuild_fog_image_full() -> void:
	if _fog_img == null or _fog_tex == null:
		return
	for cy in FOG_H:
		for cx in FOG_W:
			_fog_img.set_pixel(cx, cy, _fog_pixel_color(cx, cy))
	_fog_tex.update(_fog_img)

func _update_fog_image_region(x0: int, y0: int, x1: int, y1: int) -> void:
	if _fog_img == null or _fog_tex == null:
		return
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			_fog_img.set_pixel(cx, cy, _fog_pixel_color(cx, cy))
	_fog_tex.update(_fog_img)

func _encode_fog_string() -> String:
	var byte_len := int(ceil(float(FOG_CELLS) / 8.0))
	var packed := PackedByteArray()
	packed.resize(byte_len)
	packed.fill(0)
	for i in FOG_CELLS:
		if _fog_bits[i] != 0:
			packed[i >> 3] = packed[i >> 3] | (1 << (i & 7))
	return Marshalls.raw_to_base64(packed)

func _decode_fog_string(encoded: String) -> bool:
	if encoded == "":
		return false
	var packed := Marshalls.base64_to_raw(encoded)
	var expected := int(ceil(float(FOG_CELLS) / 8.0))
	if packed.size() < expected:
		return false
	_fog_bits.fill(0)
	_explored_land_cells = 0
	for k in _biome_land_explored.keys():
		_biome_land_explored[k] = 0
	for i in FOG_CELLS:
		if (packed[i >> 3] & (1 << (i & 7))) != 0:
			_fog_bits[i] = 1
			if _cell_land[i] != 0:
				_explored_land_cells += 1
				var bidx := _cell_biome[i]
				if bidx >= 0 and bidx < world_map.config.biomes.size():
					var bid: StringName = world_map.config.biomes[bidx].id
					_biome_land_explored[bid] = int(_biome_land_explored.get(bid, 0)) + 1
	return true

# --- Construção da Interface -------------------------------------------------

func _build_ui() -> void:
	add_to_group("modal_ui")
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.014, 0.018, 0.030, 0.84)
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
	vb.add_theme_constant_override("separation", 7)
	panel.add_child(vb)

	# --- Cabeçalho ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	vb.add_child(header)

	var title := AETHRA_THEME.label("AETHRA  ·  Atlas do Continente", 19, AETHRA_THEME.GOLD_BRIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_explore_badge = AETHRA_THEME.label("🗺 0%", 12, Color(0.62, 0.94, 0.84))
	_explore_badge.tooltip_text = "Porcentagem do continente já explorada"
	header.add_child(_explore_badge)

	_season_badge = AETHRA_THEME.label("", 12, Color(0.98, 0.68, 0.84))
	header.add_child(_season_badge)
	refresh_season_badge()

	_sidebar_toggle_btn = _make_tool_button("☰ Índice", "Mostrar/ocultar painel lateral de viagem rápida, chefes e pinos")
	_sidebar_toggle_btn.toggle_mode = true
	_sidebar_toggle_btn.button_pressed = _sidebar_open
	_sidebar_toggle_btn.toggled.connect(_on_sidebar_toggled)
	header.add_child(_sidebar_toggle_btn)

	_fog_toggle_btn = _make_tool_button("☁ Névoa", "Ativar/desativar Névoa de Exploração (Fog of War)")
	_fog_toggle_btn.toggle_mode = true
	_fog_toggle_btn.button_pressed = _fog_enabled
	_fog_toggle_btn.toggled.connect(_on_fog_toggled)
	_update_fog_button_style()
	header.add_child(_fog_toggle_btn)

	_pin_mode_btn = _make_tool_button("📌 Pino", "Ativar modo de colocar pino personalizado (ou use Shift + Botão Direito)")
	_pin_mode_btn.toggle_mode = true
	_pin_mode_btn.button_pressed = false
	_pin_mode_btn.toggled.connect(_on_pin_mode_toggled)
	header.add_child(_pin_mode_btn)

	_zoom_label = AETHRA_THEME.label("1.0×", 11, AETHRA_THEME.SILVER)
	_zoom_label.custom_minimum_size = Vector2(36, 0)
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

	var btn_center := _make_tool_button("◎", "Centralizar no jogador (C)")
	btn_center.pressed.connect(_center_on_player)
	header.add_child(btn_center)

	_clear_wp_btn = _make_tool_button("✕ Destino", "Remover marcador de destino (Del)")
	_clear_wp_btn.disabled = true
	_clear_wp_btn.pressed.connect(clear_waypoint)
	header.add_child(_clear_wp_btn)

	var btn_close := _make_tool_button("✕", "Fechar mapa (%s / ESC)" % Settings.key_label(&"map"))
	btn_close.pressed.connect(_close_map)
	header.add_child(btn_close)

	# --- Barra de filtros de camada (HFlowContainer que quebra limpo em 2 linhas se necessário) ---
	var filter_flow := HFlowContainer.new()
	filter_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	filter_flow.add_theme_constant_override("h_separation", 5)
	filter_flow.add_theme_constant_override("v_separation", 4)
	vb.add_child(filter_flow)
	for fdef in FILTER_DEFS:
		var fid: String = String(fdef["id"])
		var fbtn := Button.new()
		fbtn.toggle_mode = true
		fbtn.button_pressed = true
		fbtn.focus_mode = Control.FOCUS_NONE
		fbtn.text = "%s %s" % [String(fdef["glyph"]), String(fdef["name"])]
		fbtn.add_theme_font_size_override("font_size", 10)
		fbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var fcol: Color = fdef["color"]
		fbtn.toggled.connect(_on_filter_toggled.bind(fid, fbtn, fcol))
		_style_filter_button(fbtn, fcol, true)
		filter_flow.add_child(fbtn)
		_filter_buttons[fid] = fbtn

	# --- Corpo principal: Mapa à esquerda + Painel Lateral à direita ---
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	vb.add_child(body)

	var frame := PanelContainer.new()
	var frame_box := StyleBoxFlat.new()
	frame_box.bg_color = Color(0.02, 0.04, 0.07, 1.0)
	frame_box.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.80)
	frame_box.set_border_width_all(1)
	frame_box.set_corner_radius_all(6)
	frame_box.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", frame_box)
	body.add_child(frame)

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

	_fog_rect = TextureRect.new()
	_fog_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fog_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_fog_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_fog_rect.texture = _fog_tex
	_fog_rect.size = DEFAULT_VIEW_SIZE
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_rect.visible = _fog_enabled
	_canvas.add_child(_fog_rect)

	_vector_layer = MapVectorOverlay.new()
	_vector_layer.size = DEFAULT_VIEW_SIZE
	_canvas.add_child(_vector_layer)

	_add_realm_cartography_labels()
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

	_house_marker = Button.new()
	_house_marker.text = "🏡"
	_house_marker.custom_minimum_size = Vector2(26, 26)
	_house_marker.size = Vector2(26, 26)
	_house_marker.flat = true
	_house_marker.focus_mode = Control.FOCUS_NONE
	_house_marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_house_marker.add_theme_font_size_override("font_size", 18)
	_house_marker.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
	_house_marker.add_theme_color_override("font_hover_color", Color.WHITE)
	_house_marker.pressed.connect(_on_house_clicked)
	_house_marker.visible = false
	_canvas.add_child(_house_marker)

	_fair_marker = Button.new()
	_fair_marker.text = "🏮"
	_fair_marker.custom_minimum_size = Vector2(26, 26)
	_fair_marker.size = Vector2(26, 26)
	_fair_marker.flat = true
	_fair_marker.focus_mode = Control.FOCUS_NONE
	_fair_marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fair_marker.add_theme_font_size_override("font_size", 18)
	_fair_marker.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	_fair_marker.add_theme_color_override("font_hover_color", Color.WHITE)
	_fair_marker.pressed.connect(_on_fair_clicked)
	_fair_marker.visible = false
	_canvas.add_child(_fair_marker)

	_arrow = Arrow.new()
	_arrow.custom_minimum_size = Vector2.ZERO
	_canvas.add_child(_arrow)

	# Moldura cartográfica + Rosa-dos-Ventos + Barra de Escala fixos no viewport.
	_chrome_layer = CartographyChrome.new()
	_chrome_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport.add_child(_chrome_layer)

	# Banner do modo de colocação de pino personalizado.
	_pin_banner = PanelContainer.new()
	_pin_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pin_banner.offset_left = -210.0
	_pin_banner.offset_right = 210.0
	_pin_banner.offset_top = 12.0
	_pin_banner.offset_bottom = 38.0
	_pin_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_banner.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.04, 0.08, 0.12, 0.92), Color(0.45, 0.94, 0.78), 8, 1))
	_pin_banner.visible = false
	_viewport.add_child(_pin_banner)
	_pin_banner_lbl = AETHRA_THEME.label("📌 Clique no mapa para colocar pino · ESC cancela", 11, Color(0.68, 0.98, 0.88))
	_pin_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pin_banner.add_child(_pin_banner_lbl)

	# --- Painel Lateral (Índice, Busca, Viagem Rápida, Chefes, Reinos, Pinos) ---
	_build_sidebar(body)

	# --- Rodapé ---
	_status_label = AETHRA_THEME.label(
		"Scroll: zoom · Arrastar: mover · Botão direito: destino · Shift+Direito: pino · ★ Capital / ✦ Santuário: viagem rápida",
		11, AETHRA_THEME.TEXT)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_status_label)

	_update_exploration_labels()
	_rebuild_sidebar_list()
	_fit_viewport_to_screen()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_fit_viewport_to_screen)
	_apply_transform()

func _build_sidebar(parent: HBoxContainer) -> void:
	_sidebar_panel = PanelContainer.new()
	_sidebar_panel.custom_minimum_size = Vector2(246.0, 0.0)
	_sidebar_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.032, 0.050, 0.96), Color(AETHRA_THEME.GOLD_DIM, 0.65), 8, 1))
	_sidebar_panel.visible = _sidebar_open
	parent.add_child(_sidebar_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 6)
	_sidebar_panel.add_child(svb)

	# Card de Progresso de Exploração
	_sidebar_explore_lbl = AETHRA_THEME.label("Exploração de Aethra: 0%", 11, AETHRA_THEME.GOLD_BRIGHT)
	svb.add_child(_sidebar_explore_lbl)

	_sidebar_explore_bar = ProgressBar.new()
	_sidebar_explore_bar.min_value = 0.0
	_sidebar_explore_bar.max_value = 100.0
	_sidebar_explore_bar.value = 0.0
	_sidebar_explore_bar.show_percentage = false
	_sidebar_explore_bar.custom_minimum_size = Vector2(0.0, 7.0)
	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.06, 0.08, 0.12, 0.90)
	bg_bar.set_corner_radius_all(3)
	var fill_bar := StyleBoxFlat.new()
	fill_bar.bg_color = Color(0.45, 0.90, 0.78, 0.95)
	fill_bar.set_corner_radius_all(3)
	_sidebar_explore_bar.add_theme_stylebox_override("background", bg_bar)
	_sidebar_explore_bar.add_theme_stylebox_override("fill", fill_bar)
	svb.add_child(_sidebar_explore_bar)

	# Busca em tempo real
	_sidebar_search = LineEdit.new()
	_sidebar_search.placeholder_text = "🔍 Buscar local, chefe, pino..."
	_sidebar_search.clear_button_enabled = true
	_sidebar_search.add_theme_font_size_override("font_size", 11)
	_sidebar_search.add_theme_color_override("font_color", AETHRA_THEME.TEXT)
	_sidebar_search.add_theme_color_override("font_placeholder_color", AETHRA_THEME.TEXT_DIM)
	var sb_box := StyleBoxFlat.new()
	sb_box.bg_color = Color(0.04, 0.05, 0.08, 0.95)
	sb_box.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.55)
	sb_box.set_border_width_all(1)
	sb_box.set_corner_radius_all(6)
	sb_box.content_margin_left = 7
	sb_box.content_margin_right = 7
	sb_box.content_margin_top = 4
	sb_box.content_margin_bottom = 4
	_sidebar_search.add_theme_stylebox_override("normal", sb_box)
	_sidebar_search.text_changed.connect(func(_t: String): _rebuild_sidebar_list())
	svb.add_child(_sidebar_search)

	# Abas da lateral
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	svb.add_child(tabs)
	for tdef in [
		{"id": "travel", "lbl": "Viajar"},
		{"id": "bosses", "lbl": "Chefes"},
		{"id": "realms", "lbl": "Reinos"},
		{"id": "pins",   "lbl": "Pinos"},
	]:
		var tid: String = String(tdef["id"])
		var tb := Button.new()
		tb.text = String(tdef["lbl"])
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tb.add_theme_font_size_override("font_size", 10)
		tb.pressed.connect(_select_sidebar_tab.bind(tid))
		tabs.add_child(tb)
		_sidebar_tab_btns[tid] = tb
	_style_sidebar_tabs()

	# Lista rolável
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	svb.add_child(scroll)

	_sidebar_list = VBoxContainer.new()
	_sidebar_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidebar_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_sidebar_list)

func _select_sidebar_tab(tid: String) -> void:
	_sidebar_tab = tid
	_style_sidebar_tabs()
	_rebuild_sidebar_list()

func _style_sidebar_tabs() -> void:
	for tid in _sidebar_tab_btns:
		var tb: Button = _sidebar_tab_btns[tid]
		var active: bool = (String(tid) == _sidebar_tab)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.14, 0.12, 0.07, 0.95) if active else Color(0.04, 0.05, 0.08, 0.78)
		box.border_color = AETHRA_THEME.GOLD_BRIGHT if active else Color(AETHRA_THEME.GOLD_DIM, 0.35)
		box.set_border_width_all(1)
		box.set_corner_radius_all(5)
		box.content_margin_left = 4
		box.content_margin_right = 4
		box.content_margin_top = 3
		box.content_margin_bottom = 3
		tb.add_theme_stylebox_override("normal", box)
		tb.add_theme_stylebox_override("hover", box)
		tb.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT if active else AETHRA_THEME.TEXT_DIM)

func _rebuild_sidebar_list() -> void:
	if _sidebar_list == null:
		return
	for ch in _sidebar_list.get_children():
		ch.queue_free()
	var query := _sidebar_search.text.strip_edges().to_lower() if _sidebar_search != null else ""

	# Se o usuário digitou busca, pesquisa globalmente em todas as categorias!
	if query != "":
		_populate_search_results(query)
		return

	match _sidebar_tab:
		"travel":
			_populate_travel_tab()
		"bosses":
			_populate_bosses_tab()
		"realms":
			_populate_realms_tab()
		"pins":
			_populate_pins_tab()

func _add_sidebar_section(text: String) -> void:
	var lbl := AETHRA_THEME.label(text, 10, AETHRA_THEME.GOLD)
	_sidebar_list.add_child(lbl)

func _populate_travel_tab() -> void:
	if _has_house:
		_add_sidebar_section("🏡 MINHA CASA")
		var can_ft := _house_stage >= 4
		_add_action_row(
			("🏡 " if can_ft else "🔨 ") + (_house_label if _house_label != "" else "Minha Casa"),
			"Viagem Grátis" if can_ft else ("Obra %d/4" % _house_stage),
			Color(0.55, 1.0, 0.72) if can_ft else Color(1.0, 0.86, 0.42),
			_focus_and_mark.bind(_house_world, _house_label),
			_on_fast_travel.bind(_house_world, "Minha Casa") if can_ft else Callable(), can_ft)
	else:
		_add_sidebar_section("📐 LOTES SUGERIDOS ([U] CONSTRUIR)")
		for lot_any in PLAYER_HOUSE.recommended_lots():
			var lot: Dictionary = lot_any
			var lname := String(lot["nome"])
			var lpos: Vector2 = lot["pos"] as Vector2
			_add_action_row("📐 " + lname, "Lote Plano", Color(0.76, 0.96, 0.62),
				_focus_and_mark.bind(lpos, "Lote: " + lname), Callable(), false)

	_add_sidebar_section("★ CAPITAIS (VIAGEM RÁPIDA)")
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var nome := String(def["nome"])
		var pos: Vector2 = def["pos"]
		var rinfo: Dictionary = REALM_INFO.get(def["raca"], {})
		var col: Color = rinfo.get("color", AETHRA_THEME.GOLD_BRIGHT)
		_add_action_row("★ " + nome, String(rinfo.get("lv", "")), col,
			_focus_and_mark.bind(pos, nome),
			_on_fast_travel.bind(pos, nome), true)

	_add_sidebar_section("✦ SANTUÁRIOS ANTIGOS")
	for sh in WORLD_POIS.shrines():
		var sid := String(sh["id"])
		var nome := String(sh["nome"])
		var pos: Vector2 = sh["pos"]
		var discovered := profile != null and profile.discovered_shrines.has(sid)
		if discovered:
			_add_action_row("✦ " + nome, "Liberado", Color(0.55, 0.96, 1.0),
				_focus_and_mark.bind(pos, nome),
				_on_fast_travel.bind(pos, nome), true)
		else:
			_add_action_row("✦ " + nome, "Visite [E]", Color(0.54, 0.60, 0.68),
				_focus_and_mark.bind(pos, nome),
				Callable(), false)

	_add_sidebar_section("♜ TORRES DE VIGIA (NÉVOA)")
	for tw in WORLD_POIS.ruin_towers():
		var tid := String(tw["id"])
		var nome := String(tw["nome"])
		var pos: Vector2 = tw["pos"]
		var synced := profile != null and profile.synced_towers.has(tid)
		_add_action_row(
			("✓ " if synced else "♜ ") + nome,
			"Sincronizada" if synced else "Dissipa névoa",
			Color(0.58, 0.96, 0.68) if synced else Color(0.92, 0.84, 0.66),
			_focus_and_mark.bind(pos, nome),
			Callable(), false)

func _populate_bosses_tab() -> void:
	_add_sidebar_section("🐉 CHEFE FINAL (3 FASES)")
	var fb: Dictionary = WORLD_POIS.final_boss()
	_add_action_row("🐉 " + String(fb["nome"]), "Nv %d" % int(fb["level"]), Color(1.0, 0.88, 0.34),
		_focus_and_mark.bind(fb["pos"] as Vector2, String(fb["nome"])), Callable(), false)

	_add_sidebar_section("⛰ SUB-CHEFES (2 FASES)")
	for sb in WORLD_POIS.sub_bosses():
		var nome := String(sb["nome"])
		var pos: Vector2 = sb["pos"]
		var lv := int(sb.get("level", 14))
		_add_action_row("⛰ " + nome, "Nv %d" % lv, Color(1.0, 0.72, 0.28),
			_focus_and_mark.bind(pos, nome), Callable(), false)

	var lev: Dictionary = WORLD_OCEANS.sea_serpent_spot()
	_add_action_row("🌊 " + String(lev["nome"]), "Mar · Nv %d" % int(lev["level"]), Color(0.36, 0.96, 1.0),
		_focus_and_mark.bind(lev["pos"] as Vector2, String(lev["nome"])), Callable(), false)

	_add_sidebar_section("☠ MONSTROS ANTIGOS")
	for boss in WORLD_POIS.ancient_bosses():
		var nome := String(boss["nome"])
		var pos: Vector2 = boss["pos"]
		var lv := int(boss.get("level", 25))
		_add_action_row("☠ " + nome, "Nv %d" % lv, Color(1.0, 0.36, 0.44),
			_focus_and_mark.bind(pos, nome), Callable(), false)

	_add_sidebar_section("⛩ MASMORRAS ENTRÁVEIS (7)")
	for dg in WORLD_INTERIORS.dungeons():
		var nome := String(dg["nome"])
		var pos: Vector2 = dg["pos"]
		var lv := int(dg["lv"])
		_add_action_row("⛩ " + nome, "Nv %d" % lv, dg["accent"] as Color,
			_focus_and_mark.bind(pos, nome), Callable(), false)

func _populate_realms_tab() -> void:
	_add_sidebar_section("🌍 EXPLORAÇÃO POR REINO")
	var centroids: Dictionary = world_map.territory_centroids()
	for b in world_map.config.biomes:
		var bid: StringName = b.id
		var rinfo: Dictionary = REALM_INFO.get(bid, {})
		var pct := get_biome_exploration_pct(bid)
		var col: Color = rinfo.get("color", b.color_primary.lightened(0.22))
		var center: Vector2 = centroids.get(bid, b.center)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",
			AETHRA_THEME.button_box(Color(0.04, 0.05, 0.08, 0.85), Color(col, 0.38), 6))
		_sidebar_list.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 3)
		card.add_child(cvb)

		var top := HBoxContainer.new()
		cvb.add_child(top)
		var btn := Button.new()
		btn.text = "■ %s" % b.display_name
		btn.flat = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.pressed.connect(_focus_on_world.bind(center, 1.8))
		top.add_child(btn)

		var meta := AETHRA_THEME.label("%s · %.0f%%" % [String(rinfo.get("lv", "")), pct], 10, AETHRA_THEME.TEXT_DIM)
		top.add_child(meta)

		var pb := ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = pct
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0.0, 5.0)
		var bg_s := StyleBoxFlat.new()
		bg_s.bg_color = Color(0.03, 0.04, 0.06, 0.90)
		bg_s.set_corner_radius_all(2)
		var fill_s := StyleBoxFlat.new()
		fill_s.bg_color = col
		fill_s.set_corner_radius_all(2)
		pb.add_theme_stylebox_override("background", bg_s)
		pb.add_theme_stylebox_override("fill", fill_s)
		cvb.add_child(pb)

func _select_pin_preset(idx: int) -> void:
	_selected_pin_preset = clampi(idx, 0, PIN_PRESETS.size() - 1)
	_update_pin_banner_text()
	_rebuild_sidebar_list()

func _populate_pins_tab() -> void:
	_add_sidebar_section("📌 NOVO PINO PERSONALIZADO")
	var icon_row := HBoxContainer.new()
	icon_row.add_theme_constant_override("separation", 4)
	_sidebar_list.add_child(icon_row)
	for i in PIN_PRESETS.size():
		var pr: Dictionary = PIN_PRESETS[i]
		var ib := Button.new()
		ib.text = String(pr["icon"])
		ib.tooltip_text = String(pr["name"])
		ib.focus_mode = Control.FOCUS_NONE
		ib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ib.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ib.add_theme_font_size_override("font_size", 13)
		var active := (i == _selected_pin_preset)
		var col: Color = pr["color"]
		ib.add_theme_color_override("font_color", col if active else AETHRA_THEME.TEXT_DIM)
		ib.add_theme_stylebox_override("normal",
			AETHRA_THEME.button_box(Color(col.r, col.g, col.b, 0.22) if active else AETHRA_THEME.BG_SLOT,
				col if active else Color(AETHRA_THEME.GOLD_DIM, 0.35), 5))
		ib.pressed.connect(_select_pin_preset.bind(i))
		icon_row.add_child(ib)

	var prev_txt := _pin_label_input.text if (_pin_label_input != null and is_instance_valid(_pin_label_input)) else ""
	_pin_label_input = LineEdit.new()
	_pin_label_input.text = prev_txt
	_pin_label_input.placeholder_text = "Rótulo do pino (opcional)"
	_pin_label_input.max_length = 28
	_pin_label_input.add_theme_font_size_override("font_size", 11)
	var pbox := StyleBoxFlat.new()
	pbox.bg_color = Color(0.04, 0.05, 0.08, 0.95)
	pbox.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.45)
	pbox.set_border_width_all(1)
	pbox.set_corner_radius_all(5)
	pbox.content_margin_left = 6
	pbox.content_margin_right = 6
	pbox.content_margin_top = 3
	pbox.content_margin_bottom = 3
	_pin_label_input.add_theme_stylebox_override("normal", pbox)
	_sidebar_list.add_child(_pin_label_input)

	var place_btn := Button.new()
	place_btn.text = "✕ Cancelar Modo Pino" if _pin_place_mode else "📌 Clique no Mapa para Marcar"
	place_btn.focus_mode = Control.FOCUS_NONE
	place_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	place_btn.add_theme_font_size_override("font_size", 11)
	place_btn.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42) if _pin_place_mode else Color(0.55, 0.96, 0.82))
	place_btn.add_theme_stylebox_override("normal",
		AETHRA_THEME.button_box(Color(0.08, 0.16, 0.14, 0.92), Color(0.45, 0.94, 0.78), 6))
	place_btn.pressed.connect(_set_pin_place_mode.bind(not _pin_place_mode))
	_sidebar_list.add_child(place_btn)

	var hint := AETHRA_THEME.dim("Atalho: Shift + Clique Direito no mapa coloca pino rápido.", 9)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sidebar_list.add_child(hint)

	var pins := get_pins()
	_add_sidebar_section("SEUS PINOS (%d/%d)" % [pins.size(), MAX_PINS])
	if pins.is_empty():
		var empty := AETHRA_THEME.dim("Nenhum pino salvo ainda.", 10)
		_sidebar_list.add_child(empty)
		return
	for i in pins.size():
		var pd: Dictionary = pins[i]
		var pid := String(pd.get("id", ""))
		var icon := String(pd.get("icon", "⭐"))
		var lbl := String(pd.get("label", "Pino"))
		var wpos := Vector2(float(pd.get("x", 0.0)), float(pd.get("z", 0.0)))
		var pcol := _pin_color_for_icon(icon)
		_add_pin_row("%s %s" % [icon, lbl], pcol,
			_focus_and_mark.bind(wpos, lbl),
			_remove_pin_by_id.bind(pid))

func _populate_search_results(query: String) -> void:
	_add_sidebar_section("RESULTADOS PARA \"%s\"" % query.to_upper())
	var shown := 0
	for def in SETTLEMENTS.settlements():
		var nome := String(def["nome"])
		if nome.to_lower().find(query) == -1:
			continue
		var pos: Vector2 = def["pos"]
		var tipo_s := String(def["tipo"])
		var is_cap := tipo_s == "capital"
		var is_city := tipo_s == "cidade"
		var prefix := "★ " if is_cap else ("◆ " if is_city else "• ")
		var badge := "Capital" if is_cap else ("Cidade" if is_city else ("Aldeia" if tipo_s == "aldeia" else "Vila"))
		var col := Color(1.0, 0.88, 0.36) if is_cap else (Color(0.98, 0.84, 0.56) if is_city else Color(0.92, 0.88, 0.74))
		_add_action_row(prefix + nome, badge, col,
			_focus_and_mark.bind(pos, nome),
			_on_fast_travel.bind(pos, nome) if is_cap else Callable(), is_cap)
		shown += 1
	for sh in WORLD_POIS.shrines():
		var nome := String(sh["nome"])
		if nome.to_lower().find(query) == -1 and "santuario".find(query) == -1 and "santuário".find(query) == -1:
			continue
		var pos: Vector2 = sh["pos"]
		var disc := profile != null and profile.discovered_shrines.has(String(sh["id"]))
		_add_action_row("✦ " + nome, "Santuário", Color(0.55, 0.96, 1.0),
			_focus_and_mark.bind(pos, nome),
			_on_fast_travel.bind(pos, nome) if disc else Callable(), disc)
		shown += 1
	var fb: Dictionary = WORLD_POIS.final_boss()
	var fb_nome := String(fb["nome"])
	if fb_nome.to_lower().find(query) != -1 or "dragao".find(query) != -1 or "dragão".find(query) != -1 or "chefe".find(query) != -1:
		_add_action_row("🐉 " + fb_nome, "Chefe Final Nv %d" % int(fb["level"]), Color(1.0, 0.88, 0.34),
			_focus_and_mark.bind(fb["pos"] as Vector2, fb_nome), Callable(), false)
		shown += 1
	var lev: Dictionary = WORLD_OCEANS.sea_serpent_spot()
	var lev_nome := String(lev["nome"])
	if lev_nome.to_lower().find(query) != -1 or "leviata".find(query) != -1 or "leviatã".find(query) != -1 or "serpente".find(query) != -1 or "mar".find(query) != -1 or "chefe".find(query) != -1:
		_add_action_row("🌊 " + lev_nome, "Chefe Marinho Nv %d" % int(lev["level"]), Color(0.36, 0.96, 1.0),
			_focus_and_mark.bind(lev["pos"] as Vector2, lev_nome), Callable(), false)
		shown += 1
	for sb in WORLD_POIS.sub_bosses():
		var nome := String(sb["nome"])
		if nome.to_lower().find(query) == -1 and "sub".find(query) == -1 and "chefe".find(query) == -1:
			continue
		var pos: Vector2 = sb["pos"]
		_add_action_row("⛰ " + nome, "Sub-Chefe", Color(1.0, 0.72, 0.28),
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for boss in WORLD_POIS.ancient_bosses():
		var nome := String(boss["nome"])
		if nome.to_lower().find(query) == -1 and "boss".find(query) == -1:
			continue
		var pos: Vector2 = boss["pos"]
		_add_action_row("☠ " + nome, "Chefe", Color(1.0, 0.36, 0.44),
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for dg in WORLD_INTERIORS.dungeons():
		var nome := String(dg["nome"])
		if nome.to_lower().find(query) == -1 and "masmorra".find(query) == -1:
			continue
		var pos: Vector2 = dg["pos"]
		_add_action_row("⛩ " + nome, "Masmorra Nv %d" % int(dg["lv"]), dg["accent"] as Color,
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for isl in WorldMap.ocean_islands():
		var nome := String(isl["nome"])
		if nome.to_lower().find(query) == -1 and "ilha".find(query) == -1 and "atol".find(query) == -1 and "farol".find(query) == -1:
			continue
		var pos: Vector2 = isl["pos"]
		_add_action_row("⚓ " + nome, "Ilha Oceânica", Color(0.55, 0.94, 1.0),
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for rn in WORLD_MONUMENTS.monumental_ruins():
		var nome := String(rn["nome"])
		if nome.to_lower().find(query) == -1 and "ruina".find(query) == -1 and "ruína".find(query) == -1:
			continue
		var pos: Vector2 = rn["pos"]
		_add_action_row("🏛 " + nome, "Ruína Monumental", rn["color"] as Color,
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for wf in WATERWAYS.waterfall_spots():
		var nome := String(wf["nome"])
		if nome.to_lower().find(query) == -1 and "cachoeira".find(query) == -1 and "gruta".find(query) == -1:
			continue
		var pos: Vector2 = wf["pos"]
		_add_action_row("💧 " + nome, "Cachoeira & Gruta", Color(0.45, 0.88, 1.0),
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	for wr_any in WORLD_OCEANS.shipwrecks():
		var wr: Dictionary = wr_any
		var wnome := String(wr["nome"])
		if wnome.to_lower().find(query) == -1 and "naufragio".find(query) == -1 and "naufrágio".find(query) == -1 and "tesouro".find(query) == -1:
			continue
		_add_action_row("⚓ " + wnome, "Naufrágio Submerso", Color(0.36, 0.94, 1.0),
			_focus_and_mark.bind(wr["pos"] as Vector2, wnome), Callable(), false)
		shown += 1
	for sh_any in WORLD_OCEANS.fish_shoals():
		var shd: Dictionary = sh_any
		var snome := String(shd["nome"])
		if snome.to_lower().find(query) == -1 and "peixe".find(query) == -1 and "cardume".find(query) == -1 and "recife".find(query) == -1:
			continue
		_add_action_row("🐟 " + snome, "Peixes Raros", Color(1.0, 0.88, 0.42),
			_focus_and_mark.bind(shd["pos"] as Vector2, snome), Callable(), false)
		shown += 1
	if _has_fair and (_fair_label.to_lower().find(query) != -1 or "feira".find(query) != -1 or "lanterna".find(query) != -1 or "noite".find(query) != -1):
		_add_action_row("🏮 " + _fair_label, "Aberta Agora!", Color(1.0, 0.78, 0.34),
			_focus_and_mark.bind(_fair_world, _fair_label), Callable(), false)
		shown += 1
	for inn_any in WORLD_ROADS_LIFE.inns():
		var inn: Dictionary = inn_any
		var inome := String(inn["nome"])
		if inome.to_lower().find(query) == -1 and "estalagem".find(query) == -1 and "pousada".find(query) == -1 and "estrada".find(query) == -1:
			continue
		_add_action_row("🍺 " + inome, "Estalagem", inn["accent"] as Color,
			_focus_and_mark.bind(inn["pos"] as Vector2, inome), Callable(), false)
		shown += 1
	for cem_any in WORLD_CEMETERIES.cemeteries():
		var cem: Dictionary = cem_any
		var cnome := String(cem["nome"])
		if cnome.to_lower().find(query) == -1 and "cemiterio".find(query) == -1 and "cemitério".find(query) == -1 and "cripta".find(query) == -1 and "altar".find(query) == -1:
			continue
		_add_action_row("⚰ " + cnome, "Cemitério Nv %d" % int(cem["lv"]), cem["accent"] as Color,
			_focus_and_mark.bind(cem["pos"] as Vector2, cnome), Callable(), false)
		shown += 1
	for rs_any in WORLD_ROADS_LIFE.road_sites():
		var rs: Dictionary = rs_any
		var rnome := String(rs["nome"])
		if rnome.to_lower().find(query) == -1 and "lenhador".find(query) == -1 and "pedagio".find(query) == -1 and "pedágio".find(query) == -1:
			continue
		var is_l := String(rs["kind"]) == "lumber"
		_add_action_row(("🪵 " if is_l else "🏛 ") + rnome, "Lenhadores" if is_l else "Pedágio",
			Color(0.94, 0.78, 0.44), _focus_and_mark.bind(rs["pos"] as Vector2, rnome), Callable(), false)
		shown += 1
	for wm in WORLD_EXOTIC_MOUNTS.wild_sanctuaries():
		var wnome := String(wm["nome"])
		if wnome.to_lower().find(query) == -1 and "montaria".find(query) == -1 and "doma".find(query) == -1 and "grifo".find(query) == -1 and "lobo".find(query) == -1 and "lagarto".find(query) == -1:
			continue
		_add_action_row(String(wm["icon"]) + " " + wnome, "Montaria Domável", wm["color"] as Color,
			_focus_and_mark.bind(wm["pos"] as Vector2, wnome), Callable(), false)
		shown += 1
	for tw in WORLD_POIS.ruin_towers():
		var nome := String(tw["nome"])
		if nome.to_lower().find(query) == -1 and "torre".find(query) == -1:
			continue
		var pos: Vector2 = tw["pos"]
		_add_action_row("♜ " + nome, "Torre", Color(0.92, 0.84, 0.66),
			_focus_and_mark.bind(pos, nome), Callable(), false)
		shown += 1
	if _has_house and (_house_label.to_lower().find(query) != -1 or "casa".find(query) != -1 or "obra".find(query) != -1 or "lar".find(query) != -1):
		var can_ft := _house_stage >= 4
		_add_action_row(("🏡 " if can_ft else "🔨 ") + _house_label, "Minha Casa" if can_ft else "Obra",
			Color(0.55, 1.0, 0.72) if can_ft else Color(1.0, 0.86, 0.42),
			_focus_and_mark.bind(_house_world, _house_label),
			_on_fast_travel.bind(_house_world, "Minha Casa") if can_ft else Callable(), can_ft)
		shown += 1
	for lot_any in PLAYER_HOUSE.recommended_lots():
		var lot: Dictionary = lot_any
		var lname := String(lot["nome"])
		if lname.to_lower().find(query) == -1 and "lote".find(query) == -1 and "casa".find(query) == -1:
			continue
		var lpos: Vector2 = lot["pos"] as Vector2
		_add_action_row("📐 " + lname, "Lote para Casa", Color(0.76, 0.96, 0.62),
			_focus_and_mark.bind(lpos, "Lote: " + lname), Callable(), false)
		shown += 1
	for pd in get_pins():
		var lbl := String(pd.get("label", "Pino"))
		if lbl.to_lower().find(query) == -1 and "pino".find(query) == -1:
			continue
		var pid := String(pd.get("id", ""))
		var icon := String(pd.get("icon", "⭐"))
		var wpos := Vector2(float(pd.get("x", 0.0)), float(pd.get("z", 0.0)))
		_add_pin_row("%s %s" % [icon, lbl], _pin_color_for_icon(icon),
			_focus_and_mark.bind(wpos, lbl),
			_remove_pin_by_id.bind(pid))
		shown += 1
	if shown == 0:
		_sidebar_list.add_child(AETHRA_THEME.dim("Nenhum local encontrado.", 10))

func _add_action_row(title: String, tag: String, col: Color, on_focus: Callable,
		on_travel: Callable, can_travel: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_sidebar_list.add_child(row)

	var main_btn := Button.new()
	main_btn.text = title if tag == "" else "%s (%s)" % [title, tag]
	main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	main_btn.clip_text = true
	main_btn.focus_mode = Control.FOCUS_NONE
	main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	main_btn.add_theme_font_size_override("font_size", 10)
	main_btn.add_theme_color_override("font_color", col)
	main_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	main_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(Color(0.04, 0.05, 0.08, 0.84), Color(col, 0.30), 5))
	main_btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 5))
	main_btn.tooltip_text = "Clique para centralizar e marcar no mapa"
	main_btn.pressed.connect(on_focus)
	row.add_child(main_btn)

	if can_travel and on_travel.is_valid():
		var tp := Button.new()
		tp.text = "⚡"
		tp.tooltip_text = "Viagem Rápida para %s" % title
		tp.custom_minimum_size = Vector2(26.0, 0.0)
		tp.focus_mode = Control.FOCUS_NONE
		tp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tp.add_theme_font_size_override("font_size", 11)
		tp.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0))
		tp.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(Color(0.05, 0.12, 0.16, 0.92), Color(0.45, 0.90, 1.0, 0.72), 5))
		tp.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(Color(0.10, 0.22, 0.28, 0.98), Color(0.65, 0.98, 1.0), 5))
		tp.pressed.connect(on_travel)
		row.add_child(tp)

func _add_pin_row(title: String, col: Color, on_focus: Callable, on_delete: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_sidebar_list.add_child(row)

	var main_btn := Button.new()
	main_btn.text = title
	main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	main_btn.clip_text = true
	main_btn.focus_mode = Control.FOCUS_NONE
	main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	main_btn.add_theme_font_size_override("font_size", 10)
	main_btn.add_theme_color_override("font_color", col)
	main_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	main_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(Color(0.04, 0.05, 0.08, 0.84), Color(col, 0.35), 5))
	main_btn.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 5))
	main_btn.pressed.connect(on_focus)
	row.add_child(main_btn)

	var del := Button.new()
	del.text = "✕"
	del.tooltip_text = "Remover pino"
	del.custom_minimum_size = Vector2(24.0, 0.0)
	del.focus_mode = Control.FOCUS_NONE
	del.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	del.add_theme_font_size_override("font_size", 10)
	del.add_theme_color_override("font_color", Color(1.0, 0.46, 0.42))
	del.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(Color(0.12, 0.04, 0.05, 0.85), Color(1.0, 0.40, 0.36, 0.55), 5))
	del.pressed.connect(on_delete)
	row.add_child(del)

func _update_exploration_labels() -> void:
	var pct := get_total_exploration_pct()
	if _explore_badge != null:
		_explore_badge.text = "🗺 %.0f%%" % pct
	if _sidebar_explore_lbl != null:
		_sidebar_explore_lbl.text = "Exploração de Aethra: %.1f%%" % pct
	if _sidebar_explore_bar != null:
		_sidebar_explore_bar.value = pct

func _on_sidebar_toggled(pressed: bool) -> void:
	_sidebar_open = pressed
	if _sidebar_panel != null:
		_sidebar_panel.visible = pressed
	_fit_viewport_to_screen()

func _on_fog_toggled(pressed: bool) -> void:
	_fog_enabled = pressed
	if _fog_rect != null:
		_fog_rect.visible = _fog_enabled
	_update_fog_button_style()
	if profile != null:
		profile.fog_enabled = _fog_enabled
		profile_changed.emit()
	_refresh_visibility()
	fog_state_changed.emit(_fog_tex, _fog_enabled)

func _update_fog_button_style() -> void:
	if _fog_toggle_btn == null:
		return
	_fog_toggle_btn.text = "☁ Névoa: ON" if _fog_enabled else "☀ Mapa Livre"
	_fog_toggle_btn.add_theme_color_override("font_color",
		Color(0.68, 0.86, 1.0) if _fog_enabled else Color(1.0, 0.88, 0.42))

func _on_pin_mode_toggled(pressed: bool) -> void:
	_set_pin_place_mode(pressed)

func _set_pin_place_mode(active: bool) -> void:
	_pin_place_mode = active
	if _pin_mode_btn != null:
		_pin_mode_btn.set_pressed_no_signal(active)
		_pin_mode_btn.add_theme_color_override("font_color",
			Color(0.45, 0.96, 0.80) if active else AETHRA_THEME.TEXT)
	if _pin_banner != null:
		_pin_banner.visible = active
	_update_pin_banner_text()
	if _sidebar_tab == "pins":
		_rebuild_sidebar_list()

func _update_pin_banner_text() -> void:
	if _pin_banner_lbl == null:
		return
	var pr: Dictionary = PIN_PRESETS[clampi(_selected_pin_preset, 0, PIN_PRESETS.size() - 1)]
	_pin_banner_lbl.text = "📌 Modo Pino (%s %s): clique no mapa para marcar · ESC cancela" % [
		String(pr["icon"]), String(pr["name"])]

func _fit_viewport_to_screen() -> void:
	if _viewport == null:
		return
	var win_sz := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	var aspect := _extent.x / maxf(_extent.y, 1.0)
	var side_w := 260.0 if _sidebar_open else 0.0
	var max_w := clampf(win_sz.x - 96.0 - side_w, 460.0, 960.0)
	var max_h := clampf(win_sz.y - 196.0, 340.0, 660.0)
	var h := minf(max_h, max_w / aspect)
	var w := h * aspect
	_viewport.custom_minimum_size = Vector2(roundf(w), roundf(h))
	if _sidebar_panel != null:
		_sidebar_panel.custom_minimum_size = Vector2(246.0, roundf(h))
	_clamp_pan()
	_apply_transform()

func _make_tool_button(text: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 11)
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
	box.content_margin_left = 7
	box.content_margin_right = 7
	box.content_margin_top = 2
	box.content_margin_bottom = 2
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

# --- Criação dos marcadores & cartografia ------------------------------------

func _add_realm_cartography_labels() -> void:
	var centroids: Dictionary = world_map.territory_centroids()
	for b in world_map.config.biomes:
		var center: Vector2 = centroids.get(b.id, b.center)
		var norm := _world_to_norm(center)
		var rinfo: Dictionary = REALM_INFO.get(b.id, {
			"title": b.display_name.to_upper(), "sub": "", "color": b.color_primary.lightened(0.25),
		})
		var box := VBoxContainer.new()
		box.size = Vector2(180.0, 36.0)
		box.add_theme_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var col: Color = rinfo.get("color", Color.WHITE)
		var l_title := Label.new()
		l_title.text = String(rinfo["title"])
		l_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_title.add_theme_font_size_override("font_size", 13)
		l_title.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.82))
		l_title.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.90))
		l_title.add_theme_constant_override("outline_size", 5)
		l_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l_title)

		var l_sub := Label.new()
		l_sub.text = String(rinfo["sub"])
		l_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_sub.add_theme_font_size_override("font_size", 9)
		l_sub.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84, 0.72))
		l_sub.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.90))
		l_sub.add_theme_constant_override("outline_size", 4)
		l_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l_sub)

		_canvas.add_child(box)
		_realm_labels.append({"node": box, "norm": norm})

func _add_settlement_markers() -> void:
	for def in SETTLEMENTS.settlements():
		var pos: Vector2 = def["pos"]
		var tipo: String = String(def["tipo"])
		var is_cap: bool = tipo == "capital"
		var is_city: bool = tipo == "cidade"
		var is_hamlet: bool = tipo == "aldeia"
		var nome: String = String(def["nome"])
		var norm := _world_to_norm(pos)

		var btn := Button.new()
		btn.text = "★" if is_cap else ("◆" if is_city else ("◦" if is_hamlet else "•"))
		btn.custom_minimum_size = Vector2(24, 24) if is_cap else (Vector2(20, 20) if is_city else (Vector2(14, 14) if is_hamlet else Vector2(18, 18)))
		btn.size = btn.custom_minimum_size
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var tipo_lbl := "Capital" if is_cap else ("Cidade" if is_city else ("Aldeia" if is_hamlet else "Vilarejo"))
		var action_hint := "\nClique esquerdo: viagem rápida (Waystone)\nBotão direito: marcar destino" \
			if is_cap else "\nClique: marcar destino no mapa"
		btn.tooltip_text = "%s (%s)%s" % [nome, tipo_lbl, action_hint]
		btn.add_theme_font_size_override("font_size", 17 if is_cap else (15 if is_city else (12 if is_hamlet else 14)))
		btn.add_theme_color_override("font_color",
			Color(1.0, 0.88, 0.34) if is_cap else (Color(1.0, 0.82, 0.50) if is_city else (Color(0.92, 0.86, 0.68, 0.90) if is_hamlet else Color(0.98, 0.92, 0.74))))
		btn.add_theme_color_override("font_hover_color", Color(0.45, 0.92, 1.0))
		if is_cap:
			btn.pressed.connect(_on_fast_travel.bind(pos, nome))
		else:
			btn.pressed.connect(set_waypoint.bind(pos, nome))
		_canvas.add_child(btn)

		var lbl := _make_marker_label(
			nome,
			11 if is_cap else (10 if is_city else 9),
			Color(1.0, 0.96, 0.84) if is_cap else (Color(0.98, 0.92, 0.78) if is_city else Color(0.86, 0.88, 0.92, 0.90)))
		_canvas.add_child(lbl)

		var min_z := 1.0 if (is_cap or is_city) else (1.35 if not is_hamlet else 1.85)
		var sitem := {
			"btn": btn, "lbl": lbl, "norm": norm, "world": pos, "name": nome,
			"category": "settlements", "min_label_zoom": min_z,
			"always_visible_fog": is_cap,
		}
		_marker_items.append(sitem)
		if is_hamlet:
			_hamlet_markers[String(def["id"])] = sitem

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
	var fb: Dictionary = WORLD_POIS.final_boss()
	var fb_item := _add_poi_marker(
		fb["pos"] as Vector2, String(fb["nome"]),
		"CHEFE FINAL · 3 Fases (Nív. %d) · Ilha Central\nVoo, Meteoros Elementais & Troféu Lendário! Clique para marcar destino" % int(fb["level"]),
		"🐉", Color(1.0, 0.90, 0.34), "bosses", 16, 1.15)
	fb_item["always_visible_fog"] = true
	var lev: Dictionary = WORLD_OCEANS.sea_serpent_spot()
	var lev_item := _add_poi_marker(
		lev["pos"] as Vector2, String(lev["nome"]),
		"CHEFE MARINHO · 2 Fases (Nív. %d) · Oceano Oeste (Barco [B])\nRedemoinho, Gêiseres & 8º Troféu da Casa! Clique para marcar destino" % int(lev["level"]),
		"🌊", Color(0.32, 0.96, 1.0), "bosses", 15, 1.20)
	lev_item["always_visible_fog"] = true
	lev_item["dim_in_fog"] = true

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

	# 4 Ilhas Oceânicas (navegação de barco [B] — visíveis como pontos misteriosos no mar!)
	for isl in WorldMap.ocean_islands():
		var kind: StringName = isl["kind"]
		var glyph := "⚓" if kind == &"shipwreck" else ("💎" if kind == &"atoll" else ("🗼" if kind == &"lighthouse" else "🌋"))
		var icol := Color(1.0, 0.86, 0.44) if kind == &"shipwreck" else (
			Color(0.42, 0.98, 0.90) if kind == &"atoll" else (
			Color(1.0, 0.92, 0.56) if kind == &"lighthouse" else Color(1.0, 0.48, 0.22)))
		var item := _add_poi_marker(
			isl["pos"], String(isl["nome"]),
			"Ilha Oceânica Explorável (Barco [B]) · Baú Raro!\nClique para marcar destino",
			glyph, icol, "landmarks", 13, 1.25)
		item["always_visible_fog"] = true
		item["dim_in_fog"] = true

	# 4 Ruínas Monumentais e 4 Cachoeiras 3D
	for rn in WORLD_MONUMENTS.monumental_ruins():
		_add_poi_marker(
			rn["pos"], String(rn["nome"]),
			"%s\nClique para marcar destino" % String(rn["desc"]),
			"🏛", rn["color"] as Color, "landmarks", 12, 1.65)
	for wf in WATERWAYS.waterfall_spots():
		_add_poi_marker(
			wf["pos"], String(wf["nome"]),
			"Cachoeira Monumental 3D · 💎 Gruta Secreta Entrável ([E]) atrás da queda!\nClique para marcar destino",
			"💧", Color(0.46, 0.90, 1.0), "landmarks", 11, 1.85)

	# 8 Naufrágios Submersos Resgatáveis & 6 Bancos de Peixes Raros (Barco [B] + [E])
	for wr_any in WORLD_OCEANS.shipwrecks():
		var wr: Dictionary = wr_any
		var w_item := _add_poi_marker(
			wr["pos"] as Vector2, String(wr["nome"]),
			"Naufrágio Submerso · Resgate direto do Barco ([B] + [E]) por Ouro, Cristais e Relíquia!\nClique para marcar destino",
			"⚓", Color(0.34, 0.94, 1.0), "secrets", 11, 1.95)
		w_item["always_visible_fog"] = true
		w_item["dim_in_fog"] = true
	for sh_any in WORLD_OCEANS.fish_shoals():
		var shd: Dictionary = sh_any
		_add_poi_marker(
			shd["pos"] as Vector2, String(shd["nome"]),
			"Banco de Peixes Raros · Pesque direto do Barco ([B] + [E])!\nClique para marcar destino",
			"🐟", Color(1.0, 0.88, 0.40), "landmarks", 11, 2.10)

	# 4 Estalagens de Beira de Estrada & 3 Cemitérios Assombrados
	for inn_any in WORLD_ROADS_LIFE.inns():
		var inn: Dictionary = inn_any
		var i_item := _add_poi_marker(
			inn["pos"] as Vector2, String(inn["nome"]),
			"Estalagem de Beira de Estrada · Descanso, Provisões e Rumores ([E])\nClique para marcar destino",
			"🍺", inn["accent"] as Color, "landmarks", 12, 1.65)
		i_item["always_visible_fog"] = true
		i_item["dim_in_fog"] = true
	for cem_any in WORLD_CEMETERIES.cemeteries():
		var cem: Dictionary = cem_any
		var c_item := _add_poi_marker(
			cem["pos"] as Vector2, String(cem["nome"]),
			"Cemitério Assombrado (Nív. %d) · Desperta à noite ou via Altar [E] · Baú Amaldiçoado!\nClique para marcar destino" % int(cem["lv"]),
			"⚰", cem["accent"] as Color, "dungeons", 12, 1.55)
		c_item["always_visible_fog"] = true
		c_item["dim_in_fog"] = true

	# 3 Santuários de Doma de Montarias Exóticas (Lobo Sombrio, Lagarto de Magma, Grifo Alpino)
	for wm in WORLD_EXOTIC_MOUNTS.wild_sanctuaries():
		var m_item := _add_poi_marker(
			wm["pos"] as Vector2, "Doma: " + String(wm["nome"]),
			"Montaria Exótica Domável ([E]) · %s\nClique para marcar destino" % String(wm["perk"]),
			String(wm["icon"]), wm["color"] as Color, "landmarks", 13, 1.50)
		m_item["always_visible_fog"] = true
		m_item["dim_in_fog"] = true

	# 7 Masmorras entráveis (1 em cada reino + Ilha Central — categoria própria "dungeons")
	for dg in WORLD_INTERIORS.dungeons():
		_add_poi_marker(
			dg["pos"], String(dg["nome"]),
			"Masmorra Entrável (Nív. %d) · Mini-Chefe: %s\nClique para marcar destino" % [int(dg["lv"]), String(dg["boss_name"])],
			"⛩", dg["accent"] as Color, "dungeons", 12, 1.55)

	# Santuários antigos (categoria própria "shrines" + viagem rápida ao clicar quando descobertos!)
	for sh in WORLD_POIS.shrines():
		var sid := String(sh["id"])
		var nome := String(sh["nome"])
		var pos: Vector2 = sh["pos"]
		var item := _add_poi_marker(
			pos, nome,
			"Santuário Antigo · Visite [E] para liberar Viagem Rápida!\nClique para marcar destino",
			"✦", Color(0.55, 0.96, 1.0), "shrines", 13, 1.80, false)
		item["shrine_id"] = sid
		var btn: Button = item["btn"]
		btn.pressed.connect(_on_shrine_marker_clicked.bind(sid, pos, nome))
		_shrine_markers[sid] = item

	# Torres de vigia (categoria própria "towers" — visíveis mesmo sob névoa para guiar exploração!)
	for rt in WORLD_POIS.ruin_towers():
		var item := _add_poi_marker(
			rt["pos"], String(rt["nome"]),
			"Torre de Vigia · Sincronize [E] para dissipar a névoa e revelar tesouros!\nClique para marcar destino",
			"♜", Color(0.92, 0.84, 0.66), "towers", 12, 2.05)
		item["always_visible_fog"] = true
		item["dim_in_fog"] = true

	# Lotes planos cênicos sugeridos para construir a casa do jogador ([U])
	for lot_any in PLAYER_HOUSE.recommended_lots():
		var lot: Dictionary = lot_any
		var item := _add_poi_marker(
			lot["pos"] as Vector2, String(lot["nome"]),
			"Lote Sugerido para Casa ([U]) · %s\nClique para marcar destino" % String(lot["desc"]),
			"📐", Color(0.72, 0.96, 0.58), "landmarks", 11, 2.0)
		item["always_visible_fog"] = true
		item["dim_in_fog"] = true

	if world_map != null and world_map.has_method("swamp_hazards"):
		for h in world_map.swamp_hazards():
			_add_poi_marker(
				h["pos"], "Poço Tóxico",
				"Pântano Perigoso (lama + veneno)\nClique para marcar destino",
				"☣", Color(0.56, 0.96, 0.30), "hazards", 11, 99.0)

func _on_shrine_marker_clicked(shrine_id: String, pos: Vector2, nome: String) -> void:
	if profile != null and profile.discovered_shrines.has(shrine_id):
		_on_fast_travel(pos, nome)
	else:
		set_waypoint(pos, nome)

func _refresh_shrine_tooltips() -> void:
	for sid in _shrine_markers:
		var item: Dictionary = _shrine_markers[sid]
		var btn: Button = item["btn"]
		var nome := String(item["name"])
		var disc := profile != null and profile.discovered_shrines.has(String(sid))
		if disc:
			btn.tooltip_text = "%s (Santuário Descoberto)\nClique esquerdo: Viagem Rápida!\nBotão direito: marcar destino" % nome
			btn.add_theme_color_override("font_color", Color(0.45, 0.98, 1.0))
			item["always_visible_fog"] = true
		else:
			btn.tooltip_text = "%s (Santuário Antigo)\nVisite [E] para liberar Viagem Rápida · Clique para marcar destino" % nome
			btn.add_theme_color_override("font_color", Color(0.55, 0.80, 0.88))

func _add_poi_marker(pos: Vector2, nome: String, categoria: String, glyph: String,
		col: Color, category: String, font_sz: int, min_label_zoom: float,
		connect_waypoint: bool = true) -> Dictionary:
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
	if connect_waypoint:
		btn.pressed.connect(set_waypoint.bind(pos, nome))
	_canvas.add_child(btn)

	var lbl: Label = null
	if min_label_zoom < 50.0:
		lbl = _make_marker_label(nome, 9, col.lightened(0.32))
		_canvas.add_child(lbl)

	var item := {
		"btn": btn, "lbl": lbl, "norm": norm, "world": pos, "name": nome,
		"category": category, "min_label_zoom": min_label_zoom,
		"always_visible_fog": false, "dim_in_fog": false,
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

# --- Pinos Personalizados do Jogador -----------------------------------------

func _pin_color_for_icon(icon: String) -> Color:
	for pr in PIN_PRESETS:
		if String(pr["icon"]) == icon:
			return pr["color"] as Color
	return Color(0.50, 0.94, 0.84)

func _add_custom_pin(world_pos: Vector2) -> void:
	if profile == null:
		return
	if profile.map_pins.size() >= MAX_PINS:
		if _status_label != null:
			_status_label.text = "Limite de %d pinos atingido — remova algum na aba Pinos ou com clique direito." % MAX_PINS
		return
	var pr: Dictionary = PIN_PRESETS[clampi(_selected_pin_preset, 0, PIN_PRESETS.size() - 1)]
	var icon := String(pr["icon"])
	var custom_lbl := _pin_label_input.text.strip_edges() if (_pin_label_input != null and is_instance_valid(_pin_label_input)) else ""
	var label := custom_lbl if custom_lbl != "" else ("%s (%s)" % [String(pr["name"]), _biome_name_at(world_pos.x, world_pos.y)])
	_pin_seq += 1
	var pid := "pin_%d_%d" % [Time.get_ticks_msec(), _pin_seq]
	profile.map_pins.append({
		"id": pid, "x": world_pos.x, "z": world_pos.y, "icon": icon, "label": label,
	})
	if _pin_label_input != null and is_instance_valid(_pin_label_input):
		_pin_label_input.text = ""
	_rebuild_pin_markers()
	_rebuild_sidebar_list()
	pins_changed.emit(get_pins())
	profile_changed.emit()

func _remove_pin_by_id(pid: String) -> void:
	if profile == null:
		return
	for i in range(profile.map_pins.size() - 1, -1, -1):
		var pd: Dictionary = profile.map_pins[i]
		if String(pd.get("id", "")) == pid:
			profile.map_pins.remove_at(i)
			break
	_rebuild_pin_markers()
	_rebuild_sidebar_list()
	pins_changed.emit(get_pins())
	profile_changed.emit()

func _rebuild_pin_markers() -> void:
	for pm in _pin_markers:
		_marker_items.erase(pm)
		var btn: Button = pm.get("btn")
		if btn != null and is_instance_valid(btn):
			btn.queue_free()
		var lbl = pm.get("lbl")
		if lbl != null and is_instance_valid(lbl):
			(lbl as Node).queue_free()
	_pin_markers.clear()
	if _canvas == null or profile == null:
		return
	for pd in profile.map_pins:
		var pid := String(pd.get("id", ""))
		var icon := String(pd.get("icon", "⭐"))
		var lbl := String(pd.get("label", "Pino"))
		var wpos := Vector2(float(pd.get("x", 0.0)), float(pd.get("z", 0.0)))
		var pcol := _pin_color_for_icon(icon)
		var item := _add_poi_marker(
			wpos, lbl,
			"Pino Personalizado · Clique esquerdo: marcar destino · Clique direito: remover",
			icon, pcol, "pins", 14, 1.35)
		item["pin_id"] = pid
		item["always_visible_fog"] = true
		_pin_markers.append(item)
	if _event_marker != null:
		_event_marker.move_to_front()
	if _arrow != null:
		_arrow.move_to_front()
	_apply_transform()

# --- Estado dinâmico (Waypoint, Pontes, Segredos, Eventos) -------------------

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
			"secrets", 12, 1.65)
		item["always_visible_fog"] = true
		_secret_markers.append(item)
	if _event_marker != null:
		_event_marker.move_to_front()
	if _arrow != null:
		_arrow.move_to_front()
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

func set_player_house(placed: bool, world_pos: Vector2, stage: int, label_name: String = "Minha Casa") -> void:
	_has_house = placed
	_house_world = world_pos
	_house_stage = stage
	_house_label = label_name
	if _house_marker != null:
		_house_marker.visible = placed
		_house_marker.text = "🏡" if stage >= 4 else "🔨"
		_house_marker.add_theme_color_override("font_color",
			Color(0.55, 1.0, 0.72) if stage >= 4 else Color(1.0, 0.88, 0.42))
		_house_marker.tooltip_text = (
			"%s (Concluída)\nClique: Viagem Rápida grátis para sua porta!" % label_name
		) if stage >= 4 else (
			"%s (Em Construção · Etapa %d/4)\nClique para marcar destino no mapa" % [label_name, stage]
		)
	if _sidebar_list != null:
		_rebuild_sidebar_list()
	_update_dynamic_positions()

func _on_house_clicked() -> void:
	if not _has_house:
		return
	if _house_stage >= 4:
		_on_fast_travel(_house_world, "Minha Casa")
	else:
		set_waypoint(_house_world, _house_label)

func set_night_fair(active: bool, world_pos: Vector2, label_name: String = "Feira Noturna das Lanternas") -> void:
	_has_fair = active
	_fair_world = world_pos
	_fair_label = label_name
	if _fair_marker != null:
		_fair_marker.visible = active
		_fair_marker.tooltip_text = "🏮 %s (Aberta à Noite!)\nItens exclusivos noturnos & invocação de Aurora / Lua de Sangue\nClique para marcar destino" % label_name
	_update_dynamic_positions()

func _on_fair_clicked() -> void:
	if _has_fair:
		set_waypoint(_fair_world, _fair_label)

func set_ruined_villages(ruined_ids: Array) -> void:
	for vid in _hamlet_markers:
		var item: Dictionary = _hamlet_markers[vid] as Dictionary
		var btn: Button = item["btn"] as Button
		var nome := String(item["name"])
		var is_ruined := ruined_ids.has(vid)
		if is_ruined:
			btn.text = "🏚"
			btn.add_theme_font_size_override("font_size", 15)
			btn.add_theme_color_override("font_color", Color(1.0, 0.36, 0.24))
			btn.tooltip_text = "%s (⚠ ALDEIA ARRUINADA!)\nLeve 10 Madeira + 10 Pedra no local [E] para reconstruir · Clique para marcar destino" % nome
			item["always_visible_fog"] = true
		else:
			btn.text = "◦"
			btn.add_theme_font_size_override("font_size", 12)
			btn.add_theme_color_override("font_color", Color(0.92, 0.86, 0.68, 0.90))
			btn.tooltip_text = "%s (Aldeia)\nClique: marcar destino no mapa" % nome
			item["always_visible_fog"] = false
	_refresh_visibility()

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

func _focus_on_world(world_pos: Vector2, target_zoom: float = 2.2) -> void:
	_zoom = clampf(maxf(_zoom, target_zoom), MIN_ZOOM, MAX_ZOOM)
	var vsz := _base_size()
	var csz := vsz * _zoom
	var norm := _world_to_norm(world_pos)
	_pan = vsz * 0.5 - norm * csz
	_clamp_pan()
	_apply_transform()

func _focus_and_mark(world_pos: Vector2, label_name: String) -> void:
	set_waypoint(world_pos, label_name)
	_focus_on_world(world_pos, 2.3)

func _center_on_player() -> void:
	if player == null:
		return
	var p := player.global_position
	_focus_on_world(Vector2(p.x, p.z), 2.2)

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
	if _fog_rect != null:
		_fog_rect.size = csz
		_fog_rect.visible = _fog_enabled
	if _vector_layer != null:
		_vector_layer.size = csz
	if _chrome_layer != null:
		_chrome_layer.meters_per_px = _extent.x / maxf(csz.x, 1.0)
		_chrome_layer.queue_redraw()
	if _zoom_label != null:
		_zoom_label.text = "%.1f×" % _zoom

	var realm_alpha := lerpf(0.92, 0.24, clampf((_zoom - 1.0) / 2.2, 0.0, 1.0))
	for item in _realm_labels:
		var box: VBoxContainer = item["node"]
		var norm: Vector2 = item["norm"]
		box.position = norm * csz - box.size * 0.5
		box.modulate.a = realm_alpha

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
		var always_fog: bool = bool(m.get("always_visible_fog", false))
		var explored := is_world_pos_explored(m["world"] as Vector2)
		var fog_ok := (not _fog_enabled) or always_fog or explored
		var show_btn := cat_on and fog_ok
		var btn: Button = m["btn"]
		btn.visible = show_btn
		if show_btn and bool(m.get("dim_in_fog", false)) and _fog_enabled and not explored:
			btn.modulate.a = 0.58
		else:
			btn.modulate.a = 1.0
		var lbl = m["lbl"]
		if lbl != null:
			var min_z: float = float(m.get("min_label_zoom", 1.0))
			var show_lbl := show_btn and (_zoom >= min_z) and (not _fog_enabled or explored or always_fog)
			if bool(m.get("dim_in_fog", false)) and _fog_enabled and not explored:
				show_lbl = false
			(lbl as Label).visible = show_lbl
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

	if _house_marker != null:
		_house_marker.visible = _has_house
		if _has_house:
			var hnorm := _world_to_norm(_house_world)
			_house_marker.position = hnorm * csz - _house_marker.size * 0.5
			_house_marker.move_to_front()

	if _fair_marker != null:
		_fair_marker.visible = _has_fair
		if _has_fair:
			var fnorm := _world_to_norm(_fair_world)
			_fair_marker.position = fnorm * csz - _fair_marker.size * 0.5
			_fair_marker.move_to_front()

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
				if (item["btn"] as Button).visible:
					var norm: Vector2 = item["norm"]
					_vector_layer.broken_bridge_pts.append(norm * csz)
	_vector_layer.queue_redraw()

# --- Eventos de entrada (Zoom, Pan, Waypoint, Pinos, Teclado) ----------------

func _open_map() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh_season_badge()
	_refresh_shrine_tooltips()
	_update_exploration_labels()
	_rebuild_sidebar_list()
	_apply_transform()

func refresh_season_badge() -> void:
	if _season_badge == null:
		return
	_season_badge.text = WorldSeasons.season_full_label()
	_season_badge.add_theme_color_override("font_color", WorldSeasons.season_color())
	_season_badge.tooltip_text = "%s\n%s\nPressione [F9] no mundo para alternar a estação" % [
		WorldSeasons.season_full_label(), WorldSeasons.season_bonus_text()]

func _close_map() -> void:
	_set_pin_place_mode(false)
	_release_text_focus()
	_root.visible = false
	_drag_candidate = false
	_drag_active = false
	if _fog_dirty_save and profile != null:
		_fog_dirty_save = false
		profile_changed.emit()
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_fast_travel(pos: Vector2, settlement_name: String) -> void:
	_close_map()
	fast_travel_requested.emit(pos, settlement_name)

func _is_typing_in_line_edit() -> bool:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return fo is LineEdit

func _release_text_focus() -> void:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if fo is LineEdit:
		(fo as Control).release_focus()

func _unhandled_input(event: InputEvent) -> void:
	if _is_typing_in_line_edit():
		return
	if event.is_action_pressed("map"):
		if _root.visible:
			_close_map()
		else:
			_open_map()
		get_viewport().set_input_as_handled()
	elif _root.visible and event.is_action_pressed("ui_cancel"):
		if _pin_place_mode:
			_set_pin_place_mode(false)
		else:
			_close_map()
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if _root == null or not _root.visible:
		return

	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if _is_typing_in_line_edit():
				if ke.keycode == KEY_ESCAPE:
					_release_text_focus()
					get_viewport().set_input_as_handled()
				return
			match ke.keycode:
				KEY_ESCAPE:
					if _pin_place_mode:
						_set_pin_place_mode(false)
						get_viewport().set_input_as_handled()
						return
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
		if mb.pressed and inside:
			_release_text_focus()
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and inside:
			_zoom_at(_zoom * ZOOM_STEP, mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and inside:
			_zoom_at(_zoom / ZOOM_STEP, mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and inside:
			if mb.shift_pressed:
				_add_custom_pin(_local_vp_to_world(mb.global_position - vp_rect.position))
			else:
				_handle_right_click(mb.global_position - vp_rect.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and inside:
				if _pin_place_mode:
					_add_custom_pin(_local_vp_to_world(mb.global_position - vp_rect.position))
					if not mb.shift_pressed:
						_set_pin_place_mode(false)
					get_viewport().set_input_as_handled()
					return
				_drag_candidate = true
				_drag_active = false
				_drag_press_pos = mb.global_position
			elif not mb.pressed and _drag_candidate:
				_drag_candidate = false
				if _drag_active:
					_drag_active = false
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
	# Se clicou com botão direito em cima de um Pino Personalizado, remove o pino.
	for pm in _pin_markers:
		var pbtn: Button = pm["btn"]
		if not pbtn.visible:
			continue
		var pnorm: Vector2 = pm["norm"]
		if canvas_pt.distance_to(pnorm * csz) <= 16.0:
			_remove_pin_by_id(String(pm.get("pin_id", "")))
			return
	# Se clicou perto do marcador de destino atual, remove o marcador.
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
	var explored := is_world_pos_explored(wpos)
	var h: float = world_map.get_height_fast(wpos.x, wpos.y)
	var alt_txt := "Inexplorado" if (_fog_enabled and not explored) else ("Oceano" if h < 0.0 else ("Alt: %.0f m" % h))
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
	# Revelação contínua da Névoa de Exploração (mesmo com o mapamundi fechado!).
	if player != null and world_map != null:
		_fog_check_timer -= delta
		if _fog_check_timer <= 0.0:
			_fog_check_timer = 0.35
			var p2 := Vector2(player.global_position.x, player.global_position.z)
			if p2.distance_squared_to(_last_fog_pos) >= 900.0: # >= 30 m
				_last_fog_pos = p2
				reveal_circle(p2, PLAYER_REVEAL_RADIUS, false)
		if _fog_dirty_save:
			_fog_save_timer += delta
			if _fog_save_timer >= 15.0:
				_fog_save_timer = 0.0
				_fog_dirty_save = false
				profile_changed.emit()

	if _root == null or not _root.visible:
		return
	_anim_time += delta
	if _vector_layer != null:
		_vector_layer.pulse_time = _anim_time
	_update_dynamic_positions()
