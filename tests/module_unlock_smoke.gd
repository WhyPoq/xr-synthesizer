extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var zone := load("res://scenes/tutorial/module_unlock_zone.tscn").instantiate() as SynthModuleUnlockZone
	root.add_child(zone)
	zone.set_physics_process(false)
	var events := {"count": 0}
	zone.unlocked.connect(func(): events.count += 1)
	check(zone.get_node("UnlockLabel").text == "Unlock", "Unlock label missing")
	check(zone.get_node("UnlockLabel").position.y > zone.cube_size * zone.growth_multiplier * 0.5, "Unlock label must sit above the grown cube")
	check(zone._visual.get_child(0).mesh is BoxMesh, "Unlock target must be a cube")
	check(zone._material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and zone._material.albedo_color.a < 0.6, "Square is not semi-transparent")
	for i in 5: zone.update_hold(0.1, {1: zone.global_position})
	check(is_equal_approx(zone.progress, 0.25), "Hold timing is wrong")
	check(is_equal_approx(zone._visual.scale.x, 1.25), "Cube must grow substantially while holding")
	zone.update_hold(0.1, {1: zone.global_position + Vector3(0.2, 0, 0)})
	check(zone.progress == 0.0, "Leaving square must reset hold")
	zone.update_hold(2.0, {1: zone.global_position})
	check(zone.progress < 0.1 and events.count == 0, "A stalled frame must not unlock a module")
	zone.reset_hold()
	for i in 10: zone.update_hold(0.1, {1: zone.global_position})
	zone.update_hold(0.1, {2: zone.global_position})
	check(zone.progress < 0.1, "Two hands must not combine partial holds")
	zone.update_hold(0.1, {})
	check(zone.progress == 0.0, "Lost tracking must reset hold")
	for i in 5: zone.update_hold(0.1, {1: zone.global_position})
	zone.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	zone.update_hold(0.1, {1: zone.global_position})
	check(zone.progress == 0.0, "Focus loss must reset and pause hold")
	zone.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	for i in 5: zone.update_hold(0.1, {1: zone.global_position})
	zone.hide()
	check(zone.progress == 0.0, "Hiding square must cancel progress")
	zone.show()
	for i in 19: zone.update_hold(0.1, {1: zone.global_position})
	check(events.count == 0 and zone.progress < 1.0, "Unlock must require two full seconds")
	zone.update_hold(0.1, {1: zone.global_position})
	check(events.count == 1, "Two-second hold did not unlock")
	zone.update_hold(0.1, {1: zone.global_position})
	check(events.count == 1, "Unlock signal fired more than once")
	zone.free()
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	for pair in [["BaseFrequency", "base_frequency_module"], ["LowPassFilter", "low_pass_filter_module"], ["Envelope", "envelope_module"]]:
		var packed: PackedScene = load("res://scenes/modules/" + pair[1] + ".tscn")
		var node := packed.instantiate()
		node.name = pair[0]
		instrument.add_child(node)
	root.add_child(instrument)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = instrument
	root.add_child(tutorial)
	await process_frame
	await process_frame
	check(tutorial.lessons.size() == 15, "Three unlock steps must be inserted")
	check(tutorial.progress_label.text == "1 / 14", "Lesson counter must include unlock steps")
	tutorial.go_to_step(2)
	instrument.apply_patch(SynthTutorialLessons.reference_patch("wave"))
	tutorial.submit()
	check(tutorial.lessons[tutorial.step_index].get("unlock", "") == "BaseFrequency", "Wave question should lead to the Base Frequency unlock step")
	for pair in [["BaseFrequency", "base_frequency"], ["LowPassFilter", "low_pass"], ["Envelope", "envelope"]]:
		var module_name: String = pair[0]
		if tutorial.lessons[tutorial.step_index].get("unlock", "") != module_name:
			for i in tutorial.lessons.size():
				if tutorial.lessons[i].get("unlock", "") == module_name:
					tutorial.go_to_step(i)
					break
		var unlock_index := tutorial.step_index
		var content: Node3D = instrument.get_node(module_name + "/content")
		check(not content.visible and not tutorial.action_enabled(3), "Module unlocked or Next enabled before hand hold: " + module_name)
		tutorial._buttons[3].press()
		check(tutorial.step_index == unlock_index, "Next bypassed unlock: " + module_name)
		var marker := tutorial._unlock_zone
		check(marker != null and marker.get_parent() == instrument.get_node(module_name), "Unlock square must appear beside the locked module")
		if marker == null: continue
		check(is_zero_approx(marker.position.x) and is_zero_approx(marker.position.y) and marker.position.z - marker.cube_size * marker.growth_multiplier * 0.5 > 0.15 and marker.position.z < 0.22 and marker.is_visible_in_tree(), "Cube must be centered in front of module with space to grow")
		for i in 19: marker.update_hold(0.1, {1: marker.global_position})
		check(not content.visible and tutorial.step_index == unlock_index, "Module unlocked too early")
		marker.update_hold(0.1, {1: marker.global_position})
		check(content.visible and tutorial.step_index == unlock_index and tutorial.action_enabled(3), "Hold should unlock module and await Next on the unlock screen")
		check(tutorial._unlock_zone == null, "Square should disappear after unlocking")
		check(tutorial._buttons[3].get_node("ActionLabel").text == "Next", "Unlocked screen must offer Next")
		await process_frame
		await process_frame
		check(tutorial.step_index == unlock_index, "Unlock advanced without pressing Next")
		marker.unlocked.emit()
		check(tutorial.step_index == unlock_index and content.visible, "Repeated completion event corrupted the completed unlock screen")
		if module_name == "LowPassFilter": check(instrument.patch.filter_enabled, "New filter must be on")
		if module_name == "Envelope": check(instrument.patch.envelope_enabled, "New envelope must be on")
		tutorial._buttons[3].press()
		check(tutorial.lessons[tutorial.step_index].id == pair[1], "Next should open the new module's explanation exactly once")
		marker.unlocked.emit()
		check(tutorial.lessons[tutorial.step_index].id == pair[1], "Late unlock callback skipped the module explanation")
		tutorial.perform_action(0)
		check(tutorial.step_index == unlock_index and tutorial._unlock_zone == null and tutorial.action_enabled(3), "Completed unlock should not require another hold")
		check(content.visible, "Reviewing completed unlock must keep its module active")
		tutorial.perform_action(3)
		check(content.visible, "Next should work when reviewing a completed unlock")
	# Directly opening a later lesson must never make an unearned module usable.
	tutorial._unlocked_modules.erase("Envelope")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 6))
	check(not instrument.get_node("Envelope/content").visible and not instrument.patch.envelope_enabled, "Lesson navigation bypassed the hand unlock")
	for i in tutorial.lessons.size():
		if tutorial.lessons[i].get("unlock", "") == "Envelope": tutorial.go_to_step(i); break
	var cancelled := tutorial._unlock_zone
	for i in 10: cancelled.update_hold(0.1, {1: cancelled.global_position})
	tutorial.go_to_step(0)
	cancelled.update_hold(0.1, {1: cancelled.global_position})
	check(not tutorial._unlocked_modules.has("Envelope"), "Leaving an unlock step must cancel the hold")
	tutorial.free()
	instrument.free()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "continuous_hold_seconds": 2.0, "unlock_steps": 3, "quest_runtime_tested": false}
	var output := FileAccess.open("res://module_unlock_validation.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print("MODULE_UNLOCK_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
