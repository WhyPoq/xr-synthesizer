class_name ControlTouchArea
extends Area3D

signal activated
signal released

@export var release_area: Area3D
@export_range(0.0, 1.0, 0.01) var release_delay: float = 0.18
@export var exclusive: bool = false
@export_range(0.0, 0.01, 0.0005) var press_depth: float = 0.0

var _fingers: Dictionary = {}
var _nearby: Dictionary = {}
var _armed: bool = true
var _release_timer: Timer


func _ready() -> void:
	set_physics_process(false)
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
	if press_depth > 0.0:
		set_physics_process(true)
		_update_pressure()
	elif first and _armed:
		_armed = false
		activated.emit()


func _physics_process(_delta: float) -> void:
	_update_pressure()


func _update_pressure() -> void:
	var amount := 0.0
	var hit_shape := get_node("CollisionShape3D") as CollisionShape3D
	var front: float = hit_shape.position.z + hit_shape.shape.size.z * 0.5
	for finger in _fingers:
		var collider: CollisionShape3D
		for child in finger.get_children():
			if child is CollisionShape3D and not child.disabled:
				collider = child
				break
		if collider == null:
			# Explicit calls without a physical collider represent a full press.
			amount = 1.0
			continue
		var local := global_transform.affine_inverse() * collider.global_transform
		# Project the finger's nearest surface onto the control's press axis.
		# This accounts for hand rotation, collider radius, and panel scale.
		var row := Vector3(local.basis.x.z, local.basis.y.z, local.basis.z.z)
		var reach := 0.0
		if collider.shape is CapsuleShape3D:
			reach = collider.shape.radius * row.length() + (collider.shape.height * 0.5 - collider.shape.radius) * absf(row.y)
		elif collider.shape is SphereShape3D:
			reach = collider.shape.radius * row.length()
		elif collider.shape is BoxShape3D:
			reach = row.abs().dot(collider.shape.size * 0.5)
		amount = maxf(amount, clampf((front - (local.origin.z - reach)) / press_depth, 0.0, 1.0))
	if _armed and amount >= 1.0:
		_armed = false
		activated.emit()


func untouch(finger: Node3D) -> void:
	if _fingers.erase(finger) and _fingers.is_empty():
		set_physics_process(false)
		if not release_area:
			_armed = true
		else:
			_schedule_rearm()
		released.emit()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and not _fingers.is_empty():
		_fingers.clear()
		set_physics_process(false)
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
