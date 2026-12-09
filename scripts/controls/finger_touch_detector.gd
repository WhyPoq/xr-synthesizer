class_name FingerTouchDetector
extends Area3D

var _tracked: bool = false
var _contacts: Array[ControlTouchArea] = []
var _exclusive: ControlTouchArea
var _selection_queued: bool = false


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func set_tracking(tracked: bool) -> void:
	if _tracked == tracked:
		return
	_tracked = tracked
	if tracked:
		for area in get_overlapping_areas():
			_on_area_entered(area)
	else:
		_clear_contacts()


func _on_area_entered(area: Area3D) -> void:
	if _tracked and area is ControlTouchArea and not _contacts.has(area):
		_contacts.append(area)
		if area.exclusive:
			_queue_selection()
		else:
			area.touch(self)


func _on_area_exited(area: Area3D) -> void:
	if area is ControlTouchArea:
		_contacts.erase(area)
		area.untouch(self)
		if area == _exclusive:
			_exclusive = null
			_queue_selection()


func _queue_selection() -> void:
	if not _selection_queued:
		_selection_queued = true
		_select_exclusive.call_deferred()


func _select_exclusive() -> void:
	_selection_queued = false
	if not _tracked:
		return
	# Keep the selected key until the finger leaves it, avoiding boundary flicker.
	if is_instance_valid(_exclusive) and _exclusive.is_visible_in_tree():
		return
	var nearest := INF
	for area in _contacts:
		if not is_instance_valid(area) or not area.exclusive or not area.is_visible_in_tree():
			continue
		var distance := global_position.distance_squared_to(area.global_position)
		if distance < nearest:
			_exclusive = area
			nearest = distance
	if is_instance_valid(_exclusive):
		_exclusive.touch(self)


func _clear_contacts() -> void:
	for area in _contacts:
		if is_instance_valid(area):
			area.untouch(self)
	_contacts.clear()
	_exclusive = null


func _exit_tree() -> void:
	_clear_contacts()
