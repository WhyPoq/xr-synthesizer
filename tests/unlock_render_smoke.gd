extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func pipelines() -> Dictionary:
	return {
		"mesh": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
		"surface": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		"draw": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
	}

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	root.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.13, 0.08, 0.3)
	camera.near = 0.01
	camera.look_at(Vector3(0, 0.02, 0))
	camera.current = true
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-35, -30, 0)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.06, 0.09, 0.13)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.6
	world.add_child(environment)
	var zone := load("res://scenes/tutorial/module_unlock_zone.tscn").instantiate() as SynthModuleUnlockZone
	zone.position = Vector3.ZERO
	zone.visible = false
	world.add_child(zone)
	await SynthModuleUnlockZone.prewarm(world, load("res://scenes/tutorial/module_unlock_zone.tscn"))
	for i in 30: await process_frame
	var before := pipelines()
	zone.activate()
	zone.set_physics_process(false)
	var first_frame_us := 0
	var started := Time.get_ticks_usec()
	for i in 10:
		await process_frame
		if i == 0: first_frame_us = Time.get_ticks_usec() - started
	var after := pipelines()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://unlock_small_preview.png")
	for i in 20: zone.update_hold(0.1, {1: zone.global_position})
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://unlock_grown_preview.png")
	var rendering := DisplayServer.get_name() != "headless"
	var result := {"passed": rendering and before == after, "renderer": RenderingServer.get_current_rendering_method(), "pipeline_counts_before": before, "pipeline_counts_after_show": after, "first_show_frame_us": first_frame_us, "quest_runtime_tested": false}
	var file := FileAccess.open("res://unlock_render_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("UNLOCK_RENDER_SMOKE: ", JSON.stringify(result))
	world.free()
	quit(0 if result.passed else 1)
