extends Node
## Limpeza: remove APENAS metadados gerados pelo Godot (.import e pastas .godot)
## que ficaram nos packs originais. Nenhum asset é tocado.

const ROOT := "C:/IA Local/Packs"

var _removed := 0

func _ready() -> void:
	_clean(ROOT)
	print("CLEANUP_DONE removed=%d" % _removed)
	get_tree().quit()

func _clean(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	var dirs: Array[String] = []
	var files: Array[String] = []
	while n != "":
		if n != "." and n != "..":
			if d.current_is_dir():
				dirs.append(n)
			else:
				files.append(n)
		n = d.get_next()
	d.list_dir_end()
	for f in files:
		if f.ends_with(".import"):
			if DirAccess.remove_absolute(dir.path_join(f)) == OK:
				_removed += 1
	for sub in dirs:
		var full := dir.path_join(sub)
		if sub == ".godot":
			_delete_tree(full)
		else:
			_clean(full)

func _delete_tree(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n != "." and n != "..":
			var full := dir.path_join(n)
			if d.current_is_dir():
				_delete_tree(full)
			elif DirAccess.remove_absolute(full) == OK:
				_removed += 1
		n = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(dir)
