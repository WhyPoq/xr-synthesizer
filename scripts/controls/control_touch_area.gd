class_name ControlTouchArea
extends Area3D

signal activated
signal released

@export var release_area: Area3D
@export var exclusive: bool = false

var _fingers: Dictionary = {}
var _nearby: Dictionary = {}
var _armed: bool = true


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)
	if release_area:
		release_area.area_entered.connect(_on_release_area_entered)
		release_area.area_exited.connect(_on_release_area_exited)


func touch(finger: Node3D) -> void:
	if _fingers.has(finger) or not is_visible_in_tree():
		return
	var first := _fingers.is_empty()
	_fingers[finger] = true
	if first and _armed:
		_armed = false
		activated.emit()


func untouch(finger: Node3D) -> void:
	if _fingers.erase(finger) and _fingers.is_empty():
		if not release_area:
			_armed = true
		released.emit()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and not _fingers.is_empty():
		_fingers.clear()
		if not release_area:
			_armed = true
		released.emit()


func _on_release_area_entered(finger: Area3D) -> void:
	_nearby[finger] = true


func _on_release_area_exited(finger: Area3D) -> void:
	_nearby.erase(finger)
	if _nearby.is_empty():
		_armed = true
