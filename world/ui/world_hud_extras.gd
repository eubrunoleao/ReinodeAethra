class_name WorldHudExtras
extends CanvasLayer
## Complementos de navegação do MMO:
## 1. Minimapa interativo no canto superior esquerdo com zoom, ícones de cidades/POIs/pontes/montaria,
##    cone de visão da câmera, indicador de marcador (waypoint), zona segura/PvP e relógio.
## 2. Bússola horizontal estilizada no topo-centro com pontos cardeais, locais próximos e destino.
## 3. Banner cinematográfico abaixo da bússola ao entrar em uma cidade ou novo território.

signal waypoint_arrived(label_name: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WORLD_POIS := preload("res://world/core/world_pois.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const MINIMAP_SIZE := 168.0
const ZOOM_SPANS := [800.0, 1400.0, 2200.0]
const WAYPOINT_ARRIVE_DIST := 28.0

var world_map: WorldMap
var player: Node3D
var atmosphere
var sailing_system

var _map_tex: ImageTexture
var _mini_img: TextureRect
var _mini_overlay: MinimapOverlay
var _compass: CompassBar
var _zone_label: Label
var _clock_label: Label
var _wp_label: Label
var _event_label: Label

var _banner_box: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween

var _zoom_idx: int = 1
var _has_waypoint: bool = false
var _waypoint_world: Vector2 = Vector2.ZERO
var _waypoint_name: String = ""
var _has_event: bool = false
var _event_world: Vector2 = Vector2.ZERO
var _event_title: String = ""
var _event_color: Color = Color(1.0, 0.56, 0.16)
var _map_icons: Array[Dictionary] = []
var _broken_bridges: Dictionary = {}
var _anim_time: float = 0.0

class MinimapOverlay:
	extends Control

	var player_pos: Vector2 = Vector2.ZERO
	var player_heading: float = 0.0
	var cam_heading: float = 0.0
	var px_per_m: float = 0.1
	var icons: Array[Dictionary] = []
	var broken_bridges: Dictionary = {}
	var has_mount: bool = false
	var mount_pos: Vector2 = Vector2.ZERO
	var has_boat: bool = false
	var boat_pos: Vector2 = Vector2.ZERO
	var has_event: bool = false
	var event_pos: Vector2 = Vector2.ZERO
	var event_color: Color = Color(1.0, 0.56, 0.16)
	var has_waypoint: bool = false
	var waypoint_pos: Vector2 = Vector2.ZERO
	var pulse_time: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ctr := size * 0.5
		var half := size * 0.5
		var pad := 7.0
		var pulse := 0.5 + 0.5 * sin(pulse_time * 4.5)

		# Grade circular discreta no fundo do minimapa.
		draw_arc(ctr, size.x * 0.34, 0.0, TAU, 36, Color(0.85, 0.90, 1.0, 0.08), 1.0, true)

		# Cone sutil de visão da câmera.
		var cone_len := 36.0
		var fov_half := 0.42
		var dir_c := Vector2(sin(cam_heading), -cos(cam_heading))
		var dir_l := Vector2(sin(cam_heading - fov_half), -cos(cam_heading - fov_half))
		var dir_r := Vector2(sin(cam_heading + fov_half), -cos(cam_heading + fov_half))
		draw_colored_polygon(
			PackedVector2Array([ctr, ctr + dir_l * cone_len, ctr + dir_c * (cone_len * 1.05), ctr + dir_r * cone_len]),
			Color(0.42, 0.76, 1.0, 0.14))

		# Ícones de assentamentos, pontes, bosses, santuários e acampamentos dentro da janela.
		for ic in icons:
			var wpos: Vector2 = ic["pos"]
			var rel := (wpos - player_pos) * px_per_m
			if absf(rel.x) > half.x - 4.0 or absf(rel.y) > half.y - 4.0:
				continue
			var pt := ctr + rel
			var kind: StringName = ic["kind"]
			match kind:
				&"capital":
					_draw_star(pt, 5.2, Color(1.0, 0.88, 0.34), Color(0.05, 0.06, 0.08, 0.95))
				&"town":
					draw_circle(pt, 3.6, Color(0.05, 0.06, 0.08, 0.9))
					draw_circle(pt, 2.5, Color(0.98, 0.92, 0.72))
				&"hamlet":
					draw_circle(pt, 2.5, Color(0.05, 0.06, 0.08, 0.85))
					draw_circle(pt, 1.6, Color(0.86, 0.82, 0.66))
				&"boss":
					_draw_diamond(pt, 4.5, Color(1.0, 0.28, 0.38), Color(0.06, 0.03, 0.04, 0.95))
				&"shrine":
					_draw_diamond(pt, 3.4, Color(0.45, 0.94, 1.0), Color(0.04, 0.08, 0.12, 0.9))
				&"landmark":
					_draw_triangle(pt, 4.0, ic.get("color", Color(0.9, 0.86, 0.74)) as Color)
				&"bridge":
					var bid: String = String(ic.get("id", ""))
					if bool(broken_bridges.get(bid, false)):
						draw_line(pt + Vector2(-3.5, -3.5), pt + Vector2(3.5, 3.5), Color(1.0, 0.25, 0.22), 2.0, true)
						draw_line(pt + Vector2(3.5, -3.5), pt + Vector2(-3.5, 3.5), Color(1.0, 0.25, 0.22), 2.0, true)
					else:
						draw_rect(Rect2(pt - Vector2(3.5, 1.6), Vector2(7.0, 3.2)), Color(0.06, 0.06, 0.08, 0.85))
						draw_rect(Rect2(pt - Vector2(2.6, 0.9), Vector2(5.2, 1.8)), Color(0.96, 0.82, 0.44))
				&"guard":
					_draw_diamond(pt, 2.8, Color(0.45, 0.82, 1.0), Color(0.04, 0.06, 0.10, 0.85))
				&"monster":
					draw_line(pt + Vector2(-2.2, -2.2), pt + Vector2(2.2, 2.2), Color(1.0, 0.42, 0.32, 0.92), 1.4, true)
					draw_line(pt + Vector2(2.2, -2.2), pt + Vector2(-2.2, 2.2), Color(1.0, 0.42, 0.32, 0.92), 1.4, true)

		# Cavalo/carroça estacionado.
		if has_mount:
			var mrel := (mount_pos - player_pos) * px_per_m
			var clamped_m := Vector2(
				clampf(mrel.x, -half.x + pad, half.x - pad),
				clampf(mrel.y, -half.y + pad, half.y - pad))
			var mpt := ctr + clamped_m
			_draw_diamond(mpt, 3.8, Color(1.0, 0.84, 0.28), Color(0.08, 0.06, 0.02, 0.95))

		# Barco à vela ancorado.
		if has_boat:
			var brel := (boat_pos - player_pos) * px_per_m
			var clamped_b := Vector2(
				clampf(brel.x, -half.x + pad, half.x - pad),
				clampf(brel.y, -half.y + pad, half.y - pad))
			var bpt := ctr + clamped_b
			_draw_triangle(bpt, 4.2, Color(0.42, 0.94, 1.0))

		# Evento Mundial ativo (anel pulsante ou indicador preso à borda).
		if has_event:
			var erel := (event_pos - player_pos) * px_per_m
			var clamped_e := Vector2(
				clampf(erel.x, -half.x + pad, half.x - pad),
				clampf(erel.y, -half.y + pad, half.y - pad))
			var ept := ctr + clamped_e
			draw_arc(ept, 5.2 + pulse * 3.8, 0.0, TAU, 20, Color(event_color.r, event_color.g, event_color.b, 0.92 - pulse * 0.42), 1.6, true)
			_draw_star(ept, 4.4, event_color.lightened(0.20), Color(0.06, 0.04, 0.02, 0.95))

		# Marcador de destino (Waypoint): linha + ponto pulsante ou seta presa na borda.
		if has_waypoint:
			var wrel := (waypoint_pos - player_pos) * px_per_m
			var inside := absf(wrel.x) <= half.x - pad and absf(wrel.y) <= half.y - pad
			if inside:
				var wpt := ctr + wrel
				var dist := wrel.length()
				if dist > 12.0:
					var ddir := wrel / dist
					var s := 9.0
					while s < dist - 6.0:
						draw_line(ctr + ddir * s, ctr + ddir * minf(s + 4.0, dist - 5.0),
							Color(0.45, 0.94, 1.0, 0.72), 1.3, true)
						s += 7.5
				draw_arc(wpt, 5.5 + pulse * 3.5, 0.0, TAU, 20, Color(0.45, 0.94, 1.0, 0.85 - pulse * 0.45), 1.5, true)
				_draw_diamond(wpt, 4.4, Color(1.0, 0.86, 0.34), Color(0.05, 0.08, 0.12, 0.95))
			else:
				# Seta direcional encaixada na borda do minimapa apontando para o destino.
				var max_x := half.x - pad
				var max_y := half.y - pad
				var sx := max_x / maxf(absf(wrel.x), 0.001)
				var sy := max_y / maxf(absf(wrel.y), 0.001)
				var edge_pt := ctr + wrel * minf(sx, sy)
				var ang := atan2(wrel.y, wrel.x)
				var fwd := Vector2(cos(ang), sin(ang))
				var side := Vector2(-fwd.y, fwd.x)
				var tri := PackedVector2Array([
					edge_pt + fwd * 5.5,
					edge_pt - fwd * 4.0 + side * 4.2,
					edge_pt - fwd * 4.0 - side * 4.2,
				])
				draw_colored_polygon(tri, Color(0.45, 0.94, 1.0, 0.95))
				draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.04, 0.08, 0.12, 0.95), 1.3, true)

		# Seta do jogador no centro.
		var pfwd := Vector2(sin(player_heading), -cos(player_heading))
		var pside := Vector2(cos(player_heading), sin(player_heading))
		var arrow_pts := PackedVector2Array([
			ctr + pfwd * 7.5,
			ctr - pfwd * 5.8 + pside * 5.2,
			ctr - pfwd * 2.5,
			ctr - pfwd * 5.8 - pside * 5.2,
		])
		draw_colored_polygon(arrow_pts, Color(0.24, 0.66, 1.0, 0.98))
		draw_polyline(
			PackedVector2Array([arrow_pts[0], arrow_pts[1], arrow_pts[2], arrow_pts[3], arrow_pts[0]]),
			Color(0.92, 0.97, 1.0), 1.3, true)

	func _draw_diamond(c: Vector2, r: float, fill: Color, stroke: Color) -> void:
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(r * 0.85, 0),
			c + Vector2(0, r), c + Vector2(-r * 0.85, 0),
		])
		draw_colored_polygon(pts, fill)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), stroke, 1.2, true)

	func _draw_triangle(c: Vector2, r: float, fill: Color) -> void:
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(r * 0.9, r * 0.75), c + Vector2(-r * 0.9, r * 0.75),
		])
		draw_colored_polygon(pts, fill)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.05, 0.05, 0.07, 0.9), 1.1, true)

	func _draw_star(c: Vector2, r: float, fill: Color, stroke: Color) -> void:
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI * 0.5 + float(i) * PI * 0.2
			var rad := r if i % 2 == 0 else r * 0.48
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, fill)
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, stroke, 1.0, true)

class CompassBar:
	extends Control

	const FOV_RAD := deg_to_rad(150.0)
	const CARDINALS := [
		{"ang": 0.0,         "lbl": "N",  "major": true},
		{"ang": PI * 0.25,   "lbl": "NE", "major": false},
		{"ang": PI * 0.5,    "lbl": "L",  "major": true},
		{"ang": PI * 0.75,   "lbl": "SE", "major": false},
		{"ang": PI,          "lbl": "S",  "major": true},
		{"ang": -PI * 0.75,  "lbl": "SO", "major": false},
		{"ang": -PI * 0.5,   "lbl": "O",  "major": true},
		{"ang": -PI * 0.25,  "lbl": "NO", "major": false},
	]

	var player_pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	var icons: Array[Dictionary] = []
	var has_mount: bool = false
	var mount_pos: Vector2 = Vector2.ZERO
	var has_event: bool = false
	var event_pos: Vector2 = Vector2.ZERO
	var event_color: Color = Color(1.0, 0.56, 0.16)
	var has_waypoint: bool = false
	var waypoint_pos: Vector2 = Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var half_fov := FOV_RAD * 0.5
		var font := ThemeDB.fallback_font

		# Fundo translúcido com borda dourada discreta.
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.024, 0.030, 0.048, 0.68))
		draw_line(Vector2(16.0, h - 1.0), Vector2(w - 16.0, h - 1.0), Color(0.68, 0.58, 0.34, 0.45), 1.0)

		# Traços de grau a cada 15°.
		for step_i in 24:
			var ang := -PI + float(step_i) * (TAU / 24.0)
			var diff := wrapf(ang - heading, -PI, PI)
			if absf(diff) > half_fov:
				continue
			var norm_x := diff / half_fov
			var x := cx + norm_x * (w * 0.46)
			var edge_fade := 1.0 - smoothstep(0.72, 1.0, absf(norm_x))
			var tick_h := 5.0 if step_i % 3 == 0 else 3.0
			draw_line(Vector2(x, h - tick_h - 1.0), Vector2(x, h - 1.0),
				Color(0.74, 0.78, 0.86, 0.35 * edge_fade), 1.0)

		# Pontos cardeais e colaterais.
		for card in CARDINALS:
			var diff := wrapf(float(card["ang"]) - heading, -PI, PI)
			if absf(diff) > half_fov:
				continue
			var norm_x := diff / half_fov
			var x := cx + norm_x * (w * 0.46)
			var fade := 1.0 - smoothstep(0.75, 1.0, absf(norm_x))
			var is_major := bool(card["major"])
			var is_north := String(card["lbl"]) == "N"
			var col := Color(1.0, 0.88, 0.42, fade) if is_north else (
				Color(0.92, 0.94, 0.98, 0.92 * fade) if is_major else Color(0.68, 0.74, 0.82, 0.68 * fade))
			var fsz := 12 if is_major else 10
			draw_string(font, Vector2(x - 14.0, 14.0), String(card["lbl"]),
				HORIZONTAL_ALIGNMENT_CENTER, 28.0, fsz, col)

		# Locais próximos relevantes (capitais, vilas, bosses, santuários).
		for ic in icons:
			var kind: StringName = ic["kind"]
			var max_d := 0.0
			var col := Color.WHITE
			var sz := 3.0
			match kind:
				&"capital":
					max_d = 1500.0; col = Color(1.0, 0.88, 0.34); sz = 3.8
				&"town":
					max_d = 850.0; col = Color(0.96, 0.90, 0.72); sz = 2.8
				&"boss":
					max_d = 700.0; col = Color(1.0, 0.30, 0.40); sz = 3.6
				&"shrine":
					max_d = 520.0; col = Color(0.45, 0.94, 1.0); sz = 3.0
				_:
					continue
			var to := (ic["pos"] as Vector2) - player_pos
			var dist := to.length()
			if dist > max_d or dist < 12.0:
				continue
			var bearing := atan2(to.x, -to.y)
			var diff := wrapf(bearing - heading, -PI, PI)
			if absf(diff) > half_fov:
				continue
			var norm_x := diff / half_fov
			var x := cx + norm_x * (w * 0.46)
			var fade := (1.0 - smoothstep(0.78, 1.0, absf(norm_x))) * lerpf(1.0, 0.45, dist / max_d)
			var c := Color(col.r, col.g, col.b, fade)
			var y := 23.0
			var pts := PackedVector2Array([
				Vector2(x, y - sz), Vector2(x + sz, y), Vector2(x, y + sz), Vector2(x - sz, y),
			])
			draw_colored_polygon(pts, c)

		# Cavalo/carroça estacionado próximo (< 650 m).
		if has_mount:
			var to_m := mount_pos - player_pos
			var md := to_m.length()
			if md < 650.0 and md > 6.0:
				var diff_m := wrapf(atan2(to_m.x, -to_m.y) - heading, -PI, PI)
				if absf(diff_m) <= half_fov:
					var mx := cx + (diff_m / half_fov) * (w * 0.46)
					draw_circle(Vector2(mx, 23.0), 3.2, Color(1.0, 0.85, 0.30, 0.95))

		# Evento Mundial ativo na bússola (sempre visível para orientar o jogador).
		if has_event:
			var to_e := event_pos - player_pos
			var diff_e := wrapf(atan2(to_e.x, -to_e.y) - heading, -PI, PI)
			var clamped_e := clampf(diff_e / half_fov, -0.96, 0.96)
			var ex := cx + clamped_e * (w * 0.46)
			var ey := 22.0
			var epts := PackedVector2Array([
				Vector2(ex, ey - 5.2), Vector2(ex + 4.5, ey + 3.8), Vector2(ex - 4.5, ey + 3.8),
			])
			draw_colored_polygon(epts, event_color.lightened(0.18))
			draw_polyline(PackedVector2Array([epts[0], epts[1], epts[2], epts[0]]), Color(0.06, 0.04, 0.02, 0.95), 1.3, true)

		# Marcador de destino (Waypoint): sempre visível (preso às bordas se fora do campo).
		if has_waypoint:
			var to_w := waypoint_pos - player_pos
			var wd := to_w.length()
			var diff_w := wrapf(atan2(to_w.x, -to_w.y) - heading, -PI, PI)
			var clamped_norm := clampf(diff_w / half_fov, -0.96, 0.96)
			var wx := cx + clamped_norm * (w * 0.46)
			var wy := 22.0
			var dpts := PackedVector2Array([
				Vector2(wx, wy - 5.2), Vector2(wx + 4.4, wy),
				Vector2(wx, wy + 5.2), Vector2(wx - 4.4, wy),
			])
			draw_colored_polygon(dpts, Color(0.45, 0.94, 1.0, 0.98))
			draw_polyline(PackedVector2Array([dpts[0], dpts[1], dpts[2], dpts[3], dpts[0]]),
				Color(0.05, 0.08, 0.14, 0.95), 1.3, true)
			var dtxt := ("%.1fkm" % (wd / 1000.0)) if wd >= 1000.0 else ("%.0fm" % wd)
			draw_string(font, Vector2(wx - 23.0, h + 12.0), dtxt,
				HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(0.0, 0.0, 0.0, 0.85))
			draw_string(font, Vector2(wx - 24.0, h + 11.0), dtxt,
				HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(0.62, 0.95, 1.0, 0.95))

		# Marcador central fixo (onde o jogador está olhando).
		draw_colored_polygon(
			PackedVector2Array([Vector2(cx, 0.0), Vector2(cx + 4.0, 5.0), Vector2(cx - 4.0, 5.0)]),
			Color(0.96, 0.84, 0.54, 0.9))

func setup(p_map: WorldMap, p_player: Node3D, p_atmo, p_tex: ImageTexture) -> void:
	world_map = p_map
	player = p_player
	atmosphere = p_atmo
	_map_tex = p_tex
	layer = 2
	_build_icon_catalog()
	_build_minimap()
	_build_compass()
	_build_region_banner()
	if atmosphere != null:
		atmosphere.region_changed.connect(_on_region_changed)

func _build_icon_catalog() -> void:
	_map_icons.clear()
	for def in SETTLEMENTS.settlements():
		var tipo: String = String(def["tipo"])
		var kind := &"capital" if tipo == "capital" else (&"hamlet" if tipo == "aldeia" else &"town")
		_map_icons.append({
			"pos": def["pos"], "kind": kind, "name": String(def["nome"]), "id": String(def["id"]),
		})
	for boss in WORLD_POIS.ancient_bosses():
		_map_icons.append({
			"pos": boss["pos"], "kind": &"boss", "name": String(boss["nome"]), "id": String(boss["id"]),
		})
	for sb in WORLD_POIS.sub_bosses():
		_map_icons.append({
			"pos": sb["pos"], "kind": &"boss", "name": String(sb["nome"]), "id": String(sb["id"]),
		})
	for sh in WORLD_POIS.shrines():
		_map_icons.append({
			"pos": sh["pos"], "kind": &"shrine", "name": String(sh["nome"]), "id": String(sh["id"]),
		})
	for gc in WORLD_POIS.guard_camps():
		_map_icons.append({
			"pos": gc["pos"], "kind": &"guard", "name": String(gc["nome"]), "id": String(gc["id"]),
		})
	for mc in WORLD_POIS.monster_camps():
		_map_icons.append({
			"pos": mc["pos"], "kind": &"monster", "name": String(mc["nome"]), "id": String(mc["id"]),
		})
	if world_map != null and world_map.has_method("continental_bridges"):
		for br in world_map.continental_bridges():
			_map_icons.append({
				"pos": br["pos"], "kind": &"bridge",
				"name": String(br["nome"]), "id": String(br.get("id", "")),
			})
	_map_icons.append({"pos": Vector2(3400.0, 2300.0), "kind": &"landmark", "name": "Vulcão de Ragnar", "color": Color(1.0, 0.42, 0.14)})
	_map_icons.append({"pos": Vector2(1900.0, -2520.0), "kind": &"landmark", "name": "Monte Eldros", "color": Color(0.86, 0.92, 1.0)})
	_map_icons.append({"pos": Vector2(-700.0, -2100.0), "kind": &"landmark", "name": "Yggdrasil", "color": Color(0.45, 1.0, 0.72)})
	if world_map != null:
		var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
		var lake_r: float = float(world_map.lake.get("raio", 420.0))
		_map_icons.append({"pos": lake_c, "kind": &"landmark", "name": "Ilha de Aethra", "color": Color(0.55, 0.96, 1.0)})
		_map_icons.append({"pos": Vector2(lake_c.x - lake_r - 10.0, lake_c.y), "kind": &"landmark", "name": "Cais de Aethra", "color": Color(0.68, 0.90, 1.0)})

func _build_minimap() -> void:
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.offset_left = 14
	frame.offset_top = 14
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.028, 0.034, 0.056, 0.84)
	style.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.72)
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
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_child(vb)

	var clip := Control.new()
	clip.custom_minimum_size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_child(clip)

	_mini_img = TextureRect.new()
	_mini_img.texture = _map_tex
	_mini_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_img.stretch_mode = TextureRect.STRETCH_SCALE
	_mini_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(_mini_img)

	_mini_overlay = MinimapOverlay.new()
	_mini_overlay.size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	_mini_overlay.icons = _map_icons
	_mini_overlay.broken_bridges = _broken_bridges
	clip.add_child(_mini_overlay)

	# Rótulo discreto de Norte no topo do minimapa.
	var north := Label.new()
	north.text = "N"
	north.position = Vector2(MINIMAP_SIZE * 0.5 - 6.0, 2.0)
	north.add_theme_font_size_override("font_size", 10)
	north.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	north.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	north.add_theme_constant_override("outline_size", 3)
	north.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(north)

	# Botões discretos de zoom do minimapa (+ / -).
	var zoom_box := HBoxContainer.new()
	zoom_box.position = Vector2(MINIMAP_SIZE - 40.0, MINIMAP_SIZE - 20.0)
	zoom_box.add_theme_constant_override("separation", 2)
	clip.add_child(zoom_box)

	var z_out := _make_mini_zoom_btn("−", "Afastar minimapa ([)")
	z_out.pressed.connect(func(): _step_zoom(1))
	zoom_box.add_child(z_out)

	var z_in := _make_mini_zoom_btn("+", "Aproximar minimapa (])")
	z_in.pressed.connect(func(): _step_zoom(-1))
	zoom_box.add_child(z_in)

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

	_wp_label = Label.new()
	_wp_label.custom_minimum_size = Vector2(MINIMAP_SIZE, 0)
	_wp_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_wp_label.add_theme_font_size_override("font_size", 10)
	_wp_label.add_theme_color_override("font_color", Color(0.50, 0.94, 1.0))
	_wp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wp_label.visible = false
	vb.add_child(_wp_label)

	_event_label = Label.new()
	_event_label.custom_minimum_size = Vector2(MINIMAP_SIZE, 0)
	_event_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_event_label.add_theme_font_size_override("font_size", 10)
	_event_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	_event_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_label.visible = false
	vb.add_child(_event_label)

	_apply_minimap_zoom()

func _make_mini_zoom_btn(txt: String, tip: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(18, 18)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.05, 0.09, 0.78)
	box.border_color = Color(AETHRA_THEME.GOLD_DIM, 0.55)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(0)
	b.add_theme_stylebox_override("normal", box)
	var hov := box.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.10, 0.14, 0.22, 0.90)
	b.add_theme_stylebox_override("hover", hov)
	return b

func _step_zoom(delta_idx: int) -> void:
	_zoom_idx = clampi(_zoom_idx + delta_idx, 0, ZOOM_SPANS.size() - 1)
	_apply_minimap_zoom()

func _apply_minimap_zoom() -> void:
	if _mini_img == null or world_map == null:
		return
	var span: float = float(ZOOM_SPANS[_zoom_idx])
	var px_per_m := MINIMAP_SIZE / span
	_mini_img.size = Vector2(world_map.config.world_width * px_per_m, world_map.config.world_depth * px_per_m)

func _build_compass() -> void:
	_compass = CompassBar.new()
	_compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass.offset_left = -195
	_compass.offset_right = 195
	_compass.offset_top = 10
	_compass.offset_bottom = 40
	_compass.icons = _map_icons
	add_child(_compass)

func _build_region_banner() -> void:
	_banner_box = VBoxContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -260
	_banner_box.offset_right = 260
	_banner_box.offset_top = 58
	_banner_box.offset_bottom = 126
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

# --- Atualizações de estado (Waypoint, Pontes, Região) -----------------------

func set_waypoint(active: bool, world_pos: Vector2, label_name: String = "") -> void:
	_has_waypoint = active
	_waypoint_world = world_pos
	_waypoint_name = label_name
	if _wp_label != null:
		_wp_label.visible = active

func set_bridge_broken(bridge_id: String, broken: bool) -> void:
	_broken_bridges[bridge_id] = broken

func set_sailing_system(s) -> void:
	sailing_system = s

func set_world_event(active: bool, world_pos: Vector2, title: String = "",
		col: Color = Color(1.0, 0.56, 0.16)) -> void:
	_has_event = active
	_event_world = world_pos
	_event_title = title
	_event_color = col
	if _event_label != null:
		_event_label.visible = active
		_event_label.add_theme_color_override("font_color", col.lightened(0.22))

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

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_BRACKETLEFT:
				_step_zoom(1)
				Sfx.play("ui_click", Vector3.INF, -6.0)
			elif ke.keycode == KEY_BRACKETRIGHT:
				_step_zoom(-1)
				Sfx.play("ui_click", Vector3.INF, -6.0)

func _process(delta: float) -> void:
	if player == null or world_map == null or _mini_img == null:
		return
	_anim_time += delta
	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var span: float = float(ZOOM_SPANS[_zoom_idx])
	var px_per_m := MINIMAP_SIZE / span
	var map_x := (p.x - world_map.origin.x) * px_per_m
	var map_y := (p.z - world_map.origin.y) * px_per_m
	_mini_img.position = Vector2(MINIMAP_SIZE * 0.5 - map_x, MINIMAP_SIZE * 0.5 - map_y)

	# Direção da câmera (para bússola e cone de visão) e direção do corpo (seta do jogador).
	var cam_heading := 0.0
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var fwd := -cam.global_basis.z
		if fwd.x * fwd.x + fwd.z * fwd.z > 0.0001:
			cam_heading = atan2(fwd.x, -fwd.z)

	var player_heading := cam_heading
	var dir = player.get("facing_dir")
	if dir is Vector3 and (dir as Vector3).length_squared() > 0.01:
		var d: Vector3 = dir
		player_heading = atan2(d.x, -d.z)

	# Checa chegada automática ao destino marcado.
	if _has_waypoint:
		var wp_dist := p2.distance_to(_waypoint_world)
		if wp_dist <= WAYPOINT_ARRIVE_DIST:
			var arrived := _waypoint_name
			set_waypoint(false, Vector2.ZERO, "")
			waypoint_arrived.emit(arrived)
		elif _wp_label != null:
			var dtxt := ("%.1f km" % (wp_dist / 1000.0)) if wp_dist >= 1000.0 else ("%.0f m" % wp_dist)
			_wp_label.text = "◎ %s · %s" % [_waypoint_name, dtxt]

	var has_mount := false
	var mount_pos := Vector2.ZERO
	if player.has_method("get_parked_mount_pos"):
		var mpos: Vector3 = player.call("get_parked_mount_pos")
		if mpos != Vector3.INF:
			has_mount = true
			mount_pos = Vector2(mpos.x, mpos.z)

	var has_boat := false
	var boat_pos := Vector2.ZERO
	if sailing_system != null and sailing_system.has_method("get_boat_world_pos"):
		var bpos: Vector3 = sailing_system.call("get_boat_world_pos")
		if bpos != Vector3.INF:
			has_boat = true
			boat_pos = Vector2(bpos.x, bpos.z)

	if _has_event and _event_label != null:
		var ev_dist := p2.distance_to(_event_world)
		var edtxt := ("%.1f km" % (ev_dist / 1000.0)) if ev_dist >= 1000.0 else ("%.0f m" % ev_dist)
		_event_label.text = "⚡ %s · %s" % [_event_title, edtxt]

	if _mini_overlay != null:
		_mini_overlay.player_pos = p2
		_mini_overlay.player_heading = player_heading
		_mini_overlay.cam_heading = cam_heading
		_mini_overlay.px_per_m = px_per_m
		_mini_overlay.has_mount = has_mount
		_mini_overlay.mount_pos = mount_pos
		_mini_overlay.has_boat = has_boat
		_mini_overlay.boat_pos = boat_pos
		_mini_overlay.has_event = _has_event
		_mini_overlay.event_pos = _event_world
		_mini_overlay.event_color = _event_color
		_mini_overlay.has_waypoint = _has_waypoint
		_mini_overlay.waypoint_pos = _waypoint_world
		_mini_overlay.pulse_time = _anim_time
		_mini_overlay.queue_redraw()

	if _compass != null:
		_compass.player_pos = p2
		_compass.heading = cam_heading
		_compass.has_mount = has_mount
		_compass.mount_pos = mount_pos
		_compass.has_event = _has_event
		_compass.event_pos = _event_world
		_compass.event_color = _event_color
		_compass.has_waypoint = _has_waypoint
		_compass.waypoint_pos = _waypoint_world
		_compass.queue_redraw()

	if atmosphere != null and _clock_label != null:
		var icon: String = atmosphere.weather_icon() if atmosphere.has_method("weather_icon") else ""
		_clock_label.text = ("%s %s" % [icon, atmosphere.formatted_clock()]) if icon != "" else atmosphere.formatted_clock()
		if atmosphere.has_method("weather_label"):
			_clock_label.tooltip_text = atmosphere.weather_label()
