extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var main := load("res://scenes/synthesizer.tscn").instantiate() as Node3D
	var synth := main.get_node("content/Synth") as SynthInstrument
	var tutorial := main.get_node("content/TutorialScreen") as SynthTutorial
	var panel := synth.get_node("PlayPanel") as SynthMidiPanel
	check(panel.instrument == synth and panel.tutorial == tutorial, "Panel bindings")
	# Playback behavior uses a known note-bearing fixture, independent of WIP exports.
	panel.step_midi = panel.step_midi.duplicate(true)
	panel.step_midi.midi_by_step["lead"] = "res://resources/midi/midi2.mid"
	check(not synth.has_node("Speaker/content/TestMidi"), "Speaker has no MIDI controls")
	# Exercise the real panel and tutorial without starting XR or audio hardware.
	main.get_node("XROrigin3D").free()
	synth.audio_enabled = false
	root.add_child(main)
	await process_frame
	await process_frame
	check(not panel.playback_light.active and panel.playback_light._material.albedo_color.is_equal_approx(Color(0.35, 0.35, 0.35)), "Playback light starts gray")
	for lesson in tutorial.lessons:
		check(panel.step_midi.midi_by_step.has(lesson.id), "Mapping missing: " + lesson.id)
	for path in panel.step_midi.midi_by_step.values():
		if not path.is_empty():
			check(SynthMidiClip.new().load_file(path), "Invalid MIDI: " + path)
	panel.play_button.press()
	check(synth.engine.is_midi_playing() and panel.play_button.active, "Play starts MIDI")
	check(panel.playback_light.active, "Playback light activates with Play")
	await create_timer(0.2).timeout
	check(panel.playback_light._material.albedo_color.is_equal_approx(Color(1, 0.85, 0)), "Playback light turns yellow")
	synth.engine.render(256)
	var original_start := synth.engine._midi_start
	var original_cursor := synth.engine._midi_cursor
	var original_clip := synth.engine._clip
	for i in 3: panel.play_button.press()
	check(synth.engine._midi_start == original_start and synth.engine._midi_cursor == original_cursor and synth.engine._clip == original_clip, "Repeated Play leaves active playback uninterrupted")
	var live_note := synth.note_on(60)
	panel.stop_button.press()
	check(not synth.engine.is_midi_playing() and not panel.play_button.active, "Stop ends MIDI")
	check(synth.engine._notes[live_note].held, "Stop preserves manually held notes")
	check(panel.stop_button.active, "Stop animates when pressed")
	var stop_motion := panel.stop_button.motion
	await create_timer(0.25).timeout
	check(not panel.playback_light.active and panel.playback_light._material.albedo_color.is_equal_approx(Color(0.35, 0.35, 0.35)), "Playback light returns to gray on Stop")
	check(not panel.stop_button.active, "Programmatic Stop releases after a visible pulse")
	check(stop_motion.target.position.is_equal_approx(stop_motion._rest + stop_motion.inactive_offset), "Stop cap returns to rest")
	var finger := Area3D.new()
	root.add_child(finger)
	var stop_touch := panel.stop_button.get_node("TouchArea") as ControlTouchArea
	stop_touch.touch(finger)
	await create_timer(0.15).timeout
	check(panel.stop_button.active, "Stop stays down while touched, even when idle")
	check(stop_motion.target.position.is_equal_approx(stop_motion._rest + stop_motion.active_offset), "Stop cap moves down")
	stop_touch.untouch(finger)
	stop_touch.release_area.area_exited.emit(finger)
	await create_timer(0.08).timeout
	check(not panel.stop_button.active, "Stop releases when the finger leaves")
	stop_touch.touch(finger)
	check(not panel.stop_button.active, "Stop ignores a second touch during the release delay")
	stop_touch.untouch(finger)
	await create_timer(stop_touch.release_delay + 0.05).timeout
	# A quick tap must remain visible for the minimum press time.
	stop_touch.touch(finger)
	stop_touch.untouch(finger)
	stop_touch.release_area.area_exited.emit(finger)
	check(panel.stop_button.active, "Quick Stop tap still animates")
	await create_timer(0.2).timeout
	check(not panel.stop_button.active, "Quick Stop tap returns to rest")
	finger.free()
	panel.play()
	check(synth.engine.is_midi_playing() and synth.engine._midi_start == synth.engine.frame_position, "Play works again after Stop")
	tutorial.go_to_step(1)
	check(not synth.engine.is_midi_playing(), "Step change stops MIDI")
	check(not panel.playback_light.active, "Step change resets playback light")
	for i in tutorial.lessons.size():
		if tutorial.lessons[i].id == "bass":
			tutorial.go_to_step(i)
	check(panel.current_midi_file() == panel.step_midi.midi_by_step["bass"], "Step ID selects MIDI")
	panel.play()
	check(synth.engine._clip != null, "Selected clip plays")
	# Finish quickly by rendering at a lower sample rate.
	synth.engine.sample_rate = 100.0
	synth.engine.render(ceili(synth.engine._clip.duration * 100.0) + 1)
	panel._process(0.0)
	check(not panel.play_button.active and not panel.is_processing(), "Natural completion clears Play")
	check(not panel.playback_light.active, "Natural completion resets playback light")
	panel.play_button.press()
	check(synth.engine.is_midi_playing() and panel.playback_light.active, "Play works again after natural completion")
	var previous_path := panel.step_midi.default_midi_file
	for i in tutorial.lessons.size():
		tutorial.go_to_step(i)
		var assigned: String = panel.step_midi.midi_by_step.get(tutorial.lessons[i].id, "")
		if not assigned.is_empty(): previous_path = assigned
		check(panel.is_visible_in_tree() and panel.play_button.is_visible_in_tree(), "Panel available on every step")
		check(panel.current_midi_file() == previous_path, "Empty steps inherit the previous MIDI")
		panel.play_button.press()
		check(panel.is_playing(), "Play works on every step including unlocks and the finale")
		panel.stop()
	# Missing IDs also inherit when navigating backwards from a later song.
	panel.step_midi = panel.step_midi.duplicate(true)
	panel.step_midi.midi_by_step.erase("volume_wave")
	tutorial.go_to_step(1)
	check(panel.current_midi_file() == panel.step_midi.midi_by_step["intro"], "Back navigation inherits by lesson order")
	tutorial.lessons.push_front({"id": "unmapped", "title": "Unmapped", "body": "", "stage": 0})
	tutorial.go_to_step(0)
	panel.play()
	check(panel.current_midi_file() == panel.step_midi.default_midi_file and synth.engine.is_midi_playing(), "Unmapped first step plays the default MIDI")
	tutorial.lessons.reverse()
	for i in tutorial.lessons.size():
		if tutorial.lessons[i].id == "bass":
			tutorial.go_to_step(i)
	check(panel.current_midi_file() == panel.step_midi.midi_by_step["bass"], "Mapping survives reordered steps")
	main.free()
	print("MIDI_PANEL_SMOKE: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
