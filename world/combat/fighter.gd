class_name Fighter
extends Node
## Ator de combate: vida, mana, postura, bloqueio direcional, esquiva com
## i-frames e status. Um Fighter fica como filho do corpo (CharacterBody3D)
## e é compartilhado por jogador, NPC e monstro.
##
## Integra com o modelo existente:
## - atributos vêm de PlayerProfile.stats();
## - dimensões vêm de RaceBodyData (cápsulas reais das cenas);
## - hurtboxes são geradas por Hurtbox.build_rig();
## - regras de PvP vêm de PvpRules.

signal health_changed(current: float, maximum: float)
signal mana_changed(current: float, maximum: float)
signal posture_changed(current: float, maximum: float)
signal damage_taken(amount: float, element: String, critical: bool, blocked: bool, dodged: bool, part: String)
signal healed(amount: float)
signal died
signal guard_broken
signal dodge_started(direction: Vector3)
signal block_changed(blocking: bool)
signal hit_landed(target: Node, result: Dictionary, payload: Dictionary)

## Resistências inatas por raça, somadas às dos equipamentos.
const RACE_RESISTANCES := {
	"anao": {"terra": 0.10, "fogo": 0.05},
	"draconiano": {"fogo": 0.12},
	"elfo": {"vento": 0.08},
	"orc": {"terra": 0.06, "sombrio": 0.04},
	"sombrio": {"sombrio": 0.10},
	"humano": {"luz": 0.05},
}

@export var team := 0
@export var base_health := 60.0
@export var posture_regen := 18.0
@export var dodge_iframes := 0.22
@export var dodge_duration := 0.42
@export var dodge_cooldown := 0.80
@export var block_damage_reduction := 0.60
@export var block_arc_degrees := 140.0
@export var block_speed_multiplier := 0.45

var actor: Node3D
var profile: PlayerProfile
var race_id := "humano"
var rules: Dictionary = {}

var health := 1.0
var max_health := 1.0
var mana := 0.0
var max_mana := 0.0
var posture := 1.0
var max_posture := 1.0
var dead := false
var blocking := false
var block_direction := Vector3.FORWARD
var dodging := false
var invulnerable := false
var status_manager: StatusManager
var hurtbox_rig: Node3D

## Modificadores temporários vindos de Culinária na Fogueira e Bênçãos de Santuários.
var buff_max_health_mult := 1.0
var buff_max_posture_mult := 1.0
var buff_damage_reduction := 0.0
var buff_elemental_resist: Dictionary = {}

var _dodge_time := 0.0
var _iframe_time := 0.0
var _dodge_cd := 0.0
var _guard_break_time := 0.0

func _ready() -> void:
	add_to_group("fighter")

func setup(p_profile: PlayerProfile, p_actor: Node3D, p_team := 0, p_rules: Dictionary = {}) -> void:
	profile = p_profile
	actor = p_actor
	team = p_team
	rules = p_rules if not p_rules.is_empty() else PvpRules.mode("pvp_livre")
	if profile != null:
		race_id = profile.race_id
	if actor != null:
		actor.add_to_group("combat_target")
	status_manager = get_node_or_null("StatusManager") as StatusManager
	if status_manager == null:
		status_manager = StatusManager.new()
		status_manager.name = "StatusManager"
		add_child(status_manager)
	status_manager.setup(self)
	if actor != null:
		hurtbox_rig = Hurtbox.build_rig(actor, race_id, team)
	_recompute_resources(true)

func _process(delta: float) -> void:
	if dead:
		return
	_dodge_cd = maxf(_dodge_cd - delta, 0.0)
	_guard_break_time = maxf(_guard_break_time - delta, 0.0)
	if _dodge_time > 0.0:
		_dodge_time = maxf(_dodge_time - delta, 0.0)
		if _dodge_time <= 0.0:
			dodging = false
	if _iframe_time > 0.0:
		_iframe_time = maxf(_iframe_time - delta, 0.0)
		invulnerable = _iframe_time > 0.0
	if not blocking and _guard_break_time <= 0.0:
		var previous := posture
		posture = minf(max_posture, posture + posture_regen * delta)
		if not is_equal_approx(previous, posture):
			posture_changed.emit(posture, max_posture)

## --- Recursos -------------------------------------------------------------

func effective_stats(rules_override: Dictionary = {}) -> Dictionary:
	if profile == null:
		return ProgressionData.BASE_STATS.duplicate()
	var active_rules := rules_override if not rules_override.is_empty() else rules
	return PvpRules.derived_stats(profile, active_rules)

func level() -> int:
	return profile.level if profile != null else 1

func _recompute_resources(fill: bool) -> void:
	var stats := effective_stats()
	var defense := float(stats.get("defesa", 0))
	var strength := float(stats.get("forca", 0))
	var magic := float(stats.get("magia", 0))
	var old_health_ratio := 1.0 if fill or max_health <= 0.0 else health / max_health
	var old_mana_ratio := 1.0 if fill or max_mana <= 0.0 else mana / max_mana
	var old_posture_ratio := 1.0 if fill or max_posture <= 0.0 else posture / max_posture
	max_health = (base_health + RaceBodyData.base_health(race_id) * 0.5 \
		+ level() * 14.0 + defense * 6.0 + strength * 2.0 + magic * 0.5) * clampf(buff_max_health_mult, 0.5, 2.5)
	max_mana = float(stats.get("mana", 100))
	max_posture = (RaceBodyData.base_posture(race_id) + defense * 4.0 + strength * 2.0 + level() * 2.0) * clampf(buff_max_posture_mult, 0.5, 2.5)
	health = clampf(max_health * old_health_ratio, 0.0, max_health)
	mana = clampf(max_mana * old_mana_ratio, 0.0, max_mana)
	posture = clampf(max_posture * old_posture_ratio, 0.0, max_posture)
	health_changed.emit(health, max_health)
	mana_changed.emit(mana, max_mana)
	posture_changed.emit(posture, max_posture)

## Recalcula depois de trocar arma/equipamento, preservando proporções.
func refresh_resources() -> void:
	_recompute_resources(false)

func defense_value() -> float:
	var defense := float(effective_stats().get("defesa", 0))
	return defense * status_manager.modifier("defesa", 1.0)

func resistance(official_element: String) -> float:
	var total := float(RACE_RESISTANCES.get(race_id, {}).get(official_element, 0.0))
	if profile != null:
		for slot in PlayerProfile.SLOT_IDS:
			var item := profile.equipped_item(slot)
			if item == null:
				continue
			total += float(item.bonus.get("resistencia_%s" % official_element, 0.0))
	total += float(buff_elemental_resist.get(official_element, 0.0))
	return clampf(total, -0.50, 0.80)

func equipment_rating() -> Dictionary:
	return EquipmentPower.rating(profile)

func status_ids() -> Array:
	return status_manager.ids() if status_manager != null else []

func apply_status(id: String, duration := -1.0, power := 0.0) -> void:
	if status_manager != null:
		status_manager.apply(id, duration, power)

## --- Receber dano ---------------------------------------------------------

## Compatibilidade com StatusManager e fontes externas de dano.
func take_damage(payload: Dictionary) -> Dictionary:
	var direction := Vector3.FORWARD
	if payload.has("direcao"):
		direction = payload["direcao"]
	var at := actor.global_position if actor != null else Vector3.ZERO
	return receive_hit(payload, null, at, direction)

## Resolve um golpe: esquiva, bloqueio direcional, absorção, dano, postura e
## status. Retorna {atingido, dano, bloqueado, esquivado, postura, parte}.
func receive_hit(payload: Dictionary, _attacker: Node, _hit_position: Vector3,
		hit_direction: Vector3) -> Dictionary:
	if dead:
		return {"atingido": false, "dano": 0.0, "bloqueado": false, "esquivado": false, "parte": str(payload.get("parte", ""))}
	var source := str(payload.get("origem", ""))
	var dot_damage := source.begins_with("status:")
	if not dot_damage and (invulnerable or (dodging and _iframe_time > 0.0)):
		Sfx.play("dodge", _sound_position())
		damage_taken.emit(0.0, str(payload.get("elemento", "fisico")), false, false, true, str(payload.get("parte", "")))
		return {"atingido": true, "dano": 0.0, "bloqueado": false, "esquivado": true, "parte": str(payload.get("parte", ""))}
	var incoming := float(payload.get("dano", 0.0))
	var posture_damage := float(payload.get("postura", incoming * 0.6))
	var blocked := false
	if blocking and not dot_damage and _guard_break_time <= 0.0:
		var to_attacker := (-hit_direction)
		to_attacker.y = 0.0
		var facing := block_direction
		facing.y = 0.0
		if to_attacker.length_squared() < 0.001 or facing.length_squared() < 0.001:
			blocked = true
		else:
			var arc := cos(deg_to_rad(block_arc_degrees * 0.5))
			blocked = facing.normalized().dot(to_attacker.normalized()) >= arc
	if blocked:
		incoming *= (1.0 - block_damage_reduction)
		posture_damage *= 1.4
	if not dot_damage:
		var elem_key := DamageSystem.element_group(str(payload.get("elemento", "fisico")))
		var extra_res := clampf(float(buff_elemental_resist.get(elem_key, 0.0)), 0.0, 0.65)
		var cook_def := WorldCooking.defense_reduction() if (actor != null and actor.is_in_group("player")) else 0.0
		var total_red := clampf(buff_damage_reduction + cook_def + extra_res * 0.85, 0.0, 0.72)
		if total_red > 0.0:
			incoming *= (1.0 - total_red)
	if status_manager != null and status_manager.has("escudo") and not dot_damage:
		var absorbed := incoming * 0.25
		incoming -= absorbed
		status_manager.remove("escudo")
	var applied := clampf(incoming, 0.0, max_health * 2.0)
	if applied > 0.0:
		if blocked:
			Sfx.play("block", _sound_position())
		else:
			_play_hit_sound(str(payload.get("elemento", "fisico")), applied)
	health = maxf(health - applied, 0.0)
	posture = maxf(posture - posture_damage, 0.0)
	if blocked and posture <= 0.0:
		_guard_break()
	_apply_payload_status(payload, applied)
	health_changed.emit(health, max_health)
	posture_changed.emit(posture, max_posture)
	damage_taken.emit(applied, str(payload.get("elemento", "fisico")), bool(payload.get("critico", false)), blocked, false, str(payload.get("parte", "")))
	if health <= 0.0:
		_die()
	return {
		"atingido": true, "dano": applied, "bloqueado": blocked, "esquivado": false,
		"postura": posture_damage, "parte": str(payload.get("parte", "")),
	}

func _apply_payload_status(payload: Dictionary, power: float) -> void:
	for entry in payload.get("status", []):
		if randf() > float(entry.get("chance", 1.0)):
			continue
		apply_status(str(entry.get("id", "")), float(entry.get("duracao", 0.0)), power)

## Posição do dono para o som 3D (2D quando o Fighter não tem corpo).
func _sound_position() -> Vector3:
	return actor.global_position if actor != null else Vector3.INF

## Impacto adequado ao elemento e à força do golpe.
func _play_hit_sound(element: String, amount: float) -> void:
	var pos := _sound_position()
	var heavy := amount >= max_health * 0.18
	match element:
		"fogo":
			Sfx.play("hit_wood" if heavy else "hit_soft", pos, 0.0, 1.1)
		"gelo":
			Sfx.play("hit_glass", pos, 0.0, 0.95)
		"luz":
			Sfx.play("hit_glass", pos, 0.0, 1.15)
		"sombrio":
			Sfx.play("hit_soft", pos, 0.0, 0.85)
		"vento":
			Sfx.play("hit_soft", pos, 0.0, 1.15)
		_:
			Sfx.play("hit_heavy" if heavy else "hit_flesh", pos)

func _guard_break() -> void:
	blocking = false
	_guard_break_time = 1.2
	Sfx.play("guard_break", _sound_position())
	apply_status("atordoado", 1.2, max_posture)
	guard_broken.emit()
	block_changed.emit(false)

func _die() -> void:
	if dead:
		return
	dead = true
	Sfx.play("death", _sound_position())
	blocking = false
	dodging = false
	invulnerable = false
	if hurtbox_rig != null:
		for child in hurtbox_rig.get_children():
			if child is Hurtbox:
				(child as Hurtbox).active = false
	died.emit()

## --- Cura e recursos ------------------------------------------------------

func heal(amount: float) -> void:
	if amount <= 0.0 or dead:
		return
	var before := health
	health = minf(max_health, health + amount)
	healed.emit(health - before)
	health_changed.emit(health, max_health)

func restore_mana(amount: float) -> void:
	mana = minf(max_mana, mana + maxf(amount, 0.0))
	mana_changed.emit(mana, max_mana)

func spend_mana(amount: float) -> bool:
	if mana < amount:
		return false
	mana -= amount
	mana_changed.emit(mana, max_mana)
	return true

## --- Esquiva e bloqueio ----------------------------------------------------

func start_dodge(direction: Vector3) -> bool:
	if dead or _dodge_cd > 0.0:
		return false
	_dodge_cd = dodge_cooldown
	_dodge_time = dodge_duration
	_iframe_time = dodge_iframes
	invulnerable = true
	dodging = true
	blocking = false
	var dir := direction
	dir.y = 0.0
	block_direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	dodge_started.emit(block_direction)
	return true

func set_blocking(value: bool, direction: Vector3) -> void:
	if dead or dodging or _guard_break_time > 0.0:
		return
	var dir := direction
	dir.y = 0.0
	block_direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	if blocking == value:
		return
	blocking = value
	if blocking:
		Sfx.play("guard_latch", _sound_position())
	block_changed.emit(blocking)

func movement_multiplier() -> float:
	var multiplier := status_manager.speed_multiplier() if status_manager != null else 1.0
	if blocking:
		multiplier *= block_speed_multiplier
	if dodging:
		multiplier *= 1.15
	return clampf(multiplier, 0.0, 2.0)

func can_act() -> bool:
	if dead or _guard_break_time > 0.0 or dodging:
		return false
	return status_manager == null or not status_manager.has("atordoado")

## Chamado pela Hitbox depois de um acerto: aplica roubo de vida do PvP.
func on_hit_landed(result: Dictionary, payload: Dictionary, _target: Node) -> void:
	hit_landed.emit(_target, result, payload)
	var dealt := float(result.get("dano", 0.0))
	if dealt <= 0.0:
		return
	var steal := float(payload.get("roubo_vida", 0.0))
	if steal > 0.0:
		heal(dealt * steal)

func snapshot() -> Dictionary:
	return {
		"nivel": level(), "raca": race_id, "vida": health, "vida_max": max_health,
		"mana": mana, "mana_max": max_mana, "postura": posture,
		"postura_max": max_posture, "morto": dead, "bloqueando": blocking,
		"esquivando": dodging, "status": status_manager.summary() if status_manager != null else [],
	}
