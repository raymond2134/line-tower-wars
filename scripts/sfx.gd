extends Node
## 程序化音效：啟動時用 AudioStreamWAV 合成短音，唔使外部檔案。
## headless／無音訊裝置安全；有池同節流，唔會因為密集事件爆音或卡頓。

const SAMPLE_RATE := 22050
const POOL_SIZE := 10

var muted: bool = false
var available: bool = false

var _streams: Dictionary = {}
var _players: Array = []
var _next_player: int = 0
var _last_played: Dictionary = {}
var _throttle: Dictionary = {}

const SPECS := {
	"click": {"segs": [[520, 640, 0.05, "sine", 0.22]], "throttle": 0.03},
	"error": {"segs": [[190, 120, 0.16, "square", 0.20]], "throttle": 0.12},
	"build": {"segs": [[330, 520, 0.14, "triangle", 0.34]], "throttle": 0.05},
	"upgrade": {"segs": [[440, 660, 0.09, "triangle", 0.30], [660, 990, 0.14, "triangle", 0.32]], "throttle": 0.08},
	"sell": {"segs": [[700, 360, 0.14, "sine", 0.28]], "throttle": 0.08},
	"send": {"segs": [[240, 420, 0.11, "saw", 0.26]], "throttle": 0.05},
	"income": {"segs": [[880, 1180, 0.10, "sine", 0.20]], "throttle": 0.2},
	"safe_wave": {"segs": [[150, 80, 0.34, "saw", 0.26]], "throttle": 0.5},
	"shot_arrow": {"segs": [[980, 560, 0.045, "triangle", 0.14]], "throttle": 0.045},
	"shot_cannon": {"segs": [[150, 60, 0.14, "noise", 0.28]], "throttle": 0.09},
	"shot_frost": {"segs": [[1300, 820, 0.07, "sine", 0.10]], "throttle": 0.06},
	"shot_watcher": {"segs": [[720, 720, 0.04, "sine", 0.07]], "throttle": 0.1},
	"shot_tesla": {"segs": [[1500, 900, 0.035, "saw", 0.09], [900, 1600, 0.035, "square", 0.07]], "throttle": 0.06},
	"shot_sniper": {"segs": [[1700, 420, 0.07, "triangle", 0.14]], "throttle": 0.08},
	"shot_flame": {"segs": [[260, 140, 0.12, "noise", 0.14]], "throttle": 0.1},
	"shot_venom": {"segs": [[480, 300, 0.06, "sine", 0.11]], "throttle": 0.08},
	"shot_twin": {"segs": [[880, 660, 0.04, "triangle", 0.11], [990, 740, 0.04, "triangle", 0.10]], "throttle": 0.05},
	"monster_upgrade": {"segs": [[300, 450, 0.08, "square", 0.18], [450, 680, 0.12, "triangle", 0.26]], "throttle": 0.1},
	"chest": {"segs": [[520, 680, 0.08, "triangle", 0.24], [680, 880, 0.08, "triangle", 0.24], [880, 1180, 0.16, "triangle", 0.28]], "throttle": 0.3},
	"star_up": {"segs": [[784, 784, 0.08, "triangle", 0.26], [988, 988, 0.08, "triangle", 0.26], [1319, 1568, 0.2, "triangle", 0.3]], "throttle": 0.3},
	"kill": {"segs": [[320, 150, 0.07, "triangle", 0.16]], "throttle": 0.035},
	"leak": {"segs": [[210, 70, 0.28, "square", 0.30]], "throttle": 0.15},
	"siege": {"segs": [[110, 65, 0.09, "noise", 0.20]], "throttle": 0.12},
	"tower_down": {"segs": [[170, 45, 0.42, "saw", 0.36]], "throttle": 0.2},
	"enemy_leak": {"segs": [[420, 560, 0.10, "sine", 0.13]], "throttle": 0.12},
	"victory": {"segs": [[523, 523, 0.11, "triangle", 0.30], [659, 659, 0.11, "triangle", 0.30], [784, 784, 0.11, "triangle", 0.30], [1047, 1047, 0.32, "triangle", 0.34]], "throttle": 0.5},
	"defeat": {"segs": [[392, 392, 0.15, "saw", 0.24], [330, 330, 0.15, "saw", 0.24], [262, 262, 0.18, "saw", 0.24], [196, 160, 0.4, "saw", 0.26]], "throttle": 0.5},
	"draw": {"segs": [[392, 392, 0.16, "triangle", 0.26], [392, 330, 0.3, "triangle", 0.24]], "throttle": 0.5},
}


func _ready() -> void:
	available = DisplayServer.get_name() != "headless"
	for key in SPECS.keys():
		_streams[key] = _make_stream(SPECS[key]["segs"])
		_throttle[key] = float(SPECS[key].get("throttle", 0.05))
	if available:
		for i in range(POOL_SIZE):
			var p := AudioStreamPlayer.new()
			p.bus = "Master"
			add_child(p)
			_players.append(p)


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		for p in _players:
			if p.playing:
				p.stop()


func play(sound_name: String) -> void:
	if muted or not available:
		return
	if not _streams.has(sound_name):
		return
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	var last: float = float(_last_played.get(sound_name, -999.0))
	var gap: float = float(_throttle.get(sound_name, 0.05))
	if now - last < gap:
		return
	_last_played[sound_name] = now
	if _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	if player.playing:
		player.stop()
	player.stream = _streams[sound_name]
	player.volume_db = -5.0
	player.play()


func _make_stream(segs: Array) -> AudioStreamWAV:
	var total_samples: int = 0
	for seg in segs:
		total_samples += int(float(seg[2]) * float(SAMPLE_RATE))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var offset: int = 0
	var noise_state: int = 12345
	for seg in segs:
		var f0: float = float(seg[0])
		var f1: float = float(seg[1])
		var dur: float = float(seg[2])
		var wave: String = str(seg[3])
		var vol: float = float(seg[4])
		var n: int = int(dur * float(SAMPLE_RATE))
		var phase: float = 0.0
		for i in range(n):
			var k: float = float(i) / float(maxi(1, n))
			var freq: float = lerpf(f0, f1, k)
			phase += freq / float(SAMPLE_RATE)
			phase -= floor(phase)
			var sample: float = 0.0
			match wave:
				"sine":
					sample = sin(phase * TAU)
				"square":
					sample = 1.0 if phase < 0.5 else -1.0
				"saw":
					sample = phase * 2.0 - 1.0
				"triangle":
					sample = 1.0 - absf(phase * 4.0 - 2.0)
				"noise":
					noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
					sample = (float(noise_state % 1000) / 500.0) - 1.0
				_:
					sample = sin(phase * TAU)
			var env: float = 1.0
			var attack: float = 0.008 * float(SAMPLE_RATE)
			if float(i) < attack:
				env = float(i) / attack
			env *= (1.0 - k) * (1.0 - k * 0.35)
			var value: int = int(clampf(sample * vol * env * 32767.0, -32768.0, 32767.0))
			data.encode_s16(offset, value)
			offset += 2
			if offset >= data.size():
				break
		if offset >= data.size():
			break
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav
