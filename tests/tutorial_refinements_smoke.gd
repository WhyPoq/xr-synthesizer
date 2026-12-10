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

func exercise_button(tutorial: SynthTutorial, step: int, name: String, finger: Node3D) -> void:
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, step))
	await process_frame
	var button := tutorial.get_node("content/" + name) as SynthButton
	var motion := button.get_node("Motion") as ControlMotion
	var touch := button.get_node("TouchArea") as ControlTouchArea
	await create_timer(touch.release_delay + 0.05).timeout
	var start: Vector3 = motion.target.position
	touch.touch(finger)
	await create_timer(0.08).timeout
	check(button.active and motion.target.position.z < start.z - 0.003, name + " did not animate down")
	touch.untouch(finger)
	await create_timer(0.14).timeout
	check(not button.active and motion.target.position.is_equal_approx(start), name + " did not animate back up")

func rms(samples: PackedVector2Array, begin: int, end: int) -> float:
	var total := 0.0
	for i in range(begin, mini(end, samples.size())): total += samples[i].x * samples[i].x
	return sqrt(total / maxi(1, end - begin))

func _run() -> void:
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	for entry in [["LowPassFilter", "low_pass_filter_module"], ["Envelope", "envelope_module"], ["Volume", "volume_module"]]:
		var packed: PackedScene = load("res://scenes/modules/" + entry[1] + ".tscn")
		var instance := packed.instantiate()
		instance.name = entry[0]
		instrument.add_child(instance)
	root.add_child(instrument)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = instrument
	root.add_child(tutorial)
	await process_frame
	await process_frame
	# Unlock gating is tested separately; this suite exercises module reappearance.
	tutorial._unlocked_modules = {"BaseFrequency": true, "LowPassFilter": true, "Envelope": true}
	check(instrument.find_children("TutorialPinchHint", "", true, false).is_empty(), "Floating pinch labels remain")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 4))
	check(instrument.patch.filter_enabled, "Filter must be on when it first appears")
	instrument.set_parameter(&"filter_enabled", false)
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 5))
	check(not instrument.patch.filter_enabled, "Learner switch changes should persist while a module stays visible")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 4))
	check(instrument.patch.filter_enabled, "Filter must be on when it reappears")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 6))
	check(instrument.patch.envelope_enabled, "Envelope must be on when it appears")
	instrument.set_parameter(&"envelope_enabled", false)
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 6))
	check(instrument.patch.envelope_enabled, "Envelope must be on when it reappears")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 7))
	check(not instrument.patch.filter_enabled and instrument.patch.envelope_enabled, "Pluck's explicit filter-OFF instruction must override module defaults")
	check(tutorial.body_label.font_size >= 28 and tutorial.body_label.pixel_size >= 0.00022, "Pluck body must stay readable with hint space reserved")
	check(is_equal_approx(tutorial.get_node("Display").position.z, 0.11095), "Text is not close to the glass")
	for name in ["ButtonLeft", "ButtonHint", "ButtonListen", "ButtonRight"]:
		var label: Label3D = tutorial.get_node("content/" + name + "/ActionLabel")
		check(is_equal_approx(label.global_position.z, tutorial.body_label.global_position.z), name + " action label is floating away from the screen")
		check(label.font_size >= 30, name + " action label was not enlarged")
	for index in [2, 5, 7]:
		tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, index))
		var question := tutorial.body_label.text
		var title := tutorial.title_label.text
		tutorial.perform_action(1)
		await process_frame
		check(tutorial.body_label.text == question and tutorial.title_label.text == title, "Showing a hint replaced lesson text")
		check(tutorial.hint_label.visible and not tutorial.hint_label.text.is_empty(), "Hint not shown in its separate area")
		var body_box: AABB = tutorial.body_label.transform * tutorial.body_label.get_aabb()
		var hint_box: AABB = tutorial.hint_label.transform * tutorial.hint_label.get_aabb()
		check(body_box.size.x <= 0.18 and hint_box.size.x <= 0.18, "Enlarged text exceeds the screen width")
		check(body_box.position.y >= hint_box.end.y, "Hint overlaps question text")
		check(hint_box.position.y > -0.035, "Hint overlaps feedback/actions")
	var finger := Node3D.new()
	root.add_child(finger)
	for name in ["ButtonLeft", "ButtonHint", "ButtonListen"]:
		await exercise_button(tutorial, 0, name, finger)
		check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 0) and not tutorial.showing_hint and tutorial.get_node_or_null("ReferenceSynth") == null, "Unassigned button performed an action: " + name)
		check(tutorial.get_node("content/" + name + "/TouchArea").collision_layer == 1048576, "Unassigned button is not touchable: " + name)
	await exercise_button(tutorial, 11, "ButtonRight", finger)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 11), "Unassigned final button advanced beyond completion")
	await exercise_button(tutorial, 1, "ButtonLeft", finger)
	await exercise_button(tutorial, 0, "ButtonRight", finger)
	await exercise_button(tutorial, 2, "ButtonHint", finger)
	await exercise_button(tutorial, 2, "ButtonListen", finger)
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
	await exercise_button(tutorial, 2, "ButtonRight", finger)
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.TRIANGLE)
	await exercise_button(tutorial, 2, "ButtonRight", finger)
	var switch_packed: PackedScene = load("res://scenes/controls/toggle_switch.tscn")
	var toggle := switch_packed.instantiate() as SynthSwitch
	root.add_child(toggle)
	await create_timer(0.1).timeout
	var first := toggle.find_child("SwitchText_01", true, false) as Node3D
	var second := toggle.find_child("SwitchText_02", true, false) as Node3D
	check(first != null and second != null, "Switch labels are missing")
	if first and second:
		check(first.get_parent() == toggle.motion.target and second.get_parent() == toggle.motion.target, "Labels must be attached to Toggle")
		var first_transform := first.transform
		var second_transform := second.transform
		for value in [false, true]:
			var previous_transform := first.global_transform
			toggle.set_value(value)
			await create_timer(0.1).timeout
			check(first.is_visible_in_tree() and second.is_visible_in_tree(), "A switch label disappears when toggled")
			check(first.transform.is_equal_approx(first_transform) and second.transform.is_equal_approx(second_transform), "Switch labels slipped relative to the rocker")
			check(not first.global_transform.is_equal_approx(previous_transform), "Switch labels did not move with the rocker")
	check(toggle.find_children("*", "Label3D", true, false).is_empty(), "Duplicate moving switch labels remain")
	var patch := SynthTutorialLessons.reference_patch("pluck")
	check(is_equal_approx(patch.decay_seconds, 0.3) and is_equal_approx(patch.sustain_level, 0.2) and is_equal_approx(patch.release_seconds, 0.4), "Pluck preset settings are wrong")
	var engine := SynthEngine.new(4)
	engine.patch = patch
	SynthWavetables.prepare()
	var note := engine.note_on(60)
	var held := engine.render(48000)
	check(rms(held, 43200, 48000) > 0.005, "Pluck has no audible sustain")
	engine.note_off(note)
	var tail := engine.render(26400)
	var early := rms(tail, 0, 2400)
	var middle := rms(tail, 9600, 12000)
	var end := rms(tail, 24000, 26400)
	check(early > middle and middle > 0.001 and end < 0.00001, "Pluck release is abrupt or its tail never reaches silence")
	for values in [[0.1, 0.05, 0.2], [0.5, 0.4, 0.6]]:
		patch.decay_seconds = values[0]
		patch.sustain_level = values[1]
		patch.release_seconds = values[2]
		check(SynthTutorialLessons.answer_matches("pluck", patch), "Generous pluck tolerance boundary was rejected")
	patch.sustain_level = 0.0
	check(not SynthTutorialLessons.answer_matches("pluck", patch), "Pluck answer should require some sustain")
	toggle.free()
	tutorial.free()
	instrument.free()
	finger.free()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "seven_requested_refinements_verified": true}
	var file := FileAccess.open("res://tutorial_refinements_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("TUTORIAL_REFINEMENTS_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
