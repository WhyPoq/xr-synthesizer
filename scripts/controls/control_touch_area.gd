class_name ControlTouchArea
extends Area3D

signal activated
signal released

@export var release_area: Area3D
@export_range(0.0, 1.0, 0.01) var release_delay: float = 0.18
@export var exclusive: bool = false

var _fingers: Dictionary = {}
var _nearby: Dictionary = {}
var _armed: bool = true
var _release_timer: Timer


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)
	if release_area:
		_release_timer = Timer.new()
		_release_timer.one_shot = true
		_release_timer.timeout.connect(_rearm)
		add_child(_release_timer)
		release_area.area_entered.connect(_on_release_area_entered)
		release_area.area_exited.connect(_on_release_area_exited)


func touch(finger: Node3D) -> void:
	if _fingers.has(finger) or not is_visible_in_tree():
		return
	var first := _fingers.is_empty()
	_fingers[finger] = true
	if _release_timer: _release_timer.stop()
	if first and _armed:
		_armed = false
		activated.emit()


func untouch(finger: Node3D) -> void:
	if _fingers.erase(finger) and _fingers.is_empty():
		if not release_area:
			_armed = true
		else:
			_schedule_rearm()
		released.emit()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and not _fingers.is_empty():
		_fingers.clear()
		if not release_area:
			_armed = true
		else:
			_schedule_rearm()
		released.emit()


func _on_release_area_entered(finger: Area3D) -> void:
	_nearby[finger] = true
	_release_timer.stop()


func _on_release_area_exited(finger: Area3D) -> void:
	_nearby.erase(finger)
	_schedule_rearm()


func _schedule_rearm() -> void:
	if not _armed and _nearby.is_empty() and _fingers.is_empty():
		_release_timer.start(maxf(release_delay, 0.001))


func _rearm() -> void:
	# Both areas must stay clear; returning to the outer area cancels the delay.
	if _nearby.is_empty() and _fingers.is_empty() and not release_area.has_overlapping_areas():
		_armed = true
