extends Node
## Testes do sistema de itens: catálogo, inventário, equipamento, livros
## permanentes, drops e serialização.
##
## Rode a cena tools/test_items.tscn no Godot 4.7.2 (headless ou editor).
## Sai com código 0 quando tudo passa e 1 quando algo falha.

var _failures := 0
var _checks := 0

func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("OK    ", message)
	else:
		_failures += 1
		print("FALHA ", message)

func _ready() -> void:
	_test_catalog()
	_test_icon_slot()
	_test_no_racial_lock()
	_test_inventory()
	_test_equipment()
	_test_weapon_model()
	_test_books()
	_test_drops()
	_test_serialization()
	print("---")
	if _failures == 0:
		print("ITENS OK (%d verificações)" % _checks)
	else:
		print("ITENS FALHOU: %d de %d" % [_failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)

# --- Catálogo ---------------------------------------------------------------

func _test_catalog() -> void:
	print("== Catálogo ==")
	check(WeaponData.ids().size() == 9, "9 famílias oficiais de armas")
	check(BookData.total() == 40, "40 Livros de Adição cadastrados")
	check(BookData.of_rarity("comum").size() == 20, "20 livros comuns")
	check(BookData.of_rarity("epica").size() == 16, "16 livros épicos")
	check(BookData.of_rarity("lendaria").size() == 4, "4 livros lendários")
	check(BookData.validate().is_empty(), "catálogo de livros consistente")
	var book_names := {}
	for book_id in BookData.ids():
		var book := BookData.get_book(str(book_id))
		check(not book_names.has(book["nome"]), "nome de livro único: %s" % book["nome"])
		book_names[book["nome"]] = true
	var missing_icons: Array = []
	for book_id in BookData.ids():
		if not FileAccess.file_exists("res://assets/icons/items/livros/%s.png" % book_id):
			missing_icons.append(book_id)
	check(missing_icons.is_empty(), "ícone individual de cada livro (%d ausentes)" % missing_icons.size())

	var weapon_items := 0
	for family_id in WeaponData.ids():
		var variants := ItemCatalog.weapon_ids_of(family_id)
		check(variants.size() == 3, "família '%s' tem 3 armas (comum/épica/lendária)" % family_id)
		for id in variants:
			var def := ItemCatalog.definition(str(id))
			check(def != null and def.weapon_id == family_id, "arma '%s' aponta para a família '%s'" % [id, family_id])
			weapon_items += 1
		check(FileAccess.file_exists("res://assets/icons/items/armas/arma_%s.png" % family_id),
			"ícone da família '%s' existe" % family_id)
	check(weapon_items == 27, "27 armas individuais no catálogo")

	var seen := {}
	for id in ItemCatalog.ids():
		check(not seen.has(id), "id único: %s" % id)
		seen[id] = true
		var def := ItemCatalog.definition(str(id))
		check(def != null and def.nome != "", "definição com nome: %s" % id)

	var book_def := ItemCatalog.definition("livro_lendaria_01")
	check(book_def != null and book_def.permanent and book_def.consumable, "livro é consumível permanente")
	check(book_def != null and book_def.equip_slot == "", "livro não é equipável")
	check(ItemCatalog.definition("nao_existe") == null, "id desconhecido devolve null")

# --- Ícones nos slots -------------------------------------------------------

func _test_icon_slot() -> void:
	print("== Ícones nos slots ==")
	var slot := ItemSlot.new()
	add_child(slot)
	slot.size = Vector2(80, 80)
	var book := ItemCatalog.create_instance("livro_comum_01")
	slot.set_item(book)
	check(slot._icon.visible and slot._icon.texture != null, "slot usa o ícone PNG do livro")
	var expected := clampf(80.0 * ItemSlot.ICON_FRACTION, ItemSlot.ICON_MIN, ItemSlot.ICON_MAX)
	check(is_equal_approx(slot._icon.custom_minimum_size.y, expected),
		"ícone do inventário (80 px) reduzido para %.1f px" % expected)
	check(slot._icon.custom_minimum_size.y < 80.0 * 0.5, "ícone ocupa menos da metade do slot")
	slot.size = Vector2(100, 56)
	expected = clampf(56.0 * ItemSlot.ICON_FRACTION, ItemSlot.ICON_MIN, ItemSlot.ICON_MAX)
	check(is_equal_approx(slot._icon.custom_minimum_size.y, expected),
		"ícone de arma/livro (56 px) reduzido para %.1f px" % expected)
	slot.queue_free()

# --- Nenhuma exclusividade racial -------------------------------------------

func _test_no_racial_lock() -> void:
	print("== Afinidade não bloqueia ==")
	for race_id in ProgressionData.RACES:
		for family_id in WeaponData.WEAPONS:
			check(WeaponData.can_use(str(race_id), str(family_id)),
				"%s pode usar %s" % [race_id, family_id])
	check(WeaponData.efficiency_multiplier("humano", "foice") == 1.0,
		"sem afinidade não há penalidade")
	check(WeaponData.efficiency_multiplier("humano", "espada") > 1.0,
		"afinidade melhora a eficiência")

# --- Inventário -------------------------------------------------------------

func _test_inventory() -> void:
	print("== Inventário ==")
	var inventory := Inventory.new()
	inventory.capacity = 4
	inventory.ensure_capacity()
	var material := ItemData.new()
	material.id = "teste_material"
	material.nome = "Material de teste"
	material.stackable = true
	material.quantidade = 3
	check(inventory.add_item(material) == 0, "primeiro item entra no espaço 0")
	var more := material.copy_item(2)
	check(inventory.add_item(more) == 0, "item empilhável junta na mesma pilha")
	check(inventory.total_of("teste_material") == 5, "total empilhado = 5")
	check(inventory.has_item("teste_material", 5), "has_item enxerga a pilha")
	check(not inventory.remove_item("teste_material", 9), "remoção insuficiente é recusada")
	check(inventory.total_of("teste_material") == 5, "recusa não perde itens")
	check(inventory.remove_item("teste_material", 2), "remoção parcial funciona")
	check(inventory.total_of("teste_material") == 3, "sobram 3 após remover 2")
	var split := inventory.split_stack(0, 1)
	check(split == 1 and inventory.item_at(1).quantidade == 1, "separar pilha move metade")
	check(inventory.move_item(0, 2), "mover entre espaços")
	check(inventory.item_at(2) != null and inventory.item_at(0) == null, "espaço de origem fica vazio")
	var weapon := ItemCatalog.create_instance("espada_comum")
	check(weapon != null and weapon.instance_id != "", "instância de arma tem id próprio")
	var other := ItemCatalog.create_instance("espada_comum")
	check(weapon.instance_id != other.instance_id, "duas instâncias do mesmo tipo são distintas")

# --- Equipamento e atributos ------------------------------------------------

func _test_equipment() -> void:
	print("== Equipamento ==")
	var profile := PlayerProfile.new()
	profile.setup("elfo", "feminino")
	profile.equipment["arma_1"] = ""
	var bow := ItemCatalog.create_instance("arco_epica")
	check(profile.equip_weapon_item("arma_1", bow), "equipa instância de arco")
	check(profile.equipped_weapon_id("arma_1") == "arco", "família equipada = arco")
	check(profile.equipped_weapon_item("arma_1") == bow, "instância preservada no slot")
	var mods := profile.weapon_combat_mods("arma_1")
	check(float(mods.get("dano_pct", 0.0)) > 0.0, "modificador de dano da arma aplicado")

	var bare := PlayerProfile.new()
	bare.setup("elfo", "feminino")
	bare.equipment["arma_1"] = ""
	var without_weapon := bare.stats()
	var armed := profile.stats()
	var stat_key := str(CombatData.WEAPONS["arco"].get("escala", "agilidade"))
	check(int(armed[stat_key]) > int(without_weapon[stat_key]),
		"arma equipada aumenta %s nos atributos" % stat_key)

	var controller := CombatController.new()
	controller.profile = profile
	add_child(controller)
	controller.sync_from_profile()
	check(controller.weapon_id == "arco", "controlador de combate sincroniza a arma")
	check(float(controller.weapon().get("dano_base", 0.0)) > float(CombatData.WEAPONS["arco"]["dano_base"]),
		"instância + afinidade aumentam o poder de combate")
	controller.queue_free()

# --- Modelo 3D da arma ------------------------------------------------------

func _test_weapon_model() -> void:
	print("== Modelo 3D ==")
	var packed := load("res://characters/humano/humano_masculino.tscn") as PackedScene
	check(packed != null, "cena do personagem carrega para o teste 3D")
	if packed == null:
		return
	var actor := packed.instantiate()
	add_child(actor)
	var profile := PlayerProfile.new()
	profile.setup("humano", "masculino")
	profile.equip_weapon("arma_1", "espada")
	var attachment := WeaponAttachment.new()
	add_child(attachment)
	attachment.setup(actor, profile)
	check(attachment.current_family() == "espada", "modelo 3D segue a arma equipada")
	if ResourceLoader.exists("res://assets/weapons/kaykit/sword_B.gltf"):
		check(attachment.attached_model_count() > 0, "espada presa ao osso da mão")
	else:
		print("AVISO modelo 3D ainda não importado pelo editor")
	if ResourceLoader.exists("res://assets/weapons/kaykit/dagger_A.gltf"):
		attachment.set_weapon("adagas")
		check(attachment.attached_model_count() == 2, "adagas equipam uma lâmina em cada mão")
	actor.queue_free()
	attachment.queue_free()

# --- Livros permanentes -----------------------------------------------------

func _test_books() -> void:
	print("== Livros de Adição ==")
	var profile := PlayerProfile.new()
	profile.setup("humano", "masculino")
	var book_id := "livro_epica_01"
	var book := ItemCatalog.create_instance(book_id)
	profile.inventory.add_item(book)
	var before := profile.stats()
	var result := profile.apply_book(book_id)
	check(bool(result["ok"]), "aplica livro existente na mochila")
	check(profile.applied_books.has(book_id), "livro registrado como aplicado")
	check(profile.applied_book_count() == 1, "contagem de livros = 1")
	check(not profile.inventory.has_item(book_id), "livro foi consumido")
	var after := profile.stats()
	var effect := BookData.effect_of(book_id)
	for key in effect:
		check(int(after[key]) == int(before[key]) + int(effect[key]),
			"bônus permanente de %s aplicado uma vez" % key)
	var again := profile.apply_book(book_id)
	check(not bool(again["ok"]) and str(again["motivo"]) == "duplicado", "mesmo livro não aplica duas vezes")
	check(profile.applied_book_count() == 1, "duplicata recusada sem novo registro")
	var missing := profile.apply_book("livro_comum_02")
	check(not bool(missing["ok"]) and str(missing["motivo"]) == "ausente", "livro fora da mochila é recusado")
	var unknown := profile.apply_book("livro_inexistente")
	check(not bool(unknown["ok"]) and str(unknown["motivo"]) == "desconhecido", "livro desconhecido é recusado")
	profile.recompute_book_bonus()
	check(profile.permanent_bonus == effect, "recálculo reproduz o mesmo bônus (sem duplicar)")

# --- Drops ------------------------------------------------------------------

func _test_drops() -> void:
	print("== Drops ==")
	check(is_equal_approx(DropTable.chance_of("monstro_comum", "comum"), 0.30), "monstro comum: 30% comum")
	check(is_equal_approx(DropTable.chance_of("monstro_comum", "epico"), 0.10), "monstro comum: 10% épico")
	check(is_equal_approx(DropTable.chance_of("monstro_comum", "lendario"), 0.00001), "monstro comum: 0,001% lendário")
	check(is_equal_approx(DropTable.chance_of("pvp", "lendario"), 0.00001), "PvP: 0,001% lendário")
	check(is_equal_approx(DropTable.chance_of("monstro_antigo", "lendario"), 0.60), "monstro antigo: 60% lendário")

	var rng := RandomNumberGenerator.new()
	rng.seed = 123456
	var legendaries := 0
	for i in 10000:
		var result := DropTable.roll("monstro_antigo", rng)
		if result.has("lendario"):
			legendaries += 1
	var rate := float(legendaries) / 10000.0
	check(rate > 0.56 and rate < 0.64, "60%% lendário medido em 10 mil rolagens (%.3f)" % rate)

	var profile := PlayerProfile.new()
	profile.setup("anao", "masculino")
	RewardService.reset_event_log()
	var first := RewardService.grant_once("evento_teste_1", "monstro_antigo", profile, rng)
	var second := RewardService.grant_once("evento_teste_1", "monstro_antigo", profile, rng)
	check(not bool(first.get("duplicado", true)), "primeira recompensa do evento é processada")
	check(bool(second.get("duplicado", false)), "mesma recompensa não é entregue duas vezes")
	check(RewardService.ANCIENT_MONSTERS.size() == 4, "4 Monstros Antigos preparados")

# --- Serialização -----------------------------------------------------------

func _test_serialization() -> void:
	print("== Serialização ==")
	var profile := PlayerProfile.new()
	profile.setup("draconiano", "feminino")
	profile.inventory.add_item(ItemCatalog.create_instance("manoplas_epica"))
	profile.inventory.add_item(ItemCatalog.create_instance("livro_lendaria_01"))
	var book_id := "livro_lendaria_01"
	profile.apply_book(book_id)
	profile.level = 12
	profile.xp = 40
	profile.class_id = "guerreiro"

	var data := PlayerSave.to_dict(profile)
	# Passa pelo JSON como o salvamento real faz (ints viram floats).
	var parsed = JSON.parse_string(JSON.stringify(data))
	check(parsed is Dictionary, "snapshot é JSON válido")

	var restored := PlayerProfile.new()
	PlayerSave.from_dict(restored, parsed)
	check(restored.race_id == profile.race_id, "raça restaurada")
	check(restored.level == 12 and restored.xp == 40, "nível e XP restaurados")
	check(restored.applied_books == profile.applied_books, "livros aplicados restaurados")
	var same_bonus := true
	for key in profile.permanent_bonus:
		if int(restored.permanent_bonus.get(key, 0)) != int(profile.permanent_bonus[key]):
			same_bonus = false
	check(same_bonus and restored.permanent_bonus.size() == profile.permanent_bonus.size(),
		"bônus permanentes restaurados")
	check(restored.inventory.total_of("livro_lendaria_01") == 0, "livro consumido não volta para a mochila")
	check(restored.inventory.total_of("manoplas_epica") == 1, "arma da mochila restaurada")
	var restored_weapon := restored.equipped_weapon_item("arma_1")
	check(restored_weapon != null and restored_weapon.weapon_id == "manoplas",
		"instância de arma equipada restaurada")
	check(restored.stats()["forca"] == profile.stats()["forca"],
		"atributos idênticos após ida e volta")
