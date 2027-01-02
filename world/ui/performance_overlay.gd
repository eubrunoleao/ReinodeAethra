extends CanvasLayer
## Painel de diagnóstico opcional (tecla F3): FPS, tempo de frame, CPU, física,
## memória, draw calls, estabilidade e um gráfico dos últimos frames.
##
## Só aparece quando o jogador ativa "Mostrar diagnóstico" nas configurações.

const REFRESH := 0.25

var _panel: PanelContainer
var _label: Label
var _graph: Graph
var _enabled := false
var _timer := 0.0
var _frame_times: Array[float] = []

## Minigráfico de tempo de frame (ms) com linha de referência de 60 FPS.
class Graph:
	extends Control

	const MAX_SAMPLES := 90

	var values: Array[float] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 46)

	func push(value: float) -> void:
		values.append(value)
		if values.size() > MAX_SAMPLES:
			values.pop_front()
		queue_redraw()

	func _draw() -> void:
		if values.size() < 2:
			return
		var peak := 1.0
		for value in values:
			peak = maxf(peak, value)
		var points := PackedVector2Array()
		for i in values.size():
			var x := size.x * float(i) / float(values.size() - 1)
			var y := size.y - 2.0 - clampf(values[i] / peak, 0.0, 1.0) * (size.y - 4.0)
			points.append(Vector2(x, y))
		var target_y := size.y - 2.0 - clampf((1000.0 / 60.0) / peak, 0.0, 1.0) * (size.y - 4.0)
		draw_line(Vector2(0, target_y), Vector2(size.x, target_y), Color(0.83, 0.72, 0.45, 0.45), 1.0)
		draw_polyline(points, Color(0.52, 0.72, 1.0), 1.5)

func _ready() -> void:
	layer = 90
	_build_ui()
	Settings.graphics_changed.connect(_on_settings_changed)
	_on_settings_changed()

func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -364.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.offset_bottom = 282.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.045, 0.08, 0.82)
	style.border_color = Color(0.55, 0.45, 0.25, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)

	_graph = Graph.new()
	box.add_child(_graph)
	_panel = panel

func _on_settings_changed() -> void:
	_enabled = Settings.show_performance
	_panel.visible = _enabled
	_timer = 0.0

func _process(delta: float) -> void:
	if not _enabled:
		return
	_frame_times.append(delta)
	if _frame_times.size() > 120:
		_frame_times.pop_front()
	_graph.push(delta * 1000.0)
	_timer += delta
	if _timer < REFRESH:
		return
	_timer = 0.0
	_update_text()

func _update_text() -> void:
	var s := Graphics.stats()
	var cull: Dictionary = s.get("culling", {})
	var lods: Array = cull.get("lods", [0, 0, 0, 0])
	var occ_tag := "ON" if bool(s.get("occlusion_on", true)) else "OFF"
	var tris_k := float(s.get("primitives", 0)) / 1000.0
	_label.text = "AETHRA · DIAGNÓSTICO\n" \
		+ "FPS %d  ·  frame %.1f ms\n" % [int(s["fps"]), float(s["frame_ms"])] \
		+ "CPU %.1f ms  ·  Física %.1f ms\n" % [float(s["process_ms"]), float(s["physics_ms"])] \
		+ "VRAM %.0f MB  ·  RAM %.0f MB\n" % [float(s["video_mem_mb"]), float(s["memory_mb"])] \
		+ "Draw calls %d  ·  Tris %.0fk  ·  Obj %d\n" % [int(s["draw_calls"]), tris_k, int(s["objects"])] \
		+ "Frustum: %d/%d chunks  ·  Oclusores: %d (%s)\n" % [
			int(cull.get("frustum_visible", 0)), int(cull.get("total", 0)),
			int(s.get("total_occluders", 0)), occ_tag] \
		+ "LOD [0:%d 1:%d 2:%d 3:%d]  ·  MeshLOD %.1f\n" % [
			int(lods[0]), int(lods[1]), int(lods[2]), int(lods[3]), float(s.get("mesh_lod_threshold", 1.0))] \
		+ "Escala 3D %.0f%%  ·  Estabilidade %s" % [float(s["render_scale"]) * 100.0, _stability()]

## Instabilidade = picos de frame muito acima da média.
func _stability() -> String:
	if _frame_times.size() < 20:
		return "medindo…"
	var total := 0.0
	for t in _frame_times:
		total += t
	var average := total / _frame_times.size()
	var peak := 0.0
	for t in _frame_times:
		peak = maxf(peak, t)
	if peak > average * 2.2:
		return "instável"
	if peak > average * 1.5:
		return "oscilando"
	return "estável"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("performance"):
		Settings.set_show_performance(not Settings.show_performance)
		get_viewport().set_input_as_handled()
