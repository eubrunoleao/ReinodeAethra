class_name CombatController
extends Node3D
## Ponto de entrada do combate para um jogador ou NPC.
##
## Responsabilidades:
## - guardar a arma equipada e resolver os ataques básicos em combo;
## - pagar mana, controlar recargas e instanciar AbilityCast;
## - aplicar roubo de vida e repassar sinais para HUD/IA.
##
## O ator dono (geralmente o pai deste nó) deve expor, opcionalmente:
##   take_damage(payload), heal(amount), defense_value()
## O StatusManager deste controlador cuida dos efeitos sobre o próprio ator.

signal ability_used(id: String)
signal ability_failed(id: String, reason: String)
signal mana_changed(current: float, maximum: float)
signal damage_dealt(target: Node, amount: float, element: String, critical: bool)
signal healed(amount: float)
signal combo_advanced(index: int)

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

@export var weapon_id := "espada"
@export var mana_regen := 5.0
@export var combo_reset_time := 1.2

var profile: PlayerProfile
var status_manager: StatusManager
var fighter: Fighter
var mana_atual := 0.0
var attack_buff_mult := 1.0

var _cooldowns: Dictionary = {}
var _combo_index := 0
var _combo_timer := 0.0
var _attack_lock := 0.0
var _applying_enchant_proc := false

func _ready() -> void:
	weapon_id = CombatData.resolve_weapon_id(weapon_id)
	fighter = _find_fighter()
	if profile == null and fighter != null:
		profile = fighter.profile
	if profile == null:
		profile = PlayerProfile.new()
	status_manager = fighter.status_manager if fighter != null else get_node_or_null("StatusManager") as StatusManager
	if status_manager == null:
		status_manager = StatusManager.new()
		status_manager.name = "StatusManager"
		add_child(status_manager)
	status_manager.setup(_owner_actor())
	mana_atual = max_mana()

func _process(delta: float) -> void:
	for id in _cooldowns.keys():
		var left := maxf(float(_cooldowns[id]) - delta, 0.0)
		if left <= 0.0:
			_cooldowns.erase(id)
		else:
			_cooldowns[id] = left
	_attack_lock = maxf(_attack_lock - delta, 0.0)
	_combo_timer = maxf(_combo_timer - delta, 0.0)
	if _combo_timer <= 0.0 and _combo_index != 0:
		_combo_index = 0
		combo_advanced.emit(_combo_index)
	if fighter != null:
		if fighter.mana < fighter.max_mana:
			fighter.restore_mana(mana_regen * delta)
		mana_atual = fighter.mana
	elif mana_atual < max_mana():
		mana_atual = minf(max_mana(), mana_atual + mana_regen * delta)
		mana_changed.emit(mana_atual, max_mana())

## --- Arma e atributos ------------------------------------------------------

func stats() -> Dictionary:
	if fighter != null:
		return fighter.effective_stats()
	return profile.stats() if profile != null else ProgressionData.BASE_STATS.duplicate()

func max_mana() -> float:
	if fighter != null:
		return fighter.max_mana
	return float(stats().get("mana", 100))

## Fighter do mesmo ator (filho "Fighter" do corpo), se existir.
func fighter_actor() -> Fighter:
	return fighter

func weapon() -> Dictionary:
	var base: Dictionary = CombatData.WEAPONS.get(CombatData.resolve_weapon_id(weapon_id), {})
	if base.is_empty():
		return {}
	var result := base.duplicate(true)
	# Modificadores da instância de arma equipada (ItemData.combat_mods).
	var mods: Dictionary = profile.weapon_combat_mods_for(weapon_id) if profile != null else {}
	if not mods.is_empty():
		result["dano_base"] = float(result.get("dano_base", 10.0)) * (1.0 + float(mods.get("dano_pct", 0.0)))
		result["velocidade"] = float(result.get("velocidade", 1.0)) * (1.0 + float(mods.get("velocidade_pct", 0.0)))
		result["alcance"] = float(result.get("alcance", 3.0)) * (1.0 + float(mods.get("alcance_pct", 0.0)))
	# Afinidade racial e buff culinário temporário.
	if profile != null:
		result["dano_base"] = float(result.get("dano_base", 10.0)) * profile.weapon_affinity_multiplier(weapon_id)
	result["dano_base"] = float(result.get("dano_base", 10.0)) * clampf(attack_buff_mult, 0.5, 2.0) * WorldCooking.attack_mult()
	return result

## Sincroniza a arma em uso com o que está equipado na ficha.
func sync_from_profile() -> void:
	if profile == null:
		return
	var id := profile.equipped_weapon_id("arma_1")
	if id == "":
		id = profile.equipped_weapon_id("arma_2")
	if id != "":
		set_weapon(id)

func set_weapon(id: String) -> bool:
	var resolved := CombatData.resolve_weapon_id(id)
	if not CombatData.WEAPONS.has(resolved):
		return false
	weapon_id = resolved
	_combo_index = 0
	_combo_timer = 0.0
	return true

func abilities() -> Array:
	return CombatData.abilities_of(weapon_id)

func ability_definition(id: String) -> Dictionary:
	return CombatData.ability(id)

func cooldown_remaining(id: String) -> float:
	return float(_cooldowns.get(id, 0.0))

func combo_index() -> int:
	return _combo_index

func can_use(id: String) -> bool:
	var ability := ability_definition(id)
	if ability.is_empty():
		return false
	if str(ability.get("arma", "")) != weapon_id:
		return false
	if cooldown_remaining(id) > 0.0:
		return false
	return mana_atual >= float(CombatCalculator.ability_cost(ability))

## --- Uso de habilidades ----------------------------------------------------

## Usa uma habilidade da arma atual. Retorna true se entrou em execução.
func use_ability(id: String, aim_dir: Vector3) -> bool:
	var ability := ability_definition(id)
	if ability.is_empty():
		ability_failed.emit(id, "desconhecida")
		return false
	if str(ability.get("arma", "")) != weapon_id:
		ability_failed.emit(id, "arma")
		return false
	if cooldown_remaining(id) > 0.0:
		ability_failed.emit(id, "recarga")
		return false
	var cost := CombatCalculator.ability_cost(ability)
	if fighter != null:
		if not fighter.spend_mana(float(cost)):
			ability_failed.emit(id, "mana")
			return false
		mana_atual = fighter.mana
	else:
		if mana_atual < float(cost):
			ability_failed.emit(id, "mana")
			return false
		mana_atual -= float(cost)
	mana_changed.emit(mana_atual, max_mana())
	_cooldowns[id] = CombatCalculator.ability_cooldown(ability, weapon())
	_spawn_cast(ability, aim_dir)
	ability_used.emit(id)
	return true

## Ataque básico do combo da arma. Não custa mana.
func use_basic_attack(aim_dir: Vector3) -> bool:
	if _attack_lock > 0.0:
		return false
	var combo: Array = weapon().get("combo", [])
	if combo.is_empty():
		return false
	var entry: Dictionary = combo[_combo_index % combo.size()]
	_combo_index = (_combo_index + 1) % combo.size()
	_combo_timer = combo_reset_time
	_attack_lock = float(entry.get("tempo", 0.4)) * 0.75
	var ability := _combo_ability(entry)
	_spawn_cast(ability, aim_dir)
	combo_advanced.emit(_combo_index)
	return true

func _combo_ability(entry: Dictionary) -> Dictionary:
	var projectile := bool(entry.get("projetil", false))
	var weapon_def := weapon()
	var elem := str(entry.get("elemento", "fisico"))
	var vfx_col := CombatData.element_color(elem)
	var ench := _active_enchant()
	if ench != "":
		elem = ench
		match ench:
			"fogo":    vfx_col = Color(1.0, 0.44, 0.14)
			"gelo":    vfx_col = Color(0.36, 0.88, 1.0)
			"raio":    vfx_col = Color(1.0, 0.92, 0.30)
			"sombrio": vfx_col = Color(0.76, 0.34, 1.0)
	return {
		"nome": "Combo de %s" % str(weapon_def.get("nome", weapon_id)),
		"tipo": "ataque",
		"elemento": elem,
		"forma": "projetil" if projectile else "cone",
		"dano": float(entry.get("dano", 1.0)),
		"golpes": int(entry.get("golpes", 1)),
		"alcance": float(weapon_def.get("alcance", 3.0)),
		"angulo": float(weapon_def.get("angulo", 100.0)),
		"preparo": 0.06,
		"status": entry.get("status", []),
		"vfx": {
			"runa": "ring",
			"cor": vfx_col,
			"brilho": "spark",
			"tamanho": 0.95 if ench != "" else 0.9,
		},
		"projetil": {"velocidade": 32.0, "vida": 1.0, "raio": 0.25},
	}

func _active_enchant() -> String:
	if profile == null:
		return ""
	var mods := profile.weapon_combat_mods_for(weapon_id)
	return String(mods.get("encantamento", ""))

func _spawn_cast(ability: Dictionary, aim_dir: Vector3) -> void:
	var cast := AbilityCast.new()
	cast.setup(self, ability, weapon(), aim_dir)
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		parent = self
	parent.add_child(cast)

## --- Vida, mana e dano -----------------------------------------------------

func spend_mana(amount: float) -> bool:
	if fighter != null:
		var ok := fighter.spend_mana(amount)
		mana_atual = fighter.mana
		if ok:
			mana_changed.emit(mana_atual, max_mana())
		return ok
	if mana_atual < amount:
		return false
	mana_atual -= amount
	mana_changed.emit(mana_atual, max_mana())
	return true

func restore_mana(amount: float) -> void:
	if fighter != null:
		fighter.restore_mana(amount)
		mana_atual = fighter.mana
	else:
		mana_atual = minf(max_mana(), mana_atual + maxf(amount, 0.0))
	mana_changed.emit(mana_atual, max_mana())

func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	if fighter != null:
		fighter.heal(amount)
		return
	var actor := _owner_actor()
	if actor != null and actor != self and actor.has_method("heal"):
		actor.heal(amount)
	else:
		healed.emit(amount)

func apply_status_to_self(id: String, duration := -1.0, power := 0.0) -> void:
	if fighter != null:
		fighter.apply_status(id, duration, power)
	elif status_manager != null:
		status_manager.apply(id, duration, power)

## Chamado por AbilityCast após acertar um alvo.
func on_damage_dealt(target: Node, amount: float, element: String, critical: bool) -> void:
	damage_dealt.emit(target, amount, element, critical)
	var steal := float(stats().get("roubo_de_vida", 0.0))
	steal += CombatCalculator.passive_value(weapon(), "roubo_de_vida", 0.0)
	if steal > 0.0:
		heal(amount * steal / 100.0)
	if not _applying_enchant_proc and amount > 0.0 and target != null and is_instance_valid(target):
		_trigger_enchant_proc(target, amount)

func _trigger_enchant_proc(target: Node, amount: float) -> void:
	var ench := _active_enchant()
	if ench == "":
		return
	_applying_enchant_proc = true
	var tpos := (target as Node3D).global_position + Vector3(0.0, 1.1, 0.0) if target is Node3D else global_position
	var vfx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	match ench:
		"fogo":
			if target.has_method("take_damage"):
				target.call("take_damage", {"dano": maxf(amount * 0.14, 3.0), "elemento": "fogo", "origem": _owner_actor()})
			if vfx_parent != null:
				SpellVFX.sparkle_burst(vfx_parent, tpos, Color(1.0, 0.44, 0.12), 8, "spark")
		"gelo":
			if target.has_method("take_damage"):
				target.call("take_damage", {"dano": maxf(amount * 0.08, 2.0), "elemento": "gelo", "origem": _owner_actor()})
			var tf = target.get("fighter")
			if tf != null and tf.has_method("apply_status"):
				tf.call("apply_status", "congelado", 2.8, 0.35)
			if vfx_parent != null:
				SpellVFX.sparkle_burst(vfx_parent, tpos, Color(0.38, 0.88, 1.0), 8, "star")
		"raio":
			if target.has_method("take_damage"):
				target.call("take_damage", {"dano": maxf(amount * 0.16, 4.0), "elemento": "raio", "origem": _owner_actor()})
			if vfx_parent != null:
				SpellVFX.sparkle_burst(vfx_parent, tpos, Color(1.0, 0.92, 0.30), 10, "spark")
			# Raio em cadeia para até 2 inimigos próximos (6,5 m)
			var chained := 0
			for node in get_tree().get_nodes_in_group("world_monster"):
				if chained >= 2 or node == target or not (node is Node3D) or not is_instance_valid(node):
					continue
				if (node as Node3D).global_position.distance_to(tpos) <= 6.5 and node.has_method("take_damage"):
					node.call("take_damage", {"dano": maxf(amount * 0.12, 3.0), "elemento": "raio", "origem": _owner_actor()})
					if vfx_parent != null:
						SpellVFX.sparkle_burst(vfx_parent, (node as Node3D).global_position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.92, 0.30), 6, "spark")
					chained += 1
		"sombrio":
			heal(maxf(amount * 0.08, 2.0))
			if vfx_parent != null:
				SpellVFX.sparkle_burst(vfx_parent, tpos, Color(0.76, 0.36, 1.0), 8, "star")
	_applying_enchant_proc = false

## Move o ator dono à frente, respeitando paredes e chão.
func move_by(direction: Vector3, distance: float) -> void:
	var actor := _owner_actor()
	if actor == null or not (actor is Node3D):
		return
	var node := actor as Node3D
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	var from := node.global_position
	var target := from + dir * distance
	var space := get_world_3d().direct_space_state
	var wall := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.0, 0), target + Vector3(0, 1.0, 0), 1)
	var hit := space.intersect_ray(wall)
	if not hit.is_empty():
		target = (hit.get("position", target) as Vector3) - dir * 0.4
	var floor_query := PhysicsRayQueryParameters3D.create(target + Vector3(0, 20, 0), target + Vector3(0, -20, 0), 1)
	var floor_hit := space.intersect_ray(floor_query)
	if not floor_hit.is_empty():
		target.y = (floor_hit.get("position", target) as Vector3).y + 0.1
	node.global_position = target

## --- Auxiliares ------------------------------------------------------------

func _find_fighter() -> Fighter:
	var parent := get_parent()
	if parent == null:
		return null
	if parent is Fighter:
		return parent as Fighter
	var direct := parent.get_node_or_null("Fighter") as Fighter
	if direct != null:
		return direct
	for child in parent.get_children():
		if child is Fighter:
			return child as Fighter
	return null

func _owner_actor() -> Node:
	var parent := get_parent()
	return parent if parent != null else self
