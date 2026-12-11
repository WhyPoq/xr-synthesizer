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
	var synth := SynthInstrument.new()
	synth.audio_enabled = false
	root.add_child(synth)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = synth
	tutorial.answer_feedback_seconds = 0.08
	root.add_child(tutorial)
	await process_frame
	await process_frame
	tutorial.go_to_step(2)
	var question := tutorial.body_label.text
	tutorial.submit()
	check(tutorial.feedback_label.visible and tutorial.feedback_label.text.contains("Try again"), "Incorrect feedback must be shown")
	tutorial.perform_action(1)
	await create_timer(0.12).timeout
	check(not tutorial.feedback_label.visible and tutorial.feedback_label.text.is_empty(), "Incorrect feedback must disappear")
	check(tutorial.step_index == 2 and tutorial.body_label.text == question and tutorial.hint_label.visible, "Feedback timeout must preserve question and hint")
	tutorial.submit()
	await create_timer(0.05).timeout
	tutorial.submit()
	await create_timer(0.05).timeout
	check(tutorial.feedback_label.visible, "A new answer must restart feedback duration")
	await create_timer(0.06).timeout
	check(not tutorial.feedback_label.visible, "Repeated feedback never expired")
	tutorial.submit()
	tutorial.listen()
	await create_timer(0.12).timeout
	check(not tutorial.feedback_label.visible and tutorial.feedback_label.text.is_empty(), "Listening must not add feedback or prevent answer feedback from expiring")
	tutorial.go_to_step(0)
	check(not tutorial.feedback_label.visible, "Navigation must clear feedback")
	tutorial.go_to_step(2)
	synth.set_parameter(&"waveform", SynthPatch.Waveform.TRIANGLE)
	tutorial.submit()
	check(tutorial.step_index == 3 and tutorial.feedback_label.visible and tutorial.feedback_label.text == "Correct!", "Correct feedback must appear on next step immediately")
	await create_timer(0.12).timeout
	check(not tutorial.feedback_label.visible and tutorial.step_index == 3, "Correct feedback timeout must not navigate again")
	tutorial.free()
	synth.free()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "default_feedback_seconds": 2.0}
	var file := FileAccess.open("res://tutorial_feedback_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("TUTORIAL_FEEDBACK_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
