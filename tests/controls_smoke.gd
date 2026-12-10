extends SceneTree

var changes: int = 0

class IndexModifier:
	extends SkeletonModifier3D
	var tip_position := Vector3(0.04, 0, 0)

	func _process_modification_with_delta(_delta: float) -> void:
		get_skeleton().set_bone_pose_position(1, tip_position)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(_check_scene())
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	for module in ["volume_module", "low_pass_filter_module", "envelope_module", "filter_envelope_module", "base_frequency_module", "oscillator_module", "speaker_module", "oscilloscope_module"]:
		instrument.add_child(load("res://scenes/modules/%s.tscn" % module).instantiate())
	root.add_child(instrument)
	assert(_check_module_layout(instrument))
	instrument.parameter_changed.connect(func(_name, _value): changes += 1)
	assert(await _check_buttons(instrument))
	assert(await _check_touch(instrument))
	assert(await _check_midi_button(instrument))
	assert(await _check_keyboard())
	var count := 0
	for node in instrument.find_children("*", "Node3D", true, false):
		if not node is SynthSlider:
			continue
		var slider := node as SynthSlider
		if slider.has_node("MusicVolumeBinding"): continue
		count += 1
		var parameter: StringName = slider.get_node("ParameterBinding").parameter
		assert(slider.grab_area.global_position.is_equal_approx(slider.handle.global_position))
		assert(is_equal_approx(slider.value, instrument.patch.get(parameter)))
		slider.set_value(slider.minimum, true)
		assert(is_equal_approx(instrument.patch.get(parameter), slider.minimum))
		slider.set_value(slider.maximum, true)
		assert(is_equal_approx(instrument.patch.get(parameter), slider.maximum))
		assert(slider.label.text == slider.value_format % (slider.maximum * slider.display_scale))
		var middle := lerpf(slider.minimum, slider.maximum, 0.3)
		instrument.set_parameter(parameter, middle)
		assert(is_equal_approx(slider.value, middle))
	assert(count == 9)
	var volume := instrument.get_node("Volume/content/SliderLarge") as SynthSlider
	var mirror := load("res://scenes/controls/slider_large.tscn").instantiate() as SynthSlider
	var binding := preload("res://scripts/synth/music_volume_binding.gd").new()
	mirror.add_child(binding)
	instrument.add_child(mirror)
	var volume_events: Array = []
	var music_volume = preload("res://scripts/synth/music_volume.gd")
	music_volume.watch_volume(func(value): volume_events.append(value))
	var before := changes
	mirror.set_value(0.25, true)
	assert(changes == before)
	assert(is_equal_approx(volume.value, 0.25))
	assert(volume.label.text == "25 %")
	instrument.set_parameter(&"filter_cutoff_hz", 440.0)
	assert(volume_events.size() == 2) # Initial value plus the volume edit only.
	music_volume.set_volume(9.0)
	assert(music_volume.get_volume() == 1.0)
	assert(mirror.value == 1.0)
	music_volume.set_volume(NAN)
	assert(music_volume.get_volume() == 1.0)
	var snapshot := instrument.patch.duplicate(true) as SynthPatch
	volume.set_value(0.5, true)
	assert(snapshot.output_gain == 0.5)
	var independent := SynthInstrument.new()
	independent.audio_enabled = false
	root.add_child(independent)
	assert(independent.patch.output_gain == 0.5)
	volume.set_value(0.75, true)
	assert(independent.patch.output_gain == 0.5)
	independent.free()
	instrument.rotation.z = 0.7
	instrument.scale = Vector3.ONE * 1.5
	assert(await _check_hand(volume))
	instrument.free()
	print("PASS: module layout, keyboard chords and release, hidden controls, button groups, switches, lights, parameter bindings, and palm dragging")
	quit()


func _check_scene() -> bool:
	var world := load("res://scenes/synthesizer.tscn").instantiate() as Node3D
	for side in ["left", "right"]:
		var hand := world.get_node("XROrigin3D/" + side)
		var input := hand.find_child("HandInteractor", true, false)
		assert(input.pose_detector == hand.get_node("HandPoseController"))
		assert(input.pose_detector.hand_tracker_name == "/user/hand_tracker/" + side)
		assert(input.drag_point == hand)
		var attachment := input.get_parent() as BoneAttachment3D
		assert(attachment != null)
		assert(attachment.bone_name == side.capitalize() + "IndexTip")
		assert(input.position == Vector3.ZERO)
		assert(is_equal_approx(input.get_node("CollisionShape3D").shape.radius, 0.025))
		assert(is_equal_approx(input.get_node("TouchDetector/CollisionShape3D").shape.radius, 0.006))
		var touch_shape := input.get_node("TouchDetector/CollisionShape3D") as CollisionShape3D
		assert(touch_shape.shape is CapsuleShape3D)
		assert(is_equal_approx(touch_shape.shape.height, 0.028))
		assert(touch_shape.position.is_equal_approx(Vector3(0, -0.008, 0)))
	var detector_count := 0
	for node in world.find_children("*", "Node", true, false):
		if node is HandPoseDetector:
			detector_count += 1
	assert(detector_count == 2)
	var keyboard := world.get_node("content/Synth/Keyboard") as Node3D
	assert(keyboard.position.is_equal_approx(Vector3(0.16417474, -0.26935378, 0.31345913)))
	world.free()
	return true


func _check_module_layout(instrument: SynthInstrument) -> bool:
	for module in instrument.get_children():
		assert(module.get_script() == null)
		assert(module.get_child_count() == 2)
		assert(module.has_node("base") and module.has_node("content"))
		var content := module.get_node("content") as Node3D
		for node in module.find_children("*", "Node", true, false):
			if node is ControlTouchArea or node is SynthParameterBinding or node is SynthButtonGroup:
				assert(content.is_ancestor_of(node))
		content.hide()
		for node in content.find_children("*", "Node3D", true, false):
			assert(not node.is_visible_in_tree())
		assert(module.get_node("base").is_visible_in_tree())
		content.show()
	return true


func _check_buttons(instrument: SynthInstrument) -> bool:
	assert(instrument.patch.base_frequency == SynthPatch.BaseFrequency.MIDDLE)
	assert(instrument.patch.waveform == SynthPatch.Waveform.SINE)
	for name in ["BaseFrequency", "Oscillator"]:
		var group := instrument.get_node(name + "/content/ButtonGroup") as SynthButtonGroup
		var parameter: StringName = group.get_node("ParameterBinding").parameter
		for index in range(group._buttons.size()):
			group._buttons[index].press()
			assert(instrument.patch.get(parameter) == index)
			assert(typeof(group.value) == TYPE_INT)
			for other in range(group._buttons.size()):
				assert(group._buttons[other].active == (other == index))
				var light := group._buttons[other].get_parent().get_node("IndicatorLight") as SynthIndicatorLight
				assert(light.active == (other == index))
		var before := changes
		group._selected.press()
		assert(changes == before)
	# Updates from data also select exactly one button and quantize enum values.
	instrument.set_parameter(&"base_frequency", 0.4)
	instrument.set_parameter(&"waveform", 2.8)
	assert(instrument.patch.base_frequency == SynthPatch.BaseFrequency.LOW)
	assert(instrument.patch.waveform == SynthPatch.Waveform.SQUARE)
	assert(instrument.get_node("BaseFrequency/content/ButtonGroup/Low/Button").active)
	assert(instrument.get_node("Oscillator/content/ButtonGroup/Square/Button").active)
	var cutoff := instrument.patch.filter_cutoff_hz
	instrument.set_parameter(&"filter_enabled", 0.0)
	instrument.set_parameter(&"envelope_enabled", 0.0)
	assert(typeof(instrument.patch.filter_enabled) == TYPE_BOOL)
	assert(not instrument.patch.filter_enabled)
	assert(not instrument.patch.envelope_enabled)
	assert(instrument.patch.filter_cutoff_hz == cutoff)
	var filter_switch := instrument.get_node("LowPassFilter/content/Switch") as SynthSwitch
	filter_switch.toggle()
	filter_switch.toggle()
	filter_switch.toggle() # Interrupt tweens; only the last state should win.
	assert(instrument.patch.filter_enabled)
	var on_light := instrument.get_node("LowPassFilter/content/IndicatorLight") as SynthIndicatorLight
	await on_light._tween.finished
	await process_frame
	for node in instrument.find_children("*", "Node3D", true, false):
		if node is SynthIndicatorLight:
			var color: Color = node.on_color if node.active else node.off_color
			assert(node._material.albedo_color.is_equal_approx(color))
			assert(node._material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL)
			assert(node._material.emission_enabled)
			assert(node._material.emission.is_equal_approx(node._emission_color()))
			assert(node._material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
			if not node.glow_when_off:
				assert(node.off_color.r < 0.2)
			assert(node.find_child("Lens", true, false).material_override == node._material)
		if node is SynthButton or node is SynthSwitch:
			var motion: ControlMotion = node.motion
			var active: bool = node.active if node is SynthButton else node.value
			var destination := motion._rest + (motion.active_offset if active else motion.inactive_offset)
			assert(motion.target.get_indexed(motion.property).is_equal_approx(destination))
			assert(motion.duration == 0.06)
			if node is SynthButton:
				assert(is_equal_approx(motion.inactive_offset.z, 0.002))
				assert(is_equal_approx(motion.active_offset.z, -0.0045))
			else:
				for label_name in ["SwitchText_01", "SwitchText_02"]:
					var label := node.find_child(label_name, true, false) as Node3D
					assert(label != null and label.visible)
					assert(label.get_parent() == motion.target)
	assert(filter_switch.motion.target.get_child_count() == 3) # Indicator and both labels move with the rocker.
	var off_light := instrument.get_node("Envelope/content/IndicatorLight") as SynthIndicatorLight
	assert(off_light._material.albedo_color.is_equal_approx(Color.RED))
	assert(on_light._material.albedo_color.is_equal_approx(Color.GREEN))
	assert(on_light._material != off_light._material)
	assert(off_light._material.emission.r > 0.0)
	assert(on_light._material.emission.g > 0.0)
	return true


func _check_midi_button(instrument: SynthInstrument) -> bool:
	var switch := instrument.get_node("FilterEnvelope/content/Switch") as SynthSwitch
	var volume_attack := instrument.patch.attack_seconds
	var volume_enabled := instrument.patch.envelope_enabled
	instrument.set_parameter(&"filter_envelope_enabled", false)
	switch.toggle()
	assert(instrument.patch.filter_envelope_enabled and instrument.patch.envelope_enabled == volume_enabled)
	assert(instrument.patch.attack_seconds == volume_attack)
	var button := instrument.get_node("Speaker/content/TestMidi") as SynthButton
	var area := button.get_node("TouchArea") as ControlTouchArea
	var cap := button.motion.target as MeshInstance3D
	var frame := button.find_child("Frame", true, false) as MeshInstance3D
	var cap_bounds := cap.global_transform * cap.get_aabb()
	var frame_bounds := frame.global_transform * frame.get_aabb()
	assert(cap_bounds.position.z < frame_bounds.end.z) # Idle cap still intersects its housing.
	var finger := _make_touch_finger()
	var away := button.global_position + Vector3(0.2, 0, 0.1)
	finger.global_position = away
	await _settle()
	var contact := Vector3(cap_bounds.get_center().x, cap_bounds.get_center().y, cap_bounds.end.z + 0.012)
	finger.global_position = contact
	await _settle()
	assert(finger.get_overlapping_areas().has(area))
	assert(instrument.engine.is_midi_playing() and button.active)
	instrument.engine.render(480)
	assert(instrument.engine._notes.size() == 4)
	await _settle()
	assert(instrument.engine.is_midi_playing()) # Remaining inside cannot toggle twice.
	finger.global_position = area.global_position + Vector3(0, 0, 0.03)
	await _settle()
	assert(area._fingers.is_empty() and not area._armed)
	finger.global_position = contact
	await _settle()
	assert(instrument.engine.is_midi_playing()) # Small tracking jitter does not stop playback.
	finger.global_position = away
	await _settle()
	await create_timer(area.release_delay + 0.05).timeout
	finger.global_position = contact
	await _settle()
	assert(not instrument.engine.is_midi_playing() and not button.active)
	finger.global_position = away
	await _settle()
	button.press()
	instrument.engine.render(425000)
	await process_frame
	assert(not button.active and not instrument.get_node("Speaker/content/MidiLight").active)
	finger.free()
	return true


func _check_touch(instrument: SynthInstrument) -> bool:
	var control := instrument.get_node("LowPassFilter/content/Switch") as SynthSwitch
	var area := control.get_node("TouchArea") as ControlTouchArea
	var first := _make_touch_finger()
	var second := _make_touch_finger()
	first.global_position = area.global_position + Vector3(1, 0, 0)
	second.global_position = first.global_position
	await _settle()
	var initial := instrument.patch.filter_enabled
	# The back of the capsule can touch even when the fingertip itself is below the switch.
	first.global_position = area.global_position + Vector3(0, -0.025, 0)
	await _settle()
	assert(instrument.patch.filter_enabled != initial)
	await _settle()
	assert(instrument.patch.filter_enabled != initial) # Holding does not repeat.
	# Crossing the activation edge without leaving the outer area is not a new press.
	first.global_position += control.global_basis.x * 0.021
	await _settle()
	assert(area._fingers.is_empty())
	assert(area.release_area.get_overlapping_areas().has(first))
	assert(not area._armed)
	first.global_position = area.global_position
	await _settle()
	assert(instrument.patch.filter_enabled != initial)
	second.global_position = area.global_position
	await _settle()
	assert(instrument.patch.filter_enabled != initial) # A second finger does not repeat.
	first.global_position += Vector3(1, 0, 0)
	await _settle()
	assert(instrument.patch.filter_enabled != initial)
	second.global_position += Vector3(1, 0, 0)
	await _settle()
	await create_timer(area.release_delay + 0.05).timeout
	first.global_position = area.global_position
	await _settle()
	assert(instrument.patch.filter_enabled == initial) # Exit and reentry rearm.
	first.set_tracking(false)
	assert(area._fingers.is_empty())
	first.set_tracking(true)
	assert(instrument.patch.filter_enabled == initial) # Tracking recovery inside does not toggle.
	first.global_position += Vector3(1, 0, 0)
	await _settle()
	await create_timer(area.release_delay + 0.05).timeout
	assert(area._armed)
	first.global_position = area.global_position
	await _settle()
	assert(instrument.patch.filter_enabled != initial)
	var group := instrument.get_node("BaseFrequency/content/ButtonGroup") as SynthButtonGroup
	var button := group._buttons[2]
	first.global_position = button.get_node("TouchArea").global_position
	await _settle()
	assert(instrument.patch.base_frequency == SynthPatch.BaseFrequency.HIGH)
	assert(button.active)
	first.free()
	second.free()
	assert(area._fingers.is_empty())
	return true


func _make_touch_finger() -> FingerTouchDetector:
	var finger := FingerTouchDetector.new()
	finger.collision_layer = 2097152
	finger.collision_mask = 1048576
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.006
	shape.shape.height = 0.028
	shape.position = Vector3(0, -0.008, 0)
	finger.add_child(shape)
	finger.rotation.z = PI # Point the fingertip down, with the capsule extending back upwards.
	root.add_child(finger)
	finger.set_tracking(true)
	return finger


func _check_keyboard() -> bool:
	var keyboard := load("res://scenes/modules/keyboard_module.tscn").instantiate() as Node3D
	keyboard.position = Vector3(3, 0, 0)
	var original: Dictionary = {}
	for mesh in keyboard.get_node("content/Model").find_children("*", "MeshInstance3D", true, false):
		original[String(mesh.name)] = mesh.transform
	root.add_child(keyboard)
	var keys: Array[SynthKeyboardKey] = []
	var black_count := 0
	for node in keyboard.find_children("*", "Node3D", true, false):
		if node is SynthKeyboardKey:
			keys.append(node)
			black_count += int(node.is_black)
			assert(node.transform.is_equal_approx(original[String(node.name)]))
			assert(node.mesh.global_transform.is_equal_approx(node.global_transform))
			var area := node.get_node("TouchArea") as ControlTouchArea
			var size: Vector3 = area.get_node("CollisionShape3D").shape.size
			assert(size.is_equal_approx(node.mesh.get_aabb().size - Vector3.ONE * 0.004))
	assert(keys.size() == 13 and black_count == 5)
	var white := keyboard.find_child("WhiteKey_C4", true, false) as SynthKeyboardKey
	var neighbor := keyboard.find_child("WhiteKey_D4", true, false) as SynthKeyboardKey
	var black := keyboard.find_child("BlackKey_CSharp4", true, false) as SynthKeyboardKey
	var first := _make_touch_finger()
	var second := _make_touch_finger()
	var white_bounds := white.mesh.get_aabb()
	var black_bounds := black.mesh.get_aabb()
	var white_contact := white.to_global(Vector3(white_bounds.get_center().x, white_bounds.end.y, white_bounds.end.z - 0.01))
	var black_contact := black.to_global(Vector3(black_bounds.get_center().x, black_bounds.end.y, black_bounds.get_center().z))
	var neighbor_bounds := neighbor.mesh.get_aabb()
	var neighbor_contact := neighbor.to_global(Vector3(0, neighbor_bounds.end.y, neighbor_bounds.end.z - 0.01))
	first.global_position = (white_contact + neighbor_contact) * 0.5
	second.global_position = keyboard.position + Vector3(1, 1, 1)
	await _settle()
	assert(first._contacts.size() >= 2)
	assert(_pressed_count(keys) == 1) # A finger spanning two colliders presses only one.
	var selected := first._exclusive.get_parent() as SynthKeyboardKey
	var next := neighbor if selected == white else white
	first.global_position = neighbor_contact if next == neighbor else white_contact
	await _settle()
	assert(next.pressed and not selected.pressed)
	assert(_pressed_count(keys) == 1) # Release the old key before selecting another.
	first.global_position = keyboard.position + Vector3(1, 1, 1)
	await _settle()
	assert(_pressed_count(keys) == 0)
	first.global_position = white_contact
	second.global_position = black_contact
	await _settle()
	assert(white.pressed and black.pressed)
	for key in keys:
		assert(key.pressed == (key == white or key == black))
	if black.motion._tween.is_running():
		await black.motion._tween.finished
	await process_frame
	assert(is_equal_approx(white.get_node("Pivot").rotation_degrees.x, 2.5))
	assert(is_equal_approx(black.get_node("Pivot").rotation_degrees.x, 3.0))
	var tip := white.mesh.get_aabb().end
	assert(white.to_local(white.mesh.to_global(tip)).y < tip.y)
	first.global_position += Vector3(0, 0.2, 0)
	await _settle()
	assert(not white.pressed and black.pressed)
	if white.motion._tween.is_running():
		await white.motion._tween.finished
	assert(white.get_node("Pivot").rotation.is_zero_approx())
	second.set_tracking(false)
	assert(not black.pressed)
	first.global_position = white_contact
	await _settle()
	assert(white.pressed)
	first.global_position = white.to_global(Vector3(0, white_bounds.position.y + 0.005, white_bounds.end.z - 0.01))
	await _settle()
	assert(white.pressed) # Deep contact stays pressed.
	var rear := keyboard.find_child("WhiteKey_C5", true, false) as SynthKeyboardKey
	var rear_bounds := rear.mesh.get_aabb()
	first.global_position = rear.to_global(Vector3(0, rear_bounds.end.y, rear_bounds.position.z + 0.008))
	await _settle()
	assert(rear.pressed) # The rear of a white key is also interactive.
	keyboard.get_node("content").hide()
	assert(not white.pressed and not rear.pressed)
	first.free()
	second.free()
	keyboard.free()
	return true


func _pressed_count(keys: Array[SynthKeyboardKey]) -> int:
	var count := 0
	for key in keys:
		count += int(key.pressed)
	return count


func _check_hand(slider: SynthSlider) -> bool:
	var tracker := XRHandTracker.new()
	tracker.name = &"/user/hand_tracker/test"
	tracker.has_tracking_data = true
	tracker.set_pose(&"default", Transform3D.IDENTITY, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	for joint in range(XRHandTracker.HAND_JOINT_MAX):
		tracker.set_hand_joint_flags(joint, 15)
		tracker.set_hand_joint_transform(joint, Transform3D.IDENTITY)
	XRServer.add_tracker(tracker)
	var origin := XROrigin3D.new()
	var hand := XRNode3D.new()
	hand.tracker = tracker.name
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("LeftThumbTip")
	skeleton.add_bone("LeftIndexTip")
	# Rendered finger motion is independent of the palm and gesture input.
	skeleton.set_bone_pose_position(0, Vector3(-0.04, 0, 0))
	skeleton.set_bone_pose_position(1, Vector3(0.4, 0.1, 0))
	var modifier := IndexModifier.new()
	skeleton.add_child(modifier)
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = "LeftIndexTip"
	skeleton.add_child(attachment)
	hand.add_child(skeleton)
	origin.add_child(hand)
	root.add_child(origin)
	var detector := HandPoseController.new()
	detector.hand_tracker_name = tracker.name
	detector.controller_tracker_name = "/user/hand_pose_controller/test"
	detector.hand_pose_set = load("res://resources/hand_poses.tres")
	hand.add_child(detector)
	detector.set_process(false)
	var input = load("res://scenes/interaction/hand_interactor.tscn").instantiate()
	input.pose_detector = detector
	input.drag_point = hand
	attachment.add_child(input)
	input.set_physics_process(false)
	var fingertip_offset := Vector3(0.04, 0, 0)
	skeleton.global_position = slider.handle.global_position - fingertip_offset + Vector3(1, 0, 0)
	await _settle()
	input._physics_process(0.0)
	assert(input._held == null)
	# Touching alone must not acquire the control.
	skeleton.global_position = slider.handle.global_position - fingertip_offset
	input._physics_process(0.0)
	assert(input._held == null)
	_pose(detector, tracker, 0.01)
	input._physics_process(0.0)
	await _settle()
	assert(input.global_position.is_equal_approx(slider.handle.global_position))
	input._physics_process(0.0)
	assert(input._held == slider.grab_area)
	assert(slider.grab_area.holder == input)
	assert(is_equal_approx(slider.value, 0.75)) # No jump at acquisition.
	# Moving only the finger cannot affect the value, even before release fires.
	modifier.tip_position += Vector3(0, 0.15, 0)
	await _settle()
	input._physics_process(0.0)
	assert(is_equal_approx(slider.value, 0.75))
	assert(slider.grab_area.holder == input)
	_pose(detector, tracker, 0.08)
	input._physics_process(0.0)
	assert(is_equal_approx(slider.value, 0.75))
	assert(slider.grab_area.holder == null)
	modifier.tip_position = fingertip_offset
	await _settle()
	_pose(detector, tracker, 0.01)
	input._physics_process(0.0)
	assert(slider.grab_area.holder == input)
	# Translate the palm while holding the pinch.
	tracker.set_pose(&"default", Transform3D(Basis.IDENTITY, slider.global_basis.y * 0.008),
		Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await _settle()
	input._physics_process(0.0)
	assert(slider.value > 0.75)
	var other := Node3D.new()
	root.add_child(other)
	assert(not slider.grab_area.grab(other, other.global_position))
	slider.grab_area.release(other)
	assert(slider.grab_area.holder == input)
	other.free()
	# Open the pinch with more finger motion while the palm stays still.
	var last_value := slider.value
	modifier.tip_position += Vector3(0, 0.15, 0.2)
	await _settle()
	input._physics_process(0.0)
	assert(slider.grab_area.holder == input)
	assert(not input.get_overlapping_areas().has(slider.grab_area))
	assert(slider.value == last_value)
	_pose(detector, tracker, 0.08)
	assert(slider.grab_area.holder == null)
	tracker.set_pose(&"default", Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0)),
		Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await _settle()
	input._physics_process(0.0)
	assert(slider.value == last_value)
	# The same hand works with a grab area that has no slider parent.
	var generic := ControlGrabArea.new()
	generic.collision_layer = 524288
	generic.collision_mask = 0
	generic.monitoring = false
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 0.03
	generic.add_child(shape)
	root.add_child(generic)
	generic.global_position = Vector3(2, 1, 0)
	modifier.tip_position = fingertip_offset
	skeleton.global_position = generic.global_position - fingertip_offset
	input._physics_process(0.0)
	await _settle()
	_pose(detector, tracker, 0.01)
	input._physics_process(0.0)
	assert(input._held == generic)
	tracker.has_tracking_data = false
	detector._process(0.1)
	input._physics_process(0.0)
	assert(generic.holder == null)
	tracker.has_tracking_data = true
	_pose(detector, tracker, 0.01)
	input._physics_process(0.0)
	assert(input._held == generic)
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, 0)
	detector._process(0.1)
	input._physics_process(0.0)
	assert(generic.holder == null)
	# Follow the final modifier pose, including independent finger movement.
	modifier.tip_position = Vector3(0.08, 0.03, -0.02)
	skeleton.rotation = Vector3(0, 0.35, -0.3)
	skeleton.scale = Vector3.ONE * 1.3
	await _settle()
	assert(input.global_position.is_equal_approx(skeleton.to_global(modifier.tip_position)))
	generic.free()
	XRServer.remove_tracker(detector.controller_tracker)
	origin.free()
	XRServer.remove_tracker(tracker)
	return true


func _pose(detector: HandPoseDetector, tracker: XRHandTracker, gap: float) -> void:
	tracker.set_hand_joint_transform(XRHandTracker.HAND_JOINT_THUMB_TIP,
		Transform3D(Basis.IDENTITY, Vector3(-gap * 0.5, 0, 0)))
	tracker.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP,
		Transform3D(Basis.IDENTITY, Vector3(gap * 0.5, 0, 0)))
	for step in range(5):
		detector._process(0.1)


func _settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame
