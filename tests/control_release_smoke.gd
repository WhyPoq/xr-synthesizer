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

func settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame

func _run() -> void:
	for variant in ["push_button", "plastic_button", "toggle_switch", "push_button_capsule", "plastic_button_capsule"]:
		var scene: String = variant.trim_suffix("_capsule")
		var control := load("res://scenes/controls/" + scene + ".tscn").instantiate() as Node3D
		control.position = Vector3(0.1, 0.2, -0.1)
		control.rotation = Vector3(0.2, 0.6, -0.3)
		root.add_child(control)
		var area := control.get_node("TouchArea") as ControlTouchArea
		var inner := area.get_node("CollisionShape3D") as CollisionShape3D
		var outer := area.release_area.get_node("CollisionShape3D") as CollisionShape3D
		var inner_size: Vector3 = inner.shape.size
		var outer_size: Vector3 = outer.shape.size
		var outer_center := area.release_area.position + outer.position
		check(is_equal_approx(outer_size.x, inner_size.x) and is_equal_approx(outer_size.y, inner_size.y) and is_equal_approx(outer_center.x, inner.position.x) and is_equal_approx(outer_center.y, inner.position.y), scene + " release sides match the hit zone")
		check(is_equal_approx(outer_center.z + outer_size.z * 0.5, inner.position.z + inner_size.z * 0.5), scene + " release front matches the hit zone")
		check(outer_center.z - outer_size.z * 0.5 < inner.position.z - inner_size.z * 0.5, scene + " release volume extends only deeper into the control")
		var activations := [0]
		area.activated.connect(func(): activations[0] += 1)
		var finger := FingerTouchDetector.new()
		finger.collision_layer = 2097152
		finger.collision_mask = 1048576
		var collider := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.002
		collider.shape = sphere
		var finger_radius := sphere.radius
		if variant.ends_with("_capsule"):
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.006
			capsule.height = 0.028
			collider.shape = capsule
			collider.position.y = -0.008
			finger_radius = capsule.radius
			finger.basis = area.global_basis
		finger.add_child(collider)
		finger.position = Vector3(1, 0, 0)
		root.add_child(finger)
		finger.set_tracking(true)
		await settle()
		if control is SynthButton:
			var button := control as SynthButton
			var rest := button.motion.target.position
			finger.global_position = area.to_global(inner.position + Vector3(0, 0, inner_size.z * 0.5 + finger_radius - 0.001))
			await settle()
			check(activations[0] == 0 and not button.active, scene + " a light touch does not activate")
			check(button.motion.target.position.is_equal_approx(rest), scene + " a light touch does not animate the cap")
			await create_timer(0.23).timeout
			check(activations[0] == 0, scene + " holding a light touch never activates")
			finger.global_position = Vector3(1, 0, 0)
			await settle()
			await create_timer(0.1).timeout
			check(button.motion.target.position.is_equal_approx(rest), scene + " abandoning a partial press keeps the cap at rest")
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 1, scene + " first contact activates")
		var outer_only := area.to_global(inner.position + Vector3(0, 0, -inner_size.z * 0.5 - finger_radius - 0.004))
		finger.global_position = outer_only
		await settle()
		check(area._fingers.is_empty() and not area._nearby.is_empty(), scene + " pushing deeper leaves the hit zone but stays in the release zone")
		await create_timer(0.23).timeout
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 1, scene + " crossing the press boundary does not repeat")
		finger.global_position = Vector3(1, 0, 0)
		await settle()
		check(not area._armed, scene + " exiting does not immediately rearm")
		finger.global_position = outer_only
		await settle()
		await create_timer(0.23).timeout
		check(not area._armed, scene + " returning to outer area cancels rearming")
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 1, scene + " quick withdrawal and return does not repeat")
		finger.global_position = Vector3(1, 0, 0)
		await settle()
		await create_timer(0.23).timeout
		check(area._armed, scene + " staying clear rearms")
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 2, scene + " deliberate second press activates")
		finger.global_position = area.to_global(inner.position + Vector3(inner_size.x * 0.5 + finger_radius + 0.003, 0, 0))
		await settle()
		check(area._nearby.is_empty(), scene + " moving just beyond the hit zone sideways clears release")
		await create_timer(0.23).timeout
		check(area._armed, scene + " sideways withdrawal rearms")
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 3, scene + " another press works after sideways withdrawal")
		finger.global_position = area.to_global(inner.position + Vector3(0, 0, inner_size.z * 0.5 + finger_radius + 0.003))
		await settle()
		check(area._nearby.is_empty(), scene + " pulling just in front of the hit zone clears release")
		await create_timer(0.23).timeout
		check(area._armed, scene + " forward withdrawal rearms")
		finger.free()
		control.free()
	var panel := load("res://scenes/modules/play_panel.tscn").instantiate() as Node3D
	for button_name in ["Play", "Stop"]:
		check(panel.get_node("content/" + button_name + "/TouchArea/ReleaseArea").get_child_count() == 1, button_name + " inherits one release shape")
	panel.free()
	var key := load("res://scenes/controls/keyboard_key.tscn").instantiate() as Node3D
	check(key.get_node("TouchArea").release_area == null, "Keyboard keeps immediate release behavior")
	key.free()
	print("CONTROL_RELEASE_SMOKE: checks=", checks, " ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
