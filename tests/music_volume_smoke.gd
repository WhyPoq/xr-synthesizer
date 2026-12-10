extends SceneTree

const MusicVolume = preload("res://scripts/synth/music_volume.gd")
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
	var original_volume := MusicVolume.get_volume()
	MusicVolume.set_volume(1.0)
	var main := load("res://scenes/synthesizer.tscn").instantiate() as Node3D
	main.get_node("XROrigin3D").free()
	var synth := main.get_node("content/Synth") as SynthInstrument
	synth.audio_enabled = false
	var tutorial := main.get_node("content/TutorialScreen") as SynthTutorial
	tutorial.reference_note_seconds = 5.0
	var panel := synth.get_node("PlayPanel") as SynthMidiPanel
	root.add_child(main)
	await process_frame
	await process_frame
	var volume := synth.get_node("Volume/content/SliderLarge") as SynthSlider
	var music_bus := AudioServer.get_bus_index(&"Music")
	check(music_bus > 0 and AudioServer.get_bus_send(music_bus) == &"Master", "Music has its own bus feeding Master")
	check(synth.audio_output.bus == &"Music", "Live keyboard and ordinary panel MIDI use the Music bus")
	check(volume.value == 1.0, "Volume slider reflects the music level")
	var captured := synth.capture_patch()
	volume.set_value(0.25, true)
	check(is_equal_approx(MusicVolume.get_volume(), 0.25), "Slider changes the shared music level")
	check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.25)), "Music bus applies the requested gain")
	for parameter in SynthPatch.RANGES:
		check(synth.patch.get(parameter) == captured.get(parameter), "Changing music volume leaves sound settings unchanged: " + parameter)
	# A second control reflects the same global volume without a SynthInstrument parent.
	var mirror_module := load("res://scenes/modules/volume_module.tscn").instantiate() as Node3D
	root.add_child(mirror_module)
	var mirror := mirror_module.get_node("content/SliderLarge") as SynthSlider
	check(is_equal_approx(mirror.value, 0.25), "A newly added volume control reflects the current level")
	mirror.set_value(0.6, true)
	check(is_equal_approx(volume.value, 0.6), "Both volume controls stay synchronized")
	synth.apply_patch(SynthTutorialLessons.reference_patch("pluck"))
	check(is_equal_approx(volume.value, 0.6), "Applying a patch does not change music volume")
	MusicVolume.set_volume(NAN)
	check(is_equal_approx(volume.value, 0.6), "Invalid music levels are ignored")
	# Muting music must not mute or reconfigure effects.
	volume.set_value(0.0, true)
	check(AudioServer.is_bus_mute(music_bus), "Zero volume fully mutes Music")
	check(not AudioServer.is_bus_mute(0), "Zero music volume does not mute Master")
	panel.play_button.press()
	check(panel.is_playing(), "Muting music does not stop or restart its MIDI timeline")
	var button_sound := panel.play_button.get_node("ControlSound") as SynthControlFeedback
	check(button_sound.bus == &"Master", "Button WAVs stay outside the Music bus")
	var effect_volume := button_sound.volume_db
	var slider_sound := volume.get_node("ControlSound") as SynthControlFeedback
	check(slider_sound.bus == &"Master", "Slider WAVs stay outside the Music bus")
	for zone in tutorial._unlock_zones.values():
		check(zone._sound.bus == &"Master" and zone._complete_sound.bus == &"Master", "Unlock charge and completion WAVs stay outside Music")
	volume.set_value(0.4, true)
	check(not AudioServer.is_bus_mute(music_bus) and panel.is_playing(), "Raising volume unmutes music without restarting playback")
	check(button_sound.volume_db == effect_volume, "Music volume does not change effect gain")
	panel.stop()
	tutorial.go_to_step(index_for(tutorial, "wave_question"))
	tutorial.listen()
	check(tutorial._reference_synth.audio_output.bus == &"Music", "Question samples use the Music bus")
	var reference := tutorial._reference_synth
	volume.set_value(0.15, true)
	check(tutorial._reference_synth == reference, "Volume changes preserve the active question sample")
	check(is_equal_approx(MusicVolume.get_volume(), 0.15), "The music level changes while a question sample is active")
	tutorial._unlocked_modules = {"BaseFrequency": true, "LowPassFilter": true, "Envelope": true}
	for i in SynthTutorial.FINAL_INSTRUMENT_IDS.size():
		tutorial.go_to_step(index_for(tutorial, SynthTutorial.FINAL_INSTRUMENT_IDS[i]))
		volume.set_value(0.2 + i * 0.2, true)
	tutorial.go_to_step(index_for(tutorial, "complete"))
	for patch in tutorial.created_instruments.values():
		check(patch.output_gain == synth.patch.output_gain, "Recipes do not capture different music-volume levels")
	synth.audio_enabled = true
	panel.play()
	check(panel._ensemble_output != null and panel._ensemble_output.bus == &"Music", "The three-part final song uses the Music bus")
	var mixer := panel._ensemble
	var final_output := panel._ensemble_output
	volume.set_value(0.0, true)
	check(panel._ensemble == mixer and panel._ensemble_output == final_output and AudioServer.is_bus_mute(music_bus), "Zero volume mutes the active final song without rebuilding it")
	volume.set_value(0.75, true)
	check(panel._ensemble == mixer and not AudioServer.is_bus_mute(music_bus), "Raising volume restores all final parts together")
	tutorial.go_to_step(index_for(tutorial, "bass"))
	check(is_equal_approx(volume.value, 0.75), "Restoring a remembered instrument preserves master music volume")
	mirror_module.free()
	main.free()
	MusicVolume.set_volume(original_volume)
	await create_timer(0.1).timeout
	print("MUSIC_VOLUME_SMOKE: checks=", checks, " ", "PASS" if failures.is_empty() else failures)
	quit.call_deferred(0 if failures.is_empty() else 1)
