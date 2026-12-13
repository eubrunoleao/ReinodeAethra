extends Node3D
## Pixel Dreamer VFX: spins around local Y (magic circles, runes). Negative = reverse.
@export var speed_deg := 30.0

func _process(delta: float) -> void:
	rotate_object_local(Vector3.UP, deg_to_rad(speed_deg) * delta)
