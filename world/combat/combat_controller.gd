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
var _cast_lock := 0.0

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
	_cast_lock = maxf(_cast_lock - delta, 0.0)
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
	result["dano_base"] = float(result.get("dano_base", 10.0)) * clampf(attack_buff_mult, 0.5, 2.0)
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
	_cast_lock = maxf(float(ability.get("preparo", 0.1)) + 0.20, 0.20)
	_spawn_cast(ability, aim_dir)
	ability_used.emit(id)
	return true

## O personagem está no meio de um ataque ou conjuração?
func is_busy() -> bool:
	return _attack_lock > 0.0 or _cast_lock > 0.0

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
	return {
		"nome": "Combo de %s" % str(weapon_def.get("nome", weapon_id)),
		"tipo": "ataque",
		"elemento": str(entry.get("elemento", "fisico")),
		"forma": "projetil" if projectile else "cone",
		"dano": float(entry.get("dano", 1.0)),
		"golpes": int(entry.get("golpes", 1)),
		"alcance": float(weapon_def.get("alcance", 3.0)),
		"angulo": float(weapon_def.get("angulo", 100.0)),
		"preparo": 0.06,
		"status": entry.get("status", []),
		"vfx": {
			"runa": "ring",
			"cor": CombatData.element_color(str(entry.get("elemento", "fisico"))),
			"brilho": "spark",
			"tamanho": 0.9,
		},
		"projetil": {"velocidade": 32.0, "vida": 1.0, "raio": 0.25},
	}

func _spawn_cast(ability: Dictionary, aim_dir: Vector3) -> void:
	_play_attack_animation(ability)
	_play_attack_sound(ability)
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
	# O jogador centraliza o teleporte (sincroniza câmera/interpolação);
	# qualquer outro ator continua recebendo a posição diretamente.
	if node.has_method("teleport_to"):
		node.teleport_to(target)
	else:
		node.global_position = target

## --- Auxiliares ------------------------------------------------------------

## Toca a animação UAL correspondente à família da arma. A hitbox continua
## sendo a fonte do dano; a animação é resposta visual.
func _play_attack_animation(ability: Dictionary) -> void:
	if fighter == null or fighter.actor == null:
		return
	if not fighter.actor.has_method("play_oneshot_animation"):
		return
	var family := str(weapon().get("familia", ""))
	var animation := "Sword_Regular_A"
	if family.begins_with("magia"):
		animation = "Spell_Simple_Shoot"
	elif family == "distancia":
		animation = "OverhandThrow"
	elif family == "punho":
		animation = "Punch_Jab"
	elif family == "lamina_dupla":
		animation = "Sword_Regular_B"
	elif family == "impacto" or family == "impacto_pesado":
		animation = "Sword_Heavy_Combo"
	elif family == "haste":
		animation = "Sword_Dash"
	else:
		match _combo_index % 3:
			1: animation = "Sword_Regular_B"
			2: animation = "Sword_Regular_C"
	var duration := maxf(float(ability.get("preparo", 0.1)) + 0.18, 0.22)
	fighter.actor.play_oneshot_animation(animation, duration)

## Som do golpe/conjuração coerente com a família da arma.
func _play_attack_sound(ability: Dictionary) -> void:
	var pos := _sound_position()
	var family := str(weapon().get("familia", ""))
	var element := str(ability.get("elemento", "fisico"))
	if family.begins_with("magia") or (element != "fisico" and family != "distancia"):
		Sfx.play("cast_magic", pos)
		return
	match family:
		"distancia":
			Sfx.play("bow_draw", pos)
		"punho":
			Sfx.play("swing_fist", pos)
		"impacto", "impacto_pesado":
			Sfx.play("swing_heavy", pos)
		"lamina_pesada":
			Sfx.play("swing_heavy", pos, -3.0, 1.05)
		"haste":
			Sfx.play("swing_light", pos, -2.0, 0.9)
		"lamina_dupla":
			Sfx.play("swing_light", pos, 0.0, 1.1)
		_:
			Sfx.play("swing_light", pos)

## Posição do ator dono para o som 3D (2D quando não é um Node3D).
func _sound_position() -> Vector3:
	var actor := _owner_actor()
	return (actor as Node3D).global_position if actor is Node3D else Vector3.INF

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
