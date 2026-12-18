extends Node
## Placeholder sound effects, synthesized in code so the prototype needs no
## audio files. Swap these for real recorded sounds later.

const RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_streams["thud"] = _thud(0.45, 150.0, 55.0, 9.0, 0.9)
	_streams["catch"] = _thud(0.28, 230.0, 95.0, 14.0, 0.6)
	_streams["crack"] = _crack(0.32)
	_streams["whoosh"] = _whoosh(0.5, false)
	_streams["whoosh_long"] = _whoosh(1.0, true)
	_streams["raise"] = _rumble(0.6)
	_streams["blip"] = _blip(0.05, 540.0)
	_streams["hum"] = _hum()
	_streams["stomp"] = _stomp()
	_streams["gather"] = _gather(0.26)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func get_stream(sound_name: String) -> AudioStream:
	return _streams.get(sound_name)


func play(sound_name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	var s: AudioStream = _streams.get(sound_name)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.pitch_scale = pitch * randf_range(0.95, 1.05)
			p.volume_db = volume_db
			p.play()
			return


# --- synthesis ------------------------------------------------------------

func _thud(length: float, f0: float, f1: float, decay: float, noise_amt: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f1 + (f0 - f1) * exp(-t * 25.0)
		phase += TAU * f / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.12
		var env := exp(-t * decay) * minf(1.0, t * 800.0)
		s[i] = (sin(phase) * 0.85 + lp * noise_amt * 2.2) * env
	return _wav(s, 0.9)


func _crack(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var w := randf_range(-1.0, 1.0)
		lp += (w - lp) * 0.3
		var crackle := 1.0 if randf() < 0.3 else 0.4
		s[i] = (w - lp) * exp(-t * 20.0) * crackle
	return _wav(s, 0.7)


func _whoosh(length: float, rising: bool) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var x := float(i) / float(n)
		var env := 0.0
		if rising:
			env = pow(x, 1.6) * (1.0 - smoothstep(0.92, 1.0, x))
		else:
			env = pow(sin(PI * x), 2.0)
		var coef := 0.03 + 0.25 * env
		lp += (randf_range(-1.0, 1.0) - lp) * coef
		lp2 += (lp - lp2) * coef
		s[i] = lp2 * env
	return _wav(s, 0.6)


func _rumble(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.04
		phase += TAU * (48.0 + 10.0 * sin(t * 30.0)) / RATE
		var env := minf(1.0, t * 25.0) * exp(-t * 4.5)
		s[i] = (lp * 3.0 + sin(phase) * 0.5) * env
	return _wav(s, 0.8)


## The foot slamming into the earth: a sharp crack on top of a deep,
## falling sub-bass boom.
func _stomp() -> AudioStreamWAV:
	var length := 0.7
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 32.0 + 70.0 * exp(-t * 14.0)
		phase += TAU * f / RATE
		var boom := sin(phase) * exp(-t * 5.0) * minf(1.0, t * 1200.0)
		var w := randf_range(-1.0, 1.0)
		lp += (w - lp) * 0.25
		lp2 += (lp - lp2) * 0.05
		var crack := (w - lp) * exp(-t * 60.0) * 0.9
		var rumble := lp2 * exp(-t * 6.0) * 4.0
		s[i] = boom * 1.1 + crack + rumble
	return _wav(s, 0.95)


## The earth groaning as you gather it: low noise swelling up to the slam.
func _gather(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var x := float(i) / float(n)
		lp += (randf_range(-1.0, 1.0) - lp) * (0.02 + 0.06 * x)
		phase += TAU * (40.0 + 30.0 * x) / RATE
		var env := pow(x, 1.5) * (1.0 - smoothstep(0.9, 1.0, x))
		s[i] = (lp * 3.0 + sin(phase) * 0.4) * env
	return _wav(s, 0.7)


func _blip(length: float, freq: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * freq * t) * exp(-t * 60.0)
	return _wav(s, 0.35)


## The woman's half-remembered tune. Later this becomes the lullaby
## the player hears again inside a restored memory.
func _hum() -> AudioStreamWAV:
	var notes := [
		[440.0, 0.45], [523.25, 0.45], [659.25, 0.6],
		[587.33, 0.45], [523.25, 0.45], [440.0, 0.9],
	]
	var s := PackedFloat32Array()
	for note in notes:
		var freq: float = note[0]
		var dur: float = note[1]
		var n := int(dur * RATE)
		var phase := 0.0
		for i in n:
			var t := float(i) / RATE
			var vib := 1.0 + 0.006 * sin(TAU * 5.0 * t)
			phase += TAU * freq * vib / RATE
			var env := minf(1.0, t / 0.06) * minf(1.0, (dur - t) / 0.12)
			var tone := sin(phase) + 0.3 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0)
			s.append(tone * env * 0.5)
	return _wav(s, 0.5)


func _wav(s: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	var g := peak / m
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
