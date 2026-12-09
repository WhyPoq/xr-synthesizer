extends SceneTree

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func snapshot(synth: SynthInstrument) -> Dictionary:
	var result := {}
	for parameter in SynthPatch.RANGES: result[parameter] = synth.patch.get(parameter)
	return result

func _run() -> void:
	var learner := SynthInstrument.new()
	learner.polyphony = 4
	root.add_child(learner)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = learner
	tutorial.reference_note_seconds = 0.1
	root.add_child(tutorial)
	await process_frame
	await process_frame
	check(tutorial.get_node_or_null("ReferenceSynth") == null, "Reference synth should be idle until Listen")
	for entry in [[2, "wave"], [5, "filter"], [7, "pluck"]]:
		tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, entry[0]))
		learner.set_parameter(&"waveform", SynthPatch.Waveform.SQUARE)
		learner.set_parameter(&"output_gain", 0.23)
		var before := snapshot(learner)
		var held := learner.note_on(64)
		tutorial.listen()
		var reference := tutorial.get_node("ReferenceSynth") as SynthInstrument
		check(reference != null, "Listen must create a synth")
		check(reference.patch != learner.patch and reference.engine != learner.engine, "Reference state must be independent")
		check(reference.polyphony == learner.polyphony, "Reference headroom should match the learner synth")
		check(reference.audio_output.stream is AudioStreamGenerator, "Reference must render live using AudioStreamGenerator")
		check(reference.audio_output.engine == reference.engine, "Audio worker must use the reference engine")
		check(reference.audio_output.global_position.is_equal_approx(learner.audio_output.global_position), "Reference must use the same speaker position")
		var expected := SynthTutorialLessons.reference_patch(entry[1])
		for parameter in SynthPatch.RANGES:
			check(reference.patch.get(parameter) == expected.get(parameter), "Wrong reference preset setting: " + entry[1] + "/" + parameter)
		check(snapshot(learner) == before, "Listen changed learner settings")
		check(learner.engine.voices.any(func(voice): return voice.note_id == held and voice.held), "Listen released a learner-held note")
		await create_timer(0.06).timeout
		var waveform := reference.engine.get_waveform()
		var peak := 0.0
		for value in waveform: peak = maxf(peak, absf(value))
		check(peak > 0.001, "Live reference synth produced no signal: " + entry[1])
		learner.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
		check(reference.patch.waveform == expected.waveform, "Learner controls changed reference preset")
		tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 0))
		await process_frame
		check(tutorial.get_node_or_null("ReferenceSynth") == null and not is_instance_valid(reference), "Step changes must stop and remove the reference synth")
		learner.note_off(held)

	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 2))
	tutorial.listen()
	var first := tutorial.get_node("ReferenceSynth") as SynthInstrument
	await create_timer(0.08).timeout
	tutorial.listen()
	var second := tutorial.get_node("ReferenceSynth") as SynthInstrument
	check(first != second, "Replay should restart cleanly")
	await create_timer(0.06).timeout
	check(not is_instance_valid(first), "Replay left the old audio worker alive")
	check(tutorial._reference_note_id >= 0 and second.engine.voices.any(func(voice): return voice.held), "Old note timer interrupted a newer replay")
	await create_timer(0.08).timeout
	check(tutorial._reference_note_id == -1 and not second.engine.voices.any(func(voice): return voice.held), "Reference note was not released")
	await create_timer(0.55).timeout
	check(tutorial.get_node_or_null("ReferenceSynth") == null, "Reference audio worker must stop after the release tail")
	tutorial.listen()
	tutorial.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	check(tutorial.get_node_or_null("ReferenceSynth") == null, "Focus loss must stop the reference")
	tutorial.listen()
	tutorial.free()
	await process_frame
	check(not learner.is_queued_for_deletion(), "Destroying tutorial affected the learner synth")
	learner.free()
	check(not FileAccess.file_exists("res://resources/tutorial_samples/triangle.wav"), "Obsolete WAV remains")
	check(not FileAccess.file_exists("res://tests/generate_tutorial_samples.gd"), "Obsolete WAV generator remains")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"live_synth_presets": 3, "independent_audio_workers_verified": true,
		"replay_note_release_navigation_and_focus_verified": true}
	var output := FileAccess.open("res://tutorial_reference_validation.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print("LIVE_REFERENCE_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
