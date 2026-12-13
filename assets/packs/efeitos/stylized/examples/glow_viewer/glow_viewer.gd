extends Node3D
## Quick viewer for the glow effects: plays one effect at a time on the preview stage.
## Left / Right: next or previous colour.  Up / Down: next or previous kind.  Space: replay.

const GLOW_DIR := "res://addons/stylized_vfx/effects_glow/"
const REPLAY_AFTER := 2.4

var _ids := PackedStringArray()
var _index := 0
var _stage: Node3D
var _label: Label
var _timer := 0.0


func _ready() -> void:
	for group in DirAccess.get_directories_at(GLOW_DIR):
		var files := Array(DirAccess.get_files_at(GLOW_DIR + group))
		files.sort()
		for f in files:
			# exported projects list scenes as "<name>.tscn.remap"
			var fname := str(f).trim_suffix(".remap")
			if fname.ends_with(".tscn"):
				var id := group + "/" + fname.get_basename()
				if not _ids.has(id):
					_ids.append(id)
	_stage = (load("res://examples/stage/stage.tscn") as PackedScene).instantiate()
	add_child(_stage)
	GlowStage.dress(_stage)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override("font_size", 22)
	layer.add_child(_label)
	_show.call_deferred()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_show()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	var step := 0
	if key == KEY_RIGHT:
		step = 1
	elif key == KEY_LEFT:
		step = -1
	elif key == KEY_DOWN or key == KEY_UP:
		var dir := 1 if key == KEY_DOWN else -1
		var kind := _kind(_ids[_index])
		var i := _index
		while _kind(_ids[i]) == kind:
			i = posmod(i + dir, _ids.size())
		_index = i
		_show()
		return
	elif key != KEY_SPACE:
		return
	_index = posmod(_index + step, _ids.size())
	_show()


func _kind(id: String) -> String:
	return id.rsplit("_", true, 1)[0]


func _show() -> void:
	if _ids.is_empty():
		return
	for c in _stage.get_children():
		if c is VFXEffect:
			c.queue_free()
	var id := _ids[_index]
	_stage.play_effect(load(GLOW_DIR + id + ".tscn") as PackedScene, true)
	_label.text = "%s   (%d/%d)\nLeft/Right: colour   Up/Down: kind   Space: replay" % [id, _index + 1, _ids.size()]
	_timer = REPLAY_AFTER
