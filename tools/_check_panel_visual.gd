extends Node
## Cena temporária: abre a ficha, exercita equipar/pilha e captura as abas.

func _ready() -> void:
	var profile := PlayerProfile.new()
	profile.setup("Elfo", "Feminino", "Aelith")
	profile.set_level(40)
	profile.choose_class("mago")
	profile.choose_subclass("arquimago")

	# Itens de teste (existem só nesta cena; nada é salvo no jogo).
	var hat := ItemData.new()
	hat.id = "chapeu_arcano"
	hat.nome = "Chapéu Arcano"
	hat.raridade = ItemData.Rarity.EPICO
	hat.categoria = ItemData.Category.EQUIPAMENTO
	hat.equip_slot = "chapeu"
	hat.descricao = "Tecido com fios de mana que flutuam sobre a cabeça."
	hat.bonus = {"magia": 2, "mana": 20}
	profile.inventory.add_item(hat)
	profile.equip_from_inventory(0)

	var dagger := ItemData.from_weapon("adagas", "arma_2")
	dagger.raridade = ItemData.Rarity.RARO
	profile.inventory.add_item(dagger)

	var tome := ItemData.new()
	tome.id = "tomo_veu"
	tome.nome = "Tomo do Véu"
	tome.raridade = ItemData.Rarity.LENDARIO
	tome.categoria = ItemData.Category.LIVRO
	tome.equip_slot = "livro_1"
	tome.descricao = "Páginas que sussurram segredos do plano sombrio."
	tome.bonus = {"magia": 3}
	profile.inventory.add_item(tome)

	var potion := ItemData.new()
	potion.id = "pocao_mana"
	potion.nome = "Poção de Mana"
	potion.raridade = ItemData.Rarity.INCOMUM
	potion.categoria = ItemData.Category.CONSUMIVEL
	potion.stackable = true
	potion.quantidade = 5
	potion.descricao = "Restaura mana ao ser consumida."
	profile.inventory.add_item(potion)

	var essence := ItemData.new()
	essence.id = "essencia_aethra"
	essence.nome = "Essência de Aethra"
	essence.raridade = ItemData.Rarity.COMUM
	essence.categoria = ItemData.Category.MATERIAL
	essence.stackable = true
	essence.quantidade = 12
	essence.descricao = "Fragmentos cristalizados do continente."
	profile.inventory.add_item(essence)

	var boots := ItemData.new()
	boots.id = "botas_vento"
	boots.nome = "Botas do Vento"
	boots.raridade = ItemData.Rarity.RARO
	boots.categoria = ItemData.Category.EQUIPAMENTO
	boots.equip_slot = "sapato"
	boots.descricao = "Leves como uma brisa."
	boots.bonus = {"agilidade": 2}
	profile.inventory.add_item(boots)

	var ring := ItemData.new()
	ring.id = "anel_safira"
	ring.nome = "Anel de Safira"
	ring.raridade = ItemData.Rarity.RARO
	ring.categoria = ItemData.Category.OUTRO
	ring.descricao = "Uma gema azul que pulsa devagar."
	profile.inventory.add_item(ring)

	print("TESTE itens na mochila: ", profile.inventory.used_count())
	print("TESTE chapéu equipado: ", profile.equipped("chapeu"))
	print("TESTE stats com chapéu: ", profile.stats())

	var panel = load("res://world/ui/player_panel.gd").new()
	add_child(panel)
	panel.setup(profile, null)
	panel.toggle()

	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_capture("res://docs/screenshots/player_panel_personagem.png")

	panel._set_tab(1)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_capture("res://docs/screenshots/player_panel_inventario.png")

	print("TESTE aba inventário visível: ", panel._inventory_tab.visible)
	print("TESTE slots visíveis: ", panel._inventory_tab._slot_widgets.size())
	print("TESTE OK")

	await get_tree().create_timer(20.0).timeout
	get_tree().quit()

func _capture(path: String) -> void:
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	print("TESTE captura: ", path, " ", image.get_size())
