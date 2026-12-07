class_name SynthScopeDraw
extends Control

var samples := PackedFloat32Array()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.005, 0.025, 0.02))
	for line in range(1, 8):
		var offset := size * float(line) / 8.0
		draw_line(Vector2(offset.x, 0), Vector2(offset.x, size.y), Color(0.02, 0.12, 0.08))
		draw_line(Vector2(0, offset.y), Vector2(size.x, offset.y), Color(0.02, 0.12, 0.08))
	if samples.size() < 512:
		return
	var start := samples.size() - 512
	for i in range(1, samples.size() - 512):
		if samples[i - 1] <= 0.0 and samples[i] > 0.0:
			start = i
			break
	var points := PackedVector2Array()
	points.resize(512)
	for i in range(512):
		points[i] = Vector2(float(i) * size.x / 511.0,
			size.y * (0.5 - clampf(samples[start + i] * 2.0, -1.0, 1.0) * 0.42))
	draw_polyline(points, Color(0.15, 1.0, 0.6), 2.0, true)
