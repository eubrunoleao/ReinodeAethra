# Tidebone VFX - effect root (Godot 4.3+).
# Plays all child GPUParticles3D, honours per-emitter start delays (metadata "tb_delay")
# and can free itself when a one-shot effect is done.
#
#   var fx = preload("res://tidebone/heal_magic_fx/effects/HealPulse_Holy.tscn").instantiate()
#   character.add_child(fx)          # plays on ready (autoplay), frees itself after one-shots (free_when_done)
#   fx.play() / fx.stop()            # restart or stop emitting
extends Node3D

signal finished

## Start emitting when the node enters the tree.
@export var autoplay := true
## One-shot effects: free the node after the last particle has died.
@export var free_when_done := false
## One-shot effects: replay forever (used by the demo scene).
@export var repeat := false
## Pause between repeats in seconds.
@export var repeat_gap := 0.6
## Effect length in seconds (set by the generator; loops ignore it).
@export var duration := 1.0
## True for looping auras; false for one-shots (cast, hit, burst).
@export var looping := true

var _gen := 0

func _ready() -> void:
	if autoplay:
		play()

func _emitters() -> Array:
	var out := []
	for c in get_children():
		if c is GPUParticles3D:
			out.append(c)
	return out

func play() -> void:
	_gen += 1
	var my_gen := _gen
	var longest := 0.0
	for p in _emitters():
		var d: float = p.get_meta("tb_delay", 0.0)
		longest = max(longest, d + p.lifetime)
		p.emitting = false
		if d <= 0.0:
			p.restart()
		else:
			_start_later(p, d, my_gen)
	if not looping:
		await get_tree().create_timer(max(longest, duration) + 0.05, false).timeout
		if my_gen != _gen or not is_inside_tree():
			return
		finished.emit()
		if free_when_done:
			queue_free()
		elif repeat:
			await get_tree().create_timer(repeat_gap, false).timeout
			if my_gen == _gen and is_inside_tree():
				play()

func _start_later(p: GPUParticles3D, d: float, my_gen: int) -> void:
	await get_tree().create_timer(d, false).timeout
	if my_gen == _gen and is_instance_valid(p) and p.is_inside_tree():
		p.restart()

func stop() -> void:
	_gen += 1
	for p in _emitters():
		p.emitting = false
