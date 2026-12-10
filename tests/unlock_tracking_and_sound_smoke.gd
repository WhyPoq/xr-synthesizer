extends SceneTree

var failures: Array[String] = []
var checks := 0

class TestHand:
	extends Node3D
	var pose_detector: HandPoseDetector
	# Deliberately wrong root position: detection must use the tracked palm.
	var drag_point: Node3D

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var origin := XROrigin3D.new()
	root.add_child(origin)
	origin.position = Vector3(1.2, 0.6, -0.8)
	origin.rotation.y = 0.7
	var hand := TestHand.new()
	origin.add_child(hand)
	var detector := HandPoseDetector.new()
	hand.add_child(detector)
	detector.set_process(false)
	hand.pose_detector = detector
	hand.drag_point = hand
	hand.position = Vector3(9, 9, 9)
	var tracker := XRHandTracker.new()
	detector.hand_tracker = tracker
	tracker.has_tracking_data = true
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
	var saved_scale := XRServer.world_scale
	XRServer.world_scale = 1.5
	var palm := Transform3D(Basis.IDENTITY, Vector3(0.1, 0.9, -0.3))
	tracker.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, palm)
	palm.origin *= XRServer.world_scale
	var zone := load("res://scenes/tutorial/module_unlock_zone.tscn").instantiate() as SynthModuleUnlockZone
	root.add_child(zone)
	zone.set_physics_process(false)
	zone.global_transform = origin.global_transform * XRServer.get_reference_frame() * palm
	zone.hands.append(hand)
	check(is_equal_approx(zone.cube_size, 0.05), "Unlock cube should start 5 cm wide")
	check(zone._material.roughness < 0.1 and zone._material.albedo_color.a < 0.2 and zone._material.clearcoat_enabled, "Cube should have a clear glossy glass finish")
	check(zone._visual.get_child_count() == 2 and zone._visual.get_node("GlassEdges").mesh.get_surface_count() == 1, "Glass edges must be batched into one mesh surface")
	zone._physics_process(0.1)
	check(zone.progress > 0.0, "Real tracker path did not find palm with translated/rotated origin and world scale")
	check(not zone.contains_hand(hand.global_position), "Fixture must distinguish palm from hand root")
	tracker.has_tracking_data = false
	zone._physics_process(0.1)
	check(zone.progress == 0.0, "Tracking loss must reset real tracker hold")
	tracker.has_tracking_data = true
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID)
	zone._physics_process(0.1)
	check(zone.progress == 0.0, "Untracked inferred palm must not unlock")
	# Any tracked joint should work without requiring palm tracking or a pose.
	var joint_transform := tracker.get_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM)
	for joint in XRHandTracker.HAND_JOINT_MAX:
		zone.reset_hold()
		tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, 0)
		tracker.set_hand_joint_flags(joint, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
		tracker.set_hand_joint_transform(joint, joint_transform)
		zone._physics_process(0.1)
		check(zone.progress > 0.0, "Tracked joint cannot activate cube: " + str(joint))
		tracker.set_hand_joint_flags(joint, 0)
	zone.reset_hold()
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
	for i in 10: zone._physics_process(0.1)
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, 0)
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_THUMB_TIP, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
	for i in 10: zone._physics_process(0.1)
	check(zone._completed, "Changing gesture on the same hand must not reset a continuous hold")
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_THUMB_TIP, 0)
	zone._completed = false
	zone.reset_hold()
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
	for i in 20: zone._physics_process(0.1)
	check(zone._completed, "Tracked palm held in cube did not complete unlock")
	XRServer.world_scale = saved_scale
	zone.free()
	origin.free()

	var sounds = SynthControlFeedback.SOUNDS
	var saved_sounds := {}
	for slot in ["button_press", "switch_toggle", "slider_move", "key_press", "key_release"]:
		saved_sounds[slot] = sounds.get(slot)
		sounds.set(slot, null)
	var silent := SynthControlFeedback.new()
	root.add_child(silent)
	silent.click(&"button")
	check(silent.play_count == 0 and not silent.playing, "An empty WAV slot must be silent")
	silent.free()
	# Use an existing imported WAV as a test fixture; no samples are generated.
	var fixture := load("res://assets/audio/unlock_complete.wav") as AudioStreamWAV
	for slot in saved_sounds:
		sounds.set(slot, fixture)
	check(SynthControlFeedback.sound_for(&"unknown") == null, "Unknown sound kinds must be silent")

	var button := load("res://scenes/controls/push_button.tscn").instantiate() as SynthButton
	root.add_child(button)
	button.set_active(true)
	check(button.get_node_or_null("ControlSound") == null, "Programmatic button state must be silent")
	button.press()
	var button_sound := button.get_node("ControlSound") as SynthControlFeedback
	check(button_sound.play_count == 1 and button_sound.stream != null, "Button press must click")
	check(button_sound.stream == fixture and is_equal_approx(button_sound.pitch_scale, 1.0), "Buttons play the assigned WAV at original pitch")
	button.press()
	check(button_sound.play_count == 2 and button.get_children().filter(func(n): return n is SynthControlFeedback).size() == 1, "Button must reuse its sound player")
	button.free()
	var toggle := load("res://scenes/controls/toggle_switch.tscn").instantiate() as SynthSwitch
	root.add_child(toggle)
	toggle.set_value(false)
	check(toggle.get_node_or_null("ControlSound") == null, "Initializing/applying switch state must be silent")
	toggle.toggle()
	var switch_sound := toggle.get_node("ControlSound") as SynthControlFeedback
	check(switch_sound.play_count == 1, "Toggling switch must click")
	toggle.set_value(toggle.value, true)
	check(switch_sound.play_count == 1, "Unchanged switch must be silent")
	toggle.free()
	var slider := load("res://scenes/controls/slider_large.tscn").instantiate() as SynthSlider
	root.add_child(slider)
	slider.set_value(0.1)
	check(slider.get_node_or_null("ControlSound") == null, "Programmatic slider changes must be silent")
	slider.set_value(0.2, true)
	var slider_sound := slider.get_node("ControlSound") as SynthControlFeedback
	check(slider_sound.play_count == 1, "Slider movement must sound")
	slider.set_value(0.3, true)
	check(slider_sound.play_count == 1 and slider_sound.playing, "Movement must sustain one loop without restarting")
	check(slider_sound.stream is AudioStreamWAV and slider_sound.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Slider must loop its assigned WAV")
	slider.set_value(0.30001, true)
	check(slider_sound.play_count == 1, "Tiny slider jitter must not restart the loop")
	slider_sound._process(0.08)
	check(not slider_sound.playing, "Slider loop stops when movement updates cease")
	slider.set_value(0.5, true)
	check(slider_sound.play_count == 2, "Movement restarts the loop after a pause")
	slider.grab_area.released.emit()
	check(not slider_sound.playing, "Releasing the slider stops the WAV immediately")
	slider.free()
	for kind in [&"button", &"switch", &"slider", &"key_press", &"key_release"]:
		var sample := SynthControlFeedback.sound_for(kind)
		check(sample == fixture and sample == SynthControlFeedback.sound_for(kind), "Controls share assigned imported WAV resources")

	# Exercise discovery on the actual scene, not just manually supplied hands.
	var main: Node = load("res://scenes/synthesizer.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var keys := main.find_children("*", "Node3D", true, false).filter(func(n): return n is SynthKeyboardKey)
	check(not keys.is_empty(), "Keyboard fixture must contain keys")
	var key := keys[0] as SynthKeyboardKey
	key._press()
	var key_sound := key.get_node("ControlSound") as SynthControlFeedback
	check(key_sound.play_count == 1 and key_sound.stream == fixture, "Keyboard press plays assigned WAV")
	key._press()
	check(key_sound.play_count == 1, "Held keyboard key must not repeat its click")
	key._release()
	check(key_sound.play_count == 2, "Keyboard release plays assigned WAV")
	key._release()
	check(key_sound.play_count == 2, "Repeated release must stay silent")
	var tutorials: Array = main.find_children("*", "Node3D", true, false).filter(func(n): return n is SynthTutorial)
	check(tutorials.size() == 1, "Actual main scene must contain tutorial")
	var tutorial := tutorials[0] as SynthTutorial
	tutorial.go_to_step(3)
	check(tutorial._unlock_zone.hands.size() == 2, "Actual scene did not discover both hand interactors")
	check(tutorial._unlock_zone.is_visible_in_tree(), "Unlock cube hidden by module gating")
	check(tutorial._unlock_zone.get_node("UnlockLabel").is_visible_in_tree(), "Unlock label hidden by module gating")
	for module_name in ["BaseFrequency", "LowPassFilter", "Envelope"]:
		for i in tutorial.lessons.size():
			if tutorial.lessons[i].get("unlock", "") == module_name:
				tutorial.go_to_step(i)
				break
		var target := tutorial._unlock_zone
		var actual_hand := target.hands[0]
		var actual_detector: HandPoseDetector = actual_hand.get("pose_detector")
		var actual_origin := main.get_node("XROrigin3D") as XROrigin3D
		var tracked := XRHandTracker.new()
		tracked.has_tracking_data = true
		tracked.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED)
		var tracking_position := (actual_origin.global_transform * XRServer.get_reference_frame()).affine_inverse() * target.global_position
		tracking_position /= XRServer.world_scale
		tracked.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY, tracking_position))
		var previous_tracker := actual_detector.hand_tracker
		actual_detector.hand_tracker = tracked
		for i in 20: target._physics_process(0.1)
		check(tutorial._unlocked_modules.has(module_name), "Actual scene tracker hold failed: " + module_name)
		check(tutorial.instrument.get_node(module_name + "/content").visible, "Actual scene module remained hidden: " + module_name)
		actual_detector.hand_tracker = previous_tracker
	for slot in saved_sounds: sounds.set(slot, saved_sounds[slot])
	main.free()
	await process_frame
	var report := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "real_tracker_path_tested": true, "quest_runtime_tested": false}
	var file := FileAccess.open("res://unlock_tracking_sound_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("UNLOCK_TRACKING_SOUND: ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
