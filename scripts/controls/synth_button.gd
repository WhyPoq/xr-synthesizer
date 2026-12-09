class_name SynthButton
extends Node3D

signal pressed
signal active_changed(active: bool)

var active: bool = false

@onready var motion: ControlMotion = $Motion


func press() -> void:
	SynthControlFeedback.attach(self).click(&"button")
	pressed.emit()


func set_active(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	motion.set_active(active)
	active_changed.emit(active)
