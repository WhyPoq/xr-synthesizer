extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func bounds(label: Label3D) -> AABB:
	return label.transform * label.get_aabb()

func _run() -> void:
	for question in ["wave", "filter", "pluck"]:
		var patch := SynthTutorialLessons.reference_patch(question)
		for frequency in SynthPatch.BaseFrequency.values():
			patch.base_frequency = frequency
			check(SynthTutorialLessons.answer_matches(question, patch), question + " accepts every base frequency")
		patch.waveform = SynthPatch.Waveform.SQUARE
		check(not SynthTutorialLessons.answer_matches(question, patch), question + " still checks the waveform")
	var pluck := SynthTutorialLessons.reference_patch("pluck")
	for release in [0.01, 0.1, 0.4, 1.0, 5.0]:
		pluck.release_seconds = release
		check(SynthTutorialLessons.answer_matches("pluck", pluck), "Pluck accepts any Release")
	pluck.attack_seconds = 1.0
	check(not SynthTutorialLessons.answer_matches("pluck", pluck), "Pluck still checks Attack")
	for scene in ["slider_small", "slider_large"]:
		var slider := load("res://scenes/controls/" + scene + ".tscn").instantiate() as SynthSlider
		root.add_child(slider)
		for transformed in [false, true]:
			slider.rotation = Vector3(0.2, 0.4, 0.3) if transformed else Vector3.ZERO
			slider.scale = Vector3.ONE * (1.5 if transformed else 1.0)
			for logarithmic in [false, true]:
				slider.logarithmic = logarithmic
				slider.minimum = 10.0 if logarithmic else 0.0
				slider.maximum = 10000.0 if logarithmic else 1.0
				var middle := sqrt(slider.minimum * slider.maximum) if logarithmic else 0.5
				slider.set_value(middle)
				var start := slider.handle.position.y
				var hand := slider.handle.global_position + slider.global_basis.z.normalized() * 0.03
				slider._on_grabbed(hand)
				var near_hand := hand + slider.global_basis.y * 0.01
				slider._on_dragged(near_hand)
				var near_movement := slider.handle.position.y - start
				check(is_equal_approx(near_movement, 0.01), "Near drag retains normal speed")
				slider.set_value(middle)
				slider._on_grabbed(hand)
				var far_hand := hand + slider.global_basis.z.normalized() * slider.precision_distance
				slider._on_dragged(far_hand)
				check(is_equal_approx(slider.handle.position.y, start), "Pulling away does not jump")
				far_hand += slider.global_basis.y * 0.01
				slider._on_dragged(far_hand)
				check(is_equal_approx(slider.handle.position.y - start, near_movement * 0.5), "Pulling away halves speed in metres")
				var fine_y := slider.handle.position.y
				slider._on_dragged(near_hand)
				check(is_equal_approx(slider.handle.position.y, fine_y), "Returning toward the rail does not jump")
				slider._on_dragged(near_hand + slider.global_basis.y * 0.01)
				check(is_equal_approx(slider.handle.position.y - fine_y, 0.01), "Returning restores normal speed")
				# Overshooting a limit must not create a dead zone on reversal.
				slider._on_dragged(near_hand + slider.global_basis.y * 2.0)
				check(is_equal_approx(slider.value, slider.maximum), "Drag clamps to maximum")
				slider._on_dragged(near_hand + slider.global_basis.y * 1.99)
				check(slider.value < slider.maximum, "Reversing at an endpoint responds immediately")
		slider.free()
	var synth := SynthInstrument.new()
	synth.audio_enabled = false
	root.add_child(synth)
	var tutorial := load("res://scenes/modules/tutorial_screen.tscn").instantiate() as SynthTutorial
	tutorial.instrument = synth
	root.add_child(tutorial)
	await process_frame
	await process_frame
	for i in tutorial.lessons.size():
		tutorial.go_to_step(i)
		await process_frame
		await process_frame
		var lesson_id: String = tutorial.lessons[i].id
		var body_box := bounds(tutorial.body_label)
		var title_box := bounds(tutorial.title_label)
		check(title_box.position.y >= body_box.end.y + 0.002, lesson_id + " title and body are separated")
		check(title_box.end.y < bounds(tutorial.progress_label).position.y, lesson_id + " progress is above title")
		check(bounds(tutorial.progress_label).end.y <= 0.108, lesson_id + " progress keeps a margin from the top edge")
		check(body_box.position.y > -0.035, lesson_id + " body clears feedback")
		check(body_box.position.x >= -0.09 and body_box.end.x <= 0.09, lesson_id + " body fits width")
		check(tutorial.body_label.font_size >= 24, lesson_id + " body stays readable")
		if lesson_id in SynthTutorial.FINAL_INSTRUMENT_IDS:
			check(not tutorial.action_enabled(1) and not tutorial.hint_label.visible, lesson_id + " final recipe has no Hint action")
			check(tutorial.save_note_label.visible and tutorial.save_note_label.text.contains("Press Next"), lesson_id + " shows when its sound will be saved")
			var note_box := bounds(tutorial.save_note_label)
			check(body_box.position.y >= note_box.end.y + 0.002, lesson_id + " save note does not overlap settings")
			check(note_box.position.y > -0.035 and tutorial.save_note_label.font_size >= 24, lesson_id + " save note is readable and clears feedback")
		else:
			check(not tutorial.save_note_label.visible, lesson_id + " does not show the recipe save note")
		if tutorial.lessons[i].has("question"):
			check(tutorial.get_node("content/ButtonListen/ActionLabel").text.is_empty() and tutorial.action_enabled(2), lesson_id + " Listen label is blank while the action remains available")
		if tutorial.lessons[i].has("hint"):
			var original_font := tutorial.body_label.font_size
			var original_position := tutorial.body_label.position
			tutorial.perform_action(1)
			await process_frame
			await process_frame
			var hint_box := bounds(tutorial.hint_label)
			check(tutorial.hint_label.text.begins_with("Hint:\n"), lesson_id + " hint content begins on its own line")
			check(tutorial.body_label.font_size == original_font and tutorial.body_label.position == original_position, lesson_id + " hint does not move or resize body")
			check(bounds(tutorial.body_label).is_equal_approx(body_box), lesson_id + " hint does not reflow body")
			check(body_box.position.y >= hint_box.end.y + 0.002, lesson_id + " hint does not overlap body")
			check(hint_box.position.y > -0.035 and hint_box.position.x >= -0.09 and hint_box.end.x <= 0.09, lesson_id + " hint fits its area")
			check(tutorial.hint_label.font_size >= 28, lesson_id + " hint stays readable")
			tutorial._show_feedback("Not yet. Try again.", Color.WHITE)
			await process_frame
			check(bounds(tutorial.feedback_label).end.y < hint_box.position.y, lesson_id + " feedback does not overlap hint")
			tutorial.perform_action(1)
			check(tutorial.body_label.font_size == original_font and tutorial.body_label.position == original_position, lesson_id + " closing hint preserves layout")
	tutorial.free()
	synth.free()
	print("PRECISION_AND_LAYOUT_SMOKE: checks=", checks, " ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
