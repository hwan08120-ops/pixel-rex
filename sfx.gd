extends Node

# 오토로드(전역) - 효과음을 코드로 합성해서 재생 (외부 오디오 에셋 불필요)
var _players: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # 게임오버 일시정지 중에도 소리가 끊기지 않게
	_add("jump", _make_beep(400.0, 700.0, 0.08))
	_add("score", _make_beep(900.0, 1350.0, 0.10))
	_add("die", _make_beep(300.0, 80.0, 0.25))
	_add("nearmiss", _make_beep(1300.0, 1900.0, 0.07))
	_add("alarm", _make_beep(950.0, 950.0, 0.12))
	_add("impact", _make_beep(160.0, 50.0, 0.22))
	_add("heart", _make_beep(85.0, 55.0, 0.1))
	_bgm = AudioStreamPlayer.new()
	_bgm.stream = _make_bgm()
	_bgm.volume_db = -12.0
	add_child(_bgm)

var _bgm: AudioStreamPlayer

func play_bgm() -> void:
	_bgm.play()

func stop_bgm() -> void:
	_bgm.stop()

func set_bgm_paused(p: bool) -> void:
	_bgm.stream_paused = p

func play(sound_name: String) -> void:
	_players[sound_name].play()

func _add(sound_name: String, stream: AudioStreamWAV) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -6.0
	add_child(p)
	_players[sound_name] = p

# freq_from에서 freq_to로 미끄러지는 사각파 비프음 생성
func _make_beep(freq_from: float, freq_to: float, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var f := lerpf(freq_from, freq_to, float(i) / n)
		phase = fmod(phase + f / rate, 1.0)
		var s := 1.0 if phase < 0.5 else -1.0
		var env := minf(float(n - i) / (rate * 0.02), 1.0)   # 끝부분 클릭 노이즈 방지
		data.encode_s16(i * 2, int(s * env * 0.25 * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

# 칩튠 BGM: 4마디(C-G-Am-F) 루프를 사각파 리드 + 저음 펄스로 합성
func _make_bgm() -> AudioStreamWAV:
	var rate := 16000
	var beat := 60.0 / 150.0   # 150 BPM
	# 리드 멜로디 (박자당 한 음, 16박)
	var lead := [659.26, 783.99, 1046.5, 783.99, 587.33, 783.99, 987.77, 783.99,
			523.25, 659.26, 880.0, 659.26, 880.0, 783.99, 698.46, 587.33]
	var bass := [130.81, 196.0, 220.0, 174.61]   # 마디당 근음
	var total := int(rate * beat * 16.0)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase_l := 0.0
	var phase_b := 0.0
	for i in total:
		var t := float(i) / rate
		var beat_idx := mini(int(t / beat), 15)
		var note_t := fmod(t, beat)
		phase_l = fmod(phase_l + lead[beat_idx] / rate, 1.0)
		var s_l := (1.0 if phase_l < 0.5 else -1.0) * exp(-note_t * 6.0) * 0.16
		phase_b = fmod(phase_b + bass[beat_idx >> 2] / rate, 1.0)
		var s_b := (1.0 if phase_b < 0.5 else -1.0) * exp(-fmod(t, beat * 0.5) * 9.0) * 0.11
		data.encode_s16(i * 2, int(clampf(s_l + s_b, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	return wav
