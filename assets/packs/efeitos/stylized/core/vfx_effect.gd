@tool
class_name VFXEffect
extends Node3D
## Root of every Stylized Combat VFX effect.
##
## Plays, stops and times all of its layers: VFXParticles, VFXLight, VFXTrail, VFXLightning,
## nested VFXEffect scenes, and any child that has vfx_play() / vfx_stop() / vfx_duration() /
## vfx_tail(). Drop an effect scene in your level, or spawn one from code:
## [codeblock]
## VFXEffect.spawn_at(preload("res://addons/stylized_vfx/effects/fire/fireball_impact.tscn"), self, hit_pos)
## [/codeblock]

## Emitted when a one-shot effect is over (or a stopped looping effect has faded out).
signal finished
## Emitted at the "hit" moment of the effect (shake_delay), when shake_strength > 0.
signal impact(strength: float)

## Play as soon as the effect enters the scene tree (not in the editor).
@export var autoplay := true
## Looping effects (magic circle, poison cloud, tornado) keep going until stop() is called.
@export var looping := false
## Free the node once finished. spawn() turns this on.
@export var auto_free := false
## Plays the whole effect faster (> 1) or slower (< 1).
@export_range(0.05, 4.0, 0.01) var speed_scale := 1.0
## Multiplies the energy of the effect lights and the camera shake.
@export_range(0.0, 4.0, 0.01) var intensity := 1.0
## Fraction of the authored particle count used from the next play() (lower it on weak
## hardware or for small hits). Single-mesh layers (amount <= 4) always stay whole.
@export_range(0.0, 1.0, 0.01) var quality := 1.0
## Start delay when this effect is nested inside another effect.
@export_range(0.0, 10.0, 0.01, "suffix:s") var delay := 0.0

@export_group("Impact")
## Camera shake sent to every VFXCameraShake (0 = none).
@export_range(0.0, 2.0, 0.01) var shake_strength := 0.0
## Time of the hit moment: impact signal and camera shake.
@export_range(0.0, 10.0, 0.01, "suffix:s") var shake_delay := 0.0
@export_group("")

@export_tool_button("Play", "Play") var _editor_play := play
@export_tool_button("Stop", "Stop") var _editor_stop := stop

var _run := 0
var _playing := false
var _impact_pending := false


## Instance an effect scene under [param parent] at the global transform [param at] and play it.
## The node frees itself when done.
static func spawn(scene: PackedScene, parent: Node, at := Transform3D.IDENTITY) -> VFXEffect:
	var fx := scene.instantiate() as VFXEffect
	if fx == null:
		push_error("VFXEffect.spawn: %s has no VFXEffect root" % scene.resource_path)
		return null
	fx.auto_free = true
	if parent is Node3D and (parent as Node3D).is_inside_tree():
		fx.transform = (parent as Node3D).global_transform.affine_inverse() * at
	else:
		fx.transform = at
	parent.add_child(fx)
	if not fx.is_inside_tree():
		fx.autoplay = true  # plays from _ready() once the parent enters the tree
	elif not fx._playing:
		fx.play()
	return fx


## Spawn at a global position. [param forward] turns the effect so its -Z axis points that way
## (slashes, cones); leave it at zero to keep the effect upright.
static func spawn_at(scene: PackedScene, parent: Node, position: Vector3, forward := Vector3.ZERO) -> VFXEffect:
	var basis := Basis()
	var f := Vector3(forward.x, 0.0, forward.z)
	if f.length_squared() > 1e-6:
		basis = Basis.looking_at(f.normalized(), Vector3.UP)
	return spawn(scene, parent, Transform3D(basis, position))


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# an effect nested in another effect is one of its layers: the outer effect plays it
	if autoplay and not _inside_effect():
		play()


func is_playing() -> bool:
	return _playing


## Start (or restart) every layer from the beginning.
func play() -> void:
	_run += 1
	var run := _run
	_playing = true
	_impact_pending = shake_strength > 0.0
	for layer in get_layers():
		layer.vfx_play(self)
	if _impact_pending:
		_after(shake_delay, _on_impact.bind(run))
	if not looping:
		_after(_raw_duration(), _on_done.bind(run))


## Stop emitting. Live particles fade out naturally, then finished is emitted.
func stop() -> void:
	if not _playing:
		return
	_run += 1
	var run := _run
	var tail := _own_tail()
	for layer in get_layers():
		layer.vfx_stop()
		tail = maxf(tail, layer.vfx_tail())
	_after(tail, _on_done.bind(run))


## Length of one play in seconds (INF for looping effects).
func get_duration() -> float:
	if looping:
		return INF
	return _raw_duration() / maxf(speed_scale, 0.001)


## Hand target points (world space) to layers that use them, e.g. chain lightning.
func set_targets(points: PackedVector3Array) -> void:
	for layer in get_layers():
		if layer.has_method("vfx_set_targets"):
			layer.vfx_set_targets(points)
	# more targets can mean a longer chain: time the end again from the new length
	if _playing and not looping:
		_run += 1
		var run := _run
		if _impact_pending:
			_after(shake_delay, _on_impact.bind(run))
		_after(_raw_duration(), _on_done.bind(run))


## Every direct layer of this effect (nested effects count as one layer).
func get_layers() -> Array[Node]:
	var out: Array[Node] = []
	_collect(self, out)
	return out


# --- nested effect protocol (an effect inside another effect is one of its layers) ---

func vfx_play(parent_fx: VFXEffect) -> void:
	speed_scale = parent_fx.speed_scale
	intensity = parent_fx.intensity
	quality = parent_fx.quality
	_run += 1
	var run := _run
	_after(delay, func() -> void:
		if run == _run:
			play())


func vfx_stop() -> void:
	_run += 1
	stop()


func vfx_duration() -> float:
	return INF if looping else delay + _raw_duration()


func vfx_tail() -> float:
	var tail := _own_tail()
	for layer in get_layers():
		tail = maxf(tail, layer.vfx_tail())
	return tail


# --- internals ---

# fade-out time of the effect's own visuals (subclasses), on top of its layers
func _own_tail() -> float:
	return 0.0


func _inside_effect() -> bool:
	var p := get_parent()
	while p != null:
		if p is VFXEffect:
			return true
		p = p.get_parent()
	return false


func _raw_duration() -> float:
	var d := shake_delay if shake_strength > 0.0 else 0.0
	for layer in get_layers():
		d = maxf(d, layer.vfx_duration())
	return d


func _collect(node: Node, out: Array[Node]) -> void:
	for c in node.get_children():
		if c.has_method("vfx_play"):
			out.append(c)
		if not c is VFXEffect:
			_collect(c, out)


func _after(seconds: float, callback: Callable) -> void:
	if not is_inside_tree():
		return
	if seconds <= 0.0:
		callback.call()
		return
	get_tree().create_timer(seconds / maxf(speed_scale, 0.001), false).timeout.connect(callback)


func _on_impact(run: int) -> void:
	if run != _run:
		return
	_impact_pending = false
	impact.emit(shake_strength * intensity)
	get_tree().call_group(&"vfx_shake_receivers", &"add_shake", shake_strength * intensity, global_position)


func _on_done(run: int) -> void:
	if run != _run:
		return
	_playing = false
	finished.emit()
	if auto_free and (not Engine.is_editor_hint() or (owner == null and get_tree().edited_scene_root != self)):
		queue_free()
