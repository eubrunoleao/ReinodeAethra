extends SceneTree
## Gera as tabelas Markdown dos catálogos a partir dos dados reais em código.

func _init() -> void:
	print("@@BEGIN@@")
	print("# Catálogo das 9 famílias de armas")
	print("")
	print("| Família | Arma de afinidade | Alcance | Velocidade | Estilo |")
	print("|---|---|---|---|---|")
	for family_id in WeaponData.ids():
		var def := WeaponData.get_weapon(family_id)
		var race := WeaponData.affinity_race(family_id)
		print("| %s | %s | %s | %s | %s |" % [
			def.get("nome", family_id),
			ProgressionData.race_name(race) if race != "" else "uso geral",
			def.get("alcance", ""), def.get("velocidade", ""), def.get("estilo", "")])
	print("")
	print("Cada família tem três modelos no catálogo de itens (comum, épica e lendária).")
	print("")

	print("# Catálogo dos 40 Livros de Adição")
	print("")
	print("Nomes e identidade derivados do emblema de cada capa da prancha oficial.")
	print("Os valores de bônus são uma proposta de balanceamento, sujeitos a aprovação.")
	print("")
	print("| ID | Nome | Emblema | Raridade | Bônus permanente |")
	print("|---|---|---|---|---|")
	for book_id in BookData.ids():
		var book := BookData.get_book(book_id)
		print("| %s | %s | %s | %s | %s |" % [
			book_id, book.get("nome", ""), book.get("emblema", ""),
			book.get("raridade_nome", ""),
			ProgressionData.bonus_text(book.get("efeito", {}))])
	print("")
	print("## Distribuição por raridade")
	print("")
	for rarity_key in BookData.RARITY_ORDER:
		print("- %s: %d livros" % [BookData.RARITY_LABEL[rarity_key], BookData.of_rarity(rarity_key).size()])
	print("")
	print("## Soma de todos os 40 bônus (balanceamento)")
	print("")
	print("| Atributo | Total |")
	print("|---|---|")
	var totals := BookData.total_effect()
	for key in ProgressionData.STAT_KEYS:
		print("| %s | %d |" % [ProgressionData.STAT_NAMES[key], int(totals.get(key, 0))])
	print("@@END@@")
	quit(0)
