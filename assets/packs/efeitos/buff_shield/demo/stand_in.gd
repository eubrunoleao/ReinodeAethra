# Tidebone VFX demo - simple 1.7 m stand-in figure built from primitives (no external assets).
# Faces +Z (Godot MODEL_FRONT), feet at y = 0.
extends Node3D

@export var tint := Color(0.36, 0.36, 0.4)

func _part(mesh: PrimitiveMesh, pos: Vector3, rot_deg := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.7
	mi.material_override = m
	add_child(mi)

func _cap(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

func _ready() -> void:
	var head := SphereMesh.new()
	head.radius = 0.11
	head.height = 0.24
	_part(head, Vector3(0, 1.58, 0))
	_part(_cap(0.05, 0.14), Vector3(0, 1.44, 0))
	_part(_cap(0.15, 0.52), Vector3(0, 1.2, 0))
	_part(_cap(0.14, 0.3), Vector3(0, 0.95, 0), Vector3(0, 0, 90))
	for sx in [-1.0, 1.0]:
		_part(_cap(0.05, 0.32), Vector3(0.21 * sx, 1.21, 0), Vector3(0, 0, 12 * sx))
		_part(_cap(0.045, 0.3), Vector3(0.25 * sx, 0.93, 0.02), Vector3(-8, 0, 4 * sx))
		_part(_cap(0.075, 0.46), Vector3(0.09 * sx, 0.68, 0))
		_part(_cap(0.06, 0.44), Vector3(0.095 * sx, 0.26, 0))
		var foot := BoxMesh.new()
		foot.size = Vector3(0.09, 0.06, 0.22)
		_part(foot, Vector3(0.095 * sx, 0.03, 0.04))
