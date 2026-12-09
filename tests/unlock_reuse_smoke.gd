extends SceneTree

var failures: Array[String] = []
var checks := 0
var max_transition_us := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var zone := load("res://scenes/tutorial/module_unlock_zone.tscn").instantiate() as SynthModuleUnlockZone
	root.add_child(zone)
	zone.set_physics_process(false)
	check(is_equal_approx(zone.cube_size, 0.05), "Cube must start at 5 cm")
	check(not zone.contains_hand(zone.global_position + Vector3(0.03, 0, 0)), "Idle hitbox must match small cube")
	check(not zone._sound.playing and not zone.is_processing(), "Idle cube must be silent and not process audio")
	check(zone._sound.stream is AudioStreamWAV and zone._sound.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Activation tone must loop smoothly")
	check(zone._sound.stream.format == AudioStreamWAV.FORMAT_16_BITS and is_equal_approx(zone._sound.stream.get_length(), 2.0), "Charge tone must be preloaded PCM for cheap playback")
	check(zone._sound.stream.stereo, "Charge should use the wider stereo pad")
	check(zone._complete_sound.stream.format == AudioStreamWAV.FORMAT_16_BITS and is_equal_approx(zone._complete_sound.stream.get_length(), 1.6), "Unlock must have a separate completion chord")
	for i in 10: zone.update_hold(0.1, {1: zone.global_position})
	check(is_equal_approx(zone._visual.scale.x, 1.5), "Cube must be 50% larger halfway through hold")
	check(zone.contains_hand(zone.global_position + Vector3(0.03, 0, 0)), "Hitbox must grow with visual")
	check(zone._sound.playing and zone._sound_gain == 0.0, "Tone should start silent on contact")
	zone._process(0.01)
	check(zone._sound_gain > 0.0 and zone._sound_gain < zone._sound_target, "Tone must fade in gradually")
	zone._process(0.2)
	check(zone._sound_gain > 0.05, "Tone must become audible while holding")
	var half_pitch := zone._sound.pitch_scale
	for i in 9: zone.update_hold(0.1, {1: zone.global_position})
	check(zone._sound.pitch_scale > half_pitch and zone._visual.scale.x > 1.9, "Sound and size should rise with progress")
	zone.update_hold(0.1, {1: zone.global_position})
	check(zone._completed and is_equal_approx(zone._visual.scale.x, 2.0), "Cube should reach twice its starting size")
	check(zone._complete_sound.playing, "Completing hold must play the success chord")
	check(zone._sound_target == 0.0, "Completion must fade out activation tone")
	zone._process(0.3)
	check(not zone._sound.playing and not zone.is_processing(), "Finished tone must stop and release process work")
	zone.activate()
	check(zone.progress == 0.0 and zone._visual.scale == Vector3.ONE, "Reusing cube must restore small size")
	zone.update_hold(0.1, {1: zone.global_position})
	zone._process(0.05)
	zone.hide()
	check(zone._sound_target == 0.0 and zone._sound.playing, "Cancelling should fade rather than cut off")
	zone._process(0.3)
	check(not zone._sound.playing, "Cancelled tone must stop")
	zone.activate()
	zone.update_hold(0.1, {1: zone.global_position})
	zone.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not zone._sound.playing and zone._sound_gain == 0.0, "Focus loss must silence charge")
	check(not zone._complete_sound.playing, "Focus loss must silence the success chord")
	zone.free()

	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	for pair in [["BaseFrequency", "base_frequency_module"], ["LowPassFilter", "low_pass_filter_module"], ["Envelope", "envelope_module"]]:
		var module: Node = load("res://scenes/modules/" + pair[1] + ".tscn").instantiate()
		module.name = pair[0]
		instrument.add_child(module)
	root.add_child(instrument)
	var tutorial := load("res://scenes/modules/tutorial_screen.tscn").instantiate() as SynthTutorial
	tutorial.instrument = instrument
	root.add_child(tutorial)
	await process_frame
	await process_frame
	check(tutorial._unlock_zones.size() == 3, "All unlock targets must be prepared at startup")
	var snapshots := {}
	var first_mesh: Mesh
	var first_edges: Mesh
	for module_name in tutorial._unlock_zones:
		var cached: SynthModuleUnlockZone = tutorial._unlock_zones[module_name]
		check(not cached.visible and not cached.is_physics_processing(), "Prepared target must stay hidden and inactive")
		var cube_mesh: Mesh = cached._visual.get_child(0).mesh
		var edges_mesh: Mesh = cached._visual.get_child(1).mesh
		if first_mesh == null:
			first_mesh = cube_mesh
			first_edges = edges_mesh
		check(cube_mesh == first_mesh and edges_mesh == first_edges, "Targets must share prebuilt meshes")
		check(cached._visual.get_child_count() == 2, "Only two mesh instances are needed per cube")
		snapshots[module_name] = [cached.get_instance_id(), cached._material.get_instance_id(), cached._sound.get_instance_id(), cached._sound.stream.get_instance_id()]
	var starting_nodes := get_node_count()
	for cycle in 5:
		for i in tutorial.lessons.size():
			if not tutorial.lessons[i].has("unlock"): continue
			var module_name: String = tutorial.lessons[i].unlock
			var started := Time.get_ticks_usec()
			tutorial.go_to_step(i)
			max_transition_us = maxi(max_transition_us, Time.get_ticks_usec() - started)
			var active := tutorial._unlock_zone
			check([active.get_instance_id(), active._material.get_instance_id(), active._sound.get_instance_id(), active._sound.stream.get_instance_id()] == snapshots[module_name], "Showing target allocated/replaced prepared objects")
			check(active.visible and active.is_physics_processing(), "Reused cube must be active")
			tutorial.go_to_step(0)
			check(not active.visible and not active.is_physics_processing(), "Leaving step must retain target, hidden and inactive")
	check(get_node_count() == starting_nodes, "Repeated transitions must not create extra nodes")
	tutorial.free()
	instrument.free()
	await process_frame
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "max_headless_transition_us": max_transition_us, "rendering_measured": false, "quest_runtime_tested": false}
	var file := FileAccess.open("res://unlock_reuse_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("UNLOCK_REUSE_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
