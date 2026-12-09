class_name SynthParameterBinding
extends Node

@export var parameter: StringName

var _instrument: SynthInstrument


func _ready() -> void:
	get_parent().ready.connect(_bind, CONNECT_ONE_SHOT)


func _bind() -> void:
	var ancestor := get_parent().get_parent()
	while ancestor and not ancestor is SynthInstrument:
		ancestor = ancestor.get_parent()
	_instrument = ancestor as SynthInstrument
	if _instrument:
		get_parent().value_changed.connect(_on_value_changed)
		_instrument.watch_parameter(parameter, get_parent().set_value)


func _on_value_changed(value: Variant) -> void:
	_instrument.set_parameter(parameter, value)
