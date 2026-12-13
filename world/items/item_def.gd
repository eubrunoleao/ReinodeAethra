class_name ItemDef
extends Resource
## Definição imutável de um item (o "tipo", compartilhado por todos os
## jogadores). A cópia que pertence a um jogador é ItemData, criada por
## ItemCatalog.create_instance().
##
## Regra de arquitetura: nada aqui muda em jogo. Raridade, categoria e
## atributos-base ficam nesta definição; quantidade, nível, bônus rolados e
## identificador de instância ficam em ItemData.

@export var id := ""
@export var nome := ""
## ItemData.Category (0 equipamento, 1 arma, 2 consumível, 3 livro, ...).
@export var categoria: int = 5
@export var subcategoria := ""
## ItemData.Rarity (0 comum ... 4 lendário).
@export var raridade: int = 0
@export_multiline var descricao := ""
## Ícone vetorial desenhado por ItemSlot ("sword", "book", "potion"...).
@export var glyph := "generic"
## Ícone PNG individual (res://assets/icons/items/...). Vazio = usa o glyph.
@export var icon_path := ""
## Slot da ficha que aceita o item (vazio = não equipável).
@export var equip_slot := ""
## Família de arma (id de WeaponData), quando aplicável.
@export var weapon_id := ""
@export var stackable := false
@export var consumable := false
## Consumível permanente (Livros de Adição): uma vez aplicado, não volta.
@export var permanent := false
@export var tradeable := true
## Bônus-base concedidos enquanto equipado.
@export var base_bonus: Dictionary = {}
## Modificadores de combate (dano_pct, velocidade_pct, alcance_pct...).
@export var combat_mods: Dictionary = {}
@export var tags: Array = []
## Documento de origem ("Aethra_9_Armas_Conceito_Visual.pdf"...).
@export var origem := ""
## Verdadeiro quando o nome/efeito ainda não foi definido por documento oficial.
@export var pendente_aprovacao := false

func has_tag(tag: String) -> bool:
	return tags.has(tag)

func is_weapon() -> bool:
	return weapon_id != "" or categoria == 1

func is_book() -> bool:
	return categoria == 3

## Texto curto de bônus para tooltips (usa o formatador de ProgressionData).
func bonus_text() -> String:
	return ProgressionData.bonus_text(base_bonus)
