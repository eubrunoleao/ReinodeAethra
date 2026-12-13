extends Node
## Valida o catálogo de combate e imprime um exemplo de cálculo de dano.
## Rode a cena tools/test_combat.tscn no Godot.

const SettingsScript := preload("res://scripts/settings.gd")

func _ready() -> void:
	var errors: Array = CombatData.validate()
	for error in errors:
		print("ERRO: ", error)

	var weapon: Dictionary = CombatData.WEAPONS["cajado"]
	var stats := {
		"forca": 12, "magia": 30, "mana": 240,
		"defesa": 8, "agilidade": 10, "roubo_de_vida": 4,
	}
	var power := CombatCalculator.weapon_power(weapon, stats)
	var ability: Dictionary = CombatData.ability("cajado_bola_fogo")
	var damage := CombatCalculator.ability_damage(ability, weapon, stats, ["molhado"])
	var resolved := CombatCalculator.resolve_damage(float(damage["dano"]), 12.0, 0.0, ["escudo"])

	print("Armas: %d · Habilidades: %d · Status: %d" % [
		CombatData.WEAPONS.size(), CombatData.ABILITIES.size(), CombatData.STATUS.size()])
	check(CombatData.official_weapon_ids().size() == 9, "nove famílias oficiais")
	check(CombatData.official_ability_count() == 36, "36 habilidades nas nove famílias oficiais")
	print("Poder do cajado: %.2f" % power)
	print("Bola de Fogo: %.2f (%s%s)" % [
		float(damage["dano"]), damage["elemento"], " crítico" if damage["critico"] else ""])
	print("Após defesa e escudo: %.2f (absorvido %.2f)" % [
		float(resolved["dano"]), float(resolved["absorvido"])])

	var status := StatusManager.new()
	add_child(status)
	status.setup(self)
	status.apply("queimadura", 2.0, 20.0)
	status.apply("congelado", 2.0)
	print("Status ativos: %s · velocidade x%.2f · dano recebido x%.2f" % [
		str(status.ids()), status.speed_multiplier(), status.damage_taken_multiplier()])

	var controller := CombatController.new()
	controller.profile = PlayerProfile.new()
	controller.weapon_id = "espada"
	add_child(controller)
	print("Espada: %s" % str(controller.abilities()))

	var cast := AbilityCast.new()
	cast.free()

	_test_weapon_switch()
	_test_input_conflict()
	_test_vfx_library()

	for failure in _failed:
		print("FALHA: ", failure)
	print("COMBATE OK" if errors.is_empty() and falhas == 0 else "COMBATE FALHOU (%d): %s" % [falhas, str(_failed)])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

var falhas := 0
var _failed: Array = []

func check(condition: bool, label: String) -> void:
	if condition:
		print("  OK      ", label)
	else:
		falhas += 1
		_failed.append(label)
		print("  FALHOU  ", label)

func _test_weapon_switch() -> void:
	print("== Troca de armas e skills ==")
	var profile := PlayerProfile.new()
	profile.setup("humano", "masculino", "Teste")
	profile.set_level(10)
	profile.equip_weapon("arma_1", "espada")
	profile.equip_weapon("arma_2", "arco")
	var actor := Node3D.new()
	add_child(actor)
	var fighter := Fighter.new()
	fighter.name = "Fighter"
	actor.add_child(fighter)
	fighter.setup(profile, actor, 1)
	var combat := CombatController.new()
	combat.profile = profile
	actor.add_child(combat)
	var weapons := WeaponManager.new()
	actor.add_child(weapons)
	weapons.setup(profile, combat, fighter, null)
	var skills := SkillManager.new()
	actor.add_child(skills)
	skills.setup(combat, weapons)
	check(weapons.weapon_at(0) == "espada" and weapons.weapon_at(1) == "arco", "dois slots carregados da ficha")
	check(skills.slots[0] == "espada_corte_cruzado", "quatro skills da arma atual")
	check(skills.slots.size() == SkillManager.SLOT_COUNT, "exatamente quatro slots de skill")
	var switched := weapons.select_slot(1)
	check(switched and weapons.switching, "troca inicia e trava pedidos simultâneos")
	check(not weapons.select_slot(0), "segunda troca é recusada durante a primeira")
	weapons._process(0.2)
	check(combat.weapon_id == "arco", "arma aplicada no meio da troca")
	check(skills.slots[0] == "arco_tiro_certeiro", "skills atualizadas na troca")
	weapons._process(0.3)
	check(not weapons.switching and weapons.active_index == 1, "troca finalizada no slot 2")
	fighter.apply_status("atordoado", 1.0)
	check(not weapons.select_slot(0), "troca bloqueada atordoado")
	actor.queue_free()

func _test_input_conflict() -> void:
	print("== Conflito de entrada 1/2 × Alt+1..4 ==")
	var bindings := {
		&"ability_1": KEY_1, &"weapon_slot_1": KEY_1,
		&"ability_2": KEY_2, &"weapon_slot_2": KEY_2,
	}
	var modifiers := {
		&"ability_1": Settings.MODIFIER_ALT,
		&"ability_2": Settings.MODIFIER_ALT,
	}
	check(SettingsScript.resolve_action(bindings, modifiers, KEY_1, Settings.MODIFIER_ALT) == &"ability_1",
		"Alt+1 prioriza habilidade")
	check(SettingsScript.resolve_action(bindings, modifiers, KEY_1, Settings.MODIFIER_NONE) == &"weapon_slot_1",
		"1 puro seleciona arma")
	check(not CombatInput.should_switch_weapon(Settings.MODIFIER_ALT, true, false, false),
		"Alt segurado bloqueia a troca")
	check(CombatInput.should_switch_weapon(Settings.MODIFIER_ALT, false, true, false),
		"Ctrl não bloqueia quando o modificador é Alt")
	check(not CombatInput.should_switch_weapon(Settings.MODIFIER_CTRL, false, true, false),
		"Ctrl+1 prioriza habilidade quando configurado")

func _test_vfx_library() -> void:
	print("== Biblioteca de VFX ==")
	var manager := VFXManager.new()
	for element in PvpRules.official_elements():
		check(manager.resolve_path("impact", element) != "", "impacto para %s" % element)
		check(manager.resolve_path("rune", element) != "", "runa para %s" % element)
	check(manager.resolve_path("slash", "gelo") == manager.resolve_path("slash", "agua"),
		"gelo reutiliza a variante de água")
	var world := Node3D.new()
	add_child(world)
	add_child(manager)
	manager.setup(world)
	var impact_path := manager.resolve_path("impact", "fogo")
	check(ResourceLoader.exists(impact_path), "caminho de impacto existe")
	var packed := load(impact_path) as PackedScene
	check(packed != null, "cena de impacto carrega")
	var probe := packed.instantiate() if packed != null else null
	check(probe is Node3D, "raiz do impacto é Node3D")
	if probe != null:
		probe.free()
	var effect := manager.play("impact", "fogo", Vector3.ZERO)
	check(effect != null, "efeito de impacto instanciado")
	check(manager.active_count() == 1, "efeito registrado no pool")
	manager._process(10.0)
	check(manager.active_count() == 0, "efeito expirado sai do pool")
	var reused := manager.play("impact", "fogo", Vector3.ZERO)
	check(reused != null and manager.active_count() == 1, "efeito é reutilizado do pool")
	world.queue_free()
	manager.queue_free()
