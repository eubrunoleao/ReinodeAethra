extends Node
## Valida TODOS os scripts do projeto (recursivo), não só uma lista fixa.
##
## Percorre res:// e carrega cada .gd; erro de sintaxe faz load() devolver null.
## Ignora res://aethra/ (subprojeto Godot aninhado, com configuração própria)
## e diretórios internos do motor. Imprime OK/FALHOU por arquivo com problema.
##
## Execução: iniciar a cena res://tools/check_all_scripts.tscn.
## Sai com código 0 quando tudo compila e 1 quando algo falha.

const SKIP_DIRS := [".godot", "aethra"]

var _checked := 0
var _failed: Array[String] = []

func _ready() -> void:
	_scan("res://")
	print("ALL_SCRIPTS_DONE verificados=%d falhas=%d" % [_checked, _failed.size()])
	for path in _failed:
		print("  FALHOU ", path)
	get_tree().quit(0 if _failed.is_empty() else 1)

func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			if not SKIP_DIRS.has(entry):
				_scan(full)
		elif entry.ends_with(".gd"):
			_check(full)
		entry = dir.get_next()
	dir.list_dir_end()

func _check(path: String) -> void:
	_checked += 1
	var script := load(path)
	if script == null:
		_failed.append(path)
