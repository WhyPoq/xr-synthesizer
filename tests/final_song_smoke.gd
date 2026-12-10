extends SceneTree

const ENSEMBLE = preload("res://scripts/synth/midi_ensemble.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func index_for(tutorial: SynthTutorial, id: String) -> int:
	for i in tutorial.lessons.size():
		if tutorial.lessons[i].id == id: return i
	return -1

func _run() -> void:
	var main := load("res://scenes/synthesizer.tscn").instantiate() as Node3D
	main.get_node("XROrigin3D").free()
	var synth := main.get_node("content/Synth") as SynthInstrument
	synth.audio_enabled = false
	var tutorial := main.get_node("content/TutorialScreen") as SynthTutorial
	var panel := synth.get_node("PlayPanel") as SynthMidiPanel
	panel.step_midi = panel.step_midi.duplicate(true)
	root.add_child(main)
	await process_frame
	await process_frame
	tutorial._unlocked_modules = {"BaseFrequency": true, "LowPassFilter": true, "Envelope": true}
	for path in panel.step_midi.final_files():
		check(SynthMidiClip.new().load_file(path), "Final MIDI parses: " + path)
	var expected: Array[SynthPatch] = []
	# These intentionally differ from the suggestions: play the learner's sounds.
	for i in SynthTutorial.FINAL_INSTRUMENT_IDS.size():
		var id: String = SynthTutorial.FINAL_INSTRUMENT_IDS[i]
		tutorial.go_to_step(index_for(tutorial, id))
		synth.set_parameter(&"waveform", i)
		synth.set_parameter(&"filter_cutoff_hz", 900.0 + i * 1200.0)
		synth.set_parameter(&"release_seconds", 0.1 + i * 0.1)
		expected.append(synth.capture_patch())
	tutorial.go_to_step(index_for(tutorial, "complete"))
	check(tutorial.created_instruments.size() == 3, "Leaving recipes remembers three sounds in memory")
	check(panel.can_play_final(), "Three assigned MIDIs and created sounds enable the finale")
	check(tutorial.body_label.text.contains("all 3 instruments"), "Final screen explains combined playback")
	check(tutorial.get_node("content/ButtonListen/ActionLabel").text == "Play", "Final screen has a Play action")
	for i in expected.size():
		var id: String = SynthTutorial.FINAL_INSTRUMENT_IDS[i]
		check(tutorial.created_instruments[id] != synth.patch, "Saved sound is an independent memory snapshot")
		for parameter in SynthPatch.RANGES:
			check(tutorial.created_instruments[id].get(parameter) == expected[i].get(parameter), "Captured parameter: " + id + "/" + parameter)
	var live := synth.capture_patch()
	tutorial.perform_action(2)
	check(panel.is_playing() and panel.playback_light.active, "Final-screen Play starts the combined song")
	check(panel._ensemble.parts.size() == 3 and not synth.engine.is_midi_playing(), "Finale uses three separate sounds")
	check(panel._ensemble_output == null, "Headless fixture does not start audio hardware")
	var mixer = panel._ensemble
	for i in 3:
		check(mixer.parts[i].patch != tutorial.created_instruments[SynthTutorial.FINAL_INSTRUMENT_IDS[i]], "Running sound has its own patch")
		check(mixer.parts[i].patch.waveform == expected[i].waveform, "Each part uses the correct saved instrument")
	var latest_first_note := 0.0
	for part in mixer.parts:
		for event in part._clip.events:
			if event.status & 0xf0 == 0x90 and event.data2 > 0:
				latest_first_note = maxf(latest_first_note, event.seconds)
				break
	var rendered_frames := maxi(2400, ceili((latest_first_note + 0.1) * mixer.sample_rate))
	var samples: PackedVector2Array = mixer.render(rendered_frames)
	check(samples.size() == rendered_frames, "Mixer renders one shared output buffer")
	var peak := 0.0
	for sample in samples: peak = maxf(peak, absf(sample.x))
	check(peak > 0.000001 and peak <= 1.0, "Final song produces audible, bounded PCM")
	for part in mixer.parts:
		check(part.frame_position == mixer.frame_position and part._midi_start == 0, "All MIDI parts share the same sample clock")
		check(part._next_id > 0, "Every final MIDI part dispatches notes")
	for parameter in SynthPatch.RANGES:
		check(synth.patch.get(parameter) == live.get(parameter), "Final playback preserves live controls: " + parameter)
	panel.play_button.press()
	tutorial.perform_action(2)
	check(panel._ensemble == mixer and mixer.frame_position == rendered_frames, "Repeated Play cannot restart any part")
	panel.stop_button.press()
	check(not panel.is_playing() and panel._ensemble == null and not panel.playback_light.active, "Stop clears every final part and indicator")
	panel.play()
	panel.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not panel.is_playing() and panel._ensemble == null, "Focus loss stops all final parts")
	# Visiting and revising a recipe updates only that in-memory sound.
	tutorial.go_to_step(index_for(tutorial, "pad"))
	check(synth.patch.waveform == expected[0].waveform and synth.patch.filter_cutoff_hz == expected[0].filter_cutoff_hz, "Going Back restores the learner's pad")
	synth.set_parameter(&"filter_cutoff_hz", 777.0)
	tutorial.go_to_step(index_for(tutorial, "complete"))
	check(tutorial.created_instruments["pad"].filter_cutoff_hz == 777.0, "Leaving a revised recipe updates its memory snapshot")
	check(tutorial.created_instruments["lead"].filter_cutoff_hz == expected[1].filter_cutoff_hz, "Revising pad preserves the other instruments")
	# Missing final assignments must not fall back to the old single-track route.
	var bass_path := panel.step_midi.final_bass_midi
	panel.step_midi.final_bass_midi = ""
	check(not panel.can_play_final(), "An incomplete arrangement is unavailable")
	panel.step_midi.final_bass_midi = bass_path
	panel.play()
	# Render quickly at a low test rate through the last part and its release tail.
	mixer = panel._ensemble
	mixer.sample_rate = 100.0
	var longest := 0.0
	for part in mixer.parts:
		part.sample_rate = 100.0
		longest = maxf(longest, part._clip.duration + part.patch.release_seconds)
	mixer.render(ceili((longest + 1.0) * 100.0))
	panel._process(0.0)
	check(not panel.is_playing() and panel._ensemble == null and not panel.playback_light.active, "All parts and their release tails finish before the light turns off")
	# Exercise the real audio-worker setup and shutdown once.
	synth.audio_enabled = true
	panel.play()
	check(panel._ensemble_output != null and panel._ensemble_output.engine == panel._ensemble, "Final playback has one shared audio worker")
	await create_timer(0.1).timeout
	var final_output := panel._ensemble_output
	tutorial.go_to_step(index_for(tutorial, "bass"))
	check(not panel.is_playing() and panel._ensemble_output == null and not final_output.is_inside_tree(), "Going Back stops and joins the final audio worker")
	await process_frame
	check(not is_instance_valid(final_output), "Final output is freed after stopping")
	main.free()
	await process_frame
	var fresh := load("res://scenes/modules/tutorial_screen.tscn").instantiate() as SynthTutorial
	check(fresh.created_instruments.is_empty(), "A fresh tutorial has no persisted learner presets")
	fresh.free()
	# Allow the audio server to release the button-click playbacks from this fixture.
	await create_timer(0.1).timeout
	print("FINAL_SONG_SMOKE: checks=", checks, " ", "PASS" if failures.is_empty() else failures)
	quit.call_deferred(0 if failures.is_empty() else 1)
