class_name CombatInput
extends Node
## Liga as teclas do InputMap (Settings) ao Fighter, WeaponManager e
## SkillManager.
##
## Resolução do conflito 1/2:
## - 1 e 2 trocam de arma quando pressionados SEM o modificador de habilidade;
## - ALT+1..4 (ou o modificador configurado) disparam as quatro habilidades;
## - o scroll do mouse sempre escolhe o slot 1 (cima) ou 2 (baixo).

var player: PlayerController
var fighter: Fighter
var combat: CombatController
var target_lock: TargetLock
var weapon_manager: WeaponManager
var skill_manager: SkillManager

func setup(p_player: PlayerController, p_fighter: Fighter, p_combat: CombatController,
		p_target_lock: TargetLock, p_weapon_manager: WeaponManager,
		p_skill_manager: SkillManager) -> void:
	player = p_player
	fighter = p_fighter
	combat = p_combat
	target_lock = p_target_lock
	weapon_manager = p_weapon_manager
	skill_manager = p_skill_manager

func _process(_delta: float) -> void:
	if player == null or fighter == null:
		return
	var blocking := Input.is_action_pressed("block") and fighter.can_act()
	fighter.set_blocking(blocking, player.aim_direction())
	player.set_combat_speed_multiplier(fighter.movement_multiplier())

func _unhandled_input(event: InputEvent) -> void:
	if player == null or fighter == null:
		return
	if event is InputEventMouseButton and event.pressed:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select_weapon(0)
			return
		if mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select_weapon(1)
			return
	if event.is_action_pressed("weapon_slot_1") and not _ability_modifier_held():
		_select_weapon(0)
	elif event.is_action_pressed("weapon_slot_2") and not _ability_modifier_held():
		_select_weapon(1)
	elif event.is_action_pressed("attack"):
		_attack()
	elif event.is_action_pressed("dodge"):
		_dodge()
	elif event.is_action_pressed("swap_weapon"):
		_select_weapon(1 - weapon_manager.active_index)
	elif event.is_action_pressed("target_lock") and target_lock != null:
		target_lock.toggle()
	elif event.is_action_pressed("ability_1"):
		_use_skill(0)
	elif event.is_action_pressed("ability_2"):
		_use_skill(1)
	elif event.is_action_pressed("ability_3"):
		_use_skill(2)
	elif event.is_action_pressed("ability_4"):
		_use_skill(3)

func _select_weapon(index: int) -> void:
	if weapon_manager != null:
		weapon_manager.request_or_select(index)

func _attack() -> void:
	if combat == null or not fighter.can_act():
		return
	var direction := player.aim_direction()
	player.face_direction(direction)
	combat.use_basic_attack(direction)

func _use_skill(index: int) -> void:
	if skill_manager == null or not fighter.can_act():
		return
	var direction := player.aim_direction()
	player.face_direction(direction)
	skill_manager.use_slot(index, direction)

func _dodge() -> void:
	var direction := player.facing_dir
	if direction.length_squared() < 0.01:
		direction = player.aim_direction()
	if fighter.start_dodge(direction):
		player.combat_dash(direction, 4.0)

## O modificador configurado para as habilidades está pressionado?
func _ability_modifier_held() -> bool:
	var mask := Settings.modifier_for(&"ability_1")
	if (mask & Settings.MODIFIER_ALT) != 0 and Input.is_key_pressed(KEY_ALT):
		return true
	if (mask & Settings.MODIFIER_CTRL) != 0 and Input.is_key_pressed(KEY_CTRL):
		return true
	if (mask & Settings.MODIFIER_SHIFT) != 0 and Input.is_key_pressed(KEY_SHIFT):
		return true
	return false
