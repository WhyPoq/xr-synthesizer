extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var label := Label3D.new()
	label.font_size = 36
	label.pixel_size = 0.00022
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = 800
	root.add_child(label)
	var previous_height := 0.0
	for breaks in [1, 2, 3, 4]:
		var source := "One" + "\n".repeat(breaks) + "Two"
		label.text = SynthTutorial._display_text(source)
		await process_frame
		await process_frame
		var height := label.get_aabb().size.y
		check(label.text.replace("\u2060", "") == source, "Formatting must preserve wording and all authored line breaks")
		if breaks > 1:
			check(height - previous_height > 0.009, "An empty line must occupy a full row in the rendered Label3D")
		previous_height = height
	check(is_zero_approx(ThemeDB.fallback_font.get_string_size("\u2060", HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x), "Line anchor must have no visible width")
	check(SynthTutorial._display_text("") == "", "An empty body must stay empty")
	check(SynthTutorial._display_text("One\r\n\r\nTwo").replace("\u2060", "") == "One\n\nTwo", "Windows line breaks must preserve blank rows")
	label.free()
	var synth := SynthInstrument.new()
	synth.audio_enabled = false
	root.add_child(synth)
	var packed: PackedScene = load("res://scenes/modules/tutorial_screen.tscn")
	var tutorial := packed.instantiate() as SynthTutorial
	tutorial.instrument = synth
	root.add_child(tutorial)
	await process_frame
	await process_frame
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 1))
	var source: String = tutorial.lessons[tutorial.step_index].body
	check(source.contains("\n\n") and tutorial.body_label.text.contains("\n\u2060\n"), "Actual tutorial paragraphs do not preserve blank rows")
	check(tutorial.body_label.text.replace("\u2060", "") == source, "Actual tutorial wording changed")
	tutorial.go_to_step(SynthTutorialTestHelpers.lesson_index(tutorial, 7))
	var original_size := tutorial.body_label.font_size
	tutorial.perform_action(1)
	await process_frame
	await process_frame
	var body_bounds: AABB = tutorial.body_label.transform * tutorial.body_label.get_aabb()
	var hint_bounds: AABB = tutorial.hint_label.transform * tutorial.hint_label.get_aabb()
	check(body_bounds.position.y >= hint_bounds.end.y and hint_bounds.position.y > -0.035, "Blank-line spacing must be included in hint layout")
	tutorial.perform_action(1)
	check(tutorial.body_label.font_size == original_size, "Closing Hint must restore the preferred body size")
	tutorial.free()
	synth.free()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "blank_rows_measured_in_label3d": true}
	var file := FileAccess.open("res://tutorial_paragraph_validation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("TUTORIAL_PARAGRAPH_SMOKE: ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
