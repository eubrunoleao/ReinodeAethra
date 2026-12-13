extends Node3D
## Preview stage for the effects: neutral arena, Caster and Target dummies, camera presets with VFXCameraShake.
## play_effect() spawns an effect where it looks right (each effect scene can carry the metadata
## preview_offset, preview_camera, preview_color, preview_from, preview_targets).

const CAMERAS := {
	"duel": [Vector3(7.4, 2.7, 4.6), Vector3(0.0, 1.2, 2.9), 50.0],
	"duel_tall": [Vector3(9.0, 3.6, 5.0), Vector3(0.0, 2.8, 2.6), 52.0],
	"duel_wide": [Vector3(10.5, 4.4, 2.0), Vector3(0.0, 1.0, -0.6), 52.0],
	"close": [Vector3(2.6, 1.8, 3.4), Vector3(0.0, 1.1, 0.2), 50.0],
	"top": [Vector3(0.0, 11.0, 4.5), Vector3(0.0, 0.0, 2.0), 50.0],
}

@export var camera_preset := "duel":
	set(v):
		camera_preset = v if CAMERAS.has(v) else "duel"
		if is_node_ready():
			_apply_camera()

@onready var cam: Camera3D = $Cam
@onready var env: WorldEnvironment = $WorldEnvironment
@onready var extra_target_1: Node3D = get_node_or_null("ExtraTarget1")
@onready var extra_target_2: Node3D = get_node_or_null("ExtraTarget2")
@onready var cast_light: OmniLight3D = get_node_or_null("CastPoint/CastLight")
@onready var cast_quad: MeshInstance3D = get_node_or_null("CastPoint/CastQuad")

var _cast_tween: Tween


func _ready() -> void:
	# Compatibility (web) renders in LDR: glow has to start below 1.0 to catch the effects.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		env.environment.glow_hdr_threshold = 0.72
		env.environment.glow_intensity *= 0.8
	_apply_camera()


func set_camera(preset: String) -> void:
	camera_preset = preset


func get_look_target() -> Vector3:
	var c: Array = CAMERAS.get(camera_preset, CAMERAS["duel"])
	return c[1]


func _apply_camera() -> void:
	var c: Array = CAMERAS.get(camera_preset, CAMERAS["duel"])
	cam.position = c[0]
	cam.fov = c[2]
	cam.look_at(c[1], Vector3.UP)


## Spawn [param scene] at its preview spot. Returns the effect.
func play_effect(scene: PackedScene, use_camera := true) -> VFXEffect:
	var probe := scene.instantiate() as VFXEffect
	var offset: Vector3 = probe.get_meta(&"preview_offset", Vector3.ZERO)
	var preset: String = str(probe.get_meta(&"preview_camera", "duel"))
	var col: Color = probe.get_meta(&"preview_color", Color.WHITE)
	probe.free()
	if use_camera:
		set_camera(preset)
	_flash_cast(col)
	var fx := VFXEffect.spawn(scene, self, Transform3D(Basis(), offset))
	if fx is VFXProjectile and fx.has_meta(&"preview_from"):
		var from: Vector3 = fx.get_meta(&"preview_from")
		(fx as VFXProjectile).launch(offset, from)
	var targets := PackedVector3Array()
	if fx.has_meta(&"preview_targets"):
		targets = fx.get_meta(&"preview_targets")
		fx.set_targets(targets)
	if extra_target_1 != null:
		if targets.size() >= 2:
			extra_target_1.position = Vector3(targets[1].x, 0.0, targets[1].z)
			extra_target_1.visible = true
		else:
			extra_target_1.visible = false
	if extra_target_2 != null:
		if targets.size() >= 3:
			extra_target_2.position = Vector3(targets[2].x, 0.0, targets[2].z)
			extra_target_2.visible = true
		else:
			extra_target_2.visible = false
	return fx


func _flash_cast(col: Color) -> void:
	if _cast_tween != null and _cast_tween.is_valid():
		_cast_tween.kill()
	if cast_light == null or cast_quad == null:
		return
	cast_light.light_color = col
	cast_light.light_energy = 0.0
	cast_light.visible = true
	var qmat := cast_quad.material_override as StandardMaterial3D
	if qmat != null:
		qmat.albedo_color = col
	cast_quad.scale = Vector3.ONE * 0.2
	cast_quad.visible = true
	_cast_tween = create_tween()
	_cast_tween.set_parallel(true)
	_cast_tween.tween_property(cast_light, "light_energy", 3.0, 0.12)
	_cast_tween.tween_property(cast_quad, "scale", Vector3.ONE * 0.8, 0.12)
	_cast_tween.chain().set_parallel(true)
	_cast_tween.tween_property(cast_light, "light_energy", 0.0, 0.18)
	_cast_tween.tween_property(cast_quad, "scale", Vector3.ZERO, 0.18)
	_cast_tween.chain().tween_callback(func() -> void:
		if cast_light != null:
			cast_light.visible = false
		if cast_quad != null:
			cast_quad.visible = false
	)
