extends RefCounted

var _engine: SynthEngine
var _playback: AudioStreamGeneratorPlayback
var _thread := Thread.new()
var _mutex := Mutex.new()
var _stopping: bool = false
var _underruns: int = 0
var _capacity: int
var _target: int


func _init(engine: SynthEngine, playback: AudioStreamGeneratorPlayback, queue_seconds: float) -> void:
	_engine = engine
	_playback = playback
	_capacity = playback.get_frames_available()
	_target = mini(_capacity, ceili(engine.sample_rate * queue_seconds))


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


func _run() -> void:
	var block_size := int(_engine.sample_rate * 0.005)
	while true:
		_mutex.lock()
		var stopping := _stopping
		_underruns = _playback.get_skips()
		_mutex.unlock()
		if stopping:
			return
		var free := _playback.get_frames_available()
		var needed := _target - (_capacity - free)
		if needed > 0:
			# Small blocks keep note/parameter locks short. Only this thread writes PCM.
			_playback.push_buffer(_engine.render(mini(mini(needed, free), block_size)))
		else:
			OS.delay_usec(1000)
