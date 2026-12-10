class_name SynthKeyboardKey
extends Node3D

signal key_pressed
signal key_released

var mesh: MeshInstance3D
var is_black: bool = false
var pressed: bool = false

@onready var motion: ControlMotion = $Motion


func _ready() -> void:
	var bounds := mesh.get_aabb()
	$Pivot.position = Vector3(0, bounds.end.y, bounds.position.z)
	mesh.reparent($Pivot, false)
	mesh.transform = Transform3D(Basis.IDENTITY, -$Pivot.position)
	motion.active_offset.x = 3.0 if is_black else 2.5
	$TouchArea.position = bounds.get_center()
	var shape := BoxShape3D.new()
	shape.size = bounds.size - Vector3.ONE * 0.004
	$TouchArea/CollisionShape3D.shape = shape


func _press() -> void:
	if pressed:
		return
	pressed = true
	motion.set_active(true)
	SynthControlFeedback.attach(self).click(&"key_press")
	key_pressed.emit()


func _release() -> void:
	if not pressed:
		return
	pressed = false
	motion.set_active(false)
	SynthControlFeedback.attach(self).click(&"key_release")
	key_released.emit()
