extends Node
## Teste headless do núcleo PvP. Rode tools/test_pvp.tscn no Godot.
## Cobre: catálogo, curva de níveis, equipamentos, raças, Fighter e PvpSession.

var falhas := 0
var _root: Node3D

func _ready() -> void:
	_root = Node3D.new()
	add_child(_root)
	print("== Catálogo ==")
	var errors: Array = CombatData.validate()
	check(errors.is_empty(), "catálogo de combate consistente (%d erro(s))" % errors.size())
	for error in errors:
		print("   ", error)
	_test_levels()
	_test_equipment()
	_test_races()
	_test_fighter()
	_test_hitbox()
	await _test_session()
	print("PVP %s (%d falha(s))" % ["OK" if falhas == 0 else "FALHOU", falhas])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func check(condition: bool, label: String) -> void:
	if condition:
		print("  OK      ", label)
	else:
		falhas += 1
		print("  FALHOU  ", label)

# --- Níveis -----------------------------------------------------------------

func _test_levels() -> void:
	print("== Curva de níveis ==")
	var pairs := [[1, 1], [1, 2], [1, 3], [5, 7], [7, 10], [10, 15]]
	for pair in pairs:
		var advantage := int(pair[0]) - int(pair[1])
		var factor := LevelScaling.factor(advantage)
		print("  N%d vs N%d: x%.2f (%s)" % [pair[0], pair[1], factor, LevelScaling.band(advantage)])
		check(factor > 0.0, "fator válido N%d vs N%d" % [pair[0], pair[1]])
	check(is_equal_approx(LevelScaling.factor(0), 1.0), "níveis iguais = 1x")
	check(LevelScaling.factor(3) > LevelScaling.factor(1), "3 níveis pesa mais que 1")
	check(LevelScaling.factor(-3) < 1.0, "desvantagem reduz o dano")
	check(LevelScaling.factor(1) < 1.10, "1 nível não é determinante")
	check(LevelScaling.factor(10) > 1.60, "10 níveis têm vantagem expressiva")
	check(LevelScaling.factor(60) <= LevelScaling.MAX_FACTOR, "curva satura no limite")

# --- Equipamentos -----------------------------------------------------------

func _test_equipment() -> void:
	print("== Equipamentos ==")
	var high := make_profile("humano", 10, "espada")
	var low := make_profile("anao", 7, "espada")
	var common := ItemData.from_weapon("espada", "arma_1")
	common.nivel = 1
	common.raridade = ItemData.Rarity.COMUM
	high.equip_item("arma_1", common)
	var legendary := ItemData.from_weapon("espada", "arma_1")
	legendary.nivel = 9
	legendary.raridade = ItemData.Rarity.LENDARIO
	legendary.bonus = {"forca": 6, "defesa": 4, "agilidade": 3}
	low.equip_item("arma_1", legendary)
	var high_rating := EquipmentPower.rating(high)
	var low_rating := EquipmentPower.rating(low)
	print("  N10 comum: %.1f · N7 lendária: %.1f" % [high_rating.total, low_rating.total])
	check(float(low_rating["total"]) > float(high_rating["total"]), "equipamento superior aumenta a nota")
	var low_comp := EquipmentPower.compensation(low_rating.total, high_rating.total, 0.30)
	var high_comp := EquipmentPower.compensation(high_rating.total, low_rating.total, 0.30)
	print("  compensação N7: %+.0f%% · N10: %+.0f%%" % [low_comp * 100.0, high_comp * 100.0])
	check(low_comp > 0.0 and low_comp <= 0.30, "compensação positiva e limitada")
	check(high_comp < 0.0, "quem tem menos equipamento recebe compensação negativa")
	check(LevelScaling.factor(3, 0.75) > 1.0, "o nível 10 ainda tem vantagem de curva")
	check(EquipmentPower.compensation(1000.0, 1.0, 0.30) <= 0.30, "teto de compensação respeitado")

# --- Raças ------------------------------------------------------------------

func _test_races() -> void:
	print("== Raças ==")
	check(RaceBodyData.ids().size() == 6, "seis raças configuradas")
	check(RaceBodyData.height("anao") < RaceBodyData.height("humano"), "anão é mais baixo")
	check(RaceBodyData.height("draconiano") > RaceBodyData.height("humano"), "draconiano é mais alto")
	check(is_equal_approx(RaceBodyData.radius("anao"), 0.301), "raio do anão vem da cápsula real")
	check(is_equal_approx(RaceBodyData.height("elfo"), 1.836), "altura do elfo vem da cápsula real")
	check(RaceBodyData.mass("anao") > RaceBodyData.mass("elfo"), "anão é mais pesado que elfo")
	var parts := RaceBodyData.hurtbox_parts("anao")
	check(parts.size() == 3, "anão tem cabeça, tronco e pernas")
	check(float(parts[0]["offset"].y) < RaceBodyData.height("anao"), "cabeça dentro da altura do corpo")
	check(RaceBodyData.hurtbox_parts("humano")[1]["tamanho"] != RaceBodyData.hurtbox_parts("anao")[1]["tamanho"],
		"hurtboxes não são universais")

# --- Fighter ----------------------------------------------------------------

func _test_fighter() -> void:
	print("== Fighter ==")
	var profile_a := make_profile("humano", 10, "espada")
	var profile_b := make_profile("anao", 10, "clava")
	var a := make_fighter(profile_a, Vector3.ZERO, 1)
	var b := make_fighter(profile_b, Vector3(2, 0, 0), 2)
	var weapon: Dictionary = CombatData.WEAPONS["espada"]
	var ability: Dictionary = CombatData.ability("espada_corte_cruzado")
	var payload := DamageSystem.attack_payload(a, b, weapon, ability, PvpRules.mode("duelo"),
		{"attack_id": "teste", "team": 1})
	check(float(payload["dano"]) > 0.0, "dano positivo")
	check(float(payload["dano"]) <= b.max_health * 0.45 + 0.01, "limite por golpe respeitado")
	check(str(payload["elemento_oficial"]) == "terra", "elemento físico agrupado em terra")
	check(float(payload["breakdown"]["nivel"]) >= 1.0, "curva de nível aplicada")

	b.set_blocking(true, Vector3.LEFT)
	var blocked := b.receive_hit(payload.duplicate(), a.actor, b.actor.global_position, Vector3.RIGHT)
	check(bool(blocked["bloqueado"]), "bloqueio frontal registrado")
	var blocked_damage := float(blocked["dano"])
	b.set_blocking(false, Vector3.LEFT)
	b.heal(10000.0)
	var normal := b.receive_hit(payload.duplicate(), a.actor, b.actor.global_position, Vector3.RIGHT)
	check(float(normal["dano"]) > blocked_damage, "bloqueio reduz o dano")

	b.heal(10000.0)
	b.start_dodge(Vector3.LEFT)
	var dodged := b.receive_hit(payload.duplicate(), a.actor, b.actor.global_position, Vector3.RIGHT)
	check(bool(dodged["esquivado"]) and float(dodged["dano"]) == 0.0, "esquiva com i-frames anula o golpe")

	var health_before := a.health
	a.status_manager.apply("queimadura", 2.0, 50.0)
	a.status_manager._process(1.0)
	check(a.health < health_before, "status de dano ao longo do tempo funciona")
	check(not a.status_manager.ids().is_empty(), "status ativo registrado")

# --- Hitbox -----------------------------------------------------------------

func _test_hitbox() -> void:
	print("== Hitbox ==")
	var a := make_fighter(make_profile("humano", 10, "espada"), Vector3.ZERO, 1)
	var b := make_fighter(make_profile("anao", 10, "clava"), Vector3(0, 0, 2), 2)
	var hitbox := Hitbox.new()
	_root.add_child(hitbox)
	hitbox.global_position = Vector3(0, 1, 1)
	hitbox.configure(a.actor, a, CombatData.WEAPONS["espada"],
		CombatData.ability("espada_corte_cruzado"), 1,
		{"rules": PvpRules.mode("duelo"), "attack_id": "hb1"})
	var shape := BoxShape3D.new()
	shape.size = Vector3(2, 2, 2)
	hitbox.attach_shape(shape, Vector3.ZERO)
	hitbox.activate(1.0)
	var health_before := b.health
	hitbox._sweep()
	check(b.health < health_before, "varredura contínua acerta a hurtbox")
	health_before = b.health
	hitbox._sweep()
	check(is_equal_approx(b.health, health_before), "mesmo attack_id não acerta duas vezes")
	hitbox.queue_free()

# --- Servidor ---------------------------------------------------------------

func _test_session() -> void:
	print("== Autoridade do servidor ==")
	var profile_a := make_profile("humano", 10, "espada")
	var profile_b := make_profile("anao", 10, "clava")
	var a := make_fighter(profile_a, Vector3.ZERO, 1)
	var b := make_fighter(profile_b, Vector3(2, 0, 0), 2)
	var session := PvpSession.new()
	add_child(session)
	session.world = _root
	session.register_peer(1, a)
	session.register_peer(2, b)
	session.record_position(2, b.actor.global_position)
	var now := Time.get_ticks_msec() / 1000.0
	var valid := session.validate_attack(1, 2, "s1", "espada", "espada_corte_cruzado", now)
	check(bool(valid["ok"]), "ataque dentro do alcance e da visão")

	b.actor.global_position = Vector3(50, 0, 0)
	session.record_position(2, b.actor.global_position)
	var far_time := Time.get_ticks_msec() / 1000.0
	var far := session.validate_attack(1, 2, "s2", "espada", "espada_corte_cruzado", far_time)
	check(not bool(far["ok"]), "ataque fora do alcance é rejeitado")

	b.actor.global_position = Vector3(2, 0, 0)
	session.record_position(2, b.actor.global_position)
	var attack_time := Time.get_ticks_msec() / 1000.0
	var health_before := b.health
	var resolved := session.resolve_attack(1, 2, "s3", "espada", "espada_corte_cruzado", attack_time)
	check(bool(resolved.get("ok", false)), "servidor resolve o ataque válido (%s)" % str(resolved.get("motivo", "")))
	check(b.health < health_before, "dano aplicado pelo servidor")
	var repeated := session.resolve_attack(1, 2, "s4", "espada", "espada_corte_cruzado", attack_time)
	check(not bool(repeated.get("ok", false)), "cadência/recarga impedem repetição imediata")
	check(DamageSystem.element_group("gelo") == "agua", "gelo agrupado em água")
	check(DamageSystem.element_group("sagrado") == "luz", "sagrado agrupado em luz")

	# Parede entre os dois: o servidor recusa o ataque.
	var wall := StaticBody3D.new()
	wall.collision_layer = CombatLayers.WORLD
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.4, 3.0, 3.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	_root.add_child(wall)
	wall.global_position = Vector3(1, 1, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var wall_session := PvpSession.new()
	add_child(wall_session)
	wall_session.world = _root
	wall_session.register_peer(1, a)
	wall_session.register_peer(2, b)
	wall_session.record_position(2, b.actor.global_position)
	var blocked := wall_session.validate_attack(1, 2, "s6", "espada", "espada_corte_cruzado",
		Time.get_ticks_msec() / 1000.0)
	check(not bool(blocked["ok"]) and str(blocked.get("motivo", "")) == "sem linha de visão",
		"ataque através de parede é rejeitado")
	wall.queue_free()

# --- Auxiliares -------------------------------------------------------------

func make_profile(race: String, level: int, weapon: String) -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.setup(race, "masculino", "Teste")
	profile.set_level(level)
	profile.equip_weapon("arma_1", weapon)
	return profile

func make_fighter(profile: PlayerProfile, position: Vector3, team: int) -> Fighter:
	var actor := Node3D.new()
	_root.add_child(actor)
	actor.global_position = position
	var fighter := Fighter.new()
	fighter.name = "Fighter"
	actor.add_child(fighter)
	fighter.setup(profile, actor, team, PvpRules.mode("duelo"))
	return fighter
