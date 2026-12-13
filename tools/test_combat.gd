extends Node
## Valida o catálogo de combate e imprime um exemplo de cálculo de dano.
## Rode a cena tools/test_combat.tscn no Godot.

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

	print("COMBATE OK" if errors.is_empty() else "COMBATE FALHOU")
	get_tree().quit()
