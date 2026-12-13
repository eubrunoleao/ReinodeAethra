# Tidebone Healing Magic FX - demo. Left/Right (or A/D): previous/next effect. Space: replay. Mouse wheel: zoom.
extends Node3D

const EFFECTS := ["HealPulse_Holy", "Shield_Verdant", "HandCircle_Rose"]

var idx := 0
var current: Node3D
var label: Label
var cam: Camera3D
var dist := 3.4

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.055, 0.07)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.06, 0.06, 0.07)
	floor_mi.material_override = fm
	add_child(floor_mi)
	var fig := Node3D.new()
	fig.set_script(load("res://tidebone/heal_magic_fx/demo/stand_in.gd"))
	add_child(fig)
	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)
	_place_cam()
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 22)
	ui.add_child(label)
	_show(0)

func _place_cam() -> void:
	cam.position = Vector3(0, 1.0 + dist * 0.32, dist)
	cam.look_at(Vector3(0, 0.9, 0))

func _show(i: int) -> void:
	idx = wrapi(i, 0, EFFECTS.size())
	if current:
		current.queue_free()
	var path: String = "res://tidebone/heal_magic_fx/effects/%s.tscn" % EFFECTS[idx]
	current = load(path).instantiate()
	if EFFECTS[idx].begins_with("HandCircle") or EFFECTS[idx].begins_with("Blessing"):
		current.position = Vector3(0.25, 1.0, 0.12)   # hand anchor of the stand-in (attach to your character's hand / staff tip instead)
	if not current.looping:
		current.repeat = true
	add_child(current)
	label.text = "%d / %d   %s   (Left/Right: switch, Space: replay)" % [idx + 1, EFFECTS.size(), EFFECTS[idx]]

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode in [KEY_RIGHT, KEY_D]:
			_show(idx + 1)
		elif ev.keycode in [KEY_LEFT, KEY_A]:
			_show(idx - 1)
		elif ev.keycode == KEY_SPACE and current:
			current.play()
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = max(1.5, dist - 0.3)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = min(10.0, dist + 0.3)
		_place_cam()
