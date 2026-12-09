extends RefCounted

var _engine: SynthEngine
var _playback: AudioStreamGeneratorPlayback
var _thread := Thread.new()
var _mutex := Mutex.new()
var _stopping: bool = false
var _underruns: int = 0
var _capacity: int
var _target: int
var _render_load: float = 0.0
var _peak_render_ms: float = 0.0
var _queued_ms: float = 0.0
var _limit: int


func _init(engine: SynthEngine, playback: AudioStreamGeneratorPlayback, queue_seconds: float) -> void:
	_engine = engine
	_playback = playback
	_capacity = playback.get_frames_available()
	_target = mini(_capacity, ceili(engine.sample_rate * queue_seconds))
	_limit = mini(_capacity, ceili(engine.sample_rate * maxf(queue_seconds, 0.060)))


func start() -> void:
	_thread.start(_run, Thread.PRIORITY_HIGH)


func stop() -> void:
	_mutex.lock()
	_stopping = true
	_mutex.unlock()
	if _thread.is_started():
		_thread.wait_to_finish()
	_playback = null


func get_underruns() -> int:
	_mutex.lock()
	var count := _underruns
	_mutex.unlock()
	return count


func get_stats() -> Dictionary:
	_mutex.lock()
	var stats := {"underruns": _underruns, "render_load": _render_load,
		"peak_render_ms": _peak_render_ms, "queued_ms": _queued_ms,
		"target_ms": _target * 1000.0 / _engine.sample_rate}
	_mutex.unlock()
	return stats


func _run() -> void:
	OS.set_thread_name("SynthAudio")
	if OS.get_name() == "Android" and Engine.has_singleton("JavaClassWrapper"):
		var java := Engine.get_singleton("JavaClassWrapper")
		var process: Object = java.wrap("android.os.Process")
		if process:
			process.setThreadPriority(-16) # Android audio priority, on this worker only.
			if java.get_exception() != null:
				process.setThreadPriority(-4) # Display priority if audio priority is restricted.
				java.get_exception()
	var block_size := int(_engine.sample_rate * 0.005)
	while true:
		_mutex.lock()
		var stopping := _stopping
		var skips := _playback.get_skips()
		if skips > _underruns:
			_target = mini(_limit, _target + int(_engine.sample_rate * 0.005))
		_underruns = skips
		_mutex.unlock()
		if stopping:
			return
		var free := _playback.get_frames_available()
		var needed := _target - (_capacity - free)
		if needed > 0:
			# Small blocks keep note/parameter locks short. Only this thread writes PCM.
			var frames := mini(mini(needed, free), block_size)
			var started := Time.get_ticks_usec()
			_playback.push_buffer(_engine.render(frames))
			var elapsed := (Time.get_ticks_usec() - started) / 1000.0
			_mutex.lock()
			_render_load = lerpf(_render_load, elapsed * _engine.sample_rate / (frames * 1000.0), 0.1)
			_peak_render_ms = maxf(_peak_render_ms, elapsed)
			_queued_ms = (_capacity - _playback.get_frames_available()) * 1000.0 / _engine.sample_rate
			_mutex.unlock()
		else:
			OS.delay_usec(1000)
