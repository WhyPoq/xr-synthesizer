extends SceneTree

var failures: Array[String] = []
var checks := 0
var answers := {"count": 0}

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	root.add_child(instrument)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = instrument
	tutorial.answer_checked.connect(func(_correct): answers.count += 1)
	root.add_child(tutorial)
	await process_frame
	await process_frame
	var next_label: Label3D = tutorial.get_node("content/ButtonRight/ActionLabel")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 2))
	check(next_label.text == "Submit", "New questions must require Submit")
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
	tutorial.submit()
	tutorial.perform_action(0)
	tutorial.perform_action(3)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 2) and next_label.text == "Submit", "Visiting or answering incorrectly must not complete a question")
	for pair in [[2, "wave"], [5, "filter"], [7, "pluck"]]:
		var index: int = SynthTutorialTestHelpers.lesson_index(tutorial, pair[0])
		tutorial.go_to_step(index)
		check(next_label.text == "Submit", "Uncompleted question lost Submit: " + pair[1])
		instrument.apply_patch(SynthTutorialLessons.reference_patch(pair[1]))
		tutorial.perform_action(3)
		check(tutorial.step_index == index + 1 and tutorial.feedback_label.text == "Correct!", "Correct question did not advance immediately: " + pair[1])
		tutorial.perform_action(0)
		check(tutorial.step_index == index and next_label.text == "Next", "Completed question must show Next when revisited: " + pair[1])
		check(tutorial.action_enabled(1) and tutorial.action_enabled(2), "Completed questions must retain Hint and Listen")
		tutorial.perform_action(1)
		check(tutorial.hint_label.visible and tutorial.body_label.text.replace("\u2060", "") == tutorial.lessons[index].body, "Review hint must keep the question visible")
		tutorial.perform_action(2)
		check(tutorial.get_node_or_null("ReferenceSynth") is SynthInstrument, "Review Listen must still play the reference synth")
		instrument.set_parameter(&"waveform", SynthPatch.Waveform.SQUARE)
		var previous_answers: int = answers.count
		tutorial.perform_action(3)
		check(tutorial.step_index == index + 1 and not tutorial.transitioning, "Review Next must advance immediately regardless of current settings")
		check(answers.count == previous_answers, "Review Next must not regrade the answer")
		tutorial.perform_action(0)
		check(next_label.text == "Next", "Completion status must survive repeated Back navigation")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "completed_questions_reviewable_without_resubmission": true}
	tutorial.free()
	instrument.free()
	var output := FileAccess.open("res://tutorial_review_validation.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print("TUTORIAL_REVIEW_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
