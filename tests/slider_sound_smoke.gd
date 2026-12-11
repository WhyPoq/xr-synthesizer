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

func _run() -> void:
	var import_settings := ConfigFile.new()
	check(import_settings.load("res://assets/audio/slider_loop.wav.import") == OK, "Slider WAV import settings exist")
	check(import_settings.get_value("params", "edit/normalize", false), "Quiet slider WAV is normalized on import")
	var source := SynthControlFeedback.sound_for(&"slider")
	check(source != null and source.get_length() > 0.1, "Slider has a long WAV assigned")
	for scene in ["slider_small", "slider_large"]:
		var slider := load("res://scenes/controls/" + scene + ".tscn").instantiate() as SynthSlider
		root.add_child(slider)
		var hand := Node3D.new()
		root.add_child(hand)
		slider.set_value(0.5)
		var start := slider.handle.global_position
		check(slider.grab_area.grab(hand, start), "Slider can be grabbed")
		check(slider.get_node_or_null("ControlSound") == null, "Holding without moving stays silent")
		var moving_hand := start + Vector3(0, 0.01, 0)
		slider.grab_area.move_grab(hand, moving_hand)
		var sound := slider.get_node("ControlSound") as SynthControlFeedback
		check(sound.playing and sound.play_count == 1, "Movement starts the WAV")
		check(sound.stream != source and sound.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Player loops a private copy of the assigned WAV")
		check(is_equal_approx(sound.volume_db, SynthControlFeedback.SOUNDS.slider_volume_db), "Slider uses the configured volume")
		var original_stream := sound.stream
		for i in 12:
			sound._process(0.03)
			moving_hand.y += 0.0002
			slider.grab_area.move_grab(hand, moving_hand)
		check(sound.playing and sound.play_count == 1 and sound.stream == original_stream, "Slow continuous movement does not restart the WAV")
		slider.grab_area.move_grab(hand, moving_hand)
		check(not sound.playing and slider.grab_area.holder == hand, "Stopping movement silences the WAV while still holding")
		moving_hand.y += 0.001
		slider.grab_area.move_grab(hand, moving_hand)
		check(sound.playing and sound.play_count == 2, "Resuming movement restarts the loop once")
		slider.grab_area.release(hand)
		check(not sound.playing and not sound.is_processing(), "Release stops sound immediately")
		slider.grab_area.grab(hand, moving_hand)
		moving_hand.y += 0.001
		slider.grab_area.move_grab(hand, moving_hand)
		await create_timer(0.12).timeout
		check(not sound.playing, "Missing movement updates stop the loop within the idle timeout")
		moving_hand.y += 0.001
		slider.grab_area.move_grab(hand, moving_hand)
		slider.hide()
		check(not sound.playing, "Hiding stops the slider sound immediately")
		slider.show()
		moving_hand.y += 0.001
		slider.grab_area.move_grab(hand, moving_hand)
		slider.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(not sound.playing, "Focus loss stops the slider sound immediately")
		slider.grab_area.release(hand)
		slider.free()
		hand.free()
	print("SLIDER_SOUND_SMOKE: checks=", checks, " ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
