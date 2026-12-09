extends Area3D

@export var pose_detector: HandPoseDetector
@export var drag_point: Node3D
@export var grab_gesture: String = "Index Pinch"

var _held: ControlGrabArea
var _pinching: bool = false
var _used_pinch: bool = false

@onready var touch_detector: FingerTouchDetector = $TouchDetector


func _ready() -> void:
	pose_detector.pose_started.connect(_on_pose_started)
	pose_detector.pose_ended.connect(_on_pose_ended)


func _physics_process(_delta: float) -> void:
	var tracker := pose_detector.hand_tracker
	if not tracker or not tracker.has_tracking_data or not (
		tracker.get_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM)
		& XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED):
		touch_detector.set_tracking(false)
		_release()
		_pinching = false
		_used_pinch = false
		return
	var finger_tracked := bool(
		tracker.get_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP)
		& XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
	touch_detector.set_tracking(finger_tracked)
	if _pinching and not _used_pinch and finger_tracked:
		_grab(get_overlapping_areas())
	if is_instance_valid(_held):
		if not _held.is_visible_in_tree():
			_release()
			return
		# The fingertip selects the control; the palm drives its movement.
		_held.move_grab(self, drag_point.global_position)


func _grab(areas: Array[Area3D]) -> void:
	var nearest := INF
	for area in areas:
		var target := area as ControlGrabArea
		if not target or is_instance_valid(target.holder) or not target.is_visible_in_tree():
			continue
		var distance := global_position.distance_squared_to(area.global_position)
		if distance < nearest:
			_held = target
			nearest = distance
	if is_instance_valid(_held):
		_used_pinch = _held.grab(self, drag_point.global_position)
		if not _used_pinch:
			_held = null


func _release() -> void:
	if is_instance_valid(_held):
		_held.release(self)
	_held = null


func _on_pose_started(pose_name: String) -> void:
	if pose_name == grab_gesture:
		_pinching = true
		_used_pinch = false


func _on_pose_ended(pose_name: String) -> void:
	if pose_name == grab_gesture:
		_pinching = false
		_used_pinch = false
		_release()


func _exit_tree() -> void:
	_release()
