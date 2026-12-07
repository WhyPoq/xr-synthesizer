class_name ControlGrabArea
extends Area3D

signal grabbed(world_position: Vector3)
signal moved(world_position: Vector3)
signal released

var holder: Node3D


func grab(hand: Node3D, world_position: Vector3) -> bool:
	if is_instance_valid(holder) or not is_visible_in_tree():
		return false
	holder = hand
	grabbed.emit(world_position)
	return true


func move_grab(hand: Node3D, world_position: Vector3) -> void:
	if holder == hand:
		moved.emit(world_position)


func release(hand: Node3D) -> void:
	if holder == hand:
		holder = null
		released.emit()
