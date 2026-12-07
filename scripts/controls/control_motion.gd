class_name ControlMotion
extends Node

@export var target: Node3D
@export var property: NodePath = ^"position"
@export var inactive_offset: Vector3
@export var active_offset: Vector3
@export var duration: float = 0.06

var _rest: Vector3
var _active: bool = false
var _tween: Tween


func _ready() -> void:
	_rest = target.get_indexed(property)
	target.set_indexed(property, _rest + inactive_offset)


func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	if _tween:
		_tween.kill()
	var destination := _rest + (active_offset if active else inactive_offset)
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(target, property, destination, duration)
