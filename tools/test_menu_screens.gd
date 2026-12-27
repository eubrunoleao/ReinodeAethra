@tool
extends Node
## Verifica que cada tela do menu instancia e constroi sem erros.
## Rode como cena: godot --headless --path <projeto> res://tools/test_menu_screens.tscn --quit-after 30

const TELAS := [
	"res://scenes/menu/main_menu.tscn",
	"res://scenes/menu/server_browser.tscn",
	"res://scenes/menu/settings_screen.tscn",
	"res://scenes/menu/credits_screen.tscn",
]


func _ready() -> void:
	var falhas := 0
	for caminho in TELAS:
		var cena: PackedScene = load(caminho)
		if cena == null:
			print("FALHA ao carregar ", caminho)
			falhas += 1
			continue
		var inst := cena.instantiate()
		if inst == null:
			print("FALHA ao instanciar ", caminho)
			falhas += 1
			continue
		add_child(inst)
		var ok := inst.is_inside_tree()
		print(("OK  " if ok else "FALHA ") + caminho)
		if not ok:
			falhas += 1
		inst.free()
	print("\n%d tela(s) com falha" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)
