extends Node3D
## Bancada de testes do controlador de movimentação.
##
## Instancia o personagem real (modelo + AnimationPlayer UAL), simula as ações
## do InputMap e mede o comportamento físico quadro a quadro. Escreve o
## relatório em res://docs/movement_test_results.txt e encerra.
##
## Execução: iniciar a cena res://tools/test_movement.tscn.

const RESULTS_PATH := "res://docs/movement_test_results.txt"
const CHARACTER := "res://characters/humano/humano_masculino.tscn"
const CONTROLLER := "res://world/player/player_controller.gd"
const ACTIONS := ["move_forward", "move_back", "move_left", "move_right",
	"sprint", "jog", "jump", "blink"]

var player: PlayerController
var spring: SpringArm3D
var anim: AnimationPlayer
var results: Array[String] = []
var failures := 0

# Medições reaproveitadas entre testes.
var sprint_stop_time := 0.0
var sprint_stop_distance := 0.0
var _progress_file: FileAccess

func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	_build_ground()
	_build_ramp()
	player = _spawn_player()
	spring = player.get("_spring") as SpringArm3D
	anim = player.get("_anim") as AnimationPlayer
	await _frames(20)
	await _run_tests()
	_write_results()
	_release_all()
	get_tree().quit()

# --- Montagem ---------------------------------------------------------------

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Chao"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -1.0
	add_child(ground)

func _build_ramp() -> void:
	var ramp := StaticBody3D.new()
	ramp.name = "Rampa"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 1, 30)
	cs.shape = box
	ramp.add_child(cs)
	ramp.position = Vector3(200, 2, 0)
	ramp.rotation_degrees = Vector3(20, 0, 0)
	add_child(ramp)

func _spawn_player() -> PlayerController:
	var node: Node = load(CHARACTER).instantiate()
	node.set_script(load(CONTROLLER))
	var controller := node as PlayerController
	controller.position = Vector3(0, 1.2, 0)
	add_child(controller)
	return controller

# --- Utilidades -------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _press(action: String) -> void:
	Input.action_press(action)

func _release_all() -> void:
	for action in ACTIONS:
		Input.action_release(action)

func _speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()

func _reset_player(at := Vector3(0, 1.2, 0)) -> void:
	_release_all()
	player.velocity = Vector3.ZERO
	player.teleport_to(at)
	player.set("_yaw", 0.0)
	player.set("_pitch", -0.58)
	player.set("_dodge_time", 0.0)
	player.set("_facing_hold", 0.0)
	player.set("_action_lock", 0.0)
	player.set("_locomotion", 0)
	player.set("_locomotion_time", 1.0)
	player.set("_turn_sign", 1.0)
	await _frames(12)
	# O teleporte pode deixar o corpo no ar: espera pousar para que os testes
	# de repouso e de salto meçam o personagem apoiado, não a queda inicial.
	for i in 240:
		if player.is_on_floor():
			break
		await _frames(1)
	await _frames(4)

func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	results.append("%s | %s | %s" % ["PASS" if ok else "FAIL", label, detail])

func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# --- Testes -----------------------------------------------------------------

func _run_tests() -> void:
	_progress_file = FileAccess.open("res://docs/movement_test_progress.txt", FileAccess.WRITE)
	await _stage("idle", _test_idle_stability)
	await _stage("walk", _test_walk_and_drift)
	await _stage("stop", _test_stop)
	await _stage("sprint_stop", _test_sprint_stop)
	await _stage("reversal", _test_reversal)
	await _stage("lateral", _test_lateral)
	await _stage("diagonal", _test_diagonal)
	await _stage("alternation", _test_direction_alternation)
	await _stage("camera", _test_camera_sync)
	await _stage("camera_pitch", _test_camera_pitch_range)
	await _stage("animation", _test_animation_states)
	await _stage("jump", _test_jump)
	await _stage("slope", _test_slope)
	await _stage("frame_rate", _test_frame_rate_independence)

func _stage(stage_name: String, test: Callable) -> void:
	if _progress_file != null:
		_progress_file.store_line(stage_name)
		_progress_file.flush()
	await test.call()

func _test_idle_stability() -> void:
	await _reset_player()
	var start := player.global_position
	var max_dev := 0.0
	for i in 120:
		await _frames(1)
		max_dev = maxf(max_dev, _horizontal_distance(player.global_position, start))
		max_dev = maxf(max_dev, absf(player.global_position.y - start.y))
	_check("Repouso estável (sem microdeslocamento)", max_dev < 0.02,
		"desvio máximo %.4f m" % max_dev)

func _test_walk_and_drift() -> void:
	await _reset_player()
	_press("move_forward")
	await _frames(90)
	var target: float = player.walk_speed
	_check("Velocidade de caminhada converge", absf(_speed() - target) < 0.35,
		"v=%.2f m/s, alvo=%.2f" % [_speed(), target])
	_check("Sem deriva lateral ao andar reto", absf(player.velocity.x) < 0.05,
		"vx=%.3f" % player.velocity.x)
	_release_all()
	await _frames(30)

func _test_stop() -> void:
	await _reset_player()
	_press("move_forward")
	await _frames(60)
	var before := player.global_position
	_release_all()
	var frames := 0
	while _speed() > 0.05 and frames < 120:
		await _frames(1)
		frames += 1
	var distance := _horizontal_distance(player.global_position, before)
	_check("Parada rápida ao soltar", frames <= 20,
		"%d quadros (%.2f s)" % [frames, frames / 60.0])
	_check("Distância de parada curta", distance < 1.2, "%.2f m" % distance)
	var stopped := player.global_position
	await _frames(60)
	_check("Sem deslize residual parado", _horizontal_distance(player.global_position, stopped) < 0.01,
		"%.4f m após 1 s" % _horizontal_distance(player.global_position, stopped))

func _measure_sprint_stop() -> void:
	await _reset_player()
	_press("move_forward")
	_press("sprint")
	await _frames(110)
	var before := player.global_position
	_release_all()
	var frames := 0
	while _speed() > 0.05 and frames < 180:
		await _frames(1)
		frames += 1
	sprint_stop_time = frames / 60.0
	sprint_stop_distance = _horizontal_distance(player.global_position, before)

func _test_sprint_stop() -> void:
	await _measure_sprint_stop()
	_check("Parada rápida após corrida", sprint_stop_time <= 0.36,
		"%.3f s" % sprint_stop_time)
	_check("Distância de parada em corrida", sprint_stop_distance < 2.2,
		"%.2f m" % sprint_stop_distance)

func _test_reversal() -> void:
	await _reset_player()
	_press("move_forward")
	_press("sprint")
	await _frames(100)
	_release_all()
	_press("move_back")
	_press("sprint")
	var frames := 0
	while player.velocity.dot(Vector3(0, 0, -1)) > 0.2 and frames < 60:
		await _frames(1)
		frames += 1
	_check("Reversão de direção imediata", frames <= 12,
		"%d quadros para anular o sentido antigo" % frames)
	_release_all()
	await _frames(20)

func _test_lateral() -> void:
	await _reset_player()
	_press("move_right")
	await _frames(30)
	var previous_yaw := player.rotation.y
	var last_sign := 0.0
	var sign_changes := 0
	var max_step := 0.0
	for i in 90:
		await _frames(1)
		var yaw := player.rotation.y
		var diff := wrapf(yaw - previous_yaw, -PI, PI)
		previous_yaw = yaw
		max_step = maxf(max_step, absf(diff))
		var sign_now := signf(diff) if absf(diff) > 0.0005 else 0.0
		if sign_now != 0.0 and last_sign != 0.0 and sign_now != last_sign:
			sign_changes += 1
		if sign_now != 0.0:
			last_sign = sign_now
	var max_expected: float = float(player.turn_speed) / 60.0 * 1.25
	_check("Lateral sem oscilação de rotação", sign_changes == 0,
		"trocas de sentido=%d, passo máximo=%.3f rad" % [sign_changes, max_step])
	_check("Passo angular limitado", max_step <= max_expected,
		"%.3f <= %.3f rad" % [max_step, max_expected])
	_check("Lateral mantém velocidade", absf(_speed() - float(player.walk_speed)) < 0.4,
		"v=%.2f" % _speed())
	_release_all()
	await _frames(20)

func _test_diagonal() -> void:
	await _reset_player()
	_press("move_forward")
	_press("move_right")
	await _frames(90)
	var target: float = player.walk_speed
	_check("Diagonal normalizada", absf(_speed() - target) < 0.35,
		"v=%.2f, alvo=%.2f (não 1,41x)" % [_speed(), target])
	_release_all()
	await _frames(20)

func _test_direction_alternation() -> void:
	await _reset_player()
	var max_step := 0.0
	var previous_yaw := player.rotation.y
	var invalid := false
	for cycle in 10:
		_press("move_right")
		for i in 9:
			await _frames(1)
			var diff := wrapf(player.rotation.y - previous_yaw, -PI, PI)
			previous_yaw = player.rotation.y
			max_step = maxf(max_step, absf(diff))
			invalid = invalid or is_nan(player.rotation.y) or is_inf(player.rotation.y)
		_release_all()
		_press("move_left")
		for i in 9:
			await _frames(1)
			var diff := wrapf(player.rotation.y - previous_yaw, -PI, PI)
			previous_yaw = player.rotation.y
			max_step = maxf(max_step, absf(diff))
			invalid = invalid or is_nan(player.rotation.y) or is_inf(player.rotation.y)
		_release_all()
	var max_expected: float = float(player.turn_speed) / 60.0 * 1.35
	_check("Alternância esquerda/direita estável", not invalid and max_step <= max_expected,
		"passo máximo=%.3f rad, inválido=%s" % [max_step, str(invalid)])
	await _frames(20)

func _test_camera_sync() -> void:
	await _reset_player()
	_press("move_forward")
	await _frames(20)
	var max_error := 0.0
	for i in 40:
		await _frames(1)
		var expected := player.global_position + Vector3(0, player.camera_height, 0)
		max_error = maxf(max_error, (spring.global_position - expected).length())
	_check("Câmera sincronizada com o corpo", max_error < 0.002,
		"erro máximo %.5f m" % max_error)
	_release_all()
	await _frames(20)

## A câmera precisa alcançar os dois extremos: acima do corpo (olhando para
## baixo) e abaixo dele (olhando para cima). Se o sentido inverter, o jogador
## perde um dos lados.
func _test_camera_pitch_range() -> void:
	await _reset_player()
	var cam := player.get("_cam") as Camera3D
	var down_pitch: float = player.camera_pitch_min
	var up_pitch: float = player.camera_pitch_max
	spring.rotation.x = down_pitch
	await _frames(4)
	_check("Câmera olha para baixo no limite mínimo", cam.global_position.y > spring.global_position.y,
		"cam_y=%.2f spring_y=%.2f pitch=%.2f" % [cam.global_position.y, spring.global_position.y, down_pitch])
	spring.rotation.x = up_pitch
	await _frames(4)
	_check("Câmera olha para cima no limite máximo", cam.global_position.y < spring.global_position.y,
		"cam_y=%.2f spring_y=%.2f pitch=%.2f" % [cam.global_position.y, spring.global_position.y, up_pitch])
	_check("Faixa de câmera cobre olhar para cima de forma útil", up_pitch >= 0.7,
		"pitch máximo=%.2f rad (%.0f°)" % [up_pitch, rad_to_deg(up_pitch)])

func _test_animation_states() -> void:
	await _reset_player()
	_press("move_forward")
	await _frames(45)
	_check("Animação de caminhada", anim.current_animation == "UAL1/Walk",
		"atual=%s" % anim.current_animation)
	_press("sprint")
	await _frames(70)
	_check("Animação de corrida", anim.current_animation == "UAL1/Sprint",
		"atual=%s" % anim.current_animation)
	_release_all()
	await _frames(45)
	_check("Animação de repouso ao parar", anim.current_animation == "UAL1/Idle",
		"atual=%s" % anim.current_animation)

func _test_jump() -> void:
	await _reset_player()
	_press("jump")
	await _frames(2)
	_release_all()
	var vy := player.velocity.y
	_check("Salto preserva o impulso", vy > 2.0, "vy=%.2f m/s" % vy)
	var frames := 0
	while not player.is_on_floor() and frames < 180:
		await _frames(1)
		frames += 1
	_check("Aterrissagem concluída", player.is_on_floor(), "%d quadros no ar" % frames)
	await _frames(20)

func _test_slope() -> void:
	await _reset_player(Vector3(200, 7, 0))
	await _frames(50)
	var settled := player.global_position
	var max_horizontal := 0.0
	var max_vertical := 0.0
	for i in 120:
		await _frames(1)
		max_horizontal = maxf(max_horizontal, _horizontal_distance(player.global_position, settled))
		max_vertical = maxf(max_vertical, absf(player.global_position.y - settled.y))
	_check("Rampa: sem escorregamento parado", max_horizontal < 0.05,
		"deriva horizontal máxima %.3f m" % max_horizontal)
	_check("Rampa: altura estável", max_vertical < 0.03,
		"variação vertical máxima %.3f m" % max_vertical)
	await _reset_player()

func _test_frame_rate_independence() -> void:
	var distance_60 := sprint_stop_distance
	var time_60 := sprint_stop_time
	Engine.physics_ticks_per_second = 120
	await _frames(20)
	await _reset_player()
	_press("move_forward")
	_press("sprint")
	await _frames(220)
	var before := player.global_position
	_release_all()
	var frames := 0
	while _speed() > 0.05 and frames < 360:
		await _frames(1)
		frames += 1
	var time_120 := frames / 120.0
	var distance_120 := _horizontal_distance(player.global_position, before)
	_check("Parada independente da taxa de física (tempo)",
		absf(time_120 - time_60) < maxf(0.06, time_60 * 0.25),
		"60 Hz=%.3f s, 120 Hz=%.3f s" % [time_60, time_120])
	_check("Parada independente da taxa de física (distância)",
		absf(distance_120 - distance_60) < maxf(0.30, distance_60 * 0.20),
		"60 Hz=%.2f m, 120 Hz=%.2f m" % [distance_60, distance_120])
	Engine.physics_ticks_per_second = 60

# --- Relatório --------------------------------------------------------------

func _write_results() -> void:
	var text := "Testes de movimentação do Reino de Aethra\n"
	text += "Godot %s | física %d Hz\n" % [
		Engine.get_version_info().get("string", "?"),
		Engine.physics_ticks_per_second]
	text += "Falhas: %d de %d\n\n" % [failures, results.size()]
	for line in results:
		text += line + "\n"
	var file := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Não foi possível escrever %s" % RESULTS_PATH)
		return
	file.store_string(text)
	file.close()
	print("MOVEMENT_TEST_DONE falhas=%d total=%d" % [failures, results.size()])
