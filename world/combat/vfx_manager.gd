class_name VFXManager
extends Node
## Orquestra os efeitos visuais do combate usando as cenas já presentes em
## res://assets/packs/efeitos (slash, impacto, projétil, runa, aura, cura,
## escudo, dash, nova e choque de solo nas variantes elemental).
##
## Qualidade: lê o preset gráfico de Settings e o multiplicador global de
## partículas (Graphics.particle_scale via Settings.particles). Não altera os
## efeitos originais: instancia a cena, reduz partículas/luz e devolve ao pool
## de descarte em `_process`.
##
## Pool: as cenas (PackedScene) ficam em cache. As instâncias ativas têm um
## teto por qualidade; a mais antiga é liberada quando o teto estoura, evitando
## acúmulo de partículas na cena.

signal effect_spawned(kind: String, element: String, node: Node3D)

const BASE := "res://assets/packs/efeitos/stylized/effects_glow/"
const EXTRA := "res://assets/packs/efeitos/"

## kind -> elemento oficial -> cena.
const LIBRARY := {
	"slash": {
		"fogo": BASE + "slash/slash_arc_fire.tscn",
		"agua": BASE + "slash/slash_arc_ice.tscn",
		"vento": BASE + "slash/slash_arc_shock.tscn",
		"terra": BASE + "slash/slash_arc_poison.tscn",
		"sombrio": BASE + "slash/slash_arc_void.tscn",
		"luz": BASE + "slash/slash_arc_shock.tscn",
	},
	"impact": {
		"fogo": BASE + "impact/hit_spark_fire.tscn",
		"agua": BASE + "impact/hit_spark_ice.tscn",
		"vento": BASE + "impact/hit_spark_shock.tscn",
		"terra": BASE + "impact/hit_spark_poison.tscn",
		"sombrio": BASE + "impact/hit_spark_void.tscn",
		"luz": EXTRA + "healing/effects/HealPulse_Holy.tscn",
	},
	"projectile": {
		"fogo": BASE + "projectile/orb_fire.tscn",
		"agua": BASE + "projectile/orb_ice.tscn",
		"vento": BASE + "projectile/orb_shock.tscn",
		"terra": BASE + "projectile/orb_poison.tscn",
		"sombrio": BASE + "projectile/orb_void.tscn",
		"luz": EXTRA + "arcane/effects/Energy_Orb.tscn",
	},
	"rune": {
		"fogo": BASE + "ground/rune_circle_fire.tscn",
		"agua": BASE + "ground/rune_circle_ice.tscn",
		"vento": BASE + "ground/rune_circle_shock.tscn",
		"terra": BASE + "ground/rune_circle_poison.tscn",
		"sombrio": BASE + "ground/rune_circle_void.tscn",
		"luz": EXTRA + "arcane/effects/Magic_Circle.tscn",
	},
	"nova": {
		"fogo": BASE + "impact/burst_nova_fire.tscn",
		"agua": BASE + "impact/burst_nova_ice.tscn",
		"vento": BASE + "impact/burst_nova_shock.tscn",
		"terra": BASE + "impact/burst_nova_poison.tscn",
		"sombrio": BASE + "impact/burst_nova_void.tscn",
		"luz": EXTRA + "buff_shield/effects/LevelUp_Gold.tscn",
	},
	"aura": {
		"fogo": BASE + "buff/aura_buff_fire.tscn",
		"agua": BASE + "buff/aura_buff_ice.tscn",
		"vento": BASE + "buff/aura_buff_shock.tscn",
		"terra": BASE + "buff/aura_buff_poison.tscn",
		"sombrio": BASE + "buff/aura_buff_void.tscn",
		"luz": EXTRA + "buff_shield/effects/LevelUp_Gold.tscn",
	},
	"heal": {
		"fogo": BASE + "heal/heal_pulse_fire.tscn",
		"agua": BASE + "heal/heal_pulse_ice.tscn",
		"vento": BASE + "heal/heal_pulse_shock.tscn",
		"terra": BASE + "heal/heal_pulse_poison.tscn",
		"sombrio": BASE + "heal/heal_pulse_void.tscn",
		"luz": EXTRA + "healing/effects/HealPulse_Holy.tscn",
	},
	"shield": {
		"fogo": BASE + "shield/shield_bubble_fire.tscn",
		"agua": BASE + "shield/shield_bubble_ice.tscn",
		"vento": BASE + "shield/shield_bubble_shock.tscn",
		"terra": BASE + "shield/shield_bubble_poison.tscn",
		"sombrio": BASE + "shield/shield_bubble_void.tscn",
		"luz": EXTRA + "buff_shield/effects/ShieldBubble_Azure.tscn",
	},
	"dash": {
		"fogo": BASE + "motion/dash_burst_fire.tscn",
		"agua": BASE + "motion/dash_burst_ice.tscn",
		"vento": BASE + "motion/dash_burst_shock.tscn",
		"terra": BASE + "motion/dash_burst_poison.tscn",
		"sombrio": BASE + "motion/dash_burst_void.tscn",
		"luz": BASE + "motion/dash_burst_shock.tscn",
	},
	"ground": {
		"fogo": BASE + "impact/ground_shock_fire.tscn",
		"agua": BASE + "impact/ground_shock_ice.tscn",
		"vento": BASE + "impact/ground_shock_shock.tscn",
		"terra": BASE + "impact/ground_shock_poison.tscn",
		"sombrio": BASE + "impact/ground_shock_void.tscn",
		"luz": EXTRA + "buff_shield/effects/LevelUp_Gold.tscn",
	},
}

const QUALITY_PARTICLE := {"minimo": 0.35, "baixo": 0.55, "medio": 0.80, "alto": 1.0, "ultra": 1.25}
const QUALITY_MAX_EFFECTS := {"minimo": 4, "baixo": 8, "medio": 14, "alto": 22, "ultra": 32}
const QUALITY_LIGHT := {"minimo": 0.0, "baixo": 0.3, "medio": 0.7, "alto": 1.0, "ultra": 1.3}

var world: Node3D
var _active: Array = []
var _scene_cache: Dictionary = {}

func setup(p_world: Node3D) -> void:
	world = p_world
	add_to_group("vfx_manager")

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var kept: Array = []
	for entry in _active:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		if int(entry["expires"]) <= now:
			node.queue_free()
		else:
			kept.append(entry)
	_active = kept

## Reproduz um efeito. Retorna o nó instanciado ou null.
func play(kind: String, element: String, at: Vector3, direction := Vector3.FORWARD,
		parent: Node3D = null, effect_scale := 1.0, lifetime := -1.0) -> Node3D:
	var path := resolve_path(kind, element)
	if path == "":
		return null
	var scene: PackedScene = _scene(path)
	if scene == null:
		return null
	var node := scene.instantiate()
	if not (node is Node3D):
		node.queue_free()
		return null
	var host: Node3D = parent
	if host == null:
		host = world
	if host == null:
		host = get_parent() as Node3D
	if host == null:
		node.queue_free()
		return null
	host.add_child(node)
	var effect := node as Node3D
	effect.global_position = at
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() > 0.001:
		effect.rotation.y = atan2(flat.x, flat.z)
	effect.scale = Vector3.ONE * maxf(effect_scale, 0.05)
	_apply_quality(effect)
	var life := lifetime if lifetime > 0.0 else _estimate_lifetime(effect)
	_active.append({"node": effect, "expires": Time.get_ticks_msec() + int(life * 1000.0), "kind": kind})
	_trim()
	effect_spawned.emit(kind, element, effect)
	return effect

func resolve_path(kind: String, element: String) -> String:
	var group: Dictionary = LIBRARY.get(kind, {})
	var official := element
	if not group.has(official):
		official = DamageSystem.element_group(element)
	return str(group.get(official, ""))

func active_count() -> int:
	return _active.size()

func max_effects() -> int:
	return int(QUALITY_MAX_EFFECTS.get(_quality(), 14))

func _scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path]
	if not ResourceLoader.exists(path):
		_scene_cache[path] = null
		return null
	var scene := load(path) as PackedScene
	_scene_cache[path] = scene
	return scene

func _quality() -> String:
	var preset := str(Settings.quality_preset)
	return preset if QUALITY_PARTICLE.has(preset) else "alto"

func _particle_factor() -> float:
	var base := float(QUALITY_PARTICLE.get(_quality(), 1.0))
	return base * clampf(Settings.particles, 0.1, 2.0)

func _light_factor() -> float:
	return float(QUALITY_LIGHT.get(_quality(), 1.0))

func _apply_quality(root: Node) -> void:
	var particle_factor := _particle_factor()
	var light_factor := _light_factor()
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GPUParticles3D:
			var particles := node as GPUParticles3D
			particles.amount = maxi(1, int(round(particles.amount * particle_factor)))
			particles.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
		elif node is CPUParticles3D:
			var cpu := node as CPUParticles3D
			cpu.amount = maxi(1, int(round(cpu.amount * particle_factor)))
		elif node is Light3D:
			var light := node as Light3D
			light.light_energy *= light_factor
			light.visible = light_factor > 0.0
		for child in node.get_children():
			stack.append(child)

func _estimate_lifetime(root: Node) -> float:
	var lifetime := 0.8
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GPUParticles3D:
			var particles := node as GPUParticles3D
			lifetime = maxf(lifetime, particles.lifetime + 0.3)
		elif node is AnimationPlayer:
			var anim := node as AnimationPlayer
			if anim.current_animation != "":
				lifetime = maxf(lifetime, anim.current_animation_length)
		for child in node.get_children():
			stack.append(child)
	return minf(lifetime, 4.0)

## Libera o efeito mais antigo quando o teto da qualidade é atingido.
func _trim() -> void:
	var limit := max_effects()
	while _active.size() > limit:
		var oldest: Dictionary = _active.pop_front()
		var node: Node3D = oldest["node"]
		if is_instance_valid(node):
			node.queue_free()
