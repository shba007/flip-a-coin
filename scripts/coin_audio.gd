extends AudioStreamPlayer

const MIX_RATE := 44100.0
var _playback: AudioStreamGeneratorPlayback


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.5
	stream = gen
	volume_db = -4.0
	play()
	_playback = get_stream_playback() as AudioStreamGeneratorPlayback


func play_flip_ping(charge: float = 0.5) -> void:
	if _playback == null:
		return
	var base_freq := lerpf(3650.0, 4250.0, clampf(charge, 0.0, 1.0))
	var duration := 0.38
	var frames := mini(int(MIX_RATE * duration), _playback.get_frames_available())
	if frames <= 0:
		return

	# Circular silver plate modal ratios + subtle spin flutter
	var modes := [
		[base_freq * 1.00, 0.48, 8.5],
		[base_freq * 1.47, 0.28, 12.0],
		[base_freq * 2.09, 0.16, 17.0],
		[base_freq * 2.56, 0.08, 24.0],
	]
	var inv_rate := 1.0 / MIX_RATE

	for i in range(frames):
		var t := float(i) * inv_rate
		# Crisp 4ms thumbnail flick transient
		var click := 0.0
		if t < 0.0045:
			click = (randf() * 2.0 - 1.0) * (1.0 - t / 0.0045) * 0.35

		var ring := 0.0
		for m in modes:
			ring += sin(TAU * m[0] * t) * m[1] * exp(-t * m[2])

		# Subtle spinning Doppler/amplitude shimmer
		var spin_shimmer := 0.85 + 0.15 * sin(TAU * 18.0 * t)
		var sample := (click + ring * spin_shimmer) * 0.42
		_playback.push_frame(Vector2(sample, sample))


func play_land_clink() -> void:
	if _playback == null:
		return
	var duration := 0.24
	var frames := mini(int(MIX_RATE * duration), _playback.get_frames_available())
	if frames <= 0:
		return

	var inv_rate := 1.0 / MIX_RATE
	# Two quick table bounces: primary hit at t=0, micro-bounce at t=0.058s
	for i in range(frames):
		var t := float(i) * inv_rate
		var s := _table_tap(t, 1.0)
		if t >= 0.058:
			s += _table_tap(t - 0.058, 0.42)
		if t >= 0.102:
			s += _table_tap(t - 0.102, 0.18)
		s *= 0.45
		_playback.push_frame(Vector2(s, s))


func _table_tap(t: float, amp: float) -> float:
	# Short damped table thud + crisp damped metallic clink
	var thud := sin(TAU * lerpf(155.0, 68.0, minf(t / 0.025, 1.0)) * t) * exp(-t * 95.0) * 0.55
	var clink := (
		sin(TAU * 3180.0 * t) * 0.55 * exp(-t * 48.0)
		+ sin(TAU * 4680.0 * t) * 0.35 * exp(-t * 68.0)
	) * 0.45
	return (thud + clink) * amp
