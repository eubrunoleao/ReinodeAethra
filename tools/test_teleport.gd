extends Node3D
## Testes do teletransporte pelo mapa.
##
## Cobre:
## - conversão viewport -> mundo e volta (com zoom e pan), incluindo clamps;
## - destino acima do terreno / da água (TeleportTarget);
## - sinal teleport_requested do overlay;
## - teclas: mapa em P, pesca fora de P;
## - corpo real: teleporta 2,5 m acima do chão e aterrissa na superfície.
##
## Escreve res://docs/teleport_test_results.txt.
## Execução: iniciar a cena res://tools/test_teleport.tscn.

const OUT := "res://docs/teleport_test_results.txt"
const OVERLAY := preload("res://world/ui/world_map_overlay.gd")

var lines: Array[String] = []
var failures := 0
var checks := 0

class StubMap:
	var ground := 0.0
	var water := -INF
	func get_height(_x: float, _y: float) -> float:
		return ground
	func get_water_level(_x: float, _y: float) -> float:
		return water

func _ready() -> void:
	_test_destination()
	_test_overlay_coordinates()
	_test_overlay_signal()
	_test_input_bindings()
	await _test_body_landing()
	_write_results()
	get_tree().quit()

func _test_destination() -> void:
	var map := StubMap.new()
	map.ground = 10.0
	map.water = -INF
	var land := TeleportTarget.compute(map, Vector2(100, 200))
	_check("Destino em terra", land.is_equal_approx(Vector3(100, 12.5, 200)), str(land))
	map.ground = -5.0
	map.water = 0.0
	var water := TeleportTarget.compute(map, Vector2(3, 4))
	_check("Destino sobre água", water.is_equal_approx(Vector3(3, 2.5, 4)), str(water))
	map.ground = 2.0
	map.water = 1.0
	var dry := TeleportTarget.compute(map, Vector2(0, 0))
	_check("Destino usa o maior entre terreno e água", is_equal_approx(dry.y, 4.5), str(dry))
	var zero := TeleportTarget.compute(map, Vector2(0, 0), 0.0)
	_check("Folga configurável", is_equal_approx(zero.y, 2.0), str(zero))

func _test_overlay_coordinates() -> void:
	var overlay := OVERLAY.new()
	overlay.set("_origin", Vector2(-4000, -3000))
	overlay.set("_extent", Vector2(8000, 6000))
	overlay.set("_zoom", 2.3)
	overlay.set("_pan", Vector2(-120.5, 40.0))
	var base: Vector2 = overlay.call("_base_size")
	var csz := base * 2.3
	var pan: Vector2 = overlay.get("_pan")
	var samples := [pan + csz * 0.2, pan + csz * 0.5, pan + csz * 0.83]
	for point in samples:
		var p: Vector2 = point
		var world_pos: Vector2 = overlay.call("_local_vp_to_world", p)
		var norm: Vector2 = overlay.call("_world_to_norm", world_pos)
		var expected := ((p - pan) / csz).clamp(Vector2.ZERO, Vector2.ONE)
		_check("Conversão mapa ida/volta", norm.distance_to(expected) < 0.0001,
			"ponto=%s norm=%s esperado=%s" % [str(p), str(norm), str(expected)])
	var low: Vector2 = overlay.call("_world_to_norm", overlay.call("_local_vp_to_world", Vector2(-99999, -99999)))
	var high: Vector2 = overlay.call("_world_to_norm", overlay.call("_local_vp_to_world", Vector2(99999, 99999)))
	_check("Limite inferior do mapa", low.is_equal_approx(Vector2.ZERO), str(low))
	_check("Limite superior do mapa", high.is_equal_approx(Vector2.ONE), str(high))
	overlay.free()

func _test_overlay_signal() -> void:
	var overlay := OVERLAY.new()
	overlay.set("_origin", Vector2.ZERO)
	overlay.set("_extent", Vector2(1000, 1000))
	var received: Array[Vector2] = []
	overlay.connect("teleport_requested", func(pos: Vector2) -> void: received.append(pos))
	var world_pos: Vector2 = overlay.call("request_teleport_at", Vector2(390, 273))
	_check("Overlay emite o destino", received.size() == 1 and received[0] == world_pos,
		"recebido=%s retorno=%s" % [str(received), str(world_pos)])
	var expected := Vector2(500, 500)
	_check("Destino do centro do mapa", world_pos.distance_to(expected) < 0.5,
		"%s ~ %s" % [str(world_pos), str(expected)])
	overlay.free()

func _test_input_bindings() -> void:
	_check("Mapa na tecla P", Settings.key_for(&"map") == KEY_P,
		"tecla=%d" % Settings.key_for(&"map"))
	_check("Pesca não usa P", Settings.key_for(&"fish") != KEY_P,
		"pesca=%d" % Settings.key_for(&"fish"))

func _test_body_landing() -> void:
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	ground_shape.shape = box
	ground.add_child(ground_shape)
	ground.position.y = -1.0
	add_child(ground)
	var body := CharacterBody3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	var body_shape := CollisionShape3D.new()
	body_shape.shape = capsule
	body_shape.position = Vector3(0, 0.9, 0)
	body.add_child(body_shape)
	body.set_script(load("res://world/player/player_controller.gd"))
	var player := body as PlayerController
	player.position = Vector3(0, 1.0, 0)
	add_child(player)
	await _frames(20)
	var map := StubMap.new()
	map.ground = 0.0
	var destination := TeleportTarget.compute(map, Vector2(20, 20))
	player.teleport_to(destination)
	var spring := player.get("_spring") as SpringArm3D
	var camera_ok := spring != null \
		and spring.global_position.distance_to(player.global_position + Vector3(0, 1.6, 0)) < 0.002
	var spring_text := "null"
	if spring != null:
		spring_text = str(spring.global_position)
	_check("Câmera acompanha o teleporte", camera_ok,
		"spring=%s player=%s" % [spring_text, str(player.global_position)])
	await _frames(120)
	var flat := Vector2(player.global_position.x, player.global_position.z)
	_check("Aterrissa após o teletransporte", player.is_on_floor(),
		"chao=%s y=%.3f" % [str(player.is_on_floor()), player.global_position.y])
	_check("Altura final no terreno", absf(player.global_position.y) < 0.06,
		"y=%.4f" % player.global_position.y)
	_check("Posição horizontal preservada", flat.distance_to(Vector2(20, 20)) < 0.15,
		"%s" % str(flat))

# --- Utilidades -------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _check(label: String, ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	lines.append("%s | %s | %s" % ["PASS" if ok else "FAIL", label, detail])

func _write_results() -> void:
	var text := "Testes de teletransporte\n"
	text += "Resumo: %d verificacoes, %d falhas\n\n" % [checks, failures]
	text += "\n".join(lines)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
	print("TELEPORT_TEST_DONE falhas=%d verificacoes=%d" % [failures, checks])
