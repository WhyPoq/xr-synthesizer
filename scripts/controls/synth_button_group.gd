class_name SynthButtonGroup
extends Node3D

signal value_changed(value: int)

@export var button_paths: Array[NodePath]
@export var value: int = 0

var _buttons: Array[SynthButton] = []
var _selected: SynthButton


func _ready() -> void:
	for path in button_paths:
		var button := get_node(path) as SynthButton
		button.pressed.connect(_on_pressed.bind(_buttons.size()))
		_buttons.append(button)
	set_value(value)


func _on_pressed(index: int) -> void:
	set_value(index, true)


func set_value(index: int, emit_change: bool = false) -> void:
	if _buttons.is_empty():
		return
	index = clampi(index, 0, _buttons.size() - 1)
	var selected := _buttons[index]
	if selected == _selected:
		return
	if _selected:
		_selected.set_active(false)
	_selected = selected
	value = index
	_selected.set_active(true)
	if emit_change:
		value_changed.emit(value)
