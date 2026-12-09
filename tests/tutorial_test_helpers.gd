class_name SynthTutorialTestHelpers
extends RefCounted

static func lesson_index(tutorial: SynthTutorial, original_index: int) -> int:
	var id: String = SynthTutorialLessons.LESSON_IDS[original_index]
	for i in tutorial.lessons.size():
		if tutorial.lessons[i].get("id", "") == id: return i
	return -1

static func finish_unlock(tutorial: SynthTutorial) -> bool:
	var marker := tutorial._unlock_zone
	if not is_instance_valid(marker): return false
	var previous := tutorial.step_index
	for i in 20:
		marker.update_hold(0.1, {1: marker.global_position})
	if tutorial.step_index != previous or not tutorial.action_enabled(3): return false
	tutorial.perform_action(3)
	return tutorial.step_index == previous + 1
