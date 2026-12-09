class_name SynthSwitch
extends Node3D

signal value_changed(value: bool)
signal toggled(enabled: bool)

@export var value: bool = true

@onready var motion: ControlMotion = $Motion


func _ready() -> void:
	set_value(value)


func toggle() -> void:
	set_value(not value, true)


func set_value(enabled: bool, emit_change: bool = false) -> void:
	var previous := value
	value = enabled
	motion.set_active(value)
	toggled.emit(value)
	if emit_change and previous != value:
		SynthControlFeedback.attach(self).click(&"switch")
		value_changed.emit(value)
