extends SceneTree

var failures: Array[String] = []
var checks := 0
var answer_events: Array[bool] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func snapshot(instrument: SynthInstrument) -> Dictionary:
	var values := {}
	for parameter in SynthPatch.RANGES: values[parameter] = instrument.patch.get(parameter)
	return values

func _run() -> void:
	var instrument := SynthInstrument.new()
	instrument.name = "Synth"
	instrument.audio_enabled = false
	for entry in [["BaseFrequency", "base_frequency_module"], ["Oscillator", "oscillator_module"],
		["LowPassFilter", "low_pass_filter_module"], ["Envelope", "envelope_module"],
		["Volume", "volume_module"], ["Oscilloscope", "oscilloscope_module"],
		["Speaker", "speaker_module"], ["Keyboard", "keyboard_module"]]:
		var packed: PackedScene = load("res://scenes/modules/" + entry[1] + ".tscn")
		if packed == null:
			check(false, "Missing module: " + entry[0])
			quit(1)
			return
		var module := packed.instantiate()
		module.name = entry[0]
		instrument.add_child(module)
	root.add_child(instrument)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = instrument
	tutorial.answer_checked.connect(func(correct): answer_events.append(correct))
	root.add_child(tutorial)
	await process_frame
	await process_frame
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 0), "Tutorial must start at introduction")
	check(tutorial.scale.is_equal_approx(Vector3.ONE * 1.5), "Tutorial assembly must stay at scale 1.5")
	check(tutorial.get_node("content").get_child_count() == 4, "Tutorial needs exactly four buttons")
	var x_positions: Array[float] = []
	for name in ["ButtonLeft", "ButtonHint", "ButtonListen", "ButtonRight"]:
		x_positions.append(tutorial.get_node("content/" + name).position.x)
	check(is_zero_approx(x_positions[0] + x_positions[3]) and is_zero_approx(x_positions[1] + x_positions[2]), "Button row must be centered")
	check(is_equal_approx(x_positions[1] - x_positions[0], x_positions[3] - x_positions[2]), "Button spacing must be even")
	for module in ["Keyboard", "Oscillator", "Volume"]:
		check(instrument.get_node(module + "/content").visible, "Initial active module hidden: " + module)
	for module in ["BaseFrequency", "LowPassFilter", "Envelope"]:
		check(not instrument.get_node(module + "/content").visible, "Module unlocked too soon: " + module)
	check(not instrument.patch.filter_enabled and not instrument.patch.envelope_enabled, "Locked effects must not affect sound")
	check(not tutorial.action_enabled(0) and not tutorial.action_enabled(1) and not tutorial.action_enabled(2) and tutorial.action_enabled(3), "Introduction actions wrong")
	tutorial.perform_action(0)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 0), "Disabled Back must do nothing")
	tutorial.perform_action(3)
	check(instrument.get_node_or_null("Volume/TutorialPinchHint") == null, "Floating volume hint must be removed")
	tutorial.perform_action(3)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 2) and tutorial.action_enabled(1) and tutorial.action_enabled(2), "Wave question actions wrong")
	var before := snapshot(instrument)
	tutorial.listen()
	check(snapshot(instrument) == before, "Listening must not change the learner's patch")
	var live_reference := tutorial.get_node("ReferenceSynth") as SynthInstrument
	check(live_reference != null and live_reference.engine != instrument.engine and live_reference.patch != instrument.patch, "Reference must be a separate synth with its own patch and engine")
	check(live_reference.patch.waveform == SynthPatch.Waveform.TRIANGLE, "Reference synth must use the triangle preset")
	tutorial.submit()
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 2) and not tutorial.transitioning and answer_events.back() == false, "Wrong answer must stay on question")
	check(tutorial.feedback_label.text.contains("Try again"), "Incorrect answer feedback missing")
	tutorial.perform_action(1)
	check(tutorial.hint_label.text.to_lower().contains("triangle") and tutorial.body_label.text.replace("\u2060", "") == tutorial.lessons[SynthTutorialTestHelpers.lesson_index(tutorial, 2)].body, "Wave hint must give the answer without replacing the question")
	tutorial.perform_action(1)
	check(not tutorial.showing_hint, "Hint should toggle closed")
	var wave_buttons: SynthButtonGroup = instrument.get_node("Oscillator/content/ButtonGroup")
	wave_buttons.set_value(SynthPatch.Waveform.TRIANGLE, true)
	check(instrument.patch.waveform == SynthPatch.Waveform.TRIANGLE, "Physical wave controls must update the answer")
	tutorial.perform_action(3)
	check(tutorial.lessons[tutorial.step_index].get("unlock", "") == "BaseFrequency" and not tutorial.transitioning and tutorial.feedback_label.text == "Correct!", "Correct wave answer must advance immediately with feedback on the next step")
	await create_timer(0.06).timeout
	check(SynthTutorialTestHelpers.finish_unlock(tutorial), "Base Frequency requires a hand hold")
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 3) and instrument.get_node("BaseFrequency/content").visible, "Base Frequency did not unlock after wave question")
	check(not instrument.get_node("LowPassFilter/content").visible, "Filter unlocked before its lesson")
	tutorial.perform_action(3)
	check(SynthTutorialTestHelpers.finish_unlock(tutorial), "Filter requires a hand hold")
	check(instrument.get_node("LowPassFilter/content").visible and instrument.patch.filter_enabled, "Filter lesson must unlock and enable filter")
	check(instrument.get_node_or_null("LowPassFilter/TutorialPinchHint") == null, "Floating filter hint must be removed")
	tutorial.perform_action(3)
	var reference := SynthTutorialLessons.reference_patch("filter")
	instrument.apply_patch(reference)
	instrument.set_parameter(&"filter_cutoff_hz", 1500.0)
	check(SynthTutorialLessons.answer_matches("filter", instrument.patch), "Filter lower tolerance boundary should pass")
	instrument.set_parameter(&"filter_cutoff_hz", 2500.0)
	check(SynthTutorialLessons.answer_matches("filter", instrument.patch), "Filter upper tolerance boundary should pass")
	instrument.set_parameter(&"filter_cutoff_hz", 2501.0)
	check(not SynthTutorialLessons.answer_matches("filter", instrument.patch), "Filter beyond tolerance should fail")
	instrument.set_parameter(&"filter_cutoff_hz", 2000.0)
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.TRIANGLE)
	check(not SynthTutorialLessons.answer_matches("filter", instrument.patch), "Filter question must check wave as well as slider")
	tutorial.perform_action(1)
	check(tutorial.hint_label.text.contains("2,000") and tutorial.hint_label.text.contains("Saw") and tutorial.body_label.text.replace("\u2060", "") == tutorial.lessons[SynthTutorialTestHelpers.lesson_index(tutorial, 5)].body, "Filter hint must reveal target settings beside the question")
	before = snapshot(instrument)
	tutorial.listen()
	check(snapshot(instrument) == before, "Filter sample changed learner settings")
	instrument.apply_patch(reference)
	tutorial.submit()
	check(tutorial.lessons[tutorial.step_index].get("unlock", "") == "Envelope" and tutorial.feedback_label.text == "Correct!", "Correct filter answer must advance immediately")
	await create_timer(0.06).timeout
	check(SynthTutorialTestHelpers.finish_unlock(tutorial), "Envelope requires a hand hold")
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 6) and instrument.get_node("Envelope/content").visible and instrument.patch.envelope_enabled, "Envelope did not unlock")
	tutorial.perform_action(3)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 7) and instrument.patch.waveform == SynthPatch.Waveform.SINE and not instrument.patch.filter_enabled, "Pluck supplied settings not applied")
	check(is_equal_approx(instrument.patch.release_seconds, SynthTutorialLessons.PLUCK_RELEASE), "Pluck release should be supplied")
	instrument.set_parameter(&"sustain_level", 0.8)
	tutorial.submit()
	check(not tutorial.transitioning and tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 7), "Non-pluck sustain must fail")
	tutorial.perform_action(1)
	check(tutorial.hint_label.text.contains("0.30") and tutorial.hint_label.text.contains("0.01") and tutorial.hint_label.text.contains("20%"), "Pluck hint incomplete")
	reference = SynthTutorialLessons.reference_patch("pluck")
	instrument.apply_patch(reference)
	instrument.set_parameter(&"attack_seconds", 0.12)
	instrument.set_parameter(&"decay_seconds", 0.5)
	instrument.set_parameter(&"sustain_level", 0.4)
	instrument.set_parameter(&"release_seconds", 0.6)
	check(SynthTutorialLessons.answer_matches("pluck", instrument.patch), "Generous pluck tolerance boundary should pass")
	instrument.set_parameter(&"attack_seconds", 0.2)
	check(not SynthTutorialLessons.answer_matches("pluck", instrument.patch), "Slow attack should fail pluck")
	instrument.apply_patch(reference)
	before = snapshot(instrument)
	tutorial.listen()
	check(snapshot(instrument) == before, "Pluck sample changed learner settings")
	tutorial.submit()
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 8) and tutorial.feedback_label.text == "Correct!", "Correct pluck answer must advance immediately")
	await create_timer(0.06).timeout
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 8), "Pluck answer did not advance to pad")
	for title in ["pad", "pluck", "bass"]:
		check(tutorial.title_label.text.to_lower().contains(title), "Recipe missing: " + title)
		check(tutorial.body_label.text.contains("Attack:") and tutorial.body_label.text.contains("Decay:") and tutorial.body_label.text.contains("Sustain:") and tutorial.body_label.text.contains("Release:"), "Recipe should show all envelope settings")
		check(not tutorial.action_enabled(2), "Listen should be inactive on free experiment slides")
		tutorial.perform_action(3)
	check(tutorial.lessons[tutorial.step_index].get("complete", false), "Tutorial has no completion state")
	check(not tutorial.action_enabled(3) and tutorial.action_enabled(0), "Completion actions wrong")
	tutorial.perform_action(0)
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 10), "Back from completion should return to bass")
	var grab: ControlGrabArea = instrument.get_node("LowPassFilter/content/SliderLarge/GrabArea")
	var hand := Node3D.new()
	root.add_child(hand)
	check(grab.grab(hand, grab.global_position), "Unlocked filter should be grabbable")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
	await process_frame
	check(grab.holder == null and grab.collision_layer == 0, "Relocking must release active grabs and disable collision")
	check(not instrument.patch.filter_enabled and not instrument.patch.envelope_enabled, "Back to introduction must bypass locked effects")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 2))
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.TRIANGLE)
	tutorial.submit()
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
	await create_timer(0.06).timeout
	check(tutorial.step_index == SynthTutorialTestHelpers.lesson_index(tutorial, 0), "Stale correct-answer timer must not advance after navigation")
	for question in SynthTutorialLessons.REFERENCE_QUESTIONS:
		check(SynthTutorialLessons.answer_matches(question, SynthTutorialLessons.reference_patch(question)), "Reference preset must match its question: " + question)
	var main: PackedScene = load("res://scenes/synthesizer.tscn")
	check(main != null, "Main synthesizer scene no longer loads")
	if main:
		var main_instance := main.instantiate()
		var integrated := main_instance.get_node("content/TutorialScreen") as SynthTutorial
		check(integrated.instrument == main_instance.get_node("content/Synth"), "Main scene does not bind tutorial to instrument")
		main_instance.free()
	tutorial.free()
	instrument.free()
	hand.free()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"lessons": SynthTutorialLessons.steps().size() - 1, "questions": 3, "buttons": 4, "live_reference_presets": 3,
		"filter_tolerance_hz": 500, "quest_runtime_tested": false}
	var output := FileAccess.open("res://tutorial_validation.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print("TUTORIAL_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
