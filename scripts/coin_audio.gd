extends AudioStreamPlayer

const MIX_RATE := 44100.0
const CHUNK_FRAMES := 4096

var _playback: AudioStreamGeneratorPlayback
var _pending: Dictionary = {}


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 1.0
	stream = gen
	volume_db = -4.0
	# On Web, browsers suspend AudioContext until the first user gesture,
	# so start playback lazily in _ensure_started().
	if not OS.has_feature("web"):
		_ensure_started()


func _ensure_started() -> void:
	if not playing:
		play()
	if _playback == null:
		_playback = get_stream_playback() as AudioStreamGeneratorPlayback


func _process(_delta: float) -> void:
	# Drain queued sounds in CHUNK_FRAMES-sized slices, bounded by the
	# generator's free space, so a long ping/clink never blocks the main
	# thread for a whole buffer and never drops samples when the buffer
	# is momentarily full.
	if _pending.is_empty() or _playback == null:
		return
	var frames_left: int = _playback.get_frames_available()
	var finished: Array = []
	for key in _pending.keys():
		var spec: Dictionary = _pending[key]
		var total: int = int(spec["total"])
		var done: int = int(spec["done"])
		if done < total and frames_left > 0:
			var n := mini(CHUNK_FRAMES, mini(total - done, frames_left))
			_push_chunk(spec, done, n)
			spec["done"] = done + n
			frames_left -= n
		if int(spec["done"]) >= total:
			finished.append(key)
	for key in finished:
		_pending.erase(key)


func _queue_sound(key: String, kind: String, total: int, params: Dictionary) -> void:
	_pending[key] = {"kind": kind, "total": total, "done": 0, "params": params}


func _push_chunk(spec: Dictionary, start: int, count: int) -> void:
	var params: Dictionary = spec["params"]
	var inv_rate := 1.0 / MIX_RATE
	if str(spec["kind"]) == "ping":
		var modes: Array = params["modes"]
		for i in range(start, start + count):
			var t := float(i) * inv_rate
			var click := 0.0
			if t < 0.0045:
				click = (randf() * 2.0 - 1.0) * (1.0 - t / 0.0045) * 0.35
			var ring := 0.0
			for m in modes:
				ring += sin(TAU * float(m[0]) * t) * float(m[1]) * exp(-t * float(m[2]))
			var spin_shimmer := 0.85 + 0.15 * sin(TAU * 18.0 * t)
			var sample := (click + ring * spin_shimmer) * 0.42
			_playback.push_frame(Vector2(sample, sample))
	else:
		for i in range(start, start + count):
			var t := float(i) * inv_rate
			var s := _table_tap(t, 1.0)
			if t >= 0.058:
				s += _table_tap(t - 0.058, 0.42)
			if t >= 0.102:
				s += _table_tap(t - 0.102, 0.18)
			s *= 0.45
			_playback.push_frame(Vector2(s, s))


func play_flip_ping(charge: float = 0.5) -> void:
	_ensure_started()
	if _playback == null:
		return
	var base_freq := lerpf(3650.0, 4250.0, clampf(charge, 0.0, 1.0))
	var modes := [
		[base_freq * 1.00, 0.48, 8.5],
		[base_freq * 1.47, 0.28, 12.0],
		[base_freq * 2.09, 0.16, 17.0],
		[base_freq * 2.56, 0.08, 24.0],
	]
	_queue_sound("ping", "ping", int(MIX_RATE * 0.38), {"modes": modes})


func play_land_clink() -> void:
	_ensure_started()
	if _playback == null:
		return
	_queue_sound("clink", "clink", int(MIX_RATE * 0.24), {})


func _table_tap(t: float, amp: float) -> float:
	# Short damped table thud + crisp damped metallic clink
	var thud := sin(TAU * lerpf(155.0, 68.0, minf(t / 0.025, 1.0)) * t) * exp(-t * 95.0) * 0.55
	var clink := (
		sin(TAU * 3180.0 * t) * 0.55 * exp(-t * 48.0)
		+ sin(TAU * 4680.0 * t) * 0.35 * exp(-t * 68.0)
	) * 0.45
	return (thud + clink) * amp
