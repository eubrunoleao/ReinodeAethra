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

const TIDE := "res://tidebone/effects/"
const ARCANE := "res://addons/pd_arcane_vfx/effects/"

## kind -> elemento oficial -> cena. Todas as cenas são Node3D e autocontidas.
const LIBRARY := {
	"slash": {
		"luz": ARCANE + "Arcane_Sparkles.tscn",
		"fogo": TIDE + "AttackUp_Ember.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": TIDE + "Shield_Verdant.tscn",
		"sombrio": TIDE + "HandCircle_Rose.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
	"impact": {
		"luz": TIDE + "HealPulse_Holy.tscn",
		"fogo": TIDE + "AttackUp_Ember.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": TIDE + "Shield_Verdant.tscn",
		"sombrio": TIDE + "HandCircle_Rose.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
	"projectile": {
		"luz": ARCANE + "Energy_Orb.tscn",
		"fogo": ARCANE + "Energy_Orb.tscn",
		"vento": ARCANE + "Energy_Orb.tscn",
		"terra": ARCANE + "Energy_Orb.tscn",
		"sombrio": ARCANE + "Energy_Orb.tscn",
		"agua": ARCANE + "Energy_Orb.tscn",
	},
	"rune": {
		"luz": ARCANE + "Magic_Circle.tscn",
		"fogo": ARCANE + "Magic_Circle.tscn",
		"vento": ARCANE + "Magic_Circle.tscn",
		"terra": ARCANE + "Magic_Circle.tscn",
		"sombrio": ARCANE + "Magic_Circle.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
	"nova": {
		"luz": TIDE + "LevelUp_Gold.tscn",
		"fogo": TIDE + "AttackUp_Ember.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": TIDE + "Shield_Verdant.tscn",
		"sombrio": TIDE + "HandCircle_Rose.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
	"aura": {
		"luz": TIDE + "LevelUp_Gold.tscn",
		"fogo": TIDE + "AttackUp_Ember.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": TIDE + "Shield_Verdant.tscn",
		"sombrio": TIDE + "HandCircle_Rose.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
	"heal": {
		"luz": TIDE + "HealPulse_Holy.tscn",
		"fogo": TIDE + "HealPulse_Holy.tscn",
		"vento": TIDE + "HealPulse_Holy.tscn",
		"terra": TIDE + "HealPulse_Holy.tscn",
		"sombrio": TIDE + "HealPulse_Holy.tscn",
		"agua": TIDE + "HealPulse_Holy.tscn",
	},
	"shield": {
		"luz": TIDE + "ShieldBubble_Azure.tscn",
		"fogo": TIDE + "ShieldBubble_Azure.tscn",
		"vento": TIDE + "ShieldBubble_Azure.tscn",
		"terra": TIDE + "ShieldBubble_Azure.tscn",
		"sombrio": TIDE + "ShieldBubble_Azure.tscn",
		"agua": TIDE + "ShieldBubble_Azure.tscn",
	},
	"dash": {
		"luz": ARCANE + "Arcane_Sparkles.tscn",
		"fogo": ARCANE + "Arcane_Sparkles.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": ARCANE + "Arcane_Sparkles.tscn",
		"sombrio": ARCANE + "Arcane_Sparkles.tscn",
		"agua": ARCANE + "Arcane_Sparkles.tscn",
	},
	"ground": {
		"luz": TIDE + "LevelUp_Gold.tscn",
		"fogo": TIDE + "AttackUp_Ember.tscn",
		"vento": ARCANE + "Arcane_Sparkles.tscn",
		"terra": TIDE + "Shield_Verdant.tscn",
		"sombrio": TIDE + "HandCircle_Rose.tscn",
		"agua": ARCANE + "Magic_Circle.tscn",
	},
}

const QUALITY_PARTICLE := {"minimo": 0.35, "baixo": 0.55, "medio": 0.80, "alto": 1.0, "ultra": 1.25}
const QUALITY_MAX_EFFECTS := {"minimo": 4, "baixo": 8, "medio": 14, "alto": 22, "ultra": 32}
const QUALITY_LIGHT := {"minimo": 0.0, "baixo": 0.3, "medio": 0.7, "alto": 1.0, "ultra": 1.3}

var world: Node3D
var _active: Array = []
var _scene_cache: Dictionary = {}
## path -> instâncias reaproveitáveis (ocultas e desativadas).
var _pool: Dictionary = {}

func setup(p_world: Node3D) -> void:
	world = p_world
	add_to_group("vfx_manager")

func _process(delta: float) -> void:
	if _active.is_empty():
		return
	var kept: Array = []
	for entry in _active:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			_recycle(entry)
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
	var reused := _take_from_pool(path)
	var node: Node = reused
	var is_new := node == null
	if is_new:
		node = scene.instantiate()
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
	if node.get_parent() != host:
		if node.get_parent() != null:
			node.reparent(host, false)
		else:
			host.add_child(node)
	node.visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT
	var effect := node as Node3D
	effect.global_position = at
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() > 0.001:
		effect.rotation.y = atan2(flat.x, flat.z)
	effect.scale = Vector3.ONE * maxf(effect_scale, 0.05)
	if is_new:
		_apply_quality(effect)
	_restart(effect)
	var life := lifetime if lifetime > 0.0 else _estimate_lifetime(effect)
	_active.append({"node": effect, "remaining": life, "kind": kind, "path": path})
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
		_recycle(oldest)

func _take_from_pool(path: String) -> Node3D:
	var list: Array = _pool.get(path, [])
	while not list.is_empty():
		var node = list.pop_back()
		if is_instance_valid(node) and node is Node3D:
			return node as Node3D
	return null

## Guarda a instância para reuso em vez de destruir. Se o pool do caminho
## estiver cheio, libera de verdade.
func _recycle(entry: Dictionary) -> void:
	var node: Node3D = entry.get("node")
	if not is_instance_valid(node):
		return
	node.visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	var path := str(entry.get("path", ""))
	var list: Array = _pool.get(path, [])
	if list.size() < 4:
		list.append(node)
		_pool[path] = list
	else:
		node.queue_free()

## Reinicia emissores ou o script do efeito ao reaproveitar.
func _restart(effect: Node3D) -> void:
	if effect.has_method("play"):
		effect.play()
		return
	var stack: Array = [effect]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GPUParticles3D:
			(node as GPUParticles3D).restart()
		elif node is CPUParticles3D:
			(node as CPUParticles3D).restart()
		for child in node.get_children():
			stack.append(child)
