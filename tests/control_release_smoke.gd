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
	for scene in ["push_button", "plastic_button", "toggle_switch"]:
		var control := load("res://scenes/controls/" + scene + ".tscn").instantiate() as Node3D
		root.add_child(control)
		var area := control.get_node("TouchArea") as ControlTouchArea
		var inner := area.get_node("CollisionShape3D") as CollisionShape3D
		var outer := area.release_area.get_node("CollisionShape3D") as CollisionShape3D
		var inner_size: Vector3 = inner.shape.size
		var outer_size: Vector3 = outer.shape.size
		check(inner.position == outer.position and area.release_area.position == Vector3.ZERO, scene + " release volume is concentric")
		check(outer_size.x > inner_size.x and outer_size.y > inner_size.y and outer_size.z > inner_size.z, scene + " release volume contains the press volume on every axis")
		var activations := [0]
		area.activated.connect(func(): activations[0] += 1)
		var finger := FingerTouchDetector.new()
		finger.collision_layer = 2097152
		finger.collision_mask = 1048576
		var collider := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.002
		collider.shape = sphere
		finger.add_child(collider)
		finger.position = Vector3(1, 0, 0)
		root.add_child(finger)
		finger.set_tracking(true)
		await settle()
		finger.global_position = area.global_position
		await settle()
		check(activations[0] == 1, scene + " first contact activates")
		var outer_only := area.global_position + Vector3((inner_size.x + outer_size.x) * 0.25, 0, 0)
		finger.global_position = outer_only
		await settle()
		check(area._fingers.is_empty() and not area._nearby.is_empty(), scene + " finger can leave press area while staying in release area")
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
